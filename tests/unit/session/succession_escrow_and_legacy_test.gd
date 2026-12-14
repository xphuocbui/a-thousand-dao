extends DaoTestSuite
## Wave B — Lane B4 (Continue-Mode Legacy Overhaul) verification tests:
## - Council P1-6: Cave Abode escrow during STATUS_SUCCESSION (ruin only on One-Life / no-heir / Reborn / End),
##   heir inheritance at max(1, prev_grade - 1) vs 1-season re-attunement fee preserving full grade + surviving herb plots.
## - Council P1-6: Opt-in Families.register_player_child (adopted orphan/disciple + biological with dao_lu) unlocking
##   "child" and "child & disciple" candidates in KarmicRules.heir_candidates without touching NPC birth filters.
## - Codex GP19 + WA-P2-08: SessionSuccession.preview_heir_estate + succeed_heir priority_item_ids inside the 3-item cap
##   (blocking bound/breakthrough/over-tier items) + SessionSuccession.escrow_ascension_heirlooms.
## - Council P1-6: Partial lineage MapKnowledge (predecessor home region & major landmarks) + 1-2 lineage ties & GP patronage.
## - Q4b: Data-driven fresh-achievement Gen 2+ Karma floor (no double-pay on inherited realms/stages/patronage; heir_cost untouched).
## - Backwards compatibility: old SAVE_VERSION=3 saves lacking escrow records load & succeed cleanly.

const _SessionSuccession := preload("res://src/gameplay/session/session_succession.gd")

func _small_gd() -> GameData:
	return TestFixtures.small_game_data(false)


func _make_session(
	mode: String = KarmicRules.MODE_CONTINUE, origin: String = "tan_tu", seed_v: int = 8401
) -> GameSession:
	var s := TestFixtures.cached_small_session(
		seed_v,
		{
			"mode": "roll",
			"name": "Lâm Tổ Sư",
			"gender": "male",
			"origin": origin,
			"playthrough_mode": mode,
		},
		false,
		null,
		CodexStore.new("")
	)
	s.pending_event = {}
	return s


func _make_npc(s: GameSession, name_v: String, realm_idx: int, age_v: float, stage_v: int = 0) -> String:
	var pid: String = s.builds.create_person(s.rng, {
		"realm_index": realm_idx,
		"stage": stage_v,
		"age": age_v,
		"location_id": s.player.location_id,
		"sect_id": s.player.sect_id,
	})
	var rec: Dictionary = s.db.get_record("people", pid)
	rec["name"] = name_v
	s.db.sync_purse(pid)
	s.db.put("people", rec)
	return pid


func _open_player_abode(s: GameSession, grade: int = 3) -> String:
	var here: Dictionary = s.db.get_record("places", s.player.location_id)
	var tg := TravelGrid.of(s.gd)
	s.player.linh_thach = maxi(s.player.linh_thach, 100000)
	s.player.realm_index = maxi(s.player.realm_index, 2)
	s.sync_player()
	var opened: bool = false
	for dx in range(2, 16):
		for dy in [0, 1, -1, 2, -2]:
			var t := Vector2i(int(here.tile[0]) + dx, int(here.tile[1]) + dy)
			if (
				tg.passable(t)
				and s.db.find(
					"places",
					func(p): return p.has("tile") and int(p.tile[0]) == t.x and int(p.tile[1]) == t.y
				).is_empty()
			):
				var res: Dictionary = s.open_abode(t.x, t.y)
				if bool(res.ok):
					opened = true
					break
		if opened:
			break
	assert_true(opened, "precondition: opened player cave abode")
	var abode_id: String = s.player.home_id
	var home_d: Dictionary = s.db.get_record("places", abode_id)
	home_d.qi.abode["grade"] = grade
	s.player.formations = {"tu_linh": 1, "ho_son": 1}
	CaveAbode.reconcile(s.gd, home_d.qi, s.player)
	s.sync_player()
	return abode_id


func test_continue_death_escrows_abode_and_reborn_or_one_life_or_no_heir_ruins_it() -> void:
	# 1) Continue mode WITH living heir: death holds abode in escrow (NOT ruined!).
	var s := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	var abode_id: String = _open_player_abode(s, 3)
	var disc_id: String = _make_npc(s, "Đồ Đệ Giữ Động", 0, 22.0)
	Ties.set_master(s.gd, s.db, disc_id, s.player.id, s.season_index())

	s._end_life("Tọa hóa", "", "old_age")
	assert_eq(s.playthrough_status, KarmicRules.STATUS_SUCCESSION, "entered succession")
	var home_after_death: Dictionary = s.db.get_record("places", abode_id)
	assert_true(str(home_after_death.qi.abode.state) != "ruin", "Continue death with heir must NOT ruin cave abode")
	var esc: Dictionary = _SessionSuccession.get_abode_escrow(s)
	assert_eq(str(esc.get("place_id", "")), abode_id, "abode_escrow records abode place_id")
	assert_eq(int(esc.get("grade", 0)), 3, "abode_escrow records pre-death grade 3")
	var opts: Dictionary = s.succession_options()
	assert_eq(str(Dictionary(opts.get("abode_escrow", {})).get("place_id", "")), abode_id, "succession_options exposes abode_escrow")

	# Choosing Reborn ruins the escrowed abode cleanly.
	var reb: Dictionary = s.succeed_rebirth({"name": "Tái Sinh Giả", "origin": "tan_tu"})
	assert_true(bool(reb.ok), "rebirth succeeded: %s" % str(reb.lines))
	assert_eq(str(s.db.get_record("places", abode_id).qi.abode.state), "ruin", "Reborn calls CaveAbode.ruin() on escrowed abode")
	assert_true(_SessionSuccession.get_abode_escrow(s).is_empty(), "abode_escrow cleared after Reborn")
	s.shutdown()

	# 2) Continue mode End Playthrough also ruins the escrowed abode.
	var s_end := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	var abode_end: String = _open_player_abode(s_end, 3)
	var d_end: String = _make_npc(s_end, "Đồ Đệ Kết Thúc", 0, 22.0)
	Ties.set_master(s_end.gd, s_end.db, d_end, s_end.player.id, s_end.season_index())
	s_end._end_life("Tọa hóa", "", "old_age")
	assert_true(str(s_end.db.get_record("places", abode_end).qi.abode.state) != "ruin", "escrowed before End Playthrough")
	var er: Dictionary = s_end.end_playthrough()
	assert_true(bool(er.ok), "end_playthrough succeeded")
	assert_eq(str(s_end.db.get_record("places", abode_end).qi.abode.state), "ruin", "End Playthrough ruins escrowed abode")
	s_end.shutdown()

	# 3) Continue mode with NO living heir ruins abode immediately on death.
	var s_no_heir := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	var abode_nh: String = _open_player_abode(s_no_heir, 3)
	s_no_heir._end_life("Tọa hóa", "", "old_age")
	assert_eq(str(s_no_heir.db.get_record("places", abode_nh).qi.abode.state), "ruin", "no-heir Continue death ruins abode")
	assert_true(_SessionSuccession.get_abode_escrow(s_no_heir).is_empty(), "no-heir death leaves empty abode_escrow")
	s_no_heir.shutdown()

	# 4) One-Life mode ruins abode immediately on death (even if disciple exists).
	var s_one := _make_session(KarmicRules.MODE_ONE_LIFE, "tan_tu", 8401)
	var abode_one: String = _open_player_abode(s_one, 3)
	var d_one: String = _make_npc(s_one, "Đồ Đệ Nhất Sinh", 0, 22.0)
	Ties.set_master(s_one.gd, s_one.db, d_one, s_one.player.id, s_one.season_index())
	s_one._end_life("Tọa hóa", "", "old_age")
	assert_eq(str(s_one.db.get_record("places", abode_one).qi.abode.state), "ruin", "One-Life death ruins abode immediately")
	s_one.shutdown()


