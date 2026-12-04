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
	# Base & variant elements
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
	# Combat tags & damage types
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

const _RARITY_FALLBACK := {
	1: "Phàm",
	2: "Hạ",
	3: "Trung",
	4: "Thượng",
	5: "Cực",
	6: "Thánh",
}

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
	"unslotted": "Unslotted",
}

const _PAYLOAD_LABELS := {
	"all": "All",
	"phys": "Physical",
	"physical": "Physical",
	"force": "Force",
	"fire": "Fire",
	"cold": "Cold",
	"lightning": "Lightning",
	"soul": "Soul",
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
		if resolved == "":
			resolved = tok.replace("_", " ").capitalize()
		parts.append(resolved)
	return " ".join(parts)


## Formats a stat modifier with optional readable scope suffix, e.g.
## "+18% attack (Sword)" or "+10% stack effect (Metal Debuff)".
static func format_scoped_mod(gd: GameData, stat: String, value: float, scope: Array) -> String:
	var base_text: String = gd.format_mod(stat, value) if gd != null else ("%+.1f %s" % [value, stat])
	var sc: String = scope_label(gd, scope)
	return "%s (%s)" % [base_text, sc] if sc != "" else base_text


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
		}

	var kind: String = str(item.get("kind", ""))
	var rarity: int = ItemRarity.of(gd, item)
	var rarity_word: String = _rarity_word(rarity, display_cfg)
	var kind_label: String = _kind_label(kind, display_cfg)
	var elem: String = str(item.get("element", ""))
	var elem_name: String = gd.element_label(elem) if elem != "" else ""
	var named_id: String = str(item.get("named", ""))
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
	var footer_right: String = _format_stones(val)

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
			elif grade_name != "":
				sub_parts.append(grade_name)
			elif tier_name != "":
				sub_parts.append(tier_name)
			if base_name != "":
				sub_parts.append(base_name)
			subtitle = " · ".join(sub_parts)

			# Set lookup (for named artifacts)
			if named_id != "":
				set_info = _build_set_info(gd, named_id, ctx.get("equipped_named_ids", []))

			# Root match & local stats
			var root_match: bool = _root_matches(ctx.get("linh_can"), elem)
			var match_pct: int = int(roundf(float(gd.artifacts_file().get("element_match_bonus_pct", 15.0))))
			var local_atk_pct: float = ItemStats.total(item, "artifact_attack_pct")
			var local_def_pct: float = ItemStats.total(item, "artifact_defense_pct")

			# Properties & BG3 hero stats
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
				hero_stats.append({
					"label": "ATK",
					"value": _fmt_num(atk),
					"detail": " · ".join(hero_atk_parts),
				})
				properties.append({
					"label": "Attack",
					"value": "%.0f" % atk,
					"detail": " · ".join(atk_det_parts),
					"tone": "good" if (local_atk_pct > 0.0 or root_match) else "",
					"in_hero": true,
				})
			if dfn > 0.0 or roles.has("body_gear") or roles.has("ward_gear"):
				var def_det: String = "Body Shield & Block" if roles.has("body_gear") else "Ward & Efficiency"
				if not is_zero_approx(local_def_pct):
					def_det += " · %s%% local" % _signed_num(local_def_pct)
				hero_stats.append({
					"label": "DEF",
					"value": _fmt_num(dfn),
					"detail": def_det,
				})
				properties.append({
					"label": "Defense",
					"value": "%.0f" % dfn,
					"detail": def_det,
					"tone": "good" if local_def_pct > 0.0 else "",
					"in_hero": true,
				})
			if elem != "":
				properties.append({
					"label": "Element",
					"value": elem_name,
					"detail": ("+%d%% root match" % match_pct) if root_match else "",
					"tone": "good" if root_match else "",
				})
			var fit_labels: PackedStringArray = []
			for sl in EquipSlots.base_slot_names(gd) + [EquipSlots.EXTRA]:
				var sl_s: String = str(sl)
				if EquipSlots.fits(gd, item, sl_s):
					fit_labels.append(_slot_label(sl_s))
			if not fit_labels.is_empty():
				footer_left = " · ".join(fit_labels)
				properties.append({
					"label": "Fits",
					"value": ", ".join(fit_labels),
					"detail": "",
					"tone": "",
					"in_footer": true,
				})
			if nurtured_years > 0:
				var p3: Dictionary = gd.capability(3).get("params", {})
				var n_pct: float = minf(float(nurtured_years) * float(p3.get("per_year_pct", 0.0)), float(p3.get("max_pct", 0.0)))
				properties.append({
					"label": "Nurtured",
					"value": "%d years" % nurtured_years,
					"detail": ("+%s%% power" % _fmt_num(n_pct)) if n_pct > 0.0 else "",
					"tone": "nurture",
				})
			properties.append({
				"label": "Value",
				"value": "%d linh thạch" % val,
				"detail": "",
				"tone": "",
				"in_footer": true,
			})

			# Modifiers (rolled affixes and/or named modifiers)
			modifiers = _build_artifact_modifiers(gd, item, named_tpl)

			# Granted arts, wards, reserve arts
			granted = _build_artifact_granted(gd, item, named_id, named_tpl, base_id, roles, art_icon_fn)

			# Unique / Named Effects
			if named_id != "":
				var raw_effs: Array = Array(named_tpl.get("effects", []))
				if raw_effs.is_empty():
					raw_effs = Array(item.get("effects", []))
				for raw_ef in raw_effs:
					var resolved: Dictionary = _resolve_effect(gd, raw_ef)
					if not resolved.is_empty():
						effects.append(resolved)

			# Comparison against equipped artifact
			var cmp_raw: Variant = ctx.get("compare_against")
			if cmp_raw is Dictionary and not (cmp_raw as Dictionary).is_empty():
				var other: Dictionary = cmp_raw as Dictionary
				if str(other.get("kind", "")) == "artifact":
					compare = _build_compare(gd, item, other, str(ctx.get("compare_slot", "")))

			# Notes
			if named_id == "" and Array(item.get("affixes", [])).is_empty():
				notes.append("No affixes (%s)" % (grade_name if grade_name != "" else rarity_word))

		"cong_phap":
			var tier_rec: Dictionary = gd.cong_phap_tier(int(item.get("tier", 0)))
			tier_name = str(item.get("tier_name", tier_rec.get("name", "")))
			var t_kind: String = str(item.get("tech_kind", "main"))
			var tech_id: String = str(item.get("tech_id", ""))
			var tpl: Dictionary = gd.tech_template(tech_id) if tech_id != "" else {}
			subtitle = "%s · %s" % [tier_name, t_kind] if tier_name != "" else t_kind

			var els_text: String = _cong_phap_elements(gd, item, t_kind)
			var max_realm_name: String = ""
			var mr_id: String = str(tier_rec.get("max_realm", ""))
			if mr_id != "":
				var mr_idx: int = gd.realm_index(mr_id)
				if mr_idx >= 0:
					max_realm_name = str(gd.realm(mr_idx).get("name", mr_id))
			var layers: int = int(item.get("layers", tier_rec.get("layers", 0)))
			hero_stats.append({
				"label": "Layers",
				"value": str(layers),
				"detail": max_realm_name,
			})
			footer_left = "Technique Manual · Known" if known else "Technique Manual"
			properties.append({"label": "Tier", "value": tier_name, "detail": "", "tone": ""})
			properties.append({"label": "Kind", "value": t_kind, "detail": "", "tone": ""})
			properties.append({"label": "Elements", "value": els_text, "detail": "", "tone": ""})
			properties.append({
				"label": "Layers & Max Realm",
				"value": "%d layers" % layers,
				"detail": ("up to %s" % max_realm_name) if max_realm_name != "" else "",
				"tone": "",
				"in_hero": true,
			})
			properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})

			# Bonuses & passives
			for b in Array(item.get("bonuses", [])):
				if b is Dictionary:
					var st: String = str((b as Dictionary).get("stat", ""))
					var v: float = float((b as Dictionary).get("value", 0.0))
					modifiers.append({
						"text": format_scoped_mod(gd, st, v, []),
						"scope_label": "",
						"range_text": "",
						"source": "bonus",
					})
			var passives: Array = Array(item.get("passives", []))
			if passives.is_empty() and not tpl.is_empty():
				passives = Array(tpl.get("passives", []))
			for p in passives:
				if p is Dictionary:
					var pd: Dictionary = p as Dictionary
					var st: String = str(pd.get("key", pd.get("stat", "")))
					var v: float = float(pd.get("value", 0.0))
					var sc: Array = Array(pd.get("scope", []))
					modifiers.append({
						"text": format_scoped_mod(gd, st, v, sc),
						"scope_label": scope_label(gd, sc),
						"range_text": "",
						"source": "passive",
					})

			# Granted abilities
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
					var ul: int = int(abd.get("unlock_layer", 1))
					var meta_parts: PackedStringArray = ["Layer %d" % ul]
					var art_meta: String = _art_meta(lart)
					if art_meta != "":
						meta_parts.append(art_meta)
					granted.append({
						"kind": "art",
						"id": aid,
						"name": str(lart.get("name", aid)),
						"meta": " · ".join(meta_parts),
						"rule": str(lart.get("rule", "")),
						"common": str(lart.get("source", "")) == "part_common",
						"icon": _resolve_art_icon(art_icon_fn, aid),
					})

			# Effects
			var raw_teffs: Array = Array(item.get("effects", []))
			if raw_teffs.is_empty() and not tpl.is_empty():
				raw_teffs = Array(tpl.get("effects", []))
			if raw_teffs.is_empty() and tech_id != "":
				raw_teffs = Array(gd.file("combat_library").get("tech_effects", {}).get(tech_id, []))
			for tef in raw_teffs:
				var resolved: Dictionary = _resolve_effect(gd, tef)
				if not resolved.is_empty():
					effects.append(resolved)

		"diagram_manual":
			var did: String = str(item.get("diagram_id", ""))
			var drec: Dictionary = Diagrams.record_of(gd, did)
			var dgrade: int = int(drec.get("grade", item.get("grade", 0)))
			grade_name = "Grade %d" % dgrade
			subtitle = "%s · %s" % [kind_label, grade_name]
			var nodes_n: int = Array(drec.get("nodes", [])).size()
			hero_stats.append({
				"label": "Nodes",
				"value": str(nodes_n),
				"detail": grade_name,
			})
			footer_left = "Formation Diagram · Known" if known else "Formation Diagram"
			properties.append({"label": "Formation Grade", "value": grade_name, "detail": str(drec.get("name_vi", "")), "tone": ""})
			properties.append({"label": "Nodes", "value": "%d nodes" % nodes_n, "detail": "", "tone": "", "in_hero": true})
			properties.append({"label": "Status", "value": "Known" if known else "Unread", "detail": "", "tone": "info" if known else ""})
			properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})
			var idea: String = str(drec.get("idea", ""))
			if idea != "":
				notes.append(idea)

		"pill":
			var r_id: String = str(item.get("template", ""))
			var rec: Dictionary = gd.recipe(r_id)
			var qual: int = int(item.get("quality", 0))
			grade_name = "phẩm %d" % qual
			subtitle = "%s · %s" % [kind_label, grade_name]
			hero_stats.append({
				"label": "Quality",
				"value": "Phẩm %d" % qual,
				"detail": "×%d" % qty,
			})
			footer_left = "Qty ×%d" % qty
			properties.append({"label": "Quality", "value": "phẩm %d" % qual, "detail": "", "tone": "", "in_hero": true})
			properties.append({"label": "Qty", "value": "x%d" % qty, "detail": "", "tone": "", "in_footer": true})
			var eff_summary: String = _pill_effect_summary(gd, rec)
			var tox: float = float(rec.get("toxicity", 0.0))
			properties.append({
				"label": "Effect",
				"value": eff_summary,
				"detail": ("đan độc +%s" % _fmt_num(tox)) if tox > 0.0 else "",
				"tone": "",
			})
			properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})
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
			hero_stats.append({
				"label": "Equiv.",
				"value": "E %.2f" % eq_v,
				"detail": "%.1f yrs" % age,
			})
			footer_left = ("Qty ×%d" % qty) if qty > 1 else kind_label
			properties.append({"label": "Element", "value": el_str if el_str != "" else "None", "detail": "", "tone": ""})
			properties.append({
				"label": "Age",
				"value": "%.1f years" % age,
				"detail": ("mature at %s y" % _fmt_num(mature_y)) if mature_y > 0.0 else "",
				"tone": "good" if (mature_y > 0.0 and age >= mature_y) else "",
			})
			properties.append({"label": "Equivalents", "value": "E %.2f" % eq_v, "detail": "", "tone": "", "in_hero": true})
			properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})

		"treasure":
			var tr_id: String = str(item.get("template", ""))
			var tr_tpl: Dictionary = gd.treasure(tr_id)
			var tr_desc: String = str(tr_tpl.get("desc", ""))
			subtitle = "%s · %s" % [kind_label, rarity_word]
			hero_stats.append({
				"label": "Rarity",
				"value": rarity_word,
				"detail": "Rank %d" % rarity,
			})
			footer_left = ("Qty ×%d" % qty) if qty > 1 else kind_label
			properties.append({"label": "Rarity", "value": "%s (rank %d)" % [rarity_word, rarity], "detail": "", "tone": "", "in_hero": true})
			if tr_desc != "":
				properties.append({"label": "Effect", "value": tr_desc, "detail": "", "tone": ""})
				notes.append(tr_desc)
			properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})

		"talisman":
			if bool(item.get("is_phu_bao", false)) or str(item.get("template", "")) == "phu_bao":
				var sealed_art: String = str(item.get("sealed_art_id", ""))
				var lib_arts: Dictionary = gd.file("combat_library").get("arts", {})
				var art_def: Dictionary = lib_arts.get(sealed_art, {})
				var art_name: String = str(art_def.get("name", sealed_art))
				var ch: int = int(item.get("charges", 0))
				var max_ch: int = maxi(1, int(item.get("max_charges", 3)))
				var pb_tier: int = int(item.get("tier", 2))
				var s_el: String = str(item.get("sealed_element", ""))
				var s_el_lbl: String = gd.element_label(s_el) if s_el != "" else ""
				var guard_str: String = str(item.get("default_guard", ""))
				tier_name = "Tier %d" % pb_tier
				subtitle = "Phù Bảo · %s · %d/%d charges" % [tier_name, ch, max_ch]
				hero_stats.append({
					"label": "Charges",
					"value": "%d/%d" % [ch, max_ch],
					"detail": art_name if art_name != "" else tier_name,
				})
				footer_left = "Phù Bảo · %d/%d" % [ch, max_ch]
				properties.append({"label": "Charges", "value": "%d/%d" % [ch, max_ch], "detail": "", "tone": "good" if ch > 0 else "warn", "in_hero": true})
				if art_name != "":
					properties.append({"label": "Sealed Art", "value": art_name, "detail": _art_meta(art_def), "tone": ""})
					granted.append({
						"kind": "art",
						"id": sealed_art,
						"name": art_name,
						"meta": _art_meta(art_def),
						"rule": str(art_def.get("rule", "")),
						"common": str(art_def.get("source", "")) == "part_common",
						"icon": _resolve_art_icon(art_icon_fn, sealed_art),
					})
				if s_el_lbl != "":
					properties.append({"label": "Element", "value": s_el_lbl, "detail": "", "tone": ""})
				if guard_str != "":
					properties.append({"label": "Default Guard", "value": guard_str, "detail": "", "tone": ""})
				properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})
				notes.append("Phù Bảo sealing %s (%d/%d charges)." % [art_name if art_name != "" else "art", ch, max_ch])
			else:
				var tal_id: String = str(item.get("template", ""))
				var tal_def: Dictionary = Talismans.def_of(gd, tal_id)
				var tal_use: String = str(tal_def.get("use", "combat"))
				var tal_desc: String = str(tal_def.get("desc", ""))
				var usage_text: String = "Auto-triggers in combat"
				match tal_use:
					"evade":
						usage_text = "Auto-triggers when fleeing or hiding"
					"breakthrough":
						usage_text = "Auto-triggers on breakthrough"
				subtitle = "%s · %s" % [kind_label, rarity_word]
				hero_stats.append({
					"label": "Qty",
					"value": "×%d" % qty,
					"detail": tal_use.capitalize(),
				})
				footer_left = "Qty ×%d" % qty
				properties.append({"label": "Qty", "value": "x%d" % qty, "detail": "", "tone": "", "in_footer": true})
				properties.append({"label": "Usage", "value": usage_text, "detail": tal_desc, "tone": ""})
				properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})
				var tstat: String = str(tal_def.get("stat", ""))
				if tstat != "":
					modifiers.append({
						"text": format_scoped_mod(gd, tstat, float(tal_def.get("value", 0.0)), []),
						"scope_label": "",
						"range_text": "",
						"source": "talisman",
					})
				if tal_desc != "":
					notes.append(tal_desc)

		"artifact_blueprint":
			var bp_id: String = str(item.get("template", ""))
			var bp_tpl: Dictionary = gd.named_item(bp_id) if bp_id != "" else {}
			var bp_grade: int = int(item.get("grade", bp_tpl.get("grade", 0)))
			var bp_grade_name: String = str(gd.artifact_grade(bp_grade).get("name", "Grade %d" % bp_grade))
			grade_name = bp_grade_name
			subtitle = "%s · %s" % [kind_label, bp_grade_name]
			hero_stats.append({
				"label": "Grade",
				"value": bp_grade_name,
				"detail": "Known" if known else "Unread",
			})
			footer_left = "Blueprint · Known" if known else "Blueprint"
			properties.append({"label": "Blueprint Grade", "value": bp_grade_name, "detail": "", "tone": "", "in_hero": true})
			if not bp_tpl.is_empty():
				properties.append({"label": "Target Artifact", "value": str(bp_tpl.get("name", bp_id)), "detail": "", "tone": ""})
			properties.append({"label": "Status", "value": "Known" if known else "Unread", "detail": "", "tone": "info" if known else ""})
			properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})
			var bp_desc: String = str(bp_tpl.get("desc", ""))
			notes.append(bp_desc if bp_desc != "" else "Repeatable named artifact blueprint.")

		"talisman_pattern":
			var pat_id: String = str(item.get("template_id", item.get("template", "")))
			var pat_def: Dictionary = Talismans.def_of(gd, pat_id)
			var is_pb_pat: bool = bool(item.get("is_phu_bao_pattern", false))
			var tier_hint: int = int(item.get("tier_hint", item.get("tier", 1)))
			tier_name = "Tier %d" % tier_hint
			subtitle = "%s · %s" % [kind_label, tier_name]
			hero_stats.append({
				"label": "Tier",
				"value": "T%d" % tier_hint,
				"detail": "Phù Bảo Pattern" if is_pb_pat else ("Known" if known else "Unread"),
			})
			footer_left = "Pattern · Known" if known else "Pattern"
			properties.append({"label": "Pattern Tier", "value": tier_name, "detail": "Phù Bảo" if is_pb_pat else "", "tone": "", "in_hero": true})
			properties.append({"label": "Status", "value": "Known" if known else "Unread", "detail": "", "tone": "info" if known else ""})
			properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})
			var pat_desc: String = str(pat_def.get("desc", ""))
			if pat_desc != "":
				notes.append(pat_desc)

		"storage":
			var cap: int = int(item.get("capacity", 0))
			subtitle = "%s · %s" % [kind_label, rarity_word]
			hero_stats.append({
				"label": "Capacity",
				"value": "+%d" % cap,
				"detail": rarity_word,
			})
			footer_left = "Storage · +%d" % cap
			properties.append({"label": "Capacity", "value": "+%d slots" % cap, "detail": "", "tone": "good", "in_hero": true})
			properties.append({"label": "Rarity", "value": "%s (rank %d)" % [rarity_word, rarity], "detail": "", "tone": ""})
			properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})
			notes.append("Expands inventory carry capacity.")

		"beast_egg":
			var fam_id: String = str(item.get("family_id", ""))
			var species_str: String = str(item.get("species", fam_id))
			var egg_realm: int = int(item.get("realm_index", 0))
			var egg_realm_name: String = str(gd.realm(egg_realm).get("name", "Realm %d" % egg_realm)) if not gd.realms().is_empty() else ("Realm %d" % egg_realm)
			subtitle = "%s · %s" % [kind_label, elem_name if elem_name != "" else rarity_word]
			hero_stats.append({
				"label": "Realm",
				"value": egg_realm_name,
				"detail": elem_name if elem_name != "" else rarity_word,
			})
			footer_left = kind_label
			if species_str != "":
				properties.append({"label": "Species", "value": species_str, "detail": "", "tone": ""})
			if elem != "":
				properties.append({"label": "Element", "value": elem_name, "detail": "", "tone": ""})
			properties.append({"label": "Hatch Realm", "value": egg_realm_name, "detail": "", "tone": "", "in_hero": true})
			properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})
			notes.append("Hatches into a Spirit Beast companion (1 season).")

		"insect_brood":
			var sp_id: String = str(item.get("species_id", ""))
			var b_tier: int = int(item.get("tier", 0))
			var s_count: int = int(item.get("start_count", 20))
			var ic_cfg: Dictionary = gd.file("creatures_linh_trung")
			var sdef: Dictionary = ic_cfg.get("species", {}).get(sp_id, {})
			var sp_label: String = str(sdef.get("name_vi", sdef.get("name", sp_id)))
			var tier_lbl: String = str(gd.realm(b_tier).get("name", "Tier %d" % b_tier)) if not gd.realms().is_empty() else ("Tier %d" % b_tier)
			tier_name = tier_lbl
			subtitle = "%s · %s" % [kind_label, elem_name if elem_name != "" else tier_lbl]
			hero_stats.append({
				"label": "Colony",
				"value": "×%d" % s_count,
				"detail": tier_lbl,
			})
			footer_left = kind_label
			if sp_label != "":
				properties.append({"label": "Species", "value": sp_label, "detail": "", "tone": ""})
			properties.append({"label": "Tier", "value": tier_lbl, "detail": "", "tone": "", "in_hero": true})
			properties.append({"label": "Starting Swarm", "value": "%d" % s_count, "detail": "", "tone": ""})
			if elem != "":
				properties.append({"label": "Element", "value": elem_name, "detail": "", "tone": ""})
			properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})
			notes.append("Establishes a Spirit Insect Colony (1 season).")

		"material":
			subtitle = "%s · %s" % [kind_label, elem_name if elem_name != "" else rarity_word]
			hero_stats.append({
				"label": "Qty",
				"value": "×%d" % qty,
				"detail": elem_name if elem_name != "" else rarity_word,
			})
			footer_left = "Qty ×%d" % qty
			if elem != "":
				properties.append({"label": "Element", "value": elem_name, "detail": "", "tone": ""})
			properties.append({"label": "Qty", "value": "x%d" % qty, "detail": "", "tone": "", "in_footer": true})
			properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})

		_:
			subtitle = kind_label
			properties.append({"label": "Value", "value": "%d linh thạch" % val, "detail": "", "tone": "", "in_footer": true})

	# Flags / Badges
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
		flags.append({
			"label": ("Equipped (%s)" % sl_lbl) if sl_lbl != "" else "Equipped",
			"tone": "equipped",
		})
	if nurtured_years > 0:
		flags.append({"label": "Nurtured (%d years)" % nurtured_years, "tone": "nurture"})
	if known and (kind == "cong_phap" or kind == "diagram_manual" or kind == "artifact_blueprint" or kind == "talisman_pattern"):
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
		"bound": is_bound,
		"value": val,
		"qty": qty,
		"equipped": equipped,
		"slot": slot,
		"unslotted": unslotted,
	}

	var footer := {
		"left": footer_left,
		"right": footer_right,
	}

	return {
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
		"footer": footer,
	}.duplicate(true)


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
	if slot == "":
		return ""
	return str(_SLOT_LABELS.get(slot, slot.replace("_", " ").capitalize()))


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
			var tpl: Dictionary = gd.herb(str(item.get("template", "")))
			var eq_v: float = ItemFactory.equivalents_at(gd, str(item.get("template", "")), float(item.get("age", 0.0)))
			return maxi(1, int(roundf(float(tpl.get("base_value", 1)) * eq_v)))
		"pill":
			var rec: Dictionary = gd.recipe(str(item.get("template", "")))
			return int(float(rec.get("price", 1)) * (1.0 + 0.5 * float(item.get("quality", 0))))
		_:
			return int(item.get("value", 1))


