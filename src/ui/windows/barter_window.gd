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
const ROSEWOOD_HOVER := Color("#3B251A")
const ROSEWOOD_ACTIVE := Color("#3D2516")
const ROSEWOOD_DARK := Color("#1B120C")
const ROW_PAPER := Color("#E5D7B4")
const ROW_PAPER_SEL := Color("#EFE2BE")
const ROW_PAPER_DIS := Color("#D8C9A6")
const METER_ACCEPT := Color("#5BD66B")
const METER_CLOSE := Color("#C9963A")
const METER_SHORT := Color("#E5384F")

const MANUAL_RESALE_WARN := "Market-bought manual (max 0.55× resale)"
const ELIXIR_CAP_NOTE := "0.79× private-elixir NPC cap"
const RULE9_NOTE := "Equipped items are never offered (#30 Rule 9)"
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
var _boot_dir: String = "none"         # "none" | "player_to_npc" | "npc_to_player"
var _boot_amt: int = 0
var _t1_selected_id: String = ""
var _t1_selected_side: String = ""     # "buy" | "sell"
var _t1_qty: int = 1
var _armed: Dictionary = {}            # {action, args, lines: Array[String], confirm_label, trigger_focus_name}
var _announce := Label.new()
var _tab_buttons: Dictionary = {}      # tab_id -> Button
var _t1_rows: Dictionary = {}          # "buy:<id>" | "sell:<id>" -> Button
var _t2_cards: Dictionary = {}         # "p:<id>" | "n:<id>" -> Button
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
var _fairness_detail_lbl: Label = null
var _appraisal_status_lbl: Label = null
var _spin_icon_lbl: Label = null
var _spin_angle: float = 0.0
var _updating_boot_ui: bool = false


func _init() -> void:
	super._init()
	_announce.name = "BarterLiveRegion"
	_announce.visible = true
	_announce.modulate.a = 0.0
	_announce.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_announce.focus_mode = Control.FOCUS_NONE
	_announce.custom_minimum_size = Vector2(1.0, 1.0)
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
	var realm: String = str(v.get("npc_realm", ""))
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
			_announce_polite(_t("ui.barter.appraisal_ready_will_accept_your_offer_value", {"p0": HudReadouts.format_stones_tooltip(float(eval_state.v_recv))}))
		else:
			_announce_polite(_t("ui.barter.appraisal_ready_short_by", {"p0": HudReadouts.format_stones_tooltip(float(eval_state.shortfall))}))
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
	else:
		_selected_player_ids.append(item_id)
	_on_tray_mutated()


## Toggles an NPC Tier-2 item in/out of Their Unequipped Surplus; flags appraisal Stale if already appraised.
func toggle_npc_item(item_id: String) -> void:
	if _appraising or item_id == "":
		return
	var idx: int = _selected_npc_ids.find(item_id)
	if idx >= 0:
		_selected_npc_ids.remove_at(idx)
	else:
		_selected_npc_ids.append(item_id)
	_on_tray_mutated()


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
	_boot_dir_player_btn = null
	_boot_dir_npc_btn = null
	_match_balance_btn = null
	_propose_btn = null
	_commit_barter_btn = null
	_fairness_fill = null
	_fairness_trough = null
	_fairness_verdict_lbl = null
	_fairness_detail_lbl = null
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
		var has_t2: bool = not Array(v.get("player_items", [])).is_empty() or not Array(v.get("npc_items", [])).is_empty()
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
	_boot_dir_player_btn = null
	_boot_dir_npc_btn = null
	_match_balance_btn = null
	_propose_btn = null
	_commit_barter_btn = null
	_fairness_fill = null
	_fairness_trough = null
	_fairness_verdict_lbl = null
	_fairness_detail_lbl = null
	_appraisal_status_lbl = null
	_spin_icon_lbl = null

	add_theme_constant_override(&"separation", 3 if compact else 5)
	header.add_theme_constant_override(&"separation", 3 if compact else 5)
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
		_add_notice_banner(ground_col, "StaleReadOnlyBanner", _t("ui.barter.this_cultivator_is_no_longer_available_read"), AMBER_PAPER)
		return
	if not alive:
		_add_notice_banner(ground_col, "StaleReadOnlyBanner", _t("ui.barter.is_deceased_read_only", {"p0": str(v.get("npc_name", ""))}), AMBER_PAPER)
	elif not is_here:
		_add_notice_banner(ground_col, "StaleReadOnlyBanner", _t("ui.barter.moved_away_read_only", {"p0": str(v.get("npc_name", ""))}), AMBER_PAPER)

	if _tab == "tier1":
		_build_tier1_tab(v, ground_col, stale_ro)
	else:
		_build_tier2_tab(v, ground_col, stale_ro)


# --- B2 NPC Header & Liquidity / Cargo -------------------------------------------

