extends DaoTestSuite
## Phase B2 verification: 15 suffix-derived Hán-Việt leader titles, 6 added cast ranks,
## 10 reusable archetype_dials presets, 50/50 sect cong_phap teaching coverage,
## all 7 Great Sects' named Year-0 Wonders with EN+VI lore, and SectWindow display.


static func _collect_texts(root: Node) -> String:
	var out: PackedStringArray = []
	for l in root.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	for b in root.find_children("*", "Button", true, false):
		out.append((b as Button).text)
	for lb in root.find_children("*", "LinkButton", true, false):
		out.append((lb as LinkButton).text)
	return "\n".join(out)


func test_all_15_suffix_leader_titles_and_50_sect_coverage() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.file("sects_members")
	var by_suf: Dictionary = Dictionary(cfg.get("leader_title_by_suffix", {}))
	assert_eq(by_suf.size(), 15, "exact 15 sect suffixes configured in leader_title_by_suffix")

	var cases: Array = [
		["Thiên Xu Tông", "Sect Head", "Tông Chủ"],
		["Phượng Minh Cung", "Palace Master", "Cung Chủ"],
		["Băng Tâm Các", "Pavilion Master", "Các Chủ"],
		["Thính Vũ Lâu", "Tower Master", "Lâu Chủ"],
		["Lê Hoa Am", "Abbess", "Am Chủ"],
		["Vân Khởi Quán", "Abbot", "Quán Chủ"],
		["Hàm Nguyệt Trang", "Manor Lord", "Trang Chủ"],
		["Thải Chi Cốc", "Valley Master", "Cốc Chủ"],
		["Thiên Bảo Trai", "Studio Master", "Trai Chủ"],
		["Vạn Hác Viện", "Academy Master", "Viện Chủ"],
		["Nam Phố Đường", "Hall Master", "Đường Chủ"],
		["Thối Tinh Môn", "Gate Master", "Môn Chủ"],
		["Ngạo Tuyết Phái", "School Master", "Chưởng Môn"],
		["Trúc Thực Viên", "Garden Master", "Viên Chủ"],
		["Trạc Anh Đài", "Terrace Master", "Đài Chủ"],
	]
	for row in cases:
		var sname: String = str(row[0])
		var want_en: String = str(row[1])
		var want_vi: String = str(row[2])
		assert_eq(SectMembers.leader_title_for_sect(gd, sname, "en"), want_en, "%s EN title" % sname)
		assert_eq(SectMembers.leader_title_for_sect(gd, sname, "vi"), want_vi, "%s VI title" % sname)
		assert_eq(
			SectMembers.leader_title_for_sect(gd, sname, ""),
			"%s (%s)" % [want_en, want_vi],
			"%s bilingual title" % sname
		)
		assert_eq(SectMembers.rank_title(gd, "tong_chu", sname, "vi"), want_vi, "%s rank_title tong_chu VI" % sname)

	# Verify every one of the 50 canonical sects resolves to an explicit suffix entry.
	var sects: Array = Array(gd.file("world_history").get("sects", []))
	assert_eq(sects.size(), 50, "50 canonical sects in world_history.json")
	for raw_s in sects:
		var s: Dictionary = raw_s as Dictionary
		var pair: Dictionary = SectMembers.leader_title_pair(gd, str(s.get("name", "")))
		assert_true(
			by_suf.has(str(pair.get("suffix", ""))),
			"sect %s matched suffix %s" % [str(s.get("name", "")), str(pair.get("suffix", ""))]
		)
		assert_false(str(pair.get("en", "")).is_empty())
		assert_false(str(pair.get("vi", "")).is_empty())


