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
const _EventStoreAlias = preload("res://src/gameplay/events/event_store.gd")
const WindowUiHelpersAlias = preload("res://src/ui/windows/window_ui_helpers.gd")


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


func _mini_fixture(seed_v: int = 8101, unfreeze_stems: Array = []) -> Dictionary:
	var gd: GameData = TestFixtures.clone_game_data(unfreeze_stems) if not unfreeze_stems.is_empty() else game_data()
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
	assert_eq(str(d_all.vi), "Cần: Hỏa Đạo và cảnh giới Trúc Cơ+", "all compound joined with ' + '")
	assert_eq(
		str(d_all.en),
		"Requires: Fire Dao and Foundation Establishment+ realm",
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
	assert_eq(str(d_any.vi), "Cần: Đạo Lữ hoặc Kết Nghĩa", "any compound VI joined with ' hoặc '")
	assert_eq(str(d_any.en), "Requires: Dao Companion or Sworn Sibling", "any compound EN joined with ' or '")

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
		"Fire Dao",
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
	assert_true(vi_txt.contains("Cần Đạo: Hỏa Đạo"), "VI locked special branch requirement rendered")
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
		en_txt.contains("Requires Way: Fire Dao"),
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
	assert_true(vi_txt.contains("Mở khóa nhờ: Hỏa Đạo"), "VI unlock trigger explanation rendered")
	assert_false(vi_txt.contains("ui.centre."), "zero raw L10n keys in VI")
	_assert_no_builtin_tips(self, cw)

	loc.set_locale("en")
	cw.refresh_locale()
	var en_txt: String = _all_texts(cw)
	assert_true(en_txt.contains("✦ Special Branch"), "EN unlocked Special Branch badge rendered live")
	assert_true(en_txt.contains("Unlocked by: Fire Dao"), "EN unlock trigger explanation rendered live")
	assert_false(en_txt.contains("ui.centre."), "zero raw L10n keys in EN")

	var picked: Array = []
	cw.option_chosen.connect(func(idx: int): picked.append(idx))
	(cw.find_child("Choice_1", true, false) as Button).pressed.emit()
	assert_eq(picked, [1], "clicking unlocked special branch emits option_chosen(1)")
	_assert_no_builtin_tips(self, cw)


# --- 8. Task 8 hardening (2026-12-05): fail-closed locks, env binding, cast_key conditions -------

static func _vwl_raw(show_cond: Dictionary) -> Dictionary:
	return {
		"title": "Thử Thách",
		"text": "Một lối đi kỳ lạ.",
		"choices": [
			{
				"label": "Lùi ra",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Ngươi lùi.", "effects": []},
			},
			{
				"label": "Tiến vào",
				"show_conditions": show_cond,
				"visible_when_locked": true,
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Ngươi tiến vào.", "effects": []},
			},
		],
	}


func test_normalize_without_env_keeps_unmet_visible_when_locked_choice_locked() -> void:
	var w: Dictionary = _mini_fixture(8201)
	var val: _EventValidator = w.val
	var norm: Dictionary = val.normalize(_vwl_raw({"type": "player_has_way", "way_id": "hoa"}), w.ctx, w.rng, "test:noenv")
	assert_true(bool(norm.ok), "normalize without env succeeds")
	var ch: Dictionary = norm.event.choices[1]
	assert_true(bool(ch.get("special_branch", false)), "special branch kept")
	assert_true(bool(ch.get("locked", false)), "no env => fail closed (locked), never silently unlocked")


func test_fill_template_stamps_locked_and_normalize_honours_it_with_stale_env() -> void:
	var w: Dictionary = _mini_fixture(8202)
	var tpl: _EventTemplateSource = w.tpl
	var val: _EventValidator = w.val
	var t: Dictionary = _vwl_raw({"type": "attitude_min", "value": 5})
	t["id"] = "ev_stamp_test"
	t["kind"] = "pulse"
	t["place_kinds"] = ["any"]
	t["log"] = "{root} thử."
	# NPC (attitude 10) is bound by the template source, so the other-scoped condition is MET.
	var filled: Dictionary = tpl.fill_template(t, w.ctx, str(w.npc_id), w.rng)
	assert_false(bool(filled.choices[1].get("locked", true)), "fill_template stamps locked=false when met")
	# Pre-binding env (other == {}) is what pulse/hook used to pass to normalize.
	var stale_env: Dictionary = tpl.env_from_ctx(w.ctx)
	var norm: Dictionary = val.normalize(filled, w.ctx, w.rng, "test:stale", {"env": stale_env})
	assert_false(bool(norm.event.choices[1].get("locked", true)), "stamped lock state wins over stale env")
	# And the engine helper rebinds other from the resolved npc id.
	var eng: _EventEngine = w.eng
	var rebound: Dictionary = eng._env_with_bound_npc(w.ctx, stale_env, filled)
	assert_eq(str(Dictionary(rebound.get("other", {})).get("id", "")), str(w.npc_id), "env.other rebound to bound npc")
	var raw_unstamped: Dictionary = _vwl_raw({"type": "attitude_min", "value": 5})
	raw_unstamped["npc"] = {"id_resolved": str(w.npc_id)}
	var norm2: Dictionary = val.normalize(
		raw_unstamped, w.ctx, w.rng, "test:rebound", {"env": eng._env_with_bound_npc(w.ctx, stale_env, raw_unstamped)}
	)
	assert_false(bool(norm2.event.choices[1].get("locked", true)), "rebound env unlocks other-scoped condition")


func test_person_alive_cast_key_takes_precedence_over_env_other() -> void:
	var w: Dictionary = _mini_fixture(8203)
	var db: WorldDB = w.db
	var gd: GameData = w.gd
	var alive_id: String = db.add("people", {"name": "Tô Cẩm Loan", "alive": true, "cast_key": "ck_t8_alive", "is_player": false})
	var dead_id: String = db.add("people", {"name": "Người Mất", "alive": false, "cast_key": "ck_t8_dead", "is_player": false})
	var env: Dictionary = w.env
	env["other"] = db.get_record("people", dead_id)
	var cond := {"type": "person_alive", "cast_key": "ck_t8_alive", "value": true}
	assert_true(EventConditions.evaluate(cond, env, gd, db), "cast_key person is alive even when env.other is dead")
	assert_false(
		EventConditions.evaluate({"type": "person_alive", "cast_key": "ck_t8_dead", "value": true}, env, gd, db),
		"cast_key dead person is not alive"
	)
	assert_false(
		EventConditions.evaluate({"type": "person_alive", "value": true}, env, gd, db),
		"without cast_key env.other (dead) is used"
	)
	assert_true(alive_id != "")


func test_tie_kind_cast_key_checks_named_person_and_hint_names_them() -> void:
	var w: Dictionary = _mini_fixture(8204)
	var db: WorldDB = w.db
	var gd: GameData = w.gd
	var heroine_id: String = db.add(
		"people", {"name": "Tô Cẩm Loan", "alive": true, "cast_key": "ck_t8_heroine", "is_player": false}
	)
	db.add("ties", {"a": str(w.c.id), "b": heroine_id, "kind": "dao_lu", "pin": {"dao_lu": true}})
	var env: Dictionary = w.env  # env.other is the sect NPC with no tie to the player
	assert_false(
		EventConditions.evaluate({"type": "tie_kind", "value": "dao_lu"}, env, gd, db), "env.other has no dao_lu tie"
	)
	assert_true(
		EventConditions.evaluate({"type": "tie_kind", "value": "dao_lu", "cast_key": "ck_t8_heroine"}, env, gd, db),
		"cast_key resolves the tie against the named person"
	)
	assert_false(
		EventConditions.evaluate({"type": "tie_kind", "value": "ket_nghia", "cast_key": "ck_t8_heroine"}, env, gd, db),
		"other tie kinds stay false"
	)
	var d: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "tie_kind", "value": "dao_lu", "cast_key": "ck_t8_heroine"}, {}, gd, db
	)
	assert_eq(str(d.en), "Requires: Dao Companion with Tô Cẩm Loan", "EN tie hint names the person")
	assert_eq(str(d.vi), "Cần: Đạo Lữ với Tô Cẩm Loan", "VI tie hint names the person")


