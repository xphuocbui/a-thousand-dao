extends DaoTestSuite
## Task 8 Engine Lane T8-E1 unit & UI tests for Visible Special-Branch Choices
## (`visible_when_locked: true`) with localized VI/EN trigger requirements in
## EventValidator, EventDataValidator, EventTemplateSource, EventResolver,
## EventEngine, and CentreWindow (including live locale switching AC-L10N-12).

const _EventValidator = preload("res://src/gameplay/events/event_validator.gd")
const _EventDataValidator = preload("res://src/gameplay/events/event_data_validator.gd")
const _EventTemplateSource = preload("res://src/gameplay/events/event_template_source.gd")
const _EventResolver = preload("res://src/gameplay/events/event_resolver.gd")
const _EventEngine = preload("res://src/gameplay/events/event_engine.gd")


static func _all_texts(root: Node) -> String:
	var out: PackedStringArray = PackedStringArray()
	for l in root.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	for b in root.find_children("*", "Button", true, false):
		out.append((b as Button).text)
	for r in root.find_children("*", "RichTextLabel", true, false):
		out.append((r as RichTextLabel).text)
	return "\n".join(out)


static func _assert_no_builtin_tips(suite: DaoTestSuite, root: Node) -> void:
	for c in root.find_children("*", "Control", true, false):
		var ctrl: Control = c as Control
		suite.assert_eq(ctrl.tooltip_text, "", "ADR-0005: Control %s must not use built-in tooltip_text" % ctrl.name)


func _mini_fixture(seed_v: int = 8101) -> Dictionary:
	var gd := GameData.load_from("res://assets/data")
	var db := WorldDB.new()
	var reg_id: String = db.add("regions", {"name": "Thanh Châu", "continent_id": 1, "places": []})
	var p1_id: String = db.add(
		"places",
		{
			"name": "Thanh Sơn",
			"type": "son",
			"kind": "peak",
			"region_id": reg_id,
			"danger": 2,
			"density": 1.0,
			"links": [],
			"qi": {"density": 1.0, "shares": {}},
		}
	)
	var s1_id: String = db.add(
		"sects",
		{
			"name": "Thanh Vân Tông",
			"key": "thanh_van",
			"kind": "great",
			"status": "active",
			"alignment": "chinh",
			"hq_place_id": p1_id,
			"region_id": reg_id,
			"members": [],
			"treasury": 5000,
			"loyalty": 60.0,
			"attitude": {},
			"wars": [],
		}
	)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var items := ItemFactory.new(gd)
	var c := Character.new()
	c.id = db.add(
		"people",
		{
			"name": "Lâm Phong",
			"alive": true,
			"is_player": true,
			"is_beast": false,
			"realm_index": 0,
			"stage": 0,
			"location_id": p1_id,
			"sect_id": s1_id,
			"sect_rank": "ngoai_mon",
			"age": 18.0,
			"linh_thach": 200,
			"ways_unlocked": [],
			"thien_phu": {"ngo_tinh": 60, "can_cot": 50, "than_hon": 50, "khi_van": 50, "dao_tam": 50, "mi_luc": 50},
		}
	)
	c.name = "Lâm Phong"
	c.is_player = true
	c.realm_index = 0
	c.stage = 0
	c.level = int(Ladder.band(gd, 0)[0])
	c.location_id = p1_id
	c.sect_id = s1_id
	c.sect_rank = "ngoai_mon"
	c.linh_thach = 200
	c.vitality = 1.0
	c.ways_unlocked = []
	c.thien_phu = {"ngo_tinh": 60, "can_cot": 50, "than_hon": 50, "khi_van": 50, "dao_tam": 50, "mi_luc": 50}
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"hoa": 60.0}
	db.put("people", c.to_dict())
	db.get_record("people", c.id)["is_player"] = true

	var npc_id: String = db.add(
		"people",
		{
			"name": "Tô Thanh Tuyền",
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"realm_index": 1,
			"stage": 0,
			"location_id": p1_id,
			"sect_id": s1_id,
			"sect_rank": "noi_mon",
			"attitude": 10,
			"linh_thach": 100,
			"thien_phu": {"ngo_tinh": 55, "can_cot": 50, "than_hon": 50, "khi_van": 50, "dao_tam": 50, "mi_luc": 55},
		}
	)
	var sheet := StatSheet.build(c, gd, db, null)
	var val := _EventValidator.new(gd, db, builds)
	var res := _EventResolver.new(gd, db, builds, items)
	var tpl := _EventTemplateSource.new(gd, db, builds)
	var eng := _EventEngine.new(gd, db, builds, tpl, val, res)
	var ctx: Dictionary = EventContext.build(c, gd, db, sheet, 1201, 0, "vi")
	var env: Dictionary = tpl.env_from_ctx(ctx, db.get_record("people", npc_id))
	return {
		"gd": gd,
		"db": db,
		"builds": builds,
		"items": items,
		"c": c,
		"npc_id": npc_id,
		"s1_id": s1_id,
		"p1_id": p1_id,
		"sheet": sheet,
		"val": val,
		"res": res,
		"tpl": tpl,
		"eng": eng,
		"ctx": ctx,
		"env": env,
		"rng": rng(seed_v),
	}


