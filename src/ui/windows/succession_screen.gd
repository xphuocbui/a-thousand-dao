class_name SuccessionScreen
extends GameWindow
## The Continue-mode succession screen (design/gdd/codex-karmic-carryover.md, Rules 4-6, Formulas B,
## UI Requirements, AC-CK-18, AC-CK-20). Shown inside [FullScreenHost] after a Continue-mode death.
## Built strictly from read-only [method GameQuery.succession_view] dictionaries (ADR-0006): never
## reads or mutates [GameSession]; emits clean signals and [signal GameWindow.action_requested].
##
## Displays: surface-locked sticky karma bar (R-1), legacy epitaph plaque with 5% `watermark_bagua`
## and hero-framed memorial portrait/crest (R-4/R-5), brass-filigree section headers (R-2), heir
## candidate portrait showcase cards (dark-wood brass socket + `frame_portrait_hero`, painted realm
## crests, painted relationship tie badges, `DaoWayIcons` medallions, karma cost), Rebirth panel
## (3 free origins + Lineage sect/clan with painted jade/vermilion seals and carved rosewood active
## toggles per R-3), destiny perk extra-options selector (`0..max_perk_extra` clamped against unheld
## perks), and a single cinnabar primary commit CTA plus confirm-in-place "End this playthrough".

## Emitted when the player confirms succeeding as heir [param heir_id] with [param opts].

signal heir_chosen(heir_id: String, opts: Dictionary)
## Emitted when the player confirms rebirth with [param opts].
signal rebirth_chosen(opts: Dictionary)
## Emitted when the player confirms ending this playthrough.
signal end_playthrough_chosen
## Emitted when the player chooses "Keep Watching World" to continue in detached Observer Mode
## with optional [param starter_watch_pids] pre-selected from former sect leader, heirs, and close ties.
signal keep_watching_world_requested(starter_watch_pids: Array)

const DEFAULT_BASE_PERKS := 3
const DEFAULT_TOTAL_PERKS := 8
const UNAFFORDABLE_ALPHA := 0.55
const CUSTOM_THIEN_PHU_IDS := ["ngo_tinh", "can_cot", "than_hon", "khi_van", "dao_tam", "mi_luc"]
const CUSTOM_ELEMENT_IDS := ["moc", "hoa", "tho", "kim", "thuy"]
const CUSTOM_VARIANTS := [
	{"id": "phong", "origin": "innate", "requires": []},
	{"id": "huyet", "origin": "innate", "requires": []},
	{"id": "hu_khong", "origin": "innate", "requires": [], "max_elements": 2},
	{"id": "loi", "origin": "convergence", "requires": ["hoa", "kim"]},
	{"id": "am", "origin": "convergence", "requires": ["tho", "thuy"]},
	{"id": "hon_don", "origin": "convergence", "requires": ["moc", "hoa", "tho", "kim", "thuy"]},
	{"id": "quang", "origin": "transmutation", "requires": ["hoa"]},
	{"id": "bang", "origin": "transmutation", "requires": ["thuy"]},
]
const CUSTOM_STAT_DEFAULT := 45
const CUSTOM_PURITY_DEFAULT := 50
const HEIR_PERK_FALLBACK_NAMES := {
	"dao_cot": "Đạo Cốt Thiên Sinh",
	"bat_diet_dao_tam": "Bất Diệt Đạo Tâm",
	"to_truyen_linh_dien": "Tổ Truyền Linh Điền",
	"co_ngoc_tan_hon": "Cổ Ngọc Tàn Hồn",
	"thien_do_ky_duyen": "Thiên Đố Kỳ Duyên",
	"dan_tam": "Đan Tâm Thông Linh",
	"tho_nguyen": "Thọ Nguyên Dư Dả",
	"linh_can_thuan_tinh": "Linh Căn Thuần Tịnh",
}

## Reduced motion flag propagated from PlayerSettings (freezes Samsara spirit-array backdrop when true).
var reduced_motion: bool = false
## Optional pure-peek estate preview callable: `func(heir_id: String, priority_item_ids: Array, opts: Dictionary) -> Dictionary`
## (typically `GameQuery.preview_heir_estate.bind(session)`). Zero mutation to session or WorldDB (ADR-0006).
var estate_preview_fn: Callable = Callable()

var _selected_kind: String = ""  # "heir" | "rebirth_origin" | "rebirth_lineage_sect" | "rebirth_lineage_clan"
var _selected_id: String = ""  # heir_id or origin_id
var _inherit_abode_escrow: bool = true
var _reattune_abode_escrow: bool = false
var _priority_item_ids: Array[String] = []
var _last_estate_preview: Dictionary = {}
var _rebirth_name: String = "Tái Sinh"
var _rebirth_gender: String = "male"
var _rebirth_birth_mode: String = "thien_dinh"
var _custom_thien_phu: Dictionary = {
	"ngo_tinh": CUSTOM_STAT_DEFAULT,
	"can_cot": CUSTOM_STAT_DEFAULT,
	"than_hon": CUSTOM_STAT_DEFAULT,
	"khi_van": CUSTOM_STAT_DEFAULT,
	"dao_tam": CUSTOM_STAT_DEFAULT,
	"mi_luc": CUSTOM_STAT_DEFAULT,
}
var _custom_purities: Dictionary = {"moc": CUSTOM_PURITY_DEFAULT}
var _custom_variants: Array[String] = []
var _perk_extra: int = 0
var _armed_end: bool = false
var _samsara_layer: Control = null
var _keep_watching_modal_open: bool = false
var _keep_watching_scrim: ColorRect = null
var _starter_watch_candidates: Array[Dictionary] = []
var _starter_watch_selected: Dictionary = {}  # pid -> bool


func _exit_tree() -> void:
	_destroy_keep_watching_modal()
	NonCombatVfxFx.cleanup_vfx_in(self)
	_samsara_layer = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and (not visible or (is_inside_tree() and not is_visible_in_tree())):
		_destroy_keep_watching_modal()
		NonCombatVfxFx.cleanup_vfx_in(self)
		_samsara_layer = null


## True when Reduced Motion is active via settings or OS accessibility preference.
func is_reduced_motion() -> bool:
	return _UI.is_reduced_motion(reduced_motion)


## Returns the active Samsara spirit-array backdrop mounted behind the epitaph scroll (null when absent).
func samsara_backdrop() -> Control:
	return _samsara_layer if is_instance_valid(_samsara_layer) else null


## Window kind identifier for FullScreenHost routing (`"succession"`).
func kind() -> String:
	return "succession"


## Painted crest icon ID for FullScreenHost title bar (resolved via [method UiSymbols.window_icon_id]).
func window_icon_id() -> String:
	return UiSymbols.window_icon_id(kind())


## True when this SuccessionScreen is displaying a post-death succession state (`MP-33`).
func is_post_death_mode() -> bool:
	return visible and (str(view.get("status", "")) == KarmicRules.STATUS_SUCCESSION or not view.is_empty())


## Refreshes localized succession headers, heir cards, and rebirth controls in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		_rebuild()
	else:
		super.refresh_locale()


## Localized title for the Continue-mode Succession screen (or Ascension chronicle on `Phi Thăng`).
func window_title(v: Dictionary) -> String:
	var is_asc: bool = bool(v.get("ascended", false)) or str(v.get("cause", "")) == "ascended"
	return _t("ui.succession.ascended_title") if is_asc else _t("ui.succession.root_title")


## Preferred parchment column width (`900` compact, `1440` widescreen).
func column_width() -> int:
	return 900 if compact else 1440


## The active choice kind ("heir", "rebirth_origin", "rebirth_lineage_sect", "rebirth_lineage_clan", or "").
func selected_kind() -> String:
	return _selected_kind


## The active heir id or origin id ("" for lineage or no selection).
func selected_id() -> String:
	return _selected_id


## Total karma available at this succession (earned + carried).
func karma_total() -> int:
	return maxi(0, int(view.get("karma", 0)))


## Karma earned by the life that just ended.
func karma_earned() -> int:
	return maxi(0, int(view.get("karma_earned", 0)))


## Karma carried over from earlier successions of this playthrough.
func karma_carried() -> int:
	return maxi(0, karma_total() - karma_earned())


## Base karma cost of the currently selected heir or lineage option (0 for free origin / Luyện Khí heir).
func base_cost() -> int:
	if _selected_kind == "heir":
		var h: Dictionary = _find_heir(_selected_id)
		return maxi(0, int(h.get("cost", 0)))
	if _selected_kind == "rebirth_lineage_sect" or _selected_kind == "rebirth_lineage_clan":
		return maxi(0, int(Dictionary(view.get("lineage", {})).get("cost", 3)))
	return 0


## Effective birth mode of the selected successor (Rule 5: heir keeps dead life's mode; reborn chooses it).
func effective_birth_mode() -> String:
	if _selected_kind == "heir":
		var bm: String = str(view.get("birth_mode", "thien_dinh"))
		return bm if bm != "" else "thien_dinh"
	return _rebirth_birth_mode


## Unheld destiny perk count for the currently selected successor.
func current_unheld_perks() -> int:
	var total_p: int = int(view.get("total_perks", DEFAULT_TOTAL_PERKS))
	if _selected_kind == "heir":
		var h: Dictionary = _find_heir(_selected_id)
		if h.has("unheld_perks"):
			return maxi(0, int(h.unheld_perks))
		if h.has("perks"):
			return maxi(0, total_p - Array(h.perks).size())
	if view.has("unheld_perks"):
		return maxi(0, int(view.unheld_perks))
	return maxi(0, total_p)


## Maximum valid `perk_extra` for the current selection (Formula B, AC-CK-09, AC-CK-17).
func max_perk_extra() -> int:
	if effective_birth_mode() != "thien_dinh":
		return 0
	var cap_data: int = int(view.get("perk_extra_max", 3))
	var cap_karma: int = karma_total() - base_cost()
	var cap_pool: int = maxi(0, current_unheld_perks() - DEFAULT_BASE_PERKS)
	return maxi(0, mini(mini(cap_data, cap_karma), cap_pool))


## Current selected extra destiny perk options (`0..max_perk_extra()`).
func perk_extra() -> int:
	return clampi(_perk_extra, 0, max_perk_extra())


## Total karma cost of the current selection (`base_cost() + perk_extra()`).
func total_cost() -> int:
	return base_cost() + perk_extra()


## Selects affordable heir [param heir_id]. Returns false if not found or unaffordable.
func select_heir(heir_id: String) -> bool:
	var h: Dictionary = _find_heir(heir_id)
	if h.is_empty() or not _is_heir_affordable(h):
		return false
	if _selected_kind != "heir" or _selected_id != heir_id:
		_priority_item_ids.clear()
		_last_estate_preview = {}
	_selected_kind = "heir"
	_selected_id = heir_id
	_armed_end = false
	_perk_extra = clampi(_perk_extra, 0, max_perk_extra())
	_rebuild()
	return true


## True when the player intends to inherit the escrowed Cave Abode on heir succession.
func inherit_abode_escrow() -> bool:
	return _inherit_abode_escrow


## Enables or disables inheriting the escrowed Cave Abode during heir succession and refreshes the preview.
func set_inherit_abode_escrow(enabled: bool) -> void:
	_inherit_abode_escrow = enabled
	if not _inherit_abode_escrow:
		_reattune_abode_escrow = false
	_rebuild()


## True when the player opted to pay the 1-season re-attunement fee to preserve the escrowed Cave Abode's full grade.
func reattune_abode_escrow() -> bool:
	return _inherit_abode_escrow and _reattune_abode_escrow


## Enables or disables the 1-season Cave Abode re-attunement fee option and refreshes the preview.
func set_reattune_abode_escrow(enabled: bool) -> void:
	if enabled:
		_inherit_abode_escrow = true
	_reattune_abode_escrow = enabled
	_rebuild()


## Returns the player-selected priority heirloom item IDs (within the heirloom cap) for the active heir.
func priority_item_ids() -> Array[String]:
	return _priority_item_ids.duplicate()


## Toggles [param item_id] in the heir estate priority list (respecting the active heirloom cap) and rebuilds.
func toggle_priority_item(item_id: String) -> bool:
	var clean: String = item_id.strip_edges()
	if clean == "":
		return false
	var idx: int = _priority_item_ids.find(clean)
	if idx >= 0:
		_priority_item_ids.remove_at(idx)
		_rebuild()
		return true
	var cap: int = maxi(1, int(_last_estate_preview.get("heirloom_cap", 3)))
	if _priority_item_ids.size() >= cap:
		return false
	_priority_item_ids.append(clean)
	_rebuild()
	return true


## Clears all player-selected priority heirloom item pins and refreshes the preview.
func clear_priority_items() -> void:
	if _priority_item_ids.is_empty():
		return
	_priority_item_ids.clear()
	_rebuild()


## Returns the most recently evaluated read-only heir estate preview dictionary.
func current_estate_preview() -> Dictionary:
	return _last_estate_preview.duplicate(true)


## Selects a free rebirth origin [param origin_id]. Returns false if unknown.
func select_rebirth_origin(origin_id: String) -> bool:
	if not _has_origin(origin_id):
		return false
	_selected_kind = "rebirth_origin"
	_selected_id = origin_id
	_armed_end = false
	_perk_extra = clampi(_perk_extra, 0, max_perk_extra())
	_rebuild()
	return true


## Selects a paid lineage rebirth ([param lineage_kind] is `"sect"` or `"clan"`). Returns false if unavailable/unaffordable.
func select_rebirth_lineage(lineage_kind: String) -> bool:
	var lin: Dictionary = Dictionary(view.get("lineage", {}))
	var cost: int = int(lin.get("cost", 3))
	var affordable: bool = bool(lin.get("affordable", karma_total() >= cost)) and karma_total() >= cost
	if not affordable:
		return false
	if lineage_kind == "sect":
		if str(lin.get("sect_id", "")) == "" or not bool(lin.get("sect_alive", false)):
			return false
		_selected_kind = "rebirth_lineage_sect"
		_selected_id = ""
	elif lineage_kind == "clan":
		if not bool(lin.get("clan_available", false)):
			return false
		_selected_kind = "rebirth_lineage_clan"
		_selected_id = ""
	else:
		return false
	_armed_end = false
	_perk_extra = clampi(_perk_extra, 0, max_perk_extra())
	_rebuild()
	return true


## Sets extra destiny perk options clamped to `0..max_perk_extra()`.
func set_perk_extra(n: int) -> void:
	_perk_extra = clampi(n, 0, max_perk_extra())
	_rebuild()


## Sets rebirth birth mode (`"thien_dinh"` or `"tu_dinh"`).
func set_rebirth_birth_mode(mode: String) -> void:
	_rebirth_birth_mode = "tu_dinh" if mode == "tu_dinh" else "thien_dinh"
	_perk_extra = clampi(_perk_extra, 0, max_perk_extra())
	_rebuild()


## Sets rebirth gender (`"male"` or `"female"`) and refreshes.
func set_rebirth_gender(g: String) -> void:
	_rebirth_gender = "female" if g == "female" else "male"
	_rebuild()


## Sets a custom `Tự Định` rebirth innate talent (`1..100`) and refreshes.
func set_custom_stat(stat_id: String, val: int) -> void:
	if not CUSTOM_THIEN_PHU_IDS.has(stat_id):
		return
	_custom_thien_phu[stat_id] = clampi(val, 1, 100)
	if _rebirth_birth_mode == "tu_dinh":
		_rebuild()


## Toggles or sets a custom `Tự Định` rebirth base element purity (`10..100`, min 1 element).
func set_custom_element(elem_id: String, enabled: bool, purity: int = -1) -> void:
	if not CUSTOM_ELEMENT_IDS.has(elem_id):
		return
	if enabled:
		var p: int = clampi(
			purity if purity >= 10 else int(_custom_purities.get(elem_id, CUSTOM_PURITY_DEFAULT)), 10, 100
		)
		_custom_purities[elem_id] = p
	else:
		if _custom_purities.size() <= 1 and _custom_purities.has(elem_id):
			return
		_custom_purities.erase(elem_id)
	_prune_invalid_custom_variants()
	if _rebirth_birth_mode == "tu_dinh":
		_rebuild()


## Toggles a custom `Tự Định` rebirth variant root if eligible under selected base elements.
func set_custom_variant(var_id: String, enabled: bool) -> void:
	if enabled:
		if not _custom_variant_qualifies(var_id):
			return
		if not _custom_variants.has(var_id):
			_custom_variants.append(var_id)
	else:
		_custom_variants.erase(var_id)
	if _rebirth_birth_mode == "tu_dinh":
		_rebuild()