func test_six_added_cast_ranks_and_backward_compatible_ladder() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var sm := SectMembers.new(gd, db)
	var added_ranks: Array[String] = [
		"tap_dich",
		"chap_su",
		"chan_truyen",
		"thai_thuong",
		"khach_khanh",
		"retired_head",
	]
	for rk in added_ranks:
		var rn: String = sm.rank_name(rk)
		assert_true(rn != rk and not rn.is_empty(), "rank_names resolves added cast rank '%s' -> '%s'" % [rk, rn])
		var en_t: String = SectMembers.rank_title(gd, rk, "", "en")
		var vi_t: String = SectMembers.rank_title(gd, rk, "", "vi")
		assert_true(en_t != rk and not en_t.is_empty(), "%s has EN title '%s'" % [rk, en_t])
		assert_true(vi_t != rk and not vi_t.is_empty(), "%s has VI title '%s'" % [rk, vi_t])
		assert_true(en_t != vi_t, "%s EN '%s' differs from VI '%s'" % [rk, en_t, vi_t])

	# Existing 4-step promotion ladder stays intact and backward compatible.
	assert_eq(sm.next_rank("ngoai_mon"), "noi_mon")
	assert_eq(sm.next_rank("noi_mon"), "truong_lao")
	assert_eq(sm.next_rank("truong_lao"), "tong_chu")
	assert_eq(sm.next_rank("tong_chu"), "")
	assert_eq(sm.rank_name("ngoai_mon"), "outer disciple (ngoại môn)")
	assert_eq(sm.rank_name("tong_chu"), "sect head (tông chủ)")
	assert_eq(sm.rank_name("tong_chu", "Lê Hoa Am"), "Abbess (Am Chủ)")
	assert_eq(SectMembers.rank_title(gd, "truong_lao", "", ""), "Elder (Trưởng Lão)")
	assert_eq(SectMembers.rank_title(gd, "ngoai_mon", "", ""), "Outer Disciple (Ngoại Môn)")
	assert_eq(SectMembers.rank_title(gd, "noi_mon", "", ""), "Inner Disciple (Nội Môn)")


func test_ten_archetype_dials_and_seed_investment_differentiation() -> void:
	var gd: GameData = game_data()
	var cfg: Dictionary = gd.file("sects_members")
	var presets: Dictionary = Dictionary(cfg.get("archetype_dials", {}))
	var required_archetypes: Array[String] = [
		"compact_keeper",
		"orthodox_sword",
		"austere_monastic",
		"ice_heart_order",
		"mercantile_house",
		"herb_alchemy",
		"artisan_forge",
		"beast_taming",
		"demonic_shadow",
		"bloodline_clan",
	]
	assert_eq(presets.size(), 10, "exact 10 archetype_dials presets")
	for ak in required_archetypes:
		assert_true(presets.has(ak), "archetype_dials has '%s'" % ak)
		var pd: Dictionary = Dictionary(presets[ak])
		for dk in ["tax", "expansion", "openness", "war_readiness", "recruitment"]:
			assert_true(pd.has(dk), "%s defines dial '%s'" % [ak, dk])
			var dv: int = int(pd[dk])
			assert_true(dv >= 0 and dv <= 4, "%s.%s in [0, 4] (got %d)" % [ak, dk, dv])

	# Seed investment applies differentiated archetype dials and falls back cleanly to default_dials.
	var db := WorldDB.new()
	var s_tx := {"id": "s_tx", "key": "thien_xu", "doctrine": "compact_keeper", "levels": {"holdings": 2, "institutions": 2, "military": 2, "trade": 2}}
	var s_lh := {"id": "s_lh", "key": "le_hoa", "levels": {"holdings": 2, "institutions": 2, "military": 2, "trade": 2}}
	var s_tv := {"id": "s_tv", "key": "thinh_vu", "levels": {"holdings": 2, "institutions": 2, "military": 2, "trade": 2}}
	var s_unk := {"id": "s_unk", "key": "unknown_synthetic", "levels": {"holdings": 2, "institutions": 2, "military": 2, "trade": 2}}
	for s in [s_tx, s_lh, s_tv, s_unk]:
		db.put("sects", s)
	SectEconomy.seed_investment(gd, db)

	assert_eq(int(s_tx["dials"]["expansion"]), 1, "compact_keeper caps expansion to 1")
	assert_eq(int(s_lh["dials"]["openness"]), 1, "austere_monastic starts low openness")
	assert_eq(int(s_tv["dials"]["war_readiness"]), 4, "demonic_shadow starts high war_readiness")
	assert_true(s_lh["dials"] != s_tv["dials"], "differentiated sects do not start at identical dials")
	assert_eq(s_unk["dials"], Dictionary(cfg.get("default_dials", {})), "unknown sect falls back to default_dials")


