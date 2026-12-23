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
	"yeu_dan":
	{
		"eligible_tiers": [1, 2],
		"po_key": "ui.talisman.mat_source.yeu_dan",
		"fallback": "Demon-beast hunts, wild encounters, and regional markets.",
	},
	"han_ngoc":
	{
		"eligible_tiers": [1, 2],
		"po_key": "ui.talisman.mat_source.han_ngoc",
		"fallback": "Cold mountain veins, alpine peaks, and northern markets.",
	},
	"xich_dong":
	{
		"eligible_tiers": [1, 2],
		"po_key": "ui.talisman.mat_source.xich_dong",
		"fallback": "Volcanic foothills, highland mines, and regional trade markets.",
	},
	"linh_moc_tam":
	{
		"eligible_tiers": [2, 3],
		"po_key": "ui.talisman.mat_source.linh_moc_tam",
		"fallback": "Ancient spirit forests, verdant wilds, and major city markets.",
	},
	"huyen_hoang_thach":
	{
		"eligible_tiers": [2, 3],
		"po_key": "ui.talisman.mat_source.huyen_hoang_thach",
		"fallback": "Deep earth quarries, karst ridges, and sect or city markets.",
	},
	"dia_hoa_tinh":
	{
		"eligible_tiers": [2, 3],
		"po_key": "ui.talisman.mat_source.dia_hoa_tinh",
		"fallback": "Lava vents, volcanic rifts, and specialty trade routes.",
	},
	"loi_kich_moc":
	{
		"eligible_tiers": [3, 4],
		"po_key": "ui.talisman.mat_source.loi_kich_moc",
		"fallback":
		"Storm-struck peaks, high-realm expeditions, grand auctions, and sect vaults (never stocked on standard market shelves).",
	},
	"tu_kim_sa":
	{
		"eligible_tiers": [3, 4],
		"po_key": "ui.talisman.mat_source.tu_kim_sa",
		"fallback":
		"Salt flats, desert ore veins, secret realms, and grand auctions (never stocked on standard market shelves).",
	},
}

const _SEALING_STOP_TRIGGERS := [
	{
		"key": "ui.talisman.seal.stop_trigger_1",
		"fallback": "Player Stop latched on the World Map (Esc / B)",
	},
	{
		"key": "ui.talisman.seal.stop_trigger_2",
		"fallback": "Blocking world event or decision card requires attention",
	},
	{
		"key": "ui.talisman.seal.stop_trigger_3",
		"fallback": "Lifespan danger or aging threshold reached mid-sealing",
	},
	{
		"key": "ui.talisman.seal.stop_trigger_4",
		"fallback": "Hostile ambush, duel, or severe injury interrupts the workshop",
	},
	{
		"key": "ui.talisman.seal.stop_trigger_5",
		"fallback": "Workshop venue becomes unavailable or abandoned",
	},
	{
		"key": "ui.talisman.seal.stop_trigger_6",
		"fallback": "Escrow integrity or solvency broken before completion",
	},
	{
		"key": "ui.talisman.seal.stop_trigger_7",
		"fallback": "Character death ends the sealing job immediately",
	},
]

const _INPUT_KEYS := ["material_ids", "materials", "catalyst_id", "catalyst", "catalyst_ids"]


static func _loc_provider() -> Object:
	return _QCommon._active_l10n_provider(null)


static func _loc_code(provider: Object) -> String:
	if provider != null and provider.has_method(&"active_locale"):
		return str(provider.call(&"active_locale"))
	return ""


static func _loc_t(provider: Object, key: String, fallback: String, params: Dictionary = {}) -> String:
	if provider != null and provider.has_method(&"has_key") and bool(provider.call(&"has_key", key)):
		var hit: String = str(provider.call(&"t", key, params))
		if hit != "" and not hit.begins_with("[MISSING:"):
			return hit
	var out: String = fallback
	for k in params:
		out = out.replace("{%s}" % str(k), str(params[k]))
	return out


static func _talisman_localized_desc(provider: Object, tid: String, fallback: String) -> String:
	if provider != null and tid != "" and provider.has_method(&"resolve_optional_data"):
		var hit: String = str(provider.call(&"resolve_optional_data", "crafting_talismans", tid, "desc")).strip_edges()
		if hit != "" and not hit.begins_with("[MISSING:"):
			return hit
	return fallback


static func _realm_display_name(gd: GameData, realm_idx: int, provider: Object) -> String:
	var canonical: String = str(gd.realm(realm_idx).get("name", "")) if gd != null else ""
	if canonical == "":
		canonical = _loc_t(provider, "ui.talisman.realm_fallback", "T{tier}", {"tier": realm_idx})
	if provider != null and provider.has_method(&"has_key"):
		var canon_key: String = "realm.canonical.%d" % realm_idx
		if bool(provider.call(&"has_key", canon_key)):
			var hit_c: String = str(provider.call(&"t", canon_key, {}))
			if hit_c != "" and not hit_c.begins_with("[MISSING:"):
				return Loc.en_realm(hit_c, provider)
	return Loc.en_realm(_loc_t(provider, "ui.talisman.realm.%d" % realm_idx, canonical), provider)


static func _element_display_name(gd: GameData, elem_s: String, provider: Object) -> String:
	if elem_s != "" and gd != null:
		return gd.element_name(elem_s)
	return _loc_t(provider, "ui.talisman.elementless", "Elementless")


static func _localize_preview_reason(
	provider: Object, gd: GameData, code: String, raw_reason: String, ctx: Dictionary
) -> String:
	if code == "":
		return raw_reason
	match code:
		"look_only_lock":
			return _loc_t(
				provider, "ui.talisman.lock_look_only", "Resolve the active decision or event before crafting."
			)
		"focus_low":
			return _loc_t(
				provider, "ui.talisman.lock_focus_low", "Requires at least 50% season focus remaining."
			)
		"realm_too_low":
			var req_realm: int = int(ctx.get("req_realm", 0))
			return _loc_t(
				provider,
				"ui.talisman.lock_requires_realm",
				"Requires {realm} realm.",
				{"realm": _realm_display_name(gd, req_realm, provider)}
			)
		"skill_too_low":
			return _loc_t(
				provider,
				"ui.talisman.lock_requires_skill",
				"Requires Way of Talismans Lv.{lv}.",
				{"lv": int(ctx.get("req_lv", 0))}
			)
		"pattern_required":
			return _loc_t(provider, "ui.talisman.lock_requires_pattern", "Requires learning pattern first.")
		"insufficient_materials":
			return _loc_t(
				provider,
				"ui.talisman.lock_insufficient_materials",
				"Needs {v_req} structural value of rarity {min_r}+ materials.",
				{"v_req": int(ctx.get("v_req", 0)), "min_r": int(ctx.get("min_r", 1))}
			)
		"insufficient_catalyst":
			return _loc_t(
				provider,
				"ui.talisman.lock_insufficient_catalyst",
				"Requires a matching {elem} material or unplanted herb catalyst.",
				{"elem": str(ctx.get("elem_name", ""))}
			)
		"insufficient_ink":
			return _loc_t(
				provider,
				"ui.talisman.lock_insufficient_ink",
				"Needs {need} spirit stones for ink (you have {have}).",
				{"need": int(ctx.get("ink_req", 0)), "have": int(ctx.get("stones", 0))}
			)
		"sealing_already_active":
			return _loc_t(
				provider, "ui.talisman.lock_sealing_active", "A Phù Bảo sealing job is already in progress."
			)
		"sealing_exhausted":
			return _loc_t(
				provider,
				"ui.talisman.lock_sealing_exhausted",
				"Sealing Exhaustion active ({seasons} season(s) remaining).",
				{"seasons": int(ctx.get("exhaustion_seasons", 0))}
			)
		"art_not_known":
			return _loc_t(
				provider, "ui.talisman.lock_art_not_known", "Select an eligible known direct-hit art to seal."
			)
		"no_game":
			return _loc_t(provider, "ui.talisman.lock_no_game", "No active game session.")
	return raw_reason