func test_world_flag_line_exclude_cast_keys_skips_named_speaker() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var doc := {
		"world_flag_lines":
		[
			{
				"id": "wfl_t8_excl",
				"verbs": ["greet"],
				"results": ["accept"],
				"requires_flags": ["arc_t8_exclude_probe"],
				"exclude_cast_keys": ["ck_t8_self"],
				"text": "Nghe đồn Tô Cẩm Loan sắp kết đạo lữ.",
			},
		],
	}
	_EventStoreAlias.set_flag(db, "world", "arc_t8_exclude_probe", -1, true)
	var player: Dictionary = {"id": "p_pl", "name": "Lâm Uyên", "is_player": true}
	var speaker_self: Dictionary = {"id": "p_self", "name": "Tô Cẩm Loan", "cast_key": "ck_t8_self", "attitude": 20}
	var speaker_other: Dictionary = {"id": "p_other", "name": "Tần Hạc", "cast_key": "ck_t8_other", "attitude": 20}
	db.add("people", player)
	db.add("people", speaker_self)
	db.add("people", speaker_other)
	var r_self: Dictionary = DialogueVoice.pick_world_reaction(gd, db, speaker_self, player, "greet", "accept", {}, 7, 3, doc)
	var r_other: Dictionary = DialogueVoice.pick_world_reaction(gd, db, speaker_other, player, "greet", "accept", {}, 7, 3, doc)
	assert_true(r_self.is_empty(), "the heroine never gossips about herself")
	assert_false(r_other.is_empty(), "other speakers still pick the line")


func test_event_data_validator_enforces_special_branch_contract() -> void:
	var w: Dictionary = _mini_fixture(8205)
	var gd: GameData = w.gd
	var base: Dictionary = _vwl_raw({"type": "player_has_way", "way_id": "hoa"})
	base["id"] = "ev_t8_contract"
	base["kind"] = "pulse"
	base["place_kinds"] = ["any"]
	base["log"] = "{root} thử."

	var no_sc: Dictionary = base.duplicate(true)
	no_sc.choices[1].erase("show_conditions")
	var e1: Array[String] = []
	var w1: Array[String] = []
	_EventDataValidator.validate_event_record(no_sc, "t", gd, e1, w1)
	assert_true(e1.any(func(m): return m.contains("non-empty show_conditions")), "vwl without show_conditions errors")

	var bad_type: Dictionary = base.duplicate(true)
	bad_type.choices[1]["show_conditions"] = "player_has_way"
	var e2: Array[String] = []
	_EventDataValidator.validate_event_record(bad_type, "t", gd, e2, [])
	assert_true(e2.any(func(m): return m.contains("show_conditions must be an object")), "non-dict show_conditions errors")

	var half_pair: Dictionary = base.duplicate(true)
	half_pair.choices[1]["lock_hint_vi"] = "Cần Đạo: Hỏa Đạo"
	var e3: Array[String] = []
	_EventDataValidator.validate_event_record(half_pair, "t", gd, e3, [])
	assert_true(e3.any(func(m): return m.contains("must come as a pair")), "lone lock_hint_vi errors")

	var too_long: Dictionary = base.duplicate(true)
	too_long.choices[1]["lock_hint_vi"] = "x".repeat(121)
	too_long.choices[1]["lock_hint_en"] = "y".repeat(121)
	var e4: Array[String] = []
	_EventDataValidator.validate_event_record(too_long, "t", gd, e4, [])
	assert_true(e4.any(func(m): return m.contains("exceeds 120")), "hints over 120 chars error")

	var opaque: Dictionary = base.duplicate(true)
	opaque.choices[1]["show_conditions"] = {"type": "has_flag", "flag": "some_flag"}
	var e5: Array[String] = []
	_EventDataValidator.validate_event_record(opaque, "t", gd, e5, [])
	assert_true(e5.any(func(m): return m.contains("opaque")), "opaque predicate without explicit hints errors")
	opaque.choices[1]["lock_hint_vi"] = "Cần biến cố"
	opaque.choices[1]["lock_hint_en"] = "Requires event"
	var e6: Array[String] = []
	_EventDataValidator.validate_event_record(opaque, "t", gd, e6, [])
	assert_false(e6.any(func(m): return m.contains("opaque")), "explicit hints satisfy the opaque rule")

	var npc_ev: Dictionary = base.duplicate(true)
	npc_ev["npc_capable"] = true
	var w7: Array[String] = []
	_EventDataValidator.validate_event_record(npc_ev, "t", gd, [], w7)
	assert_true(w7.any(func(m): return m.contains("npc_capable")), "vwl on npc_capable event warns")


func test_way_hint_text_has_no_way_of_prefix_or_double_dao() -> void:
	var w: Dictionary = _mini_fixture(8206)
	var gd: GameData = w.gd
	var checked: int = 0
	for way in Array(gd.file("dao").get("ways", [])):
		var nm: Dictionary = _EventValidator._way_names(gd, str((way as Dictionary).get("id", "")))
		var en: String = str(nm.en)
		assert_false(en.begins_with("Way of"), "no 'Way of' in EN name: %s" % en)
		assert_false(en.contains("Dao Dao"), "no doubled Dao in EN name: %s" % en)
		checked += 1
	assert_true(checked > 0)
	assert_eq(str(_EventValidator._way_category_names("arts").vi), "Nghệ Đạo")
	var d: Dictionary = _EventValidator.describe_condition_requirement(
		{
			"type": "any",
			"items": [{"type": "player_has_way", "way_id": "bang"}, {"type": "player_has_way", "way_id": "hoa"}],
		},
		{},
		gd,
		w.db
	)
	assert_eq(str(d.en), "Requires Way: Ice Dao or Fire Dao", "way compound factors the prefix once")
	assert_eq(str(d.vi), "Cần Đạo: Băng Đạo hoặc Hỏa Đạo")
	var neg: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "player_has_way", "way_id": "hoa", "value": false}, {}, gd, w.db
	)
	assert_true(str(neg.en).contains("not having"), "value:false is not described as a positive requirement")