func test_all_50_sects_mapped_in_sects_teaching_cong_phap_with_valid_ids() -> void:
	var gd: GameData = game_data()
	var sects: Array = Array(gd.file("world_history").get("sects", []))
	var cp_map: Dictionary = Dictionary(gd.file("sects_teaching").get("cong_phap", {}))
	var valid_ids: Dictionary = {}
	for raw_t in Array(gd.cong_phap_file().get("templates", [])):
		if raw_t is Dictionary:
			valid_ids[str((raw_t as Dictionary).get("id", ""))] = true

	var factory := ItemFactory.new(gd)
	for raw_s in sects:
		var s: Dictionary = raw_s as Dictionary
		var skey: String = str(s.get("key", ""))
		assert_true(cp_map.has(skey), "sects_teaching.json['cong_phap'] includes sect '%s'" % skey)
		var entries: Array = SectMembers.taught_cong_phap(gd, skey)
		assert_true(
			entries.size() >= 1 and entries.size() <= 3,
			"sect '%s' maps 1..3 cong_phap manuals (got %d)" % [skey, entries.size()]
		)
		for raw_e in entries:
			var ed: Dictionary = raw_e as Dictionary
			var cid: String = str(ed.get("id", ""))
			assert_true(valid_ids.has(cid), "sect '%s' cong_phap '%s' exists in items_cong_phap.json" % [skey, cid])
		var manuals: Array = factory.sect_cong_phap_manuals(skey, "tong_chu")
		assert_eq(manuals.size(), entries.size(), "ItemFactory resolves all manuals for '%s'" % skey)


func test_all_10_great_project_kinds_and_all_7_great_sect_named_wonders() -> void:
	var gd: GameData = game_data()
	var errs: PackedStringArray = GreatProjects.validate_config(gd)
	assert_true(errs.is_empty(), "GreatProjects.validate_config passes with 0 errors: %s" % str(errs))

	# All 10 kinds have non-blank EN/VI names and descriptions.
	var ks: Dictionary = GreatProjects.kinds(gd)
	assert_eq(ks.size(), 10, "exact 10 great project kinds")
	for k in GreatProjects.CANONICAL_KINDS:
		var kd: Dictionary = GreatProjects.kind_def(gd, k)
		for field in ["name", "name_en", "name_vi", "desc", "desc_en", "desc_vi"]:
			assert_false(str(kd.get(field, "")).strip_edges().is_empty(), "kind '%s' has non-blank '%s'" % [k, field])

	# All 12 Year-0 starting projects have EN+VI custom names & 2-line lore, and all 7 Great Sects have >= 1 Wonder.
	var sp_list: Array = GreatProjects.starting_projects_cfg(gd)
	assert_eq(sp_list.size(), 12, "8 original + 4 Great Sect starting Wonders == 12")
	var by_cid: Dictionary = {}
	var great_covered: Dictionary = {}
	for raw_e in sp_list:
		var e: Dictionary = raw_e as Dictionary
		var cid: int = int(e.get("continent_id", -1))
		by_cid[cid] = e
		var fkey: String = str(e.get("founder_sect_key", ""))
		if fkey != "":
			great_covered[fkey] = true
		assert_false(str(e.get("custom_name_en", "")).strip_edges().is_empty(), "cid=%d has custom_name_en" % cid)
		assert_false(str(e.get("custom_name_vi", "")).strip_edges().is_empty(), "cid=%d has custom_name_vi" % cid)
		assert_false(str(e.get("lore_en", "")).strip_edges().is_empty(), "cid=%d has lore_en" % cid)
		assert_false(str(e.get("lore_vi", "")).strip_edges().is_empty(), "cid=%d has lore_vi" % cid)

	for gkey in ["thien_xu", "tung_dao", "lac_ha", "thinh_vu", "bang_tam", "thuy_vi", "phuong_minh"]:
		assert_true(great_covered.has(gkey), "Great Sect '%s' has a Year-0 named Wonder" % gkey)

	# Spot-check the 4 newly added Great Sect iconic Wonders & place_overrides.
	assert_eq(str(by_cid[214]["custom_name_vi"]), "Ngọc Hồ Đại Trận")
	assert_eq(str(by_cid[214]["custom_name_en"]), "Jade Vessel Grand Array")
	assert_eq(str(by_cid[449]["custom_name_vi"]), "Phượng Minh Linh Tháp")
	assert_eq(str(by_cid[874]["custom_name_vi"]), "Tế Vũ Thính Tâm Lâu")
	assert_eq(str(by_cid[1110]["custom_name_vi"]), "Thanh Loan Bách Thảo Viên")
	assert_true(GreatProjects.place_overrides_for(gd, 214).has("tu_linh_dai_tran"))
	assert_true(GreatProjects.place_overrides_for(gd, 449).has("tinh_that"))
	assert_true(GreatProjects.place_overrides_for(gd, 874).has("ho_thanh_dai_tran"))
	assert_true(GreatProjects.place_overrides_for(gd, 1110).has("linh_dien"))

	# Verify display helpers resolve custom Wonder names & lore in EN and VI.
	var rec_bt: Dictionary = GreatProjects.make_record("l_bt", 214, "v_bt", "tu_linh_dai_tran", 4, {
		"custom_name_en": str(by_cid[214]["custom_name_en"]),
		"custom_name_vi": str(by_cid[214]["custom_name_vi"]),
		"lore_en": str(by_cid[214]["lore_en"]),
		"lore_vi": str(by_cid[214]["lore_vi"]),
	})
	assert_eq(GreatProjects.project_display_name(gd, rec_bt, "vi"), "Ngọc Hồ Đại Trận")
	assert_eq(GreatProjects.project_display_name(gd, rec_bt, "en"), "Jade Vessel Grand Array")
	assert_true(GreatProjects.project_lore(gd, rec_bt, "en").contains("Tần Ngưng Sương"))
	assert_true(GreatProjects.project_lore(gd, rec_bt, "vi").contains("Tần Ngưng Sương"))