func test_heir_reclaims_escrowed_abode_minus_one_vs_reattunement_and_preserves_herb_plots() -> void:
	# Case A: Default heir transfer -> grade max(1, prev_grade - 1), ordinary herb plots within heir's
	# HerbField.plot_count transfer intact, breakthrough main herbs (hoang_tinh_sam) are EXCLUDED from
	# cross-generation plot smuggling, and overflow plots above plot_count are clamped (WB-P1-13, Codex #19).
	var s := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	var abode_id: String = _open_player_abode(s, 3)
	var heir_id: String = _make_npc(s, "Đồ Đệ Kế Thừa", 1, 30.0)
	var heir_char: Character = Character.from_dict(s.db.get_record("people", heir_id))
	var plot_cap: int = maxi(1, s.field.plot_count(heir_char, StatSheet.build(heir_char, s.gd, s.db, null)))

	# Plant 1 ordinary herb within cap, 1 breakthrough main herb (must be excluded), and overflow ordinary herbs.
	var ord_rec: Dictionary = s.items.herb("thanh_thao", 50.0)
	ord_rec["owner_id"] = s.player.id
	ord_rec["plot"] = 0
	var ord_id: String = s.db.add("items", ord_rec)

	var bt_rec: Dictionary = s.items.herb("hoang_tinh_sam", 80.0)
	bt_rec["owner_id"] = s.player.id
	bt_rec["plot"] = 1
	var bt_id: String = s.db.add("items", bt_rec)

	var overflow_ids: Array = []
	for extra_i in range(plot_cap + 2):
		var ex_rec: Dictionary = s.items.herb("thanh_thao", 10.0 + float(extra_i))
		ex_rec["owner_id"] = s.player.id
		ex_rec["plot"] = 2 + extra_i
		overflow_ids.append(s.db.add("items", ex_rec))

	Ties.set_master(s.gd, s.db, heir_id, s.player.id, s.season_index())
	s.sync_player()

	s._end_life("Tọa hóa", "", "old_age")
	# Round-trip save/load during STATUS_SUCCESSION to verify persisted abode_escrow!
	var saved_json: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var s_reloaded := GameSession.new(s.gd, s.llm, TestFixtures.tree(), CodexStore.new(""))
	s_reloaded.ratings_background = false
	assert_true(bool(s_reloaded.load_dict(saved_json).ok), "mid-succession save loaded cleanly")
	assert_eq(str(_SessionSuccession.get_abode_escrow(s_reloaded).get("place_id", "")), abode_id, "abode_escrow survived save/load")

	var succ: Dictionary = s_reloaded.succeed_heir(heir_id, {})
	assert_true(bool(succ.ok), "succeed_heir succeeded: %s" % str(succ.lines))
	var tr: Dictionary = Dictionary(succ.get("abode_escrow_transfer", {}))
	assert_true(bool(tr.get("inherited", false)), "abode escrow transferred")
	assert_false(bool(tr.get("reattuned", true)), "default succession did not re-attune")
	assert_eq(int(tr.get("grade", 0)), 2, "default heir inherits grade max(1, 3 - 1) = 2")
	assert_eq(s_reloaded.player.home_id, abode_id, "heir home_id points to inherited cave abode")
	var ab_d: Dictionary = s_reloaded.db.get_record("places", abode_id).qi.abode
	assert_eq(str(ab_d.owner), heir_id, "abode owner updated to heir")
	assert_eq(int(ab_d.grade), 2, "WorldDB abode grade is 2")
	assert_eq(str(ab_d.state), "claimed", "WorldDB abode state is claimed")
	var ord_after: Dictionary = s_reloaded.db.get_record("items", ord_id)
	assert_eq(str(ord_after.get("owner_id", "")), heir_id, "surviving ordinary planted herb transferred to heir")
	assert_eq(int(ord_after.get("plot", -1)), 0, "surviving ordinary planted herb kept its plot index")
	var bt_after: Dictionary = s_reloaded.db.get_record("items", bt_id)
	assert_true(str(bt_after.get("owner_id", "")) != heir_id, "breakthrough main herb (hoang_tinh_sam) MUST NOT transfer via field plots")
	var heir_planted_count: int = 0
	for it in s_reloaded.db.items_of(heir_id):
		if str(it.get("kind", "")) == "herb" and int(it.get("plot", -1)) >= 0:
			heir_planted_count += 1
	assert_true(heir_planted_count <= plot_cap, "transferred planted herbs clamped to HerbField.plot_count (%d <= %d)" % [heir_planted_count, plot_cap])
	assert_true(int(tr.get("herbs_preserved", 0)) <= plot_cap, "abode_escrow_transfer.herbs_preserved respects plot cap")
	s.shutdown()
	s_reloaded.shutdown()

	# Case B: Re-attunement option pays 1-season fee and preserves full grade 3.
	var s2 := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	var abode2: String = _open_player_abode(s2, 3)
	var heir2: String = _make_npc(s2, "Đồ Đệ Trùng Tu", 1, 30.0)
	var h2_rec: Dictionary = s2.db.get_record("people", heir2)
	h2_rec["linh_thach"] = 5000
	s2.db.sync_purse(heir2)
	s2.db.put("people", h2_rec)
	Ties.set_master(s2.gd, s2.db, heir2, s2.player.id, s2.season_index())
	s2._end_life("Tọa hóa", "", "old_age")

	var succ2: Dictionary = s2.succeed_heir(heir2, {"reattune_abode_escrow": true})
	assert_true(bool(succ2.ok), "succeed_heir with reattune succeeded: %s" % str(succ2.lines))
	var tr2: Dictionary = Dictionary(succ2.get("abode_escrow_transfer", {}))
	assert_true(bool(tr2.get("reattuned", false)), "re-attunement succeeded")
	assert_eq(int(tr2.get("grade", 0)), 3, "re-attunement preserved full grade 3")
	assert_true(int(tr2.get("fee_paid", 0)) > 0, "1-season re-attunement fee charged (> 0)")
	assert_eq(int(s2.db.get_record("places", abode2).qi.abode.grade), 3, "WorldDB abode preserved at grade 3")
	s2.shutdown()


func test_register_player_child_adopted_and_biological_unlock_heir_candidates_and_keep_npc_filter() -> void:
	var s := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	s.player.age = 48.0
	s.player.realm_index = 1
	s.sync_player()
	var dead_id: String = s.player.id

	var orphan_id: String = _make_npc(s, "Cô Nhi Nghĩa Tử", 0, 18.0)
	var disc_id: String = _make_npc(s, "Chân Truyền Nghĩa Nữ", 1, 24.0)
	var bio_id: String = _make_npc(s, "Thân Sinh Nhi", 0, 16.0)
	var spouse_id: String = _make_npc(s, "Đạo Lữ", 2, 42.0)

	# 0. Guard checks (Codex #20, Opus P2-7): age gap, realm cap, spouse, living parent, ancestor cycle.
	var too_old_id: String = _make_npc(s, "Đạo Hữu Cùng Tuổi", 0, 40.0)
	var r_old: Dictionary = Families.register_player_child(s.db, s.player, too_old_id, "adopted", s.gd, s.season_index())
	assert_false(bool(r_old.ok), "rejects child within 12 years of player's age")
	assert_eq(str(r_old.reason), "child_too_old", "reason == child_too_old")

	var hi_realm_id: String = _make_npc(s, "Thiên Kiêu Cao Cảnh", 3, 20.0)
	var r_hi: Dictionary = Families.register_player_child(s.db, s.player, hi_realm_id, "adopted", s.gd, s.season_index())
	assert_false(bool(r_hi.ok), "rejects child with realm > player.realm")
	assert_eq(str(r_hi.reason), "child_realm_above_parent", "reason == child_realm_above_parent")

	var living_parent_id: String = _make_npc(s, "Phụ Thân Còn Sống", 1, 60.0)
	var has_par_id: String = _make_npc(s, "Hài Tử Có Cha", 0, 18.0)
	var hp_rec: Dictionary = s.db.get_record("people", has_par_id)
	hp_rec["parent_id"] = living_parent_id
	s.db.put("people", hp_rec)
	s.db.note_child(living_parent_id, has_par_id)
	var r_par: Dictionary = Families.register_player_child(s.db, s.player, has_par_id, "adopted", s.gd, s.season_index())
	assert_false(bool(r_par.ok), "rejects overwriting a living parent")
	assert_eq(str(r_par.reason), "has_living_parent", "reason == has_living_parent")
	assert_eq(str(s.db.peek_record("people", has_par_id).get("parent_id", "")), living_parent_id, "living parent unchanged on refusal")

	# Ancestor / lineage cycle refusal.
	var p_rec_tmp: Dictionary = s.db.get_record("people", dead_id)
	var anc_id: String = _make_npc(s, "Tổ Phụ", 1, 20.0)
	p_rec_tmp["parent_id"] = anc_id
	s.db.put("people", p_rec_tmp)
	var r_cyc: Dictionary = Families.register_player_child(s.db, s.player, anc_id, "adopted", s.gd, s.season_index())
	assert_false(bool(r_cyc.ok), "rejects adopting an ancestor (lineage cycle)")
	assert_eq(str(r_cyc.reason), "lineage_cycle", "reason == lineage_cycle")
	p_rec_tmp["parent_id"] = ""
	s.db.put("people", p_rec_tmp)

	# 1. Biological child without dao_lu spouse must fail cleanly.
	var no_sp: Dictionary = Families.register_player_child(s.db, s.player, bio_id, "biological", s.gd, s.season_index())
	assert_false(bool(no_sp.ok), "biological child requires living dao_lu spouse")
	assert_eq(str(no_sp.reason), "no_living_dao_lu", "refusal reason is no_living_dao_lu")

	# 2. Formal orphan adoption -> "child" candidate.
	var ad_orphan: Dictionary = Families.register_player_child(s.db, s.player, orphan_id, "adopted", s.gd, s.season_index())
	assert_true(bool(ad_orphan.ok), "adopted orphan registered: %s" % str(ad_orphan))
	assert_eq(str(s.db.get_record("people", orphan_id).get("child_kind", "")), "adopted", "child_kind metadata set")
	assert_true(s.db.children_of(dead_id).has(orphan_id), "db.note_child indexed adopted orphan")

	# 3. Guarded session action adoptable_child_candidates + adopt_disciple_as_child -> "child & disciple" candidate.
	Ties.set_master(s.gd, s.db, disc_id, dead_id, s.season_index())
	var cand_rows: Array = s.adoptable_child_candidates()
	var cand_ids: Array = cand_rows.map(func(r): return str(r.get("id", "")))
	assert_true(cand_ids.has(disc_id), "adoptable_child_candidates exposes eligible disciple")
	assert_false(cand_ids.has(too_old_id), "adoptable_child_candidates excludes too-old NPC")
	assert_false(cand_ids.has(hi_realm_id), "adoptable_child_candidates excludes higher-realm NPC")
	var ad_disc: Dictionary = s.adopt_disciple_as_child(disc_id)
	assert_true(bool(ad_disc.ok), "adopt_disciple_as_child succeeded: %s" % str(ad_disc))
	var ad_disc_dup: Dictionary = s.adopt_disciple_as_child(disc_id)
	assert_false(bool(ad_disc_dup.ok), "re-adopting same disciple refused")

	# 4. Biological child WITH living dao_lu spouse -> "child" + co_parent_id set, AND cannot adopt spouse!
	var tie_r: Dictionary = Ties.add_pinned(s.gd, s.db, dead_id, spouse_id, "dao_lu", s.season_index(), true)
	assert_true(bool(tie_r.ok), "dao_lu tie created")
	var r_sp: Dictionary = Families.register_player_child(s.db, s.player, spouse_id, "adopted", s.gd, s.season_index())
	assert_false(bool(r_sp.ok), "rejects adopting dao_lu spouse")
	assert_eq(str(r_sp.reason), "cannot_adopt_spouse", "reason == cannot_adopt_spouse")
	var bio_ok: Dictionary = Families.register_player_child(s.db, s.player, bio_id, "biological", s.gd, s.season_index())
	assert_true(bool(bio_ok.ok), "biological child registered with living dao_lu")
	assert_eq(str(bio_ok.co_parent_id), spouse_id, "co_parent_id returned")
	assert_eq(str(s.db.get_record("people", bio_id).get("co_parent_id", "")), spouse_id, "co_parent_id stored on child")
	assert_true(s.db.co_children_of(spouse_id).has(bio_id), "spouse co-child index updated")

	# 5. NPC automatic birth filters MUST still exclude the player!
	var idx_all: Dictionary = Families.index(s.db)
	var idx_star: Dictionary = Families.index_star(s.gd, s.db, 16.0)
	for p in idx_all.all:
		assert_true(str(p.id) != dead_id, "Families.index still excludes player from automatic NPC births")
	for p in idx_star.all:
		assert_true(str(p.id) != dead_id, "Families.index_star still excludes player from automatic NPC births")

	# 6. KarmicRules.heir_candidates exposes real "child" and "child & disciple" relations & survives save/load!
	var cands: Array = KarmicRules.heir_candidates(s.gd, s.db, dead_id, "", 10, [disc_id])
	var rel_by_id: Dictionary = {}
	for c in cands:
		rel_by_id[str(c.id)] = str(c.relation)
	assert_eq(str(rel_by_id.get(orphan_id, "")), "child", "adopted orphan appears as 'child' heir")
	assert_eq(str(rel_by_id.get(bio_id, "")), "child", "biological child appears as 'child' heir")
	assert_eq(str(rel_by_id.get(disc_id, "")), "child & disciple", "adopted disciple appears as 'child & disciple' heir")
	s.shutdown()


