extends DaoTestSuite
## Regression & unit tests for Tier 1 Engine & Runtime Wiring Fix Pass (Act VII review fixes):
## - P0-1 & P0-2: Stage-local NPC binding vs story.scopes.other anchor & {npc}/{other} separation
## - P0-3: "origin" condition predicate (tong_mon / tan_tu / gia_toc, value & values) + validator allowlist
## - P0-4 & P1-2: EventValidator/EventResolver hardening (talisman qty/count/rarity_max, sect_attitude.other_sect, beast_egg rarity)
## - P1-1: GameQuery.place_lore & sect seat lore Tier-2 localization overlay (VI / EN / zh_CN)
## - P1-11 & P2: BuildGenerator.person_name stutter guard & trade_curio refuse {item} substitution

const _EventConditions = preload("res://src/gameplay/events/event_conditions.gd")
const _EventDataValidator = preload("res://src/gameplay/events/event_data_validator.gd")
const _EventEngine = preload("res://src/gameplay/events/event_engine.gd")
const _EventStore = preload("res://src/gameplay/events/event_store.gd")
const _EventValidator = preload("res://src/gameplay/events/event_validator.gd")
const _EventResolver = preload("res://src/gameplay/events/event_resolver.gd")


func _mini_world(seed_v: int = 7701, realm_idx: int = 1) -> Dictionary:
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
			"continent_id": 1,
			"danger": 2,
			"density": 1.0,
			"links": [],
			"qi": {"density": 1.0, "shares": {}},
		}
	)
	var s1_id: String = db.add(
		"sects",
		{
			"name": "Thúy Vi Tông",
			"key": "thuy_vi",
			"kind": "great",
			"status": "active",
			"alignment": "chinh",
			"hq_place_id": p1_id,
			"region_id": reg_id,
			"members": [],
			"treasury": 5000,
			"loyalty": 60.0,
			"attitude": {},
		}
	)
	var s2_id: String = db.add(
		"sects",
		{
			"name": "Băng Tâm Các",
			"key": "bang_tam",
			"kind": "great",
			"status": "active",
			"alignment": "chinh",
			"hq_place_id": p1_id,
			"region_id": reg_id,
			"members": [],
			"treasury": 5000,
			"loyalty": 60.0,
			"attitude": {},
		}
	)
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var items := ItemFactory.new(gd)
	var c := Character.new()
	c.name = "Lâm Thanh"
	c.origin = "tong_mon"
	c.realm_index = realm_idx
	c.stage = 0
	c.level = int(Ladder.band(gd, realm_idx)[0])
	c.location_id = p1_id
	c.sect_id = s1_id
	c.sect_rank = "ngoai_mon"
	c.linh_thach = 500
	c.vitality = 1.0
	c.thien_phu = {
		"ngo_tinh": 60,
		"can_cot": 55,
		"than_hon": 55,
		"khi_van": 50,
		"dao_tam": 55,
		"mi_luc": 50,
	}
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"moc": 60.0, "hoa": 40.0}
	c.id = db.add("people", c.to_dict())
	db.get_record("people", c.id)["is_player"] = true
	var sheet := StatSheet.build(c, gd, db, null)
	var eng := _EventEngine.new(gd, db, builds)
	var validator := _EventValidator.new(gd, db, builds)
	var resolver := _EventResolver.new(gd, db, builds, items)
	return {
		"gd": gd,
		"db": db,
		"builds": builds,
		"items": items,
		"c": c,
		"sheet": sheet,
		"eng": eng,
		"validator": validator,
		"resolver": resolver,
		"p1": p1_id,
		"s1": s1_id,
		"s2": s2_id,
		"rng": rng(seed_v),
	}


# --- 1. P0-1 & P0-2: Stage-local NPC binding vs story.scopes.other & {npc}/{other} separation -----