func test_shipped_special_branch_hints_are_clean() -> void:
	# Data-driven audit over every shipped visible_when_locked choice (reads live data).
	var w: Dictionary = _mini_fixture(8207)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var offenders: Array[String] = []
	var total: int = 0
	var docs: Array = [gd.file("events_stories"), gd.file("events_templates"), gd.file("events_hooks")]
	for doc in docs:
		for key in ["events", "templates"]:
			for rec in Array((doc as Dictionary).get(key, [])):
				if not (rec is Dictionary):
					continue
				for ch in Array((rec as Dictionary).get("choices", [])):
					if not (ch is Dictionary) or not bool((ch as Dictionary).get("visible_when_locked", false)):
						continue
					total += 1
					var cd: Dictionary = ch as Dictionary
					var sc: Dictionary = cd.get("show_conditions", {}) as Dictionary if cd.get("show_conditions") is Dictionary else {}
					var d: Dictionary = _EventValidator.describe_condition_requirement(sc, cd, gd, db)
					var tag: String = "%s c?" % str((rec as Dictionary).get("id", "?"))
					for lang in ["vi", "en"]:
						var txt: String = str(d.get(lang, ""))
						if txt.contains("Way: Way of") or txt.contains("Dao Dao") or txt.contains("Đạo Đạo"):
							offenders.append("%s %s bad way text: %s" % [tag, lang, txt])
						if txt == "Requires special condition" or txt == "Cần điều kiện đặc biệt":
							offenders.append("%s %s generic fallback" % [tag, lang])
						if txt.length() > 120:
							offenders.append("%s %s too long (%d)" % [tag, lang, txt.length()])
	assert_true(total > 0, "audit saw special branches")
	assert_eq(offenders, [], "shipped special-branch hints are clean (%d audited)" % total)


func test_pending_special_branch_survives_save_load_and_still_refuses() -> void:
	var spec := {"mode": "roll", "name": "Hàn Lập Thử", "gender": "male", "origin": "tan_tu", "playthrough_mode": "one_life"}
	var s: GameSession = TestFixtures.cached_small_session(8210, spec)
	var raw: Dictionary = _vwl_raw({"type": "player_has_way", "way_id": "hoa"})
	raw["choices"][1]["lock_hint_vi"] = "Cần Đạo: Hỏa Đạo"
	raw["choices"][1]["lock_hint_en"] = "Requires Way: Fire Dao"
	var norm: Dictionary = s.validator.normalize(raw, s.event_context(), s.rng, "test:save", {"env": s.templates.env_from_ctx(s.event_context())})
	assert_true(bool(norm.ok))
	s.pending_event = norm.event
	s.pending_meta = {"source": "test:save", "warnings": [], "llm_error": ""}
	var dump: Dictionary = s.to_dict()
	var t: GameSession = TestFixtures.cached_small_session(8210, spec)
	var loaded: Dictionary = t.load_dict(dump)
	assert_true(bool(loaded.get("ok", true)), "load_dict ok")
	var ch: Dictionary = t.pending_event.choices[1]
	assert_true(bool(ch.get("special_branch", false)), "special_branch survives roundtrip")
	assert_true(bool(ch.get("locked", false)), "locked survives roundtrip")
	assert_eq(str(ch.get("lock_reason_en", "")), "Requires Way: Fire Dao")
	assert_eq(str(ch.get("lock_reason_vi", "")), "Cần Đạo: Hỏa Đạo")
	var r: Dictionary = t.choose(1)
	assert_false(bool(r.get("ok", true)), "loaded session still refuses the locked branch")
	assert_true(t.has_pending_event(), "refusal leaves the event pending")


# --- 9. CentreWindow hardening: focus trap, locked/unaffordable render ---------------------------

func _ev_with_locked_third() -> Array:
	var ev := {
		"title": "Khóa",
		"text": "Thử.",
		"kind": "pulse",
		"choices": [
			{"label": "A", "affordable": true, "always_costs": [], "check": {"type": "none"}},
			{"label": "B", "affordable": true, "always_costs": [], "check": {"type": "none"}},
			{
				"label": "C",
				"affordable": false,
				"special_branch": true,
				"visible_when_locked": true,
				"locked": true,
				"lock_reason_vi": "Cần Đạo: Hỏa Đạo",
				"lock_reason_en": "Requires Way: Fire Dao",
				"always_costs": [{"type": "linh_thach", "amount": -50}],
				"outcome_summary": "Thành công: tu_vi",
				"check": {"type": "none"},
			},
			{
				"label": "D",
				"affordable": false,
				"special_branch": true,
				"visible_when_locked": true,
				"locked": false,
				"lock_reason_vi": "Cần Đạo: Hỏa Đạo",
				"lock_reason_en": "Requires Way: Fire Dao",
				"disable_reason": "needs 50 linh thạch",
				"always_costs": [],
				"check": {"type": "none"},
			},
		],
	}
	var odds := [
		{"ok": true, "chance": -1.0, "text": "", "reason": ""},
		{"ok": true, "chance": -1.0, "text": "", "reason": ""},
		{"ok": false, "locked": true, "special_branch": true, "chance": -1.0, "text": "", "reason": "Cần Đạo: Hỏa Đạo", "reason_vi": "Cần Đạo: Hỏa Đạo", "reason_en": "Requires Way: Fire Dao"},
		{"ok": false, "special_branch": true, "locked": false, "chance": -1.0, "text": "", "reason": "needs 50 linh thạch", "unlock_reason_vi": "Cần Đạo: Hỏa Đạo", "unlock_reason_en": "Requires Way: Fire Dao"},
	]
	return [ev, odds]


func test_centre_window_focus_trap_skips_disabled_choices_and_locked_card_is_lean() -> void:
	var w: Dictionary = _mini_fixture(8220)
	var loc: Loc = _make_isolated_loc(w.gd, "en")
	var cw: CentreWindow = auto_free(CentreWindow.new())
	cw.loc = loc
	add_child(cw)
	var pair: Array = _ev_with_locked_third()
	cw.show_event(pair[0], pair[1])
	var b2: Button = cw.find_child("Choice_2", true, false) as Button
	var b3: Button = cw.find_child("Choice_3", true, false) as Button
	assert_true(b2.disabled and b2.focus_mode == Control.FOCUS_NONE, "locked choice cannot take focus")
	assert_true(b3.disabled and b3.focus_mode == Control.FOCUS_NONE, "unaffordable choice cannot take focus")
	var focusables: Array[Control] = []
	WindowUiHelpersAlias.collect_focusables(cw, focusables)
	assert_false(focusables.has(b2) or focusables.has(b3), "collect_focusables skips disabled choice buttons")
	assert_true(focusables.has(cw.find_child("Choice_0", true, false)), "enabled choices stay focusable")
	# Locked card: no cost / outcome noise; unlocked-but-unaffordable: no stacked unlock line.
	assert_true(cw.find_child("AlwaysCost_2", true, false) == null, "locked card renders no AlwaysCost")
	assert_true(cw.find_child("OutcomeSummary_2", true, false) == null, "locked card renders no OutcomeSummary")
	assert_true(cw.find_child("DisableReason_2", true, false) != null, "locked card keeps its requirement line")
	assert_true(cw.find_child("SpecialBranchUnlock_3", true, false) == null, "unaffordable card has no stacked unlock line")
	assert_true(cw.find_child("DisableReason_3", true, false) != null, "unaffordable card shows why")
	var txt: String = _all_texts(cw)
	assert_true(txt.contains("Requires Way: Fire Dao"), "EN locked requirement shown once, prefixed by the hint itself")
	assert_false(txt.contains("Special Branch · "), "no duplicated 'Special Branch ·' prefix")


