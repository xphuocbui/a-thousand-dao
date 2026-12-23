extends DaoTestSuite
## Cycle 8 — Helium Swarm `>= 98%` Regression & Determinism Gate Suite.
## Covers all cross-domain invariants landed by @helium-sim, @helium-prose, @helium-ui, and @helium-l10n:
## 1. Sect-set-change colour immutability (`s77`/`s80` replacing `s4`/`s7`) + adjacent ΔE (normal + CB) + 0 label overlaps.
## 2. `map_lenses_v2.json` colour-word parity with live swatches (`Amethyst`/`Tử ngọc`, `Vermilion`/`Gold`/`Teal`) + popover.
## 3. Live `QueryGrandSim.character_biography_v2()` zero current-realm leaks, zero duplicates, and zero 3× repeats.
## 4. Prose & chronicle gates: zero `"Các người"`, zero `"Through...through"`, zero `"quanh vùng nơi"`,
##    zero `"— -ing, -ing"`, zero duplicate grammar slots, unified clan formats, and zero paired duplicate Top-50 headlines.
## 5. L10n & UI gates: zero `"LT"` (currency) / `"Loose"` / `"Meddle"` regressions, localized VI music titles
##    in `audio_config.json`, canonical `"Qi Refining"` across all EN data files, observer/drawer/spotlight polish.
## 6. Sim gates: data-driven `coloc_courtship_prob`, sect-transfer `life_ledger` beat & rank lockstep,
##    `[betrayer, betrayed]` tie_end direction & no duplicate `tie_end`+`betrayal`, no sworn-sibling rival climax
##    or shared-arc `ket_nghia`, and Storyteller preset authority over seed-hash Era #2 bias.

const _MapView := preload("res://src/ui/map/map_view.gd")
const _MapLensesPopover := preload("res://src/ui/hud/map_lenses_popover.gd")
const _Coloc := preload("res://src/gameplay/world/npc_colocation_resolver.gd")
const _ArcEngine := preload("res://src/gameplay/world/npc_arc_engine.gd")
const _DynamicAges := preload("res://src/gameplay/world/dynamic_ages_engine.gd")
const _Soak := preload("res://tools/qa/phase4_gate2_soak.gd")


func _loc_en() -> Loc:
	return TestFixtures.test_loc("en", game_data())


func _loc_vi() -> Loc:
	return TestFixtures.test_loc("vi", game_data())


static func _make_person(pid: String, extra: Dictionary = {}) -> Dictionary:
	var rec := {
		"id": pid,
		"name": "Lý Thanh Phong",
		"alive": true,
		"is_beast": false,
		"is_player": false,
		"realm_index": 2,
		"stage": 1,
		"age": 42.0,
		"sect_id": "s1",
		"sect_rank": "noi_mon",
		"location_id": "l1",
		"linh_thach": 2000.0,
		"power": 600.0,
		"npc_traits": {"personality": ["ambitious", "calm"], "gained": []},
	}
	for k in extra:
		rec[k] = extra[k]
	return rec


