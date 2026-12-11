class_name GameMenu
extends PanelContainer
## The game menu (design/ux/game-menu.md): a modal centre window with four pages, Menu, Save, Load and Settings, the
## world seed and date in its footer and a status line. It does no work itself: saving, loading, quitting and the wiki
## are requested by signals (the map screen runs the jobs); settings are written to the [PlayerSettings] it is given.

## Save the game under [param name].
## Dependency-injected localization runtime (set by MapScreen; falls back to HudReadouts.default_loc()).
const _UI := preload("res://src/ui/windows/window_ui_helpers.gd")

var loc: Loc = null


func _loc() -> Loc:
	return loc if loc != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, ctx: String = "") -> String:
	var l: Loc = _loc()
	return l.t(key, params, ctx) if l != null else key


func _t_dyn(raw: String) -> String:
	return HudReadouts.t_dyn(raw, _loc())


signal save_requested(name: String, overwrite_slot: String)
## Load save [param slot].
signal load_requested(slot: String)
## Delete save [param slot] (confirmed in-place by the player).
signal delete_requested(slot: String)
## Quit the game; [param save_first] saves to the quick slot first.
signal quit_requested(save_first: bool)
## Open the wiki.
signal wiki_requested
## Start a new game with [param spec] ({playthrough_mode, birth_mode, tribulation_enabled, origin, name, seed}).
signal new_game_requested(spec: Dictionary)
## Player toggled mute-by-kind for a non-blocking alert family in Notification Settings (guidance-layer.md Rule 2-3).
signal alert_kind_mute_changed(kind: String, muted: bool)
## Player clicked `[Reset Seen Hints]` in Settings (guidance-layer.md Rule 10, AC-GL-24).
signal hints_reset_requested
## The menu closed.
signal closed

const MUTABLE_ALERT_KINDS := [
	["lifespan", "Lifespan warnings"],
	["health", "Health & injury"],
	["toxicity", "Pill toxicity"],
	["heart_demon", "Heart demon (tâm ma)"],
	["breakthrough", "Breakthrough readiness"],
	["field", "Spirit field & herbs"],
	["alchemy", "Alchemy & brewing"],
	["abode", "Cave abode upkeep & works"],
	["market_auction", "Auction announcements"],
	["claim_box", "Claim box lots"],
	["companion", "Spirit beasts & colonies"],
	["formation", "Formation diagram presets"],
	["dao", "The Way & Đạo Đồ"],
	["tribulation", "Heavenly Tribulation"],
	["sect", "Sect duties & threats"],
	["quest", "Quest deadlines"],
	["gear", "Gear & Natal Treasure"],
	["money", "Spirit stone reserves"],
]

const PAGES := ["menu", "new_game", "save", "load", "settings"]
const NEW_GAME_ORIGINS := [
	{"id": "tan_tu", "name": "Tán tu", "desc": "Nobody. Free, poor, no sect obligations."},
	{"id": "tong_mon", "name": "Đệ tử tông môn", "desc": "Outer disciple of a sect: stipend and missions."},
	{"id": "gia_toc", "name": "Con cháu gia tộc", "desc": "Minor clan heir: more linh thạch and a growing herb field."},
]
const SCRIM_COLOR := Color(0.04, 0.02, 0.01, 0.60)
const HEADER_PLAQUE_BG := Color("#24150E")
const MENU_BANNER_HEIGHT := 150.0
const MENU_BANNER_HEIGHT_COMPACT := 60.0
const COMPACT_HEIGHT := 760.0
const COMPACT_SUBPAGE_RESERVE := 350.0
const SEASON_SYMS := ["season_spring", "season_summer", "season_autumn", "season_winter"]

const SETTING_ICONS := {
	"ui_scale": "zoom_fit",
	"reduced_motion": "status_shield",
	"colourblind": "sym_dao_mark",
	"tooltip_delay": "sym_time",
	"tooltip_lock_delay": "sym_time",
	"tooltip_close_grace": "sym_time",
	"lock_timer": "status_lock",
	"lock_middle": "status_lock",
	"lock_click": "status_lock",
	"letter_hotkeys": "sym_scroll",
	"borders": "win_provinces",
	"fight_formation_diagram": "sym_formation",
	"outliner_open": "win_places",
	"spirit_stone_format": "lt",
	"new_player_hints": "status_star",
	"audio_mute": "sym_event",
	"audio_master": "sym_event",
	"audio_music": "sym_event",
	"audio_ambience": "sym_event",
	"audio_sfx": "sym_event",
	"audio_ui": "sym_event",
	"locale": "win_wiki",
}

const SETTING_GROUPS := {
	"ui_scale": "accessibility_tooltips",
	"reduced_motion": "accessibility_tooltips",
	"colourblind": "accessibility_tooltips",
	"tooltip_delay": "accessibility_tooltips",
	"tooltip_lock_delay": "accessibility_tooltips",
	"tooltip_close_grace": "accessibility_tooltips",
	"lock_timer": "accessibility_tooltips",
	"lock_middle": "accessibility_tooltips",
	"lock_click": "accessibility_tooltips",
	"letter_hotkeys": "map_interface",
	"borders": "map_interface",
	"fight_formation_diagram": "map_interface",
	"outliner_open": "map_interface",
	"spirit_stone_format": "map_interface",
	"new_player_hints": "map_interface",
	"audio_mute": "audio",
	"audio_master": "audio",
	"audio_music": "audio",
	"audio_ambience": "audio",
	"audio_sfx": "audio",
	"audio_ui": "audio",
	"locale": "language_notifications",
}
const SETTING_GROUP_HEADERS := {
	"accessibility_tooltips": "Accessibility & Tooltips",
	"map_interface": "Map & Interface",
	"audio": "Audio",
	"language_notifications": "Language & Notifications",
}
const SCROLL_TRACK_BG := Color(0.165, 0.102, 0.071, 0.22)
const SCROLL_TRACK_BORDER := Color(0.369, 0.263, 0.086, 0.35)
const SCROLL_THUMB_BG := Color("#9E7C40")
const SCROLL_THUMB_HI := Color("#C9A25A")
const SCROLL_THUMB_HI_BORDER := Color("#E6C882")
const SCROLL_THUMB_DOWN := Color("#7D602E")

## The settings store the Settings page edits (set before opening).
var settings: PlayerSettings = null
## The save rows: [{slot, name, date, realm, time, ok, reason}], newest first (set by the map screen).
var saves: Array = []
## The default name for a new save.
var default_name: String = ""
## The footer: "World seed 7 · Xuân, year 1200".
var footer_text: String = ""
## The world seed, for Copy seed (world-generation.md: the seed is shown and can be shared).
var seed_text: String = ""
## True when the active playthrough is in `"ended"` read-only mode (ADR-0011 §5.3): disables Save
## and Save-and-quit while keeping New Game, Load Game, Settings, Wiki, and Resume inspectable.
var read_only_ended: bool = false
## Muted non-blocking alert kinds (`kind -> true`) edited via Notification Settings (Rule 2-3, AC-GL-27).
var muted_alert_kinds: Dictionary = {}
## Menu config from `ui_windows.json` `"menu"` (injected via [method configure], ADR-0012).
var menu_cfg: Dictionary = {"banner": ""}
## Saves config from `ui_windows.json` `"saves"` (injected via [method configure], ADR-0012).
var saves_cfg: Dictionary = {
	"dir": "user://saves", "name_max": 48, "autosave_interval_seasons": 4, "autosave_slots": 3, "autosave_on_quit": true
}

## Optional modal dim scrim injected by the parent screen (avoids ancestor-walking heuristic).
var menu_dim: ColorRect = null

var _page: String = "menu"
var _header_plaque := PanelContainer.new()
var _header_emblem_frame := PanelContainer.new()
var _header_emblem := TextureRect.new()
var _title := Label.new()
var _close := Button.new()
var _body := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _back := Button.new()
var _footer := Label.new()
var _status := Label.new()
var _opener: Control = null
var _busy: bool = false
var _armed: String = ""  # "quit", "overwrite:<slot>", "load:<slot>", or "delete:<slot>"
var _pending_save_name: String = ""
var _name_field: LineEdit = null
var _settings_only: bool = false  # in a fight or tribulation Esc opens settings only (hud.md Esc rules)
var _copy := Button.new()
var _root_box: VBoxContainer = null
var _ground: VBoxContainer = null
var _box: Control = null  # the page's parchment inset (rebuilt with the page)
var _banner: PanelContainer = null
var _layout_h: float = 1080.0
var _new_mode: String = KarmicRules.MODE_ONE_LIFE
var _new_birth_mode: String = "thien_dinh"
var _new_tribulation: bool = true
var _new_origin: String = "tan_tu"
var _new_name: String = "Lâm Phong"
var _new_seed: String = ""
var _notif_open: bool = false
var _reset_scroll_pending: bool = false
var _connected_viewport: Viewport = null


