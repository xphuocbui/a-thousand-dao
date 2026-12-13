extends DaoTestSuite
## Phase D Tri-Review Fix Lane D-XP-3 Regression Suite:
## 1. Live EN/VI Event Cards & Resolved Outcomes (`events_templates` overlay + `orig_idx` + `subs` + `refresh_locale`).
## 2. Signed Localized Effect Summaries (`khi_huyet_loss_pct`, `tam_ma`, `dan_doc`, `sect_standing`, `relationship`),
##    Lethal Vitality Warning thresholds (6%/8%/10% & Capability 5 rescue), and suppressed failure line on `check == "none"`.
## 3. Market Shock domain validation (rejects invalid `"material"`, applies real `"ore"` class price change) &
##    NPC `material` effect grant in `_apply_npc_effect`.
## 4. Live EN/VI NPC interaction snapshot dispatch (`MapScreen.snapshot_interact_dialogue_opts`).

const _EventTemplateSource = preload("res://src/gameplay/events/event_template_source.gd")
const _EventValidator = preload("res://src/gameplay/events/event_validator.gd")
const _EventResolver = preload("res://src/gameplay/events/event_resolver.gd")
const _MapScreen = preload("res://src/ui/greybox/map_screen.gd")

var _restore_session: GameSession = null
var _restore_pending: Dictionary = {}
var _restore_vitality: float = 1.0
var _restore_caps: Array = []
var _restore_cap_used: Dictionary = {}


var _restore_npc_locs: Dictionary = {}


func after_test() -> void:
	if _restore_session != null:
		_restore_session.pending_event = _restore_pending.duplicate(true)
		if _restore_session.player != null:
			_restore_session.player.vitality = _restore_vitality
			_restore_session.player.capabilities = _restore_caps.duplicate()
			_restore_session.player.cap_used = _restore_cap_used.duplicate(true)
		if _restore_session.db != null:
			for pid_k in _restore_npc_locs:
				var rec: Dictionary = _restore_session.db.get_record("people", str(pid_k))
				if not rec.is_empty():
					rec["location_id"] = str(_restore_npc_locs[pid_k])
		_restore_session.state_revision += 1
		_restore_session = null
		_restore_pending = {}
		_restore_npc_locs = {}
	GameQuery.register_l10n_provider(null)


func _make_loc(gd: GameData, locale_code: String) -> Loc:
	var l := Loc.new(gd.file("l10n_config"), TranslationDomain.new(), Loc.DEFAULT_CATALOG_DIR, Loc.DEFAULT_OVERLAY_ROOT, gd)
	l.set_locale(locale_code)
	return l


static func _all_texts(root: Node) -> String:
	var out: PackedStringArray = PackedStringArray()
	for l in root.find_children("*", "Label", true, false):
		out.append((l as Label).text)
	for b in root.find_children("*", "Button", true, false):
		out.append((b as Button).text)
	for r in root.find_children("*", "RichTextLabel", true, false):
		out.append((r as RichTextLabel).get_parsed_text())
	return "\n".join(out)


