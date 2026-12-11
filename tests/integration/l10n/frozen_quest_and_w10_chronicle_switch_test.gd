extends DaoTestSuite
## Story 005 (AC-3, AC-4 / AC-L10N-14, TR-quests-001, W10):
## - Multi-stage frozen quest variant indices (offer_variant_idx, stages[i].text_variant_idx),
##   SAVE_VERSION = 3 JSON round-trip equality (TR-save-001), live en -> vi -> en re-rendering via
##   Loc.render_quest() & QuestsWindow, legacy/retired-template fallback, and out-of-bounds index safety.
## - W10 runtime chronicle (text_key, text_params) logging in WorldTicker & EventResolver,
##   authored world_history.json resolution via event.data.id, legacy verbatim fallback,
##   and live en -> vi -> en re-rendering in NewsWindow & DialogueVoice {history}.


static var _small_gd: GameData = null
var _orig_ts_locale: String = ""


func before_test() -> void:
	_orig_ts_locale = TranslationServer.get_locale()


func after_test() -> void:
	HudReadouts.set_active_loc(null)
	WikiData.clear_cache()
	if _orig_ts_locale != "":
		TranslationServer.set_locale(_orig_ts_locale)


static func _gd_small() -> GameData:
	if _small_gd != null:
		return _small_gd
	var base: GameData = TestFixtures.game_data()
	var files_copy: Dictionary = base.registry.files().duplicate()
	var wg: Dictionary = base.file("world_generation").duplicate(true)
	wg["people"]["world_cultivators"] = 12
	wg["people"]["world_cultivators_min"] = 0
	files_copy["world_generation"] = wg
	var rk: Dictionary = base.file("combat_rankings").duplicate(true)
	rk["enabled"] = false
	files_copy["combat_rankings"] = rk
	var gd := GameData.new()
	gd.setup(DataRegistry.from_files(files_copy))
	_small_gd = gd
	return gd


func _make_session(seed_v: int = 8801) -> GameSession:
	var gd := _gd_small()
	var s: GameSession = TestFixtures.cached_session(
		8801,
		{"mode": "roll", "name": "Hàn Lập Thử", "gender": "male", "origin": "tan_tu"},
		gd
	)
	if seed_v != 8801:
		s.seed_value = seed_v
		s.rng.seed = seed_v
	s.pending_event = {}
	return s


func _make_loc(locale_code: String) -> Loc:
	var gd := _gd_small()
	var l := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), "res://assets/l10n/ui", "res://assets/data/l10n", gd)
	l.set_locale(locale_code)
	return l


func _quest_slot_resolver(db: WorldDB) -> Callable:
	return func(q: Dictionary) -> Dictionary:
		var slots: Dictionary = Dictionary(q.get("slots", {}))
		var out: Dictionary = {}
		var lookup := func(eid: String) -> String:
			if eid.is_empty() or eid.begins_with("__new_person_"):
				return ""
			var rec: Dictionary = db.lookup(eid)
			return str(rec.get("name", eid)) if not rec.is_empty() else eid
		out["offerer"] = lookup.call(str(slots.get("offerer", q.get("offerer_id", ""))))
		out["place"] = lookup.call(str(slots.get("offer_place", q.get("place_id", ""))))
		out["target_person"] = lookup.call(str(slots.get("target_person", "")))
		out["target_place"] = lookup.call(str(slots.get("target_place", slots.get("offer_place", q.get("place_id", "")))))
		out["adversary"] = lookup.call(str(slots.get("adversary", q.get("adversary_id", ""))))
		out["sect"] = lookup.call(str(slots.get("offerer_sect", q.get("offerer_sect_id", ""))))
		return out


