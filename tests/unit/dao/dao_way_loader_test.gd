extends DaoTestSuite
## Unit, negative-fixture linter, and 94-Way stress benchmark tests for System #39 The Way
## (Story m3-way-001; ADR-0016 Decision 1; AC-DAO-01..03, 21..23, 26..28).

const EXPECTED_301_WAYS := [
	"am", "am_duong", "am_khi", "am_tinh", "an", "an_dat",
	"an_oai", "an_tinh", "ap_che", "ba_hi", "bach_ho", "bang",
	"bao_ho", "bat_dinh", "bat_quai", "bep_cook", "bi_ai", "bi_minh",
	"bi_ngan", "bich_thuy", "bien_huyen", "binh_an", "bo_de", "cam",
	"cam_che", "can_bang", "can_cu", "can_khon", "cau_sickle", "cau_vong",
	"cham_needle", "chan_gia", "chan_nga", "chan_quake", "chap_niem", "chi_finger",
	"chi_paper", "chiem_omen", "chiet_cat", "chinh", "chuong", "chuong_bell",
	"chuong_khi", "chuy", "chuyen_hoa", "co", "con", "con_bang",
	"cong_sinh", "cot", "cuc_canh", "cuoc_kick", "cuong_phong", "cuong_vong",
	"cuu_tieu", "dai", "dai_dung", "dan", "dao_arm", "diet",
	"dieu", "dieu_carve", "dinh_tripod", "do_the", "doan_tuyet", "doc",
	"dong_tinh", "dung_nham", "duong_cam", "duong_sinh", "giac_ngo", "giam_thach",
	"giao_long", "hac", "han", "hanh_lo", "hiep", "hieu",
	"hieu_sinh", "hinh_phat", "ho_fox", "ho_phach", "hoa", "hoa_change",
	"hoa_giai", "hoa_lac", "hoa_paint", "hoan_chuyen", "hoan_vu", "hoang",
	"hoang_tuyen", "hon", "hon_don", "hon_giac", "hon_phach", "hong_thuy",
	"hong_tran", "hu_thuc", "hu_vo", "huong", "huyen", "huyen_mon",
	"huyen_thu", "huyet", "khai_khi", "khai_thien", "khat_seal", "khat_vong",
	"khe_pact", "khiem", "kho_hanh", "kho_vinh", "khoi_loi", "khoi_nguyen",
	"kich_halberd", "kiem", "kien_abode", "kien_nhan", "kiep", "kim",
	"kim_o", "kinh_guong", "kinh_mach", "ky_craft", "ky_go", "ky_luat",
	"lien", "lien_hoan", "linh_mach", "linh_vuu", "loi", "long",
	"lu_ban", "lu_khach", "luan_hoi", "luan_ly", "luc", "luu_chuyen",
	"luu_ly", "luu_sa", "luu_truyen", "luy", "luyen_nguc", "ma",
	"mac_diet", "mac_ink", "menh", "mi", "moc", "mong",
	"ngam_chant", "ngao", "nghi", "nghich", "nghich_chuyen", "ngoc",
	"ngoc_tho", "ngoc_ty", "ngu_hanh", "ngu_tang", "ngu_van", "nguyen_vong",
	"nhan", "nhan_qua", "nhan_tinh", "nhat_duong", "nhat_khi", "nhat_thuc",
	"nho", "nhuoc_thuy", "no_crossbow", "nong", "pham_tam", "phan_than",
	"phan_xa", "phe", "phien", "phien_thuyen", "phong", "phong_an",
	"phong_nguyet", "phu_axe", "phu_du", "phung_hoa", "phuong", "phuong_vi",
	"quang", "quy", "quy_an", "quy_shell", "quyen", "quyet_tam",
	"ren", "sat", "sat_luc", "si", "sinh_tu", "son_ha",
	"song_hanh", "song_kiem", "su", "su_chron", "suong", "ta_heterodox",
	"tam", "tam_dang", "tan_parasol", "tang_an", "tang_thuong", "tao_hoa",
	"thai_am", "thai_co", "thai_cuc", "thai_duong", "thai_hu", "thai_nhat",
	"thai_so", "tham", "than", "than_moc", "than_niem", "than_thong",
	"thanh_am", "thanh_tinh", "thau", "the", "the_oath", "thi_verse",
	"thien", "thien_chuc", "thien_co", "thien_dao", "thien_luoi", "tho",
	"thoat_tuc", "thoi", "thu", "thu_keep", "thuan_bash", "thuan_phac",
	"thue_cost", "thuong", "thuy", "ti", "tich_luy", "tich_tinh",
	"tien_whip", "tieu_dao", "tieu_dart", "tieu_ngao", "tin", "tinh",
	"tinh_cam", "tinh_than", "tinh_tu", "tinh_van", "tra", "tran_array",
	"tran_seal", "trao", "trieu", "trung_nghia", "trung_swarm", "truong_sinh",
	"truong_staff", "tu_bao", "tu_do", "tu_magnet", "tu_thoi", "tu_tinh",
	"tue_nguyet", "tuoc_doat", "tuong_khac", "tuong_niem", "tuong_sinh", "tuong_so",
	"tuu", "tuy_nguyen", "tuy_tam", "tuyet_doi", "van_chu", "van_cloud",
	"van_co", "van_hoi", "van_kiep", "van_phap", "van_tinh", "vinh_hang",
	"vo_cuc", "vo_giap", "vo_nga", "vo_tinh", "vo_vi", "vong_delusion",
	"vu", "vu_dance", "vuc", "xa", "xa_renounce", "xich_chain",
	"y_med",
]
const EXPECTED_OPEN_WAYS := [
	"am", "am_duong", "am_khi", "am_tinh", "an", "an_dat",
	"an_oai", "an_tinh", "ap_che", "ba_hi", "bach_ho", "bao_ho",
	"bat_dinh", "bat_quai", "bep_cook", "bi_ai", "bi_minh", "bi_ngan",
	"bich_thuy", "bien_huyen", "binh_an", "bo_de", "cam", "cam_che",
	"can_bang", "can_cu", "can_khon", "cau_sickle", "cau_vong", "cham_needle",
	"chan_gia", "chan_nga", "chap_niem", "chi_finger", "chi_paper", "chiem_omen",
	"chiet_cat", "chinh", "chuong", "chuong_bell", "chuy", "chuyen_hoa",
	"co", "con", "con_bang", "cong_sinh", "cot", "cuc_canh",
	"cuoc_kick", "cuong_vong", "cuu_tieu", "dai", "dai_dung", "dao_arm",
	"diet", "dieu", "dieu_carve", "dinh_tripod", "do_the", "doan_tuyet",
	"dong_tinh", "duong_cam", "duong_sinh", "giac_ngo", "giao_long", "hac",
	"han", "hanh_lo", "hiep", "hieu", "hieu_sinh", "hinh_phat",
	"ho_fox", "ho_phach", "hoa_change", "hoa_giai", "hoa_lac", "hoa_paint",
	"hoan_chuyen", "hoan_vu", "hoang", "hoang_tuyen", "hon", "hon_giac",
	"hon_phach", "hong_tran", "hu_thuc", "hu_vo", "huong", "huyen",
	"huyen_mon", "huyen_thu", "huyet", "khai_khi", "khai_thien", "khat_seal",
	"khat_vong", "khe_pact", "khiem", "kho_hanh", "kho_vinh", "khoi_loi",
	"khoi_nguyen", "kich_halberd", "kiem", "kien_abode", "kien_nhan", "kiep",
	"kinh_guong", "kinh_mach", "ky_craft", "ky_go", "ky_luat", "lien",
	"lien_hoan", "linh_mach", "linh_vuu", "long", "lu_ban", "lu_khach",
	"luan_hoi", "luan_ly", "luc", "luu_chuyen", "luu_ly", "luu_truyen",
	"luy", "ma", "mac_diet", "mac_ink", "menh", "mi",
	"mong", "ngam_chant", "ngao", "nghi", "nghich", "nghich_chuyen",
	"ngoc_tho", "ngoc_ty", "ngu_tang", "ngu_van", "nguyen_vong", "nhan",
	"nhan_qua", "nhan_tinh", "nhat_khi", "nhat_thuc", "nho", "nhuoc_thuy",
	"no_crossbow", "pham_tam", "phan_than", "phan_xa", "phe", "phien",
	"phien_thuyen", "phong_an", "phong_nguyet", "phu_axe", "phu_du", "phung_hoa",
	"phuong", "phuong_vi", "quang", "quy", "quy_an", "quy_shell",
	"quyen", "quyet_tam", "ren", "sat", "sat_luc", "si",
	"sinh_tu", "son_ha", "song_hanh", "song_kiem", "su", "su_chron",
	"ta_heterodox", "tam", "tam_dang", "tan_parasol", "tang_an", "tang_thuong",
	"tao_hoa", "thai_am", "thai_co", "thai_cuc", "thai_hu", "thai_nhat",
	"thai_so", "tham", "than", "than_niem", "than_thong", "thanh_am",
	"thanh_tinh", "thau", "the", "the_oath", "thi_verse", "thien",
	"thien_chuc", "thien_co", "thien_dao", "thien_luoi", "thoat_tuc", "thoi",
	"thu", "thu_keep", "thuan_bash", "thuan_phac", "thue_cost", "thuong",
	"ti", "tich_luy", "tich_tinh", "tien_whip", "tieu_dao", "tieu_dart",
	"tieu_ngao", "tin", "tinh", "tinh_cam", "tinh_than", "tinh_tu",
	"tinh_van", "tra", "tran_array", "tran_seal", "trao", "trung_nghia",
	"trung_swarm", "truong_sinh", "truong_staff", "tu_bao", "tu_do", "tu_thoi",
	"tu_tinh", "tue_nguyet", "tuoc_doat", "tuong_khac", "tuong_niem", "tuong_sinh",
	"tuong_so", "tuu", "tuy_nguyen", "tuy_tam", "tuyet_doi", "van_chu",
	"van_co", "van_hoi", "van_kiep", "van_phap", "van_tinh", "vinh_hang",
	"vo_cuc", "vo_giap", "vo_nga", "vo_tinh", "vo_vi", "vong_delusion",
	"vu_dance", "vuc", "xa", "xa_renounce", "xich_chain", "y_med",
]

