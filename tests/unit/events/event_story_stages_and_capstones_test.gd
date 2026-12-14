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


func _mini_world_stages(seed_v: int = 7701, realm_idx: int = 1, mutable_stories: bool = false) -> Dictionary:
	var gd: GameData = TestFixtures.clone_game_data(["events_stories"]) if mutable_stories else game_data()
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
	var w: Dictionary = _mini_world_stages(7701, 1, true)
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
	var w: Dictionary = _mini_world_stages(7702, 2, true)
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
	var w: Dictionary = _mini_world_stages(7715, 2, true)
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
	var w: Dictionary = _mini_world_stages(7703, 0)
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
	var w: Dictionary = _mini_world_stages(7704, 1)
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
	var w: Dictionary = _mini_world_stages(7705, 1)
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
	var w_tc: Dictionary = _mini_world_stages(7706, 1)  # Truc Co: beast_egg_rarity_max = 3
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
	var w: Dictionary = _mini_world_stages(7708, 0)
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
	var w: Dictionary = _mini_world_stages(7710, 3, true)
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
	var w2: Dictionary = _mini_world_stages(7711, 3, true)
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
	var base: Dictionary = _mini_world_stages(7720, 3, true)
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


# === Capstones, Build Pieces, Ascension & Lifecycle Hooks ===

const _RESTORED_19_OUT_OF_FIGHT_CAPSTONES: Array[String] = [
	"Every Pill Is Perfect",
	"Living Arsenal",
	"Wanderer of Heaven and Earth",
	"Rewrite Fate",
	"Heaven's Craftsmanship",
	"The Student Surpasses You",
	"Carefree Immortal",
	"Everything Carried Is Self-Made",
	"Hands Stained with Ink",
	"Ask and Be Answered",
	"Bloodline Sovereign",
	"Cultivated among Mortals",
	"Every Bond a Root",
	"Heaven's Gambler",
	"Heaven's Secret",
	"Lineage Blessing",
	"The Avatar Walks",
	"The Faith Never Fades",
	"Wondrous Hand",
]


class _MockAscensionSession extends RefCounted:
	var calls: int = 0
	var tribulation_enabled: bool = true
	var return_payload: Dictionary = {}

	func attempt_ascension() -> Dictionary:
		calls += 1
		return return_payload.duplicate(true)


class _MockPendingAscensionSession extends RefCounted:
	var calls: int = 0
	var tribulation_enabled: bool = true
	var pending: bool = true

	func has_pending_event() -> bool:
		return pending

	func attempt_ascension() -> Dictionary:
		calls += 1
		return {"ok": false, "reason": "event_waiting"}


func _mini_world_capstones(realm_idx: int = 2, seed_v: int = 2026) -> Dictionary:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var reg_id: String = db.add("regions", {"name": "Thanh Châu", "continent_id": 3, "places": []})
	var p1_id: String = db.add(
		"places",
		{
			"name": "Thanh Sơn",
			"type": "son",
			"kind": "peak",
			"region_id": reg_id,
			"danger": 3,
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
			"realm_index": realm_idx,
			"stage": 0,
			"location_id": p1_id,
			"sect_id": s1_id,
			"sect_rank": "ngoai_mon",
			"age": 40.0,
			"linh_thach": 500,
			"origin": "tong_mon",
			"thien_phu": {
				"ngo_tinh": 65,
				"can_cot": 60,
				"than_hon": 60,
				"khi_van": 55,
				"dao_tam": 70,
				"mi_luc": 55,
			},
		}
	)
	c.name = "Lâm Phong"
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
		"ngo_tinh": 65,
		"can_cot": 60,
		"than_hon": 60,
		"khi_van": 55,
		"dao_tam": 70,
		"mi_luc": 55,
	}
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"hoa": 80.0}
	db.put("people", c.to_dict())
	db.get_record("people", c.id)["is_player"] = true
	var sheet := StatSheet.build(c, gd, db, null)
	var eng := _EventEngine.new(gd, db, builds)
	var resolver := _EventResolver.new(gd, db, builds, items)
	return {
		"gd": gd,
		"db": db,
		"builds": builds,
		"items": items,
		"c": c,
		"sheet": sheet,
		"eng": eng,
		"resolver": resolver,
		"p1": p1_id,
		"s1": s1_id,
		"rng": rng(seed_v),
	}


# --- 1. Wave B.5 Fix 1: Restored 19 out-of-fight K capstones & live Heaven's Rule parity --------

