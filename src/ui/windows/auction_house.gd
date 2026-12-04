class_name AuctionHouse
extends GameWindow
## Periodic Auction House Full-Screen Bidding Floor (FullScreenHost, Z1 top bar preserved, zero real-time timers;
## design/ux/market-window.md Wireframes E/E2/E3, AC-UX-MK-11, AC-MK-11c, story m1-mk-010).
##
## Architectural contracts:
## - ADR-0005: Every tooltip registers via TooltipLayer.set_tip() (zero built-in tooltips); rival bidders are
##   strictly tooltip-only (hover / Q / F2 / click-to-lock, NEVER navigating to Z6).
## - ADR-0006: Pure presentation view built strictly from GameQuery.auction_view deep copies; zero WorldDB/session/RNG reads.
## - ADR-0010: AccessKit live regions use AccessibilityServer.AccessibilityLiveMode; IME-safe Custom Bid SpinBox.
## - ADR-0013: Structured Breakdown.to_dict().steps via HudReadouts.format_breakdown_steps() only.
## - Art Bible §4: Strictly <= 1 primary gold CommitButton per active view; #6E4600 amber on parchment;
##   zero Cinnabar #84191B on buttons or dark wood; >= 16 px panel text/badges; >= 32x32 layout px hit targets.
## - Zero real-time timers: turn-stepped English bidding only.

## Emitted in response to FullScreenHost.request_back() -> ask_leave(), or on [Finish Auction] when concluded.
signal leave_decided(go: bool)
## Emitted when phase/lot changes so FullScreenHost refreshes its header title.
signal title_changed
## Emitted when the player toggles a presentation setting (e.g. spirit_stone_format).
signal setting_changed(key: String, value: Variant)

const AMBER_PAPER := Color("#6E4600")
const ROSEWOOD_BG := Color("#2A1A12")
const ROSEWOOD_HOVER := Color("#3B251A")
const ROSEWOOD_ACTIVE := Color("#3D2516")
const ROSEWOOD_DARK := Color("#1B120C")
const ROW_PAPER := Color("#E5D7B4")
const ROW_PAPER_SEL := Color("#EFE2BE")
const ROW_PAPER_DIS := Color("#D8C9A6")
const MANUAL_RESALE_WARN := "Market-bought manual (max 0.55× resale)"
const FIRST_USE_HINT := "Middle-click or rest to pin; hover highlighted terms"

## ui_windows.json config (rarity_words, etc.).
var cfg: Dictionary = {}
## Reduced motion flag propagated from PlayerSettings.
var reduced_motion: bool = false
## Colourblind flag propagated from PlayerSettings.
var colourblind: bool = false

var _auction_id: String = ""
var _stone_fmt: String = "plain"
var _phase: String = "bidding"         # "bidding" | "lot_settled" | "concluded"
var _banner_text: String = ""
var _banner_is_alert: bool = false
var _pending_settlement: Dictionary = {}
var _settled_lot_meta: Dictionary = {}
var _settled_lot_number: int = 1
var _log_expanded: bool = true
var _leave_confirm_open: bool = false
var _leaving_pending: bool = false
var _inspect_mode: bool = false
var _custom_bid_amt: int = 0
var _announce := Label.new()
var _custom_bid_spin: SpinBox = null
var _first_focus_ctl: Control = null
var _first_inspect_ctl: Control = null
var _bidder_rows: Array[PanelContainer] = []


func _init() -> void:
	super._init()
	_announce.name = "AuctionLiveRegion"
	_announce.visible = true
	_announce.modulate.a = 0.0
	_announce.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_announce.focus_mode = Control.FOCUS_NONE
	_announce.custom_minimum_size = Vector2(1.0, 1.0)
	_announce.size = Vector2(1.0, 1.0)
	_announce.position = Vector2(-10000.0, -10000.0)
	_announce.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_a11y_host.add_child(_announce)


## Window kind identifier for FullScreenHost routing (`"auction"`).
func kind() -> String:
	return "auction"


## Preferred parchment column width in layout pixels (`1200`).
func column_width() -> int:
	return 1200


## Requests hiding the bottom action bar when empty.
func hide_empty_bar() -> bool:
	return true


## Localized title showing venue, place name, and settled or active lot progress.
func window_title(v: Dictionary) -> String:
	var pname: String = str(v.get("place_name", _t("ui.auction.auction_house"))).to_upper()
	var venue: String = _t("ui.auction.great_seat_auction") if bool(v.get("is_great_seat", false)) else _t("ui.auction.trade_city_auction")
	var lots: Array = Array(v.get("lots", []))
	var total_n: int = maxi(1, lots.size())
	if _phase == "concluded" or str(v.get("status", "")) == "settled":
		return "%s — %s (%d/%d)" % [pname, _t("ui.auction.auction_concluded"), total_n, total_n]
	if _phase == "lot_settled":
		return "%s — %s · %s %d/%d" % [pname, venue, _t("ui.auction.lot_settled"), _settled_lot_number, total_n]
	var ls: Dictionary = Dictionary(v.get("live_state", {}))
	var idx: int = clampi(int(ls.get("lot_idx", 0)) + 1, 1, total_n)
	return "%s — %s · %s %d/%d" % [pname, venue, _t("ui.auction.lot"), idx, total_n]


## Active auction id.
func auction_id() -> String:
	return _auction_id


## Active UI phase ("bidding" | "lot_settled" | "concluded").
func phase() -> String:
	return _phase


## True when the leave confirmation dialog is currently displayed.
func is_leave_confirm_open() -> bool:
	return _leave_confirm_open


## True when gamepad R3 Inspect Mode is active.
func is_inspect_mode() -> bool:
	return _inspect_mode


## Current live assertive banner text.
func banner_text() -> String:
	return _banner_text


## Current Spirit Stone display format ("plain" | "graded").
func stone_format() -> String:
	return _stone_fmt


## Updates display format ("plain" | "graded") from PlayerSettings without emitting setting_changed.
func apply_stone_format(mode: String) -> void:
	var norm: String = "graded" if mode == "graded" else "plain"
	if _stone_fmt == norm:
		return
	_stone_fmt = norm
	if not view.is_empty():
		view["spirit_stone_format"] = _stone_fmt
		_rebuild()


## Toggles R3 Inspect Mode so gamepad users can step through every lot stat, escrow stop, and rival bidder tooltip.
func toggle_inspect_mode() -> void:
	_inspect_mode = not _inspect_mode
	_rebuild()
	if _inspect_mode and _first_inspect_ctl != null and is_instance_valid(_first_inspect_ctl):
		focus_later(_first_inspect_ctl)


## Computes minimum English bid step: max(10, ceil(0.05 * bid)).
static func bid_step(bid: int) -> int:
	return maxi(10, int(ceil(0.05 * float(maxi(0, bid)) - 1e-9)))


## True strictly when All-In Bid is eligible (market.md Formula F8, AC-UX-MK-11):
## leader exists, leader != player, and current_bid < spendable < current_bid + step.
static func is_all_in_eligible(leader_id: String, player_id: String, current_bid: int, spendable: int) -> bool:
	if leader_id == "" or leader_id == player_id:
		return false
	var step_v: int = bid_step(current_bid)
	return current_bid < spendable and spendable < current_bid + step_v


## True while a text or numeric field has focus or Vietnamese IME composition is active (ADR-0010).
static func is_text_input_active(owner_ctl: Control) -> bool:
	return InputGuards.is_control_text_input(owner_ctl)


## Refreshes localized auction labels, tabs, and lot readouts in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		_rebuild()
	else:
		super.refresh_locale()


## Consumes the result of a turn-stepped auction_bid / auction_pass action from MapScreen.
## Enters Lot Settled (A3s) on lot_settled, or updates assertive Outbid banner on rival raise.
func on_step_result(_action: String, result: Dictionary) -> void:
	_leave_confirm_open = false
	_leaving_pending = false
	if not bool(result.get("ok", false)):
		var err_s: String = str(result.get("message", _t("ui.auction.bid_refused")))
		_banner_text = err_s
		_banner_is_alert = true
		_announce_assertive(err_s)
		_rebuild()
		return
	if bool(result.get("lot_settled", false)):
		var st: Dictionary = Dictionary(result.get("settlement", {})).duplicate(true)
		_pending_settlement = st
		var lot_id: String = str(st.get("lot_id", ""))
		_settled_lot_meta = _find_lot_by_id(lot_id)
		_settled_lot_number = _find_lot_number(lot_id)
		_phase = "lot_settled"
		var lname: String = str(_settled_lot_meta.get("name", lot_id))
		if str(st.get("status", "")) == "sold":
			var wid: String = str(st.get("winner_id", ""))
			var wname: String = _t("ui.fight.you") if wid == str(view.get("player_id", "")) else _resolve_bidder_name(wid)
			_banner_text = _t("ui.auction.hammer_lot_d_s_sold_to_s_for_s", {"p0": _settled_lot_number, "p1": lname, "p2": wname, "p3": HudReadouts.format_stones(int(st.get("hammer", 0)), _stone_fmt)})
		else:
			_banner_text = _t("ui.auction.hammer_lot_unsold_reserve_not_met", {"p0": _settled_lot_number, "p1": lname})
		_banner_is_alert = true
		_announce_assertive(_banner_text)
		_rebuild()
		title_changed.emit()
		return
	var npc_resp: Variant = result.get("npc_response", null)
	if npc_resp is Dictionary and not (npc_resp as Dictionary).is_empty():
		var nd: Dictionary = npc_resp as Dictionary
		var rname: String = str(nd.get("name", nd.get("npc_id", _t("ui.auction.rival"))))
		var cbid: int = int(result.get("current_bid", 0))
		var nstep: int = bid_step(cbid)
		_banner_text = _t("ui.auction.outbid_s_raised_to_s_s_min_step", {"p0": rname, "p1": HudReadouts.format_stones(cbid, _stone_fmt), "p2": HudReadouts.format_stones(nstep, _stone_fmt)})
		_banner_is_alert = true
		_announce_assertive(_banner_text)
	else:
		_banner_text = str(result.get("message", ""))
		_banner_is_alert = false
	_rebuild()
	title_changed.emit()