func _build_npc_header(v: Dictionary, stale_ro: bool) -> void:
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

	var top := HBoxContainer.new()
	top.name = "NpcHeaderRow"
	top.add_theme_constant_override(&"separation", 8)
	header.add_child(top)

	# Round Portrait Medallion (PlaceholderArt if missing)
	var med_px: float = 44.0 if compact else 52.0
	var ptex: Texture2D = PortraitPicker.texture_for(v.get("portrait", {}))
	var med: Control = Illustrated.medallion(ptex if ptex != null else PlaceholderArt.texture(), med_px)
	med.name = "NpcMedallion"
	med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(med)

	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override(&"separation", 2)
	top.add_child(info)

	var line1 := HFlowContainer.new()
	line1.add_theme_constant_override(&"h_separation", 8)
	line1.add_theme_constant_override(&"v_separation", 2)
	info.add_child(line1)

	# Bold relation-colored NPC link (opens CharacterWindow via WindowHost history)
	var name_btn := Button.new()
	name_btn.name = "NpcNameLink"
	name_btn.theme_type_variation = &"TextButton"
	name_btn.custom_minimum_size = Vector2(32, 32)
	name_btn.add_theme_font_size_override(&"font_size", 17 if compact else 18)
	name_btn.text = npc_name
	var rel_col: Color = _relation_colour(att)
	name_btn.add_theme_color_override(&"font_color", rel_col)
	name_btn.add_theme_color_override(&"font_hover_color", rel_col.darkened(0.15))
	name_btn.accessibility_name = "%s, %s %+d, %s" % [npc_name, band.capitalize(), att, _t("ui.barter.open_character_sheet")]
	if _npc_id != "":
		var target_id: String = _npc_id
		name_btn.pressed.connect(func(): open_requested.emit("person", target_id, ""))
	TooltipLayer.set_tip(name_btn, {
		"id": "barter_npc_" + _npc_id,
		"title": npc_name,
		"fact": "%s (%+d)" % [band.capitalize(), att],
		"summary": _t("ui.barter.click_to_inspect_s_character_sheet_and_inter", {"p0": npc_name}),
	})
	line1.add_child(name_btn)

	var att_lbl := _inline_label("%s (%+d)" % [band.capitalize(), att], 16, Illustrated.INK)
	att_lbl.name = "AttitudeLabel"
	att_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line1.add_child(att_lbl)

	# #30 Will / Won't Badge + Attitude Lever + Decline-Consequence Tooltip
	var will_badge := PanelContainer.new()
	will_badge.name = "WillWontBadge"
	will_badge.focus_mode = Control.FOCUS_ALL
	will_badge.mouse_filter = Control.MOUSE_FILTER_STOP
	will_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var wsb := StyleBoxFlat.new()
	wsb.bg_color = ROSEWOOD_BG
	wsb.border_color = Illustrated.BRASS if (can_t2 or can_t1) else AMBER_PAPER
	wsb.set_border_width_all(1)
	wsb.set_corner_radius_all(3)
	wsb.content_margin_left = 8.0
	wsb.content_margin_right = 8.0
	wsb.content_margin_top = 2.0
	wsb.content_margin_bottom = 2.0
	will_badge.add_theme_stylebox_override(&"panel", wsb)
	var wl := Label.new()
	wl.name = "WillWontLabel"
	wl.add_theme_font_size_override(&"font_size", 16)
	wl.add_theme_color_override(&"font_color", Illustrated.BONE)
	if can_uniq:
		wl.text = _t("ui.barter.will_trade_all_unequipped_friendly_30")
	elif can_t2:
		wl.text = _t("ui.barter.will_trade_tier_2_unique_needs_30")
	elif can_t1:
		wl.text = _t("ui.barter.tier_1_only_tier_2_needs_warm_10")
	else:
		wl.text = _t("ui.barter.attitude_too_low_needs_neutral_0")
	will_badge.add_child(wl)
	var lever_s: String = str(v.get("lever", _t("ui.barter.gift_greet_or_aid_their_sect_to_raise_attitu")))
	var decline_s: String = str(v.get("decline_consequence", _t("ui.barter.declining_or_backing_out_of_a_barter_proposa")))
	will_badge.accessibility_name = "%s. %s" % [wl.text, decline_s]
	TooltipLayer.set_tip(will_badge, {
		"id": "barter_will_badge",
		"title": _t("ui.barter.direct_trade_eligibility_30"),
		"fact": wl.text,
		"summary": decline_s,
		"lines": [
			_t("ui.barter.tier_1_spare_goods_neutral_0"),
			_t("ui.barter.tier_2_non_unique_surplus_warm_10"),
			_t("ui.barter.tier_2_named_unique_surplus_friendly_30"),
			_t("ui.barter.attitude_lever", {"p0": lever_s}),
		],
	})
	line1.add_child(will_badge)

	# B2b Liquidity & Cargo Row
	var line2 := HFlowContainer.new()
	line2.name = "LiquidityRow"
	line2.add_theme_constant_override(&"h_separation", 10)
	line2.add_theme_constant_override(&"v_separation", 2)
	info.add_child(line2)

	var npc_cash_lbl := _inline_label(
		_t_dyn(ZERO_CASH_NOTE) if cash_max <= 0 else (
			_t("ui.barter.npc_purse_boot_30", {"p0": HudReadouts.format_stones(cash_max, _stone_fmt)})
			if compact else
			_t("ui.barter.npc_disposable_purse_boot_cap_30_received", {"p0": HudReadouts.format_stones(cash_max, _stone_fmt)})
		),
		16,
		AMBER_PAPER if cash_max <= 0 else Illustrated.INK
	)
	npc_cash_lbl.name = "ZeroCashNotice" if cash_max <= 0 else "NpcCashLabel"
	npc_cash_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line2.add_child(npc_cash_lbl)

	var your_purse := _inline_label(_t("ui.barter.your_purse", {"p0": HudReadouts.format_stones(p_stones, _stone_fmt)}), 16, Illustrated.INK)
	your_purse.name = "PlayerPurseLabel"
	your_purse.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line2.add_child(your_purse)

	var cargo_btn := Button.new()
	cargo_btn.name = "CargoLinkBtn"
	cargo_btn.theme_type_variation = &"TextButton"
	cargo_btn.custom_minimum_size = Vector2(32, 32)
	cargo_btn.add_theme_font_size_override(&"font_size", 16)
	cargo_btn.text = _t("ui.barter.cargo_wt", {"p0": cw, "p1": ccap})
	cargo_btn.accessibility_name = _t("ui.barter.cargo_of_weight_open_inventory", {"p0": cw, "p1": ccap})
	cargo_btn.pressed.connect(func(): open_requested.emit("inventory", "", ""))
	TooltipLayer.set_tip(cargo_btn, {
		"id": "barter_cargo",
		"title": _t("ui.barter.cargo_capacity"),
		"fact": _t("ui.barter.wt_wt_free", {"p0": cw, "p1": ccap, "p2": maxi(0, ccap - cw)}),
		"summary": _t("ui.barter.click_to_open_inventory_to_equip_a_storage_r"),
	})
	line2.add_child(cargo_btn)

	# Plain / Graded toggle button (compact-friendly)
	var fmt_btn := Button.new()
	fmt_btn.name = "StoneFormatToggle"
	fmt_btn.custom_minimum_size = Vector2(72, 32)
	fmt_btn.add_theme_font_size_override(&"font_size", 16)
	fmt_btn.text = _t("ui.barter.graded") if _stone_fmt == "graded" else _t("ui.barter.plain")
	_style_wood_button(fmt_btn, _stone_fmt == "graded")
	fmt_btn.pressed.connect(_on_toggle_stone_format)
	TooltipLayer.set_tip(fmt_btn, {
		"id": "barter_stone_fmt",
		"title": _t("ui.barter.spirit_stone_display_format"),
		"fact": _t("ui.barter.graded_100_tiers") if _stone_fmt == "graded" else _t("ui.barter.plain_grouped_integers"),
		"summary": _t("ui.barter.lossless_display_switch_synced_with_game_men"),
	})
	line2.add_child(fmt_btn)
	if stale_ro:
		pass


func _on_toggle_stone_format() -> void:
	var next_mode: String = "plain" if _stone_fmt == "graded" else "graded"
	_stone_fmt = next_mode
	view["spirit_stone_format"] = next_mode
	_announce_polite(_t("ui.barter.spirit_stone_display_set_to_graded_100") if next_mode == "graded" else _t("ui.barter.spirit_stone_display_set_to_plain_integers"))
	setting_changed.emit("spirit_stone_format", next_mode)
	_rebuild()


# --- B3 Tab Bar ------------------------------------------------------------------