func test_restored_19_out_of_fight_capstones_and_live_heavens_rule_parity() -> void:
	var gd: GameData = game_data()
	var effects: Dictionary = Dictionary(gd.file("combat_effects").get("effects", {}))
	var ways: Array = Array(gd.file("dao").get("ways", []))
	var total_k: int = 0
	var not_run_k: Array[String] = []
	var dao_closes_by_eff: Dictionary = {}
	for raw_w in ways:
		if not (raw_w is Dictionary):
			continue
		var dec: Dictionary = DaoWay.unpack_way(raw_w as Dictionary)
		for raw_n in Array(dec.get("nodes", [])):
			if not (raw_n is Dictionary):
				continue
			var nd: Dictionary = raw_n as Dictionary
			if str(nd.get("kind", "")) != "capstone":
				continue
			total_k += 1
			var eff_name: String = str(nd.get("effect", ""))
			assert_true(effects.has(eff_name), "K capstone '%s' exists in combat_effects.json" % eff_name)
			if str(nd.get("closes", "")) != "":
				dao_closes_by_eff[eff_name] = str(nd.get("closes", ""))
			var ed: Dictionary = Dictionary(effects.get(eff_name, {}))
			if bool(ed.get("not_run", false)):
				not_run_k.append(eff_name)
	assert_true(total_k >= 900, "dao.json has full set of K capstones (%d)" % total_k)

	# Wave 2 T2-06 wired all 19 previously out-of-fight K capstones into live FightCore records:
	# 0 K capstones remain not_run: true, and all 19 compile cleanly with EffectCompiler.
	assert_eq(not_run_k, [], "all K capstones (including the 19 Wave 2 T2-06 wired capstones) are live (0 not_run)")
	var k_const: CombatConstants = CombatConstants.from_game_data(gd)
	var ec_cap := EffectCompiler.new(k_const)
	for cap_name in _RESTORED_19_OUT_OF_FIGHT_CAPSTONES:
		var ed: Dictionary = Dictionary(effects[cap_name])
		assert_false(bool(ed.get("not_run", false)), "'%s' is wired live (not not_run)" % cap_name)
		var cap_recs: Array = Array(ed.get("records", []))
		assert_true(not cap_recs.is_empty(), "'%s' has live FightCore records" % cap_name)
		for r0 in cap_recs:
			ec_cap.errors.clear()
			var r_cap: Dictionary = (r0 as Dictionary).duplicate(true)
			r_cap.erase("fixed")
			var compiled_cap: EffectDef = ec_cap.compile(r_cap, "capstone:%s" % cap_name, {})
			assert_true(compiled_cap != null and ec_cap.errors.is_empty(), "'%s' record compiles cleanly: %s" % [cap_name, str(ec_cap.errors)])

	# Heaven's Rule & You Are the Law in This Fight preserve live .first. / .second. parity and compile cleanly.
	var law_pairs := {
		"Heaven's Rule": "own.life.prep.thien_dao_rule.first.",
		"You Are the Law in This Fight": "own.life.prep.thien_dao_rule.second.",
	}
	var bfc := BuildFileCompiler.new(gd)
	for law_name in law_pairs:
		var expected_prefix: String = str(law_pairs[law_name])
		assert_true(effects.has(law_name), "'%s' exists in combat_effects.json" % law_name)
		var ed_law: Dictionary = Dictionary(effects[law_name])
		assert_false(bool(ed_law.get("not_run", false)), "'%s' is live (not not_run)" % law_name)
		var recs: Array = Array(ed_law.get("records", []))
		assert_true(not recs.is_empty(), "'%s' has live FightCore records" % law_name)
		var expected_rec_ids: Dictionary = {}
		var matched_reads: int = 0
		var ec := EffectCompiler.new(k_const)
		for r0 in recs:
			var r: Dictionary = (r0 as Dictionary).duplicate(true)
			expected_rec_ids[str(r.get("id", ""))] = true
			for cond in Array(r.get("if", [])):
				if cond is Dictionary:
					var rd: String = str((cond as Dictionary).get("read", ""))
					if rd.begins_with("own.life.prep.thien_dao_rule.") and rd != "own.life.prep.thien_dao_rule.count":
						assert_true(
							rd.begins_with(expected_prefix),
							"'%s' prep read '%s' uses '%s'" % [law_name, rd, expected_prefix]
						)
						matched_reads += 1
			r.erase("fixed")
			var compiled: EffectDef = ec.compile(r, "capstone:%s" % law_name, {})
			assert_true(compiled != null, "'%s' record compiles cleanly: %s" % [law_name, str(ec.errors)])
		assert_true(matched_reads >= 4, "'%s' checked all 4 prep reads (got %d)" % [law_name, matched_reads])
		assert_eq(Array(ec.errors), [], "'%s' has 0 EffectCompiler errors" % law_name)

		var raw_build := {
			"name": "LawTest_%s" % law_name,
			"realm": 3,
			"layers": [10.0, 10.0, 10.0, 10.0, 10.0],
			"arts": [{"lib": "blade-sword-rain"}],
			"tree_effects": [law_name],
		}
		var bres: Dictionary = bfc.compile(raw_build)
		assert_eq(Array(bfc.errors), [], "'%s' compiles via BuildFileCompiler with 0 errors" % law_name)
		var loader := FighterProfileLoader.new(k_const)
		var prof: FighterProfile = loader.from_sim_build(bres, "law")
		assert_true(prof != null, "'%s' yields a valid FighterProfile" % law_name)
		var has_eff: bool = prof.effects.any(func(e): return expected_rec_ids.has(str(e.id)))
		assert_true(has_eff, "'%s' attaches live EffectDef(s) to FighterProfile" % law_name)


# --- 2. Opus GP-07 / WB-P2-03 / Opus P2-4: build_piece pools, cong_phap dedupe & variant roots --

