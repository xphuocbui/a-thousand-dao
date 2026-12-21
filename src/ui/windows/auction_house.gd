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
const ROSEWOOD_ACTIVE := Color("#3D2516")
const ICON_SOCKET_BG := Color("#362519")
const ICON_SOCKET_BG_HI := Color("#4A3525")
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
var _phase: String = "bidding"  # "bidding" | "lot_settled" | "concluded"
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
var _proxy_bid_amt: int = 0
var _announce := Label.new()
var _custom_bid_spin: SpinBox = null
var _proxy_bid_spin: SpinBox = null
var _first_focus_ctl: Control = null
var _first_inspect_ctl: Control = null
var _bidder_rows: Array[PanelContainer] = []
var _starred_lots: Dictionary = {}  # lot_id -> true (FP-75 Star / Watch lots)
var _skipping_to_starred: bool = false
var _skip_step_queued: bool = false
var _skip_gen: int = 0
var _lot_search_text: String = ""
var _lot_filter: String = "all"  # "all" | "starred"
var _lot_search_input: LineEdit = null
var _manifest_rows_box: VBoxContainer = null


func _init() -> void:
	super._init()
	_announce.name = "AuctionLiveRegion"
	_announce.visible = true
	_announce.modulate.a = 0.0
	_UI.ctl(_announce, {"mf": Control.MOUSE_FILTER_IGNORE, "fm": Control.FOCUS_NONE, "min": Vector2(1.0, 1.0)})
	_announce.size = Vector2(1.0, 1.0)
	_announce.position = Vector2(-10000.0, -10000.0)
	_announce.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_a11y_host.add_child(_announce)