## Advances from Lot Settled (A3s) to the next pending lot or Auction Concluded (A3f).
func advance_after_lot_settled() -> void:
	_pending_settlement = {}
	_settled_lot_meta = {}
	_banner_text = ""
	_banner_is_alert = false
	if _has_pending_lots(view) and str(view.get("status", "")) == "open":
		_phase = "bidding"
	else:
		_phase = "concluded"
		_banner_text = _t("ui.auction.auction_concluded_review_final_settlement_su")
		_announce_assertive(_banner_text)
	_rebuild()
	title_changed.emit()


## FullScreenHost leave contract (AC-2, AC-UX-MK-11):
## Returns false when auction is concluded (immediate exit); returns true while active and opens
## inline Cancel-first Leave Confirmation -> auction_leave -> leave_decided(true).
func ask_leave() -> bool:
	if _phase == "concluded" or str(view.get("status", "")) != "open":
		return false
	_leave_confirm_open = true
	_announce_assertive(_t("ui.auction.confirm_leaving_the_auction_early_remaining"))
	_rebuild()
	return true


## Called by MapScreen when the off-thread auction_leave job finishes.
func complete_leave(ok: bool) -> void:
	_leaving_pending = false
	_leave_confirm_open = false
	if ok:
		_phase = "concluded"
		leave_decided.emit(true)
	else:
		_rebuild()
		leave_decided.emit(false)


## Clears cross-session auction phase, lot settlement, banner, leave-confirm, and bid state on Load / New Game.
func reset_session() -> void:
	_auction_id = ""
	_phase = "bidding"
	_banner_text = ""
	_banner_is_alert = false
	_pending_settlement.clear()
	_settled_lot_meta.clear()
	_settled_lot_number = 1
	_log_expanded = true
	_leave_confirm_open = false
	_leaving_pending = false
	_inspect_mode = false
	_custom_bid_amt = 0
	if is_instance_valid(_announce):
		_announce.text = ""
	_custom_bid_spin = null
	_first_focus_ctl = null
	_first_inspect_ctl = null
	_bidder_rows.clear()
	super.reset_session()


## Renders the auction hall from [param v], resetting leave state when switching auction ids.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	var next_id: String = str(v.get("id", ""))
	if next_id != _auction_id:
		_auction_id = next_id
		_leave_confirm_open = false
		_leaving_pending = false
		_inspect_mode = false
		_pending_settlement = {}
		_settled_lot_meta = {}
		_banner_text = str(v.get("banner_text", ""))
		_banner_is_alert = _banner_text != ""
		_phase = _resolve_initial_phase(v, section)
	else:
		if v.has("banner_text"):
			_banner_text = str(v.get("banner_text", ""))
			_banner_is_alert = _banner_text != ""
		if v.has("phase_override") and str(v.get("phase_override", "")) != "":
			_phase = str(v.get("phase_override", "bidding"))
		elif _phase != "lot_settled" and (str(v.get("status", "")) == "settled" or not _has_pending_lots(v)):
			_phase = "concluded"
	if v.has("spirit_stone_format"):
		_stone_fmt = "graded" if str(v.get("spirit_stone_format", "plain")) == "graded" else "plain"
	if v.get("settlement_override") is Dictionary and not (v.get("settlement_override") as Dictionary).is_empty():
		_pending_settlement = (v.get("settlement_override") as Dictionary).duplicate(true)
		var sid: String = str(_pending_settlement.get("lot_id", ""))
		_settled_lot_meta = _find_lot_by_id_in(v, sid)
		_settled_lot_number = _find_lot_number_in(v, sid)
		_phase = "lot_settled"
		if _banner_text == "":
			_banner_text = str(v.get("banner_text", _t("ui.auction.hammer_lot_settled")))
			_banner_is_alert = true
	super.show_view(v, "", is_locked)


func _resolve_initial_phase(v: Dictionary, section: String) -> String:
	if section in ["bidding", "lot_settled", "concluded"]:
		return section
	if str(v.get("phase_override", "")) in ["bidding", "lot_settled", "concluded"]:
		return str(v.get("phase_override", "bidding"))
	if str(v.get("status", "")) == "settled" or not _has_pending_lots(v):
		return "concluded"
	return "bidding"


## Returns the initial focus target on the auction screen.
func first_focus() -> Control:
	if _first_focus_ctl != null and is_instance_valid(_first_focus_ctl):
		return _first_focus_ctl
	return super.first_focus()


## 5-step Esc priority stack (market-window.md §3, AC-UX-MK-14):
## Step 1 (TooltipLayer) handled in MapScreen before FullScreenHost.escape().
## Step 2: Disarm Leave Confirmation (emitting leave_decided(false)).
## Step 3: Blur focused Custom Bid SpinBox (IME-safe) or exit R3 Inspect Mode.
## Step 4: Return false so FullScreenHost.escape() calls request_back() -> ask_leave().
func cancel_inline() -> bool:
	if _leave_confirm_open:
		_leave_confirm_open = false
		_rebuild()
		leave_decided.emit(false)
		return true
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if owner_ctl != null and _custom_bid_spin != null and (owner_ctl == _custom_bid_spin or _custom_bid_spin.is_ancestor_of(owner_ctl)):
		if InputGuards.is_ime_composing():
			return true
		owner_ctl.release_focus()
		return true
	if _inspect_mode:
		_inspect_mode = false
		_rebuild()
		return true
	return false


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)


func _build() -> void:
	var v: Dictionary = view
	_custom_bid_spin = null
	_first_focus_ctl = null
	_first_inspect_ctl = null
	_bidder_rows.clear()

	add_theme_constant_override(&"separation", 4 if compact else 6)
	header.add_theme_constant_override(&"separation", 4 if compact else 6)
	body.add_theme_constant_override(&"separation", 4 if compact else 6)

	# --- A2 Persistent Assertive Live Banner (zero auto-dismiss!) ---
	_build_banner(v)

	# --- Optional R3 Inspect Mode Banner ---
	if _inspect_mode:
		_add_notice_banner(header, "InspectModeBanner", _t("ui.auction.inspect_mode_active_r3_esc_to_exit_focus_lot"), AMBER_PAPER)

	# --- Optional Leave Confirmation Panel (Cancel-first, zero timeout) ---
	if _leave_confirm_open:
		_build_leave_confirm_panel(header, v)

	var ground_col: VBoxContainer = Illustrated.ground(body, 6 if compact else 8)
	if str(v.get("status", "")) == "cancelled":
		_add_notice_banner(ground_col, "CancelledAuctionBanner", _t("ui.auction.cancelled_holding_sect_fell_2_deposit_refund"), AMBER_PAPER)
		var done_b: Button = _make_action_btn(_t("ui.auction.finish_auction"), "FinishAuctionBtn", ground_col, "", true)
		done_b.pressed.connect(func(): leave_decided.emit(true))
		_first_focus_ctl = done_b
		return

	match _phase:
		"lot_settled":
			_build_lot_settled_view(v, ground_col)
		"concluded":
			_build_final_summary_view(v, ground_col)
		_:
			_build_live_bidding_view(v, ground_col)


func _build_banner(v: Dictionary) -> void:
	var txt: String = _banner_text
	if txt == "":
		if _phase == "concluded":
			txt = _t("ui.auction.auction_concluded_all_lots_settled_review_th")
		elif _phase == "bidding":
			var lot: Dictionary = _active_lot(v)
			if bool(lot.get("is_player_consignor", false)):
				txt = _t("ui.auction.your_consigned_lot_consignor_spectator_mode")
			else:
				txt = _t("ui.auction.turn_stepped_english_bidding_zero_timers_pla")
	var p := PanelContainer.new()
	p.name = "AuctionLiveBanner"
	var border_col: Color = AMBER_PAPER if _banner_is_alert else Illustrated.BRASS
	p.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#EFE2BE"), border_col, 2, 8.0, 3))
	header.add_child(p)
	var l := _paper_label(txt, 16, AMBER_PAPER if _banner_is_alert else Illustrated.INK)
	l.name = "AuctionLiveBannerText"
	l.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	p.add_child(l)