# --- 10. Round-2 engine review fixes (2026-12-05) ------------------------------------------------

## Builds a normalized event from [param show_cond] (met for the fixture player) and returns the CentreWindow
## rendering of its unlocked special branch, in [param lang].
func _unlocked_card_text(show_cond: Dictionary, lang: String, seed_v: int) -> String:
	var w: Dictionary = _mini_fixture(seed_v)
	var norm: Dictionary = w.val.normalize(_vwl_raw(show_cond), w.ctx, w.rng, "test:unlocked", {"env": w.env})
	assert_true(bool(norm.ok))
	var ev: Dictionary = norm.event
	assert_false(bool(ev.choices[1].get("locked", true)), "condition is met => unlocked")
	var odds: Array = w.res.preview_choices(w.c, w.sheet, ev)
	var loc: Loc = _make_isolated_loc(w.gd, lang)
	var cw: CentreWindow = auto_free(CentreWindow.new())
	cw.loc = loc
	add_child(cw)
	cw.show_event(ev, odds)
	return _all_texts(cw)


func test_unlocked_card_text_keeps_no_label_artifact() -> void:
	for cond in [{"type": "realm_min", "value": 0}, {"type": "sect_rank_min", "value": "ngoai_mon"}]:
		var en: String = _unlocked_card_text(cond, "en", 8301)
		assert_true(en.contains("Unlocked by: "), "EN unlocked line present")
		for bad in ["realm:", "rank:", "Requires", "sect:"]:
			assert_false(en.contains(bad), "EN unlocked text has no '%s' artifact (%s)" % [bad, str(cond.type)])
		var vi: String = _unlocked_card_text(cond, "vi", 8302)
		assert_true(vi.contains("Mở khóa nhờ: "), "VI unlocked line present")
		for bad in ["cảnh giới:", "chức vị:", "Cần"]:
			assert_false(vi.contains(bad), "VI unlocked text has no '%s' artifact (%s)" % [bad, str(cond.type)])


func test_unlocked_requirement_strip_is_bounded() -> void:
	var cw: CentreWindow = auto_free(CentreWindow.new())
	cw.loc = _make_isolated_loc(game_data(), "en")
	add_child(cw)
	# Explicit hint with a later colon: only the label clause goes.
	assert_eq(cw._unlocked_by_text("Requires Way: Ice Dao: deep"), "Unlocked by: Ice Dao: deep")
	assert_eq(cw._unlocked_by_text("Requires: not A"), "Unlocked by: not A")
	assert_eq(cw._unlocked_by_text("Nascent Soul+ realm"), "Unlocked by: Nascent Soul+ realm")


func test_llm_source_cannot_unlock_with_locked_false_or_forged_stamp() -> void:
	var w: Dictionary = _mini_fixture(8303)
	var raw: Dictionary = _vwl_raw({"type": "player_has_way", "way_id": "hoa"})
	raw["choices"][1]["locked"] = false
	var n1: Dictionary = w.val.normalize(raw, w.ctx, w.rng, "llm", {"env": w.env})
	assert_true(bool(n1.event.choices[1].get("locked", false)), "env present: evaluated, not trusted")
	var n2: Dictionary = w.val.normalize(raw, w.ctx, w.rng, "llm")
	assert_true(bool(n2.event.choices[1].get("locked", false)), "no env: fail closed")
	raw["choices"][1]["_lock_stamped"] = true
	var n3: Dictionary = w.val.normalize(raw, w.ctx, w.rng, "llm", {"env": w.env})
	assert_true(bool(n3.event.choices[1].get("locked", false)), "forged stamp ignored for llm source")
	var n4: Dictionary = w.val.normalize(raw, w.ctx, w.rng, "test:authored", {"env": w.env})
	assert_false(n4.event.choices[1].has("_lock_stamped"), "private marker is consumed")
	# Authored JSON may not carry the runtime-only keys at all (data validator rejects them).
	var rec: Dictionary = _vwl_raw({"type": "player_has_way", "way_id": "hoa"})
	rec["id"] = "ev_t8_forged"
	rec["kind"] = "pulse"
	rec["place_kinds"] = ["any"]
	rec["log"] = "{root} thử."
	rec["choices"][1]["_lock_stamped"] = true
	rec["choices"][1]["locked"] = false
	var errs: Array[String] = []
	_EventDataValidator.validate_event_record(rec, "t", w.gd, errs, [])
	assert_true(errs.any(func(m): return m.contains("runtime-only")), "authored _lock_stamped/locked rejected")


func test_buttons_scroll_is_bounded_with_four_rich_cards_at_720p() -> void:
	var w: Dictionary = _mini_fixture(8304)
	var cw: CentreWindow = auto_free(CentreWindow.new())
	cw.loc = _make_isolated_loc(w.gd, "en")
	add_child(cw)
	var choices: Array = []
	var odds: Array = []
	for i in 4:
		choices.append(
			{
				"label": "Rich choice %d with a rather long label that wraps over several lines in the card" % i,
				"affordable": true,
				"special_branch": true,
				"visible_when_locked": true,
				"locked": false,
				"unlock_reason_en": "Nascent Soul+ realm or Fire Dao or Ice Dao or Formation Dao",
				"always_costs": [{"type": "linh_thach", "amount": -50}],
				"outcome_summary": "Success: lots of text about outcomes that goes on and on across the card width. ".repeat(3),
				"check": {"type": "none"},
			}
		)
		odds.append({"ok": true, "special_branch": true, "locked": false, "chance": -1.0, "text": "", "reason": ""})
	cw.show_event({"title": "Rich", "text": "Body.", "kind": "pulse", "choices": choices}, odds)
	await get_tree().process_frame
	await get_tree().process_frame
	cw.fit_height(720.0)
	var sc: ScrollContainer = cw.find_child("ButtonsScroll", true, false) as ScrollContainer
	assert_true(sc != null, "ButtonsScroll exists")
	assert_true(sc.custom_minimum_size.y <= 0.45 * 720.0 + 0.5, "choice stack bounded to 45%% of the viewport (%f)" % sc.custom_minimum_size.y)


func test_compound_hint_marks_every_leaf_including_nested_groups() -> void:
	var w: Dictionary = _mini_fixture(8305)
	var cond := {
		"type": "all",
		"items":
		[
			{"type": "sect_rank_min", "value": "ngoai_mon"},
			{
				"type": "any",
				"items": [{"type": "realm_min", "value": 5}, {"type": "attitude_min", "value": 99}],
			},
		],
	}
	var d: Dictionary = _EventValidator.describe_condition_requirement(cond, {}, w.gd, w.db, w.env, true)
	for lang in ["en", "vi"]:
		var txt: String = str(d.get(lang, ""))
		assert_eq(txt.count("✓") + txt.count("✗"), 3, "each of the 3 leaves is marked once (%s): %s" % [lang, txt])
		assert_eq(txt.count("✓"), 1, "only the met leaf is ticked (%s)" % lang)
	var unmarked: Dictionary = _EventValidator.describe_condition_requirement(cond, {}, w.gd, w.db, w.env, false)
	assert_false(str(unmarked.en).contains("✓") or str(unmarked.en).contains("✗"), "no marks when the branch is unlocked")
	assert_false(str(unmarked.unlock_en).contains("Requires"), "unlock form carries no Requires label")


