class_name ItemCard
extends RefCounted
## Pure read-only PoE2-style structured item card builder for every item kind
## (artifacts, rolled or named, sets, công pháp, formation manuals, pills, herbs,
## treasures, talismans, materials).
##
## Architecture: ADR-0006 (zero UI / Node / scene references; returns JSON-safe
## deep-copied Dictionaries), ADR-0012 (reads exclusively via [GameData]).
##
## Usage:
## [codeblock]
## var card: Dictionary = ItemCard.build(gd, item, {
##     "linh_can": c.linh_can,
##     "equipped": true,
##     "slot": "weapon",
##     "equipped_named_ids": ["bt-jade-vessel", "bt-pavilion-frost-seal"],
##     "value": items.value_of(item),
## })
## [/codeblock]

const _SCOPE_TOKENS := {
	"kim": "Metal",
	"moc": "Wood",
	"thuy": "Water",
	"hoa": "Fire",
	"tho": "Earth",
	"bang": "Ice",
	"loi": "Lightning",
	"phong": "Wind",
	"quang": "Light",
	"am": "Shadow",
	"hon_don": "Chaos",
	"huyet": "Blood",
	"hu_khong": "Void",
	"sword": "Sword",
	"seal": "Seal",
	"physical": "Physical",
	"phys": "Physical",
	"fire": "Fire",
	"cold": "Cold",
	"lightning": "Lightning",
	"force": "Force",
	"soul": "Soul",
	"over_time": "Over Time",
	"debuff": "Debuff",
	"buff": "Buff",
	"curse": "Curse",
	"companion": "Companion",
	"talisman": "Talisman",
	"ward": "Ward",
	"body": "Body",
	"artifact": "Artifact",
	"art": "Art",
	"bow": "Bow",
	"chaos": "Chaos",
	"escape": "Escape",
	"palm": "Palm",
	"poison": "Poison",
	"quick": "Quick",
	"slow": "Slow",
	"song": "Song",
}
const _RARITY_FALLBACK := {1: "Phàm", 2: "Hạ", 3: "Trung", 4: "Thượng", 5: "Cực", 6: "Thánh"}
const _KIND_LABELS_FALLBACK := {
	"artifact": "Pháp bảo",
	"cong_phap": "Công pháp",
	"diagram_manual": "Trận đồ",
	"artifact_blueprint": "Đồ phổ",
	"pill": "Đan dược",
	"treasure": "Bảo vật",
	"talisman": "Phù lục",
	"talisman_pattern": "Phù văn",
	"storage": "Túi trữ vật",
	"beast_egg": "Trứng Linh Thú",
	"insect_brood": "Trùng Noãn",
	"herb": "Linh thảo",
	"material": "Tài liệu",
}
const _SLOT_LABELS := {
	"weapon": "Weapon",
	"armour": "Armour",
	"ring": "Ring",
	"necklace": "Necklace",
	"extra": "Extra",
	"unslotted": "Unslotted"
}
const _PAYLOAD_LABELS := {
	"all": "All",
	"phys": "Physical",
	"physical": "Physical",
	"force": "Force",
	"fire": "Fire",
	"cold": "Cold",
	"lightning": "Lightning",
	"soul": "Soul"
}


## Translates a modifier scope token array (e.g. ["kim", "debuff"] or ["sword"])
## into a readable label such as "Metal Debuff" or "Sword".
static func scope_label(gd: GameData, scope: Array) -> String:
	if scope.is_empty():
		return ""
	var parts: PackedStringArray = []
	for raw in scope:
		var tok: String = str(raw).strip_edges()
		if tok == "":
			continue
		if _SCOPE_TOKENS.has(tok):
			parts.append(str(_SCOPE_TOKENS[tok]))
			continue
		var resolved: String = ""
		if gd != null:
			var el: Dictionary = gd.element(tok)
			if el.is_empty():
				el = gd.variant(tok)
			if not el.is_empty():
				resolved = str(el.get("name_en", el.get("name", "")))
		parts.append(resolved if resolved != "" else tok.replace("_", " ").capitalize())
	return " ".join(parts)


## Formats a stat modifier with optional readable scope suffix, e.g.
## "+18% attack (Sword)" or "+10% stack effect (Metal Debuff)".
static func format_scoped_mod(gd: GameData, stat: String, value: float, scope: Array) -> String:
	var base_text: String = gd.format_mod(stat, value) if gd != null else ("%+.1f %s" % [value, stat])
	var sc: String = scope_label(gd, scope)
	return "%s (%s)" % [base_text, sc] if sc != "" else base_text


static func _prop(
	out: Array, label: String, value: String, detail: String = "", tone: String = "", flag_key: String = ""
) -> void:
	var row := {"label": label, "value": value, "detail": detail, "tone": tone}
	if flag_key != "":
		row[flag_key] = true
	out.append(row)


static func _hero(out: Array, label: String, value: String, detail: String) -> void:
	out.append({"label": label, "value": value, "detail": detail})


static func _mod(out: Array, text: String, scope_lbl: String, range_txt: String, src: String) -> void:
	out.append({"text": text, "scope_label": scope_lbl, "range_text": range_txt, "source": src})


static func _grant(
	out: Array, gkind: String, gid: String, gname: String, gmeta: String, grule: String, common: bool, icon: String = ""
) -> void:
	out.append({"kind": gkind, "id": gid, "name": gname, "meta": gmeta, "rule": grule, "common": common, "icon": icon})


static func _append_effects(gd: GameData, raw_effs: Array, out: Array) -> void:
	for raw_ef in raw_effs:
		var resolved: Dictionary = _resolve_effect(gd, raw_ef)
		if not resolved.is_empty():
			out.append(resolved)