## Injects the `menu` and `saves` config blocks from `GameData` (`ui_windows.json`, ADR-0012).
## Standalone unit tests can omit this call and rely on [member menu_cfg] / [member saves_cfg] defaults.
func configure(wcfg: Dictionary) -> void:
	var m: Variant = wcfg.get("menu", null)
	if m is Dictionary:
		menu_cfg = (m as Dictionary).duplicate(true)
	var s: Variant = wcfg.get("saves", null)
	if s is Dictionary:
		saves_cfg = (s as Dictionary).duplicate(true)


func _init() -> void:
	visible = false
	custom_minimum_size = Vector2(520, 0)
	var box := VBoxContainer.new()
	_root_box = box
	box.add_theme_constant_override("separation", 8)
	add_child(box)
	_header_plaque.name = "HeaderPlaque"
	_header_plaque.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var plaque_sb: StyleBoxFlat = _UI.sb(
		HEADER_PLAQUE_BG, Illustrated.BRASS, 1, 3, 10.0, 4.0, 2, Color(0.05, 0.03, 0.02, 0.35)
	)
	plaque_sb.border_width_bottom = 2
	_header_plaque.add_theme_stylebox_override(&"panel", plaque_sb)
	box.add_child(_header_plaque)

	var frame := _UI.hbox(_header_plaque, 8, "HeaderRow", true)
	_header_emblem_frame.name = "HeaderEmblemFrame"
	_header_emblem_frame.add_theme_stylebox_override(
		&"panel", _UI.sb(Color("#1A0F0A"), Illustrated.BRASS_DIM, 1, 3, 2.0, 2.0)
	)
	_header_emblem_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_emblem_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_header_emblem_frame)

	_header_emblem.name = "HeaderEmblem"
	_header_emblem.texture = UiSymbols.tex("win_character")
	_header_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_header_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_header_emblem.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_header_emblem.custom_minimum_size = Vector2(24, 24)
	_header_emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_header_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header_emblem_frame.add_child(_header_emblem)

	_title.name = "HeaderTitle"
	_title.theme_type_variation = &"HeadingLabel"
	_title.add_theme_color_override(&"font_color", Illustrated.BONE)
	_title.add_theme_color_override(&"font_outline_color", Color("#140B06"))
	_title.add_theme_constant_override(&"outline_size", 2)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_title)

	_close.name = "CloseButton"
	_close.text = "×"
	_UI.ctl(
		_close,
		{
			"min": Vector2(30, 30),
			"sfv": Control.SIZE_SHRINK_CENTER,
			"a11y": _t("ui.menu.close_the_game_menu"),
			"tip": _t("ui.menu.resume_esc")
		}
	)
	_UI.style_chrome_btn(_close, Vector2(30, 30), false)
	_close.pressed.connect(close_menu)
	frame.add_child(_close)
	_UI.filigree_rule(box, 6.0, "HeaderFiligree")
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.follow_focus = false
	_UI.ctl(_scroll, {"min": Vector2(480, 410), "sfv": Control.SIZE_EXPAND_FILL})
	_style_scrollbar(_scroll.get_v_scroll_bar())
	box.add_child(_scroll)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 6)
	_scroll.add_child(_body)
	_UI.filigree_rule(box, 6.0, "FooterFiligree")
	var foot := _UI.hbox(box, 8, "FooterRow")
	_back.name = "BackButton"
	_back.text = _t("ui.menu.back")
	_UI.ctl(_back, {"min": Vector2(84, 34), "sfv": Control.SIZE_SHRINK_CENTER, "vis": false})
	_back.pressed.connect(func(): show_page("menu"))
	foot.add_child(_back)
	_UI.ctl(_footer, {"min": Vector2(200, 0), "sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_CENTER})
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(_footer)
	_copy.text = _t("ui.menu.copy_seed")
	_UI.ctl(_copy, {"sfv": Control.SIZE_SHRINK_CENTER, "a11y": _t("ui.menu.copy_the_world_seed")})
	_copy.pressed.connect(_copy_seed)
	foot.add_child(_copy)
	_status.custom_minimum_size = Vector2(440, 0)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.accessibility_live = AccessibilityServer.LIVE_POLITE
	_status.visible = false
	box.add_child(_status)


func _ready() -> void:
	_apply_scrim()
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_resized):
		vp.size_changed.connect(_on_viewport_resized)
		_connected_viewport = vp


func _exit_tree() -> void:
	if _connected_viewport != null and is_instance_valid(_connected_viewport):
		if _connected_viewport.size_changed.is_connected(_on_viewport_resized):
			_connected_viewport.size_changed.disconnect(_on_viewport_resized)
	_connected_viewport = null


## Darkens the injected modal dim scrim behind this menu to ~60% warm umber opacity so the modal reads cleanly above the map.
func _apply_scrim() -> void:
	if menu_dim != null and is_instance_valid(menu_dim):
		menu_dim.color = SCRIM_COLOR


## Keeps the menu inside a short layout area (1280x720: the menu touched the screen edges, round-2 review): on the main
## menu page the scroll viewport dynamically fits the banner and all six buttons unclipped with comfortable bottom
## margin at both 1080p and 720p; sub-pages size snugly to their content up to the available height while keeping Back
## and the seed footer pinned below the scroll well.
func fit_height(layout_h: float = 0.0) -> void:
	if layout_h > 0.0:
		_layout_h = layout_h
	elif is_inside_tree() and get_viewport_rect().size.y > 0.0:
		_layout_h = get_viewport_rect().size.y
	elif _layout_h <= 0.0:
		_layout_h = 1080.0
	var compact: bool = _layout_h <= COMPACT_HEIGHT
	if _root_box != null and is_instance_valid(_root_box):
		_root_box.add_theme_constant_override("separation", 6 if compact else 8)
	if _banner != null and is_instance_valid(_banner):
		var bh: float = MENU_BANNER_HEIGHT_COMPACT if compact else MENU_BANNER_HEIGHT
		_banner.custom_minimum_size.y = bh
		for ch in _banner.get_children():
			if ch is Control:
				(ch as Control).custom_minimum_size.y = maxf(0.0, bh - 4.0)
	if _page == "menu" and not _settings_only:
		if _ground != null and is_instance_valid(_ground):
			_ground.add_theme_constant_override("separation", 4 if compact else 8)
			if _ground.get_parent() is PanelContainer:
				(_ground.get_parent() as PanelContainer).add_theme_stylebox_override(
					"panel", Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 4.0 if compact else 6.0, 2)
				)
			var ng_panel := _ground.get_node_or_null("NewGameBox") as PanelContainer
			if ng_panel != null:
				ng_panel.add_theme_stylebox_override(
					"panel",
					Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 5.0 if compact else 8.0, 2)
				)
				var ng_btn := ng_panel.find_child("NewGame", true, false) as Button
				if ng_btn != null:
					ng_btn.custom_minimum_size.y = 32.0 if compact else 38.0
		if _box != null and is_instance_valid(_box):
			if _box is VBoxContainer:
				(_box as VBoxContainer).add_theme_constant_override("separation", 4 if compact else 5)
			if _box.get_parent() is PanelContainer:
				(_box.get_parent() as PanelContainer).add_theme_stylebox_override(
					"panel",
					Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 5.0 if compact else 8.0, 2)
				)
			for ch in _box.get_children():
				if ch is Button:
					(ch as Button).custom_minimum_size.y = 32.0 if compact else 38.0
		var reserve: float = 175.0 if compact else 190.0
		var max_h: float = maxf(280.0, _layout_h - reserve)
		var content_h: float = _body.get_combined_minimum_size().y + (6.0 if compact else 12.0)
		_scroll.custom_minimum_size.y = clampf(content_h, 280.0, minf(max_h, 580.0))
	elif _page == "settings":
		var reserve: float = COMPACT_SUBPAGE_RESERVE if compact else 170.0
		var max_h: float = clampf(_layout_h - reserve, 220.0, 900.0)
		var content_h: float = _body.get_combined_minimum_size().y + (12.0 if compact else 6.0)
		_scroll.custom_minimum_size.y = clampf(content_h, 200.0, max_h)
	else:
		var reserve: float = COMPACT_SUBPAGE_RESERVE if compact else 240.0
		var max_h: float = clampf(_layout_h - reserve, 200.0, 540.0)
		var content_h: float = _body.get_combined_minimum_size().y + 12.0
		_scroll.custom_minimum_size.y = clampf(content_h, 120.0, max_h)


