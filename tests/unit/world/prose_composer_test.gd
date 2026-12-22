extends DaoTestSuite
## Unit & benchmark suite for pure stateless lazy [ProseComposer]
## (`src/gameplay/world/prose_composer.gd`, `assets/data/l10n/{en,vi}/prose_composer.json`)
## and read-time `GameQuery` / `QueryChronicle` integration (AC-NA-21, ADR-0010, ADR-0017).

const _ALL_ARC_FAMILIES: Array[String] = [
	"blood_vendetta",
	"forbidden_bond",
	"relic_scramble",
	"mentor_betrayal",
	"prodigy_rivalry",
	"sect_schism",
	"fallen_sect_revival",
	"hermit_inheritance",
]

const _ALL_MILESTONE_KINDS: Array[String] = [
	"forge_signature_art_or_relic",
	"take_protege",
	"usurp_elder_seat",
	"found_branch_clan",
	"seclusion_trial",
	"ruin_pilgrimage",
]

const _ALL_MEMORY_KINDS: Array[String] = [
	"betrayal",
	"duel_win",
	"duel_loss",
	"tribulation_scar",
	"relic_claim",
	"sect_fall",
	"forged_art",
	"forged_relic",
	"founded_clan",
	"bond_formed",
	"bereavement",
	"arc_climax",
	"divine_touch",
	"seclusion_insight",
	"sought_protege",
	"prestige_gain",
]

const _VI_FORBIDDEN_BARE_PARTICLES := {
	"chợt": true, "bỗng": true, "nay": true, "chính": true, "riêng": true, "tự": true,
	"lại": true, "vừa": true, "sớm": true, "kịp": true, "càng": true, "vẫn": true,
	"đích": true, "thẳng": true, "quyết": true, "lặng": true, "bèn": true, "liền": true,
	"mới": true, "đã": true, "khẽ": true, "đoạn": true, "thoắt": true, "ngầm": true,
	"hẳn": true, "tức": true, "đang": true, "cũng": true,
}

const _ALL_TRAITS: Array[String] = [
	"brave",
	"cautious",
	"wrathful",
	"calm",
	"ambitious",
	"vengeful",
	"greedy",
	"generous",
	"deceitful",
	"honest",
	"arrogant",
	"humble",
	"paranoid",
	"patient",
	"impatient",
	"reclusive",
	"devout",
	"pragmatic",
	"stubborn",
	"reckless",
	"stoic",
]

const _ALL_MOTIVES: Array[String] = [
	"seek_breakthrough",
	"hunt_rival",
	"vendetta",
	"explore_secret_realm",
	"seek_treasure",
	"serve_sect",
	"trade_or_auction",
	"seek_master_or_dao_lu",
	"flee_danger",
	"wander_for_fate",
	"cultivate_diligently",
	"ambition",
	"honor",
	"greed",
	"devotion",
	"survival",
	"legacy",
	"rivalry",
]

const _ALL_REALMS: Array[String] = [
	"luyen_khi",
	"truc_co",
	"ket_dan",
	"nguyen_anh",
	"hoa_than",
]

const _ALL_FALLBACK_REASONS: Array[String] = [
	"soft_pivot",
	"local_resolution",
	"actor_died",
	"actor_possessed",
	"player_courting",
	"timeout",
	"closure",
]

const _ALL_ERA_ARCHETYPES: Array[String] = [
	"warring_sects",
	"immortal_ascendance",
	"golden_trade",
	"demon_tide",
	"waning_qi",
	"great_compact",
]

const _ALL_GP_SHIFTS: Array[String] = [
	"hegemon_change",
	"top6_enter",
	"top6_exit",
	"sect_promoted",
	"sect_demoted",
	"sect_shattered",
]

const _ALL_RUIN_KINDS: Array[String] = [
	"fallen_great_sect",
	"mega_battle",
	"hoa_than_fall",
	"monument",
]


func _loc_en() -> Loc:
	return TestFixtures.test_loc("en", game_data())


func _loc_vi() -> Loc:
	return TestFixtures.test_loc("vi", game_data())


func _assert_prose_clean(text: String, ctx: String) -> void:
	assert_false(text.strip_edges().is_empty(), "%s: prose must not be empty" % ctx)
	assert_false(text.contains("{"), "%s: leaked open brace in: %s" % [ctx, text])
	assert_false(text.contains("}"), "%s: leaked close brace in: %s" % [ctx, text])
	assert_false(text.contains("[MISSING:"), "%s: leaked [MISSING:] in: %s" % [ctx, text])
	assert_false(text.contains("  "), "%s: double space in: %s" % [ctx, text])
	assert_false(text.contains(" ,"), "%s: space before comma in: %s" % [ctx, text])
	assert_false(text.contains(" ."), "%s: space before period in: %s" % [ctx, text])
	assert_false(text.contains(",."), "%s: dangling ',.' in: %s" % [ctx, text])
	assert_false(text.contains(",,"), "%s: double comma in: %s" % [ctx, text])
	assert_false(text.contains("at ."), "%s: dangling 'at .' in: %s" % [ctx, text])
	assert_false(text.contains("with ,"), "%s: dangling 'with ,' in: %s" % [ctx, text])
	assert_false(text.contains("tại ."), "%s: dangling 'tại .' in: %s" % [ctx, text])
	assert_false(text.contains("cùng ,"), "%s: dangling 'cùng ,' in: %s" % [ctx, text])
	assert_false(text.begins_with(","), "%s: leading comma in: %s" % [ctx, text])
	assert_false(text.begins_with(";"), "%s: leading semicolon in: %s" % [ctx, text])
	assert_false(text.begins_with("—"), "%s: leading em-dash in: %s" % [ctx, text])


func _assert_no_vi_bare_particle(text: String, ctx: String) -> void:
	var cleaned: String = text.strip_edges().replace(",", " ").replace(":", " ").replace(";", " ")
	var words: PackedStringArray = cleaned.split(" ", false)
	if words.is_empty():
		return
	var first_w: String = str(words[0]).to_lower()
	assert_false(
		_VI_FORBIDDEN_BARE_PARTICLES.has(first_w),
		"%s: forbidden VI bare particle '%s' in: %s" % [ctx, first_w, text]
	)


func _assert_max_one_location(text: String, place_name: String, sect_name: String, ctx: String) -> void:
	if place_name.length() >= 3:
		assert_true(text.count(place_name) <= 1, "%s: repeated place '%s' in: %s" % [ctx, place_name, text])
	if sect_name.length() >= 3:
		assert_true(text.count(sect_name) <= 1, "%s: repeated sect '%s' in: %s" % [ctx, sect_name, text])
	if (
		place_name.length() >= 3
		and sect_name.length() >= 3
		and place_name != sect_name
		and not place_name.contains(sect_name)
		and not sect_name.contains(place_name)
	):
		assert_false(
			text.contains(place_name) and text.contains(sect_name),
			"%s: double location (%s + %s) in: %s" % [ctx, place_name, sect_name, text]
		)


func _contains_any_ci(text: String, needles: Array[String]) -> bool:
	var low: String = text.to_lower()
	for n in needles:
		if low.contains(n.to_lower()):
			return true
	return false


func test_exact_outcome_banks_prevent_semantic_contradictions() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# 1. coloc_duel: lethal vs upset vs victory (plus legacy bools)
	var duel_en_set := {}
	var duel_vi_set := {}
	for oc in ["lethal", "upset", "victory"]:
		var d_slots := {
			"actor": "Mạc Vũ Hiên",
			"target": "Công Tôn Nga",
			"place": "Thanh Hà Trấn",
			"outcome": oc,
			"trait_tag": "brave",
		}
		var en_d: String = ProseComposer.compose(loc_en, "coloc_duel", d_slots, "e_duel_same")
		var vi_d: String = ProseComposer.compose(loc_vi, "coloc_duel", d_slots, "e_duel_same")
		_assert_prose_clean(en_d, "duel EN " + oc)
		_assert_prose_clean(vi_d, "duel VI " + oc)
		_assert_no_vi_bare_particle(vi_d, "duel VI " + oc)
		duel_en_set[en_d] = true
		duel_vi_set[vi_d] = true
		if oc == "lethal":
			assert_true(
				_contains_any_ci(en_d, ["slew", "killed", "fatal", "slain", "ended", "death", "cutting"]),
				"lethal duel EN must denote killing: %s" % en_d
			)
			assert_true(
				_contains_any_ci(vi_d, ["chém gục", "hạ sát", "đoạt mạng", "lấy mạng", "giết chết", "chí mạng", "vẫn lạc", "chém chết"]),
				"lethal duel VI must denote killing: %s" % vi_d
			)
	assert_eq(duel_en_set.size(), 3, "coloc_duel EN must distinguish lethal, upset, and victory")
	assert_eq(duel_vi_set.size(), 3, "coloc_duel VI must distinguish lethal, upset, and victory")

	# Legacy lethal=true must override upset=true (a lethal upset is STILL a killing!).
	var lethal_legacy_en: String = ProseComposer.compose(
		loc_en,
		"coloc_duel",
		{"actor": "Diệp Cô Thành", "target": "Hàn Lập Quân", "lethal": true, "upset": true},
		"e_duel_leg"
	)
	assert_true(
		_contains_any_ci(lethal_legacy_en, ["slew", "killed", "fatal", "slain", "ended", "death", "cutting"]),
		"legacy lethal=true must map to lethal prose: %s" % lethal_legacy_en
	)

	# 2. coloc_bond: all 5 outcomes distinct
	var bond_en_set := {}
	var bond_vi_set := {}
	for b_oc in ["dao_lu", "sworn", "friend", "master_disciple", "reconcile"]:
		var b_slots := {"actor": "Tần Mộng Dao", "target": "Hứa Thanh Phong", "outcome": b_oc}
		var en_b: String = ProseComposer.compose(loc_en, "coloc_bond", b_slots, "e_bond_same")
		var vi_b: String = ProseComposer.compose(loc_vi, "coloc_bond", b_slots, "e_bond_same")
		_assert_prose_clean(en_b, "bond EN " + b_oc)
		_assert_prose_clean(vi_b, "bond VI " + b_oc)
		_assert_no_vi_bare_particle(vi_b, "bond VI " + b_oc)
		bond_en_set[en_b] = true
		bond_vi_set[vi_b] = true
	assert_eq(bond_en_set.size(), 5, "coloc_bond EN must distinguish all 5 outcomes")
	assert_eq(bond_vi_set.size(), 5, "coloc_bond VI must distinguish all 5 outcomes")

	# 3. coloc_betrayal: all 3 outcomes distinct
	var bet_en_set := {}
	var bet_vi_set := {}
	for x_oc in ["betrayal", "grudge", "ambush"]:
		var x_slots := {"actor": "Ôn Độc Tâm", "target": "Kỷ Vân Hạc", "outcome": x_oc}
		var en_x: String = ProseComposer.compose(loc_en, "coloc_betrayal", x_slots, "e_bet_same")
		var vi_x: String = ProseComposer.compose(loc_vi, "coloc_betrayal", x_slots, "e_bet_same")
		_assert_prose_clean(en_x, "betrayal EN " + x_oc)
		_assert_prose_clean(vi_x, "betrayal VI " + x_oc)
		_assert_no_vi_bare_particle(vi_x, "betrayal VI " + x_oc)
		bet_en_set[en_x] = true
		bet_vi_set[vi_x] = true
	assert_eq(bet_en_set.size(), 3, "coloc_betrayal EN must distinguish betrayal, grudge, ambush")
	assert_eq(bet_vi_set.size(), 3, "coloc_betrayal VI must distinguish betrayal, grudge, ambush")

	# 4. milestone_outcome: all 11 outcomes distinct & setbacks NEVER read like triumphs!
	var ms_en_set := {}
	var ms_vi_set := {}
	var ms_outcomes: Array[String] = [
		"forged_art", "forged_relic", "took_protege", "sought_protege",
		"usurped_elder", "prestige_gain", "repelled", "founded_clan",
		"seclusion_insight", "scarred", "ruin_pilgrimage",
	]
	for m_oc in ms_outcomes:
		var m_slots := {
			"actor": "Biện Vãn Tình",
			"target": "Mục Tiểu Lục",
			"outcome": m_oc,
			"name_parts": {"p": 0, "c": 0, "s": 1, "k": "relic" if m_oc == "forged_relic" else "art", "surname": "Biện"},
			"lineage_parts": {"founder": "Biện Vãn Tình", "kind": "blood", "style": 0},
		}
		var en_m: String = ProseComposer.compose(loc_en, "milestone_outcome", m_slots, "e_ms_same")
		var vi_m: String = ProseComposer.compose(loc_vi, "milestone_outcome", m_slots, "e_ms_same")
		_assert_prose_clean(en_m, "milestone EN " + m_oc)
		_assert_prose_clean(vi_m, "milestone VI " + m_oc)
		_assert_no_vi_bare_particle(vi_m, "milestone VI " + m_oc)
		ms_en_set[en_m] = true
		ms_vi_set[vi_m] = true
		if m_oc == "repelled":
			assert_true(
				_contains_any_ci(en_m, ["repelled", "foiled", "fell short", "rebuff", "defeat", "turned away", "yielded"]),
				"repelled EN must read as setback: %s" % en_m
			)
			assert_false(
				_contains_any_ci(en_m, ["claimed a coveted elder seat", "ascended to elder rank", "triumphed"]),
				"repelled EN must NEVER read like usurpation victory: %s" % en_m
			)
			assert_true(
				_contains_any_ci(vi_m, ["đánh bật", "thất bại", "chịu thua", "chặn đứng", "đẩy lùi", "bước lùi", "hóa giải"]),
				"repelled VI must read as setback: %s" % vi_m
			)
		elif m_oc == "scarred":
			assert_true(
				_contains_any_ci(en_m, ["scar", "backlash", "recoil", "wounded", "tremor", "deviation"]),
				"scarred EN must read as qi backlash/wound: %s" % en_m
			)
			assert_true(
				_contains_any_ci(vi_m, ["phản phệ", "tổn thương", "tiều tụy", "tẩu hỏa", "phản chấn", "vết sẹo", "trọng thương", "vết thương"]),
				"scarred VI must read as qi backlash/wound: %s" % vi_m
			)
		elif m_oc == "sought_protege":
			assert_true(
				_contains_any_ci(en_m, ["no fitting heir", "postpone", "fruitless", "no apprentice", "fell short", "without choosing", "deferred", "empty-handed"]),
				"sought_protege EN must read as unfulfilled search: %s" % en_m
			)
			assert_true(
				_contains_any_ci(vi_m, ["chưa gặp", "chưa chọn", "không thu nhận", "hoãn", "tay trắng", "tạm dừng", "để trống", "gác lại"]),
				"sought_protege VI must read as unfulfilled search: %s" % vi_m
			)
	assert_eq(ms_en_set.size(), 11, "milestone_outcome EN must distinguish all 11 outcomes")
	assert_eq(ms_vi_set.size(), 11, "milestone_outcome VI must distinguish all 11 outcomes")

	# 5. arc_fallback: all 6 outcomes fire distinctly via slots["outcome"]
	var fb_en_set := {}
	var fb_vi_set := {}
	for fb_oc in ["soft_pivot", "actor_died", "timeout", "possessed", "courting", "closure"]:
		var fb_slots := {"actor": "Triệu Trường Không", "target": "Lương Lâm", "outcome": fb_oc}
		var en_fb: String = ProseComposer.compose(loc_en, "arc_fallback", fb_slots, "e_fb_same")
		var vi_fb: String = ProseComposer.compose(loc_vi, "arc_fallback", fb_slots, "e_fb_same")
		_assert_prose_clean(en_fb, "fallback EN " + fb_oc)
		_assert_prose_clean(vi_fb, "fallback VI " + fb_oc)
		_assert_no_vi_bare_particle(vi_fb, "fallback VI " + fb_oc)
		fb_en_set[en_fb] = true
		fb_vi_set[vi_fb] = true
	assert_eq(fb_en_set.size(), 6, "arc_fallback EN must fire all 6 distinct banks")
	assert_eq(fb_vi_set.size(), 6, "arc_fallback VI must fire all 6 distinct banks")

	# 6. memory_entry: new real memory kinds seclusion_insight, sought_protege, prestige_gain
	var mem_en_set := {}
	var mem_vi_set := {}
	for mk in ["seclusion_insight", "sought_protege", "prestige_gain"]:
		var en_me: String = ProseComposer.compose(loc_en, "memory_entry", {"actor": "Trương Đan Phượng", "mem_kind": mk}, "e_me_same")
		var vi_me: String = ProseComposer.compose(loc_vi, "memory_entry", {"actor": "Trương Đan Phượng", "mem_kind": mk}, "e_me_same")
		_assert_prose_clean(en_me, "memory EN " + mk)
		_assert_prose_clean(vi_me, "memory VI " + mk)
		_assert_no_vi_bare_particle(vi_me, "memory VI " + mk)
		mem_en_set[en_me] = true
		mem_vi_set[vi_me] = true
	assert_eq(mem_en_set.size(), 3, "memory_entry EN must distinguish new real memory kinds")
	assert_eq(mem_vi_set.size(), 3, "memory_entry VI must distinguish new real memory kinds")