## Builds a structured, JSON-safe deep-copied item card Dictionary for any item record.
## Optional [param ctx] keys: linh_can, equipped, slot, unslotted, known, nurtured_years,
## equipped_named_ids (Array or Dictionary), compare_against (item Dict), compare_slot, value,
## icon (res:// item artwork path), art_icon_fn (Callable(art_id: String) -> String).
## Optional [param display_cfg] allows UI callers to supply presentation label overrides
## (`rarity_words`, `inventory.kind_order`); falls back to built-in tables when omitted.
static func build(gd: GameData, item: Dictionary, ctx: Dictionary = {}, display_cfg: Dictionary = {}) -> Dictionary:
	if gd == null or item.is_empty():
		return {
			"kind": str(item.get("kind", "")),
			"header": {},
			"flags": [],
			"compare": {},
			"properties": [],
			"modifiers": [],
			"granted": [],
			"effects": [],
			"set": {},
			"notes": [],
			"footer": {},
			"effect_audit": {},
			"not_run_effects": [],
			"lore_only_effects": [],
			"has_not_run_effects": false,
		}

	var kind: String = str(item.get("kind", ""))
	var rarity: int = ItemRarity.of(gd, item)
	var rarity_word: String = _rarity_word(rarity, display_cfg)
	var kind_label: String = _kind_label(kind, display_cfg)
	var elem: String = str(item.get("element", ""))
	var elem_name: String = gd.element_label(elem) if elem != "" else ""
	var named_id: String = str(item.get("named", ""))
	var tech_id: String = ""
	var blueprint_id: String = ""
	var named_tpl: Dictionary = gd.named_item(named_id) if named_id != "" else {}
	var is_unique: bool = _is_unique(gd, item, named_id, named_tpl)
	var is_bound: bool = bool(item.get("bound", false))
	var val: int = int(ctx.get("value", _compute_value(gd, item)))
	var qty: int = int(item.get("qty", 1))
	var equipped: bool = bool(ctx.get("equipped", false))
	var slot: String = str(ctx.get("slot", ""))
	var unslotted: bool = bool(ctx.get("unslotted", false)) or slot == "unslotted"
	if unslotted:
		slot = "unslotted"
	var nurtured_years: int = int(ctx.get("nurtured_years", 0))
	var known: bool = bool(ctx.get("known", false))
	var icon_path: String = str(ctx.get("icon", ""))
	var art_icon_fn: Variant = ctx.get("art_icon_fn")

	var base_name: String = ""
	var grade_name: String = ""
	var tier_name: String = ""
	var roles: Array = []
	var subtitle: String = ""
	var hero_stats: Array = []
	var footer_left: String = kind_label
	var properties: Array = []
	var modifiers: Array = []
	var granted: Array = []
	var effects: Array = []
	var set_info: Dictionary = {}
	var notes: Array = []
	var compare: Dictionary = {}

	match kind:
		"artifact":
			var base_id: String = str(item.get("base", ""))
			var base: Dictionary = gd.artifact_base(base_id)
			base_name = str(base.get("name", base_id))
			grade_name = str(gd.artifact_grade(int(item.get("grade", 0))).get("name", ""))
			tier_name = str(gd.artifact_tier(int(item.get("tier", 0))).get("name", ""))
			for r in EquipSlots.roles(gd, item):
				roles.append(str(r))
			var sub_parts: PackedStringArray = []
			if grade_name != "" and tier_name != "":
				sub_parts.append("%s %s" % [grade_name, tier_name])
			elif grade_name != "" or tier_name != "":
				sub_parts.append(grade_name if grade_name != "" else tier_name)
			if base_name != "":
				sub_parts.append(base_name)
			subtitle = " · ".join(sub_parts)
			if named_id != "":
				set_info = _build_set_info(gd, named_id, ctx.get("equipped_named_ids", []))
			var root_match: bool = _root_matches(ctx.get("linh_can"), elem)
			var match_pct: int = int(roundf(float(gd.artifacts_file().get("element_match_bonus_pct", 15.0))))
			var local_atk_pct: float = ItemStats.total(item, "artifact_attack_pct")
			var local_def_pct: float = ItemStats.total(item, "artifact_defense_pct")
			var atk: float = float(item.get("attack", 0.0))
			var dfn: float = float(item.get("defense", 0.0))
			if atk > 0.0 or roles.has("weapon"):
				var dmg_type: String = str(base.get("damage_type", "Physical"))
				var hero_atk_parts: PackedStringArray = [dmg_type]
				var atk_det_parts: PackedStringArray = [dmg_type]
				if not is_zero_approx(local_atk_pct):
					var loc_txt: String = "%s%% local" % _signed_num(local_atk_pct)
					hero_atk_parts.append(loc_txt)
					atk_det_parts.append(loc_txt)
				if root_match:
					atk_det_parts.append("+%d%% root match" % match_pct)
				_hero(hero_stats, "ATK", _fmt_num(atk), " · ".join(hero_atk_parts))
				_prop(
					properties,
					"Attack",
					"%.0f" % atk,
					" · ".join(atk_det_parts),
					"good" if (local_atk_pct > 0.0 or root_match) else "",
					"in_hero"
				)
			if dfn > 0.0 or roles.has("body_gear") or roles.has("ward_gear"):
				var def_det: String = "Body Shield & Block" if roles.has("body_gear") else "Ward & Efficiency"
				if not is_zero_approx(local_def_pct):
					def_det += " · %s%% local" % _signed_num(local_def_pct)
				_hero(hero_stats, "DEF", _fmt_num(dfn), def_det)
				_prop(properties, "Defense", "%.0f" % dfn, def_det, "good" if local_def_pct > 0.0 else "", "in_hero")
			if elem != "":
				_prop(
					properties,
					"Element",
					elem_name,
					("+%d%% root match" % match_pct) if root_match else "",
					"good" if root_match else ""
				)
			var fit_labels: PackedStringArray = []
			for sl in EquipSlots.base_slot_names(gd) + [EquipSlots.EXTRA]:
				var sl_s: String = str(sl)
				if EquipSlots.fits(gd, item, sl_s):
					fit_labels.append(_slot_label(sl_s))
			if not fit_labels.is_empty():
				footer_left = " · ".join(fit_labels)
				_prop(properties, "Fits", ", ".join(fit_labels), "", "", "in_footer")
			if nurtured_years > 0:
				var p3: Dictionary = gd.capability(3).get("params", {})
				var n_pct: float = minf(
					float(nurtured_years) * float(p3.get("per_year_pct", 0.0)), float(p3.get("max_pct", 0.0))
				)
				_prop(
					properties,
					"Nurtured",
					"%d years" % nurtured_years,
					("+%s%% power" % _fmt_num(n_pct)) if n_pct > 0.0 else "",
					"nurture"
				)
			modifiers = _build_artifact_modifiers(gd, item, named_tpl)
			granted = _build_artifact_granted(gd, item, named_id, named_tpl, base_id, roles, art_icon_fn)
			if named_id != "":
				var raw_effs: Array = Array(named_tpl.get("effects", []))
				_append_effects(gd, raw_effs if not raw_effs.is_empty() else Array(item.get("effects", [])), effects)
			var cmp_raw: Variant = ctx.get("compare_against")
			if (
				cmp_raw is Dictionary
				and not (cmp_raw as Dictionary).is_empty()
				and str((cmp_raw as Dictionary).get("kind", "")) == "artifact"
			):
				compare = _build_compare(gd, item, cmp_raw as Dictionary, str(ctx.get("compare_slot", "")), ctx)
			if named_id == "" and Array(item.get("affixes", [])).is_empty():
				notes.append("No affixes (%s)" % (grade_name if grade_name != "" else rarity_word))

		"cong_phap":
			var tier_rec: Dictionary = gd.cong_phap_tier(int(item.get("tier", 0)))
			tier_name = str(item.get("tier_name", tier_rec.get("name", "")))
			var t_kind: String = str(item.get("tech_kind", "main"))
			tech_id = str(item.get("tech_id", ""))
			var tpl: Dictionary = gd.tech_template(tech_id) if tech_id != "" else {}
			subtitle = "%s · %s" % [tier_name, t_kind] if tier_name != "" else t_kind
			var mr_id: String = str(tier_rec.get("max_realm", ""))
			var mr_idx: int = gd.realm_index(mr_id) if mr_id != "" else -1
			var max_realm_name: String = str(gd.realm(mr_idx).get("name", mr_id)) if mr_idx >= 0 else ""
			var layers: int = int(item.get("layers", tier_rec.get("layers", 0)))
			_hero(hero_stats, "Layers", str(layers), max_realm_name)
			footer_left = "Technique Manual · Known" if known else "Technique Manual"
			_prop(properties, "Tier", tier_name)
			_prop(properties, "Kind", t_kind)
			_prop(properties, "Elements", _cong_phap_elements(gd, item, t_kind))
			_prop(
				properties,
				"Layers & Max Realm",
				"%d layers" % layers,
				("up to %s" % max_realm_name) if max_realm_name != "" else "",
				"",
				"in_hero"
			)
			var raw_bonuses: Variant = item.get("bonuses", [])
			if raw_bonuses is Array:
				for b in raw_bonuses as Array:
					if b is Dictionary:
						_mod(
							modifiers,
							format_scoped_mod(
								gd,
								str((b as Dictionary).get("stat", "")),
								float((b as Dictionary).get("value", 0.0)),
								[]
							),
							"",
							"",
							"bonus"
						)
			elif raw_bonuses is Dictionary:
				for bk in (raw_bonuses as Dictionary).keys():
					_mod(
						modifiers,
						format_scoped_mod(gd, str(bk), float((raw_bonuses as Dictionary)[bk]), []),
						"",
						"",
						"bonus"
					)
			var passives: Array = Array(item.get("passives", []))
			if passives.is_empty() and not tpl.is_empty():
				passives = Array(tpl.get("passives", []))
			for p in passives:
				if p is Dictionary:
					var pd: Dictionary = p as Dictionary
					var sc: Array = Array(pd.get("scope", []))
					_mod(
						modifiers,
						format_scoped_mod(gd, str(pd.get("key", pd.get("stat", ""))), float(pd.get("value", 0.0)), sc),
						scope_label(gd, sc),
						"",
						"passive"
					)
			var abilities: Array = Array(item.get("abilities", []))
			if abilities.is_empty() and not tpl.is_empty():
				abilities = Array(tpl.get("abilities", []))
			var lib_arts: Dictionary = gd.file("combat_library").get("arts", {})
			for ab in abilities:
				if ab is Dictionary:
					var abd: Dictionary = ab as Dictionary
					var aid: String = str(abd.get("ability_id", abd.get("id", "")))
					if aid == "":
						continue
					var lart: Dictionary = lib_arts.get(aid, {})
					var art_meta: String = _art_meta(lart)
					var meta_s: String = (
						("Layer %d · %s" % [int(abd.get("unlock_layer", 1)), art_meta])
						if art_meta != ""
						else ("Layer %d" % int(abd.get("unlock_layer", 1)))
					)
					_grant(
						granted,
						"art",
						aid,
						str(lart.get("name", aid)),
						meta_s,
						str(lart.get("rule", "")),
						str(lart.get("source", "")) == "part_common",
						_resolve_art_icon(art_icon_fn, aid)
					)
			var raw_teffs: Array = Array(item.get("effects", []))
			if raw_teffs.is_empty() and not tpl.is_empty():
				raw_teffs = Array(tpl.get("effects", []))
			if raw_teffs.is_empty() and tech_id != "":
				raw_teffs = Array(gd.file("combat_library").get("tech_effects", {}).get(tech_id, []))
			_append_effects(gd, raw_teffs, effects)

		"diagram_manual":
			var drec: Dictionary = Diagrams.record_of(gd, str(item.get("diagram_id", "")))
			grade_name = "Grade %d" % int(drec.get("grade", item.get("grade", 0)))
			subtitle = "%s · %s" % [kind_label, grade_name]
			var nodes_n: int = Array(drec.get("nodes", [])).size()
			_hero(hero_stats, "Nodes", str(nodes_n), grade_name)
			footer_left = "Formation Diagram · Known" if known else "Formation Diagram"
			_prop(properties, "Formation Grade", grade_name, str(drec.get("name_vi", "")))
			_prop(properties, "Nodes", "%d nodes" % nodes_n, "", "", "in_hero")
			_prop(properties, "Status", "Known" if known else "Unread", "", "info" if known else "")
			var idea: String = str(drec.get("idea", ""))
			if idea != "":
				notes.append(idea)

		"pill":
			var rec: Dictionary = gd.recipe(str(item.get("template", "")))
			var qual: int = int(item.get("quality", 0))
			grade_name = "phẩm %d" % qual
			subtitle = "%s · %s" % [kind_label, grade_name]
			_hero(hero_stats, "Quality", "Phẩm %d" % qual, "×%d" % qty)
			footer_left = "Qty ×%d" % qty
			_prop(properties, "Quality", grade_name, "", "", "in_hero")
			_prop(properties, "Qty", "x%d" % qty, "", "", "in_footer")
			var eff_summary: String = _pill_effect_summary(gd, rec)
			var tox: float = float(rec.get("toxicity", 0.0))
			_prop(properties, "Effect", eff_summary, ("đan độc +%s" % _fmt_num(tox)) if tox > 0.0 else "")
			var pdesc: String = str(rec.get("desc", ""))
			if pdesc != "" and pdesc != eff_summary:
				notes.append(pdesc)

		"herb":
			var h_id: String = str(item.get("template", ""))
			var htpl: Dictionary = gd.herb(h_id)
			var hels: Array = ItemFactory.herb_elements(htpl)
			if hels.is_empty() and elem != "":
				hels = [elem]
			var el_labels: PackedStringArray = []
			for e in hels:
				el_labels.append(gd.element_label(str(e)))
			var el_str: String = ", ".join(el_labels)
			var age: float = float(item.get("age", 0.0))
			var eq_v: float = ItemFactory.equivalents_at(gd, h_id, age)
			var mature_y: float = float(htpl.get("mature_years", 0.0))
			subtitle = "%s · %s" % [kind_label, el_str] if el_str != "" else kind_label
			_hero(hero_stats, "Equiv.", "E %.2f" % eq_v, "%.1f yrs" % age)
			footer_left = ("Qty ×%d" % qty) if qty > 1 else kind_label
			_prop(properties, "Element", el_str if el_str != "" else "None")
			_prop(
				properties,
				"Age",
				"%.1f years" % age,
				("mature at %s y" % _fmt_num(mature_y)) if mature_y > 0.0 else "",
				"good" if (mature_y > 0.0 and age >= mature_y) else ""
			)
			_prop(properties, "Equivalents", "E %.2f" % eq_v, "", "", "in_hero")

		"treasure":
			var tr_desc: String = str(gd.treasure(str(item.get("template", ""))).get("desc", ""))
			subtitle = "%s · %s" % [kind_label, rarity_word]
			_hero(hero_stats, "Rarity", rarity_word, "Rank %d" % rarity)
			footer_left = ("Qty ×%d" % qty) if qty > 1 else kind_label
			_prop(properties, "Rarity", "%s (rank %d)" % [rarity_word, rarity], "", "", "in_hero")
			if tr_desc != "":
				_prop(properties, "Effect", tr_desc)

		"talisman":
			if bool(item.get("is_phu_bao", false)) or str(item.get("template", "")) == "phu_bao":
				var sealed_art: String = str(item.get("sealed_art_id", ""))
				var art_def: Dictionary = gd.file("combat_library").get("arts", {}).get(sealed_art, {})
				var art_name: String = str(art_def.get("name", sealed_art))
				var ch: int = int(item.get("charges", 0))
				var max_ch: int = maxi(1, int(item.get("max_charges", 3)))
				var s_el: String = str(item.get("sealed_element", ""))
				var s_el_lbl: String = gd.element_label(s_el) if s_el != "" else ""
				var guard_str: String = str(item.get("default_guard", ""))
				tier_name = "Tier %d" % int(item.get("tier", 2))
				subtitle = "Phù Bảo · %s · %d/%d charges" % [tier_name, ch, max_ch]
				_hero(hero_stats, "Charges", "%d/%d" % [ch, max_ch], art_name if art_name != "" else tier_name)
				footer_left = "Phù Bảo · %d/%d" % [ch, max_ch]
				_prop(properties, "Charges", "%d/%d" % [ch, max_ch], "", "good" if ch > 0 else "warn", "in_hero")
				if art_name != "":
					var ameta: String = _art_meta(art_def)
					_prop(properties, "Sealed Art", art_name, ameta)
					_grant(
						granted,
						"art",
						sealed_art,
						art_name,
						ameta,
						str(art_def.get("rule", "")),
						str(art_def.get("source", "")) == "part_common",
						_resolve_art_icon(art_icon_fn, sealed_art)
					)
				if s_el_lbl != "":
					_prop(properties, "Element", s_el_lbl)
				if guard_str != "":
					_prop(properties, "Default Guard", guard_str)
				notes.append(
					"Phù Bảo sealing %s (%d/%d charges)." % [art_name if art_name != "" else "art", ch, max_ch]
				)
			else:
				var tal_def: Dictionary = Talismans.def_of(gd, str(item.get("template", "")))
				var tal_use: String = str(tal_def.get("use", "combat"))
				var tal_desc: String = str(tal_def.get("desc", ""))
				var usage_text: String = (
					"Auto-triggers when fleeing or hiding"
					if tal_use == "evade"
					else ("Auto-triggers on breakthrough" if tal_use == "breakthrough" else "Auto-triggers in combat")
				)
				subtitle = "%s · %s" % [kind_label, rarity_word]
				_hero(hero_stats, "Qty", "×%d" % qty, tal_use.capitalize())
				footer_left = "Qty ×%d" % qty
				_prop(properties, "Qty", "x%d" % qty, "", "", "in_footer")
				_prop(properties, "Usage", usage_text, tal_desc)
				var tstat: String = str(tal_def.get("stat", ""))
				if tstat != "":
					_mod(
						modifiers,
						format_scoped_mod(gd, tstat, float(tal_def.get("value", 0.0)), []),
						"",
						"",
						"talisman"
					)
				if tal_desc != "":
					notes.append(tal_desc)

		"artifact_blueprint":
			var bp_id: String = str(item.get("template", ""))
			blueprint_id = bp_id
			var bp_tpl: Dictionary = gd.named_item(bp_id) if bp_id != "" else {}
			var bp_grade: int = int(item.get("grade", bp_tpl.get("grade", 0)))
			grade_name = str(gd.artifact_grade(bp_grade).get("name", "Grade %d" % bp_grade))
			subtitle = "%s · %s" % [kind_label, grade_name]
			_hero(hero_stats, "Grade", grade_name, "Known" if known else "Unread")
			footer_left = "Blueprint · Known" if known else "Blueprint"
			_prop(properties, "Blueprint Grade", grade_name, "", "", "in_hero")
			if not bp_tpl.is_empty():
				_prop(properties, "Target Artifact", str(bp_tpl.get("name", bp_id)))
			_prop(properties, "Status", "Known" if known else "Unread", "", "info" if known else "")
			var bp_desc: String = str(bp_tpl.get("desc", ""))
			notes.append(bp_desc if bp_desc != "" else "Repeatable named artifact blueprint.")

		"talisman_pattern":
			var pat_id: String = str(item.get("template_id", item.get("template", "")))
			var pat_def: Dictionary = Talismans.def_of(gd, pat_id)
			var is_pb_pat: bool = bool(item.get("is_phu_bao_pattern", false))
			var tier_hint: int = int(item.get("tier_hint", item.get("tier", 1)))
			tier_name = "Tier %d" % tier_hint
			subtitle = "%s · %s" % [kind_label, tier_name]
			_hero(
				hero_stats,
				"Tier",
				"T%d" % tier_hint,
				"Phù Bảo Pattern" if is_pb_pat else ("Known" if known else "Unread")
			)
			footer_left = "Pattern · Known" if known else "Pattern"
			_prop(properties, "Pattern Tier", tier_name, "Phù Bảo" if is_pb_pat else "", "", "in_hero")
			_prop(properties, "Status", "Known" if known else "Unread", "", "info" if known else "")
			var pat_desc: String = str(pat_def.get("desc", ""))
			if pat_desc != "":
				notes.append(pat_desc)

		"storage":
			var cap: int = int(item.get("capacity", 0))
			subtitle = "%s · %s" % [kind_label, rarity_word]
			_hero(hero_stats, "Capacity", "+%d" % cap, rarity_word)
			footer_left = "Storage · +%d" % cap
			_prop(properties, "Capacity", "+%d slots" % cap, "", "good", "in_hero")
			_prop(properties, "Rarity", "%s (rank %d)" % [rarity_word, rarity])
			notes.append("Expands inventory carry capacity.")

		"beast_egg":
			var species_str: String = str(item.get("species", item.get("family_id", "")))
			var egg_realm: int = int(item.get("realm_index", 0))
			var egg_realm_name: String = (
				str(gd.realm(egg_realm).get("name", "Realm %d" % egg_realm))
				if not gd.realms().is_empty()
				else ("Realm %d" % egg_realm)
			)
			subtitle = "%s · %s" % [kind_label, elem_name if elem_name != "" else rarity_word]
			_hero(hero_stats, "Realm", egg_realm_name, elem_name if elem_name != "" else rarity_word)
			if species_str != "":
				_prop(properties, "Species", species_str)
			if elem != "":
				_prop(properties, "Element", elem_name)
			_prop(properties, "Hatch Realm", egg_realm_name, "", "", "in_hero")
			notes.append("Hatches into a Spirit Beast companion (1 season).")

		"insect_brood":
			var sp_id: String = str(item.get("species_id", ""))
			var b_tier: int = int(item.get("tier", 0))
			var s_count: int = int(item.get("start_count", 20))
			var sdef: Dictionary = gd.file("creatures_linh_trung").get("species", {}).get(sp_id, {})
			var sp_label: String = str(sdef.get("name_vi", sdef.get("name", sp_id)))
			tier_name = (
				str(gd.realm(b_tier).get("name", "Tier %d" % b_tier))
				if not gd.realms().is_empty()
				else ("Tier %d" % b_tier)
			)
			subtitle = "%s · %s" % [kind_label, elem_name if elem_name != "" else tier_name]
			_hero(hero_stats, "Colony", "×%d" % s_count, tier_name)
			if sp_label != "":
				_prop(properties, "Species", sp_label)
			_prop(properties, "Tier", tier_name, "", "", "in_hero")
			_prop(properties, "Starting Swarm", "%d" % s_count)
			if elem != "":
				_prop(properties, "Element", elem_name)
			notes.append("Establishes a Spirit Insect Colony (1 season).")

		"material":
			subtitle = "%s · %s" % [kind_label, elem_name if elem_name != "" else rarity_word]
			_hero(hero_stats, "Qty", "×%d" % qty, elem_name if elem_name != "" else rarity_word)
			footer_left = "Qty ×%d" % qty
			if elem != "":
				_prop(properties, "Element", elem_name)
			_prop(properties, "Qty", "x%d" % qty, "", "", "in_footer")

		_:
			subtitle = kind_label

	_prop(properties, "Value", "%d linh thạch" % val, "", "", "in_footer")

	var flags: Array = []
	if is_unique:
		flags.append({"label": "Unique", "tone": "unique"})
	if not set_info.is_empty():
		flags.append({"label": "Set Item", "tone": "info"})
	if is_bound:
		flags.append({"label": "Bound", "tone": "bound"})
	if unslotted:
		flags.append({"label": "Unslotted (adds nothing)", "tone": "warn"})
	elif equipped:
		var sl_lbl: String = _slot_label(slot)
		flags.append({"label": ("Equipped (%s)" % sl_lbl) if sl_lbl != "" else "Equipped", "tone": "equipped"})
	if nurtured_years > 0:
		flags.append({"label": "Nurtured (%d years)" % nurtured_years, "tone": "nurture"})
	if known and kind in ["cong_phap", "diagram_manual", "artifact_blueprint", "talisman_pattern"]:
		flags.append({"label": "Known", "tone": "info"})

	var header := {
		"name": str(item.get("name", "")),
		"subtitle": subtitle,
		"icon": icon_path,
		"hero_stats": hero_stats,
		"rarity": rarity,
		"rarity_word": rarity_word,
		"kind_label": kind_label,
		"base_name": base_name,
		"grade_name": grade_name,
		"tier_name": tier_name,
		"element": elem,
		"element_name": elem_name,
		"roles": roles,
		"unique": is_unique,
		"named": named_id,
		"tech_id": tech_id,
		"blueprint_id": blueprint_id,
		"template": str(item.get("template", "")),
		"bound": is_bound,
		"value": val,
		"qty": qty,
		"equipped": equipped,
		"slot": slot,
		"unslotted": unslotted,
	}
	var audit_src: Dictionary = (
		named_tpl
		if (Array(item.get("effects", [])).is_empty() and not named_tpl.is_empty() and not Array(named_tpl.get("effects", [])).is_empty())
		else item
	)
	var effect_audit: Dictionary = ItemFactory.audit_item_effects(gd, audit_src)
	var not_run_effects: Array = Array(effect_audit.get("not_run", [])).duplicate()
	var lore_only_effects: Array = Array(effect_audit.get("lore_only", [])).duplicate()
	return (
		{
			"kind": kind,
			"header": header,
			"flags": flags,
			"compare": compare,
			"properties": properties,
			"modifiers": modifiers,
			"granted": granted,
			"effects": effects,
			"set": set_info,
			"notes": notes,
			"footer": {"left": footer_left, "right": _format_stones(val)},
			"effect_audit": effect_audit,
			"not_run_effects": not_run_effects,
			"lore_only_effects": lore_only_effects,
			"has_not_run_effects": not not_run_effects.is_empty(),
		}
		. duplicate(true)
	)