func test_build_piece_pools_tag_bias_determinism_and_duplicate_safety() -> void:
	var w: Dictionary = _mini_world_capstones(2, 5051)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var sheet: StatSheet = w.sheet
	var resolver: _EventResolver = w.resolver
	# Add strong scoped fire + sword build lines onto sheet
	sheet.add_mod("Test Build", "attack_pct", 45.0, StatSheet.KIND_TREE, ["hoa", "sword"])
	sheet.add_mod("Test Build", "crit_chance_pct", 20.0, StatSheet.KIND_TREE, ["fire", "sword"])

	for pool_name in ["named", "set_piece", "cong_phap", "diagram_manual"]:
		var ev := {
			"id": "ev_test_bp_%s" % pool_name,
			"template_id": "ev_test_bp_%s" % pool_name,
			"title": "Chiến lợi phẩm",
			"place_id": c.location_id,
			"choices": [
				{
					"label": "Thu lấy",
					"always": [],
					"check": {"type": "none"},
					"success": {
						"text": "Thu được bảo vật.",
						"effects": [{"type": "build_piece", "pool": pool_name, "tag_bias": true, "rarity_offset": 0}],
					},
					"failure": {"text": "", "effects": []},
				}
			],
		}
		var res: Dictionary = resolver.resolve(c, sheet, w.rng, ev, 0, {"year": 1205, "season": 1, "game_seed": "777"})
		assert_true(bool(res.ok), "build_piece pool '%s' resolves ok" % pool_name)
		assert_eq(Array(res.items).size(), 1, "build_piece pool '%s' grants 1 item" % pool_name)
		var granted_item: Dictionary = db.get_record("items", str(res.items[0]))
		assert_false(granted_item.is_empty(), "granted item stored in WorldDB for '%s'" % pool_name)
		if pool_name == "named":
			assert_eq(str(granted_item.get("kind", "")), "artifact")
			assert_true(str(granted_item.get("named", "")) != "", "named pool returns a named artifact")
		elif pool_name == "set_piece":
			assert_eq(str(granted_item.get("kind", "")), "artifact")
			var nid: String = str(granted_item.get("named", ""))
			assert_true(ItemSets.set_of(gd, nid) != "", "set_piece pool returns a piece belonging to a set (%s)" % nid)
		elif pool_name == "cong_phap":
			assert_eq(str(granted_item.get("kind", "")), "cong_phap")
		elif pool_name == "diagram_manual":
			assert_eq(str(granted_item.get("kind", "")), "diagram_manual")
			assert_true(str(granted_item.get("diagram_id", "")) != "", "diagram_manual has diagram_id")

	# Duplicate safety: calling diagram_manual a second time must never grant the already-owned diagram_id
	var first_diag_id: String = ""
	for it in db.items_of(c.id):
		if str((it as Dictionary).get("kind", "")) == "diagram_manual":
			first_diag_id = str((it as Dictionary).get("diagram_id", ""))
			break
	assert_true(first_diag_id != "", "first diagram_manual recorded")
	var ev_d2 := {
		"id": "ev_test_bp_diag_dup",
		"template_id": "ev_test_bp_diag_dup",
		"title": "Trận đồ thứ hai",
		"place_id": c.location_id,
		"choices": [
			{
				"label": "Thu lấy",
				"always": [],
				"check": {"type": "none"},
				"success": {
					"text": "Thu được.",
					"effects": [{"type": "build_piece", "pool": "diagram_manual", "tag_bias": true, "rarity_offset": 0}],
				},
				"failure": {"text": "", "effects": []},
			}
		],
	}
	var res_d2: Dictionary = resolver.resolve(c, sheet, w.rng, ev_d2, 0, {"year": 1205, "season": 1, "game_seed": "777"})
	var second_diag: Dictionary = db.get_record("items", str(res_d2.items[0]))
	assert_true(
		str(second_diag.get("diagram_id", "")) != first_diag_id,
		"duplicate-safe diagram_manual skips already-owned manual '%s'" % first_diag_id
	)


func test_cong_phap_dedupe_lower_tier_fallback_and_variant_root_signals() -> void:
	var w: Dictionary = _mini_world_capstones(2, 5060)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var resolver: _EventResolver = w.resolver

	# 1. Variant root signals: c.linh_can.variants biases _extract_build_piece_signals
	c.linh_can = LinhCan.new()
	c.linh_can.elements = {"thuy": 50.0}
	c.linh_can.variants = {"bang": 95.0}
	var fresh_sheet := StatSheet.build(c, gd, db, null)
	var sig: Dictionary = resolver._extract_build_piece_signals(c, fresh_sheet)
	var sig_elems: Dictionary = Dictionary(sig.get("elements", {}))
	var sig_tags: Dictionary = Dictionary(sig.get("tags", {}))
	assert_true(sig_elems.has("bang"), "variant root 'bang' present in _extract_build_piece_signals elements")
	assert_true(sig_tags.has("bang") and sig_tags.has("ice"), "variant root 'bang' and alias 'ice' present in tags")
	assert_eq(str(Array(sig.get("top_elements", []))[0]), "bang", "higher-purity variant root 'bang' leads top_elements")

	# 2. cong_phap picker skips already-known AND already-held manuals
	var ev_cp := {
		"id": "ev_test_cp_dedupe",
		"template_id": "ev_test_cp_dedupe",
		"title": "Công pháp",
		"place_id": c.location_id,
		"choices": [
			{
				"label": "Nhận công pháp",
				"always": [],
				"check": {"type": "none"},
				"success": {
					"text": "Thu được.",
					"effects": [{"type": "build_piece", "pool": "cong_phap", "tag_bias": true, "rarity_offset": 0}],
				},
				"failure": {"text": "", "effects": []},
			}
		],
	}
	var r1: Dictionary = resolver.resolve(c, fresh_sheet, w.rng, ev_cp, 0, {"year": 1206, "season": 0, "game_seed": "901"})
	assert_eq(Array(r1.items).size(), 1, "first cong_phap draw grants 1 item")
	var m1: Dictionary = db.get_record("items", str(r1.items[0]))
	var tid1: String = str(m1.get("tech_id", ""))
	assert_true(tid1 != "", "first cong_phap has non-empty tech_id")
	# Learn m1 and remove the manual item from inventory to test known-technique skip independently
	assert_true(CongPhap.learn(c, m1), "learn m1")
	db.remove("items", str(r1.items[0]))

	# Second draw must skip known tid1; leave m2 in inventory to test held-manual skip
	var r2: Dictionary = resolver.resolve(c, fresh_sheet, w.rng, ev_cp, 0, {"year": 1206, "season": 0, "game_seed": "901"})
	assert_eq(Array(r2.items).size(), 1, "second cong_phap draw grants 1 item")
	var m2: Dictionary = db.get_record("items", str(r2.items[0]))
	var tid2: String = str(m2.get("tech_id", ""))
	assert_true(tid2 != "" and tid2 != tid1, "skips already-known manual '%s' (got '%s')" % [tid1, tid2])

	# Third draw must skip BOTH known tid1 AND held tid2
	var r3: Dictionary = resolver.resolve(c, fresh_sheet, w.rng, ev_cp, 0, {"year": 1206, "season": 0, "game_seed": "901"})
	assert_eq(Array(r3.items).size(), 1, "third cong_phap draw grants 1 item")
	var m3: Dictionary = db.get_record("items", str(r3.items[0]))
	var tid3: String = str(m3.get("tech_id", ""))
	assert_true(
		tid3 != "" and tid3 != tid1 and tid3 != tid2,
		"skips known '%s' and held '%s' (got '%s')" % [tid1, tid2, tid3]
	)

	# 3. Exhausting all tier-cap (tier 3 for KD) manuals cleanly falls back to a lower tier (<= 2)
	var all_tpls: Array = Array(gd.cong_phap_file().get("templates", []))
	var tier_cap: int = int(gd.realm_budget(c.realm_index).get("cong_phap_tier_max", 3))
	for raw_t in all_tpls:
		if raw_t is Dictionary and int((raw_t as Dictionary).get("tier", -1)) == tier_cap:
			c.techniques[str((raw_t as Dictionary).get("id", ""))] = {"def": {"tech_id": str((raw_t as Dictionary).get("id", ""))}, "layer": 1}
	var r_low: Dictionary = resolver.resolve(c, fresh_sheet, w.rng, ev_cp, 0, {"year": 1206, "season": 1, "game_seed": "902"})
	assert_eq(Array(r_low.items).size(), 1, "falls back to lower tier when top tier is exhausted")
	var m_low: Dictionary = db.get_record("items", str(r_low.items[0]))
	assert_true(int(m_low.get("tier", 99)) < tier_cap, "fallback manual is strictly below exhausted tier %d" % tier_cap)

	# 4. Exhausting ALL templates <= tier_cap cleanly grants 0 items (no duplicates)
	for raw_t in all_tpls:
		if raw_t is Dictionary and int((raw_t as Dictionary).get("tier", 99)) <= tier_cap:
			c.techniques[str((raw_t as Dictionary).get("id", ""))] = {"def": {"tech_id": str((raw_t as Dictionary).get("id", ""))}, "layer": 1}
	var r_empty: Dictionary = resolver.resolve(c, fresh_sheet, w.rng, ev_cp, 0, {"year": 1206, "season": 2, "game_seed": "903"})
	assert_eq(Array(r_empty.items).size(), 0, "returns clean empty when all cong_phap manuals are known/held")


