extends DaoTestSuite
## Integration test suite for M1 Talismans Story 006 (`m1-tl-006`):
## - AC-1: Locked `pha_canh` breakthrough contract, fixed T2 draw (`allow_bonus_yield = false`),
##   default-ON first pill attempt, opt-OFF, unscaled `+5 pp` (`tau = 0.05`) despite
##   `talisman_power_pct = +100%`, `p_keep` setting `talisman_used_this_breakthrough = true`,
##   universal multi-stack deduction order (`bound: true -> origin_market asc -> item_id asc`),
##   reset on great breakthrough, bare breakthrough exclusion, & `Look-only lock` (read-only preview open).
## - AC-2: Dual-use `than_hanh` (Qi Refining L1 realm-gate exemption, Combat escape art + opt-in
##   Event Card `+20` `flee_score`, shared stack auto-unslot to `Exhausted`), `an_than` opt-in
##   Event Card `+25` `stealth`, in-context Event Card exemption under `pending_blocker().kind == "event"`,
##   and refusal / 0 effect on mismatched or non-evade checks.
## - AC-3: Travel departure toggles (`suc_dia` & `an_than`, OFF by default, max 1 each, Teleport Array
##   refusal for `suc_dia`), exact F7 piecewise split `alpha = clamp(rem / dt_boost, 0, 1)` on route
##   tile `k = 45` (`1.852 -> 1.010`, `4.630 -> 2.630` saving exact `2.000` seasons, boosted vs.
##   unboosted flight drain), `an_than` `0.50x` stretch hazard for `s <= 3` (`25.78% -> 13.85%`,
##   Stretch 4 unmodified, `an_than_truncated == true`), combined order (`suc_dia` FIRST -> `an_than`
##   SECOND over 3 compressed stretches -> `p_keep` RNG order `(1) suc_dia -> (2) an_than`), seeded
##   determinism, and pure-peek previews leaving `to_dict()` & `rng.state` byte-identical.
##
## Spec: design/gdd/talismans.md (#18 Rules 2, 5c, 7; F7; AC-TL-10, AC-TL-11, AC-TL-14a, AC-TL-17).


func _session(seed_v: int = 4242, purities: Dictionary = {"hoa": 60, "thuy": 40, "tho": 50}) -> GameSession:
	var s := track_session(cached_small_session(6101, {
		"mode": "custom",
		"name": "Phù Sư",
		"gender": "male",
		"origin": "tan_tu",
		"thien_phu": {"ngo_tinh": 50, "can_cot": 50, "than_hon": 50, "khi_van": 50, "dao_tam": 50, "mi_luc": 50},
		"purities": purities,
		"variants": [],
		"edge": false,
		"tribulation_enabled": false,
	}))
	s.tribulation_enabled = false
	s.seed_value = seed_v
	s.rng.seed = seed_v
	s.pending_event = {}
	s.pending_meta = {}
	return s


func _give(s: GameSession, item: Dictionary) -> String:
	item["owner_id"] = s.player.id
	return s.db.add("items", item)


func _set_gate(s: GameSession, realm_idx: int) -> void:
	var c: Character = s.player
	c.realm_index = realm_idx
	c.level = Ladder.band(s.gd, realm_idx)[1]
	c.level_peak = c.level
	c.stage = Ladder.stage_of_level(s.gd, c.level)
	c.tu_vi = Ladder.bar_cost(s.gd, realm_idx)
	c.age = 40.0
	c.tam_ma = 0.0
	c.talisman_used = false
	c.bare_attempts = 0
	c.failed_pills = 0
	c.attempt_log = []


func _give_pill(s: GameSession, realm_idx: int, qty: int = 1, quality: int = 0) -> String:
	var tag: String = str(s.gd.realm(realm_idx + 1).entry_requirement.item_tag)
	return s.alchemy.add_pills(s.player, tag, quality, qty)


func _make_event(s: GameSession, choices: Array) -> Dictionary:
	return {
		"id": "ev_test_tl006",
		"template_id": "ev_test_tl006",
		"title": "Thử nghiệm phù lục",
		"text": "Một cuộc chạm trán.",
		"npc_id": "",
		"place_id": s.player.location_id,
		"choices": choices,
	}


func _choice(label: String, check: Dictionary) -> Dictionary:
	return {
		"label": label,
		"check": check,
		"always": [],
		"success": {"text": "Thành công.", "effects": []},
		"failure": {"text": "Thất bại.", "effects": []},
	}


func _find_r3_material_template(gd: GameData) -> String:
	for m in gd.materials():
		if int(m.get("rarity", 0)) >= 3 and str(m.get("id", "")) != Talismans.FORBIDDEN_MATERIAL_ID:
			return str(m.id)
	return "huyen_hoang_thach"


# ==============================================================================
# AC-1: Locked `pha_canh` Breakthrough Contract & Look-Only Lock
# ==============================================================================

