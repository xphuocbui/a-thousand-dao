extends DaoTestSuite
## Phase B (Lane B1) unit tests for:
## 1. Inheritance.heir_of() priority: living dao_lu spouse -> strongest living kin -> disciple -> master -> sect_successor -> "".
## 2. Inheritance.settle_sect_leader() bloodline/kin weighting in hereditary_clan sects vs open sects.
## 3. InteractionService._ripple_clan_attitude() positive & negative attitude ripples to living dao_lu spouses.


func _make_session() -> GameSession:
	var gd := game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	s.ratings_background = false
	s.new_game(5151, {"mode": "roll", "name": "Hàn Minh", "gender": "male", "origin": "tan_tu"})
	s.pending_event = {}
	s.player.age = 24.0
	s.player.realm_index = 1
	s.sync_player()
	return s


func _add_person(db: WorldDB, spec: Dictionary) -> Dictionary:
	var rec := {
		"name": str(spec.get("name", "Vô Danh")),
		"alive": bool(spec.get("alive", true)),
		"is_beast": bool(spec.get("is_beast", false)),
		"is_player": bool(spec.get("is_player", false)),
		"realm_index": int(spec.get("realm_index", 1)),
		"stage": int(spec.get("stage", 0)),
		"sect_id": str(spec.get("sect_id", "")),
		"sect_rank": str(spec.get("sect_rank", "")),
		"master_id": str(spec.get("master_id", "")),
		"parent_id": str(spec.get("parent_id", "")),
		"attitude": int(spec.get("attitude", 0)),
	}
	var pid: String = db.add("people", rec)
	return db.get_record("people", pid)


# --- 1. Inheritance.heir_of(): dao_lu & kin priority before disciple / master / sect_successor ------------------------


func test_heir_of_prioritizes_living_dao_lu_then_kin_before_disciple_master_and_sect() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 4800)

	var sid: String = db.add("sects", {"name": "Thải Chi Cốc", "status": "active", "marriage_policy": "open"})
	var dead: Dictionary = _add_person(db, {"name": "Nghiêm Trưởng Lão", "alive": false, "realm_index": 2, "sect_id": sid, "sect_rank": "truong_lao"})
	var spouse: Dictionary = _add_person(db, {"name": "Bạch Đạo Lữ", "alive": true, "realm_index": 1, "sect_id": sid, "sect_rank": "noi_mon"})
	var kin_weak: Dictionary = _add_person(db, {"name": "Nghiêm Tiểu Đệ", "alive": true, "realm_index": 0, "sect_id": sid, "sect_rank": "ngoai_mon"})
	var kin_strong: Dictionary = _add_person(db, {"name": "Nghiêm Kế Thừa", "alive": true, "realm_index": 2, "sect_id": sid, "sect_rank": "noi_mon"})
	var disc: Dictionary = _add_person(db, {"name": "Tô Đệ Tử", "alive": true, "realm_index": 3, "sect_id": sid, "sect_rank": "truong_lao", "master_id": str(dead.id)})
	var master: Dictionary = _add_person(db, {"name": "Lão Sư Phụ", "alive": true, "realm_index": 3, "sect_id": sid, "sect_rank": "truong_lao"})
	dead["master_id"] = str(master.id)
	db.put("people", dead)
	var sect_peer: Dictionary = _add_person(db, {"name": "Đồng Môn Trưởng Lão", "alive": true, "realm_index": 3, "sect_id": sid, "sect_rank": "truong_lao"})

	Ties.add_pinned(gd, db, str(dead.id), str(spouse.id), "dao_lu", 4800, true)
	Ties.add_pinned(gd, db, str(dead.id), str(kin_weak.id), "kin", 4800, true)
	Ties.add_pinned(gd, db, str(dead.id), str(kin_strong.id), "kin", 4800, true)

	# 1. Living dao_lu spouse inherits first, even if weaker than kin/disciple/master/sect peer.
	assert_eq(
		Inheritance.heir_of(db, gd, dead),
		str(spouse.id),
		"living dao_lu spouse inherits unbound items before kin, disciple, master, or sect successor"
	)

	# 2. If dao_lu spouse is dead, strongest living kin inherits before disciple/master/sect_successor.
	spouse["alive"] = false
	db.put("people", spouse)
	assert_eq(
		Inheritance.heir_of(db, gd, dead),
		str(kin_strong.id),
		"strongest living kin inherits when no living dao_lu exists"
	)

	# 3. If all kin are dead, falls back cleanly to living disciple -> living master -> sect_successor -> "".
	kin_strong["alive"] = false
	kin_weak["alive"] = false
	db.put("people", kin_strong)
	db.put("people", kin_weak)
	assert_eq(Inheritance.heir_of(db, gd, dead), str(disc.id), "living disciple inherits after dao_lu and kin")

	disc["alive"] = false
	db.put("people", disc)
	assert_eq(Inheritance.heir_of(db, gd, dead), str(master.id), "living master inherits after disciple")

	master["alive"] = false
	db.put("people", master)
	assert_eq(Inheritance.heir_of(db, gd, dead), str(sect_peer.id), "sect_successor inherits when close ties are gone")

	sect_peer["alive"] = false
	db.put("people", sect_peer)
	assert_eq(Inheritance.heir_of(db, gd, dead), "", "returns empty string (Lost) when no living heir exists")