func _make_isolated_loc(gd: GameData, initial_locale: String = "vi") -> Loc:
	var lcfg: Dictionary = gd.file("l10n_config")
	var loc := Loc.new(lcfg, TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	loc.set_locale(initial_locale)
	return loc


# --- 1. Backward compatibility & EventDataValidator acceptance -----------------------------------

func test_default_show_conditions_without_visible_when_locked_remains_hidden() -> void:
	var w: Dictionary = _mini_fixture(8101)
	var val: _EventValidator = w.val
	var gd: GameData = w.gd

	var raw_ev := {
		"id": "ev_test_compat",
		"kind": "pulse",
		"place_kinds": ["any"],
		"title": "Dấu Tích Cổ Lò",
		"text": "Một lò đan cũ bốc hơi nóng hổi giữa núi.",
		"log": "{root} thấy cổ lò.",
		"choices": [
			{
				"label": "Quan sát từ xa",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Ngươi ghi nhớ địa hình.", "effects": []},
			},
			{
				"label": "Rời đi",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Ngươi quay bước.", "effects": []},
			},
			{
				"label": "Ẩn nhánh Hỏa Đạo (mặc định)",
				"show_conditions": {"type": "player_has_way", "way_id": "hoa"},
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Ngươi khơi thông hỏa mạch.", "effects": []},
			},
		],
	}
	var norm: Dictionary = val.normalize(raw_ev, w.ctx, w.rng, "test:compat", {"env": w.env})
	assert_true(bool(norm.ok), "normalize succeeds")
	assert_eq(Array(norm.event.choices).size(), 2, "unmet show_conditions without visible_when_locked is still dropped")
	for ch in Array(norm.event.choices):
		assert_false(bool((ch as Dictionary).get("special_branch", false)), "normal choice has no special_branch flag")
		assert_false(bool((ch as Dictionary).get("locked", false)), "normal choice is not locked")

	# EventDataValidator cleanly accepts visible_when_locked + lock_hint_{vi,en} with 0 errors/warnings
	var valid_rec: Dictionary = raw_ev.duplicate(true)
	valid_rec.choices[2]["visible_when_locked"] = true
	valid_rec.choices[2]["lock_hint_vi"] = "Cần Đạo: Hỏa Đạo"
	valid_rec.choices[2]["lock_hint_en"] = "Requires Way: Fire Dao"
	var errs: Array[String] = []
	var warns: Array[String] = []
	_EventDataValidator.validate_event_record(valid_rec, "test_valid", gd, errs, warns)
	assert_eq(errs, [], "valid visible_when_locked + lock_hint_{vi,en} has 0 errors")
	assert_eq(warns, [], "valid visible_when_locked + lock_hint_{vi,en} has 0 warnings")

	# Malformed types are caught cleanly
	var bad_rec: Dictionary = valid_rec.duplicate(true)
	bad_rec.choices[2]["visible_when_locked"] = "yes"
	bad_rec.choices[2]["lock_hint_vi"] = "   "
	var bad_errs: Array[String] = []
	var bad_warns: Array[String] = []
	_EventDataValidator.validate_event_record(bad_rec, "test_bad", gd, bad_errs, bad_warns)
	assert_true(bad_errs.size() >= 2, "malformed visible_when_locked / empty lock_hint_vi reported as errors")


# --- 2. Visible-when-locked metadata, trigger descriptions, and anti-softlock free_exists --------

func test_visible_when_locked_keeps_choice_with_localized_trigger_reasons_and_anti_softlock() -> void:
	var w: Dictionary = _mini_fixture(8102)
	var val: _EventValidator = w.val
	var gd: GameData = w.gd
	var db: WorldDB = w.db

	# Check derived VI/EN trigger descriptions for every supported condition family
	var d_way: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "player_has_way", "way_id": "hoa"}, {}, gd, db
	)
	assert_eq(str(d_way.vi), "Cần Đạo: Hỏa Đạo", "player_has_way VI description")
	assert_eq(str(d_way.en), "Requires Way: Fire Dao", "player_has_way EN description")

	var d_tie: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "tie_kind", "value": "dao_lu"}, {}, gd, db
	)
	assert_eq(str(d_tie.vi), "Cần: Đạo Lữ", "tie_kind dao_lu VI description")
	assert_eq(str(d_tie.en), "Requires: Dao Companion", "tie_kind dao_lu EN description")

	var d_war: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "sect_at_war", "value": true}, {}, gd, db
	)
	assert_eq(str(d_war.vi), "Cần: Tông môn đang chiến tranh", "sect_at_war VI description")
	assert_eq(str(d_war.en), "Requires: Sect at war", "sect_at_war EN description")

	var d_realm: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "realm_min", "value": "truc_co"}, {}, gd, db
	)
	assert_eq(str(d_realm.vi), "Cần cảnh giới: Trúc Cơ+", "realm_min VI description")
	assert_eq(str(d_realm.en), "Requires realm: Foundation Establishment+", "realm_min EN description")

	var d_sect: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "sect_id", "value": "thanh_van"}, {}, gd, db
	)
	assert_eq(str(d_sect.vi), "Cần tông môn: Thanh Vân Tông", "sect_id VI description")
	assert_eq(str(d_sect.en), "Requires sect: Thanh Vân Tông", "sect_id EN description")

	var d_rank: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "sect_rank_min", "value": "truong_lao"}, {}, gd, db
	)
	assert_eq(str(d_rank.vi), "Cần chức vị: Trưởng Lão+", "sect_rank_min VI description")
	assert_eq(str(d_rank.en), "Requires rank: Elder+", "sect_rank_min EN description")

	var d_att: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "attitude_min", "value": 40}, {}, gd, db
	)
	assert_eq(str(d_att.vi), "Cần hảo cảm ≥ 40", "attitude_min VI description")
	assert_eq(str(d_att.en), "Requires attitude ≥ 40", "attitude_min EN description")

	var d_flag_default: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "has_flag", "scope": "world", "flag": "spirit_tide"}, {}, gd, db
	)
	assert_eq(str(d_flag_default.vi), "Cần biến cố thế giới tương ứng", "has_flag default VI description")
	assert_eq(str(d_flag_default.en), "Requires active world event", "has_flag default EN description")

	var d_flag_explicit: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "has_flag", "scope": "world", "flag": "spirit_tide"},
		{"lock_hint_vi": "Cần biến cố: Linh Triều Bùng Nổ", "lock_hint_en": "Requires event: Spirit Tide Surge"},
		gd,
		db
	)
	assert_eq(str(d_flag_explicit.vi), "Cần biến cố: Linh Triều Bùng Nổ", "explicit lock_hint_vi wins")
	assert_eq(str(d_flag_explicit.en), "Requires event: Spirit Tide Surge", "explicit lock_hint_en wins")

	var d_all: Dictionary = _EventValidator.describe_condition_requirement(
		{
			"type": "all",
			"items": [
				{"type": "player_has_way", "way_id": "hoa"},
				{"type": "realm_min", "value": "truc_co"},
			],
		},
		{},
		gd,
		db
	)
	assert_eq(str(d_all.vi), "Cần Đạo: Hỏa Đạo + Cần cảnh giới: Trúc Cơ+", "all compound joined with ' + '")
	assert_eq(
		str(d_all.en),
		"Requires Way: Fire Dao + Requires realm: Foundation Establishment+",
		"all compound EN joined with ' + '"
	)

	var d_any: Dictionary = _EventValidator.describe_condition_requirement(
		{
			"type": "any",
			"items": [
				{"type": "tie_kind", "value": "dao_lu"},
				{"type": "tie_kind", "value": "ket_nghia"},
			],
		},
		{},
		gd,
		db
	)
	assert_eq(str(d_any.vi), "Cần: Đạo Lữ hoặc Cần: Kết Nghĩa", "any compound VI joined with ' hoặc '")
	assert_eq(str(d_any.en), "Requires: Dao Companion or Requires: Sworn Sibling", "any compound EN joined with ' or '")

	# Anti-softlock free_exists test: 1 paid unlocked choice + 1 cost-free LOCKED choice MUST add free exit!
	var raw_softlock := {
		"title": "Hỏa Mạch Phong Ấn",
		"text": "Hỏa mạch chặn lối.",
		"choices": [
			{
				"label": "Mua linh phù mở đường",
				"check": {"type": "none"},
				"always": [{"type": "linh_thach", "amount": -50}],
				"success": {"text": "Mở được lối.", "effects": []},
			},
			{
				"label": "Dùng Hỏa Đạo khơi thông miễn phí",
				"show_conditions": {"type": "player_has_way", "way_id": "hoa"},
				"visible_when_locked": true,
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Hỏa mạch thuận theo ngươi.", "effects": []},
			},
		],
	}
	var norm: Dictionary = val.normalize(raw_softlock, w.ctx, w.rng, "test:softlock", {"env": w.env})
	assert_true(bool(norm.ok), "normalize succeeds")
	var chs: Array = Array(norm.event.choices)
	assert_eq(chs.size(), 3, "locked cost-free choice did NOT satisfy free_exists; free exit was appended")
	assert_true(bool(chs[1].get("special_branch", false)), "choice 1 marked special_branch")
	assert_true(bool(chs[1].get("visible_when_locked", false)), "choice 1 marked visible_when_locked")
	assert_true(bool(chs[1].get("locked", false)), "choice 1 marked locked when unmet")
	assert_eq(str(chs[1].get("lock_reason_vi", "")), "Cần Đạo: Hỏa Đạo", "choice 1 carries lock_reason_vi")
	assert_eq(str(chs[1].get("lock_reason_en", "")), "Requires Way: Fire Dao", "choice 1 carries lock_reason_en")
	assert_false(bool(chs[2].get("locked", false)), "appended free exit is unlocked")