# --- 3. Codex #21 & Opus P2-4: budgets 3-effect limit & reflection cooldown ---------------------

func test_retrofit_counts_budgets_and_shipped_event_data_validation() -> void:
	var gd: GameData = game_data()
	var val_res: Dictionary = _EventDataValidator.validate_all(gd)
	assert_true(bool(val_res.ok), "EventDataValidator passes with 0 errors: %s" % str(val_res.errors))
	assert_eq(Array(val_res.errors), [], "0 errors on shipped event data")
	assert_eq(Array(val_res.warnings), [], "0 warnings on shipped event data: %s" % str(val_res.warnings))

	var max_fx: int = int(gd.budgets().get("max_effects_per_outcome", 3))
	assert_eq(max_fx, 3, "events_budgets.json max_effects_per_outcome == 3")

	var pulse_bp_count: int = 0
	var pulse_by_id: Dictionary = {}
	for raw_t in Array(gd.file("events_templates").get("templates", [])):
		if not (raw_t is Dictionary):
			continue
		var td: Dictionary = raw_t as Dictionary
		pulse_by_id[str(td.get("id", ""))] = td
		var counted: bool = false
		for ch in Array(td.get("choices", [])):
			if not (ch is Dictionary):
				continue
			for ok_k in ["success", "failure"]:
				var od_v: Variant = (ch as Dictionary).get(ok_k, null)
				if od_v is Dictionary and (od_v as Dictionary).has("build_piece"):
					if not counted:
						pulse_bp_count += 1
						counted = true
					var fx_total: int = Array((od_v as Dictionary).get("effects", [])).size() + 1
					assert_true(
						fx_total <= max_fx,
						"pulse '%s'.%s total effects (%d) <= %d" % [str(td.get("id", "")), ok_k, fx_total, max_fx]
					)
	assert_true(pulse_bp_count >= 20, "at least 20 combat pulse templates retrofitted with build_piece (got %d)" % pulse_bp_count)

	var hook_bp_count: int = 0
	var hook_by_id: Dictionary = {}
	for raw_h in Array(gd.file("events_hooks").get("templates", [])):
		if not (raw_h is Dictionary):
			continue
		var hd: Dictionary = raw_h as Dictionary
		hook_by_id[str(hd.get("id", ""))] = hd
		var counted_h: bool = false
		for ch in Array(hd.get("choices", [])):
			if not (ch is Dictionary):
				continue
			for ok_k in ["success", "failure"]:
				var od_v: Variant = (ch as Dictionary).get(ok_k, null)
				if od_v is Dictionary and (od_v as Dictionary).has("build_piece"):
					if str(hd.get("hook", "")) == "on_fight_end" and not counted_h:
						hook_bp_count += 1
						counted_h = true
					var fx_total_h: int = Array((od_v as Dictionary).get("effects", [])).size() + 1
					assert_true(
						fx_total_h <= max_fx,
						"hook '%s'.%s total effects (%d) <= %d" % [str(hd.get("id", "")), ok_k, fx_total_h, max_fx]
					)
	assert_true(hook_bp_count >= 12, "at least 12 on_fight_end hooks retrofitted with build_piece (got %d)" % hook_bp_count)

	# Opus P2-4: ev_hook_fight_end_reflection must have cooldown_seasons >= 8
	assert_true(hook_by_id.has("ev_hook_fight_end_reflection"), "ev_hook_fight_end_reflection present")
	assert_true(
		int(Dictionary(hook_by_id["ev_hook_fight_end_reflection"]).get("cooldown_seasons", 0)) >= 8,
		"ev_hook_fight_end_reflection has cooldown_seasons >= 8"
	)

	# Codex #21: explicitly verify all 6 flagged outcomes finalize with <= 3 effects (including build_piece)
	var flagged_checks := [
		{"src": pulse_by_id, "id": "ev_a7p_33", "ci": 1},
		{"src": pulse_by_id, "id": "ev_a7p_34", "ci": 0},
		{"src": pulse_by_id, "id": "ev_a7p_38", "ci": 0},
		{"src": pulse_by_id, "id": "ev_a7p_51", "ci": 0},
		{"src": hook_by_id, "id": "ev_a7h_83", "ci": 0},
		{"src": hook_by_id, "id": "ev_b6_13", "ci": 0},
	]
	var w_eng: Dictionary = _mini_world_capstones(4, 5052)
	var eng: _EventEngine = w_eng.eng
	for chk in flagged_checks:
		var src_map: Dictionary = chk.src
		var tid: String = str(chk.id)
		var ci: int = int(chk.ci)
		assert_true(src_map.has(tid), "flagged event '%s' present" % tid)
		var tpl_d: Dictionary = (src_map[tid] as Dictionary).duplicate(true)
		var sim_ev := {
			"template_id": tid,
			"choices": Array(tpl_d.get("choices", [])).duplicate(true),
		}
		eng._attach_build_piece_effects(sim_ev, tpl_d)
		var final_fxs: Array = Array(Dictionary(Array(sim_ev.choices)[ci].get("success", {})).get("effects", []))
		assert_true(final_fxs.size() <= max_fx, "finalized '%s' choice %d has <= %d effects (got %d)" % [tid, ci, max_fx, final_fxs.size()])
		assert_true(
			final_fxs.any(func(fx): return fx is Dictionary and str((fx as Dictionary).get("type", "")) == "build_piece"),
			"finalized '%s' choice %d retains its build_piece effect" % [tid, ci]
		)

	# Verify EventEngine budget cap guard clamps synthetic 3-effect outcomes to <= max_fx when attaching build_piece
	var synth_ev := {
		"template_id": "ev_a7h_83",
		"choices": [
			{
				"orig_idx": 0,
				"success": {
					"effects": [
						{"type": "tu_vi", "amount": 10},
						{"type": "tam_ma", "amount": -2},
						{"type": "relationship", "npc": "event_npc", "amount": 5},
					]
				},
			}
		],
	}
	eng._attach_build_piece_effects(synth_ev, synth_ev)
	var clamped_fxs: Array = Array(Dictionary(Array(synth_ev.choices)[0].success).get("effects", []))
	assert_eq(clamped_fxs.size(), max_fx, "EventEngine never silently exceeds max_effects_per_outcome when attaching build_piece")
	assert_true(
		clamped_fxs.any(func(fx): return fx is Dictionary and str((fx as Dictionary).get("type", "")) == "build_piece"),
		"clamped outcome still includes build_piece"
	)

	# Verify EventEngine attaches build_piece effect onto normalized player event
	var w: Dictionary = _mini_world_capstones(2, 5062)
	var hres: Dictionary = w.eng.raise_hook(
		"on_fight_end",
		w.c,
		w.sheet,
		w.rng,
		{"year": 1205, "season": 0, "template_id": "ev_hook_fight_end_reflection", "chance_override": 1.0}
	)
	assert_true(bool(hres.get("ok", false)), "ev_hook_fight_end_reflection fires")
	var ch0_fxs: Array = Array(Dictionary(Array(hres.event.choices)[0].success).get("effects", []))
	assert_true(ch0_fxs.size() <= max_fx, "ev_hook_fight_end_reflection choice 0 <= %d effects" % max_fx)
	var has_bp: bool = ch0_fxs.any(func(fx): return fx is Dictionary and str((fx as Dictionary).get("type", "")) == "build_piece")
	assert_true(has_bp, "EventEngine attaches build_piece effect onto normalized player event")