func test_heir_of_recognizes_parent_child_kin_without_ties_record() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 4800)

	var dead: Dictionary = _add_person(db, {"name": "Vương Gia Chủ", "alive": false, "realm_index": 1})
	var child: Dictionary = _add_person(db, {"name": "Vương Hậu Duệ", "alive": true, "realm_index": 0, "parent_id": str(dead.id)})
	assert_eq(
		Inheritance.heir_of(db, gd, dead),
		str(child.id),
		"living child linked via parent_id inherits unbound items instead of leaving them Lost"
	)


# --- 2. Inheritance.settle_sect_leader(): hereditary_clan bloodline priority -----------------------------------------


func test_settle_sect_leader_weights_bloodline_kin_in_hereditary_clan_sects() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	Ties.set_now(db, 4800)

	# Case A: hereditary_clan sect — Trúc Cơ (realm 1) kin heir vs Kết Đan (realm 2) non-kin elder.
	# Bloodline +1 realm tier bonus + tie-break selects the clan heir!
	var clan_sid: String = db.add("sects", {
		"name": "Chân Kim Các",
		"status": "active",
		"marriage_policy": "hereditary_clan",
		"leader_id": "",
	})
	var dead_head: Dictionary = _add_person(db, {"name": "Tưởng Bách Luyện", "alive": false, "realm_index": 2, "sect_id": clan_sid, "sect_rank": "tong_chu"})
	var clan_sect: Dictionary = db.get_record("sects", clan_sid)
	clan_sect["leader_id"] = str(dead_head.id)
	db.put("sects", clan_sect)

	var kin_heir: Dictionary = _add_person(db, {"name": "Tưởng Ngọc Cân", "alive": true, "realm_index": 1, "stage": 2, "sect_id": clan_sid, "sect_rank": "chap_su"})
	var outsider_elder: Dictionary = _add_person(db, {"name": "Hàn Ngoại Trưởng Lão", "alive": true, "realm_index": 2, "stage": 1, "sect_id": clan_sid, "sect_rank": "truong_lao"})
	Ties.add_pinned(gd, db, str(dead_head.id), str(kin_heir.id), "kin", 4800, true)

	var next_clan: String = Inheritance.settle_sect_leader(gd, db, dead_head)
	assert_eq(next_clan, str(kin_heir.id), "hereditary_clan sect elects bloodline kin heir within 1 realm of outsider elder")
	assert_eq(str(db.get_record("sects", clan_sid).get("leader_id", "")), str(kin_heir.id), "sect leader_id updated to kin heir")
	assert_eq(str(db.get_record("people", str(kin_heir.id)).get("sect_rank", "")), "tong_chu", "kin heir promoted to tong_chu")

	# Case B: hereditary_clan sect where kin heir is 2 realms weaker (Luyện Khí 0 vs Kết Đan 2) -> outsider steps in!
	var clan2_sid: String = db.add("sects", {
		"name": "Thải Chi Cốc",
		"status": "active",
		"marriage_policy": "hereditary_clan",
		"leader_id": "",
	})
	var dead_head2: Dictionary = _add_person(db, {"name": "Nghiêm Cốc Chủ", "alive": false, "realm_index": 2, "sect_id": clan2_sid, "sect_rank": "tong_chu"})
	var clan2_sect: Dictionary = db.get_record("sects", clan2_sid)
	clan2_sect["leader_id"] = str(dead_head2.id)
	db.put("sects", clan2_sect)

	var kin_novice: Dictionary = _add_person(db, {"name": "Nghiêm Ấu Đồng", "alive": true, "realm_index": 0, "sect_id": clan2_sid, "sect_rank": "ngoai_mon"})
	var kd_elder: Dictionary = _add_person(db, {"name": "Diệp Kết Đan", "alive": true, "realm_index": 2, "sect_id": clan2_sid, "sect_rank": "truong_lao"})
	Ties.add_pinned(gd, db, str(dead_head2.id), str(kin_novice.id), "kin", 4800, true)

	var next_clan2: String = Inheritance.settle_sect_leader(gd, db, dead_head2)
	assert_eq(next_clan2, str(kd_elder.id), "outsider 2+ realms stronger still succeeds when clan kin is only Qi Refining")
	assert_false(next_clan2 == str(kin_novice.id))

	# Case C: open sect — standard sect_successor picks the stronger non-kin elder over weaker kin.
	var open_sid: String = db.add("sects", {
		"name": "Thiên Xu Tông",
		"status": "active",
		"marriage_policy": "open",
		"leader_id": "",
	})
	var open_dead: Dictionary = _add_person(db, {"name": "Đoàn Tông Chủ", "alive": false, "realm_index": 2, "sect_id": open_sid, "sect_rank": "tong_chu"})
	var open_sect: Dictionary = db.get_record("sects", open_sid)
	open_sect["leader_id"] = str(open_dead.id)
	db.put("sects", open_sect)

	var open_kin: Dictionary = _add_person(db, {"name": "Đoàn Hậu Bối", "alive": true, "realm_index": 1, "sect_id": open_sid, "sect_rank": "chap_su"})
	var open_elder: Dictionary = _add_person(db, {"name": "Phương Trưởng Lão", "alive": true, "realm_index": 2, "sect_id": open_sid, "sect_rank": "truong_lao"})
	Ties.add_pinned(gd, db, str(open_dead.id), str(open_kin.id), "kin", 4800, true)

	var next_open: String = Inheritance.settle_sect_leader(gd, db, open_dead)
	assert_eq(next_open, str(open_elder.id), "open sect follows standard rank/realm succession rather than bloodline")
	assert_false(next_open == str(outsider_elder.id))