func test_localized_name_parts_and_lineage_parts_zero_english_leaks_in_vi() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# Exact forged art localization (no "Biện Lotus Palm Canon" in VI, no "an ancient relic" fallback!)
	var art_slots := {
		"actor": "Biện Vãn Tình",
		"outcome": "forged_art",
		"name_parts": {"p": 0, "c": 0, "s": 1, "k": "art", "surname": "Biện"},
	}
	var art_en: String = ProseComposer.compose(loc_en, "milestone_outcome", art_slots, "e_np_art_1")
	var art_vi: String = ProseComposer.compose(loc_vi, "milestone_outcome", art_slots, "e_np_art_1")
	assert_true(art_en.contains("Biện Azure Lotus Palm Canon"), "EN art name_parts resolved: %s" % art_en)
	assert_true(art_vi.contains("Biện Thanh Liên Chưởng Kinh"), "VI art name_parts resolved: %s" % art_vi)
	assert_false(art_en.contains("an ancient relic"), "EN must not fall back to generic relic")
	assert_false(art_vi.contains("Palm") or art_vi.contains("Canon") or art_vi.contains("Azure"), "VI art must have zero English leaks: %s" % art_vi)

	# Exact forged relic localization
	var rel_slots := {
		"actor": "Biện Vãn Tình",
		"outcome": "forged_relic",
		"name_parts": {"p": 0, "c": 0, "s": 0, "k": "relic", "surname": "Biện"},
	}
	var rel_en: String = ProseComposer.compose(loc_en, "milestone_outcome", rel_slots, "e_np_rel_1")
	var rel_vi: String = ProseComposer.compose(loc_vi, "milestone_outcome", rel_slots, "e_np_rel_1")
	assert_true(rel_en.contains("Biện Crimson Jade Mirror"), "EN relic name_parts resolved: %s" % rel_en)
	assert_true(rel_vi.contains("Biện Xích Ngọc Bảo Kính"), "VI relic name_parts resolved: %s" % rel_vi)
	assert_false(rel_vi.contains("Mirror") or rel_vi.contains("Crimson") or rel_vi.contains("Jade"), "VI relic must have zero English leaks: %s" % rel_vi)

	# Exact blood & su_mon lineage_parts localization
	var blood_slots := {
		"actor": "Vưu Cẩm Thư",
		"kind": "blood",
		"lineage_parts": {"founder": "Vưu Cẩm Thư", "kind": "blood", "style": 0},
	}
	var bl_en: String = ProseComposer.compose(loc_en, "lineage_founded", blood_slots, "e_lp_bl_1")
	var bl_vi: String = ProseComposer.compose(loc_vi, "lineage_founded", blood_slots, "e_lp_bl_1")
	assert_true(bl_en.contains("House of Vưu"), "EN blood lineage resolved: %s" % bl_en)
	assert_true(bl_vi.contains("Gia Tộc Vưu"), "VI blood lineage resolved: %s" % bl_vi)
	assert_false(bl_vi.contains("House") or bl_vi.contains("Clan") or bl_vi.contains("Lineage"), "VI blood lineage must have zero English leaks: %s" % bl_vi)

	var sm_slots := {
		"actor": "Úy Thanh Diễm",
		"kind": "su_mon",
		"lineage_parts": {"founder": "Úy Thanh Diễm", "kind": "su_mon", "style": 0},
	}
	var sm_en: String = ProseComposer.compose(loc_en, "lineage_founded", sm_slots, "e_lp_sm_1")
	var sm_vi: String = ProseComposer.compose(loc_vi, "lineage_founded", sm_slots, "e_lp_sm_1")
	assert_true(sm_en.contains("Úy Thanh Diễm Inheritance"), "EN su_mon lineage resolved: %s" % sm_en)
	assert_true(sm_vi.contains("Úy Thanh Diễm Đạo Thống"), "VI su_mon lineage resolved: %s" % sm_vi)
	assert_false(sm_vi.contains("Lineage") or sm_vi.contains("School"), "VI su_mon lineage must have zero English leaks: %s" % sm_vi)

	# Sweep all indices to guarantee zero English leaks into VI across the entire name_parts tables.
	var en_leak_words: Array[String] = ["Azure", "Crimson", "Jade", "Mirror", "Canon", "Scripture", "House", "Clan", "Lineage", "ancient relic"]
	for idx in 16:
		var sw_art := {"actor": "Lâm Thanh Hư", "outcome": "forged_art", "name_parts": {"p": idx, "c": (idx + 3) % 16, "s": idx % 12, "k": "art", "surname": "Lâm"}}
		var sw_rel := {"actor": "Lâm Thanh Hư", "outcome": "forged_relic", "name_parts": {"p": idx, "c": (idx + 5) % 16, "s": idx % 12, "k": "relic", "surname": "Lâm"}}
		var vi_a: String = ProseComposer.compose(loc_vi, "milestone_outcome", sw_art, "e_sw_a_%d" % idx)
		var vi_r: String = ProseComposer.compose(loc_vi, "milestone_outcome", sw_rel, "e_sw_r_%d" % idx)
		_assert_prose_clean(vi_a, "sweep art VI %d" % idx)
		_assert_prose_clean(vi_r, "sweep relic VI %d" % idx)
		for bad_en in en_leak_words:
			assert_false(vi_a.contains(bad_en), "VI art leaked '%s': %s" % [bad_en, vi_a])
			assert_false(vi_r.contains(bad_en), "VI relic leaked '%s': %s" % [bad_en, vi_r])


func test_max_one_location_and_zero_broken_vi_bare_particles() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var comp_list: Array[String] = [
		"arc_stage", "arc_fallback", "milestone_intent", "milestone_outcome",
		"memory_entry", "trait_shift", "lineage_founded",
		"coloc_duel", "coloc_bond", "coloc_betrayal",
	]
	for i in 120:
		var cid: String = comp_list[i % comp_list.size()]
		var slots := {
			"actor": "Trương Đan Phượng",
			"target": "Lương Lâm",
			"place": "Thiên Xu Sơn",
			"sect": "Thính Vũ Lâu",
			"family": _ALL_ARC_FAMILIES[i % _ALL_ARC_FAMILIES.size()],
			"beat": (i % 4) + 1,
			"kind": "ruin_pilgrimage",
			"outcome": "ruin_pilgrimage" if cid == "milestone_outcome" else ("lethal" if cid == "coloc_duel" else "soft_pivot"),
			"trait_tag": _ALL_TRAITS[i % _ALL_TRAITS.size()],
			"motive": _ALL_MOTIVES[i % _ALL_MOTIVES.size()],
			"realm": _ALL_REALMS[i % _ALL_REALMS.size()],
		}
		var eid: String = "e_loc_guard_%d" % i
		var en_s: String = ProseComposer.compose(loc_en, cid, slots, eid)
		var vi_s: String = ProseComposer.compose(loc_vi, cid, slots, eid)
		_assert_prose_clean(en_s, "loc_guard EN %d %s" % [i, cid])
		_assert_prose_clean(vi_s, "loc_guard VI %d %s" % [i, cid])
		_assert_max_one_location(en_s, "Thiên Xu Sơn", "Thính Vũ Lâu", "loc_guard EN %d" % i)
		_assert_max_one_location(vi_s, "Thiên Xu Sơn", "Thính Vũ Lâu", "loc_guard VI %d" % i)
		_assert_no_vi_bare_particle(vi_s, "loc_guard VI %d" % i)