func test_preview_heir_estate_priority_picker_blocks_bound_and_ascension_heirloom_escrow() -> void:
	var s := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	s.player.realm_index = 2
	var dead_id: String = s.player.id
	var heir_id: String = _make_npc(s, "Đồ Đệ Chọn Bảo", 1, 30.0)
	Ties.set_master(s.gd, s.db, heir_id, dead_id, s.season_index())

	# Create 3 high-tier named collectibles + 1 lower-tier defining build enabler + 1 bound item.
	var named_ids: Array = []
	for i in range(3):
		var art: Dictionary = s.items.artifact(s.rng, 3, 4, "kim", "phi_kiem", "Danh Bảo %d" % i)
		art["owner_id"] = dead_id
		art["named"] = "named_collectible_%d" % i
		art["tier"] = 3
		named_ids.append(s.db.add("items", art))

	var enabler: Dictionary = s.items.artifact(s.rng, 1, 2, "hoa", "phi_kiem", "Bản Mệnh Trợ Khí")
	enabler["owner_id"] = dead_id
	enabler["tier"] = 1
	var enabler_id: String = s.db.add("items", enabler)
	s.player.equipped = [enabler_id]

	var bound_art: Dictionary = s.items.artifact(s.rng, 4, 5, "kim", "phi_kiem", "Khóa Hồn Bảo")
	bound_art["owner_id"] = dead_id
	bound_art["bound"] = true
	var bound_id: String = s.db.add("items", bound_art)
	s.sync_player()

	s._end_life("Tọa hóa", "", "old_age")

	# Default preview selects the 3 higher-tier named collectibles, excluding the lower-tier build enabler.
	var def_prev: Dictionary = _SessionSuccession.preview_heir_estate(s, heir_id, [])
	assert_true(bool(def_prev.ok), "default preview succeeded")
	assert_eq(int(def_prev.heirloom_cap), 3, "heirloom cap remains 3")
	var def_ids: Array = Array(def_prev.default_heirloom_ids)
	assert_eq(def_ids.size(), 3, "default selects exactly 3 heirlooms")
	assert_false(def_ids.has(enabler_id), "default puts 3 named collectibles ahead of lower-tier equipped enabler")

	# Prioritized preview protects enabler_id and rejects bound_id, displacing exactly 1 named collectible inside cap 3!
	var prio_prev: Dictionary = _SessionSuccession.preview_heir_estate(s, heir_id, [bound_id, enabler_id])
	assert_true(bool(prio_prev.ok), "prioritized preview succeeded")
	var sel_ids: Array = Array(prio_prev.selected_heirloom_ids)
	var disp_ids: Array = Array(prio_prev.displaced_heirloom_ids)
	assert_eq(sel_ids.size(), 3, "selected heirlooms strictly capped at 3 (ZERO extra items)")
	assert_true(sel_ids.has(enabler_id), "priority picker protects defining build enabler")
	assert_false(sel_ids.has(bound_id), "priority picker strictly blocks bound items")
	assert_eq(disp_ids.size(), 1, "exactly 1 default collectible displaced")
	assert_true(def_ids.has(disp_ids[0]), "displaced item came from default selection")
	var rej_bound: bool = false
	for rj in Array(prio_prev.rejected_priorities):
		if str(rj.get("id", "")) == bound_id and str(rj.get("reason", "")) == "bound":
			rej_bound = true
	assert_true(rej_bound, "rejected_priorities reports bound item reason")

	# Ascension heirloom escrow helper routes a victory treasure into the lineage pool.
	var asc_art: Dictionary = s.items.artifact(s.rng, 4, 5, "kim", "phi_kiem", "Phi Thăng Tiên Bảo")
	asc_art["owner_id"] = ""
	var asc_id: String = s.db.add("items", asc_art)
	var esc_res: Dictionary = _SessionSuccession.escrow_ascension_heirlooms(s, [asc_id, bound_id])
	assert_true(bool(esc_res.ok), "escrow_ascension_heirlooms succeeded in Continue mode")
	assert_true(Array(esc_res.escrowed_ids).has(asc_id), "ascension treasure escrowed")
	assert_false(Array(esc_res.escrowed_ids).has(bound_id), "bound item rejected from ascension escrow")

	# Execute succeed_heir prioritizing [enabler_id, asc_id] -> both inherited, bound blocked, cap 3 respected!
	var succ: Dictionary = s.succeed_heir(heir_id, {"priority_item_ids": [bound_id, enabler_id, asc_id]})
	assert_true(bool(succ.ok), "succeed_heir with priority_item_ids succeeded: %s" % str(succ.lines))
	var heir_owned: Array = s.db.items_of(heir_id).map(func(it): return str(it.id))
	assert_true(heir_owned.has(enabler_id), "heir received prioritized build enabler")
	assert_true(heir_owned.has(asc_id), "heir received escrowed Ascension heirloom")
	assert_false(heir_owned.has(bound_id), "heir never received bound item")
	var inherited_named_count: int = 0
	for nid in named_ids:
		if heir_owned.has(nid):
			inherited_named_count += 1
	assert_eq(inherited_named_count, 1, "only 1 of 3 named collectibles kept alongside 2 prioritized items (total 3 heirlooms)")
	assert_true(_SessionSuccession.get_ascension_heirlooms(s).is_empty(), "ascension_heirlooms cleared after succession")
	s.shutdown()

	# One-Life mode refuses escrow_ascension_heirlooms.
	var s_one := _make_session(KarmicRules.MODE_ONE_LIFE, "tan_tu", 8401)
	var one_esc: Dictionary = _SessionSuccession.escrow_ascension_heirlooms(s_one, [asc_id])
	assert_false(bool(one_esc.ok), "One-Life refuses ascension heirloom escrow")
	s_one.shutdown()