func _build_leave_confirm_panel(parent: Control, v: Dictionary) -> void:
	var p := PanelContainer.new()
	p.name = "LeaveConfirmPanel"
	p.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#EFE2BE"), AMBER_PAPER, 2, 8.0, 3))
	parent.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 5)
	p.add_child(col)
	var hdr := _paper_label(_t("ui.auction.leave_auction_early"), 16, AMBER_PAPER)
	hdr.theme_type_variation = &"RowLabel"
	col.add_child(hdr)
	col.add_child(_paper_label(
		_t("ui.auction.leaving_before_the_final_lot_settles_will_im", {"p0": str(v.get("place_name", ""))}),
		16,
		Illustrated.INK
	))
	var brow := HFlowContainer.new()
	brow.add_theme_constant_override(&"h_separation", 8)
	brow.add_theme_constant_override(&"v_separation", 4)
	col.add_child(brow)

	# Visual left-to-right matches Tab order: [Cancel] left & initially focused, [Leave & Auto-Resolve] right
	var cancel_b := Button.new()
	cancel_b.name = "LeaveCancelBtn"
	cancel_b.text = _t("ui.auction.cancel_stay_on_floor")
	cancel_b.custom_minimum_size = Vector2(140, 36)
	cancel_b.add_theme_font_size_override(&"font_size", 16)
	_style_wood_button(cancel_b, false)
	cancel_b.disabled = _leaving_pending
	cancel_b.pressed.connect(func():
		_leave_confirm_open = false
		_rebuild()
		leave_decided.emit(false))
	brow.add_child(cancel_b)

	var confirm_b := Button.new()
	confirm_b.name = "LeaveConfirmBtn"
	confirm_b.text = _t("ui.auction.leaving") if _leaving_pending else _t("ui.auction.leave_auto_resolve_remaining_lots")
	confirm_b.theme_type_variation = &"CommitButton"
	_style_gold_button(confirm_b)
	confirm_b.custom_minimum_size = Vector2(180, 36)
	confirm_b.add_theme_font_size_override(&"font_size", 16)
	confirm_b.disabled = _leaving_pending or locked
	confirm_b.pressed.connect(func():
		_leaving_pending = true
		_rebuild()
		action_requested.emit("auction_leave", [_auction_id]))
	brow.add_child(confirm_b)
	_first_focus_ctl = cancel_b
	focus_later(cancel_b)


# --- Wireframe E: Live Turn-Stepped Bidding Floor (A3, A4, A5, A6) ---------------