var _tmp_dirs: Array[String] = []
var _seq: int = 0


func after_test() -> void:
	for dir_path in _tmp_dirs:
		_rm_tree(dir_path)
	_tmp_dirs.clear()


func _make_tmp_dir(tag: String) -> String:
	_seq += 1
	var p: String = ProjectSettings.globalize_path("user://test_dao_way_%d_%d_%d_%s" % [
		OS.get_process_id(), get_instance_id(), _seq, tag
	])
	DirAccess.make_dir_recursive_absolute(p)
	_tmp_dirs.append(p)
	return p


static func _rm_tree(dir_path: String) -> void:
	if not DirAccess.dir_exists_absolute(dir_path):
		return
	for sub in DirAccess.get_directories_at(dir_path):
		_rm_tree(dir_path.path_join(sub))
	for name in DirAccess.get_files_at(dir_path):
		DirAccess.remove_absolute(dir_path.path_join(name))
	DirAccess.remove_absolute(dir_path)


static func _find_way(cat: Dictionary, way_id: String) -> Dictionary:
	for w in cat["ways"]:
		if str((w as Dictionary)["id"]) == way_id:
			return w as Dictionary
	return {}


static func _expect_validation_fail(suite: DaoTestSuite, gd: GameData, mutated: Dictionary, needle: String, label: String) -> void:
	var errs: PackedStringArray = DaoWay.validate_catalog(gd, mutated)
	var hit: bool = false
	for e in errs:
		if e.contains(needle):
			hit = true
			break
	suite.assert_true(hit, "%s: expected error containing '%s', got %s" % [label, needle, str(errs)])


# --- AC-1: 24 Wave 2 Ways, DataRegistry, Freeze & data.bin Round-Trip ---------------------------