func _build_tab_bar(v: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.name = "BarterTabBar"
	row.add_theme_constant_override(&"separation", 6)
	row.custom_minimum_size = Vector2(0, 32)
	header.add_child(row)

	var can_t2: bool = bool(v.get("can_barter_non_unique", int(v.get("attitude", 0)) >= 10))
	var t2_label: String = _t("ui.barter.tier_2_barter_tray") if can_t2 else _t("ui.barter.tier_2_barter_tray_warm_10")
	var specs: Array = [
		["tier1", _t("ui.barter.tier_1_spare_goods"), _t("ui.barter.tier_1_spare_goods_trade")],
		["tier2", t2_label if compact else (_t("ui.barter.tier_2_barter_tray_di_vat_dich_vat") if can_t2 else _t("ui.barter.tier_2_barter_tray_locked_needs_warm_10")), _t("ui.barter.tier_2_barter_tray")],
	]
	for sp in specs:
		var tid: String = str(sp[0])
		var active: bool = _tab == tid
		var b := Button.new()
		b.name = "Tab_" + tid
		b.text = str(sp[1])
		b.toggle_mode = true
		b.button_pressed = active
		b.custom_minimum_size = Vector2(100, 32)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override(&"font_size", 16)
		_style_wood_button(b, active)
		b.accessibility_name = "%s%s" % [str(sp[2]), (", " + _t("ui.dao_do.selected")) if active else ""]
		b.pressed.connect(set_tab.bind(tid))
		TooltipLayer.set_tip(b, {"id": "barter_tab_" + tid, "title": str(sp[2]), "summary": _t("ui.barter.switch_tab_ctrl_tab_or_lt_rt")})
		row.add_child(b)
		_tab_buttons[tid] = b


# --- Tab 1: Tier-1 Spare Goods (#30 _exec_trade) ---------------------------------

func _build_tier1_tab(v: Dictionary, ground_col: VBoxContainer, stale_ro: bool) -> void:
	var att: int = int(v.get("attitude", 0))
	var att_ok: bool = att >= 0
	var npc_name: String = str(v.get("npc_name", _t("ui.barter.npc")))
	var haggled: bool = bool(v.get("tier1_haggled", false))
	var t1_buy: Array = Array(v.get("tier1_buy", []))
	var t1_sell: Array = Array(v.get("tier1_sell", []))

	if not att_ok:
		_add_notice_banner(ground_col, "Tier1AttitudeGate", _t("ui.barter.requires_at_least_neutral_0_attitude_for_tie", {"p0": npc_name}), AMBER_PAPER)

	# Two-column layout (responsive: stacked if extremely narrow, 2-col at 720p/1080p)
	var cols := HBoxContainer.new()
	cols.name = "Tier1Columns"
	cols.add_theme_constant_override(&"separation", 6 if compact else 10)
	ground_col.add_child(cols)

	# B4t1: NPC Spare Goods (Buy from NPC)
	var buy_in: VBoxContainer = Illustrated.inset(cols, _t("ui.barter.npc_spare_goods_buy"))
	buy_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy_in.add_theme_constant_override(&"separation", 4)
	if t1_buy.is_empty():
		var el := _paper_label(_t("ui.barter.has_no_tier_1_spare_goods_to_trade_this_seas", {"p0": npc_name}), 16, Illustrated.INK)
		el.name = "Tier1BuyEmpty"
		buy_in.add_child(el)
	else:
		for raw_b in t1_buy:
			if raw_b is Dictionary:
				var btn: Button = _build_tier1_row(buy_in, raw_b as Dictionary, "buy", haggled)
				if _first_focus_ctl == null and btn != null:
					_first_focus_ctl = btn

	# B5t1: Your Tier-1 Goods (Sell to NPC)
	var sell_in: VBoxContainer = Illustrated.inset(cols, _t("ui.barter.your_tier_1_goods_sell"))
	sell_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sell_in.add_theme_constant_override(&"separation", 4)
	if t1_sell.is_empty():
		var sl := _paper_label(_t("ui.barter.you_carry_no_unequipped_tier_1_goods_to_sell"), 16, Illustrated.INK)
		sl.name = "Tier1SellEmpty"
		sell_in.add_child(sl)
	else:
		for raw_s in t1_sell:
			if raw_s is Dictionary:
				var btn: Button = _build_tier1_row(sell_in, raw_s as Dictionary, "sell", haggled)
				if _first_focus_ctl == null and btn != null:
					_first_focus_ctl = btn

	# B6t1: Selected Tier-1 Trade Footer
	var foot_in: VBoxContainer = Illustrated.inset(ground_col, _t("ui.barter.selected_tier_1_trade"))
	foot_in.get_parent().name = "Tier1Footer"
	foot_in.add_theme_constant_override(&"separation", 4)

	var rule_hint := _paper_label(
		_t("ui.barter.clamped_30_haggle_0_84_buy_floor_0_792_sell"),
		16,
		Illustrated.GILT
	)
	rule_hint.name = "Tier1RulesCopy"
	foot_in.add_child(rule_hint)

	var sel: Dictionary = _find_tier1_selected(t1_buy, t1_sell)
	if sel.is_empty():
		foot_in.add_child(_paper_label(_t("ui.barter.select_an_item_above_to_inspect_its_price_br"), 16, Illustrated.INK))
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
	_add_breakdown_row(foot_in, _t("ui.barter.label", {"p0": str(sel.get("name", "")), "p1": _t("ui.abode.buy") if is_buy else _t("ui.barter.sell")}), unit_price, bd, extra_notes, "Tier1PriceBreakdown")

	if max_qty > 1:
		_add_bulk_stepper_cluster(foot_in, max_qty, _t1_qty, set_tier1_qty)

	var after_stones: int = (p_stones - total_price) if is_buy else (p_stones + total_price)
	var after_wt: int = (cw + total_wt) if is_buy else maxi(0, cw - total_wt)
	var preview_lbl := _paper_label(
		_t("ui.barter.total_s_s_d_wt_after_s_d_d_wt", {"p0": HudReadouts.format_stones(total_price, _stone_fmt), "p1": "+" if is_buy else "−", "p2": total_wt, "p3": HudReadouts.format_stones(after_stones, _stone_fmt), "p4": after_wt, "p5": ccap}),
		16,
		Illustrated.INK
	)
	preview_lbl.name = "Tier1PreviewLabel"
	foot_in.add_child(preview_lbl)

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
		why = _t("ui.barter.need_more_spirit_stones", {"p0": HudReadouts.format_stones(total_price - p_stones, _stone_fmt)})
	elif not is_buy and n_stones < total_price:
		why = _t("ui.barter.cannot_afford", {"p0": npc_name, "p1": HudReadouts.format_stones(total_price, _stone_fmt)})
	elif total_price <= 0:
		why = _t("ui.barter.item_has_no_trade_value")

	if not _armed.is_empty():
		_render_confirm_in_place(foot_in)
		return

	var act_label: String = _t("ui.barter.buy_d_from_s_s" if is_buy else "ui.barter.sell_d_to_s_s", {"p0": _t1_qty, "p1": npc_name, "p2": HudReadouts.format_stones(total_price, _stone_fmt)})
	var btn: Button = _make_action_btn(act_label, "Tier1CommitBtn", foot_in, why, true)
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
		warns.append(_t("ui.barter.breaks_unbound_natal_treasure_bond_seasons_b", {"p0": int(sel.get("natal_seasons", 0)), "p1": ("%.1f" % (float(sel.get("natal_bonus_pct", 0.0))))}))
	if not warns.is_empty():
		_arm_confirm("barter_tier1", [_npc_id, side, iid, qty, {"confirm_natal": true}], warns, _t("ui.barter.confirm_sale"), "Tier1CommitBtn")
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
	var selected: bool = (_t1_selected_side == side and _t1_selected_id == iid)
	var out_ok: bool = true if is_buy else bool(it.get("outbound_ok", true))

	var b := Button.new()
	b.name = "Tier1Row_%s_%s" % [side, iid]
	b.custom_minimum_size = Vector2(0, 66 if compact else 70)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_card_button(b, selected, not out_ok)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override(&"separation", 8)
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 6
	hbox.offset_right = -6
	hbox.offset_top = 4
	hbox.offset_bottom = -4
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hbox)

	hbox.add_child(_make_item_icon(str(it.get("icon", "")), rarity, 40 if compact else 48))

	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override(&"separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(col)

	var nm_text: String = str(it.get("name", iid)) + ((" ×%d" % qty) if qty > 1 else "")
	var nm := _inline_label(nm_text, 16, _rarity_colour(rarity, "paper"))
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(nm)

	var meta_row := HFlowContainer.new()
	meta_row.add_theme_constant_override(&"h_separation", 4)
	meta_row.add_theme_constant_override(&"v_separation", 2)
	meta_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(meta_row)

	var sub := _inline_label("%s · %s" % [rword, HudReadouts.format_stones(price, _stone_fmt)], 16, Illustrated.GILT)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_row.add_child(sub)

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
	b.accessibility_name = "%s, %s, %s%s" % [nm_text, rword, HudReadouts.format_stones_tooltip(price), (", " + ", ".join(badges)) if not badges.is_empty() else ""]
	b.set_meta(&"copy_text", "%s — %s\n%s" % [nm_text, HudReadouts.format_stones_tooltip(price), "\n".join(lines)])
	b.gui_input.connect(_on_copyable_gui_input.bind(b))
	TooltipLayer.set_tip(b, {
		"id": "barter_t1_%s_%s" % [side, iid],
		"title": "%s (%s)" % [str(it.get("name", iid)), rword],
		"fact": HudReadouts.format_stones_tooltip(price),
		"summary": str(it.get("text", "")),
		"lines": lines,
		"footer_hint": _t_dyn(FIRST_USE_HINT),
	})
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
			"bound": out.append(_t("ui.barter.bound"))
			"reserved": out.append(_t("ui.barter.reserved"))
			"consigned": out.append(_t("ui.barter.consigned"))
			"equipped": out.append(_t("ui.barter.equipped"))
			"planted": out.append(_t("ui.barter.planted"))
			_: out.append(_t("ui.common.locked"))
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
		steps.append({"label": _t("ui.barter.fixed_ore_tariff_9_7"), "op": "=", "value": float(price), "after": float(price)})
	elif is_raw:
		var mult: float = 1.10 if is_buy else 0.90
		steps.append({"label": _t("ui.barter.formula_g_raw_no_haggle"), "op": "x", "value": mult, "after": float(price)})
	elif haggled:
		steps.append({"label": _t("ui.barter.n_30_haggle_clamped_0_84_0_792"), "op": "clamp", "value": float(price), "after": float(price), "lo": 0.84 if is_buy else 0.0, "hi": 0.792 if not is_buy else 10.0, "bound_kind": "floor" if is_buy else "ceil"})
	return {"label": _t("ui.barter.tier_1_buy_price") if is_buy else _t("ui.barter.tier_1_sell_price"), "total": float(price), "steps": steps}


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
		_add_notice_banner(ground_col, "Tier2AttitudeGate", _t("ui.barter.requires_at_least_warm_10_attitude_for_tier", {"p0": npc_name}), AMBER_PAPER)

	# Responsive 2-column layout (2-line stacked cards fit cleanly at 1280x720 and 1920x1080 with zero H scroll)
	var tray_cols := HBoxContainer.new()
	tray_cols.name = "BarterTrayColumns"
	tray_cols.add_theme_constant_override(&"separation", 6 if compact else 10)
	ground_col.add_child(tray_cols)

	# B4: YOUR OFFER
	var your_in: VBoxContainer = Illustrated.inset(tray_cols, _t("ui.barter.your_offer_selected", {"p0": _selected_player_ids.size()}))
	your_in.get_parent().name = "YourOfferPane"
	your_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	your_in.add_theme_constant_override(&"separation", 4)
	var split_note := _paper_label(_t("ui.barter.tier_2_trades_split_qty_1_per_slot"), 16, Illustrated.GILT)
	split_note.name = "QtySplitNote"
	your_in.add_child(split_note)

	if p_items.is_empty():
		var ep := _paper_label(_t("ui.barter.you_carry_no_eligible_tier_2_treasures_to_of"), 16, Illustrated.INK)
		ep.name = "YourOfferEmpty"
		your_in.add_child(ep)
	else:
		for raw_p in p_items:
			if raw_p is Dictionary:
				var card: Button = _build_tier2_card(your_in, raw_p as Dictionary, true, false, stale_ro or not can_t2)
				if _first_focus_ctl == null and card != null and not card.disabled:
					_first_focus_ctl = card

	# B5: THEIR UNEQUIPPED SURPLUS
	var their_in: VBoxContainer = Illustrated.inset(tray_cols, _t("ui.barter.their_unequipped_surplus_selected", {"p0": _selected_npc_ids.size()}))
	their_in.get_parent().name = "TheirSurplusPane"
	their_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	their_in.add_theme_constant_override(&"separation", 4)
	var r9_lbl := _paper_label(_t_dyn(RULE9_NOTE), 16, Illustrated.GILT)
	r9_lbl.name = "Rule9Note"
	their_in.add_child(r9_lbl)

	if n_items.is_empty() and n_locked.is_empty():
		var en := _paper_label(_t("ui.barter.has_no_unequipped_tier_2_surplus_to_barter", {"p0": npc_name}), 16, Illustrated.INK)
		en.name = "TheirSurplusEmpty"
		their_in.add_child(en)
	else:
		for raw_n in n_items:
			if raw_n is Dictionary:
				var card: Button = _build_tier2_card(their_in, raw_n as Dictionary, false, false, stale_ro or not can_t2)
				if _first_focus_ctl == null and card != null and not card.disabled:
					_first_focus_ctl = card
		for raw_lk in n_locked:
			if raw_lk is Dictionary:
				_build_tier2_card(their_in, raw_lk as Dictionary, false, true, true)

	# B6: FAIRNESS METER, BOOT & COMMIT FOOTER
	_build_tier2_footer(v, ground_col, stale_ro, can_t2)


func _build_tier2_card(parent: Control, it: Dictionary, is_player_side: bool, is_att_locked: bool, disable_toggle: bool) -> Button:
	var iid: String = str(it.get("id", ""))
	var name_s: String = str(it.get("name", iid))
	var qty: int = maxi(1, int(it.get("qty", 1)))
	var rarity: int = int(it.get("rarity", 1))
	var rword: String = _rarity_word(rarity)
	var out_ok: bool = bool(it.get("outbound_ok", true)) if is_player_side else (not is_att_locked)
	var is_sel: bool = _selected_player_ids.has(iid) if is_player_side else _selected_npc_ids.has(iid)
	var disabled_card: bool = disable_toggle or is_att_locked or (is_player_side and not out_ok) or _appraising

	var badges: Array[String] = _tier2_badges(it, is_player_side, is_att_locked)
	var b := Button.new()
	b.name = ("BarterPlayerCard_" if is_player_side else "BarterNpcCard_") + iid
	b.custom_minimum_size = Vector2(0, (104 if not badges.is_empty() else 66) if compact else (92 if not badges.is_empty() else 68))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.disabled = disabled_card
	_style_card_button(b, is_sel, disabled_card)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override(&"separation", 6 if compact else 8)
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.offset_left = 6
	hbox.offset_right = -6
	hbox.offset_top = 4
	hbox.offset_bottom = -4
	hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(hbox)

	if is_att_locked or (is_player_side and not out_ok):
		var lock_ic := TextureRect.new()
		lock_ic.texture = Illustrated.tex("res://assets/icons/ui/status_lock.png")
		lock_ic.custom_minimum_size = Vector2(18, 18)
		lock_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lock_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(lock_ic)
	else:
		var chk := _inline_label("[✓]" if is_sel else "[ ]", 16, Illustrated.INK)
		chk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		chk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(chk)

	hbox.add_child(_make_item_icon(str(it.get("icon", "")), rarity, 40 if compact else 48))

	# 2-line stacked card body (zero horizontal overflow at 1280x720 & 1920x1080)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override(&"separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hbox.add_child(col)

	var title_s: String = name_s + ((" ×%d" % qty) if qty > 1 else "")
	var nm := _inline_label(title_s, 16, _rarity_colour(rarity, "paper"))
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(nm)

	# Valuation line: V_npc (if appraised on player side), V_appraised, or Ask (NPC side)
	var val_str: String = ""
	var item_bd: Dictionary = {}
	if is_player_side:
		var ap_row: Dictionary = _find_appraised_player_item(iid)
		if not ap_row.is_empty():
			var v_npc: int = int(ap_row.get("v_npc", 0))
			var mult_v: float = float(ap_row.get("mult_total", 1.0))
			val_str = _t("ui.barter.v_npc", {"p0": rword, "p1": HudReadouts.format_stones(v_npc, _stone_fmt), "p2": ("%.2f" % (mult_v))})
			if ap_row.get("breakdown") is Dictionary:
				item_bd = ap_row.get("breakdown") as Dictionary
		else:
			var v_app: int = int(it.get("v_appraised", 0))
			val_str = _t("ui.barter.v_app", {"p0": rword, "p1": HudReadouts.format_stones(v_app, _stone_fmt)})
	else:
		var v_ask: int = int(it.get("v_ask", it.get("v_appraised", 0)))
		var ask_m: float = float(it.get("ask_mult", 1.25))
		val_str = _t("ui.barter.ask", {"p0": rword, "p1": HudReadouts.format_stones(v_ask, _stone_fmt), "p2": ("%.2f" % (ask_m))})
		if it.get("ask_breakdown") is Dictionary:
			item_bd = it.get("ask_breakdown") as Dictionary

	var line2 := HFlowContainer.new()
	line2.add_theme_constant_override(&"h_separation", 4)
	line2.add_theme_constant_override(&"v_separation", 2)
	line2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(line2)

	var vl := _inline_label(val_str, 16, Illustrated.GILT)
	vl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line2.add_child(vl)

	for bg in badges:
		line2.add_child(_make_status_pill(bg))

	# Structured Breakdown + Provenance + Pre-Purchase 0.55x Manual Tooltip
	var tip_lines: Array[String] = HudReadouts.format_breakdown_steps(item_bd, _stone_fmt, true)
	if not is_player_side and str(it.get("kind", "")) == "cong_phap":
		tip_lines.append(_t_dyn(MANUAL_RESALE_WARN))
	if bool(it.get("is_max_uses_pill", false)) or (str(it.get("kind", "")) == "pill" and int(Dictionary(it.get("item", {})).get("max_uses", 0)) > 0):
		tip_lines.append(_t_dyn(ELIXIR_CAP_NOTE))
	if bool(it.get("shelf_origin", false)) or bool(it.get("market_bought", false)):
		tip_lines.append(_t("ui.barter.n_0_55_shelf_market_provenance_resale_cap_ap"))
	if int(it.get("auction_lock_remaining", 0)) > 0:
		tip_lines.append(_t("ui.barter.n_0_80_recent_auction_resale_lock_season_s_r", {"p0": int(it.get("auction_lock_remaining", 0))}))
	if is_att_locked:
		tip_lines.append(_t("ui.barter.requires_attitude_to_barter", {"p0": str(it.get("band_needed", "friendly")).capitalize(), "p1": int(it.get("att_needed", 30))}))
	elif is_player_side and not out_ok:
		tip_lines.append(str(it.get("outbound_message", _t("ui.barter.cannot_barter_this_item"))))

	var fact_s: String = val_str
	b.accessibility_name = "%s, %s%s" % [title_s, val_str, (", " + ", ".join(badges)) if not badges.is_empty() else ""]
	b.set_meta(&"copy_text", "%s — %s\n%s" % [title_s, val_str, "\n".join(tip_lines)])
	b.gui_input.connect(_on_copyable_gui_input.bind(b))
	TooltipLayer.set_tip(b, {
		"id": "barter_t2_%s_%s" % ["p" if is_player_side else "n", iid],
		"title": "%s (%s)" % [name_s, rword],
		"fact": fact_s,
		"summary": str(it.get("text", "")),
		"lines": tip_lines,
		"footer_hint": _t_dyn(FIRST_USE_HINT),
	})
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
	if bool(it.get("is_max_uses_pill", false)) or (str(it.get("kind", "")) == "pill" and int(Dictionary(it.get("item", {})).get("max_uses", 0)) > 0):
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
	var foot_in: VBoxContainer = Illustrated.inset(ground_col, _t("ui.barter.fairness_meter_spirit_stone_boot"))
	foot_in.get_parent().name = "BarterFooter"
	foot_in.add_theme_constant_override(&"separation", 5)

	var cash_max: int = int(v.get("cash_max", 0))
	var npc_b_max: int = _npc_boot_max()
	var can_npc_boot: bool = cash_max > 0 and (npc_b_max > 0 or _appraisal.is_empty())

	# Boot Direction + SpinBox + Match Balance Row (HFlowContainer wraps cleanly on compact 720p)
	var boot_row := HFlowContainer.new()
	boot_row.name = "BootControlsRow"
	boot_row.add_theme_constant_override(&"h_separation", 6)
	boot_row.add_theme_constant_override(&"v_separation", 4)
	foot_in.add_child(boot_row)

	var dir_lbl := _inline_label(_t("ui.barter.boot"), 16, Illustrated.INK)
	dir_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	boot_row.add_child(dir_lbl)

	var b_you := Button.new()
	b_you.name = "BootDirPlayerBtn"
	b_you.text = _t("ui.barter.you_add")
	b_you.toggle_mode = true
	b_you.button_pressed = _boot_dir == "player_to_npc"
	b_you.custom_minimum_size = Vector2(88, 32)
	b_you.add_theme_font_size_override(&"font_size", 16)
	_style_wood_button(b_you, _boot_dir == "player_to_npc")
	b_you.disabled = stale_ro or not can_t2 or _appraising
	b_you.pressed.connect(set_boot_direction.bind("player_to_npc"))
	boot_row.add_child(b_you)
	_boot_dir_player_btn = b_you

	var b_they := Button.new()
	b_they.name = "BootDirNpcBtn"
	b_they.text = _t("ui.barter.they_add")
	b_they.toggle_mode = true
	b_they.button_pressed = _boot_dir == "npc_to_player"
	b_they.custom_minimum_size = Vector2(92, 32)
	b_they.add_theme_font_size_override(&"font_size", 16)
	_style_wood_button(b_they, _boot_dir == "npc_to_player")
	b_they.disabled = stale_ro or not can_t2 or _appraising or not can_npc_boot
	if not can_npc_boot:
		TooltipLayer.set_tip(b_they, {"id": "boot_they_dis", "title": _t("ui.barter.they_add"), "summary": _t_dyn(ZERO_CASH_NOTE) if cash_max <= 0 else _t("ui.barter.npc_cash_boot_is_capped_at_30_of_received_va")})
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
	TooltipLayer.set_tip(spin, {
		"id": "barter_boot_spin",
		"title": _t("ui.barter.spirit_stone_boot"),
		"fact": _t("ui.barter.max", {"p0": HudReadouts.format_stones(_active_boot_cap(), _stone_fmt)}),
		"summary": _t("ui.barter.editing_boot_updates_the_fairness_meter_live"),
	})
	boot_row.add_child(spin)
	_boot_spin = spin

	var match_b := Button.new()
	match_b.name = "MatchBalanceBtn"
	match_b.text = _t("ui.barter.match_balance")
	match_b.custom_minimum_size = Vector2(124, 32)
	match_b.add_theme_font_size_override(&"font_size", 16)
	_style_wood_button(match_b, false)
	match_b.disabled = stale_ro or not can_t2 or _appraising or _appraisal.is_empty()
	match_b.pressed.connect(match_balance)
	TooltipLayer.set_tip(match_b, {
		"id": "barter_match_balance",
		"title": _t("ui.barter.match_balance"),
		"summary": _t("ui.barter.auto_set_boot_to_balance_the_appraised_offer"),
	})
	boot_row.add_child(match_b)
	_match_balance_btn = match_b

	# Dark Recessed-Trough Fairness Meter (STRICTLY inside #1B120C / #2A1A12 trough — NEVER directly on #E3D4AE parchment!)
	var meter_row := HBoxContainer.new()
	meter_row.name = "FairnessMeterRow"
	meter_row.add_theme_constant_override(&"separation", 10)
	foot_in.add_child(meter_row)

	var trough := PanelContainer.new()
	trough.name = "FairnessMeterTrough"
	trough.custom_minimum_size = Vector2(180 if compact else 240, 24)
	trough.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = ROSEWOOD_DARK   # #1B120C dark recessed trough (>= 3:1 contrast for #5BD66B / #C9963A / #E5384F fills!)
	tsb.border_color = Illustrated.BRASS
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(3)
	tsb.content_margin_left = 2.0
	tsb.content_margin_right = 2.0
	tsb.content_margin_top = 2.0
	tsb.content_margin_bottom = 2.0
	trough.add_theme_stylebox_override(&"panel", tsb)
	meter_row.add_child(trough)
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
	bar_track.add_child(fill)
	_fairness_fill = fill

	var verdict_col := VBoxContainer.new()
	verdict_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	verdict_col.add_theme_constant_override(&"separation", 2)
	meter_row.add_child(verdict_col)

	var verdict_lbl := _paper_label("", 16, Illustrated.INK)
	verdict_lbl.name = "FairnessVerdictLabel"
	verdict_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
	verdict_col.add_child(verdict_lbl)
	_fairness_verdict_lbl = verdict_lbl

	var detail_lbl := _paper_label("", 16, Illustrated.GILT)
	detail_lbl.name = "FairnessDetailLabel"
	verdict_col.add_child(detail_lbl)
	_fairness_detail_lbl = detail_lbl

	# Appraisal status line ("Appraising…", Fresh, or #6E4600 Stale badge)
	var status_row := HBoxContainer.new()
	status_row.name = "AppraisalStatusRow"
	status_row.add_theme_constant_override(&"separation", 6)
	foot_in.add_child(status_row)

	if _appraising:
		var sp_ic := _inline_label("✦", 16, AMBER_PAPER)
		sp_ic.name = "AppraisingIcon"
		sp_ic.custom_minimum_size = Vector2(20, 20)
		sp_ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status_row.add_child(sp_ic)
		_spin_icon_lbl = sp_ic
		var ap_lbl := _paper_label(_t("ui.barter.appraising_running_off_thread_mirror_duels"), 16, AMBER_PAPER)
		ap_lbl.name = "AppraisingText"
		ap_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ap_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
		status_row.add_child(ap_lbl)
		_appraisal_status_lbl = ap_lbl
	elif _appraisal_stale:
		var st_lbl := _paper_label(_t("ui.barter.appraisal_out_of_date_re_appraise"), 16, AMBER_PAPER)
		st_lbl.name = "StaleAppraisalBadge"
		st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		st_lbl.accessibility_live = AccessibilityServer.LIVE_POLITE
		status_row.add_child(st_lbl)
		_appraisal_status_lbl = st_lbl
	elif not _appraisal.is_empty():
		var m_cnt: int = int(_appraisal.get("mirror_fights_run", 0))
		var from_c: bool = bool(_appraisal.get("from_cache", false))
		var ok_msg: String = _t("ui.barter.appraisal_fresh", {"p0": (_t("ui.barter.cached") if from_c else (_t("ui.barter.mirror_duels", {"p0": m_cnt}) if m_cnt > 0 else _t("ui.barter.appraised")))})
		var fr_lbl := _paper_label(ok_msg, 16, Illustrated.INK)
		fr_lbl.name = "FreshAppraisalLabel"
		fr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		status_row.add_child(fr_lbl)
		_appraisal_status_lbl = fr_lbl
	else:
		var id_lbl := _paper_label(_t("ui.barter.select_items_on_either_side_then_click_propo"), 16, Illustrated.GILT)
		id_lbl.name = "IdleAppraisalLabel"
		id_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		status_row.add_child(id_lbl)
		_appraisal_status_lbl = id_lbl

	# Armed Confirm in place OR Footer Action Buttons (strictly 1 primary gold CommitButton!)
	if not _armed.is_empty():
		_render_confirm_in_place(foot_in)
		_sync_live_boot_and_fairness()
		return

	var actions := HFlowContainer.new()
	actions.name = "BarterActionRow"
	actions.add_theme_constant_override(&"h_separation", 8)
	actions.add_theme_constant_override(&"v_separation", 4)
	foot_in.add_child(actions)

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

	var prop_btn: Button = _make_action_btn(_t("ui.barter.appraising") if _appraising else _t("ui.barter.propose_appraise_barter"), "ProposeAppraiseBtn", actions, propose_why, false)
	prop_btn.pressed.connect(_on_propose_pressed)
	_propose_btn = prop_btn

	var commit_why: String = _commit_disabled_reason(stale_ro, can_t2)
	var commit_btn: Button = _make_action_btn(_t("ui.barter.commit_barter"), "CommitBarterBtn", actions, commit_why, true)
	commit_btn.pressed.connect(_on_commit_barter_pressed)
	_commit_barter_btn = commit_btn

	var reset_btn := Button.new()
	reset_btn.name = "ResetTrayBtn"
	reset_btn.text = _t("ui.barter.reset_tray")
	reset_btn.custom_minimum_size = Vector2(96, 36)
	reset_btn.add_theme_font_size_override(&"font_size", 16)
	_style_wood_button(reset_btn, false)
	reset_btn.disabled = _appraising or (_selected_player_ids.is_empty() and _selected_npc_ids.is_empty() and _appraisal.is_empty())
	reset_btn.pressed.connect(reset_tray)
	actions.add_child(reset_btn)

	if not _appraisal.is_empty() and not bool(_appraisal.get("cargo_ok", true)):
		var over_w: int = maxi(1, int(_appraisal.get("post_cargo_weight", 0)) - int(_appraisal.get("post_cargo_capacity", 0)))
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
		_style_wood_button(_boot_dir_player_btn, _boot_dir == "player_to_npc")
	if _boot_dir_npc_btn != null and is_instance_valid(_boot_dir_npc_btn):
		_boot_dir_npc_btn.set_pressed_no_signal(_boot_dir == "npc_to_player")
		_style_wood_button(_boot_dir_npc_btn, _boot_dir == "npc_to_player")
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
		_fairness_fill.anchor_right = clampf(ratio, 0.0, 1.0)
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
		elif accepted:
			_fairness_verdict_lbl.text = _t("ui.barter.will_accept")
			_fairness_verdict_lbl.add_theme_color_override(&"font_color", Color("#1F5E2E"))
		else:
			_fairness_verdict_lbl.text = _t("ui.barter.short_by", {"p0": HudReadouts.format_stones(int(st.shortfall), _stone_fmt)})
			_fairness_verdict_lbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)

	if _fairness_detail_lbl != null and is_instance_valid(_fairness_detail_lbl):
		if has_eval:
			_fairness_detail_lbl.text = _t("ui.barter.offer_s_vs_ask_s", {"p0": HudReadouts.format_stones(int(st.offer_total), _stone_fmt), "p1": HudReadouts.format_stones(int(st.ask_total), _stone_fmt)})
		else:
			_fairness_detail_lbl.text = ""

	if _commit_barter_btn != null and is_instance_valid(_commit_barter_btn):
		var stale_ro: bool = bool(view.get("gone", false)) or not bool(view.get("npc_alive", true)) or not bool(view.get("is_here", true))
		var can_t2: bool = bool(view.get("can_barter_non_unique", int(view.get("attitude", 0)) >= 10))
		var why: String = _commit_disabled_reason(stale_ro, can_t2)
		_commit_barter_btn.disabled = why != ""
		_commit_barter_btn.accessibility_name = _t("ui.barter.commit_barter") + ((": " + why) if why != "" else "")


