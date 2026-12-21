class_name BarterWindow
extends GameWindow
## Direct NPC Barter Z6 Side Panel (0.62 width, max 2-level nesting from CharacterWindow -> Trade):
## - Tab 1: Tier-1 Spare Goods (#30 _exec_trade, neutral att >= 0, clamped haggle [0.84x buy, 0.792x sell],
##   raw 1.10x/0.90x & linh_thach_khoang fixed 9/7 exemptions, AC-TG-45 cargo refusal + [Inventory >]).
## - Tab 2: Tier-2 Barter Tray (Dĩ Vật Dịch Vật, warm +10 non-unique / friendly +30 unique, #30 Rule 9
##   equipped exclusion, bidirectional Spirit Stone boot updating the dark-recessed-trough Fairness Meter live
##   WITHOUT invalidating mirror appraisal cache, tray edits arming #6E4600 Stale badge & disabling Commit,
##   non-blocking off-thread GameQuery.appraise_barter via MapScreen's single BackgroundCall, Cancel-first
##   merged Confirm in place).
##
## Architectural contracts:
## - ADR-0005: Every tooltip registers via TooltipLayer.set_tip() (zero built-in tooltips).
## - ADR-0006: Pure presentation view built strictly from GameQuery deep copies; zero WorldDB/session/RNG reads.
## - ADR-0010: AccessKit live regions use AccessibilityServer.AccessibilityLiveMode; IME-safe boot SpinBox.
## - ADR-0013: Structured Breakdown.to_dict().steps via HudReadouts.format_breakdown_steps() only.
## - Art Bible §4: Fairness Meter fill sits strictly inside #1B120C/#2A1A12 dark recessed trough (>= 3:1);
##   #6E4600 amber on parchment; zero Cinnabar #84191B on buttons or dark wood; strictly <= 1 primary gold
##   CommitButton per active footer; >= 16 px panel text/badges; >= 32x32 layout px hit targets.

## Emitted when the player switches between Tier-1 Spare Goods and Tier-2 Barter Tray.

signal tab_selected(tab_id: String)
## Emitted when the player toggles a presentation setting (e.g. spirit_stone_format).
signal setting_changed(key: String, value: Variant)

const TABS := ["tier1", "tier2"]

const AMBER_PAPER := Color("#6E4600")
const ROSEWOOD_BG := Color("#2A1A12")
const ROSEWOOD_DARK := Color("#1B120C")
const ICON_SOCKET_BG := Color("#362519")
const ICON_SOCKET_BG_HI := Color("#4A3525")
const ROW_PAPER := Color("#E5D7B4")
const ROW_PAPER_SEL := Color("#EFE2BE")
const ROW_PAPER_DIS := Color("#D8C9A6")
const METER_ACCEPT := Color("#5BD66B")
const METER_CLOSE := Color("#C9963A")
const METER_SHORT := Color("#E5384F")

const MANUAL_RESALE_WARN := "Market-bought manual (max 0.55× resale)"
const ELIXIR_CAP_NOTE := "0.79× private-elixir NPC cap"
const RULE9_NOTE := "Equipped items are never offered"
const ZERO_CASH_NOTE := "NPC has 0 disposable Spirit Stones — item-for-item barter only"
const FIRST_USE_HINT := "Middle-click or rest to pin; hover highlighted terms"

## ui_windows.json config (rarity_words, etc.).
var cfg: Dictionary = {}
## Reduced motion flag propagated from PlayerSettings.
var reduced_motion: bool = false
## Colourblind flag propagated from PlayerSettings.
var colourblind: bool = false

var _tab: String = "tier2"
var _npc_id: String = ""
var _stone_fmt: String = "plain"
var _appraising: bool = false
var _appraisal: Dictionary = {}
var _appraisal_stale: bool = false
var _selected_player_ids: Array[String] = []
var _selected_npc_ids: Array[String] = []
var _boot_dir: String = "none"  # "none" | "player_to_npc" | "npc_to_player"
var _boot_amt: int = 0
var _t1_selected_id: String = ""
var _t1_selected_side: String = ""  # "buy" | "sell"
var _t1_qty: int = 1
var _armed: Dictionary = {}  # {action, args, lines: Array[String], confirm_label, trigger_focus_name}
var _announce := Label.new()
var _tab_buttons: Dictionary = {}  # tab_id -> Button
var _t1_rows: Dictionary = {}  # "buy:<id>" | "sell:<id>" -> Button
var _t2_cards: Dictionary = {}  # "p:<id>" | "n:<id>" -> Button
var _first_focus_ctl: Control = null
var _boot_spin: SpinBox = null
var _boot_dir_player_btn: Button = null
var _boot_dir_npc_btn: Button = null
var _match_balance_btn: Button = null
var _propose_btn: Button = null
var _commit_barter_btn: Button = null
var _fairness_fill: ColorRect = null
var _fairness_trough: PanelContainer = null
var _fairness_verdict_lbl: Label = null
var _fairness_verdict_icon: TextureRect = null
var _fairness_detail_lbl: Label = null
var _fairness_detail_icon: TextureRect = null
var _appraisal_status_lbl: Label = null
var _spin_icon_lbl: Label = null
var _spin_angle: float = 0.0
var _updating_boot_ui: bool = false
var _search_text: String = ""
var _search_input: LineEdit = null
var _inspected_t2_side: String = ""  # "player" | "npc"
var _inspected_t2_id: String = ""


func _init() -> void:
	super._init()
	_announce.name = "BarterLiveRegion"
	_announce.visible = true
	_announce.modulate.a = 0.0
	_UI.ctl(_announce, {"mf": Control.MOUSE_FILTER_IGNORE, "fm": Control.FOCUS_NONE, "min": Vector2(1.0, 1.0)})
	_announce.size = Vector2(1.0, 1.0)
	_announce.position = Vector2(-10000.0, -10000.0)
	_announce.accessibility_live = AccessibilityServer.LIVE_POLITE
	_a11y_host.add_child(_announce)


## Window kind identifier for WindowHost routing (`"barter"`).
func kind() -> String:
	return "barter"


## Requests hiding the bottom action bar when empty.
func hide_empty_bar() -> bool:
	return true


## Localized title naming the barter counterparty, realm, and archetype (or read-only state).
func window_title(v: Dictionary) -> String:
	if bool(v.get("gone", false)) or not bool(v.get("ok", true)):
		return _t("ui.barter.barter_read_only")
	var nm: String = str(v.get("npc_name", _t("ui.barter.cultivator")))
	var realm: String = Loc.en_realm(str(v.get("npc_realm", "")), _loc())
	var arch: String = str(v.get("npc_archetype", ""))
	var meta: String = ""
	if realm != "" and arch != "":
		meta = " (%s · %s)" % [realm, arch]
	elif realm != "":
		meta = " (%s)" % realm
	var ro_suffix: String = ""
	if not bool(v.get("npc_alive", true)):
		ro_suffix = " · " + _t("ui.barter.deceased")
	elif not bool(v.get("is_here", true)):
		ro_suffix = " · " + _t("ui.barter.read_only")
	return _t("ui.barter.barter", {"p0": nm, "p1": meta, "p2": ro_suffix})


## Current NPC id displayed in this window.
func npc_id() -> String:
	return _npc_id


## Active tab id ("tier1" or "tier2").
func active_tab() -> String:
	return _tab


## Current Spirit Stone display format ("plain" | "graded").
func stone_format() -> String:
	return _stone_fmt


## True while an off-thread appraisal BackgroundCall is running.
func is_appraising() -> bool:
	return _appraising


## True when tray items changed after the latest appraisal.
func is_appraisal_stale() -> bool:
	return _appraisal_stale


## True when a Confirm in place prompt is armed.
func is_confirm_armed() -> bool:
	return not _armed.is_empty()


## Current boot direction ("none" | "player_to_npc" | "npc_to_player").
func boot_direction() -> String:
	return _boot_dir


## Current boot amount.
func boot_amount() -> int:
	return _boot_amt


## Selected player item ids on Tier-2 tray.
func selected_player_ids() -> Array[String]:
	return _selected_player_ids.duplicate()


## Selected NPC item ids on Tier-2 tray.
func selected_npc_ids() -> Array[String]:
	return _selected_npc_ids.duplicate()


## Active Tier-1 selection id.
func tier1_selected_id() -> String:
	return _t1_selected_id


## Active Tier-1 quantity.
func tier1_qty() -> int:
	return _t1_qty


## Switches between Tier-1 Spare Goods and Tier-2 Barter Tray.
func set_tab(tab_id: String) -> void:
	if not TABS.has(tab_id) or _tab == tab_id:
		return
	_tab = tab_id
	_armed = {}
	_rebuild()
	tab_selected.emit(_tab)


## Updates display format ("plain" | "graded") from PlayerSettings without emitting setting_changed.
func apply_stone_format(mode: String) -> void:
	var norm: String = "graded" if mode == "graded" else "plain"
	if _stone_fmt == norm:
		return
	_stone_fmt = norm
	if not view.is_empty():
		view["spirit_stone_format"] = _stone_fmt
		_rebuild()


## Sets the off-thread "Appraising…" busy indicator (MapScreen BackgroundCall guard).
func set_appraising(active: bool) -> void:
	if _appraising == active:
		return
	_appraising = active
	if not view.is_empty():
		_rebuild()


## Applies a completed off-thread GameQuery.appraise_barter result without touching session/RNG.
func apply_appraisal(result: Dictionary) -> void:
	_appraising = false
	_appraisal = result.duplicate(true)
	_appraisal_stale = false
	# Clamp existing boot amount to the newly appraised cap
	var max_b: int = _active_boot_cap()
	if _boot_amt > max_b:
		_boot_amt = max_b
	if _boot_dir == "npc_to_player" and _npc_boot_max() <= 0:
		_boot_dir = "none"
		_boot_amt = 0
	_armed = {}
	_rebuild()
	var eval_state: Dictionary = _compute_fairness()
	if bool(eval_state.get("has_fresh", false)):
		if bool(eval_state.get("accepted", false)):
			_announce_polite(
				_t(
					"ui.barter.appraisal_ready_will_accept_your_offer_value",
					{"p0": HudReadouts.format_stones_tooltip(float(eval_state.v_recv))}
				)
			)
		else:
			_announce_polite(
				_t(
					"ui.barter.appraisal_ready_short_by",
					{"p0": HudReadouts.format_stones_tooltip(float(eval_state.shortfall))}
				)
			)
	elif str(_appraisal.get("message", "")) != "":
		_announce_polite(str(_appraisal.get("message", "")))


## Clears Tier-2 tray and appraisal after a committed Barter exchange.
func on_barter_committed() -> void:
	_selected_player_ids.clear()
	_selected_npc_ids.clear()
	_boot_dir = "none"
	_boot_amt = 0
	_appraisal = {}
	_appraisal_stale = false
	_armed = {}
	_appraising = false


## Resets the Tier-2 Barter tray cleanly.
func reset_tray() -> void:
	_selected_player_ids.clear()
	_selected_npc_ids.clear()
	_inspected_t2_side = ""
	_inspected_t2_id = ""
	_boot_dir = "none"
	_boot_amt = 0
	_appraisal = {}
	_appraisal_stale = false
	_armed = {}
	_rebuild()


## Toggles a player Tier-2 item in/out of Your Offer; flags appraisal Stale if already appraised.
func toggle_player_item(item_id: String) -> void:
	if _appraising or item_id == "":
		return
	var idx: int = _selected_player_ids.find(item_id)
	if idx >= 0:
		_selected_player_ids.remove_at(idx)
		if _inspected_t2_side == "player" and _inspected_t2_id == item_id:
			_inspected_t2_side = ""
			_inspected_t2_id = ""
	else:
		_selected_player_ids.append(item_id)
		_inspected_t2_side = "player"
		_inspected_t2_id = item_id
	_on_tray_mutated()


## Toggles an NPC Tier-2 item in/out of Their Unequipped Surplus; flags appraisal Stale if already appraised.
func toggle_npc_item(item_id: String) -> void:
	if _appraising or item_id == "":
		return
	var idx: int = _selected_npc_ids.find(item_id)
	if idx >= 0:
		_selected_npc_ids.remove_at(idx)
		if _inspected_t2_side == "npc" and _inspected_t2_id == item_id:
			_inspected_t2_side = ""
			_inspected_t2_id = ""
	else:
		_selected_npc_ids.append(item_id)
		_inspected_t2_side = "npc"
		_inspected_t2_id = item_id
	_on_tray_mutated()


## Focuses a Tier-2 item in the Selected-Item PoE2 ItemCardView inspector without mutating tray selection.
func inspect_tier2_item(item_id: String, side: String = "npc") -> void:
	_inspected_t2_id = item_id
	_inspected_t2_side = "player" if side == "player" else "npc"
	_rebuild()


## Selects a Tier-1 Spare Goods item ("buy" from NPC or "sell" to NPC).
func select_tier1_item(item_id: String, side: String) -> void:
	_t1_selected_id = item_id
	_t1_selected_side = side
	_t1_qty = 1
	_armed = {}
	_rebuild()


## Sets Tier-1 trade quantity (clamped cleanly on rebuild).
func set_tier1_qty(q: int) -> void:
	_t1_qty = maxi(1, q)
	_armed = {}
	_rebuild()


## Sets boot direction ("player_to_npc" | "npc_to_player" | "none") LIVE without marking appraisal stale!
func set_boot_direction(dir: String) -> void:
	var norm: String = dir if dir in ["player_to_npc", "npc_to_player"] else "none"
	if norm == "npc_to_player" and _npc_boot_max() <= 0:
		return
	_boot_dir = norm
	_boot_amt = clampi(_boot_amt, 0, _active_boot_cap())
	_armed = {}
	_sync_live_boot_and_fairness()


## Sets boot amount LIVE without invalidating the mirror appraisal cache or marking appraisal stale!
func set_boot_amount(amount: int) -> void:
	var cap: int = _active_boot_cap()
	_boot_amt = clampi(amount, 0, cap)
	if _boot_amt > 0 and _boot_dir == "none":
		_boot_dir = "player_to_npc"
	_armed = {}
	_sync_live_boot_and_fairness()


## Auto-sets boot direction and clamped amount to match the appraised balance LIVE (no stale flag!).
func match_balance() -> void:
	if _appraisal.is_empty():
		return
	var v_recv: int = int(_appraisal.get("v_npc_received", 0))
	var v_ask: int = int(_appraisal.get("v_npc_ask_total", 0))
	var delta: int = v_recv - v_ask
	if delta < 0:
		_boot_dir = "player_to_npc"
		_boot_amt = mini(-delta, _player_boot_max())
	elif delta > 0 and _npc_boot_max() > 0:
		_boot_dir = "npc_to_player"
		_boot_amt = mini(delta, _npc_boot_max())
	else:
		_boot_dir = "none"
		_boot_amt = 0
	_armed = {}
	_sync_live_boot_and_fairness()


## True while a text or numeric field has focus or Vietnamese IME composition is active (ADR-0010).
static func is_text_input_active(owner_ctl: Control) -> bool:
	return InputGuards.is_control_text_input(owner_ctl)


## Refreshes localized barter tabs, fairness labels, and ledger rows in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		super.show_view(view, "", locked)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Clears cross-session barter offer, appraisal, boot, armed confirm, and widget refs on Load / New Game.
func reset_session() -> void:
	_tab = "tier2"
	_npc_id = ""
	_appraising = false
	_appraisal.clear()
	_appraisal_stale = false
	_selected_player_ids.clear()
	_selected_npc_ids.clear()
	_boot_dir = "none"
	_boot_amt = 0
	_t1_selected_id = ""
	_t1_selected_side = ""
	_t1_qty = 1
	_armed.clear()
	if is_instance_valid(_announce):
		_announce.text = ""
	_tab_buttons.clear()
	_t1_rows.clear()
	_t2_cards.clear()
	_first_focus_ctl = null
	_boot_spin = null
	_search_text = ""
	_search_input = null
	_inspected_t2_side = ""
	_inspected_t2_id = ""
	_boot_dir_player_btn = null
	_boot_dir_npc_btn = null
	_match_balance_btn = null
	_propose_btn = null
	_commit_barter_btn = null
	_fairness_fill = null
	_fairness_trough = null
	_fairness_verdict_lbl = null
	_fairness_verdict_icon = null
	_fairness_detail_lbl = null
	_fairness_detail_icon = null
	_appraisal_status_lbl = null
	_spin_icon_lbl = null
	_spin_angle = 0.0
	_updating_boot_ui = false
	super.reset_session()