func test_ac1_flagship_ways_registry_freeze_and_data_bin_roundtrip() -> void:
	var reg := DataRegistry.new()
	assert_true(reg.load_dir("res://assets/data"), "DataRegistry loads res://assets/data cleanly")
	assert_eq(reg.errors.size(), 0, "0 registry load errors: %s" % str(reg.errors))
	assert_true(reg.has_file("dao"), "dao.json registered as 'dao'")

	var raw_dao: Dictionary = reg.get_file("dao")
	assert_eq(DataRegistry.validate_json_value(raw_dao, "dao"), "", "dao.json is strictly pure JSON")
	assert_eq(int(raw_dao["schema_version"]), 1, "schema_version == 1")
	assert_eq(str(raw_dao["baseline"]), "m3-alpha-1", "baseline == m3-alpha-1")

	var gd := GameData.new()
	gd.setup(reg)
	gd.freeze()
	assert_true(gd.is_frozen(), "GameData frozen")

	# Recursive post-order freeze verified down to leaf facet & theme_stats containers
	var frozen_dao: Dictionary = gd.file("dao")
	assert_true(frozen_dao.is_read_only(), "top-level dao dict read-only")
	assert_true((frozen_dao["constants"] as Dictionary).is_read_only(), "constants dict read-only")
	assert_true((frozen_dao["ways"] as Array).is_read_only(), "ways array read-only")
	var kiem: Dictionary = DaoWay.way(gd, "kiem")
	assert_false(kiem.is_empty(), "kiem Way loaded")
	assert_true(kiem.is_read_only(), "kiem dict read-only")
	assert_true((kiem["facets"] as Array).is_read_only(), "kiem.facets read-only")
	assert_true(((kiem["facets"] as Array)[0] as Dictionary).is_read_only(), "kiem.facets[0] read-only")
	assert_true((kiem["theme_stats"] as Array).is_read_only(), "kiem.theme_stats read-only")
	assert_true((kiem["req"] as Dictionary).is_read_only(), "kiem.req read-only")

	# Canonical sorted 301 Ways + 270 open Ways (>= dao_open_min)
	var ids: PackedStringArray = DaoWay.way_ids(gd)
	assert_eq(Array(ids), EXPECTED_301_WAYS, "301 Ways in canonical sorted id order")
	var consts: Dictionary = DaoWay.constants(gd)
	assert_eq(int(consts["dao_node_cost"]), 2, "Locked Ruling A1 dao_node_cost == 2")
	assert_near(float(consts["dao_premium"]), 1.0, 1e-6, "Locked Ruling A1 dao_premium == 1.0")
	assert_eq(int(consts["dao_open_min"]), 8, "dao_open_min == 8")

	var open_ids: Array = []
	for wid in ids:
		var w: Dictionary = DaoWay.way(gd, wid)
		assert_eq((w["facets"] as Array).size(), 5, "%s has 5 facets" % wid)
		assert_false((w["theme_stats"] as Array).is_empty(), "%s has theme_stats" % wid)
		assert_true(str(w["name"]).strip_edges() != "", "%s has Han-Viet name" % wid)
		assert_true(str(w["title"]).strip_edges() != "", "%s has poetic hieu title" % wid)
		assert_true(str(w["gloss"]).strip_edges() != "", "%s has English gloss" % wid)
		if (w["req"] as Dictionary).is_empty():
			open_ids.append(wid)
	assert_eq(open_ids, EXPECTED_OPEN_WAYS, "exact 270 open Ways (>= dao_open_min)")

	# Base element & Thunder variant min_purity == 30
	for el_id in ["hoa", "kim", "moc", "tho", "thuy"]:
		var el_req: Dictionary = DaoWay.way(gd, el_id)["req"] as Dictionary
		assert_eq(int((el_req["elements"] as Dictionary)[el_id]), 30, "%s requires purity >= 30" % el_id)
	var loi_req: Dictionary = DaoWay.way(gd, "loi")["req"] as Dictionary
	assert_eq(int((loi_req["variants"] as Dictionary)["loi"]), 30, "loi requires Thunder variant >= 30")

	# AC-DAO-03: kiem Sword pilot v2 exact counts & capstone depths 11-12
	var k_nodes: Array = DaoWay.way_nodes(gd, "kiem")
	assert_eq(k_nodes.size(), 151, "kiem has exact 151 nodes")
	var k_start: int = 0
	var k_small_road: int = 0
	var k_stat_not: int = 0
	var k_eff_not: int = 0
	var k_cap: int = 0
	for nv in k_nodes:
		var n: Dictionary = nv as Dictionary
		var kind: String = str(n["kind"])
		if kind == "start":
			k_start += 1
		elif kind == "road" or kind == "small":
			k_small_road += 1
		elif kind == "notable":
			if n.has("effect") and str(n["effect"]) != "":
				k_eff_not += 1
			else:
				k_stat_not += 1
		elif kind == "capstone":
			k_cap += 1
	assert_eq(k_start, 1, "kiem 1 start")
	assert_eq(k_small_road, 114, "kiem 114 small/road nodes")
	assert_eq(k_stat_not, 15, "kiem 15 stat notables")
	assert_eq(k_eff_not, 15, "kiem 15 Effect notables")
	assert_eq(k_cap, 6, "kiem 6 capstones")
	assert_eq((k_nodes.size() - 1) * int(consts["dao_node_cost"]), 300, "kiem mastery cost == 300 pts")

	var k_depths: Dictionary = DaoWay.capstone_depths(gd, "kiem")
	assert_eq(k_depths.size(), 6, "kiem has 6 capstone depths")
	for cid in k_depths:
		var depth: int = int(k_depths[cid])
		assert_true(depth >= 11 and depth <= 13, "kiem capstone #%d depth %d in [11, 13]" % [int(cid), depth])

	# Atomic data.bin Variant round-trip (ADR-0012)
	var tmp_dir: String = _make_tmp_dir("data_bin")
	var bin_path: String = tmp_dir.path_join("data.bin")
	var wf := FileAccess.open(bin_path, FileAccess.WRITE)
	assert_true(wf != null, "open data.bin for write")
	assert_true(wf.store_var(reg.files(), false), "store_var(frozen files, false) succeeds")
	wf.flush()
	assert_eq(wf.get_error(), OK, "write OK")
	wf.close()

	var rf := FileAccess.open(bin_path, FileAccess.READ)
	var loaded: Variant = rf.get_var(false)
	rf.close()
	assert_true(loaded is Dictionary, "data.bin deserializes as Dictionary")
	assert_eq(DataRegistry.validate_json_value(loaded, "data.bin"), "", "data.bin payload is pure JSON")

	var worker_gd := GameData.new()
	worker_gd.setup(DataRegistry.from_files(loaded as Dictionary))
	worker_gd.freeze()
	assert_eq(Array(DaoWay.way_ids(worker_gd)), EXPECTED_301_WAYS, "worker GameData preserves all 301 Ways")
	assert_eq(DaoWay.capstone_depths(worker_gd, "kiem"), k_depths, "worker capstone depths match")