func test_partial_lineage_map_knowledge_and_ties_transfer_on_heir_succession() -> void:
	var s := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	s.player.realm_index = 2
	var dead_id: String = s.player.id
	var pred_home_id: String = s.player.home_id
	var pred_home_rid: String = str(s.db.get_record("places", pred_home_id).get("region_id", ""))

	# Pick a distant region for the heir, plus a known major landmark and a hidden place.
	var distant_place_id: String = ""
	var known_landmark_id: String = ""
	for p in s.db.all("places"):
		var pid: String = str(p.id)
		var rid: String = str(p.get("region_id", ""))
		if distant_place_id == "" and rid != "" and rid != pred_home_rid and not bool(p.get("hidden", false)):
			distant_place_id = pid
		if (
			known_landmark_id == ""
			and pid != pred_home_id
			and rid != pred_home_rid
			and not bool(p.get("hidden", false))
			and str(p.get("kind", "")) in ["ruin", "peak", "city", "great_seat", "minor_seat"]
		):
			known_landmark_id = pid
	if known_landmark_id == "":
		known_landmark_id = s.db.add("places", {
			"name": "Cổ Tháp Thử Nghiệm",
			"type": "son",
			"kind": "ruin",
			"region_id": "",
			"hidden": false,
			"famous": true,
			"links": [],
		})
	var hidden_place_id: String = s.db.add("places", {
		"name": "Mật Cảnh Chưa Mở",
		"type": "son",
		"kind": "ruin",
		"region_id": "",
		"hidden": true,
		"links": [],
	})
	assert_true(s.knowledge != null, "precondition: session has MapKnowledge")
	s.knowledge.places[known_landmark_id] = true
	s.knowledge.places[hidden_place_id] = true

	# Create heir (placed in distant region) + 3 living ties (rival/feud, disciple, ally) + GP patronage.
	var heir_id: String = _make_npc(s, "Hậu Duệ Kế Thừa", 0, 22.0)
	if distant_place_id != "":
		var hr: Dictionary = s.db.get_record("people", heir_id)
		hr["location_id"] = distant_place_id
		hr["home_id"] = distant_place_id
		s.db.put("people", hr)
	Ties.set_master(s.gd, s.db, heir_id, dead_id, s.season_index())

	var rival_id: String = _make_npc(s, "Cừu Địch", 2, 60.0)
	var peer_disc: String = _make_npc(s, "Sư Huynh", 1, 35.0)
	var ally_id: String = _make_npc(s, "Cố Nhân", 1, 45.0)
	Ties.set_master(s.gd, s.db, peer_disc, dead_id, s.season_index())
	Ties.add_pinned(s.gd, s.db, dead_id, ally_id, "ket_nghia", s.season_index(), true)
	Ties.set_feud(s.gd, s.db, dead_id, rival_id, s.season_index(), {"cause": {"reason": "duel"}})

	var gp_rec: Dictionary = GreatProjects.make_record(
		pred_home_id, 999, "", "tu_linh_dai_tran", 3,
		{"standing_state": GreatProjects.STANDING_INTACT, "patron_ids": {dead_id: true}}
	)
	s.db.put(GreatProjects.TABLE, gp_rec)
	var gp_id: String = str(gp_rec.id)
	s.sync_player()

	s._end_life("Tọa hóa", "", "old_age")
	var succ: Dictionary = s.succeed_heir(heir_id, {})
	assert_true(bool(succ.ok), "heir succession succeeded")

	# Partial MapKnowledge: knows predecessor's home & known major landmark, NOT hidden place.
	assert_true(s.knowledge != null, "heir has MapKnowledge")
	assert_true(s.knowledge.knows_place(pred_home_id), "heir knows predecessor's home place")
	assert_true(s.knowledge.knows_place(known_landmark_id), "heir knows predecessor's major landmark")
	assert_false(s.knowledge.knows_place(hidden_place_id), "heir does NOT inherit hidden secret places")

	# Lineage ties: 1..2 living ties carried forward (never includes heir itself), prioritizing feud/disciple!
	assert_true(s.past_ties.size() >= 1 and s.past_ties.size() <= 2, "heir carries forward 1..2 lineage ties (got %d)" % s.past_ties.size())
	var carried_ids: Array = s.past_ties.map(func(e): return str(e.get("id", "")))
	assert_false(carried_ids.has(heir_id), "lineage ties exclude heir itself")
	assert_true(carried_ids.has(rival_id), "predecessor's living rival/feud prioritized in lineage ties")

	# Great Project patronage lineage carried forward with lineage_patron_ids tag.
	var gp_after: Dictionary = s.db.get_record(GreatProjects.TABLE, gp_id)
	assert_true(bool(Dictionary(gp_after.get("patron_ids", {})).get(heir_id, false)), "heir inherits Great Project patron recognition")
	assert_eq(str(Dictionary(gp_after.get("lineage_patron_ids", {})).get(heir_id, "")), dead_id, "inherited patronage tagged as lineage_patron_ids")
	s.shutdown()


func test_fresh_achievement_gen2_karma_floor_and_heir_cost_unchanged() -> void:
	var gd: GameData = _small_gd()

	# 1. Opus guardrail: heir_cost MUST remain strictly unchanged [0, 1, 3, 6, 10].
	assert_eq(KarmicRules.heir_cost(gd, 0), 0, "heir_cost LK unchanged (0)")
	assert_eq(KarmicRules.heir_cost(gd, 1), 1, "heir_cost TC unchanged (1)")
	assert_eq(KarmicRules.heir_cost(gd, 2), 3, "heir_cost KD unchanged (3)")
	assert_eq(KarmicRules.heir_cost(gd, 3), 6, "heir_cost NA unchanged (6)")
	assert_eq(KarmicRules.heir_cost(gd, 4), 10, "heir_cost HT unchanged (10)")

	# 2. Pure unit tests on KarmicRules.fresh_achievement_karma & karma_earned:
	# Gen 1 non-heir gets 0 from fresh floor (preserves Gen 1 Formula A exact totals).
	var g1_res: Dictionary = KarmicRules.fresh_achievement_karma(
		gd, KarmicRules.MODE_CONTINUE, "thien_dinh", false, 1, false,
		{"major_quest_clear": ["q1"], "great_project_patronage": ["gp1"]}
	)
	assert_eq(int(g1_res.karma), 0, "Gen 1 non-heir receives 0 fresh-achievement floor bonus")

	# One-Life, Self-Made (tu_dinh), and cheated lives get 0.
	assert_eq(
		int(KarmicRules.fresh_achievement_karma(gd, KarmicRules.MODE_ONE_LIFE, "thien_dinh", false, 2, true, {"major_quest_clear": ["q1"]}).karma),
		0,
		"One-Life earns 0 fresh Karma"
	)
	assert_eq(
		int(KarmicRules.fresh_achievement_karma(gd, KarmicRules.MODE_CONTINUE, "tu_dinh", false, 2, true, {"major_quest_clear": ["q1"]}).karma),
		0,
		"Self-made earns 0 fresh Karma"
	)
	assert_eq(
		int(KarmicRules.fresh_achievement_karma(gd, KarmicRules.MODE_CONTINUE, "thien_dinh", true, 2, true, {"major_quest_clear": ["q1"]}).karma),
		0,
		"Cheated life earns 0 fresh Karma"
	)

	# Gen 2 heir at same realm (NA -> NA) with NO fresh milestones earns 0 (no double-pay on inherited realm!).
	assert_eq(
		KarmicRules.karma_earned(gd, KarmicRules.MODE_CONTINUE, "thien_dinh", false, 3, true, 3, 0, {}, 2, {}),
		0,
		"Gen 2 heir with no realm advance and no fresh milestones earns 0 Karma"
	)

	# Gen 2 heir with fresh GP patronage (+2) + Major quest (+1) + 1 fresh NA stage climb (+1) = +4!
	var g2_ms := {
		"great_project_patronage": ["gp_new"],
		"major_quest_clear": ["q_maj_1"],
		"na_ht_stage_climb": ["stage:p2:3:1"],
	}
	var g2_res: Dictionary = KarmicRules.fresh_achievement_karma(
		gd, KarmicRules.MODE_CONTINUE, "thien_dinh", false, 2, true, g2_ms, {}
	)
	assert_eq(int(g2_res.karma), 4, "Gen 2 fresh GP (+2) + Major quest (+1) + 1 NA stage climb (+1) = 4")
	var credited: Dictionary = {}
	for ck in Array(g2_res.newly_credited):
		credited[str(ck)] = true
	# Re-evaluating the exact same credited milestones pays 0 (no double-pay!).
	var g2_dup: Dictionary = KarmicRules.fresh_achievement_karma(
		gd, KarmicRules.MODE_CONTINUE, "thien_dinh", false, 3, true, g2_ms, credited
	)
	assert_eq(int(g2_dup.karma), 0, "already-credited milestones never pay twice")

	# 3. End-to-end session test: Gen 2 heir starting at NA Early (realm 3, stage 0).
	var s := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	s.player.realm_index = 4
	s.sync_player()
	var dead1: String = s.player.id
	var heir_na: String = _make_npc(s, "Nguyên Anh Đồ Đệ", 3, 180.0, 0)
	Ties.set_master(s.gd, s.db, heir_na, dead1, s.season_index())

	# Predecessor patronized gp_old -> inherited by heir -> must NOT pay fresh Karma!
	s.db.put(GreatProjects.TABLE, GreatProjects.make_record(
		s.player.home_id, 991, "", "tu_linh_dai_tran", 3,
		{"standing_state": GreatProjects.STANDING_INTACT, "patron_ids": {dead1: true}}
	))
	s._end_life("Tọa hóa", "", "old_age")
	s.karma = 10
	assert_true(bool(s.succeed_heir(heir_na, {}).ok), "Gen 2 NA Early heir succeeded")
	assert_eq(s.continue_generation, 2, "now in Gen 2")
	assert_eq(s.start_realm_this_life, 3, "started at NA")

	# Gen 2 heir climbs NA Early (stage 0) -> NA Mid (stage 1) AND completes a fresh Legendary quest (+2) -> total +3!
	s.player.stage = 1
	s.player.player_milestones["legendary_quest_completed"] = true
	var karma_before_g2_death: int = s.karma
	s._end_life("Tọa hóa", "", "old_age")
	# Inherited NA realm pays 0 realm_karma, inherited gp_old pays 0, fresh stage climb (+1) + fresh legendary quest (+2) = +3!
	assert_eq(s._last_death_karma_earned, 3, "Gen 2 heir earned +1 (NA stage climb) + +2 (legendary quest) = 3, zero double-pay on inherited realm/GP")
	assert_eq(s.karma, karma_before_g2_death + 3, "karma pool increased by 3")
	s.shutdown()