# --- 3. Resolver preview & refusal when locked, then success once unlocked -----------------------

func test_locked_special_branch_preview_and_resolve_refusal_then_unlock_succeeds() -> void:
	var w: Dictionary = _mini_fixture(8103)
	var val: _EventValidator = w.val
	var res: _EventResolver = w.res
	var eng: _EventEngine = w.eng
	var c: Character = w.c
	var db: WorldDB = w.db

	var raw_ev := {
		"title": "Xích Viêm Thạch Thất",
		"text": "Hỏa khí cuồn cuộn trong thạch thất.",
		"choices": [
			{
				"label": "Lùi ra ngoài",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Ngươi bình an rời đi.", "effects": []},
			},
			{
				"label": "Thu lấy Xích Viêm Tinh",
				"show_conditions": {"type": "player_has_way", "way_id": "hoa"},
				"visible_when_locked": true,
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Ngươi luyện hóa Xích Viêm Tinh!", "effects": [{"type": "tu_vi", "amount": 25}]},
			},
		],
	}

	# Phase A: Condition unmet -> locked
	var norm_locked: Dictionary = val.normalize(raw_ev, w.ctx, w.rng, "test:locked_exec", {"env": w.env})
	assert_true(bool(norm_locked.ok), "locked normalize succeeds")
	var ev_locked: Dictionary = norm_locked.event
	var previews_locked: Array = res.preview_choices(c, w.sheet, ev_locked)
	assert_eq(previews_locked.size(), 2, "preview_choices covers all choices")
	assert_true(bool(previews_locked[0].ok), "normal choice preview ok")
	assert_false(bool(previews_locked[1].ok), "locked special branch preview ok == false")
	assert_true(bool(previews_locked[1].get("locked", false)), "locked special branch preview locked == true")
	assert_true(bool(previews_locked[1].get("special_branch", false)), "locked special branch flag set in preview")
	assert_eq(str(previews_locked[1].get("reason_vi", "")), "Cần Đạo: Hỏa Đạo", "preview reason_vi populated")
	assert_eq(str(previews_locked[1].get("reason_en", "")), "Requires Way: Fire Dao", "preview reason_en populated")

	var tv_before: float = c.tu_vi
	var ev_count_before: int = db.count("events")
	var r_refused: Dictionary = res.resolve(c, w.sheet, w.rng, ev_locked, 1)
	assert_false(bool(r_refused.get("ok", true)), "EventResolver.resolve refuses locked special branch")
	assert_true(bool(r_refused.get("locked", false)), "refusal marks locked == true")
	assert_eq(str(r_refused.get("error", "")), "locked_special_branch", "refusal carries error code")
	assert_near(c.tu_vi, tv_before, 1e-6, "refused locked choice grants 0 tu_vi")

	var eng_refused: Dictionary = eng.resolve_event(c, w.sheet, w.rng, ev_locked, 1, 1201, 0)
	assert_false(bool(eng_refused.get("ok", true)), "EventEngine.resolve_event refuses locked special branch")
	assert_false(eng.busy, "EventEngine.busy remains false after refusal")
	assert_eq(db.count("events"), ev_count_before, "refusal writes 0 WorldDB event records")

	# Phase B: Condition met -> unlocked & resolvable!
	c.ways_unlocked = ["hoa"]
	db.get_record("people", c.id)["ways_unlocked"] = ["hoa"]
	var ctx_met: Dictionary = EventContext.build(c, w.gd, db, w.sheet, 1201, 0, "vi")
	var env_met: Dictionary = w.tpl.env_from_ctx(ctx_met, db.get_record("people", w.npc_id))
	var norm_unlocked: Dictionary = val.normalize(raw_ev, ctx_met, w.rng, "test:unlocked_exec", {"env": env_met})
	assert_true(bool(norm_unlocked.ok), "unlocked normalize succeeds")
	var ev_unlocked: Dictionary = norm_unlocked.event
	assert_true(bool(ev_unlocked.choices[1].get("special_branch", false)), "unlocked choice keeps special_branch == true")
	assert_false(bool(ev_unlocked.choices[1].get("locked", true)), "unlocked choice has locked == false")
	var previews_unlocked: Array = res.preview_choices(c, w.sheet, ev_unlocked)
	assert_true(bool(previews_unlocked[1].ok), "unlocked special branch preview ok == true")
	assert_true(bool(previews_unlocked[1].get("special_branch", false)), "unlocked preview has special_branch == true")
	assert_eq(
		str(previews_unlocked[1].get("unlock_reason_en", "")),
		"Requires Way: Fire Dao",
		"unlocked preview carries unlock_reason_en"
	)

	var r_ok: Dictionary = res.resolve(c, w.sheet, w.rng, ev_unlocked, 1)
	assert_true(bool(r_ok.get("ok", false)) and bool(r_ok.get("success", false)), "unlocked special branch resolves cleanly")
	assert_true(c.tu_vi > tv_before, "unlocked special branch applies its reward")