static func _root_matches(lc: Variant, elem: String) -> bool:
	if lc == null or elem == "":
		return false
	if lc is LinhCan:
		return (lc as LinhCan).has(elem)
	if lc is Dictionary:
		var d := lc as Dictionary
		if Dictionary(d.get("elements", {})).has(elem):
			return true
		if Dictionary(d.get("variants", {})).has(elem):
			return true
	return false


static func _build_artifact_modifiers(gd: GameData, item: Dictionary, named_tpl: Dictionary) -> Array:
	var out: Array = []
	var labels: Dictionary = gd.file("character_stat_labels").get("labels", {})
	var aff_defs: Array = Array(gd.artifacts_file().get("affixes", []))

	# Rolled affixes
	for raw_a in Array(item.get("affixes", [])):
		if not (raw_a is Dictionary):
			continue
		var a: Dictionary = raw_a as Dictionary
		var stat: String = str(a.get("stat", ""))
		var val: float = float(a.get("value", 0.0))
		var sc: Array = Array(a.get("scope", []))
		var aid: String = str(a.get("id", ""))
		var range_text: String = _affix_range_text(aff_defs, labels, aid, stat)
		out.append({
			"text": format_scoped_mod(gd, stat, val, sc),
			"scope_label": scope_label(gd, sc),
			"range_text": range_text,
			"source": "affix",
		})

	# Named / authored modifiers (both unscoped and scoped)
	var raw_mods: Array = Array(item.get("modifiers", []))
	if raw_mods.is_empty() and not named_tpl.is_empty():
		raw_mods = Array(named_tpl.get("modifiers", []))
	for raw_m in raw_mods:
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		var stat: String = str(m.get("key", m.get("stat", "")))
		var val: float = float(m.get("value", 0.0))
		var sc: Array = Array(m.get("scope", []))
		out.append({
			"text": format_scoped_mod(gd, stat, val, sc),
			"scope_label": scope_label(gd, sc),
			"range_text": "",
			"source": "named",
		})
	return out