# --- 4. Opus P2-07 (_db pass) & WB-P2-10 (asymmetric on_leave_sect hook gating) ----------------

func test_dao_glimpse_passes_db_into_roll_glimpse_offer_opus_p2_07() -> void:
	var w: Dictionary = _mini_world_capstones(2, 5053)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	var items: ItemFactory = w.items
	# Equip a sword named item in db so _db gear signals influence DaoWay.roll_glimpse_offer
	var sword: Dictionary = items.artifact(w.rng, 2, 2, "kim", "kiem", "Thanh Phong Kiếm")
	sword["owner_id"] = c.id
	var sid: String = db.add("items", sword)
	c.equipped.append(sid)
	db.put("people", c.to_dict())

	var seed_str: String = "glimpse_db_test_99"
	var slot_k: String = DaoWay.glimpse_slot_key(c, gd)
	var expected_with_db: Array = DaoWay.roll_glimpse_offer(c, gd, seed_str, 0, [], "", slot_k, db)
	var ev := {
		"id": "ev_test_glimpse_db",
		"template_id": "ev_test_glimpse_db",
		"title": "Ngộ Đạo",
		"place_id": c.location_id,
		"choices": [
			{
				"label": "Lĩnh ngộ",
				"always": [],
				"check": {"type": "none"},
				"success": {"text": "Ngộ đạo.", "effects": [{"type": "dao_glimpse"}]},
				"failure": {"text": "", "effects": []},
			}
		],
	}
	var res: Dictionary = w.resolver.resolve(c, w.sheet, w.rng, ev, 0, {"year": 1205, "season": 0, "game_seed": seed_str})
	assert_true(bool(res.ok), "dao_glimpse resolves ok")
	assert_eq(
		Array(Dictionary(res.get("dao_glimpse", {})).get("offer", [])),
		expected_with_db,
		"EventResolver dao_glimpse passes _db into DaoWay.roll_glimpse_offer"
	)