# --- 3. InteractionService._ripple_clan_attitude(): positive & negative dao_lu spouse ripple -------------------------


func test_ripple_clan_attitude_propagates_positive_and_negative_shifts_to_dao_lu_spouse() -> void:
	var s := _make_session()
	var season_now: int = s.season_index()

	var target: Dictionary = _add_person(s.db, {"name": "Đinh Văn Tắc", "alive": true, "attitude": 20})
	var spouse: Dictionary = _add_person(s.db, {"name": "Liễu Tây Sa", "alive": true, "attitude": 10})
	var kin_list: Array = []
	for i in range(7):
		var krec: Dictionary = _add_person(s.db, {"name": "Đinh Tộc Nhân %d" % i, "alive": true, "attitude": 5})
		Ties.add_pinned(s.gd, s.db, str(target.id), str(krec.id), "kin", season_now, true)
		kin_list.append(krec)

	assert_true(bool(Ties.add_pinned(s.gd, s.db, str(target.id), str(spouse.id), "dao_lu", season_now, true).ok))

	# Positive attitude shift (+10) -> spouse shifts +5 AND kin shift +4 (even with 7 kin, spouse is never capped out!).
	var lines_pos: Array = []
	s.interactions._apply_attitude(target, 10, lines_pos, true)
	var sp_after_pos: int = int(s.db.get_record("people", str(spouse.id)).get("attitude", 0))
	assert_eq(sp_after_pos, 15, "living dao_lu spouse receives positive attitude ripple (+5 on +10 base)")
	assert_true(
		lines_pos.any(func(l): return str(l).contains("Dao Companion attitude ripple")),
		"positive ripple logs Dao Companion effect line"
	)
	var kin_shifted_pos: int = 0
	for krec in kin_list:
		if int(s.db.get_record("people", str(krec.id)).get("attitude", 0)) > 5:
			kin_shifted_pos += 1
	assert_eq(kin_shifted_pos, 6, "up to 6 living kin also receive the clan ripple alongside spouse")

	# Negative attitude shift (-12) -> spouse shifts -6 AND kin shift -4!
	var lines_neg: Array = []
	s.interactions._apply_attitude(target, -12, lines_neg, true)
	var sp_after_neg: int = int(s.db.get_record("people", str(spouse.id)).get("attitude", 0))
	assert_eq(sp_after_neg, 9, "living dao_lu spouse receives negative attitude ripple (-6 on -12 base)")
	assert_true(
		lines_neg.any(func(l): return str(l).contains("Dao Companion attitude ripple")),
		"negative ripple logs Dao Companion effect line"
	)

	# Dead spouse receives no ripple.
	var sp_rec: Dictionary = s.db.get_record("people", str(spouse.id))
	sp_rec["alive"] = false
	s.db.put("people", sp_rec)
	var lines_dead: Array = []
	s.interactions._apply_attitude(target, 10, lines_dead, true)
	assert_eq(
		int(s.db.get_record("people", str(spouse.id)).get("attitude", 0)),
		9,
		"dead dao_lu spouse attitude is not altered by ripple"
	)
	assert_false(
		lines_dead.any(func(l): return str(l).contains("Dao Companion attitude ripple")),
		"dead spouse does not emit Dao Companion ripple log"
	)
	s.shutdown()