static func _affix_range_text(aff_defs: Array, labels: Dictionary, aid: String, stat: String) -> String:
	var found: Dictionary = {}
	for d in aff_defs:
		if d is Dictionary and aid != "" and str((d as Dictionary).get("id", "")) == aid:
			found = d as Dictionary
			break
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


static func _build_artifact_granted(gd: GameData, item: Dictionary, named_id: String, named_tpl: Dictionary, base_id: String, roles: Array, art_icon_fn: Variant = null) -> Array:
	var out: Array = []
	var lib: Dictionary = gd.file("combat_library")
	var lib_arts: Dictionary = lib.get("arts", {})
	var lib_items: Dictionary = lib.get("items", {})
	var lib_bases: Dictionary = lib.get("bases", {})

	if named_id != "":
		var lib_item: Dictionary = lib_items.get(named_id, {})
		var has_authored_art_or_ward: bool = false

		# Authored arts
		var raw_arts: Array = Array(named_tpl.get("arts", []))
		if raw_arts.is_empty():
			raw_arts = Array(item.get("arts", []))
		if raw_arts.is_empty():
			raw_arts = Array(lib_item.get("arts", []))
		for a in raw_arts:
			has_authored_art_or_ward = true
			var aid: String = str((a as Dictionary).get("id", "")) if a is Dictionary else str(a)
			var lart: Dictionary = lib_arts.get(aid, {})
			var aname: String = str((a as Dictionary).get("name", "")) if a is Dictionary else ""
			if aname == "":
				aname = str(lart.get("name", aid))
			var arule: String = str((a as Dictionary).get("rule", "")) if a is Dictionary else ""
			if arule == "":
				arule = str(lart.get("rule", ""))
			out.append({
				"kind": "art",
				"id": aid,
				"name": aname,
				"meta": _art_meta(lart),
				"rule": arule,
				"common": false,
				"icon": _resolve_art_icon(art_icon_fn, aid),
			})

		# Authored wards
		var lib_wards: Array = Array(lib_item.get("wards", []))
		var raw_wards: Array = Array(named_tpl.get("wards", []))
		if raw_wards.is_empty():
			raw_wards = Array(item.get("wards", []))
		if raw_wards.is_empty():
			raw_wards = lib_wards
		for w in raw_wards:
			has_authored_art_or_ward = true
			var wid: String = str((w as Dictionary).get("id", "")) if w is Dictionary else str(w)
			var lw: Dictionary = _find_by_id(lib_wards, wid)
			var wname: String = str((w as Dictionary).get("name", "")) if w is Dictionary else ""
			if wname == "":
				wname = str(lw.get("name", wid))
			var wrule: String = str((w as Dictionary).get("rule", "")) if w is Dictionary else ""
			var wfmt: Dictionary = _format_ward_fields(Dictionary(lw.get("fields", {})))
			if wrule == "":
				wrule = str(wfmt.rule)
			out.append({
				"kind": "ward",
				"id": wid,
				"name": wname,
				"meta": str(wfmt.meta),
				"rule": wrule,
				"common": false,
				"icon": "",
			})

		# Authored reserve arts
		var lib_res: Array = Array(lib_item.get("reserve_arts", []))
		var raw_res: Array = Array(named_tpl.get("reserve_arts", []))
		if raw_res.is_empty():
			raw_res = Array(item.get("reserve_arts", []))
		if raw_res.is_empty():
			raw_res = lib_res
		for r in raw_res:
			var rid: String = str((r as Dictionary).get("id", "")) if r is Dictionary else str(r)
			var lr: Dictionary = _find_by_id(lib_res, rid)
			var rname: String = str((r as Dictionary).get("name", "")) if r is Dictionary else ""
			if rname == "":
				rname = str(lr.get("name", rid))
			var rrule: String = str((r as Dictionary).get("rule", "")) if r is Dictionary else ""
			if rrule == "":
				rrule = str(lr.get("rule", ""))
			var res_val: float = float((r as Dictionary).get("reserve", lr.get("reserve", 0.0))) if r is Dictionary else float(lr.get("reserve", 0.0))
			var rmeta: String = ("Reserves %s%% Qi" % _fmt_num(res_val * 100.0)) if res_val > 0.0 else ""
			out.append({
				"kind": "reserve_art",
				"id": rid,
				"name": rname,
				"meta": rmeta,
				"rule": rrule,
				"common": false,
				"icon": "",
			})

		# World-depth signature exception: named weapon/armour/ward_gear with no authored arts/wards
		# falls back to its base common art / ward (matching FighterCompiler).
		if not has_authored_art_or_ward:
			_append_base_common_granted(lib_bases, lib_arts, base_id, roles, out, art_icon_fn)
		return out

	# Rolled artifact: base common art / ward
	_append_base_common_granted(lib_bases, lib_arts, base_id, roles, out, art_icon_fn)
	return out