## Opens the menu at [param page]; [param opener] gets focus back on close. [param settings_only]: the fight and
## tribulation variant (only the Settings page; no save, load or quit; Esc closes).
func open_menu(page: String = "menu", opener: Control = null, settings_only: bool = false) -> void:
	_opener = opener
	_status.text = ""
	_status.visible = false
	_armed = ""
	_pending_save_name = ""
	_settings_only = settings_only
	visible = true
	_apply_scrim()
	if is_inside_tree() and get_viewport_rect().size.y > 0.0:
		_layout_h = get_viewport_rect().size.y
	show_page("settings" if settings_only else page)


## Shows [param page] ("menu", "save", "load", "settings").
func show_page(page: String) -> void:
	var prev: String = _page
	_page = page if PAGES.has(page) else "menu"
	if prev != _page:
		_armed = ""
		_pending_save_name = ""
	_build()


## The page shown ("" when closed).
func page() -> String:
	return _page if visible else ""


## Esc (game-menu.md Interaction Map; AC-L10N-16): first Esc blurs focused text input / cancels IME
## composition without closing GameMenu; subsequent Esc disarms a confirm, goes back to Menu, then closes.
func back_or_close() -> void:
	if is_inside_tree() and InputGuards.cancel_text_input(get_viewport()):
		return
	if _busy:
		show_status(_t("ui.menu.please_wait_the_game_is_still_saving_or_load"))
		return
	if _armed != "":
		_armed = ""
		_pending_save_name = ""
		_build()
	elif _page != "menu" and not _settings_only:
		show_page("menu")
	else:
		close_menu()


## Refreshes menu chrome and rebuilds the active page live on [signal Loc.locale_changed]
## (including W8 save rows and native-script Language options).
func refresh_locale() -> void:
	_UI.ctl(_close, {"a11y": _t("ui.menu.close_the_game_menu"), "tip": _t("ui.menu.resume_esc")})
	_back.text = _t("ui.menu.back")
	_copy.text = _t("ui.menu.copy_seed")
	_copy.accessibility_name = _t("ui.menu.copy_the_world_seed")
	if visible:
		_build()


## Hides the game menu unless a save/load job is busy, restores opener focus, and emits [signal closed].
func close_menu() -> void:
	if not visible or _busy:
		return
	visible = false
	if _opener != null and is_instance_valid(_opener) and _opener.is_inside_tree():
		_opener.grab_focus()
	closed.emit()


## Marks a save or load as running ([param on]) with [param text] in the status line.
func set_busy(on: bool, text: String = "") -> void:
	_busy = on
	_status.text = text
	_status.visible = text != ""
	_build()


## Shows [param text] in the status line (announced politely).
func show_status(text: String) -> void:
	_status.text = text
	_status.visible = text != ""


## The status line's text.
func status_text() -> String:
	return _status.text


## Currently selected playthrough mode on the New Game page ("one_life" or "continue").
func selected_playthrough_mode() -> String:
	return _new_mode


## Sets the playthrough mode on the New Game page ("one_life" or "continue") and refreshes if open.
func set_playthrough_mode(mode: String) -> void:
	_new_mode = KarmicRules.normalize_mode(mode)
	if visible and _page == "new_game":
		_build()


## Currently selected Heavenly Tribulation toggle on the New Game page (default true).
func selected_tribulation_enabled() -> bool:
	return _new_tribulation


## Sets the Heavenly Tribulation toggle on the New Game page and refreshes if open.
func set_tribulation_enabled(on: bool) -> void:
	_new_tribulation = on
	if visible and _page == "new_game":
		_build()


## Formats the playthrough mode and lifecycle badge for a save row (empty string when absent on legacy rows).
static func mode_badge(s: Dictionary, loc_override: Loc = null) -> String:
	var mode: String = str(s.get("playthrough_mode", s.get("mode", "")))
	if mode == "":
		return ""
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var status: String = str(s.get("playthrough_status", s.get("status", "")))
	var label_key: String = (
		"ui.menu.mode_badge.continue" if mode == KarmicRules.MODE_CONTINUE else "ui.menu.mode_badge.one_life"
	)
	var label: String = (
		l.t(label_key)
		if l != null
		else ("Continue · Luân Hồi" if mode == KarmicRules.MODE_CONTINUE else "One Life · Nhất Sinh")
	)
	if status == KarmicRules.STATUS_ENDED:
		return l.t("ui.menu.mode_badge.ended", {"mode": label}) if l != null else ("[%s · Ended]" % label)
	if status == KarmicRules.STATUS_SUCCESSION:
		return l.t("ui.menu.mode_badge.succession", {"mode": label}) if l != null else ("[%s · Succession]" % label)
	return l.t("ui.menu.mode_badge.active", {"mode": label}) if l != null else ("[%s]" % label)


func _build() -> void:
	_UI.clear(_body)
	_banner = null
	_ground = null
	# the illustrated windows (user 2026-11-24): a painted banner over the main page, each page on parchment
	var g: VBoxContainer = Illustrated.ground(_body)
	_ground = g
	if _page == "menu" and not _settings_only:
		var art: Texture2D = Illustrated.tex(str(menu_cfg.get("banner", "")))
		var bh: float = MENU_BANNER_HEIGHT_COMPACT if _layout_h <= COMPACT_HEIGHT else MENU_BANNER_HEIGHT
		var hero: PanelContainer = Illustrated.framed(art, Vector2(0, bh), "")
		hero.name = "Banner"
		_banner = hero
		g.add_child(hero)
	_box = Illustrated.inset(g, "")
	_name_field = null
	_footer.text = footer_text
	_back.visible = (_page != "menu") and (not _settings_only)
	_back.disabled = _busy
	_scroll.scroll_vertical = 0
	_reset_scroll_pending = true
	var hdr_sym: String = "win_character"
	match _page:
		"menu":
			_title.text = _t("ui.map.game_menu")
			hdr_sym = "win_character"
			_build_menu()
			if not _settings_only:
				var ng_box: VBoxContainer = Illustrated.inset(g, "")
				ng_box.get_parent().name = "NewGameBox"
				var ng_btn := _button(_t("ui.menu.new_game"), ng_box, show_page.bind("new_game"))
				ng_btn.name = "NewGame"
				_set_btn_icon(ng_btn, "sym_breakthrough", 16, 6)
				TooltipLayer.set_tip(
					ng_btn,
					{
						"title": _t("ui.menu.new_game"),
						"summary": _t("ui.menu.start_a_fresh_playthrough_in_one_life_nhat_s")
					}
				)
		"new_game":
			_title.text = _t("ui.menu.new_game")
			hdr_sym = "status_star"
			_build_new_game()
		"save":
			_title.text = _t("ui.menu.save_game")
			hdr_sym = "sym_scroll"
			_build_save()
		"load":
			_title.text = _t("ui.menu.load_game")
			hdr_sym = "sym_scroll"
			_build_load()
		"settings":
			_title.text = _t("ui.menu.settings")
			hdr_sym = "status_star"
			_build_settings()
	var hdr_tex: Texture2D = UiSymbols.tex(hdr_sym)
	_header_emblem.texture = hdr_tex
	_header_emblem_frame.visible = hdr_tex != null
	fit_height(_layout_h)
	_refit_current.call_deferred()
	_trap_focus()
	accessibility_name = _title.text
	var first: Control = _first_focusable(_body)
	if first != null:
		_focus_now.bind(first).call_deferred()


func _trap_focus() -> void:
	_UI.trap_focus(self)


func _refit_current() -> void:
	if visible:
		fit_height(_layout_h)
		if _reset_scroll_pending:
			_reset_scroll_pending = false
			_scroll.scroll_vertical = 0


func _on_viewport_resized() -> void:
	if visible and get_viewport_rect().size.y > 0.0:
		fit_height(get_viewport_rect().size.y)


func _focus_now(c: Control) -> void:
	_UI.focus_now(c)


func _first_focusable(n: Node) -> Control:
	for c in n.get_children():
		if (
			c is Control
			and (c as Control).focus_mode != Control.FOCUS_NONE
			and c.visible
			and not (c is BaseButton and (c as BaseButton).disabled)
		):
			if c is Button or c is LineEdit or c is Range:
				return c
		var deep: Control = _first_focusable(c)
		if deep != null:
			return deep
	return null


func _button(text: String, parent: Control, on: Callable, hint: String = "") -> Button:
	var b := _UI.btn(null, text, on, "", &"", Vector2(0, 38), null, _busy)
	_UI.ctl(b, {"align": HORIZONTAL_ALIGNMENT_LEFT, "a11y": text if hint == "" else "%s (%s)" % [text, hint]})
	if hint != "":
		var hl := _UI.lbl(b, hint, 14, Illustrated.BRASS, false, &"", "Hint")
		_UI.ctl(hl, {"halign": HORIZONTAL_ALIGNMENT_RIGHT, "valign": VERTICAL_ALIGNMENT_CENTER})
		hl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hl.offset_left = 14
		hl.offset_right = -14
		hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(b)
	return b