func test_on_leave_sect_asymmetric_hook_gating() -> void:
	var w: Dictionary = _mini_world_capstones(3, 5054)  # Nguyên Anh so ev_b6_34 (realm_min 3) is eligible
	var eng: _EventEngine = w.eng
	var db: WorldDB = w.db
	var gd: GameData = w.gd
	var c: Character = w.c
	var sm := SectMembers.new(gd, db)
	sm.change_standing(w.s1, c.id, 40.0)

	# 1. Honorable retirement (desert == false, standing == +40):
	#    ev_a7h_12 & ev_a7h_13 MUST NOT fire; warm farewells ev_a7h_11 & ev_b6_34 MUST fire.
	for hostile_tid in ["ev_a7h_12", "ev_a7h_13"]:
		var res_h_blk: Dictionary = eng.raise_hook(
			"on_leave_sect",
			c,
			w.sheet,
			w.rng,
			{"year": 1210, "season": 0, "sect_id": w.s1, "desert": false, "template_id": hostile_tid, "chance_override": 1.0}
		)
		assert_false(
			bool(res_h_blk.get("ok", false)),
			"honorable retiree (desert=false, standing=+40) never triggers %s" % hostile_tid
		)

	var res_warm_11: Dictionary = eng.raise_hook(
		"on_leave_sect",
		c,
		w.sheet,
		w.rng,
		{"year": 1211, "season": 0, "sect_id": w.s1, "desert": false, "template_id": "ev_a7h_11", "chance_override": 1.0}
	)
	assert_true(bool(res_warm_11.get("ok", false)), "honorable retiree triggers warm farewell ev_a7h_11")

	var res_warm_34: Dictionary = eng.raise_hook(
		"on_leave_sect",
		c,
		w.sheet,
		w.rng,
		{"year": 1212, "season": 0, "sect_id": w.s1, "desert": false, "template_id": "ev_b6_34", "chance_override": 1.0}
	)
	assert_true(bool(res_warm_34.get("ok", false)), "honorable Nguyên Anh retiree triggers warm farewell ev_b6_34")

	# 2. Desertion (desert == true): ev_a7h_12 & ev_a7h_13 fire; warm farewells ev_a7h_11 & ev_b6_34 are BLOCKED.
	var res_des_12: Dictionary = eng.raise_hook(
		"on_leave_sect",
		c,
		w.sheet,
		w.rng,
		{"year": 1220, "season": 0, "sect_id": w.s1, "desert": true, "template_id": "ev_a7h_12", "chance_override": 1.0}
	)
	assert_true(bool(res_des_12.get("ok", false)), "deserter (desert=true) triggers ev_a7h_12")

	var res_des_13: Dictionary = eng.raise_hook(
		"on_leave_sect",
		c,
		w.sheet,
		w.rng,
		{"year": 1221, "season": 0, "sect_id": w.s1, "desert": true, "template_id": "ev_a7h_13", "chance_override": 1.0}
	)
	assert_true(bool(res_des_13.get("ok", false)), "deserter (desert=true) triggers ev_a7h_13")

	for warm_tid in ["ev_a7h_11", "ev_b6_34"]:
		var res_des_warm: Dictionary = eng.raise_hook(
			"on_leave_sect",
			c,
			w.sheet,
			w.rng,
			{"year": 1230, "season": 0, "sect_id": w.s1, "desert": true, "template_id": warm_tid, "chance_override": 1.0}
		)
		assert_false(
			bool(res_des_warm.get("ok", false)),
			"deserter (desert=true) is blocked from warm farewell %s" % warm_tid
		)

	# 3. Hostile standing (desert == false, standing == -30): ev_a7h_12 & ev_a7h_13 fire; ev_a7h_11 & ev_b6_34 BLOCKED.
	sm.change_standing(w.s1, c.id, -70.0)  # +40 -> -30
	var res_neg_12: Dictionary = eng.raise_hook(
		"on_leave_sect",
		c,
		w.sheet,
		w.rng,
		{"year": 1240, "season": 0, "sect_id": w.s1, "desert": false, "template_id": "ev_a7h_12", "chance_override": 1.0}
	)
	assert_true(bool(res_neg_12.get("ok", false)), "hostile standing (< 0) departure triggers ev_a7h_12")

	var res_neg_13: Dictionary = eng.raise_hook(
		"on_leave_sect",
		c,
		w.sheet,
		w.rng,
		{"year": 1241, "season": 0, "sect_id": w.s1, "desert": false, "template_id": "ev_a7h_13", "chance_override": 1.0}
	)
	assert_true(bool(res_neg_13.get("ok", false)), "hostile standing (< 0) departure triggers ev_a7h_13")

	for warm_tid in ["ev_a7h_11", "ev_b6_34"]:
		var res_neg_warm: Dictionary = eng.raise_hook(
			"on_leave_sect",
			c,
			w.sheet,
			w.rng,
			{"year": 1250, "season": 0, "sect_id": w.s1, "desert": false, "template_id": warm_tid, "chance_override": 1.0}
		)
		assert_false(
			bool(res_neg_warm.get("ok", false)),
			"hostile standing (< 0) departure is blocked from warm farewell %s" % warm_tid
		)


# --- 5. WB-P0-01 & WB-P1-15: Lv 110 Ascension resolver parity & quest_boon deduplication --------