func _build_live_bidding_view(v: Dictionary, ground_col: VBoxContainer) -> void:
	var lot: Dictionary = _active_lot(v)
	var ls: Dictionary = Dictionary(v.get("live_state", {}))
	if lot.is_empty():
		_phase = "concluded"
		_build_final_summary_view(v, ground_col)
		return

	var player_id: String = str(v.get("player_id", ""))
	var is_consignor: bool = bool(lot.get("is_player_consignor", false)) or bool(ls.get("is_consignor_spectator", false))
	var leader_id: String = str(ls.get("leader_id", ""))
	var current_bid: int = int(ls.get("current_bid", 0))
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var step_v: int = bid_step(current_bid) if leader_id != "" else 0
	var next_min: int = reserve if leader_id == "" else (current_bid + step_v)
	var spendable: int = maxi(0, int(v.get("player_stones", 0)))
	var locked_escrow: int = _compute_locked_escrow(v)

	# Top 50/50 split: A3 Current Lot Card (left) + A4 Rival Bidders (right)
	var top_cols := HBoxContainer.new()
	top_cols.name = "LiveFloorColumns"
	top_cols.add_theme_constant_override(&"separation", 8 if compact else 10)
	ground_col.add_child(top_cols)

	# --- A3 Current Lot Card ---
	var lot_in: VBoxContainer = Illustrated.inset(top_cols, _t("ui.auction.current_lot_of", {"p0": int(ls.get("lot_idx", 0)) + 1, "p1": maxi(1, Array(v.get("lots", [])).size())}))
	lot_in.get_parent().name = "CurrentLotCard"
	lot_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lot_in.add_theme_constant_override(&"separation", 5)

	var lot_hdr := HBoxContainer.new()
	lot_hdr.add_theme_constant_override(&"separation", 10)
	lot_in.add_child(lot_hdr)
	var icon_px: int = 72 if compact else 96
	var icon_box: PanelContainer = _make_item_icon(str(lot.get("icon", "")), int(lot.get("rarity", 1)), icon_px)
	icon_box.name = "LotItemIcon"
	lot_hdr.add_child(icon_box)

	var lot_meta := VBoxContainer.new()
	lot_meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lot_meta.add_theme_constant_override(&"separation", 3)
	lot_hdr.add_child(lot_meta)

	var rarity: int = int(lot.get("rarity", 1))
	var rword: String = _rarity_word(rarity)
	var lname := _paper_label(str(lot.get("name", lot.get("item_id", ""))), 18 if compact else 20, _rarity_colour(rarity, "paper"))
	lname.name = "LotItemName"
	lot_meta.add_child(lname)

	var sub_s: String = "%s · %s · T%d" % [rword, str(lot.get("kind", "")).replace("_", " ").capitalize(), int(lot.get("tier", 0))]
	lot_meta.add_child(_paper_label(sub_s, 16, Illustrated.GILT))

	var src_s: String = str(lot.get("source", "house"))
	var cons_text: String = _t("ui.auction.consignor_your_consigned_lot") if is_consignor else (
		_t("ui.auction.consignor_house_pavilion", {"p0": str(v.get("place_name", ""))}) if src_s == "house" else _t("ui.auction.consignor_regional_cultivator")
	)
	lot_meta.add_child(_paper_label(cons_text, 16, Illustrated.INK))

	var v_app: int = int(lot.get("v_appraised", 0))
	lot_in.add_child(_paper_label(_t("ui.auction.appraisal_v_appraised", {"p0": HudReadouts.format_stones(v_app, _stone_fmt)}), 16, Illustrated.INK))
	lot_in.add_child(_paper_label(_t("ui.auction.opening_reserve", {"p0": HudReadouts.format_stones(reserve, _stone_fmt)}), 16, Illustrated.INK))

	# Focusable structured Breakdown & Item Stats tooltip stop (with 0.55x manual pre-purchase warning!)
	var tip_stop := Label.new()
	tip_stop.name = "LotCardTipStop"
	tip_stop.text = _t("ui.auction.full_item_stats_appraisal_breakdown_hover_q")
	tip_stop.focus_mode = Control.FOCUS_ALL
	tip_stop.mouse_filter = Control.MOUSE_FILTER_STOP
	tip_stop.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_stop.add_theme_font_size_override(&"font_size", 16)
	tip_stop.add_theme_color_override(&"font_color", Illustrated.CINNABAR)   # Underlined cinnabar term on parchment ONLY
	var lot_bd: Dictionary = Dictionary(lot.get("breakdown", {
		"label": _t("ui.auction.lot_appraisal"),
		"total": float(v_app),
		"steps": [
			{"label": _t("ui.auction.appraised_value_v_appraised"), "op": "=", "value": float(v_app), "after": float(v_app)},
			{"label": _t("ui.auction.opening_reserve_2"), "op": "=", "value": float(reserve), "after": float(reserve)},
		],
	}))
	var lot_lines: Array[String] = HudReadouts.format_breakdown_steps(lot_bd, _stone_fmt, true)
	if str(lot.get("kind", "")) == "cong_phap":
		lot_lines.append(_t_dyn(MANUAL_RESALE_WARN))
	tip_stop.accessibility_name = "%s, %s, %s" % [str(lot.get("name", "")), rword, _t("ui.auction.item_stats_and_appraisal_breakdown")]
	tip_stop.set_meta(&"copy_text", "%s\n%s" % [str(lot.get("name", "")), "\n".join(lot_lines)])
	tip_stop.gui_input.connect(_on_copyable_gui_input.bind(tip_stop))
	TooltipLayer.set_tip(tip_stop, {
		"id": "auction_lot_" + str(lot.get("lot_id", "")),
		"title": "%s (%s)" % [str(lot.get("name", "")), rword],
		"fact": _t("ui.auction.v_appraised_reserve", {"p0": HudReadouts.format_stones_tooltip(v_app), "p1": HudReadouts.format_stones(reserve, _stone_fmt)}),
		"summary": str(lot.get("text", "")),
		"lines": lot_lines,
		"footer_hint": _t_dyn(FIRST_USE_HINT),
	})
	lot_in.add_child(tip_stop)
	_first_inspect_ctl = tip_stop

	if str(lot.get("kind", "")) == "cong_phap":
		lot_in.add_child(_paper_label("[!] " + _t_dyn(MANUAL_RESALE_WARN), 16, AMBER_PAPER))

	if is_consignor:
		_add_notice_banner(lot_in, "ConsignorSpectatorBanner", _t("ui.auction.consignor_spectator_self_bid_disabled_on_you"), AMBER_PAPER)

	# --- A4 Rival Bidders (Tooltip-Only, NEVER Z6!) ---
	var bidders: Array = Array(ls.get("bidders", []))
	var active_n: int = 0
	var passed_n: int = 0
	for raw_b in bidders:
		if raw_b is Dictionary:
			if bool((raw_b as Dictionary).get("passed", false)):
				passed_n += 1
			else:
				active_n += 1
	var bid_in: VBoxContainer = Illustrated.inset(top_cols, _t("ui.auction.rival_bidders_active_passed", {"p0": active_n, "p1": passed_n}))
	bid_in.get_parent().name = "RivalBiddersPane"
	bid_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bid_in.add_theme_constant_override(&"separation", 4)

	var hint_b := _paper_label(_t("ui.auction.hover_press_q_f2_or_click_a_rival_bidder_to"), 16, Illustrated.GILT)
	bid_in.add_child(hint_b)

	var b_scroll := ScrollContainer.new()
	b_scroll.name = "RivalBiddersScroll"
	b_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	b_scroll.custom_minimum_size = Vector2(0, 148 if compact else 186)
	b_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bid_in.add_child(b_scroll)

	var b_list := VBoxContainer.new()
	b_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b_list.add_theme_constant_override(&"separation", 4)
	b_scroll.add_child(b_list)

	if bidders.is_empty():
		b_list.add_child(_paper_label(_t("ui.auction.no_rival_finalists_entered_for_this_lot"), 16, Illustrated.INK))
	else:
		for raw_b in bidders:
			if raw_b is Dictionary:
				var bb: PanelContainer = _build_rival_bidder_row(b_list, raw_b as Dictionary, leader_id, current_bid)
				_bidder_rows.append(bb)

	# --- A5 Bidding & Escrow Console (Zero Real-Time Timers) ---
	var con_in: VBoxContainer = Illustrated.inset(ground_col, _t("ui.auction.bidding_escrow_console_turn_stepped_zero_tim"))
	con_in.get_parent().name = "BiddingConsole"
	con_in.add_theme_constant_override(&"separation", 5)

	var leader_disp: String = _t("ui.auction.none_opening") if leader_id == "" else (_t("ui.fight.you") if leader_id == player_id else _resolve_bidder_name(leader_id))
	var bid_status_row := HFlowContainer.new()
	bid_status_row.add_theme_constant_override(&"h_separation", 16)
	bid_status_row.add_theme_constant_override(&"v_separation", 2)
	con_in.add_child(bid_status_row)
	var cur_lbl := _inline_label(
		_t("ui.auction.current_bid_s_leader_s", {"p0": HudReadouts.format_stones(current_bid, _stone_fmt) if leader_id != "" else _t("ui.auction.label"), "p1": leader_disp}),
		16,
		Illustrated.INK
	)
	cur_lbl.name = "CurrentBidLabel"
	bid_status_row.add_child(cur_lbl)
	var next_lbl := _inline_label(
		(_t("ui.auction.opening_bid", {"p0": HudReadouts.format_stones(reserve, _stone_fmt)}))
		if leader_id == "" else
		(_t("ui.auction.next_min_bid_5_step", {"p0": HudReadouts.format_stones(next_min, _stone_fmt), "p1": HudReadouts.format_stones(step_v, _stone_fmt)})),
		16,
		Illustrated.GILT
	)
	next_lbl.name = "NextMinBidLabel"
	bid_status_row.add_child(next_lbl)

	# A5 Focusable Spendable / Locked Escrow Structured Breakdown Stop
	var escrow_stop := Label.new()
	escrow_stop.name = "SpendableEscrowRow"
	escrow_stop.focus_mode = Control.FOCUS_ALL
	escrow_stop.mouse_filter = Control.MOUSE_FILTER_STOP
	escrow_stop.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	escrow_stop.add_theme_font_size_override(&"font_size", 16)
	escrow_stop.add_theme_color_override(&"font_color", Illustrated.CINNABAR)   # Underlined cinnabar term on parchment ONLY
	var esc_suffix: String = (_t("ui.auction.locked_escrow_for_pending_consigned_lots_rel", {"p0": HudReadouts.format_stones(locked_escrow, _stone_fmt)})) if locked_escrow > 0 else _t("ui.auction.locked_escrow_0")
	escrow_stop.text = _t("ui.auction.spendable_purse_breakdown", {"p0": HudReadouts.format_stones(spendable, _stone_fmt), "p1": esc_suffix})
	var esc_bd: Dictionary = {
		"label": _t("ui.auction.spendable_purse_escrow"),
		"total": float(spendable),
		"steps": [
			{"label": _t("ui.auction.total_purse_incl_escrow"), "op": "=", "value": float(spendable + locked_escrow), "after": float(spendable + locked_escrow)},
			{"label": _t("ui.auction.locked_2_consignment_escrow"), "op": "+", "value": -float(locked_escrow), "after": float(spendable)},
		],
	}
	var esc_lines: Array[String] = HudReadouts.format_breakdown_steps(esc_bd, _stone_fmt, true)
	esc_lines.append(_t("ui.auction.exact_spendable", {"p0": HudReadouts.format_stones_tooltip(spendable)}))
	escrow_stop.accessibility_name = _t("ui.auction.spendable_purse_locked_escrow", {"p0": HudReadouts.format_stones_tooltip(spendable), "p1": HudReadouts.format_stones_tooltip(locked_escrow)})
	escrow_stop.set_meta(&"copy_text", "%s\n%s" % [escrow_stop.text, "\n".join(esc_lines)])
	escrow_stop.gui_input.connect(_on_copyable_gui_input.bind(escrow_stop))
	TooltipLayer.set_tip(escrow_stop, {
		"id": "auction_spendable_escrow",
		"title": _t("ui.auction.spendable_purse_locked_escrow_2"),
		"fact": HudReadouts.format_stones_tooltip(spendable),
		"summary": _t("ui.auction.consignment_listing_deposits_stay_escrowed_u"),
		"lines": esc_lines,
		"footer_hint": _t_dyn(FIRST_USE_HINT),
	})
	con_in.add_child(escrow_stop)

	# Bidding Controls Row (HFlowContainer wraps cleanly at 1280x720; strictly <= 1 gold CommitButton!)
	var btn_flow := HFlowContainer.new()
	btn_flow.name = "BiddingControlsRow"
	btn_flow.add_theme_constant_override(&"h_separation", 8)
	btn_flow.add_theme_constant_override(&"v_separation", 6)
	con_in.add_child(btn_flow)

	var can_afford_min: bool = spendable >= next_min
	var all_in_ok: bool = (not is_consignor) and is_all_in_eligible(leader_id, player_id, current_bid, spendable)
	var primary_assigned: bool = false

	if not is_consignor and leader_id == "":
		var open_why: String = _bid_disabled_reason(false, false, spendable, reserve, false)
		var use_gold: bool = open_why == "" and not _leave_confirm_open
		primary_assigned = use_gold
		var ob: Button = _make_action_btn(_t("ui.auction.opening_bid", {"p0": HudReadouts.format_stones(reserve, _stone_fmt)}), "OpeningBidBtn", btn_flow, open_why, use_gold)
		ob.pressed.connect(func(): action_requested.emit("auction_bid", [_auction_id, reserve]))
		if not _leave_confirm_open and open_why == "":
			_first_focus_ctl = ob
	elif not is_consignor:
		var min_why: String = _bid_disabled_reason(false, leader_id == player_id, spendable, next_min, false)
		var use_gold: bool = min_why == "" and not _leave_confirm_open
		primary_assigned = use_gold
		var mb: Button = _make_action_btn(_t("ui.auction.bid_min", {"p0": HudReadouts.format_stones(next_min, _stone_fmt), "p1": HudReadouts.format_stones(step_v, _stone_fmt)}), "BidMinBtn", btn_flow, min_why, use_gold)
		mb.pressed.connect(func(): action_requested.emit("auction_bid", [_auction_id, next_min]))
		if not _leave_confirm_open and min_why == "":
			_first_focus_ctl = mb

	# Custom Bid SpinBox + Place Custom Bid (secondary wood)
	var c_lbl := _inline_label(_t("ui.auction.custom"), 16, Illustrated.INK)
	c_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn_flow.add_child(c_lbl)

	var cspin := SpinBox.new()
	cspin.name = "CustomBidSpin"
	cspin.min_value = next_min
	cspin.max_value = maxi(next_min, spendable)
	cspin.step = maxi(1, step_v if step_v > 0 else 10)
	_custom_bid_amt = clampi(_custom_bid_amt if _custom_bid_amt >= next_min else next_min, next_min, maxi(next_min, spendable))
	cspin.value = _custom_bid_amt
	cspin.custom_minimum_size = Vector2(118, 34)
	cspin.editable = not (is_consignor or locked or not can_afford_min or leader_id == player_id)
	cspin.accessibility_name = _t("ui.auction.custom_bid_amount")
	var cle: LineEdit = cspin.get_line_edit()
	if cle != null:
		cle.add_theme_font_size_override(&"font_size", 16)
	cspin.value_changed.connect(func(val: float): _custom_bid_amt = int(roundf(val)))
	btn_flow.add_child(cspin)
	_custom_bid_spin = cspin

	var custom_why: String = _bid_disabled_reason(is_consignor, leader_id == player_id, spendable, next_min, false)
	var cb: Button = _make_action_btn(_t("ui.auction.place_custom_bid"), "CustomBidBtn", btn_flow, custom_why, false)
	cb.pressed.connect(func(): action_requested.emit("auction_bid", [_auction_id, maxi(next_min, int(roundf(cspin.value)))]))

	# All-In Bid (enabled STRICTLY when current_bid < spendable < current_bid + step)
	var all_in_why: String = ""
	if is_consignor:
		all_in_why = _t("ui.auction.self_bid_disabled_on_your_own_consigned_lot")
	elif locked:
		all_in_why = _t("ui.window.locked_event_waits")
	elif not all_in_ok:
		all_in_why = _t("ui.auction.all_in_bid_is_only_available_when_your_spend")
	var aib_text: String = (_t("ui.auction.all_in_bid", {"p0": HudReadouts.format_stones(spendable, _stone_fmt)})) if all_in_ok else _t("ui.auction.all_in_bid_2")
	var aib: Button = _make_action_btn(aib_text, "AllInBidBtn", btn_flow, all_in_why, false)
	aib.pressed.connect(func(): action_requested.emit("auction_bid", [_auction_id, spendable]))

	# Pass Lot / Watch & Advance Lot (primary gold ONLY if no bid button is primary gold!)
	var pass_why: String = _t("ui.window.locked_event_waits") if locked else ""
	var pass_lbl: String = _t("ui.auction.watch_advance_lot") if is_consignor else _t("ui.auction.pass_lot")
	var pass_gold: bool = (not primary_assigned) and pass_why == "" and not _leave_confirm_open
	var pb: Button = _make_action_btn(pass_lbl, "PassLotBtn", btn_flow, pass_why, pass_gold)
	pb.pressed.connect(func(): action_requested.emit("auction_pass", [_auction_id]))
	if _first_focus_ctl == null and not _leave_confirm_open and pass_why == "":
		_first_focus_ctl = pb

	# --- A6 Collapsible Newest-First Lot Bidding Log ---
	_build_bid_log(ground_col, Array(ls.get("log", [])), player_id)