func test_not_hint_wording_is_natural() -> void:
	var w: Dictionary = _mini_fixture(8306)
	var a := {"type": "player_has_way", "way_id": "hoa"}
	var b := {"type": "player_has_way", "way_id": "bang"}
	var one: Dictionary = _EventValidator.describe_condition_requirement({"type": "not", "item": a}, {}, w.gd, w.db)
	assert_eq(str(one.en), "Requires: not Fire Dao")
	assert_eq(str(one.vi), "Cần: không Hỏa Đạo")
	var two: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "not", "item": {"type": "any", "items": [a, b]}}, {}, w.gd, w.db
	)
	assert_eq(str(two.en), "Requires: neither Fire Dao nor Ice Dao")
	assert_eq(str(two.vi), "Cần: không phải Hỏa Đạo, cũng không phải Băng Đạo")
	var lt: Dictionary = _EventValidator.describe_condition_requirement({"type": "linh_thach_min", "value": 300}, {}, w.gd, w.db)
	assert_eq(str(lt.en), "Requires: 300 spirit stones or more")


func test_non_special_conditional_choice_stays_hidden_with_and_without_env() -> void:
	var w: Dictionary = _mini_fixture(8307)
	var raw: Dictionary = _vwl_raw({"type": "player_has_way", "way_id": "hoa"})
	raw["choices"][1].erase("visible_when_locked")
	# Ensure 2 unconditional choices + 1 conditional choice so normalize() always succeeds (ok == true)
	# and filtering of "Tiến vào" is asserted unconditionally.
	raw["choices"].append({
		"label": "Quan sát",
		"check": {"type": "none"},
		"always": [],
		"success": {"text": "Ngươi quan sát.", "effects": []},
	})
	raw["id"] = "ev_t8_hidden"
	raw["kind"] = "pulse"
	raw["place_kinds"] = ["any"]
	raw["log"] = "{root} thử."
	var with_env: Dictionary = w.val.normalize(raw.duplicate(true), w.ctx, w.rng, "test:hidden", {"env": w.env})
	assert_true(bool(with_env.ok), "normalize with env succeeds with 2 unconditional choices")
	assert_true(with_env.event.choices.all(func(c): return str(c.label) != "Tiến vào"), "hidden with env")
	# Raw unstamped non-special conditional choice without env MUST fail closed (dropped).
	var raw_no_env: Dictionary = w.val.normalize(raw.duplicate(true), w.ctx, w.rng, "test:hidden_raw")
	assert_true(bool(raw_no_env.ok), "normalize without env succeeds with 2 unconditional choices")
	assert_true(
		raw_no_env.event.choices.all(func(c): return str(c.label) != "Tiến vào"),
		"raw unstamped hidden conditional choice fails closed without env"
	)
	# LLM cannot forge _lock_stamped on a non-special conditional choice to bypass show_conditions.
	var forged: Dictionary = raw.duplicate(true)
	forged["choices"][1]["_lock_stamped"] = true
	var llm_forged: Dictionary = w.val.normalize(forged, w.ctx, w.rng, "llm")
	assert_true(bool(llm_forged.ok), "llm normalize succeeds with 2 unconditional choices")
	assert_true(
		llm_forged.event.choices.all(func(c): return str(c.label) != "Tiến vào"),
		"forged _lock_stamped ignored for llm source without env"
	)
	var filled: Dictionary = w.tpl.fill_template(raw.duplicate(true), w.ctx, str(w.npc_id), w.rng)
	var no_env: Dictionary = w.val.normalize(filled, w.ctx, w.rng, "test:hidden2")
	assert_true(bool(no_env.ok), "template-filled normalize succeeds with 2 unconditional choices")
	assert_true(no_env.event.choices.all(func(c): return str(c.label) != "Tiến vào"), "hidden without env (template source pre-filters)")
	# When show_conditions IS met, a pre-filtered template-source choice stays intact without env via its stamp.
	var raw_met: Dictionary = raw.duplicate(true)
	raw_met["choices"][1]["show_conditions"] = {"type": "sect_rank_min", "value": "ngoai_mon"}
	var filled_met: Dictionary = w.tpl.fill_template(raw_met, w.ctx, str(w.npc_id), w.rng)
	var norm_met: Dictionary = w.val.normalize(filled_met, w.ctx, w.rng, "template:ev_t8_hidden")
	assert_true(bool(norm_met.ok), "pre-filtered met template-source choice normalizes without env")
	assert_true(
		norm_met.event.choices.any(func(c): return str(c.label) == "Tiến vào"),
		"stamped met non-special choice kept intact without env"
	)
	assert_false(norm_met.event.choices[1].has("_lock_stamped"), "stamp consumed and not leaked")
	for c in with_env.event.choices:
		assert_false(bool(c.get("special_branch", false)))


func test_person_name_lookup_is_cached_by_cast_key() -> void:
	var w: Dictionary = _mini_fixture(8308)
	var gd: GameData = w.gd
	var ppl: Array = Array(gd.file("world_history").get("people", []))
	var key: String = ""
	var nm: String = ""
	for p in ppl:
		if p is Dictionary and str((p as Dictionary).get("key", "")) != "" and str((p as Dictionary).get("name", "")) != "":
			key = str(p.key)
			nm = str(p.name).strip_edges()
			break
	assert_true(key != "", "fixture has a world_history person")
	var empty_db := WorldDB.new()
	assert_eq(_EventValidator._person_name_by_cast_key(gd, empty_db, key), nm)
	assert_eq(_EventValidator._person_name_by_cast_key(gd, empty_db, key), nm, "second lookup served from the cache")
	assert_eq(_EventValidator._person_name_by_cast_key(gd, empty_db, "no_such_cast_key"), "")


func test_exclude_cast_keys_type_is_validated() -> void:
	var good := {"world_flag_lines": [{"id": "a", "exclude_cast_keys": ["x", "y"]}, {"id": "b"}]}
	assert_eq(DialogueVoice.validate_exclude_cast_keys(good), [])
	var bad := {
		"world_flag_lines":
		[{"id": "s", "exclude_cast_keys": "x"}, {"id": "n", "exclude_cast_keys": [1]}, {"id": "ok", "exclude_cast_keys": []}]
	}
	assert_eq(DialogueVoice.validate_exclude_cast_keys(bad).size(), 2, "string and non-string member flagged")
	# Malformed data fails closed at pick time (never picked).
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var doc := {
		"world_flag_lines":
		[
			{
				"id": "wfl_bad_excl",
				"verbs": ["greet"],
				"results": ["accept"],
				"requires_flags": ["arc_t8_bad_excl"],
				"exclude_cast_keys": "ck_t8_self",
				"text": "Lời đồn.",
			},
		],
	}
	_EventStoreAlias.set_flag(db, "world", "arc_t8_bad_excl", -1, true)
	var player: Dictionary = {"id": "p_pl", "name": "Lâm Uyên", "is_player": true}
	var npc: Dictionary = {"id": "p_n", "name": "Tần Hạc", "cast_key": "ck_other", "attitude": 20}
	db.add("people", player)
	db.add("people", npc)
	var r: Dictionary = DialogueVoice.pick_world_reaction(gd, db, npc, player, "greet", "accept", {}, 7, 3, doc)
	assert_true(r.is_empty(), "malformed exclude_cast_keys fails closed")