func _custom_variant_def(var_id: String) -> Dictionary:
	for vd in CUSTOM_VARIANTS:
		if str(vd.get("id", "")) == var_id:
			return vd
	return {}


func _custom_variant_qualifies(var_id: String) -> bool:
	var vd: Dictionary = _custom_variant_def(var_id)
	if vd.is_empty():
		return false
	if vd.has("max_elements") and _custom_purities.size() > int(vd.get("max_elements", 2)):
		return false
	for req_e in Array(vd.get("requires", [])):
		if not _custom_purities.has(str(req_e)):
			return false
	return true


func _prune_invalid_custom_variants() -> void:
	var kept: Array[String] = []
	for vid in _custom_variants:
		if _custom_variant_qualifies(vid):
			kept.append(vid)
	_custom_variants = kept


func _reset_custom_birth_state() -> void:
	_custom_thien_phu = {
		"ngo_tinh": CUSTOM_STAT_DEFAULT,
		"can_cot": CUSTOM_STAT_DEFAULT,
		"than_hon": CUSTOM_STAT_DEFAULT,
		"khi_van": CUSTOM_STAT_DEFAULT,
		"dao_tam": CUSTOM_STAT_DEFAULT,
		"mi_luc": CUSTOM_STAT_DEFAULT,
	}
	_custom_purities = {"moc": CUSTOM_PURITY_DEFAULT}
	_custom_variants = []


## Emits the selected heir or rebirth succession signal and [signal GameWindow.action_requested].
func confirm_selection() -> bool:
	if locked or _selected_kind == "":
		return false
	var extra: int = perk_extra()
	if _selected_kind == "heir":
		var h: Dictionary = _find_heir(_selected_id)
		if h.is_empty() or not _is_heir_affordable(h):
			return false
		var opts := {
			"perk_extra": extra,
			"defer_perk_pick": true,
			"priority_item_ids": _priority_item_ids.duplicate(),
			"inherit_abode_escrow": _inherit_abode_escrow,
			"reattune_abode_escrow": _inherit_abode_escrow and _reattune_abode_escrow,
		}
		heir_chosen.emit(_selected_id, opts)
		action_requested.emit("succeed_heir", [_selected_id, opts])
		return true
	var lin_kind: String = ""
	var origin: String = _selected_id
	if _selected_kind == "rebirth_lineage_sect":
		lin_kind = "sect"
		origin = "tong_mon"
	elif _selected_kind == "rebirth_lineage_clan":
		lin_kind = "clan"
		origin = "gia_toc"
	var clean_name: String = _rebirth_name.strip_edges()
	var ropts := {
		"name": clean_name if clean_name != "" else "Tái Sinh",
		"gender": _rebirth_gender,
		"origin": origin if origin != "" else "tan_tu",
		"birth_mode": _rebirth_birth_mode,
		"mode": "custom" if _rebirth_birth_mode == "tu_dinh" else "roll",
		"lineage_kind": lin_kind,
		"perk_extra": extra,
		"defer_perk_pick": true,
	}
	if _rebirth_birth_mode == "tu_dinh":
		_prune_invalid_custom_variants()
		var tp_out: Dictionary = {}
		for sid in CUSTOM_THIEN_PHU_IDS:
			tp_out[sid] = clampi(int(_custom_thien_phu.get(sid, CUSTOM_STAT_DEFAULT)), 1, 100)
		var pur_out: Dictionary = {}
		for eid in CUSTOM_ELEMENT_IDS:
			if _custom_purities.has(eid):
				pur_out[eid] = clampi(int(_custom_purities[eid]), 10, 100)
		if pur_out.is_empty():
			pur_out["moc"] = CUSTOM_PURITY_DEFAULT
		ropts["thien_phu"] = tp_out
		ropts["purities"] = pur_out
		ropts["variants"] = _custom_variants.duplicate()
	rebirth_chosen.emit(ropts)
	action_requested.emit("succeed_rebirth", [ropts])
	return true


## Cancels an armed "End this playthrough" confirm or open Keep Watching modal on Esc (FullScreenHost convention).
func cancel_inline() -> bool:
	if _keep_watching_modal_open:
		close_keep_watching_modal()
		return true
	if _armed_end:
		_armed_end = false
		_rebuild()
		return true
	return false


## True when the Continue-mode "Keep Watching World" heir-forfeit confirmation modal is open.
func is_keep_watching_modal_open() -> bool:
	return _keep_watching_modal_open


## Returns the suggested starter watch candidates pre-populated from the deceased cultivator's
## former sect leader, heirs, and closest ties.
func starter_watch_candidates() -> Array[Dictionary]:
	return _starter_watch_candidates.duplicate(true)


## Returns the ordered list of currently checked starter watch person IDs for Observer Mode transition.
func selected_starter_watch_pids() -> Array[String]:
	var out: Array[String] = []
	for cand in _starter_watch_candidates:
		var pid: String = str(cand.get("id", "")).strip_edges()
		if pid != "" and bool(_starter_watch_selected.get(pid, false)):
			out.append(pid)
	return out


## Sets whether starter watch candidate [param pid] is checked in the Keep Watching confirmation modal.
func set_starter_watch_selected(pid: String, selected: bool) -> void:
	var clean: String = pid.strip_edges()
	if clean == "":
		return
	_starter_watch_selected[clean] = selected


## Opens the in-screen "Keep Watching World" confirmation modal (Continue mode) explaining that pending
## heir succession is permanently forfeited while earned karma and life record stay intact, with optional
## starter watch checkboxes. In One-Life death mode, emits [signal keep_watching_world_requested] directly.
func open_keep_watching_modal() -> void:
	if locked:
		return
	if _starter_watch_candidates.is_empty():
		_init_starter_watch_candidates(view)
	if not _is_continue_succession_mode():
		confirm_keep_watching_world()
		return
	_keep_watching_modal_open = true
	_mount_keep_watching_modal()


## Closes the in-screen "Keep Watching World" confirmation modal without mutating state.
func close_keep_watching_modal() -> void:
	_keep_watching_modal_open = false
	_destroy_keep_watching_modal()


## Confirms entering detached Observer Mode and emits [signal keep_watching_world_requested] with
## the selected starter watch person IDs.
func confirm_keep_watching_world() -> void:
	if locked:
		return
	var chosen: Array = []
	for pid in selected_starter_watch_pids():
		chosen.append(pid)
	_keep_watching_modal_open = false
	_destroy_keep_watching_modal()
	keep_watching_world_requested.emit(chosen)


## Renders the succession screen from [param v], resetting stale selections when the payload changes.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
	_samsara_layer = null
	# Reset stale selection when a brand-new view arrives.
	if v != view:
		_selected_kind = ""
		_selected_id = ""
		_inherit_abode_escrow = true
		_reattune_abode_escrow = false
		_priority_item_ids.clear()
		_last_estate_preview = {}
		_perk_extra = 0
		_armed_end = false
		_keep_watching_modal_open = false
		_destroy_keep_watching_modal()
		_init_starter_watch_candidates(v)
		_rebirth_birth_mode = str(v.get("birth_mode", "thien_dinh"))
		if _rebirth_birth_mode != "tu_dinh":
			_rebirth_birth_mode = "thien_dinh"
		_reset_custom_birth_state()
	super.show_view(v, section, is_locked)


## Resets selected heir/rebirth choices and rebirth form fields when switching sessions.
func reset_session() -> void:
	_destroy_keep_watching_modal()
	_keep_watching_modal_open = false
	_starter_watch_candidates.clear()
	_starter_watch_selected.clear()
	NonCombatVfxFx.cleanup_vfx_in(self)
	_samsara_layer = null
	_selected_kind = ""
	_selected_id = ""
	_inherit_abode_escrow = true
	_reattune_abode_escrow = false
	_priority_item_ids.clear()
	_last_estate_preview = {}
	_rebirth_name = "Tái Sinh"
	_rebirth_gender = "male"
	_rebirth_birth_mode = "thien_dinh"
	_reset_custom_birth_state()
	_perk_extra = 0
	_armed_end = false
	super.reset_session()


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	NonCombatVfxFx.cleanup_vfx_in(self)
	_samsara_layer = null
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)


func _build() -> void:
	var v: Dictionary = view
	_perk_extra = clampi(_perk_extra, 0, max_perk_extra())
	add_theme_constant_override("separation", 3 if compact else 6)
	header.add_theme_constant_override("separation", 2 if compact else 4)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_sticky_header()
	var g: VBoxContainer = Illustrated.ground(body, 4 if compact else 8)
	var ground_panel: Control = g.get_parent() as Control
	if ground_panel != null:
		# Mount Samsara backdrop at child index 0 on the ground container strictly behind EpitaphScroll & cards
		# so ambient golden motes never overlap epitaph text glyphs.
		_samsara_layer = NonCombatVfxFx.attach_samsara_backdrop(ground_panel, is_reduced_motion(), true)
	_build_epitaph_and_karma(g, v)
	var left_col: VBoxContainer = g
	var right_col: VBoxContainer = g
	if not compact:
		var cols := _UI.hbox(g, 12)
		left_col = _UI.vbox(cols, 8, "", true)
		right_col = _UI.vbox(cols, 8, "", true)
	_build_heirs_section(left_col, Array(v.get("heirs", [])))
	_build_rebirth_section(right_col, v)
	_build_heir_legacy_estate_section(g, v)
	_build_perk_extra_section(g)
	_build_action_bar()


func _build_sticky_header() -> void:
	var is_asc: bool = bool(view.get("ascended", false)) or str(view.get("cause", "")) == "ascended"
	var k_total: int = karma_total()
	var k_earn: int = karma_earned()
	var k_carry: int = karma_carried()
	var spent: int = total_cost()
	var base_c: int = base_cost()
	var extra_c: int = perk_extra()
	var rem: int = maxi(0, k_total - spent)
	var total_txt: String = _t(
		"ui.succession.karma_total_pill", {"p0": k_total, "p1": k_earn, "p2": k_carry}
	)
	var spent_txt: String = _t("ui.succession.karma_spend_zero", {"p0": spent})
	var rem_txt: String = _t("ui.succession.karma_remain", {"p0": rem})
	if spent > 0:
		var role_lbl: String = (
			_t("ui.succession.role_heir") if _selected_kind == "heir" else _t("ui.succession.role_lineage")
		)
		if base_c > 0 and extra_c > 0:
			spent_txt = _t(
				"ui.succession.karma_spend_both_one" if extra_c == 1 else "ui.succession.karma_spend_both",
				{"p0": spent, "p1": base_c, "p2": role_lbl, "p3": extra_c}
			)
		elif base_c > 0:
			spent_txt = _t(
				"ui.succession.karma_spend_role", {"p0": spent, "p1": base_c, "p2": role_lbl}
			)
		elif extra_c > 0:
			spent_txt = _t(
				"ui.succession.karma_spend_perk_one" if extra_c == 1 else "ui.succession.karma_spend_perks",
				{"p0": spent, "p1": extra_c}
			)
	var karma_tip := {
		"title": _t("ui.succession.karma_title"),
		"fact": _t("ui.succession.total_earned_carried", {"p0": k_total, "p1": k_earn, "p2": k_carry}),
		"summary": _t("ui.succession.karma_belongs_to_this_continue_playthrough_o")
	}
	var fresh_tip_lines: Array = _fresh_karma_breakdown_lines(view)
	if not fresh_tip_lines.is_empty():
		karma_tip["lines"] = fresh_tip_lines
	var meta_bar: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	var pills := _UI.hflow(meta_bar, 8, 4, "KarmaStatPills")
	pills.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var total_tex: Texture2D = UiSymbols.tex("medal_rank_1_gold" if is_asc else "badge_star_dao")
	var total_pill := _make_karma_stat_pill(
		pills, "KarmaPillTotal", total_tex, total_txt, Color("#24150E"), Illustrated.BRASS, "KarmaSummary"
	)
	var kh: Label = total_pill.find_child("KarmaSummary", true, false) as Label
	TooltipLayer.set_tip(total_pill, karma_tip)
	if kh != null:
		TooltipLayer.set_tip(kh, karma_tip)
	var spent_pill := _make_karma_stat_pill(
		pills,
		"KarmaPillSpent",
		UiSymbols.tex("tp_khi_van"),
		spent_txt,
		Color("#2E1E14"),
		Illustrated.BRASS if spent > 0 else Illustrated.BRASS_DIM,
		"KarmaSpentLabel"
	)
	TooltipLayer.set_tip(spent_pill, karma_tip)
	var rem_tex: Texture2D = UiSymbols.ornament_texture("seal_jade" if rem > 0 else "seal_vermilion")
	var rem_pill := _make_karma_stat_pill(
		pills,
		"KarmaPillRemaining",
		rem_tex,
		rem_txt,
		Color("#162B20") if rem > 0 else Color("#3A1715"),
		Illustrated.BRASS if rem > 0 else Illustrated.CINNABAR,
		"KarmaRemainingLabel"
	)
	TooltipLayer.set_tip(rem_pill, karma_tip)


func _section_inset(
	parent: Control,
	key: String,
	title: String,
	icon_tex: Texture2D,
	trailing_ctrl: Control = null
) -> VBoxContainer:
	var col: VBoxContainer = Illustrated.inset(parent, "", true)
	col.add_theme_constant_override(&"separation", 4 if compact else 6)
	var hdr: HBoxContainer = Illustrated.brass_section_header(col, title, icon_tex, trailing_ctrl)
	hdr.name = "SectionHeader_" + key
	hdr.focus_mode = Control.FOCUS_ALL
	hdr.accessibility_name = title
	_headings[key] = hdr
	_heading_order.append(key)
	return col