func test_old_save_without_escrow_fields_deserializes_and_succeeds_cleanly() -> void:
	var s := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	s.player.realm_index = 2
	var heir_id: String = _make_npc(s, "Đồ Đệ Cũ", 0, 24.0)
	Ties.set_master(s.gd, s.db, heir_id, s.player.id, s.season_index())
	s.sync_player()
	s._end_life("Tọa hóa", "", "old_age")

	# Strip w_succession_escrow from serialized save to simulate a pre-Wave-B4 save!
	var old_save: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var world_tbl: Dictionary = old_save.db.tables.world
	world_tbl.erase(_SessionSuccession.ESCROW_RECORD_ID)

	var s_old := GameSession.new(s.gd, s.llm, TestFixtures.tree(), CodexStore.new(""))
	s_old.ratings_background = false
	var lr: Dictionary = s_old.load_dict(old_save)
	assert_true(bool(lr.ok), "old save without w_succession_escrow loaded cleanly: %s" % str(lr.lines))
	assert_true(_SessionSuccession.get_abode_escrow(s_old).is_empty(), "abode_escrow defaults to {} on old save")
	assert_true(_SessionSuccession.get_ascension_heirlooms(s_old).is_empty(), "ascension_heirlooms defaults to [] on old save")

	var opts: Dictionary = s_old.succession_options()
	assert_true(Dictionary(opts.get("abode_escrow", {})).is_empty(), "succession_options abode_escrow safe default")
	var prev: Dictionary = _SessionSuccession.preview_heir_estate(s_old, heir_id, [])
	assert_true(bool(prev.ok), "preview_heir_estate works on old save")

	var succ: Dictionary = s_old.succeed_heir(heir_id, {})
	assert_true(bool(succ.ok), "succeed_heir succeeds cleanly on old save: %s" % str(succ.lines))
	assert_eq(s_old.player.id, heir_id, "heir took over cleanly from old save")
	s.shutdown()
	s_old.shutdown()


func test_unified_preview_heir_estate_protects_planted_herbs_and_rejects_non_candidate() -> void:
	var s := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	var abode_id: String = _open_player_abode(s, 3)
	var dead_id: String = s.player.id
	var heir_id: String = _make_npc(s, "Đồ Đệ Hợp Lệ", 1, 28.0)
	var stranger_id: String = _make_npc(s, "Người Lạ Không Phải Hậu Duệ", 1, 28.0)
	Ties.set_master(s.gd, s.db, heir_id, dead_id, s.season_index())

	# Plant 1 ordinary herb in cave abode + create 3 named artifacts.
	var planted_rec: Dictionary = s.items.herb("thanh_thao", 30.0)
	planted_rec["owner_id"] = dead_id
	planted_rec["plot"] = 0
	var planted_id: String = s.db.add("items", planted_rec)

	var named_ids: Array = []
	for i in range(3):
		var art: Dictionary = s.items.artifact(s.rng, 2, 3, "kim", "phi_kiem", "Bảo Kiếm %d" % i)
		art["owner_id"] = dead_id
		art["named"] = "b5_named_%d" % i
		art["tier"] = 2
		named_ids.append(s.db.add("items", art))
	s.sync_player()

	s._end_life("Tọa hóa", "", "old_age")

	# 1. preview_heir_estate MUST reject non-candidate living NPCs (Codex #19).
	var bad_prev: Dictionary = _SessionSuccession.preview_heir_estate(s, stranger_id, [])
	assert_false(bool(bad_prev.get("ok", true)), "preview_heir_estate rejects non-candidate stranger")
	assert_eq(str(bad_prev.get("reason", "")), "ineligible_heir", "reason == ineligible_heir")

	# 2. With inherit_abode_escrow = true, planted ordinary herb is reported separately in protected_planted_herb_ids
	# and does NOT consume any of the 3 heirloom slots or misc slots.
	var prev_with: Dictionary = _SessionSuccession.preview_heir_estate(s, heir_id, [], {"inherit_abode_escrow": true})
	assert_true(bool(prev_with.get("ok", false)), "preview with abode escrow succeeded")
	assert_true(Array(prev_with.get("protected_planted_herb_ids", [])).has(planted_id), "ordinary planted herb listed in protected_planted_herb_ids")
	assert_false(Array(prev_with.get("selected_heirloom_ids", [])).has(planted_id), "protected planted herb does NOT consume heirloom slot")
	assert_false(Array(prev_with.get("selected_misc_ids", [])).has(planted_id), "protected planted herb does NOT consume misc slot")
	assert_eq(Array(prev_with.get("selected_heirloom_ids", [])).size(), 3, "all 3 heirloom slots preserved alongside protected planted herb")

	# 3. With inherit_abode_escrow = false, planted herb is NOT in protected_planted_herb_ids.
	var prev_without: Dictionary = _SessionSuccession.preview_heir_estate(s, heir_id, [], {"inherit_abode_escrow": false})
	assert_true(bool(prev_without.get("ok", false)), "preview without abode escrow succeeded")
	assert_true(Array(prev_without.get("protected_planted_herb_ids", [])).is_empty(), "inherit_abode_escrow=false protects 0 planted herbs")

	# 4. Committing succeed_heir transfers the exact previewed heirlooms + protected planted herb!
	var succ: Dictionary = s.succeed_heir(heir_id, {"inherit_abode_escrow": true})
	assert_true(bool(succ.get("ok", false)), "succeed_heir succeeded")
	var heir_owned: Array = s.db.items_of(heir_id).map(func(it): return str(it.id))
	assert_true(heir_owned.has(planted_id), "committed estate includes protected planted herb")
	for nid in Array(prev_with.get("selected_heirloom_ids", [])):
		assert_true(heir_owned.has(str(nid)), "committed estate includes exact previewed heirloom %s" % str(nid))
	assert_eq(s.player.home_id, abode_id, "abode transferred cleanly")
	s.shutdown()