func _build_rival_bidder_row(parent: Control, b_info: Dictionary, leader_id: String, current_bid: int) -> PanelContainer:
	var nid: String = str(b_info.get("npc_id", ""))
	var bname: String = str(b_info.get("name", nid))
	var passed: bool = bool(b_info.get("passed", false))
	var leading: bool = (nid != "" and nid == leader_id)
	var sect_sup: int = int(b_info.get("sect_support", 0))
	var att: int = int(b_info.get("attitude", 0))
	var realm_s: String = str(b_info.get("realm_label", b_info.get("sect_rank", "")))
	var sect_s: String = str(b_info.get("sect_name", ""))

	# Tooltip-only focusable PanelContainer (not a BaseButton -> left-click locks TooltipLayer directly, NEVER navigates to Z6!)
	var row := PanelContainer.new()
	row.name = "RivalBidder_" + nid
	row.custom_minimum_size = Vector2(0, 52)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.focus_mode = Control.FOCUS_ALL
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = ROW_PAPER_SEL if leading else (ROW_PAPER_DIS if passed else ROW_PAPER)
	sb.border_color = Color("#B58932") if leading else Illustrated.BRASS_DIM
	sb.set_border_width_all(2 if leading else 1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 5.0
	sb.content_margin_bottom = 5.0
	row.add_theme_stylebox_override(&"panel", sb)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override(&"separation", 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hbox)

	var ptex: Texture2D = PortraitPicker.texture_for(b_info.get("portrait", {}))
	var med: Control = Illustrated.medallion(ptex if ptex != null else PlaceholderArt.texture(), 38.0)
	med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(med)

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override(&"separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(col)

	var row1 := HFlowContainer.new()
	row1.add_theme_constant_override(&"h_separation", 6)
	row1.add_theme_constant_override(&"v_separation", 2)
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row1)

	# Bold relation-colored bidder name (distinguishing people from regular-weight items)
	var nl := _inline_label(bname, 16, _relation_colour(att))
	nl.theme_type_variation = &"RowLabel"
	nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	nl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row1.add_child(nl)

	var status_pill: String = (_t("ui.auction.leading", {"p0": HudReadouts.format_stones(current_bid, _stone_fmt)})) if leading else (_t("ui.auction.passed") if passed else _t("ui.map.active"))
	row1.add_child(_make_status_pill(status_pill))
	if sect_sup > 0:
		row1.add_child(_make_status_pill(_t("ui.auction.sect_backed")))

	var meta_parts: Array[String] = []
	if realm_s != "":
		meta_parts.append(realm_s)
	if sect_s != "":
		meta_parts.append(sect_s)
	elif str(b_info.get("sect_id", "")) == "":
		meta_parts.append(_t("ui.auction.loose_cultivator"))
	var sub_l := _paper_label(" · ".join(meta_parts), 16, Illustrated.GILT)
	sub_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sub_l)

	var tip_lines: Array[String] = []
	if realm_s != "":
		tip_lines.append(_t("ui.auction.standing", {"p0": realm_s}))
	if sect_s != "":
		tip_lines.append(_t("ui.auction.sect", {"p0": sect_s}))
	if sect_sup > 0:
		tip_lines.append(_t("ui.auction.backed_by_sect_treasury_surplus_at_this_grea"))
	tip_lines.append(_t("ui.auction.status", {"p0": status_pill}))
	tip_lines.append(_t("ui.auction.tooltip_only_inside_full_screen_auction_floo"))

	var tip_dict := {
		"id": "auction_bidder_" + nid,
		"title": bname,
		"fact": status_pill,
		"summary": " · ".join(meta_parts),
		"lines": tip_lines,
		"footer_hint": _t_dyn(FIRST_USE_HINT),
	}
	row.accessibility_name = "%s, %s, %s" % [bname, status_pill, " · ".join(meta_parts)]
	TooltipLayer.set_tip(row, tip_dict)
	parent.add_child(row)
	return row


func _build_bid_log(ground_col: VBoxContainer, raw_log: Array, player_id: String) -> void:
	var log_in: VBoxContainer = Illustrated.inset(ground_col, "")
	log_in.get_parent().name = "BidLogSection"
	log_in.add_theme_constant_override(&"separation", 4)

	var tog := Button.new()
	tog.name = "BidLogToggleBtn"
	tog.text = _t("ui.auction.lot_bidding_log", {"p0": raw_log.size(), "p1": "▾" if _log_expanded else "▸"})
	tog.custom_minimum_size = Vector2(180, 32)
	tog.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tog.add_theme_font_size_override(&"font_size", 16)
	_style_wood_button(tog, _log_expanded)
	tog.pressed.connect(func():
		_log_expanded = not _log_expanded
		_rebuild())
	log_in.add_child(tog)

	if not _log_expanded:
		return
	if raw_log.is_empty():
		log_in.add_child(_paper_label(_t("ui.auction.no_bids_placed_yet_on_this_lot"), 16, Illustrated.GILT))
		return
	var lscroll := ScrollContainer.new()
	lscroll.name = "BidLogScroll"
	lscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	lscroll.custom_minimum_size = Vector2(0, 72 if compact else 96)
	log_in.add_child(lscroll)
	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override(&"separation", 2)
	lscroll.add_child(lv)
	# Newest-first order
	for i in range(raw_log.size() - 1, -1, -1):
		var entry: Variant = raw_log[i]
		if not (entry is Dictionary):
			continue
		var ed: Dictionary = entry as Dictionary
		var bid_id: String = str(ed.get("bidder_id", ""))
		var who: String = _t("ui.fight.you") if bid_id == player_id else _resolve_bidder_name(bid_id)
		var amt: int = int(ed.get("amount", 0))
		var tag: String = _t("ui.auction.all_in") if bool(ed.get("all_in", false)) else (_t("ui.auction.opening") if i == 0 else "")
		lv.add_child(_paper_label("• %s %s %s%s" % [who, _t("ui.auction.bid"), HudReadouts.format_stones(amt, _stone_fmt), tag], 16, Illustrated.INK))


# --- Wireframe E2: Lot Settled Interstitial (A3s / A5s) --------------------------