func test_ac1_pha_canh_draw_fixed_t2_exact_one_slip_with_calligrapher() -> void:
	var s := _session(6101)
	var c: Character = s.player
	# Foundation Establishment (realm_index = 1), L = 4, calligrapher, +100% talisman_power_pct
	c.realm_index = 1
	c.skills["phu_luc"] = {"level": 4, "xp": 0.0}
	c.npc_traits = {"personality": [], "calling": "calligrapher", "fate": [], "gained": []}
	c.thien_phu["than_hon"] = 100
	c.thien_phu["khi_van"] = 100
	c.linh_thach = 5000
	var r3_tpl: String = _find_r3_material_template(s.gd)
	var mdef: Dictionary = s.gd.material(r3_tpl)
	var bv: int = maxi(1, int(mdef.get("base_value", 60)))
	var need_qty: int = int(ceil(300.0 / float(bv))) + 2
	_give(s, s.items.material(r3_tpl, need_qty))

	var sh: StatSheet = s.sheet()
	sh.add_mod("Test Power", "talisman_power_pct", 100.0)
	# Pure preview checks fixed Tier 2 (exempt from realm_index = 1 < 2), V_struct = 300, ink_base = ceil(0.44 * 300) = 132
	var pv_base: Dictionary = s.talismans.preview_draw(c, sh, "pha_canh", -1, {"thuy": 0.0, "altar_level_eff": 0})
	assert_true(bool(pv_base.ok), "FE scribe (realm 1, L=4) draws fixed T2 pha_canh without realm refusal: %s" % str(pv_base.reason))
	assert_eq(int(pv_base.tier), 2, "pha_canh uses fixed Tier 2")
	assert_eq(int(pv_base.v_req), 300, "pha_canh requires V_struct = 300")
	assert_eq(int(pv_base.ink), 132, "pha_canh base ink = ceil(0.44 * 300 * 1) = 132")
	assert_false(bool(pv_base.allow_bonus_yield), "pha_canh disables bonus yield")
	assert_near(float(pv_base.expected_yield), 1.0, 1e-6, "expected_yield == 1.0 even with calligrapher + crit")

	# Pick a deterministic RNG seed that succeeds F1 roll on the same session (no redundant worldgen)
	var p_draw_live: float = float(s.talismans.preview_draw(c, s.sheet(), "pha_canh", -1).p_draw)
	var found_seed: int = -1
	for seed_try in range(1, 200):
		var probe := RandomNumberGenerator.new()
		probe.seed = 6100 + seed_try
		if probe.randf() < p_draw_live:
			found_seed = 6100 + seed_try
			break
	assert_true(found_seed > 0, "found deterministic succeeding draw seed for pha_canh")
	s.rng.seed = found_seed
	var r: Dictionary = s.draw_talisman("pha_canh")
	assert_true(bool(r.ok) and bool(r.success), "drawing pha_canh succeeded: %s" % str(r.get("lines", [])))
	assert_eq(int(r.qty), 1, "drawing pha_canh yields exact 1 slip even with calligrapher")
	assert_eq(Talismans.owned_talisman_qty(s.db, s.player.id, "pha_canh"), 1, "inventory has exact 1 slip")


func test_ac1_pha_canh_unscaled_5pp_default_on_opt_off_bare_and_reset() -> void:
	var s := _session(6201)
	_set_gate(s, 1) # Foundation Establishment -> Core Formation
	# Ensure density condition is met for Core Formation breakthrough
	var here: Dictionary = s.db.get_record("places", s.player.location_id)
	here["density"] = 3.0
	here["qi"] = {}
	_give_pill(s, 1, 3, 0)
	_give(s, s.items.talisman("pha_canh", 2, 2))

	# 1. Verify +5 pp (tau = 0.05) unscaled even with talisman_power_pct = +100%
	var sh_base: StatSheet = s.sheet()
	var sh_pow: StatSheet = s.sheet()
	sh_pow.add_mod("Test Power +100%", "talisman_power_pct", 100.0)
	var b_no_tal: Breakdown = CultivationRules.breakthrough_chance(s.player, s.gd, sh_base, 0, false)
	var b_with_tal: Breakdown = CultivationRules.breakthrough_chance(s.player, s.gd, sh_base, 0, true)
	var b_with_pow: Breakdown = CultivationRules.breakthrough_chance(s.player, s.gd, sh_pow, 0, true)
	assert_near(b_with_tal.total - b_no_tal.total, 0.05, 1e-6, "pha_canh adds exact +5 pp (tau = 0.05)")
	assert_near(b_with_pow.total, b_with_tal.total, 1e-6, "talisman_power_pct = +100% never scales pha_canh")

	# 2. Pure-peek Breakthrough Preview defaults ON on first pill attempt
	var snap_before: String = TestFixtures.state_digest(s)
	var rng_state_before: int = s.rng.state
	var pv_on: Dictionary = s.breakthrough_preview()
	assert_eq(TestFixtures.state_digest(s), snap_before, "breakthrough_preview leaves to_dict() byte-identical")
	assert_eq(s.rng.state, rng_state_before, "breakthrough_preview draws 0 RNG")
	assert_true(bool(pv_on.ok), "preview ok")
	assert_true(bool(pv_on.is_pill), "pill attempt detected")
	assert_true(bool(pv_on.talisman_default_on), "defaults ON on first pill attempt")
	assert_true(bool(pv_on.use_pha_canh), "armed ON by default")
	assert_near(float(pv_on.talisman_tau), 0.05, 1e-6, "tau == 0.05 when armed")
	assert_near(float(pv_on.chance), b_with_tal.total, 1e-6, "preview chance includes +5 pp")

	# 3. Opting OFF leaves slip untouched and flag unset on pill attempt
	var tog_off: Dictionary = s.toggle_utility_talisman({"context": "breakthrough", "template_id": "pha_canh", "on": false})
	assert_true(bool(tog_off.ok), "opt-off succeeds")
	var pv_off: Dictionary = s.breakthrough_preview()
	assert_false(bool(pv_off.use_pha_canh), "preview shows OFF after opt-out")
	assert_near(float(pv_off.chance), b_no_tal.total, 1e-6, "preview chance drops by 5 pp when opted OFF")

	# Force failure roll on attempt 1 while opted OFF (set realm gate 1 -> 2, check qty & flag)
	var bt_off: Dictionary = s.breakthrough()
	assert_true(bool(bt_off.ok), "opted-off breakthrough ran")
	assert_false(bool(bt_off.talisman_applied), "pha_canh not applied when toggled OFF")
	assert_eq(Talismans.owned_talisman_qty(s.db, s.player.id, "pha_canh"), 2, "slip untouched when opted OFF")
	if not bool(bt_off.success):
		assert_false(s.player.talisman_used_this_breakthrough, "flag remains unset when opted OFF")

	# 4. Bare breakthrough neither adds +5 pp nor consumes pha_canh
	var s_bare := _session(6202)
	_set_gate(s_bare, 0)
	_give(s_bare, s_bare.items.talisman("pha_canh", 2, 2))
	# No pill held -> bare attempt
	var b_bare_no: Breakdown = CultivationRules.breakthrough_chance(s_bare.player, s_bare.gd, s_bare.sheet(), -1, false)
	var b_bare_yes: Breakdown = CultivationRules.breakthrough_chance(s_bare.player, s_bare.gd, s_bare.sheet(), -1, true)
	assert_near(b_bare_yes.total, b_bare_no.total, 1e-9, "bare breakthrough ignores talisman flag")
	var pv_bare: Dictionary = s_bare.breakthrough_preview()
	assert_true(bool(pv_bare.is_bare), "preview recognizes bare attempt")
	assert_false(bool(pv_bare.use_pha_canh), "bare preview does not arm pha_canh")
	var r_bare: Dictionary = s_bare.breakthrough(true)
	assert_true(bool(r_bare.ok), "bare breakthrough executes")
	assert_false(bool(r_bare.talisman_applied), "bare breakthrough does not apply pha_canh")
	assert_eq(Talismans.owned_talisman_qty(s_bare.db, s_bare.player.id, "pha_canh"), 2, "bare breakthrough does not consume pha_canh")
	assert_false(s_bare.player.talisman_used_this_breakthrough, "bare breakthrough does not set flag")