func test_query_chronicle_biography_merges_observer_archived_events_readonly() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = TestFixtures.cached_session(
		5253,
		{"mode": "roll", "name": "Quan Sát Giả", "gender": "male", "origin": "tan_tu"},
		gd
	)
	var loc_en: Loc = TestFixtures.test_loc("en", gd)
	var loc_vi: Loc = TestFixtures.test_loc("vi", gd)

	var npcs: Array = []
	for p in s.db.all("people"):
		if not bool(p.get("is_player", false)) and bool(p.get("alive", true)) and not bool(p.get("is_beast", false)):
			npcs.append(p)
			if npcs.size() >= 2:
				break
	assert_true(npcs.size() >= 2, "fixture must have >= 2 living NPCs")
	var pid_a: String = str((npcs[0] as Dictionary)["id"])
	var pid_b: String = str((npcs[1] as Dictionary)["id"])
	var name_a: String = str((npcs[0] as Dictionary).get("name", ""))

	# Log one live event in events table (Year 1205).
	var live_eid: String = s.db.log_event(
		1205, 2, "coloc_duel", "", [pid_a, pid_b], [], [],
		{
			"outcome": "victory",
			"prose": {
				"comp_id": "coloc_duel",
				"slots": {"actor_id": pid_a, "target_id": pid_b, "outcome": "victory"},
			},
		}
	)
	var live_ev_copy: Dictionary = s.db.peek_record("events", live_eid)

	# Put an earlier pruned event (Year 1201) + a duplicate of live_eid into world:w_observer_state["archived_events"].
	var obs_rec: Dictionary = s.db.get_record("world", GameSession.OBSERVER_STATE_RECORD_ID)
	if obs_rec.is_empty():
		obs_rec = {"id": GameSession.OBSERVER_STATE_RECORD_ID}
	var archived_ev := {
		"id": "e_arch_90001",
		"year": 1201,
		"season": 1,
		"type": "milestone_outcome",
		"text": "",
		"people": [pid_a],
		"places": [],
		"items": [],
		"data": {
			"outcome": "forged_relic",
			"prose": {
				"comp_id": "milestone_outcome",
				"slots": {
					"actor_id": pid_a,
					"outcome": "forged_relic",
					"name_parts": {"p": 0, "c": 0, "s": 0, "k": "relic", "surname": "Biện"},
				},
			},
		},
	}
	obs_rec["archived_events"] = [archived_ev, live_ev_copy.duplicate(true)]
	s.db.put("world", obs_rec)

	var digest_before: String = TestFixtures.state_digest(s)
	var rng_before: int = s.rng.state

	var bio_en: Dictionary = GameQuery.biography(s, pid_a, {"loc": loc_en, "page_size": 100})
	var bio_vi: Dictionary = GameQuery.biography(s, pid_a, {"loc": loc_vi, "page_size": 100})

	var arch_idx_en: int = -1
	var live_idx_en: int = -1
	var live_count_en: int = 0
	var arch_txt_en: String = ""
	var evs_en: Array = Array(bio_en.get("events", []))
	for idx in evs_en.size():
		var row: Dictionary = evs_en[idx] as Dictionary
		var rid: String = str(row.get("id", ""))
		if rid == "e_arch_90001":
			arch_idx_en = idx
			arch_txt_en = str(row.get("text", ""))
		elif rid == live_eid:
			live_idx_en = idx
			live_count_en += 1

	var arch_txt_vi: String = ""
	for row_v in Array(bio_vi.get("events", [])):
		if row_v is Dictionary and str((row_v as Dictionary).get("id", "")) == "e_arch_90001":
			arch_txt_vi = str((row_v as Dictionary).get("text", ""))
			break

	assert_true(arch_idx_en >= 0, "biography must include observer-archived event e_arch_90001")
	assert_true(live_idx_en > arch_idx_en, "archived Y1201 event must sort chronologically before live Y1205 event")
	assert_eq(live_count_en, 1, "live event duplicated in archived_events must be deduplicated by event_id")
	_assert_prose_clean(arch_txt_en, "archived bio EN")
	_assert_prose_clean(arch_txt_vi, "archived bio VI")
	assert_true(arch_txt_en.contains(name_a) and arch_txt_en.contains("Biện Crimson Jade Mirror"), "archived EN expanded via ProseComposer: %s" % arch_txt_en)
	assert_true(arch_txt_vi.contains(name_a) and arch_txt_vi.contains("Biện Xích Ngọc Bảo Kính"), "archived VI expanded via ProseComposer: %s" % arch_txt_vi)
	assert_eq(TestFixtures.state_digest(s), digest_before, "observer archive biography read must never mutate WorldDB")
	assert_eq(s.rng.state, rng_before, "observer archive biography read must consume 0 session.rng draws")

	# Verify deep-copy isolation: mutating returned event array must not affect w_observer_state.
	(bio_en["events"][arch_idx_en] as Dictionary)["text"] = "MUTATED"
	var bio_en_2: Dictionary = GameQuery.biography(s, pid_a, {"loc": loc_en, "page_size": 100})
	assert_eq(str((bio_en_2["events"][arch_idx_en] as Dictionary).get("text", "")), arch_txt_en, "returned archived bio must be a deep copy")

	s.shutdown()


func test_determinism_and_event_id_variation() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var slots := {
		"actor": "Lâm Thanh Hư",
		"target": "Trần Mặc Vân",
		"place": "Thanh Hà Trấn",
		"sect": "Lạc Hà Tông",
		"family": "blood_vendetta",
		"beat": 3,
		"motive": "vendetta",
		"trait_tag": "wrathful",
		"realm": "ket_dan",
		"mem_kind": "betrayal",
	}

	var en_a: String = ProseComposer.compose(loc_en, "arc_stage", slots, "e_det_101")
	var en_b: String = ProseComposer.compose(loc_en, "arc_stage", slots, "e_det_101")
	var vi_a: String = ProseComposer.compose(loc_vi, "arc_stage", slots, "e_det_101")
	var vi_b: String = ProseComposer.compose(loc_vi, "arc_stage", slots, "e_det_101")

	_assert_prose_clean(en_a, "det en")
	_assert_prose_clean(vi_a, "det vi")
	assert_eq(en_a, en_b, "identical event_id must yield identical EN output")
	assert_eq(vi_a, vi_b, "identical event_id must yield identical VI output")
	assert_true(en_a != vi_a, "EN and VI outputs must differ")

	var distinct_en := {}
	var distinct_vi := {}
	for i in 24:
		var eid: String = "e_var_%d" % i
		distinct_en[ProseComposer.compose(loc_en, "arc_stage", slots, eid)] = true
		distinct_vi[ProseComposer.compose(loc_vi, "arc_stage", slots, eid)] = true
	assert_true(distinct_en.size() > 18, "24 distinct event_ids must yield high EN variety (%d)" % distinct_en.size())
	assert_true(distinct_vi.size() > 18, "24 distinct event_ids must yield high VI variety (%d)" % distinct_vi.size())


func test_live_en_vi_switching_across_all_comp_ids_and_raw_id_hygiene() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	var cases: Array[Dictionary] = [
		{
			"comp_id": "arc_stage",
			"slots": {
				"actor": "Tô Hàn Nguyệt",
				"target": "Bạch Diệc Phong",
				"place": "Linh Vụ Sơn",
				"sect": "Vân Tiêu Các",
				"family": "relic_scramble",
				"beat": 2,
				"item": "Thanh Liên Cổ Ấn",
				"motive": "seek_treasure",
				"trait_tag": "cautious",
				"realm": 2,
			},
		},
		{
			"comp_id": "arc_fallback",
			"slots": {
				"actor": "Tô Hàn Nguyệt",
				"target": "Bạch Diệc Phong",
				"place": "Linh Vụ Sơn",
				"kind": "soft_pivot",
				"motive": "pragmatic",
			},
		},
		{
			"comp_id": "milestone_intent",
			"slots": {
				"actor": "Cố Trường Thanh",
				"place": "Ngọc Tuyền Cốc",
				"sect": "Thiên Xu Tông",
				"kind": "forge_signature_art_or_relic",
				"motive": "legacy",
				"trait_tag": "patient",
				"realm": "nguyen_anh",
			},
		},
		{
			"comp_id": "milestone_outcome",
			"slots": {
				"actor": "Cố Trường Thanh",
				"target": "Mục Tiểu Lục",
				"place": "Ngọc Tuyền Cốc",
				"kind": "take_protege",
				"motive": "legacy",
				"trait_tag": "generous",
				"realm": 3,
			},
		},
		{
			"comp_id": "memory_entry",
			"slots": {
				"actor": "Lục Triều Ca",
				"target": "Tạ Vô Khuyết",
				"place": "Xích Diễm Lĩnh",
				"mem_kind": "tribulation_scar",
				"realm": "hoa_than",
			},
		},
		{
			"comp_id": "trait_shift",
			"slots": {
				"actor": "Lục Triều Ca",
				"old_trait": "trusting",
				"new_trait": "paranoid",
				"mem_kind": "betrayal",
			},
		},
		{
			"comp_id": "lineage_founded",
			"slots": {
				"actor": "Thẩm Uyên",
				"place": "Đông Lâm Trấn",
				"kind": "blood",
				"lineage_name": "Thẩm Thị Huyết Mạch",
				"motive": "legacy",
			},
		},
		{
			"comp_id": "coloc_duel",
			"slots": {
				"actor": "Diệp Cô Thành",
				"target": "Hàn Lập Quân",
				"place": "Kiếm Phong Thành",
				"lethal": true,
				"trait_tag": "brave",
			},
		},
		{
			"comp_id": "coloc_bond",
			"slots": {
				"actor": "Tần Mộng Dao",
				"target": "Hứa Thanh Phong",
				"place": "Mai Hoa Đàm",
				"tie_kind": "dao_lu",
				"motive": "devotion",
			},
		},
		{
			"comp_id": "coloc_betrayal",
			"slots": {
				"actor": "Ôn Độc Tâm",
				"target": "Kỷ Vân Hạc",
				"place": "Hắc Phong Hạp",
				"kind": "ambush",
				"trait_tag": "deceitful",
			},
		},
		{
			"comp_id": "dynamic_era_shift",
			"slots": {
				"archetype": "warring_sects",
				"motive": "ambition",
			},
		},
		{
			"comp_id": "great_power_shift",
			"slots": {
				"sect": "Thiên Xu Tông",
				"other_sect": "Băng Tâm Cung",
				"kind": "hegemon_change",
			},
		},
		{
			"comp_id": "ruin_formed",
			"slots": {
				"actor": "Lục Triều Ca",
				"sect": "Huyền Minh Tông",
				"place": "Cổ Chiến Trường",
				"kind": "fallen_great_sect",
			},
		},
	]

	for i in cases.size():
		var c: Dictionary = cases[i]
		var cid: String = str(c["comp_id"])
		var sl: Dictionary = c["slots"] as Dictionary
		var eid: String = "e_cov_%d" % i
		var en_txt: String = ProseComposer.compose(loc_en, cid, sl, eid)
		var vi_txt: String = ProseComposer.compose(loc_vi, cid, sl, eid)
		_assert_prose_clean(en_txt, "EN " + cid)
		_assert_prose_clean(vi_txt, "VI " + cid)
		assert_true(en_txt != vi_txt, "%s must differ between EN and VI" % cid)

	# Raw internal IDs passed without DB must NEVER leak verbatim into rendered prose.
	var dirty_slots := {
		"actor": "p123",
		"target": "p456",
		"place_id": "l789",
		"sect_id": "s_01",
		"relic_id": "i99",
		"element": "hoa",
		"family": "relic_scramble",
		"beat": 3,
	}
	var en_clean: String = ProseComposer.compose(loc_en, "arc_stage", dirty_slots, "e_raw_guard")
	var vi_clean: String = ProseComposer.compose(loc_vi, "arc_stage", dirty_slots, "e_raw_guard")
	for pair in [["EN", en_clean], ["VI", vi_clean]]:
		var lbl: String = str(pair[0])
		var txt: String = str(pair[1])
		_assert_prose_clean(txt, "raw_guard " + lbl)
		var probe: String = txt.replace("hoa viên", "vườn").replace("hoa đăng", "đèn").replace("hoa mai", "mai").replace("hoa đào", "đào")
		for forbidden in ["p123", "p456", "l789", "s_01", "i99", " hoa ", "relic_scramble"]:
			assert_false(probe.contains(forbidden), "%s leaked raw id %s in: %s" % [lbl, forbidden, txt])


func test_missing_optional_slots_produce_zero_dangling_punctuation() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var comp_ids: Array[String] = [
		"arc_stage",
		"arc_fallback",
		"milestone_intent",
		"milestone_outcome",
		"memory_entry",
		"trait_shift",
		"lineage_founded",
		"coloc_duel",
		"coloc_bond",
		"coloc_betrayal",
		"dynamic_era_shift",
		"great_power_shift",
		"ruin_formed",
	]
	# Completely minimal slots (no target, no place, no sect, no item, no motive, no trait).
	var sparse_slots := {"actor": "Hàn Thanh"}
	for i in comp_ids.size():
		var cid: String = comp_ids[i]
		for j in 5:
			var eid: String = "e_sparse_%d_%d" % [i, j]
			_assert_prose_clean(ProseComposer.compose(loc_en, cid, sparse_slots, eid), "sparse EN " + cid)
			_assert_prose_clean(ProseComposer.compose(loc_vi, cid, sparse_slots, eid), "sparse VI " + cid)
	# Even completely empty slots {} must stay clean and non-empty.
	for i in comp_ids.size():
		var cid2: String = comp_ids[i]
		_assert_prose_clean(ProseComposer.compose(loc_en, cid2, {}, "e_empty_%d" % i), "empty EN " + cid2)
		_assert_prose_clean(ProseComposer.compose(loc_vi, cid2, {}, "e_empty_%d" % i), "empty VI " + cid2)


