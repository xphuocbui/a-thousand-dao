extends DaoTestSuite
## Unit coverage for Narrator (prompt assembly, template fallback when LLM is disabled/unavailable,
## stray_numbers faithfulness check) and EventValidator text formatting & clamping.


class _MockHttp:
	extends RefCounted
	var status: int = HTTPClient.STATUS_DISCONNECTED
	var code: int = 200
	var response_text: String = ""
	var sent_body: String = ""
	var sent_path: String = ""
	var _body_sent: bool = false

	func _init(p_code: int = 200, p_response: String = "") -> void:
		code = p_code
		response_text = p_response

	func connect_to_host(_host: String, _port: int, _tls: Variant = null) -> int:
		status = HTTPClient.STATUS_CONNECTED
		return OK

	func poll() -> int:
		return OK

	func get_status() -> int:
		return status

	func request(_method: int, path: String, _headers: PackedStringArray, body: String) -> int:
		sent_path = path
		sent_body = body
		status = HTTPClient.STATUS_BODY
		_body_sent = false
		return OK

	func has_response() -> bool:
		return true

	func get_response_code() -> int:
		return code

	func read_response_body_chunk() -> PackedByteArray:
		if _body_sent:
			status = HTTPClient.STATUS_DISCONNECTED
			return PackedByteArray()
		_body_sent = true
		status = HTTPClient.STATUS_DISCONNECTED
		return response_text.to_utf8_buffer()

	func get_response_body_length() -> int:
		return response_text.to_utf8_buffer().size()

	func is_response_chunked() -> bool:
		return false

	func close() -> void:
		status = HTTPClient.STATUS_DISCONNECTED


func _make_fixture() -> Dictionary:
	var gd: GameData = game_data()
	var db := WorldDB.new()
	var place_id: String = db.add("places", {"id": "pl_1", "name": "Thanh Phong Cốc", "type": "valley", "danger": 1, "region_id": "rg_1"})
	db.put("regions", {"id": "rg_1", "name": "Đông Châu"})
	var sect_id: String = db.add("sects", {"id": "s_1", "name": "Thanh Vân Tông", "alignment_name": "Chính Đạo", "members": []})
	var c := TestFixtures.character({"moc": 65.0}, 55, 1, 0)
	c.name = "Lâm Thanh"
	c.location_id = place_id
	c.sect_id = sect_id
	c.id = db.add("people", c.to_dict())
	var npc_id: String = db.add("people", {
		"name": "Trần Mặc",
		"alive": true,
		"is_player": false,
		"realm_index": 1,
		"stage": 1,
		"archetype": "kiem_tu",
		"sect_id": sect_id,
		"location_id": place_id,
		"traits": ["calm"],
		"attitude": 35,
		"age": 42,
	})
	var sheet := StatSheet.build(c, gd, db, TestFixtures.tree())
	var builds := BuildGenerator.new(gd, TestFixtures.tree(), db)
	var templates := EventTemplateSource.new(gd, db, builds)
	var validator := EventValidator.new(gd, db, builds)
	var ctx: Dictionary = EventContext.build(c, gd, db, sheet, 1205, 1, "en")
	return {"gd": gd, "db": db, "player": c, "npc_id": npc_id, "ctx": ctx, "templates": templates, "validator": validator}


func _offline_llm(gd: GameData) -> LlmService:
	var llm := LlmService.new(gd, func(_k): return "", "")
	llm.enabled = false
	llm.client.api_key = ""
	llm.client.base_url = "https://api.deepseek.com"
	return llm


func test_generate_event_falls_back_to_template_when_llm_disabled_or_unavailable() -> void:
	var fx: Dictionary = _make_fixture()
	var gd: GameData = fx.gd
	var llm := _offline_llm(gd)
	var n := Narrator.new(gd, fx.db, llm, fx.templates, fx.validator)

	assert_false(llm.available(), "LLM without key and enabled=false is unavailable")
	var ev: Dictionary = n.generate_event(fx.ctx, rng(101))
	assert_true(bool(ev.get("ok", false)), "template fallback generates a valid event")
	assert_true(str(ev.get("source", "")) != "llm", "source is not llm when disabled")
	assert_eq(str(ev.get("llm_error", "")), "", "disabled LLM records no error")
	assert_eq(int(ev.get("ms", -1)), 0, "template fallback ms is 0")

	# Even when enabled=true, missing API key on remote URL keeps available() == false
	llm.enabled = true
	assert_false(llm.available(), "remote endpoint with empty key is unavailable")
	var ev2: Dictionary = n.generate_event(fx.ctx, rng(102))
	assert_true(bool(ev2.get("ok", false)), "unavailable LLM still falls back cleanly")
	assert_true(str(ev2.get("source", "")) != "llm", "unavailable LLM uses template source")