func test_ac1_pha_canh_kept_by_p_keep_blocks_second_use_and_clears_on_great_breakthrough() -> void:
	var s := _session(6301)
	_set_gate(s, 0) # QR -> FE
	_give_pill(s, 0, 5, 0)
	_give(s, s.items.talisman("pha_canh", 2, 2))
	# Grant high talisman_keep_pct via interaction_buff so p_keep = 400 / 500 = 0.80
	s.player.interaction_buffs.append({"source": "TestKeep", "stat": "talisman_keep_pct", "value": 400.0, "expires_season": 999999})
	var odds_1: float = float(s.breakthrough_preview().chance)
	var p_keep_1: float = Talismans.keep_chance(s.sheet(), s.gd)
	# Find a deterministic RNG seed where draw 1 (< p_keep -> kept) AND draw 2 (>= odds -> fails attempt 1)
	var picked_seed: int = -1
	for seed_try in range(1, 500):
		var probe := RandomNumberGenerator.new()
		probe.seed = 6300 + seed_try
		var keep_ok: bool = RngUtils.chance(probe, p_keep_1)
		var bt_roll: float = probe.randf()
		if keep_ok and bt_roll >= odds_1:
			picked_seed = 6300 + seed_try
			break
	assert_true(picked_seed > 0, "found deterministic seed where pha_canh is kept and attempt 1 fails")
	s.rng.seed = picked_seed
	var r1: Dictionary = s.breakthrough()
	assert_true(bool(r1.ok), "attempt 1 ran")
	assert_true(bool(r1.talisman_applied), "pha_canh applied on attempt 1")
	assert_true(bool(r1.talisman_kept), "pha_canh preserved by p_keep")
	assert_false(bool(r1.success), "attempt 1 failed as seeded")
	assert_eq(int(r1.talisman_deducted), 0, "kept by p_keep: 0 deducted")
	assert_eq(Talismans.owned_talisman_qty(s.db, s.player.id, "pha_canh"), 2, "kept slip stays in bag")
	assert_true(s.player.talisman_used_this_breakthrough, "talisman_used_this_breakthrough set even when preserved by p_keep")
	assert_false(s.talisman_available(), "second use blocked on same realm step")
	# Clear any on_breakthrough hook event fired after attempt 1 so we test step-lock (not Look-only lock)
	s.pending_event = {}
	s.pending_meta = {}
	var tog2: Dictionary = s.toggle_utility_talisman({"context": "breakthrough", "template_id": "pha_canh", "on": true})
	assert_false(bool(tog2.ok), "cannot re-arm pha_canh on same realm step")
	assert_eq(str(tog2.code), "already_used_this_step", "refusal code names step lock")
	# Refill tu_vi and try second pill attempt -> pha_canh NOT applied
	s.player.tu_vi = Ladder.bar_cost(s.gd, 0)
	s.player.tam_ma = 0.0
	var pv2: Dictionary = s.breakthrough_preview()
	assert_false(bool(pv2.use_pha_canh), "preview shows pha_canh unavailable on 2nd attempt")
	var r2: Dictionary = s.breakthrough()
	assert_true(bool(r2.ok), "2nd attempt ran cleanly")
	assert_false(bool(r2.talisman_applied), "2nd attempt on same step does not apply pha_canh")
	assert_eq(Talismans.owned_talisman_qty(s.db, s.player.id, "pha_canh"), 2, "slip still untouched on 2nd attempt")
	# Now complete a great breakthrough -> flag clears!
	s.pending_event = {}
	s.pending_meta = {}
	var entered: int = CultivationRules.enter_next_realm(s.player, s.gd)
	assert_true(entered >= 0, "entered next realm")
	assert_eq(s.player.realm_index, 1, "advanced to Foundation Establishment")
	assert_false(s.player.talisman_used_this_breakthrough, "flag cleared on successful great breakthrough")
	assert_true(s.talisman_available(), "pha_canh available again on new realm step")