func test_shipped_dialogue_exclude_cast_keys_have_valid_type() -> void:
	var gd: GameData = game_data()
	var doc: Dictionary = gd.file(DialogueVoice.LINES_FILE)
	assert_eq(DialogueVoice.validate_exclude_cast_keys(doc), [], "shipped npc_dialogue_lines.json exclude_cast_keys are Arrays of Strings")
	for lang in ["vi", "en"]:
		var p: String = "res://assets/data/l10n/%s/npc_dialogue_lines.json" % lang
		if FileAccess.file_exists(p):
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
			if parsed is Dictionary:
				assert_eq(DialogueVoice.validate_exclude_cast_keys(parsed as Dictionary), [], "%s overlay" % lang)


func test_shipped_unlocked_text_path_is_clean_for_every_vwl_choice() -> void:
	var w: Dictionary = _mini_fixture(8309)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var cw: CentreWindow = auto_free(CentreWindow.new())
	var loc_vi: Loc = _make_isolated_loc(gd, "vi")
	var loc_en: Loc = _make_isolated_loc(gd, "en")
	var offenders: Array[String] = []
	var total: int = 0
	for doc in [gd.file("events_stories"), gd.file("events_templates"), gd.file("events_hooks")]:
		for key in ["events", "templates"]:
			for rec in Array((doc as Dictionary).get(key, [])):
				if not (rec is Dictionary):
					continue
				for ch in Array((rec as Dictionary).get("choices", [])):
					if not (ch is Dictionary) or not bool((ch as Dictionary).get("visible_when_locked", false)):
						continue
					total += 1
					var cd: Dictionary = ch as Dictionary
					var sc: Dictionary = cd.get("show_conditions", {}) as Dictionary if cd.get("show_conditions") is Dictionary else {}
					var d: Dictionary = _EventValidator.describe_condition_requirement(sc, cd, gd, db)
					var tag: String = str((rec as Dictionary).get("id", "?"))
					for lang in ["vi", "en"]:
						cw.loc = loc_vi if lang == "vi" else loc_en
						var unl: String = str(d.get("unlock_" + lang, ""))
						if unl == "":
							offenders.append("%s %s empty unlock text" % [tag, lang])
							continue
						var shown: String = cw._unlocked_by_text(unl)
						var expected_prefix: String = "Mở khóa nhờ:" if lang == "vi" else "Unlocked by:"
						if not shown.begins_with(expected_prefix):
							offenders.append("%s %s missing '%s' prefix: %s" % [tag, lang, expected_prefix, shown])
						for bad in ["realm:", "rank:", "sect:", "trait:", "cảnh giới:", "chức vị:", "tông môn:", "đặc tính:", "Requires", "Cần "]:
							if shown.contains(bad):
								offenders.append("%s %s unlocked text has '%s': %s" % [tag, lang, bad, shown])
						if shown.count(":") > 1:
							offenders.append("%s %s unlocked text has stray colons: %s" % [tag, lang, shown])
	assert_true(total > 0, "audit saw special branches")
	assert_eq(offenders, [], "unlocked text is clean for %d shipped special branches" % total)


# --- 10. Round-3 hardening tests (UI layout/focus/bars/scroll, Narrator, Validator, Session) -----

func test_round1_2_session_short_circuits_on_locked_choices() -> void:
	var spec := {"mode": "roll", "name": "Hàn Lập Khóa", "gender": "male", "origin": "tan_tu", "playthrough_mode": "one_life"}
	var s: GameSession = TestFixtures.cached_small_session(8210, spec)
	var raw: Dictionary = _vwl_raw({"type": "player_has_way", "way_id": "hoa"})
	raw["choices"][1]["label"] = "Chạy trốn bằng Hỏa Đạo"
	raw["choices"][1]["check"] = {"type": "combat", "situation": "foreseen"}
	raw["choices"][1]["lock_hint_vi"] = "Cần Đạo: Hỏa Đạo"
	raw["choices"][1]["lock_hint_en"] = "Requires Way: Fire Dao"
	var norm: Dictionary = s.validator.normalize(
		raw, s.event_context(), s.rng, "test:shortcircuit", {"env": s.templates.env_from_ctx(s.event_context())}
	)
	assert_true(bool(norm.ok), "event normalized")
	s.pending_event = norm.event
	s.pending_meta = {"source": "test:shortcircuit", "warnings": [], "llm_error": ""}
	# (1) Advisor.event_choice_preview short-circuits on locked choice without running combat/talisman previews.
	var prev_a: Dictionary = Advisor.event_choice_preview(s, s.pending_event, 1)
	assert_false(bool(prev_a.get("ok", true)), "Advisor.event_choice_preview returns ok=false on locked choice")
	assert_true(bool(prev_a.get("locked", false)), "Advisor.event_choice_preview marks locked=true")
	assert_eq(str(prev_a.get("mode", "")), "locked", "Advisor.event_choice_preview mode=='locked'")
	assert_eq(Dictionary(prev_a.get("fight_odds", {})), {}, "locked preview skips combat trial fight_odds")
	assert_eq(Array(prev_a.get("talismans", [])), [], "locked preview skips talismans")
	assert_eq(str(prev_a.get("reason_en", "")), "Requires Way: Fire Dao")
	assert_eq(str(prev_a.get("reason_vi", "")), "Cần Đạo: Hỏa Đạo")
	# (2) Advisor.actions excludes locked special branches.
	var acts: Array = Advisor.actions(s)
	var cmds: Array = acts.map(func(a): return str(Dictionary(a).get("command", "")))
	assert_true(cmds.has("choose 1"), "Advisor.actions includes unlocked choice 1")
	assert_false(cmds.has("choose 2"), "Advisor.actions omits locked choice 2")
	# (3) GameSession.toggle_utility_talisman refuses locked choice_index.
	var tal_res: Dictionary = s.toggle_utility_talisman(
		{"context": "event", "template_id": "than_hanh", "on": true, "choice_index": 1}
	)
	assert_false(bool(tal_res.get("ok", true)), "toggle_utility_talisman refuses locked choice")
	assert_eq(str(tal_res.get("code", "")), "locked", "toggle_utility_talisman returns code=='locked'")
	# (4) GameSession.preview_event_choice refuses locked choice.
	var prev_s: Dictionary = s.preview_event_choice(1)
	assert_false(bool(prev_s.get("ok", true)), "GameSession.preview_event_choice refuses locked choice")
	assert_eq(str(prev_s.get("code", "")), "locked", "preview_event_choice returns code=='locked'")
	assert_true(bool(prev_s.get("locked", false)), "preview_event_choice flags locked=true")
	s.pending_event = {}