# --- Internal helpers ---------------------------------------------------------------


static func _rarity_word(rarity: int, display_cfg: Dictionary = {}) -> String:
	var words_v: Variant = display_cfg.get("rarity_words", null)
	if words_v is Dictionary and (words_v as Dictionary).has(str(rarity)):
		return str((words_v as Dictionary)[str(rarity)])
	return str(_RARITY_FALLBACK.get(rarity, str(rarity)))


static func _kind_label(kind: String, display_cfg: Dictionary = {}) -> String:
	var inv_v: Variant = display_cfg.get("inventory", null)
	if inv_v is Dictionary:
		for pair in Array((inv_v as Dictionary).get("kind_order", [])):
			if pair is Array and (pair as Array).size() >= 2 and str((pair as Array)[0]) == kind:
				return str((pair as Array)[1])
	return str(_KIND_LABELS_FALLBACK.get(kind, kind.replace("_", " ").capitalize()))


static func _slot_label(slot: String) -> String:
	return "" if slot == "" else str(_SLOT_LABELS.get(slot, slot.replace("_", " ").capitalize()))


static func _is_unique(gd: GameData, item: Dictionary, named_id: String, named_tpl: Dictionary) -> bool:
	if bool(item.get("unique", false)):
		return true
	if named_id == "" or named_tpl.is_empty():
		return false
	if bool(named_tpl.get("unique", false)):
		return true
	var ncfg: Dictionary = gd.artifacts_file().get("named", {})
	return int(named_tpl.get("grade", 0)) + int(ncfg.get("rarity_offset", 1)) >= int(ncfg.get("unique_rarity_min", 5))