func test_ac1_pha_canh_universal_multi_stack_deduction_order_and_look_only_lock() -> void:
	var s := _session(6401)
	_set_gate(s, 0)
	_give_pill(s, 0, 2, 0)
	# Create 3 stacks: free mkt_a, free mkt_c, and bound mkt_z -> bound MUST drain first!
	var st_free_a: Dictionary = s.items.talisman("pha_canh", 1, 2)
	st_free_a["origin_market"] = "mkt_a"
	st_free_a["bound"] = false
	var id_free_a: String = _give(s, st_free_a)

	var st_free_c: Dictionary = s.items.talisman("pha_canh", 1, 2)
	st_free_c["origin_market"] = "mkt_c"
	st_free_c["bound"] = false
	var id_free_c: String = _give(s, st_free_c)

	var st_bound_z: Dictionary = s.items.talisman("pha_canh", 1, 2)
	st_bound_z["origin_market"] = "mkt_z"
	st_bound_z["bound"] = true
	var id_bound_z: String = _give(s, st_bound_z)

	# 1. Under active pending_event (Look-only lock): toggle & breakthrough refused, preview allowed
	s.pending_event = _make_event(s, [_choice("Tiếp tục", {"type": "none"})])
	s.pending_meta = {"source": "test"}
	assert_eq(str(s.pending_blocker().kind), "event", "pending_blocker reports event")
	var locked_tog: Dictionary = s.toggle_utility_talisman({"context": "breakthrough", "template_id": "pha_canh", "on": false})
	assert_false(bool(locked_tog.ok), "toggling pha_canh refused under Look-only lock")
	assert_eq(str(locked_tog.code), "look_only_lock", "refusal code is look_only_lock")
	var locked_bt: Dictionary = s.breakthrough()
	assert_false(bool(locked_bt.ok), "triggering breakthrough refused under Look-only lock")
	assert_eq(str(locked_bt.get("code", "")), "look_only_lock", "breakthrough reports look_only_lock")

	# Read-only preview MUST remain allowed under Look-only lock and leave state byte-identical
	var snap_locked: String = TestFixtures.state_digest(s)
	var rng_locked: int = s.rng.state
	var pv_locked: Dictionary = s.breakthrough_preview()
	assert_true(bool(pv_locked.ok), "read-only breakthrough preview allowed under Look-only lock")
	assert_true(bool(pv_locked.look_only_locked), "preview flags look_only_locked == true")
	assert_true(bool(pv_locked.use_pha_canh), "default ON still visible in read-only preview")
	assert_eq(TestFixtures.state_digest(s), snap_locked, "locked preview mutates nothing")
	assert_eq(s.rng.state, rng_locked, "locked preview draws 0 RNG")

	# 2. Clear event, run breakthrough -> bound stack drains FIRST (talisman_keep_pct == 0)
	s.pending_event = {}
	s.pending_meta = {}
	var r_bt: Dictionary = s.breakthrough()
	assert_true(bool(r_bt.ok), "breakthrough runs after blocker clears")
	assert_true(bool(r_bt.talisman_applied), "pha_canh applied")
	assert_eq(int(r_bt.talisman_deducted), 1, "1 pha_canh deducted")
	assert_true(s.db.get_record("items", id_bound_z).is_empty(), "bound stack drained first (universal order)")
	assert_false(s.db.get_record("items", id_free_a).is_empty(), "free mkt_a preserved")
	assert_false(s.db.get_record("items", id_free_c).is_empty(), "free mkt_c preserved")


# ==============================================================================
# AC-2: Dual-Use `than_hanh`, `an_than` Stealth, Auto-Unslot, & In-Context Lock
# ==============================================================================