func _build_epitaph_and_karma(parent: Control, v: Dictionary) -> void:
	var is_asc: bool = bool(v.get("ascended", false)) or str(v.get("cause", "")) == "ascended"
	var sec_icon: Texture2D = UiSymbols.tex("medal_rank_1_gold" if is_asc else "win_codex")
	var box: VBoxContainer = _section_inset(
		parent,
		"epitaph",
		_t("ui.succession.ascended_scroll") if is_asc else _t("ui.succession.epitaph_scroll"),
		sec_icon
	)
	box.get_parent().name = "EpitaphScroll"
	var ep_text: String = str(v.get("epitaph", "")).strip_edges()
	var shown_ep: String = (
		ep_text if ep_text != "" else _t("ui.succession.a_cultivator_s_flame_dims_yet_the_world_reme")
	)
	var plaque := _UI.panel(
		box,
		_UI.sb(Color("#24150E"), Illustrated.BRASS, 2, 4, 10.0 if compact else 14.0, 8.0 if compact else 10.0),
		"MemorialPlaque",
		true
	)
	_mount_bagua_watermark(plaque)
	var prow := _UI.hbox(plaque, 10 if compact else 12, "", true)

	var dead_nm: String = str(v.get("deceased_name", v.get("dead_name", ""))).strip_edges()
	var dead_realm_s: String = str(
		v.get("deceased_realm_label", v.get("realm_label", v.get("realm_name", "")))
	).strip_edges()
	var realm_idx: int = _deceased_realm_index(v)

	# Deceased cultivator hero-framed 64x64 portrait socket (authoritative deceased_portrait -> PlaceholderArt if
	# expected art is missing; legacy views omitting portrait fall back to carved brass crest with neutral frame).
	var has_authoritative_portrait_key: bool = v.has("deceased_portrait") or v.has("portrait")
	var raw_p: Variant = v.get("deceased_portrait", v.get("portrait", null))
	var ptex: Texture2D = null
	var portrait_expected: bool = false
	if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
		portrait_expected = true
		ptex = PortraitPicker.texture_for(raw_p as Dictionary)
	elif raw_p is String and str(raw_p).strip_edges() != "":
		portrait_expected = true
		ptex = Illustrated.tex(str(raw_p).strip_edges())
	elif has_authoritative_portrait_key and dead_nm != "":
		portrait_expected = true
	if ptex != null or portrait_expected:
		var med: Control = _make_hero_portrait_socket(ptex, 64.0, not is_asc, is_asc, true, "MemorialPortrait", realm_idx)
		med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		prow.add_child(med)
	else:
		var crest_box := _UI.panel(
			prow,
			Illustrated.box(Color("#1A0F0A"), Color("#E8C166") if is_asc else Illustrated.BRASS, 2, 2.0, 3),
			"MemorialKarmaCrest"
		)
		crest_box.custom_minimum_size = Vector2(68, 68)
		crest_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		crest_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var kt: Texture2D = UiSymbols.tex("medal_rank_1_gold" if is_asc else "badge_star_dao")
		if kt != null:
			var kic: TextureRect = _UI.tex_rect(
				crest_box, kt, Vector2(38, 38), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "MemorialKarmaIcon"
			)
			kic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			kic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			kic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay_hero_frame(crest_box, not is_asc, realm_idx)

	var center := _UI.vbox(prow, 4, "", true)
	center.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if dead_nm != "":
		var head_s: String = ("%s · %s" % [dead_nm, dead_realm_s]) if dead_realm_s != "" else dead_nm
		_UI.wlbl(center, head_s, 15, Illustrated.BRASS, &"HeadingLabel", "MemorialDeceasedName", true)
	if is_asc:
		var asc_bonus_n: int = maxi(0, int(v.get("ascension_karma_bonus", 0)))
		var asc_banner_s: String = (
			_t("ui.succession.ascended_banner", {"p0": asc_bonus_n})
			if asc_bonus_n > 0
			else _t("ui.succession.ascended_banner_plain")
		)
		_UI.wlbl(
			center,
			asc_banner_s,
			14 if compact else 15,
			Color("#F4D47C"),
			&"HeadingLabel",
			"AscensionBanner",
			true
		)
	_UI.wlbl(center, shown_ep, 14 if compact else 15, Illustrated.BONE, &"", "EpitaphText", true)
	_UI.filigree_rule(center, 8.0, "MemorialFiligree")

	# Inline lifetime highlights strip: Age/Passing Year · Peak Realm · Karma Earned (never a dead "—")
	var age_s: String = str(v.get("age_text", "")).strip_edges()
	if age_s == "":
		var raw_age: Variant = v.get("deceased_age", v.get("age", v.get("years_lived", v.get("dead_age", -1))))
		var yrs: int = int(roundf(float(raw_age))) if (raw_age is int or raw_age is float) else -1
		if yrs > 0:
			var max_life: int = int(roundf(float(v.get("lifespan", 0))))
			if max_life > 0:
				age_s = _t("ui.succession.age_of_lifespan", {"p0": yrs, "p1": max_life})
			else:
				age_s = _t("ui.succession.age_only", {"p0": yrs})
		else:
			var yr_val: int = int(v.get("year", v.get("death_year", 0)))
			if yr_val <= 0:
				yr_val = _extract_year_from_epitaph(shown_ep)
			if yr_val > 0:
				age_s = _t("ui.succession.year_only", {"p0": yr_val})
			else:
				age_s = _t("ui.succession.life_complete")
	var peak_realm_s: String = (
		dead_realm_s if dead_realm_s != "" else (_realm_display_name(realm_idx, _loc()) if realm_idx >= 0 else "")
	)
	var karma_earn_s: String = _t("ui.succession.karma_earned_pill", {"p0": karma_earned()})
	var hi_parts: PackedStringArray = PackedStringArray([
		UiSymbols.stat_bb("lifespan", age_s, 13, "#E8D9B5"),
	])
	if peak_realm_s != "":
		if realm_idx >= 0:
			hi_parts.append(UiSymbols.stat_bb(UiSymbols.realm_id(realm_idx), peak_realm_s, 13, "#F0D99E"))
		else:
			hi_parts.append("[color=#F0D99E]%s[/color]" % UiSymbols.escape_bbcode(peak_realm_s))
	hi_parts.append(UiSymbols.stat_bb("badge_star_dao", karma_earn_s, 13, "#E6C16E"))
	var hi_r: RichTextLabel = _UI.rtxt(
		center, "   ·   ".join(hi_parts), 13, Illustrated.BONE, true, "MemorialHighlights", true
	)
	hi_r.theme_type_variation = &"WoodRichText"
	var fresh_lines: Array = _fresh_karma_breakdown_lines(v)
	if not fresh_lines.is_empty():
		var fbd_row := _UI.hflow(center, 6, 3, "FreshKarmaBreakdownRow")
		var fbd_hdr := _UI.lbl(
			fbd_row,
			_t("ui.succession.fresh_karma_breakdown_heading"),
			12,
			Color("#E6C16E"),
			false,
			&"WoodRowLabel",
			"FreshKarmaBreakdownHeading"
		)
		fbd_hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for fl in fresh_lines:
			_make_tex_pill(
				fbd_row,
				UiSymbols.tex("badge_star_dao"),
				str(fl),
				Color("#2E1D12"),
				Illustrated.BRASS,
				Color("#F5E2AC"),
				11,
				13
			)

	var right_crests := _UI.vbox(prow, 4, "MemorialCrestColumn")
	right_crests.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	right_crests.alignment = BoxContainer.ALIGNMENT_CENTER
	if realm_idx >= 0:
		var rcrest: Control = Illustrated.realm_crest(realm_idx, 48.0, true)
		rcrest.name = "MemorialRealmCrest"
		right_crests.add_child(rcrest)
	var dead_way: Dictionary = _resolve_way_dict(v)
	if not dead_way.is_empty():
		var wbadge: PanelContainer = Illustrated.dao_way_badge(dead_way, 30.0)
		wbadge.name = "MemorialDaoWayBadge"
		right_crests.add_child(wbadge)
	right_crests.visible = right_crests.get_child_count() > 0


func _build_heirs_section(parent: Control, heirs: Array) -> void:
	var heirs_title: String = _t("ui.succession.heirs_heading", {"p0": heirs.size()})
	var count_pill := _make_tex_pill(
		null,
		UiSymbols.ornament_texture("seal_jade") if not heirs.is_empty() else UiSymbols.tex("badge_lock_brass"),
		str(heirs.size()),
		Color("#24150E") if not heirs.is_empty() else Illustrated.PAPER_TILE,
		Illustrated.BRASS if not heirs.is_empty() else Illustrated.SEPIA,
		Illustrated.BONE if not heirs.is_empty() else Illustrated.INK,
		12,
		14,
		"HeirsCountPill"
	)
	var box: VBoxContainer = _section_inset(parent, "heirs", heirs_title, UiSymbols.tex("tie_kin"), count_pill)
	box.get_parent().name = "HeirsPanel"
	if heirs.is_empty():
		var none := line(_t("ui.succession.no_living_children_or_disciples_are_eligible"), box)
		none.name = "NoHeirsLabel"
		_UI.apply_surface_ink(none, &"paper", true)
		return
	var heirs_intro := _UI.wlbl(box, _t("ui.succession.continue_directly_as_a_living_child_or_disci"), 0, null, &"RowLabel")
	_UI.apply_surface_ink(heirs_intro, &"paper", true)
	for raw in heirs:
		if not (raw is Dictionary):
			continue
		var h: Dictionary = raw
		var hid: String = str(h.get("id", ""))
		var hname: String = str(h.get("name", hid))
		var rel: String = str(h.get("relation", "heir"))
		var realm_lbl: String = str(h.get("realm_label", h.get("realm", "")))
		var h_realm_idx: int = UiSymbols.realm_index_of(h)
		var age_n: int = int(roundf(float(h.get("age", 16.0))))
		var sect_name: String = str(h.get("sect_name", ""))
		var place_name: String = str(h.get("place_name", ""))
		var cost: int = maxi(0, int(h.get("cost", 0)))
		var affordable: bool = _is_heir_affordable(h)
		var is_sel: bool = _selected_kind == "heir" and _selected_id == hid
		var heir_way: Dictionary = _resolve_way_dict(h)
		var card := _UI.panel(null, null, "HeirCard_" + hid, true)
		card.focus_mode = Control.FOCUS_ALL
		card.set_meta(&"heir_id", hid)
		card.set_meta(&"affordable", affordable)
		card.set_meta(&"heir_cost", cost)
		card.add_theme_stylebox_override(
			"panel",
			Illustrated.box(
				Illustrated.PAPER if is_sel else Illustrated.PAPER_TILE,
				Color("#C9963B") if is_sel else (Illustrated.BRASS if affordable else Illustrated.BRASS_DIM),
				3 if is_sel else (2 if affordable else 1),
				8.0,
				3
			)
		)
		if not affordable:
			card.modulate = Color(0.78, 0.78, 0.78, UNAFFORDABLE_ALPHA)
		var row_box := _UI.hbox(card, 10)
		var portrait_px: float = 60.0 if compact else 68.0
		var portrait_col := _UI.vbox(row_box, 0, "HeirPortraitCol_" + hid)
		portrait_col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		portrait_col.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		var portrait_dict: Dictionary = Dictionary(h.get("portrait", {}))
		var ptex: Texture2D = PortraitPicker.texture_for(portrait_dict) if not portrait_dict.is_empty() else null
		var pframe: PanelContainer = _make_hero_portrait_socket(
			ptex, portrait_px, not affordable, is_sel, true, "HeirPortrait_" + hid, h_realm_idx
		)
		var pframe_sb := Illustrated.box(
			Color("#22150E"),
			Color("#E8C166") if is_sel else (Illustrated.BRASS if affordable else Illustrated.BRASS_DIM),
			2,
			2.0,
			3
		)
		pframe_sb.corner_radius_bottom_left = 0
		pframe_sb.corner_radius_bottom_right = 0
		pframe.add_theme_stylebox_override(&"panel", pframe_sb)
		portrait_col.add_child(pframe)

		# Docked dark-wood prestige crest strip beneath the portrait (R-5 proportion lock: Realm + Tie + Dao Way).
		var dock_sb := Illustrated.box(
			Color("#22150E"),
			Color("#E8C166") if is_sel else (Illustrated.BRASS if affordable else Illustrated.BRASS_DIM),
			1,
			3.0,
			3
		)
		dock_sb.border_width_top = 0
		dock_sb.corner_radius_top_left = 0
		dock_sb.corner_radius_top_right = 0
		var dock := _UI.panel(portrait_col, dock_sb, "HeirCrestDock_" + hid)
		dock.custom_minimum_size = Vector2(portrait_px + 4.0, 26.0)
		dock.size_flags_horizontal = Control.SIZE_FILL
		dock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dock_row := _UI.hbox(dock, 4)
		dock_row.alignment = BoxContainer.ALIGNMENT_CENTER
		dock_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dock_rtex: Texture2D = UiSymbols.realm_tex(h_realm_idx) if h_realm_idx >= 0 else null
		if dock_rtex != null:
			var dr_ic: TextureRect = _UI.tex_rect(
				dock_row, dock_rtex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeirDockRealm_" + hid
			)
			dr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			dr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for rel_tie_id in _relation_tie_ids(rel):
			var rtie_tex: Texture2D = UiSymbols.tex(rel_tie_id)
			if rtie_tex != null:
				var rt_ic: TextureRect = _UI.tex_rect(
					dock_row, rtie_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				)
				rt_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				rt_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not heir_way.is_empty():
			var way_badge: PanelContainer = Illustrated.dao_way_badge(heir_way, 22.0)
			way_badge.name = "HeirDaoWayBadge_" + hid
			dock_row.add_child(way_badge)

		var info := _UI.vbox(row_box, 3, "", true)
		var head_row := _UI.hbox(info, 6)
		var primary_tie_tex: Texture2D = UiSymbols.tex(_primary_relation_tie_id(rel))
		if primary_tie_tex != null:
			var pt_ic: TextureRect = _UI.tex_rect(
				head_row, primary_tie_tex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "HeirRelationIcon_" + hid
			)
			pt_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pt_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_lbl := _UI.wlbl(head_row, "%s (%s)" % [hname, rel], 0, Illustrated.INK, &"HeadingLabel", "", true)
		name_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var cost_tex: Texture2D = (
			UiSymbols.tex("badge_lock_brass")
			if not affordable
			else (UiSymbols.ornament_texture("seal_jade") if cost == 0 else UiSymbols.tex("badge_star_dao"))
		)
		var cost_text: String = (
			_t("ui.succession.free_0_karma") if cost == 0 else _t("ui.succession.cost_karma", {"p0": cost})
		)
		var cost_pill := _make_tex_pill(
			head_row,
			cost_tex,
			cost_text,
			Color("#F2D4D0") if not affordable else Color("#24150E"),
			RosewoodTheme.semantic_bad_paper() if not affordable else Illustrated.BRASS,
			RosewoodTheme.semantic_bad_paper() if not affordable else Illustrated.BONE,
			12,
			14,
			"HeirCostPill_" + hid,
			"HeirCost_" + hid
		)
		var cost_l: Label = cost_pill.find_child("HeirCost_" + hid, true, false) as Label
		var realm_row := _UI.hbox(info, 6, "", true)
		var hcrest: Control = Illustrated.realm_crest(h_realm_idx, 24.0, false)
		hcrest.name = "HeirRealmCrest_" + hid
		realm_row.add_child(hcrest)
		var details_l := _UI.wlbl(
			realm_row,
			_t(
				"ui.succession.s_age_d_s_s",
				{
					"p0": realm_lbl,
					"p1": age_n,
					"p2": sect_name if sect_name != "" else _t("ui.succession.loose_cultivator"),
					"p3": place_name if place_name != "" else _t("ui.succession.unknown_place")
				}
			),
			0,
			Illustrated.INK,
			&"",
			"HeirDetails_" + hid,
			true
		)
		details_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_build_heir_identity_rows(info, h, hid)
		var notable_ties: Array = Array(h.get("notable_ties", []))
		if not notable_ties.is_empty():
			var tie_chips := _UI.hflow(info, 5, 3, "HeirTieChips_" + hid)
			for raw_t in notable_ties:
				var chip_txt: String = ""
				var tie_sym: String = "win_relationships"
				if raw_t is Dictionary:
					var td: Dictionary = raw_t as Dictionary
					var nm: String = str(td.get("name", td.get("id", "")))
					var kinds: Array = Array(td.get("kinds", []))
					if not kinds.is_empty():
						tie_sym = _tie_icon_id(str(kinds[0]))
						var k_strs: PackedStringArray = PackedStringArray()
						for k in kinds:
							k_strs.append(str(k))
						chip_txt = "%s (%s)" % [nm, ", ".join(k_strs)]
					else:
						chip_txt = nm
				elif str(raw_t) != "":
					chip_txt = str(raw_t)
				if chip_txt != "":
					_make_tex_pill(
						tie_chips,
						UiSymbols.tex(tie_sym),
						chip_txt,
						Color("#D5C49D"),
						Illustrated.SEPIA,
						Illustrated.INK,
						12,
						16
					)
		else:
			var ties_none := _UI.wlbl(
				info,
				_t("ui.succession.notable_ties", {"p0": _t("ui.auction.none")}),
				0,
				null,
				&"RowLabel",
				"HeirTies_" + hid
			)
			_UI.apply_surface_ink(ties_none, &"paper", true)
		var held_p: Array = Array(h.get("perks", []))
		if not held_p.is_empty() or h.has("unheld_perks"):
			var unheld_h: int = int(
				h.get("unheld_perks", maxi(0, int(view.get("total_perks", DEFAULT_TOTAL_PERKS)) - held_p.size()))
			)
			var perk_txt: String = _t(
				"ui.succession.destiny_perks_held_unheld_in_pool", {"p0": held_p.size(), "p1": unheld_h}
			)
			var perk_bb: String = UiSymbols.bb("badge_star_dao", 15)
			var pr: RichTextLabel = _UI.rtxt(
				info,
				(
					("%s %s" % [perk_bb, UiSymbols.auto_decorate_line(perk_txt, 13, true)])
					if perk_bb != ""
					else UiSymbols.auto_decorate_line(perk_txt, 13, true)
				),
				13,
				Illustrated.GILT,
				true,
				"HeirPerks_" + hid,
				true
			)
			pr.theme_type_variation = &"PaperRichText"
		var btn := _UI.btn(
			null,
			"",
			Callable(),
			"SelectHeir_" + hid,
			&"",
			Vector2.ZERO,
			null,
			locked or not affordable
		)
		if is_sel:
			btn.text = _t("ui.succession.selected")
			_set_btn_icon(btn, UiSymbols.ornament_texture("seal_jade"), 15)
		elif not affordable:
			btn.text = _t("ui.succession.need_karma", {"p0": cost})
			_set_btn_icon(btn, UiSymbols.tex("badge_lock_brass"), 15)
		else:
			btn.text = _t("ui.succession.choose_heir")
			_set_btn_icon(btn, UiSymbols.tex("badge_star_dao"), 15)
		_UI.style_active_tab(btn, is_sel, compact)
		var cost_a11y: String = cost_l.text if cost_l != null else cost_text
		btn.accessibility_name = "%s, %s, %s, %s" % [hname, rel, realm_lbl, cost_a11y]
		if not affordable:
			TooltipLayer.set_tip(
				btn,
				{
					"title": hname,
					"fact": cost_a11y,
					"summary":
					_t("ui.succession.not_enough_karma_costs_karma_you_have", {"p0": cost, "p1": karma_total()})
				}
			)
		else:
			TooltipLayer.set_tip(
				btn,
				{
					"title": hname,
					"fact": "%s · %s" % [realm_lbl, cost_a11y],
					"summary":
					_t("ui.succession.continue_immediately_as_at", {"p0": hname, "p1": rel, "p2": place_name})
				}
			)
		btn.pressed.connect(func(): select_heir(hid))
		info.add_child(btn)
		card.accessibility_name = "%s, %s, %s, age %d, %s" % [hname, rel, realm_lbl, age_n, cost_a11y]
		box.add_child(card)