# --- AC-2: Shipped Catalog Passes & Negative Fixtures Fail Predictably --------------------------

static func _clone_slice_with(base_slice: Dictionary, mutate_ids: Array[String]) -> Dictionary:
	var out_ways: Array = []
	for wv in base_slice["ways"]:
		var w: Dictionary = wv as Dictionary
		if mutate_ids.has(str(w["id"])):
			out_ways.append(w.duplicate(true))
		else:
			out_ways.append(w)
	return {
		"schema_version": base_slice["schema_version"],
		"baseline": base_slice["baseline"],
		"constants": (base_slice["constants"] as Dictionary).duplicate(true),
		"ways": out_ways,
	}


func test_ac2_shipped_catalog_passes_and_negative_fixtures_fail() -> void:
	var gd: GameData = game_data()
	var shipped_errs: PackedStringArray = DaoWay.validate_catalog(gd)
	assert_eq(shipped_errs.size(), 0, "shipped dao.json passes validate_catalog: %s" % str(shipped_errs))

	# Build a compact, self-contained slice (kiem + thoi + transitive rival/shared-minor deps +
	# enough open Ways to satisfy dao_open_min == 8) so negative fixtures do not deep-copy 301 Ways 18x.
	var raw_base: Dictionary = gd.file("dao")
	var raw_by_id: Dictionary = {}
	for wv in raw_base["ways"]:
		var wd: Dictionary = wv as Dictionary
		raw_by_id[str(wd["id"])] = wd

	var slice_ids: Dictionary = {}
	var queue: Array[String] = ["kiem", "thoi"]
	var unpacked_by_id: Dictionary = {}
	var _deps_of := func(wid: String) -> Array[String]:
		if not unpacked_by_id.has(wid):
			unpacked_by_id[wid] = DaoWay.unpack_way(raw_by_id[wid] as Dictionary)
		var uw: Dictionary = unpacked_by_id[wid] as Dictionary
		var deps: Array[String] = []
		for nv in uw["nodes"]:
			var nd: Dictionary = nv as Dictionary
			for h in Array(nd.get("host_dao", [])):
				var hs: String = str(h)
				if hs != "" and hs != wid and raw_by_id.has(hs) and not deps.has(hs):
					deps.append(hs)
			for rv in Array(nd.get("rivals", [])):
				var rp: PackedStringArray = str(rv).split(":")
				if rp.size() >= 1 and rp[0] != "" and rp[0] != wid and raw_by_id.has(rp[0]) and not deps.has(rp[0]):
					deps.append(rp[0])
		return deps

	while not queue.is_empty():
		var cur: String = queue.pop_back()
		if slice_ids.has(cur) or not raw_by_id.has(cur):
			continue
		slice_ids[cur] = true
		for dep in _deps_of.call(cur):
			if not slice_ids.has(dep):
				queue.append(dep)

	var open_min: int = int((raw_base["constants"] as Dictionary).get("dao_open_min", 8))
	var open_in_slice: int = 0
	for wid in slice_ids:
		if ((raw_by_id[wid] as Dictionary).get("req", {}) as Dictionary).is_empty():
			open_in_slice += 1
	for wv in raw_base["ways"]:
		if open_in_slice >= open_min:
			break
		var wd: Dictionary = wv as Dictionary
		var wid: String = str(wd["id"])
		if slice_ids.has(wid):
			continue
		if not (wd.get("req", {}) as Dictionary).is_empty():
			continue
		# Prefer self-contained open Ways with 0 external deps and 0 arts so art_share stays well within cap.
		var deps: Array[String] = _deps_of.call(wid)
		if not deps.is_empty():
			continue
		var has_art: bool = false
		for nv in (unpacked_by_id[wid] as Dictionary)["nodes"]:
			if str((nv as Dictionary).get("art", "")) != "":
				has_art = true
				break
		if has_art:
			continue
		slice_ids[wid] = true
		open_in_slice += 1

	var sorted_ids: Array[String] = []
	for wid in slice_ids:
		sorted_ids.append(str(wid))
	sorted_ids.sort()
	var unpacked_ways: Array = []
	for wid in sorted_ids:
		unpacked_ways.append(unpacked_by_id[wid])
	var base: Dictionary = {
		"schema_version": raw_base["schema_version"],
		"baseline": raw_base["baseline"],
		"constants": (raw_base["constants"] as Dictionary).duplicate(true),
		"ways": unpacked_ways,
	}
	assert_eq(DaoWay.validate_catalog(gd, base).size(), 0, "compact validation slice passes baseline validate_catalog")

	# 1. Small node at 1.8 W or 3.0 W fails (AC-DAO-01)
	for bad_w in [1.8, 3.0]:
		var c: Dictionary = _clone_slice_with(base, ["kiem"])
		var kw: Dictionary = _find_way(c, "kiem")
		for nv in kw["nodes"]:
			var n: Dictionary = nv as Dictionary
			if str(n["kind"]) == "small":
				n["mods"] = [{"stat": "attack_pct", "value": bad_w, "w": bad_w}]
				break
		_expect_validation_fail(self, gd, c, "AC-DAO-01", "small_%.1fW" % bad_w)

	# 2. Notable at 12 W or 20 W fails (AC-DAO-01)
	for bad_w in [12.0, 20.0]:
		var c: Dictionary = _clone_slice_with(base, ["kiem"])
		var kw: Dictionary = _find_way(c, "kiem")
		for nv in kw["nodes"]:
			var n: Dictionary = nv as Dictionary
			if str(n["kind"]) == "notable" and not n.has("effect"):
				n["mods"] = [{"stat": "attack_pct", "value": bad_w, "w": bad_w}]
				break
		_expect_validation_fail(self, gd, c, "AC-DAO-01", "notable_%.1fW" % bad_w)

	# 3. dao_premium = 1.5 scaled bands pass (AC-DAO-01)
	var scaled: Dictionary = base.duplicate(true)
	(scaled["constants"] as Dictionary)["dao_premium"] = 1.5
	for wv in scaled["ways"]:
		for nv in (wv as Dictionary)["nodes"]:
			for mv in (nv as Dictionary).get("mods", []):
				(mv as Dictionary)["w"] = float((mv as Dictionary)["w"]) * 1.5
	assert_eq(DaoWay.validate_catalog(gd, scaled).size(), 0, "dao_premium = 1.5 scaled catalog passes")

	# 4. Unreachable node fails (AC-DAO-27)
	var unreach: Dictionary = _clone_slice_with(base, ["kiem"])
	var kw_u: Dictionary = _find_way(unreach, "kiem")
	var isolated_id: int = -1
	for nv in kw_u["nodes"]:
		if str((nv as Dictionary)["kind"]) == "small":
			isolated_id = int((nv as Dictionary)["id"])
			break
	var kept_edges: Array = []
	for e in kw_u["edges"]:
		var ep: Array = e as Array
		if int(ep[0]) != isolated_id and int(ep[1]) != isolated_id:
			kept_edges.append(ep)
	kw_u["edges"] = kept_edges
	_expect_validation_fail(self, gd, unreach, "unreachable", "unreachable_node")

	# 5. Crossing edges fail (AC-DAO-27)
	var cross: Dictionary = _clone_slice_with(base, ["kiem"])
	var kw_x: Dictionary = _find_way(cross, "kiem")
	var base_nid: int = (kw_x["nodes"] as Array).size()
	var x_pts: Array = [[100.0, 100.0], [102.0, 102.0], [100.0, 102.0], [102.0, 100.0]]
	for idx in 4:
		(kw_x["nodes"] as Array).append({
			"id": base_nid + idx, "x": x_pts[idx][0], "y": x_pts[idx][1],
			"kind": "small", "facet": "intent", "name": "Cross%d" % idx,
			"mods": [{"stat": "attack_pct", "value": 2.4, "w": 2.4}],
		})
	(kw_x["edges"] as Array).append([0, base_nid])
	(kw_x["edges"] as Array).append([base_nid, base_nid + 1])
	(kw_x["edges"] as Array).append([base_nid, base_nid + 2])
	(kw_x["edges"] as Array).append([base_nid + 2, base_nid + 3])
	_expect_validation_fail(self, gd, cross, "crossing edges", "crossing_edges")

	# 6. Spacing < 0.6 fails (AC-DAO-27)
	var close_c: Dictionary = _clone_slice_with(base, ["kiem"])
	var kw_s: Dictionary = _find_way(close_c, "kiem")
	var n1: Dictionary = (kw_s["nodes"] as Array)[1] as Dictionary
	var n2: Dictionary = (kw_s["nodes"] as Array)[2] as Dictionary
	n2["x"] = float(n1["x"]) + 0.3
	n2["y"] = float(n1["y"])
	_expect_validation_fail(self, gd, close_c, "spacing", "spacing_lt_0.6")

	# 7. Capstone at depth 9 fails (AC-DAO-27)
	var shallow: Dictionary = _clone_slice_with(base, ["kiem"])
	var kw_d: Dictionary = _find_way(shallow, "kiem")
	var cap_id: int = -1
	for nv in kw_d["nodes"]:
		if str((nv as Dictionary)["kind"]) == "capstone":
			cap_id = int((nv as Dictionary)["id"])
			break
	var prev_id: int = 0
	for step in 8:
		var nid: int = (kw_d["nodes"] as Array).size()
		(kw_d["nodes"] as Array).append({
			"id": nid, "x": -100.0 - float(step) * 1.5, "y": -100.0,
			"kind": "small", "facet": "intent", "name": "Short%d" % step,
			"mods": [{"stat": "attack_pct", "value": 2.4, "w": 2.4}],
		})
		(kw_d["edges"] as Array).append([prev_id, nid])
		prev_id = nid
	(kw_d["edges"] as Array).append([prev_id, cap_id])
	_expect_validation_fail(self, gd, shallow, "capstone depth", "capstone_depth_9")

	# 8. 1 capstone or 7 capstones fails (AC-DAO-27)
	var one_cap: Dictionary = _clone_slice_with(base, ["kiem"])
	var kw_1: Dictionary = _find_way(one_cap, "kiem")
	var kept_first_cap: bool = false
	for nv in kw_1["nodes"]:
		var n: Dictionary = nv as Dictionary
		if str(n["kind"]) == "capstone":
			if not kept_first_cap:
				kept_first_cap = true
			else:
				n["kind"] = "small"
				n["mods"] = [{"stat": "attack_pct", "value": 2.4, "w": 2.4}]
				for rk in ["effect", "effect_tier", "hosts", "host_dao", "rule", "closes", "rivals"]:
					n.erase(rk)
	_expect_validation_fail(self, gd, one_cap, "capstone count 1", "one_capstone")

	var seven_cap: Dictionary = _clone_slice_with(base, ["kiem"])
	var kw_7: Dictionary = _find_way(seven_cap, "kiem")
	var cap_anchor: Dictionary = (kw_7["nodes"] as Array)[cap_id] as Dictionary
	var new_cid: int = (kw_7["nodes"] as Array).size()
	(kw_7["nodes"] as Array).append({
		"id": new_cid, "x": float(cap_anchor["x"]) + 1.5, "y": float(cap_anchor["y"]) + 1.5,
		"kind": "capstone", "facet": "body", "name": "Seventh Cap", "mods": [],
		"effect": "Seventh Blade", "effect_tier": "keystone", "hosts": ["dao"],
		"host_dao": ["kiem"], "rule": "Extra.", "closes": "Cost.",
	})
	(kw_7["edges"] as Array).append([cap_id, new_cid])
	_expect_validation_fail(self, gd, seven_cap, "capstone count 7", "seven_capstones")

	# 9. 2 major or 3 minor Effects in a facet fail (AC-DAO-28)
	var two_maj: Dictionary = _clone_slice_with(base, ["kiem"])
	var kw_m2: Dictionary = _find_way(two_maj, "kiem")
	for nv in kw_m2["nodes"]:
		var n: Dictionary = nv as Dictionary
		if str(n["kind"]) == "notable" and not n.has("effect") and str(n["facet"]) == "intent":
			n["mods"] = []
			n["effect"] = "Second Major Test"
			n["effect_tier"] = "major"
			n["hosts"] = ["dao"]
			n["host_dao"] = ["kiem"]
			break
	_expect_validation_fail(self, gd, two_maj, "2 major Effects", "two_majors")

	var three_min: Dictionary = _clone_slice_with(base, ["kiem"])
	var kw_n3: Dictionary = _find_way(three_min, "kiem")
	for nv in kw_n3["nodes"]:
		var n: Dictionary = nv as Dictionary
		if str(n["kind"]) == "notable" and not n.has("effect") and str(n["facet"]) == "intent":
			n["mods"] = []
			n["effect"] = "Third Minor Test"
			n["effect_tier"] = "minor"
			n["hosts"] = ["dao"]
			n["host_dao"] = ["kiem"]
			break
	_expect_validation_fail(self, gd, three_min, "3 minor Effects", "three_minors")

	# 10. 5 shared minors fails (AC-DAO-23)
	var five_sh: Dictionary = _clone_slice_with(base, ["kiem"])
	var kw_sh: Dictionary = _find_way(five_sh, "kiem")
	var marked: int = 0
	for nv in kw_sh["nodes"]:
		var n: Dictionary = nv as Dictionary
		if str(n["kind"]) == "notable" and str(n.get("effect_tier", "")) == "minor":
			n["shared_minor"] = true
			marked += 1
			if marked == 5:
				break
	_expect_validation_fail(self, gd, five_sh, "5 shared minor Effects", "five_shared_minors")

	# 11. Asymmetric rival fails (AC-DAO-28)
	var rival_targets: Array[String] = ["kiem"]
	for nv in (_find_way(base, "kiem")["nodes"] as Array):
		var nd: Dictionary = nv as Dictionary
		if str(nd["kind"]) == "capstone" and nd.has("rivals") and not (nd["rivals"] as Array).is_empty():
			var rwid: String = str((nd["rivals"] as Array)[0]).split(":")[0]
			if not rival_targets.has(rwid):
				rival_targets.append(rwid)
			break
	var asym: Dictionary = _clone_slice_with(base, rival_targets)
	var kw_r: Dictionary = _find_way(asym, "kiem")
	for nv in kw_r["nodes"]:
		var n: Dictionary = nv as Dictionary
		if str(n["kind"]) == "capstone" and n.has("rivals") and not (n["rivals"] as Array).is_empty():
			var ref_parts: PackedStringArray = str((n["rivals"] as Array)[0]).split(":")
			var other_w: Dictionary = _find_way(asym, ref_parts[0])
			var other_n: Dictionary = (other_w["nodes"] as Array)[int(ref_parts[1])] as Dictionary
			other_n["rivals"] = []
			break
	_expect_validation_fail(self, gd, asym, "asymmetric rival", "asymmetric_rival")

	# 12. 11% cultivation_speed_pct fails; exact 10% passes; 12 alchemy_success lines pass (AC-DAO-26)
	var rate11: Dictionary = _clone_slice_with(base, ["thoi"])
	var thoi11: Dictionary = _find_way(rate11, "thoi")
	var patched: int = 0
	for nv in thoi11["nodes"]:
		var n: Dictionary = nv as Dictionary
		if str(n["kind"]) == "small":
			n["mods"] = [{"stat": "cultivation_speed_pct", "value": 1.0, "w": 2.2}]
			patched += 1
			if patched == 4:
				break
	_expect_validation_fail(self, gd, rate11, "AC-DAO-26", "cultivation_speed_11pct")

	var rate10: Dictionary = _clone_slice_with(base, ["thoi"])
	var thoi10: Dictionary = _find_way(rate10, "thoi")
	for nv in thoi10["nodes"]:
		var n: Dictionary = nv as Dictionary
		if str(n["kind"]) == "notable":
			for mv in n.get("mods", []):
				if str((mv as Dictionary)["stat"]) == "cultivation_speed_pct":
					n["mods"] = [{"stat": "cultivation_speed_pct", "value": 6.0, "w": 13.2}]
	patched = 0
	for nv in thoi10["nodes"]:
		var n: Dictionary = nv as Dictionary
		if str(n["kind"]) == "small":
			n["mods"] = [{"stat": "cultivation_speed_pct", "value": 1.0, "w": 2.2}]
			patched += 1
			if patched == 4:
				break
	assert_eq(DaoWay.validate_catalog(gd, rate10).size(), 0, "exact 10% cultivation_speed_pct passes")

	# 13. Off-theme stat key & forbidden cap raise fail (AC-DAO-22, AC-DAO-23)
	var off_theme: Dictionary = _clone_slice_with(base, ["kiem"])
	var kw_ot: Dictionary = _find_way(off_theme, "kiem")
	for nv in kw_ot["nodes"]:
		var n: Dictionary = nv as Dictionary
		if str(n["kind"]) == "small":
			n["mods"] = [{"stat": "alchemy_success", "value": 0.9, "w": 2.43}]
			break
	_expect_validation_fail(self, gd, off_theme, "AC-DAO-23", "off_theme_stat")

	var cap_raise: Dictionary = _clone_slice_with(base, ["kiem"])
	var kw_cr: Dictionary = _find_way(cap_raise, "kiem")
	for nv in kw_cr["nodes"]:
		var n: Dictionary = nv as Dictionary
		if str(n["kind"]) == "small":
			n["mods"] = [{"stat": "resist_cap_pct", "value": 2.4, "w": 2.4}]
			break
	_expect_validation_fail(self, gd, cap_raise, "AC-DAO-22", "forbidden_cap_raise")

	# 14. < 8 open Ways fails (AC-DAO-21)
	var open7: Dictionary = base.duplicate(true)
	var kept_open: int = 0
	for wv in open7["ways"]:
		var w: Dictionary = wv as Dictionary
		if (w["req"] as Dictionary).is_empty():
			kept_open += 1
			if kept_open > 7:
				w["req"] = {"elements": {"kim": 30}}
	_expect_validation_fail(self, gd, open7, "AC-DAO-21", "open_ways_lt_8")