func test_story_stage_local_new_npc_binds_combat_and_separates_npc_from_other_anchor() -> void:
	var w: Dictionary = _mini_world(7701, 1)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var eng: _EventEngine = w.eng
	var resolver: _EventResolver = w.resolver

	# Anchor NPC at Ket Dan (realm_index = 2) so {other_realm} differs from Luyen Khi / Truc Co raider.
	var anchor_id: String = db.add(
		"people",
		{
			"name": "Tống Thụy Vũ",
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"cast_key": "test_anchor_elder",
			"realm_index": 2,
			"stage": 1,
			"location_id": w.p1,
			"sect_id": w.s1,
			"attitude": 0,
			"met_player": true,
			"thien_phu": {"ngo_tinh": 60, "can_cot": 60, "than_hon": 60, "khi_van": 50, "dao_tam": 60, "mi_luc": 50},
		}
	)
	var stories_doc: Dictionary = gd.file("events_stories")
	stories_doc.events.append(
		{
			"id": "st_test_stage_local_raider",
			"kind": "story",
			"story_id": "story_test_stage_local_raider",
			"weight": 10,
			"place_kinds": ["any"],
			"npc": {"mode": "new", "archetype": "tan_tu", "realm_offset": -1},
			"title": "Đụng Độ {npc}",
			"text": "{other} ({other_realm}) chỉ vào kẻ lạ mặt {npc} ({npc_realm}).",
			"log": "{root} cùng {other} gặp {npc}.",
			"choices": [
				{
					"label": "Giao đấu cùng {npc}",
					"check": {"type": "combat", "enemy": "event_npc"},
					"always": [],
					"success": {
						"text": "{other} cảm kích sau khi đánh bại {npc}.",
						"effects": [
							{"type": "relationship", "npc": "other", "amount": 12},
							{"type": "relationship", "npc": "event_npc", "amount": -15},
							{"type": "set_flag", "scope": "other", "flag": "anchor_helped", "value": true},
						],
					},
					"failure": {"text": "Thất bại trước {npc}.", "effects": []},
				},
				{
					"label": "Thỉnh giáo {other}",
					"check": {"type": "combat", "enemy": "other"},
					"always": [],
					"success": {"text": "Đấu thử cùng {other}.", "effects": []},
					"failure": {"text": "Không lại {other}.", "effects": []},
				},
			],
		}
	)
	var srec := {
		"id": "si_test_raider",
		"story_id": "story_test_stage_local_raider",
		"name": "Chuyện Gác Chim",
		"root_id": c.id,
		"status": "active",
		"stage": "s1",
		"chain_id": "",
		"scopes": {"other": anchor_id},
		"variables": {},
	}

	var ev: Dictionary = eng._materialize_story_stage(
		srec, "st_test_stage_local_raider", c, sheet, w.rng, 1200, 0, 4800, {}
	)
	assert_false(ev.is_empty(), "story stage with mode:new NPC materializes cleanly")
	var raider_id: String = str(ev.get("npc_id", ""))
	assert_true(raider_id != "", "stage-local raider was spawned")
	assert_true(raider_id != anchor_id, "stage-local mode:new raider is NOT shadowed by story.scopes.other")
	assert_eq(str(ev.get("story_anchor_id", "")), anchor_id, "story_anchor_id preserves srec.scopes.other")

	var raider_rec: Dictionary = db.get_record("people", raider_id)
	var raider_name: String = str(raider_rec.get("name", ""))
	assert_true(str(ev.title).contains(raider_name), "title {npc} uses raider name: %s" % str(ev.title))
	assert_true(str(ev.text).contains("Tống Thụy Vũ"), "body {other} uses story anchor name: %s" % str(ev.text))
	assert_true(str(ev.text).contains(raider_name), "body {npc} uses raider name: %s" % str(ev.text))
	var anchor_realm: String = gd.realm_label(2, 1)
	var raider_realm: String = gd.realm_label(int(raider_rec.realm_index), int(raider_rec.stage))
	assert_true(anchor_realm != raider_realm, "precondition: distinct realms")
	assert_true(str(ev.text).contains("Tống Thụy Vũ (%s)" % anchor_realm), "{other_realm} matches story anchor realm")
	assert_true(str(ev.text).contains("%s (%s)" % [raider_name, raider_realm]), "{npc_realm} matches stage raider realm")

	# Choice 0 fights event_npc (raider); Choice 1 explicitly fights other (story anchor).
	assert_eq(str(ev.choices[0].check.enemy), raider_id, "combat enemy:'event_npc' fights stage-local raider")
	assert_eq(str(ev.choices[1].check.enemy), anchor_id, "combat enemy:'other' targets story anchor")

	# Verify resolver applies relationship(npc:'other') and set_flag(scope:'other') to anchor,
	# while relationship(npc:'event_npc') targets raider.
	var rctx := {
		"year": 1200,
		"season": 0,
		"now_season": 4800,
		"warnings": [],
		"paid": 0,
		"had_zero_grant": false,
		"co_duyen_granted": false,
		"scheduled_followups": [],
		"story_actions": [],
		"uncovered_chronicles": [],
		"dao_glimpse": {},
		"events": [],
	}
	raider_rec["met_player"] = true
	var items_out: Array = []
	for fx in ev.choices[0].success.effects:
		resolver._apply(c, sheet, w.rng, ev, fx, items_out, rctx)
	assert_eq(int(db.get_record("people", anchor_id).get("attitude", 0)), 12, "relationship npc:'other' updates story anchor")
	assert_eq(int(db.get_record("people", raider_id).get("attitude", 0)), -15, "relationship npc:'event_npc' updates stage raider")
	assert_true(_EventStore.has_flag(db, anchor_id, "anchor_helped", 4800), "set_flag scope:'other' writes to story anchor")
	assert_false(_EventStore.has_flag(db, raider_id, "anchor_helped", 4800), "set_flag scope:'other' does NOT leak to raider")


func test_story_stage_secondary_cast_key_and_single_npc_backward_compat() -> void:
	var w: Dictionary = _mini_world(7702, 2)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var eng: _EventEngine = w.eng

	var anchor_id: String = db.add(
		"people",
		{
			"name": "Mạnh Dạ Vũ",
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"cast_key": "test_ck_anchor",
			"realm_index": 3,
			"stage": 0,
			"location_id": w.p1,
			"sect_id": w.s1,
		}
	)
	var stage_actor_id: String = db.add(
		"people",
		{
			"name": "Lệ Tiêu Hồn",
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"cast_key": "test_ck_stage_actor",
			"realm_index": 2,
			"stage": 0,
			"location_id": w.p1,
			"sect_id": w.s2,
		}
	)
	var stories_doc: Dictionary = gd.file("events_stories")
	stories_doc.events.append(
		{
			"id": "st_test_two_cast_keys",
			"kind": "story",
			"story_id": "story_test_two_cast",
			"weight": 10,
			"place_kinds": ["any"],
			"npc": {"mode": "cast_key", "key": "test_ck_stage_actor"},
			"title": "Án {npc}",
			"text": "{npc} ra tay chống lại đệ tử của {other}.",
			"log": "{root} thấy {npc} và {other}.",
			"choices": [
				{"label": "Đấu {npc}", "check": {"type": "combat", "enemy": "event_npc"}, "always": [], "success": {"text": "Thắng.", "effects": []}},
				{"label": "Báo {other}", "check": {"type": "none"}, "always": [], "success": {"text": "Báo tin.", "effects": []}},
			],
		}
	)
	stories_doc.events.append(
		{
			"id": "st_test_single_cast_compat",
			"kind": "story",
			"story_id": "story_test_two_cast",
			"weight": 10,
			"place_kinds": ["any"],
			"npc": {"mode": "none"},
			"title": "Gặp {other}",
			"text": "Cả {npc} lẫn {other} đều là một người.",
			"log": "{root} gặp {other}.",
			"choices": [
				{"label": "A", "check": {"type": "none"}, "always": [], "success": {"text": "A.", "effects": []}},
				{"label": "B", "check": {"type": "none"}, "always": [], "success": {"text": "B.", "effects": []}},
			],
		}
	)
	var srec := {
		"id": "si_test_two_cast",
		"story_id": "story_test_two_cast",
		"name": "Mưa Đêm",
		"root_id": c.id,
		"status": "active",
		"stage": "s1",
		"chain_id": "",
		"scopes": {"other": anchor_id},
		"variables": {},
	}

	var ev2: Dictionary = eng._materialize_story_stage(srec, "st_test_two_cast_keys", c, sheet, w.rng, 1200, 0, 4800, {})
	assert_eq(str(ev2.npc_id), stage_actor_id, "secondary cast_key binds as stage npc_id")
	assert_eq(str(ev2.story_anchor_id), anchor_id, "story anchor remains untouched")
	assert_eq(str(ev2.text), "Lệ Tiêu Hồn ra tay chống lại đệ tử của Mạnh Dạ Vũ.", "{npc} and {other} render distinct cast actors")
	assert_eq(str(ev2.choices[0].check.enemy), stage_actor_id, "combat fights secondary stage cast_key")

	# Single-NPC backward compat: mode:none falls back to story anchor for both {npc} and {other}.
	var ev1: Dictionary = eng._materialize_story_stage(srec, "st_test_single_cast_compat", c, sheet, w.rng, 1200, 0, 4800, {})
	assert_eq(str(ev1.npc_id), anchor_id, "single-NPC stage keeps anchor as npc_id")
	assert_eq(str(ev1.text), "Cả Mạnh Dạ Vũ lẫn Mạnh Dạ Vũ đều là một người.", "single-NPC stage preserves identical {npc}/{other} fallback")