func _build_rebirth_section(parent: Control, v: Dictionary) -> void:
	var years: int = int(v.get("rebirth_years", 16))
	var seasons: int = int(v.get("rebirth_seasons", 64))
	var rebirth_title: String = _t("ui.succession.rebirth_heading", {"p0": years})
	var box: VBoxContainer = _section_inset(
		parent, "rebirth", rebirth_title, UiSymbols.tex(UiSymbols.window_icon_id("reincarnation"))
	)
	box.get_parent().name = "RebirthPanel"
	var desc_txt: String = _t(
		"ui.succession.the_same_world_advances_years_seasons_while", {"p0": years, "p1": seasons}
	)
	var desc_r: RichTextLabel = _UI.rtxt(
		box, UiSymbols.auto_decorate_line(desc_txt, 13, true), 13, Color(Illustrated.INK, 0.85), true, "RebirthDesc", true
	)
	desc_r.theme_type_variation = &"PaperRichText"

	# Name, gender, birth mode controls for rebirth
	var id_row := _UI.hbox(box, 6)
	var name_ed := LineEdit.new()
	name_ed.name = "RebirthName"
	name_ed.text = _rebirth_name
	name_ed.placeholder_text = _t("ui.succession.successor_name")
	_UI.ctl(name_ed, {"sfh": Control.SIZE_EXPAND_FILL, "a11y": _t("ui.succession.reborn_cultivator_name")})
	name_ed.text_changed.connect(func(t: String): _rebirth_name = t)
	id_row.add_child(name_ed)
	for g_pair in [["male", _t("ui.succession.male")], ["female", _t("ui.succession.female")]]:
		var gid: String = str(g_pair[0])
		var g_active: bool = _rebirth_gender == gid
		var gb := _UI.btn(
			id_row,
			str(g_pair[1]),
			Callable(),
			"RebirthGender_" + gid,
			&""
		)
		_UI.style_active_tab(gb, g_active, compact)
		gb.accessibility_name = _t("ui.succession.gender", {"p0": str(g_pair[1])})
		gb.pressed.connect(
			func():
				_rebirth_gender = gid
				_rebuild()
		)
	var bm_row := _UI.hbox(box, 6)
	var bm_lbl := _UI.lbl(bm_row, _t("ui.succession.birth_mode"), 0, null, false, &"RowLabel")
	bm_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.apply_surface_ink(bm_lbl, &"paper", true)
	for bm_pair in [
		["thien_dinh", _t("ui.succession.birth_mode_fated")],
		["tu_dinh", _t("ui.succession.birth_mode_self_made")]
	]:
		var bmid: String = str(bm_pair[0])
		var bm_active: bool = _rebirth_birth_mode == bmid
		var bmb := _UI.btn(
			bm_row,
			str(bm_pair[1]),
			Callable(),
			"BirthMode_" + bmid,
			&""
		)
		_set_btn_icon(bmb, UiSymbols.tex("badge_star_dao" if bmid == "thien_dinh" else "win_character"), 15)
		_UI.style_active_tab(bmb, bm_active, compact)
		_UI.ctl(
			bmb,
			{
				"a11y": _t("ui.succession.rebirth_birth_mode", {"p0": str(bm_pair[1])}),
				"tip":
				{
					"title": str(bm_pair[1]),
					"summary":
					(
						_t("ui.succession.writes_to_the_codex_earns_karma_and_rolls_3")
						if bmid == "thien_dinh"
						else _t("ui.succession.custom_stats_and_free_perk_pick_earns_0_karm")
					)
				}
			}
		)
		bmb.pressed.connect(func(): set_rebirth_birth_mode(bmid))
	if _rebirth_birth_mode == "tu_dinh":
		_build_custom_birth_panel(box)

	# Free origins
	var orig_hdr := _UI.lbl(box, _t("ui.succession.ordinary_origins_free_0_karma"), 0, null, false, &"RowLabel")
	_UI.apply_surface_ink(orig_hdr, &"paper", true)
	var origins: Array = Array(v.get("origins", []))
	if origins.is_empty():
		origins = [
			{"id": "tan_tu", "name": "Tán tu", "desc": "Loose cultivator — free, poor, no sect obligations."},
			{"id": "tong_mon", "name": "Đệ tử tông môn", "desc": "Outer disciple of a sect — stipend and missions."},
			{
				"id": "gia_toc",
				"name": "Con cháu gia tộc",
				"desc": "Minor clan heir — more stones and a growing herb field."
			},
		]
	for raw_o in origins:
		if not (raw_o is Dictionary):
			continue
		var o: Dictionary = raw_o
		var oid: String = str(o.get("id", ""))
		var oname: String = str(o.get("name", oid))
		var odesc: String = str(o.get("desc", ""))
		var is_sel: bool = _selected_kind == "rebirth_origin" and _selected_id == oid
		var ocard := _UI.panel(
			box,
			Illustrated.box(
				Illustrated.PAPER if is_sel else Illustrated.PAPER_TILE,
				Color("#C9963B") if is_sel else Illustrated.BRASS_DIM,
				2 if is_sel else 1,
				5.0,
				3
			),
			"OriginCard_" + oid,
			true
		)
		var orow := _UI.hbox(ocard, 8, "", true)
		orow.add_child(_make_origin_emblem(_origin_icon_tex(oid), is_sel))
		var ocol := _UI.vbox(orow, 2, "", true)
		var ob := _UI.btn(
			ocol,
			"%s — %s  [%s]" % [oname, odesc, _t("ui.succession.free_badge")],
			func(): select_rebirth_origin(oid),
			"Origin_" + oid,
			&"",
			Vector2.ZERO,
			{"title": oname, "fact": _t("ui.succession.free_0_karma"), "summary": odesc},
			locked
		)
		if is_sel:
			_set_btn_icon(ob, UiSymbols.ornament_texture("seal_jade"), 16)
		_UI.style_active_tab(ob, is_sel, compact)
		ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ob.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_UI.ctl(
			ob,
			{
				"sfh": Control.SIZE_EXPAND_FILL,
				"a11y": _t("ui.succession.free_origin_a11y", {"name": oname, "desc": odesc})
			}
		)
		for raw_b in Array(o.get("bullets", o.get("effects", []))):
			var btxt: String = str(raw_b).strip_edges()
			if btxt != "":
				var br: RichTextLabel = _UI.rtxt(
					ocol, UiSymbols.auto_decorate_line(btxt, 13, true), 13, Illustrated.INK, true, "", true
				)
				br.theme_type_variation = &"PaperRichText"

	# Lineage rebirth (sect / clan) with survival badge and karma cost
	var lin: Dictionary = Dictionary(v.get("lineage", {}))
	var lin_cost: int = int(lin.get("cost", 3))
	var lin_afford: bool = bool(lin.get("affordable", karma_total() >= lin_cost)) and karma_total() >= lin_cost
	var lin_hdr := _UI.lbl(
		box,
		_t("ui.succession.lineage_rebirth_heading", {"p0": lin_cost}),
		0,
		null,
		false,
		&"RowLabel"
	)
	_UI.apply_surface_ink(lin_hdr, &"paper", true)
	var lbox := _UI.vbox(box, 6, "LineageBox")

	# Sect lineage row
	var sect_id: String = str(lin.get("sect_id", ""))
	var sect_name: String = str(lin.get("sect_name", ""))
	var sect_alive: bool = bool(lin.get("sect_alive", false)) and sect_id != ""
	var sect_ok: bool = sect_alive and lin_afford
	var sect_sel: bool = _selected_kind == "rebirth_lineage_sect"
	var sect_card := _UI.panel(
		lbox,
		Illustrated.box(
			Illustrated.PAPER if sect_sel else Illustrated.PAPER_TILE,
			Color("#C9963B") if sect_sel else Illustrated.BRASS_DIM,
			2 if sect_sel else 1,
			5.0,
			3
		),
		"LineageSectCard",
		true
	)
	var sect_row := _UI.hbox(sect_card, 8, "LineageSectRow", true)
	sect_row.add_child(_make_origin_emblem(UiSymbols.tex("win_sect"), sect_sel))
	var sect_col := _UI.vbox(sect_row, 3, "", true)
	var sect_badge_tex: Texture2D = (
		UiSymbols.ornament_texture("seal_jade")
		if sect_alive
		else (UiSymbols.tex("badge_lock_brass") if sect_id == "" else UiSymbols.ornament_texture("seal_vermilion"))
	)
	var sect_badge_text: String = (
		_t("ui.succession.badge_no_sect")
		if sect_id == ""
		else (
			_t("ui.succession.badge_sect_active")
			if sect_alive
			else _t("ui.succession.badge_sect_fallen")
		)
	)
	var sect_badge_fg: Color = (
		Illustrated.GILT
		if sect_id == ""
		else (RosewoodTheme.semantic_good_paper() if sect_alive else RosewoodTheme.semantic_bad_paper())
	)
	var sect_badge_bg: Color = (
		Illustrated.PAPER_TILE if sect_id == "" else (RosewoodTheme.semantic_good_bg() if sect_alive else Color("#F2D4D0"))
	)
	var sect_badge_wrap := _make_tex_pill(
		sect_col,
		sect_badge_tex,
		sect_badge_text,
		sect_badge_bg,
		sect_badge_fg,
		sect_badge_fg,
		12,
		14,
		"LineageSectBadgePill",
		"LineageSectBadge"
	)
	sect_badge_wrap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var sect_badge: Label = sect_badge_wrap.find_child("LineageSectBadge", true, false) as Label
	var sect_btn := _UI.btn(
		sect_col,
		"",
		Callable(),
		"LineageSect",
		&"",
		Vector2.ZERO,
		null,
		locked or not sect_ok
	)
	if sect_sel:
		_set_btn_icon(sect_btn, UiSymbols.ornament_texture("seal_jade"), 16)
	elif not sect_ok:
		_set_btn_icon(sect_btn, UiSymbols.tex("badge_lock_brass"), 15)
	_UI.style_active_tab(sect_btn, sect_sel, compact)
	_UI.ctl(sect_btn, {"sfh": Control.SIZE_EXPAND_FILL, "align": HORIZONTAL_ALIGNMENT_LEFT})
	sect_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var sect_title: String = sect_name if sect_name != "" else _t("ui.succession.dead_life_s_sect")
	sect_btn.text = "%s (%d karma)" % [_t("ui.succession.outer_disciple_of", {"p0": sect_title}), lin_cost]
	var sect_badge_str: String = sect_badge.text if sect_badge != null else sect_badge_text
	sect_btn.accessibility_name = "%s, %s, %d karma" % [sect_btn.text, sect_badge_str, lin_cost]
	TooltipLayer.set_tip(
		sect_btn,
		{
			"title": _t("ui.succession.sect_lineage_rebirth"),
			"fact": "%s · %d karma" % [sect_badge_str, lin_cost],
			"summary":
			_t(
				"ui.succession.begin_as_an_outer_disciple_of_if_the_sect_fa",
				{"p0": sect_title, "p1": years, "p2": lin_cost}
			)
		}
	)
	sect_btn.pressed.connect(func(): select_rebirth_lineage("sect"))

	# Clan lineage row
	var clan_avail: bool = bool(lin.get("clan_available", false))
	var clan_surname: String = str(lin.get("clan_surname", ""))
	var clan_ok: bool = clan_avail and lin_afford
	var clan_sel: bool = _selected_kind == "rebirth_lineage_clan"
	var clan_card := _UI.panel(
		lbox,
		Illustrated.box(
			Illustrated.PAPER if clan_sel else Illustrated.PAPER_TILE,
			Color("#C9963B") if clan_sel else Illustrated.BRASS_DIM,
			2 if clan_sel else 1,
			5.0,
			3
		),
		"LineageClanCard",
		true
	)
	var clan_row := _UI.hbox(clan_card, 8, "LineageClanRow", true)
	clan_row.add_child(_make_origin_emblem(UiSymbols.tex("win_abode"), clan_sel))
	var clan_col := _UI.vbox(clan_row, 3, "", true)
	var clan_fg: Color = RosewoodTheme.semantic_good_paper() if clan_avail else RosewoodTheme.semantic_bad_paper()
	var clan_bg: Color = RosewoodTheme.semantic_good_bg() if clan_avail else Color("#F2D4D0")
	var clan_badge_text: String = (
		_t("ui.succession.badge_clan_active") if clan_avail else _t("ui.succession.badge_clan_unavailable")
	)
	var clan_badge_wrap := _make_tex_pill(
		clan_col,
		UiSymbols.ornament_texture("seal_jade") if clan_avail else UiSymbols.tex("badge_lock_brass"),
		clan_badge_text,
		clan_bg,
		clan_fg,
		clan_fg,
		12,
		14,
		"LineageClanBadgePill",
		"LineageClanBadge"
	)
	clan_badge_wrap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var clan_badge: Label = clan_badge_wrap.find_child("LineageClanBadge", true, false) as Label
	var clan_btn := _UI.btn(
		clan_col,
		"",
		Callable(),
		"LineageClan",
		&"",
		Vector2.ZERO,
		null,
		locked or not clan_ok
	)
	if clan_sel:
		_set_btn_icon(clan_btn, UiSymbols.ornament_texture("seal_jade"), 16)
	elif not clan_ok:
		_set_btn_icon(clan_btn, UiSymbols.tex("badge_lock_brass"), 15)
	_UI.style_active_tab(clan_btn, clan_sel, compact)
	_UI.ctl(clan_btn, {"sfh": Control.SIZE_EXPAND_FILL, "align": HORIZONTAL_ALIGNMENT_LEFT})
	clan_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var clan_label: String = (
		(_t("ui.succession.clan", {"p0": clan_surname})) if clan_surname != "" else _t("ui.succession.dead_life_s_clan")
	)
	clan_btn.text = "%s (%d karma)" % [_t("ui.succession.born_into", {"p0": clan_label}), lin_cost]
	var clan_badge_str: String = clan_badge.text if clan_badge != null else clan_badge_text
	clan_btn.accessibility_name = "%s, %s, %d karma" % [clan_btn.text, clan_badge_str, lin_cost]
	TooltipLayer.set_tip(
		clan_btn,
		{
			"title": _t("ui.succession.clan_lineage_rebirth"),
			"fact": "%s · %d karma" % [clan_badge_str, lin_cost],
			"summary": _t("ui.succession.begin_in_your_predecessor_s_clan_region_refu")
		}
	)
	clan_btn.pressed.connect(func(): select_rebirth_lineage("clan"))