func test_english_event_card_filtered_choices_and_resolved_outcomes_en_vi_switch() -> void:
	var gd := game_data()
	var s := TestFixtures.cached_session(5151, {"mode": "roll", "gender": "male", "origin": "tan_tu"})
	_restore_session = s
	_restore_pending = s.pending_event.duplicate(true)
	_restore_vitality = s.player.vitality
	_restore_caps = s.player.capabilities.duplicate()
	_restore_cap_used = s.player.cap_used.duplicate(true)

	var loc := _make_loc(gd, "en")
	GameQuery.register_l10n_provider(loc)

	var src := _EventTemplateSource.new(gd, s.db, s.builds)
	var validator := _EventValidator.new(gd, s.db, s.builds)
	var tpl: Dictionary = src.get_template("ev_a7p_129")
	assert_false(tpl.is_empty(), "ev_a7p_129 template exists")
	assert_eq(src.get_template_domain("ev_a7p_129"), "events_templates")

	var ctx: Dictionary = s.event_context()
	var npc_id: String = ""
	for p in s.db.living_raw():
		if not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			npc_id = str(p.id)
			break
	assert_true(npc_id != "", "found a living named NPC for ev_a7p_129")
	var npc_name: String = str(s.db.get_record("people", npc_id).get("name", ""))
	var place_name: String = str(Dictionary(ctx.get("place", {})).get("name", ""))

	var rng := RandomNumberGenerator.new()
	rng.seed = 9001
	var raw: Dictionary = src.fill_template(tpl, ctx, npc_id, rng)
	assert_eq(str(raw.get("template_id", "")), "ev_a7p_129")
	assert_eq(str(raw.get("source_domain", "")), "events_templates")
	assert_eq(str(Dictionary(raw.get("subs", {})).get("npc", "")), npc_name)
	assert_eq(str(Dictionary(raw.get("subs", {})).get("place", "")), place_name)

	var norm: Dictionary = validator.normalize(raw, ctx, rng, "template:ev_a7p_129")
	assert_true(bool(norm.get("ok", false)), "ev_a7p_129 normalizes cleanly")
	var ev_norm: Dictionary = norm.event as Dictionary
	assert_eq(str(ev_norm.get("template_id", "")), "ev_a7p_129")
	assert_eq(str(ev_norm.get("source_domain", "")), "events_templates")
	assert_eq(int((Array(ev_norm.choices)[0] as Dictionary).get("orig_idx", -1)), 0)
	assert_eq(int((Array(ev_norm.choices)[2] as Dictionary).get("orig_idx", -1)), 2)

	# Render ev_a7p_129 in CentreWindow under EN, then toggle EN -> VI -> EN live!
	s.pending_event = ev_norm.duplicate(true)
	var view_ev: Dictionary = GameQuery.pending_event(s)
	var cw: CentreWindow = auto_free(CentreWindow.new())
	cw.loc = loc
	add_child(cw)
	cw.show_event(view_ev, [])
	var txt_en: String = _all_texts(cw)
	assert_true(txt_en.contains("Night-Market Forger Hawking Counterfeit Sect Crests"), "EN event card title localized")
	assert_true(txt_en.contains(npc_name), "EN event card substitutes {npc}")
	assert_true(txt_en.contains(place_name), "EN event card substitutes {place}")
	assert_true(txt_en.contains("Seize the forged badges"), "EN choice 0 label localized")
	assert_false(txt_en.contains("Thợ Rèn Lậu"), "EN event card does not leak VI title")

	loc.set_locale("vi")
	cw.refresh_locale()
	var txt_vi: String = _all_texts(cw)
	assert_true(txt_vi.contains("Thợ Rèn Lậu Chào Bán Cờ Hiệu Tông Môn Giả Ở Chợ Đêm"), "VI title restored on refresh_locale")
	assert_true(txt_vi.contains("Tịch thu hộp đồ giả"), "VI choice 0 label restored on refresh_locale")

	# Filtered-choice alignment fixture: drop original choice 0 via show_conditions so visible [0, 1] map to orig_idx [1, 2]!
	loc.set_locale("en")
	var tpl_filt: Dictionary = tpl.duplicate(true)
	var filt_choices: Array = Array(tpl_filt.get("choices", []))
	(filt_choices[0] as Dictionary)["show_conditions"] = {"type": "has_flag", "flag": "__never_set_flag_phase_d__"}
	var raw_filt: Dictionary = src.fill_template(tpl_filt, ctx, npc_id, rng)
	var norm_filt: Dictionary = validator.normalize(raw_filt, ctx, rng, "template:ev_a7p_129")
	assert_true(bool(norm_filt.get("ok", false)), "filtered ev_a7p_129 normalizes cleanly")
	var ev_filt: Dictionary = norm_filt.event as Dictionary
	assert_eq(Array(ev_filt.choices).size(), 2, "original choice 0 filtered out")
	assert_eq(int((Array(ev_filt.choices)[0] as Dictionary).get("orig_idx", -1)), 1, "visible choice 0 preserves orig_idx 1")
	assert_eq(int((Array(ev_filt.choices)[1] as Dictionary).get("orig_idx", -1)), 2, "visible choice 1 preserves orig_idx 2")

	cw.show_event(ev_filt, [])
	var filt_en_txt: String = _all_texts(cw)
	assert_true(filt_en_txt.contains("Study the forged engravings"), "visible choice 0 maps to EN orig_idx 1")
	assert_true(filt_en_txt.contains("Refuse fake crests"), "visible choice 1 maps to EN orig_idx 2")
	assert_false(filt_en_txt.contains("Seize the forged badges"), "filtered orig_idx 0 label not misaligned onto choice 0")

	# Resolve choice 1 (orig_idx 2, check == none) via EventResolver and verify localized EN & VI outcome text!
	var resolver := _EventResolver.new(gd, s.db, s.builds, ItemFactory.new(gd))
	var res_out: Dictionary = resolver.resolve(s.player, s.sheet(), rng, ev_filt, 1)
	assert_true(bool(res_out.get("ok", false)), "choice resolved cleanly")
	assert_eq(int(res_out.get("orig_choice_index", -1)), 2, "resolved metadata retains orig_choice_index 2")
	var en_outcome: String = CentreWindow.resolve_localized_outcome_text(resolver.last_resolve_meta, str(res_out.outcome_text), loc)
	assert_true(en_outcome.contains("Concealment Talisman"), "resolved outcome localized to EN")
	assert_true(en_outcome.contains(npc_name), "resolved EN outcome substitutes {npc}")

	loc.set_locale("vi")
	var vi_outcome: String = CentreWindow.resolve_localized_outcome_text(resolver.last_resolve_meta, str(res_out.outcome_text), loc)
	assert_false(vi_outcome.contains("Concealment Talisman"), "VI outcome switches back from EN")
	assert_true(vi_outcome.contains(npc_name), "VI outcome keeps {npc}")