func test_realm_parity_new_duel_preserves_cast_key_master_display_name() -> void:
	var w: Dictionary = _mini_world(7715, 2)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var eng: _EventEngine = w.eng

	var anchor_id: String = db.add(
		"people",
		{
			"name": "Thẩm Bắc Thần",
			"gender": "male",
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"cast_key": "test_parity_anchor",
			"realm_index": 2,
			"stage": 0,
			"location_id": w.p1,
			"sect_id": w.s1,
		}
	)
	var master_id: String = db.add(
		"people",
		{
			"name": "Đoàn Ngọc Hành",
			"gender": "female",
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"cast_key": "test_parity_sect_master",
			"realm_index": 4,
			"stage": 2,
			"location_id": w.p1,
			"sect_id": w.s2,
		}
	)
	var stories_doc: Dictionary = gd.file("events_stories")
	stories_doc.events.append(
		{
			"id": "st_test_realm_parity_cast_duel",
			"kind": "story",
			"story_id": "story_test_realm_parity_duel",
			"weight": 10,
			"place_kinds": ["any"],
			"npc": {"mode": "cast_key", "key": "test_parity_sect_master"},
			"scopes": {"other": {"mode": "new", "archetype": "tran_su", "realm_offset": 0}},
			"title": "Bắc Thần Ấn Của {npc}",
			"text": "Tông chủ {npc} hạ tu vi ngang hàng để thử kiếm cùng ngươi trước mặt {other}.",
			"log": "{root} giao đấu cùng {npc}.",
			"choices": [
				{
					"label": "Giao đấu cùng {npc}",
					"check": {"type": "combat", "enemy": "event_npc", "situation": "foreseen", "mercy_allowed": true},
					"always": [],
					"success": {"text": "{npc} gật đầu khen ngợi.", "effects": []},
					"failure": {"text": "{npc} thu ấn.", "effects": []},
				},
				{
					"label": "Rút lui",
					"check": {"type": "none"},
					"always": [],
					"success": {"text": "Rời đi.", "effects": []},
				},
			],
		}
	)
	var srec := {
		"id": "si_test_parity_duel",
		"story_id": "story_test_realm_parity_duel",
		"name": "Thử Ấn",
		"root_id": c.id,
		"status": "active",
		"stage": "s4",
		"chain_id": "",
		"scopes": {"other": anchor_id},
		"variables": {},
	}

	var ev: Dictionary = eng._materialize_story_stage(
		srec, "st_test_realm_parity_cast_duel", c, sheet, w.rng, 1200, 0, 4800, {}
	)
	assert_false(ev.is_empty(), "realm-parity duel stage materializes cleanly")
	var proj_id: String = str(ev.get("npc_id", ""))
	assert_true(proj_id != "", "realm-parity projection NPC spawned")
	assert_true(proj_id != master_id, "combat spawns realm-parity projection rather than real Hoa Than master")
	assert_true(proj_id != anchor_id, "combat projection is distinct from story anchor")

	var proj_rec: Dictionary = db.get_record("people", proj_id)
	assert_eq(str(proj_rec.get("name", "")), "Đoàn Ngọc Hành", "projection inherits cast master's canonical display name")
	assert_eq(str(proj_rec.get("gender", "")), "female", "projection inherits cast master's gender")
	assert_eq(int(proj_rec.get("realm_index", -1)), c.realm_index, "projection fights at player realm parity (realm_offset: 0)")
	assert_eq(str(proj_rec.get("cast_key", "")), "", "projection does not claim cast_key")

	# Real cast master remains completely unmutated.
	var master_rec: Dictionary = db.get_record("people", master_id)
	assert_eq(int(master_rec.get("realm_index", -1)), 4, "real cast master realm_index untouched")
	assert_eq(str(master_rec.get("name", "")), "Đoàn Ngọc Hành", "real cast master name untouched")
	assert_eq(str(master_rec.get("cast_key", "")), "test_parity_sect_master", "real cast master cast_key untouched")

	# Prose {npc}, {other}, choice label, and combat enemy all align.
	assert_eq(str(ev.title), "Bắc Thần Ấn Của Đoàn Ngọc Hành", "title {npc} uses cast master name")
	assert_true(str(ev.text).contains("Tông chủ Đoàn Ngọc Hành"), "body {npc} uses cast master name")
	assert_true(str(ev.text).contains("Thẩm Bắc Thần"), "body {other} keeps story anchor name")
	assert_eq(str(ev.choices[0].label), "Giao đấu cùng Đoàn Ngọc Hành", "choice label {npc} uses cast master name")
	assert_eq(str(ev.choices[0].check.enemy), proj_id, "combat fights realm-parity projection whose display name is Đoàn Ngọc Hành")