# --- 4. NPC mode drops unmet visible_when_locked & resolve_npc skips locked ----------------------

func test_npc_mode_filters_unmet_visible_when_locked_and_resolve_npc_skips_locked() -> void:
	var w: Dictionary = _mini_fixture(8104)
	var val: _EventValidator = w.val
	var res: _EventResolver = w.res
	var db: WorldDB = w.db

	var npc_rec: Dictionary = db.get_record("people", w.npc_id)
	var raw_ev := {
		"title": "Duyên Ngộ Hỏa Mạch",
		"text": "Gặp hỏa mạch giữa đường.",
		"choices": [
			{
				"label": "Đi ngang qua",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Bình yên.", "effects": []},
			},
			{
				"label": "Dừng lại quan sát",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Quan sát kỹ.", "effects": []},
			},
			{
				"label": "Nhánh Đặc Biệt của người chơi",
				"show_conditions": {"type": "player_has_way", "way_id": "hoa"},
				"visible_when_locked": true,
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Chỉ dành cho người chơi.", "effects": []},
			},
		],
	}
	var norm_npc: Dictionary = val.normalize(raw_ev, w.ctx, w.rng, "test:npc", {"env": w.env, "npc_mode": true})
	assert_true(bool(norm_npc.ok), "NPC normalize succeeds")
	assert_eq(Array(norm_npc.event.choices).size(), 2, "npc_mode drops unmet visible_when_locked choice")

	# Defensive test: even if a locked choice is manually injected at index 0, resolve_npc skips it
	var synthetic_ev := {
		"template_id": "ev_npc_skip_locked",
		"title": "Kiểm tra NPC bỏ qua khóa",
		"log": "NPC kiểm tra.",
		"place_id": w.p1_id,
		"choices": [
			{
				"label": "Bị khóa",
				"locked": true,
				"special_branch": true,
				"tags": ["bold"],
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Không được chọn.", "effects": []},
				"failure": {"text": "Không được chọn.", "effects": []},
			},
			{
				"label": "Hợp lệ",
				"locked": false,
				"tags": ["cautious"],
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Hợp lệ.", "effects": []},
				"failure": {"text": "Hợp lệ.", "effects": []},
			},
		],
	}
	var npc_res: Dictionary = res.resolve_npc(npc_rec, synthetic_ev, 1201, 0, 4242)
	assert_true(bool(npc_res.get("ok", false)), "resolve_npc succeeds on remaining unlocked choice")
	assert_eq(int(npc_res.get("choice_index", -1)), 1, "resolve_npc never picks locked choice 0")