func test_lv110_ascension_routes_through_attempt_ascension_and_never_bypasses_tribulation() -> void:
	var w: Dictionary = _mini_world_capstones(4, 5055)
	var gd: GameData = w.gd
	var c: Character = w.c
	c.stage = 3
	c.level = int(gd.ladder().level_cap)
	var resolver: _EventResolver = w.resolver

	var asc_ev := {
		"id": "ev_hook_pinnacle_hoa_than_110",
		"template_id": "ev_hook_pinnacle_hoa_than_110",
		"title": "Hóa Thần Đại Viên Mãn",
		"place_id": c.location_id,
		"choices": [
			{
				"label": "Phi Thăng",
				"always": [],
				"check": {"type": "none"},
				"success": {"text": "Ứng kiếp.", "effects": [{"type": "ascend_upper_realm"}]},
				"failure": {"text": "", "effects": []},
			}
		],
	}

	# 1. Without session.attempt_ascension() and tribulation_enabled == true: NEVER bypass!
	var res_block: Dictionary = resolver.resolve(
		c, w.sheet, w.rng, asc_ev, 0, {"year": 1300, "season": 0, "tribulation_enabled": true}
	)
	assert_false(bool(res_block.get("ascended", false)), "Codex #05: pinnacle hook NEVER bypasses 4-wave tribulation when enabled")
	assert_true(bool(res_block.get("ascension_requires_tribulation", false)), "flags ascension_requires_tribulation")

	# 1b. Pending-event session guard: does NOT call attempt_ascension() re-entrantly (avoids _guard(true) deadlock)
	var mock_pending := _MockPendingAscensionSession.new()
	var res_pend: Dictionary = resolver.resolve(
		c, w.sheet, w.rng, asc_ev, 0, {"year": 1300, "season": 0, "session": mock_pending}
	)
	assert_eq(mock_pending.calls, 0, "skips re-entrant attempt_ascension() while session has_pending_event()")
	assert_true(bool(res_pend.get("ascension_requires_tribulation", false)), "returns ascension_requires_tribulation for post-clear launch")

	# 2. With session.attempt_ascension() returning tribulation failure: routes cleanly and does NOT ascend
	var mock_fail := _MockAscensionSession.new()
	mock_fail.return_payload = {"ok": true, "ascended": false, "survived": false, "died": false, "reason": "Failed wave 3"}
	var res_fail: Dictionary = resolver.resolve(
		c, w.sheet, w.rng, asc_ev, 0, {"year": 1300, "season": 0, "session": mock_fail}
	)
	assert_eq(mock_fail.calls, 1, "routed through session.attempt_ascension() once")
	assert_true(bool(res_fail.get("ascension_routed", false)), "ascension_routed == true")
	assert_false(bool(res_fail.get("ascended", false)), "failed tribulation does NOT ascend")

	# 3. With session.attempt_ascension() returning victory: routes cleanly and ascends
	var mock_win := _MockAscensionSession.new()
	mock_win.return_payload = {"ok": true, "ascended": true, "survived": true}
	var res_win: Dictionary = resolver.resolve(
		c, w.sheet, w.rng, asc_ev, 0, {"year": 1300, "season": 0, "session": mock_win}
	)
	assert_eq(mock_win.calls, 1, "routed through session.attempt_ascension() once")
	assert_true(bool(res_win.get("ascension_routed", false)), "ascension_routed == true")
	assert_true(bool(res_win.get("ascended", false)), "victory routes to ascended == true")

	# 4. With tribulation_enabled == false and session_ref == null: respects in-session toggle cleanly
	var w_off: Dictionary = _mini_world_capstones(4, 5056)
	w_off.c.stage = 3
	w_off.c.level = int(gd.ladder().level_cap)
	var res_off: Dictionary = w_off.resolver.resolve(
		w_off.c, w_off.sheet, w_off.rng, asc_ev, 0, {"year": 1300, "season": 0, "tribulation_enabled": false}
	)
	assert_true(bool(res_off.get("ascended", false)), "tribulation disabled falls back cleanly to direct ritual ascension")
	assert_false(bool(res_off.get("ascension_requires_tribulation", false)), "does not flag ascension_requires_tribulation when disabled")


func test_quest_boon_deduplicates_by_quest_id_on_lv110_revisit() -> void:
	var w: Dictionary = _mini_world_capstones(4, 5065)
	var gd: GameData = w.gd
	var db: WorldDB = w.db
	var c: Character = w.c
	c.stage = 3
	c.level = int(gd.ladder().level_cap)
	c.tam_ma = 20.0
	c.tree_points = 5

	var rev_tpl: Dictionary = {}
	for raw_h in Array(gd.file("events_hooks").get("templates", [])):
		if raw_h is Dictionary and str((raw_h as Dictionary).get("id", "")) == "ev_hook_pinnacle_ascend_revisit":
			rev_tpl = (raw_h as Dictionary).duplicate(true)
			break
	assert_false(rev_tpl.is_empty(), "ev_hook_pinnacle_ascend_revisit exists")
	var stay_fxs: Array = Array(Dictionary(Array(rev_tpl.choices)[0].success).get("effects", []))
	assert_false(
		stay_fxs.any(func(fx): return str((fx as Dictionary).get("type", "")) == "tu_vi"),
		"dead Lv 110 tu_vi reward removed from ev_hook_pinnacle_ascend_revisit decline"
	)
	assert_true(
		stay_fxs.any(func(fx): return str((fx as Dictionary).get("type", "")) == "quest_boon"),
		"Dao Stele quest_boon present on ev_hook_pinnacle_ascend_revisit decline"
	)
	assert_true(
		stay_fxs.any(func(fx): return str((fx as Dictionary).get("type", "")) == "var_add" and str((fx as Dictionary).get("var", "")) == "dao_stele_karma_boons"),
		"Karma continuation var_add present on ev_hook_pinnacle_ascend_revisit decline"
	)

	var sh_before: StatSheet = StatSheet.build(c, gd, db, null)
	var dt_before: float = sh_before.effective("dao_tam", c)
	var kv_before: float = sh_before.effective("khi_van", c)

	# 1st firing: grants quest_boon (+2 dao_tam, +2 khi_van), +1 tree_point, +1 dao_stele_karma_boons, -6 tam_ma
	var r1: Dictionary = w.resolver.resolve(c, sh_before, w.rng, rev_tpl, 0, {"year": 1310, "season": 0})
	assert_true(bool(r1.ok), "first stay revisit resolves ok")
	assert_eq(c.quest_boons.size(), 1, "first firing appends 1 quest_boon")
	assert_eq(c.tree_points, 6, "first firing grants +1 tree_point (5 -> 6)")
	assert_eq(_EventStore.get_var(db, c.id, "dao_stele_karma_boons", 0), 1, "dao_stele_karma_boons == 1")
	assert_near(c.tam_ma, 14.0, 1e-4, "first firing reduces tam_ma by 6 (20 -> 14)")
	var sh_after1: StatSheet = StatSheet.build(c, gd, db, null)
	assert_near(sh_after1.effective("dao_tam", c) - dt_before, 2.0, 1e-4, "first firing grants +2 dao_tam")
	assert_near(sh_after1.effective("khi_van", c) - kv_before, 2.0, 1e-4, "first firing grants +2 khi_van")

	# 2nd firing: MUST deduplicate quest_boon by quest_id -> 0 extra boon, 0 extra stats, 0 extra tree_points,
	# while still incrementing dao_stele_karma_boons and applying repeatable -6 tam_ma relief.
	var r2: Dictionary = w.resolver.resolve(c, sh_after1, w.rng, rev_tpl, 0, {"year": 1314, "season": 0})
	assert_true(bool(r2.ok), "second stay revisit resolves ok")
	assert_eq(c.quest_boons.size(), 1, "second firing does NOT append duplicate quest_boon")
	assert_eq(c.tree_points, 6, "second firing grants 0 extra tree_points (stays 6)")
	assert_eq(_EventStore.get_var(db, c.id, "dao_stele_karma_boons", 0), 2, "dao_stele_karma_boons increments to 2")
	assert_near(c.tam_ma, 8.0, 1e-4, "repeatable -6 tam_ma still applies (14 -> 8)")
	var sh_after2: StatSheet = StatSheet.build(c, gd, db, null)
	assert_near(sh_after2.effective("dao_tam", c), sh_after1.effective("dao_tam", c), 1e-4, "second firing grants 0 extra dao_tam")
	assert_near(sh_after2.effective("khi_van", c), sh_after1.effective("khi_van", c), 1e-4, "second firing grants 0 extra khi_van")