static func _cache_get(s: Object, slot: String, key: Array) -> Variant:
	var cv: Variant = s._read_cache.get(slot, null)
	if cv is Dictionary and (cv as Dictionary).get("key", null) == key:
		var data: Variant = (cv as Dictionary)["data"]
		return (data as Dictionary).duplicate(true) if data is Dictionary else (data as Array).duplicate(true)
	return null


static func _has_pb_pattern(c: Character, tier: int) -> bool:
	return (
		c.has_talisman_pattern("phu_bao_t%d" % tier)
		or c.has_talisman_pattern("pb_t%d" % tier)
		or c.has_talisman_pattern("phu_bao")
	)


static func _talisman_cache_key(s: Object, extra: Array = []) -> Array:
	var c: Character = s.player
	var sj: Variant = c.sealing_job if c != null else null
	var sj_sig: String = ""
	if sj is Dictionary:
		var sjd: Dictionary = sj as Dictionary
		sj_sig = (
			"%d:%s:%d:%d:%d/%d:%d:%d"
			% [
				int(sjd.get("tier", 0)),
				str(sjd.get("sealed_art_id", "")),
				int(sjd.get("seasons_remaining", -1)),
				1 if bool(sjd.get("pending_resolution", false)) else 0,
				int(sjd.get("seasons_done", 0)),
				int(sjd.get("seasons_total", 0)),
				int(sjd.get("reserved_ink", 0)),
				Array(sjd.get("reserved_items", [])).size(),
			]
		)
	var pb_id: String = (
		str(c.slotted_phu_bao.get("item_id", "")) if (c != null and c.slotted_phu_bao is Dictionary) else ""
	)
	var pb_charges: int = -1
	var pb_auto_arm: int = -1
	if pb_id != "" and s.db != null:
		var pb_rec: Dictionary = s.db.get_record("items", pb_id)
		if not pb_rec.is_empty():
			pb_charges = int(pb_rec.get("charges", 0))
			pb_auto_arm = 1 if bool(pb_rec.get("blind_auto_arm", true)) else 0
	var multi_run: Dictionary = s._multi_run if s._multi_run is Dictionary else {}
	var key: Array = [
		_loc_code(_loc_provider()),
		s.state_revision,
		s.year,
		s.season_index(),
		int(roundf(s.season_time_used * 1000.0)),
		str(s.pending_blocker().get("kind", "none")),
		c.location_id if c != null else "",
		c.realm_index if c != null else 0,
		c.skill_level("phu_luc") if c != null else 0,
		c.known_talisman_patterns.size() if c != null else 0,
		c.slotted_talismans.size() if c != null else 0,
		c.slotted_talismans.hash() if c != null else 0,
		pb_id,
		c.slotted_phu_bao.hash() if (c != null and c.slotted_phu_bao is Dictionary) else 0,
		pb_charges,
		pb_auto_arm,
		c.linh_thach if c != null else 0,
		c.sealing_exhaustion_seasons if c != null else 0,
		sj_sig,
		not multi_run.is_empty(),
		bool(multi_run.get("paused", false)),
		str(multi_run.get("stop_reason", "")),
		s._multi_stop_latched,
		bool(s._fight_prep_talismans.get("phu_bao_armed", false)),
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
	var altar_eff: int = Talismans.altar_level_eff(gd, db, c)
	var raw_altar_lv: int = 0
	var altar_state: String = "none"
	if c.home_id != "":
		var qi: Dictionary = Dictionary(db.get_record("places", c.home_id).get("qi", {}))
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
				if (
					raw_altar_lv > 0
					and c.location_id == c.home_id
					and altar_eff < raw_altar_lv
					and altar_state == "open"
				):
					altar_state = "damaged"
	var hall_bonus: float = Talismans.seat_hall_talisman_success(gd, db, c, sh)
	var altar_bonus: float = float(altar_eff) * float(cfg.get("altar_success_per_level", 4.0))
	var altar_ink_pct: float = float(altar_eff) * float(cfg.get("altar_ink_cut_per_level", 0.03)) * 100.0
	var altar_yield_p: float = (
		float(altar_eff) / (float(altar_eff) + float(cfg.get("altar_yield_k", 10.0))) if altar_eff > 0 else 0.0
	)

	var l_prov: Object = _loc_provider()
	var venue_kind: String = "portable"
	var venue_label: String = _loc_t(l_prov, "ui.talisman.venue.portable_none", "Portable Brush (No Facility)")
	var non_stack_note: String = ""
	if altar_eff > 0 and altar_bonus >= hall_bonus:
		venue_kind = "altar"
		venue_label = _loc_t(
			l_prov,
			"ui.talisman.venue.home_altar",
			"Home Spirit-Brush Altar Lv.{lv} (+{bonus}% success, −{ink}% ink)",
			{
				"lv": altar_eff,
				"bonus": "%.0f" % altar_bonus,
				"ink": "%.0f" % altar_ink_pct,
			}
		)
		if hall_bonus > 0.0:
			non_stack_note = _loc_t(
				l_prov,
				"ui.talisman.venue.non_stack_altar",
				"Home Altar and Sect Hall do not stack; using stronger Home Altar (+{altar}% vs +{hall}%).",
				{"altar": "%.0f" % altar_bonus, "hall": "%.0f" % hall_bonus}
			)
	elif hall_bonus > 0.0:
		venue_kind = "hall"
		venue_label = _loc_t(
			l_prov,
			"ui.talisman.venue.sect_hall",
			"Sect Talisman Hall (+{bonus}% success)",
			{"bonus": "%.0f" % hall_bonus}
		)
		if altar_eff > 0:
			non_stack_note = _loc_t(
				l_prov,
				"ui.talisman.venue.non_stack_hall",
				"Home Altar and Sect Hall do not stack; using stronger Sect Hall (+{hall}% vs +{altar}%).",
				{"hall": "%.0f" % hall_bonus, "altar": "%.0f" % altar_bonus}
			)
	elif raw_altar_lv > 0 and c.location_id != c.home_id:
		venue_label = _loc_t(
			l_prov,
			"ui.talisman.venue.portable_away",
			"Portable Brush (Home Altar Lv.{lv} is at your abode)",
			{"lv": raw_altar_lv}
		)
	elif raw_altar_lv > 0 and altar_eff == 0:
		var state_lbl: String = _loc_t(l_prov, "ui.talisman.venue.state_" + altar_state, altar_state)
		venue_label = _loc_t(
			l_prov,
			"ui.talisman.venue.portable_state",
			"Portable Brush (Home Altar: {state})",
			{"state": state_lbl}
		)

	return {
		"kind": venue_kind,
		"label": venue_label,
		"home_altar_level": raw_altar_lv,
		"altar_level_eff": altar_eff,
		"altar_state": altar_state,
		"altar_bonus_pct": altar_bonus,
		"altar_ink_cut_pct": altar_ink_pct,
		"altar_yield_chance": altar_yield_p,
		"hall_bonus_pct": hall_bonus,
		"non_stacking_note": non_stack_note,
		"location_id": loc_id,
		"location_name": str(db.get_record("places", loc_id).get("name", loc_id)),
	}


static func _talisman_payload_summary(
	d: Dictionary, eff_tier: int, gd: GameData, tp_pct: float, provider: Object = null
) -> String:
	var l_prov: Object = provider if provider != null else _loc_provider()
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	match str(d.get("category", "")):
		"slotted_combat":
			var aspec: Dictionary = Dictionary(d.get("art_spec", {}))
			match str(aspec.get("kind", "attack")):
				"attack":
					return _loc_t(
						l_prov,
						"ui.talisman.payload_fire_strike",
						"Fire Strike · Power ×{mult} · No Spiritual Power · {cd}s CD",
						{
							"mult": "%.1f" % float(aspec.get("c_art", 2.6)),
							"tier": eff_tier,
							"cd": "%.1f" % float(aspec.get("cooldown", 3.0)),
						}
					)
				"cast_ward":
					return _loc_t(
						l_prov,
						"ui.talisman.payload_shield_ward",
						"Shield Ward · Strength ×{mult} · {dur}s · No Spiritual Power · {cd}s CD",
						{
							"mult": "%.1f" % float(aspec.get("s_tal", 4.5)),
							"dur": "%.0f" % float(aspec.get("duration", 4.0)),
							"tier": eff_tier,
							"cd": "%.1f" % float(aspec.get("cooldown", 6.0)),
						}
					)
				"cleanse":
					return _loc_t(
						l_prov,
						"ui.talisman.payload_cleanse",
						"Cleanse · Removes {curses} Curse & {debuff_pct}% Debuffs · No Spiritual Power · {cd}s CD",
						{
							"curses": int(aspec.get("cleanse_curses", 1)),
							"debuff_pct": int(roundf(float(aspec.get("cleanse_share", 0.5)) * 100.0)),
							"cd": "%.1f" % float(aspec.get("cooldown", 6.0)),
						}
					)
		"fight_prep":
			var fp: Dictionary = Dictionary(d.get("fight_payload", {}))
			var base_arr: Array = Array(cfg.get("prep_base_pts", [12, 16, 20, 25, 30]))
			var eff_pts: float = (
				float(base_arr[clampi(eff_tier, 0, base_arr.size() - 1)]) * maxf(0.5, 1.0 + tp_pct / 100.0)
			)
			var pct_s: String = "%.1f" % eff_pts
			var scopes: Array = Array(fp.get("scope", []))
			var first_scope: String = str(scopes[0]) if not scopes.is_empty() else ""
			match first_scope:
				"fire":
					return _loc_t(
						l_prov,
						"ui.talisman.payload_prep_fire",
						"Fight-Start Prep · +{pct}% Fire Attack Damage",
						{"pct": pct_s}
					)
				"kim":
					return _loc_t(
						l_prov,
						"ui.talisman.payload_prep_metal",
						"Fight-Start Prep · +{pct}% Metal Attack Damage",
						{"pct": pct_s}
					)
				"over_time":
					return _loc_t(
						l_prov,
						"ui.talisman.payload_prep_dot",
						"Fight-Start Prep · +{pct}% Damage Over Time",
						{"pct": pct_s}
					)
				"body":
					return _loc_t(
						l_prov,
						"ui.talisman.payload_prep_body",
						"Fight-Start Prep · +{pct}% Body Resilience",
						{"pct": pct_s}
					)
				"ward":
					return _loc_t(
						l_prov,
						"ui.talisman.payload_prep_ward",
						"Fight-Start Prep · +{pct}% Shield Ward Strength",
						{"pct": pct_s}
					)
				_:
					return _loc_t(
						l_prov,
						"ui.talisman.payload_prep_generic",
						"Fight-Start Prep · +{pct}% Bonus Power",
						{"pct": pct_s}
					)
		"world_utility":
			match str(d.get("id", "")):
				"than_hanh":
					return _loc_t(
						l_prov,
						"ui.talisman.payload_swift_step",
						"Dual-Use · +{flee} Event Flee Rating, or Combat Escape at No Spiritual Power",
						{"flee": int(cfg.get("than_hanh_event_bonus", 20))}
					)
				"an_than":
					return _loc_t(
						l_prov,
						"ui.talisman.payload_conceal",
						"Utility · +{stealth} Event Stealth, or Halves Travel Hazards (first {seasons} seasons)",
						{
							"stealth": int(cfg.get("an_than_stealth_bonus", 25)),
							"seasons": int(cfg.get("conceal_max_seasons", 3)),
						}
					)
				"suc_dia":
					return _loc_t(
						l_prov,
						"ui.talisman.payload_earth_shrink",
						"Travel · +{speed_pct}% Overland Travel Speed (up to {seasons} seasons)",
						{
							"speed_pct": int(cfg.get("suc_dia_travel_speed_pct", 100)),
							"seasons": "%.1f" % float(cfg.get("suc_dia_max_seasons", 2.0)),
						}
					)
		"breakthrough":
			return _loc_t(
				l_prov,
				"ui.talisman.payload_breakthrough",
				"Breakthrough · +{pp} pp Pill Breakthrough Chance (1 per realm step)",
				{"pp": int(d.get("value", 5))}
			)
	return _talisman_localized_desc(l_prov, str(d.get("id", "")), str(d.get("desc", "")))


static func _talisman_material_rows(s: Object) -> Array:
	var gd: GameData = s.gd
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var items_f := ItemFactory.new(gd)
	var rows: Array = []
	for raw_it in s.db.items_of(s.player.id):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var kind: String = str(it.get("kind", ""))
		if (kind != "material" and kind != "herb") or bool(it.get("reserved", false)) or bool(it.get("bound", false)):
			continue
		if kind == "herb" and int(it.get("plot", -1)) >= 0:
			continue
		var qty: int = int(it.get("qty", 1))
		if qty <= 0:
			continue
		var tpl: String = str(it.get("template", ""))
		var is_forbidden: bool = kind == "material" and tpl == Talismans.FORBIDDEN_MATERIAL_ID
		var elem_s: String = ""
		var elems: Array = []
		var raw_r: int = 1
		var base_v: int = 1
		var rk: String = "herb"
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
		(
			rows
			. append(
				{
					"id": str(it.get("id", "")),
					"template": tpl,
					"name": str(it.get("name", tpl)),
					"kind": kind,
					"element": elem_s,
					"element_name": gd.element_name(elem_s) if elem_s != "" else "",
					"elements": elems.duplicate(),
					"rarity": raw_r,
					"item_rarity": ItemRarity.of(gd, it),
					"base_value": base_v,
					"value": base_v,
					"qty": qty,
					"origin_market": str(it.get("origin_market", "")),
					"resource_kind": rk,
					"is_forbidden": is_forbidden,
					"ineligible_reason": "forbidden_material" if is_forbidden else "",
					"icon_path": _QCommon.item_icon(it, icon_cache),
				}
			)
		)
	rows.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			if bool(a.is_forbidden) != bool(b.is_forbidden):
				return not bool(a.is_forbidden)
			if int(a.rarity) != int(b.rarity):
				return int(a.rarity) < int(b.rarity)
			if int(a.base_value) != int(b.base_value):
				return int(a.base_value) < int(b.base_value)
			return str(a.id) < str(b.id)
	)
	return rows