# --- 2. P0-3: "origin" condition predicate & validator support -----------------------------------

func test_origin_condition_predicate_and_validator_all_three_origins() -> void:
	var w: Dictionary = _mini_world(7703, 0)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var templates := EventTemplateSource.new(gd, db, w.builds)

	for orig in ["tong_mon", "tan_tu", "gia_toc"]:
		c.origin = orig
		var ctx: Dictionary = EventContext.build(c, gd, db, sheet, 1200, 0, "vi")
		assert_eq(str(ctx.player.get("origin", "")), orig, "EventContext.build carries player.origin = %s" % orig)
		var env: Dictionary = templates.env_from_ctx(ctx)
		assert_true(_EventConditions.evaluate({"type": "origin", "value": orig}, env, gd, db), "origin matches '%s'" % orig)
		var other_orig: String = "tan_tu" if orig != "tan_tu" else "tong_mon"
		assert_false(_EventConditions.evaluate({"type": "origin", "value": other_orig}, env, gd, db), "origin rejects '%s' when '%s'" % [other_orig, orig])
		assert_true(_EventConditions.evaluate({"type": "origin", "values": [orig, "gia_toc"]}, env, gd, db), "origin matches Array 'values' containing '%s'" % orig)
		assert_true(_EventConditions.evaluate({"type": "origin", "value": [orig]}, env, gd, db), "origin matches Array 'value' containing '%s'" % orig)

	# Non-matching array & empty NPC origin fail cleanly.
	c.origin = "tan_tu"
	var env_tt: Dictionary = templates.env_from_ctx(EventContext.build(c, gd, db, sheet, 1200, 0, "vi"))
	assert_false(_EventConditions.evaluate({"type": "origin", "values": ["tong_mon", "gia_toc"]}, env_tt, gd, db), "origin values mismatch returns false")
	assert_false(_EventConditions.evaluate({"type": "origin", "scope": "other", "value": "tan_tu"}, env_tt, gd, db), "empty other scope returns false")

	# EventDataValidator accepts "origin" condition cleanly.
	var errs: Array[String] = []
	var warns: Array[String] = []
	var rec := {
		"id": "ev_test_origin_cond",
		"kind": "pulse",
		"weight": 5,
		"place_kinds": ["any"],
		"conditions": {"type": "origin", "value": "gia_toc"},
		"title": "Thử Xuất Thân",
		"text": "Nội dung thử xuất thân.",
		"log": "{root} thử xuất thân.",
		"choices": [
			{"label": "A", "check": {"type": "none"}, "success": {"text": "A.", "effects": []}},
			{"label": "B", "check": {"type": "none"}, "success": {"text": "B.", "effects": []}},
		],
	}
	_EventDataValidator.validate_event_record(rec, "events_templates", gd, errs, warns)
	assert_eq(errs, [], "EventDataValidator accepts 'origin' condition without errors: %s" % str(errs))

	# EventValidator._cp_leaf formats Array value/values cleanly with " / " instead of raw array syntax.
	var cp_values: Dictionary = _EventValidator._cp_leaf(
		{"type": "origin", "values": ["tong_mon", "gia_toc"]}, "origin", gd, db, {}
	)
	assert_eq(str(cp_values.alt_vi), "Tông Môn / Gia Tộc", "origin values array joins VI labels cleanly")
	assert_eq(str(cp_values.alt_en), "Sect Disciple / Cultivation Clan", "origin values array joins EN labels cleanly")
	var cp_val_arr: Dictionary = _EventValidator._cp_leaf(
		{"type": "origin", "value": ["tan_tu", "gia_toc"]}, "origin", gd, db, {}
	)
	assert_eq(str(cp_val_arr.alt_vi), "Tán Tu / Gia Tộc", "origin value array joins VI labels cleanly")
	assert_eq(str(cp_val_arr.alt_en), "Rogue Cultivator / Cultivation Clan", "origin value array joins EN labels cleanly")
	assert_false(str(cp_values.full_vi).contains("["), "origin array hint has no raw bracket syntax")


# --- 3. P0-4 & P1-2: EventValidator & EventResolver hardening ------------------------------------