func _compute_fairness() -> Dictionary:
	if _appraisal.is_empty() or not bool(_appraisal.get("valid", false)):
		return {"has_eval": false, "has_fresh": false, "accepted": false, "ratio": 0.0, "shortfall": 0, "offer_total": 0, "ask_total": 0, "v_recv": 0}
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
		"v_recv": v_recv,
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
		return _t("ui.barter.offer_is_short_by", {"p0": HudReadouts.format_stones(int(st.get("shortfall", 0)), _stone_fmt)})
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
			if raw_n is Dictionary and str((raw_n as Dictionary).get("id", "")) == nid and str((raw_n as Dictionary).get("kind", "")) == "cong_phap":
				receiving_manual = true
	var boot_summary: String = _t("ui.barter.no_spirit_stone_boot")
	if _boot_amt > 0 and _boot_dir == "player_to_npc":
		boot_summary = _t("ui.barter.you_add_boot", {"p0": HudReadouts.format_stones(_boot_amt, _stone_fmt)})
	elif _boot_amt > 0 and _boot_dir == "npc_to_player":
		boot_summary = _t("ui.barter.they_add_boot", {"p0": HudReadouts.format_stones(_boot_amt, _stone_fmt)})
	lines.append(_t("ui.barter.give_s_receive_s_s_offer_s_vs_ask_s", {"p0": ", ".join(p_names) if not p_names.is_empty() else _t("ui.abode.nothing"), "p1": ", ".join(n_names) if not n_names.is_empty() else _t("ui.abode.nothing"), "p2": boot_summary, "p3": HudReadouts.format_stones(int(st.get("offer_total", 0)), _stone_fmt), "p4": HudReadouts.format_stones(int(st.get("ask_total", 0)), _stone_fmt)}))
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
	_arm_confirm("commit_barter", [_npc_id, _selected_player_ids.duplicate(), _selected_npc_ids.duplicate(), norm_dir, _boot_amt, flags], lines, _t("ui.barter.confirm_barter"), "CommitBarterBtn")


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