func test_read_time_game_query_integration_zero_mutation_and_live_switch() -> void:
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = TestFixtures.cached_session(
		5252,
		{"mode": "roll", "name": "Quan Sát Giả", "gender": "male", "origin": "tan_tu"},
		gd
	)
	var loc_en: Loc = TestFixtures.test_loc("en", gd)
	var loc_vi: Loc = TestFixtures.test_loc("vi", gd)

	# Pick two living NPCs, a place, and a sect from the real WorldDB.
	var npcs: Array = []
	for p in s.db.all("people"):
		if not bool(p.get("is_player", false)) and bool(p.get("alive", true)) and not bool(p.get("is_beast", false)):
			npcs.append(p)
			if npcs.size() >= 2:
				break
	assert_true(npcs.size() >= 2, "fixture must have >= 2 living NPCs")
	var p_a: Dictionary = npcs[0] as Dictionary
	var p_b: Dictionary = npcs[1] as Dictionary
	var pid_a: String = str(p_a["id"])
	var pid_b: String = str(p_b["id"])
	var name_a: String = str(p_a.get("name", ""))
	var place_id: String = str(p_a.get("location_id", ""))
	var sect_id: String = str(p_a.get("sect_id", ""))
	if sect_id == "" and not s.db.all("sects").is_empty():
		sect_id = str((s.db.all("sects")[0] as Dictionary).get("id", ""))

	# Persist a compact lazy ProseComposer event with EMPTY baked text (zero save bloat!).
	var ev_id: String = s.db.log_event(
		s.year,
		s.season,
		"arc_stage_advance",
		"",
		[pid_a, pid_b],
		[place_id] if place_id != "" else [],
		[],
		{
			"news": true,
			"prose": {
				"comp_id": "arc_stage",
				"slots": {
					"actor_id": pid_a,
					"target_id": pid_b,
					"place_id": place_id,
					"sect_id": sect_id,
					"family": "prodigy_rivalry",
					"beat": 3,
					"motive": "rivalry",
					"trait_tag": "ambitious",
				},
			},
		}
	)

	var digest_before: String = TestFixtures.state_digest(s)
	var rng_before: int = s.rng.state

	# 1. GameQuery.biography expands live in EN and VI without touching WorldDB.
	var bio_en: Dictionary = GameQuery.biography(s, pid_a, {"loc": loc_en, "page_size": 100})
	var bio_vi: Dictionary = GameQuery.biography(s, pid_a, {"loc": loc_vi, "page_size": 100})
	var found_en: String = ""
	var found_vi: String = ""
	for row_v in Array(bio_en.get("events", [])):
		if row_v is Dictionary and str((row_v as Dictionary).get("id", "")) == ev_id:
			found_en = str((row_v as Dictionary).get("text", ""))
			break
	for row_v in Array(bio_vi.get("events", [])):
		if row_v is Dictionary and str((row_v as Dictionary).get("id", "")) == ev_id:
			found_vi = str((row_v as Dictionary).get("text", ""))
			break

	_assert_prose_clean(found_en, "GameQuery.biography EN")
	_assert_prose_clean(found_vi, "GameQuery.biography VI")
	assert_true(found_en != found_vi, "biography live EN <-> VI switch must change rendered prose")
	assert_true(found_en.contains(name_a), "biography EN must resolve actor name from WorldDB")
	assert_true(found_vi.contains(name_a), "biography VI must resolve actor name from WorldDB")
	assert_false(found_en.contains(pid_a), "biography EN must not leak raw person id %s" % pid_a)
	assert_false(found_vi.contains(pid_a), "biography VI must not leak raw person id %s" % pid_a)

	# 2. GameQuery.world_ledgers direct cause_ref / event_id lookup expands live in EN and VI.
	var led_en: Dictionary = GameQuery.world_ledgers(s, "eras", {"loc": loc_en, "event_id": ev_id})
	var led_vi: Dictionary = GameQuery.world_ledgers(s, "eras", {"loc": loc_vi, "event_id": ev_id})
	assert_eq(Array(led_en.get("items", [])).size(), 1, "world_ledgers EN found event")
	assert_eq(Array(led_vi.get("items", [])).size(), 1, "world_ledgers VI found event")
	var led_txt_en: String = str((led_en["items"][0] as Dictionary).get("text", ""))
	var led_txt_vi: String = str((led_vi["items"][0] as Dictionary).get("text", ""))
	assert_eq(led_txt_en, found_en, "world_ledgers EN matches biography EN deterministically")
	assert_eq(led_txt_vi, found_vi, "world_ledgers VI matches biography VI deterministically")

	# 3. GameQuery.event_news & person_last_event expand live via registered l10n provider.
	GameQuery.register_l10n_provider(loc_en)
	var last_en: Dictionary = GameQuery.person_last_event(s, pid_a)
	assert_eq(str(last_en.get("text", "")), found_en, "person_last_event expands EN prose")
	GameQuery.register_l10n_provider(loc_vi)
	var last_vi: Dictionary = GameQuery.person_last_event(s, pid_a)
	assert_eq(str(last_vi.get("text", "")), found_vi, "person_last_event expands VI prose")
	var news_vi: Dictionary = GameQuery.event_news(s, 50, 0, "all")
	var found_news_vi: String = ""
	for nev_v in Array(news_vi.get("news", [])):
		if nev_v is Dictionary and str((nev_v as Dictionary).get("id", "")) == ev_id:
			found_news_vi = str((nev_v as Dictionary).get("text", ""))
			break
	if found_news_vi != "":
		assert_eq(found_news_vi, found_vi, "event_news expands VI prose identically")

	# 4. Zero WorldDB write-back and zero session.rng mutation (ADR-0006, ADR-0002).
	var raw_persisted: Dictionary = s.db.peek_record("events", ev_id)
	assert_eq(str(raw_persisted.get("text", "")), "", "ProseComposer must NEVER write expanded text back to WorldDB")
	assert_eq(TestFixtures.state_digest(s), digest_before, "read-time prose expansion must never mutate WorldDB")
	assert_eq(s.rng.state, rng_before, "read-time prose expansion must consume 0 session.rng draws")

	s.shutdown()


func test_2500_event_combinatorial_entropy_benchmark_en_and_vi() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# Realistic pools mirroring a 200-year continent corpus (~80 actors, ~40 places, ~20 sects).
	var actors: Array[String] = []
	var surnames := ["Lâm", "Trần", "Tô", "Bạch", "Cố", "Lục", "Thẩm", "Diệp", "Tần", "Hứa", "Mục", "Kỷ", "Tạ", "Ôn", "Hàn", "Nghiêm"]
	var givens := ["Thanh Hư", "Mặc Vân", "Hàn Nguyệt", "Diệc Phong", "Trường Thanh", "Triều Ca", "Uyên Minh", "Cô Thành", "Mộng Dao", "Vân Hạc"]
	for sn in surnames:
		for gn in givens:
			actors.append("%s %s" % [sn, gn])
			if actors.size() >= 80:
				break
		if actors.size() >= 80:
			break

	var place_prefixes := [
		"Thanh", "Bạch", "Hắc", "Xích", "Hoàng", "Ngọc", "Linh", "Vân",
		"Sương", "Nguyệt", "Thái", "Huyền", "Kim", "Mộc", "Thủy", "Hỏa",
		"Phong", "Lôi", "Băng", "Tử", "Bích", "Đông", "Tây", "Nam",
		"Bắc", "Thương", "Minh", "U", "Cửu", "Vạn", "Long", "Phượng",
		"Hạc", "Tùng", "Mai", "Trúc", "Liên", "Thạch", "Tuyền", "Khê",
	]
	var place_suffixes := ["Hà Trấn", "Sơn Cốc", "Vân Phong", "Linh Đàm", "Cổ Thành", "Thạch Lĩnh", "Đạo Cảng", "Hải Đảo"]
	var places: Array[String] = []
	for i in 40:
		places.append("%s %s" % [place_prefixes[i], place_suffixes[i % place_suffixes.size()]])
	var sect_prefixes := [
		"Lạc Hà", "Thiên Xu", "Băng Tâm", "Vân Tiêu", "Xích Diễm",
		"Thanh Liên", "Huyền Minh", "Kim Kiếm", "Ngọc Hồ", "Thái Dương",
		"Thái Âm", "Hàn Giang", "Yên Vũ", "Cửu Lôi", "Bạch Hạc",
		"Tử Vi", "Trường Sinh", "Phong Lôi", "U Minh", "Đông Hải",
	]
	var sect_suffixes := ["Tông", "Cung", "Các", "Lâu", "Môn"]
	var sects: Array[String] = []
	for i in 20:
		sects.append("%s %s" % [sect_prefixes[i], sect_suffixes[i % sect_suffixes.size()]])
	var items: Array[String] = [
		"Thanh Liên Cổ Ấn", "Huyền Thiên Kiếm", "Ngọc Hồ Đỉnh", "Xích Hỏa Châu",
		"Thái Ất Phù Kính", "Lôi Âm Chung", "Băng Phách Trâm", "Cửu U Cổ Đao",
	]

	var corpus_en: Array[String] = []
	var corpus_vi: Array[String] = []
	var masked_en: Array[String] = []
	var masked_vi: Array[String] = []
	var n_events: int = 2500
	var sample_prints: Array[String] = []

	for i in n_events:
		var actor: String = actors[i % actors.size()]
		var target: String = actors[(i * 7 + 13) % actors.size()]
		if target == actor:
			target = actors[(i + 1) % actors.size()]
		var place: String = places[(i * 3 + 5) % places.size()] if (i % 7 != 0) else ""
		var sect: String = sects[(i * 5 + 2) % sects.size()] if (i % 3 != 0) else ""
		var other_sect: String = sects[(i * 5 + 9) % sects.size()]
		var item: String = items[i % items.size()]
		var motive: String = _ALL_MOTIVES[i % _ALL_MOTIVES.size()]
		var trait_tag: String = _ALL_TRAITS[(i * 3) % _ALL_TRAITS.size()]
		var realm: String = _ALL_REALMS[i % _ALL_REALMS.size()]
		var mem_k: String = _ALL_MEMORY_KINDS[i % _ALL_MEMORY_KINDS.size()]
		var eid: String = "e_bench_%d" % i

		var cid: String = ""
		var slots: Dictionary = {
			"actor": actor,
			"target": target,
			"place": place,
			"sect": sect,
			"other_sect": other_sect,
			"item": item,
			"motive": motive,
			"trait_tag": trait_tag,
			"realm": realm,
			"mem_kind": mem_k,
		}

		var bucket: int = i % 20
		if bucket < 8:
			# 40% Emergent Arc stages across all 8 families x 4 stages
			cid = "arc_stage"
			slots["family"] = _ALL_ARC_FAMILIES[i % _ALL_ARC_FAMILIES.size()]
			slots["beat"] = (i % 4) + 1
		elif bucket == 8:
			cid = "arc_fallback"
			slots["outcome"] = _ALL_FALLBACK_REASONS[i % _ALL_FALLBACK_REASONS.size()]
		elif bucket in [9, 10]:
			cid = "milestone_intent"
			slots["kind"] = _ALL_MILESTONE_KINDS[i % _ALL_MILESTONE_KINDS.size()]
		elif bucket in [11, 12]:
			cid = "milestone_outcome"
			var ms_ocs := [
				"forged_art", "forged_relic", "took_protege", "sought_protege",
				"usurped_elder", "prestige_gain", "repelled", "founded_clan",
				"seclusion_insight", "scarred", "ruin_pilgrimage",
			]
			var chosen_oc: String = ms_ocs[i % ms_ocs.size()]
			slots["outcome"] = chosen_oc
			slots["kind"] = _ALL_MILESTONE_KINDS[i % _ALL_MILESTONE_KINDS.size()]
			if chosen_oc == "forged_art" or chosen_oc == "forged_relic":
				slots["name_parts"] = {
					"p": i % 16,
					"c": (i * 3) % 16,
					"s": i % 12,
					"k": "relic" if chosen_oc == "forged_relic" else "art",
					"surname": surnames[i % surnames.size()],
				}
			elif chosen_oc == "founded_clan":
				slots["lineage_parts"] = {"founder": actor, "kind": "blood", "style": i % 4}
		elif bucket == 13:
			cid = "memory_entry"
			slots["mem_kind"] = _ALL_MEMORY_KINDS[i % _ALL_MEMORY_KINDS.size()]
		elif bucket == 14:
			cid = "trait_shift"
			slots["old_trait"] = _ALL_TRAITS[(i + 5) % _ALL_TRAITS.size()]
			slots["new_trait"] = _ALL_TRAITS[(i + 11) % _ALL_TRAITS.size()]
		elif bucket == 15:
			cid = "lineage_founded"
			var lkind: String = "blood" if (i % 2 == 0) else "su_mon"
			slots["kind"] = lkind
			slots["lineage_parts"] = {"founder": actor, "kind": lkind, "style": i % 4}
		elif bucket == 16:
			cid = "coloc_duel"
			var d_ocs := ["lethal", "upset", "victory"]
			slots["outcome"] = d_ocs[i % d_ocs.size()]
		elif bucket == 17:
			cid = "coloc_bond"
			var b_ocs := ["dao_lu", "sworn", "friend", "master_disciple", "reconcile"]
			slots["outcome"] = b_ocs[i % b_ocs.size()]
		elif bucket == 18:
			cid = "coloc_betrayal"
			var x_ocs := ["betrayal", "grudge", "ambush"]
			slots["outcome"] = x_ocs[i % x_ocs.size()]
		else:
			var p2_pick: int = (i / 20) % 3
			if p2_pick == 0:
				cid = "dynamic_era_shift"
				slots["archetype"] = _ALL_ERA_ARCHETYPES[i % _ALL_ERA_ARCHETYPES.size()]
			elif p2_pick == 1:
				cid = "great_power_shift"
				slots["kind"] = _ALL_GP_SHIFTS[i % _ALL_GP_SHIFTS.size()]
			else:
				cid = "ruin_formed"
				slots["kind"] = _ALL_RUIN_KINDS[i % _ALL_RUIN_KINDS.size()]

		var en_h: String = ProseComposer.compose(loc_en, cid, slots, eid)
		var vi_h: String = ProseComposer.compose(loc_vi, cid, slots, eid)
		_assert_prose_clean(en_h, "bench EN #%d %s" % [i, cid])
		_assert_prose_clean(vi_h, "bench VI #%d %s" % [i, cid])
		_assert_no_vi_bare_particle(vi_h, "bench VI #%d %s" % [i, cid])
		if cid != "ruin_formed" and cid != "great_power_shift":
			_assert_max_one_location(en_h, place, sect, "bench EN #%d %s" % [i, cid])
			_assert_max_one_location(vi_h, place, sect, "bench VI #%d %s" % [i, cid])
		corpus_en.append(en_h)
		corpus_vi.append(vi_h)
		masked_en.append(ProseComposer.mask_proper_names(en_h, slots, loc_en))
		masked_vi.append(ProseComposer.mask_proper_names(vi_h, slots, loc_vi))

	var stats_en: Dictionary = _measure_corpus_variety(corpus_en, masked_en)
	var stats_vi: Dictionary = _measure_corpus_variety(corpus_vi, masked_vi)

	print(
		"PROSE_BENCHMARK_EN_MASKED n=%d H_headline=%.4f H_stem_masked=%.4f top10_stem_masked=%.4f dup_share=%.4f unique_stems=%d" % [
			n_events,
			float(stats_en["h_headline"]),
			float(stats_en["h_stem"]),
			float(stats_en["top10_stem_share"]),
			float(stats_en["exact_dup_share"]),
			int(stats_en["unique_stems"]),
		]
	)
	print(
		"PROSE_BENCHMARK_VI_MASKED n=%d H_headline=%.4f H_stem_masked=%.4f top10_stem_masked=%.4f dup_share=%.4f unique_stems=%d" % [
			n_events,
			float(stats_vi["h_headline"]),
			float(stats_vi["h_stem"]),
			float(stats_vi["top10_stem_share"]),
			float(stats_vi["exact_dup_share"]),
			int(stats_vi["unique_stems"]),
		]
	)

	# Print 10 real composed EN + VI sample headlines across duels, milestones, arcs, bonds, lineages.
	var showcase_cases: Array[Dictionary] = [
		{"tag": "coloc_duel:lethal", "cid": "coloc_duel", "eid": "e_show_01", "slots": {"actor": "Mạc Vũ Hiên", "target": "Công Tôn Nga", "place": "Thanh Hà Trấn", "sect": "Sương Tùng Các", "outcome": "lethal", "trait_tag": "wrathful"}},
		{"tag": "coloc_duel:upset", "cid": "coloc_duel", "eid": "e_show_02", "slots": {"actor": "Khang Tử Hà", "target": "Lệnh Hồ Ưng", "place": "Ô Đề Thôn", "sect": "Thiên Xu Tông", "outcome": "upset", "trait_tag": "brave"}},
		{"tag": "milestone:forged_relic", "cid": "milestone_outcome", "eid": "e_show_03", "slots": {"actor": "Biện Vãn Tình", "place": "Ngọc Tuyền Cốc", "sect": "Thúy Vi Tông", "outcome": "forged_relic", "name_parts": {"p": 0, "c": 0, "s": 0, "k": "relic", "surname": "Biện"}, "trait_tag": "patient"}},
		{"tag": "milestone:forged_art", "cid": "milestone_outcome", "eid": "e_show_04", "slots": {"actor": "Biện Vãn Tình", "place": "Linh Vụ Sơn", "outcome": "forged_art", "name_parts": {"p": 0, "c": 0, "s": 1, "k": "art", "surname": "Biện"}, "trait_tag": "calm"}},
		{"tag": "milestone:repelled", "cid": "milestone_outcome", "eid": "e_show_05", "slots": {"actor": "Tiền Ngũ Phân", "sect": "Thiên Bảo Trai", "outcome": "repelled", "trait_tag": "ambitious"}},
		{"tag": "milestone:scarred", "cid": "milestone_outcome", "eid": "e_show_06", "slots": {"actor": "Trương Đan Phượng", "place": "Thính Vũ Lâu", "outcome": "scarred", "trait_tag": "stubborn"}},
		{"tag": "milestone:sought_protege", "cid": "milestone_outcome", "eid": "e_show_07", "slots": {"actor": "Cố Trường Thanh", "sect": "Thiên Xu Tông", "outcome": "sought_protege", "trait_tag": "reclusive"}},
		{"tag": "arc_fallback:soft_pivot", "cid": "arc_fallback", "eid": "e_show_08", "slots": {"actor": "Vạn Trúc", "target": "Tần Hinh", "place": "Thanh Minh Lĩnh", "outcome": "soft_pivot", "trait_tag": "pragmatic"}},
		{"tag": "lineage:blood", "cid": "lineage_founded", "eid": "e_show_09", "slots": {"actor": "Vưu Cẩm Thư", "place": "Đông Lâm Trấn", "kind": "blood", "lineage_parts": {"founder": "Vưu Cẩm Thư", "kind": "blood", "style": 0}, "motive": "legacy"}},
		{"tag": "lineage:su_mon", "cid": "lineage_founded", "eid": "e_show_10", "slots": {"actor": "Úy Thanh Diễm", "sect": "Lạc Hà Tông", "kind": "su_mon", "lineage_parts": {"founder": "Úy Thanh Diễm", "kind": "su_mon", "style": 0}, "motive": "legacy"}},
	]
	for sc in showcase_cases:
		var sc_en: String = ProseComposer.compose(loc_en, str(sc["cid"]), sc["slots"] as Dictionary, str(sc["eid"]))
		var sc_vi: String = ProseComposer.compose(loc_vi, str(sc["cid"]), sc["slots"] as Dictionary, str(sc["eid"]))
		sample_prints.append("SAMPLE[%s]\n  EN: %s\n  VI: %s" % [str(sc["tag"]), sc_en, sc_vi])
	print("\n".join(sample_prints))

	# AC-NA-21 hard quality gates on NAME-MASKED stems in BOTH EN and VI:
	assert_true(float(stats_en["h_headline"]) >= 0.85, "EN headline Shannon entropy %.4f must be >= 0.85" % float(stats_en["h_headline"]))
	assert_true(float(stats_en["h_stem"]) >= 0.85, "EN NAME-MASKED stem Shannon entropy %.4f must be >= 0.85" % float(stats_en["h_stem"]))
	assert_true(float(stats_en["top10_stem_share"]) <= 0.08, "EN NAME-MASKED top-10 stem share %.4f must be <= 8%%" % float(stats_en["top10_stem_share"]))
	assert_true(float(stats_en["exact_dup_share"]) <= 0.015, "EN exact duplicate share %.4f must be <= 1.5%%" % float(stats_en["exact_dup_share"]))

	assert_true(float(stats_vi["h_headline"]) >= 0.85, "VI headline Shannon entropy %.4f must be >= 0.85" % float(stats_vi["h_headline"]))
	assert_true(float(stats_vi["h_stem"]) >= 0.85, "VI NAME-MASKED stem Shannon entropy %.4f must be >= 0.85" % float(stats_vi["h_stem"]))
	assert_true(float(stats_vi["top10_stem_share"]) <= 0.08, "VI NAME-MASKED top-10 stem share %.4f must be <= 8%%" % float(stats_vi["top10_stem_share"]))
	assert_true(float(stats_vi["exact_dup_share"]) <= 0.015, "VI exact duplicate share %.4f must be <= 1.5%%" % float(stats_vi["exact_dup_share"]))


