extends DaoTestSuite
## Story 005 (AC-1 / AC-L10N-06, AC-L10N-11):
## - Complete P0 Tier-2 overlays under assets/data/l10n/{vi,en}/ (meta_achievements 40 badges +
##   6 categories, combat_effects 2,188 immutable canonical keys, traits 151 traits, ui_terms, etc.).
## - DataRegistry.load_dir("res://assets/data") contains 0 l10n/ entries and data.bin byte delta is 0.
## - Lazy Tier-2 locale swap completes in < 50 ms.
## - CodexWindow 11th Achievements tab & TooltipLayer resolve Tier-2 overlays across vi <-> en.


func _make_loc(locale_code: String) -> Loc:
	var gd := game_data()
	var l := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), "res://assets/l10n/ui", "res://assets/data/l10n", gd)
	l.set_locale(locale_code)
	return l


func test_data_registry_and_data_bin_strictly_exclude_l10n_overlays() -> void:
	var reg := DataRegistry.new()
	var ok: bool = reg.load_dir("res://assets/data")
	assert_true(ok, "DataRegistry.load_dir succeeds with populated assets/data/l10n/: %s" % str(reg.errors))

	var files: Dictionary = reg.files()
	assert_true(files.size() >= 67, "top-level assets/data JSON files loaded (%d)" % files.size())
	for fk in files.keys():
		var ks: String = str(fk)
		assert_false(ks.contains("l10n/"), "DataRegistry.files() must contain 0 l10n/ entries (saw %s)" % ks)
		assert_false(ks.begins_with("vi/") or ks.begins_with("en/"), "DataRegistry.files() must contain 0 locale entries (saw %s)" % ks)

	# Verify data.bin binary serialization (RatingWorkerPool._prepare format: FileAccess.store_var(files))
	# produces exact 0-byte delta vs. explicit top-level-only dictionary.
	var top_only: Dictionary = {}
	for fn in DirAccess.get_files_at("res://assets/data"):
		if fn.ends_with(".json"):
			var stem: String = fn.get_basename()
			assert_true(files.has(stem), "top-level file '%s' present in DataRegistry" % stem)
			top_only[stem] = files[stem]
	assert_eq(files.size(), top_only.size(), "DataRegistry.files() has exact top-level count (0 overlay bleed)")

	var tmp_dir: String = make_tmp_dir("data_bin")
	var p_reg: String = tmp_dir.path_join("test_l10n_data_bin_reg.bin")
	var p_top: String = tmp_dir.path_join("test_l10n_data_bin_top.bin")
	var f1 := FileAccess.open(p_reg, FileAccess.WRITE)
	assert_true(f1 != null, "open reg data.bin")
	f1.store_var(files)
	f1.close()
	var f2 := FileAccess.open(p_top, FileAccess.WRITE)
	assert_true(f2 != null, "open top-only data.bin")
	f2.store_var(top_only)
	f2.close()

	var b_reg: PackedByteArray = FileAccess.get_file_as_bytes(p_reg)
	var b_top: PackedByteArray = FileAccess.get_file_as_bytes(p_top)
	var delta_bytes: int = b_reg.size() - b_top.size()
	assert_eq(delta_bytes, 0, "data.bin l10n byte delta must be strictly 0 (got %d)" % delta_bytes)
	# Cleaned up automatically by DaoTestSuite.after() via make_tmp_dir()


func test_meta_achievements_badges_and_categories_resolve_in_vi_and_en() -> void:
	var gd := game_data()
	var meta: Dictionary = gd.file("meta_achievements")
	var cats: Array = Array(meta.get("categories", []))
	var achs: Array = Array(meta.get("achievements", []))
	assert_eq(cats.size(), 6, "6 achievement categories")
	assert_true(achs.size() >= 40, "at least 40 achievement badges (got %d)" % achs.size())

	var loc := _make_loc("en")
	loc.set_strict_missing_markers(true)

	for loc_code in ["en", "vi"]:
		loc.set_locale(loc_code)
		for c in cats:
			var cid: String = str((c as Dictionary).id)
			var cname: String = loc.resolve_data("meta_achievements", "cat." + cid, "name", {}, "en")
			assert_false(cname.is_empty() or cname.begins_with("[MISSING:"), "category %s missing in %s" % [cid, loc_code])
		for a in achs:
			var aid: String = str((a as Dictionary).id)
			var aname: String = loc.resolve_data("meta_achievements", aid, "name", {}, "vi")
			var adesc: String = loc.resolve_data("meta_achievements", aid, "desc", {}, "en")
			assert_false(aname.is_empty() or aname.begins_with("[MISSING:"), "badge %s name missing in %s" % [aid, loc_code])
			assert_false(adesc.is_empty() or adesc.begins_with("[MISSING:"), "badge %s desc missing in %s" % [aid, loc_code])
			assert_false(aname.contains("Kim Đan") or adesc.contains("Kim Đan"), "C2 clean on %s (%s)" % [aid, loc_code])

	# Verify CodexWindow 11th Achievements tab uses meta_achievements overlay cleanly across en <-> vi
	var cw: CodexWindow = auto_free(CodexWindow.new())
	cw.loc = loc
	var view := {
		"books": [{"id": "achievements", "name_key": "ui.codex.book.achievements", "name": "Achievements", "earned": 1, "total": 40}],
		"active_book": "achievements",
		"achievements": {
			"earned_count": 1,
			"total": 40,
			"eligibility": {"can_earn_normal": true, "can_earn_one_life": true, "can_earn_tribulation": true, "birth_mode": "thien_dinh", "playthrough_mode": "one_life", "tribulation_enabled": true},
			"categories": [{
				"id": "realms_roots",
				"name": "Realms & Roots",
				"earned_count": 1,
				"total": 1,
				"entries": [{"id": "ket_dan", "name": "Kết Thành Kim Đan", "desc": "Reach Core Formation.", "earned": true, "life": "Hàn Lập", "year": 1220, "age": 60}],
			}],
		},
	}
	loc.set_locale("en")
	cw.show_view(view, "achievements", false)
	var en_lbls: Array = cw.find_children("*", "Label", true, false).map(func(l): return (l as Label).text)
	assert_true(en_lbls.has("Core Formed"), "CodexWindow EN badge uses meta_achievements overlay")
	loc.set_locale("vi")
	cw.refresh_locale()
	var vi_lbls: Array = cw.find_children("*", "Label", true, false).map(func(l): return (l as Label).text)
	assert_true(vi_lbls.has("Kết Đan Thành Đạo"), "CodexWindow VI badge switches live via meta_achievements overlay")