func _add_breakdown_row(box: Control, label: String, amount: int, bd: Dictionary, extra_notes: Array[String], node_name: String) -> void:
	var lbl := Label.new()
	lbl.name = node_name
	lbl.text = "%s: %s (%s)" % [label, HudReadouts.format_stones(amount, _stone_fmt), _t("ui.barter.breakdown")]
	lbl.focus_mode = Control.FOCUS_ALL
	lbl.mouse_filter = Control.MOUSE_FILTER_STOP
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override(&"font_size", 16)
	lbl.add_theme_color_override(&"font_color", Illustrated.CINNABAR)   # Underlined cinnabar term on parchment ONLY
	var lines: Array[String] = HudReadouts.format_breakdown_steps(bd, _stone_fmt, true)
	lines.append(_t("ui.barter.exact_value", {"p0": HudReadouts.format_stones_tooltip(amount)}))
	for ex in extra_notes:
		if not lines.has(ex):
			lines.append(ex)
	lbl.accessibility_name = "%s: %s" % [label, HudReadouts.format_stones_tooltip(amount)]
	lbl.set_meta(&"copy_text", "%s: %s\n%s" % [label, HudReadouts.format_stones_tooltip(amount), "\n".join(lines)])
	lbl.gui_input.connect(_on_copyable_gui_input.bind(lbl))
	TooltipLayer.set_tip(lbl, {
		"id": "barter_bd_" + node_name + "_" + _t1_selected_id,
		"title": str(bd.get("label", label)),
		"fact": HudReadouts.format_stones_tooltip(amount),
		"lines": lines,
		"footer_hint": _t_dyn(FIRST_USE_HINT),
	})
	box.add_child(lbl)