static func _append_base_common_granted(lib_bases: Dictionary, lib_arts: Dictionary, base_id: String, roles: Array, out: Array, art_icon_fn: Variant = null) -> void:
	var b: Dictionary = lib_bases.get(base_id, {})
	if b.is_empty():
		return
	var broles: Array = Array(b.get("roles", roles))
	var common_art: String = str(b.get("common_art", ""))
	if broles.has("weapon") and common_art != "":
		var lart: Dictionary = lib_arts.get(common_art, {})
		out.append({
			"kind": "art",
			"id": common_art,
			"name": str(lart.get("name", common_art)),
			"meta": _art_meta(lart),
			"rule": str(lart.get("rule", "")),
			"common": true,
			"icon": _resolve_art_icon(art_icon_fn, common_art),
		})
	var cw: Variant = b.get("common_ward")
	if cw is Dictionary and (broles.has("body_gear") or broles.has("ward_gear")):
		var cwd: Dictionary = cw as Dictionary
		var wfmt: Dictionary = _format_ward_fields(Dictionary(cwd.get("fields", {})))
		out.append({
			"kind": "ward",
			"id": str(cwd.get("id", "")),
			"name": str(cwd.get("name", cwd.get("id", ""))),
			"meta": str(wfmt.meta),
			"rule": str(wfmt.rule),
			"common": true,
			"icon": "",
		})