func test_legacy_gen2_heir_start_stage_baseline_and_dao_stele_karma_boon() -> void:
	# 1. Codex #18: active Gen 2+ heir save lacking w_succession_escrow baselines start_stage_this_life
	# conservatively to current stage once (0 unearned stage karma on immediate death, +1 on genuine climb).
	var s := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	s.player.realm_index = 4
	s.sync_player()
	var dead1: String = s.player.id
	var heir_na: String = _make_npc(s, "Nguyên Anh Hậu Kỳ Đồ Đệ", 3, 200.0, 2)
	Ties.set_master(s.gd, s.db, heir_na, dead1, s.season_index())
	s._end_life("Tọa hóa", "", "old_age")
	s.karma = 10
	assert_true(bool(s.succeed_heir(heir_na, {}).ok), "Gen 2 NA stage-2 heir succeeded")
	assert_eq(s.player.stage, 2, "heir starts at NA stage 2")

	# Strip w_succession_escrow to simulate a legacy pre-Wave-B4 active Gen 2 save!
	var legacy_save: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	(legacy_save.db.tables.world as Dictionary).erase(_SessionSuccession.ESCROW_RECORD_ID)

	# 1a. Reload and die immediately -> 0 unearned NA stage karma!
	var s_imm := GameSession.new(s.gd, s.llm, TestFixtures.tree(), CodexStore.new(""))
	s_imm.ratings_background = false
	assert_true(bool(s_imm.load_dict(legacy_save).ok), "legacy active Gen 2 save loaded")
	assert_eq(int(s_imm.db.peek_record("world", _SessionSuccession.ESCROW_RECORD_ID).get("start_stage_this_life", -1)), 2, "start_stage_this_life baselined to current stage 2")
	s_imm._end_life("Tọa hóa", "", "old_age")
	assert_eq(s_imm._last_death_karma_earned, 0, "immediate death earns 0 unearned NA stage karma")
	s_imm.shutdown()

	# 1b. Reload, climb stage 2 -> 3, save & reload again (baseline must NOT overwrite!), then die -> +1 fresh karma!
	var s_climb := GameSession.new(s.gd, s.llm, TestFixtures.tree(), CodexStore.new(""))
	s_climb.ratings_background = false
	assert_true(bool(s_climb.load_dict(legacy_save).ok), "legacy save loaded for climb test")
	s_climb.player.stage = 3
	s_climb.sync_player()
	var climbed_save: Dictionary = JSON.parse_string(JSON.stringify(s_climb.to_dict()))
	var s_climb2 := GameSession.new(s.gd, s.llm, TestFixtures.tree(), CodexStore.new(""))
	s_climb2.ratings_background = false
	assert_true(bool(s_climb2.load_dict(climbed_save).ok), "climbed save reloaded")
	assert_eq(int(s_climb2.db.peek_record("world", _SessionSuccession.ESCROW_RECORD_ID).get("start_stage_this_life", -1)), 2, "baseline preserved at 2 after climbing to 3")
	s_climb2._end_life("Tọa hóa", "", "old_age")
	assert_eq(s_climb2._last_death_karma_earned, 1, "genuine NA stage 2 -> 3 climb earns +1 fresh karma")
	s_climb2.shutdown()
	s_climb.shutdown()

	# 2. WB-P1-15 / Codex #22: dao_stele_karma_boons >= 1 awards +1 capped Karma once per life (even with 2 revisits).
	var s_stele := GameSession.new(s.gd, s.llm, TestFixtures.tree(), CodexStore.new(""))
	s_stele.ratings_background = false
	assert_true(bool(s_stele.load_dict(legacy_save).ok), "loaded active Gen 2 heir for Dao Stele test")
	EventStore.set_var(s_stele.db, s_stele.player.id, "dao_stele_karma_boons", 2)
	var k_before: int = s_stele.karma
	s_stele._end_life("Tọa hóa", "", "old_age")
	assert_eq(s_stele._last_death_karma_earned, 1, "dao_stele_karma_boons=2 awards exactly +1 capped Karma once per life")
	assert_eq(s_stele.karma, k_before + 1, "karma pool credited +1 for Dao Stele boon")
	s_stele.shutdown()
	s.shutdown()


func test_preview_heir_estate_populates_reattune_fee_and_affordability() -> void:
	# Case 1: Unaffordable when heir purse + inherited purse < reattune_fee_lt (WC-P1-11).
	var s_poor := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	var _abode_poor: String = _open_player_abode(s_poor, 3)
	s_poor.player.linh_thach = 0
	var heir_poor: String = _make_npc(s_poor, "Hậu Duệ Thanh Bần", 1, 26.0)
	var hp_rec: Dictionary = s_poor.db.get_record("people", heir_poor)
	hp_rec["linh_thach"] = 0
	s_poor.db.put("people", hp_rec)
	if s_poor.db.count(WorldEconomy.TABLE) > 0:
		var bal_p: float = MoneyLedger.new(s_poor.db).balance("npc:%s" % heir_poor)
		if bal_p > 0.0:
			MoneyLedger.new(s_poor.db).burn("npc:%s" % heir_poor, bal_p, "test_drain")
	Ties.set_master(s_poor.gd, s_poor.db, heir_poor, s_poor.player.id, s_poor.season_index())
	s_poor.sync_player()
	s_poor._end_life("Tọa hóa", "", "old_age")

	var prev_poor: Dictionary = _SessionSuccession.preview_heir_estate(s_poor, heir_poor, [])
	assert_true(bool(prev_poor.get("ok", false)), "preview_heir_estate succeeded for poor heir")
	var fee_poor: int = int(prev_poor.get("reattune_fee_lt", 0))
	assert_true(fee_poor > 0, "preview_heir_estate populates positive reattune_fee_lt (%d)" % fee_poor)
	assert_false(bool(prev_poor.get("reattune_affordable", true)), "reattune_affordable == false when heir_total_lt < fee")
	var esc_poor: Dictionary = Dictionary(prev_poor.get("abode_escrow", {}))
	assert_eq(int(esc_poor.get("reattune_fee_lt", -1)), fee_poor, "abode_escrow mirrors reattune_fee_lt")
	assert_false(bool(esc_poor.get("reattune_affordable", true)), "abode_escrow mirrors reattune_affordable == false")
	var opts_poor: Dictionary = s_poor.succession_options()
	assert_eq(int(opts_poor.get("abode_reattune_fee_lt", -1)), fee_poor, "succession_options exposes abode_reattune_fee_lt")
	s_poor.shutdown()

	# Case 2: Affordable via inherited purse + heir own purse, matching committed fee_paid 1:1.
	var s_rich := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8401)
	var _abode_rich: String = _open_player_abode(s_rich, 3)
	s_rich.player.linh_thach = 50000
	var heir_rich: String = _make_npc(s_rich, "Hậu Duệ Kế Nghiệp", 1, 28.0)
	Ties.set_master(s_rich.gd, s_rich.db, heir_rich, s_rich.player.id, s_rich.season_index())
	s_rich.sync_player()
	s_rich._end_life("Tọa hóa", "", "old_age")

	var prev_rich: Dictionary = _SessionSuccession.preview_heir_estate(s_rich, heir_rich, [])
	assert_true(bool(prev_rich.get("ok", false)), "preview_heir_estate succeeded for rich estate")
	var fee_rich: int = int(prev_rich.get("reattune_fee_lt", 0))
	assert_true(fee_rich > 0, "positive reattune_fee_lt (%d)" % fee_rich)
	assert_true(int(prev_rich.get("purse_inherited", 0)) > 0, "predecessor purse inherited")
	assert_eq(
		int(prev_rich.get("heir_total_lt", -1)),
		int(prev_rich.get("heir_own_lt", 0)) + int(prev_rich.get("purse_inherited", 0)),
		"heir_total_lt sums heir_own_lt + purse_inherited"
	)
	assert_true(bool(prev_rich.get("reattune_affordable", false)), "reattune_affordable == true when heir_total_lt >= fee")
	var succ_rich: Dictionary = s_rich.succeed_heir(heir_rich, {"reattune_abode_escrow": true})
	assert_true(bool(succ_rich.get("ok", false)), "succeed_heir reattune succeeded: %s" % str(succ_rich.lines))
	var tr_rich: Dictionary = Dictionary(succ_rich.get("abode_escrow_transfer", {}))
	assert_true(bool(tr_rich.get("reattuned", false)), "reattunement committed")
	assert_eq(int(tr_rich.get("fee_paid", -1)), fee_rich, "committed fee_paid matches previewed reattune_fee_lt 1:1")
	s_rich.shutdown()