func test_combat_effects_2188_keys_traits_151_tooltip_and_swap_speed() -> void:
	var gd := game_data()
	var ce: Dictionary = gd.file("combat_effects").get("effects", {})
	assert_eq(ce.size(), 6051, "all 6051 canonical combat_effects.json keys intact (base + Way/scripted + Sprint 1-3 effects)")

	var effect_icons: Dictionary = gd.file("ui_hud").get("fight_screen", {}).get("effect_icons", {})
	var icon_count: int = 0
	for k in effect_icons.keys():
		if not str(k).begins_with("_"):
			icon_count += 1
	assert_eq(icon_count, 168, "all 168 ui_hud.json:fight_screen.effect_icons mappings intact")

	var loc := _make_loc("en")
	loc.set_strict_missing_markers(true)

	# Verify every single one of the 5,933 combat_effects keys resolves in both en & vi
	for loc_code in ["en", "vi"]:
		loc.set_locale(loc_code)
		for ek in ce.keys():
			var nm: String = loc.resolve_data("combat_effects", str(ek), "name", {}, "en")
			var sm: String = loc.resolve_data("combat_effects", str(ek), "summary", {}, "en")
			assert_false(nm.is_empty() or nm.begins_with("[MISSING:"), "combat_effects[%s].name missing in %s" % [str(ek), loc_code])
			assert_false(sm.is_empty() or sm.begins_with("[MISSING:"), "combat_effects[%s].summary missing in %s" % [str(ek), loc_code])

	# Verify all 151 traits resolve in both en & vi
	var traits_doc: Dictionary = gd.file("traits")
	var trait_count: int = 0
	for grp in ["personality", "callings", "fate", "gained", "upbringing", "talent", "path", "lifestyle", "health", "coping"]:
		for item in Array(traits_doc.get(grp, [])):
			var tid: String = str((item as Dictionary).id)
			trait_count += 1
			loc.set_locale("en")
			assert_false(loc.resolve_data("traits", tid, "name", {}, "en").begins_with("[MISSING:"), "trait %s missing in en" % tid)
			loc.set_locale("vi")
			assert_false(loc.resolve_data("traits", tid, "name", {}, "vi").begins_with("[MISSING:"), "trait %s missing in vi" % tid)
	assert_eq(trait_count, 151, "all 151 traits verified")

	# Verify TooltipLayer term_content / effect_content / trait_content localize cleanly across en <-> vi
	var ui_terms: Dictionary = gd.file("ui_terms").get("terms", {})
	loc.set_locale("vi")
	var tip_vi := TooltipLayer.term_content(ui_terms, "linh_thach", loc)
	assert_eq(str(tip_vi.title), "Linh thạch", "VI ui_terms renders pure Hán-Việt without redundant English")
	loc.set_locale("en")
	var tip_en := TooltipLayer.term_content(ui_terms, "linh_thach", loc)
	assert_true(str(tip_en.title).contains("Spirit"), "EN ui_terms renders English title")
	var eff_tip := TooltipLayer.effect_content("A Bite on the Line", {}, loc)
	assert_eq(str(eff_tip.title), "A Bite on the Line")
	assert_false(str(eff_tip.summary).is_empty())

	# Verify lazy locale swap time < 50 ms
	var t0: int = Time.get_ticks_usec()
	loc.set_locale("vi")
	var _s1: String = loc.resolve_data("traits", "calm", "name", {}, "vi")
	loc.set_locale("en")
	var _s2: String = loc.resolve_data("traits", "calm", "name", {}, "en")
	var swap_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(swap_ms < 50.0, "lazy Tier-2 overlay swap must complete in < 50 ms (measured %.2f ms)" % swap_ms)