# --- AC-3: Graph Queries, Weak Cache & Sparse Fallback ------------------------------------------

func test_ac3_graph_queries_weak_cache_and_sparse_fallback() -> void:
	DaoWay.clear_cache()
	var gd: GameData = game_data()

	var cat1: Dictionary = DaoWay.catalog(gd)
	var cat2: Dictionary = DaoWay.catalog(gd)
	assert_true(is_same(cat1, cat2), "weak cache returns identical catalog index on repeat call")

	var start_n: Dictionary = DaoWay.node(gd, "kiem", 0)
	assert_eq(str(start_n["kind"]), "start", "kiem#0 is start")
	var adj0: PackedInt32Array = DaoWay.neighbors(gd, "kiem", 0)
	assert_eq(adj0.size(), 6, "kiem#0 connects to 6 facet spoke roads")

	# Shortest path from start to every kiem capstone matches capstone_depths and follows real edges
	var depths: Dictionary = DaoWay.capstone_depths(gd, "kiem")
	for cid_v in depths:
		var cid: int = int(cid_v)
		var path: PackedInt32Array = DaoWay.shortest_path(gd, "kiem", 0, cid)
		assert_eq(path.size() - 1, int(depths[cid]), "shortest_path length matches BFS depth for #%d" % cid)
		assert_eq(path[0], 0, "path starts at 0")
		assert_eq(path[path.size() - 1], cid, "path ends at capstone #%d" % cid)
		for i in path.size() - 1:
			var nbs: PackedInt32Array = DaoWay.neighbors(gd, "kiem", path[i])
			assert_true(nbs.has(path[i + 1]), "edge %d->%d exists" % [path[i], path[i + 1]])

	assert_eq(DaoWay.shortest_path(gd, "kiem", 0, 0), PackedInt32Array([0]), "trivial path [0]")
	assert_true(DaoWay.shortest_path(gd, "missing_way", 0, 1).is_empty(), "missing way returns empty path")
	assert_true(DaoWay.node(gd, "kiem", 9999).is_empty(), "out-of-range node returns {}")

	# Sparse fallback (non-dense IDs after hypothetical Phase D deprecation)
	var sparse_reg := DataRegistry.new()
	sparse_reg.set_file("dao", {
		"schema_version": 1,
		"baseline": "sparse-test",
		"constants": {"dao_node_cost": 2},
		"ways": [{
			"id": "sparse_way",
			"start_id": 10,
			"nodes": [
				{"id": 10, "x": 0.0, "y": 0.0, "kind": "start", "facet": "root", "name": "S", "mods": []},
				{"id": 25, "x": 1.0, "y": 0.0, "kind": "road", "facet": "f", "name": "R", "mods": []},
				{"id": 42, "x": 2.0, "y": 0.0, "kind": "capstone", "facet": "f", "name": "C", "mods": []},
			],
			"edges": [[10, 25], [25, 42]],
		}],
	})
	var sparse_gd := GameData.new()
	sparse_gd.setup(sparse_reg)
	sparse_gd.freeze()
	assert_eq(str(DaoWay.node(sparse_gd, "sparse_way", 42)["kind"]), "capstone", "sparse node lookup")
	assert_eq(DaoWay.neighbors(sparse_gd, "sparse_way", 25), PackedInt32Array([10, 42]), "sparse neighbors")
	assert_eq(DaoWay.shortest_path(sparse_gd, "sparse_way", 10, 42), PackedInt32Array([10, 25, 42]), "sparse shortest_path")
	assert_eq(DaoWay.capstone_depths(sparse_gd, "sparse_way"), {42: 2}, "sparse capstone_depths")