func test_talisman_qty_count_and_rarity_max_deterministic_pick() -> void:
	var w: Dictionary = _mini_world(7704, 1)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var validator: _EventValidator = w.validator
	var resolver: _EventResolver = w.resolver
	var ctx: Dictionary = EventContext.build(c, gd, db, sheet, 1200, 1, "vi")

	var raw_ev := {
		"id": "ev_test_talisman_hardening",
		"title": "Tặng Phù Lục",
		"text": "Một túi phù lục.",
		"choices": [
			{
				"label": "Nhận phù rõ tên",
				"check": {"type": "none"},
				"always": [],
				"success": {
					"text": "Được phù.",
					"effects": [
						{"type": "talisman", "talisman_id": "thanh_tam", "count": 2},
						{"type": "talisman", "talisman": "kim_cuong", "qty": 5},
						{"type": "talisman", "rarity_max": 3},
					],
				},
			},
			{
				"label": "Nhận phù rarity 1 và phù sai",
				"check": {"type": "none"},
				"always": [],
				"success": {
					"text": "Được phù.",
					"effects": [
						{"type": "talisman", "rarity_max": 1, "qty": 0},
						{"type": "talisman", "talisman": "totally_invalid_talisman"},
					],
				},
			},
		],
	}
	var norm1: Dictionary = validator.normalize(raw_ev, ctx, w.rng, "template:ev_test_talisman_hardening")
	var norm2: Dictionary = validator.normalize(raw_ev, ctx, w.rng, "template:ev_test_talisman_hardening")
	assert_true(bool(norm1.ok), "talisman event normalizes ok")
	var fx0: Array = norm1.event.choices[0].success.effects
	assert_eq(fx0.size(), 3, "all 3 valid talisman effects kept (rarity_max not silently dropped)")
	assert_eq(str(fx0[0].talisman), "thanh_tam", "talisman_id alias preserved")
	assert_eq(int(fx0[0].qty), 2, "count:2 preserved as qty:2")
	assert_eq(str(fx0[1].talisman), "kim_cuong", "explicit talisman preserved")
	assert_eq(int(fx0[1].qty), 2, "qty:5 clamped to max 2")
	var picked_r3: String = str(fx0[2].talisman)
	assert_false(Talismans.def_of(gd, picked_r3).is_empty(), "rarity_max:3 resolves to valid catalog talisman: %s" % picked_r3)
	assert_true(picked_r3 != "pha_canh", "rarity_max never picks breakthrough cơ-duyên pha_canh")
	assert_eq(picked_r3, str(norm2.event.choices[0].success.effects[2].talisman), "rarity_max talisman pick is deterministic")
	assert_eq(int(fx0[2].qty), 1, "default talisman qty is 1")

	var fx1: Array = norm1.event.choices[1].success.effects
	assert_eq(fx1.size(), 1, "invalid explicit talisman dropped while rarity_max:1 kept")
	assert_eq(int(fx1[0].qty), 1, "qty:0 clamped to min 1")
	var picked_r1_def: Dictionary = Talismans.def_of(gd, str(fx1[0].talisman))
	assert_false(picked_r1_def.is_empty(), "rarity_max:1 picks valid talisman")
	assert_eq(str(picked_r1_def.get("tier_mode", "")), "scaled", "rarity_max:1 stays within rarity 1 (scaled tier-0 talismans)")

	# Resolve choice 0 and verify granted inventory items have exact qty (2, 2, 1).
	var res: Dictionary = resolver.resolve(c, sheet, w.rng, norm1.event, 0, {"year": 1200, "season": 1})
	assert_true(bool(res.ok), "resolve succeeds")
	assert_eq(Array(res.items).size(), 3, "3 talisman stacks granted")
	assert_eq(int(db.get_record("items", str(res.items[0])).get("qty", 0)), 2, "granted thanh_tam has qty == 2")
	assert_eq(int(db.get_record("items", str(res.items[1])).get("qty", 0)), 2, "granted kim_cuong has clamped qty == 2")
	assert_eq(int(db.get_record("items", str(res.items[2])).get("qty", 0)), 1, "granted rarity_max talisman has qty == 1")


func test_sect_attitude_resolves_other_sect_key_to_canonical_db_id() -> void:
	var w: Dictionary = _mini_world(7705, 1)
	var db: WorldDB = w.db
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var resolver: _EventResolver = w.resolver

	var ev := {
		"title": "Ngoại Giao Tông Môn",
		"text": "Hai tông bàn chuyện.",
		"npc_id": "",
		"place_id": w.p1,
		"sect_id": w.s1,
		"choices": [
			{
				"label": "Hòa giải",
				"check": {"type": "none"},
				"always": [],
				"success": {
					"text": "Tốt đẹp.",
					"effects": [
						{"type": "sect_attitude", "sect": "thuy_vi", "other_sect": "bang_tam", "amount": 15.0},
						{"type": "sect_attitude", "sect": "thuy_vi", "other_sect": "nonexistent_sect_key", "amount": 20.0},
					],
				},
				"failure": {"text": "", "effects": []},
			},
			{"label": "Bỏ qua", "check": {"type": "none"}, "always": [], "success": {"text": "", "effects": []}, "failure": {"text": "", "effects": []}},
		],
	}
	var res: Dictionary = resolver.resolve(c, sheet, w.rng, ev, 0, {"year": 1200, "season": 0})
	assert_true(bool(res.ok), "sect_attitude resolves cleanly")
	var att: Dictionary = Dictionary(db.get_record("sects", w.s1).get("attitude", {}))
	assert_near(float(att.get(w.s2, 0.0)), 15.0, 1e-6, "other_sect key 'bang_tam' resolved to canonical DB sect ID '%s'" % w.s2)
	assert_false(att.has("bang_tam"), "raw sect key 'bang_tam' must NOT be written into attitude dict")
	assert_false(att.has("nonexistent_sect_key"), "unknown other_sect key is ignored safely")
	assert_false(att.has(w.s1), "unknown other_sect never self-targets sid_a")


func test_beast_egg_preserves_rarity_and_family_clamped_to_realm_budget() -> void:
	var w_tc: Dictionary = _mini_world(7706, 1)  # Truc Co: beast_egg_rarity_max = 3
	var ctx_tc: Dictionary = EventContext.build(w_tc.c, w_tc.gd, w_tc.db, w_tc.sheet, 1200, 0, "vi")
	var raw_ev := {
		"id": "ev_test_beast_egg",
		"title": "Trứng Linh Thú",
		"text": "Nhặt được trứng.",
		"choices": [
			{
				"label": "Lấy trứng hiếm",
				"check": {"type": "none"},
				"always": [],
				"success": {
					"text": "Nhận trứng.",
					"effects": [
						{"type": "beast_egg", "rarity": 3, "family_id": "crane_raptor"},
						{"type": "beast_egg", "rarity": 5},
					],
				},
			},
			{"label": "Thôi", "check": {"type": "none"}, "always": [], "success": {"text": "Rời đi.", "effects": []}},
		],
	}
	var norm: Dictionary = w_tc.validator.normalize(raw_ev, ctx_tc, w_tc.rng, "template:ev_test_beast_egg")
	assert_true(bool(norm.ok), "beast_egg event normalizes ok")
	var fxs: Array = norm.event.choices[0].success.effects
	assert_eq(int(fxs[0].get("rarity", 0)), 3, "beast_egg rarity:3 preserved (not stripped to 1)")
	assert_eq(str(fxs[0].get("family_id", "")), "crane_raptor", "beast_egg family_id preserved")
	assert_eq(int(fxs[1].get("rarity", 0)), 3, "beast_egg rarity:5 clamped to Truc Co realm cap 3")

	var res: Dictionary = w_tc.resolver.resolve(w_tc.c, w_tc.sheet, w_tc.rng, norm.event, 0, {"year": 1200, "season": 0})
	assert_eq(Array(res.items).size(), 2, "2 beast_egg items granted")
	var egg0: Dictionary = w_tc.db.get_record("items", str(res.items[0]))
	assert_eq(str(egg0.get("kind", "")), "beast_egg", "item is beast_egg")
	assert_eq(int(egg0.get("rarity", 0)), 3, "resolved beast_egg item keeps rarity 3")
	assert_eq(str(egg0.get("family_id", "")), "crane_raptor", "resolved beast_egg item keeps family_id")