static func _talisman_origin_markets(db: WorldDB, picked_materials: Array, picked_catalyst: Dictionary) -> Array:
	var seen: Dictionary = {}
	var out: Array = []
	var entries: Array = picked_materials.duplicate()
	if not picked_catalyst.is_empty():
		entries.append(picked_catalyst)
	for entry in entries:
		if entry is Dictionary:
			var d: Dictionary = entry as Dictionary
			var iid: String = str(d.get("id", ""))
			var rec: Dictionary = db.get_record("items", iid) if iid != "" else {}
			var om: String = str(rec.get("origin_market", d.get("origin_market", "")))
			if om != "" and not seen.has(om):
				seen[om] = true
				out.append(om)
	return out


static func _talisman_known_arts_partition(s: Object) -> Dictionary:
	var c: Character = s.player
	var gd: GameData = s.gd
	var l_prov: Object = _loc_provider()
	var lib_arts: Dictionary = (
		Dictionary(gd.file("combat_library").get("arts", {}))
		if (gd != null and gd.registry != null and gd.registry.has_file("combat_library"))
		else {}
	)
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
			for ab in Array(def_d.get("abilities", td.get("abilities", []))):
				if not (ab is Dictionary):
					continue
				var abd: Dictionary = ab as Dictionary
				var aid: String = str(abd.get("ability_id", abd.get("id", "")))
				if layer < int(abd.get("unlock_layer", 1)) or aid == "" or seen_ids.has(aid):
					continue
				seen_ids[aid] = true
				var art_def: Dictionary = (
					(lib_arts[aid] as Dictionary).duplicate(true)
					if (lib_arts.has(aid) and lib_arts[aid] is Dictionary)
					else abd.duplicate(true)
				)
				if str(art_def.get("id", "")) == "":
					art_def["id"] = aid
				var art_name: String = str(art_def.get("name", abd.get("name", aid)))
				var chk: Dictionary = Talismans.is_sealable_art(art_def)
				var sealed_el: String = Talismans.art_sealed_element(gd, art_def)
				var c_art: float = float(art_def.get("c_art", art_def.get("c", 0.0)))
				if bool(chk.ok):
					(
						whitelisted
						. append(
							{
								"id": aid,
								"name": art_name,
								"element": sealed_el,
								"element_name": _element_display_name(gd, sealed_el, l_prov),
								"c_art": c_art,
								"c_pb": clampf(c_base + c_slope * c_art, c_min, c_max),
								"technique_id": str(tk),
								"technique_name": tech_name,
							}
						)
					)
				else:
					(
						excluded
						. append(
							{
								"id": aid,
								"name": art_name,
								"element": sealed_el,
								"reason_key": str(chk.get("reason_key", "")),
								"reason": str(
									chk.get(
										"reason",
										_loc_t(
											l_prov,
											"ui.talisman.lock_art_ineligible",
											"Not eligible for Phù Bảo sealing."
										)
									)
								),
								"technique_id": str(tk),
								"technique_name": tech_name,
							}
						)
					)
	whitelisted.sort_custom(
		func(a: Dictionary, b: Dictionary) -> bool:
			return (
				float(a.c_art) > float(b.c_art)
				if not is_equal_approx(float(a.c_art), float(b.c_art))
				else str(a.id) < str(b.id)
			)
	)
	excluded.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.id) < str(b.id))
	return {"whitelisted": whitelisted, "excluded": excluded}