func _build_menu() -> void:
	if read_only_ended:
		var note := _line(_t("ui.map.this_life_has_ended_viewing_chronicle_and_wo"))
		note.name = "EndedReadOnlyNote"
		note.theme_type_variation = &"RowLabel"
	var res_btn := _button(_t("ui.menu.resume"), _box, close_menu, "Esc")
	res_btn.name = "Resume"
	_set_btn_icon(res_btn, "sym_check_ok", 16, 6)
	var save_btn := _button(_t("ui.menu.save_game"), _box, show_page.bind("save"), "Ctrl+S")
	save_btn.name = "Save"
	_set_btn_icon(save_btn, "sym_scroll", 16, 6)
	if read_only_ended:
		save_btn.disabled = true
		TooltipLayer.set_tip(save_btn, _t("ui.map.this_life_has_ended_saving_is_disabled_in_re"))
	var load_btn := _button(_t("ui.menu.load_game"), _box, show_page.bind("load"), "Ctrl+L")
	load_btn.name = "Load"
	_set_btn_icon(load_btn, "win_codex", 16, 6)
	var set_btn := _button(_t("ui.menu.settings"), _box, show_page.bind("settings"))
	set_btn.name = "Settings"
	_set_btn_icon(set_btn, "status_star", 16, 6)
	var wiki_btn := _button(_t("ui.map.wiki"), _box, func(): wiki_requested.emit(), "F1")
	wiki_btn.name = "Wiki"
	_set_btn_icon(wiki_btn, "win_wiki", 16, 6)
	if _armed == "quit":
		_UI.wlbl(
			_box,
			(
				_t("ui.menu.quit_to_desktop")
				if read_only_ended
				else _t("ui.menu.quit_progress_since_your_last_save_is_lost")
			)
		)
		var row := _UI.hbox(_box)
		var sq_btn := _button(_t("ui.menu.save_and_quit"), row, func(): quit_requested.emit(true))
		sq_btn.name = "SaveAndQuit"
		if read_only_ended:
			sq_btn.disabled = true
			TooltipLayer.set_tip(sq_btn, _t("ui.map.this_life_has_ended_saving_is_disabled_in_re"))
		_button(_t("ui.menu.quit"), row, func(): quit_requested.emit(false)).name = "QuitNow"
		var cancel := _button(_t("ui.dao_do.cancel"), row, _disarm)
		cancel.name = "CancelQuit"
		_focus_now.bind(cancel).call_deferred()
	else:
		var quit_btn := _button(_t("ui.menu.quit_to_desktop_2"), _box, _arm.bind("quit"))
		quit_btn.name = "Quit"
		_set_btn_icon(quit_btn, "sym_cross_no", 16, 6)


func _build_new_game() -> void:
	_UI.lbl(_box, _t("ui.menu.playthrough_mode_fixed_for_the_entire_playth"), 0, null, false, &"RowLabel")
	var modes := [
		{
			"id": KarmicRules.MODE_ONE_LIFE,
			"label": _t("ui.codex.one_life_nhat_sinh"),
			"desc": _t("ui.menu.first_death_ends_the_playthrough_eligible_fo")
		},
		{
			"id": KarmicRules.MODE_CONTINUE,
			"label": _t("ui.menu.continue_luan_hoi_ke_thua"),
			"desc": _t("ui.menu.on_death_continue_in_the_same_world_as_an_he")
		},
	]
	for md in modes:
		var mid: String = str(md.id)
		var sel: bool = _new_mode == mid
		var mb := _button(
			"%s%s — %s" % ["✓ " if sel else "", str(md.label), str(md.desc)],
			_box,
			func():
				_new_mode = mid
				_build()
		)
		mb.name = "Mode_" + mid
		mb.theme_type_variation = &"CommitButton" if sel else &""
		_UI.ctl(
			mb,
			{"a11y": "%s: %s" % [str(md.label), str(md.desc)], "tip": {"title": str(md.label), "summary": str(md.desc)}}
		)
	_UI.lbl(_box, _t("ui.menu.birth_mode"), 0, null, false, &"RowLabel")
	var bm_row := _UI.hbox(_box, 6)
	for bm_pair in [
		["thien_dinh", _t("ui.achievements.eligibility.fated")], ["tu_dinh", _t("ui.menu.self_made_tu_inh")]
	]:
		var bmid: String = str(bm_pair[0])
		var bsel: bool = _new_birth_mode == bmid
		var bmb := _button(
			"%s%s" % ["✓ " if bsel else "", str(bm_pair[1])],
			bm_row,
			func():
				_new_birth_mode = bmid
				_build()
		)
		bmb.name = "NewBirth_" + bmid
		bmb.theme_type_variation = &"CommitButton" if bsel else &""
		TooltipLayer.set_tip(
			bmb,
			{
				"title": str(bm_pair[1]),
				"summary":
				(
					_t("ui.menu.writes_to_the_codex_and_earns_karma_and_achi")
					if bmid == "thien_dinh"
					else _t("ui.menu.custom_build_reads_the_codex_but_writes_only")
				)
			}
		)
	_UI.lbl(_box, _t("ui.char.heavenly_tribulation_thien_kiep"), 0, null, false, &"RowLabel")
	var tk_row := _UI.hbox(_box, 6)
	for tk_pair in [
		[
			true,
			"on",
			_t("ui.menu.on_3_wave_hoa_than_gauntlet"),
			_t("ui.menu.default_crossing_from_nguyen_anh_to_hoa_than")
		],
		[
			false,
			"off",
			_t("ui.menu.off_classic_breakthrough_roll"),
			_t("ui.menu.disables_heavenly_tribulation_for_this_playt")
		]
	]:
		var tk_val: bool = bool(tk_pair[0])
		var tk_key: String = str(tk_pair[1])
		var tk_sel: bool = _new_tribulation == tk_val
		var tkb := _button(
			"%s%s" % ["✓ " if tk_sel else "", str(tk_pair[2])],
			tk_row,
			func():
				_new_tribulation = tk_val
				_build()
		)
		tkb.name = "NewTribulation_" + tk_key
		tkb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tkb.theme_type_variation = &"CommitButton" if tk_sel else &""
		TooltipLayer.set_tip(
			tkb,
			{
				"title": _t("ui.menu.heavenly_tribulation", {"p0": _t("ui.char.on") if tk_val else _t("ui.char.off")}),
				"summary": str(tk_pair[3])
			}
		)
	_UI.lbl(_box, _t("ui.char.origin"), 0, null, false, &"RowLabel")
	for o in NEW_GAME_ORIGINS:
		var oid: String = str(o.id)
		var osel: bool = _new_origin == oid
		var ob := _button(
			"%s%s — %s" % ["✓ " if osel else "", str(o.name), _t_dyn(str(o.desc))],
			_box,
			func():
				_new_origin = oid
				_build()
		)
		ob.name = "NewOrigin_" + oid
		ob.theme_type_variation = &"CommitButton" if osel else &""
		TooltipLayer.set_tip(ob, {"title": str(o.name), "summary": _t_dyn(str(o.desc))})
	var meta_row := _UI.hbox(_box, 6)
	var nm := LineEdit.new()
	nm.name = "NewName"
	nm.text = _new_name
	nm.placeholder_text = _t("ui.menu.character_name")
	_UI.ctl(nm, {"sfh": Control.SIZE_EXPAND_FILL, "a11y": _t("ui.menu.character_name")})
	nm.editable = not _busy
	nm.text_changed.connect(func(t: String): _new_name = t)
	meta_row.add_child(nm)
	var sd := LineEdit.new()
	sd.name = "NewSeed"
	sd.text = _new_seed
	sd.placeholder_text = _t("ui.menu.world_seed_optional")
	_UI.ctl(sd, {"min": Vector2(150, 0), "a11y": _t("ui.menu.world_seed")})
	sd.editable = not _busy
	sd.text_changed.connect(func(t: String): _new_seed = t)
	meta_row.add_child(sd)
	var act_row := _UI.hbox(_box, 8)
	var start_b := _button(_t("ui.menu.start_new_game"), act_row, _emit_new_game)
	start_b.name = "StartNewGame"
	start_b.theme_type_variation = &"CommitButton"
	TooltipLayer.set_tip(
		start_b,
		{
			"title": _t("ui.menu.start_new_game"),
			"summary":
			_t(
				"ui.menu.begin_a_new_playthrough_in_mode",
				{"p0": _t("ui.map.continue") if _new_mode == KarmicRules.MODE_CONTINUE else _t("ui.menu.one_life")}
			)
		}
	)
	_button(_t("ui.menu.back"), act_row, show_page.bind("menu")).name = "BackNewGame"