# --- 6. Council P1-9: Post-seclusion emergence, 3× realm pulses & secondary story triggers -------

func test_post_seclusion_emergence_realm_pulse_weighting_and_secondary_story_triggers() -> void:
	var w: Dictionary = _mini_world_capstones(2, 5057)
	var gd: GameData = w.gd
	var eng: _EventEngine = w.eng
	var c: Character = w.c

	# 6a. Post-seclusion emergence: < 12 seasons skips, >= 12 fires 1 beat, immediate repeat skips on cooldown
	var r_short: Dictionary = eng.trigger_post_seclusion_emergence(c, 8, {"year": 1220, "season": 0, "sheet": w.sheet, "rng": w.rng})
	assert_false(bool(r_short.get("fired", false)), "8-season seclusion is too short for emergence beat")
	assert_eq(str(r_short.get("skipped", "")), "too_short")

	var r_long: Dictionary = eng.trigger_post_seclusion_emergence(c, 12, {"year": 1220, "season": 0, "sheet": w.sheet, "rng": w.rng})
	assert_true(bool(r_long.get("ok", false)) and bool(r_long.get("fired", false)), "12-season (3y) seclusion fires 1 emergence beat")
	assert_false(Dictionary(r_long.get("event", {})).is_empty(), "emergence beat returns a concrete event")
	assert_true(bool(Dictionary(r_long.get("event", {})).get("post_seclusion_emergence", false)), "event tagged post_seclusion_emergence")

	var r_spam: Dictionary = eng.trigger_post_seclusion_emergence(c, 16, {"year": 1221, "season": 0, "sheet": w.sheet, "rng": w.rng})
	assert_false(bool(r_spam.get("fired", false)), "repeat emergence within cooldown never spams")
	assert_eq(str(r_spam.get("skipped", "")), "cooldown")

	# 6b. 3× realm-matched pulse weighting
	var generic_tpl := {"id": "t_gen", "requires_realm_min": 0, "conditions": {}}
	var tc_tpl := {"id": "t_tc", "requires_realm_min": 1, "conditions": {}}
	var kd_cond_tpl := {"id": "t_kd", "conditions": {"type": "realm_min", "scope": "root", "value": "ket_dan"}}
	assert_near(eng.pulse_realm_weight_multiplier(generic_tpl, 0), 1.0, 1e-6, "LK generic = 1×")
	assert_near(eng.pulse_realm_weight_multiplier(generic_tpl, 2), 1.0, 1e-6, "KD generic = 1×")
	assert_near(eng.pulse_realm_weight_multiplier(tc_tpl, 1), 3.0, 1e-6, "TC realm-matched = 3×")
	assert_near(eng.pulse_realm_weight_multiplier(kd_cond_tpl, 2), 3.0, 1e-6, "KD cond realm-matched = 3×")
	assert_near(eng.pulse_realm_weight_multiplier(kd_cond_tpl, 4), 3.0, 1e-6, "HT realm-specific = 3×")

	# 6c. Secondary non-travel triggers on >= 25 stories & live breakthrough story firing
	var sec_story_count: int = 0
	for raw_st in Array(gd.file("events_stories").get("stories", [])):
		if not (raw_st is Dictionary):
			continue
		var shks: Variant = Dictionary((raw_st as Dictionary).get("start", {})).get("secondary_hooks", null)
		if shks is Array and not (shks as Array).is_empty():
			sec_story_count += 1
	assert_true(sec_story_count >= 25, "at least 25 stories have non-travel secondary_hooks (got %d)" % sec_story_count)

	# Verify on_breakthrough starts story_dao_lineage_arms (region continent_id == 3, realm >= 1)
	var w2: Dictionary = _mini_world_capstones(2, 5058)
	var bt_res: Dictionary = w2.eng.raise_hook(
		"on_breakthrough", w2.c, w2.sheet, w2.rng, {"year": 1225, "season": 1}
	)
	assert_true(bool(bt_res.get("ok", false)), "on_breakthrough fires cleanly")
	assert_eq(
		str(bt_res.get("story_started", "")),
		"story_dao_lineage_arms",
		"secondary hook on_breakthrough starts story_dao_lineage_arms without requiring travel"
	)