func _build_lot_settled_view(v: Dictionary, ground_col: VBoxContainer) -> void:
	var st: Dictionary = _pending_settlement
	var lot_m: Dictionary = _settled_lot_meta
	var pname: String = str(v.get("place_name", ""))
	var player_id: String = str(v.get("player_id", ""))
	var sold: bool = str(st.get("status", "")) == "sold"
	var hammer: int = int(st.get("hammer", 0))
	var fee_eff: int = int(st.get("fee_eff", 0))
	var seller_net: int = int(st.get("seller_net", 0))
	var winner_id: String = str(st.get("winner_id", ""))
	var delivery: String = str(st.get("delivery", ""))
	var is_consignor: bool = bool(lot_m.get("is_player_consignor", false))
	var is_winner: bool = (winner_id != "" and winner_id == player_id)
	var listing_fee: int = int(lot_m.get("listing_fee", st.get("listing_fee", 0)))

	var card: VBoxContainer = Illustrated.inset(ground_col, _t("ui.auction.lot_settlement", {"p0": _settled_lot_number, "p1": str(lot_m.get("name", st.get("item_id", "")))}))
	card.get_parent().name = "LotSettledCard"
	card.add_theme_constant_override(&"separation", 6)

	var outcome_s: String = _t("ui.auction.unsold_reserve_not_met")
	if sold:
		outcome_s = _t("ui.auction.won_by_you") if is_winner else (_t("ui.auction.sold_to", {"p0": _resolve_bidder_name(winner_id)}))
	card.add_child(_paper_label(_t("ui.auction.outcome", {"p0": outcome_s}), 17, Illustrated.INK))
	card.add_child(_paper_label(_t("ui.auction.hammer_price", {"p0": (HudReadouts.format_stones(hammer, _stone_fmt) if sold else _t("ui.auction.label"))}), 16, Illustrated.INK))

	# Structured Breakdown tooltip on Effective Fee (fee_eff)
	var fee_lbl := Label.new()
	fee_lbl.name = "LotSettledFeeBreakdown"
	fee_lbl.focus_mode = Control.FOCUS_ALL
	fee_lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	fee_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fee_lbl.add_theme_font_size_override(&"font_size", 16)
	fee_lbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
	fee_lbl.text = _t("ui.auction.effective_house_fee_fee_eff_breakdown", {"p0": HudReadouts.format_stones(fee_eff, _stone_fmt)})
	var fee_bd: Dictionary = {
		"label": _t("ui.auction.auction_house_fee_fee_eff"),
		"total": float(fee_eff),
		"steps": [
			{"label": _t("ui.auction.hammer_price_2"), "op": "=", "value": float(hammer), "after": float(hammer)},
			{"label": _t("ui.auction.house_fee_rate_10"), "op": "x", "value": 0.10, "after": float(fee_eff)},
		],
	}
	TooltipLayer.set_tip(fee_lbl, {
		"id": "auction_fee_bd_" + str(st.get("lot_id", "")),
		"title": _t("ui.auction.effective_house_fee_fee_eff"),
		"fact": HudReadouts.format_stones_tooltip(fee_eff),
		"lines": HudReadouts.format_breakdown_steps(fee_bd, _stone_fmt, true),
	})
	card.add_child(fee_lbl)

	if is_consignor:
		card.add_child(_paper_label(_t("ui.auction.seller_net_payout", {"p0": HudReadouts.format_stones(seller_net, _stone_fmt)}), 16, Illustrated.INK))
		var esc_line: String = (
			_t("ui.auction.escrow_deposit_released_credited_toward_fee", {"p0": HudReadouts.format_stones(listing_fee, _stone_fmt)})
			if sold else
			_t("ui.auction.escrow_deposit_forfeited_unsold_item_returne", {"p0": HudReadouts.format_stones(listing_fee, _stone_fmt)})
		)
		card.add_child(_paper_label(esc_line, 16, AMBER_PAPER if not sold else Illustrated.INK))
	elif is_winner:
		card.add_child(_paper_label(_t("ui.auction.paid_from_purse", {"p0": HudReadouts.format_stones(hammer, _stone_fmt)}), 16, Illustrated.INK))

	if delivery == "claim_box":
		var cb_lbl := _paper_label(
			_t("ui.auction.cargo_full_routed_to_place_claim_box_safe_ne", {"p0": pname}),
			16,
			AMBER_PAPER
		)
		cb_lbl.name = "LotSettledClaimBoxNotice"
		card.add_child(cb_lbl)
	elif delivery == "inventory":
		card.add_child(_paper_label(_t("ui.auction.delivery_added_directly_to_your_inventory"), 16, Illustrated.INK))
	elif is_consignor and sold:
		card.add_child(_paper_label(_t("ui.auction.delivery_net_proceeds_credited_to_your_purse"), 16, Illustrated.INK))

	# A5s Single Primary Advance Button
	var more_pending: bool = _has_pending_lots(v) and str(v.get("status", "")) == "open"
	var total_n: int = maxi(1, Array(v.get("lots", [])).size())
	var next_idx: int = int(Dictionary(v.get("live_state", {})).get("lot_idx", _settled_lot_number)) + 1
	var adv_label: String = (_t("ui.auction.next_lot_of", {"p0": mini(next_idx, total_n), "p1": total_n})) if more_pending else _t("ui.auction.view_final_summary")
	var adv_name: String = "NextLotBtn" if more_pending else "ViewSummaryBtn"
	var adv_b: Button = _make_action_btn(adv_label, adv_name, card, "", not _leave_confirm_open)
	adv_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	adv_b.pressed.connect(advance_after_lot_settled)
	if not _leave_confirm_open:
		_first_focus_ctl = adv_b


# --- Wireframe E3: Auction Concluded — Final Settlement Summary (A3f / A5f) ------

func _build_final_summary_view(v: Dictionary, ground_col: VBoxContainer) -> void:
	var pname: String = str(v.get("place_name", ""))
	var player_id: String = str(v.get("player_id", ""))
	var lots: Array = Array(v.get("lots", []))
	var resolved: Array = Array(v.get("resolved_lots", []))
	var res_by_id: Dictionary = {}
	for raw_r in resolved:
		if raw_r is Dictionary:
			res_by_id[str((raw_r as Dictionary).get("lot_id", ""))] = raw_r

	var sum_in: VBoxContainer = Illustrated.inset(ground_col, _t("ui.auction.final_settlement_summary_lots", {"p0": lots.size()}))
	sum_in.get_parent().name = "FinalSummaryCard"
	sum_in.add_theme_constant_override(&"separation", 6)

	var s_scroll := ScrollContainer.new()
	s_scroll.name = "FinalSummaryScroll"
	s_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	s_scroll.custom_minimum_size = Vector2(0, 180 if compact else 240)
	s_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sum_in.add_child(s_scroll)

	var rows_v := VBoxContainer.new()
	rows_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows_v.add_theme_constant_override(&"separation", 5)
	s_scroll.add_child(rows_v)

	var total_spent: int = 0
	var total_net: int = 0
	var total_fees: int = 0
	var total_forfeited: int = 0
	var claim_box_cnt: int = 0

	for i in lots.size():
		if not (lots[i] is Dictionary):
			continue
		var lot: Dictionary = lots[i] as Dictionary
		var lid: String = str(lot.get("lot_id", ""))
		var res: Dictionary = Dictionary(res_by_id.get(lid, {}))
		var st_s: String = str(res.get("status", lot.get("status", "unsold")))
		var hammer: int = int(res.get("hammer", lot.get("hammer", 0)))
		var fee_eff: int = int(res.get("fee_eff", lot.get("fee_eff", 0)))
		var seller_net: int = int(res.get("seller_net", lot.get("seller_net", 0)))
		var winner_id: String = str(res.get("winner_id", lot.get("winner_id", "")))
		var delivery: String = str(res.get("delivery", lot.get("delivery", "")))
		var is_cons: bool = bool(lot.get("is_player_consignor", false))
		var is_win: bool = (winner_id != "" and winner_id == player_id)

		if is_win and st_s == "sold":
			total_spent += hammer
		if is_cons and st_s == "sold":
			total_net += seller_net
			total_fees += fee_eff
		elif is_cons and st_s == "unsold":
			total_forfeited += fee_eff
		if delivery == "claim_box" and (is_win or is_cons):
			claim_box_cnt += 1

		var row_p := PanelContainer.new()
		row_p.name = "SummaryLot_" + lid
		row_p.add_theme_stylebox_override(&"panel", Illustrated.box(ROW_PAPER, Illustrated.BRASS_DIM, 1, 6.0, 3))
		rows_v.add_child(row_p)
		var rc := VBoxContainer.new()
		rc.add_theme_constant_override(&"separation", 2)
		row_p.add_child(rc)

		var outcome_tag: String = _t("ui.auction.unsold")
		if st_s == "sold":
			outcome_tag = _t("ui.auction.won") if is_win else (_t("ui.auction.sold") if is_cons else _t("ui.auction.passed"))
		var line1 := "Lot %d · %s · %s · %s %s" % [
			i + 1,
			str(lot.get("name", lid)),
			outcome_tag,
			_t("ui.auction.hammer") if st_s == "sold" else _t("ui.auction.reserve"),
			HudReadouts.format_stones(hammer if st_s == "sold" else int(lot.get("reserve", 0)), _stone_fmt),
		]
		if is_cons and st_s == "sold":
			line1 += _t("ui.auction.fee_net", {"p0": HudReadouts.format_stones(fee_eff, _stone_fmt), "p1": HudReadouts.format_stones(seller_net, _stone_fmt)})
		elif st_s == "sold" and not is_win:
			line1 += _t("ui.auction.winner", {"p0": _resolve_bidder_name(winner_id)})
		rc.add_child(_paper_label(line1, 16, Illustrated.INK))

		if delivery == "claim_box" and (is_win or is_cons):
			rc.add_child(_paper_label(_t("ui.auction.routed_to_place_claim_box_safe_never_decays", {"p0": pname}), 16, AMBER_PAPER))
		elif is_cons and st_s == "unsold" and fee_eff > 0:
			rc.add_child(_paper_label(_t("ui.auction.escrow_deposit_forfeited_item_returned", {"p0": HudReadouts.format_stones(fee_eff, _stone_fmt), "p1": delivery}), 16, AMBER_PAPER))
		elif is_win and delivery == "inventory":
			rc.add_child(_paper_label(_t("ui.auction.delivered_to_inventory"), 16, Illustrated.GILT))

	# Aggregate Totals Bar
	var tot_lbl := _paper_label(
		_t("ui.auction.totals_spent_s_net_proceeds_s_fees_s_escrow", {"p0": HudReadouts.format_stones(total_spent, _stone_fmt), "p1": HudReadouts.format_stones(total_net, _stone_fmt), "p2": HudReadouts.format_stones(total_fees, _stone_fmt), "p3": HudReadouts.format_stones(total_forfeited, _stone_fmt)}),
		16,
		Illustrated.INK
	)
	tot_lbl.name = "FinalSummaryTotals"
	sum_in.add_child(tot_lbl)

	if claim_box_cnt > 0:
		var cb_tot := _paper_label(
			_t("ui.auction.claim_box_notice_lot_s_waiting_in_place_clai", {"p0": claim_box_cnt, "p1": pname}),
			16,
			AMBER_PAPER
		)
		cb_tot.name = "FinalSummaryClaimNotice"
		sum_in.add_child(cb_tot)

	# A5f Single Primary Finish Auction Button (immediate exit; ask_leave() == false)
	var fin_b: Button = _make_action_btn(_t("ui.auction.finish_auction"), "FinishAuctionBtn", sum_in, "", true)
	fin_b.size_flags_horizontal = Control.SIZE_SHRINK_END
	fin_b.pressed.connect(func(): leave_decided.emit(true))
	_first_focus_ctl = fin_b