func test_ac2_qi_refining_dual_use_than_hanh_an_than_auto_unslot_and_in_context_exemption() -> void:
	var s := _session(6501)
	var c: Character = s.player
	# Qi Refining (realm_index = 0, L = 1, talisman_keep_pct = 0)
	c.realm_index = 0
	c.skills["phu_luc"] = {"level": 1, "xp": 0.0}
	c.thien_phu["than_hon"] = 40 # keeps check chance off 0.95 cap so +20 / +25 deltas show cleanly
	c.thien_phu["khi_van"] = 50
	c.linh_thach = 1000
	# Verify Qi Refining L=1 can draw fixed Tier 1 than_hanh without realm refusal
	_give(s, s.items.material("xich_dong", 4))
	var pv_draw_th: Dictionary = s.talismans.preview_draw(c, s.sheet(), "than_hanh", -1)
	assert_true(bool(pv_draw_th.ok), "Qi Refining (realm 0, L=1) can draw fixed Tier 1 than_hanh: %s" % str(pv_draw_th.reason))
	assert_eq(int(pv_draw_th.tier), 1, "than_hanh is fixed Tier 1")

	# Give owned_qty = 1 than_hanh AND slot it in Combat Pouch, plus owned_qty = 1 an_than
	_give(s, s.items.talisman("than_hanh", 1, 1))
	_give(s, s.items.talisman("an_than", 1, 1))
	var slot_res: Dictionary = Talismans.slot_combat_talisman(s.db, c, s.gd, "than_hanh", 1)
	assert_true(bool(slot_res.ok), "Qi Refining slots dual-use than_hanh in Combat Pouch without realm refusal")
	assert_eq(c.slotted_talismans.size(), 1, "than_hanh slotted in Combat Pouch")

	# Verify Combat compile exposes than_hanh as 0-cost escape art (e_art=0.55, channel=1.0, cd=6.0)
	var d_th: Dictionary = Talismans.def_of(s.gd, "than_hanh")
	assert_near(float(d_th.art_spec.e_art), 0.55, 1e-6, "than_hanh e_art == 0.55")
	assert_near(float(d_th.art_spec.escape_channel), 1.0, 1e-6, "than_hanh escape_channel == 1.0 s")
	assert_near(float(d_th.art_spec.cooldown), 6.0, 1e-6, "than_hanh cd == 6.0 s")
	assert_near(float(d_th.art_spec.cost_share), 0.0, 1e-6, "than_hanh cost_share == 0")

	# Activate a blocking Event Card with 3 choices: [0] flee, [1] hide, [2] plain stat check
	s.pending_event = _make_event(s, [
		_choice("Bỏ chạy", {"type": "stat", "stat": "than_hon", "difficulty": 50.0, "evade": true, "evade_kind": "flee"}),
		_choice("Ẩn mình", {"type": "stat", "stat": "than_hon", "difficulty": 50.0, "evade": true, "evade_kind": "hide"}),
		_choice("Đàm phán", {"type": "stat", "stat": "ngo_tinh", "difficulty": 50.0}),
	])
	s.pending_meta = {"source": "test"}
	assert_eq(str(s.pending_blocker().kind), "event", "blocking event active")

	# Edge cases: mismatched or plain checks MUST be refused and add 0 bonus
	var bad_hide_th: Dictionary = s.toggle_utility_talisman({"context": "event", "template_id": "than_hanh", "choice_index": 1, "on": true})
	assert_false(bool(bad_hide_th.ok), "than_hanh refused on hide check")
	assert_eq(str(bad_hide_th.code), "check_mismatch", "hide check rejects than_hanh with check_mismatch")
	var bad_plain_th: Dictionary = s.toggle_utility_talisman({"context": "event", "template_id": "than_hanh", "choice_index": 2, "on": true})
	assert_false(bool(bad_plain_th.ok), "than_hanh refused on non-flee plain stat check")
	var bad_flee_at: Dictionary = s.toggle_utility_talisman({"context": "event", "template_id": "an_than", "choice_index": 0, "on": true})
	assert_false(bool(bad_flee_at.ok), "an_than refused on flee check")

	# Baseline pure-peek preview (both OFF by default)
	var pv_flee_0: Dictionary = s.preview_event_choice(0)
	var pv_hide_0: Dictionary = s.preview_event_choice(1)
	assert_false(bool(pv_flee_0.use_than_hanh), "than_hanh OFF by default on Event Card")
	assert_false(bool(pv_hide_0.use_an_than), "an_than OFF by default on Event Card")

	# In-context toggles MUST SUCCEED even though pending_blocker().kind == "event"!
	var ok_flee_th: Dictionary = s.toggle_utility_talisman({"context": "event", "template_id": "than_hanh", "choice_index": 0, "on": true})
	assert_true(bool(ok_flee_th.ok), "in-context than_hanh flee toggle ALLOWED under pending event")
	var ok_hide_at: Dictionary = s.toggle_utility_talisman({"context": "event", "template_id": "an_than", "choice_index": 1, "on": true})
	assert_true(bool(ok_hide_at.ok), "in-context an_than hide toggle ALLOWED under pending event")

	# Verify exact unscaled bonuses (+20 flee_score = +0.20, +25 stealth = +0.25) and 0 cross-leak
	var pv_flee_1: Dictionary = s.preview_event_choice(0)
	var pv_hide_1: Dictionary = s.preview_event_choice(1)
	assert_near(float(pv_flee_1.flee_bonus), 20.0, 1e-6, "than_hanh adds +20 flee_score")
	assert_near(float(pv_flee_1.stealth_bonus), 0.0, 1e-6, "flee check gets 0 stealth bonus")
	assert_near(float(pv_flee_1.chance) - float(pv_flee_0.chance), 0.20, 1e-6, "flee chance rises by exact +20 pp")
	assert_near(float(pv_hide_1.stealth_bonus), 25.0, 1e-6, "an_than adds +25 stealth")
	assert_near(float(pv_hide_1.flee_bonus), 0.0, 1e-6, "hide check gets 0 flee_score bonus")
	assert_near(float(pv_hide_1.chance) - float(pv_hide_0.chance), 0.25, 1e-6, "hide chance rises by exact +25 pp")

	# Verify stat_check_chance never applies flee_score to a hide check even if sheet has flee_score
	var sh_cross: StatSheet = s.sheet()
	sh_cross.add_mod("CrossCheck", "flee_score", 20.0)
	var hide_with_flee_mod: float = s.resolver.stat_check_chance(c, sh_cross, "than_hon", 50.0, true, "hide").total
	assert_near(hide_with_flee_mod, float(pv_hide_0.chance), 1e-6, "flee_score has 0 effect on hide check")

	# Resolve choice 0 (flee with than_hanh): consumes last unit -> IMMEDIATELY auto-unslots from Combat (Exhausted)!
	var ch_res: Dictionary = s.choose(0)
	assert_true(bool(ch_res.ok), "flee choice resolved")
	assert_eq(Talismans.owned_talisman_qty(s.db, c.id, "than_hanh"), 0, "last than_hanh unit consumed")
	assert_eq(c.slotted_talismans.size(), 0, "consuming last dual-use than_hanh immediately auto-unslots from Combat Pouch")
	var unslotted_ev: Array = Array(ch_res.get("talisman_unslotted", []))
	assert_eq(unslotted_ev.size(), 1, "one auto-unslot event emitted")
	assert_eq(str(unslotted_ev[0].get("terminal_state", "")), "Exhausted", "terminal state is Exhausted")
	assert_eq(Talismans.owned_talisman_qty(s.db, c.id, "an_than"), 1, "an_than was not consumed when choosing flee")

	# Now resolve a hide event with an_than toggled ON -> consumes an_than!
	s.pending_event = _make_event(s, [
		_choice("Ẩn mình", {"type": "stat", "stat": "than_hon", "difficulty": 50.0, "evade": true, "evade_kind": "hide"}),
	])
	s.pending_meta = {"source": "test"}
	assert_true(bool(s.toggle_utility_talisman({"context": "event", "template_id": "an_than", "choice_index": 0, "on": true}).ok), "an_than hide toggle ON")
	var ch_hide: Dictionary = s.choose(0)
	assert_true(bool(ch_hide.ok), "hide choice resolved")
	assert_eq(Talismans.owned_talisman_qty(s.db, c.id, "an_than"), 0, "an_than consumed on hide check")


# ==============================================================================
# AC-3: Travel Departure Toggles (`suc_dia` & `an_than`), F7 Piecewise Loop,
# Combined Order, Teleport Array Refusal, Pure Peek, & Seeded RNG Determinism
# ==============================================================================

func _build_mixed_route(road_count: int, jungle_count: int) -> Array:
	var tiles: Array = []
	for i in road_count:
		tiles.append({"tile": Vector2i(i, 0), "mode": "road", "c": 1.0, "v_mode": 54.0, "danger": 1})
	for j in jungle_count:
		tiles.append({"tile": Vector2i(road_count + j, 0), "mode": "wilderness", "c": 2.0, "v_mode": 18.0, "danger": 2})
	return tiles


