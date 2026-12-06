extends DaoTestSuite
## Live Tier-2 L10n provenance lore coverage test for Act IX (1,569/1,569 live IDs):
## - Asserts all 666 items_named, 269 items_cong_phap templates, and 634 combat_library arts
##   resolve non-empty VI and EN lore via Loc.resolve_optional_data(domain, id, "lore")
##   with 45 <= len <= 260, VI != EN, zero "[MISSING:" sentinels, and zero bare "chân truyền".
## - Asserts tier.* records, "tier.0", "basic", and unknown/procedural IDs return "" silently.


func _make_live_loc() -> Loc:
	var gd := game_data()
	var cfg: Dictionary = gd.file("l10n_config").duplicate(true)
	return Loc.new(cfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)


func _collect_live_domain_ids() -> Dictionary:
	var gd := game_data()
	var named_ids: Array[String] = []
	for rec in Array(gd.file("items_named").get("named", [])):
		if rec is Dictionary and str((rec as Dictionary).get("id", "")) != "":
			named_ids.append(str((rec as Dictionary)["id"]))

	var cp_ids: Array[String] = []
	for rec in Array(gd.file("items_cong_phap").get("templates", [])):
		if rec is Dictionary and str((rec as Dictionary).get("id", "")) != "":
			cp_ids.append(str((rec as Dictionary)["id"]))

	var art_ids: Array[String] = []
	var arts_v: Variant = gd.file("combat_library").get("arts", {})
	if arts_v is Dictionary:
		for k in (arts_v as Dictionary).keys():
			art_ids.append(str(k))

	return {
		"items_named": named_ids,
		"items_cong_phap": cp_ids,
		"combat_library": art_ids,
	}


func test_all_1569_live_ids_resolve_clean_vi_and_en_provenance_lore() -> void:
	var by_domain: Dictionary = _collect_live_domain_ids()
	var named_ids: Array[String] = by_domain["items_named"]
	var cp_ids: Array[String] = by_domain["items_cong_phap"]
	var art_ids: Array[String] = by_domain["combat_library"]
	assert_eq(named_ids.size(), 666, "live items_named count == 666")
	assert_eq(cp_ids.size(), 269, "live items_cong_phap template count == 269")
	assert_eq(art_ids.size(), 634, "live combat_library art count == 634")
	assert_eq(named_ids.size() + cp_ids.size() + art_ids.size(), 1569, "total live lore IDs == 1,569")

	var loc_vi: Loc = _make_live_loc()
	loc_vi.set_locale("vi")
	var loc_en: Loc = _make_live_loc()
	loc_en.set_locale("en")

	var failures: PackedStringArray = PackedStringArray()
	var checked: int = 0
	for domain in ["items_named", "items_cong_phap", "combat_library"]:
		for eid in by_domain[domain]:
			checked += 1
			var l_vi: String = loc_vi.resolve_optional_data(domain, eid, "lore")
			var l_en: String = loc_en.resolve_optional_data(domain, eid, "lore")
			if l_vi.is_empty():
				failures.append("%s:%s empty VI lore" % [domain, eid])
			elif l_vi.length() < 45 or l_vi.length() > 260:
				failures.append("%s:%s VI len=%d outside 45..260" % [domain, eid, l_vi.length()])
			if l_en.is_empty():
				failures.append("%s:%s empty EN lore" % [domain, eid])
			elif l_en.length() < 45 or l_en.length() > 260:
				failures.append("%s:%s EN len=%d outside 45..260" % [domain, eid, l_en.length()])
			if l_vi == l_en:
				failures.append("%s:%s VI == EN" % [domain, eid])
			if l_vi.contains("[MISSING:") or l_en.contains("[MISSING:"):
				failures.append("%s:%s contains [MISSING: sentinel" % [domain, eid])
			if l_vi.to_lower().contains("chân truyền") or l_en.to_lower().contains("chân truyền"):
				failures.append("%s:%s contains bare chân truyền" % [domain, eid])

	assert_eq(checked, 1569, "checked all 1,569 live IDs")
	assert_true(
		failures.is_empty(),
		"Expected 0 live provenance lore failures, got %d (first 10: %s)"
		% [failures.size(), "; ".join(failures.slice(0, 10))]
	)


func test_procedural_tier_and_absent_ids_return_empty_silently_and_pseudo_wraps() -> void:
	var loc: Loc = _make_live_loc()
	for lang in ["vi", "en"]:
		loc.set_locale(lang)
		assert_eq(loc.resolve_optional_data("items_cong_phap", "tier.0", "lore"), "", "tier.0 silent empty (%s)" % lang)
		for tid in ["tier.hoang", "tier.huyen", "tier.dia", "tier.thien"]:
			assert_eq(
				loc.resolve_optional_data("items_cong_phap", tid, "lore"),
				"",
				"%s silent empty (%s)" % [tid, lang]
			)
		assert_eq(loc.resolve_optional_data("combat_library", "basic", "lore"), "", "basic art silent empty (%s)" % lang)
		assert_eq(
			loc.resolve_optional_data("items_named", "nonexistent_act9_probe", "lore"),
			"",
			"unknown named ID silent empty (%s)" % lang
		)
		assert_eq(
			loc.resolve_optional_data("items_cong_phap", "nonexistent_act9_probe", "lore"),
			"",
			"unknown tech ID silent empty (%s)" % lang
		)
		assert_eq(
			loc.resolve_optional_data("combat_library", "nonexistent_act9_probe", "lore"),
			"",
			"unknown art ID silent empty (%s)" % lang
		)

	loc.set_locale(Loc.PSEUDO_LOCALE)
	var pseudo_hit: String = loc.resolve_optional_data("items_named", "blade-edge-hiding-robe", "lore")
	assert_true(
		pseudo_hit.begins_with("««") and pseudo_hit.ends_with("»»"),
		"en_PSEUDO wraps live blade-edge-hiding-robe lore: %s" % pseudo_hit
	)