func test_sect_window_renders_suffix_leader_title_and_custom_wonder() -> void:
	var gd: GameData = game_data()
	var loc := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)

	var v_le_hoa := {
		"mode": "outsider",
		"in_sect": false,
		"sect": {
			"id": "s_lh", "key": "le_hoa", "name": "Lê Hoa Am", "name_han": "梨花庵",
			"gloss": "Hermitage of the Pear Blossom", "kind": "minor", "alignment_name": "Chính đạo",
			"specialty": "kiem_tu", "specialty_name": "Kiếm tu", "status": "active", "founded_year": 600,
			"seat": {"id": "pl_lh", "name": "Lê Hoa Am"}, "seat_art": 184, "region": "Ngọc Hồ Sơn",
			"head": {"id": "p_lh", "name": "Thái Lê Tuyết", "realm_label": "Kết Đan"},
			"members": 19, "treasury": 5000, "levels": {}, "regions": [], "liege": {"id": "", "name": ""},
		},
		"join": {"here": true, "ok": false, "reasons": [], "standing": 0.0},
		"others": [],
		"great": [],
	}
	var w_lh: SectWindow = auto_free(SectWindow.new())
	w_lh.loc = loc
	add_child(w_lh)
	loc.set_locale("en")
	w_lh.show_view(v_le_hoa, "", false)
	var en_lh: String = _collect_texts(w_lh.body)
	assert_true(en_lh.contains("Abbess: Thái Lê Tuyết"), "Lê Hoa Am EN head shows Abbess: %s" % en_lh)
	loc.set_locale("vi")
	w_lh.refresh_locale()
	var vi_lh: String = _collect_texts(w_lh.body)
	assert_true(vi_lh.contains("Am Chủ: Thái Lê Tuyết"), "Lê Hoa Am VI head shows Am Chủ: %s" % vi_lh)

	var v_bt := {
		"mode": "outsider",
		"in_sect": false,
		"sect": {
			"id": "s_bt", "key": "bang_tam", "name": "Băng Tâm Các", "name_han": "冰心閣",
			"gloss": "Pavilion of the Ice Heart", "kind": "great", "alignment_name": "Chính đạo",
			"specialty": "kiem_tu", "specialty_name": "Kiếm tu", "status": "active", "founded_year": 470,
			"seat": {"id": "pl_bt", "name": "Băng Tâm Các"}, "seat_art": 214, "region": "Ngọc Hồ Sơn",
			"head": {"id": "p_bt", "name": "Sở Ngọc Hồ", "realm_label": "Nguyên Anh"},
			"members": 117, "treasury": 80000, "levels": {}, "regions": ["Ngọc Hồ Sơn"], "liege": {"id": "", "name": ""},
		},
		"join": {"here": true, "ok": false, "reasons": [], "standing": 0.0},
		"others": [],
		"great": [],
	}
	var w_bt: SectWindow = auto_free(SectWindow.new())
	w_bt.loc = loc
	add_child(w_bt)
	loc.set_locale("en")
	w_bt.show_view(v_bt, "", false)
	var en_bt: String = _collect_texts(w_bt.body)
	assert_true(en_bt.contains("Pavilion Master: Sở Ngọc Hồ"), "Băng Tâm Các EN head shows Pavilion Master")
	assert_true(en_bt.contains("Jade Vessel Grand Array"), "Băng Tâm Các EN shows custom Wonder name")
	assert_true(en_bt.contains("Tần Ngưng Sương"), "Băng Tâm Các EN shows Wonder lore")
	loc.set_locale("vi")
	w_bt.refresh_locale()
	var vi_bt: String = _collect_texts(w_bt.body)
	assert_true(vi_bt.contains("Các Chủ: Sở Ngọc Hồ"), "Băng Tâm Các VI head shows Các Chủ")
	assert_true(vi_bt.contains("Ngọc Hồ Đại Trận"), "Băng Tâm Các VI shows custom Wonder name")