# --- 5. EventTemplateSource.fill_template preserves visible_when_locked for player, not NPC ------

func test_event_template_source_fill_template_preserves_visible_when_locked_for_player_not_npc() -> void:
	var w: Dictionary = _mini_fixture(8105)
	var tpl: _EventTemplateSource = w.tpl
	var val: _EventValidator = w.val

	var tmpl := {
		"id": "ev_tpl_special_branch_test",
		"kind": "pulse",
		"place_kinds": ["any"],
		"title": "Thử Thách Hỏa Diễm",
		"text": "Lửa cổ bùng lên trước mặt {root}.",
		"log": "{root} gặp lửa cổ.",
		"choices": [
			{
				"label": "Vòng qua",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Ngươi tránh sang bên.", "effects": []},
			},
			{
				"label": "Thu phục cổ hỏa",
				"show_conditions": {"type": "player_has_way", "way_id": "hoa"},
				"visible_when_locked": true,
				"lock_hint_vi": "Cần Đạo: Hỏa Đạo",
				"lock_hint_en": "Requires Way: Fire Dao",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Cổ hỏa quy phục.", "effects": []},
			},
		],
	}
	var filled_player: Dictionary = tpl.fill_template(tmpl, w.ctx, "", w.rng, {}, {}, w.env, false)
	assert_false(filled_player.is_empty(), "player fill_template returns raw event")
	assert_eq(Array(filled_player.choices).size(), 2, "player fill_template keeps locked visible_when_locked choice")
	var norm_player: Dictionary = val.normalize(filled_player, w.ctx, w.rng, str(filled_player.source), {"env": w.env})
	assert_true(bool(norm_player.ok), "player normalize succeeds after fill_template")
	assert_true(bool(norm_player.event.choices[1].get("locked", false)), "choice 1 normalized as locked")
	assert_eq(str(norm_player.event.choices[1].get("lock_reason_en", "")), "Requires Way: Fire Dao", "EN hint preserved")

	# In npc_mode, fill_template drops the unmet visible_when_locked choice (leaving <2 -> empty)
	var filled_npc: Dictionary = tpl.fill_template(tmpl, w.ctx, "", w.rng, {}, {}, w.env, true)
	assert_true(filled_npc.is_empty(), "npc_mode fill_template drops unmet visible_when_locked choice")