func _read_json_dict(res_path: String) -> Dictionary:
	var f := FileAccess.open(res_path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed as Dictionary if parsed is Dictionary else {}


# ---------------------------------------------------------------------------
# 1. Sect-Set-Change Colour Immutability + Adjacent ΔE (Normal + CB)
# ---------------------------------------------------------------------------


func test_c8_gate_1_sect_colour_immutability_and_adjacent_delta_e() -> void:
	for cb_on in [false, true]:
		var mv: MapView = auto_free(_MapView.new())
		mv._grid_size = Vector2i(64, 64)
		mv.set_accessibility(false, cb_on)
		add_child(mv)
		mv.reset_sect_realm_colour_slots("c8_immut_seed_11")

		var p1 := {}
		var l1: Array = []
		for i in range(1, 10):
			var sid: String = "s%d" % i
			var pk: String = "great_power" if i <= 6 else "sect_seat"
			p1["pl_%d" % i] = {
				"ref_id": sid,
				"pin_kind": pk,
				"score": float(100 - i),
				"tint": Color("#777777"),
				"label": "Sect %d" % i,
				"tile": Vector2(8.0 + float((i - 1) % 3) * 20.0, 8.0 + float(int((i - 1) / 3)) * 18.0),
			}
			l1.append({"id": sid, "label": "Sect %d" % i, "color": Color("#777777"), "cb_color": Color("#777777"), "pin_kind": pk})
		mv.set_strategic_lens_data(MapView.MODE_SECT_REALMS, {"lens_id": "sect_realms", "world_seed": "c8_immut_seed_11", "places": p1, "legend": l1})
		var cols_y1201: Dictionary = mv.get_sect_realm_colours().duplicate()
		assert_eq(cols_y1201.size(), 9, "all 9 Y1201 sects assigned (cb=%s)" % str(cb_on))
		var uniq1: Dictionary = {}
		for k1 in cols_y1201:
			uniq1[(cols_y1201[k1] as Color).to_html(false).to_upper()] = true
		assert_eq(uniq1.size(), 9, "all 9 Y1201 sect colours unique (cb=%s)" % str(cb_on))

		# Swap out s4 & s7; bring in splinters s77 & s80.
		var active_sids: Array[String] = ["s1", "s2", "s3", "s5", "s6", "s8", "s9", "s77", "s80"]
		var p2 := {}
		var l2: Array = []
		for idx in active_sids.size():
			var sid2: String = active_sids[idx]
			var pk2: String = "great_power" if idx < 6 else "sect_seat"
			p2["pl2_%d" % idx] = {
				"ref_id": sid2,
				"pin_kind": pk2,
				"score": float(100 - idx),
				"tint": Color("#777777"),
				"label": sid2,
				"tile": Vector2(8.0 + float(idx % 3) * 20.0, 8.0 + float(int(idx / 3)) * 18.0),
			}
			l2.append({"id": sid2, "label": sid2, "color": Color("#777777"), "cb_color": Color("#777777"), "pin_kind": pk2})
		mv.set_strategic_lens_data(MapView.MODE_SECT_REALMS, {"lens_id": "sect_realms", "world_seed": "c8_immut_seed_11", "places": p2, "legend": l2})
		var cols_y1380: Dictionary = mv.get_sect_realm_colours().duplicate()
		assert_eq(cols_y1380.size(), 9, "all 9 Y1380 sects assigned (cb=%s)" % str(cb_on))
		var uniq2: Dictionary = {}
		for k2 in cols_y1380:
			uniq2[(cols_y1380[k2] as Color).to_html(false).to_upper()] = true
		assert_eq(uniq2.size(), 9, "all 9 Y1380 sect colours remain unique (cb=%s)" % str(cb_on))

		for surv in ["s1", "s2", "s3", "s5", "s6", "s8", "s9"]:
			assert_eq(
				(cols_y1380[surv] as Color).to_html(false).to_upper(),
				(cols_y1201[surv] as Color).to_html(false).to_upper(),
				"surviving sect %s MUST keep exact identical RGB after s4/s7 replaced by s77/s80 (cb=%s)" % [surv, str(cb_on)]
			)

		# Adjacent cell ΔE check on the 3×3 grid.
		var grid_sids: Array = ["s1", "s2", "s3", "s5", "s6", "s8", "s9", "s77", "s80"]
		for row in 3:
			for col in 3:
				var c_a: Color = cols_y1380[grid_sids[row * 3 + col]] as Color
				if col + 1 < 3:
					var c_r: Color = cols_y1380[grid_sids[row * 3 + col + 1]] as Color
					var de_r: float = _MapView.perceptual_delta_e(c_a, c_r)
					assert_true(de_r >= 22.0, "horizontal adjacent ΔE >= 22 (cb=%s, got %.1f)" % [str(cb_on), de_r])
				if row + 1 < 3:
					var c_d: Color = cols_y1380[grid_sids[(row + 1) * 3 + col]] as Color
					var de_d: float = _MapView.perceptual_delta_e(c_a, c_d)
					assert_true(de_d >= 22.0, "vertical adjacent ΔE >= 22 (cb=%s, got %.1f)" % [str(cb_on), de_d])

		assert_eq(mv.count_overlapping_realm_labels(), 0, "zero overlapping sect realm labels (cb=%s)" % str(cb_on))

	# Verify separated 5-Jade (#0A7A72) vs 7-Chartreuse (#88B016) hues in normal palette.
	var jade_col: Color = _MapView._SECT_REALM_CARTO_PALETTE[4]
	var chart_col: Color = _MapView._SECT_REALM_CARTO_PALETTE[6]
	assert_eq(jade_col.to_html(false).to_upper(), "0A7A72", "normal palette 5-Jade shifted blue-teal #0A7A72")
	assert_eq(chart_col.to_html(false).to_upper(), "88B016", "normal palette 7-Chartreuse shifted warm olive-lime #88B016")
	assert_true(_MapView.perceptual_delta_e(jade_col, chart_col) >= 48.0, "Jade vs Chartreuse ΔE >= 48")


# ---------------------------------------------------------------------------
# 2. map_lenses_v2.json Colour-Word Parity + Popover Swatches
# ---------------------------------------------------------------------------


func test_c8_gate_2_map_lenses_colour_word_parity_and_popover_swatches() -> void:
	var en_lenses: Dictionary = _read_json_dict("res://assets/data/l10n/en/map_lenses_v2.json").get("records", {}) as Dictionary
	var vi_lenses: Dictionary = _read_json_dict("res://assets/data/l10n/vi/map_lenses_v2.json").get("records", {}) as Dictionary
	assert_true(not en_lenses.is_empty() and not vi_lenses.is_empty(), "map_lenses_v2 JSONs loaded")

	var en_drama: String = str((en_lenses["lens_live_dramas"] as Dictionary)["legend"]).to_lower()
	var vi_drama: String = str((vi_lenses["lens_live_dramas"] as Dictionary)["legend"]).to_lower()
	assert_true(en_drama.contains("amethyst") and not en_drama.contains("cinnabar"), "EN live_dramas legend cites Amethyst, not Cinnabar")
	assert_true(vi_drama.contains("tử ngọc") and not vi_drama.contains("chu sa"), "VI live_dramas legend cites tử ngọc, not chu sa")

	var en_titans: String = str((en_lenses["lens_titans_relics"] as Dictionary)["legend"]).to_lower()
	var vi_titans: String = str((vi_lenses["lens_titans_relics"] as Dictionary)["legend"]).to_lower()
	for w_en in ["vermilion", "amethyst", "gold", "teal"]:
		assert_true(en_titans.contains(w_en), "EN titans_relics legend cites %s" % w_en)
	for w_vi in ["chu sa", "tử ngọc", "ánh kim", "lam ngọc"]:
		assert_true(vi_titans.contains(w_vi), "VI titans_relics legend cites %s" % w_vi)

	# Popover default swatches for live_dramas include all 4 categories incl. Amethyst active_arc.
	var pop: MapLensesPopover = auto_free(_MapLensesPopover.new())
	add_child(pop)
	pop.set_colourblind(false)
	var sw_norm: Array[Dictionary] = pop._default_swatches_for("live_dramas")
	assert_eq(sw_norm.size(), 4, "live_dramas popover exposes all 4 swatches")
	assert_eq((sw_norm[0]["color"] as Color).to_html(false).to_upper(), "7B3FA0", "live_dramas swatch 0 is Amethyst #7B3FA0")
	pop.set_colourblind(true)
	var sw_cb: Array[Dictionary] = pop._default_swatches_for("live_dramas")
	assert_eq((sw_cb[0]["color"] as Color).to_html(false).to_upper(), "CC79A7", "CB live_dramas swatch 0 is #CC79A7")


# ---------------------------------------------------------------------------
# 3. Live QueryGrandSim.character_biography_v2() Zero Realm Leaks & Zero 3× Repeats
# ---------------------------------------------------------------------------


func test_c8_gate_3_biography_v2_zero_realm_leaks_and_zero_3x_repeats() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1400
	s.season = 3
	s.db.put("places", {"id": "l_1", "name": "Thanh Hà Trấn"})
	s.db.put("people", {"id": "p_t1", "name": "Lệ Phi Vũ", "alive": true, "realm_index": 1})
	s.db.put("people", {"id": "p_t2", "name": "Trần Mặc Vân", "alive": true, "realm_index": 1})
	s.db.put("people", {"id": "p_t3", "name": "Tô Hàn Nguyệt", "alive": true, "realm_index": 1})

	var mems: Array = []
	for i in 8:
		mems.append({
			"yr": 1220 + i * 6,
			"s": i % 4,
			"kind": "duel_win",
			"ref_id": ["p_t1", "p_t2", "p_t3"][i % 3],
			"params": {},
		})
	# Duplicate entry (same kind + target) must be deduped.
	mems.append({"yr": 1220, "s": 0, "kind": "duel_win", "ref_id": "p_t1", "params": {}})
	# Explicit historical realm_index = 1 (Foundation Establishment) allowed.
	mems.append({"yr": 1288, "s": 2, "kind": "realm_breakthrough", "ref_id": "l_1", "realm_index": 1, "params": {}})

	s.db.put("people", {
		"id": "p_bio_c8",
		"name": "Hàn Lập",
		"alive": true,
		"realm_index": 2,  # Current = Core Formation (Kết Đan)
		"stage": 1,
		"location_id": "l_1",
		"memories": mems,
	})

	var bio_en: Dictionary = QueryGrandSim.character_biography_v2(s, "p_bio_c8", {"loc": loc_en, "locale": "en"})
	var bio_vi: Dictionary = QueryGrandSim.character_biography_v2(s, "p_bio_c8", {"loc": loc_vi, "locale": "vi"})
	var en_mems: Array = Array(bio_en.get("memories", []))
	var vi_mems: Array = Array(bio_vi.get("memories", []))
	assert_eq(en_mems.size(), vi_mems.size(), "EN/VI Biography v2 memory count parity")
	assert_true(en_mems.size() >= 6, "retained distinct Biography v2 memories (got %d)" % en_mems.size())

	var seen_en := {}
	var seen_vi := {}
	var buoyed_en: int = 0
	var chang_quen_vi: int = 0
	for me in en_mems:
		var t_e: String = str((me as Dictionary).get("text", ""))
		var lo_e: String = t_e.to_lower()
		assert_false(seen_en.has(lo_e), "no duplicate EN Biography v2 memory text: %s" % t_e)
		seen_en[lo_e] = true
		assert_false(lo_e.contains("core formation"), "no current-realm 'Core Formation' leak on pre-existing memories: %s" % t_e)
		if lo_e.contains("buoyed by confidence"):
			buoyed_en += 1
	for mv in vi_mems:
		var t_v: String = str((mv as Dictionary).get("text", ""))
		var lo_v: String = t_v.to_lower()
		assert_false(seen_vi.has(lo_v), "no duplicate VI Biography v2 memory text: %s" % t_v)
		seen_vi[lo_v] = true
		assert_false(lo_v.contains("kết đan"), "no current-realm 'Kết Đan' leak on pre-existing memories: %s" % t_v)
		if lo_v.contains("chẳng quên ánh nhìn"):
			chang_quen_vi += 1
	assert_true(buoyed_en <= 1, "'buoyed by confidence' appears <= 1× (got %d)" % buoyed_en)
	assert_true(chang_quen_vi <= 1, "'chẳng quên ánh nhìn' appears <= 1× (got %d)" % chang_quen_vi)


# ---------------------------------------------------------------------------
# 4. Zero Grammar Defects + Paired Top-50 Headline Dedupe + Betrayal Direction
# ---------------------------------------------------------------------------


func test_c8_gate_4_prose_grammar_and_paired_top50_dedupe() -> void:
	var loc_en := _loc_en()
	var loc_vi := _loc_vi()
	var en_rec: Dictionary = _read_json_dict("res://assets/data/l10n/en/prose_composer.json").get("records", {}) as Dictionary
	var vi_rec: Dictionary = _read_json_dict("res://assets/data/l10n/vi/prose_composer.json").get("records", {}) as Dictionary
	var en_raw: String = JSON.stringify(en_rec).to_lower()
	var vi_raw: String = JSON.stringify(vi_rec).to_lower()

	assert_false(vi_raw.contains("các người"), "vi/prose_composer.json has ZERO 'Các người'")
	assert_false(vi_raw.contains("quanh vùng nơi"), "vi/prose_composer.json has ZERO 'quanh vùng nơi'")
	assert_false(en_raw.contains("through the valley,"), "en/prose_composer.json replaced 'through the valley,'")
	assert_false(en_raw.contains("an historic schism"), "en/prose_composer.json fixed 'an historic schism'")
	assert_false(en_raw.contains("bloodline clan"), "en/prose_composer.json unified 'bloodline clan' -> 'noble house'")
	assert_eq(en_rec["lineage_blood_formats"], ["House of {surname}", "House of {surname}", "House of {surname}", "House of {surname}"], "EN blood formats unified")
	assert_eq(vi_rec["lineage_blood_formats"], ["Gia Tộc {surname}", "Gia Tộc {surname}", "Gia Tộc {surname}", "Gia Tộc {surname}"], "VI blood formats unified")

	# Zero duplicate grammar templates inside EN/VI grammar buckets.
	for g_pack in [[en_rec["grammars"] as Dictionary, "en"], [vi_rec["grammars"] as Dictionary, "vi"]]:
		var gd_map: Dictionary = g_pack[0] as Dictionary
		var glbl: String = str(g_pack[1])
		for gk in gd_map:
			var arr: Array = gd_map[gk] as Array
			var seen_g := {}
			for tpl_v in arr:
				var tpl_s: String = str(tpl_v)
				assert_false(seen_g.has(tpl_s), "%s grammars.%s has duplicate template: %s" % [glbl, str(gk), tpl_s])
				seen_g[tpl_s] = true

	# Parallelism on codas.sect[29].
	assert_true(str((en_rec["codas"] as Dictionary)["sect"][29]).to_lower().begins_with("drawing "), "EN codas.sect[29] uses -ing parallelism")

	# Runtime sweep across 240 composed events.
	var cids := ["coloc_duel", "artifact_chronicle", "war_declared", "war_ended", "milestone_outcome", "memory_entry", "ruin_formed", "sect_shattered"]
	for i in 240:
		var cid: String = cids[i % cids.size()]
		var sl := {
			"actor": "Hàn Lập",
			"target": "Lệ Phi Vũ",
			"sect": "Thiên Xu Tông",
			"other_sect": "Lạc Hà Tông",
			"place": "Thanh Hà Trấn",
			"item": "Tĩnh Thủy Đạo Y",
			"realm_index": i % 5,
			"kind": "ruin_pilgrimage" if cid == "milestone_outcome" else "default",
			"outcome": "ruin_pilgrimage" if cid == "milestone_outcome" else ("looted" if cid == "artifact_chronicle" else "lethal"),
			"mem_kind": "widowed" if cid == "memory_entry" else "",
		}
		var eid: String = "c8_g4_%03d" % i
		var em: Dictionary = ProseComposer.compose_debug_indices(loc_en, cid, sl, eid, "en")
		var vm: Dictionary = ProseComposer.compose_debug_indices(loc_vi, cid, sl, eid, "vi")
		assert_eq(int(em.get("echo_try", -1)), int(vm.get("echo_try", -2)), "EN/VI echo_try parity on %s" % eid)
		assert_false(_Soak._has_en_double_through(str(em.get("text", ""))), "zero double 'through': %s" % str(em.get("text", "")))
		assert_false(_Soak._has_en_chained_dash_participles(str(em.get("text", ""))), "zero chained '— -ing, -ing': %s" % str(em.get("text", "")))
		assert_false(_Soak._has_vi_cac_nguoi(str(vm.get("text", ""))), "zero VI 'Các người': %s" % str(vm.get("text", "")))
		assert_false(_Soak._has_vi_double_locative(str(vm.get("text", ""))), "zero VI 'quanh vùng nơi': %s" % str(vm.get("text", "")))

	# Paired Top-50 headline merging & Group A priority (`sect_shattered` > `ruin_formed`).
	var gd: GameData = game_data()
	var llm := LlmService.new(gd)
	llm.enabled = false
	var s := GameSession.new(gd, llm, TestFixtures.tree())
	track_session(s)
	s.db = WorldDB.new()
	s.year = 1400
	s.season = 3
	s.db.put("places", {"id": "l_1", "name": "Thanh Hà Trấn"})
	s.db.put("sects", {"id": "s_tv", "name": "Thúy Vi Tông", "kind": "great", "seat_place_id": "l_1"})
	s.db.put("sects", {"id": "s_dn", "name": "Đông Nguyệt Sơn Trang", "kind": "great"})
	s.db.put("people", {"id": "p_vv", "name": "Vũ Văn Nhã", "alive": true, "realm_index": 3, "sect_id": "s_tv"})
	s.db.put("people", {"id": "p_a", "name": "Sử Hoành Dực", "alive": true, "realm_index": 3, "sect_id": "s_tv"})
	s.db.put("people", {"id": "p_z", "name": "Thích Hồng Linh", "alive": true, "realm_index": 3, "sect_id": "s_tv"})

	s.db.log_event(1388, 2, "great_power_shift", "", [], ["l_1"], ["s_tv"], {"news": true, "kind": "sect_shattered", "sect_id": "s_tv", "prose": {"comp_id": "great_power_shift", "slots": {"kind": "sect_shattered", "sect_id": "s_tv"}}})
	s.db.log_event(1388, 2, "ruin_formed", "", [], ["l_1"], ["s_tv"], {"news": true, "sect_id": "s_tv", "place_id": "l_1", "prose": {"comp_id": "ruin_formed", "slots": {"kind": "fallen_great_sect", "sect_id": "s_tv", "place_id": "l_1"}}})
	s.db.log_event(1353, 0, "great_power_shift", "", [], [], ["s_dn"], {"news": true, "kind": "top6_enter", "sect_id": "s_dn", "prose": {"comp_id": "great_power_shift", "slots": {"kind": "top6_enter", "sect_id": "s_dn"}}})
	s.db.log_event(1353, 0, "great_power_shift", "", [], [], ["s_dn"], {"news": true, "kind": "sect_promoted", "sect_id": "s_dn", "prose": {"comp_id": "great_power_shift", "slots": {"kind": "sect_promoted", "sect_id": "s_dn"}}})
	s.db.log_event(1400, 0, "lineage_founded", "", ["p_vv"], ["l_1"], ["s_tv"], {"news": true, "prose": {"comp_id": "lineage_founded", "slots": {"actor_id": "p_vv", "kind": "blood", "lineage_parts": {"founder": "Vũ Văn Nhã", "kind": "blood", "style": 1}}}})
	s.db.log_event(1400, 0, "milestone_outcome", "", ["p_vv"], ["l_1"], ["s_tv"], {"news": true, "outcome": "founded_clan", "prose": {"comp_id": "milestone_outcome", "slots": {"actor_id": "p_vv", "outcome": "founded_clan", "kind": "found_branch_clan", "lineage_parts": {"founder": "Vũ Văn Nhã", "kind": "blood", "style": 1}}}})

	var hl: Dictionary = QueryChronicle.world_headlines(s, {"limit": 50, "year_min": 1350, "year_max": 1400, "loc": loc_en, "locale": "en"})
	var items: Array = Array(hl.get("items", []))
	assert_eq(items.size(), 3, "paired macro events merge down to 3 unique headlines (got %d)" % items.size())
	assert_eq(int(_Soak._audit_duplicate_paired_top50(items)["count"]), 0, "0 duplicate paired Top-50 events")
	var kept_1388_type: String = ""
	for it in items:
		if int((it as Dictionary).get("year", 0)) == 1388:
			kept_1388_type = str((it as Dictionary).get("type", ""))
	assert_eq(kept_1388_type, "great_power_shift", "Group A keeps richer sect_shattered headline over ruin_formed")

	# Betrayal direction & arc tie_end deduplication in QueryChronicle.biography().
	s.db.log_event(1379, 1, "tie_end", "", ["p_z", "p_a"], [], [], {
		"reason": "betrayed",
		"part": "friend",
		"betrayer": "p_z",
		"betrayed": "p_a",
		"causes": [{"kind": "arc"}],
	})
	var bio_bet: Dictionary = QueryChronicle.biography(s, "p_z", {"loc": loc_en, "locale": "en", "page_size": 20})
	for be in Array(bio_bet.get("events", [])):
		assert_false(str((be as Dictionary).get("type", "")) == "tie_end", "duplicate tie_end(reason=betrayed, cause.kind=arc) skipped in biography")


# ---------------------------------------------------------------------------
# 5. Zero "LT" / "Loose" / "Meddle" + VI Music Titles + Canonical "Qi Refining"
# ---------------------------------------------------------------------------


func test_c8_gate_5_l10n_ui_terminology_vi_music_and_canonical_qi_refining() -> void:
	# 1. Zero "Qi Condensation" across ALL assets/data/l10n/en/*.json.
	var en_dir := DirAccess.open("res://assets/data/l10n/en")
	assert_true(en_dir != null, "en l10n dir opened")
	en_dir.list_dir_begin()
	var fn: String = en_dir.get_next()
	var checked_en_files: int = 0
	while fn != "":
		if not en_dir.current_is_dir() and fn.ends_with(".json"):
			var txt: String = FileAccess.get_file_as_string("res://assets/data/l10n/en/" + fn)
			assert_false(txt.to_lower().contains("qi condensation"), "EN l10n file '%s' must use canonical 'Qi Refining' (zero 'Qi Condensation')" % fn)
			checked_en_files += 1
		fn = en_dir.get_next()
	en_dir.list_dir_end()
	assert_true(checked_en_files >= 30, "scanned >= 30 EN l10n JSON files (got %d)" % checked_en_files)

	# 2. Localized VI music titles in audio_config.json (every track has distinct non-empty title_vi).
	var adata: Dictionary = _read_json_dict("res://assets/data/audio_config.json")
	var tracks: Array = Array((adata.get("music", {}) as Dictionary).get("tracks", []))
	assert_true(tracks.size() >= 60, "expected >= 60 music tracks (got %d)" % tracks.size())
	for raw_t in tracks:
		var td: Dictionary = raw_t as Dictionary
		var tid: String = str(td.get("id", ""))
		var t_en: String = str(td.get("title", "")).strip_edges()
		var t_vi: String = str(td.get("title_vi", "")).strip_edges()
		assert_true(t_vi != "", "track '%s' has non-empty title_vi" % tid)
		assert_true(t_vi != t_en, "track '%s' title_vi differs from EN title ('%s')" % [tid, t_en])

	# 3. Zero banned "LT" currency abbreviation in ui.god.* & ui.economy.spread_plus_lt; zero "Loose Cultivator" in en.po.
	var lt_re := RegEx.new()
	lt_re.compile("\\bLT\\b")
	for po_path in ["res://assets/l10n/ui/en.po", "res://assets/l10n/ui/vi.po"]:
		var pf := FileAccess.open(po_path, FileAccess.READ)
		assert_true(pf != null, "%s readable" % po_path)
		var lines: PackedStringArray = pf.get_as_text().split("\n")
		var cur_id: String = ""
		for ln in lines:
			if ln.begins_with("msgid \""):
				cur_id = ln.substr(7, ln.length() - 8)
			elif ln.begins_with("msgstr \""):
				var msgstr_v: String = ln.substr(8, ln.length() - 9)
				if cur_id.begins_with("ui.god.") or cur_id == "ui.economy.spread_plus_lt":
					assert_true(lt_re.search(msgstr_v) == null, "%s '%s' must not contain banned 'LT': %s" % [po_path, cur_id, msgstr_v])
				if po_path.ends_with("en.po"):
					assert_false(msgstr_v.to_lower().contains("loose cultivator"), "en.po '%s' must say Rogue Cultivator: %s" % [cur_id, msgstr_v])

	# 4. JSON spot checks: character_finder, grand_sim_ledger, observer_mode.
	var en_cf: Dictionary = _read_json_dict("res://assets/data/l10n/en/character_finder.json").get("records", {}) as Dictionary
	assert_eq(str((en_cf["loose_sect"] as Dictionary)["text"]), "Rogue Cultivator", "EN loose_sect == Rogue Cultivator")
	assert_eq(str((en_cf["sect_filter_loose"] as Dictionary)["text"]), "Rogue Cultivators", "EN sect_filter_loose == Rogue Cultivators")
	var en_gs: Dictionary = _read_json_dict("res://assets/data/l10n/en/grand_sim_ledger.json").get("records", {}) as Dictionary
	var vi_gs: Dictionary = _read_json_dict("res://assets/data/l10n/vi/grand_sim_ledger.json").get("records", {}) as Dictionary
	assert_eq(str((en_gs["bio_meddle_btn"] as Dictionary)["name"]), "Intervene", "EN bio_meddle_btn unified to Intervene")
	assert_true(en_gs.has("chart_axis_pop_low") and en_gs.has("chart_axis_pop_high"), "EN grand_sim_ledger has dual-axis pop keys")
	assert_true(vi_gs.has("chart_axis_pop_low") and vi_gs.has("chart_axis_pop_high"), "VI grand_sim_ledger has dual-axis pop keys")

	var en_obs: Dictionary = _read_json_dict("res://assets/data/l10n/en/observer_mode.json").get("records", {}) as Dictionary
	var vi_obs: Dictionary = _read_json_dict("res://assets/data/l10n/vi/observer_mode.json").get("records", {}) as Dictionary
	assert_eq(str((en_obs["god_btn_pick_tile_map"] as Dictionary)["name"]), "Pick Target Province on Map", "EN god_btn_pick_tile_map unified to Province")
	assert_eq(str((vi_obs["god_btn_pick_tile_map"] as Dictionary)["name"]), "Chọn Châu Đích trên Bản Đồ", "VI god_btn_pick_tile_map unified to Châu")

	# 5. Source regression guards: query_grand_sim fallback, god_mode_drawer suffix, observer_spotlight_strip chevrons.
	var qgs_src: String = FileAccess.get_file_as_string("res://src/gameplay/session/query_grand_sim.gd")
	assert_false(qgs_src.contains("else \"Loose\""), "query_grand_sim.gd must not fall back to 'Loose'")
	var gmd_src: String = FileAccess.get_file_as_string("res://src/ui/windows/god_mode_drawer.gd")
	assert_false(gmd_src.contains("qi_spin.suffix = \"x\""), "god_mode_drawer.gd uses '×' multiplication sign, not ASCII 'x'")
	var oss_src: String = FileAccess.get_file_as_string("res://src/ui/hud/observer_spotlight_strip.gd")
	assert_true(oss_src.contains("▾") and oss_src.contains("▸"), "observer_spotlight_strip.gd uses chevron indicators")


# ---------------------------------------------------------------------------
# 6. Sim Gates: Courtship Config, Sect Transfer Ledger, Betrayal, Sworn-Sibling & Era #2
# ---------------------------------------------------------------------------


func test_c8_gate_6_sim_courtship_sect_transfer_betrayal_ket_nghia_and_era_preset_authority() -> void:
	var gd: GameData = TestFixtures.game_data()

	# 1. Data-driven `coloc_courtship_prob` (zero hardcoded `rng.randf() < 0.35` in resolver).
	var agency_cfg: Dictionary = _read_json_dict("res://assets/data/npc_agency.json")
	assert_true(agency_cfg.has("coloc_courtship_prob"), "npc_agency.json defines coloc_courtship_prob")
	assert_near(float(agency_cfg["coloc_courtship_prob"]), 0.35, 1e-6, "coloc_courtship_prob == 0.35")
	var coloc_src: String = FileAccess.get_file_as_string("res://src/gameplay/world/npc_colocation_resolver.gd")
	assert_false(coloc_src.contains("rng.randf() < 0.35"), "zero hardcoded 'rng.randf() < 0.35' in npc_colocation_resolver.gd")
	assert_true(coloc_src.contains("_coloc_courtship_prob_cur"), "npc_colocation_resolver.gd reads _coloc_courtship_prob_cur")

	# 2. Sect transfer records compact `life_ledger` beat & keeps `last_sect_id`/`last_sect_rank` in strict lockstep.
	var db := WorldDB.new()
	db.put("places", {"id": "l1", "name": "Cloud Peak", "region_id": "r1"})
	db.put("regions", {"id": "r1", "name": "Central Plains"})
	db.put("sects", {"id": "s_old", "name": "Tùng Đào Cung", "marriage_policy": "open"})
	db.put("sects", {"id": "s_new", "name": "Huyền Long Cung", "marriage_policy": "open"})
	db.set_sim_clock(1241, 1)
	db.put("people", _make_person("p_vta", {
		"name": "Vi Thanh Âm",
		"is_special_cast": true,
		"cast_key": "ck_vta",
		"sect_id": "s_old",
		"sect_rank": "truong_lao",
		"authored_rank": "chap_su",
	}))
	var vta0: Dictionary = db.peek_record("people", "p_vta")
	assert_eq(str(vta0.get("last_sect_id", "")), "s_old", "initial last_sect_id synced")
	assert_eq(str(vta0.get("last_sect_rank", "")), "truong_lao", "initial last_sect_rank synced")
	assert_eq(str(vta0.get("authored_rank", "")), "", "stale lower authored_rank cleared on elder rank")

	db.set_sim_clock(1258, 2)
	var vta_mv: Dictionary = db.get_record("people", "p_vta")
	vta_mv["sect_id"] = "s_new"
	vta_mv["sect_rank"] = "chap_su"
	db.put("people", vta_mv)
	var vta1: Dictionary = db.peek_record("people", "p_vta")
	assert_eq(str(vta1.get("last_sect_id", "")), "s_new", "transferred last_sect_id synced")
	assert_eq(str(vta1.get("last_sect_rank", "")), "chap_su", "transferred last_sect_rank synced")
	var found_xfer: bool = false
	for le in Array(vta1.get("life_ledger", [])):
		var ld: Dictionary = le as Dictionary
		if str(ld.get("kind", "")) == "sect_join" and str(ld.get("detail", "")) == "transfer:s_old->s_new":
			found_xfer = true
	assert_true(found_xfer, "sect transfer logged compact life_ledger beat 'transfer:s_old->s_new'")

	# 3. `Ties.end_part()` logs `[betrayer, betrayed]` order + explicit data fields (even when betrayer_id > betrayed_id).
	db.put("people", _make_person("p_aaa", {"name": "Thích Hồng Linh", "is_special_cast": true, "cast_key": "ck_thl"}))
	db.put("people", _make_person("p_zzz", {"name": "Sử Hoành Dực", "is_special_cast": true, "cast_key": "ck_shd", "npc_traits": {"personality": ["loyal"], "gained": []}}))
	Ties.write_soft(gd, db, "p_aaa", "p_zzz", "friend", 50, 4800)
	var tie_rec: Dictionary = Ties._record(db, "p_aaa", "p_zzz")
	Ties.end_part(db, tie_rec, "friend", "betrayed", 5516, {"kind": "coloc", "betrayer": "p_zzz", "betrayed": "p_aaa"})
	var evs_all: Dictionary = db.table_view("events")
	var found_bet_ev: bool = false
	for ek in evs_all:
		var evd: Dictionary = evs_all[ek] as Dictionary
		if str(evd.get("type", "")) == "tie_end":
			var edata: Dictionary = evd.get("data", {}) as Dictionary
			if str(edata.get("reason", "")) == "betrayed":
				found_bet_ev = true
				assert_eq(evd.get("people", []), ["p_zzz", "p_aaa"], "tie_end(betrayed) logs [betrayer, betrayed] order")
				assert_eq(str(edata.get("betrayer", "")), "p_zzz", "tie_end data.betrayer explicit")
				assert_eq(str(edata.get("betrayed", "")), "p_aaa", "tie_end data.betrayed explicit")
	assert_true(found_bet_ev, "logged betrayal tie_end event")

	# 4. `loyal` NPCs never treat `war_enemy` hook as betrayal provocation; `betrayal` blocks without positive trust tie.
	var coloc_bet_src: String = FileAccess.get_file_as_string("res://src/gameplay/world/npc_colocation_resolver.gd")
	assert_false(coloc_bet_src.contains("hook_kind == \"war_enemy\" or hook_kind == \"blood_feud\""), "war_enemy/blood_feud removed from betrayal provocation")
	var arc_src: String = FileAccess.get_file_as_string("res://src/gameplay/world/npc_arc_engine.gd")
	assert_true(arc_src.contains("(fam_id == \"blood_vendetta\" or fam_id == \"sect_schism\" or fam_id == \"relic_scramble\") and Ties.has_pin(db, best_a, cid, \"ket_nghia\")"), "intact ket_nghia excluded from hostile arc families")
	assert_true(coloc_bet_src.contains("not shared_active_arc"), "shared active arc blocks mid-arc ket_nghia formation")

	# 5. Preset authority over seed-hash Era #2 bias across all 6 seeds [11, 23, 37, 41, 53, 71].
	var base_tel := {
		"cur_era_id": "great_compact",
		"active_wars": 1,
		"recent_wars_5y": 2,
		"deaths_viol_4s": 14,
		"hegemony_ratio": 1.25,
		"living_ht": 4,
		"living_na": 38,
		"high_bt_4s": 2,
		"gdp_turnover": 520000.0,
		"auction_vol": 72000.0,
		"active_crises": 1,
		"collapsing_sects": 2,
		"recent_ruins_10y": 2,
		"total_ruins": 4,
		"demon_war_share": 0.25,
		"avg_qi_ratio": 0.96,
		"avg_price_idx": 1.05,
		"pact_count": 3,
		"commons_min_cover": 2.4,
		"qi_tide_ebb": 0.15,
		"qi_tide_surge": 0.15,
		"epoch_bucket": 1,
	}
	var presets := {
		"peaceful_dao": {"war_mult": 0.35, "crisis_freq_mult": 0.35, "qi_mult": 1.20, "breakthrough_mult": 1.15},
		"turbulent_jianghu": {"war_mult": 1.50, "crisis_freq_mult": 1.35, "qi_mult": 1.0, "breakthrough_mult": 1.0},
		"cataclysmic_chaos": {"war_mult": 2.00, "crisis_freq_mult": 2.00, "qi_mult": 0.90, "breakthrough_mult": 0.95},
	}
	var peace_era2_seen: Dictionary = {}
	var cat_era2_seen: Dictionary = {}
	for sd in [11, 23, 37, 41, 53, 71]:
		var winners := {}
		for pr_id in presets:
			var t_pr: Dictionary = base_tel.duplicate(true)
			t_pr["world_seed"] = str(sd)
			t_pr["storyteller_rules"] = presets[pr_id]
			var sc: Dictionary = _DynamicAges.evaluate_era_scores(t_pr, "great_compact", gd)
			var win_aid: String = ""
			var best_v: float = -INF
			for aid in _DynamicAges.ARCHETYPE_IDS:
				if aid == "great_compact":
					continue
				if float(sc[aid]) > best_v:
					best_v = float(sc[aid])
					win_aid = aid
			winners[pr_id] = win_aid
		peace_era2_seen[str(winners["peaceful_dao"])] = true
		cat_era2_seen[str(winners["cataclysmic_chaos"])] = true
		assert_true(
			winners["peaceful_dao"] in ["golden_trade", "immortal_ascendance", "waning_qi"],
			"seed %d peaceful_dao favors thematic Era #2 (got %s)" % [sd, str(winners["peaceful_dao"])]
		)
		assert_eq(
			str(winners["turbulent_jianghu"]),
			"warring_sects",
			"seed %d turbulent_jianghu produces warring_sects Era #2" % sd
		)
		assert_true(
			winners["cataclysmic_chaos"] in ["demon_tide", "warring_sects", "waning_qi", "immortal_ascendance"],
			"seed %d cataclysmic_chaos favors thematic Era #2 (got %s)" % [sd, str(winners["cataclysmic_chaos"])]
		)
	assert_true(
		peace_era2_seen.size() >= 2,
		"peaceful_dao produces >= 2 distinct Era #2 archetypes across 6 seeds (got %s)" % str(peace_era2_seen.keys())
	)
	assert_true(
		cat_era2_seen.size() >= 2,
		"cataclysmic_chaos produces >= 2 distinct Era #2 archetypes across 6 seeds (got %s)" % str(cat_era2_seen.keys())
	)