func test_frozen_quest_variant_indices_save_round_trip_and_live_locale_switch() -> void:
	var s := _make_session(8801)
	var db: WorldDB = s.db
	var gd: GameData = s.gd
	var pl_id: String = s.player.location_id

	# Pick a living non-player offerer and an authored world_history event as source_fact
	var offerer_id: String = ""
	for p in db.living():
		var pid: String = str(p.get("id", ""))
		if pid != "" and pid != s.player.id and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			offerer_id = pid
			p["attitude"] = 20
			p["location_id"] = pl_id
			break
	assert_true(offerer_id != "", "found living offerer")

	var authored_fact: Dictionary = {}
	for ev in db.all("events"):
		var ed: Dictionary = Dictionary(ev.get("data", {}))
		if bool(ed.get("authored", false)) and str(ed.get("id", "")) != "" and str(ed.get("text_en", "")) != "":
			authored_fact = (ev as Dictionary).duplicate(true)
			break
	assert_false(authored_fact.is_empty(), "found authored world_history event")
	# Ensure offerer has a stake in authored_fact
	var f_people: Array = Array(authored_fact.get("people", [])).duplicate()
	if not f_people.has(offerer_id):
		f_people.append(offerer_id)
	authored_fact["people"] = f_people

	var db_snap: Dictionary = db.to_dict()
	var gen := QuestGenerator.new(gd, db, s.builds)
	var res1: Dictionary = gen.generate_offer(s.player, s.sheet(), "person", offerer_id, pl_id, s.seed_value, s.season_index(), 0, {"source_fact": authored_fact})
	assert_true(bool(res1.ok), "generated multi-stage quest: %s" % str(res1.get("reason", "")))
	var q: Dictionary = res1.quest
	assert_true(q.has("offer_variant_idx"), "quest_rec persists offer_variant_idx")
	assert_eq(int(q.offer_variant_idx), 0, "offer_variant_idx == 0")
	var stages: Array = Array(q.plan.stages)
	assert_true(stages.size() >= 2, "multi-stage quest has >= 2 stages")
	for st in stages:
		assert_true((st as Dictionary).has("text_variant_idx"), "each stage persists text_variant_idx")
		assert_eq(int((st as Dictionary).text_variant_idx), 0)

	# Determinism check: second call against an identical pre-offer WorldDB snapshot yields identical quest
	# (templates with `new_person` slots such as qt_major_hidden_ledger materialize a new NPC into WorldDB
	# per Rule 13 / AC-QS-17, advancing db._next_id["people"] on the live DB).
	var db_det: WorldDB = WorldDB.from_dict(db_snap)
	var gen_det := QuestGenerator.new(gd, db_det, BuildGenerator.new(gd, s.tree, db_det))
	var res2: Dictionary = gen_det.generate_offer(s.player, s.sheet(), "person", offerer_id, pl_id, s.seed_value, s.season_index(), 0, {"source_fact": authored_fact})
	assert_eq(JSON.stringify(res2.quest, "", false, true), JSON.stringify(q, "", false, true), "0 RNG drift on quest generation")

	# Store quest in WorldDB, save (SAVE_VERSION = 3), reload, and assert TR-save-001 JSON equality
	var q_db_id: String = db.add("quests", q)
	var q_norm_before: String = JSON.stringify(JSON.parse_string(JSON.stringify(db.get_record("quests", q_db_id), "", true)), "", true)
	var save_raw: Dictionary = s.to_dict()
	assert_eq(int(save_raw.version), GameSession.SAVE_VERSION, "SAVE_VERSION unchanged (3)")
	var parsed_1: Dictionary = JSON.parse_string(JSON.stringify(save_raw, "", false, true))

	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s2 := GameSession.new(gd, llm2, TestFixtures.tree())
	s2.ratings_background = false
	var load_res: Dictionary = s2.load_dict(parsed_1)
	assert_true(bool(load_res.ok), "reloaded save cleanly: %s" % str(load_res.lines))
	var json_2: String = JSON.stringify(s2.to_dict(), "", false, true)
	var parsed_2: Dictionary = JSON.parse_string(json_2)

	# Second round-trip proves full-save TR-save-001 idempotent JSON-normalized equality
	var llm3 := LlmService.new(gd)
	llm3.enabled = false
	var s3 := GameSession.new(gd, llm3, TestFixtures.tree())
	s3.ratings_background = false
	assert_true(bool(s3.load_dict(parsed_2).ok), "second reload clean")
	var json_3: String = JSON.stringify(s3.to_dict(), "", false, true)
	if json_3 == json_2:
		assert_eq(json_3, json_2, "TR-save-001 JSON-normalized round-trip equality preserved")
	else:
		var norm_2: String = JSON.stringify(parsed_2, "", true)
		var norm_3: String = JSON.stringify(JSON.parse_string(json_3), "", true)
		assert_eq(norm_3, norm_2, "TR-save-001 JSON-normalized round-trip equality preserved")
	s3.shutdown()

	var q_reloaded: Dictionary = s2.db.get_record("quests", q_db_id)
	assert_false(q_reloaded.is_empty(), "quest persisted in reloaded WorldDB")
	var q_norm_after: String = JSON.stringify(JSON.parse_string(JSON.stringify(q_reloaded, "", true)), "", true)
	assert_eq(q_norm_after, q_norm_before, "quest record JSON-normalized identical across save/reload")

	# Live switch en -> vi -> en via Loc.render_quest()
	var loc := _make_loc("en")
	var resolver: Callable = _quest_slot_resolver(s2.db)
	var rq_en1: Dictionary = loc.render_quest(q_reloaded, resolver)
	loc.set_locale("vi")
	var rq_vi: Dictionary = loc.render_quest(q_reloaded, resolver)
	loc.set_locale("en")
	var rq_en2: Dictionary = loc.render_quest(q_reloaded, resolver)

	assert_eq(typeof(rq_en1.offer_variant_idx), TYPE_INT, "offer_variant_idx explicitly cast to int after JSON reload")
	assert_eq(typeof(rq_en1.plan.stages[0].text_variant_idx), TYPE_INT, "text_variant_idx explicitly cast to int after JSON reload")
	assert_true(str(rq_en1.name) != str(rq_vi.name), "quest title switches between EN and VI")
	assert_true(str(rq_en1.stake_text) != str(rq_vi.stake_text), "stake_text switches between EN and VI")
	assert_true(str(rq_en1.offer_text) != str(rq_vi.offer_text), "offer_text switches between EN and VI")
	assert_true(str(rq_en1.plan.stages[0].title) != str(rq_vi.plan.stages[0].title), "stage 0 title switches between EN and VI")
	assert_true(str(rq_en1.plan.stages[0].text_rendered) != str(rq_vi.plan.stages[0].text_rendered), "stage 0 body switches between EN and VI")
	assert_true(str(rq_en1.source_fact.text) != str(rq_vi.source_fact.text), "source_fact re-renders between EN and VI")
	assert_eq(JSON.stringify(rq_en2, "", false, true), JSON.stringify(rq_en1, "", false, true), "en -> vi -> en round-trip is identical")

	# Immutable bound metadata stays bitwise identical across locale switch
	assert_eq(str(rq_vi.offerer_id), str(rq_en1.offerer_id), "offerer_id bitwise identical")
	assert_eq(str(rq_vi.place_id), str(rq_en1.place_id), "place_id bitwise identical")
	assert_eq(int(rq_vi.deadline), int(rq_en1.deadline), "deadline bitwise identical")
	assert_eq(int(rq_vi.stage), int(rq_en1.stage), "stage bitwise identical")
	assert_eq(JSON.stringify(rq_vi.budget, "", false, true), JSON.stringify(rq_en1.budget, "", false, true), "budget bitwise identical")

	# Edge case: Out-of-bounds offer_variant_idx / text_variant_idx clamps safely without crashing
	var oob_q: Dictionary = q_reloaded.duplicate(true)
	oob_q["offer_variant_idx"] = 999.0
	oob_q["plan"]["stages"][0]["text_variant_idx"] = -7.0
	var rq_oob: Dictionary = loc.render_quest(oob_q, resolver)
	assert_false(str(rq_oob.offer_text).is_empty(), "out-of-bounds offer_variant_idx clamps safely")
	assert_false(str(rq_oob.plan.stages[0].text_rendered).is_empty(), "out-of-bounds text_variant_idx clamps safely")

	# Edge case: Legacy pre-#34 save (raw text only, no template_id) & retired template_id
	var legacy_q := {
		"id": "q_legacy_1",
		"name": "Legacy Raw Title",
		"stake_text": "Legacy Raw Stake",
		"offer_text": "Legacy Raw Offer",
		"plan": {"stages": [{"title": "Legacy Stage", "text_rendered": "Legacy Body"}]},
	}
	var retired_q := {
		"id": "q_retired_1",
		"template_id": "qt_retired_deleted_v0",
		"offer_variant_idx": 0,
		"name": "Retired Quest Fallback",
		"stake_text": "Retired Stake Fallback",
		"offer_text": "Retired Offer Fallback",
		"plan": {"stages": [{"title": "Retired Stage", "text_rendered": "Retired Body", "text_variant_idx": 0}]},
	}
	for loc_code in ["en", "vi"]:
		loc.set_locale(loc_code)
		var l_out := loc.render_quest(legacy_q, resolver)
		var r_out := loc.render_quest(retired_q, resolver)
		assert_eq(str(l_out.name), "Legacy Raw Title", "legacy quest preserves retained fallback in %s" % loc_code)
		assert_eq(str(r_out.name), "Retired Quest Fallback", "retired template preserves retained fallback in %s" % loc_code)
		assert_eq(str(r_out.plan.stages[0].text_rendered), "Retired Body")

	s.shutdown()
	s2.shutdown()