static func _compute_value(gd: GameData, item: Dictionary) -> int:
	match str(item.get("kind", "")):
		"herb":
			var tpl_id: String = str(item.get("template", ""))
			return maxi(
				1,
				int(
					roundf(
						(
							float(gd.herb(tpl_id).get("base_value", 1))
							* ItemFactory.equivalents_at(gd, tpl_id, float(item.get("age", 0.0)))
						)
					)
				)
			)
		"pill":
			return int(
				(
					float(gd.recipe(str(item.get("template", ""))).get("price", 1))
					* (1.0 + 0.5 * float(item.get("quality", 0)))
				)
			)
		_:
			return int(item.get("value", 1))


static func _root_matches(lc: Variant, elem: String) -> bool:
	if lc == null or elem == "":
		return false
	if lc is LinhCan:
		return (lc as LinhCan).has(elem)
	if lc is Dictionary:
		var d := lc as Dictionary
		return Dictionary(d.get("elements", {})).has(elem) or Dictionary(d.get("variants", {})).has(elem)
	return false


static func _build_artifact_modifiers(gd: GameData, item: Dictionary, named_tpl: Dictionary) -> Array:
	var out: Array = []
	var labels: Dictionary = gd.file("character_stat_labels").get("labels", {})
	var aff_defs: Array = Array(gd.artifacts_file().get("affixes", []))
	for raw_a in Array(item.get("affixes", [])):
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var stat: String = str(a.get("stat", ""))
		var sc: Array = Array(a.get("scope", []))
		_mod(
			out,
			format_scoped_mod(gd, stat, float(a.get("value", 0.0)), sc),
			scope_label(gd, sc),
			_affix_range_text(aff_defs, labels, str(a.get("id", "")), stat),
			"affix"
		)
	var raw_mods: Array = Array(item.get("modifiers", []))
	if raw_mods.is_empty() and not named_tpl.is_empty():
		raw_mods = Array(named_tpl.get("modifiers", []))
	for raw_m in raw_mods:
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		var sc: Array = Array(m.get("scope", []))
		_mod(
			out,
			format_scoped_mod(gd, str(m.get("key", m.get("stat", ""))), float(m.get("value", 0.0)), sc),
			scope_label(gd, sc),
			"",
			"named"
		)
	return out