func test_ac3_suc_dia_exact_piecewise_cutoffs_and_flight_drain() -> void:
	var gd := game_data()

	# (a) 36 grassland road (c=1, v=54) + 14 jungle (c=2, v=18) at tsp = +20: 1.852 -> 1.010 +/- 0.001
	var route_a: Array = _build_mixed_route(36, 14)
	var base_a: Dictionary = Travel.plan_tiles(gd, route_a, 20.0, {"use_suc_dia": false, "use_an_than": false})
	var sd_a: Dictionary = Travel.plan_tiles(gd, route_a, 20.0, {"use_suc_dia": true, "use_an_than": false})
	assert_true(bool(base_a.ok) and bool(sd_a.ok), "plan_tiles (a) ok")
	assert_near(float(base_a.seasons), 1.851852, 0.001, "(a) baseline == 1.852 seasons")
	assert_near(float(sd_a.seasons), 1.010101, 0.001, "(a) suc_dia cuts 1.852 -> 1.010 seasons")
	assert_false(bool(sd_a.suc_dia_truncated), "(a) 1.010 <= 2.0: not truncated")

	# (b) 10 road + 40 jungle at tsp = 0: 4.630 -> 2.630 +/- 0.001, alpha = 1/3 on route tile k = 45 (jungle tile 35)
	var route_b: Array = _build_mixed_route(10, 40)
	var base_b: Dictionary = Travel.plan_tiles(gd, route_b, 0.0, {"use_suc_dia": false, "use_an_than": false})
	var sd_b: Dictionary = Travel.plan_tiles(gd, route_b, 0.0, {"use_suc_dia": true, "use_an_than": false})
	assert_true(bool(base_b.ok) and bool(sd_b.ok), "plan_tiles (b) ok")
	var expected_base_b: float = 4.0 + 17.0 / 27.0
	var expected_sd_b: float = 2.0 + 17.0 / 27.0
	assert_near(float(base_b.seasons), expected_base_b, 0.001, "(b) baseline == 4.630 (4 + 17/27) seasons")
	assert_near(float(sd_b.seasons), expected_sd_b, 0.001, "(b) suc_dia == 2.630 (2 + 17/27) seasons")
	assert_near(float(base_b.seasons) - float(sd_b.seasons), 2.0, 0.0001, "(b) saves exact 2.000 seasons")
	assert_true(bool(sd_b.suc_dia_truncated), "(b) suc_dia_truncated == true")
	assert_eq(int(sd_b.split_tile_number), 45, "(b) split occurs on route tile k = 45 (jungle tile 35)")
	assert_eq(int(sd_b.split_tile_index), 44, "(b) 0-based split tile index == 44")
	assert_near(float(sd_b.split_alpha), 1.0 / 3.0, 1e-6, "(b) exact alpha == 1/3")

	# Flight drain reads boosted speed before cutoff (<= 2.0 s) and unboosted after cutoff (> 2.0 s)
	# FE flight speed = 135 tiles/season at tsp = 0 -> boosted = 270 tiles/season (540 tiles in 2.0 s),
	# plus 67.5 tiles unboosted = 0.50 s -> total 2.50 s, last season has 0.50 s unboosted flight -> drain 0.6 * 0.5 = 0.30 -> pool = 0.70!
	var flight_tiles: Array = []
	for i in 608:
		flight_tiles.append({"tile": Vector2i(i, 0), "mode": "flight", "c": 1.0, "v_mode": 135.0, "danger": 1})
	var fl_plan: Dictionary = Travel.plan_tiles(gd, flight_tiles, 0.0, {"use_suc_dia": true, "use_an_than": false})
	assert_true(bool(fl_plan.ok) and bool(fl_plan.suc_dia_truncated), "flight trip truncated at S_max = 2.0")
	# 540 boosted tiles -> 2.0 s -> boosted drain = 0.6 * 2.0 = 1.2
	# 68 unboosted tiles at v = 135 -> 68/135 = 0.503704 s -> unboosted drain = 0.6 * 68/135 = 0.302222
	assert_near(float(fl_plan.flight_drain_boosted), 1.2, 1e-4, "boosted flight drain reads v_fly_eff(tsp+100)")
	assert_near(float(fl_plan.flight_drain_unboosted), 0.6 * (68.0 / 135.0), 1e-4, "post-cap flight drain reads v_fly_eff(tsp)")
	assert_near(float(fl_plan.flight_pool_arrive), 1.0 - 0.6 * (68.0 / 135.0), 1e-4, "landing pool uses post-cap unboosted speed")