func test_prompt_assembly_and_llm_event_normalization_plus_rejection_fallback() -> void:
	var fx: Dictionary = _make_fixture()
	var gd: GameData = fx.gd
	var llm := _offline_llm(gd)
	llm.enabled = true
	llm.language = "en"
	llm.client.api_key = "test-key"

	var valid_ev := {
		"title": "  Jade Spring Encounter  ",
		"text": "You find a quiet spirit spring near Thanh Phong Cốc.",
		"npc": {"existing_id": fx.npc_id},
		"choices": [
			{"label": "Meditate", "check": {"type": "none"}, "success": {"text": "Calm qi flows.", "effects": [{"type": "tu_vi", "amount": 5}]}},
			{"label": "Move on", "check": {"type": "none"}, "success": {"text": "You depart.", "effects": []}},
		],
	}
	var payload := {"choices": [{"message": {"content": JSON.stringify(valid_ev)}}]}
	var mock := _MockHttp.new(200, JSON.stringify(payload))
	llm.client.http_factory = func(): return mock
	var n := Narrator.new(gd, fx.db, llm, fx.templates, fx.validator)

	var res: Dictionary = n.generate_event(fx.ctx, rng(7))
	assert_true(bool(res.get("ok", false)), "valid LLM event passes validator")
	assert_eq(str(res.get("source", "")), "llm", "LLM source returned when valid")
	assert_eq(str(res.event.get("title", "")), "Jade Spring Encounter", "EventValidator trims LLM title")
	assert_eq(str(res.event.get("npc_id", "")), fx.npc_id, "EventValidator binds existing_id")

	# Inspect exact prompt assembly passed to HTTP client
	var req_dict: Variant = JSON.parse_string(mock.sent_body)
	assert_true(req_dict is Dictionary, "sent request body is valid JSON")
	var msgs: Array = Array((req_dict as Dictionary).get("messages", []))
	assert_eq(msgs.size(), 2, "system + user messages assembled")
	var sys_msg: String = str((msgs[0] as Dictionary).get("content", ""))
	var usr_msg: String = str((msgs[1] as Dictionary).get("content", ""))
	assert_false(sys_msg.contains("{language}"), "event_system prompt substitutes {language}")
	assert_true(sys_msg.contains("English"), "English language name substituted in event_system prompt")
	var usr_json: Variant = JSON.parse_string(usr_msg)
	assert_true(usr_json is Dictionary, "user payload is JSON from EventContext.for_prompt")
	for expected_key in ["year", "player", "place", "sect", "people_here", "budget"]:
		assert_true((usr_json as Dictionary).has(expected_key), "for_prompt includes %s" % expected_key)

	# Invalid LLM payload (missing choices) falls back to template and surfaces llm_error
	var bad_payload := {"choices": [{"message": {"content": "{\"title\":\"Only Title\",\"text\":\"No choices\",\"choices\":[]}"}}]}
	var mock_bad := _MockHttp.new(200, JSON.stringify(bad_payload))
	llm.client.http_factory = func(): return mock_bad
	var fallback_res: Dictionary = n.generate_event(fx.ctx, rng(8))
	assert_true(bool(fallback_res.get("ok", false)), "rejected LLM event falls back to template")
	assert_true(str(fallback_res.get("source", "")) != "llm", "fallback does not report llm source")
	assert_true(str(fallback_res.get("llm_error", "")).contains("LLM event rejected"), "llm_error records rejection reason")