func _emit_new_game() -> void:
	if _busy:
		return
	var clean_name: String = _new_name.strip_edges()
	var seed_txt: String = _new_seed.strip_edges()
	var spec := {
		"playthrough_mode": _new_mode,
		"birth_mode": _new_birth_mode,
		"tribulation_enabled": _new_tribulation,
		"mode": "custom" if _new_birth_mode == "tu_dinh" else "roll",
		"origin": _new_origin,
		"name": clean_name if clean_name != "" else "Lâm Phong",
		"defer_perk_pick": true,
	}
	if seed_txt.is_valid_int():
		spec["seed"] = int(seed_txt)
	new_game_requested.emit(spec)


func _build_save() -> void:
	if read_only_ended:
		var ro_note := _line(_t("ui.map.this_life_has_ended_saving_is_disabled_in_re"))
		ro_note.name = "SaveReadOnlyNote"
	var row := _UI.hbox(_box, 8)
	_name_field = LineEdit.new()
	_name_field.name = "SaveName"
	_name_field.text = default_name
	_name_field.max_length = maxi(1, int(saves_cfg.get("name_max", 48)))
	_UI.ctl(
		_name_field,
		{"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_CENTER, "a11y": _t("ui.menu.save_name")}
	)
	_name_field.editable = (not _busy) and (not read_only_ended)
	_name_field.text_submitted.connect(func(t: String): _save_as(t, ""))
	row.add_child(_name_field)
	var save_btn := _button(_t("ui.beasts.save"), row, func(): _save_as(_name_field.text, ""))
	save_btn.name = "SaveNew"
	save_btn.disabled = _busy or read_only_ended
	_UI.ctl(save_btn, {"min": Vector2(76, 34), "sfv": Control.SIZE_SHRINK_CENTER})
	if saves.is_empty():
		_line(_t("ui.menu.no_saves_yet"))
	for s in saves:
		var slot: String = str(s.slot)
		var suffix: String = _safe_node_suffix(slot)
		var r := _slot_card("SaveCard_" + suffix)
		_populate_save_card_info(r, s, suffix, false)
		if _armed == "overwrite:" + slot:
			var ow_name: String = _pending_save_name if _pending_save_name != "" else str(s.get("name", slot))
			var ok_btn := _button(_t("ui.menu.overwrite"), r, func(): _save_as(ow_name, slot))
			ok_btn.name = "ConfirmOverwrite"
			ok_btn.disabled = _busy or read_only_ended
			_UI.ctl(ok_btn, {"min": Vector2(0, 34), "sfv": Control.SIZE_SHRINK_CENTER})
			var cancel_btn := _button(_t("ui.dao_do.cancel"), r, _disarm)
			cancel_btn.name = "CancelOverwrite"
			_UI.ctl(cancel_btn, {"min": Vector2(0, 34), "sfv": Control.SIZE_SHRINK_CENTER})
		elif _armed == "delete:" + slot:
			var del_ok := _button(_t("ui.menu.delete"), r, func(): _confirm_delete(slot))
			del_ok.name = "ConfirmDelete"
			_UI.ctl(del_ok, {"min": Vector2(0, 34), "sfv": Control.SIZE_SHRINK_CENTER})
			var del_cancel := _button(_t("ui.dao_do.cancel"), r, _disarm)
			del_cancel.name = "CancelDelete"
			_UI.ctl(del_cancel, {"min": Vector2(0, 34), "sfv": Control.SIZE_SHRINK_CENTER})
		else:
			var ow_btn := _button(
				_t("ui.menu.overwrite_2"),
				r,
				func():
					_pending_save_name = ""
					_arm("overwrite:" + slot)
			)
			ow_btn.name = "Overwrite_" + suffix
			ow_btn.disabled = _busy or read_only_ended
			_UI.ctl(ow_btn, {"min": Vector2(0, 34), "sfv": Control.SIZE_SHRINK_CENTER})
			var del_btn := _button(_t("ui.menu.delete_2"), r, _arm.bind("delete:" + slot))
			del_btn.name = "Delete_" + suffix
			_UI.ctl(
				del_btn,
				{
					"min": Vector2(0, 34),
					"sfv": Control.SIZE_SHRINK_CENTER,
					"a11y": _t("ui.menu.delete_3", {"p0": str(s.get("name", slot))})
				}
			)


func _save_as(name: String, slot: String) -> void:
	if _busy or read_only_ended or name.strip_edges() == "":
		return
	var clean_name: String = name.strip_edges()
	var target: String = slot if slot != "" else slot_name(clean_name)
	if slot == "":
		var matched_slot: String = _find_existing_slot_ci(target)
		if matched_slot != "":
			# a new name whose file-safe slot already exists (case-insensitively on Windows)
			# goes through the overwrite confirm armed on the existing row's actual slot casing
			_pending_save_name = clean_name
			_armed = "overwrite:" + matched_slot
			_build()
			show_status(_t("ui.menu.a_save_file_already_exists_overwrite_it", {"p0": matched_slot}))
			return
	_pending_save_name = ""
	_armed = ""
	save_requested.emit(clean_name, target)


func _find_existing_slot_ci(target: String) -> String:
	var needle: String = target.to_lower()
	for x in saves:
		if x is Dictionary:
			var existing: String = str((x as Dictionary).get("slot", ""))
			if existing != "" and existing.to_lower() == needle:
				return existing
	return ""


func _confirm_delete(slot: String) -> void:
	if _busy or slot == "":
		return
	_armed = ""
	_pending_save_name = ""
	delete_requested.emit(slot)


## Canonical file-safe slot stem routed through [method TextNorm.safe_slot_stem] (ADR-0010, ADR-0011):
## NFC + lowercase Vietnamese diacritic folding, ASCII control stripping, `<= 64` UTF-8 bytes,
## Windows reserved DOS device-name prefixing, and `"save"` fallback when empty.
static func slot_name(name: String) -> String:
	return TextNorm.safe_slot_stem(name)


static func _safe_node_suffix(slot: String) -> String:
	var clean: String = (
		slot.replace(":", "_").replace("/", "_").replace("@", "_").replace(".", "_").replace('"', "_").replace("%", "_")
	)
	return clean if clean != "" else "slot"


func _build_load() -> void:
	if saves.is_empty():
		_line(_t("ui.menu.no_saves_yet"))
	for s in saves:
		var slot: String = str(s.slot)
		var suffix: String = _safe_node_suffix(slot)
		var r := _slot_card("LoadCard_" + suffix)
		_populate_save_card_info(r, s, suffix, true)
		if _armed == "load:" + slot:
			var ask := _button(_t("ui.menu.load_unsaved_progress_is_lost"), r, func(): load_requested.emit(slot))
			ask.name = "ConfirmLoad"
			_UI.ctl(ask, {"min": Vector2(0, 34), "sfv": Control.SIZE_SHRINK_CENTER})
			var cancel_btn := _button(_t("ui.dao_do.cancel"), r, _disarm)
			cancel_btn.name = "CancelLoad"
			_UI.ctl(cancel_btn, {"min": Vector2(0, 34), "sfv": Control.SIZE_SHRINK_CENTER})
		elif _armed == "delete:" + slot:
			var del_ok := _button(_t("ui.menu.delete"), r, func(): _confirm_delete(slot))
			del_ok.name = "ConfirmDelete"
			_UI.ctl(del_ok, {"min": Vector2(0, 34), "sfv": Control.SIZE_SHRINK_CENTER})
			var del_cancel := _button(_t("ui.dao_do.cancel"), r, _disarm)
			del_cancel.name = "CancelDelete"
			_UI.ctl(del_cancel, {"min": Vector2(0, 34), "sfv": Control.SIZE_SHRINK_CENTER})
		else:
			var b := _button(_t("ui.menu.load"), r, _arm.bind("load:" + slot))
			b.name = "Load_" + suffix
			_UI.ctl(b, {"min": Vector2(0, 34), "sfv": Control.SIZE_SHRINK_CENTER})
			b.disabled = _busy or not bool(s.get("ok", true))
			b.accessibility_name = _t("ui.menu.load_2", {"p0": str(s.get("name", slot))})
			var del_btn := _button(_t("ui.menu.delete_2"), r, _arm.bind("delete:" + slot))
			del_btn.name = "Delete_" + suffix
			_UI.ctl(
				del_btn,
				{
					"min": Vector2(0, 34),
					"sfv": Control.SIZE_SHRINK_CENTER,
					"a11y": _t("ui.menu.delete_3", {"p0": str(s.get("name", slot))})
				}
			)


func _slot_card(card_name: String) -> HBoxContainer:
	var card := _UI.panel(
		_box, Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 8.0, 3), card_name, true
	)
	var r := _UI.hbox(card, 10, "", true)
	return r