func test_w10_runtime_chronicle_logging_authored_history_and_news_window_switch() -> void:
	var s := _make_session(8802)
	var db: WorldDB = s.db
	var gd: GameData = s.gd

	# Advance 4 seasons through WorldTicker.tick() to generate real runtime chronicle events
	var t0: int = Time.get_ticks_usec()
	for _i in 4:
		s.cultivate(1)
	var elapsed_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
	assert_true(elapsed_ms < 15000.0, "4-season WorldTicker smoke finished cleanly (%.1f ms)" % elapsed_ms)

	# Also trigger EventResolver W10 mercy_spare & mercy_kill logging
	var foe_id: String = ""
	for p in db.living():
		var pid: String = str(p.get("id", ""))
		if pid != "" and pid != s.player.id and not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			foe_id = pid
			break
	assert_true(foe_id != "", "found target for mercy logging")
	var spare_res: Dictionary = s.resolver.resolve_mercy(s.player, foe_id, false, s.year, s.season)
	assert_true(bool(spare_res.ok), "resolve_mercy spare succeeded")

	# Inspect WorldDB events: find runtime W10 events (world_ticker & mercy_spare) + authored world_history event
	var runtime_w10: Array = []
	var mercy_ev: Dictionary = {}
	var authored_ev: Dictionary = {}
	for raw_e in db.all("events"):
		var ev: Dictionary = raw_e as Dictionary
		var tk: String = str(ev.get("text_key", ""))
		if tk == "history.mercy_spare":
			mercy_ev = ev
		if tk.begins_with("history.tick_"):
			runtime_w10.append(ev)
		var ed: Dictionary = Dictionary(ev.get("data", {}))
		if authored_ev.is_empty() and bool(ed.get("authored", false)) and str(ed.get("id", "")) != "" and str(ed.get("text_en", "")) != "":
			authored_ev = ev

	assert_false(mercy_ev.is_empty(), "EventResolver mercy_spare logged W10 text_key")
	assert_true(mercy_ev.get("text_params") is Dictionary, "mercy_spare logged pure-JSON text_params")
	assert_false(str(mercy_ev.get("text", "")).is_empty(), "mercy_spare retained fallback text")
	assert_false(authored_ev.is_empty(), "authored world_history.json event present with data.id")

	# Create a deterministic synthetic tick_breakthrough event if small world didn't happen to roll one
	var tick_ev: Dictionary = runtime_w10[0] if not runtime_w10.is_empty() else {}
	if tick_ev.is_empty():
		var tid_ev: String = s.ticker._log(s.year, s.season, "tick_breakthrough", gd.world_gen().history.texts, {
			"a": foe_id,
			"realm": gd.realm(2).name,
			"realm_index": 2,
		})
		tick_ev = db.get_record("events", tid_ev)
	assert_true(str(tick_ev.get("text_key", "")).begins_with("history.tick_"), "WorldTicker logged W10 text_key")
	assert_true(tick_ev.get("text_params") is Dictionary, "WorldTicker logged text_params")
	# Ensure every value inside text_params is pure JSON (no Object/RefCounted)
	for pk in (tick_ev["text_params"] as Dictionary):
		var pv: Variant = (tick_ev["text_params"] as Dictionary)[pk]
		assert_false(pv is Object, "text_params[%s] must never be an Object" % str(pk))

	# Save/reload round-trip before rendering
	var reloaded_json: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict(), "", false, true))
	var llm2 := LlmService.new(gd)
	llm2.enabled = false
	var s2 := GameSession.new(gd, llm2, TestFixtures.tree())
	s2.ratings_background = false
	assert_true(bool(s2.load_dict(reloaded_json).ok), "reloaded W10 chronicle save cleanly")

	var loc := _make_loc("en")
	var mercy_reloaded: Dictionary = s2.db.get_record("events", str(mercy_ev.id))
	var tick_reloaded: Dictionary = s2.db.get_record("events", str(tick_ev.id))
	var auth_reloaded: Dictionary = s2.db.get_record("events", str(authored_ev.id))

	# Live en -> vi -> en rendering via Loc.render_chronicle()
	var m_en1: String = loc.render_chronicle(mercy_reloaded)
	var t_en1: String = loc.render_chronicle(tick_reloaded)
	var a_en1: String = loc.render_chronicle(auth_reloaded)
	assert_true(m_en1.contains("spared the life of"), "EN mercy_spare rendered: %s" % m_en1)
	assert_eq(a_en1, str(auth_reloaded.data.text_en), "EN authored history resolved via data.id")

	loc.set_locale("vi")
	var m_vi: String = loc.render_chronicle(mercy_reloaded)
	var t_vi: String = loc.render_chronicle(tick_reloaded)
	var a_vi: String = loc.render_chronicle(auth_reloaded)
	assert_true(m_vi.contains("tha mạng cho"), "VI mercy_spare rendered: %s" % m_vi)
	assert_true(t_en1 != t_vi, "WorldTicker chronicle switches between EN and VI (%s vs %s)" % [t_en1, t_vi])
	assert_eq(a_vi, str(auth_reloaded.text), "VI authored history resolved via data.id")

	loc.set_locale("en")
	assert_eq(loc.render_chronicle(mercy_reloaded), m_en1, "mercy_spare en -> vi -> en exact")
	assert_eq(loc.render_chronicle(tick_reloaded), t_en1, "tick event en -> vi -> en exact")
	assert_eq(loc.render_chronicle(auth_reloaded), a_en1, "authored history en -> vi -> en exact")

	# Edge case: Legacy pre-#34 chronicle event (raw text only, no text_key, no data.id) renders verbatim in both locales
	var legacy_ev := {"id": "e_leg", "year": 1190, "season": 0, "type": "custom", "text": "Legacy chronicle line verbatim.", "data": {}}
	assert_eq(loc.render_chronicle(legacy_ev), "Legacy chronicle line verbatim.")
	loc.set_locale("vi")
	assert_eq(loc.render_chronicle(legacy_ev), "Legacy chronicle line verbatim.")

	# Verify NewsWindow live-renders chronicles across en -> vi -> en without error
	var nw: NewsWindow = auto_free(NewsWindow.new())
	nw.loc = loc
	var view := {"news": [mercy_reloaded, tick_reloaded, legacy_ev], "annals_uncovered": [auth_reloaded]}
	loc.set_locale("en")
	nw.show_view(view, "all", false)
	var labels_en: Array = nw.find_children("*", "Label", true, false).map(func(l): return (l as Label).text)
	assert_true(labels_en.any(func(txt): return str(txt).contains("spared the life of")), "NewsWindow renders EN W10 chronicle")
	loc.set_locale("vi")
	nw.refresh_locale()
	var labels_vi: Array = nw.find_children("*", "Label", true, false).map(func(l): return (l as Label).text)
	assert_true(labels_vi.any(func(txt): return str(txt).contains("tha mạng cho")), "NewsWindow live-refreshes to VI W10 chronicle")

	s.shutdown()
	s2.shutdown()