static func _affix_range_text(aff_defs: Array, labels: Dictionary, aid: String, stat: String) -> String:
	var found: Dictionary = {}
	if aid != "":
		found = _find_by_id(aff_defs, aid)
	if found.is_empty():
		for d in aff_defs:
			if d is Dictionary and str((d as Dictionary).get("stat", "")) == stat:
				found = d as Dictionary
				break
	if found.is_empty() or not found.has("min") or not found.has("max"):
		return ""
	var unit: String = str(Dictionary(labels.get(stat, {})).get("unit", "flat"))
	var lo: String = _fmt_num(float(found.min))
	var hi: String = _fmt_num(float(found.max))
	return "[%s–%s%%]" % [lo, hi] if unit == "pct" else "[%s–%s]" % [lo, hi]


static func _first_non_empty(a: Array, b: Array, c: Array = []) -> Array:
	return a if not a.is_empty() else (b if not b.is_empty() else c)


static func _build_artifact_granted(
	gd: GameData,
	item: Dictionary,
	named_id: String,
	named_tpl: Dictionary,
	base_id: String,
	roles: Array,
	art_icon_fn: Variant = null
) -> Array:
	var out: Array = []
	var lib: Dictionary = gd.file("combat_library")
	var lib_arts: Dictionary = lib.get("arts", {})
	var lib_bases: Dictionary = lib.get("bases", {})
	if named_id != "":
		var lib_item: Dictionary = lib.get("items", {}).get(named_id, {})
		var has_authored: bool = false
		for a in _first_non_empty(
			Array(named_tpl.get("arts", [])), Array(item.get("arts", [])), Array(lib_item.get("arts", []))
		):
			has_authored = true
			var ad: Dictionary = a as Dictionary if a is Dictionary else {}
			var aid: String = str(ad.get("id", "")) if a is Dictionary else str(a)
			var lart: Dictionary = lib_arts.get(aid, {})
			var aname: String = str(ad.get("name", ""))
			var arule: String = str(ad.get("rule", ""))
			_grant(
				out,
				"art",
				aid,
				aname if aname != "" else str(lart.get("name", aid)),
				_art_meta(lart),
				arule if arule != "" else str(lart.get("rule", "")),
				false,
				_resolve_art_icon(art_icon_fn, aid)
			)
		var lib_wards: Array = Array(lib_item.get("wards", []))
		for w in _first_non_empty(Array(named_tpl.get("wards", [])), Array(item.get("wards", [])), lib_wards):
			has_authored = true
			var wd: Dictionary = w as Dictionary if w is Dictionary else {}
			var wid: String = str(wd.get("id", "")) if w is Dictionary else str(w)
			var lw: Dictionary = _find_by_id(lib_wards, wid)
			var wname: String = str(wd.get("name", ""))
			var wrule: String = str(wd.get("rule", ""))
			var wfmt: Dictionary = _format_ward_fields(Dictionary(lw.get("fields", {})))
			_grant(
				out,
				"ward",
				wid,
				wname if wname != "" else str(lw.get("name", wid)),
				str(wfmt.meta),
				wrule if wrule != "" else str(wfmt.rule),
				false
			)
		var lib_res: Array = Array(lib_item.get("reserve_arts", []))
		for r in _first_non_empty(
			Array(named_tpl.get("reserve_arts", [])), Array(item.get("reserve_arts", [])), lib_res
		):
			var rd: Dictionary = r as Dictionary if r is Dictionary else {}
			var rid: String = str(rd.get("id", "")) if r is Dictionary else str(r)
			var lr: Dictionary = _find_by_id(lib_res, rid)
			var rname: String = str(rd.get("name", ""))
			var rrule: String = str(rd.get("rule", ""))
			var res_val: float = (
				float(rd.get("reserve", lr.get("reserve", 0.0))) if r is Dictionary else float(lr.get("reserve", 0.0))
			)
			var rmeta: String = ("Reserves %s%% Qi" % _fmt_num(res_val * 100.0)) if res_val > 0.0 else ""
			_grant(
				out,
				"reserve_art",
				rid,
				rname if rname != "" else str(lr.get("name", rid)),
				rmeta,
				rrule if rrule != "" else str(lr.get("rule", "")),
				false
			)
		if not has_authored:
			_append_base_common_granted(lib_bases, lib_arts, base_id, roles, out, art_icon_fn)
		return out
	_append_base_common_granted(lib_bases, lib_arts, base_id, roles, out, art_icon_fn)
	return out