func test_estate_settlement_zero_items_overflow_reattune_fee_and_player_successor_filter() -> void:
	var gd: GameData = _small_gd()

	# 1. Pure abode_reattune_fee scaling & floor guards.
	assert_eq(_SessionSuccession.abode_reattune_fee(null, 1, 0), 1, "null gd floors reattune fee at 1")
	var fee_g1_r0: int = _SessionSuccession.abode_reattune_fee(gd, 1, 0, 0.0, {})
	var fee_g1_r3: int = _SessionSuccession.abode_reattune_fee(gd, 1, 3, 0.0, {})
	var fee_g3_r3: int = _SessionSuccession.abode_reattune_fee(gd, 3, 3, 0.0, {})
	var fee_g5_r3: int = _SessionSuccession.abode_reattune_fee(gd, 5, 3, 0.0, {})
	var fee_g3_r3_tho: int = _SessionSuccession.abode_reattune_fee(gd, 3, 3, 80.0, {})
	var fee_g3_r3_arr: int = _SessionSuccession.abode_reattune_fee(gd, 3, 3, 0.0, {"tu_linh": 2})
	assert_eq(fee_g1_r0, 1, "realm 0 grade 1 reattune fee floors cleanly at 1")
	assert_true(fee_g3_r3 > fee_g1_r3, "higher abode grade scales reattune fee upward above 1-LT floor")
	assert_true(fee_g1_r3 > fee_g1_r0, "higher heir realm scales reattune fee upward")
	assert_true(fee_g3_r3_tho < fee_g3_r3, "Earth purity discounts reattune fee")
	assert_true(fee_g3_r3_arr > fee_g3_r3, "installed formations add to reattune fee")
	assert_eq(
		_SessionSuccession.abode_reattune_fee(gd, 0, 3, 0.0, {}),
		fee_g1_r3,
		"out-of-range grade 0 clamps cleanly to grade 1"
	)
	assert_eq(
		_SessionSuccession.abode_reattune_fee(gd, 9, 3, 0.0, {}),
		fee_g5_r3,
		"out-of-range grade 9 clamps cleanly to grade 5"
	)

	# 2. baseline_legacy_heir_start_stage writes once and clamps negatives to 0.
	var db_b := WorldDB.new()
	_SessionSuccession.baseline_legacy_heir_start_stage(db_b, 2)
	assert_eq(int(db_b.peek_record("world", _SessionSuccession.ESCROW_RECORD_ID).get("start_stage_this_life", -1)), 2, "baseline sets start_stage_this_life == 2")
	_SessionSuccession.baseline_legacy_heir_start_stage(db_b, 4)
	assert_eq(int(db_b.peek_record("world", _SessionSuccession.ESCROW_RECORD_ID).get("start_stage_this_life", -1)), 2, "second call never overwrites existing baseline")
	var db_neg := WorldDB.new()
	_SessionSuccession.baseline_legacy_heir_start_stage(db_neg, -3)
	assert_eq(int(db_neg.peek_record("world", _SessionSuccession.ESCROW_RECORD_ID).get("start_stage_this_life", -1)), 0, "negative stage clamps to 0")

	# 3. Inheritance.find_eligible_player_successor filters dead, compacted/wrong-sect, expelled, low-rank, and excluded heirs.
	var db_s := WorldDB.new()
	var sect := {"id": "s_main", "name": "Thanh Vân Tông", "kind": "great", "status": "active", "members": []}
	db_s.put("sects", sect)
	var dead_pl := {"id": "p_dead", "is_player": true, "alive": false, "sect_id": "s_main", "sect_rank": "truong_lao", "realm_index": 3}
	var wrong_sect_pl := {"id": "p_other", "is_player": true, "alive": true, "sect_id": "s_other", "sect_rank": "truong_lao", "realm_index": 3}
	var low_rank_pl := {"id": "p_low", "is_player": true, "alive": true, "sect_id": "s_main", "sect_rank": "noi_mon", "realm_index": 3}
	var expelled_pl := {"id": "p_exp", "is_player": true, "alive": true, "sect_id": "s_main", "sect_rank": "truong_lao", "realm_index": 3}
	var good_pl := {"id": "p_good", "is_player": true, "alive": true, "sect_id": "s_main", "sect_rank": "truong_lao", "realm_index": 3}
	for rec in [dead_pl, wrong_sect_pl, low_rank_pl, expelled_pl, good_pl]:
		db_s.put("people", rec)
	db_s.put("standing", {"id": "s_main:p_dead", "sect": "s_main", "person": "p_dead", "standing": 80.0, "contribution": 2000})
	db_s.put("standing", {"id": "s_main:p_low", "sect": "s_main", "person": "p_low", "standing": 80.0, "contribution": 2000})
	db_s.put("standing", {"id": "s_main:p_exp", "sect": "s_main", "person": "p_exp", "standing": 80.0, "expelled_from_sect": true})
	db_s.put("standing", {"id": "s_main:p_good", "sect": "s_main", "person": "p_good", "standing": 75.0, "contribution": 2000})
	# Passing dead/wrong-sect/low-rank/expelled explicitly in living_list still filters all of them out.
	assert_true(
		Inheritance.find_eligible_player_successor(db_s, gd, sect, "", [dead_pl, wrong_sect_pl, low_rank_pl, expelled_pl]).is_empty(),
		"dead, wrong-sect, low-rank, and expelled players are all filtered out"
	)
	assert_eq(
		str(Inheritance.find_eligible_player_successor(db_s, gd, sect, "").get("id", "")),
		"p_good",
		"eligible living player Elder selected cleanly"
	)
	assert_true(
		Inheritance.find_eligible_player_successor(db_s, gd, sect, "p_good").is_empty(),
		"exclude_id filters out matching player cleanly"
	)

	# 4. settle_continue_heir_estate: zero-item predecessor settles purse cleanly without errors.
	var s_zero := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8405)
	var dead_z: String = s_zero.player.id
	var heir_z: String = _make_npc(s_zero, "Hậu Duệ Không Vật", 1, 24.0)
	Ties.set_master(s_zero.gd, s_zero.db, heir_z, dead_z, s_zero.season_index())
	for it in s_zero.db.items_of(dead_z):
		s_zero.db.remove("items", str(it.id))
	s_zero.player.equipped = []
	s_zero.player.linh_thach = 1000
	s_zero.sync_player()
	s_zero._end_life("Tọa hóa", "", "old_age")
	var heir_lt_before: int = int(s_zero.db.peek_record("people", heir_z).get("linh_thach", 0))
	var heir_items_before: int = s_zero.db.items_of(heir_z).size()
	_SessionSuccession.settle_continue_heir_estate(s_zero, dead_z, heir_z, [])
	s_zero.db.sync_purse(heir_z)
	assert_true(int(s_zero.db.peek_record("people", heir_z).get("linh_thach", 0)) > heir_lt_before, "zero-item settlement transfers purse share to heir")
	assert_eq(s_zero.db.items_of(heir_z).size(), heir_items_before, "zero-item settlement transfers 0 items cleanly")
	s_zero.shutdown()

	# 5. settle_continue_heir_estate: >3 priority heirloom items strictly capped at 3 heirlooms (overflow excluded).
	var s_ov := _make_session(KarmicRules.MODE_CONTINUE, "tan_tu", 8406)
	var dead_o: String = s_ov.player.id
	var heir_o: String = _make_npc(s_ov, "Hậu Duệ Chọn Quá Mức", 2, 26.0)
	Ties.set_master(s_ov.gd, s_ov.db, heir_o, dead_o, s_ov.season_index())
	for it in s_ov.db.items_of(dead_o):
		s_ov.db.remove("items", str(it.id))
	var prio_ids: Array = []
	for i in range(5):
		var art: Dictionary = s_ov.items.artifact(rng(8410 + i), 1, 2, "kim", "phi_kiem", "Ưu Tiên %d" % i)
		art["owner_id"] = dead_o
		art["tier"] = 1
		art["unique"] = true
		prio_ids.append(s_ov.db.add("items", art))
	s_ov.player.equipped = []
	s_ov.sync_player()
	s_ov._end_life("Tọa hóa", "", "old_age")
	var prev_ov: Dictionary = _SessionSuccession.preview_heir_estate(s_ov, heir_o, prio_ids)
	assert_true(bool(prev_ov.get("ok", false)), "overflow priority preview ok")
	assert_eq(Array(prev_ov.get("selected_heirloom_ids", [])), prio_ids.slice(0, 3), "preview selects first 3 priority heirlooms in order")
	var rej_ov: Array = Array(prev_ov.get("rejected_priorities", []))
	assert_eq(rej_ov.size(), 2, "preview rejects 4th and 5th overflow priorities")
	assert_eq(str(Dictionary(rej_ov[0]).get("reason", "")), "cap_reached", "4th priority rejected with cap_reached")
	assert_eq(str(Dictionary(rej_ov[1]).get("reason", "")), "cap_reached", "5th priority rejected with cap_reached")
	_SessionSuccession.settle_continue_heir_estate(s_ov, dead_o, heir_o, prio_ids)
	var heir_o_ids: Array = s_ov.db.items_of(heir_o).map(func(it): return str(it.id))
	var got_prio: int = 0
	for pid in prio_ids:
		if heir_o_ids.has(pid):
			got_prio += 1
	assert_eq(got_prio, 3, "overflow priority_item_ids (5 passed) strictly capped at 3 heirlooms")
	assert_true(heir_o_ids.has(prio_ids[0]) and heir_o_ids.has(prio_ids[1]) and heir_o_ids.has(prio_ids[2]), "first 3 priority items inherited in order")
	assert_false(heir_o_ids.has(prio_ids[3]) or heir_o_ids.has(prio_ids[4]), "4th and 5th overflow priority items excluded")
	s_ov.shutdown()