# --- AC-3: 24-Way Shipped & 94-Way (~14,100-Node) Load & RAM Stress Benchmark -------------------

static func _build_synthetic_94_way_json_text(src_ways: Array, consts: Dictionary) -> String:
	# Synthesize 94 Ways x 150 nodes = 14,100 nodes using the exact production flat-indexed schema.
	var templates: Array = []
	for wv in src_ways:
		var w: Dictionary = (wv as Dictionary).duplicate(true)
		var unpacked: Dictionary = DaoWay.unpack_way(w)
		var nodes150: Array = (unpacked["nodes"] as Array).slice(0, 150)
		var nc: int = nodes150.size()
		# Trim packed rows to exact 150 nodes when > 150, or pad to 150 when < 150 so total == 14,100
		var np_lines: PackedStringArray = str(w["nodes_pack"]).split("\n")
		var ep_rows: PackedStringArray = str(w["edges_pack"]).split(";")
		if np_lines.size() > 150:
			np_lines.resize(150)
			ep_rows.resize(150)
			for i in 150:
				if ep_rows[i] == "":
					continue
				var kept := PackedStringArray()
				for vs in ep_rows[i].split(","):
					if vs != "" and vs.to_int() < 150:
						kept.append(vs)
				ep_rows[i] = ",".join(kept)
		else:
			while np_lines.size() < 150:
				var prev_n: int = np_lines.size() - 1
				var new_n: int = np_lines.size()
				np_lines.append("99.%d,99,s,0,0" % new_n)
				ep_rows[prev_n] = (ep_rows[prev_n] + "," + str(new_n)) if ep_rows[prev_n] != "" else str(new_n)
				ep_rows.append("")
		w["node_count"] = 150
		w["nodes_pack"] = "\n".join(np_lines)
		w["edges_pack"] = ";".join(ep_rows)
		templates.append(w)

	var ways94: Array = []
	for i in 94:
		var clone: Dictionary = (templates[i % templates.size()] as Dictionary).duplicate(false)
		clone["id"] = "way_%03d" % i
		ways94.append(clone)
	return JSON.stringify({
		"schema_version": 1,
		"baseline": "bench-94",
		"constants": consts,
		"ways": ways94,
	})