static func _append_base_common_granted(
	lib_bases: Dictionary, lib_arts: Dictionary, base_id: String, roles: Array, out: Array, art_icon_fn: Variant = null
) -> void:
	var b: Dictionary = lib_bases.get(base_id, {})
	if b.is_empty():
		return
	var broles: Array = Array(b.get("roles", roles))
	var common_art: String = str(b.get("common_art", ""))
	if broles.has("weapon") and common_art != "":
		var lart: Dictionary = lib_arts.get(common_art, {})
		_grant(
			out,
			"art",
			common_art,
			str(lart.get("name", common_art)),
			_art_meta(lart),
			str(lart.get("rule", "")),
			true,
			_resolve_art_icon(art_icon_fn, common_art)
		)
	var cw: Variant = b.get("common_ward")
	if cw is Dictionary and (broles.has("body_gear") or broles.has("ward_gear")):
		var cwd: Dictionary = cw as Dictionary
		var wfmt: Dictionary = _format_ward_fields(Dictionary(cwd.get("fields", {})))
		_grant(
			out,
			"ward",
			str(cwd.get("id", "")),
			str(cwd.get("name", cwd.get("id", ""))),
			str(wfmt.meta),
			str(wfmt.rule),
			true
		)


static func _resolve_art_icon(art_icon_fn: Variant, aid: String) -> String:
	return (
		str((art_icon_fn as Callable).call(aid))
		if (aid != "" and art_icon_fn is Callable and (art_icon_fn as Callable).is_valid())
		else ""
	)


static func _art_meta(lart: Dictionary) -> String:
	if lart.is_empty():
		return ""
	var parts: PackedStringArray = []
	if lart.has("cooldown") and float(lart.cooldown) > 0.0:
		parts.append("CD %.1fs" % float(lart.cooldown))
	if lart.has("cost_share") and float(lart.cost_share) > 0.0:
		parts.append("Cost %s%% Qi" % _fmt_num(float(lart.cost_share) * 100.0))
	return " · ".join(parts)


static func _format_ward_fields(fields: Dictionary) -> Dictionary:
	if fields.is_empty():
		return {"meta": "", "rule": ""}
	var model: String = str(fields.get("model", ""))
	var meta_parts: PackedStringArray = []
	match model:
		"drain":
			meta_parts.append("Drain ward")
			if float(fields.get("drain_base", 0.0)) > 0.0:
				meta_parts.append("Drain %s%%/s" % _fmt_num(float(fields.drain_base) * 100.0))
		"cast":
			meta_parts.append("Cast ward")
			if float(fields.get("cooldown", 0.0)) > 0.0:
				meta_parts.append("CD %.1fs" % float(fields.cooldown))
			if float(fields.get("up", 0.0)) > 0.0:
				meta_parts.append("Up %.1fs" % float(fields.up))
			if float(fields.get("cost", 0.0)) > 0.0:
				meta_parts.append("Cost %s%% Qi" % _fmt_num(float(fields.cost) * 100.0))
		"per_hit":
			meta_parts.append("Per-hit ward")
			if float(fields.get("cost", 0.0)) > 0.0:
				meta_parts.append("Cost %s%% Qi" % _fmt_num(float(fields.cost) * 100.0))
		_:
			if model != "":
				meta_parts.append("%s ward" % model.capitalize())
	var rule_parts: PackedStringArray = []
	var payload: Dictionary = Dictionary(fields.get("payload", {}))
	var pay_items: PackedStringArray = []
	for k in payload:
		pay_items.append("%s %s" % [str(_PAYLOAD_LABELS.get(str(k), str(k).capitalize())), _fmt_num(float(payload[k]))])
	if not pay_items.is_empty():
		rule_parts.append("Absorbs " + ", ".join(pay_items))
	if float(fields.get("shield", 0.0)) > 0.0:
		rule_parts.append("Shield %s%%" % _fmt_num(float(fields.shield) * 100.0))
	return {"meta": " · ".join(meta_parts), "rule": " · ".join(rule_parts)}


static func _resolve_effect(gd: GameData, raw: Variant) -> Dictionary:
	var ef_lib: Dictionary = gd.file("combat_effects").get("effects", {})
	var d: Dictionary = raw as Dictionary if raw is Dictionary else {}
	var ename: String = str(d.get("name", "")) if raw is Dictionary else str(raw).strip_edges()
	var erule: String = str(d.get("rule", "")) if raw is Dictionary else ""
	var ecloses: String = str(d.get("closes", "")) if raw is Dictionary else ""
	if ename == "":
		return {}
	if erule == "":
		var rec: Dictionary = _lookup_effect_lib(ef_lib, ename)
		if not rec.is_empty():
			erule = str(rec.get("rule", ""))
			if ecloses == "":
				ecloses = str(rec.get("closes", ""))
	return {"name": ename, "rule": erule, "closes": ecloses}


static func _lookup_effect_lib(ef_lib: Dictionary, ename: String) -> Dictionary:
	if ef_lib.has(ename) and ef_lib[ename] is Dictionary:
		return ef_lib[ename] as Dictionary
	var short_name: String = ename.split(" (")[0].strip_edges()
	if short_name != "" and ef_lib.has(short_name) and ef_lib[short_name] is Dictionary:
		return ef_lib[short_name] as Dictionary
	return {}


static func _build_set_info(gd: GameData, named_id: String, equipped_named: Variant) -> Dictionary:
	var found: Dictionary = ItemSets.set_def(gd, ItemSets.set_of(gd, named_id))
	if found.is_empty():
		return {}
	var worn_map: Dictionary = {}
	if equipped_named is Dictionary:
		for k in equipped_named as Dictionary:
			if bool((equipped_named as Dictionary)[k]):
				worn_map[str(k)] = true
	elif equipped_named is Array:
		for k in equipped_named as Array:
			var ks: String = str(k)
			if ks != "":
				worn_map[ks] = true
	var pieces_out: Array = []
	var worn_count: int = 0
	for raw_pid in Array(found.get("pieces", [])):
		var pid: String = str(raw_pid)
		var is_worn: bool = worn_map.has(pid)
		if is_worn:
			worn_count += 1
		pieces_out.append({"id": pid, "name": str(gd.named_item(pid).get("name", pid)), "worn": is_worn})
	var bonuses_out: Array = []
	var ef_lib: Dictionary = gd.file("combat_effects").get("effects", {})
	for raw_b in Array(found.get("bonuses", [])):
		if not (raw_b is Dictionary):
			continue
		var b: Dictionary = raw_b as Dictionary
		var req_p: int = int(b.get("pieces", 2))
		var lines: Array = []
		for raw_m in Array(b.get("modifiers", [])):
			if raw_m is Dictionary:
				var m: Dictionary = raw_m as Dictionary
				lines.append(
					format_scoped_mod(
						gd, str(m.get("key", m.get("stat", ""))), float(m.get("value", 0.0)), Array(m.get("scope", []))
					)
				)
		var ef_name: String = str(b.get("effect", ""))
		var ef_rule: String = str(_lookup_effect_lib(ef_lib, ef_name).get("rule", "")) if ef_name != "" else ""
		bonuses_out.append(
			{
				"pieces": req_p,
				"active": worn_count >= req_p,
				"lines": lines,
				"effect_name": ef_name,
				"effect_rule": ef_rule
			}
		)
	return {
		"id": str(found.get("id", "")),
		"name": str(found.get("name", "")),
		"worn": worn_count,
		"total": pieces_out.size(),
		"pieces": pieces_out,
		"bonuses": bonuses_out,
		"story": str(found.get("story", ""))
	}