## Renders the barter ledger from [param v], clearing prior staged selections when the NPC changes.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	var next_npc: String = str(v.get("npc_id", ""))
	if next_npc != _npc_id:
		_npc_id = next_npc
		_selected_player_ids.clear()
		_selected_npc_ids.clear()
		_boot_dir = "none"
		_boot_amt = 0
		_appraisal = {}
		_appraisal_stale = false
		_appraising = false
		_t1_selected_id = ""
		_t1_selected_side = ""
		_t1_qty = 1
		_armed = {}
		var can_t2: bool = bool(v.get("can_barter_non_unique", false))
		var has_t2: bool = (
			not Array(v.get("player_items", [])).is_empty() or not Array(v.get("npc_items", [])).is_empty()
		)
		_tab = "tier2" if (can_t2 and has_t2) else "tier1"
	else:
		# Prune any selected ids that no longer exist after a refresh
		var valid_p: Dictionary = {}
		for raw_p in Array(v.get("player_items", [])):
			if raw_p is Dictionary:
				valid_p[str((raw_p as Dictionary).get("id", ""))] = true
		var valid_n: Dictionary = {}
		for raw_n in Array(v.get("npc_items", [])):
			if raw_n is Dictionary:
				valid_n[str((raw_n as Dictionary).get("id", ""))] = true
		var kept_p: Array[String] = []
		for pid in _selected_player_ids:
			if valid_p.has(pid):
				kept_p.append(pid)
		var kept_n: Array[String] = []
		for nid in _selected_npc_ids:
			if valid_n.has(nid):
				kept_n.append(nid)
		_selected_player_ids = kept_p
		_selected_npc_ids = kept_n
	if v.has("spirit_stone_format"):
		_stone_fmt = "graded" if str(v.get("spirit_stone_format", "plain")) == "graded" else "plain"
	if section in TABS:
		_tab = section
	if v.get("appraisal") is Dictionary and not (v.get("appraisal") as Dictionary).is_empty() and _appraisal.is_empty():
		_appraisal = (v.get("appraisal") as Dictionary).duplicate(true)
		_appraisal_stale = bool(v.get("appraisal_stale", false))
	super.show_view(v, "", is_locked)


## Returns the initial focus control (primary widget, active tab button, or base default).
func first_focus() -> Control:
	if _first_focus_ctl != null and is_instance_valid(_first_focus_ctl):
		return _first_focus_ctl
	if _tab_buttons.has(_tab):
		return _tab_buttons[_tab] as Control
	return super.first_focus()


## 5-step internal Esc priority stack (market-window.md §3, AC-UX-MK-14):
## Step 1 (TooltipLayer) is handled first by EscRouter in MapScreen.
## Step 2: Disarm armed Confirm in place (focus back to trigger button).
## Step 3: Blur focused Boot SpinBox (respecting Vietnamese IME composition first).
## Step 4: Clear active Tier-1 selection or Tier-2 tray selection.
## Step 5: Return false so WindowHost closes BarterWindow.
func cancel_inline() -> bool:
	if not _armed.is_empty():
		var back_name: String = str(_armed.get("trigger_focus_name", ""))
		_armed = {}
		_rebuild()
		if back_name != "":
			var btn: Control = find_child(back_name, true, false) as Control
			if btn != null:
				focus_later(btn)
		return true
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if owner_ctl != null and _search_input != null and (owner_ctl == _search_input or _search_input.is_ancestor_of(owner_ctl)):
		if InputGuards.is_ime_composing():
			return true
		if _search_text != "":
			_search_text = ""
			_rebuild()
		owner_ctl.release_focus()
		return true
	if owner_ctl != null and _boot_spin != null and (owner_ctl == _boot_spin or _boot_spin.is_ancestor_of(owner_ctl)):
		if InputGuards.is_ime_composing():
			return true
		owner_ctl.release_focus()
		if _tab_buttons.has(_tab):
			focus_later(_tab_buttons[_tab] as Control)
		return true
	if _tab == "tier1" and _t1_selected_id != "":
		var prev_k: String = "%s:%s" % [_t1_selected_side, _t1_selected_id]
		_t1_selected_id = ""
		_t1_selected_side = ""
		_t1_qty = 1
		_rebuild()
		if _t1_rows.has(prev_k):
			focus_later(_t1_rows[prev_k] as Control)
		return true
	if _tab == "tier2" and (not _selected_player_ids.is_empty() or not _selected_npc_ids.is_empty()):
		reset_tray()
		return true
	return false


func _process(delta: float) -> void:
	if _appraising and _spin_icon_lbl != null and is_instance_valid(_spin_icon_lbl):
		if reduced_motion:
			_spin_icon_lbl.rotation = 0.0
		else:
			_spin_angle = fmod(_spin_angle + delta * TAU / 1.2, TAU)
			_spin_icon_lbl.pivot_offset = _spin_icon_lbl.size * 0.5
			_spin_icon_lbl.rotation = _spin_angle


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)


func _on_tray_mutated() -> void:
	_armed = {}
	if not _appraisal.is_empty():
		_appraisal_stale = true
	_rebuild()


func _build() -> void:
	var v: Dictionary = view
	_tab_buttons.clear()
	_t1_rows.clear()
	_t2_cards.clear()
	_first_focus_ctl = null
	_boot_spin = null
	_search_input = null
	_boot_dir_player_btn = null
	_boot_dir_npc_btn = null
	_match_balance_btn = null
	_propose_btn = null
	_commit_barter_btn = null
	_fairness_fill = null
	_fairness_trough = null
	_fairness_verdict_lbl = null
	_fairness_verdict_icon = null
	_fairness_detail_lbl = null
	_fairness_detail_icon = null
	_appraisal_status_lbl = null
	_spin_icon_lbl = null
	add_theme_constant_override(&"separation", 2 if compact else 4)
	header.add_theme_constant_override(&"separation", 2 if compact else 4)
	body.add_theme_constant_override(&"separation", 4 if compact else 6)
	var gone: bool = bool(v.get("gone", false)) or not bool(v.get("ok", true))
	var alive: bool = bool(v.get("npc_alive", true)) and not gone
	var is_here: bool = bool(v.get("is_here", true)) and alive
	var stale_ro: bool = gone or not alive or not is_here

	# --- B2 NPC Header + Will / Won't Badge & B2b Liquidity / Cargo ---
	_build_npc_header(v, stale_ro)

	# --- B3 Tab Bar (2 tabs) ---
	_build_tab_bar(v)

	# --- Ground & Stale Read-Only Banner ---
	var ground_col: VBoxContainer = Illustrated.ground(body, 6 if compact else 8)
	if gone:
		_add_notice_banner(
			ground_col, "StaleReadOnlyBanner", _t("ui.barter.this_cultivator_is_no_longer_available_read"), AMBER_PAPER
		)
		return
	if not alive:
		_add_notice_banner(
			ground_col,
			"StaleReadOnlyBanner",
			_t("ui.barter.is_deceased_read_only", {"p0": str(v.get("npc_name", ""))}),
			AMBER_PAPER
		)
	elif not is_here:
		_add_notice_banner(
			ground_col,
			"StaleReadOnlyBanner",
			_t("ui.barter.moved_away_read_only", {"p0": str(v.get("npc_name", ""))}),
			AMBER_PAPER
		)
	if _tab == "tier1":
		_build_tier1_tab(v, ground_col, stale_ro)
	else:
		_build_tier2_tab(v, ground_col, stale_ro)


# --- B2 NPC Header & Liquidity / Cargo -------------------------------------------


