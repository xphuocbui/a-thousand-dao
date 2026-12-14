extends DaoTestSuite
## Families (user decision 2026-11-21): World Generation rule 8's families at the start, Living World Tick rule 5's
## births, and a gia_toc player's family, each writing NPC Relationships kin (rule 8; AC-NR-30's generated kin).


func _session(origin: String = "tan_tu") -> GameSession:
	var spec: Dictionary = {"mode": "roll", "gender": "male", "origin": "tan_tu"} if origin == "tan_tu" else {"mode": "roll", "name": "Lâm Vô Danh", "gender": "male", "origin": origin}
	var s := track_session(TestFixtures.cached_session(4242, spec))
	if s.player.name != "Lâm Vô Danh":
		s.player.name = "Lâm Vô Danh"
		s.sync_player()
	s.pending_event = {}
	return s


func _check_family(s: GameSession, child: Dictionary) -> void:
	var par: Dictionary = s.db.get_record("people", str(child.parent_id))
	assert_false(par.is_empty(), "the parent exists")
	assert_true(Ties.has_pin(s.db, str(par.id), str(child.id), "kin"), "parent and child hold kin")
	assert_true(float(par.get("age", 0.0)) >= float(child.get("age", 0.0)) + 18.0 - 1.0, "the parent is at least 18 years older (born as aged)")


func test_the_start_gives_about_kin_share_of_the_random_cultivators_a_parent_with_kin() -> void:
	var s := _session()
	var pool: Array = s.db.all("people").filter(func(p): return str(p.get("created_by", "")) == "worldgen" and not bool(p.get("is_beast", false)))
	var kids: Array = pool.filter(func(p): return str(p.get("parent_id", "")) != "")
	var share: float = float(kids.size()) / maxf(float(pool.size()), 1.0)
	assert_true(share > 0.05 and share <= 0.16, "about 15 %% have a parent: %.3f of %d" % [share, pool.size()])
	for k in kids.slice(0, 20):
		_check_family(s, k)
		var par: Dictionary = s.db.get_record("people", str(k.parent_id))
		assert_eq(Families.surname_of(s.gd, str(k.name)), Families.surname_of(s.gd, str(par.name)), "the child has the parent's surname")
	var counts := {}
	for k in kids:
		counts[str(k.parent_id)] = int(counts.get(str(k.parent_id), 0)) + 1
	assert_true(counts.values().max() <= 3, "at most children_max children")
	var sib_pairs: int = 0
	for pid in counts:
		if int(counts[pid]) >= 2:
			var two: Array = kids.filter(func(k): return str(k.parent_id) == pid).slice(0, 2)
			assert_true(Ties.has_pin(s.db, str(two[0].id), str(two[1].id), "kin"), "siblings hold kin")
			sib_pairs += 1
	assert_true(sib_pairs > 0, "some families have siblings")


func test_births_are_born_to_a_living_cultivator_where_the_parent_is() -> void:
	var s := _session()
	var files_birth: Dictionary = s.gd.registry.files().duplicate()
	var wg_birth: Dictionary = s.gd.file("world_generation").duplicate(true)
	wg_birth["families"]["birth_share"] = 1.0
	files_birth["world_generation"] = wg_birth
	var gd_birth := GameData.new()
	gd_birth.setup(DataRegistry.from_files(files_birth))
	var people: Dictionary = gd_birth.world_gen().people
	var target: int = maxi(int(people.world_cultivators), int(people.world_cultivators_min))
	var n0: int = s.db.count("people")
	var npcs: Array = s.db.living().filter(func(x): return not bool(x.get("is_player", false)) and not bool(x.get("is_beast", false)) and bool(x.get("alive", true)))
	# the fixed cast (never parents, rule 8) and the young go first, so ordinary parents stay
	npcs.sort_custom(func(a, b): return [0 if a.has("cast_key") else 1, float(a.get("age", 0.0))] < [0 if b.has("cast_key") else 1, float(b.get("age", 0.0))])
	for i in maxi(npcs.size() - target + 30, 0):   # make room under the headcount so the intake runs
		npcs[i]["alive"] = false
		s.db.mark_dead(str(npcs[i].id))
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	var ticker := WorldTicker.new(gd_birth, s.db, BuildGenerator.new(gd_birth, TestFixtures.tree(), s.db))
	ticker.tick(rng, 1200, 0)
	var born: Array = s.db.all("people").slice(n0).filter(func(p): return not bool(p.get("is_beast", false)) and float(p.get("age", 0.0)) <= 16.5)
	assert_true(born.size() >= 30, "the intake refilled: %d" % born.size())
	var with_parent: Array = born.filter(func(p): return str(p.get("parent_id", "")) != "")
	assert_true(with_parent.size() >= born.size() * 0.8, "birth_share 1: nearly all born to a parent (%d of %d)" % [with_parent.size(), born.size()])
	for b in with_parent.slice(0, 10):
		_check_family(s, b)
		var par: Dictionary = s.db.get_record("people", str(b.parent_id))
		assert_eq(str(b.get("birthplace", "")), str(par.location_id), "a child's birthplace is where the parent is")
		var lc := LinhCan.from_dict(b.get("linh_can", {}))
		var psect_id: String = str(par.get("sect_id", ""))
		if psect_id != "":
			var psect: Dictionary = s.db.get_record("sects", psect_id)
			if not psect.is_empty() and str(psect.get("status", "active")) == "active" and SectAdmission.admits_outer(s.gd, psect, lc):
				assert_eq(str(b.sect_id), psect_id, "a passing sect parent's child joins that sect")
			else:
				assert_true(str(b.sect_id) != psect_id, "a failing child does not bypass the parent's sect admission")
				if str(b.sect_id) == "":
					assert_eq(str(b.location_id), str(par.location_id), "an unadmitted child stays where the parent is")
				else:
					assert_true(SectAdmission.admits_outer(s.gd, s.db.get_record("sects", str(b.sect_id)), lc), "a pool-admitted child passes its sect's outer test")
		else:
			if str(b.sect_id) == "":
				assert_eq(str(b.location_id), str(par.location_id), "an unadmitted loose parent's child stays where the parent is")
			else:
				assert_true(SectAdmission.admits_outer(s.gd, s.db.get_record("sects", str(b.sect_id)), lc), "a pool-admitted child passes its sect's outer test")
	assert_true(target > 0, "a headcount target")