## Pure-peek Talisman Workshop root snapshot (`design/ux/talisman-screen.md §2–§6`, AC-1).
## Deep-copied via `duplicate(true)`, memoized only in non-serialized `GameSession._read_cache`,
## leaves `to_dict()` and `rng.state` byte-identical.
static func talismans(s: Object) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var key: Array = _talisman_cache_key(s)
	var hit: Variant = _cache_get(s, "talismans:root", key)
	if hit != null:
		return hit as Dictionary

	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	var l_prov: Object = _loc_provider()
	var pb_cfg: Dictionary = Dictionary(cfg.get("phu_bao", {}))
	var icon_cache: Dictionary = _QCommon.icon_cache(s)
	var skill_id: String = str(cfg.get("skill", "phu_luc"))
	var cur_lv: int = c.skill_level(skill_id)
	var xp_per: int = int(cfg.get("xp_per_level", 100))
	var sk_rec: Variant = c.skills.get(skill_id, null)
	var min_lv_by_tier: Array = Array(cfg.get("min_level_by_tier", [0, 2, 4, 6, 8]))

	var fy: Dictionary = _QCommon.season_focus_yield(s)
	var blk: Dictionary = s.pending_blocker().duplicate(true)
	var look_only: bool = str(blk.get("kind", "none")) != "none"
	var life_ended: bool = (
		s.playthrough_status in [KarmicRules.STATUS_SUCCESSION, KarmicRules.STATUS_ENDED] or not c.alive
	)

	var bag_patterns: Dictionary = {}
	for raw_it in db.items_of(c.id):
		if not (raw_it is Dictionary) or str((raw_it as Dictionary).get("kind", "")) != "talisman_pattern":
			continue
		var it: Dictionary = raw_it as Dictionary
		var pid: String = str(it.get("pattern_id", it.get("template", "")))
		if pid != "" and not bag_patterns.has(pid):
			bag_patterns[pid] = {
				"item_id": str(it.get("id", "")),
				"qty": maxi(1, int(it.get("qty", 1))),
				"name": str(it.get("name", pid))
			}

	var templates_out: Array = []
	var pattern_entries: Array = []
	var r_cnt: int = maxi(1, gd.realms().size())
	var max_realm: int = r_cnt - 1
	for raw_d in Array(cfg.get("talismans", [])):
		if not (raw_d is Dictionary):
			continue
		var d: Dictionary = raw_d as Dictionary
		var tid: String = str(d.get("id", ""))
		var is_fixed: bool = str(d.get("tier_mode", "scaled")) == "fixed"
		var fixed_t: int = int(d.get("fixed_tier", 0)) if is_fixed else -1
		var owned_by_tier: Dictionary = {}
		var owned_total: int = 0
		if is_fixed:
			owned_total = Talismans.owned_talisman_qty(db, c.id, tid, fixed_t)
			owned_by_tier[fixed_t] = owned_total
		else:
			for t_idx in range(r_cnt):
				var qt: int = Talismans.owned_talisman_qty(db, c.id, tid, t_idx)
				if qt > 0:
					owned_by_tier[t_idx] = qt
					owned_total += qt
		var req_pat: bool = bool(d.get("requires_pattern", false))
		var pat_known: bool = (not req_pat) or c.has_talisman_pattern(tid)
		var min_lv: int = int(d.get("min_level", 0))
		var lock_reason: String = (
			_loc_t(l_prov, "ui.talisman.lock_requires_pattern", "Requires learning pattern first.")
			if (req_pat and not pat_known)
			else (
				_loc_t(
					l_prov,
					"ui.talisman.lock_requires_skill",
					"Requires Way of Talismans Lv.{lv}.",
					{"lv": min_lv}
				)
				if cur_lv < min_lv
				else (
					_loc_t(
						l_prov,
						"ui.talisman.lock_requires_realm",
						"Requires {realm} realm.",
						{"realm": _realm_display_name(gd, fixed_t, l_prov)}
					)
					if (is_fixed and fixed_t > c.realm_index)
					else ""
				)
			)
		)
		var elem_s: String = str(d.get("element", ""))
		var loc_desc: String = _talisman_localized_desc(l_prov, tid, str(d.get("desc", "")))
		(
			templates_out
			. append(
				{
					"id": tid,
					"name": str(d.get("name", tid)),
					"name_en": str(d.get("name_en", d.get("name", tid))),
					"category": str(d.get("category", "slotted_combat")),
					"use": str(d.get("use", "")),
					"dual_use_combat": bool(d.get("dual_use_combat", false)),
					"element": elem_s,
					"element_name": _element_display_name(gd, elem_s, l_prov),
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
					"desc": loc_desc,
					"owned_total": owned_total,
					"owned_by_tier": owned_by_tier,
					"default_tier": fixed_t if is_fixed else clampi(c.realm_index, 0, max_realm),
					"max_tier": fixed_t if is_fixed else mini(max_realm, c.realm_index),
					"unlocked": lock_reason == "",
					"lock_reason": lock_reason,
					"icon_path": _QCommon.item_icon({"kind": "talisman", "template": tid}, icon_cache),
					"art_spec": Dictionary(d.get("art_spec", {})).duplicate(true),
					"fight_payload": Dictionary(d.get("fight_payload", {})).duplicate(true),
					"utility_spec": Dictionary(d.get("utility_spec", {})).duplicate(true),
				}
			)
		)
		if req_pat:
			var bag_info: Dictionary = Dictionary(bag_patterns.get(tid, {}))
			(
				pattern_entries
				. append(
					{
						"id": tid,
						"name": _loc_t(
							l_prov,
							"ui.talisman.sourcing.slip_pattern_name",
							"{name} Pattern",
							{"name": str(d.get("name", tid))}
						),
						"kind": "slip",
						"target_id": tid,
						"tier": fixed_t if is_fixed else 0,
						"rarity": clampi((fixed_t if is_fixed else 2) + 1, 1, 6),
						"status":
						(
							"known"
							if c.has_talisman_pattern(tid)
							else ("in_bag" if not bag_info.is_empty() else "codex_only")
						),
						"item_id": str(bag_info.get("item_id", "")),
						"qty": int(bag_info.get("qty", 0)),
						"desc": loc_desc,
						"sourcing_hint": _loc_t(
							l_prov,
							"ui.talisman.sourcing.slip_pattern_hint",
							"Sect pavilions, high-tier auctions, and ruin vaults."
						),
					}
				)
			)

	var pb_rarities: Array = Array(cfg.get("phu_bao_pattern_rarities", [4, 5, 6]))
	var pb_min_realm_name: String = _realm_display_name(gd, int(pb_cfg.get("min_realm", 2)), l_prov)
	var pb_charges: int = int(pb_cfg.get("charges", 3))
	for t_pb in range(2, maxi(2, max_realm) + 1):
		var idx: int = t_pb - 2
		var pid_pb: String = "phu_bao_t%d" % t_pb
		var bag_pb: Dictionary = Dictionary(bag_patterns.get(pid_pb, bag_patterns.get("pb_t%d" % t_pb, {})))
		var pb_realm: String = _realm_display_name(gd, t_pb, l_prov)
		(
			pattern_entries
			. append(
				{
					"id": pid_pb,
					"name": _loc_t(
						l_prov,
						"ui.talisman.sourcing.phu_bao_pattern_name",
						"Phù Bảo Seal Pattern — {realm} (T{tier})",
						{"realm": pb_realm, "tier": t_pb}
					),
					"kind": "phu_bao",
					"target_id": pid_pb,
					"tier": t_pb,
					"rarity": int(pb_rarities[idx]) if idx < pb_rarities.size() else (t_pb + 2),
					"status":
					"known" if _has_pb_pattern(c, t_pb) else ("in_bag" if not bag_pb.is_empty() else "codex_only"),
					"item_id": str(bag_pb.get("item_id", "")),
					"qty": int(bag_pb.get("qty", 0)),
					"desc": _loc_t(
						l_prov,
						"ui.talisman.sourcing.phu_bao_pattern_desc",
						"Unlocks sealing a direct-hit combat art into a {charges}-charge Tier {tier} Phù Bảo.",
						{"charges": pb_charges, "tier": t_pb}
					),
					"sourcing_hint": _loc_t(
						l_prov,
						"ui.talisman.sourcing.phu_bao_pattern_hint",
						"Sect Talisman Hall vaults, grand auctions, and {realm}+ ruins.",
						{"realm": pb_min_realm_name}
					),
				}
			)
		)

	var known_pat_count: int = 0
	for pe in pattern_entries:
		if str((pe as Dictionary).get("status", "")) == "known":
			known_pat_count += 1

	var out := {
		"realm_count": r_cnt,
		"max_realm": max_realm,
		"venue": _talisman_venue_info(s),
		"skill":
		{
			"id": skill_id,
			"level": cur_lv,
			"max_level": int(cfg.get("max_level", 9)),
			"xp": int(floor(float((sk_rec as Dictionary).get("xp", 0.0)))) if sk_rec is Dictionary else 0,
			"next_xp": xp_per,
			"xp_per_level": xp_per
		},
		"stats":
		{
			"than_hon": sh.effective("than_hon", c),
			"thuy_purity": c.linh_can.purity("thuy") if c.linh_can != null else 0.0,
			"khi_van": sh.effective("khi_van", c),
			"talisman_power_pct": sh.total("talisman_power_pct"),
			"has_calligrapher": s.talismans.has_calligrapher(c) if s.talismans != null else false
		},
		"exhaustion_seasons": c.sealing_exhaustion_seasons,
		"exhaustion_penalty_pct": int(pb_cfg.get("exhaustion_cultivation_speed_pct", -30)),
		"focus_yield_share": float(fy.remaining),
		"focus_yield_pct": int(fy.pct),
		"focus_low": float(fy.remaining) + 1e-6 < Talismans.FOCUS_TIME_REQUIRED,
		"stones": c.linh_thach,
		"realm_index": c.realm_index,
		"realm_name": _realm_display_name(gd, c.realm_index, l_prov),
		"age": c.age,
		"lifespan": CultivationRules.lifespan(c, gd, sh).total,
		"year": s.year,
		"season_index": s.season_index(),
		"blocker": blk,
		"look_only": look_only,
		"read_only": look_only or life_ended,
		"sealing_job": sealing_job(s),
		"templates": templates_out,
		"patterns": {"known_count": known_pat_count, "total_count": pattern_entries.size(), "entries": pattern_entries},
		"materials": _talisman_material_rows(s),
		"pouch": talisman_pouch(s),
		"material_hints": talisman_material_hints(s),
		"r4_shelf_cap_lt": 6000,
	}
	s.cache_put("talismans:root", {"key": key, "data": out})
	return out.duplicate(true)