func test_signed_effect_summaries_lethal_vitality_thresholds_and_no_dup_failure() -> void:
	var gd := game_data()
	var s := TestFixtures.cached_session(5152, {"mode": "roll", "gender": "male", "origin": "tan_tu"})
	_restore_session = s
	_restore_pending = s.pending_event.duplicate(true)
	_restore_vitality = s.player.vitality
	_restore_caps = s.player.capabilities.duplicate()
	_restore_cap_used = s.player.cap_used.duplicate(true)

	var loc := _make_loc(gd, "en")
	GameQuery.register_l10n_provider(loc)

	var fx_list: Array = [
		{"type": "dan_doc", "amount": 4},
		{"type": "sect_standing", "amount": -5},
		{"type": "relationship", "amount": 10},
	]
	var synth_ev := {
		"title": "Test Event",
		"text": "Body text",
		"kind": "pulse",
		"choices": [
			{
				"label": "Drain vitality and trade",
				"check": {"type": "none"},
				"always": [
					{"type": "khi_huyet_loss_pct", "amount": 8},
					{"type": "tam_ma", "amount": 3},
				],
				"success": {"text": "Done", "effects": fx_list.duplicate(true)},
				"failure": {"text": "Done", "effects": fx_list.duplicate(true)},
			},
			{
				"label": "Safe retreat",
				"check": {"type": "none"},
				"always": [],
				"success": {"text": "Safe", "effects": []},
				"failure": {"text": "Safe", "effects": []},
			},
		],
	}

	# 1. Above lethal threshold (10% vitality vs 8% loss): signed EN & VI summaries, NO failure dup, NO lethal badge.
	s.player.vitality = 0.10
	s.player.capabilities = []
	s.player.cap_used = {}
	s.pending_event = synth_ev.duplicate(true)
	var view_10: Dictionary = GameQuery.pending_event(s)
	var ch0_10: Dictionary = Array(view_10.choices)[0] as Dictionary
	var sum_en: String = str(ch0_10.get("outcome_summary", ""))
	assert_true(sum_en.contains("-8% Vitality"), "EN summary shows signed vitality loss: " + sum_en)
	assert_true(sum_en.contains("+3 Heart Demon"), "EN summary shows signed Heart Demon: " + sum_en)
	assert_true(sum_en.contains("+4 Pill Toxicity"), "EN summary shows signed Pill Toxicity: " + sum_en)
	assert_true(sum_en.contains("Sect Standing -5"), "EN summary shows signed Sect Standing: " + sum_en)
	assert_true(sum_en.contains("Attitude +10"), "EN summary shows signed Attitude: " + sum_en)
	assert_false(sum_en.contains("khi_huyet_loss_pct"), "EN summary never leaks raw khi_huyet_loss_pct")
	assert_false(sum_en.contains("Failure:"), "check == none suppresses duplicated Failure line")
	assert_false(bool(ch0_10.get("vitality_lethal_risk", true)), "10% vitality vs 8% loss is NOT lethal")

	var cw: CentreWindow = auto_free(CentreWindow.new())
	cw.loc = loc
	add_child(cw)
	cw.show_event(view_10, [])
	assert_true(cw.find_child("LethalVitalityWarn_0", true, false) == null, "no lethal badge at 10% vitality")

	# 2. Exact boundary (8% vitality vs 8% loss) and below (6% vitality vs 8% loss): lethal warning MUST show in EN & VI!
	for low_vit in [0.08, 0.06]:
		s.player.vitality = low_vit
		var view_low: Dictionary = GameQuery.pending_event(s)
		var ch0_low: Dictionary = Array(view_low.choices)[0] as Dictionary
		assert_true(bool(ch0_low.get("vitality_lethal_risk", false)), "%.0f%% vitality vs 8%% loss IS lethal" % (low_vit * 100.0))
		loc.set_locale("en")
		cw.show_event(view_low, [])
		var warn_en: Node = cw.find_child("LethalVitalityWarn_0", true, false)
		assert_true(warn_en != null, "LethalVitalityWarn_0 shown at %.0f%% vitality in EN" % (low_vit * 100.0))
		assert_true(_all_texts(cw).contains("Lethal risk (Vitality)"), "EN lethal badge text rendered")

		loc.set_locale("vi")
		cw.refresh_locale()
		var warn_vi: Node = cw.find_child("LethalVitalityWarn_0", true, false)
		assert_true(warn_vi != null, "LethalVitalityWarn_0 preserved at %.0f%% vitality in VI" % (low_vit * 100.0))
		var vi_txt: String = _all_texts(cw)
		assert_true(vi_txt.contains("Nguy cơ tử vong (Khí huyết)"), "VI lethal badge text rendered")
		assert_true(vi_txt.contains("-8% khí huyết"), "VI signed vitality loss rendered")
		assert_true(vi_txt.contains("+3 tâm ma"), "VI signed Heart Demon rendered")
		assert_true(vi_txt.contains("+4 đan độc"), "VI signed Pill Toxicity rendered")
		assert_true(vi_txt.contains("Uy vọng tông -5"), "VI signed Sect Standing rendered")
		assert_false(vi_txt.contains("Thất bại:"), "VI check == none suppresses duplicated Thất bại line")

	# 3. Capability 5 lethal rescue active at 6% vitality -> NOT lethal!
	s.player.vitality = 0.06
	s.player.capabilities = [5]
	s.player.cap_used = {}
	var view_cap5: Dictionary = GameQuery.pending_event(s)
	var ch0_cap5: Dictionary = Array(view_cap5.choices)[0] as Dictionary
	assert_false(bool(ch0_cap5.get("vitality_lethal_risk", true)), "Capability 5 rescue clears lethal vitality risk")