func _build_custom_birth_panel(parent: Control) -> void:
	var wrap := _UI.panel(
		parent,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 8.0, 3),
		"RebirthCustomBirthPanel",
		true
	)
	var col := _UI.vbox(wrap, 5, "RebirthCustomBirthCol", true)
	_UI.lbl(col, _t("ui.menu.custom.header"), 14, Illustrated.GILT, false, &"HeadingLabel", "RebirthCustomTitle")
	var tp_lbl := _UI.lbl(col, _t("ui.menu.custom.thien_phu"), 12, null, false, &"RowLabel")
	_UI.apply_surface_ink(tp_lbl, &"paper", true)
	var stat_box := _UI.vbox(col, 3, "RebirthCustomStatsBox")
	for sid in CUSTOM_THIEN_PHU_IDS:
		var cur_v: int = clampi(int(_custom_thien_phu.get(sid, CUSTOM_STAT_DEFAULT)), 1, 100)
		var sr := _UI.hbox(stat_box, 4, "RebirthStatRow_" + sid)
		var stex: Texture2D = UiSymbols.tex("tp_" + sid)
		if stex != null:
			var sic: TextureRect = _UI.tex_rect(sr, stex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
			sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var slbl := _UI.lbl(sr, _t("ui.menu.custom.stat." + sid), 13, Illustrated.INK, false, &"", "", true)
		slbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for step_pair in [[-5, "−5", "M5"], [-1, "−", "M1"]]:
			var delta_m: int = int(step_pair[0])
			var sb_m := _UI.btn(
				sr,
				str(step_pair[1]),
				func(): set_custom_stat(sid, cur_v + delta_m),
				"RebirthStat_%s_%s" % [sid, str(step_pair[2])],
				&"",
				Vector2(30, 24),
				null,
				locked or cur_v <= 1,
				12
			)
			_UI.style_wood_btn(sb_m, false)
		var val_l := _UI.lbl(sr, str(cur_v), 13, Illustrated.INK, false, &"HeadingLabel", "RebirthStatVal_" + sid)
		_UI.ctl(val_l, {"min": Vector2(30, 0), "halign": HORIZONTAL_ALIGNMENT_CENTER, "sfv": Control.SIZE_SHRINK_CENTER})
		for step_pair in [[1, "+", "P1"], [5, "+5", "P5"]]:
			var delta_p: int = int(step_pair[0])
			var sb_p := _UI.btn(
				sr,
				str(step_pair[1]),
				func(): set_custom_stat(sid, cur_v + delta_p),
				"RebirthStat_%s_%s" % [sid, str(step_pair[2])],
				&"",
				Vector2(30, 24),
				null,
				locked or cur_v >= 100,
				12
			)
			_UI.style_wood_btn(sb_p, false)
	var lc_lbl := _UI.lbl(col, _t("ui.menu.custom.linh_can"), 12, null, false, &"RowLabel")
	_UI.apply_surface_ink(lc_lbl, &"paper", true)
	var elem_box := _UI.vbox(col, 3, "RebirthCustomElementsBox")
	for eid in CUSTOM_ELEMENT_IDS:
		var has_e: bool = _custom_purities.has(eid)
		var pur: int = clampi(int(_custom_purities.get(eid, CUSTOM_PURITY_DEFAULT)), 10, 100)
		var er := _UI.hbox(elem_box, 4, "RebirthElemRow_" + eid)
		var is_last_elem: bool = has_e and _custom_purities.size() <= 1
		var ebtn := _UI.btn(
			er,
			_t("ui.menu.custom.elem." + eid),
			func(): set_custom_element(eid, not has_e),
			"RebirthElemToggle_" + eid,
			&"",
			Vector2(120, 26),
			_t("ui.menu.custom.min_one_elem_tip") if is_last_elem else null,
			locked or is_last_elem,
			12
		)
		_set_btn_icon(ebtn, UiSymbols.tex("elem_" + eid), 15)
		_UI.style_active_tab(ebtn, has_e, true)
		ebtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ebtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if has_e:
			for step_pair in [[-10, "−10", "M10"], [-1, "−", "M1"]]:
				var dp: int = int(step_pair[0])
				var eb_m := _UI.btn(
					er,
					str(step_pair[1]),
					func(): set_custom_element(eid, true, pur + dp),
					"RebirthElem_%s_%s" % [eid, str(step_pair[2])],
					&"",
					Vector2(32, 24),
					null,
					locked or pur <= 10,
					12
				)
				_UI.style_wood_btn(eb_m, false)
			var pl := _UI.lbl(er, str(pur), 13, Illustrated.INK, false, &"HeadingLabel", "RebirthElemVal_" + eid)
			_UI.ctl(pl, {"min": Vector2(30, 0), "halign": HORIZONTAL_ALIGNMENT_CENTER, "sfv": Control.SIZE_SHRINK_CENTER})
			for step_pair in [[1, "+", "P1"], [10, "+10", "P10"]]:
				var up: int = int(step_pair[0])
				var eb_p := _UI.btn(
					er,
					str(step_pair[1]),
					func(): set_custom_element(eid, true, pur + up),
					"RebirthElem_%s_%s" % [eid, str(step_pair[2])],
					&"",
					Vector2(32, 24),
					null,
					locked or pur >= 100,
					12
				)
				_UI.style_wood_btn(eb_p, false)
	var var_lbl := _UI.lbl(col, _t("ui.menu.custom.variants"), 12, null, false, &"RowLabel")
	_UI.apply_surface_ink(var_lbl, &"paper", true)
	var vflow := _UI.hflow(col, 5, 4, "RebirthCustomVariantsFlow")
	for vd in CUSTOM_VARIANTS:
		var vid: String = str(vd.id)
		var qual: bool = _custom_variant_qualifies(vid)
		var picked: bool = qual and _custom_variants.has(vid)
		var vtip_summary: String = _t("ui.menu.custom.variant_innate_tip")
		if vd.has("max_elements"):
			vtip_summary = _t("ui.menu.custom.variant_req_tip", {"p0": _t("ui.menu.custom.variant_void_req")})
		elif not Array(vd.get("requires", [])).is_empty():
			var req_names: PackedStringArray = PackedStringArray()
			for reid in Array(vd.get("requires", [])):
				req_names.append(_t("ui.menu.custom.elem." + str(reid)))
			vtip_summary = _t("ui.menu.custom.variant_req_tip", {"p0": " + ".join(req_names)})
		var vb := _UI.btn(
			vflow,
			_t("ui.menu.custom.var." + vid),
			func(): set_custom_variant(vid, not picked),
			"RebirthVariant_" + vid,
			&"",
			Vector2(0, 26),
			{"title": _t("ui.menu.custom.var." + vid), "summary": vtip_summary},
			locked or not qual,
			12
		)
		_set_btn_icon(vb, UiSymbols.tex("elem_" + vid), 15)
		_UI.style_active_tab(vb, picked, true)


func _fresh_karma_bucket_label(bucket_key: String) -> String:
	match bucket_key.strip_edges().to_lower():
		"great_project_patronage":
			return _t("ui.succession.karma_src.great_project_patronage")
		"major_quest_clear":
			return _t("ui.succession.karma_src.major_quest_clear")
		"legendary_quest_clear":
			return _t("ui.succession.karma_src.legendary_quest_clear")
		"na_ht_stage_climb":
			return _t("ui.succession.karma_src.na_ht_stage_climb")
		"ascension_clear":
			return _t("ui.succession.karma_src.ascension_clear")
		"dao_stele_karma_boon":
			return _t("ui.succession.karma_src.dao_stele_karma_boon")
		_:
			return bucket_key.replace("_", " ").capitalize()


func _fresh_karma_breakdown_lines(v: Dictionary) -> Array:
	var raw_bd: Variant = v.get("fresh_karma_breakdown", null)
	if not (raw_bd is Dictionary) or (raw_bd as Dictionary).is_empty():
		return []
	var bd: Dictionary = raw_bd as Dictionary
	var keys: Array = bd.keys()
	keys.sort()
	var lines: Array = []
	for k in keys:
		var pts: int = int(bd[k])
		if pts != 0:
			lines.append("%s %+d" % [_fresh_karma_bucket_label(str(k)), pts])
	return lines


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


func _resolve_estate_preview(v: Dictionary) -> Dictionary:
	if _selected_kind != "heir" or _selected_id == "":
		return {}
	var opts := {
		"inherit_abode_escrow": _inherit_abode_escrow,
		"reattune_abode_escrow": _inherit_abode_escrow and _reattune_abode_escrow,
	}
	if estate_preview_fn.is_valid():
		var res_v: Variant = estate_preview_fn.call(_selected_id, _priority_item_ids.duplicate(), opts)
		if res_v is Dictionary:
			return (res_v as Dictionary).duplicate(true)
	var by_heir: Dictionary = Dictionary(v.get("estate_previews", {}))
	if by_heir.has(_selected_id) and by_heir[_selected_id] is Dictionary:
		return (by_heir[_selected_id] as Dictionary).duplicate(true)
	var direct_v: Variant = v.get("estate_preview", {})
	return (direct_v as Dictionary).duplicate(true) if direct_v is Dictionary else {}


func _build_heir_legacy_estate_section(parent: Control, v: Dictionary) -> void:
	var abode_esc: Dictionary = Dictionary(v.get("abode_escrow", {}))
	var asc_ids_top: Array = Array(v.get("ascension_heirlooms", []))
	var estate: Dictionary = _resolve_estate_preview(v)
	_last_estate_preview = estate
	if estate.has("abode_escrow") and estate.get("abode_escrow") is Dictionary and not (estate.get("abode_escrow") as Dictionary).is_empty():
		abode_esc = estate.get("abode_escrow") as Dictionary
	var has_estate_data: bool = bool(estate.get("ok", false)) or not Array(estate.get("eligible_heirloom_pool", [])).is_empty() or not Array(estate.get("protected_planted_herbs", [])).is_empty()
	if _selected_kind != "heir":
		if abode_esc.is_empty() and asc_ids_top.is_empty():
			return
		var hint_box: VBoxContainer = _section_inset(
			parent,
			"estate_legacy",
			_t("ui.succession.estate_escrow_title"),
			UiSymbols.tex("win_abode")
		)
		hint_box.get_parent().name = "HeirLegacyHintPanel"
		var parts: PackedStringArray = PackedStringArray()
		if not abode_esc.is_empty():
			parts.append(
				_t("ui.succession.abode_escrow_waiting", {"name": str(abode_esc.get("place_name", abode_esc.get("place_id", ""))), "grade": int(abode_esc.get("grade", 1))})
			)
		if not asc_ids_top.is_empty():
			parts.append(
				_t("ui.succession.ascension_heirlooms_waiting", {"p0": asc_ids_top.size()})
			)
		_UI.wlbl(hint_box, " ".join(parts), 13, Illustrated.INK, &"", "HeirLegacyHintText", true)
		return

	if abode_esc.is_empty() and not has_estate_data and asc_ids_top.is_empty():
		return

	var box: VBoxContainer = _section_inset(
		parent,
		"estate_legacy",
		_t("ui.succession.estate_escrow_title"),
		UiSymbols.tex("win_abode")
	)
	box.get_parent().name = "HeirLegacyEstatePanel"

	# 1. Cave Abode Escrow controls (free -1 grade vs 1-season re-attunement fee)
	if not abode_esc.is_empty():
		var ab_panel := _UI.panel_vbox(
			box,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 6.0, 2),
			4,
			"CaveAbodeEscrowPanel"
		)
		var ab_name: String = str(abode_esc.get("place_name", abode_esc.get("place_id", "")))
		var prev_grade: int = maxi(1, int(abode_esc.get("grade", 1)))
		var step_down_grade: int = maxi(1, prev_grade - 1)
		var reattune_fee: int = int(
			abode_esc.get("reattune_fee_lt", estate.get("reattune_fee_lt", v.get("abode_reattune_fee_lt", 0)))
		)
		var reattune_affordable: bool = (
			bool(abode_esc.get("reattune_affordable", true))
			if abode_esc.has("reattune_affordable")
			else bool(estate.get("reattune_affordable", true))
		)
		if not reattune_affordable and _reattune_abode_escrow:
			_reattune_abode_escrow = false
		_UI.wlbl(
			ab_panel,
			_t("ui.succession.abode_escrow_header", {"name": ab_name, "grade": prev_grade}),
			14,
			Illustrated.INK,
			&"HeadingLabel",
			"AbodeEscrowTitle",
			true
		)
		var ctrl_row := _UI.hflow(ab_panel, 6, 4, "AbodeEscrowControls")
		var inherit_btn := _UI.btn(
			ctrl_row,
			_t("ui.succession.inherit_abode_toggle_on" if _inherit_abode_escrow else "ui.succession.inherit_abode_toggle_off"),
			func(): set_inherit_abode_escrow(not _inherit_abode_escrow),
			"InheritAbodeEscrowToggle",
			&"",
			Vector2.ZERO,
			{
				"title": _t("ui.succession.abode_escrow_tip_title"),
				"summary": _t("ui.succession.abode_escrow_tip_body"),
			},
			locked
		)
		_UI.style_active_tab(inherit_btn, _inherit_abode_escrow, compact)
		_set_btn_icon(inherit_btn, UiSymbols.tex("win_abode"), 15)

		if _inherit_abode_escrow:
			var free_btn := _UI.btn(
				ctrl_row,
				_t("ui.succession.abode_mode_free_stones", {"g": step_down_grade}),
				func(): set_reattune_abode_escrow(false),
				"AbodeEscrowModeFree",
				&"",
				Vector2.ZERO,
				{
					"title": _t("ui.succession.abode_mode_free_title"),
					"summary": _t("ui.succession.abode_mode_free_tip", {"g": step_down_grade}),
				},
				locked
			)
			_UI.style_active_tab(free_btn, not _reattune_abode_escrow, compact)
			var fee_str: String = HudReadouts.stones_text(float(reattune_fee))
			var fee_txt: String = (
				_t("ui.succession.abode_mode_reattune_stones", {"g": prev_grade, "fee": fee_str})
				if reattune_fee > 0
				else _t("ui.succession.abode_mode_reattune_generic", {"g": prev_grade})
			)
			var reattune_tip: Dictionary = (
				{
					"title": _t("ui.succession.abode_reattune_tip_title"),
					"fact": _t("ui.succession.abode_reattune_unaffordable_fact", {"fee": fee_str}),
					"summary": _t("ui.succession.abode_reattune_unaffordable_tip", {"fee": fee_str}),
				}
				if not reattune_affordable
				else {
					"title": _t("ui.succession.abode_reattune_tip_title"),
					"fact": (
						_t("ui.succession.abode_reattune_fee_fact", {"fee": fee_str})
						if reattune_fee > 0
						else _t("ui.succession.abode_reattune_generic_fact")
					),
					"summary": _t("ui.succession.abode_reattune_tip_body", {"g": prev_grade}),
				}
			)
			var reattune_btn := _UI.btn(
				ctrl_row,
				fee_txt,
				func(): set_reattune_abode_escrow(true),
				"AbodeEscrowModeReattune",
				&"",
				Vector2.ZERO,
				reattune_tip,
				locked or not reattune_affordable
			)
			_UI.style_active_tab(reattune_btn, _reattune_abode_escrow and reattune_affordable, compact)
			_set_btn_icon(reattune_btn, UiSymbols.tex("lt"), 14)
		else:
			_UI.wlbl(
				ab_panel,
				_t("ui.succession.abode_escrow_decline_warn"),
				12,
				Illustrated.CINNABAR,
				&"RowLabel",
				"AbodeEscrowDeclineWarn",
				true
			)

	# 2. Interactive Heir Estate Priority Picker (within 3-heirloom cap) + Protected Planted Herbs + Ascension Heirlooms
	if has_estate_data:
		var est_panel := _UI.panel_vbox(
			box,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2),
			5,
			"HeirEstatePriorityPanel"
		)
		var h_cap: int = maxi(1, int(estate.get("heirloom_cap", 3)))
		var m_cap: int = maxi(0, int(estate.get("misc_cap", 5)))
		var purse_inh: int = maxi(0, int(estate.get("purse_inherited", 0)))
		var sel_ids: Array = Array(estate.get("selected_heirloom_ids", []))
		var disp_ids: Array = Array(estate.get("displaced_heirloom_ids", []))
		var prom_ids: Array = Array(estate.get("promoted_heirloom_ids", []))
		var misc_ids: Array = Array(estate.get("misc_item_ids", []))
		var asc_ids: Array = Array(estate.get("ascension_heirloom_ids", asc_ids_top))
		var planted_herbs: Array = Array(estate.get("protected_planted_herbs", []))
		var pool: Array = Array(estate.get("eligible_heirloom_pool", []))
		var rejected: Array = Array(estate.get("rejected_priorities", []))

		var sum_row := _UI.hflow(est_panel, 8, 3, "EstateSummaryRow")
		_UI.icon_pill(
			sum_row,
			"linh_thach",
			_t("ui.succession.estate_purse_stones", {"p0": HudReadouts.stones_text(float(purse_inh))}),
			Color("#24150E"),
			Illustrated.BRASS,
			Illustrated.BONE,
			12,
			14,
			"EstatePursePill"
		)
		_UI.icon_pill(
			sum_row,
			"badge_star_dao",
			_t("ui.succession.estate_heirloom_cap_pill", {"used": sel_ids.size(), "cap": h_cap, "pins": _priority_item_ids.size()}),
			Color("#24150E"),
			Illustrated.BRASS,
			Illustrated.BONE,
			12,
			14,
			"EstateHeirloomCapPill"
		)
		if m_cap > 0:
			_UI.icon_pill(
				sum_row,
				"win_inventory",
				_t("ui.succession.estate_misc_cap_pill", {"used": misc_ids.size(), "cap": m_cap}),
				Illustrated.PAPER,
				Illustrated.SEPIA,
				Illustrated.INK,
				12,
				14,
				"EstateMiscCapPill"
			)
		if not _priority_item_ids.is_empty():
			var clr_btn := _UI.btn(
				sum_row,
				_t("ui.succession.clear_priority_pins"),
				func(): clear_priority_items(),
				"ClearPriorityItemsBtn",
				&"",
				Vector2.ZERO,
				null,
				locked,
				12
			)
			_UI.style_wood_btn(clr_btn, false)

		# Separate Protected Planted Herbs block (outside the 3-heirloom cap)
		var herb_box := _UI.panel_vbox(
			est_panel,
			Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.72), 1, 5.0, 2),
			2,
			"ProtectedPlantedHerbsBox"
		)
		_UI.wlbl(
			herb_box,
			_t("ui.succession.protected_herbs_heading", {"p0": planted_herbs.size(), "cap": h_cap}),
			12 if compact else 13,
			RosewoodTheme.semantic_good_paper() if not planted_herbs.is_empty() else Color(Illustrated.INK, 0.78),
			&"HeadingLabel",
			"ProtectedHerbsHeading",
			true
		)
		if planted_herbs.is_empty():
			_UI.wlbl(
				herb_box,
				_t("ui.succession.protected_herbs_none"),
				12,
				Color(Illustrated.INK, 0.75),
				&"",
				"ProtectedHerbsNone",
				true
			)
		else:
			var h_flow := _UI.hflow(herb_box, 5, 3, "ProtectedHerbsFlow")
			for raw_ph in planted_herbs:
				if raw_ph is Dictionary:
					var ph: Dictionary = raw_ph as Dictionary
					var ph_nm: String = str(ph.get("name", ph.get("id", "")))
					var ph_plot: int = int(ph.get("plot", -1))
					var chip_s: String = (
						"%s %s" % [ph_nm, _t("ui.succession.plot_index", {"n": ph_plot + 1})]
						if ph_plot >= 0
						else ph_nm
					)
					_UI.icon_pill(
						h_flow,
						"sym_herb",
						chip_s,
						RosewoodTheme.semantic_good_bg(),
						RosewoodTheme.semantic_good_paper(),
						RosewoodTheme.semantic_good_paper(),
						11,
						14,
						"ProtectedHerb_" + str(ph.get("id", ""))
					)

		# Escrowed Ascension Heirlooms notice
		if not asc_ids.is_empty():
			var asc_p := _UI.panel_vbox(
				est_panel,
				Illustrated.box(Color("#2E1E12"), Color("#E8C166"), 1, 5.0, 2),
				2,
				"AscensionHeirloomsNotice"
			)
			_UI.wlbl(
				asc_p,
				_t("ui.succession.ascension_heirlooms_banner", {"p0": asc_ids.size()}),
				12,
				Color("#F5E2AC"),
				&"RowLabel",
				"",
				true
			)

		# Interactive Eligible Heirloom Pool Picker
		_UI.wlbl(
			est_panel,
			_t("ui.succession.priority_picker_heading", {"cap": h_cap}),
			12 if compact else 13,
			Illustrated.INK,
			&"HeadingLabel",
			"PriorityPickerHeading",
			true
		)
		var list_box := _UI.vbox(est_panel, 3, "HeirloomPriorityList")
		if pool.is_empty():
			_UI.wlbl(
				list_box,
				_t("ui.succession.priority_pool_empty"),
				12,
				Color(Illustrated.INK, 0.72),
				&"",
				"",
				true
			)
		else:
			for raw_it in pool:
				if not (raw_it is Dictionary):
					continue
				var it: Dictionary = raw_it as Dictionary
				var iid: String = str(it.get("id", ""))
				if iid == "":
					continue
				var iname: String = str(it.get("name", iid))
				var is_pinned: bool = _priority_item_ids.has(iid)
				var is_sel_hl: bool = sel_ids.has(iid)
				var is_disp: bool = disp_ids.has(iid)
				var is_prom: bool = prom_ids.has(iid)
				var is_asc_it: bool = bool(it.get("is_ascension", false)) or asc_ids.has(iid)
				var is_misc: bool = misc_ids.has(iid)
				var irow := _UI.hbox(list_box, 6, "PriorityItemRow_" + iid)
				var tags := PackedStringArray()
				if is_asc_it:
					tags.append(_t("ui.succession.tag_ascension"))
				if is_pinned:
					tags.append(_t("ui.succession.tag_pinned"))
				elif is_prom:
					tags.append(_t("ui.succession.tag_promoted"))
				elif is_sel_hl:
					tags.append(_t("ui.succession.tag_selected"))
				elif is_disp:
					tags.append(_t("ui.succession.tag_displaced"))
				elif is_misc:
					tags.append(_t("ui.succession.tag_misc"))
				var tier_s: String = _t_or("ui.succession.tier_short", "Tier {t}", "Bậc {t}", {"t": int(it.get("tier", 0))})
				var lbl_s: String = "%s (%s)%s" % [iname, tier_s, (" · [%s]" % ", ".join(tags)) if not tags.is_empty() else ""]
				var ilbl := _UI.wlbl(
					irow,
					lbl_s,
					12 if compact else 13,
					RosewoodTheme.semantic_good_paper() if is_sel_hl else (Color("#8B5A1E") if is_disp else Illustrated.INK),
					&"RowLabel",
					"",
					true
				)
				ilbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var pin_dis: bool = locked or (not is_pinned and _priority_item_ids.size() >= h_cap)
				var pbtn := _UI.btn(
					irow,
					_t("ui.succession.unpin_btn") if is_pinned else _t("ui.succession.pin_priority_btn"),
					func(): toggle_priority_item(iid),
					"PriorityItem_" + iid,
					&"",
					Vector2(92, 26),
					null,
					pin_dis,
					12
				)
				_UI.style_active_tab(pbtn, is_pinned, true)

		if not rejected.is_empty():
			var rej_box := _UI.vbox(est_panel, 2, "RejectedPrioritiesBox")
			for raw_rj in rejected:
				if raw_rj is Dictionary:
					var rjd: Dictionary = raw_rj as Dictionary
					_UI.wlbl(
						rej_box,
						_t("ui.succession.rejected_priority_line", {"id": str(rjd.get("id", "")), "reason": str(rjd.get("reason", ""))}),
						11,
						Illustrated.CINNABAR,
						&"",
						"",
						true
					)