func test_a_clan_heir_has_a_living_parent_in_the_clan_town() -> void:
	var s := _session("gia_toc")
	assert_true(s.player.parent_id != "", "the gia_toc player has a parent")
	var par: Dictionary = s.db.get_record("people", s.player.parent_id)
	assert_true(bool(par.get("alive", false)), "living")
	assert_eq(str(par.location_id), s.player.home_id, "in the clan town")
	assert_true(Ties.has_pin(s.db, str(par.id), s.player.id, "kin"), "kin")
	assert_eq(Families.surname_of(s.gd, str(par.name)), Families.surname_of(s.gd, s.player.name), "the parent bears the player's surname")
	var d: Dictionary = JSON.parse_string(JSON.stringify(s.to_dict()))
	var t := track_session(GameSession.new(s.gd, s.llm, TestFixtures.tree()))
	assert_true(bool(t.load_dict(d).ok), "loaded")
	assert_eq(t.player.parent_id, s.player.parent_id, "the parent survives a save")


func test_two_word_surnames_are_kept_whole() -> void:
	var gd := game_data()
	var two: Array = Array(gd.names().surnames).filter(func(x): return str(x).contains(" "))
	assert_false(two.is_empty(), "shipped surnames include two-word compound surnames")
	var sn: String = str(two[0])
	assert_eq(Families.surname_of(gd, sn + " Lan"), sn, "a two-word surname")
	assert_eq(Families.with_surname(gd, sn + " Lan", "Chu"), "Chu Lan", "replaced whole")