static func _resolve_art_icon(art_icon_fn: Variant, aid: String) -> String:
	if aid != "" and art_icon_fn is Callable and (art_icon_fn as Callable).is_valid():
		return str((art_icon_fn as Callable).call(aid))
	return ""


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
		var lbl: String = str(_PAYLOAD_LABELS.get(str(k), str(k).capitalize()))
		pay_items.append("%s %s" % [lbl, _fmt_num(float(payload[k]))])
	if not pay_items.is_empty():
		rule_parts.append("Absorbs " + ", ".join(pay_items))
	if float(fields.get("shield", 0.0)) > 0.0:
		rule_parts.append("Shield %s%%" % _fmt_num(float(fields.shield) * 100.0))

	return {
		"meta": " · ".join(meta_parts),
		"rule": " · ".join(rule_parts),
	}


static func _resolve_effect(gd: GameData, raw: Variant) -> Dictionary:
	var ef_lib: Dictionary = gd.file("combat_effects").get("effects", {})
	var ename: String = ""
	var erule: String = ""
	var ecloses: String = ""
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		ename = str(d.get("name", ""))
		erule = str(d.get("rule", ""))
		ecloses = str(d.get("closes", ""))
	else:
		ename = str(raw).strip_edges()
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
	var sid: String = ItemSets.set_of(gd, named_id)
	var found: Dictionary = ItemSets.set_def(gd, sid)
	if found.is_empty():
		return {}

	var worn_map: Dictionary = {}
	if equipped_named is Dictionary:
		for k in (equipped_named as Dictionary):
			if bool((equipped_named as Dictionary)[k]):
				worn_map[str(k)] = true
	elif equipped_named is Array:
		for k in (equipped_named as Array):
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
		var pname: String = str(gd.named_item(pid).get("name", pid))
		pieces_out.append({"id": pid, "name": pname, "worn": is_worn})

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
				lines.append(format_scoped_mod(gd, str(m.get("key", m.get("stat", ""))), float(m.get("value", 0.0)), Array(m.get("scope", []))))
		var ef_name: String = str(b.get("effect", ""))
		var ef_rule: String = ""
		if ef_name != "":
			var rec: Dictionary = _lookup_effect_lib(ef_lib, ef_name)
			ef_rule = str(rec.get("rule", ""))
		bonuses_out.append({
			"pieces": req_p,
			"active": worn_count >= req_p,
			"lines": lines,
			"effect_name": ef_name,
			"effect_rule": ef_rule,
		})

	return {
		"id": str(found.get("id", "")),
		"name": str(found.get("name", "")),
		"worn": worn_count,
		"total": pieces_out.size(),
		"pieces": pieces_out,
		"bonuses": bonuses_out,
		"story": str(found.get("story", "")),
	}