static func _build_compare(
	gd: GameData, mine: Dictionary, other: Dictionary, against_slot: String, ctx: Dictionary = {}
) -> Dictionary:
	var my_atk: float = float(mine.get("attack", 0.0))
	var eq_atk: float = float(other.get("attack", 0.0))
	var my_def: float = float(mine.get("defense", 0.0))
	var eq_def: float = float(other.get("defense", 0.0))
	var my_mods: float = float(_modifier_count(gd, mine))
	var eq_mods: float = float(_modifier_count(gd, other))
	var sess_opt: GameSession = ctx.get("session", null) as GameSession
	var has_build_ctx: bool = (
		not ctx.is_empty()
		and (
			sess_opt != null
			or ctx.get("player", null) is Character
			or ctx.get("active_art_tags", null) is Array
			or ctx.has("delta_power")
			or ctx.get("build_delta", null) is Dictionary
		)
	)
	if not has_build_ctx:
		return {
			"against_name": str(other.get("name", "")),
			"against_slot": against_slot,
			"against_rarity": ItemRarity.of(gd, other),
			"rows":
			[
				{"label": "ATK", "mine": my_atk, "equipped": eq_atk, "delta": my_atk - eq_atk, "unit": "flat"},
				{"label": "DEF", "mine": my_def, "equipped": eq_def, "delta": my_def - eq_def, "unit": "flat"},
				{"label": "Modifiers", "mine": my_mods, "equipped": eq_mods, "delta": my_mods - eq_mods, "unit": "count"},
			],
		}
	var player_c: Character = ctx.get("player", null) as Character
	if player_c == null and sess_opt != null:
		player_c = sess_opt.player
	var db_opt: WorldDB = ctx.get("db", null) as WorldDB
	if db_opt == null and sess_opt != null:
		db_opt = sess_opt.db
	var tree_opt: DaoDoTree = ctx.get("tree", null) as DaoDoTree
	if tree_opt == null and sess_opt != null:
		tree_opt = sess_opt.tree
	var sheet_opt: StatSheet = ctx.get("sheet", null) as StatSheet
	if sheet_opt == null and sess_opt != null:
		sheet_opt = sess_opt.sheet()
	var art_tag_sets: Array = _resolve_active_art_tag_sets(gd, player_c, db_opt, sheet_opt, ctx)
	var my_match: Dictionary = _count_matching_mods(gd, mine, art_tag_sets)
	var eq_match: Dictionary = _count_matching_mods(gd, other, art_tag_sets)
	var my_matching: float = float(my_match.matching_mods)
	var eq_matching: float = float(eq_match.matching_mods)
	var pwr: Dictionary = _compare_power_delta(
		gd, mine, other, against_slot, player_c, db_opt, tree_opt, sheet_opt, ctx
	)
	var before_pwr: float = float(pwr.before_power)
	var after_pwr: float = float(pwr.after_power)
	var delta_pwr: float = float(pwr.delta_power)
	return {
		"against_name": str(other.get("name", "")),
		"against_slot": against_slot,
		"against_rarity": ItemRarity.of(gd, other),
		"has_build_context": true,
		"matched_art_count": int(my_match.matched_art_count),
		"equipped_matched_art_count": int(eq_match.matched_art_count),
		"matching_mods_mine": int(my_match.matching_mods),
		"matching_mods_equipped": int(eq_match.matching_mods),
		"raw_modifiers_mine": int(my_mods),
		"raw_modifiers_equipped": int(eq_mods),
		"before_power": before_pwr,
		"after_power": after_pwr,
		"delta_power": delta_pwr,
		"rows":
		[
			{"label": "ATK", "mine": my_atk, "equipped": eq_atk, "delta": my_atk - eq_atk, "unit": "flat"},
			{"label": "DEF", "mine": my_def, "equipped": eq_def, "delta": my_def - eq_def, "unit": "flat"},
			{
				"label": "Matching mods",
				"mine": my_matching,
				"equipped": eq_matching,
				"delta": my_matching - eq_matching,
				"unit": "count",
				"matched_art_count": int(my_match.matched_art_count),
			},
			{
				"label": "Δ Power",
				"mine": after_pwr,
				"equipped": before_pwr,
				"delta": delta_pwr,
				"unit": "flat",
			},
		],
	}


static func _item_mod_entries(gd: GameData, art: Dictionary) -> Array:
	var out: Array = []
	var mods: Array = Array(art.get("modifiers", []))
	var nid: String = str(art.get("named", ""))
	if mods.is_empty() and nid != "" and gd != null:
		mods = Array(gd.named_item(nid).get("modifiers", []))
	for raw_a in Array(art.get("affixes", [])):
		if raw_a is Dictionary:
			out.append(raw_a as Dictionary)
	for raw_m in mods:
		if raw_m is Dictionary:
			out.append(raw_m as Dictionary)
	return out


static func _resolve_active_art_tag_sets(
	gd: GameData, player_c: Character, db_opt: WorldDB, sheet_opt: StatSheet, ctx: Dictionary
) -> Array:
	var raw_sets: Variant = ctx.get("active_art_tags", null)
	if raw_sets is Array:
		var out_pre: Array = []
		for entry in raw_sets as Array:
			var tset: Dictionary = {}
			if entry is Dictionary:
				for k in (entry as Dictionary):
					tset[BuildPreflightAnalyzer.canon_tag(str(k))] = true
			elif entry is Array or entry is PackedStringArray:
				for t in entry:
					var ct: String = BuildPreflightAnalyzer.canon_tag(str(t))
					if ct != "":
						tset[ct] = true
			out_pre.append(BuildPreflightAnalyzer.expand_aliased_tags(tset))
		return out_pre
	if player_c == null or gd == null:
		return []
	var pf: Dictionary = BuildPreflightAnalyzer.analyze(player_c, gd, db_opt, sheet_opt)
	var arts_lib: Dictionary = (
		Dictionary(gd.file("combat_library").get("arts", {}))
		if (gd.registry != null and gd.registry.has_file("combat_library"))
		else {}
	)
	var out: Array = []
	for aid_v in Array(pf.get("active_art_ids", [])):
		var aid: String = str(aid_v)
		var rec: Dictionary = Dictionary(arts_lib.get(aid, {}))
		var tset: Dictionary = {}
		for raw_t in Array(rec.get("tags", [])):
			var ct: String = BuildPreflightAnalyzer.canon_tag(str(raw_t))
			if ct != "":
				tset[ct] = true
		var el_s: String = BuildPreflightAnalyzer.canon_tag(str(rec.get("element", "")))
		if el_s != "":
			tset[el_s] = true
		var dt_s: String = BuildPreflightAnalyzer.canon_tag(str(rec.get("damage_type", rec.get("dtype", ""))))
		if dt_s != "":
			tset[dt_s] = true
		out.append(BuildPreflightAnalyzer.expand_aliased_tags(tset, float(rec.get("cooldown", 0.0))))
	return out


static func _count_matching_mods(gd: GameData, art: Dictionary, art_tag_sets: Array) -> Dictionary:
	var entries: Array = _item_mod_entries(gd, art)
	var matching_mods: int = 0
	var matched_art_indices: Dictionary = {}
	var total_mod_art_hits: int = 0
	for m in entries:
		var md: Dictionary = m as Dictionary
		var sc: Array = Array(md.get("scope", []))
		if sc.is_empty():
			matching_mods += 1
			for ai in art_tag_sets.size():
				matched_art_indices[ai] = true
			total_mod_art_hits += art_tag_sets.size()
			continue
		var hits: int = 0
		for ai in art_tag_sets.size():
			var tset: Dictionary = art_tag_sets[ai] as Dictionary
			var all_ok: bool = true
			for raw_tok in sc:
				var ct: String = BuildPreflightAnalyzer.canon_tag(str(raw_tok))
				if ct == "" or not tset.has(ct):
					all_ok = false
					break
			if all_ok:
				hits += 1
				matched_art_indices[ai] = true
		if hits > 0:
			matching_mods += 1
			total_mod_art_hits += hits
	return {
		"matching_mods": matching_mods,
		"matched_art_count": matched_art_indices.size(),
		"total_mod_art_hits": total_mod_art_hits,
		"total_mods": entries.size(),
	}