func _add_bulk_stepper_cluster(box: Control, max_qty: int, cur_qty: int, on_change: Callable) -> void:
	var q_lbl := _paper_label(_t("ui.barter.quantity_max", {"p0": cur_qty, "p1": max_qty}), 16, Illustrated.INK)
	q_lbl.name = "BulkQtyLabel"
	box.add_child(q_lbl)
	var flow := HFlowContainer.new()
	flow.name = "BulkSteppers"
	flow.add_theme_constant_override(&"h_separation", 4)
	flow.add_theme_constant_override(&"v_separation", 4)
	box.add_child(flow)
	var steps: Array = [
		["StepM10", "−10", maxi(1, cur_qty - 10)],
		["StepM1", "−1", maxi(1, cur_qty - 1)],
		["StepP1", "+1", mini(max_qty, cur_qty + 1)],
		["StepP10", "+10", mini(max_qty, cur_qty + 10)],
		["StepMax", _t("ui.barter.max_2", {"p0": max_qty}), max_qty],
	]
	for sp in steps:
		var b := Button.new()
		b.name = str(sp[0])
		b.text = str(sp[1])
		b.custom_minimum_size = Vector2(40, 32)   # >= 32x32 layout px hit target
		b.add_theme_font_size_override(&"font_size", 16)
		_style_wood_button(b, false)
		var target_q: int = int(sp[2])
		b.disabled = target_q == cur_qty
		b.accessibility_name = _t("ui.barter.set_quantity_to", {"p0": target_q})
		b.pressed.connect(on_change.bind(target_q))
		flow.add_child(b)