func _attach_mock_event_bars(cw: CentreWindow) -> Dictionary:
	var host: Control = cw.get_child(0) as Control
	var prep := PanelContainer.new()
	prep.name = "EventPrepOverrideBar"
	prep.custom_minimum_size = Vector2(0.0, 48.0)
	var prep_row := HBoxContainer.new()
	prep.add_child(prep_row)
	var prep_chk := CheckButton.new()
	prep_chk.name = "EventLayOverrideToggle"
	prep_chk.text = "Lay diagram (100%)"
	prep_row.add_child(prep_chk)
	host.add_child(prep)
	var tal := PanelContainer.new()
	tal.name = "EventTalismanBar"
	tal.custom_minimum_size = Vector2(0.0, 68.0)
	var tal_row := HBoxContainer.new()
	tal.add_child(tal_row)
	var tal_th := CheckButton.new()
	tal_th.name = "EventToggle_than_hanh"
	tal_th.text = "Thần Hành Phù (2)"
	tal_row.add_child(tal_th)
	var tal_at := CheckButton.new()
	tal_at.name = "EventToggle_an_than"
	tal_at.text = "Ẩn Thân Phù (1)"
	tal_row.add_child(tal_at)
	host.add_child(tal)
	return {"prep": prep, "prep_chk": prep_chk, "tal": tal, "tal_th": tal_th, "tal_at": tal_at}


func _make_four_rich_choices(include_locked: bool = false) -> Array:
	var choices: Array = []
	var odds: Array = []
	for i in 4:
		var locked_i: bool = include_locked and i == 3
		choices.append(
			{
				"label": "Rich choice %d with a rather long label that wraps over several lines in the card" % i,
				"affordable": not locked_i,
				"special_branch": true,
				"visible_when_locked": true,
				"locked": locked_i,
				"lock_reason_en": "Requires Way: Fire Dao",
				"lock_reason_vi": "Cần Đạo: Hỏa Đạo",
				"unlock_reason_en": "Nascent Soul+ realm or Fire Dao or Ice Dao or Formation Dao",
				"unlock_reason_vi": "Cảnh giới Nguyên Anh trở lên hoặc Hỏa Đạo hoặc Băng Đạo",
				"always_costs": [{"type": "linh_thach", "amount": -50}],
				"outcome_summary": "Success: lots of text about outcomes that goes on and on across the card width. ".repeat(3),
				"check": {"type": "none"},
			}
		)
		odds.append(
			{"ok": not locked_i, "special_branch": true, "locked": locked_i, "chance": -1.0, "text": "", "reason": ""}
		)
	return [choices, odds]


func test_fit_height_720p_with_four_rich_cards_and_both_bars_fits_and_traps_focus() -> void:
	var w: Dictionary = _mini_fixture(8311)
	var cw: CentreWindow = auto_free(CentreWindow.new())
	cw.loc = _make_isolated_loc(w.gd, "en")
	add_child(cw)
	var pair: Array = _make_four_rich_choices(true)
	cw.show_event(
		{
			"title": "A Long Event Header With Story Badges",
			"story_name": "Eclipse Altar",
			"story_stage": "Act II",
			"text": "Opening chronicle paragraph.\n".repeat(12),
			"kind": "pulse",
			"choices": pair[0],
		},
		pair[1]
	)
	var bars: Dictionary = _attach_mock_event_bars(cw)
	cw.refresh_focus_trap()
	await get_tree().process_frame
	await get_tree().process_frame
	cw.fit_height(720.0)
	var total_h: float = cw.get_combined_minimum_size().y
	assert_true(
		total_h <= 720.0,
		"CentreWindow with 4 rich cards + EventTalismanBar + EventPrepOverrideBar fits 720p (got %.1f)" % total_h
	)
	# Focus trap includes enabled choices AND both external bar toggles, while excluding the locked choice.
	var focusables: Array[Control] = []
	WindowUiHelpersAlias.collect_focusables(cw, focusables)
	var names: Array = focusables.map(func(c): return c.name)
	assert_true(names.has("Choice_0"), "focusables includes unlocked Choice_0")
	assert_false(names.has("Choice_3"), "focusables excludes locked Choice_3")
	assert_true(names.has("EventLayOverrideToggle"), "focusables includes EventPrepOverrideBar toggle")
	assert_true(names.has("EventToggle_than_hanh"), "focusables includes EventTalismanBar than_hanh toggle")
	assert_true(names.has("EventToggle_an_than"), "focusables includes EventTalismanBar an_than toggle")
	cw.refresh_focus_trap()
	var first_f: Control = focusables[0]
	var last_f: Control = focusables[-1]
	assert_eq(last_f, bars.tal_at, "last focusable is the final bar toggle")
	assert_eq(last_f.get_node_or_null(last_f.focus_next), first_f, "Tab wraps from last bar toggle back to first choice")
	assert_eq(first_f.get_node_or_null(first_f.focus_previous), last_f, "Shift+Tab wraps from first choice to last bar toggle")
	# External bars are cleared on Mercy, Summary, and hide_window (P1 #1).
	cw.show_mercy_result("Mercy", "", [], "Opponent defeated.", {"mercy_target_name": "Tô Thanh Tuyền"})
	assert_eq(cw.find_child("EventPrepOverrideBar", true, false), null, "show_mercy_result clears EventPrepOverrideBar")
	assert_eq(cw.find_child("EventTalismanBar", true, false), null, "show_mercy_result clears EventTalismanBar")
	_attach_mock_event_bars(cw)
	cw.show_summary("Outcome", ["Done."])
	assert_eq(cw.find_child("EventPrepOverrideBar", true, false), null, "show_summary clears EventPrepOverrideBar")
	assert_eq(cw.find_child("EventTalismanBar", true, false), null, "show_summary clears EventTalismanBar")
	_attach_mock_event_bars(cw)
	cw.hide_window()
	assert_eq(cw.find_child("EventPrepOverrideBar", true, false), null, "hide_window clears EventPrepOverrideBar")
	assert_eq(cw.find_child("EventTalismanBar", true, false), null, "hide_window clears EventTalismanBar")
	# Coalesced queue_fit_height guard (P2 #4).
	cw.show_summary("Fit Guard", ["Line."])
	cw.queue_fit_height()
	cw.queue_fit_height()
	assert_true(cw._fit_queued, "queue_fit_height marks deferred fit queued")
	await get_tree().process_frame
	assert_false(cw._fit_queued, "queued fit_height flushes and resets _fit_queued")


func test_buttons_scroll_resets_on_new_event_and_preserves_across_refresh_locale() -> void:
	var w: Dictionary = _mini_fixture(8312)
	var cw: CentreWindow = auto_free(CentreWindow.new())
	cw.loc = _make_isolated_loc(w.gd, "vi")
	add_child(cw)
	var pair: Array = _make_four_rich_choices(false)
	cw.show_event({"title": "Event A", "text": "Body A.", "kind": "pulse", "choices": pair[0]}, pair[1])
	await get_tree().process_frame
	await get_tree().process_frame
	cw.fit_height(720.0)
	await get_tree().process_frame
	var btn_sc: ScrollContainer = cw.find_child("ButtonsScroll", true, false) as ScrollContainer
	assert_true(btn_sc != null, "ButtonsScroll exists")
	btn_sc.scroll_vertical = 80
	var scrolled_before: int = btn_sc.scroll_vertical
	assert_true(scrolled_before > 0, "ButtonsScroll can scroll down on 4 rich cards at 720p (%d)" % scrolled_before)
	# Live locale switch preserves ButtonsScroll.scroll_vertical both synchronously and after frame flush.
	cw.loc.set_locale("en")
	cw.refresh_locale()
	assert_eq(btn_sc.scroll_vertical, scrolled_before, "refresh_locale preserves ButtonsScroll.scroll_vertical immediately")
	await get_tree().process_frame
	assert_eq(btn_sc.scroll_vertical, scrolled_before, "refresh_locale preserves ButtonsScroll.scroll_vertical after deferred focus")
	# Opening a new event resets ButtonsScroll.scroll_vertical to 0.
	cw.show_event({"title": "Event B", "text": "Body B.", "kind": "pulse", "choices": pair[0]}, pair[1])
	assert_eq(btn_sc.scroll_vertical, 0, "show_event resets ButtonsScroll.scroll_vertical to 0")
	btn_sc.scroll_vertical = 50
	cw.show_mercy_result("Mercy", "", [], "Outcome.", {"mercy_target_name": "NPC"})
	assert_eq(btn_sc.scroll_vertical, 0, "show_mercy_result resets ButtonsScroll.scroll_vertical to 0")
	btn_sc.scroll_vertical = 50
	cw.show_summary("Summary", ["Line."])
	assert_eq(btn_sc.scroll_vertical, 0, "show_summary resets ButtonsScroll.scroll_vertical to 0")