# --- 4. P1-1: GameQuery.place_lore Tier-2 localization overlay (VI / EN / zh_CN) -----------------

func test_game_query_place_lore_resolves_vi_en_zh_cn_overlays_and_sect_seat_lore() -> void:
	var s: GameSession = cached_session(7707, {"mode": "roll", "name": "Lâm Thanh", "gender": "male", "origin": "tan_tu"})
	var pid: String = ""
	for p in s.db.all("places"):
		if int(p.get("continent_id", -1)) == 1:
			pid = str(p.id)
			break
	assert_true(pid != "", "continent_id 1 (Thúy Vi Nhai Đường) exists in world")

	var loc := Loc.new(
		s.gd.file("l10n_config"),
		TranslationDomain.new(),
		Loc.DEFAULT_CATALOG_DIR,
		Loc.DEFAULT_OVERLAY_ROOT,
		s.gd
	)

	# Explicit injected Loc: VI vs EN vs zh_CN.
	loc.set_locale("vi")
	var lore_vi: Dictionary = GameQuery.place_lore(s, pid, loc)
	loc.set_locale("en")
	var lore_en: Dictionary = GameQuery.place_lore(s, pid, loc)
	loc.set_locale("zh_CN")
	var lore_zh: Dictionary = GameQuery.place_lore(s, pid, loc)

	assert_true(str(lore_vi.get("look", "")).contains("Hai đỉnh núi"), "VI look resolves from vi overlay")
	assert_true(str(lore_vi.get("lore", "")).contains("Thúy Vi Nhai Đường là cố địa"), "VI lore resolves from vi overlay")
	assert_true(str(lore_vi.get("history", "")).contains("Năm 500"), "VI history resolves from vi overlay")

	assert_true(str(lore_en.get("look", "")).contains("Twin peaks rise"), "EN look resolves from en overlay")
	assert_true(str(lore_en.get("lore", "")).contains("ancestral ridge seat"), "EN lore resolves from en overlay")
	assert_true(str(lore_en.get("history", "")).contains("In 500"), "EN history resolves from en overlay")

	assert_true(str(lore_zh.get("look", "")).contains("双峰"), "zh_CN look resolves from zh_CN overlay")
	assert_true(str(lore_vi.look) != str(lore_en.look), "VI and EN place look differ cleanly")

	# Registered provider path (used by 2-arg MapScreen / GameQuery.sect callers without touching map_screen.gd).
	GameQuery.register_l10n_provider(loc)
	loc.set_locale("vi")
	var lore_reg_vi: Dictionary = GameQuery.place_lore(s, pid)
	assert_eq(str(lore_reg_vi.look), str(lore_vi.look), "2-arg GameQuery.place_lore picks up registered VI Loc provider")
	loc.set_locale("en")
	var lore_reg_en: Dictionary = GameQuery.place_lore(s, pid)
	assert_eq(str(lore_reg_en.look), str(lore_en.look), "2-arg GameQuery.place_lore updates immediately on set_locale('en')")

	# Sect view seat lore also uses active overlay.
	var sect_id_1: String = ""
	for sc in s.db.all("sects"):
		if str(sc.get("hq_place_id", "")) != "":
			var seat_rec: Dictionary = s.db.get_record("places", str(sc.hq_place_id))
			if int(seat_rec.get("continent_id", -1)) > 0:
				sect_id_1 = str(sc.id)
				break
	assert_true(sect_id_1 != "", "found a sect with a catalogued seat")
	loc.set_locale("vi")
	var sv_vi: Dictionary = GameQuery.sect(s, sect_id_1)
	loc.set_locale("en")
	var sv_en: Dictionary = GameQuery.sect(s, sect_id_1)
	assert_true(str(sv_vi.sect.lore) != "", "sect seat lore populated in VI")
	assert_true(str(sv_vi.sect.lore) != str(sv_en.sect.lore), "GameQuery.sect seat lore switches cleanly between VI and EN")

	# Restore default test Loc provider so sibling tests see neutral state.
	GameQuery.register_l10n_provider(HudReadouts.active_loc())
	s.shutdown()


# --- 5. P1-11 & P2: person_name stutter guard & trade_curio refuse {item} sub --------------------

func test_person_name_never_stutters_across_4000_rolls() -> void:
	var w: Dictionary = _mini_world(7708, 0)
	var builds: BuildGenerator = w.builds
	var r: RandomNumberGenerator = rng(7708)
	var r_ref: RandomNumberGenerator = rng(7708)
	var names_d: Dictionary = w.gd.names()
	var n_sur: int = Array(names_d.surnames).size()
	for gender in ["male", "female"]:
		var n_giv: int = Array(names_d.given_female if gender == "female" else names_d.given_male).size()
		for _i in 2000:
			var full: String = builds.person_name(r, gender)
			# Exact 2 RNG draws preserved (1 surname + 1 given index) regardless of stutter stepping.
			r_ref.randi_range(0, n_sur - 1)
			r_ref.randi_range(0, n_giv - 1)
			assert_eq(r.state, r_ref.state, "person_name preserves exact 2 RNG draws for '%s'" % full)
			var parts: PackedStringArray = full.split(" ")
			assert_true(parts.size() >= 2, "generated name has surname and given: %s" % full)
			# Check no adjacent duplicate word / surname==given stutter (single or compound surname tail, e.g. "Lâm Lâm", "Âu Dương Dương").
			for pi in range(parts.size() - 1):
				assert_true(parts[pi] != parts[pi + 1], "no adjacent syllable stutter in '%s'" % full)
			var given_rest: String = " ".join(parts.slice(1))
			assert_true(parts[0] != given_rest, "surname != full given in '%s'" % full)