# --- Helpers ---------------------------------------------------------------------

func _bid_disabled_reason(is_consignor: bool, is_leader: bool, spendable: int, min_needed: int, _is_all_in: bool) -> String:
	if is_consignor:
		return _t("ui.auction.self_bid_disabled_on_your_own_consigned_lot")
	if locked:
		return _t("ui.window.locked_event_waits")
	if is_leader:
		return _t("ui.auction.you_already_hold_the_highest_bid")
	if spendable < min_needed:
		return _t("ui.auction.need_spendable_spirit_stones", {"p0": HudReadouts.format_stones(min_needed, _stone_fmt)})
	return ""


func _active_lot(v: Dictionary) -> Dictionary:
	var lots: Array = Array(v.get("lots", []))
	var ls: Dictionary = Dictionary(v.get("live_state", {}))
	var idx: int = int(ls.get("lot_idx", 0))
	if idx >= 0 and idx < lots.size() and lots[idx] is Dictionary:
		return lots[idx] as Dictionary
	return {}


static func _has_pending_lots(v: Dictionary) -> bool:
	for raw_l in Array(v.get("lots", [])):
		if raw_l is Dictionary and str((raw_l as Dictionary).get("status", "pending")) == "pending":
			return true
	return false


func _find_lot_by_id(lot_id: String) -> Dictionary:
	return _find_lot_by_id_in(view, lot_id)


static func _find_lot_by_id_in(v: Dictionary, lot_id: String) -> Dictionary:
	for raw_l in Array(v.get("lots", [])):
		if raw_l is Dictionary and str((raw_l as Dictionary).get("lot_id", "")) == lot_id:
			return raw_l as Dictionary
	return {}


func _find_lot_number(lot_id: String) -> int:
	return _find_lot_number_in(view, lot_id)


static func _find_lot_number_in(v: Dictionary, lot_id: String) -> int:
	var lots: Array = Array(v.get("lots", []))
	for i in lots.size():
		if lots[i] is Dictionary and str((lots[i] as Dictionary).get("lot_id", "")) == lot_id:
			return i + 1
	return 1


func _compute_locked_escrow(v: Dictionary) -> int:
	if v.has("locked_escrow"):
		return maxi(0, int(v.get("locked_escrow", 0)))
	var total: int = 0
	for raw_l in Array(v.get("lots", [])):
		if raw_l is Dictionary:
			var ld: Dictionary = raw_l as Dictionary
			if bool(ld.get("is_player_consignor", false)) and str(ld.get("status", "pending")) == "pending":
				total += int(ld.get("reserved_listing_fee", 0))
	return total


func _resolve_bidder_name(uid: String) -> String:
	if uid == "":
		return _t("ui.auction.none")
	var names: Dictionary = Dictionary(view.get("bidder_names", {}))
	if names.has(uid):
		return str(names[uid])
	var ls: Dictionary = Dictionary(view.get("live_state", {}))
	for raw_b in Array(ls.get("bidders", [])):
		if raw_b is Dictionary and str((raw_b as Dictionary).get("npc_id", "")) == uid:
			return str((raw_b as Dictionary).get("name", uid))
	return uid


