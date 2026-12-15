extends DaoTestSuite
## Integration suite for Story 1.2 — WorldLedgers & GameQuery.world_ledgers() 4-Tab Pagination
## across multi-decade live Observer simulation, wars (treaty/commanders/transferred places),
## chronological dynasties (same-year successions & fallen sects), and artifact provenance
## (ADR-0017 Decision 6, AC-OG-16, AC-NA-10, AC-NA-11).

const _WorldLedgers := preload("res://src/gameplay/world/world_ledgers.gd")


func test_multi_decade_wars_dynasties_artifacts_4_tab_pagination() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var pre_db: WorldDB = TestFixtures.cached_small_world(73101, false)
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.ratings_background = false
	assert_ok(s.new_game_with_world(73101, {}, pre_db, "observer"), "start detached observer world")

	# 1. Verify honest Y1200 seeding across all 4 tabs right after world generation.
	var eras_y1200: Dictionary = GameQuery.world_ledgers(s, "eras", {"page": 1, "page_size": 10})
	var wars_y1200: Dictionary = GameQuery.world_ledgers(s, "wars", {"page": 1, "page_size": 10})
	var dyn_y1200: Dictionary = GameQuery.world_ledgers(s, "dynasties", {"page": 1, "page_size": 10})
	var art_y1200: Dictionary = GameQuery.world_ledgers(s, "artifacts", {"page": 1, "page_size": 10})
	assert_ok(eras_y1200, "Y1200 eras tab ok")
	assert_ok(wars_y1200, "Y1200 wars tab ok")
	assert_ok(dyn_y1200, "Y1200 dynasties tab ok")
	assert_ok(art_y1200, "Y1200 artifacts tab ok")
	assert_true(int(eras_y1200.get("total", 0)) >= 6, "Y1200 seeded pre-1200 era boundaries")
	assert_true(int(wars_y1200.get("total", 0)) >= 10, "Y1200 seeded historical wars")
	assert_true(int(dyn_y1200.get("total", 0)) >= 20, "Y1200 seeded sect dynasties")
	assert_true(int(art_y1200.get("total", 0)) >= 10, "Y1200 seeded legendary artifacts")
	var initial_wars_total: int = int(wars_y1200.get("total", 0))

	# Pick two active sects (and a third to fall) + a place to transfer + living NPCs for artifact/succession checks.
	var active_sects: Array = []
	for s_v in s.db.all("sects"):
		if s_v is Dictionary and str((s_v as Dictionary).get("status", "")) == "active":
			active_sects.append(s_v as Dictionary)
	assert_true(active_sects.size() >= 3, "need at least 3 active sects")
	var sect_a: Dictionary = active_sects[0] as Dictionary
	var sect_b: Dictionary = active_sects[1] as Dictionary
	var sect_fall: Dictionary = active_sects[2] as Dictionary
	var sid_a: String = str(sect_a["id"])
	var sid_b: String = str(sect_b["id"])
	var sid_fall: String = str(sect_fall["id"])

	var living_npcs: Array = []
	for p_v in s.db.all("people"):
		if p_v is Dictionary and bool((p_v as Dictionary).get("alive", false)) and not bool((p_v as Dictionary).get("is_beast", false)):
			living_npcs.append(str((p_v as Dictionary).get("id", "")))
			if living_npcs.size() >= 6:
				break
	assert_true(living_npcs.size() >= 6, "need at least 6 living NPCs")

	var border_place_id: String = ""
	for pl_v in s.db.all("places"):
		if pl_v is Dictionary:
			border_place_id = str((pl_v as Dictionary).get("id", ""))
			if border_place_id != "":
				break

	# 2. Multi-decade simulation (48 seasons = 12 years) interleaving live wars, same-year successions,
	#    fallen sect closure, and named artifact forging + provenance transfers.
	var opened_war: Dictionary = SectPolitics.open_scripted_war(
		s.db, sid_a, sid_b, {"kind": "border_clash", "name": "Huyết Mạch Chiến"}, s.year, s.season
	)
	assert_false(opened_war.is_empty(), "SectPolitics.open_scripted_war opened live war")
	var live_war_id: String = str(opened_war.get("id", ""))
	assert_true(live_war_id != "", "opened war has valid war id")

	# Step 2 seasons of live world simulation with active war running so SectPolitics ticks casualties/progress.
	for _i in range(2):
		assert_ok(s.observer_step("10x", {"preset": "quiet"}, {}), "live sim war-active step")

	# Record territory transfer + commander; if war is still active, conclude via SectPolitics.close_scripted_war().
	var cmd_id: String = str(living_npcs[0])
	_WorldLedgers.record_war(s.db, {
		"war_id": live_war_id,
		"source_id": "w_wars:" + live_war_id,
		"commanders": [cmd_id],
		"transferred_places": [
			{"place_id": border_place_id, "from_sect": sid_b, "to_sect": sid_a, "year": s.year}
		],
	})
	var war_still_open: bool = false
	for ow_chk in Array(s.db.peek_record("world", "w_wars").get("wars", [])):
		if ow_chk is Dictionary and str((ow_chk as Dictionary).get("id", "")) == live_war_id:
			war_still_open = true
			break
	if war_still_open:
		var closed_ok: bool = SectPolitics.close_scripted_war(s.db, sid_a, sid_b, "truce", 16, s.year, s.season)
		assert_true(closed_ok, "SectPolitics.close_scripted_war archived war cleanly")
	else:
		# War already resolved naturally during live ticks; ensure treaty_kind recorded for verification.
		_WorldLedgers.record_war(s.db, {
			"war_id": live_war_id,
			"source_id": "w_wars:" + live_war_id,
			"treaty_kind": "truce",
		})

	# Verify operational w_wars no longer holds the closed war while w_world_ledgers.wars retains it permanently.
	var op_wars: Array = Array(s.db.peek_record("world", "w_wars").get("wars", []))
	var still_active: bool = false
	for ow in op_wars:
		if ow is Dictionary and str((ow as Dictionary).get("id", "")) == live_war_id:
			still_active = true
	assert_false(still_active, "closed war removed from operational w_wars")

	# Same-year successions on sect_a (3 leaders in the same year) + fallen sect closure on sect_fall.
	var succ_year: int = s.year
	_WorldLedgers.record_succession(s.db, sid_a, {
		"leader_id": str(living_npcs[1]),
		"start_year": succ_year,
		"start_season": 0,
		"prev_end_reason": "ascended",
	})
	_WorldLedgers.record_succession(s.db, sid_a, {
		"leader_id": str(living_npcs[2]),
		"start_year": succ_year,
		"start_season": 1,
		"prev_end_reason": "duel_death",
	})
	_WorldLedgers.record_succession(s.db, sid_a, {
		"leader_id": str(living_npcs[3]),
		"start_year": succ_year,
		"start_season": 3,
		"prev_end_reason": "abdicated",
	})

	var fall_rec: Dictionary = s.db.get_record("sects", sid_fall)
	fall_rec["status"] = "fallen"
	fall_rec["fell_year"] = succ_year
	s.db.put("sects", fall_rec)
	_WorldLedgers.record_succession(s.db, sid_fall, {
		"leader_id": str(living_npcs[4]),
		"start_year": succ_year - 2,
		"end_year": succ_year,
		"end_reason": "sect_fallen",
		"close_only": true,
	})

	# Forge a legendary artifact via ItemFactory and transfer it across owners across seasons.
	var factory := ItemFactory.new(gd)
	var named_catalog: Array = Array(gd.file("items_named").get("named_artifacts", [])) if gd.registry.has_file("items_named") else []
	var forged_id: String = ""
	if not named_catalog.is_empty():
		var first_named_id: String = str((named_catalog[0] as Dictionary).get("id", ""))
		if first_named_id != "":
			forged_id = factory.forge_named_artifact(
				s.db,
				first_named_id,
				3,
				s.year,
				s.season,
				{"owner_id": str(living_npcs[0]), "maker_id": str(living_npcs[5]), "sect_id": sid_a, "place_id": border_place_id}
			)
	if forged_id == "":
		forged_id = s.db.add("items", {
			"kind": "artifact",
			"name": "Cửu Tiêu Thần Kiếm",
			"base": "phi_kiem",
			"tier": 3,
			"grade": 4,
			"unique": true,
			"named": "cuu_tieu_than_kiem",
			"owner_id": str(living_npcs[0]),
			"qty": 1,
		})
		_WorldLedgers.record_artifact_event(s.db, forged_id, {
			"kind": "forged",
			"year": s.year,
			"season": s.season,
			"item_name": "Cửu Tiêu Thần Kiếm",
			"person_id": str(living_npcs[5]),
		})
		_WorldLedgers.record_artifact_event(s.db, forged_id, {
			"kind": "claimed",
			"year": s.year,
			"season": s.season,
			"item_name": "Cửu Tiêu Thần Kiếm",
			"person_id": str(living_npcs[0]),
		})

	# Step another 46 seasons (total 48 seasons = 12 live years) with artifact transfers along the way.
	for step_i in range(46):
		assert_ok(s.observer_step("10x", {"preset": "quiet"}, {}), "live sim continuation step %d" % step_i)
		if step_i == 10:
			var tr1: Dictionary = ItemFactory.transfer_tracked_artifact(
				s.db, forged_id, str(living_npcs[1]), "transferred", s.year, s.season, {"note": "sect_award"}
			)
			assert_true(bool(tr1.get("ok", false)) and bool(tr1.get("recorded", false)), "artifact transfer 1 recorded")
		elif step_i == 24:
			var tr2: Dictionary = ItemFactory.transfer_tracked_artifact(
				s.db, forged_id, str(living_npcs[2]), "looted", s.year, s.season, {"note": "duel_spoils"}
			)
			assert_true(bool(tr2.get("ok", false)) and bool(tr2.get("recorded", false)), "artifact loot transfer recorded")

	# 3. Verify archived war in GameQuery.world_ledgers(s, "wars", ...) with treaty, commander, transferred places.
	var rng_before_queries: int = s.rng.state
	var wars_all: Dictionary = GameQuery.world_ledgers(s, "wars", {"page": 1, "page_size": 100})
	assert_ok(wars_all, "wars ledger query ok")
	assert_true(int(wars_all.get("total", 0)) >= initial_wars_total + 1, "live war appended to wars archive")
	var found_war: Dictionary = {}
	for w_v in Array(wars_all.get("items", [])):
		var wd: Dictionary = w_v as Dictionary
		if str(wd.get("war_id", "")) == live_war_id:
			found_war = wd
			break
	assert_false(found_war.is_empty(), "archived live war present in paginated wars ledger")
	assert_eq(str(found_war.get("treaty_kind", "")), "truce", "war treaty_kind == truce")
	assert_true(Array(found_war.get("commanders", [])).has(cmd_id), "war commanders includes commander pid")
	assert_eq(Array(found_war.get("transferred_places", [])).size(), 1, "war records transferred border place")
	assert_true(int(found_war.get("end_year", -1)) >= 1200, "concluded war records end_year")

	# 4. Verify chronological dynasties (same-year successions + fallen sect filter).
	var dyn_all: Dictionary = GameQuery.world_ledgers(s, "dynasties", {"page": 1, "page_size": 100})
	assert_ok(dyn_all, "dynasties ledger query ok")
	var found_dyn_a: Dictionary = {}
	for d_v in Array(dyn_all.get("items", [])):
		var dd: Dictionary = d_v as Dictionary
		if str(dd.get("sect_id", "")) == sid_a:
			found_dyn_a = dd
			break
	assert_false(found_dyn_a.is_empty(), "sect_a dynasty found")
	var tenures_a: Array = Array(found_dyn_a.get("tenures", []))
	var same_year_leaders: Array = []
	for t_v in tenures_a:
		var td: Dictionary = t_v as Dictionary
		if int(td.get("start_year", -1)) == succ_year:
			same_year_leaders.append(str(td.get("leader_id", "")))
	assert_true(
		same_year_leaders.has(str(living_npcs[1]))
		and same_year_leaders.has(str(living_npcs[2]))
		and same_year_leaders.has(str(living_npcs[3])),
		"all 3 same-year successions preserved chronologically in dynasty"
	)
	var idx1: int = same_year_leaders.find(str(living_npcs[1]))
	var idx2: int = same_year_leaders.find(str(living_npcs[2]))
	var idx3: int = same_year_leaders.find(str(living_npcs[3]))
	assert_true(idx1 < idx2 and idx2 < idx3, "same-year successions remain in strict chronological order")

	var dyn_fallen: Dictionary = GameQuery.world_ledgers(s, "dynasties", {"filter": "fallen", "page": 1, "page_size": 100})
	assert_ok(dyn_fallen, "fallen dynasties filter query ok")
	var found_fallen_sect: bool = false
	for fd_v in Array(dyn_fallen.get("items", [])):
		if str((fd_v as Dictionary).get("sect_id", "")) == sid_fall:
			found_fallen_sect = true
			break
	assert_true(found_fallen_sect, "newly fallen sect appears in dynasties filter='fallen'")

	# 5. Verify artifact provenance updates in GameQuery.world_ledgers(s, "artifacts", ...).
	var art_all: Dictionary = GameQuery.world_ledgers(s, "artifacts", {"page": 1, "page_size": 100})
	assert_ok(art_all, "artifacts ledger query ok")
	var found_art: Dictionary = {}
	for a_v in Array(art_all.get("items", [])):
		if str((a_v as Dictionary).get("item_id", "")) == forged_id:
			found_art = a_v as Dictionary
			break
	assert_false(found_art.is_empty(), "forged artifact appears in artifacts ledger")
	var art_evs: Array = Array(found_art.get("events", []))
	assert_true(art_evs.size() >= 4, "artifact provenance tracks forged -> claimed -> transferred -> looted")
	assert_eq(str((art_evs[0] as Dictionary).get("kind", "")), "forged", "origin event is forged")
	assert_eq(str((art_evs[art_evs.size() - 1] as Dictionary).get("kind", "")), "looted", "latest event is looted")
	assert_eq(str((art_evs[art_evs.size() - 1] as Dictionary).get("person_id", "")), str(living_npcs[2]))

	# 6. Verify 4-tab pagination invariants (non-overlapping pages, has_more, total_pages, deep-copy isolation).
	for tab in ["eras", "wars", "dynasties", "artifacts"]:
		var p1: Dictionary = GameQuery.world_ledgers(s, tab, {"page": 1, "page_size": 4})
		assert_ok(p1, "%s page 1 ok" % tab)
		var total: int = int(p1.get("total", 0))
		assert_true(total > 4, "%s tab has > 4 entries to verify pagination" % tab)
		var p1_items: Array = Array(p1.get("items", []))
		assert_eq(p1_items.size(), 4, "%s page 1 returns 4 items" % tab)
		assert_true(bool(p1.get("has_more", false)), "%s page 1 has_more == true" % tab)
		assert_eq(int(p1.get("total_pages", 0)), int(ceili(float(total) / 4.0)), "%s total_pages accurate" % tab)

		var p2: Dictionary = GameQuery.world_ledgers(s, tab, {"page": 2, "page_size": 4})
		assert_ok(p2, "%s page 2 ok" % tab)
		var p2_items: Array = Array(p2.get("items", []))
		assert_true(p2_items.size() > 0 and p2_items.size() <= 4, "%s page 2 non-empty" % tab)
		assert_true(
			JSON.stringify(p1_items[0], "", false, true) != JSON.stringify(p2_items[0], "", false, true),
			"%s page 1 and page 2 return distinct slices" % tab
		)

		# Deep-copy isolation: mutating returned DTO does not poison cache.
		p1_items.clear()
		var p1_again: Dictionary = GameQuery.world_ledgers(s, tab, {"page": 1, "page_size": 4})
		assert_eq(Array(p1_again.get("items", [])).size(), 4, "%s cached DTO immune to caller mutation" % tab)

	assert_eq(s.rng.state, rng_before_queries, "GameQuery.world_ledgers consumes zero session RNG draws")