static func _collect_preview_opts(s: Object, req: Dictionary, extra_keys: Array) -> Dictionary:
	var opts: Dictionary = {
		"season_time_used": s.season_time_used, "look_only": str(s.pending_blocker().get("kind", "none")) != "none"
	}
	var explicit: bool = false
	for k in _INPUT_KEYS + extra_keys:
		if req.has(k):
			opts[k] = req[k]
			if k in _INPUT_KEYS:
				explicit = true
	return {"opts": opts, "explicit": explicit}


## Pure-peek live preview for drawing a normal talisman slip batch (`design/ux/talisman-screen.md §2–§3`, AC-1).
## Returns deep-copied Breakdown dicts (`to_dict()`), smart-default vs manual inputs, surplus/Origin/R4/focus
## warnings, XP gains, and purse `before -> after`. Zero WorldDB/Character/RNG mutation.
static func talisman_preview(s: Object, req: Dictionary) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.talismans == null:
		return {
			"ok": false,
			"code": "no_game",
			"reason": _loc_t(_loc_provider(), "ui.talisman.lock_no_game", "No active game session.")
		}
	var template_id: String = str(req.get("template_id", req.get("talisman_id", "")))
	var tier: int = int(req.get("tier", -1))
	var cache_slot: String = "talisman_preview:%s:%d:%d" % [template_id, tier, req.hash()]
	var key: Array = _talisman_cache_key(s, [template_id, tier, req.hash()])
	var hit: Variant = _cache_get(s, cache_slot, key)
	if hit != null:
		return hit as Dictionary

	var gd: GameData = s.gd
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	var l_prov: Object = _loc_provider()
	var d: Dictionary = s.talismans.def(template_id)
	var fy: Dictionary = _QCommon.season_focus_yield(s)
	var co: Dictionary = _collect_preview_opts(s, req, ["current_market", "altar_level_eff", "seat_hall_success"])
	var opts: Dictionary = co.opts
	if req.has("tier"):
		opts["tier"] = tier

	var pv: Dictionary = s.talismans.preview_draw(c, sh, template_id, tier, opts)
	var eff_tier: int = int(pv.get("tier", 0))
	var min_rs: Array = Array(cfg.get("min_rarity", [1, 2, 3, 4, 4]))
	var min_r: int = int(min_rs[clampi(eff_tier, 0, min_rs.size() - 1)])
	var cur_lv: int = c.skill_level(s.talismans.skill())
	var ink_req: int = int(pv.get("ink", 0))
	var callig: bool = bool(pv.get("calligrapher", false))
	var picked_mats: Array = Array(pv.get("materials", [])).duplicate(true)
	var picked_cat: Dictionary = Dictionary(pv.get("catalyst", {})).duplicate(true)
	var origin_markets: Array = _talisman_origin_markets(s.db, picked_mats, picked_cat)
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
	var elem_disp: String = _element_display_name(gd, elem_s, l_prov)
	var min_lv_by_t: Array = Array(cfg.get("min_level_by_tier", [0, 2, 4, 6, 8]))
	var is_fixed_d: bool = str(d.get("tier_mode", "scaled")) == "fixed"
	var tier_lv_req: int = int(min_lv_by_t[clampi(eff_tier, 0, min_lv_by_t.size() - 1)])
	var draw_req_lv: int = int(d.get("min_level", 0)) if is_fixed_d else maxi(tier_lv_req, int(d.get("min_level", 0)))
	var draw_code: String = str(pv.get("code", ""))
	var draw_reason: String = _localize_preview_reason(
		l_prov,
		gd,
		draw_code,
		str(pv.get("reason", "")),
		{
			"req_realm": eff_tier,
			"req_lv": draw_req_lv,
			"v_req": v_req,
			"min_r": min_r,
			"elem_name": elem_disp,
			"ink_req": ink_req,
			"stones": c.linh_thach,
		}
	)

	var out := {
		"ok": bool(pv.get("ok", false)),
		"code": draw_code,
		"reason": draw_reason,
		"template_id": template_id,
		"template_name": str(d.get("name", template_id)),
		"tier": eff_tier,
		"min_rarity": min_r,
		"element": elem_s,
		"element_name": elem_disp,
		"requires_catalyst": elem_s != "",
		"smart_default_used": not bool(co.explicit),
		"success_pct": float(pv.get("success_pct", 0.0)),
		"p_draw": float(pv.get("p_draw", 0.0)),
		"success_breakdown":
		(
			(pv.get("success_breakdown", null) as Breakdown).to_dict()
			if pv.get("success_breakdown", null) is Breakdown
			else {}
		),
		"ink": ink_req,
		"ink_fail_refund":
		int(floor(float(ink_req) * float(cfg.get("calligrapher_fail_refund", 0.5)))) if callig else 0,
		"ink_breakdown":
		(pv.get("ink_breakdown", null) as Breakdown).to_dict() if pv.get("ink_breakdown", null) is Breakdown else {},
		"stones_before": c.linh_thach,
		"stones_after": maxi(0, c.linh_thach - ink_req),
		"materials": picked_mats,
		"catalyst": picked_cat,
		"v_struct": int(pv.get("v_struct", 0)),
		"v_req": v_req,
		"v_cat": int(pv.get("v_cat", 0)),
		"v_cat_req": maxi(1, int(ceil(0.20 * float(v_req) - 1e-6))) if (elem_s != "" and v_req > 0) else 0,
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
		"desc": _talisman_localized_desc(l_prov, template_id, str(d.get("desc", ""))) if not d.is_empty() else "",
		"payload_summary":
		_talisman_payload_summary(d, eff_tier, gd, sh.total("talisman_power_pct"), l_prov) if not d.is_empty() else "",
		"warnings": raw_warns,
	}
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)