func _arm_confirm(action: String, args: Array, lines: Array[String], confirm_label: String, trigger_focus_name: String) -> void:
	_armed = {
		"action": action,
		"args": args,
		"lines": lines,
		"confirm_label": confirm_label,
		"trigger_focus_name": trigger_focus_name,
	}
	_announce_assertive(_t("ui.barter.confirm_required_focus_on_cancel", {"p0": " ".join(lines)}))
	_rebuild()


func _render_confirm_in_place(box: Control) -> void:
	var panel := PanelContainer.new()
	panel.name = "ConfirmInPlace"
	panel.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#EFE2BE"), AMBER_PAPER, 2, 6.0, 3))
	box.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override(&"separation", 4)
	panel.add_child(col)
	var hdr := _paper_label(_t("ui.barter.confirm_in_place"), 16, AMBER_PAPER)
	hdr.theme_type_variation = &"RowLabel"
	col.add_child(hdr)
	for ln in Array(_armed.get("lines", [])):
		col.add_child(_paper_label(str(ln), 16, AMBER_PAPER))
	var brow := HFlowContainer.new()
	brow.add_theme_constant_override(&"h_separation", 8)
	brow.add_theme_constant_override(&"v_separation", 4)
	col.add_child(brow)

	# Visual left-to-right matches Tab order: [Cancel] left & initially focused, [Confirm] right (single gold CommitButton)
	var cancel_b := Button.new()
	cancel_b.name = "ConfirmCancelBtn"
	cancel_b.text = _t("ui.dao_do.cancel")
	cancel_b.custom_minimum_size = Vector2(92, 34)
	cancel_b.add_theme_font_size_override(&"font_size", 16)
	_style_wood_button(cancel_b, false)
	cancel_b.pressed.connect(cancel_inline)
	brow.add_child(cancel_b)

	var ok_b := Button.new()
	ok_b.name = "ConfirmCommitBtn"
	ok_b.text = str(_armed.get("confirm_label", _t("ui.dao_do.confirm")))
	ok_b.theme_type_variation = &"CommitButton"
	_style_gold_button(ok_b)
	ok_b.custom_minimum_size = Vector2(124, 34)
	ok_b.add_theme_font_size_override(&"font_size", 16)
	var act: String = str(_armed.get("action", ""))
	var args: Array = Array(_armed.get("args", []))
	ok_b.pressed.connect(func():
		_armed = {}
		action_requested.emit(act, args))
	brow.add_child(ok_b)
	focus_later(cancel_b)


func _make_action_btn(text: String, node_name: String, parent: Control, reason: String, is_primary: bool) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.custom_minimum_size = Vector2(92, 36)
	b.add_theme_font_size_override(&"font_size", 16)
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


func _add_inline_refusal_note(box: Control, why: String, show_inv_link: bool) -> void:
	if why == "":
		return
	var rrow := HFlowContainer.new()
	rrow.name = "RefusalRow"
	rrow.add_theme_constant_override(&"h_separation", 6)
	rrow.add_theme_constant_override(&"v_separation", 4)
	box.add_child(rrow)
	var rl := _inline_label(why, 16, AMBER_PAPER)
	rl.name = "RefusalNote"
	rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	rrow.add_child(rl)
	if show_inv_link:
		var ib := Button.new()
		ib.name = "RefusalInventoryLink"
		ib.theme_type_variation = &"TextButton"
		ib.custom_minimum_size = Vector2(32, 32)
		ib.add_theme_font_size_override(&"font_size", 16)
		ib.text = _t("ui.barter.inventory")
		ib.pressed.connect(func(): open_requested.emit("inventory", "", ""))
		rrow.add_child(ib)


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
	var owner_ctl: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
	if event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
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


## Primary Antique Gold plaque style for market/barter commits (zero Cinnabar #84191B; >= 7:1 contrast).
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
	var dis := sb.duplicate() as StyleBoxFlat
	dis.bg_color = ROW_PAPER_DIS
	dis.border_color = Color(Illustrated.SEPIA, 0.7)
	b.add_theme_stylebox_override(&"normal", sb)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", hov)
	b.add_theme_stylebox_override(&"disabled", dis)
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
		return Color("#1E4E79")   # Friend blue on parchment (>= 4.5:1)
	if att < 0:
		return Color("#84191B")   # Hostile warm rust/cinnabar on parchment
	return Illustrated.INK