func test_ac3_an_than_stretch_hazard_truncation_and_combined_suc_dia_order() -> void:
	var gd := game_data()

	# (c) 4-stretch trip with Stretch 2 hazard = 0.2982 (e.g. 0.852 s of danger-2 wilderness h=0.35 -> 0.2982)
	var raw_stretches: Array = [
		{"season": 0, "hazard": 0.35, "tile": Vector2i(0, 0), "mode": "wilderness", "danger": 2},
		{"season": 1, "hazard": 0.2982, "tile": Vector2i(1, 0), "mode": "wilderness", "danger": 2},
		{"season": 2, "hazard": 0.35, "tile": Vector2i(2, 0), "mode": "wilderness", "danger": 2},
		{"season": 3, "hazard": 0.35, "tile": Vector2i(3, 0), "mode": "wilderness", "danger": 2},
	]
	var base_st: Dictionary = Travel.apply_an_than_to_stretches(gd, raw_stretches, false)
	var at_st: Dictionary = Travel.apply_an_than_to_stretches(gd, raw_stretches, true)
	assert_false(bool(base_st.an_than_truncated), "OFF: not truncated")
	assert_true(bool(at_st.an_than_truncated), "4 stretches > 3 -> an_than_truncated == true")
	assert_near(float(base_st.stretches[1].chance), 0.2578, 0.0005, "Stretch 2 baseline == 25.78%")
	assert_near(float(at_st.stretches[1].chance), 0.1385, 0.0005, "Stretch 2 with an_than == 13.85% +/- 0.05 pp")
	assert_near(float(at_st.stretches[0].conceal_mult), 0.50, 1e-9, "Stretch 1 halved")
	assert_near(float(at_st.stretches[1].conceal_mult), 0.50, 1e-9, "Stretch 2 halved")
	assert_near(float(at_st.stretches[2].conceal_mult), 0.50, 1e-9, "Stretch 3 halved")
	assert_near(float(at_st.stretches[3].conceal_mult), 1.00, 1e-9, "Stretch 4 unmodified (1.0x)")
	assert_near(float(at_st.stretches[3].chance), float(base_st.stretches[3].chance), 1e-9, "Stretch 4 probability identical")

	# Combined (b): 10 road + 40 jungle (tsp = 0, baseline 4.630 s = 5 stretches) with BOTH suc_dia + an_than ON:
	# suc_dia runs FIRST -> compresses to 2.630 s (3 stretches), so an_than halves ALL 3 compressed stretches!
	var route_b: Array = _build_mixed_route(10, 40)
	var only_at_b: Dictionary = Travel.plan_tiles(gd, route_b, 0.0, {"use_suc_dia": false, "use_an_than": true})
	assert_eq(only_at_b.stretches.size(), 5, "without suc_dia, 4.630 s = 5 stretches")
	assert_true(bool(only_at_b.an_than_truncated), "without suc_dia, 5 > 3 stretches truncates an_than")
	var both_b: Dictionary = Travel.plan_tiles(gd, route_b, 0.0, {"use_suc_dia": true, "use_an_than": true})
	assert_true(bool(both_b.ok), "combined plan ok")
	assert_near(float(both_b.seasons), 2.0 + 17.0 / 27.0, 0.001, "combined duration == 2.630 seasons")
	assert_eq(both_b.stretches.size(), 3, "suc_dia compresses 5 stretches -> 3 stretches FIRST")
	assert_true(bool(both_b.suc_dia_truncated), "suc_dia_truncated == true")
	assert_false(bool(both_b.an_than_truncated), "all 3 compressed stretches fit within conceal_max_seasons = 3")
	for st in both_b.stretches:
		assert_near(float(st.conceal_mult), 0.50, 1e-9, "every compressed stretch 1..3 gets 0.50x hazard")