## Pure-peek preview for Tab 3 Phù Bảo sealing & Z7 `Confirm Seal` modal (`design/ux/talisman-screen.md §4–§5`, AC-1).
## Evaluates all 3 unlock gates, partitions known arts via `Talismans.is_sealable_art()`, computes `c_pb`, `M_pb`,
## `sealed_l4_pts`, `gap = 0..2` risk rows, lifespan `before -> after`, and all 7 stop triggers.
static func phu_bao_seal_preview(s: Object, req: Dictionary = {}) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null or s.talismans == null:
		return {
			"ok": false,
			"code": "no_game",
			"reason": _loc_t(_loc_provider(), "ui.talisman.lock_no_game", "No active game session."),
			"unlocked": false
		}
	var cache_slot: String = "phu_bao_seal_preview:%d" % req.hash()
	var key: Array = _talisman_cache_key(s, [req.hash()])
	var hit: Variant = _cache_get(s, cache_slot, key)
	if hit != null:
		return hit as Dictionary

	var gd: GameData = s.gd
	var c: Character = s.player
	var sh: StatSheet = s.sheet()
	var cfg: Dictionary = gd.file(Talismans.CONFIG_FILE)
	var l_prov: Object = _loc_provider()
	var pb_cfg: Dictionary = Dictionary(cfg.get("phu_bao", {}))
	var min_realm: int = int(pb_cfg.get("min_realm", 2))
	var min_pb_lv: int = int(pb_cfg.get("min_level", 5))
	var min_lv_by_tier: Array = Array(cfg.get("min_level_by_tier", [0, 2, 4, 6, 8]))
	var min_rs: Array = Array(cfg.get("min_rarity", [1, 2, 3, 4, 4]))

	var eff_tier: int = clampi(int(req.get("tier", clampi(c.realm_index, min_realm, 4))), min_realm, 4)
	var cur_lv: int = c.skill_level(s.talismans.skill())
	var req_lv: int = maxi(min_pb_lv, int(min_lv_by_tier[clampi(eff_tier, 0, min_lv_by_tier.size() - 1)]))
	var has_any_pb_pat: bool = _has_pb_pattern(c, 2) or _has_pb_pattern(c, 3) or _has_pb_pattern(c, 4)
	var realm_ok: bool = c.realm_index >= min_realm

	var arts_part: Dictionary = _talisman_known_arts_partition(s)
	var whitelisted: Array = Array(arts_part.whitelisted)
	var art_id: String = str(req.get("art_id", req.get("sealed_art_id", "")))
	if art_id == "" and not whitelisted.is_empty():
		art_id = str((whitelisted[0] as Dictionary).get("id", ""))

	var co: Dictionary = _collect_preview_opts(s, req, ["pattern_id", "art_def"])
	var pv: Dictionary = s.talismans.preview_seal_phu_bao(c, sh, eff_tier, art_id, co.opts)
	var picked_mats: Array = Array(pv.get("materials", [])).duplicate(true)
	var picked_cat: Dictionary = Dictionary(pv.get("catalyst", {})).duplicate(true)
	var origin_markets: Array = _talisman_origin_markets(s.db, picked_mats, picked_cat)
	var min_r: int = int(min_rs[clampi(eff_tier, 0, min_rs.size() - 1)])

	var art_def: Dictionary = Dictionary(s.talismans.resolve_known_art(c, art_id, co.opts).get("art_def", {}))
	var sealed_el: String = str(pv.get("sealed_element", ""))
	var l4_pts: int = int(pv.get("sealed_l4_pts", 0))
	var synth_item := {
		"id": "preview_phu_bao",
		"is_phu_bao": true,
		"tier": eff_tier,
		"charges": int(pb_cfg.get("charges", 3)),
		"sealed_art_id": art_id,
		"sealed_element": sealed_el,
		"sealed_l4_pts": l4_pts
	}
	var spec_own: Dictionary = Talismans.compile_phu_bao_spec(synth_item, c, sh, gd, {"sealed_art_def": art_def})
	var gap_rows: Array = []
	for g_val in [0, 1, 2]:
		var mock_w := Character.new()
		mock_w.realm_index = maxi(0, eff_tier - g_val)
		mock_w.skills[s.talismans.skill()] = {"level": cur_lv, "xp": 0.0}
		var gspec: Dictionary = Talismans.compile_phu_bao_spec(synth_item, mock_w, sh, gd, {"sealed_art_def": art_def})
		(
			gap_rows
			. append(
				{
					"gap": g_val,
					"wielder_realm_index": mock_w.realm_index,
					"wielder_realm_name": _realm_display_name(gd, mock_w.realm_index, l_prov),
					"windup_s": float(gspec.get("windup_ms", 0)) / 1000.0,
					"qi_share_pct": float(gspec.get("qi_share", 0.0)) * 100.0,
					"blood_ratio_pct": float(gspec.get("blood_ratio", 0.50)) * 100.0,
				}
			)
		)

	var seasons_req: int = int(pv.get("seasons", 2))
	var ink_pb: int = int(pv.get("ink", 0))
	var life_total: float = CultivationRules.lifespan(c, gd, sh).total
	var fy: Dictionary = _QCommon.season_focus_yield(s)
	var v_req_pb: int = int(pv.get("v_req", 0))

	var sealed_el_name: String = _element_display_name(gd, sealed_el, l_prov)
	var seal_code: String = str(pv.get("code", ""))
	var seal_req_realm: int = min_realm if c.realm_index < min_realm else eff_tier
	var seal_reason: String = _localize_preview_reason(
		l_prov,
		gd,
		seal_code,
		str(pv.get("reason", "")),
		{
			"req_realm": seal_req_realm,
			"req_lv": req_lv,
			"v_req": v_req_pb,
			"min_r": min_r,
			"elem_name": sealed_el_name,
			"ink_req": ink_pb,
			"stones": c.linh_thach,
			"exhaustion_seasons": c.sealing_exhaustion_seasons,
		}
	)
	var stop_triggers_loc: Array = []
	for trig_raw in _SEALING_STOP_TRIGGERS:
		var td_trig: Dictionary = trig_raw as Dictionary
		stop_triggers_loc.append(_loc_t(l_prov, str(td_trig.get("key", "")), str(td_trig.get("fallback", ""))))

	var out := {
		"ok": bool(pv.get("ok", false)),
		"code": seal_code,
		"reason": seal_reason,
		"unlocked": realm_ok,
		"gates":
		{
			"realm_ok": realm_ok,
			"realm_current": c.realm_index,
			"realm_required": min_realm,
			"realm_label": _loc_t(
				l_prov,
				"ui.talisman.lock_seal_realm",
				"{realm} or higher",
				{"realm": _realm_display_name(gd, min_realm, l_prov)}
			),
			"skill_ok": cur_lv >= min_pb_lv,
			"skill_tier_ok": cur_lv >= req_lv,
			"skill_current": cur_lv,
			"skill_required": min_pb_lv,
			"skill_tier_required": req_lv,
			"pattern_any_ok": has_any_pb_pat,
			"pattern_tier_ok": _has_pb_pattern(c, eff_tier),
			"exhaustion_ok": c.sealing_exhaustion_seasons == 0,
			"exhaustion_seasons": c.sealing_exhaustion_seasons,
			"no_active_job": c.sealing_job == null,
		},
		"tier": eff_tier,
		"min_rarity": min_r,
		"sealed_art_id": art_id,
		"sealed_art_name": str(art_def.get("name", art_id)),
		"sealed_element": sealed_el,
		"sealed_element_name": sealed_el_name,
		"pattern_id": str(pv.get("pattern_id", "")),
		"seasons": seasons_req,
		"ink": ink_pb,
		"v_req": v_req_pb,
		"v_struct": int(pv.get("v_struct", 0)),
		"v_cat": int(pv.get("v_cat", 0)),
		"v_cat_req": maxi(1, int(ceil(0.20 * float(v_req_pb) - 1e-6))) if sealed_el != "" else 0,
		"surplus_lt": int(pv.get("surplus", 0)),
		"materials": picked_mats,
		"catalyst": picked_cat,
		"smart_default_used": not bool(co.explicit),
		"origin_market": str(pv.get("origin_market", "")),
		"origin_markets": origin_markets,
		"origin_split_warn": origin_markets.size() >= 2,
		"r4_shelf_cap_warn": min_r >= 4,
		"focus_low_warn": float(fy.remaining) + 1e-6 < Talismans.FOCUS_TIME_REQUIRED,
		"focus_yield_pct": int(fy.pct),
		"success_pct": float(pv.get("success_pct", 0.0)),
		"p_draw": float(pv.get("p_draw", 0.0)),
		"success_breakdown":
		(
			(pv.get("success_breakdown", null) as Breakdown).to_dict()
			if pv.get("success_breakdown", null) is Breakdown
			else {}
		),
		"c_pb": float(spec_own.get("c_pb", 3.0)),
		"m_pb": float(spec_own.get("M_pb", 45.0)),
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
		"age_after": c.age + float(seasons_req) / 4.0,
		"lifespan_before": life_total,
		"lifespan_after": life_total,
		"ends_year": s.year + int(floor(float(s.season_index() + seasons_req) / 4.0)),
		"gap_risk_table": gap_rows,
		"stop_triggers": stop_triggers_loc,
		"whitelisted_arts": whitelisted,
		"excluded_arts": Array(arts_part.excluded),
		"warnings": Array(pv.get("warnings", [])).duplicate(true),
	}
	s.cache_put(cache_slot, {"key": key, "data": out})
	return out.duplicate(true)