func test_memory_other_name_bond_fallback_and_season_neutral_pools() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# P1-4: memory slots storing {"other": name} preserve the other person's name instead of dropping to fallback.
	var with_other_en: String = ProseComposer.compose(
		loc_en, "memory_entry", {"actor": "Lâm Thanh Hư", "mem_kind": "bond_formed", "other": "Tô Bích Hà"}, "mem_other_1"
	)
	var with_other_vi: String = ProseComposer.compose(
		loc_vi, "memory_entry", {"actor": "Lâm Thanh Hư", "mem_kind": "bond_formed", "other": "Tô Bích Hà"}, "mem_other_1"
	)
	assert_true(with_other_en.contains("Tô Bích Hà"), "EN bond memory preserves slots.other: %s" % with_other_en)
	assert_true(with_other_vi.contains("Tô Bích Hà"), "VI bond memory preserves slots.other: %s" % with_other_vi)
	assert_false(with_other_en.contains("rival cultivator"), "EN bond memory with other must not fall back to rival")
	assert_false(with_other_vi.contains("đối thủ"), "VI bond memory with other must not fall back to đối thủ")

	# P1-4 fallback: positive/bond memory with NO target never reads "a rival cultivator" / "một vị đối thủ".
	for mk in ["bond_formed", "dao_lu_bond", "sworn_brother", "took_protege"]:
		var fb_en: String = ProseComposer.compose(loc_en, "memory_entry", {"actor": "Lâm Thanh Hư", "mem_kind": mk}, "mem_fb_" + mk)
		var fb_vi: String = ProseComposer.compose(loc_vi, "memory_entry", {"actor": "Lâm Thanh Hư", "mem_kind": mk}, "mem_fb_" + mk)
		assert_false(fb_en.to_lower().contains("rival cultivator"), "EN '%s' fallback must never say rival cultivator: %s" % [mk, fb_en])
		assert_false(fb_vi.to_lower().contains("đối thủ"), "VI '%s' fallback must never say đối thủ: %s" % [mk, fb_vi])

	# P1-7 & Prose P2 #29/#32: verify neutralized season-agnostic pools and aligned phrases.
	var en_doc: Dictionary = loc_en.load_overlay_document("prose_composer", "en")["records"] as Dictionary
	var vi_doc: Dictionary = loc_vi.load_overlay_document("prose_composer", "vi")["records"] as Dictionary
	assert_false(str(en_doc["openings"]["general"][12]).to_lower().contains("autumn"))
	assert_false(str(en_doc["openings"]["general"][18]).to_lower().contains("winter"))
	assert_false(str(en_doc["openings"]["general"][26]).to_lower().contains("spring"))
	assert_false(str(en_doc["sect_phrases"]["inline"][4]).to_lower().contains("prestige"))
	assert_false(str(vi_doc["sect_phrases"]["inline"][4]).to_lower().contains("thanh thế"))
	assert_false(str(en_doc["loc_phrases"]["lead"][11]).begins_with("Above"))
	assert_false(str(vi_doc["loc_phrases"]["lead"][11]).begins_with("Dưới"))


func _assert_paired_bank_shapes(en_node: Variant, vi_node: Variant, path: String) -> void:
	if en_node is Dictionary:
		assert_true(vi_node is Dictionary, "%s must be Dictionary in VI" % path)
		var ed: Dictionary = en_node as Dictionary
		var vd: Dictionary = vi_node as Dictionary
		var ek: Array = ed.keys()
		var vk: Array = vd.keys()
		ek.sort()
		vk.sort()
		assert_eq(ek, vk, "EN/VI keys must match 1:1 at %s" % path)
		for k in ek:
			_assert_paired_bank_shapes(ed[k], vd[k], "%s.%s" % [path, str(k)])
	elif en_node is Array:
		assert_true(vi_node is Array, "%s must be Array in VI" % path)
		var ea: Array = en_node as Array
		var va: Array = vi_node as Array
		assert_eq(ea.size(), va.size(), "EN/VI array lengths must match 1:1 at %s (%d vs %d)" % [path, ea.size(), va.size()])
		for idx in ea.size():
			if ea[idx] is Dictionary or ea[idx] is Array:
				_assert_paired_bank_shapes(ea[idx], va[idx], "%s[%d]" % [path, idx])