func _build_perk_extra_section(parent: Control) -> void:
	var box: VBoxContainer = _section_inset(
		parent, "perks", _t("ui.succession.destiny_perk_options"), UiSymbols.tex("badge_star_dao")
	)
	box.get_parent().name = "PerkExtraPanel"
	var bm: String = effective_birth_mode()
	var unheld: int = current_unheld_perks()
	var max_ex: int = max_perk_extra()
	var cur_ex: int = perk_extra()
	var info_txt: String = ""
	if bm != "thien_dinh":
		info_txt = _t("ui.succession.self_made_birth_choose_any_of_the_unheld_des", {"p0": unheld})
	elif unheld <= 0:
		info_txt = _t("ui.succession.this_successor_already_holds_all_destiny_per")
	elif unheld <= DEFAULT_BASE_PERKS:
		info_txt = _t("ui.succession.all_remaining_unheld_destiny_perks_will_be_o", {"p0": unheld})
	else:
		var shown_opts: int = mini(unheld, DEFAULT_BASE_PERKS + cur_ex)
		info_txt = _t(
			"ui.succession.roll_d_destiny_perk_options_3_base_d_extra_a",
			{"p0": shown_opts, "p1": cur_ex, "p2": unheld, "p3": max_ex}
		)
	var perk_row := _UI.hbox(box, 10, "", true)
	perk_row.add_child(
		_make_origin_emblem(UiSymbols.tex("medal_rank_1_gold" if cur_ex > 0 else "badge_star_dao"), cur_ex > 0)
	)
	var perk_col := _UI.vbox(perk_row, 4, "", true)
	var info_r: RichTextLabel = _UI.rtxt(
		perk_col, UiSymbols.auto_decorate_line(info_txt, 14, true), 14, Illustrated.INK, true, "PerkExtraInfo", true
	)
	info_r.theme_type_variation = &"PaperRichText"
	var ctrl_row := _UI.hbox(perk_col, 8)
	var minus := _UI.btn(
		ctrl_row,
		"−",
		func(): set_perk_extra(cur_ex - 1),
		"PerkExtraMinus",
		&"",
		Vector2(32, 28),
		_t("ui.succession.remove_1_extra_destiny_perk_option_refunds_1"),
		locked or cur_ex <= 0 or bm != "thien_dinh"
	)
	_UI.style_wood_btn(minus, false)
	minus.accessibility_name = _t("ui.succession.decrease_extra_destiny_perk_options")
	var val_lbl := _UI.lbl(
		ctrl_row,
		_t("ui.succession.extra_options", {"p0": cur_ex, "p1": max_ex}),
		0,
		Illustrated.INK,
		false,
		&"HeadingLabel",
		"PerkExtraValue"
	)
	val_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var plus := _UI.btn(
		ctrl_row,
		"+",
		func(): set_perk_extra(cur_ex + 1),
		"PerkExtraPlus",
		&"",
		Vector2(32, 28),
		_t("ui.succession.spend_1_karma_for_1_extra_destiny_perk_optio", {"p0": max_ex}),
		locked or cur_ex >= max_ex or bm != "thien_dinh"
	)
	_UI.style_wood_btn(plus, false)
	plus.accessibility_name = _t("ui.succession.increase_extra_destiny_perk_options")


func _build_action_bar() -> void:
	var confirm_disabled: bool = locked or _selected_kind == ""
	var confirm := _UI.btn(
		null, "", Callable(), "ConfirmSuccession", &"CommitButton", Vector2.ZERO, null, confirm_disabled
	)
	_set_btn_icon(
		confirm,
		UiSymbols.tex("badge_lock_brass") if confirm_disabled else UiSymbols.ornament_texture("seal_jade"),
		16
	)
	if _selected_kind == "heir":
		var h: Dictionary = _find_heir(_selected_id)
		confirm.text = _t(
			"ui.succession.continue_as_karma", {"p0": str(h.get("name", _selected_id)), "p1": total_cost()}
		)
	elif _selected_kind == "rebirth_origin":
		confirm.text = _t("ui.succession.begin_rebirth_karma", {"p0": total_cost()})
	elif _selected_kind == "rebirth_lineage_sect":
		confirm.text = _t("ui.succession.rebirth_into_sect_karma", {"p0": total_cost()})
	elif _selected_kind == "rebirth_lineage_clan":
		confirm.text = _t("ui.succession.rebirth_into_clan_karma", {"p0": total_cost()})
	else:
		confirm.text = _t("ui.succession.select_an_heir_or_rebirth_option")
	confirm.accessibility_name = confirm.text
	TooltipLayer.set_tip(
		confirm,
		{
			"title": confirm.text,
			"summary":
			_t(
				"ui.succession.spend_karma_remaining_and_begin_the_next_lif",
				{"p0": total_cost(), "p1": maxi(0, karma_total() - total_cost())}
			)
		}
	)
	confirm.pressed.connect(func(): confirm_selection())
	bar.add_child(confirm)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var watch_btn := _UI.btn(
		bar,
		_t_or("ui.succession.keep_watching_world", "Keep Watching World", "Tiếp Tục Quan Sát"),
		func(): open_keep_watching_modal(),
		"KeepWatchingWorldBtn",
		&"",
		Vector2.ZERO,
		{
			"title": _t_or("ui.succession.keep_watching_world", "Keep Watching World", "Tiếp Tục Quan Sát"),
			"summary": _t_or(
				"ui.succession.keep_watching_tip",
				"Enter detached Observer Mode to watch the continent unfold across centuries without a mortal vessel.",
				"Chuyển sang Chế Độ Quan Sát để theo dõi đại lục vận hành qua hàng thế kỷ mà không cần hóa thân phàm trần."
			),
		},
		locked
	)
	var obs_tex: Texture2D = UiSymbols.tex("badge_observer_eye")
	if obs_tex == null:
		obs_tex = UiSymbols.tex("win_places")
	_set_btn_icon(watch_btn, obs_tex, 16)
	_UI.style_wood_btn(watch_btn, false)
	watch_btn.accessibility_name = watch_btn.text
	if _armed_end:
		var ask := _UI.btn(
			bar,
			_t("ui.succession.confirm_end_this_playthrough"),
			Callable(),
			"ConfirmEndPlaythrough",
			&"",
			Vector2.ZERO,
			_t("ui.succession.marks_this_continue_playthrough_ended_your_c"),
			locked
		)
		_set_btn_icon(ask, UiSymbols.ornament_texture("seal_vermilion"), 16)
		_UI.style_wood_btn(ask, true)
		ask.accessibility_name = _t("ui.succession.confirm_ending_this_playthrough_permanently")
		ask.pressed.connect(
			func():
				_armed_end = false
				end_playthrough_chosen.emit()
				action_requested.emit("end_playthrough", [])
		)
		var cancel := _UI.btn(bar, "", Callable(), "CancelEndPlaythrough")
		cancel.text = _t("ui.dao_do.cancel")
		_UI.style_wood_btn(cancel, false)
		cancel.accessibility_name = _t("ui.succession.cancel_ending_this_playthrough")
		cancel.pressed.connect(
			func():
				_armed_end = false
				_rebuild()
		)
	else:
		var end_btn := _UI.btn(
			bar,
			_t("ui.succession.end_this_playthrough"),
			Callable(),
			"EndPlaythrough",
			&"",
			Vector2.ZERO,
			_t("ui.succession.close_this_continue_playthrough_instead_of_c"),
			locked
		)
		_UI.style_wood_btn(end_btn, false)
		end_btn.accessibility_name = _t("ui.succession.end_this_playthrough")
		end_btn.pressed.connect(
			func():
				_armed_end = true
				_rebuild()
		)


func _find_heir(heir_id: String) -> Dictionary:
	for raw in Array(view.get("heirs", [])):
		if raw is Dictionary and str(raw.get("id", "")) == heir_id:
			return raw
	return {}


func _is_heir_affordable(h: Dictionary) -> bool:
	var cost: int = maxi(0, int(h.get("cost", 0)))
	if bool(h.get("greyed", false)):
		return false
	return bool(h.get("affordable", cost <= karma_total())) and cost <= karma_total()


func _has_origin(origin_id: String) -> bool:
	var origins: Array = Array(view.get("origins", []))
	if origins.is_empty():
		return origin_id in ["tan_tu", "tong_mon", "gia_toc"]
	for o in origins:
		if o is Dictionary and str(o.get("id", "")) == origin_id:
			return true
	return false


func _is_continue_succession_mode() -> bool:
	var pm: String = str(view.get("playthrough_mode", view.get("mode", ""))).strip_edges().to_lower()
	if pm == KarmicRules.MODE_ONE_LIFE or pm == "one_life" or bool(view.get("one_life", false)):
		return false
	var st: String = str(view.get("status", view.get("playthrough_status", ""))).strip_edges().to_lower()
	if st == KarmicRules.STATUS_ENDED or st == "ended":
		return false
	return true