func test_trade_curio_refuse_substitutes_item_token() -> void:
	var s: GameSession = cached_session(7709, {"mode": "roll", "name": "Lâm Thanh", "gender": "male", "origin": "tan_tu"})
	var p: Character = s.player
	# Give player a rarity-3 curio item.
	var curio: Dictionary = s.items.artifact(rng(7709), p.realm_index, 3, "hoa", "", "Thanh Liên Cổ Kính")
	curio["owner_id"] = p.id
	var curio_id: String = s.db.add("items", curio)

	# Create an NPC at player's location with collector trait (unlocks trade_curio) and hostile attitude so trade_curio is refused.
	var npc_id: String = s.db.add(
		"people",
		{
			"name": "Hàn Mặc Tử",
			"alive": true,
			"is_player": false,
			"is_beast": false,
			"realm_index": p.realm_index + 2,
			"stage": 0,
			"location_id": p.location_id,
			"attitude": -80,
			"met_player": true,
			"npc_traits": {"core": ["arrogant"], "gained": []},
			"thien_phu": {"ngo_tinh": 50, "can_cot": 50, "than_hon": 50, "khi_van": 50, "dao_tam": 50, "mi_luc": 50},
		}
	)
	NpcTraits.grant_v2(s.gd, s.db.get_record("people", npc_id), "collector", 0)
	var res: Dictionary = s.interactions.execute(s, npc_id, "trade_curio", {"item_id": curio_id})
	assert_true(bool(res.get("ok", false)), "trade_curio execution returns ok: %s" % str(res))
	assert_false(bool(res.get("accepted", true)), "hostile NPC refuses trade_curio")
	assert_eq(str(res.get("result_key", "")), "refuse", "result_key is 'refuse'")
	var subs: Dictionary = Dictionary(res.get("subs", {}))
	assert_eq(str(subs.get("{item}", "")), "Thanh Liên Cổ Kính", "refuse passes {item} sub matching offered curio")
	assert_false(str(res.get("reply", "")).contains("{item}"), "refuse reply has no unresolved {item} token: %s" % str(res.get("reply", "")))
	s.shutdown()


# --- 6. Tier 3B-E: Deterministic `on_arrive` Story Scheduler Anti-Starvation ---------------------

static func _make_on_arrive_story_def(
	sid: String, priority_v: bool = false, cond: Dictionary = {}, once_v: bool = true
) -> Dictionary:
	return {
		"id": sid,
		"name": sid,
		"priority": priority_v,
		"once_per_world": once_v,
		"budget_mult": 1.0,
		"items_max": 0,
		"timeout_seasons": 12,
		"start": {"mode": "hook", "hook": "on_arrive", "conditions": cond},
		"scopes": {},
		"variables": {},
		"stages": [{"id": "s1", "event_id": "st_test_sched_ev", "end": "done"}],
		"fail_flags": [],
		"required_living_scopes": [],
		"on_scope_death": {},
		"log_done": "Xong.",
		"log_failed": "Hỏng.",
		"log_timeout": "Quá hạn.",
	}


static func _make_sched_stage_event() -> Dictionary:
	return {
		"id": "st_test_sched_ev",
		"kind": "story",
		"story_id": "story_test_sched",
		"weight": 10,
		"place_kinds": ["any"],
		"npc": {"mode": "none"},
		"title": "Biến Cố Hành Trình",
		"text": "{root} dừng bước quan sát quanh đây.",
		"log": "{root} gặp biến cố.",
		"choices": [
			{"label": "Tiến tới", "check": {"type": "none"}, "always": [], "success": {"text": "Xong.", "effects": []}},
			{"label": "Rời đi", "check": {"type": "none"}, "always": [], "success": {"text": "Đi.", "effects": []}},
		],
	}


func test_on_arrive_priority_story_beats_non_priority_regardless_of_index_and_realm() -> void:
	var w: Dictionary = _mini_world(7710, 3)
	var gd: GameData = w.gd
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var eng: _EventEngine = w.eng

	var stories_doc: Dictionary = gd.file("events_stories")
	stories_doc["events"] = [_make_sched_stage_event()]
	stories_doc["stories"] = [
		_make_on_arrive_story_def(
			"story_test_normal_r3_early", false, {"type": "realm_min", "scope": "root", "value": 3}, false
		),
		_make_on_arrive_story_def(
			"story_test_normal_origin", false, {"type": "origin", "value": "tong_mon"}, false
		),
		_make_on_arrive_story_def("story_test_priority_late", true, {}, true),
	]

	var r: RandomNumberGenerator = rng(7710)
	var rng_before: int = r.state
	var hres: Dictionary = eng.raise_hook(
		"on_arrive", c, sheet, r, {"year": 1205, "season": 2, "queue_only": true}
	)
	assert_true(bool(hres.get("ok", false)), "on_arrive hook succeeds")
	assert_eq(
		str(hres.get("story_started", "")),
		"story_test_priority_late",
		"priority:true story at index 2 beats earlier priority:false stories (even higher realm_min)"
	)
	assert_eq(r.state, rng_before, "hook story selection draws 0 from session.rng when queue_only=true")

	# Also confirm priority:true wins & displaces when active non-priority story cap (3) is already full.
	var w2: Dictionary = _mini_world(7711, 3)
	var sdoc2: Dictionary = w2.gd.file("events_stories")
	sdoc2["events"] = [_make_sched_stage_event()]
	sdoc2["stories"] = [
		_make_on_arrive_story_def("story_cap_a", false, {}, true),
		_make_on_arrive_story_def("story_cap_b", false, {}, true),
		_make_on_arrive_story_def("story_cap_c", false, {}, true),
		_make_on_arrive_story_def("story_cap_normal_4", false, {}, true),
		_make_on_arrive_story_def("story_cap_priority", true, {}, true),
	]
	assert_true(bool(w2.eng.start_story("story_cap_a", w2.c.id, {}, 1200, 0, false, -1, w2.c, w2.sheet).ok))
	assert_true(bool(w2.eng.start_story("story_cap_b", w2.c.id, {}, 1200, 1, false, -1, w2.c, w2.sheet).ok))
	assert_true(bool(w2.eng.start_story("story_cap_c", w2.c.id, {}, 1200, 2, false, -1, w2.c, w2.sheet).ok))
	var hres2: Dictionary = w2.eng.raise_hook(
		"on_arrive", w2.c, w2.sheet, rng(7711), {"year": 1201, "season": 0, "chance_override": 1.0}
	)
	assert_true(bool(hres2.get("ok", false)) and bool(hres2.get("fired", false)), "priority story fires at cap=3")
	assert_eq(
		str(hres2.get("story_started", "")),
		"story_cap_priority",
		"priority:true story beats priority:false and displaces oldest non-priority at active cap=3"
	)
	assert_eq(_EventStore.active_stories(w2.db, w2.c.id, false).size(), 3, "active story count stays capped at 3")