func test_en_vi_scene_parity_cause_stakes_word_echo_and_trait_mood_gating() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	# 1. Strict 1:1 EN <-> VI structural, array-length, and frame_bank parity across ALL prose_composer.json banks.
	var en_doc: Dictionary = loc_en.load_overlay_document("prose_composer", "en")["records"] as Dictionary
	var vi_doc: Dictionary = loc_vi.load_overlay_document("prose_composer", "vi")["records"] as Dictionary
	_assert_paired_bank_shapes(en_doc, vi_doc, "prose_composer")
	var en_fb: Array = en_doc["frame_banks"] as Array
	var vi_fb: Array = vi_doc["frame_banks"] as Array
	assert_eq(en_fb.size(), vi_fb.size(), "frame_banks count must match 1:1")
	for bi in en_fb.size():
		assert_eq(int((en_fb[bi] as Dictionary)["weight"]), int((vi_fb[bi] as Dictionary)["weight"]), "frame_banks[%d] weight must match" % bi)

	# 2. Word-echo detector catches known clashes and ZERO composed headlines across all event types trigger echo.
	assert_true(ProseComposer.has_word_echo("Echoing chimes echoed across the valley."), "word echo detector must catch Echoing...echoed")
	assert_false(ProseComposer.has_word_echo("Hall bronze chimes rang out as Lâm Thanh Hư prevailed."), "clean sentence must pass word echo detector")

	var extended_cases: Array[Dictionary] = [
		{"cid": "duel_win", "slots": {"actor": "Lâm Thanh Hư", "target": "Trần Mặc Vân", "place": "Thanh Hà Trấn", "sect": "Lạc Hà Tông", "rival_reason": "blood_grudge"}},
		{"cid": "duel_spar", "slots": {"actor": "Lâm Thanh Hư", "target": "Trần Mặc Vân", "place": "Thanh Hà Trấn", "rival_reason": "sect_standing"}},
		{"cid": "duel_lethal", "slots": {"actor": "Lâm Thanh Hư", "target": "Trần Mặc Vân", "place": "Thanh Hà Trấn", "item": "Thanh Liên Cổ Ấn"}},
		{"cid": "bond_formed", "slots": {"actor": "Tần Mộng Dao", "target": "Hứa Thanh Phong", "place": "Mai Hoa Đàm", "tie_kind": "sworn"}},
		{"cid": "betrayal", "slots": {"actor": "Ôn Độc Tâm", "target": "Kỷ Vân Hạc", "place": "Hắc Phong Hạp", "memory_trigger": "broken_oath"}},
		{"cid": "arc_climax", "slots": {"actor": "Tô Hàn Nguyệt", "target": "Bạch Diệc Phong", "place": "Linh Vụ Sơn", "family": "blood_vendetta", "beat": 4}},
		{"cid": "milestone_complete", "slots": {"actor": "Cố Trường Thanh", "target": "Ôn Độc Tâm", "place": "Thánh Phong", "kind": "avenge_fallen_kin", "outcome": "avenged_kin"}},
		{"cid": "milestone_complete", "slots": {"actor": "Cố Trường Thanh", "sect": "Thiên Xu Tông", "kind": "claim_sect_elder_seat", "outcome": "claimed_elder_seat"}},
		{"cid": "milestone_complete", "slots": {"actor": "Cố Trường Thanh", "place": "Ngọc Tuyền Cốc", "kind": "alchemy_grand_concoction", "outcome": "grand_concoction"}},
		{"cid": "milestone_complete", "slots": {"actor": "Cố Trường Thanh", "place": "Thánh Phong", "kind": "pilgrimage_holy_peak", "outcome": "holy_pilgrimage"}},
		{"cid": "trait_drift", "slots": {"actor": "Lục Triều Ca", "old_trait": "trusting", "new_trait": "cautious", "mem_kind": "betrayal"}},
		{"cid": "sect_shattered", "slots": {"sect": "Huyền Minh Tông", "other_sect": "Thiên Xu Tông", "place": "Cổ Chiến Trường"}},
		{"cid": "sect_schism", "slots": {"sect": "Lạc Hà Tông", "actor": "Thẩm Uyên", "place": "Thanh Hà Trấn"}},
		{"cid": "war_declared", "slots": {"sect": "Thiên Xu Tông", "other_sect": "Xích Diễm Môn", "place": "Biên Cương"}},
		{"cid": "war_ended", "slots": {"sect": "Thiên Xu Tông", "other_sect": "Xích Diễm Môn", "place": "Biên Cương", "outcome": "victory"}},
		{"cid": "ht_ascended", "slots": {"actor": "Lâm Thanh Hư", "place": "Vân Tiêu Phong", "sect": "Thiên Xu Tông"}},
		{"cid": "ht_fallen", "slots": {"actor": "Lâm Thanh Hư", "place": "Vân Tiêu Phong", "sect": "Thiên Xu Tông"}},
		{"cid": "npc_event", "slots": {"actor": "Khổng Đương Quy", "target": "Tạ Vô Khuyết", "place": "Thanh Hà Trấn", "title": "Old Grudge Erupts"}},
	]
	for ci in extended_cases.size():
		var c: Dictionary = extended_cases[ci]
		var cid: String = str(c["cid"])
		var sl: Dictionary = c["slots"] as Dictionary
		for rep in 6:
			var eid: String = "e_ext_%d_%d" % [ci, rep]
			var en_s: String = ProseComposer.compose(loc_en, cid, sl, eid)
			var vi_s: String = ProseComposer.compose(loc_vi, cid, sl, eid)
			_assert_prose_clean(en_s, "ext EN %s #%d" % [cid, rep])
			_assert_prose_clean(vi_s, "ext VI %s #%d" % [cid, rep])
			_assert_no_vi_bare_particle(vi_s, "ext VI %s #%d" % [cid, rep])
			assert_false(ProseComposer.has_word_echo(en_s), "EN word echo in %s: %s" % [cid, en_s])
			assert_false(ProseComposer.has_word_echo(vi_s), "VI word echo in %s: %s" % [cid, vi_s])

	# 3. Trait/tone mood gating: reclusive characters NEVER get extroverted codas/inflections; deaths NEVER get celebratory codas.
	for i in 60:
		var rec_en: String = ProseComposer.compose(
			loc_en, "milestone_outcome",
			{"actor": "Cố Trường Thanh", "place": "Ngọc Tuyền Cốc", "outcome": "seclusion_insight", "trait_tag": "reclusive", "motive": "legacy"},
			"e_rec_mood_%d" % i
		)
		var rec_vi: String = ProseComposer.compose(
			loc_vi, "milestone_outcome",
			{"actor": "Cố Trường Thanh", "place": "Ngọc Tuyền Cốc", "outcome": "seclusion_insight", "trait_tag": "reclusive", "motive": "legacy"},
			"e_rec_mood_%d" % i
		)
		assert_false(_contains_any_ci(rec_en, ["stepping boldly", "wider current", "boasting", "thunderous cheers"]), "reclusive EN got extroverted tone: %s" % rec_en)
		assert_false(_contains_any_ci(rec_vi, ["bước mạnh vào dòng chảy", "khoe khoang", "tiếng reo hò"]), "reclusive VI got extroverted tone: %s" % rec_vi)

		var dth_en: String = ProseComposer.compose(
			loc_en, "coloc_duel",
			{"actor": "Diệp Cô Thành", "target": "Hàn Lập Quân", "place": "Kiếm Phong Thành", "outcome": "lethal", "trait_tag": "brave"},
			"e_dth_mood_%d" % i
		)
		var dth_vi: String = ProseComposer.compose(
			loc_vi, "coloc_duel",
			{"actor": "Diệp Cô Thành", "target": "Hàn Lập Quân", "place": "Kiếm Phong Thành", "outcome": "lethal", "trait_tag": "brave"},
			"e_dth_mood_%d" % i
		)
		assert_false(_contains_any_ci(dth_en, ["brightening the festival", "warm cheers", "toast across"]), "lethal duel EN got celebratory coda: %s" % dth_en)
		assert_false(_contains_any_ci(dth_vi, ["tiếng reo hò", "mở tiệc ăn mừng", "nâng chén chúc mừng"]), "lethal duel VI got celebratory coda: %s" % dth_vi)

	# 4. Cause-and-stakes presence + ZERO repeated headlines across 50 random duel/drama headlines!
	var seen_en_50: Dictionary = {}
	var seen_vi_50: Dictionary = {}
	var cause_hits_en: int = 0
	var cause_hits_vi: int = 0
	var causes := ["blood_grudge", "relic_claim", "sect_standing", "broken_oath", "border_claim", "mentor_betrayal"]
	for i in 50:
		var cid50: String = "coloc_duel" if (i % 3 != 2) else "coloc_betrayal"
		var sl50 := {
			"actor": "Lâm Thanh Hư",
			"target": "Trần Mặc Vân",
			"place": "Thanh Hà Trấn",
			"sect": "Lạc Hà Tông",
			"item": "Thanh Liên Cổ Ấn",
			"outcome": "victory" if (i % 3 == 0) else ("upset" if i % 3 == 1 else "betrayal"),
			"rival_reason": causes[i % causes.size()],
			"trait_tag": "ambitious",
		}
		var h_en: String = ProseComposer.compose(loc_en, cid50, sl50, "e_fifty_%d" % i)
		var h_vi: String = ProseComposer.compose(loc_vi, cid50, sl50, "e_fifty_%d" % i)
		assert_false(seen_en_50.has(h_en), "duplicate EN headline inside 50-sample feed: %s" % h_en)
		assert_false(seen_vi_50.has(h_vi), "duplicate VI headline inside 50-sample feed: %s" % h_vi)
		seen_en_50[h_en] = true
		seen_vi_50[h_vi] = true
		if _contains_any_ci(h_en, ["grudge", "oath", "relic", "standing", "border", "betray", "claim", "Thanh Liên", "Lạc Hà", "Thanh Hà"]):
			cause_hits_en += 1
		if _contains_any_ci(h_vi, ["huyết thù", "lời thề", "bảo vật", "địa vị", "biên giới", "phản bội", "tranh đoạt", "Thanh Liên", "Lạc Hà", "Thanh Hà"]):
			cause_hits_vi += 1
	assert_eq(seen_en_50.size(), 50, "50 random EN headlines must have 0 exact duplicates")
	assert_eq(seen_vi_50.size(), 50, "50 random VI headlines must have 0 exact duplicates")
	assert_true(cause_hits_en >= 35, "most EN duel/drama headlines must carry explicit cause/stakes (got %d/50)" % cause_hits_en)
	assert_true(cause_hits_vi >= 35, "most VI duel/drama headlines must carry explicit cause/stakes (got %d/50)" % cause_hits_vi)


func test_vietnamese_artifact_and_beast_drop_names_zero_english_leaks() -> void:
	var loc_vi := _loc_vi()
	var forbidden_en: Array[String] = ["hide of", "fang of", "scale of", "bone of", "tiger", "dragon", "wolf", "bear", "blueprint", "of the "]

	# 1. Named item dict with bilingual name & named_key resolves to pure Vietnamese via items_named overlay.
	var tiger_item := {
		"id": "i_test_tiger",
		"named": "ngt-thach-khau-tiger-hide",
		"name": "Hide of the Thạch Khẩu Tiger (Thạch Khẩu Hổ Bì Giáp)",
		"kind": "artifact",
	}
	var vi_tiger_dict: String = ItemFactory.localize_item_name(tiger_item, loc_vi, "vi")
	assert_eq(vi_tiger_dict, "Thạch Khẩu Hổ Bì Giáp", "named tiger hide dict must resolve to pure VI overlay name")

	# 2. Stripped raw English string `"Hide of the Thạch Khẩu Tiger"` (from legacy event text_params) resolves cleanly via reverse lookup!
	var vi_tiger_raw: String = ItemFactory.localize_item_name("Hide of the Thạch Khẩu Tiger", loc_vi, "vi")
	assert_eq(vi_tiger_raw, "Thạch Khẩu Hổ Bì Giáp", "raw English tiger hide title must reverse-resolve to pure VI name")

	# 3. Procedural English beast-drop & blueprint names translate cleanly with ZERO English leaks.
	var proc_inputs := [
		"Hide of the Ngọc Sơn Tiger",
		"Fang of the Azure Wolf",
		"Scale of the Crimson Dragon",
		"Bone of the Black Bear",
		"Claw of the Iron Hawk",
		"Hide of the Thạch Khẩu Tiger Blueprint (Đồ Phổ)",
	]
	for raw_in in proc_inputs:
		var vi_out: String = ItemFactory.localize_item_name(raw_in, loc_vi, "vi")
		assert_true(vi_out != "" and vi_out != raw_in, "VI must translate '%s' (got '%s')" % [raw_in, vi_out])
		assert_false(_contains_any_ci(vi_out, forbidden_en), "VI artifact name leaked English word from '%s': '%s'" % [raw_in, vi_out])

	# 4. End-to-end ProseComposer + GameQuery VI artifact event must NEVER output `"Trọng bảo Hide of the..."`.
	var gd: GameData = TestFixtures.small_game_data(false)
	var s: GameSession = TestFixtures.cached_session(
		5260, {"mode": "roll", "name": "Quan Sát Giả", "gender": "male", "origin": "tan_tu"}, gd
	)
	var eid_art: String = s.db.log_event(
		s.year, s.season, "artifact_claimed", "", [], [], [],
		{
			"newsworthy": true,
			"text_key": "history.artifact_claimed_anon",
			"text_params": {"item": "Hide of the Thạch Khẩu Tiger"},
			"named_key": "ngt-thach-khau-tiger-hide",
		}
	)
	GameQuery.register_l10n_provider(loc_vi)
	var news_vi: Dictionary = GameQuery.event_news(s, 50, 0, "all")
	var art_line_vi: String = ""
	for row_v in Array(news_vi.get("news", [])):
		if row_v is Dictionary and str((row_v as Dictionary).get("id", "")) == eid_art:
			art_line_vi = str((row_v as Dictionary).get("text", ""))
			break
	assert_true(art_line_vi != "", "artifact event must appear in VI news feed")
	assert_true(art_line_vi.contains("Thạch Khẩu Hổ Bì Giáp"), "VI artifact news must use pure VI item name: %s" % art_line_vi)
	assert_false(_contains_any_ci(art_line_vi, forbidden_en), "VI artifact news must contain zero English words: %s" % art_line_vi)
	s.shutdown()


static func _measure_corpus_variety(headlines: Array[String], masked_headlines: Array[String] = []) -> Dictionary:
	var n: int = headlines.size()
	var use_masked: bool = masked_headlines.size() == n and n > 0
	if n <= 1:
		return {
			"h_headline": 1.0,
			"h_stem": 1.0,
			"top10_stem_share": 0.0,
			"exact_dup_share": 0.0,
			"unique_headlines": n,
			"unique_stems": n,
		}
	var exact_counts: Dictionary = {}
	var stem_counts: Dictionary = {}
	for i in n:
		var h: String = headlines[i]
		exact_counts[h] = int(exact_counts.get(h, 0)) + 1
		var stem_src: String = masked_headlines[i] if use_masked else h
		var stem: String = _prefix_stem(stem_src, 3)
		stem_counts[stem] = int(stem_counts.get(stem, 0)) + 1

	var h_headline: float = _normalized_shannon_entropy(exact_counts, n)
	var h_stem: float = _normalized_shannon_entropy(stem_counts, n)

	var stem_vals: Array[int] = []
	for c in stem_counts.values():
		stem_vals.append(int(c))
	stem_vals.sort()
	stem_vals.reverse()
	var top10_sum: int = 0
	for idx in mini(10, stem_vals.size()):
		top10_sum += stem_vals[idx]

	var dup_count: int = n - exact_counts.size()
	return {
		"h_headline": h_headline,
		"h_stem": h_stem,
		"top10_stem_share": float(top10_sum) / float(n),
		"exact_dup_share": float(dup_count) / float(n),
		"unique_headlines": exact_counts.size(),
		"unique_stems": stem_counts.size(),
	}


static func _normalized_shannon_entropy(counts: Dictionary, total: int) -> float:
	if total <= 1:
		return 1.0
	var log2_total: float = log(float(total)) / log(2.0)
	if log2_total <= 0.0:
		return 1.0
	var h: float = 0.0
	for raw_c in counts.values():
		var p: float = float(raw_c) / float(total)
		if p > 0.0:
			h -= p * (log(p) / log(2.0))
	return h / log2_total