## Pure-peek active Phù Bảo sealing job snapshot (`null` when idle, or enriched 8-field Dict).
## Deep-copied; leaves `to_dict()` and `rng.state` byte-identical.
static func sealing_job(s: Object) -> Variant:
	if s == null or s.player == null or not (s.player.sealing_job is Dictionary):
		return null
	var raw: Dictionary = (s.player.sealing_job as Dictionary).duplicate(true)
	var gd: GameData = s.gd
	var db: WorldDB = s.db
	var tier: int = int(raw.get("tier", 2))
	var cfg_total: int = 0
	if s.get("talismans") != null and s.talismans.has_method(&"phu_bao_seasons_for"):
		cfg_total = int(s.talismans.phu_bao_seasons_for(tier))
	elif gd != null and gd.registry != null and gd.registry.has_file(Talismans.CONFIG_FILE):
		var pb_cfg: Dictionary = Dictionary(gd.file(Talismans.CONFIG_FILE).get("phu_bao", {}))
		var s_arr: Array = Array(pb_cfg.get("seasons", [2, 3, 4]))
		if not s_arr.is_empty():
			var min_r: int = int(pb_cfg.get("min_realm", 2))
			cfg_total = maxi(1, int(s_arr[clampi(tier - min_r, 0, s_arr.size() - 1)]))
	var has_rem: bool = raw.has("seasons_remaining")
	var raw_rem: int = maxi(0, int(raw.get("seasons_remaining", 0))) if has_rem else 0
	var total_s: int = 0
	if cfg_total > 0:
		if has_rem:
			total_s = maxi(cfg_total, raw_rem)
		elif raw.has("seasons_total"):
			total_s = maxi(1, int(raw.get("seasons_total", cfg_total)))
		else:
			total_s = cfg_total
	else:
		total_s = maxi(1, int(raw.get("seasons_total", maxi(2, raw_rem if has_rem else 2))))
	var pending_res: bool = bool(raw.get("pending_resolution", false))
	var rem_s: int = 0
	var done_s: int = 0
	if has_rem:
		rem_s = clampi(raw_rem, 0, total_s)
		done_s = maxi(0, total_s - rem_s)
	else:
		done_s = clampi(int(raw.get("seasons_done", 0)), 0, total_s)
		rem_s = maxi(0, total_s - done_s)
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
		item_details.append(
			{
				"id": iid,
				"name": str(rec.get("name", iid)),
				"qty": int(rec.get("qty", 1)),
				"rarity": ItemRarity.of(gd, rec) if (gd != null and not rec.is_empty()) else 1
			}
		)
	var multi_run: Dictionary = s._multi_run if s._multi_run is Dictionary else {}
	var multi_attached: bool = (not multi_run.is_empty()) and str(multi_run.get("kind", "")) == "seal_phu_bao"
	var unblocked: bool = str(s.pending_blocker().get("kind", "none")) == "none"
	(
		raw
		. merge(
			{
				"total_seasons": total_s,
				"elapsed_seasons": done_s,
				"current_season_num": mini(total_s, done_s + 1),
				"remaining_seasons": rem_s,
				"pending_resolution": pending_res,
				"sealed_art_name": art_name,
				"sealed_element_name": _element_display_name(gd, sealed_el, _loc_provider()),
				"reserved_item_details": item_details,
				"multi_attached": multi_attached,
				"paused": (not multi_attached) or bool(multi_run.get("paused", false)),
				"stop_latched": s._multi_stop_latched,
				"stop_reason": str(multi_run.get("stop_reason", "")),
				"can_continue": unblocked and (not pending_res) and rem_s > 0,
				"can_cancel": unblocked,
			},
			true
		)
	)
	return raw.duplicate(true)