# --- 6. CentreWindow renders locked special branch in VI & switches to EN live (AC-L10N-12) ------

func test_centre_window_renders_locked_special_branch_and_switches_locale_live() -> void:
	var w: Dictionary = _mini_fixture(8106)
	var loc: Loc = _make_isolated_loc(w.gd, "vi")
	var cw: CentreWindow = auto_free(CentreWindow.new())
	cw.loc = loc
	add_child(cw)

	var ev := {
		"title": "Xích Viêm Thạch Thất",
		"text": "Hỏa khí bốc cao trong thạch thất.",
		"kind": "pulse",
		"choices": [
			{
				"label": "Quan sát cẩn thận",
				"affordable": true,
				"always_costs": [],
				"check": {"type": "none"},
			},
			{
				"label": "Khơi thông Hỏa Mạch",
				"affordable": false,
				"special_branch": true,
				"visible_when_locked": true,
				"locked": true,
				"lock_reason_vi": "Cần Đạo: Hỏa Đạo",
				"lock_reason_en": "Requires Way: Fire Dao",
				"disable_reason": "Cần Đạo: Hỏa Đạo",
				"always_costs": [],
				"check": {"type": "none"},
			},
		],
	}
	var odds := [
		{"ok": true, "chance": -1.0, "text": "", "reason": ""},
		{
			"ok": false,
			"locked": true,
			"special_branch": true,
			"chance": -1.0,
			"text": "",
			"reason": "Cần Đạo: Hỏa Đạo",
			"reason_vi": "Cần Đạo: Hỏa Đạo",
			"reason_en": "Requires Way: Fire Dao",
		},
	]

	cw.show_event(ev, odds)
	var vi_txt: String = _all_texts(cw)
	var btn_locked: Button = cw.find_child("Choice_1", true, false) as Button
	assert_true(btn_locked != null and btn_locked.visible, "locked special branch button is visible")
	assert_true(btn_locked.disabled, "locked special branch button is disabled")
	assert_true(vi_txt.contains("Nhánh Đặc Biệt · Cần Đạo: Hỏa Đạo"), "VI locked special branch requirement rendered")
	assert_true(vi_txt.contains("Đã khóa"), "VI locked badge rendered")
	assert_false(vi_txt.contains("ui.centre."), "zero raw L10n keys in VI")
	_assert_no_builtin_tips(self, cw)

	var picked: Array = []
	cw.option_chosen.connect(func(idx: int): picked.append(idx))
	btn_locked.pressed.emit()
	assert_eq(picked, [], "locked special branch never emits option_chosen")

	# Live locale switch VI -> EN without closing/reopening modal (AC-L10N-12)
	loc.set_locale("en")
	cw.refresh_locale()
	var en_txt: String = _all_texts(cw)
	var btn_locked_en: Button = cw.find_child("Choice_1", true, false) as Button
	assert_true(btn_locked_en != null and btn_locked_en.disabled, "locked button remains disabled after locale switch")
	assert_true(
		en_txt.contains("Special Branch · Requires Way: Fire Dao"),
		"EN locked special branch requirement updates live on refresh_locale"
	)
	assert_true(en_txt.contains("Locked"), "EN locked badge updates live")
	assert_false(en_txt.contains("Cần Đạo: Hỏa Đạo"), "old VI requirement replaced by EN")
	assert_false(en_txt.contains("ui.centre."), "zero raw L10n keys in EN")
	_assert_no_builtin_tips(self, cw)