static func _prefix_stem(text: String, max_words: int = 3) -> String:
	var cleaned: String = text.to_lower().replace(",", " ").replace(";", " ").replace(":", " ").replace("—", " ").replace(".", " ").replace("(", " ").replace(")", " ")
	var raw_words: PackedStringArray = cleaned.split(" ", false)
	var take: PackedStringArray = PackedStringArray()
	for w in raw_words:
		if not w.is_empty():
			take.append(w)
			if take.size() >= max_words:
				break
	return " ".join(take)


## Regression (P0-3): EN and VI MUST lock onto the exact same winning `echo_try`, `seed_eid`,
## and location/sect wrap flags across 60 varied events, 3-word phrase repeats trigger echo,
## betrayals/sworn bonds NEVER claim forbidden love under `hook_kind="courtship"`, and
## `great_power_shift` (`sect_schism`) renders explicit schism headlines without duplicates.
func test_en_vi_echo_parity_and_prose_contradiction_fixes() -> void:
	assert_true(
		ProseComposer.has_word_echo("Rivals argued, splitting the mountain gate, splitting the mountain gate over tribute."),
		"has_word_echo must catch repeated 3-word phrases anywhere in the sentence"
	)
	assert_false(
		ProseComposer.has_word_echo("Before the quiet of dawn, Elder Han forged a luminous sword."),
		"clean literary sentence must not trip has_word_echo"
	)

	var test_specs: Array[Dictionary] = [
		{"cid": "coloc_duel", "slots": {"actor": "Hàn Lập", "target": "Lệ Phi Vũ", "place": "Thanh Ngưu Trấn", "sect": "Thất Huyền Môn", "outcome": "victory"}},
		{"cid": "coloc_betrayal", "slots": {"actor": "Mặc Cư Nhân", "target": "Hàn Lập", "place": "Thất Huyền Môn", "hook_kind": "courtship", "outcome": "betrayal"}},
		{"cid": "coloc_bond", "slots": {"actor": "Hàn Lập", "target": "Trương Thiết", "place": "Gia Nguyên Thành", "hook_kind": "courtship", "outcome": "sworn"}},
		{"cid": "sect_schism", "slots": {"sect": "Yểm Nguyệt Tông", "other_sect": "Thanh Lam Các", "kind": "succession"}},
		{"cid": "great_power_shift", "slots": {"sect": "Hoàng Phong Cốc", "other_sect": "Linh Thú Sơn", "kind": "sect_schism"}},
	]
	for idx in 40:
		var sp: Dictionary = test_specs[idx % test_specs.size()]
		var eid: String = "ev_parity_%03d" % idx
		var en_m: Dictionary = ProseComposer.compose_debug_indices(null, str(sp["cid"]), sp["slots"] as Dictionary, eid, "en")
		var vi_m: Dictionary = ProseComposer.compose_debug_indices(null, str(sp["cid"]), sp["slots"] as Dictionary, eid, "vi")
		assert_eq(int(en_m.get("echo_try", -1)), int(vi_m.get("echo_try", -2)), "EN & VI must select identical echo_try for %s" % eid)
		assert_eq(str(en_m.get("seed_eid", "")), str(vi_m.get("seed_eid", "")), "EN & VI must share identical seed_eid for %s" % eid)
		assert_eq(bool(en_m.get("use_place_wrap", false)), bool(vi_m.get("use_place_wrap", false)), "EN & VI must match use_place_wrap for %s" % eid)
		assert_eq(bool(en_m.get("use_sect_wrap", false)), bool(vi_m.get("use_sect_wrap", false)), "EN & VI must match use_sect_wrap for %s" % eid)
		var en_txt: String = str(en_m.get("text", ""))
		var vi_txt: String = str(vi_m.get("text", ""))
		assert_false(en_txt.contains("Toward crisp midnight"), "no nonsense 'Toward crisp midnight' opening")
		assert_false(vi_txt.contains("Gần sáng nửa đêm") or vi_txt.contains("Gần đêm bình minh"), "no nonsense VI time-of-day opening")

	# Betrayal & sworn_bond under hook_kind="courtship" must NEVER say "secret devotion" / "forbidden".
	for bi in 20:
		var bet_en: String = ProseComposer.compose_for_locale(
			null, "coloc_betrayal",
			{"actor": "A", "target": "B", "hook_kind": "courtship", "outcome": "betrayal"},
			"bet_court_%d" % bi, "en"
		).to_lower()
		assert_false(bet_en.contains("secret devotion") or bet_en.contains("forbidden love"), "betrayal never claims secret devotion (%s)" % bet_en)
		var sw_en: String = ProseComposer.compose_for_locale(
			null, "coloc_bond",
			{"actor": "A", "target": "B", "hook_kind": "courtship", "outcome": "sworn"},
			"sworn_court_%d" % bi, "en"
		).to_lower()
		assert_false(sw_en.contains("secret devotion") or sw_en.contains("forbidden love"), "sworn bond never claims secret devotion (%s)" % sw_en)

	# Great Power shift with `shift_kind="sect_schism"` (even if slot stored "default") must render schism prose.
	var gp_ev := {
		"id": "ev_gp_schism_1",
		"type": "great_power_shift",
		"data": {
			"kind": "sect_schism",
			"shift_kind": "sect_schism",
			"sect_id": "s_parent",
			"prev_sect_id": "s_split",
			"prose": {"comp_id": "great_power_shift", "slots": {"kind": "default", "sect": "Hoàng Phong Cốc", "other_sect": "Thanh Phong Các"}},
		},
	}
	var gp_en: String = ProseComposer.compose_event(null, gp_ev, null, "en")
	assert_true(gp_en.contains("Thanh Phong Các"), "Great Power schism headline names splinter sect (%s)" % gp_en)
	assert_true(gp_en.to_lower().contains("schism") or gp_en.to_lower().contains("splinter") or gp_en.to_lower().contains("seceded"), "Great Power schism headline states schism (%s)" % gp_en)


## Cycle 3 Lane C3-C regression:
## 1) Peaceful beats (marriage/dao_lu, coloc_bond, alchemy, pilgrimage, seclusion, forge, protege)
##    NEVER receive generic conflict `cause_phrases.general` or ruin/sect-fall codas.
## 2) Impersonal macro/ruin/sect/era events NEVER receive person-inflections (`"showing keen presence of mind"`).
## 3) `frame_banks` NEVER emit semantic mismatches (`"cautious elders settled over the valley"`) and
##    subjective `memory_entry` items NEVER get exterior rumor frames.
## 4) `sect_schism` consumes `parent_sect_name`, `splinter_sect_name`, `cause` explicitly in EN & VI.
func test_cycle3_category_gated_prose_zero_cause_spam_inflections_ruin_codas_and_frames() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()

	var conflict_spam_en: Array[String] = [
		"long-brewing tensions",
		"veiled maneuvering",
		"scarce cultivation resources",
		"ambitions long concealed",
		"crossed the point of no return",
	]
	var conflict_spam_vi: Array[String] = [
		"căng thẳng âm ỉ",
		"tài nguyên tu luyện khan hiếm",
		"tham vọng giấu kín",
		"ngưỡng không thể vãn hồi",
	]
	var ruin_codas_en: Array[String] = [
		"solemn scar etched permanently into the map",
		"even high walls can fall",
		"haunted monument",
		"mighty halls can crumble",
		"bleak signpost",
	]
	var ruin_codas_vi: Array[String] = [
		"vết sẹo bi tráng khó phai",
		"thành cao vẫn có thể tan",
		"di tích u tịch đầy ám ảnh",
		"điện ngọc cũng có ngày sụp đổ",
	]
	var person_inflects_en: Array[String] = [
		"showing keen presence of mind",
		"without breaking stride",
		"guided by a steady dao heart",
		"displaying quiet resolve",
		"with seasoned composure",
		"with measured determination",
		"guided by hard-earned instincts",
		"in characteristic fashion",
		"with unmistakable intent",
	]
	var person_inflects_vi: Array[String] = [
		"bộc lộ sự tỉnh táo sắc bén",
		"giữ vững đạo tâm kiên định",
		"tỏ rõ quyết tâm trầm tĩnh",
		"với phong thái lão luyện",
		"nương theo trực giác tôi luyện",
	]

	# 1. Peaceful beats: ZERO generic conflict causes AND ZERO ruin/sect-fall codas across 40 seeds each!
	var peaceful_cases: Array[Dictionary] = [
		{"cid": "coloc_bond", "slots": {"actor": "Tần Mộng Dao", "target": "Hứa Thanh Phong", "place": "Mai Hoa Đàm", "outcome": "dao_lu", "tie_kind": "dao_lu"}},
		{"cid": "coloc_bond", "slots": {"actor": "Hàn Lập", "target": "Lệ Phi Vũ", "place": "Thanh Hà Trấn", "outcome": "sworn"}},
		{"cid": "bond_formed", "slots": {"actor": "Tần Mộng Dao", "target": "Hứa Thanh Phong", "outcome": "friend"}},
		{"cid": "milestone_outcome", "slots": {"actor": "Cố Trường Thanh", "place": "Ngọc Tuyền Cốc", "kind": "alchemy_grand_concoction", "outcome": "grand_concoction"}},
		{"cid": "milestone_outcome", "slots": {"actor": "Cố Trường Thanh", "place": "Thánh Phong", "kind": "pilgrimage_holy_peak", "outcome": "holy_pilgrimage"}},
		{"cid": "milestone_outcome", "slots": {"actor": "Cố Trường Thanh", "place": "Cổ Tháp", "kind": "ruin_pilgrimage", "outcome": "ruin_pilgrimage"}},
		{"cid": "milestone_outcome", "slots": {"actor": "Cố Trường Thanh", "place": "Linh Vụ Sơn", "kind": "seclusion_trial", "outcome": "seclusion_insight"}},
		{"cid": "milestone_outcome", "slots": {"actor": "Biện Vãn Tình", "place": "Ngọc Tuyền Cốc", "kind": "forge_signature_art_or_relic", "outcome": "forged_art", "name_parts": {"p": 1, "c": 2, "s": 3, "k": "art", "surname": "Biện"}}},
		{"cid": "milestone_outcome", "slots": {"actor": "Cố Trường Thanh", "target": "Mục Tiểu Lục", "kind": "take_protege", "outcome": "took_protege"}},
		{"cid": "memory_entry", "slots": {"actor": "Lâm Thanh Hư", "place": "Thanh Hà Trấn", "mem_kind": "realm_breakthrough", "realm": "ket_dan"}},
	]
	for pc in peaceful_cases:
		var cid: String = str(pc["cid"])
		var sl: Dictionary = pc["slots"] as Dictionary
		for i in 40:
			var eid: String = "c3_peace_%s_%d" % [cid, i]
			var en_s: String = ProseComposer.compose(loc_en, cid, sl, eid)
			var vi_s: String = ProseComposer.compose(loc_vi, cid, sl, eid)
			_assert_prose_clean(en_s, "c3 peace EN %s" % eid)
			_assert_prose_clean(vi_s, "c3 peace VI %s" % eid)
			assert_false(_contains_any_ci(en_s, conflict_spam_en), "peaceful %s EN leaked conflict cause: %s" % [cid, en_s])
			assert_false(_contains_any_ci(vi_s, conflict_spam_vi), "peaceful %s VI leaked conflict cause: %s" % [cid, vi_s])
			assert_false(_contains_any_ci(en_s, ruin_codas_en), "peaceful %s EN leaked ruin coda: %s" % [cid, en_s])
			assert_false(_contains_any_ci(vi_s, ruin_codas_vi), "peaceful %s VI leaked ruin coda: %s" % [cid, vi_s])

	# 2. Impersonal macro/ruin/sect/era events NEVER receive person-inflections!
	var macro_cases: Array[Dictionary] = [
		{"cid": "ruin_formed", "slots": {"sect": "Huyền Minh Tông", "place": "Cổ Chiến Trường", "kind": "fallen_great_sect", "trait_tag": "brave", "motive": "legacy"}},
		{"cid": "ruin_deepened", "slots": {"place": "Cổ Chiến Trường", "kind": "mega_battle"}},
		{"cid": "dynamic_era_shift", "slots": {"archetype": "warring_sects", "trait_tag": "ambitious", "motive": "ambition"}},
		{"cid": "great_power_shift", "slots": {"sect": "Thiên Xu Tông", "other_sect": "Băng Tâm Cung", "kind": "hegemon_change", "place": "Thanh Hà Trấn"}},
		{"cid": "sect_shattered", "slots": {"sect": "Huyền Minh Tông", "other_sect": "Thiên Xu Tông", "place": "Cổ Chiến Trường"}},
		{"cid": "sect_schism", "slots": {"parent_sect_name": "Lạc Hà Tông", "splinter_sect_name": "Thanh Phong Các", "cause": "doctrine", "place": "Thanh Hà Trấn"}},
		{"cid": "war_declared", "slots": {"sect": "Thiên Xu Tông", "other_sect": "Lạc Hà Tông", "kind": "compact_enforce", "place": "Biên Cương"}},
		{"cid": "war_ended", "slots": {"sect": "Thiên Xu Tông", "other_sect": "Lạc Hà Tông", "outcome": "truce", "place": "Biên Cương"}},
	]
	for mc in macro_cases:
		var cid_m: String = str(mc["cid"])
		var sl_m: Dictionary = mc["slots"] as Dictionary
		for i in 40:
			var eid_m: String = "c3_macro_%s_%d" % [cid_m, i]
			var en_m: String = ProseComposer.compose(loc_en, cid_m, sl_m, eid_m)
			var vi_m: String = ProseComposer.compose(loc_vi, cid_m, sl_m, eid_m)
			_assert_prose_clean(en_m, "c3 macro EN %s" % eid_m)
			_assert_prose_clean(vi_m, "c3 macro VI %s" % eid_m)
			assert_false(_contains_any_ci(en_m, person_inflects_en), "macro %s EN leaked person inflection: %s" % [cid_m, en_m])
			assert_false(_contains_any_ci(vi_m, person_inflects_vi), "macro %s VI leaked person inflection: %s" % [cid_m, vi_m])

	# 3. Subjective memory_entry NEVER gets exterior rumor frames, and frame_banks NEVER mix people/trails with weather verbs.
	var rumor_frames_en: Array[String] = [
		"scribes noted", "scribes recounted", "boatmen whispered", "innkeepers noted",
		"scouts reported", "couriers spread word", "with rumors already stirring",
		"upon receiving word from frontier couriers", "cautious elders gathered",
		"cautious elders settled over", "mountain trails settled over",
	]
	for i in 80:
		var mem_en: String = ProseComposer.compose(
			loc_en, "memory_entry",
			{"actor": "Lâm Thanh Hư", "place": "Thanh Hà Trấn", "mem_kind": "seclusion_insight"},
			"c3_mem_frame_%d" % i
		)
		assert_false(_contains_any_ci(mem_en, rumor_frames_en), "memory_entry EN got exterior rumor frame: %s" % mem_en)
		assert_false(mem_en.to_lower().contains("whispered that") or mem_en.to_lower().contains("noted that") or mem_en.to_lower().contains("spread word that"), "memory_entry EN leaked chronicler rumor lead: %s" % mem_en)

	# 4. sect_schism explicitly names parent_sect_name, splinter_sect_name, and cause in both EN & VI!
	for cause_k in ["doctrine", "succession", "elder_revolt"]:
		var sch_slots := {
			"parent_sect_name": "Lạc Hà Tông",
			"splinter_sect_name": "Thanh Phong Các",
			"cause": cause_k,
		}
		var sch_en: String = ProseComposer.compose(loc_en, "sect_schism", sch_slots, "c3_sch_%s" % cause_k)
		var sch_vi: String = ProseComposer.compose(loc_vi, "sect_schism", sch_slots, "c3_sch_%s" % cause_k)
		assert_true(sch_en.contains("Lạc Hà Tông") and sch_en.contains("Thanh Phong Các"), "sect_schism EN names both parent & splinter (%s): %s" % [cause_k, sch_en])
		assert_true(sch_vi.contains("Lạc Hà Tông") and sch_vi.contains("Thanh Phong Các"), "sect_schism VI names both parent & splinter (%s): %s" % [cause_k, sch_vi])