func test_market_shock_domain_validation_and_npc_material_benefit() -> void:
	var gd := game_data()
	var s := TestFixtures.cached_session(5153, {"mode": "roll", "gender": "male", "origin": "tan_tu"})
	var validator := _EventValidator.new(gd, s.db, s.builds)
	var resolver := _EventResolver.new(gd, s.db, s.builds, ItemFactory.new(gd))
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var ctx: Dictionary = s.event_context()

	# Invalid good_kind "material" must be rejected with warning by EventValidator.
	var bad_ev := {
		"title": "Bad Shock",
		"text": "Shock text",
		"choices": [
			{
				"label": "Trigger",
				"check": {"type": "none"},
				"always": [],
				"success": {
					"text": "Ok",
					"effects": [{"type": "market_shock", "good_kind": "material", "delta": 0.25, "duration_seasons": 2}],
				},
			},
			{"label": "Leave", "check": {"type": "none"}, "always": [], "success": {"text": "Bye", "effects": []}},
		],
	}
	var norm_bad: Dictionary = validator.normalize(bad_ev, ctx, rng, "test:bad_shock")
	assert_true(bool(norm_bad.get("ok", false)))
	var bad_fx: Array = Array(Dictionary((Array(norm_bad.event.choices)[0] as Dictionary).success).effects)
	assert_eq(bad_fx.size(), 0, "invalid market_shock good_kind 'material' dropped by validator")
	var warns_s: String = "; ".join(PackedStringArray(Array(norm_bad.warnings).map(func(w): return str(w))))
	assert_true(warns_s.contains("material"), "validator emitted warning naming invalid 'material'")

	# Direct EventResolver guard on invalid good_kind must NOT append phantom event_shocks.
	var m_sect: String = MoneyLedger.market_sect_of(s.db, str(s.player.location_id))
	var mk: Dictionary = s.db.get_record(WorldEconomy.TABLE, WorldEconomy.market_id(m_sect))
	assert_false(mk.is_empty(), "player location maps to a live regional market")
	var shocks_before: int = Array(mk.get("event_shocks", [])).size()
	var bypass_res: Dictionary = resolver.resolve(s.player, s.sheet(), rng, bad_ev, 0)
	assert_eq(Array(mk.get("event_shocks", [])).size(), shocks_before, "unmatched 'material' shock does not append phantom shock")
	assert_false("\n".join(PackedStringArray(Array(bypass_res.lines))).contains("market shock material"), "no phantom shock line emitted")

	# Valid good_kind "ore" passes validation, changes ore class price, and records shock!
	var good_ev := {
		"title": "Ore Shock",
		"text": "Ore shortage",
		"choices": [
			{
				"label": "Trigger",
				"check": {"type": "none"},
				"always": [],
				"success": {
					"text": "Ok",
					"effects": [{"type": "market_shock", "good_kind": "ore", "delta": 0.25, "duration_seasons": 2}],
				},
			},
			{"label": "Leave", "check": {"type": "none"}, "always": [], "success": {"text": "Bye", "effects": []}},
		],
	}
	var norm_good: Dictionary = validator.normalize(good_ev, ctx, rng, "test:ore_shock")
	assert_true(bool(norm_good.get("ok", false)))
	var good_fx: Array = Array(Dictionary((Array(norm_good.event.choices)[0] as Dictionary).success).effects)
	assert_eq(good_fx.size(), 1, "valid market_shock good_kind 'ore' preserved")

	var ore_cid: String = ""
	var ore_p_before: float = 1.0
	for cid in Dictionary(mk.get("classes", {})):
		var cl: Dictionary = (mk.classes as Dictionary)[cid] as Dictionary
		if str(cl.get("kind", "")) == "ore":
			ore_cid = str(cid)
			ore_p_before = float(cl.get("p", 1.0))
			break
	assert_true(ore_cid != "", "market contains an ore class")
	var good_res: Dictionary = resolver.resolve(s.player, s.sheet(), rng, norm_good.event as Dictionary, 0)
	assert_true(bool(good_res.get("ok", false)))
	var ore_p_after: float = float(((mk.classes as Dictionary)[ore_cid] as Dictionary).get("p", 1.0))
	assert_true(ore_p_after > ore_p_before, "ore market shock raises ore class price")
	assert_eq(Array(mk.get("event_shocks", [])).size(), shocks_before + 1, "real ore shock appends event_shocks entry")
	# Restore mutated market record cleanly.
	((mk.classes as Dictionary)[ore_cid] as Dictionary)["p"] = ore_p_before
	mk["event_shocks"] = Array(mk.get("event_shocks", [])).slice(0, shocks_before)

	# NPC material effect in _apply_npc_effect grants a real owned material item to the NPC!
	var npc_rec: Dictionary = {}
	for p in s.db.living_raw():
		if not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			npc_rec = p
			break
	assert_false(npc_rec.is_empty(), "found NPC for material grant test")
	var npc_pid: String = str(npc_rec.id)
	var owned_before: int = 0
	for it in s.db.all("items"):
		if str(it.get("owner_id", "")) == npc_pid and str(it.get("kind", "")) == "material":
			owned_before += 1
	var npc_ev := {
		"id": "test_npc_mat",
		"template_id": "test_npc_mat",
		"title": "Mine Vein",
		"place_id": str(npc_rec.get("location_id", "")),
		"choices": [
			{
				"tags": ["bold"],
				"check": {"type": "none"},
				"always": [{"type": "khi_huyet_loss_pct", "amount": 5}],
				"success": {"effects": [{"type": "material", "rarity_max": 2}]},
				"failure": {"effects": []},
			},
			{
				"tags": ["bold"],
				"check": {"type": "none"},
				"always": [{"type": "khi_huyet_loss_pct", "amount": 5}],
				"success": {"effects": [{"type": "material", "rarity_max": 2}]},
				"failure": {"effects": []},
			},
		],
	}
	var vit_before: float = float(npc_rec.get("vitality", 1.0))
	resolver.resolve_npc(npc_rec, npc_ev, s.year, s.season, 5153)
	var owned_after: int = 0
	var added_ids: Array = []
	for it in s.db.all("items"):
		if str(it.get("owner_id", "")) == npc_pid and str(it.get("kind", "")) == "material":
			owned_after += 1
			added_ids.append(str(it.id))
	assert_eq(owned_after, owned_before + 1, "NPC material effect grants an owned material item instead of dropping it")
	npc_rec["vitality"] = vit_before