func _make_minimal_continue_econ_session(seed_v: int) -> GameSession:
	var gd: GameData = _small_gd()
	var db: WorldDB = TestFixtures.minimal_world([
		{
			"id": "l_mkt",
			"name": "Linh Thị",
			"type": "thanh",
			"kind": "city",
			"region_id": "r1",
			"density": 1.5,
			"market": true,
			"holder": "s_mkt",
			"sect_id": "s_mkt",
		},
	])
	db.put("sects", {
		"id": "s_mkt",
		"name": "Thị Tông",
		"kind": "great",
		"status": "active",
		"state": "steady",
		"treasury": 100000.0,
		"hq_place_id": "l_mkt",
		"dials": {"openness": 3, "tax": 2},
		"levels": {"holdings": 2, "trade": 2, "military": 2},
		"members": [],
		"regions": ["r1"],
	})
	db.get_record("regions", "r1")["holder"] = "s_mkt"
	db.put(WorldEconomy.TABLE, {
		"id": WorldEconomy.market_id("s_mkt"),
		"sect_id": "s_mkt",
		"hub_place_id": "l_mkt",
		"primary_market_place_id": "l_mkt",
		"regions": {"r1": {"acc": 1.0}},
		"classes": {},
		"crafted": {},
		"pool_start_of_season": 50000.0,
		"turnover_player": 0.0,
		"player": {},
	})
	db.put(MoneyLedger.TABLE, {"id": "pool:s_mkt", "balance": 50000.0})
	db.put(MoneyLedger.TABLE, {"id": "stash:s_mkt", "balance": 5000.0})
	db.put(MoneyLedger.TABLE, {"id": "m_stipends", "by_sect": {}})
	var s: GameSession = track_session(TestFixtures.minimal_session(seed_v, db, gd))
	s.playthrough_mode = KarmicRules.MODE_CONTINUE
	s.player.realm_index = 2
	s.player.location_id = "l_mkt"
	s.player.home_id = "l_mkt"
	s.sync_player()
	return s


func test_minimal_session_settle_continue_heir_exact_purse_items_and_dead_heir_fallback() -> void:
	# 1. Exact purse parity + exact item-set equality + MoneyLedger gap == 0.
	var s: GameSession = _make_minimal_continue_econ_session(8420)
	var dead_id: String = s.player.id
	s.player.linh_thach = 3000

	var heir_c: Character = TestFixtures.character({"kim": 60}, 50, 1, 0)
	heir_c.name = "Hậu Duệ Chính Xác"
	heir_c.is_player = false
	heir_c.location_id = "l_mkt"
	heir_c.home_id = "l_mkt"
	heir_c.linh_thach = 250
	var heir_id: String = s.db.add("people", heir_c.to_dict())
	Ties.set_master(s.gd, s.db, heir_id, dead_id, s.season_index())

	# Seed 1 starter item on heir, plus 4 heirloom artifacts, 6 misc herbs, and 1 bound artifact on predecessor.
	var r_gen: RandomNumberGenerator = rng(8420)
	var heir_orig: Dictionary = s.items.herb("thanh_thao", 5.0)
	heir_orig["owner_id"] = heir_id
	var heir_orig_id: String = s.db.add("items", heir_orig)

	for i in range(4):
		var art: Dictionary = s.items.artifact(r_gen, 2, 3, "kim", "phi_kiem", "Kế Thừa Kiếm %d" % i)
		art["owner_id"] = dead_id
		art["tier"] = 2
		art["named"] = "min_named_%d" % i
		s.db.add("items", art)
	for j in range(6):
		var hb: Dictionary = s.items.herb("thanh_thao", 10.0 + float(j))
		hb["owner_id"] = dead_id
		s.db.add("items", hb)
	var bnd: Dictionary = s.items.artifact(r_gen, 2, 4, "hoa", "phi_kiem", "Khóa Hồn Kiếm")
	bnd["owner_id"] = dead_id
	bnd["bound"] = true
	var bound_id: String = s.db.add("items", bnd)
	s.sync_player()

	var ledger := MoneyLedger.new(s.db, s.player)
	ledger.open_season()
	s._end_life("Tọa hóa", "", "old_age")

	var prev: Dictionary = _SessionSuccession.preview_heir_estate(s, heir_id, [])
	assert_true(bool(prev.get("ok", false)), "preview_heir_estate succeeded on minimal_session")
	var expected_inherited: int = int(prev.get("purse_inherited", -1))
	assert_true(expected_inherited > 0, "preview reports positive purse_inherited")
	var heir_lt_before: int = int(floor(s.db.peek_purse(heir_id)))
	assert_eq(heir_lt_before, 250, "precondition: heir starts with 250 LT")

	var expected_items: Array = [heir_orig_id]
	for iid in Array(prev.get("selected_heirloom_ids", [])):
		expected_items.append(str(iid))
	for mid in Array(prev.get("misc_item_ids", [])):
		expected_items.append(str(mid))
	expected_items.sort()

	_SessionSuccession.settle_continue_heir_estate(s, dead_id, heir_id, [])
	s.db.sync_purse(heir_id)
	var heir_lt_after: int = int(s.db.peek_record("people", heir_id).get("linh_thach", -1))
	assert_eq(heir_lt_after, heir_lt_before + expected_inherited, "heir purse rises by EXACT preview.purse_inherited")
	assert_eq(s.player.linh_thach, 0, "predecessor purse fully settled (tax + remainder)")

	var actual_items: Array = s.db.items_of(heir_id).map(func(it): return str(it.id))
	actual_items.sort()
	assert_eq(actual_items, expected_items, "heir items EXACTLY equal starter + previewed heirlooms + previewed misc")
	assert_false(actual_items.has(bound_id), "bound artifact excluded from heir items")
	assert_true(s.db.items_of(dead_id).is_empty(), "zero items remain owned by dead predecessor")
	assert_near(float(ledger.season_check().gap), 0.0, 1e-6, "MoneyLedger conservation gap == 0 after heir estate settlement")

	# 2. Dead-heir fallback: kill designated heir before settle_continue_heir_estate -> clean fallback, 0 leak, 0 orphans.
	var s_fb: GameSession = _make_minimal_continue_econ_session(8421)
	var dead_fb: String = s_fb.player.id
	s_fb.player.linh_thach = 2400

	var heir_fb_c: Character = TestFixtures.character({"moc": 60}, 50, 1, 0)
	heir_fb_c.name = "Hậu Duệ Tử Nạn"
	heir_fb_c.is_player = false
	heir_fb_c.location_id = "l_mkt"
	heir_fb_c.home_id = "l_mkt"
	heir_fb_c.linh_thach = 100
	var heir_fb_id: String = s_fb.db.add("people", heir_fb_c.to_dict())
	Ties.set_master(s_fb.gd, s_fb.db, heir_fb_id, dead_fb, s_fb.season_index())

	var r_fb: RandomNumberGenerator = rng(8421)
	var tracked_ids: Array = []
	for i in range(2):
		var a_fb: Dictionary = s_fb.items.artifact(r_fb, 1, 2, "kim", "phi_kiem", "Di Vật %d" % i)
		a_fb["owner_id"] = dead_fb
		tracked_ids.append(s_fb.db.add("items", a_fb))
	var h_fb: Dictionary = s_fb.items.herb("thanh_thao", 20.0)
	h_fb["owner_id"] = dead_fb
	tracked_ids.append(s_fb.db.add("items", h_fb))
	s_fb.sync_player()

	s_fb._end_life("Tọa hóa", "", "old_age")
	assert_true(s_fb._last_death_estate_held, "precondition: Continue estate held before settlement")

	# Kill the designated heir before settle_continue_heir_estate runs!
	var h_fb_rec: Dictionary = s_fb.db.get_record("people", heir_fb_id)
	h_fb_rec["alive"] = false
	s_fb.db.put("people", h_fb_rec)
	s_fb.db.mark_dead(heir_fb_id)

	var ledger_fb := MoneyLedger.new(s_fb.db, s_fb.player)
	ledger_fb.open_season()
	var stash_before: float = ledger_fb.balance("stash:s_mkt")

	_SessionSuccession.settle_continue_heir_estate(s_fb, dead_fb, heir_fb_id, [])

	assert_false(s_fb._last_death_estate_held, "dead-heir fallback cleared _last_death_estate_held")
	assert_eq(s_fb.player.linh_thach, 0, "dead-heir fallback drained predecessor purse cleanly")
	assert_eq(int(s_fb.db.peek_record("people", heir_fb_id).get("linh_thach", -1)), 100, "dead heir purse untouched")
	assert_true(ledger_fb.balance("stash:s_mkt") > stash_before, "heirless non-burned purse share routed into market stash")
	assert_near(float(ledger_fb.season_check().gap), 0.0, 1e-6, "MoneyLedger conservation gap == 0 on dead-heir fallback (zero money leak)")
	assert_true(s_fb.db.items_of(dead_fb).is_empty(), "dead predecessor owns 0 remaining items")
	assert_true(s_fb.db.items_of(heir_fb_id).is_empty(), "dead heir owns 0 inherited items")
	for tid in tracked_ids:
		var it_after: Dictionary = s_fb.db.peek_record("items", str(tid))
		if not it_after.is_empty():
			var own_after: String = str(it_after.get("owner_id", ""))
			assert_true(own_after != "" and own_after != dead_fb and own_after != heir_fb_id, "item %s cleanly settled with non-orphaned owner '%s'" % [str(tid), own_after])