func test_c10_renewed_bond_demoted_memory_and_zero_semicolons() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	for i in 12:
		var rb_en: String = ProseComposer.compose(loc_en, "coloc_bond", {"actor": "Hàn Lập", "target": "Lệ Phi Vũ", "outcome": "friend", "renewed_bond": true}, "c10_p_rb_%d" % i)
		var rb_vi: String = ProseComposer.compose(loc_vi, "coloc_bond", {"actor": "Hàn Lập", "target": "Lệ Phi Vũ", "outcome": "friend", "renewed_bond": true}, "c10_p_rb_%d" % i)
		_assert_prose_clean(rb_en, "renewed_bond EN %d" % i)
		_assert_prose_clean(rb_vi, "renewed_bond VI %d" % i)
		assert_false(rb_en.to_lower().contains("new friendship") or rb_en.to_lower().contains("struck up"), "renewed_bond EN avoids first-meeting phrasing: %s" % rb_en)
		assert_false(rb_vi.to_lower().contains("thiện duyên mới"), "renewed_bond VI avoids first-meeting phrasing: %s" % rb_vi)
	for i in 6:
		var dm_en: String = ProseComposer.compose(loc_en, "memory_entry", {"actor": "Hàn Lập", "sect": "Thiên Xu Tông", "mem_kind": "demoted"}, "c10_p_dm_%d" % i)
		var dm_vi: String = ProseComposer.compose(loc_vi, "memory_entry", {"actor": "Hàn Lập", "sect": "Thiên Xu Tông", "mem_kind": "demoted"}, "c10_p_dm_%d" % i)
		_assert_prose_clean(dm_en, "demoted EN %d" % i)
		_assert_prose_clean(dm_vi, "demoted VI %d" % i)
		assert_false(dm_en.contains("; ") or dm_vi.contains("; "), "demoted memory has zero semicolon joins")


## Regression (REV-OPUS P1-3): `ProseComposerBatch.compose_bilingual_with_masks` must match
## `ProseComposer.compose_event` and `ProseComposer.mask_event_headline` 100% byte-for-byte
## across diverse `sect_succession` (`coup`, `violent`, `natural`, `fall`/`vacant`, etc.)
## and general events on both pure GDScript and native backends.
func test_prose_composer_batch_sect_succession_coup_and_general_parity() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var actors: Array[String] = [
		"Lâm Thanh Hư", "Trần Mặc Vân", "Tô Hàn Nguyệt", "Bạch Diệc Phong",
		"Cố Trường Thanh", "Lục Triều Ca", "Thẩm Uyên", "Diệp Cô Thành",
	]
	var sects: Array[String] = [
		"Thiên Xu Tông", "Lạc Hà Tông", "Băng Tâm Cung", "Vân Tiêu Các",
		"Xích Diễm Môn", "Huyền Minh Tông",
	]
	var places: Array[String] = [
		"Thanh Hà Trấn", "Ngọc Tuyền Cốc", "Linh Vụ Sơn", "Cổ Chiến Trường", "",
	]
	var coup_kinds: Array[String] = ["coup", "rebellion", "revolt", "usurped", "violent", "duel", "tribulation", "slain", "combat", "war"]
	var other_succ_kinds: Array[String] = ["natural", "old_age", "death", "fall", "vacant", "sect_dissolution", "dissolved", "default"]

	var events: Array[Dictionary] = []
	# Explicit event ID cited by REV-OPUS P1-3 (`ev_4_292`).
	events.append({
		"id": "ev_4_292",
		"type": "sect_succession",
		"data": {
			"prose": {
				"comp_id": "sect_succession",
				"slots": {
					"actor": "Lâm Thanh Hư",
					"sect": "Thiên Xu Tông",
					"place": "Linh Vụ Sơn",
					"kind": "coup",
					"outcome": "coup",
					"realm": "ket_dan",
					"trait_tag": "ambitious",
					"motive": "ambition",
				},
			},
		},
	})
	# 420 diverse coup / violent sect_succession events (covers both actor-initial and non-actor cores + leaving coda interactions).
	for i in 420:
		var sk: String = coup_kinds[0] if (i < 300) else coup_kinds[i % coup_kinds.size()]
		var slots_c: Dictionary = {
			"actor": actors[i % actors.size()],
			"sect": sects[i % sects.size()],
			"other_sect": sects[(i + 2) % sects.size()],
			"place": places[i % places.size()],
			"kind": sk,
			"outcome": sk if (i % 3 != 0) else "",
			"realm": _ALL_REALMS[i % _ALL_REALMS.size()],
			"trait_tag": _ALL_TRAITS[i % _ALL_TRAITS.size()],
			"motive": _ALL_MOTIVES[i % _ALL_MOTIVES.size()],
		}
		events.append({
			"id": "ev_succ_coup_%d" % i,
			"type": "sect_succession",
			"data": {"prose": {"comp_id": "sect_succession", "slots": slots_c}},
		})
	# 60 diverse natural / fall / vacant / default sect_succession events.
	for j in 60:
		var ok_s: String = other_succ_kinds[j % other_succ_kinds.size()]
		var actor_s: String = "" if (ok_s in ["vacant", "sect_dissolution", "dissolved"] or j % 7 == 0) else actors[(j + 3) % actors.size()]
		events.append({
			"id": "ev_succ_other_%d" % j,
			"type": "sect_succession",
			"data": {
				"prose": {
					"comp_id": "sect_succession",
					"slots": {
						"actor": actor_s,
						"sect": sects[(j + 1) % sects.size()],
						"place": places[(j + 1) % places.size()],
						"kind": ok_s,
						"outcome": ok_s,
						"realm": _ALL_REALMS[(j + 2) % _ALL_REALMS.size()],
						"trait_tag": _ALL_TRAITS[(j + 4) % _ALL_TRAITS.size()],
						"motive": _ALL_MOTIVES[(j + 3) % _ALL_MOTIVES.size()],
					},
				},
			},
		})
	# 40 diverse general events spanning major comp_ids.
	var gen_specs: Array[Dictionary] = [
		{"cid": "arc_stage", "slots": {"family": "blood_vendetta", "beat": 3}},
		{"cid": "arc_fallback", "slots": {"outcome": "soft_pivot"}},
		{"cid": "milestone_intent", "slots": {"kind": "seclusion_trial"}},
		{"cid": "milestone_outcome", "slots": {"outcome": "forged_art", "name_parts": {"p": 0, "c": 1, "s": 2, "k": "art", "surname": "Lâm"}}},
		{"cid": "memory_entry", "slots": {"mem_kind": "bereavement"}},
		{"cid": "trait_shift", "slots": {"old_trait": "calm", "new_trait": "wrathful"}},
		{"cid": "lineage_founded", "slots": {"kind": "blood", "lineage_parts": {"founder": "Lâm Thanh Hư", "kind": "blood", "style": 0}}},
		{"cid": "coloc_duel", "slots": {"outcome": "lethal"}},
		{"cid": "coloc_bond", "slots": {"outcome": "dao_lu"}},
		{"cid": "coloc_betrayal", "slots": {"outcome": "ambush"}},
		{"cid": "dynamic_era_shift", "slots": {"archetype": "warring_sects"}},
		{"cid": "great_power_shift", "slots": {"kind": "hegemon_change"}},
		{"cid": "ruin_formed", "slots": {"kind": "fallen_great_sect"}},
		{"cid": "sect_shattered", "slots": {"kind": "war"}},
		{"cid": "sect_schism", "slots": {"cause": "doctrine"}},
		{"cid": "war_declared", "slots": {"kind": "border_claim"}},
		{"cid": "war_ended", "slots": {"outcome": "exhaustion"}},
		{"cid": "ht_ascended", "slots": {}},
		{"cid": "ht_fallen", "slots": {"kind": "tribulation"}},
		{"cid": "tie_end", "slots": {"tie_kind": "spouse", "reason": "divorced"}},
	]
	for g in 40:
		var spec: Dictionary = gen_specs[g % gen_specs.size()]
		var g_slots: Dictionary = (spec["slots"] as Dictionary).duplicate(true)
		g_slots["actor"] = actors[g % actors.size()]
		g_slots["target"] = actors[(g + 3) % actors.size()]
		g_slots["sect"] = sects[g % sects.size()]
		g_slots["other_sect"] = sects[(g + 1) % sects.size()]
		g_slots["place"] = places[g % places.size()]
		g_slots["realm"] = _ALL_REALMS[g % _ALL_REALMS.size()]
		g_slots["trait_tag"] = _ALL_TRAITS[g % _ALL_TRAITS.size()]
		g_slots["motive"] = _ALL_MOTIVES[g % _ALL_MOTIVES.size()]
		var g_cid: String = str(spec["cid"])
		events.append({
			"id": "ev_gen_par_%d" % g,
			"type": g_cid,
			"data": {"prose": {"comp_id": g_cid, "slots": g_slots}},
		})

	assert_true(events.size() >= 200, "parity suite must cover >= 200 events (got %d)" % events.size())
	var prev_force: bool = WorldSimBackend.force_gdscript
	var mismatches: Array[String] = []
	var mismatch_total: int = 0
	for mode_idx in 2:
		var use_gd: bool = (mode_idx == 0)
		var mode_tag: String = "gdscript" if use_gd else "native"
		WorldSimBackend.force_gdscript = use_gd
		for ev in events:
			var ref_en: String = ProseComposer.compose_event(loc_en, ev)
			var ref_vi: String = ProseComposer.compose_event(loc_vi, ev)
			var ref_men: String = ProseComposer.mask_event_headline(ref_en, loc_en, ev)
			var ref_mvi: String = ProseComposer.mask_event_headline(ref_vi, loc_vi, ev)
			var got: Dictionary = ProseComposerBatch.compose_bilingual_with_masks(loc_en, loc_vi, ev)
			var got_en: String = str(got.get("en", ""))
			var got_vi: String = str(got.get("vi", ""))
			var got_men: String = str(got.get("masked_en", ""))
			var got_mvi: String = str(got.get("masked_vi", ""))
			if got_en != ref_en or got_vi != ref_vi or got_men != ref_men or got_mvi != ref_mvi:
				mismatch_total += 1
				if mismatches.size() < 10:
					mismatches.append("%s %s:\n  ref_en=%s\n  got_en=%s\n  ref_vi=%s\n  got_vi=%s" % [
						mode_tag, str(ev.get("id", "")), ref_en, got_en, ref_vi, got_vi,
					])
	WorldSimBackend.force_gdscript = prev_force
	assert_eq(mismatch_total, 0, "ProseComposerBatch parity mismatch (%d total):\n%s" % [mismatch_total, "\n".join(mismatches)])