func _exit_tree() -> void:
	_cancel_skip_to_starred()
	NonCombatVfxFx.cleanup_vfx_in(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and (not visible or (is_inside_tree() and not is_visible_in_tree())):
		_cancel_skip_to_starred()
		NonCombatVfxFx.cleanup_vfx_in(self)


## True when Reduced Motion is active via settings or OS accessibility preference.
func is_reduced_motion() -> bool:
	return _UI.is_reduced_motion(reduced_motion)


## Fires the gold-brass + cinnabar seal celebration burst when the player wins an auction lot.
func play_auction_win_vfx() -> Control:
	return NonCombatVfxFx.play_auction_win_burst(self, is_reduced_motion())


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
	var venue: String = (
		_t("ui.auction.great_seat_auction")
		if bool(v.get("is_great_seat", false))
		else _t("ui.auction.trade_city_auction")
	)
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
	_skip_step_queued = false
	_leave_confirm_open = false
	_leaving_pending = false
	if not bool(result.get("ok", false)):
		_cancel_skip_to_starred()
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
		var player_won_lot: bool = false
		if str(st.get("status", "")) == "sold":
			var wid: String = str(st.get("winner_id", ""))
			var pid: String = str(view.get("player_id", ""))
			player_won_lot = wid != "" and wid == pid
			var wname: String = (
				_t("ui.fight.you") if player_won_lot else _resolve_bidder_name(wid)
			)
			_banner_text = _t(
				"ui.auction.hammer_lot_d_s_sold_to_s_for_s",
				{
					"p0": _settled_lot_number,
					"p1": lname,
					"p2": wname,
					"p3": HudReadouts.format_stones(int(st.get("hammer", 0)), _stone_fmt)
				}
			)
		else:
			_banner_text = _t("ui.auction.hammer_lot_unsold_reserve_not_met", {"p0": _settled_lot_number, "p1": lname})
		_banner_is_alert = true
		_announce_assertive(_banner_text)
		_rebuild()
		if player_won_lot:
			play_auction_win_vfx()
		title_changed.emit()
		if _skipping_to_starred:
			_skip_gen += 1
			_deferred_advance_after_lot_settled.call_deferred(_skip_gen)
		return
	var npc_resp: Variant = result.get("npc_response", null)
	if npc_resp is Dictionary and not (npc_resp as Dictionary).is_empty():
		var nd: Dictionary = npc_resp as Dictionary
		var rnid: String = str(nd.get("npc_id", ""))
		var rname: String = (
			_resolve_bidder_name(rnid)
			if (_is_sealed_screen() and rnid != "")
			else str(nd.get("name", rnid if rnid != "" else _t("ui.auction.rival")))
		)
		var cbid: int = int(result.get("current_bid", 0))
		var nstep: int = bid_step(cbid)
		_banner_text = _t(
			"ui.auction.outbid_s_raised_to_s_s_min_step",
			{
				"p0": rname,
				"p1": HudReadouts.format_stones(cbid, _stone_fmt),
				"p2": HudReadouts.format_stones(nstep, _stone_fmt)
			}
		)
		if bool(nd.get("spite_bid", false)) or bool(result.get("spite_bid", false)):
			_banner_text = "%s — %s" % [
				_t_or("ui.auction.rival_spite_bid", "Rival Spite Bid!", "Đối thủ trả giá trả đũa!"),
				_banner_text,
			]
		_banner_is_alert = true
		_announce_assertive(_banner_text)
	else:
		_banner_text = str(result.get("message", ""))
		_banner_is_alert = false
	_rebuild()
	title_changed.emit()
	_maybe_step_skip_to_starred()


## Advances from Lot Settled (A3s) to the next pending lot or Auction Concluded (A3f).
func advance_after_lot_settled() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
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
	_maybe_step_skip_to_starred()


func _deferred_advance_after_lot_settled(gen: int) -> void:
	if gen != _skip_gen or not _skipping_to_starred or _phase != "lot_settled":
		return
	advance_after_lot_settled()


## True when lot [param lot_id] is starred/watched by the player (FP-75).
func is_lot_starred(lot_id: String) -> bool:
	return lot_id != "" and bool(_starred_lots.get(lot_id, false))


## Toggles the Star / Watch bookmark on auction lot [param lot_id] (FP-75).
func toggle_star_lot(lot_id: String) -> void:
	if lot_id == "":
		return
	if _starred_lots.has(lot_id):
		_starred_lots.erase(lot_id)
	else:
		_starred_lots[lot_id] = true
	if _skipping_to_starred and (is_current_lot_starred(view) or not has_upcoming_starred_lot(view)):
		_cancel_skip_to_starred()
	_rebuild()


## True when the currently active lot in [param v] is starred (FP-75).
func is_current_lot_starred(v: Dictionary = view) -> bool:
	var cur_lot: Dictionary = _active_lot(v)
	if cur_lot.is_empty():
		return false
	var cur_idx: int = int(Dictionary(v.get("live_state", {})).get("lot_idx", 0))
	return is_lot_starred(_lot_key(cur_lot, cur_idx))


func _cancel_skip_to_starred() -> void:
	_skip_gen += 1
	_skipping_to_starred = false
	_skip_step_queued = false


## True when any upcoming (strictly after current active lot) pending lot in [param v] is starred (FP-75).
func has_upcoming_starred_lot(v: Dictionary = view) -> bool:
	var lots: Array = Array(v.get("lots", []))
	var cur_idx: int = int(Dictionary(v.get("live_state", {})).get("lot_idx", 0))
	for i in range(cur_idx + 1, lots.size()):
		if not (lots[i] is Dictionary):
			continue
		var ld: Dictionary = lots[i] as Dictionary
		if str(ld.get("status", "pending")) != "pending":
			continue
		if is_lot_starred(_lot_key(ld, i)):
			return true
	return false


## Begins auto-passing unstarred lots until the next starred lot opens for bidding (FP-75).
func start_skip_to_starred() -> void:
	if (
		locked
		or _phase != "bidding"
		or _skipping_to_starred
		or _skip_step_queued
		or is_current_lot_starred(view)
		or not has_upcoming_starred_lot(view)
	):
		return
	_skipping_to_starred = true
	_rebuild()
	_maybe_step_skip_to_starred()


## Cancels an active Skip-to-Starred auto-pass sequence.
func stop_skip_to_starred() -> void:
	if not _skipping_to_starred and not _skip_step_queued:
		return
	_cancel_skip_to_starred()
	_rebuild()


static func _lot_key(lot: Dictionary, idx: int) -> String:
	var lid: String = str(lot.get("lot_id", lot.get("id", "")))
	if lid != "":
		return lid
	var iid: String = str(lot.get("item_id", ""))
	return iid if iid != "" else ("lot_%d" % (idx + 1))


func _maybe_step_skip_to_starred() -> void:
	if not _skipping_to_starred or _skip_step_queued:
		return
	if locked or _leave_confirm_open or _phase != "bidding" or str(view.get("status", "")) != "open":
		_cancel_skip_to_starred()
		return
	var cur_idx: int = int(Dictionary(view.get("live_state", {})).get("lot_idx", 0))
	var cur_lot: Dictionary = _active_lot(view)
	if cur_lot.is_empty():
		_cancel_skip_to_starred()
		return
	if is_lot_starred(_lot_key(cur_lot, cur_idx)):
		_cancel_skip_to_starred()
		_rebuild()
		return
	if not has_upcoming_starred_lot(view):
		_cancel_skip_to_starred()
		_rebuild()
		return
	_skip_gen += 1
	_skip_step_queued = true
	_emit_skip_pass.call_deferred(_skip_gen)


func _emit_skip_pass(gen: int = -1) -> void:
	if (gen >= 0 and gen != _skip_gen) or not _skipping_to_starred or not _skip_step_queued:
		if gen < 0 or gen == _skip_gen:
			_skip_step_queued = false
		return
	if (
		locked
		or _leave_confirm_open
		or _phase != "bidding"
		or str(view.get("status", "")) != "open"
		or _active_lot(view).is_empty()
		or is_current_lot_starred(view)
		or not has_upcoming_starred_lot(view)
	):
		_cancel_skip_to_starred()
		_rebuild()
		return
	_skip_gen += 1
	action_requested.emit("auction_pass", [_auction_id])


## FullScreenHost leave contract (AC-2, AC-UX-MK-11):
## Returns false when auction is concluded (immediate exit); returns true while active and opens
## inline Cancel-first Leave Confirmation -> auction_leave -> leave_decided(true).
func ask_leave() -> bool:
	if _phase == "concluded" or str(view.get("status", "")) != "open":
		return false
	_cancel_skip_to_starred()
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
	NonCombatVfxFx.cleanup_vfx_in(self)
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
	_proxy_bid_amt = 0
	if is_instance_valid(_announce):
		_announce.text = ""
	_custom_bid_spin = null
	_proxy_bid_spin = null
	_first_focus_ctl = null
	_first_inspect_ctl = null
	_bidder_rows.clear()
	_starred_lots.clear()
	_cancel_skip_to_starred()
	_lot_search_text = ""
	_lot_filter = "all"
	_lot_search_input = null
	_manifest_rows_box = null
	super.reset_session()


## Renders the auction hall from [param v], resetting leave state when switching auction ids.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	var next_id: String = str(v.get("id", ""))
	if next_id != _auction_id:
		NonCombatVfxFx.cleanup_vfx_in(self)
		_auction_id = next_id
		_starred_lots.clear()
		_cancel_skip_to_starred()
		_lot_search_text = ""
		_lot_filter = "all"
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
	if (
		owner_ctl != null
		and _custom_bid_spin != null
		and (owner_ctl == _custom_bid_spin or _custom_bid_spin.is_ancestor_of(owner_ctl))
	):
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
	_proxy_bid_spin = null
	_first_focus_ctl = null
	_first_inspect_ctl = null
	_lot_search_input = null
	_manifest_rows_box = null
	_bidder_rows.clear()
	add_theme_constant_override(&"separation", 3 if compact else 5)
	header.add_theme_constant_override(&"separation", 3 if compact else 5)
	body.add_theme_constant_override(&"separation", 4 if compact else 6)

	# --- A1 Compact Surface-Locked Header Meta Bar (R-1, R-6, R-7) ---
	_build_header_meta(v)

	# --- A2 Persistent Assertive Live Banner (zero auto-dismiss!) ---
	_build_banner(v)

	# --- Optional R3 Inspect Mode Banner ---
	if _inspect_mode:
		_add_notice_banner(
			header, "InspectModeBanner", _t("ui.auction.inspect_mode_active_r3_esc_to_exit_focus_lot"), AMBER_PAPER
		)

	# --- Optional Leave Confirmation Panel (Cancel-first, zero timeout) ---
	if _leave_confirm_open:
		_build_leave_confirm_panel(header, v)
	var ground_col: VBoxContainer = Illustrated.ground(body, 6 if compact else 8)
	if str(v.get("status", "")) == "cancelled":
		_add_notice_banner(
			ground_col,
			"CancelledAuctionBanner",
			_t("ui.auction.cancelled_holding_sect_fell_2_deposit_refund"),
			AMBER_PAPER
		)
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


func _build_header_meta(v: Dictionary) -> void:
	var meta_bar: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	meta_bar.name = "AuctionHeaderMetaBar"
	meta_bar.add_theme_constant_override(&"separation", 8 if compact else 12)
	meta_bar.custom_minimum_size = Vector2(0, 32)
	var spendable: int = maxi(0, int(v.get("player_stones", 0)))
	var locked_escrow: int = _compute_locked_escrow(v)
	var purse_box := _UI.hbox(meta_bar, 4, "AuctionMetaPurse")
	purse_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var lt_tex: Texture2D = UiSymbols.tex("lt", colourblind)
	if lt_tex != null:
		var lt_ic := _UI.tex_rect(
			purse_box, lt_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "AuctionMetaPurseIcon"
		)
		_UI.ctl(lt_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var purse_lbl := _inline_label(
		_t("ui.barter.your_purse", {"p0": HudReadouts.format_stones(spendable, _stone_fmt)}), 16, Illustrated.INK
	)
	purse_lbl.name = "AuctionMetaPurseLabel"
	_UI.apply_surface_ink(purse_lbl, &"paper", false)
	purse_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	purse_box.add_child(purse_lbl)
	if locked_escrow > 0:
		var esc_box := _UI.hbox(meta_bar, 4, "AuctionMetaEscrow")
		esc_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var lk_tex: Texture2D = UiSymbols.tex("badge_lock_brass", colourblind)
		if lk_tex != null:
			var lk_ic := _UI.tex_rect(
				esc_box, lk_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "AuctionMetaEscrowIcon"
			)
			_UI.ctl(lk_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		var esc_lbl := _inline_label(
			_format_locked_escrow_header(locked_escrow),
			16,
			Illustrated.GILT
		)
		esc_lbl.name = "AuctionMetaEscrowLabel"
		_UI.apply_surface_ink(esc_lbl, &"paper", true)
		esc_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		esc_box.add_child(esc_lbl)
	var specs: Array = Array(v.get("specialty_categories", []))
	var is_sealed: bool = _is_sealed_screen(v)
	if not specs.is_empty() or is_sealed:
		var spec_flow := _UI.hflow(meta_bar, 6, 2, "AuctionVenueMetaPills")
		spec_flow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for raw_sc in specs:
			var sc_k: String = str(raw_sc).strip_edges()
			if sc_k == "":
				continue
			var sc_lbl: String = _specialty_category_label(sc_k)
			var sp_pill: PanelContainer = _UI.pill(
				sc_lbl,
				ROSEWOOD_ACTIVE,
				Color("#E8C166"),
				Illustrated.BONE,
				16,
				6.0,
				1.0,
				&"",
				"SpecialtyPill_" + sc_k
			)
			TooltipLayer.set_tip(
				sp_pill,
				{
					"id": "auction_spec_" + sc_k,
					"title": _t_or("ui.auction.venue_specialty_title", "Venue Specialty: {cat}", "Chuyên mục hội trường: {cat}", {"cat": sc_lbl}),
					"summary": _t_or("ui.auction.venue_specialty_tip", "This auction house specializes in {cat}, attracting stronger lots and specialist bidders.", "Hội đấu giá này chuyên về {cat}, thu hút nhiều bảo vật và khách đấu giá chuyên môn hơn.", {"cat": sc_lbl}),
				}
			)
			spec_flow.add_child(sp_pill)
		if is_sealed:
			var scr_pill: PanelContainer = _UI.pill(
				_t_or("ui.auction.sealed_screen_badge", "Silk Screen · Anonymous", "Màn Lụa · Ẩn Danh"),
				Color("#2E1D38"),
				Color("#C9A25A"),
				Color("#F5E6FF"),
				16,
				6.0,
				1.0,
				&"",
				"SealedScreenHeaderBadge"
			)
			TooltipLayer.set_tip(
				scr_pill,
				{
					"id": "auction_sealed_screen",
					"title": _t_or("ui.auction.sealed_screen_title", "Silk Screen Bidding Hall", "Phòng Đấu Giá Màn Lụa"),
					"summary": _t_or("ui.auction.sealed_screen_tip", "Rival bidder identities are veiled behind numbered silk screens. Your own bids and revealed blood feuds remain legible.", "Danh tính đối thủ được che sau màn lụa đánh số. Giá của bạn và thù oán đã lộ vẫn hiển thị rõ."),
				}
			)
			spec_flow.add_child(scr_pill)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_bar.add_child(spacer)
	if _auction_id != "":
		var is_watched: bool = bool(v.get("watched", false))
		var watch_btn := _UI.btn(
			meta_bar,
			_t_or("ui.economy.auctions.watching_btn", "Watching Auction", "Đang theo dõi") if is_watched else _t_or("ui.economy.auctions.watch_btn", "Watch Auction", "Theo dõi đấu giá"),
			func(): action_requested.emit("watch_auction", [_auction_id, not is_watched]),
			"AuctionWatchToggle",
			&"",
			Vector2(116 if compact else 132, 32),
			{
				"id": "auction_watch_toggle",
				"title": _t_or("ui.economy.auctions.watch_btn", "Watch Auction", "Theo dõi đấu giá"),
				"summary": _t_or("ui.economy.auctions.watch_tip", "Track this auction in pre-flight departure warnings so multi-season actions never miss its opening.", "Theo dõi phiên đấu giá này để nhận cảnh báo khi thực hiện hành động dài mùa."),
			},
			locked,
			14 if compact else 15
		)
		_UI.style_active_tab(watch_btn, is_watched, compact)
	# Spirit Stone display format quick-toggle (self-evident localized 1,000 vs 10 Mid / 1.000 vs 10 Trung matching MarketWindow)
	var plain_ex: String = HudReadouts.format_stones(1000.0, "plain", false, false, "", false, _loc())
	var graded_ex: String = HudReadouts.format_stones(1000.0, "graded", false, false, "", false, _loc())
	var fmt_btn_txt: String = graded_ex if _stone_fmt == "graded" else plain_ex
	var fmt_mode_desc: String = (
		_t("ui.barter.graded_100_tiers") if _stone_fmt == "graded" else _t("ui.barter.plain_grouped_integers")
	)
	var fmt_btn := _UI.btn(
		meta_bar,
		fmt_btn_txt,
		_on_toggle_stone_format,
		"StoneFormatToggle",
		&"",
		Vector2(74 if compact else 82, 32),
		{
			"id": "auction_stone_fmt",
			"title": _t("ui.barter.spirit_stone_display_format"),
			"fact": fmt_mode_desc,
			"summary": _t("ui.barter.lossless_display_switch_synced_with_game_men"),
			"lines": [
				"%s: %s" % [_t("ui.barter.plain_grouped_integers"), plain_ex],
				"%s: %s" % [_t("ui.barter.graded_100_tiers"), graded_ex],
			],
		},
		false,
		15 if compact else 16
	)
	_set_btn_icon(fmt_btn, "lt", 15)
	_UI.style_active_tab(fmt_btn, _stone_fmt == "graded", compact)
	fmt_btn.add_theme_font_size_override(&"font_size", 15 if compact else 16)
	fmt_btn.accessibility_name = _t("ui.market.spirit_stone_display_press_to_switch", {"p0": fmt_mode_desc})


func _t_or(key: String, en_fallback: String, vi_fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null:
		if key != "" and l.has_key(key):
			return l.t(key, params)
		var code: String = l.active_locale()
		var base: String = vi_fallback if code == "vi" else en_fallback
		if code == Loc.PSEUDO_LOCALE:
			base = l.pseudo_transform(base)
		return l.substitute_tokens(base, params)
	var out: String = en_fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


func _on_toggle_stone_format() -> void:
	var next_mode: String = "plain" if _stone_fmt == "graded" else "graded"
	_stone_fmt = next_mode
	view["spirit_stone_format"] = next_mode
	_announce_polite(
		(
			_t("ui.barter.spirit_stone_display_set_to_graded_100")
			if next_mode == "graded"
			else _t("ui.barter.spirit_stone_display_set_to_plain_integers")
		)
	)
	setting_changed.emit("spirit_stone_format", next_mode)
	_rebuild()


func _build_banner(v: Dictionary) -> void:
	var txt: String = _banner_text
	if txt == "":
		if _phase == "concluded":
			txt = _t("ui.auction.auction_concluded_all_lots_settled_review_th")
		elif _phase == "bidding":
			var lot: Dictionary = _active_lot(v)
			txt = (
				_t("ui.auction.your_consigned_lot_consignor_spectator_mode")
				if bool(lot.get("is_player_consignor", false))
				else _t("ui.auction.turn_stepped_english_bidding_zero_timers_pla")
			)
	var p := _UI.panel(header, null, "AuctionLiveBanner")
	var border_col: Color = AMBER_PAPER if _banner_is_alert else Illustrated.BRASS
	p.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#EFE2BE"), border_col, 2, 8.0, 3))
	var row := _UI.hbox(p, 8, "AuctionBannerRow", true)
	var ban_ic_tex: Texture2D = (
		UiSymbols.ornament_texture("seal_vermilion")
		if _banner_is_alert
		else UiSymbols.tex("badge_star_dao", colourblind)
	)
	if ban_ic_tex == null:
		ban_ic_tex = UiSymbols.tex("status_warn" if _banner_is_alert else "badge_star_dao", colourblind)
	if ban_ic_tex != null:
		var ban_ic := _UI.tex_rect(
			row, ban_ic_tex, Vector2(22, 22), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "AuctionBannerIcon"
		)
		_UI.ctl(ban_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var txt_col: Color = AMBER_PAPER if _banner_is_alert else Illustrated.INK
	var l: RichTextLabel = _UI.rtxt(
		row, _decorate_banner_lt(txt, 16), 16, txt_col, true, "AuctionLiveBannerText", true, txt
	)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE


func _build_leave_confirm_panel(parent: Control, v: Dictionary) -> void:
	var col := _UI.panel_vbox(parent, Illustrated.box(Color("#EFE2BE"), AMBER_PAPER, 2, 8.0, 3), 5, "LeaveConfirmPanel")
	_UI.wlbl(col, _t("ui.auction.leave_auction_early"), 16, AMBER_PAPER, &"RowLabel")
	col.add_child(
		_paper_label(
			_t("ui.auction.leaving_before_the_final_lot_settles_will_im", {"p0": str(v.get("place_name", ""))}),
			16,
			Illustrated.INK
		)
	)
	var brow := _UI.hflow(col, 8, 4)

	# Visual left-to-right matches Tab order: [Cancel] left & initially focused, [Leave & Auto-Resolve] right
	var cancel_b := _UI.btn(
		brow,
		_t("ui.auction.cancel_stay_on_floor"),
		Callable(),
		"LeaveCancelBtn",
		&"",
		Vector2(140, 36),
		null,
		_leaving_pending,
		16
	)
	_style_wood_button(cancel_b, false)
	cancel_b.pressed.connect(
		func():
			_leave_confirm_open = false
			_rebuild()
			leave_decided.emit(false)
	)
	var confirm_b := _UI.btn(
		brow,
		_t("ui.auction.leaving") if _leaving_pending else _t("ui.auction.leave_auto_resolve_remaining_lots"),
		Callable(),
		"LeaveConfirmBtn",
		&"CommitButton",
		Vector2(180, 36),
		null,
		_leaving_pending or locked,
		16
	)
	_style_gold_button(confirm_b)
	confirm_b.pressed.connect(
		func():
			_leaving_pending = true
			_rebuild()
			action_requested.emit("auction_leave", [_auction_id])
	)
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
	var is_consignor: bool = (
		bool(lot.get("is_player_consignor", false)) or bool(ls.get("is_consignor_spectator", false))
	)
	var leader_id: String = str(ls.get("leader_id", ""))
	var current_bid: int = int(ls.get("current_bid", 0))
	var reserve: int = maxi(1, int(lot.get("reserve", 1)))
	var step_v: int = bid_step(current_bid) if leader_id != "" else 0
	var next_min: int = reserve if leader_id == "" else (current_bid + step_v)
	var spendable: int = maxi(0, int(v.get("player_stones", 0)))
	var locked_escrow: int = _compute_locked_escrow(v)

	# Top 50/50 split: A3 Current Lot Card (left) + A4 Rival Bidders (right)
	var top_cols := _UI.hbox(ground_col, 8 if compact else 10, "LiveFloorColumns")

	# --- A3 Current Lot Card ---
	var lot_in: VBoxContainer = Illustrated.inset(top_cols, "")
	lot_in.get_parent().name = "CurrentLotCard"
	lot_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lot_in.add_theme_constant_override(&"separation", 5)
	_section_header(
		lot_in,
		_t(
			"ui.auction.current_lot_of",
			{"p0": int(ls.get("lot_idx", 0)) + 1, "p1": maxi(1, Array(v.get("lots", [])).size())}
		),
		UiSymbols.tex("badge_star_dao", colourblind)
	)
	var lot_hdr := _UI.hbox(lot_in, 10)
	var icon_px: int = 72 if compact else 96
	var icon_box: PanelContainer = _make_item_icon(str(lot.get("icon", "")), int(lot.get("rarity", 1)), icon_px, lot)
	icon_box.name = "LotItemIcon"
	lot_hdr.add_child(icon_box)
	var lot_meta := _UI.vbox(lot_hdr, 3, "", true)
	var rarity: int = int(lot.get("rarity", 1))
	var rword: String = _rarity_word(rarity)
	_UI.wlbl(
		lot_meta,
		str(lot.get("name", lot.get("item_id", ""))),
		18 if compact else 20,
		_rarity_colour(rarity, "paper"),
		&"",
		"LotItemName"
	)
	var sub_s: String = (
		"%s · %s · T%d" % [rword, str(lot.get("kind", "")).replace("_", " ").capitalize(), int(lot.get("tier", 0))]
	)
	lot_meta.add_child(_paper_label(sub_s, 16, Illustrated.GILT))
	var lot_learned: bool = bool(lot.get("already_learned", false))
	var lot_owned: int = int(lot.get("owned_qty", 0))
	if lot_learned or lot_owned > 0:
		var own_flow := _UI.hflow(lot_meta, 6, 2)
		own_flow.name = "LotOwnershipBadges"
		if lot_learned:
			own_flow.add_child(
				_UI.pill(
					_t("ui.market.already_learned"),
					ROSEWOOD_ACTIVE,
					Color("#E8C166"),
					Illustrated.BONE,
					16,
					6.0,
					1.0,
					&"",
					"AlreadyLearnedBadge"
				)
			)
		if lot_owned > 0:
			own_flow.add_child(_UI.status_pill(_t("ui.market.owned_n", {"p0": lot_owned})))
	# Tier-1 crisp inline pills (Power/Set + Stage-1 Fit) and Returning Unsold badge
	var lot_ret: bool = bool(lot.get("returning_unsold", false))
	var lot_inline_pills: Array[PanelContainer] = _build_lot_inline_pills(lot, "CurrentLot")
	if lot_ret or not lot_inline_pills.is_empty():
		var cur_pills := _UI.hflow(lot_meta, 6, 2, "CurrentLotInlinePills")
		for lp in lot_inline_pills:
			cur_pills.add_child(lp)
		if lot_ret:
			var ret_note: String = str(lot.get("returning_reserve_note", ""))
			var ret_pill: PanelContainer = _UI.pill(
				_t_or("ui.auction.returning_lower_reserve", "Returning · Lower Reserve", "Đấu lại · Giảm giá sàn"),
				Color("#3A240E"),
				Color("#E8C166"),
				Color("#FFF0C4"),
				16,
				6.0,
				1.0,
				&"",
				"LotReturningBadge"
			)
			TooltipLayer.set_tip(
				ret_pill,
				{
					"id": "auction_lot_returning_" + str(lot.get("lot_id", "")),
					"title": _t_or("ui.auction.returning_lower_reserve", "Returning · Lower Reserve", "Đấu lại · Giảm giá sàn"),
					"summary": ret_note if ret_note != "" else _t_or("ui.auction.returning_lower_reserve_tip", "This lot went unsold at an earlier auction and returns with a reduced reserve.", "Vật phẩm từng chưa bán được ở phiên trước và quay lại với giá sàn ưu đãi hơn."),
				}
			)
			cur_pills.add_child(ret_pill)
	var src_s: String = str(lot.get("source", "house"))
	var cons_text: String = (
		_t("ui.auction.consignor_your_consigned_lot")
		if is_consignor
		else (
			_t("ui.auction.consignor_house_pavilion", {"p0": str(v.get("place_name", ""))})
			if src_s == "house"
			else _t("ui.auction.consignor_regional_cultivator")
		)
	)
	lot_meta.add_child(_paper_label(cons_text, 16, Illustrated.INK))
	var v_app: int = int(lot.get("v_appraised", 0))
	var app_val_s: String = HudReadouts.format_stones(v_app, _stone_fmt)
	var app_txt: String = (
		_t("ui.auction.appraisal_v_appraised", {"p0": app_val_s}).replace(" (V_appraised)", "")
	)
	_add_lt_rtxt(lot_in, app_txt, app_val_s, 16, Illustrated.INK)
	var res_val_s: String = HudReadouts.format_stones(reserve, _stone_fmt)
	_add_lt_rtxt(lot_in, _t("ui.auction.opening_reserve", {"p0": res_val_s}), res_val_s, 16, Illustrated.INK)

	# Focusable structured Breakdown & Item Stats tooltip stop (with 0.55x manual pre-purchase warning!)
	var tip_stop := _UI.wlbl(
		null,
		_t("ui.auction.full_item_stats_appraisal_breakdown_hover_q"),
		16,
		Illustrated.CINNABAR,
		&"",
		"LotCardTipStop"
	)
	_UI.ctl(tip_stop, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	var lot_bd: Dictionary = Dictionary(
		(
			lot
			. get(
				"breakdown",
				{
					"label": _t("ui.auction.lot_appraisal"),
					"total": float(v_app),
					"steps":
					[
						{
							"label": _t("ui.auction.appraised_value_v_appraised"),
							"op": "=",
							"value": float(v_app),
							"after": float(v_app)
						},
						{
							"label": _t("ui.auction.opening_reserve_2"),
							"op": "=",
							"value": float(reserve),
							"after": float(reserve)
						}
					],
				}
			)
		)
	)
	var lot_lines: Array[String] = HudReadouts.format_breakdown_steps(lot_bd, _stone_fmt, true)
	if lot_learned:
		lot_lines.append(_t("ui.market.already_learned"))
	if lot_owned > 0:
		lot_lines.append(_t("ui.market.owned_n", {"p0": lot_owned}))
	if str(lot.get("kind", "")) == "cong_phap":
		lot_lines.append(_t_dyn(MANUAL_RESALE_WARN))
	tip_stop.accessibility_name = (
		"%s, %s, %s" % [str(lot.get("name", "")), rword, _t("ui.auction.item_stats_and_appraisal_breakdown")]
	)
	tip_stop.set_meta(&"copy_text", "%s\n%s" % [str(lot.get("name", "")), "\n".join(lot_lines)])
	tip_stop.gui_input.connect(_on_copyable_gui_input.bind(tip_stop))
	var lot_tip: Dictionary = {
		"id": "auction_lot_" + str(lot.get("lot_id", "")),
		"title": "%s (%s)" % [str(lot.get("name", "")), rword],
		"fact":
		_t(
			"ui.auction.v_appraised_reserve",
			{
				"p0": HudReadouts.format_stones_tooltip(v_app),
				"p1": HudReadouts.format_stones(reserve, _stone_fmt)
			}
		),
		"summary": str(lot.get("text", "")),
		"lines": lot_lines,
		"footer_hint": _t_dyn(FIRST_USE_HINT),
	}
	var lot_card_v: Variant = lot.get("card", null)
	if lot_card_v is Dictionary and not (lot_card_v as Dictionary).is_empty():
		var cd_tip: Dictionary = (lot_card_v as Dictionary).duplicate(true)
		if not lot_lines.is_empty():
			var cnotes: Array = Array(cd_tip.get("notes", []))
			for ll in lot_lines:
				if not cnotes.has(ll):
					cnotes.append(ll)
			cd_tip["notes"] = cnotes
		lot_tip["icon"] = str(lot.get("icon", ""))
		lot_tip["item_card"] = cd_tip
	var lot_lore: String = ItemCardView.resolve_item_lore(lot, _loc())
	if lot_lore != "":
		lot_tip["lore"] = lot_lore
	TooltipLayer.set_tip(tip_stop, lot_tip)
	lot_in.add_child(tip_stop)
	_first_inspect_ctl = tip_stop
	# Tier-2 Progressive Disclosure: full PoE2 ItemCardView.build_compare() + body in Current Lot inspector
	if lot_card_v is Dictionary and not (lot_card_v as Dictionary).is_empty():
		_add_lot_item_card_inspector(lot_in, lot_card_v as Dictionary)
	if str(lot.get("kind", "")) == "cong_phap":
		var warn_row := _UI.hbox(lot_in, 5, "ManualResaleWarnRow")
		var w_tex: Texture2D = UiSymbols.tex("status_warn", colourblind)
		if w_tex != null:
			var w_ic := _UI.tex_rect(warn_row, w_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
			_UI.ctl(w_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		var w_lbl := _paper_label(_t_dyn(MANUAL_RESALE_WARN), 16, AMBER_PAPER)
		w_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		warn_row.add_child(w_lbl)
	if is_consignor:
		_add_notice_banner(
			lot_in,
			"ConsignorSpectatorBanner",
			_t("ui.auction.consignor_spectator_self_bid_disabled_on_you"),
			AMBER_PAPER
		)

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
	var bid_in: VBoxContainer = Illustrated.inset(top_cols, "")
	bid_in.get_parent().name = "RivalBiddersPane"
	bid_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bid_in.add_theme_constant_override(&"separation", 3)
	_section_header(
		bid_in,
		_t("ui.auction.rival_bidders_active_passed", {"p0": active_n, "p1": passed_n}),
		UiSymbols.tex("bubble_people", colourblind)
	)
	_UI.wlbl(bid_in, _t("ui.auction.hover_press_q_f2_or_click_a_rival_bidder_to"), 16, Illustrated.GILT)
	var b_scroll := _UI.scroll(
		bid_in, "RivalBiddersScroll", ScrollContainer.SCROLL_MODE_SHOW_NEVER, ScrollContainer.SCROLL_MODE_AUTO, false
	)
	b_scroll.custom_minimum_size = Vector2(0, 178 if compact else 238)
	b_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var b_list := _UI.vbox(b_scroll, 3, "", true)
	if bidders.is_empty():
		b_list.add_child(_paper_label(_t("ui.auction.no_rival_finalists_entered_for_this_lot"), 16, Illustrated.INK))
	else:
		for bi in bidders.size():
			var raw_b: Variant = bidders[bi]
			if raw_b is Dictionary:
				var bb: PanelContainer = _build_rival_bidder_row(b_list, raw_b as Dictionary, leader_id, current_bid, bi)
				_bidder_rows.append(bb)

	# --- A5 Bidding & Escrow Console (Zero Real-Time Timers) ---
	var con_in: VBoxContainer = Illustrated.inset(ground_col, "")
	con_in.get_parent().name = "BiddingConsole"
	con_in.add_theme_constant_override(&"separation", 5)
	_section_header(
		con_in,
		_t("ui.auction.bidding_escrow_console_turn_stepped_zero_tim"),
		UiSymbols.tex("win_economy", colourblind)
	)
	var has_spite_bid: bool = (
		bool(v.get("spite_bid", false))
		or bool(ls.get("spite_bid", false))
		or bool(ls.get("last_bid_is_spite", false))
	)
	if has_spite_bid:
		var sp_row := _UI.hflow(con_in, 8, 2, "SpiteBidAlertRow")
		var sp_pill: PanelContainer = _UI.pill(
			_t_or("ui.auction.rival_spite_bid", "Rival Spite Bid!", "Đối thủ trả giá trả đũa!"),
			Color("#4A1215"),
			Color("#E56B6F"),
			Color("#FFF0E5"),
			16,
			8.0,
			2.0,
			&"",
			"SpiteBidAlertBanner"
		)
		sp_row.add_child(sp_pill)
		var sp_cnt: int = int(ls.get("spite_bid_count", 1))
		var sp_note := _paper_label(
			_t_or(
				"ui.auction.spite_bid_alert_note",
				"A blood-feud rival is driving up the price beyond their normal appraisal ({n} spite bid(s)).",
				"Một đối thủ có thù oán đang cố tình đẩy giá vượt định giá thường ({n} lượt trả đũa).",
				{"n": maxi(1, sp_cnt)}
			),
			16,
			Illustrated.CINNABAR
		)
		sp_note.name = "SpiteBidAlertNote"
		sp_row.add_child(sp_note)
	var leader_disp: String = (
		_t("ui.auction.none_opening")
		if leader_id == ""
		else (_t("ui.fight.you") if leader_id == player_id else _resolve_bidder_name(leader_id))
	)
	var bid_status_row := _UI.hflow(con_in, 16, 2)
	var cur_bid_s: String = HudReadouts.format_stones(current_bid, _stone_fmt) if leader_id != "" else _t("ui.auction.label")
	var cur_txt: String = _t("ui.auction.current_bid_s_leader_s", {"p0": cur_bid_s, "p1": leader_disp})
	var cur_bb: String = (
		_inject_lt_before(cur_txt, cur_bid_s, 15) if leader_id != "" else UiSymbols.escape_bbcode(cur_txt)
	)
	var cur_lbl: RichTextLabel = _UI.rtxt(bid_status_row, cur_bb, 16, Illustrated.INK, false, "CurrentBidLabel", false, cur_txt)
	cur_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var next_amt_s: String = (
		HudReadouts.format_stones(reserve, _stone_fmt)
		if leader_id == ""
		else HudReadouts.format_stones(next_min, _stone_fmt)
	)
	var next_txt: String = (
		_t("ui.auction.opening_bid", {"p0": next_amt_s})
		if leader_id == ""
		else _t(
			"ui.auction.next_min_bid_5_step",
			{"p0": next_amt_s, "p1": HudReadouts.format_stones(step_v, _stone_fmt)}
		)
	)
	var next_bb: String = _inject_lt_before(next_txt, next_amt_s, 15)
	var next_lbl: RichTextLabel = _UI.rtxt(
		bid_status_row, next_bb, 16, Illustrated.GILT, false, "NextMinBidLabel", false, next_txt
	)
	next_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# A5 Focusable Spendable / Locked Escrow Structured Breakdown Stop
	var spend_s: String = HudReadouts.format_stones(spendable, _stone_fmt)
	var lock_s: String = HudReadouts.format_stones(locked_escrow, _stone_fmt)
	var esc_suffix: String = (
		(_t("ui.auction.locked_escrow_for_pending_consigned_lots_rel", {"p0": lock_s}))
		if locked_escrow > 0
		else _t("ui.auction.locked_escrow_0")
	)
	var escrow_plain: String = _t("ui.auction.spendable_purse_breakdown", {"p0": spend_s, "p1": esc_suffix})
	var escrow_bb: String = _inject_lt_before(escrow_plain, spend_s, 15)
	if locked_escrow > 0:
		var esc_lt_bb: String = UiSymbols.bb("lt", 15, colourblind)
		if esc_lt_bb != "":
			var esc_tok: String = ": " + UiSymbols.escape_bbcode(lock_s)
			var esc_pos: int = escrow_bb.find(esc_tok, escrow_bb.find(UiSymbols.escape_bbcode(spend_s)) + spend_s.length())
			if esc_pos >= 0:
				escrow_bb = (
					escrow_bb.substr(0, esc_pos + 2)
					+ esc_lt_bb
					+ " "
					+ escrow_bb.substr(esc_pos + 2)
				)
	var escrow_stop: RichTextLabel = _UI.rtl(con_in, escrow_bb, Illustrated.CINNABAR, 16, "SpendableEscrowRow", true)
	escrow_stop.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	escrow_stop.selection_enabled = false
	_UI.ctl(escrow_stop, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	escrow_stop.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	var esc_bd: Dictionary = {
		"label": _t("ui.auction.spendable_purse_escrow"),
		"total": float(spendable),
		"steps":
		[
			{
				"label": _t("ui.auction.total_purse_incl_escrow"),
				"op": "=",
				"value": float(spendable + locked_escrow),
				"after": float(spendable + locked_escrow)
			},
			{
				"label": _t("ui.auction.locked_2_consignment_escrow"),
				"op": "+",
				"value": -float(locked_escrow),
				"after": float(spendable)
			},
		],
	}
	var esc_lines: Array[String] = HudReadouts.format_breakdown_steps(esc_bd, _stone_fmt, true)
	esc_lines.append(_t("ui.auction.exact_spendable", {"p0": HudReadouts.format_stones_tooltip(spendable)}))
	escrow_stop.accessibility_name = _t(
		"ui.auction.spendable_purse_locked_escrow",
		{"p0": HudReadouts.format_stones_tooltip(spendable), "p1": HudReadouts.format_stones_tooltip(locked_escrow)}
	)
	escrow_stop.set_meta(&"copy_text", "%s\n%s" % [escrow_plain, "\n".join(esc_lines)])
	escrow_stop.gui_input.connect(_on_copyable_gui_input.bind(escrow_stop))
	(
		TooltipLayer
		. set_tip(
			escrow_stop,
			{
				"id": "auction_spendable_escrow",
				"title": _t("ui.auction.spendable_purse_locked_escrow_2"),
				"fact": HudReadouts.format_stones_tooltip(spendable),
				"summary": _t("ui.auction.consignment_listing_deposits_stay_escrowed_u"),
				"lines": esc_lines,
				"footer_hint": _t_dyn(FIRST_USE_HINT),
			}
		)
	)

	# Bidding Controls Row (HFlowContainer wraps cleanly at 1280x720; strictly <= 1 gold CommitButton!)
	var btn_flow := _UI.hflow(con_in, 8, 6, "BiddingControlsRow")
	var can_afford_min: bool = spendable >= next_min
	var all_in_ok: bool = (not is_consignor) and is_all_in_eligible(leader_id, player_id, current_bid, spendable)
	var primary_assigned: bool = false
	if not is_consignor and leader_id == "":
		var open_why: String = _bid_disabled_reason(false, false, spendable, reserve, false)
		var use_gold: bool = open_why == "" and not _leave_confirm_open
		primary_assigned = use_gold
		var ob: Button = _make_action_btn(
			_t("ui.auction.opening_bid", {"p0": HudReadouts.format_stones(reserve, _stone_fmt)}),
			"OpeningBidBtn",
			btn_flow,
			open_why,
			use_gold
		)
		_set_btn_icon(ob, "lt", 16)
		ob.pressed.connect(
			func():
				_cancel_skip_to_starred()
				action_requested.emit("auction_bid", [_auction_id, reserve])
		)
		if not _leave_confirm_open and open_why == "":
			_first_focus_ctl = ob
	elif not is_consignor:
		var min_why: String = _bid_disabled_reason(false, leader_id == player_id, spendable, next_min, false)
		var use_gold: bool = min_why == "" and not _leave_confirm_open
		primary_assigned = use_gold
		var mb: Button = _make_action_btn(
			_t(
				"ui.auction.bid_min",
				{
					"p0": HudReadouts.format_stones(next_min, _stone_fmt),
					"p1": HudReadouts.format_stones(step_v, _stone_fmt)
				}
			),
			"BidMinBtn",
			btn_flow,
			min_why,
			use_gold
		)
		_set_btn_icon(mb, "lt", 16)
		mb.pressed.connect(
			func():
				_cancel_skip_to_starred()
				action_requested.emit("auction_bid", [_auction_id, next_min])
		)
		if not _leave_confirm_open and min_why == "":
			_first_focus_ctl = mb

	# Jump Bids (+15% / +30%) & Proxy Max Auto-Bid (Wave 2 bid_quotes, T2-04)
	var bq: Dictionary = Dictionary(v.get("bid_quotes", {}))
	if bq.is_empty():
		bq = ls
	var jump_15: int = int(bq.get("jump_bid_15", 0))
	var jump_30: int = int(bq.get("jump_bid_30", 0))
	var can_j15: bool = bool(bq.get("can_jump_15", false)) and jump_15 > 0
	var can_j30: bool = bool(bq.get("can_jump_30", false)) and jump_30 > 0
	var proxy_cur: int = int(bq.get("proxy_max_bid", ls.get("proxy_max_bid", 0)))
	var proxy_min: int = maxi(1, int(bq.get("proxy_min_bid", next_min)))
	var proxy_max_aff: int = maxi(0, int(bq.get("proxy_max_affordable", spendable)))
	var proxy_active: bool = bool(bq.get("proxy_active", proxy_cur > 0 and leader_id == player_id))
	var can_proxy: bool = bool(bq.get("can_set_proxy", false)) and proxy_max_aff >= proxy_min

	if jump_15 > 0 or bq.has("jump_bid_15"):
		var j15_why: String = _bid_disabled_reason(is_consignor, leader_id == player_id, spendable, maxi(1, jump_15), false)
		if j15_why == "" and not can_j15:
			j15_why = _t_or("ui.auction.jump_bid_unavailable", "Jump bid unavailable on this turn.", "Chưa thể nhảy giá ở lượt này.")
		var j15_lbl: String = (
			_t_or("ui.auction.jump_bid_15_amt", "+15% Jump ({p0})", "Nhảy +15% ({p0})", {"p0": HudReadouts.format_stones(jump_15, _stone_fmt)})
			if jump_15 > 0
			else _t_or("ui.auction.jump_bid_15", "+15% Jump", "Nhảy +15%")
		)
		var j15_btn: Button = _make_action_btn(j15_lbl, "JumpBid15Btn", btn_flow, j15_why, false)
		_set_btn_icon(j15_btn, "lt", 16)
		j15_btn.pressed.connect(
			func():
				_cancel_skip_to_starred()
				action_requested.emit("auction_jump_bid", [_auction_id, 0.15])
		)
	if jump_30 > 0 or bq.has("jump_bid_30"):
		var j30_why: String = _bid_disabled_reason(is_consignor, leader_id == player_id, spendable, maxi(1, jump_30), false)
		if j30_why == "" and not can_j30:
			j30_why = _t_or("ui.auction.jump_bid_unavailable", "Jump bid unavailable on this turn.", "Chưa thể nhảy giá ở lượt này.")
		var j30_lbl: String = (
			_t_or("ui.auction.jump_bid_30_amt", "+30% Jump ({p0})", "Nhảy +30% ({p0})", {"p0": HudReadouts.format_stones(jump_30, _stone_fmt)})
			if jump_30 > 0
			else _t_or("ui.auction.jump_bid_30", "+30% Jump", "Nhảy +30%")
		)
		var j30_btn: Button = _make_action_btn(j30_lbl, "JumpBid30Btn", btn_flow, j30_why, false)
		_set_btn_icon(j30_btn, "lt", 16)
		j30_btn.pressed.connect(
			func():
				_cancel_skip_to_starred()
				action_requested.emit("auction_jump_bid", [_auction_id, 0.30])
		)

	# Custom Bid SpinBox + Place Custom Bid (secondary wood)
	var c_lbl := _inline_label(_t("ui.auction.custom"), 16, Illustrated.INK)
	c_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn_flow.add_child(c_lbl)
	var cspin := SpinBox.new()
	cspin.name = "CustomBidSpin"
	cspin.min_value = next_min
	cspin.max_value = maxi(next_min, spendable)
	cspin.step = maxi(1, step_v if step_v > 0 else 10)
	_custom_bid_amt = clampi(
		_custom_bid_amt if _custom_bid_amt >= next_min else next_min, next_min, maxi(next_min, spendable)
	)
	cspin.value = _custom_bid_amt
	cspin.custom_minimum_size = Vector2(118, 34)
	cspin.editable = not (is_consignor or locked or not can_afford_min or leader_id == player_id)
	cspin.accessibility_name = _t("ui.auction.custom_bid_amount")
	var cle: LineEdit = cspin.get_line_edit()
	if cle != null:
		cle.add_theme_font_size_override(&"font_size", 16)
	cspin.value_changed.connect(
		func(val: float):
			_custom_bid_amt = int(roundf(val))
			if _skipping_to_starred:
				_cancel_skip_to_starred()
	)
	btn_flow.add_child(cspin)
	_custom_bid_spin = cspin
	var custom_why: String = _bid_disabled_reason(is_consignor, leader_id == player_id, spendable, next_min, false)
	var cb: Button = _make_action_btn(_t("ui.auction.place_custom_bid"), "CustomBidBtn", btn_flow, custom_why, false)
	cb.pressed.connect(
		func():
			_cancel_skip_to_starred()
			action_requested.emit("auction_bid", [_auction_id, maxi(next_min, int(roundf(cspin.value)))])
	)

	# Proxy Max Auto-Bid SpinBox + Set Proxy Max (secondary wood, T2-04)
	if bq.has("proxy_max_bid") or bq.has("can_set_proxy") or proxy_cur > 0:
		var proxy_row := _UI.hflow(con_in, 8, 4, "ProxyBidControlsRow")
		var plbl := _inline_label(_t_or("ui.auction.proxy_max_label", "Proxy Max:", "Giá ủy thác tối đa:"), 16, Illustrated.INK)
		plbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		proxy_row.add_child(plbl)
		var pspin := SpinBox.new()
		pspin.name = "ProxyBidSpin"
		pspin.min_value = proxy_min
		pspin.max_value = maxi(proxy_min, proxy_max_aff)
		pspin.step = 1
		pspin.rounded = true
		pspin.custom_arrow_step = maxi(1, step_v if step_v > 0 else 10)
		var default_proxy: int = proxy_cur if proxy_cur >= proxy_min else maxi(proxy_min, jump_15)
		_proxy_bid_amt = clampi(
			_proxy_bid_amt if _proxy_bid_amt >= proxy_min else default_proxy, proxy_min, maxi(proxy_min, proxy_max_aff)
		)
		pspin.value = _proxy_bid_amt
		pspin.custom_minimum_size = Vector2(118, 34)
		pspin.editable = not (is_consignor or locked or not can_proxy)
		pspin.accessibility_name = _t_or("ui.auction.proxy_max_a11y", "Proxy max auto-bid ceiling", "Mức giá ủy thác tự động tối đa")
		var ple: LineEdit = pspin.get_line_edit()
		if ple != null:
			ple.add_theme_font_size_override(&"font_size", 16)
		pspin.value_changed.connect(
			func(val: float):
				_proxy_bid_amt = int(roundf(val))
				if _skipping_to_starred:
					_cancel_skip_to_starred()
		)
		proxy_row.add_child(pspin)
		_proxy_bid_spin = pspin
		var proxy_why: String = _bid_disabled_reason(is_consignor, leader_id == player_id, spendable, proxy_min, false)
		if proxy_why == "" and not can_proxy:
			proxy_why = _t_or("ui.auction.proxy_bid_unavailable", "Proxy auto-bid cannot be set right now.", "Hiện chưa thể đặt giá ủy thác tự động.")
		var pbtn_lbl: String = _t_or("ui.auction.set_proxy_max_btn", "Auto-Bid Proxy Max", "Đặt giá ủy thác")
		var pbtn: Button = _make_action_btn(pbtn_lbl, "ProxyBidBtn", proxy_row, proxy_why, false)
		_set_btn_icon(pbtn, "lt", 16)
		TooltipLayer.set_tip(
			pbtn,
			{
				"id": "auction_proxy_bid",
				"title": pbtn_lbl,
				"summary": _t_or("ui.auction.proxy_max_tip", "Automatically counter-bids rivals by minimum steps up to your chosen ceiling.", "Tự động nâng giá tối thiểu trước đối thủ cho đến hạn mức bạn đặt."),
			}
		)
		pbtn.pressed.connect(
			func():
				_cancel_skip_to_starred()
				action_requested.emit("auction_proxy_bid", [_auction_id, maxi(proxy_min, int(roundf(pspin.value)))])
		)
		if proxy_active:
			var pbadge: PanelContainer = _UI.pill(
				_t_or(
					"ui.auction.proxy_active_badge",
					"Proxy Active: {p0}",
					"Đang ủy thác: {p0}",
					{"p0": HudReadouts.format_stones(proxy_cur, _stone_fmt)}
				),
				Color("#173623") if not colourblind else Color("#122B42"),
				Color("#55C280") if not colourblind else Color("#5AB4E8"),
				Color("#DCFAEA") if not colourblind else Color("#E2F4FF"),
				16,
				6.0,
				1.0,
				&"",
				"ProxyActiveBadge"
			)
			proxy_row.add_child(pbadge)
		elif proxy_cur > 0:
			var pbadge_out: PanelContainer = _UI.pill(
				_t_or(
					"ui.auction.proxy_outbid_badge",
					"Proxy Outbid: {p0}",
					"Ủy thác đã bị vượt: {p0}",
					{"p0": HudReadouts.format_stones(proxy_cur, _stone_fmt)}
				),
				Color("#3D2418"),
				Color("#D68652"),
				Color("#FCE8D8"),
				16,
				6.0,
				1.0,
				&"",
				"ProxyOutbidBadge"
			)
			proxy_row.add_child(pbadge_out)

	# All-In Bid (enabled STRICTLY when current_bid < spendable < current_bid + step)
	var all_in_why: String = ""
	if is_consignor:
		all_in_why = _t("ui.auction.self_bid_disabled_on_your_own_consigned_lot")
	elif locked:
		all_in_why = _t("ui.window.locked_event_waits")
	elif not all_in_ok:
		all_in_why = _t("ui.auction.all_in_bid_is_only_available_when_your_spend")
	var aib_text: String = (
		(_t("ui.auction.all_in_bid", {"p0": HudReadouts.format_stones(spendable, _stone_fmt)}))
		if all_in_ok
		else _t("ui.auction.all_in_bid_2")
	)
	var aib: Button = _make_action_btn(aib_text, "AllInBidBtn", btn_flow, all_in_why, false)
	_set_btn_icon(aib, "lt", 16)
	aib.pressed.connect(
		func():
			_cancel_skip_to_starred()
			action_requested.emit("auction_bid", [_auction_id, spendable])
	)

	# Pass Lot / Watch & Advance Lot (primary gold ONLY if no bid button is primary gold!)
	var pass_why: String = _t("ui.window.locked_event_waits") if locked else ""
	var pass_lbl: String = _t("ui.auction.watch_advance_lot") if is_consignor else _t("ui.auction.pass_lot")
	var pass_gold: bool = (not primary_assigned) and pass_why == "" and not _leave_confirm_open
	var pb: Button = _make_action_btn(pass_lbl, "PassLotBtn", btn_flow, pass_why, pass_gold)
	pb.pressed.connect(
		func():
			_cancel_skip_to_starred()
			action_requested.emit("auction_pass", [_auction_id])
	)
	if _first_focus_ctl == null and not _leave_confirm_open and pass_why == "":
		_first_focus_ctl = pb

	# FP-75: Skip to Next Starred Lot button (auto-passes unstarred lots cleanly)
	var cur_starred: bool = is_current_lot_starred(v)
	var has_up_star: bool = has_upcoming_starred_lot(v)
	var skip_why: String = (
		_t("ui.window.locked_event_waits")
		if locked
		else ("" if (_skipping_to_starred or (has_up_star and not cur_starred)) else _t("ui.auction.skip_to_starred_tip"))
	)
	var skip_lbl: String = (
		_t("ui.auction.skipping_to_starred") if _skipping_to_starred else _t("ui.auction.skip_to_starred")
	)
	var skip_b: Button = _make_action_btn(skip_lbl, "SkipToStarredBtn", btn_flow, skip_why, false)
	_set_btn_icon(skip_b, "badge_star_dao", 16)
	TooltipLayer.set_tip(skip_b, {"title": _t("ui.auction.skip_to_starred"), "summary": _t("ui.auction.skip_to_starred_tip")})
	if _skipping_to_starred:
		skip_b.pressed.connect(stop_skip_to_starred)
	else:
		skip_b.pressed.connect(start_skip_to_starred)

	# FP-42 + FP-75: Searchable Upcoming Lots Manifest with per-lot Star / Watch toggles
	_build_lots_manifest(ground_col, v, int(ls.get("lot_idx", 0)))

	# --- A6 Collapsible Newest-First Lot Bidding Log ---
	_build_bid_log(ground_col, Array(ls.get("log", [])), player_id)


func _on_lot_filter_selected(filter_id: String) -> void:
	var norm: String = "starred" if filter_id == "starred" else "all"
	if _lot_filter == norm:
		return
	_lot_filter = norm
	_apply_manifest_filter()


func _build_lots_manifest(ground_col: VBoxContainer, v: Dictionary, active_idx: int) -> void:
	var lots: Array = Array(v.get("lots", []))
	if lots.size() <= 1:
		return
	var sec: VBoxContainer = Illustrated.inset(ground_col, "")
	sec.get_parent().name = "AuctionLotsManifest"
	sec.add_theme_constant_override(&"separation", 4)
	_section_header(sec, "%s (%d)" % [_t("ui.auction.lot"), lots.size()], UiSymbols.tex("win_quests", colourblind))
	var filter_tabs: Array = [
		{"id": "all", "label": _t("ui.inv.all"), "name": "ManifestFilter_all"},
		{
			"id": "starred",
			"label": _t("ui.auction.starred_lot"),
			"icon_id": "badge_star_dao",
			"name": "ManifestFilter_starred",
		},
	]
	var fstrip: Control = _UI.tab_strip(sec, filter_tabs, _lot_filter, _on_lot_filter_selected, false)
	fstrip.name = "ManifestFilterStrip"
	var fbtns: Dictionary = Dictionary(fstrip.get_meta(&"tab_buttons", {}))
	for fk in fbtns:
		var fb: Button = fbtns[fk] as Button
		if fb != null:
			fb.custom_minimum_size = Vector2(76.0, 32.0)
			fb.add_theme_font_size_override(&"font_size", 16)
	var s_ed := LineEdit.new()
	s_ed.name = "AuctionLotSearch"
	s_ed.placeholder_text = _t("ui.auction.search_lots")
	s_ed.text = _lot_search_text
	s_ed.clear_button_enabled = true
	s_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_ed.custom_minimum_size = Vector2(148, 32)
	s_ed.add_theme_font_size_override(&"font_size", 16)
	s_ed.text_changed.connect(
		func(txt: String):
			_lot_search_text = txt
			_apply_manifest_filter()
	)
	sec.add_child(s_ed)
	_lot_search_input = s_ed
	var flow := _UI.vbox(sec, 4, "AuctionManifestRows")
	_manifest_rows_box = flow
	for i in lots.size():
		if not (lots[i] is Dictionary):
			continue
		var ld: Dictionary = lots[i] as Dictionary
		var lname: String = str(ld.get("name", ld.get("item_id", "Lot %d" % (i + 1))))
		var lkind: String = str(ld.get("kind", ""))
		var lkey: String = _lot_key(ld, i)
		var lstat: String = str(ld.get("status", "pending"))
		var is_cur: bool = i == active_idx
		var is_st: bool = is_lot_starred(lkey)
		var r := _UI.hbox(flow, 8, "ManifestLotRow_%d" % (i + 1))
		r.set_meta(&"search_hay", TextNorm.fold("%s %s %d" % [lname, lkind, i + 1]))
		r.set_meta(&"is_starred", is_st)
		var m_ic: PanelContainer = _make_item_icon(str(ld.get("icon", "")), int(ld.get("rarity", 1)), 28, ld)
		m_ic.name = "ManifestLotIcon_%d" % (i + 1)
		r.add_child(m_ic)
		var lbl_s: String = "#%d · %s" % [i + 1, lname]
		if not is_cur and lstat != "pending":
			lbl_s += " (%s)" % lstat
		var mlbl := _UI.wlbl(
			r,
			lbl_s,
			16,
			_rarity_colour(int(ld.get("rarity", 1)), "paper") if lstat == "pending" else Color(Illustrated.INK, 0.72),
			&"",
			"",
			true
		)
		mlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var m_pills: Array[PanelContainer] = _build_lot_inline_pills(ld, "ManifestLot_%d" % (i + 1))
		for mp in m_pills:
			r.add_child(mp)
		if bool(ld.get("returning_unsold", false)):
			var mret: PanelContainer = _UI.pill(
				_t_or("ui.auction.returning_lower_reserve", "Returning · Lower Reserve", "Đấu lại · Giảm giá sàn"),
				Color("#3A240E"),
				Color("#E8C166"),
				Color("#FFF0C4"),
				16,
				6.0,
				1.0,
				&"",
				"ManifestReturningBadge_%d" % (i + 1)
			)
			r.add_child(mret)
		var m_card_v: Variant = ld.get("card", null)
		if m_card_v is Dictionary and not (m_card_v as Dictionary).is_empty():
			r.mouse_filter = Control.MOUSE_FILTER_STOP
			TooltipLayer.set_tip(
				r,
				{
					"id": "auction_manifest_lot_" + lkey,
					"title": lname,
					"icon": str(ld.get("icon", "")),
					"item_card": (m_card_v as Dictionary).duplicate(true),
				}
			)
		if is_cur:
			_make_medallion_pill(
				r,
				UiSymbols.ornament_texture("seal_jade"),
				_t("ui.map.active"),
				Color("#4D301C"),
				Color("#E8C166"),
				Color("#FFF4D8"),
				16,
				15,
				"ManifestActivePill_%d" % (i + 1)
			)
		if lstat == "pending" and i >= active_idx:
			var star_btn := _UI.btn(
				r,
				_t("ui.auction.starred_lot") if is_st else _t("ui.auction.star_lot"),
				toggle_star_lot.bind(lkey),
				"StarLotBtn_" + lkey,
				&"",
				Vector2(108, 32),
				null,
				false,
				16
			)
			_UI.ctl(star_btn, {"toggle": true, "pressed": is_st})
			_set_btn_icon(star_btn, "badge_star_dao", 16)
			_UI.style_active_tab(star_btn, is_st, compact)
			star_btn.add_theme_font_size_override(&"font_size", 16)
	_apply_manifest_filter()


func _apply_manifest_filter() -> void:
	if _manifest_rows_box == null or not is_instance_valid(_manifest_rows_box):
		return
	var q: String = TextNorm.fold(_lot_search_text.strip_edges())
	for ch in _manifest_rows_box.get_children():
		if ch is Control:
			var hay: String = str(ch.get_meta(&"search_hay", ""))
			var is_st: bool = bool(ch.get_meta(&"is_starred", false))
			var match_q: bool = q == "" or hay.contains(q)
			var match_f: bool = _lot_filter != "starred" or is_st
			(ch as Control).visible = match_q and match_f


func _build_rival_bidder_row(
	parent: Control, b_info: Dictionary, leader_id: String, current_bid: int, slot_idx: int = -1
) -> PanelContainer:
	var nid: String = str(b_info.get("npc_id", ""))
	var is_sealed: bool = _is_sealed_screen()
	var bname: String = _sealed_screen_label(nid, slot_idx) if is_sealed else str(b_info.get("name", nid))
	var passed: bool = bool(b_info.get("passed", false))
	var leading: bool = nid != "" and nid == leader_id
	var sect_sup: int = int(b_info.get("sect_support", 0))
	var att: int = int(b_info.get("attitude", 0))
	var realm_s: String = Loc.en_realm(str(b_info.get("realm_label", b_info.get("sect_rank", ""))), _loc())
	var sect_s: String = "" if is_sealed else str(b_info.get("sect_name", ""))
	var has_feud: bool = bool(b_info.get("has_player_feud", false))
	var is_spite: bool = bool(b_info.get("spite_bid", false))

	# Tooltip-only focusable PanelContainer (not a BaseButton -> left-click locks TooltipLayer directly, NEVER navigates to Z6!)
	var row := _UI.panel(null, null, "RivalBidder_" + nid, true)
	_UI.ctl(row, {"min": Vector2(0, 48), "fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	var sb := _UI.sb(
		ROW_PAPER_SEL if leading else (ROW_PAPER_DIS if passed else ROW_PAPER),
		Illustrated.CINNABAR if is_spite else (Color("#B58932") if leading else Illustrated.BRASS_DIM),
		2 if (leading or is_spite) else 1,
		3,
		8.0,
		3.0
	)
	row.add_theme_stylebox_override(&"panel", sb)
	var hbox := _UI.hbox(row, 8)
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ptex: Texture2D = null if is_sealed else PortraitPicker.texture_for(b_info.get("portrait", {}))
	var med: Control = Illustrated.medallion(ptex, 34.0)
	_UI.ctl(med, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	hbox.add_child(med)
	var col := _UI.vbox(hbox, 1, "", true)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row1 := _UI.hflow(col, 6, 2)
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Bold relation-colored bidder name (neutral ink when behind silk screen, feud badge stays legible)
	var name_col: Color = Illustrated.CINNABAR if (has_feud or is_spite) else (Illustrated.INK if is_sealed else _relation_colour(att))
	var nl := _inline_label(bname, 16, name_col)
	nl.theme_type_variation = &"RowLabel"
	_UI.ctl(nl, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	row1.add_child(nl)
	var status_pill: String = (
		(_t("ui.auction.leading", {"p0": HudReadouts.format_stones(current_bid, _stone_fmt)}))
		if leading
		else (_t("ui.auction.passed") if passed else _t("ui.map.active"))
	)
	if leading:
		row1.add_child(_make_leading_ribbon(status_pill, HudReadouts.format_stones(current_bid, _stone_fmt)))
	else:
		_make_medallion_pill(
			row1,
			UiSymbols.ornament_texture("seal_vermilion" if passed else "seal_jade"),
			status_pill,
			ROSEWOOD_BG,
			Illustrated.BRASS_DIM if passed else Illustrated.BRASS,
			Illustrated.BONE,
			16,
			15
		)
	if is_spite:
		row1.add_child(
			_UI.pill(
				_t_or("ui.auction.rival_spite_bid", "Rival Spite Bid!", "Đối thủ trả giá trả đũa!"),
				Color("#4A1215"),
				Color("#E56B6F"),
				Color("#FFF0E5"),
				16,
				6.0,
				1.0,
				&"",
				"RivalSpiteBidBadge_" + nid
			)
		)
	if has_feud:
		row1.add_child(
			_UI.pill(
				_t_or("ui.auction.feud_rival_badge", "Feud Rival", "Thù Oán"),
				Color("#3D1619"),
				Color("#E06668"),
				Color("#FFE5E5"),
				16,
				6.0,
				1.0,
				&"",
				"FeudRivalBadge_" + nid
			)
		)
	if sect_sup > 0:
		_UI.icon_pill(
			row1,
			"win_sect",
			_t("ui.auction.sect_backed"),
			ROSEWOOD_BG,
			Illustrated.BRASS,
			Illustrated.BONE,
			16,
			15,
			"",
			colourblind
		)
	var meta_parts: Array[String] = []
	if is_sealed:
		meta_parts.append(_t_or("ui.auction.veiled_behind_screen", "Veiled Behind Silk Screen", "Ẩn danh sau màn lụa"))
	else:
		if realm_s != "":
			meta_parts.append(realm_s)
		if sect_s != "":
			meta_parts.append(sect_s)
		elif str(b_info.get("sect_id", "")) == "":
			meta_parts.append(_t("ui.auction.loose_cultivator"))
	var meta_row := _UI.hbox(col, 5)
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not is_sealed:
		var rival_realm_idx: int = _resolve_rival_realm_index(b_info, realm_s)
		if rival_realm_idx >= 0:
			var rc: Control = Illustrated.realm_crest(rival_realm_idx, 20.0, true)
			rc.name = "RivalRealmCrest"
			meta_row.add_child(rc)
	var sub_l := _UI.wlbl(meta_row, " · ".join(meta_parts), 16, Illustrated.GILT, &"", "", true)
	sub_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sub_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tip_lines: Array[String] = []
	if not is_sealed:
		if realm_s != "":
			tip_lines.append(_t("ui.auction.standing", {"p0": realm_s}))
		if sect_s != "":
			tip_lines.append(_t("ui.auction.sect", {"p0": sect_s}))
	else:
		tip_lines.append(_t_or("ui.auction.veiled_behind_screen", "Veiled Behind Silk Screen", "Ẩn danh sau màn lụa"))
	if has_feud:
		tip_lines.append(_t_or("ui.auction.feud_rival_tip", "Blood feud sensed — this bidder may spite-bid against you.", "Cảm nhận sát ý thù oán — đối thủ này có thể cố ý trả giá trả đũa."))
	if is_spite:
		tip_lines.append(_t_or("ui.auction.rival_spite_bid", "Rival Spite Bid!", "Đối thủ trả giá trả đũa!"))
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
		"footer_hint": _t_dyn(FIRST_USE_HINT)
	}
	_UI.ctl(row, {"a11y": "%s, %s, %s" % [bname, status_pill, " · ".join(meta_parts)], "tip": tip_dict})
	parent.add_child(row)
	return row


func _build_bid_log(ground_col: VBoxContainer, raw_log: Array, player_id: String) -> void:
	var log_in: VBoxContainer = Illustrated.inset(ground_col, "")
	log_in.get_parent().name = "BidLogSection"
	log_in.add_theme_constant_override(&"separation", 4)
	var log_title: String = _t("ui.auction.lot_bidding_log", {"p0": raw_log.size(), "p1": ""}).strip_edges()
	var tog := _UI.btn(
		null,
		_t("ui.focus.close") if _log_expanded else _t("ui.market.open"),
		Callable(),
		"BidLogToggleBtn",
		&"",
		Vector2(72, 32),
		null,
		false,
		16
	)
	tog.toggle_mode = true
	tog.button_pressed = _log_expanded
	tog.accessibility_name = log_title
	tog.size_flags_horizontal = Control.SIZE_SHRINK_END
	_UI.style_active_tab(tog, _log_expanded, compact)
	tog.add_theme_font_size_override(&"font_size", 16)
	tog.pressed.connect(
		func():
			_log_expanded = not _log_expanded
			_rebuild()
	)
	_section_header(log_in, log_title, UiSymbols.tex("win_news", colourblind), tog)
	if not _log_expanded:
		return
	if raw_log.is_empty():
		log_in.add_child(_paper_label(_t("ui.auction.no_bids_placed_yet_on_this_lot"), 16, Illustrated.GILT))
		return
	var lscroll := _UI.scroll(
		log_in, "BidLogScroll", ScrollContainer.SCROLL_MODE_SHOW_NEVER, ScrollContainer.SCROLL_MODE_AUTO, false, false
	)
	lscroll.custom_minimum_size = Vector2(0, 72 if compact else 96)
	var lv := _UI.vbox(lscroll, 2, "", true)
	# Newest-first order
	for i in range(raw_log.size() - 1, -1, -1):
		var entry: Variant = raw_log[i]
		if not (entry is Dictionary):
			continue
		var ed: Dictionary = entry as Dictionary
		var bid_id: String = str(ed.get("bidder_id", ""))
		var who: String = _t("ui.fight.you") if bid_id == player_id else _resolve_bidder_name(bid_id)
		var amt: int = int(ed.get("amount", 0))
		var is_spite_log: bool = bool(ed.get("spite_bid", false))
		var tag: String = (
			_t("ui.auction.all_in") if bool(ed.get("all_in", false)) else (_t("ui.auction.opening") if i == 0 else "")
		)
		if is_spite_log:
			var sp_tag: String = " [%s]" % _t_or("ui.auction.rival_spite_bid", "Rival Spite Bid!", "Đối thủ trả giá trả đũa!")
			tag = tag + sp_tag
		var amt_s: String = HudReadouts.format_stones(amt, _stone_fmt)
		var log_plain: String = "• %s %s %s%s" % [who, _t("ui.auction.bid"), amt_s, tag]
		var log_rtl: RichTextLabel = _add_lt_rtxt(lv, log_plain, amt_s, 16, Illustrated.CINNABAR if is_spite_log else Illustrated.INK)
		if is_spite_log:
			log_rtl.name = "SpiteLogRow_%d" % i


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
	var is_winner: bool = winner_id != "" and winner_id == player_id
	var listing_fee: int = int(lot_m.get("listing_fee", st.get("listing_fee", 0)))
	var card: VBoxContainer = Illustrated.inset(ground_col, "")
	card.get_parent().name = "LotSettledCard"
	card.add_theme_constant_override(&"separation", 6)
	_section_header(
		card,
		_t(
			"ui.auction.lot_settlement",
			{"p0": _settled_lot_number, "p1": str(lot_m.get("name", st.get("item_id", "")))}
		),
		UiSymbols.ornament_texture("seal_jade" if sold else "seal_vermilion")
	)
	var settled_hdr := _UI.hbox(card, 10, "LotSettledHeaderRow")
	var settled_ic: PanelContainer = _make_item_icon(
		str(lot_m.get("icon", "")), int(lot_m.get("rarity", 1)), 56, lot_m
	)
	settled_ic.name = "LotSettledIcon"
	settled_hdr.add_child(settled_ic)
	var settled_info := _UI.vbox(settled_hdr, 3, "", true)
	settled_info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var outcome_s: String = _t("ui.auction.unsold_reserve_not_met")
	if sold:
		outcome_s = (
			_t("ui.auction.won_by_you")
			if is_winner
			else (_t("ui.auction.sold_to", {"p0": _resolve_bidder_name(winner_id)}))
		)
	settled_info.add_child(_paper_label(_t("ui.auction.outcome", {"p0": outcome_s}), 17, Illustrated.INK))
	var hammer_s: String = HudReadouts.format_stones(hammer, _stone_fmt) if sold else _t("ui.auction.label")
	var hammer_txt: String = _t("ui.auction.hammer_price", {"p0": hammer_s})
	if sold:
		_add_lt_rtxt(settled_info, hammer_txt, hammer_s, 16, Illustrated.INK)
	else:
		settled_info.add_child(_paper_label(hammer_txt, 16, Illustrated.INK))

	# Structured Breakdown tooltip on Effective Fee (fee_eff)
	var fee_lbl := _UI.wlbl(
		card,
		_t("ui.auction.effective_house_fee_fee_eff_breakdown", {"p0": HudReadouts.format_stones(fee_eff, _stone_fmt)}),
		16,
		Illustrated.CINNABAR,
		&"",
		"LotSettledFeeBreakdown"
	)
	_UI.ctl(fee_lbl, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	var fee_bd: Dictionary = {
		"label": _t("ui.auction.auction_house_fee_fee_eff"),
		"total": float(fee_eff),
		"steps":
		[
			{"label": _t("ui.auction.hammer_price_2"), "op": "=", "value": float(hammer), "after": float(hammer)},
			{"label": _t("ui.auction.house_fee_rate_10"), "op": "x", "value": 0.10, "after": float(fee_eff)}
		],
	}
	TooltipLayer.set_tip(
		fee_lbl,
		{
			"id": "auction_fee_bd_" + str(st.get("lot_id", "")),
			"title": _t("ui.auction.effective_house_fee_fee_eff"),
			"fact": HudReadouts.format_stones_tooltip(fee_eff),
			"lines": HudReadouts.format_breakdown_steps(fee_bd, _stone_fmt, true)
		}
	)
	if is_consignor:
		card.add_child(
			_paper_label(
				_t("ui.auction.seller_net_payout", {"p0": HudReadouts.format_stones(seller_net, _stone_fmt)}),
				16,
				Illustrated.INK
			)
		)
		var esc_line: String = (
			_t(
				"ui.auction.escrow_deposit_released_credited_toward_fee",
				{"p0": HudReadouts.format_stones(listing_fee, _stone_fmt)}
			)
			if sold
			else _t(
				"ui.auction.escrow_deposit_forfeited_unsold_item_returne",
				{"p0": HudReadouts.format_stones(listing_fee, _stone_fmt)}
			)
		)
		card.add_child(_paper_label(esc_line, 16, AMBER_PAPER if not sold else Illustrated.INK))
	elif is_winner:
		card.add_child(
			_paper_label(
				_t("ui.auction.paid_from_purse", {"p0": HudReadouts.format_stones(hammer, _stone_fmt)}),
				16,
				Illustrated.INK
			)
		)
	if delivery == "claim_box":
		_UI.wlbl(
			card,
			_t("ui.auction.cargo_full_routed_to_place_claim_box_safe_ne", {"p0": pname}),
			16,
			AMBER_PAPER,
			&"",
			"LotSettledClaimBoxNotice"
		)
	elif delivery == "inventory":
		card.add_child(_paper_label(_t("ui.auction.delivery_added_directly_to_your_inventory"), 16, Illustrated.INK))
	elif is_consignor and sold:
		card.add_child(_paper_label(_t("ui.auction.delivery_net_proceeds_credited_to_your_purse"), 16, Illustrated.INK))

	# A5s Single Primary Advance Button
	var more_pending: bool = _has_pending_lots(v) and str(v.get("status", "")) == "open"
	var total_n: int = maxi(1, Array(v.get("lots", [])).size())
	var next_idx: int = int(Dictionary(v.get("live_state", {})).get("lot_idx", _settled_lot_number)) + 1
	var adv_label: String = (
		(_t("ui.auction.next_lot_of", {"p0": mini(next_idx, total_n), "p1": total_n}))
		if more_pending
		else _t("ui.auction.view_final_summary")
	)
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
	var sum_in: VBoxContainer = Illustrated.inset(ground_col, "")
	sum_in.get_parent().name = "FinalSummaryCard"
	sum_in.add_theme_constant_override(&"separation", 6)
	_section_header(
		sum_in,
		_t("ui.auction.final_settlement_summary_lots", {"p0": lots.size()}),
		UiSymbols.tex("win_news", colourblind)
	)
	var s_scroll := _UI.scroll(
		sum_in, "FinalSummaryScroll", ScrollContainer.SCROLL_MODE_SHOW_NEVER, ScrollContainer.SCROLL_MODE_AUTO, false
	)
	s_scroll.custom_minimum_size = Vector2(0, 180 if compact else 240)
	var rows_v := _UI.vbox(s_scroll, 5, "", true)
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
		var is_win: bool = winner_id != "" and winner_id == player_id
		if is_win and st_s == "sold":
			total_spent += hammer
		if is_cons and st_s == "sold":
			total_net += seller_net
			total_fees += fee_eff
		elif is_cons and st_s == "unsold":
			total_forfeited += fee_eff
		if delivery == "claim_box" and (is_win or is_cons):
			claim_box_cnt += 1
		var rc_panel := _UI.panel(
			rows_v, Illustrated.box(ROW_PAPER, Illustrated.BRASS_DIM, 1, 6.0, 3), "SummaryLot_" + lid, true
		)
		var rc_row := _UI.hbox(rc_panel, 8)
		var sum_ic: PanelContainer = _make_item_icon(str(lot.get("icon", "")), int(lot.get("rarity", 1)), 40, lot)
		rc_row.add_child(sum_ic)
		var rc := _UI.vbox(rc_row, 2, "", true)
		rc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var outcome_tag: String = _t("ui.auction.unsold")
		if st_s == "sold":
			outcome_tag = (
				_t("ui.auction.won") if is_win else (_t("ui.auction.sold") if is_cons else _t("ui.auction.passed"))
			)
		var amt_disp: String = HudReadouts.format_stones(hammer if st_s == "sold" else int(lot.get("reserve", 0)), _stone_fmt)
		var line1 := (
			"Lot %d · %s · %s · %s %s"
			% [
				i + 1,
				str(lot.get("name", lid)),
				outcome_tag,
				_t("ui.auction.hammer") if st_s == "sold" else _t("ui.auction.reserve"),
				amt_disp
			]
		)
		if is_cons and st_s == "sold":
			line1 += _t(
				"ui.auction.fee_net",
				{
					"p0": HudReadouts.format_stones(fee_eff, _stone_fmt),
					"p1": HudReadouts.format_stones(seller_net, _stone_fmt)
				}
			)
		elif st_s == "sold" and not is_win:
			line1 += _t("ui.auction.winner", {"p0": _resolve_bidder_name(winner_id)})
		var line1_row := _UI.hbox(rc, 6)
		var seal_tex: Texture2D = UiSymbols.ornament_texture(
			"seal_jade" if (st_s == "sold" and (is_win or is_cons)) else "seal_vermilion"
		)
		if seal_tex != null:
			var seal_ic := _UI.tex_rect(line1_row, seal_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
			_UI.ctl(seal_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		_add_lt_rtxt(line1_row, line1, amt_disp, 16, Illustrated.INK)
		if delivery == "claim_box" and (is_win or is_cons):
			rc.add_child(
				_paper_label(
					_t("ui.auction.routed_to_place_claim_box_safe_never_decays", {"p0": pname}), 16, AMBER_PAPER
				)
			)
		elif is_cons and st_s == "unsold" and fee_eff > 0:
			rc.add_child(
				_paper_label(
					_t(
						"ui.auction.escrow_deposit_forfeited_item_returned",
						{"p0": HudReadouts.format_stones(fee_eff, _stone_fmt), "p1": delivery}
					),
					16,
					AMBER_PAPER
				)
			)
		elif is_win and delivery == "inventory":
			rc.add_child(_paper_label(_t("ui.auction.delivered_to_inventory"), 16, Illustrated.GILT))

	# Aggregate Totals Bar
	var tot_row := _UI.hbox(sum_in, 6, "FinalSummaryTotalsRow")
	var tot_lt_tex: Texture2D = UiSymbols.tex("lt", colourblind)
	if tot_lt_tex != null:
		var tot_ic := _UI.tex_rect(tot_row, tot_lt_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		_UI.ctl(tot_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var tot_lbl := _paper_label(
		_t(
			"ui.auction.totals_spent_s_net_proceeds_s_fees_s_escrow",
			{
				"p0": HudReadouts.format_stones(total_spent, _stone_fmt),
				"p1": HudReadouts.format_stones(total_net, _stone_fmt),
				"p2": HudReadouts.format_stones(total_fees, _stone_fmt),
				"p3": HudReadouts.format_stones(total_forfeited, _stone_fmt)
			}
		),
		16,
		Illustrated.INK
	)
	tot_lbl.name = "FinalSummaryTotals"
	tot_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tot_row.add_child(tot_lbl)
	if claim_box_cnt > 0:
		_UI.wlbl(
			sum_in,
			_t("ui.auction.claim_box_notice_lot_s_waiting_in_place_clai", {"p0": claim_box_cnt, "p1": pname}),
			16,
			AMBER_PAPER,
			&"",
			"FinalSummaryClaimNotice"
		)

	# Optional Continental Auctions calendar summary when provided in view
	var cont_auc: Dictionary = Dictionary(v.get("continental_auctions", {}))
	var cont_list: Array = Array(cont_auc.get("auctions", []))
	if not cont_list.is_empty():
		var cal_in: VBoxContainer = Illustrated.inset(ground_col, "")
		cal_in.get_parent().name = "AuctionHouseContinentalCalendar"
		_section_header(
			cal_in,
			_t_or(
				"ui.market.continental_auctions_heading",
				"Continental Auctions ({open} Open · {ann} Announced)",
				"Đấu giá toàn đại lục ({open} đang mở · {ann} sắp mở)",
				{"open": int(cont_auc.get("open_count", 0)), "ann": int(cont_auc.get("announced_count", 0))}
			),
			UiSymbols.tex("sym_reward", colourblind)
		)
		for raw_ca in cont_list:
			if not (raw_ca is Dictionary):
				continue
			var ca: Dictionary = raw_ca as Dictionary
			var ca_id: String = str(ca.get("id", ""))
			var ca_venue: String = str(ca.get("venue", ca.get("place_name", ca_id)))
			var ca_arr: int = int(ca.get("arrival_seasons", -1))
			var ca_reach: bool = bool(ca.get("travel_reachable", ca_arr >= 0))
			var ca_in_time: bool = bool(ca.get("can_arrive_in_time", false))
			var ca_here: bool = bool(ca.get("is_here", false))
			var ca_watched: bool = bool(ca.get("watched", false))
			var crow := _UI.hbox(cal_in, 8, "AuctionCalRow_" + ca_id)
			var eta_s: String = ""
			var eta_col: Color = AMBER_PAPER
			if ca_here:
				eta_s = _t_or("ui.economy.auctions.eta_here", "At venue (0s)", "Tại điểm đấu giá (0 mùa)")
				eta_col = RosewoodTheme.semantic_good_paper()
			elif not ca_reach or ca_arr < 0:
				eta_s = _t_or("ui.economy.auctions.eta_unreachable", "Unreachable", "Không thể di chuyển tới")
				eta_col = Illustrated.CINNABAR
			elif ca_in_time:
				eta_s = _t_or("ui.economy.auctions.eta_can_arrive", "Arrival: {p0}s (In time)", "Di chuyển: {p0} mùa (Kịp giờ)", {"p0": ca_arr})
				eta_col = RosewoodTheme.semantic_good_paper()
			else:
				eta_s = _t_or("ui.economy.auctions.eta_too_far", "Arrival: {p0}s (Too late)", "Di chuyển: {p0} mùa (Không kịp)", {"p0": ca_arr})
				eta_col = AMBER_PAPER
			var clbl := _paper_label("%s · %s" % [ca_venue, eta_s], 15, eta_col)
			clbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			crow.add_child(clbl)
			var wbtn := _UI.btn(
				crow,
				_t_or("ui.economy.auctions.watching_btn", "Watching Auction", "Đang theo dõi") if ca_watched else _t_or("ui.economy.auctions.watch_btn", "Watch Auction", "Theo dõi đấu giá"),
				func(): action_requested.emit("watch_auction", [ca_id, not ca_watched]),
				"AuctionCalWatch_" + ca_id,
				&"",
				Vector2(0, 32),
				null,
				locked or ca_id == "",
				14
			)
			_UI.style_active_tab(wbtn, ca_watched, true)

	# A5f Single Primary Finish Auction Button (immediate exit; ask_leave() == false)
	var fin_b: Button = _make_action_btn(_t("ui.auction.finish_auction"), "FinishAuctionBtn", sum_in, "", true)
	fin_b.size_flags_horizontal = Control.SIZE_SHRINK_END
	fin_b.pressed.connect(func(): leave_decided.emit(true))
	_first_focus_ctl = fin_b


# --- Helpers ---------------------------------------------------------------------


func _bid_disabled_reason(
	is_consignor: bool, is_leader: bool, spendable: int, min_needed: int, _is_all_in: bool
) -> String:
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


func _format_locked_escrow_header(locked_escrow: int) -> String:
	return _t("ui.auction.locked_escrow_label", {"p0": HudReadouts.format_stones(locked_escrow, _stone_fmt)})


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


func _is_sealed_screen(v: Dictionary = view) -> bool:
	if bool(v.get("sealed_screen", false)):
		return true
	var ls: Dictionary = Dictionary(v.get("live_state", {}))
	return bool(ls.get("sealed_screen", false))


func _sealed_screen_label(uid: String, slot_idx: int = -1) -> String:
	var n: int = slot_idx + 1 if slot_idx >= 0 else 0
	if n <= 0:
		var ls: Dictionary = Dictionary(view.get("live_state", {}))
		var bidders: Array = Array(ls.get("bidders", []))
		for bi in bidders.size():
			if bidders[bi] is Dictionary and str((bidders[bi] as Dictionary).get("npc_id", "")) == uid:
				n = bi + 1
				break
	if n <= 0:
		n = 1
	return _t_or("ui.auction.silk_screen_moniker", "Silk Screen #{n}", "Màn Lụa #{n}", {"n": n})


func _specialty_category_label(cat_id: String) -> String:
	match cat_id:
		"artifact":
			return _t("ui.inv.tab_artifact")
		"cong_phap":
			return _t("ui.inv.tab_cong_phap")
		"diagram_manual":
			return _t("ui.inv.tab_diagram_manual")
		"pill":
			return _t("ui.inv.tab_pill")
		"treasure":
			return _t("ui.inv.tab_treasure")
		"talisman":
			return _t("ui.inv.tab_talisman")
		"phu_bao":
			return _t_or("ui.auction.specialty_phu_bao", "Talisman Treasure (Phù Bảo)", "Phù Bảo")
		"beast_egg":
			return _t("ui.inv.tab_beast_egg")
		"insect_brood":
			return _t("ui.inv.tab_insect_brood")
		"herb":
			return _t("ui.inv.tab_herb")
		"material":
			return _t("ui.inv.tab_material")
		_:
			return cat_id.replace("_", " ").capitalize()


func _stage1_fit_label(fit_code: String) -> String:
	match fit_code:
		"usable_fit":
			return _t_or("ui.item_card.fit_usable", "Usable Fit", "Hợp dùng")
		"collector":
			return _t_or("ui.item_card.fit_collector", "Collector", "Sưu tầm")
		"fodder":
			return _t_or("ui.item_card.fit_fodder", "Fodder", "Phụ liệu")
		_:
			return fit_code.replace("_", " ").capitalize()


func _build_lot_inline_pills(lot: Dictionary, prefix: String) -> Array[PanelContainer]:
	var pills: Array[PanelContainer] = []
	var dp_pct: float = float(lot.get("delta_power_pct", 0.0))
	var set_prog: String = str(lot.get("set_progress", "")).strip_edges()
	var matched_arts: int = int(lot.get("matched_arts_count", 0))
	var pwr_parts: PackedStringArray = PackedStringArray()
	if absf(dp_pct) >= 0.05:
		var arrow: String = "▲ +" if dp_pct > 0.0 else "▼ "
		pwr_parts.append(
			_t_or(
				"ui.item_card.pill_power_delta",
				"{arrow}{pct}% Power",
				"{arrow}{pct}% Chiến lực",
				{"arrow": arrow, "pct": "%.1f" % dp_pct}
			)
		)
	if set_prog != "":
		pwr_parts.append(_t_or("ui.item_card.pill_set_progress", "Set {prog}", "Bộ {prog}", {"prog": set_prog}))
	if pwr_parts.is_empty() and matched_arts > 0:
		pwr_parts.append(_t_or("ui.item_card.pill_matched_arts", "{n} Arts", "{n} Công pháp", {"n": matched_arts}))
	if not pwr_parts.is_empty():
		var is_pos: bool = dp_pct > 0.05 or (absf(dp_pct) < 0.05 and (set_prog != "" or matched_arts > 0))
		var is_neg: bool = dp_pct < -0.05
		var bg: Color = ROSEWOOD_BG
		var bd: Color = Illustrated.BRASS
		var fg: Color = Illustrated.BONE
		if is_pos:
			bg = Color("#122B42") if colourblind else Color("#173623")
			bd = Color("#5AB4E8") if colourblind else Color("#55C280")
			fg = Color("#E2F4FF") if colourblind else Color("#DCFAEA")
		elif is_neg:
			bg = Color("#42200C") if colourblind else Color("#3D1619")
			bd = Color("#F08A38") if colourblind else Color("#E06668")
			fg = Color("#FFEAD6") if colourblind else Color("#FFE5E5")
		var p1: PanelContainer = _UI.pill(
			" · ".join(pwr_parts), bg, bd, fg, 16, 6.0, 1.0, &"", prefix + "PowerPill"
		)
		p1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pills.append(p1)
	var fit_code: String = str(lot.get("stage1_fit", "")).strip_edges()
	if fit_code != "":
		var f_bg: Color = ROSEWOOD_BG
		var f_bd: Color = Illustrated.BRASS_DIM
		var f_fg: Color = Illustrated.BONE
		if fit_code == "usable_fit":
			f_bg = Color("#122B42") if colourblind else Color("#173623")
			f_bd = Color("#5AB4E8") if colourblind else Color("#55C280")
			f_fg = Color("#E2F4FF") if colourblind else Color("#DCFAEA")
		elif fit_code == "collector":
			f_bg = Color("#342410")
			f_bd = Color("#E8C166")
			f_fg = Color("#FFF0C4")
		var p2: PanelContainer = _UI.pill(
			_stage1_fit_label(fit_code), f_bg, f_bd, f_fg, 16, 6.0, 1.0, &"", prefix + "FitPill"
		)
		p2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pills.append(p2)
	return pills


func _add_lot_item_card_inspector(lot_in: VBoxContainer, cd: Dictionary) -> void:
	var card_col := _UI.vbox(null, 4, "AuctionLotItemCardBody", true)
	var cmp_v: Variant = cd.get("compare", null)
	if cmp_v is Dictionary and not (cmp_v as Dictionary).is_empty():
		card_col.add_child(ItemCardView.build_compare(cmp_v as Dictionary, 0.0, compact, colourblind, _loc()))
	ItemCardView.populate_body(card_col, cd, 0.0, compact, false, colourblind, _loc())
	var footer: Control = ItemCardView.build_footer(cd, 0.0, compact, colourblind, _loc())
	if footer != null:
		card_col.add_child(footer)
	if card_col.get_child_count() == 0:
		card_col.free()
		return
	_UI.rule(lot_in, Color(Illustrated.BRASS_DIM, 0.65), 1.0, "LotItemCardDivider")
	var sc := ScrollContainer.new()
	sc.name = "CurrentLotItemCardScroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.follow_focus = true
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.custom_minimum_size = Vector2(0.0, 110.0 if compact else 170.0)
	sc.add_child(card_col)
	lot_in.add_child(sc)
	_UI.add_scroll_fade(sc)
	_UI.sync_scroll_fade(sc)


func _resolve_bidder_name(uid: String) -> String:
	if uid == "":
		return _t("ui.auction.none")
	var player_id: String = str(view.get("player_id", ""))
	if _is_sealed_screen() and uid != player_id:
		return _sealed_screen_label(uid)
	var names: Dictionary = Dictionary(view.get("bidder_names", {}))
	if names.has(uid):
		return str(names[uid])
	var ls: Dictionary = Dictionary(view.get("live_state", {}))
	for raw_b in Array(ls.get("bidders", [])):
		if raw_b is Dictionary and str((raw_b as Dictionary).get("npc_id", "")) == uid:
			return str((raw_b as Dictionary).get("name", uid))
	return uid


func _make_action_btn(text: String, node_name: String, parent: Control, reason: String, is_primary: bool) -> Button:
	var b := _UI.btn(null, text, Callable(), node_name, &"", Vector2(96, 36), null, false, 16)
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
		var wrap := _UI.hbox(parent, 6, "LockedActionRow_" + node_name)
		wrap.add_child(b)
		var badge: PanelContainer = lock_badge(tip)  # 16 px LockBadge
		wrap.add_child(badge)
		b.set_meta(&"lock_badge", badge)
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
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.physical_keycode == KEY_F:
			if _lot_search_input != null and is_instance_valid(_lot_search_input):
				_lot_search_input.grab_focus()
				_lot_search_input.select_all()
				get_viewport().set_input_as_handled()
				return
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
	var p := _UI.panel(parent, Illustrated.box(Color("#EFE2BE"), ink, 2, 6.0, 3), node_name)
	p.add_child(_paper_label(text, 16, ink))


func _section_header(
	parent: Control, title: String, icon_tex: Texture2D = null, trailing_ctrl: Control = null
) -> HBoxContainer:
	var row: HBoxContainer = Illustrated.brass_section_header(parent, title, icon_tex, trailing_ctrl)
	var title_lbl: Label = row.find_child("HeaderTitle", false, false) as Label
	if title_lbl != null:
		title_lbl.add_theme_font_size_override(&"font_size", 16)
		_UI.apply_surface_ink(title_lbl, &"paper", true)
	return row


func _make_medallion_pill(
	parent: Control,
	icon_tex: Texture2D,
	text: String,
	bg: Color,
	border: Color,
	text_col: Color,
	fs: int = 16,
	icon_px: int = 15,
	ctl_name: String = ""
) -> PanelContainer:
	var p := _UI.panel(parent, _UI.sb(bg, border, 1, 3, 6.0, 2.0), ctl_name)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var row := _UI.hbox(p, 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_tex != null:
		var ic := _UI.tex_rect(row, icon_tex, Vector2(icon_px, icon_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		_UI.ctl(ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var l := _UI.lbl(row, text, fs, text_col)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.accessibility_name = text
	return p


static func _paper_label(text: String, px: int, color: Color) -> Label:
	var l := _UI.wlbl(null, text, px, color)
	if color == Illustrated.INK:
		_UI.apply_surface_ink(l, &"paper", false)
	elif color == Illustrated.GILT:
		_UI.apply_surface_ink(l, &"paper", true)
	return l


static func _inline_label(text: String, px: int, color: Color) -> Label:
	var l := _UI.lbl(null, text, px, color)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l


## Primary Antique Gold plaque style for auction commits (zero Cinnabar #84191B; >= 7:1 contrast).
static func _style_gold_button(b: Button) -> void:
	_UI.style_gold_btn(b)


static func _make_status_pill(text: String) -> PanelContainer:
	return _UI.status_pill(text)


static func _style_card_button(b: Button, selected: bool, disabled_look: bool) -> void:
	var sb := _UI.sb(
		ROW_PAPER_SEL if selected else (ROW_PAPER_DIS if disabled_look else ROW_PAPER),
		Color("#B58932") if selected else Illustrated.BRASS_DIM,
		2 if selected else 1,
		3
	)
	var hov := _UI.sb_dup(sb, ROW_PAPER_SEL, Color("#B58932"))
	_UI.apply_btn_styles(b, sb, hov, hov)


static func _style_wood_button(b: Button, active: bool) -> void:
	_UI.style_wood_btn(b, active)


func _set_btn_icon(b: Button, sym_id: String, px: int = 16) -> void:
	var t: Texture2D = UiSymbols.tex(sym_id, colourblind)
	if t != null:
		b.icon = t
		b.add_theme_constant_override(&"icon_max_width", px)


func _inject_lt_before(plain: String, needle: String, px: int = 15) -> String:
	var escaped: String = UiSymbols.escape_bbcode(plain)
	var lt_bb: String = UiSymbols.bb("lt", px, colourblind)
	if lt_bb == "":
		return escaped
	var esc_needle: String = UiSymbols.escape_bbcode(needle)
	if esc_needle != "":
		var pos: int = escaped.find(esc_needle)
		if pos >= 0:
			return "%s%s %s" % [escaped.substr(0, pos), lt_bb, escaped.substr(pos)]
	return "%s %s" % [lt_bb, escaped]


func _add_lt_rtxt(
	parent: Control, plain: String, needle: String, fs: int, color: Color, node_name: String = ""
) -> RichTextLabel:
	return _UI.rtxt(parent, _inject_lt_before(plain, needle, 15), fs, color, true, node_name, true, plain)


func _decorate_banner_lt(plain: String, _fs: int = 16) -> String:
	var escaped: String = UiSymbols.escape_bbcode(plain)
	var lt_bb: String = UiSymbols.bb("lt", 15, colourblind)
	if lt_bb == "":
		return escaped
	var re := RegEx.new()
	re.compile("((?:to|for|\\+)\\s*)(\\d[\\d.,]*)")
	var out: String = ""
	var cursor: int = 0
	for m in re.search_all(escaped):
		var st_i: int = m.get_start()
		var en_i: int = m.get_end()
		out += escaped.substr(cursor, st_i - cursor)
		out += "%s%s %s" % [m.get_string(1), lt_bb, m.get_string(2)]
		cursor = en_i
	out += escaped.substr(cursor)
	return out


func _make_leading_ribbon(status_text: String, bid_str: String) -> PanelContainer:
	var p := _UI.panel(null, _UI.sb(Color("#523614"), Color("#E6C068"), 2, 3, 7.0, 1.0), "LeadingRibbon")
	_UI.ctl(p, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var row := _UI.hbox(p, 4)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var star_tex: Texture2D = UiSymbols.tex("badge_star_dao", colourblind)
	if star_tex != null:
		var st_ic := _UI.tex_rect(row, star_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		_UI.ctl(st_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var bb: String = _inject_lt_before(status_text, bid_str, 15)
	var r: RichTextLabel = _UI.rtxt(row, "[b]%s[/b]" % bb, 16, Color("#FFF5D6"), false, "LeadingRibbonText", false, status_text)
	r.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.accessibility_name = status_text
	return p


static func _resolve_rival_realm_index(b_info: Dictionary, realm_s: String) -> int:
	var port: Variant = b_info.get("portrait", null)
	if port is Dictionary and (port as Dictionary).has("realm"):
		var r: int = int((port as Dictionary).get("realm", -1))
		if r >= 0 and r < UiSymbols.REALM_IDS.size():
			return r
	var rid: String = UiSymbols.realm_id_from_text(realm_s)
	return UiSymbols.REALM_IDS.find(rid) if rid != "" else -1


func _make_item_icon(icon_path: String, rarity: int, px: int, item: Dictionary = {}) -> PanelContainer:
	var socket_bg: Color = ICON_SOCKET_BG_HI if rarity >= 4 else ICON_SOCKET_BG
	var rim_col: Color = Illustrated.BRASS.lerp(RosewoodTheme.rarity_bar_color(rarity, colourblind), 0.45)
	var frame := _UI.panel(null, Illustrated.box(socket_bg, rim_col, 2, 2.0, 3))
	_UI.ctl(
		frame,
		{"min": Vector2(px + 6, px + 6), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	var is_flat_sticker: bool = (
		icon_path.contains("/icons/symbols/sym_") or icon_path.contains("/icons/ui/status_")
	)
	var tex: Texture2D = null if is_flat_sticker else Illustrated.tex(icon_path)
	if tex == null or PlaceholderArt.is_placeholder(tex):
		tex = _fallback_item_icon_tex(item)
	var tr := _UI.tex_rect(
		frame,
		tex if tex != null else PlaceholderArt.texture(),
		Vector2(px, px),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED if tex != null else TextureRect.STRETCH_TILE
	)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return frame


func _fallback_item_icon_tex(item: Dictionary) -> Texture2D:
	var raw_k: String = str(item.get("kind", ""))
	if raw_k == "" and item.get("item", null) is Dictionary:
		raw_k = str((item["item"] as Dictionary).get("kind", ""))
	var sym_id: String = ""
	match raw_k:
		"artifact_blueprint", "do_pho", "cong_phap":
			sym_id = "item:cong_phap_kim"
		"talisman_pattern", "talisman":
			sym_id = "item:talisman_pha_canh"
		"diagram_manual", "tran_do":
			sym_id = "item:diagram_manual"
		"pill":
			sym_id = "item:pill_hoi_xuan_dan"
		"storage":
			sym_id = "item:artifact_nhan"
		"artifact":
			sym_id = "item:artifact_phi_kiem"
		"treasure":
			sym_id = "item:treasure_cuu_chuyen_dinh_hon_chau"
		"beast_egg":
			sym_id = "good:class_beast1"
		"insect_brood":
			sym_id = "insect:bich_doc"
		"herb":
			sym_id = "good:class_herb1"
		"material":
			sym_id = "good:class_ore1"
		_:
			sym_id = "badge_star_dao"
	var t: Texture2D = UiSymbols.tex(sym_id, colourblind)
	return t if t != null else UiSymbols.tex("badge_star_dao", colourblind)


func _rarity_colour(r: int, surface: String = "paper") -> Color:
	var st: Dictionary = LinkStyle.style_of("item", str(r), surface)
	return st.colour if st.colour is Color else (Illustrated.INK if surface == "paper" else Illustrated.BRASS)


func _rarity_word(r: int) -> String:
	return str(
		cfg.get("rarity_words", {"1": "Phàm", "2": "Hạ", "3": "Trung", "4": "Thượng", "5": "Cực", "6": "Thánh"}).get(
			str(r), "r%d" % r
		)
	)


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
			"lot_id": "lot_1",
			"item_id": "it_sword_1",
			"name": "Huyền Kim Phi Kiếm",
			"kind": "artifact",
			"rarity": 5,
			"tier": 2,
			"source": "house",
			"consignor_id": "",
			"is_player_consignor": false,
			"v_appraised": 6960,
			"reserve": 6000,
			"listing_fee": 0,
			"reserved_listing_fee": 0,
			"status": "pending",
			"icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
			"text": "Unique Tier-2 Grade-4 metal flying sword from the Lạc Hà Pavilion House vault."
		},
		{
			"lot_id": "lot_2",
			"item_id": "it_manual_2",
			"name": "Thái Ất Kiếm Quyết",
			"kind": "cong_phap",
			"rarity": 4,
			"tier": 2,
			"source": "player",
			"consignor_id": "player",
			"is_player_consignor": true,
			"v_appraised": 6960,
			"reserve": 6000,
			"listing_fee": 139,
			"reserved_listing_fee": 139,
			"status": "pending",
			"icon": "res://assets/icons/items/cong_phap_kim.png",
			"text": "Player-consigned sword cultivation manual (Consignor Spectator lot)."
		},
		{
			"lot_id": "lot_3",
			"item_id": "it_ring_3",
			"name": "Hàn Ngọc Trữ Vật Giới",
			"kind": "storage",
			"rarity": 4,
			"tier": 2,
			"source": "npc",
			"consignor_id": "npc_tran",
			"is_player_consignor": false,
			"v_appraised": 9900,
			"reserve": 8910,
			"listing_fee": 0,
			"reserved_listing_fee": 0,
			"status": "pending",
			"icon": "res://assets/icons/items/artifact_nhan.png",
			"text": "R4 storage ring (1,000 wt capacity) consigned by a Core Formation elder.",
		},
	]
	var bidders: Array = [
		{
			"npc_id": "npc_ly",
			"name": "Lý Thanh Phong",
			"realm_label": "Kết Đan · Elder",
			"sect_id": "sect_sword",
			"sect_name": "Thanh Kiếm Tông",
			"sect_support": 2400,
			"attitude": 18,
			"passed": false,
			"portrait": {
				"id": "npc_ly",
				"sex": "m",
				"look": "prime",
				"dress": "minor_chinh",
				"tier": "high",
				"alive": true,
				"realm": 2,
				"age": 180
			}
		},
		{
			"npc_id": "npc_tran",
			"name": "Trần Bạch Hạc",
			"realm_label": "Kết Đan",
			"sect_id": "",
			"sect_name": "",
			"sect_support": 0,
			"attitude": 0,
			"passed": false,
			"portrait": {
				"id": "npc_tran",
				"sex": "m",
				"look": "elder",
				"dress": "loose",
				"tier": "high",
				"alive": true,
				"realm": 2,
				"age": 390
			}
		},
		{
			"npc_id": "npc_mac",
			"name": "Mạc Vô Ngân",
			"realm_label": "Nguyên Anh · Elder",
			"sect_id": "sect_ice",
			"sect_name": "Băng Tâm Các",
			"sect_support": 0,
			"attitude": -25,
			"passed": true,
			"portrait": {
				"id": "npc_mac",
				"sex": "f",
				"look": "prime",
				"dress": "bang_tam",
				"tier": "high",
				"alive": true,
				"realm": 3,
				"age": 420
			}
		},
		{
			"npc_id": "npc_to",
			"name": "Tô Minh",
			"realm_label": "Trúc Cơ · Rogue",
			"sect_id": "",
			"sect_name": "",
			"sect_support": 0,
			"attitude": 0,
			"passed": true,
			"portrait": {
				"id": "npc_to",
				"sex": "m",
				"look": "youth",
				"dress": "loose",
				"tier": "low",
				"alive": true,
				"realm": 1,
				"age": 38
			}
		},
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
		"bidder_names":
		{"npc_ly": "Lý Thanh Phong", "npc_tran": "Trần Bạch Hạc", "npc_mac": "Mạc Vô Ngân", "npc_to": "Tô Minh"},
		"lots": lots,
		"live_state":
		{
			"active": true,
			"lot_idx": 0,
			"leader_id": "npc_ly",
			"current_bid": 6300,
			"player_passed": false,
			"is_consignor_spectator": false,
			"bidders": bidders,
			"log":
			[
				{"bidder_id": "player", "amount": 6000, "all_in": false},
				{"bidder_id": "npc_ly", "amount": 6300, "all_in": false}
			]
		},
		"resolved_lots": [],
		"banner_text": "Outbid! Lý Thanh Phong raised to 6,300 (+315 min step)",
	}
	match variant:
		"all_in":
			base["player_stones"] = 6450  # 6300 < 6450 < 6615 -> All-In strictly eligible!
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
				"lot_id": "lot_2",
				"item_id": "it_manual_2",
				"status": "sold",
				"hammer": 7560,
				"fee_eff": 756,
				"seller_net": 6804,
				"winner_id": "npc_ly",
				"delivery": "claim_box",
				"listing_fee": 139
			}
		"concluded":
			base["status"] = "settled"
			base["phase_override"] = "concluded"
			base["banner_text"] = "Auction Concluded — Lạc Hà Đấu Giá Hội (3 of 3 lots settled)"
			base["lots"][0]["status"] = "sold"
			base["lots"][1]["status"] = "sold"
			base["lots"][2]["status"] = "sold"
			base["resolved_lots"] = [
				{
					"lot_id": "lot_1",
					"item_id": "it_sword_1",
					"status": "sold",
					"hammer": 8200,
					"fee_eff": 0,
					"seller_net": 0,
					"winner_id": "npc_mac",
					"delivery": "npc_inventory"
				},
				{
					"lot_id": "lot_2",
					"item_id": "it_manual_2",
					"status": "sold",
					"hammer": 7560,
					"fee_eff": 756,
					"seller_net": 6804,
					"winner_id": "npc_ly",
					"delivery": "npc_inventory"
				},
				{
					"lot_id": "lot_3",
					"item_id": "it_ring_3",
					"status": "sold",
					"hammer": 11000,
					"fee_eff": 0,
					"seller_net": 0,
					"winner_id": "player",
					"delivery": "claim_box"
				}
			]
	return base