func _init_starter_watch_candidates(v: Dictionary) -> void:
	_starter_watch_candidates.clear()
	_starter_watch_selected.clear()
	var seen: Dictionary = {}
	var dead_id: String = str(v.get("deceased_id", v.get("dead_id", ""))).strip_edges()
	if dead_id != "":
		seen[dead_id] = true

	var add_cand := func(pid: String, nm: String, role: String) -> void:
		var clean_id: String = pid.strip_edges()
		if clean_id == "" or seen.has(clean_id):
			return
		seen[clean_id] = true
		_starter_watch_candidates.append({
			"id": clean_id,
			"name": nm.strip_edges() if nm.strip_edges() != "" else clean_id,
			"role": role,
		})
		_starter_watch_selected[clean_id] = true

	# 1. Former sect leader (when provided on lineage or top-level view)
	var lin: Dictionary = Dictionary(v.get("lineage", {})) if v.get("lineage") is Dictionary else {}
	var sl_id: String = str(lin.get("sect_leader_id", v.get("sect_leader_id", ""))).strip_edges()
	var sl_name: String = str(lin.get("sect_leader_name", v.get("sect_leader_name", ""))).strip_edges()
	if sl_id == "" and v.get("sect_leader") is Dictionary:
		var sld: Dictionary = v.get("sect_leader") as Dictionary
		sl_id = str(sld.get("id", ""))
		sl_name = str(sld.get("name", sl_id))
	if sl_id != "":
		add_cand.call(
			sl_id,
			sl_name,
			_t_or("ui.succession.watch_role_sect_leader", "Former Sect Leader", "Tông Chủ cũ")
		)

	# 2. Eligible heirs
	for raw_h in Array(v.get("heirs", [])):
		if raw_h is Dictionary:
			var hd: Dictionary = raw_h as Dictionary
			var hid: String = str(hd.get("id", ""))
			var hnm: String = str(hd.get("name", hid))
			var hrel: String = str(hd.get("relation", "")).strip_edges()
			var role_lbl: String = (
				_t_or("ui.succession.watch_role_heir_rel", "Heir ({p0})", "Hậu duệ ({p0})", {"p0": hrel})
				if hrel != ""
				else _t_or("ui.succession.watch_role_heir", "Heir", "Hậu duệ")
			)
			add_cand.call(hid, hnm, role_lbl)

	# 3. Closest ties
	var ties_src: Array = Array(v.get("notable_ties", v.get("close_ties", v.get("ties", []))))
	for raw_t in ties_src:
		if raw_t is Dictionary:
			var td: Dictionary = raw_t as Dictionary
			var tid: String = str(td.get("partner_id", td.get("id", "")))
			var tnm: String = str(td.get("partner", td.get("name", tid)))
			var kinds_s: String = ", ".join(Array(td.get("kinds", [])).map(func(k): return str(k)))
			var role_t: String = (
				kinds_s
				if kinds_s != ""
				else _t_or("ui.succession.watch_role_tie", "Close Tie", "Cố nhân")
			)
			add_cand.call(tid, tnm, role_t)
		if _starter_watch_candidates.size() >= 8:
			break


func _destroy_keep_watching_modal() -> void:
	if _keep_watching_scrim != null and is_instance_valid(_keep_watching_scrim):
		if _keep_watching_scrim.get_parent() != null:
			_keep_watching_scrim.get_parent().remove_child(_keep_watching_scrim)
		_keep_watching_scrim.queue_free()
	_keep_watching_scrim = null


func _mount_keep_watching_modal() -> void:
	_destroy_keep_watching_modal()
	var scrim := ColorRect.new()
	scrim.name = "KeepWatchingModalScrim"
	scrim.top_level = true
	scrim.color = Color(0.05, 0.03, 0.02, 0.65)
	scrim.mouse_filter = Control.MOUSE_FILTER_STOP
	scrim.z_index = 40
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(scrim)
	_keep_watching_scrim = scrim

	var center := CenterContainer.new()
	center.name = "KeepWatchingModalCenter"
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.add_child(center)

	var modal := PanelContainer.new()
	modal.name = "KeepWatchingModal"
	modal.custom_minimum_size = Vector2(540.0, 0.0)
	modal.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#2A1A12"), Illustrated.BRASS, 2, 14.0, 4))
	center.add_child(modal)

	var col := _UI.vbox(modal, 10, "KeepWatchingModalBody", true)

	# Modal Title Row
	var hdr := _UI.hbox(col, 8, "KeepWatchingModalHeader", true)
	var warn_tex: Texture2D = UiSymbols.tex("badge_warn_brass")
	if warn_tex == null:
		warn_tex = UiSymbols.tex("status_warn")
	if warn_tex != null:
		var wic: TextureRect = _UI.tex_rect(
			hdr, warn_tex, Vector2(20, 20), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "KeepWatchingWarnIcon"
		)
		wic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_lbl := _UI.wlbl(
		hdr,
		_t_or("ui.succession.keep_watching_modal_title", "KEEP WATCHING THIS WORLD?", "TIẾP TỤC QUAN SÁT THẾ GIỚI NÀY?"),
		16,
		Illustrated.BONE,
		&"WoodHeading",
		"KeepWatchingModalTitle",
		true
	)
	title_lbl.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE

	# Parchment Warning Body
	var body_inset: VBoxContainer = Illustrated.inset(col, "", true)
	body_inset.name = "KeepWatchingWarningInset"
	var warn_head := _UI.wlbl(
		body_inset,
		_t_or(
			"ui.succession.keep_watching_forfeit_heading",
			"PENDING HEIR SUCCESSION WILL BE PERMANENTLY FORFEITED",
			"QUYỀN KẾ THỪA HẬU DUỆ SẼ BỊ TỪ BỎ VĨNH VIỄN"
		),
		13,
		Illustrated.CINNABAR,
		&"HeadingLabel",
		"KeepWatchingForfeitHeading",
		true
	)
	warn_head.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
	_UI.wlbl(
		body_inset,
		_t_or(
			"ui.succession.keep_watching_forfeit_body",
			"Entering Observer View ends your Continue-mode lineage. You will no longer be able to choose an heir or reincarnate from this death, and your held estate will settle into the world economy. Already-earned Karma, Fated Achievements, and your Life Record stay intact.",
			"Chuyển sang Chế Độ Quan Sát sẽ khép lại dòng kế thừa của lần chơi Tiếp Nối này. Bạn không thể chọn hậu duệ hay luân hồi từ cái chết này nữa, và di sản đang giữ sẽ được giải quyết vào thế giới. Nghiệp lực, Thành tựu và Ký ức Đời đã ghi nhận trước lúc mất vẫn được giữ nguyên vẹn."
		),
		13,
		Illustrated.INK,
		&"",
		"KeepWatchingForfeitBody",
		true
	)

	# Optional Starter Watch Checkboxes
	if not _starter_watch_candidates.is_empty():
		_UI.rule(body_inset, Color(Illustrated.BRASS_DIM, 0.55), 1.0)
		_UI.wlbl(
			body_inset,
			_t_or(
				"ui.succession.starter_watch_heading",
				"Optional Starter Watchlist (pre-selected from your former sect, heirs, and close ties):",
				"Danh sách Theo Dõi Khởi Đầu (chọn sẵn từ tông môn cũ, hậu duệ và cố nhân):"
			),
			12,
			Illustrated.GILT,
			&"RowLabel",
			"StarterWatchHeading",
			true
		)
		var list_box := _UI.vbox(body_inset, 3, "StarterWatchList", true)
		for cand in _starter_watch_candidates:
			var cid: String = str(cand.get("id", ""))
			var cname: String = str(cand.get("name", cid))
			var crole: String = str(cand.get("role", ""))
			var cb := CheckBox.new()
			cb.name = "StarterWatchCheck_" + cid
			cb.text = "%s — %s" % [cname, crole]
			cb.button_pressed = bool(_starter_watch_selected.get(cid, true))
			cb.add_theme_color_override(&"font_color", Illustrated.INK)
			cb.add_theme_color_override(&"font_hover_color", Illustrated.INK)
			cb.add_theme_color_override(&"font_pressed_color", Illustrated.INK)
			cb.toggled.connect(func(on: bool): set_starter_watch_selected(cid, on))
			TooltipLayer.set_tip(
				cb,
				_t_or(
					"ui.succession.starter_watch_item_tip",
					"Pin {p0} to your Observer Watchlist on entry.",
					"Ghim {p0} vào Danh sách Theo Dõi khi vào Chế Độ Quan Sát.",
					{"p0": cname}
				)
			)
			list_box.add_child(cb)

	# Modal Action Buttons (Cancel / Return to Succession focused by default; Cinnabar irreversible commit)
	var btn_row := _UI.hbox(col, 10, "KeepWatchingModalButtons", true)
	var cancel_btn := _UI.btn(
		btn_row,
		_t_or("ui.succession.return_to_succession", "Return to Succession", "Quay Lại Kế Thừa"),
		func(): close_keep_watching_modal(),
		"CancelKeepWatchingBtn",
		&"",
		Vector2(0, 34)
	)
	_UI.style_wood_btn(cancel_btn, false)
	cancel_btn.accessibility_name = cancel_btn.text
	TooltipLayer.set_tip(
		cancel_btn,
		_t_or("ui.succession.return_to_succession_tip", "Cancel and stay on the Succession screen.", "Hủy và ở lại màn hình Kế Thừa.")
	)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_child(sp)

	var confirm_btn := _UI.btn(
		btn_row,
		_t_or("ui.succession.keep_watching_world", "Keep Watching World", "Tiếp Tục Quan Sát"),
		func(): confirm_keep_watching_world(),
		"ConfirmKeepWatchingBtn",
		&"",
		Vector2(0, 34)
	)
	var cin_norm := _UI.sb(Color("#84191B"), Color("#C9A25A"), 2, 3, 14.0, 6.0)
	_UI.apply_btn_styles(
		confirm_btn,
		cin_norm,
		_UI.sb_dup(cin_norm, Color("#9A2022"), Color("#F5D684")),
		_UI.sb_dup(cin_norm, Color("#6C1416"), Color("#C9A25A")),
		null,
		true,
		{"all": Illustrated.BONE},
		13
	)
	confirm_btn.accessibility_name = confirm_btn.text
	TooltipLayer.set_tip(
		confirm_btn,
		_t_or(
			"ui.succession.confirm_keep_watching_tip",
			"Permanently forfeit pending heir succession and enter detached Observer Mode.",
			"Từ bỏ vĩnh viễn quyền kế thừa đang chờ và chuyển sang Chế Độ Quan Sát."
		)
	)
	cancel_btn.call_deferred("grab_focus")


static func _format_notable_ties(ties: Array) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for raw in ties:
		if raw is Dictionary:
			var nm: String = str(raw.get("name", raw.get("id", "")))
			var kinds: PackedStringArray = PackedStringArray()
			for k in Array(raw.get("kinds", [])):
				kinds.append(str(k))
			parts.append("%s (%s)" % [nm, ", ".join(kinds)] if not kinds.is_empty() else nm)
		elif str(raw) != "":
			parts.append(str(raw))
	return ", ".join(parts)


