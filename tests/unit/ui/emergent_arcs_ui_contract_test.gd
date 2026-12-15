extends DaoTestSuite
## Dedicated Phase 4 Emergent Arcs UI Contract Suite (`#99 P2-2`, `#100 P1-3`, `#115`):
## 1. `WorldLegendsWindow` Tab 5 Live Dramas (Observer Mode): Stage-3 `climax_imminent` badge
##    (`climax_imminent == (stage == 3)`), 1-line ellipsis `latest_headline` label, active
##    `[Watching Arc]` brass styling & toggle emission, `32 px` `[Why did this happen?]` button
##    for live `cause_ref` in `db.events`, and clean hiding for `"bootstrap_y1200"` or pruned IDs.
## 2. `WorldLegendsWindow` Mortal Fog-of-War: veiled count (`ui.arcs.veiled_count`, never
##    `"0 Active Dramas"`) + hidden pagination footer (`Page 0 of 0`) when 0 rows visible;
##    partial-visibility arc redacting unseen co-lead AND redacting `cause_ref` / `last_event_id`
##    when the linked event references the unseen co-lead.
## 3. `ObserverWatchlistPopover` `TAB_ARCS`: watched drama cards pinned first with `latest_headline`,
##    active `[Watching Arc]` toggle, and compact `32x32` `[Locate]` button emitting
##    `entity_selected("place", place_id)`.
## 4. `ADR-0017` UI Boundary Guard: `src/ui/windows/god_mode_drawer.gd` has zero `god_mode_ops` /
##    `GodModeOps` references.


func _make_detached_observer_session() -> GameSession:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	s.db = WorldDB.new()
	s.player = null
	s.year = 1205
	s.season = 1
	s.playthrough_status = GameSession.STATUS_OBSERVER
	s.db.put("world", {
		"id": GameSession.OBSERVER_STATE_RECORD_ID,
		"session_mode": GameSession.MODE_OBSERVER_READONLY,
		"detached_origin": "start",
		"sandbox_latched": false,
		"rating_cursor": {
			"observer_rating_anchor": s.season_index(),
			"planned_season": -1,
			"pending_season": -1,
			"applied_season": -1,
		},
		"watchlist_npcs": [],
		"watchlist_sects": [],
		"watchlist_arcs": [],
		"memorials": [],
		"spotlight_npcs": [],
		"replay_descriptors": [],
		"pinned_replays": [],
		"intervention_log": [],
		"intervention_count": 0,
		"divine_checkpoints": [],
	})
	return s


func _make_minimal_mortal_session() -> GameSession:
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	s.db = WorldDB.new()
	s.year = 1205
	s.season = 1
	s.playthrough_status = "active"
	var p := TestFixtures.character({"moc": 65}, 55, 1, 0)
	p.id = "p_mortal_hero"
	p.name = "Lý Phàm Nhân"
	p.is_player = true
	p.location_id = "l_mortal_town"
	p.home_id = "l_mortal_town"
	s.player = p
	s.db.put("places", {"id": "l_mortal_town", "name": "Thanh Khê Trấn", "kind": "town"})
	s.db.put("places", {"id": "l_distant_peak", "name": "Huyền Đỉnh Phong", "kind": "mountain"})
	s.db.put("people", p.to_dict())
	return s


static func _put_person(db: WorldDB, pid: String, pname: String, extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": pname,
		"alive": true,
		"is_player": false,
		"is_beast": false,
		"realm_index": 2,
		"stage": 1,
		"age": 72.0,
		"born_year": 1133,
		"sect_id": "",
		"sect_rank": "",
		"location_id": "l_jade_peak",
		"home_id": "l_jade_peak",
		"attitude": 0,
	}
	rec.merge(extra, true)
	db.put("people", rec)
	return rec