func test_ac3_teleport_refusal_max_one_guard_pure_peek_and_fixed_p_keep_rng_order() -> void:
	# (d) Teleport Array refuses suc_dia; max-one guard refuses 2 of same template; pure-peek leaves to_dict & rng identical
	var s1 := _session(6601)
	s1.player.realm_index = 1 # Foundation Establishment (exempt from combat realm gate for T2 suc_dia!)
	s1.player.interaction_buffs.append({"source": "TestKeep", "stat": "talisman_keep_pct", "value": 100.0, "expires_season": 999999}) # p_keep = 0.50
	# Give multi-stack suc_dia and an_than (bound + free) to verify universal deduction order too
	var sd_free: Dictionary = s1.items.talisman("suc_dia", 1, 2)
	sd_free["origin_market"] = "mkt_a"
	sd_free["bound"] = false
	_give(s1, sd_free)
	var sd_bound: Dictionary = s1.items.talisman("suc_dia", 1, 2)
	sd_bound["origin_market"] = "mkt_z"
	sd_bound["bound"] = true
	_give(s1, sd_bound)
	var at_free: Dictionary = s1.items.talisman("an_than", 1, 1)
	at_free["origin_market"] = "mkt_a"
	at_free["bound"] = false
	_give(s1, at_free)
	var at_bound: Dictionary = s1.items.talisman("an_than", 1, 1)
	at_bound["origin_market"] = "mkt_z"
	at_bound["bound"] = true
	_give(s1, at_bound)
	# Clone s1 into s2 via save/load snapshot for fast identical seeded twin
	var llm2 := LlmService.new(s1.gd)
	llm2.enabled = false
	var s2 := track_session(GameSession.new(s1.gd, llm2, TestFixtures.tree()))
	s2.ratings_background = false
	s2.tribulation_enabled = false
	assert_true(bool(s2.load_dict(s1.to_dict(false), false, true).ok), "cloned identical seeded session s2")

	# 1. Teleport Array refuses suc_dia (via toggle, preview, Travel.depart, and GameSession.teleport)
	var arrays: Array = s1.db.find("places", func(p): return bool(p.get("array", false)))
	assert_true(arrays.size() >= 2, "continent has >= 2 teleport array cities")
	var orig_loc: String = s1.player.location_id
	s1.player.location_id = str(arrays[0].id)
	s1.player.linh_thach = 50000
	var tp_tog: Dictionary = s1.toggle_utility_talisman({"context": "travel", "template_id": "suc_dia", "on": true, "is_teleport": true})
	assert_false(bool(tp_tog.ok), "toggle refuses suc_dia on Teleport Array")
	assert_eq(str(tp_tog.code), "teleport_forbidden", "toggle returns teleport_forbidden")
	var tp_pv: Dictionary = s1.preview_travel(str(arrays[1].id), "teleport", {"use_suc_dia": true})
	assert_false(bool(tp_pv.ok), "preview_travel refuses suc_dia on Teleport Array")
	assert_eq(str(tp_pv.code), "teleport_forbidden", "preview returns teleport_forbidden")
	var tp_dep: Dictionary = s1.teleport(str(arrays[1].id), {"use_suc_dia": true})
	assert_false(bool(tp_dep.ok), "teleport refuses suc_dia")
	assert_eq(str(tp_dep.code), "teleport_forbidden", "teleport returns teleport_forbidden")
	assert_eq(s1.player.linh_thach, 50000, "refused teleport spends 0 fee")
	assert_eq(Talismans.owned_talisman_qty(s1.db, s1.player.id, "suc_dia"), 2, "refused teleport spends 0 suc_dia")
	s1.player.location_id = orig_loc

	# 2. Attempting to arm 2 suc_dia or 2 an_than on one departure is refused
	var dup_sd_tog: Dictionary = s1.toggle_utility_talisman({"context": "travel", "template_id": "suc_dia", "on": true, "count": 2})
	assert_false(bool(dup_sd_tog.ok), "refuses arming 2 suc_dia")
	assert_eq(str(dup_sd_tog.code), "max_one_per_departure", "max_one_per_departure code")
	var dup_at_plan: Dictionary = Travel.plan_tiles(s1.gd, _build_mixed_route(10, 10), 0.0, {"an_than_count": 2})
	assert_false(bool(dup_at_plan.ok), "plan_tiles refuses 2 an_than")
	assert_eq(str(dup_at_plan.code), "max_one_per_departure", "plan_tiles max_one_per_departure code")

	# 3. Pure-peek travel preview leaves to_dict() and rng.state byte-identical
	var dest_id: String = ""
	for p in s1.db.all("places"):
		var pid: String = str(p.id)
		if pid != s1.player.location_id and s1.knowledge.knows_place(pid):
			var chk_p: Dictionary = Travel.preview(s1.gd, s1.db, s1.player, s1.sheet(), pid, "ground", {"use_suc_dia": true, "use_an_than": true})
			if bool(chk_p.ok):
				dest_id = pid
				break
	assert_true(dest_id != "", "found known reachable destination")
	var snap_pre: String = TestFixtures.state_digest(s1)
	var rng_pre: int = s1.rng.state
	var pv_tr: Dictionary = s1.preview_travel(dest_id, "ground", {"use_suc_dia": true, "use_an_than": true})
	assert_true(bool(pv_tr.ok), "pure-peek travel preview succeeds")
	assert_eq(TestFixtures.state_digest(s1), snap_pre, "travel preview leaves to_dict() byte-identical")
	assert_eq(s1.rng.state, rng_pre, "travel preview draws 0 RNG")

	# 4. Combined departure p_keep RNG order: EXACTLY (1) suc_dia -> (2) an_than, identical across seeded sessions
	var rng_oracle := RandomNumberGenerator.new()
	rng_oracle.seed = s1.rng.seed
	rng_oracle.state = s1.rng.state
	var expected_keep_sd: bool = RngUtils.chance(rng_oracle, 0.50)
	var expected_keep_at: bool = RngUtils.chance(rng_oracle, 0.50)
	var expected_post_state: int = rng_oracle.state

	var dep1: Dictionary = Travel.depart(s1.gd, s1.db, s1.player, s1.sheet(), s1.rng, dest_id, "ground", {"use_suc_dia": true, "use_an_than": true})
	var dep2: Dictionary = Travel.depart(s2.gd, s2.db, s2.player, s2.sheet(), s2.rng, dest_id, "ground", {"use_suc_dia": true, "use_an_than": true})
	assert_true(bool(dep1.ok) and bool(dep2.ok), "both identical seeded departures succeed")
	assert_eq(Array(dep1.departure_talismans.order), ["suc_dia", "an_than"], "fixed order (1) suc_dia -> (2) an_than")
	assert_eq(bool(dep1.departure_talismans.suc_dia.kept), expected_keep_sd, "1st RNG draw belongs to suc_dia")
	assert_eq(bool(dep1.departure_talismans.an_than.kept), expected_keep_at, "2nd RNG draw belongs to an_than")
	assert_eq(s1.rng.state, expected_post_state, "exact 2 RNG draws consumed in (1) suc_dia -> (2) an_than order")
	assert_eq(s1.rng.state, s2.rng.state, "identical seeds leave identical RNG state")
	assert_eq(
		Talismans.owned_talisman_qty(s1.db, s1.player.id, "suc_dia"),
		Talismans.owned_talisman_qty(s2.db, s2.player.id, "suc_dia"),
		"identical suc_dia inventory across seeded runs"
	)
	assert_eq(
		Talismans.owned_talisman_qty(s1.db, s1.player.id, "an_than"),
		Talismans.owned_talisman_qty(s2.db, s2.player.id, "an_than"),
		"identical an_than inventory across seeded runs"
	)
	# Also verify full GameSession.travel() preserves toggles reset + consumes both when talisman_keep_pct = 0
	s1.player.interaction_buffs.clear()
	var rem_sd_before: int = Talismans.owned_talisman_qty(s1.db, s1.player.id, "suc_dia")
	var rem_at_before: int = Talismans.owned_talisman_qty(s1.db, s1.player.id, "an_than")
	if rem_sd_before <= 0:
		_give(s1, s1.items.talisman("suc_dia", 1, 2))
		rem_sd_before = 1
	if rem_at_before <= 0:
		_give(s1, s1.items.talisman("an_than", 1, 1))
		rem_at_before = 1
	assert_true(bool(s1.toggle_utility_talisman({"context": "travel", "template_id": "suc_dia", "on": true}).ok), "travel suc_dia toggle ON")
	assert_true(bool(s1.toggle_utility_talisman({"context": "travel", "template_id": "an_than", "on": true}).ok), "travel an_than toggle ON")
	var tr_res: Dictionary = s1.travel(dest_id, "ground")
	assert_true(bool(tr_res.ok), "GameSession.travel() with both toggles ON succeeds: %s" % str(tr_res.get("lines", [])))
	assert_eq(s1.player.location_id, dest_id, "arrived at destination")
	assert_eq(Talismans.owned_talisman_qty(s1.db, s1.player.id, "suc_dia"), rem_sd_before - 1, "suc_dia consumed on departure")
	assert_eq(Talismans.owned_talisman_qty(s1.db, s1.player.id, "an_than"), rem_at_before - 1, "an_than consumed on departure")
	# Subsequent travel preview defaults back to OFF
	var pv_after: Dictionary = s1.preview_travel(orig_loc, "ground")
	assert_true(bool(pv_after.ok), "subsequent travel preview succeeds with toggles reset OFF")
	assert_false(bool(pv_after.use_suc_dia), "suc_dia reset to OFF after departure")
	assert_false(bool(pv_after.use_an_than), "an_than reset to OFF after departure")
