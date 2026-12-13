class_name PillEffects
extends RefCounted
## Consuming đan dược. Effects scale with quality and shrink with accumulated đan độc
## (the brake on eating your way up); pills made for a lower realm barely work.
## Breakthrough and respec pills are not eaten here — breakthrough and Đạo Đồ / Way respec actions consume them.
## Design: game-concept.md § Character Stats (đan độc). Data: items_recipes.json, session_actions.json (pill).
##
## Usage:
## [codeblock]
## var r: Dictionary = PillEffects.consume(c, gd, db, sheet, item_id)
## print(r.message)
## [/codeblock]


## Tẩy Tủy Đan gain, Formulas F: max(1, round(value x potency)).
static func purity_gain(value: float, potency: float) -> int:
	return maxi(1, int(roundf(value * potency)))


## Talent pill gain, Character Stats Formulas D: max(1, round(value x potency)), the same rule
## as purity pills. The base talent clamp to 100 is applied by the caller.
static func talent_gain(value: float, potency: float) -> int:
	return maxi(1, int(roundf(value * potency)))


## Eats one pill from a stack. Returns {ok, message, tu_vi, changes}.
static func consume(c: Character, gd: GameData, db: WorldDB, sheet: StatSheet, item_id: String) -> Dictionary:
	var item: Dictionary = db.get_record("items", item_id)
	if item.is_empty() or str(item.get("owner_id", "")) != c.id or str(item.get("kind", "")) != "pill":
		return {"ok": false, "message": "You have no pill %s." % item_id}
	if bool(item.get("reserved", false)) or bool(item.get("consigned", false)) or item.get("destroyed_year", null) != null:
		return {"ok": false, "message": "%s is currently unavailable." % str(item.get("name", item_id))}
	var recipe: Dictionary = gd.recipe(str(item.get("template", "")))
	if recipe.is_empty():
		return {"ok": false, "message": "Unknown pill recipe for %s." % str(item.get("name", item_id))}
	var fx: Dictionary = recipe.get("effect", {})
	if fx.is_empty():
		return {"ok": false, "message": "Unknown pill effect for %s." % str(item.get("name", item_id))}
	if fx.type == "breakthrough":
		return {"ok": false, "message": "%s is used by the 'breakthrough' command at a bình cảnh." % item.name}
	if str(fx.type) == "respec":
		return {"ok": false, "message": "%s is used when respeccing Đạo Đồ or Way nodes." % item.name}
	var max_uses: int = int(fx.get("max_uses", 0))
	if max_uses > 0 and int(c.pill_uses.get(item.template, 0)) >= max_uses:
		return {"ok": false, "message": "Your body no longer responds to %s (limit %d per life)." % [item.name, max_uses]}
	if str(fx.type) == "stat" and c.base_stat(str(fx.stat)) >= 100:
		return {"ok": false, "message": "%s can do nothing: that talent is already at its peak." % item.name}
	if str(fx.type) == "purity" and c.linh_can.all_at_max():
		return {"ok": false, "message": "%s can do nothing: every root is already at full purity." % item.name}
	if str(fx.type) == "element_purity":
		var target_el: String = str(fx.get("element", ""))
		if target_el == "" or not c.linh_can.elements.has(target_el):
			return {"ok": false, "message": "%s requires a %s spiritual root." % [item.name, gd.element_label(target_el)]}
		if c.linh_can.purity(target_el) >= 100.0:
			return {
				"ok": false,
				"message":
				"%s can do nothing: your %s root is already at full purity." % [item.name, gd.element_label(target_el)]
			}
	if str(fx.type) == "dual_cleanse" and c.dan_doc <= 0.0 and c.tam_ma <= 0.0:
		return {"ok": false, "message": "%s can do nothing: both đan độc and tâm ma are already clear." % item.name}
	var cfg: Dictionary = gd.session().pill
	var potency := Breakdown.new("Pill effect multiplier")
	potency.base("Base", 1.0)
	potency.add_pct("Quality phẩm %d" % int(item.quality), float(item.quality) * float(cfg.quality_effect_step) * 100.0)
	if c.dan_doc > 0.0 and not sheet.has_flag("dan_doc_no_penalty"):
		var floor_c: float = (
			float(gd.attributes().derived.cleanse_potency_floor)
			if str(fx.type) in ["dan_doc", "tam_ma", "dual_cleanse"]
			else 0.0
		)
		potency.mul("Đan độc %d" % int(c.dan_doc), maxf(1.0 - c.dan_doc / float(cfg.toxicity_effect_divisor), floor_c))
	potency.mul("pill_effect_pct", sheet.mult("pill_effect_pct"))
	var realm_scale: String = str(fx.get("realm_scale", ""))
	if realm_scale != "":
		var s_idx: int = gd.realm_index(realm_scale)
		if s_idx >= 0 and s_idx < c.realm_index:
			potency.mul("Made for a lower realm", float(cfg.realm_scale_penalty))
	var m: float = potency.total
	var msg: String = ""
	var tu_vi: float = 0.0
	var changes: Array = []
	match str(fx.type):
		"tu_vi":
			tu_vi = float(fx.value) * m
			msg = "+%.0f tu vi" % tu_vi
		"dan_doc":
			var before: float = c.dan_doc
			c.dan_doc = maxf(c.dan_doc + float(fx.value) * m, 0.0)
			msg = "đan độc %.0f -> %.0f" % [before, c.dan_doc]
		"tam_ma":
			var before_tm: float = c.tam_ma
			c.tam_ma = maxf(c.tam_ma + float(fx.value) * m, 0.0)
			msg = "tâm ma %.0f -> %.0f" % [before_tm, c.tam_ma]
		"heal_pct":
			c.vitality = minf(c.vitality + float(fx.value) / 100.0 * m, 1.0)
			msg = "khí huyết now %d%%" % int(c.vitality * 100.0)
		"stat":
			c.thien_phu[fx.stat] = clampi(c.base_stat(fx.stat) + talent_gain(float(fx.value), m), 1, 100)
			msg = "%s now %d" % [fx.stat, c.base_stat(fx.stat)]
		"lifespan":
			c.lifespan_bonus += float(fx.value) * m
			msg = "+%.1f years of thọ nguyên" % (float(fx.value) * m)
		"purity":
			var e: String = c.linh_can.weakest_element(gd)
			var before_p: float = c.linh_can.purity(e)
			c.linh_can.raise_purity(gd, e, purity_gain(float(fx.value), m))
			msg = "%s purity %s -> %s" % [gd.element_label(e), LinhCan.fmt(before_p), LinhCan.fmt(c.linh_can.purity(e))]
			changes.append({"what": "purity", "id": e, "from": before_p, "to": c.linh_can.purity(e)})
		"element_purity":
			var el_t: String = str(fx.get("element", ""))
			var before_ep: float = c.linh_can.purity(el_t)
			c.linh_can.raise_purity(gd, el_t, purity_gain(float(fx.value), m))
			msg = (
				"%s purity %s -> %s"
				% [gd.element_label(el_t), LinhCan.fmt(before_ep), LinhCan.fmt(c.linh_can.purity(el_t))]
			)
			changes.append({"what": "purity", "id": el_t, "from": before_ep, "to": c.linh_can.purity(el_t)})
		"dual_cleanse":
			var before_dd: float = c.dan_doc
			var before_dtm: float = c.tam_ma
			c.dan_doc = maxf(c.dan_doc + float(fx.get("dan_doc", 0.0)) * m, 0.0)
			c.tam_ma = maxf(c.tam_ma + float(fx.get("tam_ma", 0.0)) * m, 0.0)
			msg = "đan độc %.0f -> %.0f, tâm ma %.0f -> %.0f" % [before_dd, c.dan_doc, before_dtm, c.tam_ma]
	var tox: float = CharacterRules.add_dan_doc(c, gd, sheet, float(recipe.toxicity))
	c.pill_uses[item.template] = int(c.pill_uses.get(item.template, 0)) + 1
	item["qty"] = int(item.qty) - 1
	if int(item.qty) <= 0:
		db.remove("items", item_id)
	return {"ok": true, "message": "You swallow %s: %s (effect x%.2f; đan độc +%.1f)." % [item.name, msg, m, tox], "tu_vi": tu_vi, "potency": potency, "changes": changes}