func _build_npc_header(v: Dictionary, _stale_ro: bool) -> void:
	var npc_name: String = str(v.get("npc_name", _t("ui.barter.cultivator")))
	var att: int = int(v.get("attitude", 0))
	var band: String = str(v.get("band", "neutral"))
	var can_t1: bool = att >= 0
	var can_t2: bool = bool(v.get("can_barter_non_unique", att >= 10))
	var can_uniq: bool = bool(v.get("can_barter_unique", att >= 30))
	var cash_max: int = int(v.get("cash_max", 0))
	var p_stones: int = int(v.get("player_stones", 0))
	var cw: int = int(v.get("cargo_weight", 0))
	var ccap: int = maxi(1, int(v.get("cargo_capacity", 30)))
	var top := _UI.hbox(header, 8, "NpcHeaderRow")

	# Round Portrait Medallion (PlaceholderArt if missing)
	var med_px: float = 40.0 if compact else 50.0
	var ptex: Texture2D = PortraitPicker.texture_for(v.get("portrait", {}))
	var med: Control = Illustrated.medallion(ptex, med_px)
	med.name = "NpcMedallion"
	med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(med)
	var info := _UI.vbox(top, 2, "", true)
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var line1 := _UI.hflow(info, 8, 2)

	# Bold relation-colored NPC link (opens CharacterWindow via WindowHost history)
	var name_btn := _UI.btn(
		null, npc_name, Callable(), "NpcNameLink", &"TextButton", Vector2(32, 32), null, false, 17 if compact else 18
	)
	var rel_col: Color = _relation_colour(att)
	name_btn.add_theme_color_override(&"font_color", rel_col)
	name_btn.add_theme_color_override(&"font_hover_color", rel_col.darkened(0.15))
	name_btn.accessibility_name = (
		"%s, %s %+d, %s" % [npc_name, band.capitalize(), att, _t("ui.barter.open_character_sheet")]
	)
	if _npc_id != "":
		var target_id: String = _npc_id
		name_btn.pressed.connect(func(): open_requested.emit("person", target_id, ""))
	TooltipLayer.set_tip(
		name_btn,
		{
			"id": "barter_npc_" + _npc_id,
			"title": npc_name,
			"fact": "%s (%+d)" % [band.capitalize(), att],
			"summary": _t("ui.barter.click_to_inspect_s_character_sheet_and_inter", {"p0": npc_name})
		}
	)
	line1.add_child(name_btn)
	var realm_idx: int = _resolve_realm_index(v)
	if realm_idx >= 0:
		var crest: Control = Illustrated.realm_crest(realm_idx, 24.0, true)
		crest.name = "NpcRealmCrest"
		line1.add_child(crest)
	var att_bg: Color = Color("#EFE2BE")
	var att_fg: Color = Illustrated.INK
	var att_tex: Texture2D = UiSymbols.tex("badge_star_dao", colourblind)
	if att >= 10:
		att_bg = Color("#D0E2F0") if colourblind else Color("#D3E6D8")
		att_fg = RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else Color("#14523B")
		att_tex = UiSymbols.ornament_texture("seal_jade")
	elif att < 0:
		att_bg = Color("#F0DEC9") if colourblind else Color("#EDD5D1")
		att_fg = RosewoodTheme.SEMANTIC_BAD_PAPER_CB if colourblind else Illustrated.CINNABAR
		att_tex = UiSymbols.ornament_texture("seal_vermilion")
	var att_pill: PanelContainer = _make_medallion_pill(
		line1,
		att_tex,
		"%s (%+d)" % [band.capitalize(), att],
		att_bg,
		att_fg,
		att_fg,
		16,
		16,
		"AttitudePill"
	)
	att_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# #30 Will / Won't Badge + Attitude Lever + Decline-Consequence Tooltip
	var will_badge := _UI.panel(null, null, "WillWontBadge")
	_UI.ctl(will_badge, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP, "sfv": Control.SIZE_SHRINK_CENTER})
	var wsb := _UI.sb(ROSEWOOD_BG, Illustrated.BRASS if (can_t2 or can_t1) else AMBER_PAPER, 1, 3, 8.0, 2.0)
	will_badge.add_theme_stylebox_override(&"panel", wsb)
	var wb_row := _UI.hbox(will_badge, 5)
	wb_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var wb_ic_tex: Texture2D = UiSymbols.ornament_texture("seal_jade" if (can_t2 or can_t1) else "seal_vermilion")
	if wb_ic_tex == null:
		wb_ic_tex = UiSymbols.tex("badge_star_dao" if (can_t2 or can_t1) else "status_warn", colourblind)
	if wb_ic_tex != null:
		var wb_ic := _UI.tex_rect(
			wb_row, wb_ic_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "WillWontIcon"
		)
		_UI.ctl(wb_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var wl := _UI.lbl(wb_row, "", 16, Illustrated.BONE, false, &"", "WillWontLabel")
	wl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if can_uniq:
		wl.text = _t("ui.barter.will_trade_all_unequipped_friendly_30")
	elif can_t2:
		wl.text = _t("ui.barter.will_trade_tier_2_unique_needs_30")
	elif can_t1:
		wl.text = _t("ui.barter.tier_1_only_tier_2_needs_warm_10")
	else:
		wl.text = _t("ui.barter.attitude_too_low_needs_neutral_0")
	var lever_s: String = str(v.get("lever", _t("ui.barter.gift_greet_or_aid_their_sect_to_raise_attitu")))
	var decline_s: String = str(
		v.get("decline_consequence", _t("ui.barter.declining_or_backing_out_of_a_barter_proposa"))
	)
	will_badge.accessibility_name = "%s. %s" % [wl.text, decline_s]
	(
		TooltipLayer
		. set_tip(
			will_badge,
			{
				"id": "barter_will_badge",
				"title": _t("ui.barter.direct_trade_eligibility_30"),
				"fact": wl.text,
				"summary": decline_s,
				"lines":
				[
					_t("ui.barter.tier_1_spare_goods_neutral_0"),
					_t("ui.barter.tier_2_non_unique_surplus_warm_10"),
					_t("ui.barter.tier_2_named_unique_surplus_friendly_30"),
					_t("ui.barter.attitude_lever", {"p0": lever_s})
				],
			}
		)
	)
	line1.add_child(will_badge)

	# B2b Surface-Locked Liquidity & Cargo Header Meta Bar (R-1, R-7)
	var line2: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	line2.name = "LiquidityRow"
	line2.add_theme_constant_override(&"separation", 6 if compact else 10)
	line2.custom_minimum_size = Vector2(0, 32)
	var npc_cash_box := _UI.hbox(line2, 4)
	npc_cash_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if cash_max <= 0:
		npc_cash_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var npc_cash_tex: Texture2D = UiSymbols.tex("status_warn" if cash_max <= 0 else "lt", colourblind)
	if npc_cash_tex != null:
		var nc_ic := _UI.tex_rect(
			npc_cash_box, npc_cash_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "NpcCashIcon"
		)
		_UI.ctl(nc_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var npc_cash_lbl: Label = (
		_paper_label(_t_dyn(ZERO_CASH_NOTE), 16, AMBER_PAPER)
		if cash_max <= 0
		else _inline_label(
			_t("ui.barter.npc_purse_boot_30", {"p0": HudReadouts.format_stones(cash_max, _stone_fmt)}).replace(
				"<=", "≤"
			),
			16,
			Illustrated.INK
		)
	)
	npc_cash_lbl.name = "ZeroCashNotice" if cash_max <= 0 else "NpcCashLabel"
	if cash_max <= 0:
		npc_cash_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		_UI.apply_surface_ink(npc_cash_lbl, &"paper", false)
	npc_cash_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	npc_cash_box.add_child(npc_cash_lbl)
	if cash_max > 0:
		npc_cash_box.mouse_filter = Control.MOUSE_FILTER_STOP
		(
			TooltipLayer
			. set_tip(
				npc_cash_box,
				{
					"id": "barter_npc_purse",
					"title":
					_t(
						"ui.barter.npc_disposable_purse_boot_cap_30_received",
						{"p0": HudReadouts.format_stones(cash_max, _stone_fmt)}
					),
					"fact": HudReadouts.format_stones_tooltip(cash_max),
					"summary": _t("ui.barter.npc_cash_boot_is_capped_at_30_of_received_va")
				}
			)
		)
	var your_purse_box := _UI.hbox(line2, 4)
	your_purse_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var lt_tex: Texture2D = UiSymbols.tex("lt", colourblind)
	if lt_tex != null:
		var yp_ic := _UI.tex_rect(
			your_purse_box, lt_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "PlayerPurseIcon"
		)
		_UI.ctl(yp_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var your_purse := _inline_label(
		_t("ui.barter.your_purse", {"p0": HudReadouts.format_stones(p_stones, _stone_fmt)}), 16, Illustrated.INK
	)
	your_purse.name = "PlayerPurseLabel"
	_UI.apply_surface_ink(your_purse, &"paper", false)
	your_purse.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	your_purse_box.add_child(your_purse)
	if cash_max > 0:
		var meta_spacer := Control.new()
		meta_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meta_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line2.add_child(meta_spacer)
	var cargo_btn := _UI.btn(
		line2,
		_t("ui.market.d_d_wt" if compact else "ui.barter.cargo_wt", {"p0": cw, "p1": ccap}),
		func(): open_requested.emit("inventory", "", ""),
		"CargoLinkBtn",
		&"TextButton",
		Vector2(32, 32),
		null,
		false,
		16
	)
	_set_btn_icon(cargo_btn, "win_inventory", 16)
	_UI.ctl(
		cargo_btn,
		{
			"a11y": _t("ui.barter.cargo_of_weight_open_inventory", {"p0": cw, "p1": ccap}),
			"tip":
			{
				"id": "barter_cargo",
				"title": _t("ui.barter.cargo_capacity"),
				"fact": _t("ui.barter.wt_wt_free", {"p0": cw, "p1": ccap, "p2": maxi(0, ccap - cw)}),
				"summary": _t("ui.barter.click_to_open_inventory_to_equip_a_storage_r")
			}
		}
	)

	# Spirit Stone display format quick-toggle (self-evident localized 1,000 vs 10 Mid / 1.000 vs 10 Trung matching MarketWindow)
	var plain_ex: String = HudReadouts.format_stones(1000.0, "plain", false, false, "", false, _loc())
	var graded_ex: String = HudReadouts.format_stones(1000.0, "graded", false, false, "", false, _loc())
	var fmt_btn_txt: String = graded_ex if _stone_fmt == "graded" else plain_ex
	var fmt_mode_desc: String = (
		_t("ui.barter.graded_100_tiers") if _stone_fmt == "graded" else _t("ui.barter.plain_grouped_integers")
	)
	var fmt_btn := _UI.btn(
		line2,
		fmt_btn_txt,
		_on_toggle_stone_format,
		"StoneFormatToggle",
		&"",
		Vector2(74 if compact else 82, 32),
		null,
		false,
		15 if compact else 16
	)
	_set_btn_icon(fmt_btn, "lt", 15)
	_UI.style_active_tab(fmt_btn, _stone_fmt == "graded", compact)
	fmt_btn.add_theme_font_size_override(&"font_size", 15 if compact else 16)
	fmt_btn.accessibility_name = _t("ui.market.spirit_stone_display_press_to_switch", {"p0": fmt_mode_desc})
	(
		TooltipLayer
		. set_tip(
			fmt_btn,
			{
				"id": "barter_stone_fmt",
				"title": _t("ui.barter.spirit_stone_display_format"),
				"fact": fmt_mode_desc,
				"summary": _t("ui.barter.lossless_display_switch_synced_with_game_men"),
				"lines": [
					"%s: %s" % [_t("ui.barter.plain_grouped_integers"), plain_ex],
					"%s: %s" % [_t("ui.barter.graded_100_tiers"), graded_ex],
				],
			}
		)
	)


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


# --- B3 Tab Bar ------------------------------------------------------------------


func _build_tab_bar(v: Dictionary) -> void:
	var can_t2: bool = bool(v.get("can_barter_non_unique", int(v.get("attitude", 0)) >= 10))
	var t2_label: String = _t("ui.barter.tier_2_barter_tray") if can_t2 else _t("ui.barter.tier_2_barter_tray_warm_10")
	var specs: Array = [
		["tier1", _t("ui.barter.tier_1_spare_goods"), _t("ui.barter.tier_1_spare_goods_trade"), "bubble_market"],
		[
			"tier2",
			(
				t2_label
				if compact
				else (
					_t("ui.barter.tier_2_barter_tray_di_vat_dich_vat")
					if can_t2
					else _t("ui.barter.tier_2_barter_tray_locked_needs_warm_10")
				)
			),
			_t("ui.barter.tier_2_barter_tray"),
			"win_economy" if can_t2 else "badge_lock_brass"
		],
	]
	var tab_defs: Array = []
	for sp in specs:
		var tid: String = str(sp[0])
		var active: bool = _tab == tid
		tab_defs.append(
			{
				"id": tid,
				"name": "Tab_" + tid,
				"label": str(sp[1]),
				"icon_id": str(sp[3]),
				"tip": {"id": "barter_tab_" + tid, "title": str(sp[2]), "summary": _t("ui.barter.switch_tab_ctrl_tab_or_lt_rt")},
				"a11y": "%s%s" % [str(sp[2]), (", " + _t("ui.dao_do.selected")) if active else ""],
			}
		)
	var strip: Control = _UI.tab_strip(header, tab_defs, _tab, set_tab, false)
	strip.name = "BarterTabBar"
	var btn_map: Dictionary = Dictionary(strip.get_meta(&"tab_buttons", {}))
	for tid_k in btn_map:
		var b: Button = btn_map[tid_k] as Button
		if b != null:
			b.custom_minimum_size = Vector2(100.0, 32.0)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.add_theme_font_size_override(&"font_size", 16)
			_tab_buttons[str(tid_k)] = b


# --- Tab 1: Tier-1 Spare Goods (#30 _exec_trade) ---------------------------------


func _build_tier1_tab(v: Dictionary, ground_col: VBoxContainer, stale_ro: bool) -> void:
	var att: int = int(v.get("attitude", 0))
	var att_ok: bool = att >= 0
	var npc_name: String = str(v.get("npc_name", _t("ui.barter.npc")))
	var haggled: bool = bool(v.get("tier1_haggled", false))
	var t1_buy: Array = Array(v.get("tier1_buy", []))
	var t1_sell: Array = Array(v.get("tier1_sell", []))
	if not att_ok:
		_add_notice_banner(
			ground_col,
			"Tier1AttitudeGate",
			_t("ui.barter.requires_at_least_neutral_0_attitude_for_tie", {"p0": npc_name}),
			AMBER_PAPER
		)

	# FP-42: Compact item search bar (Ctrl+F focuses)
	_add_barter_search_bar(ground_col)

	# Two-column layout (responsive: stacked if extremely narrow, 2-col at 720p/1080p)
	var cols := _UI.hbox(ground_col, 6 if compact else 10, "Tier1Columns")

	# B4t1: NPC Spare Goods (Buy from NPC)
	var buy_in: VBoxContainer = Illustrated.inset(cols, "")
	buy_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy_in.add_theme_constant_override(&"separation", 4)
	_pane_section_header(buy_in, _t("ui.barter.npc_spare_goods_buy"), UiSymbols.tex("bubble_market", colourblind))
	if t1_buy.is_empty():
		_UI.wlbl(
			buy_in,
			_t("ui.barter.has_no_tier_1_spare_goods_to_trade_this_seas", {"p0": npc_name}),
			16,
			Illustrated.INK,
			&"",
			"Tier1BuyEmpty"
		)
	else:
		for raw_b in t1_buy:
			if raw_b is Dictionary:
				var bd_it: Dictionary = raw_b as Dictionary
				var btn: Button = _build_tier1_row(buy_in, bd_it, "buy", haggled)
				if btn != null:
					btn.set_meta(&"search_hay", TextNorm.fold("%s %s" % [str(bd_it.get("name", "")), str(bd_it.get("kind", ""))]))
					if _first_focus_ctl == null:
						_first_focus_ctl = btn

	# B5t1: Your Tier-1 Goods (Sell to NPC)
	var sell_in: VBoxContainer = Illustrated.inset(cols, "")
	sell_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sell_in.add_theme_constant_override(&"separation", 4)
	_pane_section_header(sell_in, _t("ui.barter.your_tier_1_goods_sell"), UiSymbols.tex("lt", colourblind))
	if t1_sell.is_empty():
		_UI.wlbl(
			sell_in,
			_t("ui.barter.you_carry_no_unequipped_tier_1_goods_to_sell"),
			16,
			Illustrated.INK,
			&"",
			"Tier1SellEmpty"
		)
	else:
		for raw_s in t1_sell:
			if raw_s is Dictionary:
				var sd_it: Dictionary = raw_s as Dictionary
				var btn: Button = _build_tier1_row(sell_in, sd_it, "sell", haggled)
				if btn != null:
					btn.set_meta(&"search_hay", TextNorm.fold("%s %s" % [str(sd_it.get("name", "")), str(sd_it.get("kind", ""))]))
					if _first_focus_ctl == null:
						_first_focus_ctl = btn
	_apply_barter_search_filter()

	# B6t1: Selected Tier-1 Trade Footer
	var foot_in: VBoxContainer = Illustrated.inset(ground_col, "")
	foot_in.get_parent().name = "Tier1Footer"
	foot_in.add_theme_constant_override(&"separation", 4)
	_section_header(foot_in, _t("ui.barter.selected_tier_1_trade"), UiSymbols.tex("win_economy", colourblind))
	_UI.wlbl(
		foot_in,
		_t("ui.barter.clamped_30_haggle_0_84_buy_floor_0_792_sell"),
		16,
		Illustrated.GILT,
		&"",
		"Tier1RulesCopy"
	)
	var sel: Dictionary = _find_tier1_selected(t1_buy, t1_sell)
	if sel.is_empty():
		foot_in.add_child(
			_paper_label(_t("ui.barter.select_an_item_above_to_inspect_its_price_br"), 16, Illustrated.INK)
		)
		return
	var is_buy: bool = _t1_selected_side == "buy"
	var unit_price: int = int(sel.get("price", sel.get("sell_price", 0)))
	var max_qty: int = maxi(1, int(sel.get("qty", 1)))
	_t1_qty = clampi(_t1_qty, 1, max_qty)
	var wt_unit: int = maxi(0, int(sel.get("weight_unit", 1)))
	var total_price: int = unit_price * _t1_qty
	var total_wt: int = wt_unit * _t1_qty
	var cw: int = int(v.get("cargo_weight", 0))
	var ccap: int = maxi(1, int(v.get("cargo_capacity", 30)))
	var p_stones: int = int(v.get("player_stones", 0))
	var n_stones: int = int(v.get("npc_stones", v.get("cash_max", 0)))

	# Structured Breakdown focusable stop
	var bd: Dictionary = _tier1_breakdown_dict(sel, is_buy, unit_price, haggled)
	var extra_notes: Array[String] = _tier1_exemption_notes(sel, is_buy)
	_add_breakdown_row(
		foot_in,
		_t(
			"ui.barter.label",
			{"p0": str(sel.get("name", "")), "p1": _t("ui.abode.buy") if is_buy else _t("ui.barter.sell")}
		),
		unit_price,
		bd,
		extra_notes,
		"Tier1PriceBreakdown"
	)
	if max_qty > 1:
		_add_bulk_stepper_cluster(foot_in, max_qty, _t1_qty, set_tier1_qty)
	var after_stones: int = (p_stones - total_price) if is_buy else (p_stones + total_price)
	var after_wt: int = (cw + total_wt) if is_buy else maxi(0, cw - total_wt)
	var preview_row := _UI.hbox(foot_in, 5)
	var prev_lt_tex: Texture2D = UiSymbols.tex("lt", colourblind)
	if prev_lt_tex != null:
		var prev_ic := _UI.tex_rect(
			preview_row, prev_lt_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "Tier1PreviewIcon"
		)
		_UI.ctl(prev_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var preview_lbl := _paper_label(
		_t(
			"ui.barter.total_s_s_d_wt_after_s_d_d_wt",
			{
				"p0": HudReadouts.format_stones(total_price, _stone_fmt),
				"p1": "+" if is_buy else "−",
				"p2": total_wt,
				"p3": HudReadouts.format_stones(after_stones, _stone_fmt),
				"p4": after_wt,
				"p5": ccap
			}
		),
		16,
		Illustrated.INK
	)
	preview_lbl.name = "Tier1PreviewLabel"
	preview_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_row.add_child(preview_lbl)

	# Refusal & AC-TG-45 cargo check
	var why: String = ""
	var cargo_refused: bool = false
	if stale_ro:
		why = _t("ui.barter.read_only_cultivator_unavailable")
	elif locked:
		why = _t("ui.window.locked_event_waits")
	elif not att_ok:
		why = _t("ui.barter.requires_neutral_0_attitude")
	elif not is_buy and not bool(sel.get("outbound_ok", true)):
		why = str(sel.get("outbound_message", _t("ui.barter.cannot_sell_this_item")))
	elif is_buy and total_wt > 0 and cw + total_wt > ccap:
		var over_w: int = (cw + total_wt) - ccap
		why = _t("ui.barter.cargo_full_free_wt_first", {"p0": over_w})
		cargo_refused = true
	elif is_buy and p_stones < total_price:
		why = _t(
			"ui.barter.need_more_spirit_stones", {"p0": HudReadouts.format_stones(total_price - p_stones, _stone_fmt)}
		)
	elif not is_buy and n_stones < total_price:
		why = _t("ui.barter.cannot_afford", {"p0": npc_name, "p1": HudReadouts.format_stones(total_price, _stone_fmt)})
	elif total_price <= 0:
		why = _t("ui.barter.item_has_no_trade_value")
	if not _armed.is_empty():
		_render_confirm_in_place(foot_in)
		return
	var act_label: String = _t(
		"ui.barter.buy_d_from_s_s" if is_buy else "ui.barter.sell_d_to_s_s",
		{"p0": _t1_qty, "p1": npc_name, "p2": HudReadouts.format_stones(total_price, _stone_fmt)}
	)
	var btn: Button = _make_action_btn(act_label, "Tier1CommitBtn", foot_in, why, true)
	_set_btn_icon(btn, "lt", 16)
	if why == "":
		var sel_copy: Dictionary = sel.duplicate(true)
		var q_snap: int = _t1_qty
		btn.pressed.connect(func(): _on_tier1_commit(sel_copy, is_buy, q_snap))
	else:
		_add_inline_refusal_note(foot_in, why, cargo_refused)


func _on_tier1_commit(sel: Dictionary, is_buy: bool, qty: int) -> void:
	var iid: String = str(sel.get("id", ""))
	var side: String = "buy" if is_buy else "sell"
	var warns: Array[String] = []
	if not is_buy and bool(sel.get("is_natal", false)):
		warns.append(
			_t(
				"ui.barter.breaks_unbound_natal_treasure_bond_seasons_b",
				{"p0": int(sel.get("natal_seasons", 0)), "p1": "%.1f" % (float(sel.get("natal_bonus_pct", 0.0)))}
			)
		)
	if not warns.is_empty():
		_arm_confirm(
			"barter_tier1",
			[_npc_id, side, iid, qty, {"confirm_natal": true}],
			warns,
			_t("ui.barter.confirm_sale"),
			"Tier1CommitBtn"
		)
		return
	action_requested.emit("barter_tier1", [_npc_id, side, iid, qty, {"confirm_natal": true}])


func _build_tier1_row(parent: Control, it: Dictionary, side: String, haggled: bool) -> Button:
	var iid: String = str(it.get("id", ""))
	var is_buy: bool = side == "buy"
	var price: int = int(it.get("price", it.get("sell_price", 0)))
	var qty: int = maxi(1, int(it.get("qty", 1)))
	var rarity: int = int(it.get("rarity", 1))
	var rword: String = _rarity_word(rarity)
	var row_key: String = "%s:%s" % [side, iid]
	var selected: bool = _t1_selected_side == side and _t1_selected_id == iid
	var out_ok: bool = true if is_buy else bool(it.get("outbound_ok", true))
	var b := _UI.btn(null, "", Callable(), "Tier1Row_%s_%s" % [side, iid], &"", Vector2(0, 66 if compact else 70))
	_UI.ctl(b, {"sfh": Control.SIZE_EXPAND_FILL, "align": HORIZONTAL_ALIGNMENT_LEFT})
	_style_card_button(b, selected, not out_ok)
	var hbox := _UI.hbox(b, 8)
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 6
	hbox.offset_right = -6
	hbox.offset_top = 4
	hbox.offset_bottom = -4
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(_make_item_icon(str(it.get("icon", "")), rarity, 40 if compact else 48, it))
	var col := _UI.vbox(hbox, 2, "", true)
	_UI.ctl(col, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var nm_text: String = str(it.get("name", iid)) + ((" ×%d" % qty) if qty > 1 else "")
	var nm := _inline_label(nm_text, 16, _rarity_colour(rarity, "paper"))
	_UI.ctl(nm, {"clip": true, "overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE})
	col.add_child(nm)
	var meta_row := _UI.hflow(col, 4, 2)
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub_grp := _UI.hbox(meta_row, 4)
	sub_grp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub_r := _inline_label("%s ·" % rword, 16, Illustrated.GILT)
	sub_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_grp.add_child(sub_r)
	var t1_lt_tex: Texture2D = UiSymbols.tex("lt", colourblind)
	if t1_lt_tex != null:
		var t1_ic := _UI.tex_rect(sub_grp, t1_lt_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		_UI.ctl(t1_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var sub := _inline_label(HudReadouts.format_stones(price, _stone_fmt), 16, Illustrated.GILT)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_grp.add_child(sub)
	var badges: Array[String] = _tier1_badges(it, haggled)
	for bg in badges:
		meta_row.add_child(_make_status_pill(bg))
	var bd: Dictionary = _tier1_breakdown_dict(it, is_buy, price, haggled)
	var lines: Array[String] = HudReadouts.format_breakdown_steps(bd, _stone_fmt, true)
	for ex in _tier1_exemption_notes(it, is_buy):
		if not lines.has(ex):
			lines.append(ex)
	if is_buy and str(it.get("kind", "")) == "cong_phap":
		lines.append(_t_dyn(MANUAL_RESALE_WARN))
	b.accessibility_name = (
		"%s, %s, %s%s"
		% [
			nm_text,
			rword,
			HudReadouts.format_stones_tooltip(price),
			(", " + ", ".join(badges)) if not badges.is_empty() else ""
		]
	)
	b.set_meta(&"copy_text", "%s — %s\n%s" % [nm_text, HudReadouts.format_stones_tooltip(price), "\n".join(lines)])
	b.gui_input.connect(_on_copyable_gui_input.bind(b))
	var t1_tip := {
		"id": "barter_t1_%s_%s" % [side, iid],
		"title": "%s (%s)" % [str(it.get("name", iid)), rword],
		"fact": HudReadouts.format_stones_tooltip(price),
		"summary": str(it.get("text", "")),
		"lines": lines,
		"footer_hint": _t_dyn(FIRST_USE_HINT)
	}
	var t1_lore: String = ItemCardView.resolve_item_lore(it, _loc())
	if t1_lore != "":
		t1_tip["lore"] = t1_lore
	TooltipLayer.set_tip(b, t1_tip)
	b.pressed.connect(select_tier1_item.bind(iid, side))
	parent.add_child(b)
	_t1_rows[row_key] = b
	return b


func _tier1_badges(it: Dictionary, haggled: bool) -> Array[String]:
	var out: Array[String] = []
	var tpl: String = str(it.get("template", Dictionary(it.get("item", {})).get("template", "")))
	var is_raw: bool = bool(it.get("is_raw", false)) or str(it.get("kind", "")) in ["herb", "material"]
	if tpl == "linh_thach_khoang":
		out.append(_t("ui.barter.fixed_9_7"))
	elif is_raw:
		out.append(_t("ui.barter.raw_no_haggle"))
	elif haggled:
		out.append(_t("ui.barter.haggled"))
	if not bool(it.get("outbound_ok", true)):
		var r: String = str(it.get("outbound_reason", ""))
		match r:
			"bound":
				out.append(_t("ui.barter.bound"))
			"reserved":
				out.append(_t("ui.barter.reserved"))
			"consigned":
				out.append(_t("ui.barter.consigned"))
			"equipped":
				out.append(_t("ui.barter.equipped"))
			"planted":
				out.append(_t("ui.barter.planted"))
			_:
				out.append(_t("ui.common.locked"))
	if bool(it.get("is_natal", false)):
		out.append(_t("ui.barter.natal"))
	return out


func _tier1_exemption_notes(it: Dictionary, is_buy: bool) -> Array[String]:
	var out: Array[String] = []
	var tpl: String = str(it.get("template", Dictionary(it.get("item", {})).get("template", "")))
	var is_raw: bool = bool(it.get("is_raw", false)) or str(it.get("kind", "")) in ["herb", "material"]
	if tpl == "linh_thach_khoang":
		out.append(_t("ui.barter.linh_thach_khoang_trades_at_fixed_9_buy_7_se"))
	elif is_raw:
		out.append(_t("ui.barter.on_continent_raw_goods_use_1_10_buy_0_90_sel"))
	else:
		out.append(_t("ui.barter.finished_tier_1_goods_clamp_30_haggle_within"))
	if is_buy and str(it.get("kind", "")) == "cong_phap":
		out.append(_t_dyn(MANUAL_RESALE_WARN))
	return out


func _tier1_breakdown_dict(it: Dictionary, is_buy: bool, price: int, haggled: bool) -> Dictionary:
	if it.get("breakdown") is Dictionary and not (it.get("breakdown") as Dictionary).is_empty():
		return it.get("breakdown") as Dictionary
	var base_v: float = float(it.get("base_price", price))
	var steps: Array = [{"label": _t("ui.barter.market_base"), "op": "=", "value": base_v, "after": base_v}]
	var tpl: String = str(it.get("template", Dictionary(it.get("item", {})).get("template", "")))
	var is_raw: bool = bool(it.get("is_raw", false)) or str(it.get("kind", "")) in ["herb", "material"]
	if tpl == "linh_thach_khoang":
		steps.append(
			{"label": _t("ui.barter.fixed_ore_tariff_9_7"), "op": "=", "value": float(price), "after": float(price)}
		)
	elif is_raw:
		var mult: float = 1.10 if is_buy else 0.90
		steps.append(
			{"label": _t("ui.barter.formula_g_raw_no_haggle"), "op": "x", "value": mult, "after": float(price)}
		)
	elif haggled:
		steps.append(
			{
				"label": _t("ui.barter.n_30_haggle_clamped_0_84_0_792"),
				"op": "clamp",
				"value": float(price),
				"after": float(price),
				"lo": 0.84 if is_buy else 0.0,
				"hi": 0.792 if not is_buy else 10.0,
				"bound_kind": "floor" if is_buy else "ceil"
			}
		)
	return {
		"label": _t("ui.barter.tier_1_buy_price") if is_buy else _t("ui.barter.tier_1_sell_price"),
		"total": float(price),
		"steps": steps
	}


func _find_tier1_selected(t1_buy: Array, t1_sell: Array) -> Dictionary:
	var src: Array = t1_buy if _t1_selected_side == "buy" else t1_sell
	for raw in src:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == _t1_selected_id:
			return raw as Dictionary
	return {}


# --- Tab 2: Tier-2 Barter Tray (Dĩ Vật Dịch Vật) ---------------------------------


func _build_tier2_tab(v: Dictionary, ground_col: VBoxContainer, stale_ro: bool) -> void:
	var can_t2: bool = bool(v.get("can_barter_non_unique", int(v.get("attitude", 0)) >= 10))
	var npc_name: String = str(v.get("npc_name", _t("ui.barter.npc")))
	var p_items: Array = Array(v.get("player_items", []))
	var n_items: Array = Array(v.get("npc_items", []))
	var n_locked: Array = Array(v.get("npc_locked", []))
	if not can_t2:
		_add_notice_banner(
			ground_col,
			"Tier2AttitudeGate",
			_t("ui.barter.requires_at_least_warm_10_attitude_for_tier", {"p0": npc_name}),
			AMBER_PAPER
		)

	# FP-42: Compact item search bar (Ctrl+F focuses)
	_add_barter_search_bar(ground_col)

	# Responsive 2-column layout (2-line stacked cards fit cleanly at 1280x720 and 1920x1080 with zero H scroll)
	var tray_cols := _UI.hbox(ground_col, 6 if compact else 10, "BarterTrayColumns")

	# B4: YOUR OFFER
	var your_in: VBoxContainer = Illustrated.inset(tray_cols, "")
	your_in.get_parent().name = "YourOfferPane"
	your_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	your_in.add_theme_constant_override(&"separation", 4)
	_pane_section_header(
		your_in,
		_t("ui.barter.your_offer_selected", {"p0": _selected_player_ids.size()}),
		UiSymbols.tex("win_inventory", colourblind)
	)
	_UI.wlbl(your_in, _t("ui.barter.tier_2_trades_split_qty_1_per_slot"), 16, Illustrated.GILT, &"", "QtySplitNote")
	if p_items.is_empty():
		_UI.wlbl(
			your_in,
			_t("ui.barter.you_carry_no_eligible_tier_2_treasures_to_of"),
			16,
			Illustrated.INK,
			&"",
			"YourOfferEmpty"
		)
	else:
		for raw_p in p_items:
			if raw_p is Dictionary:
				var pd_it: Dictionary = raw_p as Dictionary
				var card: Button = _build_tier2_card(your_in, pd_it, true, false, stale_ro or not can_t2)
				if card != null:
					card.set_meta(&"search_hay", TextNorm.fold("%s %s" % [str(pd_it.get("name", "")), str(pd_it.get("kind", ""))]))
					if _first_focus_ctl == null and not card.disabled:
						_first_focus_ctl = card

	# B5: THEIR UNEQUIPPED SURPLUS
	var their_in: VBoxContainer = Illustrated.inset(tray_cols, "")
	their_in.get_parent().name = "TheirSurplusPane"
	their_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	their_in.add_theme_constant_override(&"separation", 4)
	_pane_section_header(
		their_in,
		_t("ui.barter.their_surplus_header", {"n": _selected_npc_ids.size()}),
		UiSymbols.tex("badge_star_dao", colourblind)
	)
	_UI.wlbl(their_in, _clean_player_label(_t_dyn(RULE9_NOTE)), 16, Illustrated.GILT, &"", "Rule9Note")
	if n_items.is_empty() and n_locked.is_empty():
		_UI.wlbl(
			their_in,
			_t("ui.barter.has_no_unequipped_tier_2_surplus_to_barter", {"p0": npc_name}),
			16,
			Illustrated.INK,
			&"",
			"TheirSurplusEmpty"
		)
	else:
		for raw_n in n_items:
			if raw_n is Dictionary:
				var nd_it: Dictionary = raw_n as Dictionary
				var card: Button = _build_tier2_card(
					their_in, nd_it, false, false, stale_ro or not can_t2
				)
				if card != null:
					card.set_meta(&"search_hay", TextNorm.fold("%s %s" % [str(nd_it.get("name", "")), str(nd_it.get("kind", ""))]))
					if _first_focus_ctl == null and not card.disabled:
						_first_focus_ctl = card
		for raw_lk in n_locked:
			if raw_lk is Dictionary:
				var lk_it: Dictionary = raw_lk as Dictionary
				var lcard: Button = _build_tier2_card(their_in, lk_it, false, true, true)
				if lcard != null:
					lcard.set_meta(&"search_hay", TextNorm.fold("%s %s" % [str(lk_it.get("name", "")), str(lk_it.get("kind", ""))]))
	_apply_barter_search_filter()

	# Tier-2 Progressive Disclosure: Selected-Item PoE2 ItemCardView Inspector (zero spreadsheet wall on rows)
	_build_tier2_selected_inspector(v, ground_col)

	# B6: FAIRNESS METER, BOOT & COMMIT FOOTER
	_build_tier2_footer(v, ground_col, stale_ro, can_t2)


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


func _resolve_inspected_t2_item(v: Dictionary) -> Dictionary:
	var p_items: Array = Array(v.get("player_items", []))
	var n_items: Array = Array(v.get("npc_items", []))
	var n_locked: Array = Array(v.get("npc_locked", []))
	var want_side: String = _inspected_t2_side
	var want_id: String = _inspected_t2_id
	if want_id == "":
		if not _selected_npc_ids.is_empty():
			want_side = "npc"
			want_id = _selected_npc_ids[_selected_npc_ids.size() - 1]
		elif not _selected_player_ids.is_empty():
			want_side = "player"
			want_id = _selected_player_ids[_selected_player_ids.size() - 1]
	if want_id == "":
		return {}
	if want_side == "player":
		for raw_p in p_items:
			if raw_p is Dictionary and str((raw_p as Dictionary).get("id", "")) == want_id:
				return raw_p as Dictionary
	else:
		for raw_n in n_items:
			if raw_n is Dictionary and str((raw_n as Dictionary).get("id", "")) == want_id:
				return raw_n as Dictionary
		for raw_lk in n_locked:
			if raw_lk is Dictionary and str((raw_lk as Dictionary).get("id", "")) == want_id:
				return raw_lk as Dictionary
	return {}


func _build_tier2_selected_inspector(v: Dictionary, ground_col: VBoxContainer) -> void:
	var sel_it: Dictionary = _resolve_inspected_t2_item(v)
	if sel_it.is_empty():
		return
	var card_v: Variant = sel_it.get("card", null)
	if not (card_v is Dictionary) or (card_v as Dictionary).is_empty():
		return
	var cd: Dictionary = card_v as Dictionary
	var insp_in: VBoxContainer = Illustrated.inset(ground_col, "")
	insp_in.get_parent().name = "BarterSelectedInspector"
	insp_in.add_theme_constant_override(&"separation", 4)
	_pane_section_header(
		insp_in,
		_t_or(
			"ui.barter.selected_inspector_heading",
			"Item Comparison & Dossier — {name}",
			"So sánh & Chi tiết vật phẩm — {name}",
			{"name": str(sel_it.get("name", sel_it.get("id", "")))}
		),
		UiSymbols.tex("badge_star_dao", colourblind)
	)
	var card_col := _UI.vbox(null, 4, "BarterItemCardBody", true)
	var cmp_v: Variant = cd.get("compare", null)
	if cmp_v is Dictionary and not (cmp_v as Dictionary).is_empty():
		card_col.add_child(ItemCardView.build_compare(cmp_v as Dictionary, 0.0, compact, colourblind, _loc()))
	ItemCardView.populate_body(card_col, cd, 0.0, compact, false, colourblind, _loc())
	var footer: Control = ItemCardView.build_footer(cd, 0.0, compact, colourblind, _loc())
	if footer != null:
		card_col.add_child(footer)
	var sc := ScrollContainer.new()
	sc.name = "BarterItemCardScroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	sc.follow_focus = true
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.custom_minimum_size = Vector2(0.0, 120.0 if compact else 180.0)
	sc.add_child(card_col)
	insp_in.add_child(sc)
	_UI.add_scroll_fade(sc)
	_UI.sync_scroll_fade(sc)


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


func _format_power_set_pill(it: Dictionary) -> Dictionary:
	var dp_pct: float = float(it.get("delta_power_pct", 0.0))
	var set_prog: String = str(it.get("set_progress", "")).strip_edges()
	var matched_arts: int = int(it.get("matched_arts_count", 0))
	var parts: PackedStringArray = PackedStringArray()
	if absf(dp_pct) >= 0.05:
		var arrow: String = "▲ +" if dp_pct > 0.0 else "▼ "
		parts.append(
			_t_or(
				"ui.item_card.pill_power_delta",
				"{arrow}{pct}% Power",
				"{arrow}{pct}% Chiến lực",
				{"arrow": arrow, "pct": "%.1f" % dp_pct}
			)
		)
	if set_prog != "":
		parts.append(
			_t_or("ui.item_card.pill_set_progress", "Set {prog}", "Bộ {prog}", {"prog": set_prog})
		)
	if parts.is_empty() and matched_arts > 0:
		parts.append(
			_t_or("ui.item_card.pill_matched_arts", "{n} Arts", "{n} Công pháp", {"n": matched_arts})
		)
	if parts.is_empty():
		return {}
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
	return {"text": " · ".join(parts), "bg": bg, "bd": bd, "fg": fg}


func _build_tier2_inline_pills(it: Dictionary, is_player_side: bool, ap_row: Dictionary) -> Array[PanelContainer]:
	var pills: Array[PanelContainer] = []
	var iid: String = str(it.get("id", ""))
	# Pill 1: ▲ +Δ% Power · Set X/Y (from delta_power_pct / set_progress / matched_arts_count)
	var pwr_spec: Dictionary = _format_power_set_pill(it)
	if not pwr_spec.is_empty():
		var p1: PanelContainer = _UI.pill(
			str(pwr_spec.text),
			pwr_spec.bg as Color,
			pwr_spec.bd as Color,
			pwr_spec.fg as Color,
			16,
			6.0,
			1.0,
			&"",
			"BarterPowerPill_" + iid
		)
		p1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pills.append(p1)
	# Pill 2: O(1) Stage-1 Fit (Usable Fit / Collector / Fodder) + canonical wtp_mult
	var has_fit: bool = it.has("stage1_fit") and str(it.get("stage1_fit", "")) != ""
	var has_wtp: bool = it.has("wtp_mult") or (not ap_row.is_empty() and (ap_row.has("wtp_mult") or ap_row.has("mult_total")))
	if has_fit or has_wtp:
		var fit_code: String = str(it.get("stage1_fit", ""))
		var wtp_v: float = float(it.get("wtp_mult", it.get("ask_mult", 1.0)))
		if is_player_side and not ap_row.is_empty():
			wtp_v = float(ap_row.get("wtp_mult", ap_row.get("mult_total", wtp_v)))
		var fit_txt: String = ""
		if has_fit and has_wtp:
			fit_txt = "%s · %.2f×" % [_stage1_fit_label(fit_code), wtp_v]
		elif has_fit:
			fit_txt = _stage1_fit_label(fit_code)
		else:
			fit_txt = "%.2f×" % wtp_v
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
			fit_txt, f_bg, f_bd, f_fg, 16, 6.0, 1.0, &"", "BarterFitPill_" + iid
		)
		p2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pills.append(p2)
	return pills


func _build_tier2_card(
	parent: Control, it: Dictionary, is_player_side: bool, is_att_locked: bool, disable_toggle: bool
) -> Button:
	var iid: String = str(it.get("id", ""))
	var name_s: String = str(it.get("name", iid))
	var qty: int = maxi(1, int(it.get("qty", 1)))
	var rarity: int = int(it.get("rarity", 1))
	var rword: String = _rarity_word(rarity)
	var out_ok: bool = bool(it.get("outbound_ok", true)) if is_player_side else (not is_att_locked)
	var is_sel: bool = _selected_player_ids.has(iid) if is_player_side else _selected_npc_ids.has(iid)
	var disabled_card: bool = disable_toggle or is_att_locked or (is_player_side and not out_ok) or _appraising
	var badges: Array[String] = _tier2_badges(it, is_player_side, is_att_locked)
	var ap_row: Dictionary = _find_appraised_player_item(iid) if is_player_side else {}
	var inline_pills: Array[PanelContainer] = _build_tier2_inline_pills(it, is_player_side, ap_row)
	var extra_pill_h: int = 28 if not inline_pills.is_empty() else 0
	var card_h: int = (
		((104 if not badges.is_empty() else 66) + extra_pill_h)
		if compact
		else ((86 if badges.size() >= 2 else (74 if badges.size() == 1 else 62)) + extra_pill_h)
	)
	var b := _UI.btn(
		null,
		"",
		Callable(),
		("BarterPlayerCard_" if is_player_side else "BarterNpcCard_") + iid,
		&"",
		Vector2(0, card_h),
		null,
		disabled_card
	)
	_UI.ctl(b, {"sfh": Control.SIZE_EXPAND_FILL, "align": HORIZONTAL_ALIGNMENT_LEFT})
	_style_card_button(b, is_sel, disabled_card)
	var hbox := _UI.hbox(b, 6 if compact else 8)
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 6
	hbox.offset_right = -6
	hbox.offset_top = 4
	hbox.offset_bottom = -4
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_att_locked or (is_player_side and not out_ok):
		var lock_ic := TextureRect.new()
		lock_ic.texture = UiSymbols.tex("badge_lock_brass", colourblind)
		lock_ic.custom_minimum_size = Vector2(18, 18)
		lock_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_UI.ctl(lock_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		hbox.add_child(lock_ic)
	else:
		var chk_bg: Color = ROSEWOOD_BG if is_sel else Color("#EFE6CD")
		var chk_border: Color = Illustrated.BRASS if is_sel else Illustrated.BRASS_DIM
		var chk_box := _UI.panel(
			hbox, _UI.sb(chk_bg, chk_border, 2 if is_sel else 1, 3, 2.0, 2.0), "SelectCheckbox"
		)
		_UI.ctl(chk_box, {"min": Vector2(20, 20), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		if is_sel:
			var chk_tex: Texture2D = UiSymbols.ornament_texture("seal_jade")
			if chk_tex != null:
				var chk_ic := _UI.tex_rect(
					chk_box, chk_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "CheckIcon"
				)
				_UI.ctl(
					chk_ic,
					{
						"sfh": Control.SIZE_SHRINK_CENTER,
						"sfv": Control.SIZE_SHRINK_CENTER,
						"mf": Control.MOUSE_FILTER_IGNORE
					}
				)
	hbox.add_child(_make_item_icon(str(it.get("icon", "")), rarity, 40 if compact else 48, it))

	# 2-line stacked card body (zero horizontal overflow at 1280x720 & 1920x1080)
	var col := _UI.vbox(hbox, 2, "", true)
	_UI.ctl(col, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var title_s: String = name_s + ((" ×%d" % qty) if qty > 1 else "")
	var nm := _inline_label(title_s, 16, _rarity_colour(rarity, "paper"))
	_UI.ctl(nm, {"clip": true, "overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE})
	col.add_child(nm)

	# Valuation line: V_npc (if appraised on player side), V_appraised, or Ask (NPC side)
	var val_str: String = ""
	var item_bd: Dictionary = {}
	if is_player_side:
		if not ap_row.is_empty():
			var v_npc: int = int(ap_row.get("v_npc", 0))
			var mult_v: float = float(ap_row.get("wtp_mult", ap_row.get("mult_total", 1.0)))
			val_str = _t(
				"ui.barter.v_npc",
				{"p0": rword, "p1": HudReadouts.format_stones(v_npc, _stone_fmt), "p2": "%.2f" % (mult_v)}
			)
			if ap_row.get("breakdown") is Dictionary:
				item_bd = ap_row.get("breakdown") as Dictionary
		else:
			var v_app: int = int(it.get("v_appraised", 0))
			val_str = _t("ui.barter.v_app", {"p0": rword, "p1": HudReadouts.format_stones(v_app, _stone_fmt)})
	else:
		var v_ask: int = int(it.get("v_ask", it.get("v_appraised", 0)))
		var ask_m: float = float(it.get("ask_mult", 1.25))
		val_str = _t(
			"ui.barter.ask", {"p0": rword, "p1": HudReadouts.format_stones(v_ask, _stone_fmt), "p2": "%.2f" % (ask_m)}
		)
		if it.get("ask_breakdown") is Dictionary:
			item_bd = it.get("ask_breakdown") as Dictionary
	val_str = _clean_player_label(val_str)
	var line2 := _UI.hflow(col, 4, 2)
	line2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var val_grp := _UI.hbox(line2, 4)
	val_grp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var dot_i: int = val_str.find(" · ")
	var t2_lt_tex: Texture2D = UiSymbols.tex("lt", colourblind)
	if dot_i > 0 and t2_lt_tex != null:
		var pre_l := _inline_label(val_str.substr(0, dot_i + 2), 16, Illustrated.GILT)
		pre_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		val_grp.add_child(pre_l)
		var v_ic := _UI.tex_rect(val_grp, t2_lt_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		_UI.ctl(v_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		var post_l := _inline_label(val_str.substr(dot_i + 3), 16, Illustrated.GILT)
		post_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		val_grp.add_child(post_l)
	else:
		if t2_lt_tex != null:
			var v_ic := _UI.tex_rect(val_grp, t2_lt_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
			_UI.ctl(v_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		var vl := _inline_label(val_str, 16, Illustrated.GILT)
		vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		val_grp.add_child(vl)
	for bg in badges:
		line2.add_child(_make_status_pill(bg))
	if not inline_pills.is_empty():
		var pill_row := _UI.hflow(col, 6, 2, "BarterInlinePills_" + iid)
		pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for pill_ctl in inline_pills:
			pill_row.add_child(pill_ctl)

	# Structured Breakdown + Provenance + Pre-Purchase 0.55x Manual Tooltip
	var tip_lines: Array[String] = HudReadouts.format_breakdown_steps(item_bd, _stone_fmt, true)
	if not is_player_side and str(it.get("kind", "")) == "cong_phap":
		tip_lines.append(_t_dyn(MANUAL_RESALE_WARN))
	if (
		bool(it.get("is_max_uses_pill", false))
		or (str(it.get("kind", "")) == "pill" and int(Dictionary(it.get("item", {})).get("max_uses", 0)) > 0)
	):
		tip_lines.append(_t_dyn(ELIXIR_CAP_NOTE))
	if bool(it.get("shelf_origin", false)) or bool(it.get("market_bought", false)):
		tip_lines.append(_t("ui.barter.n_0_55_shelf_market_provenance_resale_cap_ap"))
	if int(it.get("auction_lock_remaining", 0)) > 0:
		tip_lines.append(
			_t(
				"ui.barter.n_0_80_recent_auction_resale_lock_season_s_r",
				{"p0": int(it.get("auction_lock_remaining", 0))}
			)
		)
	if is_att_locked:
		tip_lines.append(
			_t(
				"ui.barter.requires_attitude_to_barter",
				{"p0": str(it.get("band_needed", "friendly")).capitalize(), "p1": int(it.get("att_needed", 30))}
			)
		)
	elif is_player_side and not out_ok:
		tip_lines.append(str(it.get("outbound_message", _t("ui.barter.cannot_barter_this_item"))))
	var fact_s: String = val_str
	b.accessibility_name = "%s, %s%s" % [title_s, val_str, (", " + ", ".join(badges)) if not badges.is_empty() else ""]
	b.set_meta(&"copy_text", "%s — %s\n%s" % [title_s, val_str, "\n".join(tip_lines)])
	b.gui_input.connect(_on_copyable_gui_input.bind(b))
	var t2_tip := {
		"id": "barter_t2_%s_%s" % ["p" if is_player_side else "n", iid],
		"title": "%s (%s)" % [name_s, rword],
		"fact": fact_s,
		"summary": str(it.get("text", "")),
		"lines": tip_lines,
		"footer_hint": _t_dyn(FIRST_USE_HINT)
	}
	var card_v: Variant = it.get("card", null)
	if card_v is Dictionary and not (card_v as Dictionary).is_empty():
		var cd_tip: Dictionary = (card_v as Dictionary).duplicate(true)
		if not tip_lines.is_empty():
			var cnotes: Array = Array(cd_tip.get("notes", []))
			for tl in tip_lines:
				if not cnotes.has(tl):
					cnotes.append(tl)
			cd_tip["notes"] = cnotes
		t2_tip["icon"] = str(it.get("icon", ""))
		t2_tip["item_card"] = cd_tip
	var t2_lore: String = ItemCardView.resolve_item_lore(it, _loc())
	if t2_lore != "":
		t2_tip["lore"] = t2_lore
	TooltipLayer.set_tip(b, t2_tip)
	if not disabled_card:
		if is_player_side:
			b.pressed.connect(toggle_player_item.bind(iid))
		else:
			b.pressed.connect(toggle_npc_item.bind(iid))
	parent.add_child(b)
	_t2_cards[("p:" if is_player_side else "n:") + iid] = b
	return b


func _tier2_badges(it: Dictionary, is_player_side: bool, is_att_locked: bool) -> Array[String]:
	var out: Array[String] = []
	if is_att_locked:
		out.append(_t("ui.barter.needs", {"p0": int(it.get("att_needed", 30))}))
	if bool(it.get("is_unique", false)) or bool(it.get("is_named_or_unique", false)):
		out.append(_t("ui.barter.unique"))
	if bool(it.get("shelf_origin", false)):
		out.append(_t("ui.barter.n_0_55_shelf"))
	elif bool(it.get("market_bought", false)):
		out.append(_t("ui.barter.n_0_55_market"))
	if (
		bool(it.get("is_max_uses_pill", false))
		or (str(it.get("kind", "")) == "pill" and int(Dictionary(it.get("item", {})).get("max_uses", 0)) > 0)
	):
		out.append(_t("ui.barter.n_0_79_elixir"))
	if int(it.get("auction_lock_remaining", 0)) > 0:
		out.append(_t("ui.barter.n_0_80_auction"))
	if bool(it.get("will_split", false)):
		out.append(_t("ui.barter.qty_1"))
	if is_player_side:
		if bool(it.get("is_natal", false)):
			out.append(_t("ui.barter.natal"))
		if bool(it.get("is_forbidden_outside", false)):
			out.append(_t("ui.barter.sect_40"))
		if not bool(it.get("outbound_ok", true)):
			out.append(str(it.get("outbound_reason", "locked")).capitalize())
	return out


func _build_tier2_footer(v: Dictionary, ground_col: VBoxContainer, stale_ro: bool, can_t2: bool) -> void:
	var foot_in: VBoxContainer = Illustrated.inset(ground_col, "")
	foot_in.get_parent().name = "BarterFooter"
	foot_in.add_theme_constant_override(&"separation", 5)
	_section_header(
		foot_in, _t("ui.barter.fairness_meter_spirit_stone_boot"), UiSymbols.tex("win_economy", colourblind)
	)
	var cash_max: int = int(v.get("cash_max", 0))
	var npc_b_max: int = _npc_boot_max()
	var can_npc_boot: bool = cash_max > 0 and (npc_b_max > 0 or _appraisal.is_empty())

	# Boot Direction + SpinBox + Match Balance Row (HFlowContainer wraps cleanly on compact 720p)
	var boot_row := _UI.hflow(foot_in, 6, 4, "BootControlsRow")
	var boot_lbl_grp := _UI.hbox(boot_row, 4)
	boot_lbl_grp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var boot_lt_tex: Texture2D = UiSymbols.tex("lt", colourblind)
	if boot_lt_tex != null:
		var bl_ic := _UI.tex_rect(boot_lbl_grp, boot_lt_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		_UI.ctl(bl_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var dir_lbl := _inline_label(_t("ui.barter.boot"), 16, Illustrated.INK)
	dir_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	boot_lbl_grp.add_child(dir_lbl)
	var b_you := _UI.btn(
		boot_row,
		_t("ui.barter.you_add"),
		set_boot_direction.bind("player_to_npc"),
		"BootDirPlayerBtn",
		&"",
		Vector2(88, 32),
		null,
		stale_ro or not can_t2 or _appraising,
		16
	)
	_UI.ctl(b_you, {"toggle": true, "pressed": _boot_dir == "player_to_npc"})
	_UI.style_active_tab(b_you, _boot_dir == "player_to_npc", compact)
	b_you.add_theme_font_size_override(&"font_size", 16)
	_boot_dir_player_btn = b_you
	var b_they := _UI.btn(
		null,
		_t("ui.barter.they_add"),
		Callable(),
		"BootDirNpcBtn",
		&"",
		Vector2(92, 32),
		null,
		stale_ro or not can_t2 or _appraising or not can_npc_boot,
		16
	)
	_UI.ctl(b_they, {"toggle": true, "pressed": _boot_dir == "npc_to_player"})
	_UI.style_active_tab(b_they, _boot_dir == "npc_to_player", compact)
	b_they.add_theme_font_size_override(&"font_size", 16)
	if not can_npc_boot:
		TooltipLayer.set_tip(
			b_they,
			{
				"id": "boot_they_dis",
				"title": _t("ui.barter.they_add"),
				"summary":
				(
					_t_dyn(ZERO_CASH_NOTE)
					if cash_max <= 0
					else _t("ui.barter.npc_cash_boot_is_capped_at_30_of_received_va")
				)
			}
		)
	b_they.pressed.connect(set_boot_direction.bind("npc_to_player"))
	boot_row.add_child(b_they)
	_boot_dir_npc_btn = b_they
	var spin := SpinBox.new()
	spin.name = "BarterBootSpin"
	spin.min_value = 0
	spin.max_value = maxi(0, _active_boot_cap())
	spin.step = 1
	spin.value = _boot_amt
	spin.custom_minimum_size = Vector2(116, 32)
	spin.editable = not (stale_ro or not can_t2 or _appraising)
	spin.accessibility_name = _t("ui.barter.spirit_stone_boot_amount")
	var le: LineEdit = spin.get_line_edit()
	if le != null:
		le.add_theme_font_size_override(&"font_size", 16)
	spin.value_changed.connect(_on_boot_spin_changed)
	TooltipLayer.set_tip(
		spin,
		{
			"id": "barter_boot_spin",
			"title": _t("ui.barter.spirit_stone_boot"),
			"fact": _t("ui.barter.max", {"p0": HudReadouts.format_stones(_active_boot_cap(), _stone_fmt)}),
			"summary": _t("ui.barter.editing_boot_updates_the_fairness_meter_live")
		}
	)
	boot_row.add_child(spin)
	_boot_spin = spin
	var match_b := _UI.btn(
		boot_row,
		_t("ui.barter.match_balance"),
		match_balance,
		"MatchBalanceBtn",
		&"",
		Vector2(124, 32),
		{
			"id": "barter_match_balance",
			"title": _t("ui.barter.match_balance"),
			"summary": _t("ui.barter.auto_set_boot_to_balance_the_appraised_offer")
		},
		stale_ro or not can_t2 or _appraising or _appraisal.is_empty(),
		16
	)
	_set_btn_icon(match_b, "lt", 16)
	_style_wood_button(match_b, false)
	_match_balance_btn = match_b

	# Dark Recessed-Trough Fairness Meter (STRICTLY inside #1B120C / #2A1A12 trough — NEVER directly on #E3D4AE parchment!)
	var meter_row := _UI.hbox(foot_in, 10, "FairnessMeterRow")
	var trough := _UI.panel(meter_row, null, "FairnessMeterTrough")
	_UI.ctl(trough, {"min": Vector2(180 if compact else 240, 24), "sfv": Control.SIZE_SHRINK_CENTER})
	var tsb := _UI.sb(ROSEWOOD_DARK, Illustrated.BRASS, 1, 3, 2.0, 2.0)
	trough.add_theme_stylebox_override(&"panel", tsb)
	_fairness_trough = trough
	var bar_track := Control.new()
	bar_track.name = "FairnessBarTrack"
	bar_track.custom_minimum_size = Vector2(174 if compact else 234, 18)
	bar_track.clip_contents = true
	trough.add_child(bar_track)
	var fill := ColorRect.new()
	fill.name = "FairnessMeterFill"
	fill.color = METER_ACCEPT
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_bottom = 1.0
	fill.anchor_right = 0.0
	fill.visible = false
	bar_track.add_child(fill)
	_fairness_fill = fill
	var verdict_col := _UI.vbox(meter_row, 2, "", true)
	var verdict_row := _UI.hbox(verdict_col, 5, "FairnessVerdictRow")
	var v_ic := _UI.tex_rect(
		verdict_row, null, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "FairnessVerdictIcon"
	)
	_UI.ctl(v_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE, "vis": false})
	_fairness_verdict_icon = v_ic
	var verdict_lbl := _UI.wlbl(verdict_row, "", 16, Illustrated.INK, &"", "FairnessVerdictLabel", true)
	verdict_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	_fairness_verdict_lbl = verdict_lbl
	var detail_row := _UI.hbox(verdict_col, 5, "FairnessDetailRow")
	var d_ic := _UI.tex_rect(
		detail_row,
		UiSymbols.tex("lt", colourblind),
		Vector2(16, 16),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"FairnessDetailIcon"
	)
	_UI.ctl(d_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE, "vis": false})
	_fairness_detail_icon = d_ic
	var detail_lbl := _UI.wlbl(detail_row, "", 16, Illustrated.GILT, &"", "FairnessDetailLabel", true)
	_fairness_detail_lbl = detail_lbl

	# Appraisal status line ("Appraising…", Fresh, or #6E4600 Stale badge)
	var status_row := _UI.hbox(foot_in, 6, "AppraisalStatusRow")
	if _appraising:
		var sp_ic := _inline_label("", 16, AMBER_PAPER)
		sp_ic.name = "AppraisingIcon"
		_UI.ctl(sp_ic, {"min": Vector2(20, 20), "sfv": Control.SIZE_SHRINK_CENTER})
		var sp_tex: Texture2D = UiSymbols.tex("badge_star_dao", colourblind)
		if sp_tex != null:
			var sp_tr := _UI.tex_rect(
				sp_ic, sp_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "AppraisingBadge"
			)
			sp_tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			sp_tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		status_row.add_child(sp_ic)
		_spin_icon_lbl = sp_ic
		var ap_lbl := _UI.wlbl(
			status_row,
			_t("ui.barter.appraising_running_off_thread_mirror_duels"),
			16,
			AMBER_PAPER,
			&"",
			"AppraisingText",
			true
		)
		ap_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
		_appraisal_status_lbl = ap_lbl
	elif _appraisal_stale:
		var warn_tex: Texture2D = UiSymbols.tex("status_warn", colourblind)
		if warn_tex != null:
			var w_ic := _UI.tex_rect(
				status_row, warn_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "StaleAppraisalIcon"
			)
			_UI.ctl(w_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		var st_lbl := _UI.wlbl(
			status_row,
			_t("ui.barter.appraisal_out_of_date_re_appraise"),
			16,
			AMBER_PAPER,
			&"",
			"StaleAppraisalBadge",
			true
		)
		st_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
		_appraisal_status_lbl = st_lbl
	elif not _appraisal.is_empty():
		var m_cnt: int = int(_appraisal.get("mirror_fights_run", 0))
		var from_c: bool = bool(_appraisal.get("from_cache", false))
		var ok_msg: String = _t(
			"ui.barter.appraisal_fresh",
			{
				"p0":
				(
					_t("ui.barter.cached")
					if from_c
					else (_t("ui.barter.mirror_duels", {"p0": m_cnt}) if m_cnt > 0 else _t("ui.barter.appraised"))
				)
			}
		)
		var fr_tex: Texture2D = UiSymbols.ornament_texture("seal_jade")
		if fr_tex != null:
			var fr_ic := _UI.tex_rect(
				status_row, fr_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "FreshAppraisalIcon"
			)
			_UI.ctl(fr_ic, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		var fr_lbl := _UI.wlbl(status_row, ok_msg, 16, Illustrated.INK, &"", "FreshAppraisalLabel", true)
		_appraisal_status_lbl = fr_lbl
	else:
		var id_lbl := _UI.wlbl(
			status_row,
			_t("ui.barter.select_items_on_either_side_then_click_propo"),
			16,
			Illustrated.GILT,
			&"",
			"IdleAppraisalLabel",
			true
		)
		_appraisal_status_lbl = id_lbl

	# Armed Confirm in place OR Footer Action Buttons (strictly 1 primary gold CommitButton!)
	if not _armed.is_empty():
		_render_confirm_in_place(foot_in)
		_sync_live_boot_and_fairness()
		return
	var actions := _UI.hflow(foot_in, 8, 4, "BarterActionRow")
	var propose_why: String = ""
	if stale_ro:
		propose_why = _t("ui.barter.read_only_cultivator_unavailable")
	elif locked:
		propose_why = _t("ui.window.locked_event_waits")
	elif not can_t2:
		propose_why = _t("ui.barter.requires_warm_10_attitude")
	elif _appraising:
		propose_why = _t("ui.barter.appraisal_running")
	elif _selected_player_ids.is_empty() and _selected_npc_ids.is_empty():
		propose_why = _t("ui.barter.select_at_least_one_tier_2_item_first")
	var prop_btn: Button = _make_action_btn(
		_t("ui.barter.appraising") if _appraising else _t("ui.barter.propose_appraise_barter"),
		"ProposeAppraiseBtn",
		actions,
		propose_why,
		false
	)
	prop_btn.pressed.connect(_on_propose_pressed)
	_propose_btn = prop_btn
	var commit_why: String = _commit_disabled_reason(stale_ro, can_t2)
	var commit_btn: Button = _make_action_btn(
		_t("ui.barter.commit_barter"), "CommitBarterBtn", actions, commit_why, true
	)
	commit_btn.pressed.connect(_on_commit_barter_pressed)
	_commit_barter_btn = commit_btn
	var reset_btn := _UI.btn(
		actions,
		_t("ui.barter.reset_tray"),
		reset_tray,
		"ResetTrayBtn",
		&"",
		Vector2(96, 36),
		null,
		_appraising or (_selected_player_ids.is_empty() and _selected_npc_ids.is_empty() and _appraisal.is_empty()),
		16
	)
	_style_wood_button(reset_btn, false)
	if not _appraisal.is_empty() and not bool(_appraisal.get("cargo_ok", true)):
		var over_w: int = maxi(
			1, int(_appraisal.get("post_cargo_weight", 0)) - int(_appraisal.get("post_cargo_capacity", 0))
		)
		_add_inline_refusal_note(foot_in, _t("ui.barter.cargo_full_after_barter_free_wt_first", {"p0": over_w}), true)
	_sync_live_boot_and_fairness()


func _on_boot_spin_changed(val: float) -> void:
	if _updating_boot_ui:
		return
	set_boot_amount(int(roundf(val)))


func _sync_live_boot_and_fairness() -> void:
	_updating_boot_ui = true
	var cap: int = _active_boot_cap()
	_boot_amt = clampi(_boot_amt, 0, cap)
	if _boot_dir_player_btn != null and is_instance_valid(_boot_dir_player_btn):
		_boot_dir_player_btn.set_pressed_no_signal(_boot_dir == "player_to_npc")
		_UI.style_active_tab(_boot_dir_player_btn, _boot_dir == "player_to_npc", compact)
		_boot_dir_player_btn.add_theme_font_size_override(&"font_size", 16)
	if _boot_dir_npc_btn != null and is_instance_valid(_boot_dir_npc_btn):
		_boot_dir_npc_btn.set_pressed_no_signal(_boot_dir == "npc_to_player")
		_UI.style_active_tab(_boot_dir_npc_btn, _boot_dir == "npc_to_player", compact)
		_boot_dir_npc_btn.add_theme_font_size_override(&"font_size", 16)
	if _boot_spin != null and is_instance_valid(_boot_spin):
		_boot_spin.max_value = maxi(0, cap)
		if int(roundf(_boot_spin.value)) != _boot_amt:
			_boot_spin.value = _boot_amt
	_updating_boot_ui = false
	var st: Dictionary = _compute_fairness()
	var ratio: float = float(st.get("ratio", 0.0))
	var accepted: bool = bool(st.get("accepted", false))
	var has_eval: bool = bool(st.get("has_eval", false))
	if _fairness_fill != null and is_instance_valid(_fairness_fill):
		var clamped_ratio: float = clampf(ratio, 0.0, 1.0)
		_fairness_fill.anchor_right = clamped_ratio
		_fairness_fill.visible = clamped_ratio > 0.005
		if not has_eval:
			_fairness_fill.color = METER_CLOSE
		elif accepted:
			_fairness_fill.color = METER_ACCEPT
		elif ratio >= 0.75:
			_fairness_fill.color = METER_CLOSE
		else:
			_fairness_fill.color = METER_SHORT
	if _fairness_verdict_lbl != null and is_instance_valid(_fairness_verdict_lbl):
		if not has_eval:
			_fairness_verdict_lbl.text = _t("ui.barter.awaiting_appraisal")
			_fairness_verdict_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
			if _fairness_verdict_icon != null and is_instance_valid(_fairness_verdict_icon):
				_fairness_verdict_icon.visible = false
		elif accepted:
			_fairness_verdict_lbl.text = _t("ui.barter.will_accept")
			_fairness_verdict_lbl.add_theme_color_override(&"font_color", Color("#1F5E2E"))
			if _fairness_verdict_icon != null and is_instance_valid(_fairness_verdict_icon):
				var ok_tex: Texture2D = UiSymbols.ornament_texture("seal_jade")
				_fairness_verdict_icon.texture = ok_tex
				_fairness_verdict_icon.visible = ok_tex != null
		else:
			_fairness_verdict_lbl.text = _t(
				"ui.barter.short_by", {"p0": HudReadouts.format_stones(int(st.shortfall), _stone_fmt)}
			)
			_fairness_verdict_lbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)
			if _fairness_verdict_icon != null and is_instance_valid(_fairness_verdict_icon):
				var no_tex: Texture2D = UiSymbols.ornament_texture("seal_vermilion")
				_fairness_verdict_icon.texture = no_tex
				_fairness_verdict_icon.visible = no_tex != null
	if _fairness_detail_lbl != null and is_instance_valid(_fairness_detail_lbl):
		if has_eval:
			_fairness_detail_lbl.text = _t(
				"ui.barter.offer_s_vs_ask_s",
				{
					"p0": HudReadouts.format_stones(int(st.offer_total), _stone_fmt),
					"p1": HudReadouts.format_stones(int(st.ask_total), _stone_fmt)
				}
			)
			if _fairness_detail_icon != null and is_instance_valid(_fairness_detail_icon):
				_fairness_detail_icon.visible = _fairness_detail_icon.texture != null
		else:
			_fairness_detail_lbl.text = ""
			if _fairness_detail_icon != null and is_instance_valid(_fairness_detail_icon):
				_fairness_detail_icon.visible = false
	if _commit_barter_btn != null and is_instance_valid(_commit_barter_btn):
		var stale_ro: bool = (
			bool(view.get("gone", false))
			or not bool(view.get("npc_alive", true))
			or not bool(view.get("is_here", true))
		)
		var can_t2: bool = bool(view.get("can_barter_non_unique", int(view.get("attitude", 0)) >= 10))
		var why: String = _commit_disabled_reason(stale_ro, can_t2)
		_commit_barter_btn.disabled = why != ""
		_commit_barter_btn.accessibility_name = _t("ui.barter.commit_barter") + ((": " + why) if why != "" else "")


func _compute_fairness() -> Dictionary:
	if _appraisal.is_empty() or not bool(_appraisal.get("valid", false)):
		return {
			"has_eval": false,
			"has_fresh": false,
			"accepted": false,
			"ratio": 0.0,
			"shortfall": 0,
			"offer_total": 0,
			"ask_total": 0,
			"v_recv": 0
		}
	var v_recv: int = int(_appraisal.get("v_npc_received", 0))
	var v_ask: int = int(_appraisal.get("v_npc_ask_total", 0))
	var p_boot: int = _boot_amt if _boot_dir == "player_to_npc" else 0
	var n_boot: int = _boot_amt if _boot_dir == "npc_to_player" else 0
	var offer_total: int = v_recv + p_boot
	var ask_total: int = v_ask + n_boot
	var shortfall: int = maxi(0, ask_total - offer_total)
	var accepted: bool = offer_total >= ask_total and (offer_total > 0 or ask_total > 0)
	var ratio: float = 1.0 if ask_total <= 0 else clampf(float(offer_total) / float(ask_total), 0.0, 1.0)
	return {
		"has_eval": true,
		"has_fresh": not _appraisal_stale,
		"accepted": accepted,
		"ratio": ratio,
		"shortfall": shortfall,
		"offer_total": offer_total,
		"ask_total": ask_total,
		"v_recv": v_recv
	}


func _commit_disabled_reason(stale_ro: bool, can_t2: bool) -> String:
	if stale_ro:
		return _t("ui.barter.read_only_cultivator_unavailable")
	if locked:
		return _t("ui.window.locked_event_waits")
	if not can_t2:
		return _t("ui.barter.requires_warm_10_attitude")
	if _appraising:
		return _t("ui.barter.appraisal_running")
	if _appraisal.is_empty():
		return _t("ui.barter.click_propose_appraise_barter_first")
	if _appraisal_stale:
		return _t("ui.barter.appraisal_is_stale_re_appraise_after_tray_ch")
	if not bool(_appraisal.get("valid", false)):
		return str(_appraisal.get("message", _t("ui.barter.proposal_is_not_valid")))
	if not bool(_appraisal.get("cargo_ok", true)):
		return _t("ui.barter.not_enough_carry_capacity_for_the_bartered_i")
	var st: Dictionary = _compute_fairness()
	if not bool(st.get("accepted", false)):
		return _t(
			"ui.barter.offer_is_short_by", {"p0": HudReadouts.format_stones(int(st.get("shortfall", 0)), _stone_fmt)}
		)
	return ""


func _on_propose_pressed() -> void:
	if _appraising:
		return
	_armed = {}
	action_requested.emit("appraise_barter", [_npc_id, _selected_player_ids.duplicate(), _selected_npc_ids.duplicate()])


func _on_commit_barter_pressed() -> void:
	var lines: Array[String] = []
	var st: Dictionary = _compute_fairness()
	var p_names: Array[String] = []
	for pid in _selected_player_ids:
		p_names.append(_item_name_in(Array(view.get("player_items", [])), pid))
	var n_names: Array[String] = []
	var receiving_manual: bool = false
	for nid in _selected_npc_ids:
		n_names.append(_item_name_in(Array(view.get("npc_items", [])), nid))
		for raw_n in Array(view.get("npc_items", [])):
			if (
				raw_n is Dictionary
				and str((raw_n as Dictionary).get("id", "")) == nid
				and str((raw_n as Dictionary).get("kind", "")) == "cong_phap"
			):
				receiving_manual = true
	var boot_summary: String = _t("ui.barter.no_spirit_stone_boot")
	if _boot_amt > 0 and _boot_dir == "player_to_npc":
		boot_summary = _t("ui.barter.you_add_boot", {"p0": HudReadouts.format_stones(_boot_amt, _stone_fmt)})
	elif _boot_amt > 0 and _boot_dir == "npc_to_player":
		boot_summary = _t("ui.barter.they_add_boot", {"p0": HudReadouts.format_stones(_boot_amt, _stone_fmt)})
	lines.append(
		_t(
			"ui.barter.give_s_receive_s_s_offer_s_vs_ask_s",
			{
				"p0": ", ".join(p_names) if not p_names.is_empty() else _t("ui.abode.nothing"),
				"p1": ", ".join(n_names) if not n_names.is_empty() else _t("ui.abode.nothing"),
				"p2": boot_summary,
				"p3": HudReadouts.format_stones(int(st.get("offer_total", 0)), _stone_fmt),
				"p4": HudReadouts.format_stones(int(st.get("ask_total", 0)), _stone_fmt)
			}
		)
	)
	if receiving_manual:
		lines.append("[!] " + _t_dyn(MANUAL_RESALE_WARN))
	var warns: Array = Array(_appraisal.get("warnings", []))
	var flags: Dictionary = {"confirmed": true, "confirm_natal": false, "confirm_forbidden_leak": false}
	if warns.has("natal_treasure"):
		flags["confirm_natal"] = true
		lines.append(_t("ui.barter.breaks_unbound_natal_treasure_bond_permanent"))
	if warns.has("forbidden_leak"):
		flags["confirm_forbidden_leak"] = true
		lines.append(_t("ui.barter.outside_territory_sect_forbidden_legacy"))
	var norm_dir: String = _boot_dir if _boot_amt > 0 else ""
	_arm_confirm(
		"commit_barter",
		[_npc_id, _selected_player_ids.duplicate(), _selected_npc_ids.duplicate(), norm_dir, _boot_amt, flags],
		lines,
		_t("ui.barter.confirm_barter"),
		"CommitBarterBtn"
	)


func _player_boot_max() -> int:
	if _appraisal.has("player_boot_max"):
		return maxi(0, int(_appraisal.get("player_boot_max", 0)))
	return maxi(0, int(view.get("player_stones", 0)))


func _npc_boot_max() -> int:
	if _appraisal.has("npc_boot_max"):
		return maxi(0, int(_appraisal.get("npc_boot_max", 0)))
	return maxi(0, int(view.get("cash_max", 0)))


func _active_boot_cap() -> int:
	if _boot_dir == "npc_to_player":
		return _npc_boot_max()
	return _player_boot_max()


func _find_appraised_player_item(iid: String) -> Dictionary:
	for raw in Array(_appraisal.get("player_items", [])):
		if raw is Dictionary and str((raw as Dictionary).get("item_id", "")) == iid:
			return raw as Dictionary
	return {}


static func _item_name_in(arr: Array, iid: String) -> String:
	for raw in arr:
		if raw is Dictionary and str((raw as Dictionary).get("id", "")) == iid:
			return str((raw as Dictionary).get("name", iid))
	return iid


# --- Shared Sub-Builders (Confirm, Steppers, Breakdown, Styling) -----------------


func _add_breakdown_row(
	box: Control, label: String, amount: int, bd: Dictionary, extra_notes: Array[String], node_name: String
) -> void:
	var lt_bb: String = UiSymbols.bb("lt", 16, colourblind)
	var price_s: String = HudReadouts.format_stones(amount, _stone_fmt)
	var bd_s: String = _t("ui.barter.breakdown")
	var cinnabar_hex: String = Illustrated.CINNABAR.to_html(false)
	var val_part: String = (
		("%s %s" % [lt_bb, UiSymbols.escape_bbcode(price_s)]) if lt_bb != "" else UiSymbols.escape_bbcode(price_s)
	)
	var bb: String = (
		"%s: %s [color=#%s][u](%s)[/u][/color]"
		% [UiSymbols.escape_bbcode(label), val_part, cinnabar_hex, UiSymbols.escape_bbcode(bd_s)]
	)
	var lbl: RichTextLabel = _UI.rtl(null, bb, Illustrated.INK, 16, node_name, true)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.selection_enabled = false
	_UI.ctl(lbl, {"fm": Control.FOCUS_ALL, "mf": Control.MOUSE_FILTER_STOP})
	lbl.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	var lines: Array[String] = HudReadouts.format_breakdown_steps(bd, _stone_fmt, true)
	lines.append(_t("ui.barter.exact_value", {"p0": HudReadouts.format_stones_tooltip(amount)}))
	for ex in extra_notes:
		if not lines.has(ex):
			lines.append(ex)
	lbl.accessibility_name = "%s: %s" % [label, HudReadouts.format_stones_tooltip(amount)]
	lbl.set_meta(&"copy_text", "%s: %s\n%s" % [label, HudReadouts.format_stones_tooltip(amount), "\n".join(lines)])
	lbl.gui_input.connect(_on_copyable_gui_input.bind(lbl))
	TooltipLayer.set_tip(
		lbl,
		{
			"id": "barter_bd_" + node_name + "_" + _t1_selected_id,
			"title": str(bd.get("label", label)),
			"fact": HudReadouts.format_stones_tooltip(amount),
			"lines": lines,
			"footer_hint": _t_dyn(FIRST_USE_HINT)
		}
	)
	box.add_child(lbl)


func _add_bulk_stepper_cluster(box: Control, max_qty: int, cur_qty: int, on_change: Callable) -> void:
	_UI.bulk_stepper(box, max_qty, cur_qty, on_change, _loc(), false, Vector2(40, 32))


func _arm_confirm(
	action: String, args: Array, lines: Array[String], confirm_label: String, trigger_focus_name: String
) -> void:
	_armed = {
		"action": action,
		"args": args,
		"lines": lines,
		"confirm_label": confirm_label,
		"trigger_focus_name": trigger_focus_name
	}
	_announce_assertive(_t("ui.barter.confirm_required_focus_on_cancel", {"p0": " ".join(lines)}))
	_rebuild()


func _render_confirm_in_place(box: Control) -> void:
	var act: String = str(_armed.get("action", ""))
	var args: Array = Array(_armed.get("args", []))
	focus_later(
		_UI.render_confirm_panel(
			box,
			_armed,
			_loc(),
			cancel_inline,
			func():
				_armed = {}
				action_requested.emit(act, args),
			AMBER_PAPER,
			true,
			4,
			92.0,
			124.0
		)
	)


func _make_action_btn(text: String, node_name: String, parent: Control, reason: String, is_primary: bool) -> Button:
	var b := _UI.btn(null, text, Callable(), node_name, &"", Vector2(92, 36), null, false, 16)
	if is_primary:
		b.theme_type_variation = &"CommitButton"
		_style_gold_button(b)
	else:
		_style_wood_button(b, false)
	b.disabled = reason != ""
	b.accessibility_name = text + ((": " + reason) if reason != "" else "")
	var tip: Variant = {"id": "barter_btn_" + node_name, "title": text, "summary": reason} if reason != "" else null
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


func _add_inline_refusal_note(box: Control, why: String, show_inv_link: bool) -> void:
	if why == "":
		return
	var rrow := _UI.hflow(box, 6, 4, "RefusalRow")
	var rl := _inline_label(why, 16, AMBER_PAPER)
	rl.name = "RefusalNote"
	rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	rrow.add_child(rl)
	if show_inv_link:
		_UI.btn(
			rrow,
			_t("ui.barter.inventory"),
			func(): open_requested.emit("inventory", "", ""),
			"RefusalInventoryLink",
			&"TextButton",
			Vector2(32, 32),
			null,
			false,
			16
		)


func _on_copyable_gui_input(event: InputEvent, ctl: Control) -> void:
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.physical_keycode == KEY_C:
			DisplayServer.clipboard_set(str(ctl.get_meta(&"copy_text", "")))
			show_reply([_t("ui.auction.copied_to_clipboard")])
			ctl.accept_event()


func _add_barter_search_bar(parent: Control) -> void:
	var s_ed := LineEdit.new()
	s_ed.name = "BarterSearch"
	s_ed.placeholder_text = _t("ui.barter.search_items")
	s_ed.text = _search_text
	s_ed.clear_button_enabled = true
	s_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s_ed.custom_minimum_size = Vector2(148, 32)
	s_ed.add_theme_font_size_override(&"font_size", 16)
	s_ed.text_changed.connect(
		func(txt: String):
			_search_text = txt
			_apply_barter_search_filter()
	)
	parent.add_child(s_ed)
	_search_input = s_ed


func _apply_barter_search_filter() -> void:
	var q: String = TextNorm.fold(_search_text.strip_edges())
	for k in _t1_rows:
		var b: Control = _t1_rows[k] as Control
		if b != null and is_instance_valid(b) and b.has_meta(&"search_hay"):
			b.visible = q == "" or str(b.get_meta(&"search_hay", "")).contains(q)
	for k in _t2_cards:
		var c: Control = _t2_cards[k] as Control
		if c != null and is_instance_valid(c) and c.has_meta(&"search_hay"):
			c.visible = q == "" or str(c.get_meta(&"search_hay", "")).contains(q)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.physical_keycode == KEY_F:
			if _search_input != null and is_instance_valid(_search_input):
				_search_input.grab_focus()
				_search_input.select_all()
				get_viewport().set_input_as_handled()
				return
		if ke.ctrl_pressed and ke.physical_keycode == KEY_TAB:
			var dir: int = -1 if ke.shift_pressed else 1
			var idx: int = TABS.find(_tab)
			set_tab(TABS[posmod(idx + dir, TABS.size())])
			get_viewport().set_input_as_handled()
			return
		if is_text_input_active(owner_ctl):
			return
	elif event is InputEventJoypadMotion and event.is_pressed() and not event.is_echo() and _owns_focus():
		var jm := event as InputEventJoypadMotion
		if jm.axis_value > 0.6 and (jm.axis == JOY_AXIS_TRIGGER_LEFT or jm.axis == JOY_AXIS_TRIGGER_RIGHT):
			var dir: int = -1 if jm.axis == JOY_AXIS_TRIGGER_LEFT else 1
			var idx: int = TABS.find(_tab)
			set_tab(TABS[posmod(idx + dir, TABS.size())])
			get_viewport().set_input_as_handled()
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


func _pane_section_header(
	parent: Control, title: String, icon_tex: Texture2D = null, trailing_ctrl: Control = null
) -> HBoxContainer:
	var row: HBoxContainer = _section_header(parent, title, icon_tex, trailing_ctrl)
	var title_lbl: Label = row.find_child("HeaderTitle", false, false) as Label
	if title_lbl != null:
		title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title_lbl.clip_text = true
		title_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		title_lbl.custom_minimum_size.x = 0.0
	var filigree: Control = row.find_child("HeaderFiligree", false, false) as Control
	if filigree != null:
		filigree.visible = false
	return row


func _make_medallion_pill(
	parent: Control,
	icon_tex: Texture2D,
	text: String,
	bg: Color,
	border: Color,
	text_col: Color,
	fs: int = 16,
	icon_px: int = 16,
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


## Primary Antique Gold plaque style for market/barter commits (zero Cinnabar #84191B; >= 7:1 contrast).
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
	var dis := _UI.sb_dup(sb, ROW_PAPER_DIS, Color(Illustrated.SEPIA, 0.7))
	_UI.apply_btn_styles(b, sb, hov, hov, dis)


static func _style_wood_button(b: Button, active: bool) -> void:
	_UI.style_wood_btn(b, active)


func _set_btn_icon(b: Button, sym_id: String, px: int = 16) -> void:
	var t: Texture2D = UiSymbols.tex(sym_id, colourblind)
	if t != null:
		b.icon = t
		b.add_theme_constant_override(&"icon_max_width", px)


static func _clean_player_label(raw: String) -> String:
	return (
		raw
		. replace(" (#30 Rule 9)", "")
		. replace("(#30 Rule 9)", "")
		. replace("V_npc:", "Val:")
		. replace("V_app:", "Est:")
		. strip_edges()
	)


static func _resolve_realm_index(v: Dictionary) -> int:
	var ri: int = UiSymbols.realm_index_of(v)
	if ri >= 0:
		return ri
	var rid: String = UiSymbols.realm_id_from_text(str(v.get("npc_realm", "")))
	return UiSymbols.REALM_IDS.find(rid) if rid != "" else -1


func _make_item_icon(icon_path: String, rarity: int, px: int, item: Dictionary = {}) -> PanelContainer:
	var socket_bg: Color = ICON_SOCKET_BG_HI if rarity >= 4 else ICON_SOCKET_BG
	var rim_col: Color = Illustrated.BRASS.lerp(RosewoodTheme.rarity_bar_color(rarity, colourblind), 0.45)
	var frame := _UI.panel(null, Illustrated.box(socket_bg, rim_col, 2, 2.0, 3))
	_UI.ctl(
		frame,
		{"min": Vector2(px + 6, px + 6), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE}
	)
	var tex: Texture2D = _resolve_item_icon_tex(icon_path, item)
	var is_ph: bool = tex == null or PlaceholderArt.is_placeholder(tex)
	var tr := _UI.tex_rect(
		frame,
		PlaceholderArt.texture() if is_ph else tex,
		Vector2(px, px),
		TextureRect.STRETCH_TILE if is_ph else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_ph:
		frame.set_meta(&"placeholder", true)
	return frame


func _resolve_item_icon_tex(icon_path: String, item: Dictionary) -> Texture2D:
	var inner: Dictionary = item["item"] as Dictionary if item.get("item", null) is Dictionary else {}
	if bool(item.get("expected_art_missing", false)) or bool(inner.get("expected_art_missing", false)):
		return null
	var raw_named: Variant = item.get("named", inner.get("named", ""))
	var is_named_flag: bool = raw_named is bool and bool(raw_named)
	var named_id: String = "" if raw_named is bool else str(raw_named).strip_edges()
	var clean_icon: String = icon_path.strip_edges()
	var is_flat_sticker: bool = (
		clean_icon.contains("/icons/symbols/sym_") or clean_icon.contains("/icons/ui/status_")
	)
	# Named-item art precedence: named items MUST use their dedicated painted icon or PlaceholderArt (never a generic base).
	if is_named_flag or named_id != "":
		if clean_icon != "" and not is_flat_sticker and clean_icon.contains("named_"):
			var explicit_named: Texture2D = _load_painted_item_path(clean_icon)
			if explicit_named != null:
				return explicit_named
		if named_id != "":
			var named_path: String = "res://assets/icons/items/named_%s.png" % named_id
			return Illustrated.tex(named_path) if ResourceLoader.exists(named_path) else null
		return null
	# Explicit painted icon path from row (or inner item copy).
	if clean_icon == "":
		clean_icon = str(inner.get("icon", "")).strip_edges()
		is_flat_sticker = clean_icon.contains("/icons/symbols/sym_") or clean_icon.contains("/icons/ui/status_")
	if clean_icon != "" and not is_flat_sticker:
		var loaded: Texture2D = _load_painted_item_path(clean_icon)
		if loaded != null:
			return loaded
		# If an explicit res:// path was declared but is missing on disk, surface PlaceholderArt rather than masking it.
		if clean_icon.begins_with("res://"):
			return null
	return _fallback_item_icon_tex(item)


static func _load_painted_item_path(raw_path: String) -> Texture2D:
	var p: String = raw_path.strip_edges()
	if p == "":
		return null
	if p.begins_with("res://"):
		return Illustrated.tex(p) if ResourceLoader.exists(p) else null
	var candidate: String = "res://assets/icons/items/%s.png" % p.trim_suffix(".png")
	return Illustrated.tex(candidate) if ResourceLoader.exists(candidate) else null


func _fallback_item_icon_tex(item: Dictionary) -> Texture2D:
	var inner: Dictionary = item["item"] as Dictionary if item.get("item", null) is Dictionary else {}
	var raw_k: String = str(item.get("kind", inner.get("kind", ""))).strip_edges().to_lower()
	var base_s: String = str(item.get("base", inner.get("base", ""))).strip_edges().to_lower()
	var tpl_s: String = str(
		item.get("template", inner.get("template", item.get("template_id", inner.get("template_id", ""))))
	).strip_edges().to_lower()
	# 1. Exact item-template / base / element painted art (matches QueryCommon.item_icon)
	if raw_k == "artifact" and base_s != "":
		var art_p: String = "res://assets/icons/items/artifact_%s.png" % base_s
		if ResourceLoader.exists(art_p):
			return Illustrated.tex(art_p)
	elif raw_k == "cong_phap":
		var els: Array = Array(item.get("elements", inner.get("elements", item.get("names", inner.get("names", [])))))
		if not els.is_empty():
			var e0: String = str(els[0]).strip_edges().to_lower()
			var e_slug: String = str({"metal": "kim", "wood": "moc", "water": "thuy", "fire": "hoa", "earth": "tho"}.get(e0, e0))
			var cp_p: String = "res://assets/icons/items/cong_phap_%s.png" % e_slug
			if ResourceLoader.exists(cp_p):
				return Illustrated.tex(cp_p)
		if ResourceLoader.exists("res://assets/icons/items/cong_phap_.png"):
			return Illustrated.tex("res://assets/icons/items/cong_phap_.png")
	elif raw_k in ["talisman", "talisman_pattern"]:
		var is_pb: bool = (
			bool(item.get("is_phu_bao", inner.get("is_phu_bao", false)))
			or bool(item.get("is_phu_bao_pattern", inner.get("is_phu_bao_pattern", false)))
			or tpl_s.begins_with("phu_bao")
			or tpl_s.begins_with("pb_")
		)
		if is_pb:
			var pb_t: Texture2D = UiSymbols.tex("item:talisman_phu_bao", colourblind)
			if pb_t != null:
				return pb_t
		elif tpl_s != "":
			var tal_p: String = "res://assets/icons/items/talisman_%s.png" % tpl_s
			if ResourceLoader.exists(tal_p):
				return Illustrated.tex(tal_p)
	elif raw_k in ["pill", "herb", "material", "treasure"] and tpl_s != "":
		var spec_p: String = "res://assets/icons/items/%s_%s.png" % [raw_k, tpl_s]
		if ResourceLoader.exists(spec_p):
			return Illustrated.tex(spec_p)
	# 2. Kind-level canonical painted art (aligned with InventoryWindow._kind_icon_id; NEVER badge_combat_jian)
	var sym_id: String = ""
	match raw_k:
		"artifact_blueprint", "do_pho":
			sym_id = "building:artifact_forge"
		"cong_phap":
			sym_id = "item:cong_phap_kim"
		"talisman_pattern", "talisman":
			sym_id = "item:talisman_pha_canh"
		"diagram_manual", "tran_do":
			sym_id = "item:diagram_manual"
		"pill":
			sym_id = "item:pill_tu_khi_dan"
		"storage":
			sym_id = "item:artifact_nhan"
		"artifact":
			sym_id = "item:artifact_phi_kiem"
		"treasure":
			sym_id = "item:treasure_dao_an"
		"beast_egg":
			sym_id = "win_beasts"
		"insect_brood":
			sym_id = "insect:thiet_khai"
		"herb":
			sym_id = "item:herb_hoa_linh_chi"
		"material":
			sym_id = "good:class_ore1"
		_:
			return null
	return UiSymbols.tex(sym_id, colourblind)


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
		return Color("#1E4E79")  # Friend blue on parchment (>= 4.5:1)
	if att < 0:
		return Color("#84191B")  # Hostile warm rust/cinnabar on parchment
	return Illustrated.INK


## Deterministic rich Barter fixture for screenshots and automated UI tests (AC-1, AC-3).
static func sample_view(stone_format_mode: String = "plain", zero_cash: bool = false, att: int = 18) -> Dictionary:
	var bd_v_npc := {
		"label": "NPC Barter Valuation",
		"total": 7388.0,
		"steps":
		[
			{"label": "V_appraised", "op": "=", "value": 6960.0, "after": 6960.0},
			{"label": "Mirror duel upgrade (g_eval +0.60, fit +0.75)", "op": "x", "value": 1.0615, "after": 7388.0}
		]
	}
	var bd_ask := {
		"label": "NPC Surplus Ask",
		"total": 4500.0,
		"steps":
		[
			{"label": "V_appraised", "op": "=", "value": 3600.0, "after": 3600.0},
			{"label": "Surplus ask markup", "op": "x", "value": 1.25, "after": 4500.0}
		]
	}
	var bd_t1_haggle := {
		"label": "Tier-1 Buy Price",
		"total": 122.0,
		"steps":
		[
			{"label": "Local buy price", "op": "=", "value": 135.0, "after": 135.0},
			{"label": "#30 Haggle (clamped >= 0.84×)", "op": "x", "value": 0.9037, "after": 122.0}
		]
	}
	var cash_v: int = 0 if zero_cash else 4000
	var band_s: String = "friendly" if att >= 30 else ("warm" if att >= 10 else ("neutral" if att >= 0 else "cold"))
	return {
		"ok": true,
		"npc_id": "npc_ly_thanh_phong",
		"npc_name": "Lý Thanh Phong",
		"npc_realm": "Kết Đan",
		"npc_archetype": "Sword Elder",
		"npc_alive": true,
		"is_here": true,
		"attitude": att,
		"band": band_s,
		"can_barter_non_unique": att >= 10,
		"can_barter_unique": att >= 30,
		"cash_max": cash_v,
		"npc_stones": cash_v,
		"player_stones": 12400,
		"cargo_weight": 142,
		"cargo_capacity": 400,
		"spirit_stone_format": stone_format_mode,
		"rule9_equipped_excluded": true,
		"tier1_haggled": true,
		"lever": "Gift Spirit Stones or complete sword-sect favours to raise attitude.",
		"decline_consequence": "Declining or backing out costs nothing and leaves attitude unchanged.",
		"portrait": {
			"id": "npc_ly_thanh_phong",
			"sex": "m",
			"look": "prime",
			"dress": "minor_chinh",
			"tier": "high",
			"alive": true,
			"realm": 2,
			"age": 180
		},
		"tier1_buy":
		[
			{
				"id": "t1_pill_1",
				"name": "Hoàng Long Đan",
				"kind": "pill",
				"rarity": 2,
				"qty": 3,
				"price": 122,
				"base_price": 135,
				"weight_unit": 1,
				"is_raw": false,
				"breakdown": bd_t1_haggle,
				"icon": "res://assets/icons/items/pill_hoi_xuan_dan.png",
				"text": "Repeatable cultivation pill offered from NPC spare goods."
			},
			{
				"id": "t1_ore_1",
				"name": "Huyền Thiết",
				"kind": "material",
				"rarity": 2,
				"qty": 8,
				"price": 22,
				"base_price": 20,
				"weight_unit": 2,
				"is_raw": true,
				"icon": "res://assets/icons/items/material_tinh_thiet.png",
				"text": "On-continent raw ore (Formula G 1.10×, haggle exempt)."
			},
			{
				"id": "t1_khoang_1",
				"name": "Linh Thạch Khoáng",
				"kind": "material",
				"template": "linh_thach_khoang",
				"rarity": 1,
				"qty": 5,
				"price": 9,
				"base_price": 9,
				"weight_unit": 2,
				"is_raw": true,
				"icon": "res://assets/icons/items/material_tinh_thiet.png",
				"text": "Spirit-stone ore trades at fixed 9 buy / 7 sell everywhere."
			},
		],
		"tier1_sell":
		[
			{
				"id": "t1_sell_ore",
				"name": "Tinh Thiết",
				"kind": "material",
				"rarity": 1,
				"qty": 10,
				"sell_price": 13,
				"base_price": 15,
				"weight_unit": 2,
				"is_raw": true,
				"outbound_ok": true,
				"icon": "res://assets/icons/items/material_tinh_thiet.png",
				"text": "Raw iron ore (Formula G 0.90×, origin preserved)."
			},
			{
				"id": "t1_sell_khoang",
				"name": "Linh Thạch Khoáng",
				"kind": "material",
				"template": "linh_thach_khoang",
				"rarity": 1,
				"qty": 4,
				"sell_price": 7,
				"base_price": 7,
				"weight_unit": 2,
				"is_raw": true,
				"outbound_ok": true,
				"icon": "res://assets/icons/items/material_tinh_thiet.png",
				"text": "Fixed 7 Spirit Stones sell everywhere."
			},
		],
		"player_items":
		[
			{
				"id": "p_sword_1",
				"name": "Huyền Kim Phi Kiếm",
				"kind": "artifact",
				"base": "phi_kiem",
				"named": "blade-mirror-trace-sword",
				"rarity": 5,
				"tier": 2,
				"qty": 1,
				"will_split": false,
				"v_appraised": 6960,
				"outbound_ok": true,
				"outbound_reason": "",
				"is_natal": false,
				"is_forbidden_outside": false,
				"is_max_uses_pill": false,
				"shelf_origin": false,
				"market_bought": false,
				"auction_lock_remaining": 0,
				"weight_unit": 4,
				"icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
				"text": "Tier-2 Grade-4 metal flying sword."
			},
			{
				"id": "p_elixir_1",
				"name": "Tẩy Tủy Đan",
				"kind": "pill",
				"rarity": 4,
				"tier": 2,
				"qty": 2,
				"will_split": true,
				"v_appraised": 1200,
				"outbound_ok": true,
				"outbound_reason": "",
				"is_natal": false,
				"is_forbidden_outside": false,
				"is_max_uses_pill": true,
				"shelf_origin": false,
				"market_bought": false,
				"auction_lock_remaining": 0,
				"weight_unit": 1,
				"icon": "res://assets/icons/items/pill_truc_co_dan.png",
				"text": "Permanent marrow-cleansing elixir (0.79× private-elixir NPC cap)."
			},
			{
				"id": "p_shelf_1",
				"name": "Thanh Hỏa Đồ Phổ",
				"kind": "artifact_blueprint",
				"rarity": 4,
				"tier": 2,
				"qty": 1,
				"will_split": false,
				"v_appraised": 1600,
				"outbound_ok": true,
				"outbound_reason": "",
				"is_natal": false,
				"is_forbidden_outside": false,
				"is_max_uses_pill": false,
				"shelf_origin": true,
				"market_bought": false,
				"auction_lock_remaining": 0,
				"weight_unit": 1,
				"icon": "res://assets/icons/items/diagram_manual.png",
				"text": "Shelf-origin blueprint (max 0.55× resale)."
			},
		],
		"npc_items":
		[
			{
				"id": "n_mirror_1",
				"name": "Hàn Băng Hộ Tâm Kính",
				"kind": "artifact",
				"base": "kinh",
				"rarity": 4,
				"tier": 2,
				"qty": 1,
				"will_split": false,
				"v_appraised": 3600,
				"v_ask": 4500,
				"ask_mult": 1.25,
				"ask_breakdown": bd_ask,
				"is_unique": false,
				"is_named_or_unique": false,
				"market_bought_note": false,
				"weight_unit": 3,
				"icon": "res://assets/icons/items/artifact_kinh.png",
				"text": "Ice heart-guarding mirror from NPC unequipped surplus."
			},
			{
				"id": "n_manual_1",
				"name": "Thái Ất Kiếm Quyết",
				"kind": "cong_phap",
				"rarity": 4,
				"tier": 2,
				"qty": 1,
				"will_split": false,
				"v_appraised": 4160,
				"v_ask": 5200,
				"ask_mult": 1.25,
				"ask_breakdown": bd_ask,
				"is_unique": false,
				"is_named_or_unique": false,
				"market_bought_note": true,
				"weight_unit": 1,
				"icon": "res://assets/icons/items/cong_phap_kim.png",
				"text": "Kết Đan Sword cultivation manual."
			},
		],
		"npc_locked":
		[
			{
				"id": "n_uniq_1",
				"name": "Cửu Thiên Lôi Ấn",
				"kind": "artifact",
				"base": "an",
				"named": "thunder-ninth-tribulation-seal",
				"rarity": 5,
				"tier": 3,
				"qty": 1,
				"v_appraised": 18000,
				"v_ask": 24300,
				"ask_mult": 1.35,
				"ask_breakdown": bd_ask,
				"is_unique": true,
				"is_named_or_unique": true,
				"band_needed": "friendly",
				"att_needed": 30,
				"icon": "res://assets/icons/items/named_thunder-ninth-tribulation-seal.png",
				"text": "Unique thunder seal requiring Friendly (+30) attitude.",
			},
		],
		"sample_appraisal":
		{
			"ok": true,
			"valid": true,
			"reason": "",
			"message": "",
			"npc_id": "npc_ly_thanh_phong",
			"npc_name": "Lý Thanh Phong",
			"cash_max": cash_v,
			"v_npc_received": 7388,
			"v_npc_ask_total": 4500,
			"npc_boot_share_cap": 2216,
			"npc_boot_max": mini(cash_v, 2216),
			"player_boot_max": 12400,
			"balance_delta": 2888,
			"will_accept_no_boot": true,
			"cargo_ok": true,
			"post_cargo_weight": 141,
			"post_cargo_capacity": 400,
			"mirror_fights_run": 6,
			"from_cache": false,
			"warnings": [],
			"player_items":
			[
				{
					"item_id": "p_sword_1",
					"v_npc": 7388,
					"wtp_mult": 1.06,
					"g_eval": 0.60,
					"fit_raw": 0.75,
					"breakdown": bd_v_npc
				}
			],
			"npc_items": [{"item_id": "n_mirror_1", "v_ask": 4500, "breakdown": bd_ask}],
		},
	}