## Pure-peek table of the 8 R2–R4 prerequisite crafting materials with live owned quantities
## and biome/market sourcing hints (`design/ux/talisman-screen.md §3.3`, AC-1).
static func talisman_material_hints(s: Object) -> Array:
	if s == null or s.gd == null:
		return []
	var key: Array = _talisman_cache_key(s)
	var hit: Variant = _cache_get(s, "talisman_material_hints", key)
	if hit != null:
		return hit as Array

	var gd: GameData = s.gd
	var l_prov: Object = _loc_provider()
	var owned_by_tpl: Dictionary = {}
	if s.db != null and s.player != null:
		for raw_it in s.db.items_of(s.player.id):
			if not (raw_it is Dictionary):
				continue
			var it: Dictionary = raw_it as Dictionary
			if str(it.get("kind", "")) != "material" or bool(it.get("reserved", false)) or bool(it.get("bound", false)):
				continue
			var tpl: String = str(it.get("template", ""))
			owned_by_tpl[tpl] = int(owned_by_tpl.get(tpl, 0)) + maxi(0, int(it.get("qty", 1)))

	var forbidden_note_s: String = _loc_t(
		l_prov,
		"ui.talisman.mat_source.forbidden_ore_note",
		"Raw Spirit-Stone Ore is always excluded from talisman crafting."
	)
	var out: Array = []
	for mid in _TALISMAN_MATERIAL_HINT_IDS:
		var mdef: Dictionary = gd.material(mid)
		var meta: Dictionary = Dictionary(_TALISMAN_MATERIAL_HINTS_META.get(mid, {}))
		var elem_s: String = str(mdef.get("element", ""))
		var rar: int = int(mdef.get("rarity", 2))
		var src_key: String = str(meta.get("po_key", "ui.talisman.mat_source." + mid))
		var src_fallback: String = str(meta.get("fallback", ""))
		(
			out
			. append(
				{
					"id": mid,
					"name": str(mdef.get("name", mid)),
					"rarity": rar,
					"element": elem_s,
					"element_name": _element_display_name(gd, elem_s, l_prov),
					"base_value": int(mdef.get("base_value", 0)),
					"resource_kind": str(mdef.get("resource_kind", "")),
					"owned_qty": int(owned_by_tpl.get(mid, 0)),
					"eligible_tiers": Array(meta.get("eligible_tiers", [])).duplicate(),
					"sourcing_hint": _loc_t(l_prov, src_key, src_fallback),
					"r4_shelf_excluded": rar >= 4,
					"forbidden_note": forbidden_note_s,
				}
			)
		)
	s.cache_put("talisman_material_hints", {"key": key, "data": out})
	return out.duplicate(true)


## Pure-peek snapshot of the player's combat talisman pouch, Phù Bảo slot, held fight-prep and
## utility slips, and active transient toggles (`design/ux/talisman-screen.md §3.6`, AC-1).
static func talisman_pouch(s: Object, prep_choices_fn: Callable = Callable()) -> Dictionary:
	if s == null or s.player == null or s.gd == null or s.db == null:
		return {}
	var key: Array = _talisman_cache_key(s)
	var hit: Variant = _cache_get(s, "talisman_pouch", key)
	if hit != null:
		return hit as Dictionary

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
		var tdef: Dictionary = Talismans.def_of(gd, tpl)
		var qty: int = Talismans.owned_talisman_qty(db, c.id, tpl, int(st.get("tier", 0)))
		(
			st
			. merge(
				{
					"name": str(tdef.get("name", tpl)),
					"owned_qty": qty,
					"uses_per_fight": mini(qty, stock_cap),
					"category": str(tdef.get("category", "slotted_combat")),
					"element": str(tdef.get("element", "")),
					"icon_path": _QCommon.item_icon({"kind": "talisman", "template": tpl}, icon_cache),
				},
				true
			)
		)
		slotted_combat.append(st)

	var pb_out: Dictionary = {}
	var run_pb_charges: int = 0
	if c.slotted_phu_bao is Dictionary and not c.slotted_phu_bao.is_empty():
		var pb_id: String = str(c.slotted_phu_bao.get("item_id", ""))
		var pb_rec: Dictionary = db.get_record("items", pb_id) if pb_id != "" else {}
		if not pb_rec.is_empty():
			run_pb_charges = int(pb_rec.get("charges", 0))
			var armed: bool = bool(s._fight_prep_talismans.get("phu_bao_armed", false))
			var spec: Dictionary = Talismans.compile_phu_bao_spec(pb_rec, c, sh, gd, {"phu_bao_armed": armed})
			var pb_tier: int = int(pb_rec.get("tier", 2))
			pb_out = {
				"item_id": pb_id,
				"name": str(
					pb_rec.get("name", _loc_t(_loc_provider(), "ui.talisman.phu_bao_default_name", "Phù Bảo"))
				),
				"tier": pb_tier,
				"charges": run_pb_charges,
				"max_charges": int(pb_rec.get("max_charges", 3)),
				"sealed_art_id": str(pb_rec.get("sealed_art_id", "")),
				"sealed_element": str(pb_rec.get("sealed_element", "")),
				"gap": maxi(0, pb_tier - c.realm_index),
				"windup_s": float(spec.get("windup_ms", 0)) / 1000.0,
				"qi_share_pct": float(spec.get("qi_share", 0.0)) * 100.0,
				"blood_ratio_pct": float(spec.get("blood_ratio", 0.50)) * 100.0,
				"blind_auto_arm": bool(pb_rec.get("blind_auto_arm", true)),
				"safety_latch_armed": armed,
				"guard_spec": Array(c.slotted_phu_bao.get("guard_spec", [])).duplicate(true),
				"icon_path": _QCommon.item_icon(pb_rec, icon_cache),
			}

	var held_prep: Array = []
	var held_util: Array = []
	var r_cnt_fp: int = maxi(1, gd.realms().size())
	for raw_d in Array(gd.file(Talismans.CONFIG_FILE).get("talismans", [])):
		if not (raw_d is Dictionary):
			continue
		var d: Dictionary = raw_d as Dictionary
		var tid: String = str(d.get("id", ""))
		var cat: String = str(d.get("category", ""))
		if cat == "fight_prep":
			for t_idx in range(r_cnt_fp):
				var q: int = Talismans.owned_talisman_qty(db, c.id, tid, t_idx)
				if q > 0:
					held_prep.append(
						{
							"template": tid,
							"name": str(d.get("name", tid)),
							"use": str(d.get("use", "")),
							"tier": t_idx,
							"qty": q
						}
					)
		elif cat in ["world_utility", "breakthrough"]:
			var qu: int = Talismans.owned_talisman_qty(db, c.id, tid)
			if qu > 0:
				held_util.append(
					{
						"template": tid,
						"name": str(d.get("name", tid)),
						"category": cat,
						"use": str(d.get("use", "")),
						"qty": qu
					}
				)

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
		"dao_prep_choices":
		prep_choices_fn.call(s, "foreseen") if prep_choices_fn.is_valid() else {"situation": "foreseen", "choices": []},
		"utility_toggles":
		{
			"breakthrough_override": s._breakthrough_pha_canh_override,
			"event": s._event_talisman_toggles.duplicate(true),
			"travel": s._travel_talisman_toggles.duplicate(true)
		},
		"has_slotted_shield_ward": s._player_has_slotted_shield_ward(),
	}
	s.cache_put("talisman_pouch", {"key": key, "data": out})
	return out.duplicate(true)