static func _build_compare(gd: GameData, mine: Dictionary, other: Dictionary, against_slot: String) -> Dictionary:
	var my_atk: float = float(mine.get("attack", 0.0))
	var eq_atk: float = float(other.get("attack", 0.0))
	var my_def: float = float(mine.get("defense", 0.0))
	var eq_def: float = float(other.get("defense", 0.0))
	var my_mods: float = float(_modifier_count(gd, mine))
	var eq_mods: float = float(_modifier_count(gd, other))
	return {
		"against_name": str(other.get("name", "")),
		"against_slot": against_slot,
		"against_rarity": ItemRarity.of(gd, other),
		"rows": [
			{"label": "ATK", "mine": my_atk, "equipped": eq_atk, "delta": my_atk - eq_atk, "unit": "flat"},
			{"label": "DEF", "mine": my_def, "equipped": eq_def, "delta": my_def - eq_def, "unit": "flat"},
			{"label": "Modifiers", "mine": my_mods, "equipped": eq_mods, "delta": my_mods - eq_mods, "unit": "count"},
		],
	}


static func _modifier_count(gd: GameData, art: Dictionary) -> int:
	var n: int = Array(art.get("affixes", [])).size()
	var mods: Array = Array(art.get("modifiers", []))
	if mods.is_empty():
		var nid: String = str(art.get("named", ""))
		if nid != "":
			mods = Array(gd.named_item(nid).get("modifiers", []))
	return n + mods.size()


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
	var ftype: String = str(fx.get("type", ""))
	var fval: float = float(fx.get("value", 0.0))
	match ftype:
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
	var neg: bool = val < 0
	var s: String = str(absi(val))
	var n: int = s.length()
	if n > 3:
		var chunks: PackedStringArray = []
		var i: int = n
		while i > 0:
			var start: int = maxi(0, i - 3)
			chunks.append(s.substr(start, i - start))
			i = start
		chunks.reverse()
		s = ",".join(chunks)
	return "%s%s Linh thạch" % ["-" if neg else "", s]