static func _compare_power_delta(
	gd: GameData,
	mine: Dictionary,
	other: Dictionary,
	against_slot: String,
	player_c: Character,
	db_opt: WorldDB,
	tree_opt: DaoDoTree,
	sheet_opt: StatSheet,
	ctx: Dictionary
) -> Dictionary:
	var bd_v: Variant = ctx.get("build_delta", null)
	if bd_v is Dictionary and not (bd_v as Dictionary).is_empty():
		var bd: Dictionary = bd_v as Dictionary
		return {
			"before_power": float(bd.get("before_power", 0.0)),
			"after_power": float(bd.get("after_power", 0.0)),
			"delta_power": float(bd.get("delta_power", 0.0)),
		}
	if ctx.has("delta_power"):
		var dp: float = float(ctx.get("delta_power", 0.0))
		var bp: float = float(ctx.get("before_power", 0.0))
		return {
			"before_power": bp,
			"after_power": float(ctx.get("after_power", bp + dp)),
			"delta_power": dp,
		}
	var mine_id: String = str(mine.get("id", ""))
	var other_id: String = str(other.get("id", ""))
	var sess_v: Variant = ctx.get("session", null)
	if (
		sess_v is GameSession
		and mine_id != ""
		and (sess_v as GameSession).db != null
		and (sess_v as GameSession).db.has_record("items", mine_id)
	):
		var bd_live: Dictionary = GameQuery.build_delta(
			sess_v as GameSession,
			{"equip": mine_id, "slot": against_slot, "replace_item_id": other_id}
		)
		if bool(bd_live.get("ok", false)):
			return {
				"before_power": float(bd_live.get("before_power", 0.0)),
				"after_power": float(bd_live.get("after_power", 0.0)),
				"delta_power": float(bd_live.get("delta_power", 0.0)),
			}
	if player_c == null or gd == null:
		return {"before_power": 0.0, "after_power": 0.0, "delta_power": 0.0}
	var before_sh: StatSheet = sheet_opt if sheet_opt != null else StatSheet.build(player_c, gd, db_opt, tree_opt)
	var before_cp: Dictionary = CombatPower.compute(player_c, gd, db_opt, before_sh)
	var before_total: float = float(before_cp.get("total", 0.0))
	if db_opt != null and mine_id != "" and db_opt.has_record("items", mine_id):
		var clone_c: Character = Character.from_dict(player_c.to_dict())
		clone_c.is_player = player_c.is_player
		var it_rec: Dictionary = db_opt.peek_record("items", mine_id)
		var eff_slot: String = against_slot
		if eff_slot == "" and str(it_rec.get("kind", "")) == "artifact":
			for bslot in EquipSlots.base_slot_names(gd):
				if EquipSlots.fits(gd, it_rec, str(bslot)):
					eff_slot = str(bslot)
					break
		# Mirror GameQuery.build_delta() displacement: honor explicit replace target or EquipSlots.assign capacity.
		if other_id != "" and clone_c.equipped.has(other_id):
			clone_c.equipped.erase(other_id)
			clone_c.equip_slots.erase(other_id)
		elif eff_slot != "" and eff_slot != EquipSlots.EXTRA:
			var placed: Dictionary = EquipSlots.assign(clone_c, gd, db_opt, before_sh)
			var slot_of: Dictionary = Dictionary(placed.get("slot_of", {}))
			var cap_sl: int = int(Dictionary(gd.artifacts_file().get("equip", {}).get("base_slots", {})).get(eff_slot, 1))
			var holders: Array = []
			for iid in slot_of:
				if str(slot_of[iid]) == eff_slot and str(iid) != mine_id:
					holders.append(str(iid))
			if holders.size() >= cap_sl and not holders.is_empty():
				var disp_id: String = str(holders[0])
				clone_c.equipped.erase(disp_id)
				clone_c.equip_slots.erase(disp_id)
		if not clone_c.equipped.has(mine_id):
			clone_c.equipped.append(mine_id)
		if eff_slot != "":
			clone_c.equip_slots[mine_id] = eff_slot
		var after_sh: StatSheet = StatSheet.build(clone_c, gd, db_opt, tree_opt)
		var after_cp: Dictionary = CombatPower.compute(clone_c, gd, db_opt, after_sh)
		var after_total: float = float(after_cp.get("total", 0.0))
		return {
			"before_power": before_total,
			"after_power": after_total,
			"delta_power": after_total - before_total,
		}
	# Fallback estimate for unsaved / synthetic item dicts without mutating WorldDB.
	var atk_mult: float = maxf(0.0, 1.0 + before_sh.total("attack_pct") / 100.0)
	var def_mult: float = maxf(0.0, 1.0 + before_sh.total("defense_pct") / 100.0)
	var est_delta: float = (
		(float(mine.get("attack", 0.0)) - float(other.get("attack", 0.0))) * atk_mult
		+ (float(mine.get("defense", 0.0)) - float(other.get("defense", 0.0))) * def_mult
	)
	return {
		"before_power": before_total,
		"after_power": before_total + est_delta,
		"delta_power": est_delta,
	}


static func _modifier_count(gd: GameData, art: Dictionary) -> int:
	var mods: Array = Array(art.get("modifiers", []))
	var nid: String = str(art.get("named", ""))
	if mods.is_empty() and nid != "":
		mods = Array(gd.named_item(nid).get("modifiers", []))
	return Array(art.get("affixes", [])).size() + mods.size()


static func _cong_phap_elements(gd: GameData, item: Dictionary, tech_kind: String) -> String:
	var names: Array = Array(item.get("names", []))
	if names.is_empty():
		return "Body (element-free)" if tech_kind == "body" else "Element-free"
	var parts: PackedStringArray = []
	for e in names:
		parts.append(gd.element_label(str(e)))
	return ", ".join(parts)


static func _pill_effect_summary(gd: GameData, rec: Dictionary) -> String:
	if rec.is_empty():
		return ""
	var desc: String = str(rec.get("desc", ""))
	var fx: Dictionary = Dictionary(rec.get("effect", {}))
	var fval: float = float(fx.get("value", 0.0))
	match str(fx.get("type", "")):
		"tu_vi":
			return "+%s tu vi" % _fmt_num(fval)
		"dan_doc":
			return "%s đan độc" % _signed_num(fval)
		"tam_ma":
			return "%s tâm ma" % _signed_num(fval)
		"heal_pct":
			return "Restores %s%% khí huyết" % _fmt_num(fval)
		"stat":
			return "%s %s" % [_signed_num(fval), gd.stat_name(str(fx.get("stat", "")))]
		"lifespan":
			return "+%s years thọ nguyên" % _fmt_num(fval)
		"purity":
			return "+%s root purity" % _fmt_num(fval)
		"element_purity":
			return "+%s %s purity" % [_fmt_num(fval), gd.element_label(str(fx.get("element", "")))]
		"dual_cleanse":
			return "%s đan độc, %s tâm ma" % [
				_signed_num(float(fx.get("dan_doc", 0.0))),
				_signed_num(float(fx.get("tam_ma", 0.0)))
			]
		"breakthrough":
			return desc if desc != "" else "Breakthrough catalyst"
	return desc


static func _find_by_id(arr: Array, target_id: String) -> Dictionary:
	for entry in arr:
		if entry is Dictionary and str((entry as Dictionary).get("id", "")) == target_id:
			return entry as Dictionary
	return {}


static func _fmt_num(v: float) -> String:
	if absf(v - roundf(v)) <= 1e-6:
		return "%d" % int(roundf(v))
	return "%.1f" % v if absf(v) >= 1.0 else "%.2f" % v


static func _signed_num(v: float) -> String:
	if absf(v - roundf(v)) <= 1e-6:
		return "%+d" % int(roundf(v))
	return "%+.1f" % v if absf(v) >= 1.0 else "%+.2f" % v


static func _format_stones(val: int) -> String:
	var s: String = str(absi(val))
	if s.length() > 3:
		var chunks: PackedStringArray = []
		var i: int = s.length()
		while i > 0:
			var start: int = maxi(0, i - 3)
			chunks.append(s.substr(start, i - start))
			i = start
		chunks.reverse()
		s = ",".join(chunks)
	return "%s%s Linh thạch" % ["-" if val < 0 else "", s]