func test_on_arrive_non_priority_scheduler_anti_starvation_and_determinism() -> void:
	var base: Dictionary = _mini_world(7720, 3)
	var gd: GameData = base.gd
	var stories_doc: Dictionary = gd.file("events_stories")
	stories_doc["events"] = [_make_sched_stage_event()]

	# Part A: 6 equal-tier priority:false stories across different seeds/seasons must not starve later indices.
	var equal_stories: Array = []
	for i in 6:
		equal_stories.append(_make_on_arrive_story_def("story_test_sched_%d" % i, false, {}, true))
	stories_doc["stories"] = equal_stories

	var run_once := func(seed_v: int, season_v: int, stories_override: Array) -> String:
		stories_doc["stories"] = stories_override
		var db := WorldDB.new()
		var reg_id: String = db.add("regions", {"name": "Thanh Châu", "continent_id": 1, "places": []})
		var p1_id: String = db.add(
			"places",
			{
				"name": "Thanh Sơn",
				"type": "son",
				"kind": "peak",
				"region_id": reg_id,
				"continent_id": 1,
				"danger": 2,
				"density": 1.0,
				"links": [],
				"qi": {"density": 1.0, "shares": {}},
			}
		)
		var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
		var c := Character.new()
		c.name = "Lâm Thanh"
		c.origin = "tong_mon"
		c.realm_index = 3
		c.stage = 0
		c.level = int(Ladder.band(gd, 3)[0])
		c.location_id = p1_id
		c.vitality = 1.0
		c.thien_phu = {"ngo_tinh": 60, "can_cot": 55, "than_hon": 55, "khi_van": 50, "dao_tam": 55, "mi_luc": 50}
		c.linh_can = LinhCan.new()
		c.linh_can.elements = {"moc": 60.0}
		c.id = db.add("people", c.to_dict())
		db.get_record("people", c.id)["is_player"] = true
		var sheet := StatSheet.build(c, gd, db, null)
		var eng := _EventEngine.new(gd, db, builds)
		var r: RandomNumberGenerator = rng(seed_v)
		var state_before: int = r.state
		var hres: Dictionary = eng.raise_hook(
			"on_arrive",
			c,
			sheet,
			r,
			{"year": 1200 + int(season_v / 4), "season": season_v % 4, "queue_only": true}
		)
		assert_eq(r.state, state_before, "non-priority story selection draws 0 from session.rng")
		return str(hres.get("story_started", ""))

	var seen: Dictionary = {}
	var hit_later_half: bool = false
	for i in 48:
		var picked: String = run_once.call(8000 + i * 17, i, equal_stories)
		assert_true(picked != "", "a story was selected on trial %d" % i)
		seen[picked] = int(seen.get(picked, 0)) + 1
		if picked in ["story_test_sched_3", "story_test_sched_4", "story_test_sched_5"]:
			hit_later_half = true
	assert_true(seen.size() >= 4, "at least 4 distinct stories selected across seeds/seasons (got %s)" % str(seen))
	assert_true(hit_later_half, "later-indexed stories (3..5) are actually selected, not starved at index 0: %s" % str(seen))

	# Part B: Identical seed + state produces bit-identical deterministic selection across 12 probes.
	var seq_a: Array = []
	var seq_b: Array = []
	for i in 12:
		seq_a.append(run_once.call(9100 + i * 31, i * 3, equal_stories))
		seq_b.append(run_once.call(9100 + i * 31, i * 3, equal_stories))
	assert_eq(seq_a, seq_b, "identical seed + state produces bit-identical deterministic story selection")

	# Part C: Higher realm_min Endgame stories appended at end are NOT starved behind early Act I stories.
	var mixed_stories: Array = [
		_make_on_arrive_story_def("story_act1_early_0", false, {}, true),
		_make_on_arrive_story_def("story_act1_early_1", false, {}, true),
		_make_on_arrive_story_def("story_act1_early_2", false, {}, true),
		_make_on_arrive_story_def(
			"story_act7_endgame_0", false, {"type": "realm_min", "scope": "root", "value": 3}, true
		),
		_make_on_arrive_story_def(
			"story_act7_endgame_1", false, {"type": "realm_min", "scope": "root", "value": 3}, true
		),
		_make_on_arrive_story_def(
			"story_act7_endgame_2", false, {"type": "realm_min", "scope": "root", "value": 3}, true
		),
	]
	var endgame_seen: Dictionary = {}
	for i in 24:
		var picked_eg: String = run_once.call(9500 + i * 13, i, mixed_stories)
		assert_true(
			picked_eg.begins_with("story_act7_endgame_"),
			"realm 3 player draws from Act VII realm_min:3 tier instead of starving behind Act I index 0 (got %s)" % picked_eg
		)
		endgame_seen[picked_eg] = true
	assert_true(
		endgame_seen.size() >= 2,
		"multiple later-indexed Act VII endgame stories are reachable across seeds/seasons: %s" % str(endgame_seen)
	)

	# Part D: _scan_story_start_cond accepts scope: "player" alongside scope: "root" for realm_min.
	var prof_player: Dictionary = base.eng._story_start_profile(
		{"type": "realm_min", "scope": "player", "value": 3}
	)
	assert_eq(int(prof_player.get("realm_min", 0)), 3, "realm_min with scope:'player' is recognized in story start profile")