func test_live_en_and_vi_npc_interaction_snapshot_dispatch() -> void:
	var gd := game_data()
	var s := TestFixtures.cached_session(5154, {"mode": "roll", "gender": "male", "origin": "tan_tu"})
	_restore_session = s
	_restore_pending = s.pending_event.duplicate(true)
	_restore_vitality = s.player.vitality
	_restore_caps = s.player.capabilities.duplicate()
	_restore_cap_used = s.player.cap_used.duplicate(true)

	# Place two living non-beast NPCs at the player's current location (one for EN greet, one for VI greet).
	var npcs: Array = []
	for p in s.db.living_raw():
		if not bool(p.get("is_player", false)) and not bool(p.get("is_beast", false)):
			npcs.append(p)
			if npcs.size() >= 2:
				break
	assert_eq(npcs.size(), 2, "found two living NPCs for EN and VI interaction dispatch test")
	var npc_en_rec: Dictionary = npcs[0] as Dictionary
	var npc_vi_rec: Dictionary = npcs[1] as Dictionary
	var npc_en_id: String = str(npc_en_rec.id)
	var npc_vi_id: String = str(npc_vi_rec.id)
	_restore_npc_locs[npc_en_id] = str(npc_en_rec.get("location_id", ""))
	_restore_npc_locs[npc_vi_id] = str(npc_vi_rec.get("location_id", ""))
	npc_en_rec["location_id"] = s.player.location_id
	npc_vi_rec["location_id"] = s.player.location_id

	var loc_en := _make_loc(gd, "en")
	var opts_en: Dictionary = _MapScreen.snapshot_interact_dialogue_opts(loc_en, s, npc_en_id, {})
	assert_true(opts_en.get("raw_lines") is Dictionary and not (opts_en["raw_lines"] as Dictionary).is_empty(), "EN snapshot carries merged raw_lines")
	assert_eq(str(Dictionary(opts_en.get("locale_opts", {})).get("locale", "")), "en", "EN snapshot locale_opts has locale == en")
	assert_eq(str(Dictionary(opts_en.get("locale_opts", {})).get("address_mode", "")), "vocative_en", "EN snapshot uses vocative_en address_mode")

	var res_en: Dictionary = s.interact(npc_en_id, "greet", opts_en)
	assert_true(bool(res_en.get("ok", false)), "EN greet succeeded")
	var vm_en: Dictionary = Dictionary(res_en.get("voice_meta", {}))
	assert_eq(str(vm_en.get("locale", "")), "en", "EN greet resolved in EN locale")
	assert_eq(str(Dictionary(vm_en.get("forms", {})).get("address_mode", "")), "vocative_en", "EN greet used vocative_en forms")
	var reply_en: String = str(res_en.get("reply", ""))
	assert_true(reply_en != "", "EN greet returned non-empty reply")
	assert_false(reply_en.contains("{"), "EN greet has zero unresolved placeholders")

	var loc_vi := _make_loc(gd, "vi")
	var opts_vi: Dictionary = _MapScreen.snapshot_interact_dialogue_opts(loc_vi, s, npc_vi_id, {})
	assert_eq(str(Dictionary(opts_vi.get("locale_opts", {})).get("locale", "")), "vi", "VI snapshot locale_opts has locale == vi")
	assert_eq(str(Dictionary(opts_vi.get("locale_opts", {})).get("address_mode", "")), "relational", "VI snapshot uses relational address_mode")

	var res_vi: Dictionary = s.interact(npc_vi_id, "greet", opts_vi)
	assert_true(bool(res_vi.get("ok", false)), "VI greet succeeded")
	var vm_vi: Dictionary = Dictionary(res_vi.get("voice_meta", {}))
	assert_eq(str(vm_vi.get("locale", "")), "vi", "VI greet resolved in VI locale")
	assert_eq(str(Dictionary(vm_vi.get("forms", {})).get("address_mode", "")), "relational", "VI greet used relational forms")
	assert_true(
		str(res_vi.get("reply", "")) != reply_en,
		"EN and VI greet replies come from their respective locale libraries"
	)