func test_dao_lu_single_living_enforcement_widow_transition_and_child_registration_guards() -> void:
	var gd := game_data()
	var db := WorldDB.new()
	db.put("people", {"id": "p_pl", "name": "Lâm Phong", "alive": true, "is_player": true, "age": 45.0, "realm_index": 2, "marital_status": "single"})
	db.put("people", {"id": "p_sp1", "name": "Tô Tuyết", "alive": true, "is_player": false, "age": 38.0, "realm_index": 1, "marital_status": "single"})
	db.put("people", {"id": "p_sp2", "name": "Bạch Vân", "alive": true, "is_player": false, "age": 34.0, "realm_index": 1, "marital_status": "single"})
	db.put("people", {"id": "p_minor", "name": "Tiểu Đồng", "alive": true, "is_player": false, "age": 16.0, "realm_index": 0, "marital_status": "single"})
	db.put("people", {"id": "p_dead", "name": "Cố Nhân", "alive": false, "is_player": false, "age": 32.0, "realm_index": 1, "marital_status": "single"})
	db.put("people", {"id": "p_master", "name": "Sư Tôn", "alive": true, "is_player": false, "age": 80.0, "realm_index": 3, "marital_status": "single"})

	# 1. Single-living-dao_lu enforcement & validation via Ties.commit_dao_lu / Ties.pin_dao_lu.
	var r_self: Dictionary = Ties.commit_dao_lu(gd, db, "p_pl", "p_pl", 10)
	assert_false(bool(r_self.ok), "cannot pair person with self")
	assert_eq(str(r_self.code), "invalid_pair", "self-pair code == invalid_pair")
	var r_under: Dictionary = Ties.commit_dao_lu(gd, db, "p_pl", "p_minor", 10)
	assert_false(bool(r_under.ok), "minor (<18) cannot commit dao_lu")
	assert_eq(str(r_under.code), "underage", "minor code == underage")
	var r_dead: Dictionary = Ties.commit_dao_lu(gd, db, "p_pl", "p_dead", 10)
	assert_false(bool(r_dead.ok), "deceased partner cannot commit dao_lu")
	assert_eq(str(r_dead.code), "missing_or_dead", "dead code == missing_or_dead")
	Ties.set_master(gd, db, "p_pl", "p_master", 5)
	var r_sudo: Dictionary = Ties.commit_dao_lu(gd, db, "p_pl", "p_master", 10)
	assert_false(bool(r_sudo.ok), "master-disciple pair cannot commit dao_lu")
	assert_eq(str(r_sudo.code), "su_do", "su_do taboo code == su_do")

	var r_ok: Dictionary = Ties.commit_dao_lu(gd, db, "p_pl", "p_sp1", 10)
	assert_true(bool(r_ok.ok) and not bool(r_ok.already_spouses), "first living dao_lu commits cleanly")
	assert_eq(str(db.peek_record("people", "p_pl").get("marital_status", "")), "married", "player marked married")
	assert_eq(str(db.peek_record("people", "p_sp1").get("marital_status", "")), "married", "spouse marked married")
	var r_idem: Dictionary = Ties.pin_dao_lu(gd, db, "p_pl", "p_sp1", 11)
	assert_true(bool(r_idem.ok) and bool(r_idem.already_spouses), "repeat pin_dao_lu on same pair is idempotent")
	var r_second: Dictionary = Ties.commit_dao_lu(gd, db, "p_pl", "p_sp2", 12)
	assert_false(bool(r_second.ok), "second living dao_lu rejected while first spouse lives")
	assert_eq(str(r_second.code), "married", "competing dao_lu code == married")
	assert_eq(str(db.peek_record("people", "p_sp2").get("marital_status", "")), "single", "rejected candidate stays single")

	# 2. Families.link_with_spouse links child to both parent and living dao_lu co-parent + half-siblings.
	var child_a := {"id": "p_child_a", "name": "Trần An", "alive": true, "is_player": false, "age": 12.0, "realm_index": 0}
	var child_b := {"id": "p_child_b", "name": "Lý Bình", "alive": true, "is_player": false, "age": 10.0, "realm_index": 0}
	db.put("people", child_a)
	db.put("people", child_b)
	var co_a: String = Families.link_with_spouse(gd, db, child_a, db.get_record("people", "p_pl"), 12)
	assert_eq(co_a, "p_sp1", "link_with_spouse links living dao_lu co-parent")
	assert_eq(str(child_a.get("co_parent_id", "")), "p_sp1", "co_parent_id set on child_a")
	assert_true(Ties.has_pin(db, "p_sp1", "p_child_a", "kin"), "co-parent holds kin tie with child_a")
	var co_b: String = Families.link_with_spouse(gd, db, child_b, db.get_record("people", "p_sp1"), 12, true)
	assert_eq(co_b, "p_pl", "link_with_spouse links player as co-parent of spouse's child")
	assert_true(Ties.has_pin(db, "p_child_a", "p_child_b", "kin"), "co-parent half-siblings linked as kin")

	# 3. Families.can_register_player_child rejects dead, self, age-gap, realm, spouse, master, and kin-cycle violations.
	var chk_self: Dictionary = Families.can_register_player_child(db, "p_pl", "p_pl", "adopted", gd)
	assert_false(bool(chk_self.ok) or str(chk_self.reason) != "invalid_child", "self rejected as invalid_child")
	var chk_dead: Dictionary = Families.can_register_player_child(db, "p_pl", "p_dead", "adopted", gd)
	assert_false(bool(chk_dead.ok))
	assert_eq(str(chk_dead.reason), "ineligible_child", "dead candidate rejected")
	var chk_sp: Dictionary = Families.can_register_player_child(db, "p_pl", "p_sp1", "adopted", gd)
	assert_false(bool(chk_sp.ok))
	assert_eq(str(chk_sp.reason), "cannot_adopt_spouse", "spouse rejected")
	var chk_mas: Dictionary = Families.can_register_player_child(db, "p_pl", "p_master", "adopted", gd)
	assert_false(bool(chk_mas.ok))
	assert_eq(str(chk_mas.reason), "cannot_adopt_master", "master rejected")
	var chk_old: Dictionary = Families.can_register_player_child(db, "p_pl", "p_sp2", "adopted", gd)
	assert_false(bool(chk_old.ok))
	assert_eq(str(chk_old.reason), "child_too_old", "within 12-year age gap rejected")
	var chk_dup_child: Dictionary = Families.can_register_player_child(db, "p_pl", "p_child_a", "adopted", gd)
	assert_false(bool(chk_dup_child.ok))
	assert_eq(str(chk_dup_child.reason), "already_child", "existing child rejected")
	var chk_ok_minor: Dictionary = Families.can_register_player_child(db, "p_pl", "p_minor", "adopted", gd)
	assert_true(bool(chk_ok_minor.ok), "eligible young orphan passes can_register_player_child")

	# 4. Widow transition: elderly NPC -> vowed_widow, young NPC -> widowed_open, player -> widowed_open, late_spouse backfilled.
	var rl0_life: float = float(gd.realm(0).get("lifespan", 120.0))
	db.put("people", {"id": "npc_old_w", "name": "Lão Phu Nhân", "alive": true, "is_player": false, "age": rl0_life * 0.75, "realm_index": 0, "marital_status": "single", "cast_key": "ck_old_w"})
	db.put("people", {"id": "npc_old_h", "name": "Lão Trượng Phu", "alive": true, "is_player": false, "age": rl0_life * 0.75, "realm_index": 0, "marital_status": "single", "cast_key": "ck_old_h"})
	db.put("people", {"id": "npc_yng_w", "name": "Thiếu Nữ", "alive": true, "is_player": false, "age": 25.0, "realm_index": 0, "marital_status": "single", "cast_key": "ck_yng_w"})
	db.put("people", {"id": "npc_yng_h", "name": "Thanh Niên", "alive": true, "is_player": false, "age": 26.0, "realm_index": 0, "marital_status": "single", "cast_key": "ck_yng_h"})
	assert_true(bool(Ties.commit_dao_lu(gd, db, "npc_old_w", "npc_old_h", 15, true).ok), "elderly couple paired")
	assert_true(bool(Ties.commit_dao_lu(gd, db, "npc_yng_w", "npc_yng_h", 15, true).ok), "young couple paired")

	var dead_old_h: Dictionary = db.get_record("people", "npc_old_h")
	dead_old_h["alive"] = false
	db.mark_dead("npc_old_h")
	var upd_old: Array = Families.apply_widow_transition(gd, db, dead_old_h)
	assert_eq(upd_old, ["npc_old_w"], "elderly surviving spouse transitioned")
	var old_w_after: Dictionary = db.peek_record("people", "npc_old_w")
	assert_eq(str(old_w_after.get("marital_status", "")), "vowed_widow", "elderly spouse (>=70% lifespan) becomes vowed_widow")
	assert_eq(str(old_w_after.get("late_spouse", "")), "Lão Trượng Phu", "late_spouse backfilled with deceased name")
	assert_eq(str(old_w_after.get("late_dao_lu", "")), "ck_old_h", "late_dao_lu backfilled with cast_key")
	var r_vowed_block: Dictionary = Ties.commit_dao_lu(gd, db, "npc_old_w", "p_sp2", 20)
	assert_false(bool(r_vowed_block.ok), "vowed_widow cannot remarry")
	assert_eq(str(r_vowed_block.code), "vowed_widow", "vowed_widow block code matches")

	var dead_yng_h: Dictionary = db.get_record("people", "npc_yng_h")
	dead_yng_h["alive"] = false
	db.mark_dead("npc_yng_h")
	var upd_yng: Array = Families.apply_widow_transition(gd, db, dead_yng_h)
	assert_eq(upd_yng, ["npc_yng_w"], "young surviving spouse transitioned")
	var yng_w_after: Dictionary = db.peek_record("people", "npc_yng_w")
	assert_eq(str(yng_w_after.get("marital_status", "")), "widowed_open", "young spouse (<70% lifespan) becomes widowed_open")
	assert_eq(str(yng_w_after.get("late_spouse", "")), "Thanh Niên", "young widow late_spouse backfilled")

	# Player spouse dies -> player transitions to widowed_open and may commit a new dao_lu cleanly.
	var dead_sp1: Dictionary = db.get_record("people", "p_sp1")
	dead_sp1["alive"] = false
	db.mark_dead("p_sp1")
	var upd_pl: Array = Families.apply_widow_transition(gd, db, dead_sp1)
	assert_eq(upd_pl, ["p_pl"], "player transitioned on spouse death")
	assert_eq(str(db.peek_record("people", "p_pl").get("marital_status", "")), "widowed_open", "player becomes widowed_open")
	assert_eq(str(db.peek_record("people", "p_pl").get("late_spouse", "")), "Tô Tuyết", "player late_spouse backfilled")
	var r_remarry: Dictionary = Ties.commit_dao_lu(gd, db, "p_pl", "p_sp2", 25)
	assert_true(bool(r_remarry.ok), "widowed_open player can remarry after previous dao_lu dies")