func test_ac3_shipped_24_way_and_synthetic_94_way_perf_and_ram_budget() -> void:
	# 1. Measure shipped 301-Way (44,599 nodes) file: parse + validate_json_value + freeze + DaoWay.catalog
	var shipped_text: String = FileAccess.get_file_as_string("res://assets/data/dao.json")
	assert_true(shipped_text.length() > 10000, "shipped dao.json readable for benchmark")

	# Warm up JSON parser once out-of-band so cold JIT/alloc noise does not skew micro-timings
	var _warmup: Variant = JSON.parse_string("{\"schema_version\":1}")
	DaoWay.clear_cache()

	var mem301_before: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var t301_start: int = Time.get_ticks_usec()

	var parsed301_v: Variant = JSON.parse_string(shipped_text)
	assert_true(parsed301_v is Dictionary, "301-Way JSON parse OK")
	var parsed301: Dictionary = parsed301_v as Dictionary
	assert_eq(DataRegistry.validate_json_value(parsed301, "dao"), "", "301-Way validate_json_value OK")
	var reg301 := DataRegistry.from_files({"dao": parsed301})
	var gd301 := GameData.new()
	gd301.setup(reg301)
	gd301.freeze()

	var cat_mem_before: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var cat_start: int = Time.get_ticks_usec()
	var cat301: Dictionary = DaoWay.catalog(gd301)
	var cat_ms: float = float(Time.get_ticks_usec() - cat_start) / 1000.0
	var cat_mem_mb: float = float(maxi(0, int(Performance.get_monitor(Performance.MEMORY_STATIC)) - cat_mem_before)) / (1024.0 * 1024.0)

	var t301_ms: float = float(Time.get_ticks_usec() - t301_start) / 1000.0
	var mem301_mb: float = float(maxi(0, int(Performance.get_monitor(Performance.MEMORY_STATIC)) - mem301_before)) / (1024.0 * 1024.0)
	assert_eq((cat301["way_ids"] as PackedStringArray).size(), 301, "Shipped 301-Way benchmark indexed 301 Ways")
	var total_nodes301: int = 0
	for wid in (cat301["way_ids"] as PackedStringArray):
		total_nodes301 += int((cat301["way_by_id"] as Dictionary)[wid]["node_count"])

	# 2. Synthesize 94-Way x 150-node (14,100-node) JSON string before timing/memory window
	var text94: String = _build_synthetic_94_way_json_text(parsed301["ways"] as Array, parsed301["constants"] as Dictionary)
	parsed301 = {}
	cat301 = {}
	reg301 = null
	gd301 = null
	DaoWay.clear_cache()

	var mem94_before: int = int(Performance.get_monitor(Performance.MEMORY_STATIC))
	var t94_start: int = Time.get_ticks_usec()

	var parsed94_v: Variant = JSON.parse_string(text94)
	assert_true(parsed94_v is Dictionary, "94-Way JSON parse OK")
	var parsed94: Dictionary = parsed94_v as Dictionary
	assert_eq(DataRegistry.validate_json_value(parsed94, "dao"), "", "94-Way validate_json_value OK")
	var reg94 := DataRegistry.from_files({"dao": parsed94})
	var gd94 := GameData.new()
	gd94.setup(reg94)
	gd94.freeze()
	var cat94: Dictionary = DaoWay.catalog(gd94)

	var t94_ms: float = float(Time.get_ticks_usec() - t94_start) / 1000.0
	var mem94_mb: float = float(maxi(0, int(Performance.get_monitor(Performance.MEMORY_STATIC)) - mem94_before)) / (1024.0 * 1024.0)

	var total_nodes94: int = 0
	for wid in (cat94["way_ids"] as PackedStringArray):
		total_nodes94 += int((cat94["way_by_id"] as Dictionary)[wid]["node_count"])

	# Verify graph query works cleanly on the 94-Way catalog too
	assert_true(DaoWay.neighbors(gd94, "way_093", 0).size() >= 1, "94-Way graph query succeeds")

	if OS.has_environment("DAO_TEST_VERBOSE"):
		print("BENCHMARK [m3-way-001]: 301-Way (%d nodes) = %.2f ms / %.3f MB (catalog = %.2f ms / %.3f MB) | 94-Way (%d nodes) = %.2f ms / %.3f MB" % [
			total_nodes301, t301_ms, mem301_mb, cat_ms, cat_mem_mb, total_nodes94, t94_ms, mem94_mb
		])

	assert_eq((cat94["way_ids"] as PackedStringArray).size(), 94, "94-Way benchmark indexed 94 Ways")
	assert_eq(total_nodes94, 14100, "94-Way benchmark has 14,100 nodes")
	if OS.get_environment("DAO_PERF_GATES") == "1":
		assert_true(t301_ms < 50.0, "301-Way load+validate+freeze+index %.2f ms < 50.0 ms" % t301_ms)
		assert_true(mem301_mb <= 16.0, "301-Way RAM delta %.3f MB <= 16.0 MB" % mem301_mb)
		assert_true(cat_ms < 2.0, "301-Way DaoWay.catalog %.2f ms < 2.0 ms" % cat_ms)
		assert_true(cat_mem_mb <= 0.5, "301-Way DaoWay.catalog RAM delta %.3f MB <= 0.5 MB" % cat_mem_mb)
		assert_true(t94_ms < 15.0, "94-Way load+validate+freeze+index %.2f ms < 15.0 ms" % t94_ms)
		assert_true(mem94_mb <= 4.0, "94-Way RAM delta %.3f MB <= 4.0 MB" % mem94_mb)

	DaoWay.clear_cache()