func _populate_save_card_info(row: HBoxContainer, s: Dictionary, suffix: String, focusable_label: bool) -> void:
	var date_s: String = format_save_row_date(s)
	var realm_s: String = format_save_row_realm(s)
	var time_s: String = str(s.get("time", "")).strip_edges()
	var reason: String = _save_row_reason(s)
	var head: String = str(s.get("name", s.get("slot", "")))
	var realm_idx: int = _save_realm_index(s, realm_s)
	_add_save_emblem(row, realm_idx)

	var col := _UI.vbox(row, 2, "", true)
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var head_row := _UI.hbox(col, 5, "", true)
	var has_warn: bool = bool(s.get("mismatch", false)) or not bool(s.get("ok", true))
	if has_warn:
		var warn_tex: Texture2D = UiSymbols.tex("status_warn")
		if warn_tex != null:
			var warn_ic: TextureRect = _UI.tex_rect(
				head_row, warn_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "MismatchWarnIcon"
			)
			warn_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			warn_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Label.new()
	l.text = head + (("\n" + reason) if reason != "" else "")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(l, {"min": Vector2(180, 0), "sfh": Control.SIZE_EXPAND_FILL})
	if focusable_label:
		l.focus_mode = Control.FOCUS_ALL  # a greyed row stays reachable, its reason in its name
	var full_plain: String = _row_text(s) + (("\n" + reason) if reason != "" else "")
	l.accessibility_name = _row_a11y_name(full_plain, s)
	head_row.add_child(l)

	var badge_bits: PackedStringArray = PackedStringArray()
	if date_s != "":
		badge_bits.append(UiSymbols.stat_bb(_save_season_sym_id(s, date_s), date_s, 13))
	if realm_s != "":
		badge_bits.append(UiSymbols.stat_bb("cult", realm_s, 13, UiSymbols.gilt_hex(true)))
	if time_s != "":
		badge_bits.append(UiSymbols.stat_bb("sym_time", time_s, 13))
	if not badge_bits.is_empty():
		var meta_rt: RichTextLabel = _UI.rtxt(
			col, "   ".join(badge_bits), 13, Color(Illustrated.INK, 0.86), true, "SaveMetaBadges_" + suffix
		)
		meta_rt.theme_type_variation = &"PaperRichText"
	_add_mode_badge(col, s, suffix)


static func _add_save_emblem(row: HBoxContainer, realm_idx: int) -> void:
	if realm_idx >= 0:
		var crest: Control = Illustrated.realm_crest(realm_idx, 36.0, true)
		row.add_child(crest)
		return
	var med := _UI.panel(
		row, _UI.sb(HEADER_PLAQUE_BG, Illustrated.BRASS_DIM, 1, 18, 4.0, 4.0), "UnknownRealmMedallion"
	)
	med.custom_minimum_size = Vector2(36, 36)
	med.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	med.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ch_tex: Texture2D = UiSymbols.tex("win_character")
	if ch_tex != null:
		var ic: TextureRect = _UI.tex_rect(
			med, ch_tex, Vector2(22, 22), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "UnknownRealmIcon"
		)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE


static func _save_realm_index(s: Dictionary, realm_text: String) -> int:
	if s.has("realm_index"):
		return clampi(int(s.get("realm_index", 0)), 0, 4)
	var rid: String = UiSymbols.realm_id_from_text(realm_text)
	if rid != "":
		return UiSymbols.REALM_IDS.find(rid)
	return -1


static func _save_season_sym_id(s: Dictionary, date_text: String) -> String:
	if s.has("season"):
		return SEASON_SYMS[posmod(int(s.get("season", 0)), 4)]
	var low: String = date_text.to_lower()
	if low.contains("spring") or low.contains("xuân") or low.contains("xuan") or low.contains("春"):
		return "season_spring"
	if low.contains("summer") or low.contains("hạ") or low.contains("夏"):
		return "season_summer"
	if low.contains("autumn") or low.contains("fall") or low.contains("thu") or low.contains("秋"):
		return "season_autumn"
	if low.contains("winter") or low.contains("đông") or low.contains("dong") or low.contains("冬"):
		return "season_winter"
	return "sym_time"


static func _set_btn_icon(b: Button, sym_id: String, px: int = 16, sep: int = 6) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


func _add_mode_badge(parent: Control, s: Dictionary, slot_suffix: String) -> void:
	var badge: String = mode_badge(s, _loc())
	if badge == "":
		return
	var mode: String = str(s.get("playthrough_mode", s.get("mode", "")))
	var b := _UI.lbl(
		parent,
		badge,
		0,
		Illustrated.GILT if mode == KarmicRules.MODE_CONTINUE else Illustrated.CINNABAR,
		false,
		&"RowLabel",
		"ModeBadge_" + slot_suffix
	)
	TooltipLayer.set_tip(
		b,
		{
			"title": badge,
			"summary":
			(
				_t("ui.menu.continue_mode_death_opens_succession_in_the")
				if mode == KarmicRules.MODE_CONTINUE
				else _t("ui.menu.one_life_mode_first_death_ends_the_playthrou")
			)
		}
	)


## Formats a W8 save row's localized date from raw typed {year, season} (or legacy fallback string).
func format_save_row_date(s: Dictionary) -> String:
	if s.has("year") and s.has("season"):
		return _loc().fmt.format_date(int(s["year"]), int(s["season"]), false)
	return str(s.get("date", "")).strip_edges()


## Formats a W8 save row's localized realm from raw typed {realm_index, stage} (or legacy fallback string).
func format_save_row_realm(s: Dictionary) -> String:
	if s.has("realm_index") and s.has("stage"):
		var r_idx: int = int(s["realm_index"])
		var stg: int = int(s["stage"])
		var r_key: String = "realm.%d" % r_idx
		var r_name: String = _t(r_key) if _loc().has_key(r_key) else str(s.get("realm", ""))
		if r_idx == 0:
			var layer_num: int = maxi(1, stg)
			return _t("realm.qi_refining_full", {"stage": layer_num}, "realm_layer")
		var s_key: String = "stage.%d" % clampi(stg, 0, 3)
		var s_name: String = _t(s_key) if _loc().has_key(s_key) else str(stg)
		return _t("realm.stage_full", {"realm": r_name, "stage": s_name})
	return str(s.get("realm", "")).strip_edges()


func _row_text(s: Dictionary) -> String:
	var head: String = str(s.get("name", s.get("slot", "")))
	var parts: PackedStringArray = PackedStringArray()
	var date_s: String = format_save_row_date(s)
	if date_s != "":
		parts.append(date_s)
	var realm_s: String = format_save_row_realm(s)
	if realm_s != "":
		parts.append(realm_s)
	var time_s: String = str(s.get("time", "")).strip_edges()
	if time_s != "":
		parts.append(time_s)
	if parts.is_empty():
		return head
	return "%s\n%s" % [head, " · ".join(parts)]


func _locale_native_label(code: String) -> String:
	if code == Loc.PSEUDO_LOCALE:
		return "Pseudo (en_PSEUDO)"
	var l: Loc = _loc()
	if l == null or l.fmt == null:
		return code
	var prof: Dictionary = l.fmt.current_profile(code)
	var native_s: String = str(prof.get("native_name", "")).strip_edges()
	if not native_s.is_empty():
		return native_s
	return code


func _row_a11y_name(label_text: String, s: Dictionary) -> String:
	var badge: String = mode_badge(s, _loc())
	var base: String = label_text.replace("\n", ", ")
	return ("%s, %s" % [base, badge]) if badge != "" else base


