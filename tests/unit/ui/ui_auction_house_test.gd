extends DaoTestSuite
## AuctionHouse Skip-to-Starred deferred cancellation state machine tests (src/ui/windows/auction_house.gd).
## Verifies one-pass-per-unstarred-lot cadence, clean stop at starred lots, and zero stale deferred emissions
## across stop/restart, ask_leave, unstar/star toggles, auction view replacement, double-start, and step refusal.


func _view_at_lot(lot_idx: int, auction_id: String = "auc_lac_ha_14") -> Dictionary:
	var v: Dictionary = AuctionHouse.sample_view("live", "plain")
	v["id"] = auction_id
	var lots: Array = Array(v.get("lots", []))
	for i in lots.size():
		if i < lot_idx and lots[i] is Dictionary:
			(lots[i] as Dictionary)["status"] = "sold"
	(v["live_state"] as Dictionary)["lot_idx"] = lot_idx
	return v


func _make_auction(v: Dictionary = {}, is_locked: bool = false) -> AuctionHouse:
	var ah: AuctionHouse = AuctionHouse.new()
	ah.reduced_motion = true
	mount_control(ah)
	var data: Dictionary = v if not v.is_empty() else _view_at_lot(0)
	ah.show_view(data, "", is_locked)
	return ah


static func _settled_ok(lot_id: String) -> Dictionary:
	return {
		"ok": true,
		"lot_settled": true,
		"settlement": {
			"lot_id": lot_id,
			"status": "sold",
			"winner_id": "npc_ly",
			"hammer": 6500,
		},
	}


func test_skip_to_starred_emits_one_pass_per_unstarred_lot_and_stops_at_starred() -> void:
	var ah: AuctionHouse = _make_auction(_view_at_lot(0))
	var actions: Array = []
	ah.action_requested.connect(func(action: String, args: Array): actions.append([action, args]))

	ah.toggle_star_lot("lot_3")
	ah.start_skip_to_starred()
	assert_true(ah._skipping_to_starred, "skip starts active when an upcoming lot is starred")
	await get_tree().process_frame
	assert_eq(actions, [["auction_pass", ["auc_lac_ha_14"]]], "lot 1 emits exactly one auction_pass")

	# Another idle frame while pass is in-flight must not emit a duplicate pass.
	await get_tree().process_frame
	assert_eq(actions.size(), 1, "no duplicate pass emitted while lot 1 pass is awaiting result")

	# Lot 1 settles -> view updates to lot 2 (unstarred) -> deferred advance -> exactly one pass for lot 2.
	ah.show_view(_view_at_lot(1), "", false)
	ah.on_step_result("auction_pass", _settled_ok("lot_1"))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(actions.size(), 2, "lot 2 emits exactly one additional auction_pass")
	assert_eq(actions[1], ["auction_pass", ["auc_lac_ha_14"]], "lot 2 pass targets active auction id")

	# Lot 2 settles -> view updates to lot 3 (starred) -> skip halts cleanly with zero further passes.
	ah.show_view(_view_at_lot(2), "", false)
	ah.on_step_result("auction_pass", _settled_ok("lot_2"))
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(actions.size(), 2, "arriving at starred lot 3 emits zero additional passes")
	assert_false(ah._skipping_to_starred, "skipping flag clears cleanly upon reaching starred lot")
	assert_false(ah._skip_step_queued, "queued step flag clears cleanly upon reaching starred lot")
	assert_eq(ah.phase(), "bidding", "auction remains in bidding phase on starred lot")


func test_stop_skip_to_starred_cancels_queued_deferred_pass_and_restart_emits_once() -> void:
	var ah: AuctionHouse = _make_auction(_view_at_lot(0))
	var actions: Array = []
	ah.action_requested.connect(func(action: String, args: Array): actions.append([action, args]))

	ah.toggle_star_lot("lot_3")
	ah.start_skip_to_starred()
	ah.stop_skip_to_starred()
	await get_tree().process_frame
	assert_eq(actions, [], "stopping before deferred flush cancels pending auction_pass")
	assert_false(ah._skipping_to_starred, "skipping cleared after stop")
	assert_false(ah._skip_step_queued, "step queue cleared after stop")

	# Stop and immediately restart on the same frame must invalidate the first deferred call.
	ah.start_skip_to_starred()
	ah.stop_skip_to_starred()
	ah.start_skip_to_starred()
	await get_tree().process_frame
	assert_eq(actions.size(), 1, "same-frame stop + restart emits strictly one pass (stale deferred suppressed)")
	assert_eq(actions[0], ["auction_pass", ["auc_lac_ha_14"]])