# --- 7. CentreWindow renders unlocked special branch with badge & emits option_chosen ------------

func test_centre_window_renders_unlocked_special_branch_badge_and_emits_option_chosen() -> void:
	var w: Dictionary = _mini_fixture(8107)
	var loc: Loc = _make_isolated_loc(w.gd, "vi")
	var cw: CentreWindow = auto_free(CentreWindow.new())
	cw.loc = loc
	add_child(cw)

	var ev := {
		"title": "Xích Viêm Thạch Thất",
		"text": "Hỏa khí giao cảm với Đạo tâm.",
		"kind": "pulse",
		"choices": [
			{
				"label": "Rời đi",
				"affordable": true,
				"always_costs": [],
				"check": {"type": "none"},
			},
			{
				"label": "Thu phục Xích Viêm Tinh",
				"affordable": true,
				"special_branch": true,
				"visible_when_locked": true,
				"locked": false,
				"lock_reason_vi": "Cần Đạo: Hỏa Đạo",
				"lock_reason_en": "Requires Way: Fire Dao",
				"always_costs": [],
				"check": {"type": "none"},
			},
		],
	}
	var odds := [
		{"ok": true, "chance": -1.0, "text": "", "reason": ""},
		{
			"ok": true,
			"locked": false,
			"special_branch": true,
			"chance": -1.0,
			"text": "",
			"reason": "",
			"unlock_reason_vi": "Cần Đạo: Hỏa Đạo",
			"unlock_reason_en": "Requires Way: Fire Dao",
		},
	]

	cw.show_event(ev, odds)
	var vi_txt: String = _all_texts(cw)
	var btn_unlocked: Button = cw.find_child("Choice_1", true, false) as Button
	assert_true(btn_unlocked != null and not btn_unlocked.disabled, "unlocked special branch button is enabled")
	assert_true(vi_txt.contains("✦ Nhánh Đặc Biệt"), "VI unlocked Special Branch badge rendered")
	assert_true(vi_txt.contains("Cần Đạo: Hỏa Đạo"), "VI unlock trigger explanation rendered")
	assert_false(vi_txt.contains("ui.centre."), "zero raw L10n keys in VI")
	_assert_no_builtin_tips(self, cw)

	loc.set_locale("en")
	cw.refresh_locale()
	var en_txt: String = _all_texts(cw)
	assert_true(en_txt.contains("✦ Special Branch"), "EN unlocked Special Branch badge rendered live")
	assert_true(en_txt.contains("Requires Way: Fire Dao"), "EN unlock trigger explanation rendered live")
	assert_false(en_txt.contains("ui.centre."), "zero raw L10n keys in EN")

	var picked: Array = []
	cw.option_chosen.connect(func(idx: int): picked.append(idx))
	(cw.find_child("Choice_1", true, false) as Button).pressed.emit()
	assert_eq(picked, [1], "clicking unlocked special branch emits option_chosen(1)")
	_assert_no_builtin_tips(self, cw)