func _add_settings_section_header(group_id: String, add_top_gap: bool) -> void:
	var title_raw: String = str(SETTING_GROUP_HEADERS.get(group_id, ""))
	if title_raw == "":
		return
	var wrap := MarginContainer.new()
	wrap.name = "SettingsSection_" + group_id
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_theme_constant_override(&"margin_top", 4 if add_top_gap else 0)
	wrap.add_theme_constant_override(&"margin_bottom", 1)
	_box.add_child(wrap)
	var hdr := _UI.hbox(wrap, 6, "SettingsHeader_" + group_id, true)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_lbl := _UI.lbl(
		hdr, _t_dyn(title_raw).to_upper(), 11, Illustrated.GILT, false, &"RowLabel", "SettingsHeaderLabel_" + group_id
	)
	_UI.ctl(title_lbl, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var rule := _UI.filigree_rule(hdr, 6.0, "SettingsDivider_" + group_id)
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _build_settings() -> void:
	if settings == null:
		_line(_t("ui.menu.settings_are_not_available"))
		return
	if _ground != null and _ground.get_parent() is PanelContainer:
		var ground_sb: StyleBoxFlat = Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 4.0, 2)
		ground_sb.content_margin_bottom = 6.0
		(_ground.get_parent() as PanelContainer).add_theme_stylebox_override("panel", ground_sb)
	if _box != null and _box.get_parent() is PanelContainer:
		var box_sb: StyleBoxFlat = Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 2)
		box_sb.content_margin_top = 8.0
		box_sb.content_margin_bottom = 8.0
		(_box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", box_sb)
	if _box is VBoxContainer:
		(_box as VBoxContainer).add_theme_constant_override("separation", 2)
	var labels := {
		"ui_scale": _t("ui.menu.ui_scale"),
		"reduced_motion": _t("ui.menu.reduced_motion"),
		"colourblind": _t("ui.menu.colourblind_mode"),
		"tooltip_delay": _t("ui.menu.tooltip_delay"),
		"tooltip_lock_delay": _t("ui.menu.tooltip_lock_delay"),
		"tooltip_close_grace": _t("ui.menu.tooltip_close_grace"),
		"lock_timer": _t("ui.menu.tooltips_lock_after_the_delay"),
		"lock_middle": _t("ui.menu.tooltips_lock_on_a_middle_click"),
		"lock_click": _t("ui.menu.tooltips_lock_on_a_click"),
		"letter_hotkeys": _t("ui.menu.single_letter_window_hotkeys_q_and_v_stay_on"),
		"borders": _t("ui.menu.region_and_province_borders_on_the_map"),
		"fight_formation_diagram": _t("ui.menu.show_formation_diagram_in_fights"),
		"outliner_open": _t("ui.menu.outliner_shown"),
		"spirit_stone_format": _t("ui.menu.spirit_stone_display"),
		"new_player_hints": _t("ui.menu.new_player_hints"),
		"audio_mute": _t("ui.menu.audio_mute"),
		"audio_master": _t("ui.menu.audio_master"),
		"audio_music": _t("ui.menu.audio_music"),
		"audio_ambience": _t("ui.menu.audio_ambience"),
		"audio_sfx": _t("ui.menu.audio_sfx"),
		"audio_ui": _t("ui.menu.audio_ui"),
		"locale": _t("ui.settings.locale")
	}
	var words := {
		"off": _t("ui.menu.off"),
		"red_green": _t("ui.menu.red_green"),
		"plain": _t("ui.menu.plain_integers"),
		"graded": _t("ui.barter.graded_100_tiers")
	}
	var has_hints_key: bool = false
	var prev_group: String = ""
	var setting_keys: Array = settings.keys()
	for key in setting_keys:
		var grp: String = str(SETTING_GROUPS.get(key, ""))
		if grp != "" and grp != prev_group:
			_add_settings_section_header(grp, prev_group != "")
			prev_group = grp
		if key == "new_player_hints":
			has_hints_key = true
		var d: Dictionary = settings.def(key)
		var v: Variant = settings.value(key)
		if key == "ui_scale":
			v = _effective_ui_scale_pct(int(float(v)))
		elif key == "locale" and not settings.is_stored("locale") and loc != null:
			v = loc.active_locale()
		var r := _UI.hbox(_box, 8, "Setting_" + key)
		var cat_sym: String = str(SETTING_ICONS.get(key, ""))
		if cat_sym != "":
			var cat_tex: Texture2D = UiSymbols.tex(cat_sym)
			if cat_tex != null:
				var cat_ic: TextureRect = _UI.tex_rect(
					r, cat_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "SettingIcon_" + key
				)
				cat_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				cat_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var l := _UI.wlbl(r, str(labels.get(key, key)), 0, null, &"", "", true)
		_UI.ctl(l, {"min": Vector2(120 if key == "new_player_hints" else 200, 0), "sfv": Control.SIZE_SHRINK_CENTER})
		if v is bool:
			var t := CheckButton.new()
			t.button_pressed = bool(v)
			t.text = _t("ui.fight.on_4") if bool(v) else _t("ui.menu.off")
			t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			t.accessibility_name = "%s, %s" % [l.text, t.text]
			t.toggled.connect(_on_toggle.bind(key, t, l.text))
			if key == "audio_mute":
				TooltipLayer.set_tip(
					t, {"id": "setting_audio_mute", "title": l.text, "summary": "%s: %s" % [l.text, t.text]}
				)
			if key == "new_player_hints":
				r.add_theme_constant_override(&"separation", 6)
				TooltipLayer.set_tip(
					t,
					{
						"id": "setting_new_player_hints",
						"title": _t("ui.menu.new_player_hints_2"),
						"summary": _t("ui.menu.shows_one_line_contextual_hints_on_first_use")
					}
				)
				var reset_b := _UI.btn(
					r,
					_t("ui.menu.reset_seen_hints"),
					Callable(),
					"ResetSeenHintsBtn",
					&"",
					Vector2.ZERO,
					{
						"id": "setting_reset_seen_hints",
						"title": _t("ui.menu.reset_seen_hints"),
						"summary": _t("ui.menu.clears_dismissed_and_viewed_counters_for_all")
					},
					false,
					13
				)
				_UI.ctl(reset_b, {"sfv": Control.SIZE_SHRINK_CENTER, "a11y": _t("ui.menu.reset_seen_hints")})
				reset_b.pressed.connect(
					func():
						settings.reset_seen_hints()
						hints_reset_requested.emit()
						show_status(_t("ui.menu.seen_onboarding_hints_reset"))
				)
			r.add_child(t)
		elif d.has("options") or key == "locale":
			var o := OptionButton.new()
			o.name = "Option_" + key
			o.get_popup().max_size = Vector2i(360, 320)
			var loc_inst: Loc = _loc()
			var opts: Array = (
				Array(d.options)
				if d.has("options")
				else (Array(loc_inst.enabled_locales(false)) if loc_inst != null else ["en", "vi"])
			)
			var matched_idx: int = -1
			var best_idx: int = -1
			var best_diff: float = INF
			for i in opts.size():
				var shown: String = ""
				if key == "locale":
					shown = _locale_native_label(str(opts[i]))
				elif opts[i] is float or opts[i] is int:
					# ui_game_menu_test.gd:427 asserts "125 %" on Option_ui_scale; keep non-ui_scale options tight ("%").
					shown = str(int(opts[i])) + (" %" if key == "ui_scale" else "%")
				else:
					shown = str(words.get(str(opts[i]), opts[i]))
				o.add_item(shown, i)
				if (opts[i] is float or opts[i] is int) and (v is float or v is int):
					var diff: float = absf(float(opts[i]) - float(v))
					if is_equal_approx(float(opts[i]), float(v)):
						matched_idx = i
					elif diff < best_diff:
						best_diff = diff
						best_idx = i
				elif str(opts[i]) == str(v):
					matched_idx = i
			if matched_idx >= 0:
				o.select(matched_idx)
			elif best_idx >= 0:
				o.select(best_idx)
			_UI.ctl(o, {"sfv": Control.SIZE_SHRINK_CENTER, "a11y": l.text})
			o.item_selected.connect(
				func(i: int):
					var requested: Variant = opts[i]
					var res: Variant = settings.set_value(key, requested)
					var actual: Variant = settings.value(key)
					var rejected: bool = typeof(res) == TYPE_BOOL and not bool(res) and typeof(requested) != TYPE_BOOL
					if rejected or not _setting_matches(actual, requested):
						_select_option_for_value(o, opts, actual)
			)
			r.add_child(o)
		else:
			var is_pct: bool = _is_percent_slider(key, d)
			var s := HSlider.new()
			s.min_value = float(d.get("min", 0.0))
			s.max_value = float(d.get("max", 100.0 if is_pct else 1.0))
			s.step = 5.0 if is_pct else 0.05
			s.value = float(v)
			_UI.ctl(s, {"min": Vector2(160, 0), "sfv": Control.SIZE_SHRINK_CENTER})
			var n := _UI.lbl(null, _format_slider_value(float(v), is_pct))
			if is_pct:
				_UI.ctl(n, {"min": Vector2(44, 0), "halign": HORIZONTAL_ALIGNMENT_RIGHT})
			n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			s.accessibility_name = "%s, %s" % [l.text, n.text]
			TooltipLayer.set_tip(s, {"id": "setting_" + key, "title": l.text, "summary": "%s: %s" % [l.text, n.text]})
			s.value_changed.connect(_on_slider.bind(key, s, n, l.text, is_pct))
			r.add_child(s)
			r.add_child(n)
	if not has_hints_key and settings != null:
		var r_hint := _UI.hbox(_box, 8, "Setting_reset_hints_row")
		var r_lbl := _UI.lbl(r_hint, _t("ui.menu.contextual_onboarding_hints"), 0, null, false, &"", "", true)
		r_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var rb2 := _UI.btn(r_hint, _t("ui.menu.reset_seen_hints"), Callable(), "ResetSeenHintsBtn")
		rb2.pressed.connect(
			func():
				settings.reset_seen_hints()
				hints_reset_requested.emit()
				show_status(_t("ui.menu.seen_onboarding_hints_reset"))
		)
		TooltipLayer.set_tip(
			rb2,
			{
				"id": "setting_reset_seen_hints",
				"title": _t("ui.menu.reset_seen_hints"),
				"summary": _t("ui.menu.clears_dismissed_and_viewed_counters_for_all_2")
			}
		)
	# Collapsible Notification Settings (mute non-blocking alert kinds; blocking alerts can never be muted).
	if not setting_keys.is_empty() and prev_group != "language_notifications":
		_add_settings_section_header("language_notifications", prev_group != "")
	var muted_cnt: int = 0
	for mk in muted_alert_kinds:
		if bool(muted_alert_kinds.get(mk, false)):
			muted_cnt += 1
	var notif_btn := _UI.btn(
		_box,
		(
			"%s (%d %s) %s"
			% [
				_t("ui.menu.notification_settings_mute_alerts"),
				muted_cnt,
				_t("ui.menu.muted"),
				"▾" if _notif_open else "▸"
			]
		),
		Callable(),
		"NotificationSettingsToggle",
		&"",
		Vector2(0, 32),
		{
			"id": "setting_notifications_toggle",
			"title": _t("ui.menu.notification_settings"),
			"summary": _t("ui.menu.mute_or_unmute_non_blocking_z1a_alert_kinds")
		}
	)
	_set_btn_icon(notif_btn, "status_warn", 16, 6)
	notif_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	notif_btn.accessibility_name = notif_btn.text
	notif_btn.pressed.connect(
		func():
			_notif_open = not _notif_open
			_build()
	)
	if _notif_open:
		var notif_box := _UI.vbox(_box, 4, "NotificationSettingsPanel")
		_UI.wlbl(notif_box, _t("ui.menu.blocking_alerts_events_mercy_destiny_perks_s"), 12, Illustrated.GILT)
		for pair in MUTABLE_ALERT_KINDS:
			var akind: String = str(pair[0])
			var alabel: String = _t_dyn(str(pair[1]))
			var is_muted: bool = bool(muted_alert_kinds.get(akind, false))
			var nr := _UI.hbox(notif_box, 8, "MuteRow_" + akind)
			var nl := _UI.lbl(nr, alabel, 0, null, false, &"", "", true)
			nl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var mt := CheckButton.new()
			mt.name = "MuteToggle_" + akind
			mt.button_pressed = is_muted
			mt.text = _t("ui.menu.muted") if is_muted else _t("ui.menu.shown")
			mt.accessibility_name = "%s: %s" % [alabel, mt.text]
			TooltipLayer.set_tip(
				mt,
				{
					"id": "mute_kind:" + akind,
					"title": alabel,
					"summary": _t("ui.menu.toggle_whether_alerts_appear_in_the_hud_z1a", {"p0": alabel})
				}
			)
			mt.toggled.connect(
				func(on: bool):
					muted_alert_kinds[akind] = on
					mt.text = _t("ui.menu.muted") if on else _t("ui.menu.shown")
					mt.accessibility_name = "%s: %s" % [alabel, mt.text]
					alert_kind_mute_changed.emit(akind, on)
			)
			nr.add_child(mt)


func _effective_ui_scale_pct(stored_pct: int) -> int:
	var cli_pct: int = _cli_ui_scale_pct()
	if is_inside_tree():
		var win: Window = get_tree().root
		if win != null and win.size.x > 0 and win.size.y > 0 and win.content_scale_factor > 0.0:
			var auto_f: float = maxf(1.0, UiScale.auto_factor(win.size.x, win.size.y))
			var runtime_pct: int = roundi(win.content_scale_factor / auto_f * 100.0)
			if cli_pct > 0 or not is_equal_approx(win.content_scale_factor, auto_f):
				return runtime_pct
	if cli_pct > 0:
		return cli_pct
	return stored_pct


static func _cli_ui_scale_pct() -> int:
	for arg in OS.get_cmdline_args() + OS.get_cmdline_user_args():
		if str(arg).begins_with("--ui-scale="):
			var val: int = int(str(arg).get_slice("=", 1))
			if val > 0:
				return val
	return 0


func _line(text: String) -> Label:
	var l := _UI.wlbl(_box, text, 0, null, &"", "", true)
	l.custom_minimum_size = Vector2(400, 0)
	return l


func _unhandled_input(event: InputEvent) -> void:
	if (
		visible
		and event is InputEventKey
		and event.is_pressed()
		and (event as InputEventKey).physical_keycode == KEY_ESCAPE
	):
		back_or_close()
		get_viewport().set_input_as_handled()


func _arm(what: String) -> void:
	_armed = what
	_build()


func _disarm() -> void:
	_armed = ""
	_pending_save_name = ""
	_build()


func _on_toggle(on: bool, key: String, t: CheckButton, label: String) -> void:
	var res: Variant = settings.set_value(key, on)
	var actual_on: bool = bool(settings.value(key))
	if typeof(res) == TYPE_BOOL and bool(res) != on:
		actual_on = bool(res)
	if actual_on != on:
		t.set_pressed_no_signal(actual_on)
	t.text = _t("ui.fight.on_4") if actual_on else _t("ui.menu.off")
	t.accessibility_name = "%s, %s" % [label, t.text]
	if key == "audio_mute":
		TooltipLayer.set_tip(t, {"id": "setting_audio_mute", "title": label, "summary": "%s: %s" % [label, t.text]})


func _save_row_reason(s: Dictionary) -> String:
	var reason_key: String = str(s.get("reason_key", "")).strip_edges()
	if reason_key != "":
		return _t(reason_key, Dictionary(s.get("reason_params", {}))).strip_edges()
	return str(s.get("reason", "")).strip_edges()


static func _setting_matches(a: Variant, b: Variant) -> bool:
	if (a is float or a is int) and (b is float or b is int):
		return is_equal_approx(float(a), float(b))
	return str(a) == str(b)


static func _select_option_for_value(o: OptionButton, opts: Array, val: Variant) -> void:
	var matched_idx: int = -1
	var best_idx: int = -1
	var best_diff: float = INF
	for i in opts.size():
		if (opts[i] is float or opts[i] is int) and (val is float or val is int):
			var diff: float = absf(float(opts[i]) - float(val))
			if is_equal_approx(float(opts[i]), float(val)):
				matched_idx = i
				break
			elif diff < best_diff:
				best_diff = diff
				best_idx = i
		elif str(opts[i]) == str(val):
			matched_idx = i
			break
	if matched_idx >= 0:
		o.select(matched_idx)
	elif best_idx >= 0:
		o.select(best_idx)


static func _is_percent_slider(key: String, d: Dictionary) -> bool:
	return (
		key.begins_with("audio_")
		and is_equal_approx(float(d.get("min", -1.0)), 0.0)
		and is_equal_approx(float(d.get("max", -1.0)), 100.0)
	)


static func _format_slider_value(v: float, is_pct: bool) -> String:
	return ("%d%%" % roundi(v)) if is_pct else ("%.2f s" % v)


func _on_slider(x: float, key: String, sl: HSlider, n: Label, label: String, is_pct: bool = false) -> void:
	var stored: Variant = settings.set_value(key, x)
	n.text = _format_slider_value(float(stored), is_pct)
	_UI.ctl(
		sl,
		{
			"a11y": "%s, %s" % [label, n.text],
			"tip": {"id": "setting_" + key, "title": label, "summary": "%s: %s" % [label, n.text]}
		}
	)


func _copy_seed() -> void:
	DisplayServer.clipboard_set(seed_text)
	show_status(_t("ui.menu.seed_copied", {"p0": seed_text}))


static func _style_scrollbar(sb: VScrollBar) -> void:
	_UI.style_scrollbar(
		sb,
		SCROLL_TRACK_BG,
		SCROLL_TRACK_BORDER,
		SCROLL_THUMB_BG,
		SCROLL_THUMB_HI,
		SCROLL_THUMB_DOWN,
		Illustrated.BRASS,
		SCROLL_THUMB_HI_BORDER
	)