static func _make_karma_stat_pill(
	parent: Control,
	pill_name: String,
	icon_tex: Texture2D,
	text: String,
	bg: Color,
	border: Color,
	lbl_name: String
) -> PanelContainer:
	var p := _UI.panel(parent, _UI.sb(bg, border, 1, 3, 8.0, 3.0), pill_name)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.focus_mode = Control.FOCUS_ALL
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	var r := _UI.hbox(p, 5)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_tex != null:
		var ic: TextureRect = _UI.tex_rect(r, icon_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.lbl(r, text, 13, Illustrated.BONE, false, &"WoodRowLabel", lbl_name)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.accessibility_name = text
	return p


static func _make_tex_pill(
	parent: Control,
	icon_tex: Texture2D,
	text: String,
	bg: Color,
	border: Color,
	text_col: Color,
	fs: int = 12,
	icon_px: int = 14,
	ctl_name: String = "",
	lbl_name: String = ""
) -> PanelContainer:
	var p := _UI.panel(parent, _UI.sb(bg, border, 1, 3, 6.0, 2.0), ctl_name)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r := _UI.hbox(p, 4)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_tex != null:
		var ic: TextureRect = _UI.tex_rect(r, icon_tex, Vector2(icon_px, icon_px))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.lbl(r, text, fs, text_col, false, &"", lbl_name)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.accessibility_name = text
	return p


static func _set_btn_icon(btn: Button, tex: Texture2D, px: int = 16) -> void:
	if btn == null or tex == null:
		return
	btn.icon = tex
	btn.add_theme_constant_override(&"icon_max_width", px)
	btn.add_theme_constant_override(&"h_separation", 5)


static func _overlay_hero_frame(sock: PanelContainer, faded: bool = false, realm_index: int = -1) -> void:
	Illustrated.attach_realm_portrait_frame(sock, realm_index, "PortraitHeroFrame", faded)


static func _make_hero_portrait_socket(
	ptex: Texture2D,
	px: float,
	faded: bool = false,
	highlight: bool = false,
	allow_placeholder: bool = true,
	node_name: String = "PortraitSocket",
	realm_index: int = -1
) -> PanelContainer:
	var rim_col: Color = Color("#E8C166") if highlight else (Illustrated.BRASS_DIM if faded else Illustrated.BRASS)
	var sock := PanelContainer.new()
	sock.name = node_name
	sock.add_theme_stylebox_override(&"panel", Illustrated.box(Color("#22150E"), rim_col, 2, 2.0, 3))
	sock.custom_minimum_size = Vector2(px + 4.0, px + 4.0)
	sock.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	sock.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	sock.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var art: TextureRect = null
	if ptex != null:
		var cropped: Texture2D = Illustrated.top_crop_square(ptex)
		art = _UI.tex_rect(sock, cropped, Vector2(px, px), TextureRect.STRETCH_KEEP_ASPECT_COVERED, "PortraitArt")
		art.clip_contents = true
	elif allow_placeholder:
		art = _UI.tex_rect(sock, PlaceholderArt.texture(), Vector2(px, px), TextureRect.STRETCH_TILE, "PortraitArt")
		art.set_meta("placeholder", true)
	if art != null:
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay_hero_frame(sock, faded, realm_index)
	return sock


static func _mount_bagua_watermark(plaque: PanelContainer) -> void:
	var wm_tex: Texture2D = UiSymbols.ornament_texture("watermark_bagua")
	if wm_tex == null:
		return
	var host := Control.new()
	host.name = "BaguaWatermarkLayer"
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.clip_contents = true
	var wm := TextureRect.new()
	wm.name = "BaguaWatermark"
	wm.texture = wm_tex
	wm.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wm.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	wm.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	wm.modulate = Color(1.0, 1.0, 1.0, 0.05)
	wm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wm.anchor_left = 1.0
	wm.anchor_right = 1.0
	wm.anchor_top = 0.0
	wm.anchor_bottom = 1.0
	wm.offset_left = -132.0
	wm.offset_right = 12.0
	wm.offset_top = -12.0
	wm.offset_bottom = 12.0
	host.add_child(wm)
	plaque.add_child(host)


static func _tie_icon_id(raw_kind: String) -> String:
	var k: String = raw_kind.strip_edges().to_lower()
	match k:
		"kin", "child", "parent", "sibling", "blood", "heir", "family":
			return "tie_kin"
		"su_do", "disciple", "apprentice":
			return "tie_disciple"
		"master", "mentor", "teacher":
			return "tie_master"
		"dao_lu", "dao companion", "spouse", "partner":
			return "tie_dao_lu"
		"ket_nghia", "sworn":
			return "tie_ket_nghia"
		"companion":
			return "tie_companion"
		"friend":
			return "tie_friend"
		"rival":
			return "tie_rival"
		"debt":
			return "tie_debt"
		"enmity":
			return "tie_enmity"
		"feud":
			return "tie_feud"
	if k != "" and UiSymbols.path("tie:" + k) != "":
		return "tie:" + k
	return "win_relationships"


static func _relation_tie_ids(rel: String) -> Array[String]:
	var low: String = rel.strip_edges().to_lower()
	var out: Array[String] = []
	if low.contains("child") or low.contains("kin") or low.contains("son") or low.contains("daughter"):
		out.append("tie_kin")
	if low.contains("disciple") or low.contains("su_do") or low.contains("apprentice"):
		out.append("tie_disciple")
	if low.contains("dao_lu") or low.contains("dao companion") or low.contains("spouse"):
		out.append("tie_dao_lu")
	if out.is_empty():
		out.append("tie_kin")
	return out


static func _primary_relation_tie_id(rel: String) -> String:
	var ids: Array[String] = _relation_tie_ids(rel)
	return ids[0] if not ids.is_empty() else "tie_kin"


static func _resolve_way_dict(d: Dictionary) -> Dictionary:
	var raw_way: Variant = d.get("dao_way", d.get("primary_way", d.get("way", null)))
	if raw_way is Dictionary and not (raw_way as Dictionary).is_empty():
		return raw_way as Dictionary
	if raw_way is String and str(raw_way).strip_edges() != "":
		return {"id": str(raw_way).strip_edges().to_lower()}
	var raw_ways: Variant = d.get("ways", null)
	if raw_ways is Array and not (raw_ways as Array).is_empty():
		var first_w: Variant = (raw_ways as Array)[0]
		if first_w is Dictionary and not (first_w as Dictionary).is_empty():
			return first_w as Dictionary
		if first_w is String and str(first_w).strip_edges() != "":
			return {"id": str(first_w).strip_edges().to_lower()}
	var raw_lc: Variant = d.get("linh_can", null)
	if raw_lc is Dictionary:
		var lcd: Dictionary = raw_lc as Dictionary
		var strong: String = str(lcd.get("strongest", "")).strip_edges().to_lower()
		if strong != "" and DaoWayIcons.ELEMENT_START_KEYS.has(strong):
			return {"id": strong}
		var elems: Variant = lcd.get("elements", null)
		if elems is Dictionary and not (elems as Dictionary).is_empty():
			var best_e: String = ""
			var best_v: float = -1.0
			for raw_e in (elems as Dictionary).keys():
				var ek: String = str(raw_e).strip_edges().to_lower()
				var ev: float = float((elems as Dictionary)[raw_e])
				if DaoWayIcons.ELEMENT_START_KEYS.has(ek) and ev > best_v:
					best_v = ev
					best_e = ek
			if best_e != "":
				return {"id": best_e}
		var vars: Variant = lcd.get("variants", null)
		if vars is Dictionary and not (vars as Dictionary).is_empty():
			for raw_v in (vars as Dictionary).keys():
				var vk: String = str(raw_v).strip_edges().to_lower()
				if DaoWayIcons.ELEMENT_START_KEYS.has(vk):
					return {"id": vk}
	var aff: String = str(d.get("affinity", "")).strip_edges().to_lower()
	match aff:
		"metal", "kim":
			return {"id": "kim"}
		"wood", "moc", "mộc":
			return {"id": "moc"}
		"water", "thuy", "thủy":
			return {"id": "thuy"}
		"fire", "hoa", "hỏa":
			return {"id": "hoa"}
		"earth", "tho", "thổ":
			return {"id": "tho"}
		"lightning", "thunder", "loi", "lôi":
			return {"id": "loi"}
		"ice", "frost", "bang", "băng":
			return {"id": "bang"}
		"wind", "phong":
			return {"id": "phong"}
	return {}


static func _origin_icon_tex(oid: String) -> Texture2D:
	match oid.strip_edges().to_lower():
		"tong_mon", "sect", "sect_disciple":
			return UiSymbols.tex("win_sect")
		"tan_tu", "wanderer", "loose", "loose_cultivator":
			return UiSymbols.tex("bubble_explore")
		"gia_toc", "noble", "clan", "clan_heir":
			return UiSymbols.tex("win_abode")
	return UiSymbols.tex("badge_star_dao")


static func _make_origin_emblem(icon_tex: Texture2D, active: bool = false) -> PanelContainer:
	var bg: Color = Color("#341B12") if active else Color("#24150E")
	var edge: Color = Color("#E8C166") if active else Illustrated.BRASS
	var p := _UI.panel(
		null,
		_UI.sb(bg, edge, 2, 21, 5.0, 5.0, 2 if active else 1, Color(0.08, 0.04, 0.02, 0.35)),
		"OriginEmblem"
	)
	p.custom_minimum_size = Vector2(42, 42)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Texture2D = icon_tex if icon_tex != null else UiSymbols.tex("badge_star_dao")
	if t != null:
		var ic: TextureRect = _UI.tex_rect(p, t, Vector2(26, 26), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


static func _extract_year_from_epitaph(ep: String) -> int:
	if ep == "":
		return 0
	var re := RegEx.new()
	re.compile("(?i)(?:year|năm)\\s+(\\d{2,5})")
	var m: RegExMatch = re.search(ep)
	if m != null and m.get_string(1).is_valid_int():
		return int(m.get_string(1))
	return 0


static func _realm_display_name(idx: int, loc_override: Loc = null) -> String:
	if idx < 0:
		return ""
	var i: int = clampi(idx, 0, UiSymbols.REALM_IDS.size() - 1)
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if l != null:
		var canon_key: String = "realm.canonical.%d" % i
		if l.has_key(canon_key):
			return l.t(canon_key)
		return l.t("realm.%d" % i)
	return ""


static func _deceased_realm_index(v: Dictionary) -> int:
	if v.has("deceased_realm_index"):
		var raw_dri: Variant = v["deceased_realm_index"]
		if (raw_dri is int or raw_dri is float) and int(raw_dri) >= 0:
			return clampi(int(raw_dri), 0, 4)
		# Authoritative view explicitly reported -1/unknown -> preserve neutral hero frame (-1).
		return -1
	var lookup: Dictionary = {}
	if v.has("realm_index"):
		lookup["realm_index"] = v["realm_index"]
	var dp: Variant = v.get("deceased_portrait", v.get("portrait", null))
	if dp is Dictionary and not (dp as Dictionary).is_empty():
		lookup["portrait"] = dp
	var drl: String = str(v.get("deceased_realm_label", v.get("realm_label", v.get("realm_name", "")))).strip_edges()
	if drl != "":
		lookup["realm_label"] = drl
	return UiSymbols.realm_index_of(lookup)


func _build_heir_identity_rows(info: Control, h: Dictionary, hid: String) -> void:
	# 1. Spiritual Root (Linh Căn): grade badge + elemental/variant purity pills
	var raw_lc: Variant = h.get("linh_can", null)
	if raw_lc is Dictionary:
		var lcd: Dictionary = raw_lc as Dictionary
		var raw_elems: Variant = lcd.get("elements", null)
		var elems: Dictionary = raw_elems as Dictionary if raw_elems is Dictionary else {}
		var raw_vars: Variant = lcd.get("variants", null)
		var vars: Dictionary = raw_vars as Dictionary if raw_vars is Dictionary else {}
		var grade_s: String = str(lcd.get("grade", "")).strip_edges()
		var label_s: String = str(lcd.get("label", "")).strip_edges()
		if not elems.is_empty() or not vars.is_empty() or grade_s != "" or label_s != "":
			var root_flow := _UI.hflow(info, 5, 3, "HeirLinhCanRow_" + hid)
			var root_hdr := _UI.lbl(
				root_flow, _t("ui.succession.spiritual_root") + ":", 12, null, false, &"RowLabel"
			)
			root_hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_UI.apply_surface_ink(root_hdr, &"paper", true)
			if grade_s != "":
				var grade_way: Dictionary = _resolve_way_dict(h)
				var grade_tex: Texture2D = (
					DaoWayIcons.icon_texture(grade_way)
					if not grade_way.is_empty()
					else UiSymbols.tex("badge_star_dao")
				)
				_make_tex_pill(
					root_flow,
					grade_tex if grade_tex != null else UiSymbols.tex("badge_star_dao"),
					_t_dyn(grade_s),
					Color("#24150E"),
					Illustrated.BRASS,
					Illustrated.BONE,
					11,
					14,
					"HeirRootGrade_" + hid
				)
			if not elems.is_empty():
				var e_rows: Array = []
				for raw_e in elems.keys():
					e_rows.append({"id": str(raw_e), "p": float(elems[raw_e])})
				e_rows.sort_custom(
					func(a: Dictionary, b: Dictionary) -> bool:
						if not is_equal_approx(float(a["p"]), float(b["p"])):
							return float(a["p"]) > float(b["p"])
						return CUSTOM_ELEMENT_IDS.find(str(a["id"])) < CUSTOM_ELEMENT_IDS.find(str(b["id"]))
				)
				for er in e_rows:
					var eid: String = str(er["id"])
					var ptxt: String = "%s %s" % [_heir_element_name(eid), LinhCan.fmt(float(er["p"]))]
					_UI.icon_pill(
						root_flow,
						"elem_" + eid,
						ptxt,
						Color("#E5D5AE"),
						Illustrated.SEPIA,
						Illustrated.INK,
						11,
						14
					)
			if not vars.is_empty():
				var v_keys: Array = vars.keys()
				v_keys.sort()
				for raw_v in v_keys:
					var vid: String = str(raw_v)
					var vtxt: String = "%s %s" % [_heir_variant_name(vid), LinhCan.fmt(float(vars[raw_v]))]
					_UI.icon_pill(
						root_flow,
						"elem_" + vid,
						vtxt,
						Color("#1F2B28"),
						Illustrated.BRASS,
						Color("#D9F0E2"),
						11,
						14
					)
			if elems.is_empty() and vars.is_empty() and label_s != "":
				_UI.wlbl(root_flow, label_s, 12, Illustrated.INK, &"", "HeirRootLabel_" + hid)
	elif raw_lc is String and str(raw_lc).strip_edges() != "":
		var root_flow_s := _UI.hflow(info, 5, 3, "HeirLinhCanRow_" + hid)
		var root_hdr_s := _UI.lbl(root_flow_s, _t("ui.succession.spiritual_root") + ":", 12, null, false, &"RowLabel")
		_UI.apply_surface_ink(root_hdr_s, &"paper", true)
		_UI.wlbl(root_flow_s, str(raw_lc).strip_edges(), 12, Illustrated.INK, &"", "HeirRootLabel_" + hid)

	# 2. Top Talents (Thiên Phú): compact top-3 inline summary with full 6-stat tooltip
	var raw_tp: Variant = h.get("thien_phu", null)
	var tp_dict: Dictionary = raw_tp as Dictionary if raw_tp is Dictionary else {}
	var top_list: Array = []
	var raw_top: Variant = h.get("top_talents", null)
	if raw_top is Array and not (raw_top as Array).is_empty():
		for rt in raw_top as Array:
			if rt is Dictionary and str((rt as Dictionary).get("id", "")) != "":
				top_list.append({"id": str((rt as Dictionary)["id"]), "value": int((rt as Dictionary).get("value", 0))})
	elif not tp_dict.is_empty():
		for tk in tp_dict.keys():
			var tks: String = str(tk)
			var ord_i: int = CUSTOM_THIEN_PHU_IDS.find(tks)
			top_list.append({"id": tks, "value": int(tp_dict[tk]), "_ord": ord_i if ord_i >= 0 else 99})
		top_list.sort_custom(
			func(a: Dictionary, b: Dictionary) -> bool:
				if int(a["value"]) != int(b["value"]):
					return int(a["value"]) > int(b["value"])
				return int(a.get("_ord", 99)) < int(b.get("_ord", 99))
		)
	if not top_list.is_empty():
		var parts := PackedStringArray()
		for td in top_list.slice(0, 3):
			var sid: String = str(td["id"])
			var sval: int = int(td["value"])
			var sname: String = _heir_talent_name(sid)
			var sym_bb: String = UiSymbols.bb("tp_" + sid, 13)
			parts.append(("%s %s %d" % [sym_bb, sname, sval]) if sym_bb != "" else ("%s %d" % [sname, sval]))
		var tp_bb: String = "[color=#5E4316]%s:[/color] %s" % [_t("ui.succession.talents"), "  ·  ".join(parts)]
		var tp_rtl: RichTextLabel = _UI.rtxt(info, tp_bb, 12, Illustrated.INK, true, "HeirTalents_" + hid, true)
		tp_rtl.theme_type_variation = &"PaperRichText"
		if not tp_dict.is_empty():
			var tip_lines: Array = []
			for sid_all in CUSTOM_THIEN_PHU_IDS:
				if tp_dict.has(sid_all):
					tip_lines.append("%s: %d" % [_heir_talent_name(sid_all), int(tp_dict[sid_all])])
			if not tip_lines.is_empty():
				tp_rtl.mouse_filter = Control.MOUSE_FILTER_PASS
				TooltipLayer.set_tip(
					tp_rtl,
					{"title": _t("ui.succession.talents"), "lines": tip_lines}
				)

	# 3. Traits & Perks: compact wrapped chips for held Destiny Perks and Traits
	var perks_arr: Array = Array(h.get("perks", []))
	var traits_arr: Array = Array(h.get("traits", []))
	var raw_pl: Variant = h.get("perk_labels", null)
	var perk_labels: Dictionary = raw_pl as Dictionary if raw_pl is Dictionary else {}
	var raw_tl: Variant = h.get("trait_labels", null)
	var trait_labels: Dictionary = raw_tl as Dictionary if raw_tl is Dictionary else {}
	if not perks_arr.is_empty() or not traits_arr.is_empty():
		var tp_flow := _UI.hflow(info, 5, 3, "HeirTraitsPerks_" + hid)
		var tp_hdr := _UI.lbl(
			tp_flow, _t("ui.succession.traits_perks") + ":", 12, null, false, &"RowLabel"
		)
		tp_hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_UI.apply_surface_ink(tp_hdr, &"paper", true)
		var perk_icon_tex: Texture2D = UiSymbols.tex("badge_star_dao")
		for raw_p in perks_arr:
			var pid: String = str(raw_p).strip_edges()
			if pid == "":
				continue
			var pname: String = _heir_perk_name(pid, perk_labels)
			_make_tex_pill(
				tp_flow, perk_icon_tex, pname, Color("#2D1D10"), Illustrated.BRASS, Illustrated.BONE, 11, 14
			)
		var trait_fallback_tex: Texture2D = UiSymbols.ornament_texture("seal_jade")
		var shown_traits: int = 0
		var max_trait_chips: int = 6
		for raw_tr in traits_arr:
			var tid: String = str(raw_tr).strip_edges()
			if tid == "":
				continue
			if shown_traits >= max_trait_chips:
				var rem_n: int = traits_arr.size() - shown_traits
				if rem_n > 0:
					_make_tex_pill(
						tp_flow, trait_fallback_tex, "+%d" % rem_n, Color("#D5C49D"), Illustrated.SEPIA, Illustrated.INK, 11, 13
					)
				break
			var tname: String = _heir_trait_name(tid, trait_labels)
			var trait_tex: Texture2D = UiSymbols.tex("trait:" + tid)
			if trait_tex == null:
				trait_tex = trait_fallback_tex
			_make_tex_pill(
				tp_flow, trait_tex, tname, Color("#D5C49D"), Illustrated.SEPIA, Illustrated.INK, 11, 14
			)
			shown_traits += 1


func _heir_element_name(eid: String) -> String:
	var key: String = "ui.menu.custom.elem." + eid
	var tr_s: String = _t(key)
	if tr_s != key and not tr_s.begins_with("[MISSING:"):
		return tr_s
	var l: Loc = _loc()
	if l != null and l.fmt != null:
		var disp: String = l.fmt.element_display(eid, "tight_hud")
		if disp != "" and disp != eid:
			return disp
	return eid.replace("_", " ").capitalize()


func _heir_variant_name(vid: String) -> String:
	var key: String = "ui.menu.custom.var." + vid
	var tr_s: String = _t(key)
	if tr_s != key and not tr_s.begins_with("[MISSING:"):
		return tr_s
	var l: Loc = _loc()
	if l != null and l.fmt != null:
		var disp: String = l.fmt.element_display(vid, "tight_hud")
		if disp != "" and disp != vid:
			return disp
	return vid.replace("_", " ").capitalize()


func _heir_talent_name(sid: String) -> String:
	var key: String = "ui.menu.custom.stat." + sid
	var tr_s: String = _t(key)
	if tr_s != key and not tr_s.begins_with("[MISSING:"):
		return tr_s
	var l: Loc = _loc()
	if l != null and l.fmt != null:
		var st_nm: String = l.fmt.stat_name(sid)
		if st_nm != "" and st_nm != sid:
			return st_nm
	return sid.replace("_", " ").capitalize()


func _heir_perk_name(pid: String, perk_labels: Dictionary) -> String:
	if perk_labels.has(pid) and str(perk_labels[pid]).strip_edges() != "":
		return str(perk_labels[pid]).strip_edges()
	var l: Loc = _loc()
	if l != null:
		var ov: String = l.resolve_optional_data("character_edges", pid, "name")
		if ov != "" and not ov.begins_with("[MISSING:"):
			return ov
	if HEIR_PERK_FALLBACK_NAMES.has(pid):
		return str(HEIR_PERK_FALLBACK_NAMES[pid])
	return pid.replace("_", " ").capitalize()


func _heir_trait_name(tid: String, trait_labels: Dictionary) -> String:
	if trait_labels.has(tid) and str(trait_labels[tid]).strip_edges() != "":
		return str(trait_labels[tid]).strip_edges()
	var l: Loc = _loc()
	if l != null:
		var ov: String = l.resolve_optional_data("traits", tid, "name")
		if ov != "" and not ov.begins_with("[MISSING:"):
			return ov
	return tid.replace("_", " ").capitalize()