func test_ask_leave_cancels_queued_deferred_pass_and_deferred_lot_advance() -> void:
	var ah: AuctionHouse = _make_auction(_view_at_lot(0))
	var actions: Array = []
	ah.action_requested.connect(func(action: String, args: Array): actions.append([action, args]))

	ah.toggle_star_lot("lot_3")
	ah.start_skip_to_starred()
	assert_true(ah.ask_leave(), "ask_leave opens inline leave confirm while bidding")
	await get_tree().process_frame
	assert_eq(actions, [], "ask_leave cancels queued deferred auction_pass")
	assert_false(ah._skipping_to_starred, "ask_leave clears skipping flag")
	assert_true(ah.is_leave_confirm_open(), "leave confirmation stays open")

	# Dismiss leave confirm, emit one pass, then open leave confirm while lot_settled deferred advance is queued.
	assert_true(ah.cancel_inline(), "cancel_inline closes leave confirm")
	ah.start_skip_to_starred()
	await get_tree().process_frame
	assert_eq(actions.size(), 1, "restarted skip emits one pass for lot 1")
	ah.show_view(_view_at_lot(1), "", false)
	ah.on_step_result("auction_pass", _settled_ok("lot_1"))
	assert_eq(ah.phase(), "lot_settled", "entered lot_settled phase")
	assert_true(ah.ask_leave(), "ask_leave during lot_settled cancels deferred auto-advance")
	await get_tree().process_frame
	await get_tree().process_frame
	assert_eq(ah.phase(), "lot_settled", "stale deferred advance_after_lot_settled was suppressed")
	assert_eq(actions.size(), 1, "no further pass emitted after leaving during lot_settled")


func test_unstarring_upcoming_or_starring_current_lot_cancels_queued_deferred_pass() -> void:
	var ah: AuctionHouse = _make_auction(_view_at_lot(0))
	var actions: Array = []
	ah.action_requested.connect(func(action: String, args: Array): actions.append([action, args]))

	# Unstarring the only upcoming starred lot cancels the queued pass.
	ah.toggle_star_lot("lot_3")
	ah.start_skip_to_starred()
	ah.toggle_star_lot("lot_3")
	await get_tree().process_frame
	assert_eq(actions, [], "unstarring last upcoming lot cancels queued deferred pass")
	assert_false(ah._skipping_to_starred, "skipping cleared when no upcoming starred lots remain")

	# Starring the currently active lot also cancels a queued pass.
	ah.toggle_star_lot("lot_3")
	ah.start_skip_to_starred()
	ah.toggle_star_lot("lot_1")
	await get_tree().process_frame
	assert_eq(actions, [], "starring current active lot cancels queued deferred pass")
	assert_false(ah._skipping_to_starred, "skipping cleared when active lot becomes starred")


func test_replacing_auction_view_cancels_queued_deferred_pass() -> void:
	var ah: AuctionHouse = _make_auction(_view_at_lot(0, "auc_alpha"))
	var actions: Array = []
	ah.action_requested.connect(func(action: String, args: Array): actions.append([action, args]))

	# Replacing with a different auction id cancels any queued deferred pass.
	ah.toggle_star_lot("lot_3")
	ah.start_skip_to_starred()
	ah.show_view(_view_at_lot(0, "auc_beta"), "", false)
	await get_tree().process_frame
	assert_eq(actions, [], "switching to a different auction id suppresses queued deferred pass")
	assert_eq(ah.auction_id(), "auc_beta", "active auction id updated to replacement view")
	assert_false(ah._skipping_to_starred, "skipping reset on auction view replacement")
	assert_false(ah.is_lot_starred("lot_3"), "stars from previous auction cleared on replacement")

	# Same auction id advancing directly onto the starred lot before deferred fires must not pass on the starred lot.
	ah.toggle_star_lot("lot_3")
	ah.start_skip_to_starred()
	ah.show_view(_view_at_lot(2, "auc_beta"), "", false)
	await get_tree().process_frame
	assert_eq(actions, [], "updating view onto starred lot suppresses stale queued pass")
	assert_false(ah._skipping_to_starred, "skipping clears when deferred check sees starred active lot")


func test_starting_skip_twice_never_emits_duplicate_deferred_pass() -> void:
	var ah: AuctionHouse = _make_auction(_view_at_lot(0))
	var actions: Array = []
	ah.action_requested.connect(func(action: String, args: Array): actions.append([action, args]))

	ah.toggle_star_lot("lot_3")
	ah.start_skip_to_starred()
	ah.start_skip_to_starred()
	await get_tree().process_frame
	assert_eq(actions, [["auction_pass", ["auc_lac_ha_14"]]], "calling start_skip_to_starred twice emits one pass")

	# Calling again while the first pass is still in-flight (awaiting on_step_result) also stays idempotent.
	ah.start_skip_to_starred()
	await get_tree().process_frame
	assert_eq(actions.size(), 1, "re-entering start_skip_to_starred while in-flight emits zero extra passes")


func test_step_refusal_stops_skip_cleanly_and_surfaces_alert_banner() -> void:
	var ah: AuctionHouse = _make_auction(_view_at_lot(0))
	var actions: Array = []
	ah.action_requested.connect(func(action: String, args: Array): actions.append([action, args]))

	ah.toggle_star_lot("lot_3")
	ah.start_skip_to_starred()
	await get_tree().process_frame
	assert_eq(actions.size(), 1, "initial pass emitted before refusal")

	ah.on_step_result("auction_pass", {"ok": false, "message": "Lot state changed"})
	assert_false(ah._skipping_to_starred, "refused step clears _skipping_to_starred")
	assert_false(ah._skip_step_queued, "refused step clears _skip_step_queued")
	assert_eq(ah.banner_text(), "Lot state changed", "refusal message surfaces in banner")
	assert_true(ah._banner_is_alert, "refusal banner marks alert styling")
	await get_tree().process_frame
	assert_eq(actions.size(), 1, "zero further passes emitted after step refusal")