## Deterministic rich Barter fixture for screenshots and automated UI tests (AC-1, AC-3).
static func sample_view(stone_format_mode: String = "plain", zero_cash: bool = false, att: int = 18) -> Dictionary:
	var bd_v_npc := {
		"label": "NPC Barter Valuation",
		"total": 7388.0,
		"steps": [
			{"label": "V_appraised", "op": "=", "value": 6960.0, "after": 6960.0},
			{"label": "Mirror duel upgrade (g_eval +0.60, fit +0.75)", "op": "x", "value": 1.0615, "after": 7388.0},
		],
	}
	var bd_ask := {
		"label": "NPC Surplus Ask",
		"total": 4500.0,
		"steps": [
			{"label": "V_appraised", "op": "=", "value": 3600.0, "after": 3600.0},
			{"label": "Surplus ask markup", "op": "x", "value": 1.25, "after": 4500.0},
		],
	}
	var bd_t1_haggle := {
		"label": "Tier-1 Buy Price",
		"total": 122.0,
		"steps": [
			{"label": "Local buy price", "op": "=", "value": 135.0, "after": 135.0},
			{"label": "#30 Haggle (clamped >= 0.84×)", "op": "x", "value": 0.9037, "after": 122.0},
		],
	}
	var cash_v: int = 0 if zero_cash else 4000
	var band_s: String = "friendly" if att >= 30 else ("warm" if att >= 10 else ("neutral" if att >= 0 else "cold"))
	return {
		"ok": true,
		"npc_id": "npc_ly_thanh_phong",
		"npc_name": "Lý Thanh Phong",
		"npc_realm": "Core Formation",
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
		"portrait": {},
		"tier1_buy": [
			{
				"id": "t1_pill_1", "name": "Hoàng Long Đan", "kind": "pill", "rarity": 2, "qty": 3,
				"price": 122, "base_price": 135, "weight_unit": 1, "is_raw": false,
				"breakdown": bd_t1_haggle, "icon": "res://assets/icons/items/pill_hoi_xuan_dan.png",
				"text": "Repeatable cultivation pill offered from NPC spare goods.",
			},
			{
				"id": "t1_ore_1", "name": "Huyền Thiết", "kind": "material", "rarity": 2, "qty": 8,
				"price": 22, "base_price": 20, "weight_unit": 2, "is_raw": true,
				"icon": "res://assets/icons/items/material_tinh_thiet.png",
				"text": "On-continent raw ore (Formula G 1.10×, haggle exempt).",
			},
			{
				"id": "t1_khoang_1", "name": "Linh Thạch Khoáng", "kind": "material", "template": "linh_thach_khoang", "rarity": 1, "qty": 5,
				"price": 9, "base_price": 9, "weight_unit": 2, "is_raw": true,
				"icon": "res://assets/icons/items/material_tinh_thiet.png",
				"text": "Spirit-stone ore trades at fixed 9 buy / 7 sell everywhere.",
			},
		],
		"tier1_sell": [
			{
				"id": "t1_sell_ore", "name": "Tinh Thiết", "kind": "material", "rarity": 1, "qty": 10,
				"sell_price": 13, "base_price": 15, "weight_unit": 2, "is_raw": true, "outbound_ok": true,
				"icon": "res://assets/icons/items/material_tinh_thiet.png",
				"text": "Raw iron ore (Formula G 0.90×, origin preserved).",
			},
			{
				"id": "t1_sell_khoang", "name": "Linh Thạch Khoáng", "kind": "material", "template": "linh_thach_khoang", "rarity": 1, "qty": 4,
				"sell_price": 7, "base_price": 7, "weight_unit": 2, "is_raw": true, "outbound_ok": true,
				"icon": "res://assets/icons/items/material_tinh_thiet.png",
				"text": "Fixed 7 Spirit Stones sell everywhere.",
			},
		],
		"player_items": [
			{
				"id": "p_sword_1", "name": "Huyền Kim Phi Kiếm", "kind": "artifact", "rarity": 5, "tier": 2, "qty": 1,
				"will_split": false, "v_appraised": 6960, "outbound_ok": true, "outbound_reason": "",
				"is_natal": false, "is_forbidden_outside": false, "is_max_uses_pill": false,
				"shelf_origin": false, "market_bought": false, "auction_lock_remaining": 0, "weight_unit": 4,
				"icon": "res://assets/icons/items/named_blade-mirror-trace-sword.png",
				"text": "Tier-2 Grade-4 metal flying sword.",
			},
			{
				"id": "p_elixir_1", "name": "Tẩy Tủy Đan", "kind": "pill", "rarity": 4, "tier": 2, "qty": 2,
				"will_split": true, "v_appraised": 1200, "outbound_ok": true, "outbound_reason": "",
				"is_natal": false, "is_forbidden_outside": false, "is_max_uses_pill": true,
				"shelf_origin": false, "market_bought": false, "auction_lock_remaining": 0, "weight_unit": 1,
				"icon": "res://assets/icons/items/pill_truc_co_dan.png",
				"text": "Permanent marrow-cleansing elixir (0.79× private-elixir NPC cap).",
			},
			{
				"id": "p_shelf_1", "name": "Thanh Hỏa Đồ Phổ", "kind": "artifact_blueprint", "rarity": 4, "tier": 2, "qty": 1,
				"will_split": false, "v_appraised": 1600, "outbound_ok": true, "outbound_reason": "",
				"is_natal": false, "is_forbidden_outside": false, "is_max_uses_pill": false,
				"shelf_origin": true, "market_bought": false, "auction_lock_remaining": 0, "weight_unit": 1,
				"icon": "res://assets/icons/items/diagram_manual.png",
				"text": "Shelf-origin blueprint (max 0.55× resale).",
			},
		],
		"npc_items": [
			{
				"id": "n_mirror_1", "name": "Hàn Băng Hộ Tâm Kính", "kind": "artifact", "rarity": 4, "tier": 2, "qty": 1,
				"will_split": false, "v_appraised": 3600, "v_ask": 4500, "ask_mult": 1.25, "ask_breakdown": bd_ask,
				"is_unique": false, "is_named_or_unique": false, "market_bought_note": false, "weight_unit": 3,
				"icon": "res://assets/icons/items/named_blade-edge-hiding-robe.png",
				"text": "Ice heart-guarding mirror from NPC unequipped surplus.",
			},
			{
				"id": "n_manual_1", "name": "Thái Ất Kiếm Quyết", "kind": "cong_phap", "rarity": 4, "tier": 2, "qty": 1,
				"will_split": false, "v_appraised": 4160, "v_ask": 5200, "ask_mult": 1.25, "ask_breakdown": bd_ask,
				"is_unique": false, "is_named_or_unique": false, "market_bought_note": true, "weight_unit": 1,
				"icon": "res://assets/icons/items/cong_phap_kim.png",
				"text": "Core Formation Sword cultivation manual.",
			},
		],
		"npc_locked": [
			{
				"id": "n_uniq_1", "name": "Cửu Thiên Lôi Ấn", "kind": "artifact", "rarity": 5, "tier": 3, "qty": 1,
				"v_appraised": 18000, "v_ask": 24300, "ask_mult": 1.35, "ask_breakdown": bd_ask,
				"is_unique": true, "is_named_or_unique": true, "band_needed": "friendly", "att_needed": 30,
				"icon": "",   # Missing icon exercises PlaceholderArt!
				"text": "Unique thunder seal requiring Friendly (+30) attitude.",
			},
		],
		"sample_appraisal": {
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
			"player_items": [
				{"item_id": "p_sword_1", "v_npc": 7388, "mult_total": 1.06, "g_eval": 0.60, "fit_raw": 0.75, "breakdown": bd_v_npc},
			],
			"npc_items": [
				{"item_id": "n_mirror_1", "v_ask": 4500, "breakdown": bd_ask},
			],
		},
	}