func test_narrator_generate_event_binds_npc_for_other_scoped_compound_hints() -> void:
	var w: Dictionary = _mini_fixture(8313, ["events_templates"])
	var t := {
		"id": "ev_t8_narrator_other_hint",
		"kind": "pulse",
		"place_kinds": ["any"],
		"weight": 1.0,
		"title": "Gặp {other}",
		"text": "{other} nhìn ngươi.",
		"log": "{root} gặp {other}.",
		"scopes": {"other": {"mode": "existing_sect"}},
		"choices": [
			{
				"label": "Rời đi",
				"tags": ["cautious"],
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Ngươi rời đi.", "effects": []},
			},
			{
				"label": "Nhờ {other} dẫn lối",
				"tags": ["social"],
				"show_conditions": {
					"type": "all",
					"items": [
						{"type": "attitude_min", "value": 5},
						{"type": "realm_min", "value": 5},
					],
				},
				"visible_when_locked": true,
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "{other} đồng ý.", "effects": []},
			},
		],
	}
	Array(w.gd.file("events_templates").templates).append(t)
	var llm := LlmService.new(w.gd)
	var nar := Narrator.new(w.gd, w.db, llm, w.tpl, w.val)
	var res: Dictionary = nar.generate_event(w.ctx, w.rng, "ev_t8_narrator_other_hint")
	assert_true(bool(res.get("ok", false)), "Narrator.generate_event succeeds")
	assert_eq(str(res.event.get("npc_id", "")), str(w.npc_id), "Narrator bound sect NPC")
	var ch: Dictionary = res.event.choices[1]
	assert_true(bool(ch.get("locked", false)), "choice locked due to unmet realm_min")
	var en_hint: String = str(ch.get("lock_reason_en", ""))
	var vi_hint: String = str(ch.get("lock_reason_vi", ""))
	# NPC attitude is 10 >= 5 (met -> ✓), player realm is 0 < 5 (unmet -> ✗).
	assert_eq(en_hint.count("✓"), 1, "Narrator binds NPC so met other-scoped leaf gets ✓ (en: %s)" % en_hint)
	assert_eq(en_hint.count("✗"), 1, "Narrator marks unmet realm leaf with ✗ (en: %s)" % en_hint)
	assert_eq(vi_hint.count("✓"), 1, "Narrator binds NPC so met other-scoped leaf gets ✓ (vi: %s)" % vi_hint)
	assert_eq(vi_hint.count("✗"), 1, "Narrator marks unmet realm leaf with ✗ (vi: %s)" % vi_hint)


func test_interaction_validator_validates_exclude_cast_keys_and_known_keys() -> void:
	var gd: GameData = game_data()
	assert_eq(InteractionValidator.validate(gd), [], "shipped interaction data passes InteractionValidator cleanly")
	var bad_type: Dictionary = gd.file(DialogueVoice.LINES_FILE).duplicate(true)
	var wfl_bad: Array = Array(bad_type.get("world_flag_lines", []))
	wfl_bad.append({"id": "wfl_test_bad_type", "exclude_cast_keys": "to_cam_loan"})
	bad_type["world_flag_lines"] = wfl_bad
	var errs_type: Array = InteractionValidator.validate(gd, null, bad_type)
	assert_true(
		errs_type.any(func(m): return str(m).contains("exclude_cast_keys must be an Array of Strings")),
		"InteractionValidator catches non-Array exclude_cast_keys: %s" % str(errs_type)
	)
	var bad_key: Dictionary = gd.file(DialogueVoice.LINES_FILE).duplicate(true)
	var wfl_key: Array = Array(bad_key.get("world_flag_lines", []))
	wfl_key.append({"id": "wfl_test_bad_ck", "exclude_cast_keys": ["no_such_cast_key_xyz"]})
	bad_key["world_flag_lines"] = wfl_key
	var errs_key: Array = InteractionValidator.validate(gd, null, bad_key)
	assert_true(
		errs_key.any(func(m): return str(m).contains("unknown cast_key 'no_such_cast_key_xyz'")),
		"InteractionValidator catches unknown cast_key in exclude_cast_keys: %s" % str(errs_key)
	)


func test_person_name_lookup_includes_timed_arrivals_before_spawn() -> void:
	var gd: GameData = game_data()
	var empty_db := WorldDB.new()
	assert_eq(
		_EventValidator._person_name_by_cast_key(gd, empty_db, "to_ngan_tuyet"),
		"Tô Ngân Tuyết",
		"timed arrival to_ngan_tuyet resolves before spawn"
	)
	assert_true(
		_EventValidator._person_name_by_cast_key(gd, empty_db, "tieu_thien_chi") != "",
		"timed arrival tieu_thien_chi resolves before spawn"
	)
	assert_true(
		_EventValidator._person_name_by_cast_key(gd, empty_db, "chu_hoa_linh") != "",
		"timed arrival chu_hoa_linh resolves before spawn"
	)


func test_person_alive_cast_key_with_null_db_does_not_fall_back_to_other() -> void:
	var gd: GameData = game_data()
	var env := {"root": {"id": "p_root", "alive": true}, "other": {"id": "p_other", "alive": true}}
	assert_false(
		EventConditions.evaluate({"type": "person_alive", "cast_key": "to_ngan_tuyet", "value": true}, env, gd, null),
		"person_alive with cast_key and null db must not fall back to env.other"
	)
	assert_true(
		EventConditions.evaluate({"type": "person_alive", "cast_key": "to_ngan_tuyet", "value": false}, env, gd, null),
		"person_alive value=false with cast_key and null db sees empty person"
	)


func test_cp_has_way_category_with_min_count_does_not_double_way() -> void:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var d: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "player_has_way", "category": "arms", "min_count": 2}, {}, gd, db
	)
	assert_eq(str(d.en), "Requires: 2 Ways (Arms)", "no doubled 'Way: 2 Ways' in EN")
	assert_eq(str(d.vi), "Cần: 2 Đạo (Binh Khí)", "no doubled 'Đạo: 2 Đạo' in VI")
	var d_plain: Dictionary = _EventValidator.describe_condition_requirement(
		{"type": "player_has_way", "category": "arms"}, {}, gd, db
	)
	assert_eq(str(d_plain.en), "Requires Way (Arms)", "plain category still uses concise form in EN")
	assert_eq(str(d_plain.vi), "Cần Đạo (Binh Khí)", "plain category still uses concise form in VI")