func test_narrate_talk_and_epitaph_prompts_stray_numbers_and_fallbacks() -> void:
	var fx: Dictionary = _make_fixture()
	var gd: GameData = fx.gd
	var db: WorldDB = fx.db
	var llm := _offline_llm(gd)
	var n := Narrator.new(gd, db, llm, fx.templates, fx.validator)

	var event := {"title": "Herb Grove", "text": "You spot 2 herbs.", "choices": [{"label": "Pick gently"}]}
	var result := {"check_line": "Ngộ tính 55 vs 40 -> success", "outcome_text": "You gather 2 herbs safely.", "lines": ["+2 herbs"]}

	# Disabled LLM narration -> template fallback
	var nr_off: Dictionary = n.narrate(event, 0, result)
	assert_eq(str(nr_off.get("source", "")), "template", "disabled LLM uses template narration")
	assert_eq(str(nr_off.get("text", "")), "You gather 2 herbs safely.", "fallback text equals outcome_text")
	assert_true(bool(nr_off.get("faithful", false)), "template narration is faithful")

	# Stray number invented by LLM -> rejected back to template
	llm.enabled = true
	llm.client.api_key = "test-key"
	var mock_stray := _MockHttp.new(200, JSON.stringify({"choices": [{"message": {"content": "You claim 999 spirit stones and 2 herbs."}}]}))
	llm.client.http_factory = func(): return mock_stray
	var nr_stray: Dictionary = n.narrate(event, 0, result)
	assert_eq(str(nr_stray.get("source", "")), "template", "stray number forces template fallback")
	assert_false(bool(nr_stray.get("faithful", true)), "stray number marks faithful=false")
	assert_eq(Array(nr_stray.get("stray", [])), ["999"], "stray_numbers captures invented 999")

	# Faithful LLM narration -> accepted and prompt includes facts
	var mock_ok := _MockHttp.new(200, JSON.stringify({"choices": [{"message": {"content": "With steady breath you collect the 2 herbs (difficulty 40, Ngộ tính 55)."}}]}))
	llm.client.http_factory = func(): return mock_ok
	var nr_ok: Dictionary = n.narrate(event, 0, result)
	assert_eq(str(nr_ok.get("source", "")), "llm", "faithful narration uses LLM output")
	assert_true(bool(nr_ok.get("faithful", false)), "faithful=true when all numbers come from facts")
	assert_true(llm.last_request.contains("Event: Herb Grove"), "narrate prompt contains event facts")

	# Talk: LLM rumor_entity_id stripped when unknown, valid when in WorldDB; template fallback branches by attitude
	var npc_rec: Dictionary = db.get_record("people", fx.npc_id)
	db.log_event(1204, 2, "rumor", "A vein opened near the valley.", [fx.npc_id], [], [])
	var mock_talk := _MockHttp.new(200, JSON.stringify({"choices": [{"message": {"content": JSON.stringify({
		"reply": "Welcome, fellow daoist.", "rumor_entity_id": "nonexistent_entity", "attitude_change": 99
	})}}]}))
	llm.client.http_factory = func(): return mock_talk
	var tk_llm: Dictionary = n.talk(npc_rec, fx.ctx, "Greetings", rng(3))
	assert_eq(str(tk_llm.get("source", "")), "llm", "talk uses LLM reply")
	assert_eq(str(tk_llm.get("rumor_id", "")), "", "unknown rumor_entity_id is stripped")
	assert_eq(int(tk_llm.get("attitude_change", 0)), 10, "attitude_change clamped to +10")

	llm.enabled = false
	var tk_tpl: Dictionary = n.talk(npc_rec, fx.ctx, "Greetings", rng(4))
	assert_eq(str(tk_tpl.get("source", "")), "template", "disabled LLM falls back to template talk")
	assert_true(str(tk_tpl.get("reply", "")).contains("Trần Mặc"), "friendly template greeting addresses NPC")
	assert_true(str(tk_tpl.get("rumor_id", "")) != "", "friendly talk shares logged rumor id")

	npc_rec["attitude"] = -40
	var tk_hostile: Dictionary = n.talk(npc_rec, fx.ctx, "Greetings", rng(5))
	assert_eq(int(tk_hostile.get("attitude_change", -1)), 0, "hostile template talk gives 0 attitude change")
	assert_eq(str(tk_hostile.get("rumor_id", "")), "", "hostile NPC shares no rumor")

	var ep_tpl: Dictionary = n.epitaph("Lâm Thanh lived 42 years.")
	assert_eq(str(ep_tpl.get("source", "")), "template", "disabled LLM uses template epitaph")
	assert_eq(str(ep_tpl.get("text", "")), "Lâm Thanh lived 42 years.", "template epitaph returns facts")


func test_event_validator_text_formatting_and_free_exit_guard() -> void:
	var fx: Dictionary = _make_fixture()
	var gd: GameData = fx.gd
	var cfg: Dictionary = gd.budgets()
	var max_title: int = int(cfg.max_title_chars)
	var max_text: int = int(cfg.max_text_chars)

	assert_eq(EventValidator.clamp_text("   hello world   ", 5), "hello", "clamp_text trims then truncates")
	assert_eq(EventValidator.clamp_text(null, 10), "", "clamp_text handles null safely")

	var long_title: String = "  " + "T".repeat(max_title + 20) + "  "
	var long_body: String = "  " + "B".repeat(max_text + 40) + "  "
	var raw := {
		"title": long_title,
		"text": long_body,
		"log": "  " + "L".repeat(max_text + 10),
		"choices": [
			{
				"label": "  Pay fee  ",
				"always": [{"type": "linh_thach", "amount": -10}],
				"success": {"text": "  " + "S".repeat(max_text + 15), "effects": []},
			},
			{
				"label": "  Pay double  ",
				"always": [{"type": "linh_thach", "amount": -20}],
				"success": {"text": "  Paid double.  ", "effects": []},
			},
		],
	}
	var validator: EventValidator = fx.validator
	var res: Dictionary = validator.normalize(raw, fx.ctx, rng(12), "test")
	assert_true(bool(res.get("ok", false)), "normalize succeeds")
	var ev: Dictionary = res.event
	assert_eq(str(ev.title).length(), max_title, "title clamped to max_title_chars")
	assert_eq(str(ev.text).length(), max_text, "text clamped to max_text_chars")
	assert_eq(str(ev.log).length(), max_text, "log clamped to max_text_chars")
	assert_eq(str(ev.choices[0].label), "Pay fee", "choice label trimmed")
	assert_eq(str(ev.choices[0].success.text).length(), max_text, "outcome text clamped to max_text_chars")
	assert_eq(ev.choices.size(), 3, "free_exit_choice appended when all choices cost linh_thach")
	assert_true(Array(res.warnings).any(func(w): return str(w).contains("free exit")), "warning notes added free exit")

	var empty_title: Dictionary = validator.normalize({"title": "   ", "text": "Body", "choices": [{"label": "A"}, {"label": "B"}]}, fx.ctx, rng(13), "test")
	assert_false(bool(empty_title.get("ok", true)), "whitespace-only title rejected after formatting")