func _make_action_btn(text: String, node_name: String, parent: Control, reason: String, is_primary: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(96, 36)
	b.add_theme_font_size_override(&"font_size", 16)
	if is_primary:
		b.theme_type_variation = &"CommitButton"
		_style_gold_button(b)
	else:
		_style_wood_button(b, false)
	b.disabled = reason != ""
	b.accessibility_name = text + ((": " + reason) if reason != "" else "")
	var tip: Variant = {"id": "auc_btn_" + node_name, "title": text, "summary": reason} if reason != "" else null
	if tip != null:
		TooltipLayer.set_tip(b, tip)
	if locked and reason != "":
		var wrap := HBoxContainer.new()
		wrap.name = "LockedActionRow_" + node_name
		wrap.add_theme_constant_override(&"separation", 6)
		wrap.add_child(b)
		var badge: PanelContainer = lock_badge(tip)   # 16 px LockBadge
		wrap.add_child(badge)
		b.set_meta(&"lock_badge", badge)
		parent.add_child(wrap)
	else:
		parent.add_child(b)
	return b


func _on_copyable_gui_input(event: InputEvent, ctl: Control) -> void:
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.physical_keycode == KEY_C:
			DisplayServer.clipboard_set(str(ctl.get_meta(&"copy_text", "")))
			show_reply([_t("ui.auction.copied_to_clipboard")])
			ctl.accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventJoypadButton and event.is_pressed() and not event.is_echo():
		var jb := event as InputEventJoypadButton
		if jb.button_index == JOY_BUTTON_RIGHT_STICK:
			toggle_inspect_mode()
			get_viewport().set_input_as_handled()
			return
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		if is_text_input_active(owner_ctl):
			return
	super._unhandled_input(event)


func _announce_polite(msg: String) -> void:
	_announce.accessibility_live = AccessibilityServer.LIVE_POLITE
	_announce.text = msg


func _announce_assertive(msg: String) -> void:
	_announce.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_announce.text = msg


func _add_notice_banner(parent: Control, node_name: String, text: String, ink: Color) -> void:
	var p := PanelContainer.new()
	p.name = node_name
	p.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#EFE2BE"), ink, 2, 6.0, 3))
	parent.add_child(p)
	p.add_child(_paper_label(text, 16, ink))


static func _paper_label(text: String, px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override(&"font_size", px)
	l.add_theme_color_override(&"font_color", color)
	return l


static func _inline_label(text: String, px: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.add_theme_font_size_override(&"font_size", px)
	l.add_theme_color_override(&"font_color", color)
	return l


## Primary Antique Gold plaque style for auction commits (zero Cinnabar #84191B; >= 7:1 contrast).
static func _style_gold_button(b: Button) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#C99D44")
	sb.border_color = Color("#6E4E14")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 12.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	var hov := sb.duplicate() as StyleBoxFlat
	hov.bg_color = Color("#DCB25A")
	hov.border_color = Color("#8C651D")
	var prs := sb.duplicate() as StyleBoxFlat
	prs.bg_color = Color("#B58932")
	var dis := sb.duplicate() as StyleBoxFlat
	dis.bg_color = Color("#3D2E1E")
	dis.border_color = Illustrated.SEPIA
	b.add_theme_stylebox_override(&"normal", sb)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", prs)
	b.add_theme_stylebox_override(&"hover_pressed", prs)
	b.add_theme_stylebox_override(&"disabled", dis)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", ROSEWOOD_DARK)
	b.add_theme_color_override(&"font_hover_color", ROSEWOOD_DARK)
	b.add_theme_color_override(&"font_focus_color", ROSEWOOD_DARK)
	b.add_theme_color_override(&"font_pressed_color", ROSEWOOD_DARK)
	b.add_theme_color_override(&"font_disabled_color", Color("#B5A58A"))


static func _make_status_pill(text: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = ROSEWOOD_BG
	sb.border_color = Illustrated.BRASS
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 1.0
	sb.content_margin_bottom = 1.0
	p.add_theme_stylebox_override(&"panel", sb)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override(&"font_size", 16)
	l.add_theme_color_override(&"font_color", Illustrated.BONE)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	return p


static func _style_card_button(b: Button, selected: bool, disabled_look: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ROW_PAPER_SEL if selected else (ROW_PAPER_DIS if disabled_look else ROW_PAPER)
	sb.border_color = Color("#B58932") if selected else Illustrated.BRASS_DIM
	sb.set_border_width_all(2 if selected else 1)
	sb.set_corner_radius_all(3)
	var hov := sb.duplicate() as StyleBoxFlat
	hov.bg_color = ROW_PAPER_SEL
	hov.border_color = Color("#B58932")
	b.add_theme_stylebox_override(&"normal", sb)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", hov)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))


static func _style_wood_button(b: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = ROSEWOOD_ACTIVE if active else ROSEWOOD_BG
	sb.border_color = Illustrated.BRASS if active else Color(Illustrated.BRASS_DIM, 0.85)
	sb.set_border_width_all(2 if active else 1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 3.0
	sb.content_margin_bottom = 3.0
	var hov := sb.duplicate() as StyleBoxFlat
	hov.bg_color = ROSEWOOD_HOVER
	hov.border_color = Color("#E6C882")
	var dis := sb.duplicate() as StyleBoxFlat
	dis.bg_color = Color("#241710")
	dis.border_color = Illustrated.SEPIA
	b.add_theme_stylebox_override(&"normal", sb)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", hov)
	b.add_theme_stylebox_override(&"hover_pressed", hov)
	b.add_theme_stylebox_override(&"disabled", dis)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Color("#F6E2B3") if active else Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_color", Color("#FFF0CC"))
	b.add_theme_color_override(&"font_focus_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_pressed_color", Color("#F6E2B3"))
	b.add_theme_color_override(&"font_disabled_color", Color("#B5A58A"))


func _make_item_icon(icon_path: String, rarity: int, px: int) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(px, px)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_theme_stylebox_override(&"panel", Illustrated.box(ROSEWOOD_DARK, _rarity_colour(rarity, "wood"), 2, 2.0, 3))
	var tex: Texture2D = Illustrated.tex(icon_path)
	var pic := TextureRect.new()
	pic.texture = tex if tex != null else PlaceholderArt.texture()
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED if tex != null else TextureRect.STRETCH_TILE
	pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	return frame


func _rarity_colour(r: int, surface: String = "paper") -> Color:
	var st: Dictionary = LinkStyle.style_of("item", str(r), surface)
	return st.colour if st.colour is Color else (Illustrated.INK if surface == "paper" else Illustrated.BRASS)


func _rarity_word(r: int) -> String:
	return str(cfg.get("rarity_words", {"1": "Phàm", "2": "Hạ", "3": "Trung", "4": "Thượng", "5": "Cực", "6": "Thánh"}).get(str(r), "r%d" % r))


static func _relation_colour(att: int) -> Color:
	if att >= 10:
		return Color("#1E4E79")
	if att < 0:
		return Color("#84191B")
	return Illustrated.INK


## Deterministic rich AuctionHouse fixtures for screenshots & automated integration tests (AC-2, AC-3).
## Variants: "live", "all_in", "spectator", "lot_settled", "concluded".
static func sample_view(variant: String = "live", stone_format_mode: String = "plain") -> Dictionary:
	var lots: Array = [
		{
			"lot_id": "lot_1", "item_id": "it_sword_1", "name": "Huyền Kim Phi Kiếm", "kind": "artifact", "rarity": 5, "tier": 2,
			"source": "house", "consignor_id": "", "is_player_consignor": false, "v_appraised": 6960, "reserve": 6000,
			"listing_fee": 0, "reserved_listing_fee": 0, "status": "pending", "icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
			"text": "Unique Tier-2 Grade-4 metal flying sword from the Lạc Hà Pavilion House vault.",
		},
		{
			"lot_id": "lot_2", "item_id": "it_manual_2", "name": "Thái Ất Kiếm Quyết", "kind": "cong_phap", "rarity": 4, "tier": 2,
			"source": "player", "consignor_id": "player", "is_player_consignor": true, "v_appraised": 6960, "reserve": 6000,
			"listing_fee": 139, "reserved_listing_fee": 139, "status": "pending", "icon": "res://assets/icons/items/cong_phap_kim.png",
			"text": "Player-consigned sword cultivation manual (Consignor Spectator lot).",
		},
		{
			"lot_id": "lot_3", "item_id": "it_ring_3", "name": "Hàn Ngọc Trữ Vật Giới", "kind": "storage", "rarity": 4, "tier": 2,
			"source": "npc", "consignor_id": "npc_tran", "is_player_consignor": false, "v_appraised": 9900, "reserve": 8910,
			"listing_fee": 0, "reserved_listing_fee": 0, "status": "pending", "icon": "",   # Missing icon exercises PlaceholderArt!
			"text": "R4 storage ring (1,000 wt capacity) consigned by a Core Formation elder.",
		},
	]
	var bidders: Array = [
		{"npc_id": "npc_ly", "name": "Lý Thanh Phong", "realm_label": "Core Formation · Elder", "sect_id": "sect_sword", "sect_name": "Thanh Kiếm Tông", "sect_support": 2400, "attitude": 18, "passed": false, "portrait": {}},
		{"npc_id": "npc_tran", "name": "Trần Bạch Hạc", "realm_label": "Core Formation", "sect_id": "", "sect_name": "", "sect_support": 0, "attitude": 0, "passed": false, "portrait": {}},
		{"npc_id": "npc_mac", "name": "Mạc Vô Ngân", "realm_label": "Nascent Soul · Elder", "sect_id": "sect_ice", "sect_name": "Băng Tâm Các", "sect_support": 0, "attitude": -25, "passed": true, "portrait": {}},
		{"npc_id": "npc_to", "name": "Tô Minh", "realm_label": "Foundation · Rogue", "sect_id": "", "sect_name": "", "sect_support": 0, "attitude": 0, "passed": true, "portrait": {}},
	]
	var base := {
		"id": "auc_lac_ha_14",
		"place_id": "lac_ha_seat",
		"place_name": "Lạc Hà Tiên Thành",
		"place_kind": "great_seat",
		"is_great_seat": true,
		"status": "open",
		"player_id": "player",
		"player_stones": 12261,
		"locked_escrow": 139,
		"spirit_stone_format": stone_format_mode,
		"bidder_names": {"npc_ly": "Lý Thanh Phong", "npc_tran": "Trần Bạch Hạc", "npc_mac": "Mạc Vô Ngân", "npc_to": "Tô Minh"},
		"lots": lots,
		"live_state": {
			"active": true,
			"lot_idx": 0,
			"leader_id": "npc_ly",
			"current_bid": 6300,
			"player_passed": false,
			"is_consignor_spectator": false,
			"bidders": bidders,
			"log": [
				{"bidder_id": "player", "amount": 6000, "all_in": false},
				{"bidder_id": "npc_ly", "amount": 6300, "all_in": false},
			],
		},
		"resolved_lots": [],
		"banner_text": "Outbid! Lý Thanh Phong raised to 6,300 (+315 min step)",
	}
	match variant:
		"all_in":
			base["player_stones"] = 6450   # 6300 < 6450 < 6615 -> All-In strictly eligible!
		"spectator":
			base["live_state"]["lot_idx"] = 1
			base["live_state"]["leader_id"] = ""
			base["live_state"]["current_bid"] = 0
			base["live_state"]["is_consignor_spectator"] = true
			base["banner_text"] = ""
		"lot_settled":
			base["lots"][1]["status"] = "sold"
			base["lots"][1]["hammer"] = 7560
			base["lots"][1]["winner_id"] = "npc_ly"
			base["lots"][1]["delivery"] = "claim_box"
			base["live_state"]["lot_idx"] = 2
			base["phase_override"] = "lot_settled"
			base["banner_text"] = "Hammer! Lot 2 (Thái Ất Kiếm Quyết) Sold to Lý Thanh Phong for 7,560"
			base["settlement_override"] = {
				"lot_id": "lot_2", "item_id": "it_manual_2", "status": "sold", "hammer": 7560,
				"fee_eff": 756, "seller_net": 6804, "winner_id": "npc_ly", "delivery": "claim_box", "listing_fee": 139,
			}
		"concluded":
			base["status"] = "settled"
			base["phase_override"] = "concluded"
			base["banner_text"] = "Auction Concluded — Lạc Hà Đấu Giá Hội (3 of 3 lots settled)"
			base["lots"][0]["status"] = "sold"
			base["lots"][1]["status"] = "sold"
			base["lots"][2]["status"] = "sold"
			base["resolved_lots"] = [
				{"lot_id": "lot_1", "item_id": "it_sword_1", "status": "sold", "hammer": 8200, "fee_eff": 0, "seller_net": 0, "winner_id": "npc_mac", "delivery": "npc_inventory"},
				{"lot_id": "lot_2", "item_id": "it_manual_2", "status": "sold", "hammer": 7560, "fee_eff": 756, "seller_net": 6804, "winner_id": "npc_ly", "delivery": "npc_inventory"},
				{"lot_id": "lot_3", "item_id": "it_ring_3", "status": "sold", "hammer": 11000, "fee_eff": 0, "seller_net": 0, "winner_id": "player", "delivery": "claim_box"},
			]
	return base