static func _collect_all_text(root: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	if root == null or not is_instance_valid(root):
		return ""
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_back() as Node
		if cur is Label:
			var lt: String = (cur as Label).text
			if lt != "":
				parts.append(lt)
		elif cur is Button:
			var bt: String = (cur as Button).text
			if bt != "":
				parts.append(bt)
		elif cur is LinkButton:
			var lbt: String = (cur as LinkButton).text
			if lbt != "":
				parts.append(lbt)
		elif cur is RichTextLabel:
			var rt: String = (cur as RichTextLabel).get_parsed_text()
			if rt == "":
				rt = (cur as RichTextLabel).text
			if rt != "":
				parts.append(rt)
		for child in cur.get_children():
			stack.append(child)
	return "\n".join(parts)


# ---------------------------------------------------------------------------
# 1. WorldLegendsWindow Tab 5 Live Dramas (Observer Mode)
# ---------------------------------------------------------------------------


func test_world_legends_tab5_observer_climax_headline_watch_brass_and_cause_ref() -> void:
	var loc: Loc = TestFixtures.shared_loc("en")
	var s: GameSession = _make_detached_observer_session()
	var db: WorldDB = s.db

	db.put("places", {"id": "l_jade_peak", "name": "Ngọc Đỉnh Phong", "kind": "mountain"})
	db.put("places", {"id": "l_mist_valley", "name": "Vân Vụ Cốc", "kind": "valley"})
	_put_person(db, "p_lead_a", "Lâm Kiếm Phong", {"location_id": "l_jade_peak"})
	_put_person(db, "p_lead_b", "Triệu Huyết Nha", {"location_id": "l_jade_peak"})
	_put_person(db, "p_lead_c", "Tô Thanh Hà", {"location_id": "l_mist_valley"})
	_put_person(db, "p_lead_d", "Hàn Mặc", {"location_id": "l_mist_valley"})

	# Only ev_live_cause exists in db.events; bootstrap_y1200 and ev_pruned_missing do NOT.
	db.put("events", {
		"id": "ev_live_cause",
		"year": 1204,
		"season": 3,
		"type": "tick_duel_kill",
		"text": "Triệu Huyết Nha slain an elder of Lâm Kiếm Phong's lineage at Ngọc Đỉnh Phong.",
		"people": ["p_lead_a", "p_lead_b"],
		"places": ["l_jade_peak"],
		"data": {"a": "p_lead_b", "b": "p_lead_a", "place": "l_jade_peak"},
	})

	db.put("world", {
		"id": "w_npc_arcs",
		"active": [
			{
				"arc_id": "arc_stage3_live",
				"family": "blood_vendetta",
				"variant_id": "blood_vendetta_v1",
				"stage": 3,
				"state": "STAGE_ACTIVE",
				"place_id": "l_jade_peak",
				"seeded_season": 4816,
				"stage_entered_season": 4820,
				"cause_ref": "ev_live_cause",
				"last_event_id": "ev_live_cause",
				"roles": {"lead_a": "p_lead_a", "lead_b": "p_lead_b"},
			},
			{
				"arc_id": "arc_stage2_bootstrap",
				"family": "prodigy_rivalry",
				"variant_id": "prodigy_rivalry_v1",
				"stage": 2,
				"state": "STAGE_ACTIVE",
				"place_id": "l_mist_valley",
				"seeded_season": 4800,
				"stage_entered_season": 4818,
				"cause_ref": "bootstrap_y1200",
				"last_event_id": "",
				"roles": {"lead_a": "p_lead_c", "lead_b": "p_lead_d"},
			},
			{
				"arc_id": "arc_stage4_pruned",
				"family": "relic_scramble",
				"variant_id": "relic_scramble_v1",
				"stage": 4,
				"state": "STAGE_ACTIVE",
				"place_id": "l_mist_valley",
				"seeded_season": 4810,
				"stage_entered_season": 4821,
				"cause_ref": "ev_pruned_missing_999",
				"last_event_id": "ev_pruned_missing_999",
				"roles": {"lead_a": "p_lead_c", "lead_b": "p_lead_d"},
			},
		],
	})
	assert_ok(s.observer_set_watch("arc", "arc_stage3_live", true, 2), "watch arc_stage3_live")
	s.state_revision += 1

	# Verify GameQuery.active_arcs() contract first:
	# - climax_imminent == (stage == 3) strictly (true for stage 3, false for stage 2 and stage 4)
	# - cause_ref kept for live event in db.events, stripped to "" for bootstrap_y1200 and pruned IDs
	var dto: Dictionary = GameQuery.active_arcs(s, {"loc": loc})
	assert_true(bool(dto.get("ok", false)), "GameQuery.active_arcs() ok == true")
	assert_true(bool(dto.get("is_observer", false)), "Observer Mode DTO reports is_observer == true")
	assert_false(bool(dto.get("mortal_fog", true)), "Observer Mode DTO reports mortal_fog == false")

	var rows_by_id: Dictionary = {}
	for raw_r in Array(dto.get("rows", [])):
		var r: Dictionary = raw_r as Dictionary
		rows_by_id[str(r.get("arc_id", ""))] = r
	assert_eq(rows_by_id.size(), 3, "all 3 active arcs returned in Observer Mode")

	var r3: Dictionary = rows_by_id["arc_stage3_live"] as Dictionary
	var r2: Dictionary = rows_by_id["arc_stage2_bootstrap"] as Dictionary
	var r4: Dictionary = rows_by_id["arc_stage4_pruned"] as Dictionary
	assert_true(bool(r3.get("climax_imminent", false)), "Stage 3 arc has climax_imminent == true")
	assert_false(bool(r2.get("climax_imminent", true)), "Stage 2 arc has climax_imminent == false")
	assert_false(bool(r4.get("climax_imminent", true)), "Stage 4 arc has climax_imminent == false (strictly stage == 3)")
	assert_eq(str(r3.get("cause_ref", "")), "ev_live_cause", "live cause_ref preserved in DTO")
	assert_eq(str(r2.get("cause_ref", "X")), "", "bootstrap_y1200 stripped to empty string by GameQuery.active_arcs()")
	assert_eq(str(r4.get("cause_ref", "X")), "", "pruned/missing cause_ref stripped to empty string by GameQuery.active_arcs()")
	assert_true(str(r3.get("latest_headline", "")).strip_edges() != "", "Stage 3 arc resolves non-empty latest_headline")

	# Mount WorldLegendsWindow on Tab 5 ("arcs")
	var win: WorldLegendsWindow = auto_free(WorldLegendsWindow.new())
	win.size = Vector2(960, 640)
	add_child(win)
	win.setup(loc)
	win.open_tab("arcs", s)
	await get_tree().process_frame

	assert_eq(win.active_tab(), "arcs", "WorldLegendsWindow opened on Tab 5 ('arcs')")

	# Stage-3 climax_imminent badge vs Stage-2 regular stage badge
	var pill_s3: Control = win.find_child("ArcStagePill_arc_stage3_live", true, false) as Control
	var pill_s2: Control = win.find_child("ArcStagePill_arc_stage2_bootstrap", true, false) as Control
	var pill_s4: Control = win.find_child("ArcStagePill_arc_stage4_pruned", true, false) as Control
	assert_true(pill_s3 != null and pill_s2 != null and pill_s4 != null, "stage pills rendered for all 3 arcs")
	assert_eq(
		_collect_all_text(pill_s3).strip_edges(),
		loc.t("ui.arcs.climax_imminent"),
		"Stage 3 pill renders localized Climax Imminent badge"
	)
	assert_eq(
		_collect_all_text(pill_s2).strip_edges(),
		loc.t("ui.arcs.stage_badge", {"stage": 2}),
		"Stage 2 pill renders Stage 2/4 badge"
	)
	assert_eq(
		_collect_all_text(pill_s4).strip_edges(),
		loc.t("ui.arcs.stage_badge", {"stage": 4}),
		"Stage 4 pill renders Stage 4/4 badge (not Climax Imminent)"
	)

	# 1-line ellipsis latest_headline label
	var hl_s3: Label = win.find_child("ArcHeadline_arc_stage3_live", true, false) as Label
	assert_true(hl_s3 != null, "1-line ArcHeadline label rendered for arc_stage3_live")
	assert_eq(hl_s3.text, str(r3["latest_headline"]), "ArcHeadline displays DTO latest_headline")
	assert_eq(hl_s3.autowrap_mode, TextServer.AUTOWRAP_OFF, "ArcHeadline is single-line (AUTOWRAP_OFF)")
	assert_true(hl_s3.clip_text, "ArcHeadline enables clip_text")
	assert_eq(
		hl_s3.text_overrun_behavior,
		TextServer.OVERRUN_TRIM_ELLIPSIS,
		"ArcHeadline trims overflow with ellipsis"
	)

	# Active [Watching Arc] brass styling & signal emission vs inactive [Watch Arc]
	var wbtn_watched: Button = win.find_child("BtnLegendsWatchArc_arc_stage3_live", true, false) as Button
	var wbtn_unwatched: Button = win.find_child("BtnLegendsWatchArc_arc_stage2_bootstrap", true, false) as Button
	assert_true(wbtn_watched != null and wbtn_unwatched != null, "watch toggle buttons rendered")
	assert_eq(wbtn_watched.text, loc.t("ui.arcs.unwatch_arc"), "watched arc button displays Watching Arc")
	assert_eq(wbtn_unwatched.text, loc.t("ui.arcs.watch_arc"), "unwatched arc button displays Watch Arc")

	var sb_watched: StyleBoxFlat = wbtn_watched.get_theme_stylebox(&"normal") as StyleBoxFlat
	var sb_unwatched: StyleBoxFlat = wbtn_unwatched.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_true(sb_watched != null and sb_unwatched != null, "watch buttons carry StyleBoxFlat normal overrides")
	assert_eq(sb_watched.border_color, Illustrated.BRASS, "watched [Watching Arc] uses active Illustrated.BRASS border")
	assert_eq(sb_watched.border_width_left, 2, "watched [Watching Arc] uses 2 px active brass rim")
	assert_eq(sb_unwatched.border_width_left, 1, "unwatched [Watch Arc] uses 1 px inactive border")
	assert_true(sb_watched.bg_color != sb_unwatched.bg_color, "active Watching Arc background differs from inactive")

	var watch_emits: Array = []
	win.watch_arc_requested.connect(func(aid: String, w: bool) -> void: watch_emits.append([aid, w]))
	wbtn_watched.pressed.emit()
	wbtn_unwatched.pressed.emit()
	assert_eq(
		watch_emits,
		[["arc_stage3_live", false], ["arc_stage2_bootstrap", true]],
		"clicking Watch/Watching Arc emits watch_arc_requested(arc_id, toggled)"
	)

	# 32 px [Why did this happen?] button present ONLY for live cause_ref, hidden for bootstrap_y1200 & pruned IDs
	var card_s3: Control = win.find_child("ArcCard_arc_stage3_live", true, false) as Control
	var card_s2: Control = win.find_child("ArcCard_arc_stage2_bootstrap", true, false) as Control
	var card_s4: Control = win.find_child("ArcCard_arc_stage4_pruned", true, false) as Control
	assert_true(card_s3 != null and card_s2 != null and card_s4 != null, "all 3 ArcCard panels rendered")

	var why_btn: Button = card_s3.find_child("CauseRefBtn_ev_live_cause", true, false) as Button
	assert_true(why_btn != null, "[Why did this happen?] button renders for live cause_ref in db.events")
	assert_eq(why_btn.text, loc.t("ui.legends.why_happened"), "[Why did this happen?] uses localized copy")
	assert_true(why_btn.custom_minimum_size.y >= 32.0, "[Why did this happen?] meets >= 32 px hit height")
	assert_true(
		card_s2.find_children("CauseRefBtn_*", "Button", true, false).is_empty(),
		"bootstrap_y1200 hides [Why did this happen?] button"
	)
	assert_true(
		card_s4.find_children("CauseRefBtn_*", "Button", true, false).is_empty(),
		"pruned/missing cause_ref hides [Why did this happen?] button"
	)

	# Defensive UI-layer check: even if raw DTO passes cause_ref="bootstrap_y1200", WorldLegendsWindow hides it.
	win.refresh_active_arcs({
		"ok": true,
		"is_observer": true,
		"mortal_fog": false,
		"total": 1,
		"total_all": 1,
		"total_pages": 1,
		"page": 1,
		"watched_count": 0,
		"watched_cap": 16,
		"rows": [
			{
				"arc_id": "arc_direct_boot",
				"family": "blood_vendetta",
				"title": "Bootstrap Test Arc",
				"stage": 1,
				"climax_imminent": false,
				"watched": false,
				"cause_ref": "bootstrap_y1200",
				"participants": [],
			}
		],
	})
	var card_boot: Control = win.find_child("ArcCard_arc_direct_boot", true, false) as Control
	assert_true(card_boot != null, "direct DTO card rendered")
	assert_true(
		card_boot.find_children("CauseRefBtn_*", "Button", true, false).is_empty(),
		"WorldLegendsWindow defensively hides CauseRefBtn when raw DTO has cause_ref='bootstrap_y1200'"
	)


# ---------------------------------------------------------------------------
# 2. WorldLegendsWindow Mortal Fog-of-War (#99 P2-2 + Partial Co-Lead Redaction)
# ---------------------------------------------------------------------------


func test_world_legends_mortal_fog_veiled_empty_hides_pagination_and_redacts_colead_and_events() -> void:
	var loc: Loc = TestFixtures.shared_loc("en")
	var s: GameSession = _make_minimal_mortal_session()
	var db: WorldDB = s.db

	# Case A: Mortal Play with 0 visible arcs (strangers with attitude 0, no rumours) ->
	# shows ui.arcs.veiled_count (NOT "0 Active Dramas") and hides pagination footer ("Page 0 of 0").
	_put_person(db, "p_stranger_1", "Ẩn Tu Một", {"location_id": "l_distant_peak", "attitude": 0})
	_put_person(db, "p_stranger_2", "Ẩn Tu Hai", {"location_id": "l_distant_peak", "attitude": 0})
	db.put("world", {
		"id": "w_npc_arcs",
		"active": [
			{
				"arc_id": "arc_hidden_distant",
				"family": "blood_vendetta",
				"variant_id": "blood_vendetta_v1",
				"stage": 2,
				"state": "STAGE_ACTIVE",
				"place_id": "l_distant_peak",
				"seeded_season": 4815,
				"stage_entered_season": 4819,
				"cause_ref": "",
				"roles": {"lead_a": "p_stranger_1", "lead_b": "p_stranger_2"},
			}
		],
	})
	s.state_revision += 1

	var dto_empty: Dictionary = GameQuery.active_arcs(s, {"loc": loc})
	assert_true(bool(dto_empty.get("mortal_fog", false)), "Mortal Play DTO sets mortal_fog == true")
	assert_false(bool(dto_empty.get("is_observer", true)), "Mortal Play DTO sets is_observer == false")
	assert_eq(int(dto_empty.get("total", -1)), 0, "0 visible arcs under Mortal Fog")
	assert_eq(int(dto_empty.get("total_all", -1)), 0, "total_all == 0 under Mortal Fog")

	var win: WorldLegendsWindow = auto_free(WorldLegendsWindow.new())
	win.size = Vector2(960, 640)
	add_child(win)
	win.setup(loc)
	win.open_tab("arcs", s)
	await get_tree().process_frame

	var count_lbl: Label = win.find_child("ArcActiveCountLabel", true, false) as Label
	var pag_bar: Control = win.find_child("LegendsPaginationBar", true, false) as Control
	var empty_lbl: Label = win.find_child("EmptyLedgerLabel", true, false) as Label
	assert_true(count_lbl != null and pag_bar != null and empty_lbl != null, "fog chrome nodes present")
	assert_eq(
		count_lbl.text,
		loc.t("ui.arcs.veiled_count"),
		"Mortal Fog with 0 rows displays ui.arcs.veiled_count"
	)
	assert_false(
		count_lbl.text.contains("0 Active Dramas"),
		"Mortal Fog with 0 rows NEVER displays '0 Active Dramas'"
	)
	assert_false(pag_bar.visible, "Mortal Fog with 0 rows hides pagination footer (no 'Page 0 of 0')")
	assert_eq(
		empty_lbl.text,
		loc.t("ui.arcs.empty_mortal_fog"),
		"Mortal Fog empty state renders ui.arcs.empty_mortal_fog"
	)

	# Case B: Partial visibility in Mortal Play — visible lead (attitude >= 30) + unseen co-lead (attitude 0).
	# GameQuery.active_arcs() MUST redact unseen co-lead AND redact cause_ref / last_event_id if the
	# linked event references the unseen co-lead, while preserving events that only reference visible actors.
	_put_person(db, "p_vis_friend", "Trần Tri Kỷ", {"location_id": "l_mortal_town", "attitude": 45})
	_put_person(db, "p_secret_foe", "Hắc Ảnh Bí Mật", {"location_id": "l_distant_peak", "attitude": 0})
	db.put("events", {
		"id": "ev_cause_with_secret",
		"year": 1204,
		"season": 2,
		"type": "arc_stage_advance",
		"text": "Trần Tri Kỷ clashed with Hắc Ảnh Bí Mật in secret.",
		"people": ["p_vis_friend", "p_secret_foe"],
		"places": ["l_mortal_town"],
		"data": {"a": "p_vis_friend", "b": "p_secret_foe"},
	})
	db.put("events", {
		"id": "ev_last_with_secret",
		"year": 1205,
		"season": 1,
		"type": "arc_duel",
		"text": "Hắc Ảnh Bí Mật ambushed Trần Tri Kỷ.",
		"people": ["p_vis_friend"],
		"places": ["l_mortal_town"],
		"data": {"lead_b": "p_secret_foe"},
	})
	db.put("events", {
		"id": "ev_cause_visible_only",
		"year": 1204,
		"season": 3,
		"type": "arc_stage_advance",
		"text": "Trần Tri Kỷ swore an oath at Thanh Khê Trấn.",
		"people": ["p_vis_friend"],
		"places": ["l_mortal_town"],
		"data": {"a": "p_vis_friend"},
	})
	db.put("events", {
		"id": "ev_last_visible_only",
		"year": 1205,
		"season": 1,
		"type": "arc_stage_advance",
		"text": "Trần Tri Kỷ gathered allies at Thanh Khê Trấn.",
		"people": ["p_vis_friend"],
		"places": ["l_mortal_town"],
		"data": {"a": "p_vis_friend"},
	})

	db.put("world", {
		"id": "w_npc_arcs",
		"active": [
			{
				"arc_id": "arc_mortal_leak_guard",
				"family": "blood_vendetta",
				"variant_id": "blood_vendetta_v1",
				"stage": 3,
				"state": "STAGE_ACTIVE",
				"place_id": "l_mortal_town",
				"seeded_season": 4816,
				"stage_entered_season": 4820,
				"cause_ref": "ev_cause_with_secret",
				"last_event_id": "ev_last_with_secret",
				"roles": {"lead_a": "p_vis_friend", "lead_b": "p_secret_foe"},
			},
			{
				"arc_id": "arc_mortal_safe_refs",
				"family": "prodigy_rivalry",
				"variant_id": "prodigy_rivalry_v1",
				"stage": 2,
				"state": "STAGE_ACTIVE",
				"place_id": "l_mortal_town",
				"seeded_season": 4817,
				"stage_entered_season": 4819,
				"cause_ref": "ev_cause_visible_only",
				"last_event_id": "ev_last_visible_only",
				"roles": {"lead_a": "p_vis_friend", "lead_b": "p_secret_foe"},
			},
		],
	})
	s.state_revision += 1

	var dto_part: Dictionary = GameQuery.active_arcs(s, {"loc": loc})
	assert_true(bool(dto_part.get("mortal_fog", false)), "mortal_fog == true for partial visibility")
	assert_eq(int(dto_part.get("total", -1)), 2, "both partially-visible arcs are returned")

	var part_by_id: Dictionary = {}
	for raw_pr in Array(dto_part.get("rows", [])):
		var pr: Dictionary = raw_pr as Dictionary
		part_by_id[str(pr.get("arc_id", ""))] = pr

	var row_guard: Dictionary = part_by_id["arc_mortal_leak_guard"] as Dictionary
	var row_safe: Dictionary = part_by_id["arc_mortal_safe_refs"] as Dictionary

	# Unseen co-lead redacted cleanly
	var parts_guard: Array = Array(row_guard.get("participants", []))
	assert_eq(parts_guard.size(), 2, "2 participant slots returned")
	var p0: Dictionary = parts_guard[0] as Dictionary
	var p1: Dictionary = parts_guard[1] as Dictionary
	assert_eq(str(p0.get("id", "")), "p_vis_friend", "visible lead retains real id")
	assert_eq(str(p0.get("name", "")), "Trần Tri Kỷ", "visible lead retains real name")
	assert_eq(str(p1.get("id", "LEAK")), "", "unseen co-lead id is redacted to empty string")
	assert_true(bool(p1.get("redacted", false)), "unseen co-lead marked redacted == true")
	assert_eq(
		str(p1.get("name", "")),
		loc.t("ui.arcs.unknown_cultivator"),
		"unseen co-lead name replaced with ui.arcs.unknown_cultivator"
	)
	assert_false(
		str(row_guard.get("latest_headline", "")).contains("Hắc Ảnh Bí Mật"),
		"latest_headline never leaks unseen co-lead name"
	)

	# Linked events referencing unseen co-lead MUST be redacted; visible-only events preserved
	assert_eq(
		str(row_guard.get("cause_ref", "LEAK")),
		"",
		"cause_ref redacted when linked event references unseen co-lead"
	)
	assert_eq(
		str(row_guard.get("last_event_id", "LEAK")),
		"",
		"last_event_id redacted when linked event references unseen co-lead"
	)
	assert_eq(
		str(row_safe.get("cause_ref", "")),
		"ev_cause_visible_only",
		"cause_ref preserved when linked event only references visible lead"
	)
	assert_eq(
		str(row_safe.get("last_event_id", "")),
		"ev_last_visible_only",
		"last_event_id preserved when linked event only references visible lead"
	)

	# Re-render WorldLegendsWindow and verify zero leakage in DOM + pagination visible again
	win.refresh_from_session(s)
	await get_tree().process_frame
	assert_true(pag_bar.visible, "pagination footer re-appears when visible mortal rows > 0")
	assert_false(
		_collect_all_text(win).contains("Hắc Ảnh Bí Mật"),
		"WorldLegendsWindow DOM never leaks unseen co-lead name"
	)
	var card_guard: Control = win.find_child("ArcCard_arc_mortal_leak_guard", true, false) as Control
	var card_safe: Control = win.find_child("ArcCard_arc_mortal_safe_refs", true, false) as Control
	assert_true(card_guard != null and card_safe != null, "both partially-visible cards rendered")
	assert_true(
		card_guard.find_children("CauseRefBtn_*", "Button", true, false).is_empty(),
		"card with redacted cause_ref renders zero [Why did this happen?] button"
	)
	assert_true(
		card_safe.find_child("CauseRefBtn_ev_cause_visible_only", true, false) != null,
		"card with safe cause_ref renders [Why did this happen?] button"
	)
	assert_true(
		win.find_children("BtnLegendsWatchArc_*", "Button", true, false).is_empty(),
		"Mortal Play never renders observer-only [Watch Arc] buttons"
	)


# ---------------------------------------------------------------------------
# 3. ObserverWatchlistPopover TAB_ARCS
# ---------------------------------------------------------------------------


func test_observer_watchlist_popover_tab_arcs_cards_headline_toggle_and_locate() -> void:
	var loc: Loc = TestFixtures.shared_loc("en")
	var pop: ObserverWatchlistPopover = auto_free(ObserverWatchlistPopover.new())
	add_child(pop)
	pop.setup(loc)

	var headline_watched := "At Ngọc Đỉnh Phong, Lâm Kiếm Phong drew steel against Triệu Huyết Nha."
	var headline_unwatched := "Rumors of an ancient furnace drew rivals to Vân Vụ Cốc."
	pop.refresh({
		"watchlist_npcs": [],
		"watchlist_sects": [],
		"watchlist_arcs": ["arc_pop_watched"],
		"memorials": [],
		"ones_to_watch": [],
		"busy": false,
		"active_arcs": {
			"ok": true,
			"total": 2,
			"total_all": 2,
			"watched_count": 1,
			"watched_cap": 16,
			"rows": [
				{
					"arc_id": "arc_pop_unwatched",
					"family": "relic_scramble",
					"family_label": "Relic Scramble",
					"title": "Cửu Đỉnh Tranh Đoạt",
					"stage": 2,
					"max_stage": 4,
					"climax_imminent": false,
					"place_id": "l_mist_valley",
					"place_name": "Vân Vụ Cốc",
					"latest_headline": headline_unwatched,
					"next_beat_label": "Contest the Hidden Kiln",
					"watched": false,
					"participants": [
						{"id": "p_c", "name": "Tô Thanh Hà", "alive": true, "watched": false},
					],
				},
				{
					"arc_id": "arc_pop_watched",
					"family": "blood_vendetta",
					"family_label": "Blood Vendetta",
					"title": "Huyết Thù Ngọc Đỉnh",
					"stage": 3,
					"max_stage": 4,
					"climax_imminent": true,
					"place_id": "l_jade_peak",
					"place_name": "Ngọc Đỉnh Phong",
					"latest_headline": headline_watched,
					"next_beat_label": "Final Reckoning at Summit",
					"watched": true,
					"participants": [
						{"id": "p_a", "name": "Lâm Kiếm Phong", "alive": true, "watched": true},
						{"id": "p_b", "name": "Triệu Huyết Nha", "alive": true, "watched": false},
					],
				},
			],
		},
	})

	var tab_arcs_btn: Button = pop._tab_buttons.get(ObserverWatchlistPopover.TAB_ARCS, null) as Button
	assert_true(tab_arcs_btn != null, "TAB_ARCS button exists on ObserverWatchlistPopover")
	tab_arcs_btn.pressed.emit()
	await get_tree().process_frame

	# Watched card pinned above unwatched card
	var card_w: Control = pop.find_child("ArcRow_arc_pop_watched", true, false) as Control
	var card_u: Control = pop.find_child("ArcRow_arc_pop_unwatched", true, false) as Control
	assert_true(card_w != null and card_u != null, "both watched and unwatched arc cards rendered in TAB_ARCS")
	assert_true(
		card_w.get_index() < card_u.get_index(),
		"watched drama card is pinned above unwatched drama card"
	)

	# 1-line latest_headline label
	var hl_w: Label = card_w.find_child("ArcHeadline_arc_pop_watched", true, false) as Label
	assert_true(hl_w != null, "ArcHeadline label rendered on watched drama card")
	assert_eq(hl_w.text, headline_watched, "ArcHeadline matches latest_headline")
	assert_eq(hl_w.autowrap_mode, TextServer.AUTOWRAP_OFF, "popover ArcHeadline is 1-line (AUTOWRAP_OFF)")
	assert_true(hl_w.clip_text, "popover ArcHeadline enables clip_text")
	assert_eq(hl_w.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS, "popover ArcHeadline uses ellipsis")

	# Active [Watching Arc] toggle & watch_changed emission
	var tog_w: Button = card_w.find_child("BtnToggleArc_arc_pop_watched", true, false) as Button
	var tog_u: Button = card_u.find_child("BtnToggleArc_arc_pop_unwatched", true, false) as Button
	assert_true(tog_w != null and tog_u != null, "watch toggle buttons exist on TAB_ARCS cards")
	assert_eq(tog_w.text, loc.t("ui.arcs.unwatch_arc"), "watched card toggle displays Watching Arc")
	assert_eq(tog_u.text, loc.t("ui.arcs.watch_arc"), "unwatched card toggle displays Watch Arc")
	var tog_w_sb: StyleBoxFlat = tog_w.get_theme_stylebox(&"normal") as StyleBoxFlat
	assert_true(tog_w_sb != null, "watched card toggle carries StyleBoxFlat")
	assert_eq(tog_w_sb.border_color, Illustrated.BRASS, "watched card toggle has active brass border")

	var watch_signals: Array = []
	pop.watch_changed.connect(
		func(kind: String, eid: String, w: bool, star: int) -> void: watch_signals.append([kind, eid, w, star])
	)
	tog_w.pressed.emit()
	tog_u.pressed.emit()
	assert_eq(
		watch_signals,
		[["arc", "arc_pop_watched", false, 0], ["arc", "arc_pop_unwatched", true, 2]],
		"TAB_ARCS toggle buttons emit watch_changed('arc', aid, watched, star_level)"
	)

	# Compact [Locate] button emits entity_selected("place", place_id)
	var loc_w: Button = card_w.find_child("BtnLocateArc_arc_pop_watched", true, false) as Button
	var loc_u: Button = card_u.find_child("BtnLocateArc_arc_pop_unwatched", true, false) as Button
	assert_true(loc_w != null and loc_u != null, "compact [Locate] buttons exist on TAB_ARCS cards")
	assert_true(
		loc_w.custom_minimum_size.x >= 32.0 and loc_w.custom_minimum_size.y >= 32.0,
		"compact [Locate] button meets >= 32x32 hit size"
	)

	var selected_entities: Array = []
	pop.entity_selected.connect(func(kind: String, eid: String) -> void: selected_entities.append([kind, eid]))
	loc_w.pressed.emit()
	loc_u.pressed.emit()
	assert_eq(
		selected_entities,
		[["place", "l_jade_peak"], ["place", "l_mist_valley"]],
		"compact [Locate] buttons emit entity_selected('place', place_id)"
	)


# ---------------------------------------------------------------------------
# 4. ADR-0017 UI Boundary Guard (GodModeDrawer must never touch GodModeOps)
# ---------------------------------------------------------------------------


func test_adr0017_god_mode_drawer_has_zero_god_mode_ops_references() -> void:
	const DRAWER_PATH := "res://src/ui/windows/god_mode_drawer.gd"
	assert_true(FileAccess.file_exists(DRAWER_PATH), "god_mode_drawer.gd exists")
	var src: String = FileAccess.get_file_as_string(DRAWER_PATH)
	assert_true(src.length() > 100, "god_mode_drawer.gd source loaded")

	var lower_src: String = src.to_lower()
	assert_false(
		lower_src.contains("god_mode_ops"),
		"ADR-0017 UI boundary guard: god_mode_drawer.gd must contain zero 'god_mode_ops' references"
	)
	assert_false(
		lower_src.contains("godmodeops"),
		"ADR-0017 UI boundary guard: god_mode_drawer.gd must contain zero 'GodModeOps' references"
	)
