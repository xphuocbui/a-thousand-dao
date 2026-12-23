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


func _t_fallback(key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params)
	return fallback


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
## Player clicked `Continue Latest Save` on the Title screen.
signal continue_latest_requested(slot: String)
## Player clicked `Codex` on the Title screen.
signal codex_requested
## Player confirmed mid-run detach from active mortal / possessed play into Observer View.
signal detach_to_observer_requested(replace_pid: String)
## Player clicked "Keep Watching World" on an ended One-Life playthrough to enter POST_DEATH_OBSERVER.
signal keep_watching_world_requested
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

const PAGES := ["title", "menu", "new_game", "save", "load", "settings", "credits"]
const NEW_GAME_ORIGINS := [
	{
		"id": "tan_tu",
		"name": "Tán tu",
		"desc": "Nobody. Free, poor, no sect obligations.",
		"icon": "sym_travel",
		"perks_key": "ui.menu.origin.tan_tu.perks",
		"tag_key": "ui.menu.origin.tan_tu.tag"
	},
	{
		"id": "tong_mon",
		"name": "Đệ tử tông môn",
		"desc": "Outer disciple of a sect: stipend and missions.",
		"icon": "win_sect",
		"perks_key": "ui.menu.origin.tong_mon.perks",
		"tag_key": "ui.menu.origin.tong_mon.tag"
	},
	{
		"id": "gia_toc",
		"name": "Con cháu gia tộc",
		"desc": "Minor clan heir: more linh thạch and a growing herb field.",
		"icon": "win_abode",
		"perks_key": "ui.menu.origin.gia_toc.perks",
		"tag_key": "ui.menu.origin.gia_toc.tag"
	},
]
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
const SCRIM_COLOR := Color(0.04, 0.02, 0.01, 0.60)
const HEADER_PLAQUE_BG := Color("#24150E")
const MENU_BANNER_HEIGHT := 150.0
const MENU_BANNER_HEIGHT_COMPACT := 60.0
const COMPACT_HEIGHT := 760.0
const COMPACT_SUBPAGE_RESERVE := 350.0
const COMPACT_SETTINGS_RESERVE := 322.0
const COMPACT_SETTINGS_ROW_SEP := 5
const WIDE_SETTINGS_ROW_SEP := 3
const COMPACT_SETTINGS_SECTION_TOP := 12
const WIDE_SETTINGS_SECTION_TOP := 8
const SEASON_SYMS := ["season_spring", "season_summer", "season_autumn", "season_winter"]

const SETTING_ICONS := {
	"ui_scale": "zoom_fit",
	"window_mode": "zoom_fit",
	"vsync": "sym_speed",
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
	"fight_speed": "sym_speed",
	"fight_auto_pace": "sym_speed",
	"outliner_open": "win_places",
	"spirit_stone_format": "lt",
	"new_player_hints": "status_star",
	"quiet_season_mode": "sym_time",
	"audio_mute": "sym_cross_no",
	"audio_master": "ward:golden_bell",
	"audio_music": "art:unbroken_shao_note",
	"audio_ambience": "elem_phong",
	"audio_sfx": "status_combat",
	"audio_ui": "art:aloud_verse_chime",
	"locale": "win_wiki",
}

const SETTING_GROUPS := {
	"ui_scale": "accessibility_tooltips",
	"window_mode": "accessibility_tooltips",
	"vsync": "accessibility_tooltips",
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
	"fight_speed": "map_interface",
	"fight_auto_pace": "map_interface",
	"outliner_open": "map_interface",
	"spirit_stone_format": "map_interface",
	"new_player_hints": "map_interface",
	"quiet_season_mode": "map_interface",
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
const OBSERVER_BADGE_COLOR := Color("#1E4E5F")
const SANDBOX_BADGE_COLOR := Color("#5A2463")
const OBSERVER_EMBLEM_ICON_PATH := "res://assets/icons/ui/badge_observer_eye.png"
const OBSERVER_STORYTELLER_PRESETS: Array[String] = [
	"standard",
	"peaceful_dao",
	"turbulent_jianghu",
	"cataclysmic_chaos",
]
const LOCK_BRASS_ICON_PATH := "res://assets/icons/ui/badge_lock_brass.png"
const DETACH_COMMIT_BG := Color("#84191B")
const DETACH_COMMIT_FG := Color("#E8D9B5")
const DEFAULT_WATCHLIST_NPC_CAP := 32

## Mid-run detach state configured by MapScreen strictly in active Mortal Play / POSSESSED_SANDBOX.
var detach_visible: bool = false
var detach_blocked_reason: String = ""
var detach_subject_label: String = ""
var detach_player_id: String = ""
var detach_is_sandbox: bool = false
var detach_watchlist_npcs: Array = []
var detach_watchlist_cap: int = DEFAULT_WATCHLIST_NPC_CAP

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
## Optional playthrough status mirror (`"active" | "succession" | "ended" | "observer"`).
var playthrough_status: String = ""
## Muted non-blocking alert kinds (`kind -> true`) edited via Notification Settings (Rule 2-3, AC-GL-27).
var muted_alert_kinds: Dictionary = {}
## Menu config from `ui_windows.json` `"menu"` (injected via [method configure], ADR-0012).
var menu_cfg: Dictionary = {"banner": ""}
## Saves config from `ui_windows.json` `"saves"` (injected via [method configure], ADR-0012).
var saves_cfg: Dictionary = {
	"dir": "user://saves", "name_max": 48, "autosave_interval_seasons": 4, "autosave_slots": 3, "autosave_on_quit": true
}

## Credits config from `ui_windows.json` `"credits"` (injected via [method configure], FP-24): `licenses` (the shipped
## third-party notices listed under the Godot Engine notice) and `license_texts` (their full terms by id).
var credits_cfg: Dictionary = {
	"licenses": [
		{"id": "godot_cpp", "name": "godot-cpp (GDExtension C++ bindings)", "notice": "Copyright (c) 2017-present Godot Engine contributors.", "license": "MIT"},
		{"id": "cormorant_garamond", "name": "Cormorant Garamond", "notice": "Copyright 2015 the Cormorant Project Authors (github.com/CatharsisFonts/Cormorant)", "license": "SIL Open Font License 1.1"},
		{"id": "literata", "name": "Literata", "notice": "Copyright 2017 The Literata Project Authors (https://github.com/googlefonts/literata)", "license": "SIL Open Font License 1.1"},
		{"id": "noto_serif_cjk", "name": "Noto Serif CJK (subset)", "notice": "Copyright 2017-2024 Adobe (http://www.adobe.com/), with Reserved Font Name 'Source'.", "license": "SIL Open Font License 1.1"},
		{"id": "noto_symbols2", "name": "Noto Sans Symbols 2 (subset)", "notice": "Copyright 2022 The Noto Project Authors (https://github.com/notofonts/symbols)", "license": "SIL Open Font License 1.1"},
		{"id": "gdunit4", "name": "GdUnit4 (development test framework, not shipped)", "notice": "Copyright (c) 2023 Mike Schulze", "license": "MIT"},
	],
	"license_texts": {}
}

## Optional modal dim scrim injected by the parent screen (avoids ancestor-walking heuristic).
var menu_dim: ColorRect = null
## Optional reduced-motion override (falls back to [member settings] `"reduced_motion"`).
var reduced_motion: bool = false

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
var _credits_btn := Button.new()
var _credits_full_open: bool = false
var _root_box: VBoxContainer = null
var _ground: VBoxContainer = null
var _box: Control = null  # the page's parchment inset (rebuilt with the page)
var _banner: PanelContainer = null
var _layout_h: float = 1080.0
var _new_mode: String = KarmicRules.MODE_CONTINUE  # the "Recommended" card (FP-04); One Life is an opt-in
var _new_start_mode: String = "mortal"  # "mortal" or "observer"
var _new_storyteller_preset: String = "standard"
var _new_birth_mode: String = "thien_dinh"
var _new_tribulation: bool = true
var _new_origin: String = "tong_mon"  # Council D6a (6-0): guided default for first-timers; tan_tu stays 1 click away.
var _new_gender: String = "male"
var _new_name: String = "Lâm Phong"
var _new_seed: String = ""
var _pending_detach_replace_pid: String = ""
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
var _title_mode: bool = false
var _title_has_latest_save: bool = false
var _title_latest_summary: Dictionary = {}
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
	var cr: Variant = wcfg.get("credits", null)
	if cr is Dictionary:
		credits_cfg = (cr as Dictionary).duplicate(true)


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
	WindowUiHelpers.set_ui_audio_silent(_close)
	_close.pressed.connect(func(): back_or_close() if _title_mode else close_menu())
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
	_UI.add_scroll_fade(_scroll, Illustrated.PAPER)
	_UI.filigree_rule(box, 6.0, "FooterFiligree")
	var foot := _UI.hbox(box, 8, "FooterRow")
	_back.name = "BackButton"
	_back.text = _t("ui.menu.back")
	_UI.ctl(_back, {"min": Vector2(84, 34), "sfv": Control.SIZE_SHRINK_CENTER, "vis": false})
	_back.pressed.connect(func(): show_page("title" if _title_mode else "menu"))
	foot.add_child(_back)
	_UI.ctl(_footer, {"min": Vector2(200, 0), "sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_SHRINK_CENTER})
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	foot.add_child(_footer)
	_credits_btn.name = "CreditsButton"
	_credits_btn.text = _t("ui.menu.credits")
	_UI.ctl(_credits_btn, {"sfv": Control.SIZE_SHRINK_CENTER, "a11y": _t("ui.menu.credits")})
	TooltipLayer.set_tip(_credits_btn, {"title": _t("ui.menu.credits"), "summary": _t("ui.menu.credits_tip")})
	_credits_btn.pressed.connect(show_page.bind("credits"))
	foot.add_child(_credits_btn)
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
	_UI.stop_entrance_fade(self)
	if _connected_viewport != null and is_instance_valid(_connected_viewport):
		if _connected_viewport.size_changed.is_connected(_on_viewport_resized):
			_connected_viewport.size_changed.disconnect(_on_viewport_resized)
	_connected_viewport = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and (not visible or (is_inside_tree() and not is_visible_in_tree())):
		_UI.stop_entrance_fade(self)


func _is_reduced_motion() -> bool:
	var cfg_v: Variant = settings.value("reduced_motion") if settings != null else false
	var cfg_rm: bool = cfg_v is bool and (cfg_v as bool)
	return _UI.is_reduced_motion(reduced_motion or cfg_rm)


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
	if (_page == "menu" or _page == "title") and not _settings_only:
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
		_scroll.custom_minimum_size.y = clampf(content_h, 280.0, minf(max_h, 620.0 if _page == "title" else 580.0))
	elif _page == "settings":
		var row_sep: int = COMPACT_SETTINGS_ROW_SEP if compact else WIDE_SETTINGS_ROW_SEP
		var sec_top: int = COMPACT_SETTINGS_SECTION_TOP if compact else WIDE_SETTINGS_SECTION_TOP
		for col_name in ["SettingsColLeft", "SettingsColRight"]:
			var col_node: VBoxContainer = _body.find_child(col_name, true, false) as VBoxContainer
			if col_node != null:
				col_node.add_theme_constant_override(&"separation", row_sep)
				for ch in col_node.get_children():
					if ch is MarginContainer and bool(ch.get_meta(&"has_top_gap", false)):
						(ch as MarginContainer).add_theme_constant_override(&"margin_top", sec_top)
		var reserve: float = COMPACT_SETTINGS_RESERVE if compact else 324.0
		var max_h: float = clampf(_layout_h - reserve, 220.0, 756.0)
		var content_h: float = _body.get_combined_minimum_size().y + (12.0 if compact else 4.0)
		_scroll.custom_minimum_size.y = clampf(content_h, 200.0, max_h)
	elif _page == "new_game" or _page == "credits":
		if _page == "new_game" and _box != null and is_instance_valid(_box) and _box is VBoxContainer:
			(_box as VBoxContainer).add_theme_constant_override("separation", 4 if compact else 6)
		var reserve: float = (300.0 if _page == "new_game" else COMPACT_SUBPAGE_RESERVE) if compact else 240.0
		var max_h: float = clampf(_layout_h - reserve, 220.0, 740.0)
		var content_h: float = _body.get_combined_minimum_size().y + 12.0
		_scroll.custom_minimum_size.y = clampf(content_h, 200.0, max_h)
	else:
		var reserve: float = COMPACT_SUBPAGE_RESERVE if compact else 240.0
		var max_h: float = clampf(_layout_h - reserve, 200.0, 540.0)
		var content_h: float = _body.get_combined_minimum_size().y + 12.0
		_scroll.custom_minimum_size.y = clampf(content_h, 120.0, max_h)
	_UI.sync_scroll_fade(_scroll)
	_UI.sync_scroll_fade.call_deferred(_scroll)


## Formatted application version tag from `project.godot` (`application/config/version`, e.g. `"v1.0.0"`).
static func app_version_tag() -> String:
	var raw: String = str(ProjectSettings.get_setting("application/config/version", "")).strip_edges()
	if raw == "":
		return ""
	return raw if raw.begins_with("v") else ("v" + raw)


## True while the Rosewood Title/Landing screen mode is open.
func is_title_screen() -> bool:
	return visible and _title_mode


## Updates cached latest-save metadata for Title screen `Continue Latest Save` (e.g. after deleting a save).
func set_title_latest_save(has_latest_save: bool, latest_summary: Dictionary = {}) -> void:
	_title_has_latest_save = has_latest_save
	_title_latest_summary = latest_summary.duplicate(true)
	if visible and _title_mode and _page == "title":
		_build()


## Opens the Rosewood Title/Landing screen overlay (`MP-10`).
func open_title_screen(has_latest_save: bool = false, latest_summary: Dictionary = {}) -> void:
	var was_visible: bool = visible
	_title_mode = true
	_title_has_latest_save = has_latest_save
	_title_latest_summary = latest_summary.duplicate(true)
	_opener = null
	_status.text = ""
	_status.visible = false
	_armed = ""
	_pending_save_name = ""
	_pending_detach_replace_pid = ""
	_settings_only = false
	if not was_visible:
		_new_mode = KarmicRules.MODE_CONTINUE
		_new_start_mode = "mortal"
		_new_storyteller_preset = "standard"
		_credits_full_open = false
	visible = true
	_apply_scrim()
	if is_inside_tree() and get_viewport_rect().size.y > 0.0:
		_layout_h = get_viewport_rect().size.y
	show_page("title")
	if not was_visible:
		_UI.play_entrance_fade(self, _is_reduced_motion(), _UI.ENTRANCE_FADE_DEFAULT_SEC, Vector2(0.0, 8.0))
	else:
		_UI.stop_entrance_fade(self)


## Opens the menu at [param page]; [param opener] gets focus back on close. [param settings_only]: the fight and
## tribulation variant (only the Settings page; no save, load or quit; Esc closes).
func open_menu(page: String = "menu", opener: Control = null, settings_only: bool = false) -> void:
	var was_visible: bool = visible
	_title_mode = false
	_opener = opener
	_status.text = ""
	_status.visible = false
	_armed = ""
	_pending_save_name = ""
	_pending_detach_replace_pid = ""
	_settings_only = settings_only
	if not was_visible:
		_new_mode = KarmicRules.MODE_CONTINUE
		_new_start_mode = "mortal"
		_new_storyteller_preset = "standard"
		_credits_full_open = false
	visible = true
	_apply_scrim()
	if is_inside_tree() and get_viewport_rect().size.y > 0.0:
		_layout_h = get_viewport_rect().size.y
	show_page("settings" if settings_only else page)
	if not was_visible:
		_UI.play_entrance_fade(self, _is_reduced_motion(), _UI.ENTRANCE_FADE_DEFAULT_SEC, Vector2(0.0, 8.0))
	else:
		_UI.stop_entrance_fade(self)


## Shows [param page] ("menu", "save", "load", "settings").
func show_page(page: String) -> void:
	var prev: String = _page
	_page = page if PAGES.has(page) else "menu"
	if prev != _page:
		_armed = ""
		_pending_save_name = ""
		_pending_detach_replace_pid = ""
		_credits_full_open = false
	if _page == "new_game" and _new_mode != KarmicRules.MODE_CONTINUE and _new_mode != KarmicRules.MODE_ONE_LIFE:
		_new_mode = KarmicRules.MODE_CONTINUE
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
		_pending_detach_replace_pid = ""
		_build()
	elif _title_mode:
		if _page != "title":
			show_page("title")
	elif _page != "menu" and not _settings_only:
		show_page("menu")
	else:
		close_menu()


## Refreshes menu chrome and rebuilds the active page live on [signal Loc.locale_changed]
## (including W8 save rows and native-script Language options).
func refresh_locale() -> void:
	_refresh_chrome_labels()
	if visible:
		_build()


func _refresh_chrome_labels() -> void:
	_UI.ctl(_close, {"a11y": _t("ui.menu.close_the_game_menu"), "tip": _t("ui.menu.resume_esc")})
	_back.text = _t("ui.menu.back")
	_copy.text = _t("ui.menu.copy_seed")
	_copy.accessibility_name = _t("ui.menu.copy_the_world_seed")
	_credits_btn.text = _t("ui.menu.credits")
	_credits_btn.accessibility_name = _t("ui.menu.credits")
	TooltipLayer.set_tip(_credits_btn, {"title": _t("ui.menu.credits"), "summary": _t("ui.menu.credits_tip")})


## Hides the game menu unless a save/load job is busy, restores opener focus, and emits [signal closed].
func close_menu() -> void:
	if not visible or _busy:
		return
	_UI.stop_entrance_fade(self)
	_title_mode = false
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


## Currently selected New Game start mode ("mortal" or "observer").
func selected_start_mode() -> String:
	return _new_start_mode


## Sets the New Game start mode ("mortal" or "observer") and refreshes if open.
func set_start_mode(mode: String) -> void:
	var norm: String = mode.strip_edges().to_lower()
	_new_start_mode = "observer" if norm == "observer" else "mortal"
	if visible and _page == "new_game":
		_build()


## Currently selected Observer New Game Storyteller preset
## (`"standard"`, `"peaceful_dao"`, `"turbulent_jianghu"`, or `"cataclysmic_chaos"`).
func selected_storyteller_preset() -> String:
	return _new_storyteller_preset


## Sets the Observer New Game Storyteller preset and refreshes if open.
func set_storyteller_preset(preset_id: String) -> void:
	var norm: String = preset_id.strip_edges().to_lower()
	if not (norm in OBSERVER_STORYTELLER_PRESETS):
		norm = "standard"
	_new_storyteller_preset = norm
	if visible and _page == "new_game":
		_build()


func _storyteller_preset_label(preset_id: String) -> String:
	match preset_id:
		"peaceful_dao":
			return _t_fallback("ui.menu.storyteller_preset.peaceful_dao", "Peaceful Dao")
		"turbulent_jianghu":
			return _t_fallback("ui.menu.storyteller_preset.turbulent_jianghu", "Turbulent Jianghu")
		"cataclysmic_chaos":
			return _t_fallback("ui.menu.storyteller_preset.cataclysmic_chaos", "Cataclysmic Chaos")
		_:
			return _t_fallback("ui.menu.storyteller_preset.standard", "Standard")


func _storyteller_preset_desc(preset_id: String) -> String:
	match preset_id:
		"peaceful_dao":
			return _t_fallback(
				"ui.menu.storyteller_preset.peaceful_dao_desc",
				"Lower mortality and sect wars with a gentler cultivation climate."
			)
		"turbulent_jianghu":
			return _t_fallback(
				"ui.menu.storyteller_preset.turbulent_jianghu_desc",
				"Heightened rivalries, swifter dramas, and bolder sect campaigns."
			)
		"cataclysmic_chaos":
			return _t_fallback(
				"ui.menu.storyteller_preset.cataclysmic_chaos_desc",
				"Relentless wars, frequent crises, and fierce mortal peril."
			)
		_:
			return _t_fallback(
				"ui.menu.storyteller_preset.standard_desc",
				"Balanced default continent pace and mortality."
			)


## Configures the mid-run "Ascend to Observer View" detach option shown strictly in active Mortal Play
## or POSSESSED_SANDBOX (`design/ux/observer-and-chronicle.md` Section 1.1 & 1.2b).
func configure_observer_detach(opts: Dictionary) -> void:
	detach_visible = bool(opts.get("visible", false))
	detach_blocked_reason = str(opts.get("blocked_reason", "")).strip_edges()
	detach_subject_label = str(opts.get("subject_label", "")).strip_edges()
	detach_player_id = str(opts.get("player_id", opts.get("pid", ""))).strip_edges()
	detach_is_sandbox = bool(opts.get("is_sandbox", false))
	var raw_wl: Variant = opts.get("watchlist_npcs", [])
	detach_watchlist_npcs = (raw_wl as Array).duplicate(true) if raw_wl is Array else []
	detach_watchlist_cap = maxi(1, int(opts.get("watchlist_cap", DEFAULT_WATCHLIST_NPC_CAP)))
	if visible and _page == "menu":
		_build()


## Immediately arms the mid-run detach flow (Watchlist-32 replacement picker or confirmation modal)
## when invoked from CharacterWindow's overflow CTA. Preserves all detach safety gates.
func open_detach_flow() -> void:
	if not visible or _page != "menu":
		show_page("menu")
	if detach_visible and detach_blocked_reason == "" and not _busy:
		_on_detach_button_pressed()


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


## Currently selected origin on the New Game page (defaults to `"tong_mon"`).
func selected_origin() -> String:
	return _new_origin


## Sets the selected origin on the New Game page (`"tan_tu"`, `"tong_mon"`, or `"gia_toc"`) and refreshes if open.
func set_origin(origin_id: String) -> void:
	for o in NEW_GAME_ORIGINS:
		if str(o.id) == origin_id:
			_new_origin = origin_id
			if visible and _page == "new_game":
				_build()
			return


## Currently selected gender on the New Game page (`"male"` or `"female"`).
func selected_gender() -> String:
	return _new_gender


## Sets the gender on the New Game page (`"male"` or `"female"`) and refreshes if open.
func set_gender(g: String) -> void:
	_new_gender = "female" if g == "female" else "male"
	if visible and _page == "new_game":
		_build()


## Sets a custom `Tự Định` innate talent (`1..100`) and refreshes if on New Game.
func set_custom_stat(stat_id: String, val: int) -> void:
	if not CUSTOM_THIEN_PHU_IDS.has(stat_id):
		return
	_custom_thien_phu[stat_id] = clampi(val, 1, 100)
	if visible and _page == "new_game" and _new_birth_mode == "tu_dinh":
		_build()


## Toggles or updates a custom `Tự Định` base element purity (`10..100`, keeping at least 1 element).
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
	if visible and _page == "new_game" and _new_birth_mode == "tu_dinh":
		_build()


## Toggles a custom `Tự Định` variant root if currently eligible under selected base elements.
func set_custom_variant(var_id: String, enabled: bool) -> void:
	if enabled:
		if not _custom_variant_qualifies(var_id):
			return
		if not _custom_variants.has(var_id):
			_custom_variants.append(var_id)
	else:
		_custom_variants.erase(var_id)
	if visible and _page == "new_game" and _new_birth_mode == "tu_dinh":
		_build()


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


static func _t_loc_fallback(l: Loc, key: String, fallback: String, params: Dictionary = {}) -> String:
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params)
	var out: String = fallback
	for pk in params.keys():
		out = out.replace("{" + str(pk) + "}", str(params[pk]))
	return out


static func _is_observer_row(s: Dictionary) -> bool:
	var status: String = str(s.get("playthrough_status", s.get("status", "")))
	if status == "observer":
		return true
	if s.has("realm_index") and int(s.get("realm_index", -1)) < 0:
		return true
	return false


## Formats the playthrough mode and lifecycle badge for a save row (empty string when absent on legacy rows).
## Handles detached Observer (`[Observer]`, `[Observer · Sandbox]`) and Sandbox (`[<Mode> · Sandbox]`) rows
## without falling through to mortal `[One Life]` / `[Continue]` (`ADR-0017`, `game-menu.md`).
static func mode_badge(s: Dictionary, loc_override: Loc = null) -> String:
	var status: String = str(s.get("playthrough_status", s.get("status", "")))
	var mode: String = str(s.get("playthrough_mode", s.get("mode", "")))
	var sandbox: bool = bool(s.get("sandbox_mode", false))
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if status == "observer":
		if sandbox:
			return _t_loc_fallback(l, "ui.menu.mode_badge.observer_sandbox", "[Observer · Sandbox]")
		return _t_loc_fallback(l, "ui.menu.mode_badge.observer", "[Observer]")
	if mode == "":
		if sandbox:
			return _t_loc_fallback(l, "ui.menu.mode_badge.sandbox", "[Sandbox]")
		return ""
	var label_key: String = (
		"ui.menu.mode_badge.continue" if mode == KarmicRules.MODE_CONTINUE else "ui.menu.mode_badge.one_life"
	)
	var label: String = (
		l.t(label_key)
		if (l != null and l.has_key(label_key))
		else ("Continue · Luân Hồi" if mode == KarmicRules.MODE_CONTINUE else "One Life · Nhất Sinh")
	)
	if status == KarmicRules.STATUS_ENDED:
		if sandbox:
			return _t_loc_fallback(
				l, "ui.menu.mode_badge.ended_sandbox", "[{mode} · Sandbox · Ended]", {"mode": label}
			)
		return l.t("ui.menu.mode_badge.ended", {"mode": label}) if l != null else ("[%s · Ended]" % label)
	if status == KarmicRules.STATUS_SUCCESSION:
		if sandbox:
			return _t_loc_fallback(
				l, "ui.menu.mode_badge.succession_sandbox", "[{mode} · Sandbox · Succession]", {"mode": label}
			)
		return l.t("ui.menu.mode_badge.succession", {"mode": label}) if l != null else ("[%s · Succession]" % label)
	if sandbox:
		return _t_loc_fallback(l, "ui.menu.mode_badge.active_sandbox", "[{mode} · Sandbox]", {"mode": label})
	return l.t("ui.menu.mode_badge.active", {"mode": label}) if l != null else ("[%s]" % label)


func _build() -> void:
	_UI.clear(_body)
	_banner = null
	_ground = null
	var root_page: String = "title" if _title_mode else "menu"
	# the illustrated windows (user 2026-11-24): a painted banner over the main page, each page on parchment
	var g: VBoxContainer = Illustrated.ground(_body)
	_ground = g
	if (_page == "menu" or _page == "title") and not _settings_only:
		var art: Texture2D = Illustrated.tex(str(menu_cfg.get("banner", "")))
		var bh: float = MENU_BANNER_HEIGHT_COMPACT if _layout_h <= COMPACT_HEIGHT else MENU_BANNER_HEIGHT
		var hero: PanelContainer = Illustrated.framed(art, Vector2(0, bh), "")
		hero.name = "Banner"
		_banner = hero
		g.add_child(hero)
	_box = Illustrated.inset(g, "")
	_name_field = null
	var ver_tag: String = app_version_tag()
	if _title_mode:
		var title_name: String = _t("ui.menu.title.heading")
		_footer.text = ("%s · %s" % [title_name, ver_tag]) if ver_tag != "" else title_name
	elif ver_tag != "":
		_footer.text = ("%s · %s" % [footer_text, ver_tag]) if footer_text != "" else ver_tag
	else:
		_footer.text = footer_text
	_refresh_chrome_labels()
	_back.visible = (_page != root_page) and (not _settings_only)
	_back.disabled = _busy
	_close.visible = not _title_mode
	_copy.visible = not _title_mode
	_credits_btn.visible = (_page == root_page) and (not _settings_only)
	_credits_btn.disabled = _busy
	var use_two_col_settings: bool = _page == "settings" and settings != null and settings.keys().size() > 10
	var wide_page: bool = _page == "settings" or _page == "new_game"
	_scroll.custom_minimum_size.x = (
		900.0 if use_two_col_settings else (620.0 if _page == "credits" else (550.0 if wide_page else 480.0))
	)
	_scroll.scroll_vertical = 0
	_reset_scroll_pending = true
	var hdr_sym: String = "win_character"
	match _page:
		"title":
			_title.text = _t("ui.menu.title.heading")
			hdr_sym = "win_dao_do"
			_build_title()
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
			hdr_sym = "badge_star_dao"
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
			hdr_sym = "badge_star_dao"
			_build_settings()
		"credits":
			_title.text = _t("ui.menu.credits")
			hdr_sym = "sym_scroll"
			_build_credits()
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
		_UI.sync_scroll_fade(_scroll)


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


func _build_title() -> void:
	var sub := _UI.lbl(_box, _t("ui.menu.title.subtitle"), 13, Illustrated.GILT, false, &"RowLabel", "TitleSubtitle")
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if _title_has_latest_save:
		var latest_slot: String = str(_title_latest_summary.get("slot", ""))
		var latest_name: String = str(_title_latest_summary.get("name", latest_slot)).strip_edges()
		var latest_date: String = format_save_row_date(_title_latest_summary)
		var latest_realm: String = format_save_row_realm(_title_latest_summary)
		var meta_parts: PackedStringArray = PackedStringArray()
		if latest_name != "":
			meta_parts.append(latest_name)
		if latest_realm != "":
			meta_parts.append(latest_realm)
		if latest_date != "":
			meta_parts.append(latest_date)
		var latest_desc: String = " · ".join(meta_parts)
		var cont_btn := _button(
			_t("ui.menu.title.continue_latest"),
			_box,
			func(): continue_latest_requested.emit(latest_slot),
			latest_date
		)
		cont_btn.name = "TitleContinue"
		cont_btn.theme_type_variation = &"CommitButton"
		_set_btn_icon(cont_btn, "sym_check_ok", 16, 6)
		TooltipLayer.set_tip(
			cont_btn,
			{
				"title": _t("ui.menu.title.continue_latest"),
				"summary": _t("ui.menu.title.continue_latest_tip", {"p0": latest_desc})
			}
		)
	var new_btn := _button(_t("ui.menu.title.new_life"), _box, show_page.bind("new_game"))
	new_btn.name = "TitleNewLife"
	if not _title_has_latest_save:
		new_btn.theme_type_variation = &"CommitButton"
	_set_btn_icon(new_btn, "sym_breakthrough", 16, 6)
	TooltipLayer.set_tip(
		new_btn,
		{
			"title": _t("ui.menu.title.new_life"),
			"summary": _t("ui.menu.start_a_fresh_playthrough_in_one_life_nhat_s")
		}
	)
	var load_btn := _button(_t("ui.menu.load_game"), _box, show_page.bind("load"))
	load_btn.name = "TitleLoad"
	_set_btn_icon(load_btn, "sym_scroll", 16, 6)
	load_btn.disabled = _busy or saves.is_empty()
	if saves.is_empty():
		TooltipLayer.set_tip(load_btn, _t("ui.menu.title.no_saves_tip"))
	var codex_btn := _button(_t("ui.menu.title.codex"), _box, func(): codex_requested.emit())
	codex_btn.name = "TitleCodex"
	WindowUiHelpers.set_ui_audio_silent(codex_btn)
	_set_btn_icon(codex_btn, "win_codex", 16, 6)
	TooltipLayer.set_tip(
		codex_btn, {"title": _t("ui.menu.title.codex"), "summary": _t("ui.menu.title.codex_tip")}
	)
	# Inline Language row on Title screen (1-click locale switch)
	var lang_row := _UI.hbox(_box, 8, "TitleLanguageRow")
	var lang_tex: Texture2D = UiSymbols.tex("win_wiki")
	if lang_tex != null:
		var lang_ic: TextureRect = _UI.tex_rect(
			lang_row, lang_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "TitleLanguageIcon"
		)
		lang_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lang_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lang_lbl := _UI.lbl(lang_row, _t("ui.menu.title.language"), 0, null, false, &"RowLabel", "TitleLanguageLabel", true)
	lang_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var lang_opt := OptionButton.new()
	lang_opt.name = "TitleLanguageOption"
	lang_opt.get_popup().max_size = Vector2i(360, 320)
	var loc_inst: Loc = _loc()
	var lang_opts: Array = Array(loc_inst.enabled_locales(false)) if loc_inst != null else ["en", "vi"]
	var cur_loc: String = loc_inst.active_locale() if loc_inst != null else "en"
	var sel_i: int = 0
	for i in lang_opts.size():
		var code: String = str(lang_opts[i])
		lang_opt.add_item(_locale_native_label(code), i)
		if code == cur_loc:
			sel_i = i
	if lang_opt.item_count > 0:
		lang_opt.select(sel_i)
	_UI.ctl(lang_opt, {"sfv": Control.SIZE_SHRINK_CENTER, "a11y": _t("ui.menu.title.language")})
	lang_opt.disabled = _busy
	lang_opt.item_selected.connect(
		func(i: int):
			var chosen_code: String = str(lang_opts[i])
			if settings != null:
				settings.set_value("locale", chosen_code)
			elif _loc() != null:
				_loc().set_locale(chosen_code)
				refresh_locale()
	)
	lang_row.add_child(lang_opt)
	var set_btn := _button(_t("ui.menu.settings"), _box, show_page.bind("settings"))
	set_btn.name = "TitleSettings"
	_set_btn_icon(set_btn, "badge_star_dao", 16, 6)
	var quit_btn := _button(_t("ui.menu.quit_to_desktop_2"), _box, func(): quit_requested.emit(false))
	quit_btn.name = "TitleQuit"
	_set_btn_icon(quit_btn, "sym_cross_no", 16, 6)


func _build_menu() -> void:
	var is_ended_now: bool = read_only_ended or playthrough_status == KarmicRules.STATUS_ENDED
	if is_ended_now:
		var note := _line(_t("ui.map.this_life_has_ended_viewing_chronicle_and_wo"))
		note.name = "EndedReadOnlyNote"
		note.theme_type_variation = &"RowLabel"
		var kw_title: String = _t_fallback("ui.succession.keep_watching_world", "Keep Watching World")
		var kw_btn := _button(kw_title, _box, func(): keep_watching_world_requested.emit())
		kw_btn.name = "KeepWatchingWorld"
		var eye_tex: Texture2D = (
			Illustrated.tex(OBSERVER_EMBLEM_ICON_PATH)
			if ResourceLoader.exists(OBSERVER_EMBLEM_ICON_PATH)
			else UiSymbols.tex("win_places")
		)
		if eye_tex != null:
			kw_btn.icon = eye_tex
			kw_btn.add_theme_constant_override(&"icon_max_width", 16)
			kw_btn.add_theme_constant_override(&"h_separation", 6)
		var kw_sb := _UI.sb(Color("#362015"), Illustrated.BRASS, 2, 4, 10.0, 5.0)
		var kw_hov := _UI.sb(Color("#472B1C"), Color("#F6DC8A"), 2, 4, 10.0, 5.0)
		kw_btn.add_theme_stylebox_override(&"normal", kw_sb)
		kw_btn.add_theme_stylebox_override(&"hover", kw_hov)
		kw_btn.add_theme_stylebox_override(&"focus", kw_hov)
		kw_btn.add_theme_stylebox_override(&"pressed", _UI.sb(Color("#29170F"), Illustrated.BRASS, 2, 4, 10.0, 5.0))
		for fk in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
			kw_btn.add_theme_color_override(fk, Illustrated.BONE)
		TooltipLayer.set_tip(
			kw_btn,
			{
				"title": kw_title,
				"summary": _t_fallback(
					"ui.menu.keep_watching_world_tip",
					"Transition this ended world into Post-Death Observer Mode to watch the continent unfold without a mortal vessel."
				),
			}
		)
	var res_btn := _button(_t("ui.menu.resume"), _box, close_menu, "Esc")
	res_btn.name = "Resume"
	WindowUiHelpers.set_ui_audio_silent(res_btn)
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
	if detach_visible:
		_build_detach_menu_section(_box)
	var set_btn := _button(_t("ui.menu.settings"), _box, show_page.bind("settings"))
	set_btn.name = "Settings"
	_set_btn_icon(set_btn, "badge_star_dao", 16, 6)
	var wiki_btn := _button(_t("ui.map.wiki"), _box, func(): wiki_requested.emit(), "F1")
	wiki_btn.name = "Wiki"
	WindowUiHelpers.set_ui_audio_silent(wiki_btn)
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


static func _style_active_toggle_btn(b: Button) -> void:
	if b == null:
		return
	var sb_norm := _UI.sb(Color("#3B2416"), Illustrated.BRASS, 2, 4, 10.0, 5.0)
	var sb_hov := _UI.sb(Color("#4A2E1D"), Color("#F6DC8A"), 2, 4, 10.0, 5.0)
	var sb_press := _UI.sb(Color("#2D1B10"), Illustrated.BRASS, 2, 4, 10.0, 5.0)
	b.add_theme_stylebox_override(&"normal", sb_norm)
	b.add_theme_stylebox_override(&"hover", sb_hov)
	b.add_theme_stylebox_override(&"focus", sb_hov)
	b.add_theme_stylebox_override(&"pressed", sb_press)
	for fk in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
		b.add_theme_color_override(fk, Illustrated.BONE)


func _build_new_game() -> void:
	var compact_ng: bool = _layout_h <= COMPACT_HEIGHT
	var obs_sel: bool = _new_start_mode == "observer"
	var mortal_lbl: String = _t_fallback("ui.menu.mortal_play", "Mortal Play")
	var mortal_desc: String = _t_fallback(
		"ui.menu.mortal_play_desc",
		"Begin a mortal cultivation life with a playable vessel, origins, karma, and codex progression."
	)
	var obs_lbl: String = _t_fallback("ui.menu.observer_start_mode", "Observer (Thiên Đạo)")
	var obs_desc: String = _t_fallback(
		"ui.menu.observer_start_mode_desc",
		"Watch the continent unfold from Year 1200 Spring with full visibility and no mortal vessel. Profile Codex and Fated Achievements do not record while observing. Enabling God Mode or Possession later permanently marks the save as Sandbox."
	)
	# Play Style selector cleanly separated ABOVE Playthrough mode & Birth mode (cinnabar reserved strictly for Commit CTA).
	_UI.lbl(_box, _t_fallback("ui.menu.play_style", "Play Style"), 0, null, false, &"RowLabel", "PlayStyleLabel")
	var ps_row := _UI.hbox(_box, 6, "PlayStyleRow")
	var mortal_btn := _button(
		mortal_lbl,
		ps_row,
		func():
			_new_start_mode = "mortal"
			_build()
	)
	mortal_btn.name = "NewStartMode_mortal"
	mortal_btn.toggle_mode = true
	mortal_btn.set_pressed_no_signal(not obs_sel)
	mortal_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mortal_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if compact_ng:
		mortal_btn.custom_minimum_size.y = 32.0
	if not obs_sel:
		_style_active_toggle_btn(mortal_btn)
		_set_btn_icon(mortal_btn, "badge_verdict_yes", 16, 6)
	TooltipLayer.set_tip(mortal_btn, {"title": mortal_lbl, "summary": mortal_desc})
	var obs_btn := _button(
		obs_lbl,
		ps_row,
		func():
			_new_start_mode = "observer"
			_build()
	)
	obs_btn.name = "NewStartMode_observer"
	obs_btn.toggle_mode = true
	obs_btn.set_pressed_no_signal(obs_sel)
	obs_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	obs_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if compact_ng:
		obs_btn.custom_minimum_size.y = 32.0
	if obs_sel:
		_style_active_toggle_btn(obs_btn)
		_set_btn_icon(obs_btn, "badge_verdict_yes", 16, 6)
	TooltipLayer.set_tip(obs_btn, {"title": obs_lbl, "summary": obs_desc})
	if obs_sel:
		if _box is VBoxContainer:
			(_box as VBoxContainer).add_theme_constant_override("separation", 4 if compact_ng else 6)
		var obs_card := _UI.panel(
			_box,
			Illustrated.box(Illustrated.PAPER, Illustrated.BRASS, 2, 5.0 if compact_ng else 7.0, 3),
			"ObserverStartCard",
			true
		)
		var obs_row := _UI.hbox(obs_card, 8 if compact_ng else 10, "ObserverStartRow", true)
		var med_px: float = 32.0 if compact_ng else 36.0
		var obs_med := _UI.panel(
			obs_row, _UI.sb(HEADER_PLAQUE_BG, Illustrated.BRASS, 1, 16 if compact_ng else 18, 3.0, 3.0), "ObserverStartEmblem"
		)
		obs_med.custom_minimum_size = Vector2(med_px, med_px)
		obs_med.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		obs_med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		obs_med.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var obs_tex: Texture2D = (
			Illustrated.tex(OBSERVER_EMBLEM_ICON_PATH)
			if ResourceLoader.exists(OBSERVER_EMBLEM_ICON_PATH)
			else UiSymbols.tex("win_places")
		)
		if obs_tex != null:
			var ic_px: float = 20.0 if compact_ng else 22.0
			var oic: TextureRect = _UI.tex_rect(
				obs_med, obs_tex, Vector2(ic_px, ic_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			)
			oic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			oic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			oic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var obs_col := _UI.vbox(obs_row, 2 if compact_ng else 3, "ObserverStartCol", true)
		_UI.wlbl(obs_col, obs_lbl, 13 if compact_ng else 14, Illustrated.GILT, &"HeadingLabel", "ObserverStartHeading", true)
		_UI.wlbl(obs_col, obs_desc, 12 if compact_ng else 13, Illustrated.INK, &"", "ObserverStartDesc", true)
		var obs_preset_wrap := _UI.vbox(_box, 2 if compact_ng else 3, "ObserverStorytellerBlock", true)
		var obs_preset_row := _UI.hbox(obs_preset_wrap, 8, "ObserverStorytellerRow", true)
		var st_lbl_txt: String = _t_fallback("ui.menu.storyteller_preset", "Storyteller Preset")
		var st_lbl := _UI.lbl(
			obs_preset_row, st_lbl_txt, 12 if compact_ng else 13, Illustrated.GILT, false, &"RowLabel", "ObserverStorytellerLabel"
		)
		st_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var st_opt := OptionButton.new()
		st_opt.name = "ObserverStorytellerPreset"
		st_opt.focus_mode = Control.FOCUS_ALL
		st_opt.fit_to_longest_item = false
		st_opt.clip_text = true
		st_opt.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		st_opt.custom_minimum_size = Vector2(180.0, 28.0 if compact_ng else 32.0)
		st_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		st_opt.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		st_opt.add_theme_font_size_override(&"font_size", 12 if compact_ng else 13)
		st_opt.get_popup().max_size = Vector2i(360, 240)
		st_opt.disabled = _busy
		st_opt.accessibility_name = st_lbl_txt
		_UI.style_wood_btn(st_opt, false)
		var st_sel_idx: int = 0
		for pi in OBSERVER_STORYTELLER_PRESETS.size():
			var pid_s: String = OBSERVER_STORYTELLER_PRESETS[pi]
			st_opt.add_item(_storyteller_preset_label(pid_s), pi)
			st_opt.set_item_metadata(pi, pid_s)
			if pid_s == _new_storyteller_preset:
				st_sel_idx = pi
		st_opt.select(st_sel_idx)
		var st_desc_lbl := _UI.wlbl(
			obs_preset_wrap,
			_storyteller_preset_desc(_new_storyteller_preset),
			11 if compact_ng else 12,
			Illustrated.INK,
			&"",
			"ObserverStorytellerDesc",
			true
		)
		TooltipLayer.set_tip(
			st_opt,
			{
				"title": st_lbl_txt,
				"summary": _t_fallback(
					"ui.menu.storyteller_preset_tip",
					"Choose initial continent simulation pace and crisis rules applied at Year 1200 startup."
				),
			}
		)
		obs_preset_row.add_child(st_opt)
		preload("res://src/ui/widgets/observer_preset_cards.gd").wire_storyteller_preset_ui(obs_preset_wrap, st_opt, st_desc_lbl, _new_storyteller_preset, _busy, compact_ng, _loc(), func(p: String) -> String: return _storyteller_preset_desc(p), func(p: String) -> void:
			if p in OBSERVER_STORYTELLER_PRESETS: _new_storyteller_preset = p
		)
		var obs_seed_row := _UI.hbox(_box, 6, "ObserverSeedRow")
		var obs_sd := LineEdit.new()
		obs_sd.name = "NewSeed"
		obs_sd.text = _new_seed
		obs_sd.placeholder_text = _t("ui.menu.world_seed_optional")
		_UI.ctl(obs_sd, {"sfh": Control.SIZE_EXPAND_FILL, "min": Vector2(180, 0), "a11y": _t("ui.menu.world_seed")})
		obs_sd.editable = not _busy
		obs_sd.text_changed.connect(func(t: String): _new_seed = t)
		obs_seed_row.add_child(obs_sd)
		var obs_act_row := _UI.hbox(_box, 8)
		var obs_start_b := _button(
			_t_fallback("ui.menu.start_observer_world", "Begin Observing World"), obs_act_row, _emit_new_game
		)
		obs_start_b.name = "StartNewGame"
		obs_start_b.theme_type_variation = &"CommitButton"
		if compact_ng:
			obs_start_b.custom_minimum_size.y = 34.0
		TooltipLayer.set_tip(obs_start_b, {"title": obs_lbl, "summary": obs_desc})
		if not _back.visible:
			_button(_t("ui.menu.back"), obs_act_row, show_page.bind("title" if _title_mode else "menu")).name = "BackNewGame"
		return
	_UI.wlbl(_box, _t("ui.menu.playthrough_mode_fixed_for_the_entire_playth"), 0, null, &"RowLabel", "", true)
	var modes := [
		{
			"id": KarmicRules.MODE_CONTINUE,
			"label": _t("ui.menu.continue_luan_hoi_ke_thua") + " · " + _t("ui.menu.recommended_badge"),
			"desc": _t("ui.menu.on_death_continue_in_the_same_world_as_an_he")
		},
		{
			"id": KarmicRules.MODE_ONE_LIFE,
			"label": _t("ui.codex.one_life_nhat_sinh") + " · " + _t("ui.menu.ironman_badge"),
			"desc": _t("ui.menu.first_death_ends_the_playthrough_eligible_fo")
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
		mb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if sel:
			_style_active_toggle_btn(mb)
		if compact_ng:
			mb.custom_minimum_size.y = 32.0
		var mtip: String = str(md.desc)
		if mid == KarmicRules.MODE_ONE_LIFE:
			mtip += "\n" + _t("ui.menu.one_life_save_rules")
		_UI.ctl(
			mb,
			{"a11y": "%s: %s" % [str(md.label), mtip], "tip": {"title": str(md.label), "summary": mtip}}
		)
		if mid == KarmicRules.MODE_ONE_LIFE:
			# FP-76 / TR-14: the One Life save rules stay readable without hovering (F5 vs F9, post-death reloads).
			var rules_l := _UI.wlbl(
				_box, _t("ui.menu.one_life_save_rules"), 12, Color(Illustrated.INK, 0.80), &"", "OneLifeSaveRules", true
			)
			rules_l.custom_minimum_size = Vector2(400, 0)
	_UI.lbl(_box, _t("ui.menu.birth_mode"), 0, null, false, &"RowLabel")
	var bm_row := _UI.hbox(_box, 6)
	for bm_pair in [
		["thien_dinh", _t("ui.achievements.eligibility.fated")], ["tu_dinh", _t("ui.menu.self_made_tu_inh")]
	]:
		var bmid: String = str(bm_pair[0])
		var bsel: bool = _new_start_mode == "mortal" and _new_birth_mode == bmid
		var bmb := _button(
			"%s%s" % ["✓ " if bsel else "", str(bm_pair[1])],
			bm_row,
			func():
				_new_start_mode = "mortal"
				_new_birth_mode = bmid
				_build()
		)
		bmb.name = "NewBirth_" + bmid
		bmb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bmb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		if bsel:
			_style_active_toggle_btn(bmb)
		if compact_ng:
			bmb.custom_minimum_size.y = 32.0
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
			_t("ui.menu.tribulation_on_2step"),
			Loc.en_inline_realms(_t("ui.menu.tribulation_on_2step_desc"), _loc())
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
		tkb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
		var ocard := _UI.panel(
			_box,
			Illustrated.box(
				Illustrated.PAPER if osel else Illustrated.PAPER_TILE,
				Illustrated.CINNABAR if osel else Illustrated.BRASS_DIM,
				2 if osel else 1,
				5.0,
				3
			),
			"NewOriginCard_" + oid,
			true
		)
		var orow := _UI.hbox(ocard, 8, "", true)
		orow.add_child(_make_origin_medallion(str(o.get("icon", "sym_karma")), osel))
		var ocol := _UI.vbox(orow, 2, "", true)
		var ob := _UI.btn(
			ocol,
			"%s%s — %s" % ["✓ " if osel else "", str(o.name), _t_dyn(str(o.desc))],
			func():
				_new_origin = oid
				_build(),
			"NewOrigin_" + oid,
			&"CommitButton" if osel else &"",
			Vector2(0, 32),
			{"title": str(o.name), "summary": _t_dyn(str(o.desc))},
			_busy
		)
		ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ob.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# FP-04: a short playstyle tag per origin ("Hardest · Rogue underdog"); starting power is untouched.
		var tkey: String = str(o.get("tag_key", ""))
		if tkey != "":
			var tag_l := _UI.wlbl(
				ocol,
				_t(tkey),
				12,
				RosewoodTheme.semantic_bad_paper() if oid == "tan_tu" else Illustrated.SEPIA,
				&"RowLabel",
				"NewOriginTag_" + oid,
				true
			)
			tag_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var pkey: String = str(o.get("perks_key", ""))
		if pkey != "":
			var pr: RichTextLabel = _UI.rtxt(
				ocol, UiSymbols.auto_decorate_line(_t(pkey), 12, true), 12, Color(Illustrated.INK, 0.85), true, "", true
			)
			pr.theme_type_variation = &"PaperRichText"
	if _new_birth_mode == "tu_dinh":
		_build_custom_birth_panel(_box)
	var meta_row := _UI.hbox(_box, 6)
	var nm := LineEdit.new()
	nm.name = "NewName"
	nm.text = _new_name
	nm.placeholder_text = _t("ui.menu.character_name")
	_UI.ctl(nm, {"sfh": Control.SIZE_EXPAND_FILL, "a11y": _t("ui.menu.character_name")})
	nm.editable = not _busy
	nm.text_changed.connect(func(t: String): _new_name = t)
	meta_row.add_child(nm)
	for g_pair in [["male", _t("ui.succession.male")], ["female", _t("ui.succession.female")]]:
		var gid: String = str(g_pair[0])
		var gsel: bool = _new_gender == gid
		var gb := _UI.btn(
			meta_row,
			("%s%s" % ["✓ " if gsel else "", str(g_pair[1])]),
			func(): set_gender(gid),
			"NewGender_" + gid,
			&"CommitButton" if gsel else &"TextButton",
			Vector2(66, 32),
			{"title": _t("ui.menu.gender_label"), "summary": str(g_pair[1])},
			_busy
		)
		gb.accessibility_name = _t("ui.succession.gender", {"p0": str(g_pair[1])})
	var sd := LineEdit.new()
	sd.name = "NewSeed"
	sd.text = _new_seed
	sd.placeholder_text = _t("ui.menu.world_seed_optional")
	_UI.ctl(sd, {"min": Vector2(130, 0), "a11y": _t("ui.menu.world_seed")})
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
	if not _back.visible:
		_button(_t("ui.menu.back"), act_row, show_page.bind("title" if _title_mode else "menu")).name = "BackNewGame"


func _make_origin_medallion(sym_id: String, active: bool) -> PanelContainer:
	var bg: Color = Color("#341B12") if active else Color("#24150E")
	var edge: Color = Color("#E6C068") if active else Illustrated.BRASS
	var p := _UI.panel(
		null,
		_UI.sb(bg, edge, 2, 18, 4.0, 4.0, 2 if active else 1, Color(0.08, 0.04, 0.02, 0.35)),
		"OriginEmblem"
	)
	p.custom_minimum_size = Vector2(36, 36)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		t = UiSymbols.tex("sym_karma")
	if t != null:
		var ic: TextureRect = _UI.tex_rect(p, t, Vector2(22, 22), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _build_custom_birth_panel(parent: Control) -> void:
	var wrap := _UI.panel(
		parent,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 8.0, 3),
		"CustomBirthPanel",
		true
	)
	var col := _UI.vbox(wrap, 6, "CustomBirthCol", true)
	_UI.lbl(col, _t("ui.menu.custom.header"), 14, Illustrated.GILT, false, &"HeadingLabel", "CustomBirthTitle")
	_UI.lbl(col, _t("ui.menu.custom.thien_phu"), 12, null, false, &"RowLabel")
	var stat_grid := _UI.vbox(col, 3, "CustomStatsBox")
	for sid in CUSTOM_THIEN_PHU_IDS:
		var cur_v: int = clampi(int(_custom_thien_phu.get(sid, CUSTOM_STAT_DEFAULT)), 1, 100)
		var sr := _UI.hbox(stat_grid, 4, "CustomStatRow_" + sid)
		var stex: Texture2D = UiSymbols.tex("tp_" + sid)
		if stex != null:
			var sic: TextureRect = _UI.tex_rect(sr, stex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
			sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var slbl := _UI.lbl(sr, _t("ui.menu.custom.stat." + sid), 13, null, false, &"", "", true)
		slbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for step_pair in [[-5, "−5", "M5"], [-1, "−", "M1"]]:
			var delta_m: int = int(step_pair[0])
			var bm := _UI.btn(
				sr,
				str(step_pair[1]),
				func(): set_custom_stat(sid, cur_v + delta_m),
				"CustomStat_%s_%s" % [sid, str(step_pair[2])],
				&"",
				Vector2(30, 24),
				null,
				_busy or cur_v <= 1,
				12
			)
			bm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var val_l := _UI.lbl(sr, str(cur_v), 13, Illustrated.INK, false, &"HeadingLabel", "CustomStatVal_" + sid)
		_UI.ctl(val_l, {"min": Vector2(30, 0), "halign": HORIZONTAL_ALIGNMENT_CENTER, "sfv": Control.SIZE_SHRINK_CENTER})
		for step_pair in [[1, "+", "P1"], [5, "+5", "P5"]]:
			var delta_p: int = int(step_pair[0])
			var bp := _UI.btn(
				sr,
				str(step_pair[1]),
				func(): set_custom_stat(sid, cur_v + delta_p),
				"CustomStat_%s_%s" % [sid, str(step_pair[2])],
				&"",
				Vector2(30, 24),
				null,
				_busy or cur_v >= 100,
				12
			)
			bp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.lbl(col, _t("ui.menu.custom.linh_can"), 12, null, false, &"RowLabel")
	var elem_box := _UI.vbox(col, 3, "CustomElementsBox")
	for eid in CUSTOM_ELEMENT_IDS:
		var has_e: bool = _custom_purities.has(eid)
		var pur: int = clampi(int(_custom_purities.get(eid, CUSTOM_PURITY_DEFAULT)), 10, 100)
		var er := _UI.hbox(elem_box, 4, "CustomElemRow_" + eid)
		var is_last_elem: bool = has_e and _custom_purities.size() <= 1
		var ebtn := _UI.btn(
			er,
			("%s%s" % ["✓ " if has_e else "", _t("ui.menu.custom.elem." + eid)]),
			func(): set_custom_element(eid, not has_e),
			"CustomElemToggle_" + eid,
			&"CommitButton" if has_e else &"",
			Vector2(130, 26),
			_t("ui.menu.custom.min_one_elem_tip") if is_last_elem else null,
			_busy or is_last_elem,
			12
		)
		_set_btn_icon(ebtn, "elem_" + eid, 15, 4)
		ebtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ebtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if has_e:
			for step_pair in [[-10, "−10", "M10"], [-1, "−", "M1"]]:
				var dp: int = int(step_pair[0])
				_UI.btn(
					er,
					str(step_pair[1]),
					func(): set_custom_element(eid, true, pur + dp),
					"CustomElem_%s_%s" % [eid, str(step_pair[2])],
					&"",
					Vector2(32, 24),
					null,
					_busy or pur <= 10,
					12
				)
			var pl := _UI.lbl(er, str(pur), 13, Illustrated.INK, false, &"HeadingLabel", "CustomElemVal_" + eid)
			_UI.ctl(pl, {"min": Vector2(30, 0), "halign": HORIZONTAL_ALIGNMENT_CENTER, "sfv": Control.SIZE_SHRINK_CENTER})
			for step_pair in [[1, "+", "P1"], [10, "+10", "P10"]]:
				var up: int = int(step_pair[0])
				_UI.btn(
					er,
					str(step_pair[1]),
					func(): set_custom_element(eid, true, pur + up),
					"CustomElem_%s_%s" % [eid, str(step_pair[2])],
					&"",
					Vector2(32, 24),
					null,
					_busy or pur >= 100,
					12
				)
	_UI.lbl(col, _t("ui.menu.custom.variants"), 12, null, false, &"RowLabel")
	var vflow := _UI.hflow(col, 5, 4, "CustomVariantsFlow")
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
			("%s%s" % ["✓ " if picked else "", _t("ui.menu.custom.var." + vid)]),
			func(): set_custom_variant(vid, not picked),
			"CustomVariant_" + vid,
			&"CommitButton" if picked else &"",
			Vector2(0, 26),
			{"title": _t("ui.menu.custom.var." + vid), "summary": vtip_summary},
			_busy or not qual,
			12
		)
		_set_btn_icon(vb, "elem_" + vid, 15, 4)


func _build_detach_menu_section(parent: Control) -> void:
	var detach_title: String = (
		_t_fallback("ui.menu.detach_to_observer", "Detach to Observer View")
		if detach_is_sandbox
		else _t_fallback("ui.menu.ascend_to_observer", "Ascend to Observer View")
	)
	if _armed == "detach_replace":
		var rep_panel := _UI.panel(
			parent,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 8.0, 3),
			"DetachReplacePanel",
			true
		)
		var rcol := _UI.vbox(rep_panel, 6, "DetachReplaceCol", true)
		var hdr := _UI.lbl(
			rcol,
			_t_fallback(
				"ui.menu.detach_watchlist_full_title",
				"Watchlist Full ({count}/{cap}) — Choose a Cultivator to Replace",
				{"count": detach_watchlist_npcs.size(), "cap": detach_watchlist_cap}
			),
			14,
			Illustrated.GILT,
			false,
			&"HeadingLabel",
			"DetachReplaceTitle"
		)
		hdr.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
		_UI.wlbl(
			rcol,
			_t_fallback(
				"ui.menu.detach_watchlist_full_desc",
				"Detaching pins your current cultivator to the Watchlist. Choose one watched cultivator to unpin, or cancel with no changes."
			),
			12,
			Illustrated.INK,
			&"",
			"DetachReplaceDesc",
			true
		)
		var list_box := _UI.vbox(rcol, 3, "DetachReplaceList")
		for raw_entry in detach_watchlist_npcs:
			var pid: String = ""
			var pname: String = ""
			var prealm: String = ""
			if raw_entry is Dictionary:
				var ed: Dictionary = raw_entry as Dictionary
				pid = str(ed.get("id", ed.get("pid", ""))).strip_edges()
				pname = str(ed.get("name", pid)).strip_edges()
				prealm = Loc.en_realm(str(ed.get("realm_label", "")).strip_edges(), _loc())
			else:
				pid = str(raw_entry).strip_edges()
				pname = pid
			if pid == "":
				continue
			var row_lbl: String = ("%s · %s" % [pname, prealm]) if prealm != "" else pname
			var pick_b := _button(
				row_lbl,
				list_box,
				func():
					_pending_detach_replace_pid = pid
					_armed = "detach_confirm"
					_build()
			)
			pick_b.name = "ReplaceWatch_" + _safe_node_suffix(pid)
			pick_b.custom_minimum_size.y = 30.0
		var rep_cancel := _button(_t("ui.dao_do.cancel"), rcol, _disarm)
		rep_cancel.name = "CancelDetachReplace"
		_focus_now.bind(rep_cancel).call_deferred()
		return
	if _armed == "detach_confirm":
		var conf_panel := _UI.panel(
			parent,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.CINNABAR, 2, 8.0, 3),
			"DetachConfirmPanel",
			true
		)
		var ccol := _UI.vbox(conf_panel, 6, "DetachConfirmCol", true)
		var chdr := _UI.lbl(ccol, detach_title, 14, Illustrated.CINNABAR, false, &"HeadingLabel", "DetachConfirmTitle")
		chdr.accessibility_live = AccessibilityServer.LIVE_ASSERTIVE
		var who_txt: String = (
			_t_fallback(
				"ui.menu.detach_confirm_subject",
				"You are about to detach from {subject}.",
				{"subject": detach_subject_label}
			)
			if detach_subject_label != ""
			else _t_fallback(
				"ui.menu.detach_confirm_generic", "You are about to detach from your current cultivator."
			)
		)
		var body_txt: String = (
			_t_fallback(
				"ui.menu.detach_confirm_sandbox_body",
				"Your cultivator continues living autonomously, is pinned to your Watchlist, and keeps their full life history."
			)
			if detach_is_sandbox
			else _t_fallback(
				"ui.menu.detach_confirm_mortal_body",
				"Your cultivator continues living autonomously and is pinned to your Watchlist. Mid-run detach forfeits abandoned life Karma and its Lives ledger entry, disables Fated Achievements and Codex writes while observing, and returning to any mortal vessel requires Possession (Sandbox Mode)."
			)
		)
		_UI.wlbl(ccol, who_txt + "\n" + body_txt, 12, Illustrated.INK, &"", "DetachConfirmDesc", true)
		var crow := _UI.hbox(ccol, 8, "DetachConfirmActions")
		var cancel_b := _button(
			_t_fallback("ui.menu.keep_playing_mortal", "Keep Playing Mortal"), crow, _disarm
		)
		cancel_b.name = "CancelDetach"
		var ok_b := _button(
			detach_title,
			crow,
			func():
				var rep: String = _pending_detach_replace_pid
				_armed = ""
				_pending_detach_replace_pid = ""
				detach_to_observer_requested.emit(rep)
		)
		ok_b.name = "ConfirmDetach"
		var cin_sb := _UI.sb(DETACH_COMMIT_BG, Illustrated.BRASS, 2, 3, 10.0, 5.0)
		var cin_hov := _UI.sb(DETACH_COMMIT_BG.lightened(0.12), Color("#F6DC8A"), 2, 3, 10.0, 5.0)
		ok_b.add_theme_stylebox_override(&"normal", cin_sb)
		ok_b.add_theme_stylebox_override(&"hover", cin_hov)
		ok_b.add_theme_stylebox_override(&"focus", cin_hov)
		ok_b.add_theme_stylebox_override(&"pressed", _UI.sb(DETACH_COMMIT_BG.darkened(0.15), Illustrated.BRASS, 2, 3, 10.0, 5.0))
		for fk in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color"]:
			ok_b.add_theme_color_override(fk, DETACH_COMMIT_FG)
		_focus_now.bind(cancel_b).call_deferred()
		return
	var detach_btn := _button(detach_title, parent, _on_detach_button_pressed)
	detach_btn.name = "AscendToObserver"
	if detach_blocked_reason != "":
		detach_btn.disabled = true
		var lock_tex: Texture2D = (
			Illustrated.tex(LOCK_BRASS_ICON_PATH)
			if ResourceLoader.exists(LOCK_BRASS_ICON_PATH)
			else UiSymbols.tex("status_lock")
		)
		if lock_tex != null:
			detach_btn.icon = lock_tex
			detach_btn.add_theme_constant_override(&"icon_max_width", 16)
			detach_btn.add_theme_constant_override(&"h_separation", 6)
		TooltipLayer.set_tip(
			detach_btn,
			{
				"title": detach_title,
				"summary": _t_fallback("err.observer.detach_blocked", detach_blocked_reason),
			}
		)
	else:
		var eye_tex: Texture2D = (
			Illustrated.tex(OBSERVER_EMBLEM_ICON_PATH)
			if ResourceLoader.exists(OBSERVER_EMBLEM_ICON_PATH)
			else UiSymbols.tex("win_places")
		)
		if eye_tex != null:
			detach_btn.icon = eye_tex
			detach_btn.add_theme_constant_override(&"icon_max_width", 16)
			detach_btn.add_theme_constant_override(&"h_separation", 6)
		TooltipLayer.set_tip(
			detach_btn,
			{
				"title": detach_title,
				"summary": _t_fallback(
					"ui.menu.ascend_to_observer_tip",
					"Leave your current mortal vessel to watch the world unfold autonomously."
				),
			}
		)


func _on_detach_button_pressed() -> void:
	if _busy or detach_blocked_reason != "":
		return
	_pending_detach_replace_pid = ""
	var vessel_already_watched: bool = false
	if detach_player_id != "":
		for raw_entry in detach_watchlist_npcs:
			var eid: String = (
				str(
					(raw_entry as Dictionary).get(
						"id",
						(raw_entry as Dictionary).get("pid", (raw_entry as Dictionary).get("person_id", ""))
					)
				).strip_edges()
				if raw_entry is Dictionary
				else str(raw_entry).strip_edges()
			)
			if eid == detach_player_id:
				vessel_already_watched = true
				break
	if not vessel_already_watched and detach_watchlist_npcs.size() >= detach_watchlist_cap:
		_armed = "detach_replace"
	else:
		_armed = "detach_confirm"
	_build()


func _emit_new_game() -> void:
	if _busy:
		return
	var seed_txt: String = _new_seed.strip_edges()
	if _new_start_mode == "observer":
		var obs_spec := {
			"start_mode": "observer",
			"playthrough_mode": _new_mode,
			"tribulation_enabled": _new_tribulation,
			"storyteller_preset": _new_storyteller_preset,
		}
		if seed_txt.is_valid_int():
			obs_spec["seed"] = int(seed_txt)
		new_game_requested.emit(obs_spec)
		return
	var clean_name: String = _new_name.strip_edges()
	var spec := {
		"start_mode": "mortal",
		"playthrough_mode": _new_mode,
		"birth_mode": _new_birth_mode,
		"tribulation_enabled": _new_tribulation,
		"mode": "custom" if _new_birth_mode == "tu_dinh" else "roll",
		"origin": _new_origin,
		"gender": _new_gender,
		"name": clean_name if clean_name != "" else "Lâm Phong",
		"defer_perk_pick": true,
	}
	if _new_birth_mode == "tu_dinh":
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
		spec["thien_phu"] = tp_out
		spec["purities"] = pur_out
		spec["variants"] = _custom_variants.duplicate()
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
			if str(s.get("playthrough_mode", s.get("mode", ""))) == KarmicRules.MODE_ONE_LIFE:
				# TR-14: warn before a One Life reload (a post-death reload voids One Life prestige).
				var ol_warn := _line(_t("ui.menu.one_life_load_warning"))
				ol_warn.name = "OneLifeLoadWarning"
				ol_warn.add_theme_color_override(&"font_color", RosewoodTheme.semantic_bad_paper())
				TooltipLayer.set_tip(ask, {"title": _t("ui.menu.load"), "summary": _t("ui.menu.one_life_save_rules")})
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
	var is_obs: bool = _is_observer_row(s)
	var realm_idx: int = _save_realm_index(s, realm_s)
	_add_save_emblem(row, realm_idx, is_obs)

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
		var realm_sym: String = "win_places" if is_obs else "cult"
		badge_bits.append(UiSymbols.stat_bb(realm_sym, realm_s, 13, UiSymbols.gilt_hex(true)))
	if time_s != "":
		badge_bits.append(UiSymbols.stat_bb("sym_time", time_s, 13))
	if not badge_bits.is_empty():
		var meta_rt: RichTextLabel = _UI.rtxt(
			col, "   ".join(badge_bits), 13, Color(Illustrated.INK, 0.86), true, "SaveMetaBadges_" + suffix
		)
		meta_rt.theme_type_variation = &"PaperRichText"
	_add_mode_badge(col, s, suffix)
	_add_divine_checkpoint_badge(col, s, suffix)


static func _add_save_emblem(row: HBoxContainer, realm_idx: int, is_observer: bool = false) -> void:
	if realm_idx >= 0 and not is_observer:
		var crest: Control = Illustrated.realm_crest(realm_idx, 36.0, true)
		row.add_child(crest)
		return
	if is_observer:
		var obs_med := _UI.panel(
			row, _UI.sb(HEADER_PLAQUE_BG, Illustrated.BRASS, 1, 18, 4.0, 4.0), "ObserverEmblemMedallion"
		)
		obs_med.custom_minimum_size = Vector2(36, 36)
		obs_med.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		obs_med.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		obs_med.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var obs_tex: Texture2D = (
			Illustrated.tex(OBSERVER_EMBLEM_ICON_PATH)
			if ResourceLoader.exists(OBSERVER_EMBLEM_ICON_PATH)
			else UiSymbols.tex("win_places")
		)
		if obs_tex != null:
			var obs_ic: TextureRect = _UI.tex_rect(
				obs_med, obs_tex, Vector2(22, 22), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "ObserverEmblemIcon"
			)
			obs_ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			obs_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			obs_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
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
	if _is_observer_row(s):
		return -1
	if s.has("realm_index"):
		var raw_idx: int = int(s.get("realm_index", -1))
		if raw_idx < 0:
			return -1
		return clampi(raw_idx, 0, 4)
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
	var status: String = str(s.get("playthrough_status", s.get("status", "")))
	var mode: String = str(s.get("playthrough_mode", s.get("mode", "")))
	var sandbox: bool = bool(s.get("sandbox_mode", false))
	var badge_color: Color = Illustrated.CINNABAR
	if sandbox:
		badge_color = SANDBOX_BADGE_COLOR
	elif status == "observer":
		badge_color = OBSERVER_BADGE_COLOR
	elif mode == KarmicRules.MODE_CONTINUE:
		badge_color = Illustrated.GILT
	var b := _UI.lbl(parent, badge, 0, badge_color, false, &"RowLabel", "ModeBadge_" + slot_suffix)
	var tip_summary: String = ""
	if status == "observer" and sandbox:
		tip_summary = _t_fallback(
			"ui.menu.observer_sandbox_mode_tip",
			"Observer · Sandbox mode: watch the continent unfold and intervene freely. Profile Codex and Fated Achievements are disabled on this save."
		)
	elif status == "observer":
		tip_summary = _t_fallback(
			"ui.menu.observer_mode_tip",
			"Observer mode: watch the continent unfold with full visibility and no mortal vessel. Profile Codex and Fated Achievements do not record while observing."
		)
	elif sandbox:
		tip_summary = _t_fallback(
			"ui.menu.possessed_sandbox_mode_tip",
			"Sandbox mode: this save has used God Mode or Possession. Profile Codex, Karma, and Fated Achievements are disabled on this save."
		)
	elif mode == KarmicRules.MODE_CONTINUE:
		tip_summary = _t("ui.menu.continue_mode_death_opens_succession_in_the")
	else:
		tip_summary = (
			_t("ui.menu.one_life_mode_first_death_ends_the_playthrou") + "\n" + _t("ui.menu.one_life_save_rules")
		)
	TooltipLayer.set_tip(b, {"title": badge, "summary": tip_summary})


static func _is_divine_checkpoint_row(s: Dictionary) -> bool:
	if bool(s.get("divine_checkpoint", false)):
		return true
	return str(s.get("slot", "")).strip_edges().to_lower().begins_with("divine_checkpoint_")


func _add_divine_checkpoint_badge(parent: Control, s: Dictionary, slot_suffix: String) -> void:
	if not _is_divine_checkpoint_row(s):
		return
	var badge_txt: String = _t_fallback("ui.menu.badge_divine_checkpoint", "Divine Checkpoint")
	var row := _UI.hbox(parent, 4, "DivineCheckpointRow_" + slot_suffix, true)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic_tex: Texture2D = UiSymbols.tex("seal_thien_dao")
	if ic_tex != null:
		var ic := _UI.tex_rect(
			row, ic_tex, Vector2(14, 14), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "DivineCheckpointIcon_" + slot_suffix
		)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _UI.lbl(
		row,
		badge_txt,
		11,
		SANDBOX_BADGE_COLOR,
		false,
		&"RowLabel",
		"DivineCheckpointBadge_" + slot_suffix
	)
	TooltipLayer.set_tip(
		lbl,
		{
			"title": badge_txt,
			"summary": _t_fallback(
				"ui.god.checkpoint_saved_toast",
				"Safety checkpoint saved ({slot}).",
				{"slot": str(s.get("slot", ""))}
			),
		}
	)


## Formats a W8 save row's localized date from raw typed {year, season} (or legacy fallback string).
func format_save_row_date(s: Dictionary) -> String:
	if s.has("year") and s.has("season"):
		return _loc().fmt.format_date(int(s["year"]), int(s["season"]), false)
	return preload("res://src/ui/widgets/observer_preset_cards.gd").format_legacy_save_date(str(s.get("date", "")), _loc())


## Formats a W8 save row's localized realm from raw typed {realm_index, stage} (or legacy fallback string).
## Detached Observer saves (`playthrough_status == "observer"` or `realm_index < 0`) display localized
## `ui.menu.observer_view` instead of `"Qi Refining Layer 1"`.
func format_save_row_realm(s: Dictionary) -> String:
	if _is_observer_row(s):
		return _t_fallback("ui.menu.observer_view", "Observer View")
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
	return Loc.en_realm(str(s.get("realm", "")).strip_edges(), _loc())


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
	var parts: PackedStringArray = PackedStringArray()
	var base: String = label_text.replace("\n", ", ")
	if base != "":
		parts.append(base)
	var badge: String = mode_badge(s, _loc())
	if badge != "":
		parts.append(badge)
	if _is_divine_checkpoint_row(s):
		parts.append(_t_fallback("ui.menu.badge_divine_checkpoint", "Divine Checkpoint"))
	return ", ".join(parts)


func _add_settings_section_header(group_id: String, add_top_gap: bool, parent: Control = null) -> void:
	var title_raw: String = str(SETTING_GROUP_HEADERS.get(group_id, ""))
	if title_raw == "":
		return
	var target: Control = parent if parent != null else _box
	var wrap := MarginContainer.new()
	wrap.name = "SettingsSection_" + group_id
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.set_meta(&"has_top_gap", add_top_gap)
	var top_gap: int = COMPACT_SETTINGS_SECTION_TOP if _layout_h <= COMPACT_HEIGHT else WIDE_SETTINGS_SECTION_TOP
	wrap.add_theme_constant_override(&"margin_top", top_gap if add_top_gap else 0)
	wrap.add_theme_constant_override(&"margin_bottom", 3)
	target.add_child(wrap)
	var hdr := _UI.hbox(wrap, 8, "SettingsHeader_" + group_id, true)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_lbl := _UI.lbl(
		hdr, _t_dyn(title_raw).to_upper(), 12, Illustrated.GILT, false, &"RowLabel", "SettingsHeaderLabel_" + group_id
	)
	_UI.ctl(title_lbl, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var rule := _UI.filigree_rule(hdr, 10.0, "SettingsDivider_" + group_id)
	rule.custom_minimum_size.x = 12.0
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _add_setting_row(
	parent: Control, key: String, labels: Dictionary, words: Dictionary, two_col: bool
) -> void:
	var d: Dictionary = settings.def(key)
	var v: Variant = settings.value(key)
	if key == "ui_scale":
		v = _effective_ui_scale_pct(int(float(v)))
	elif key == "locale" and not settings.is_stored("locale") and loc != null:
		v = loc.active_locale()
	var r := _UI.hbox(parent, 8 if two_col else 10, "Setting_" + key)
	var l := _UI.wlbl(r, str(labels.get(key, key)), 13, Illustrated.INK, &"", "", true)
	var lbl_min_x: float = (
		(104.0 if key == "new_player_hints" else 148.0)
		if two_col
		else (120.0 if key == "new_player_hints" else 220.0)
	)
	_UI.ctl(l, {"min": Vector2(lbl_min_x, 0), "sfv": Control.SIZE_SHRINK_CENTER})
	if v is bool:
		var t := CheckButton.new()
		t.add_theme_font_size_override(&"font_size", 13)
		t.custom_minimum_size = Vector2(0, 22)
		t.button_pressed = bool(v)
		t.text = _t("ui.fight.on_4") if bool(v) else _t("ui.menu.off")
		t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		t.accessibility_name = "%s, %s" % [l.text, t.text]
		t.toggled.connect(_on_toggle.bind(key, t, l.text))
		if key == "audio_mute":
			TooltipLayer.set_tip(
				t, {"id": "setting_audio_mute", "title": l.text, "summary": "%s: %s" % [l.text, t.text]}
			)
		elif key == "letter_hotkeys":
			TooltipLayer.set_tip(
				t, {"id": "setting_letter_hotkeys", "title": l.text, "summary": _t("ui.menu.letter_hotkeys_tip")}
			)
		if key == "new_player_hints":
			TooltipLayer.set_tip(
				t,
				{
					"id": "setting_new_player_hints",
					"title": _t("ui.menu.new_player_hints_2"),
					"summary": _t("ui.menu.shows_one_line_contextual_hints_on_first_use")
				}
			)
			var ctrl_grp := _UI.hbox(r, 12, "ResetHintsControlGroup")
			ctrl_grp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var reset_b := _UI.btn(
				ctrl_grp,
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
			ctrl_grp.add_child(t)
		else:
			r.add_child(t)
	elif d.has("options") or key == "locale":
		var o := OptionButton.new()
		o.name = "Option_" + key
		o.add_theme_font_size_override(&"font_size", 13)
		o.custom_minimum_size = Vector2(0, 22)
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
				if key == "fight_speed":
					# FP-07: speed multipliers read cleanly ("0.5x", "1x", "2x", "4x") matching FightScreen's 4 speeds.
					var sp: float = float(opts[i])
					shown = ("%dx" % roundi(sp)) if is_equal_approx(sp, float(roundi(sp))) else ("%.1fx" % sp)
				else:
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
		_UI.ctl(s, {"min": Vector2(130 if two_col else 160, 0), "sfv": Control.SIZE_SHRINK_CENTER})
		var n := _UI.lbl(null, _format_slider_value(float(v), is_pct), 13)
		if is_pct:
			_UI.ctl(n, {"min": Vector2(44, 0), "halign": HORIZONTAL_ALIGNMENT_RIGHT})
		n.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.accessibility_name = "%s, %s" % [l.text, n.text]
		TooltipLayer.set_tip(s, {"id": "setting_" + key, "title": l.text, "summary": "%s: %s" % [l.text, n.text]})
		s.value_changed.connect(_on_slider.bind(key, s, n, l.text, is_pct))
		r.add_child(s)
		r.add_child(n)


func _build_settings() -> void:
	if settings == null:
		_line(_t("ui.menu.settings_are_not_available"))
		return
	if _ground != null and _ground.get_parent() is PanelContainer:
		var ground_sb: StyleBoxFlat = Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 4.0, 2)
		ground_sb.content_margin_bottom = 4.0
		(_ground.get_parent() as PanelContainer).add_theme_stylebox_override("panel", ground_sb)
	if _box != null and _box.get_parent() is PanelContainer:
		var box_sb: StyleBoxFlat = Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 10.0, 2)
		box_sb.content_margin_top = 6.0
		box_sb.content_margin_bottom = 14.0
		(_box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", box_sb)
	if _box is VBoxContainer:
		(_box as VBoxContainer).add_theme_constant_override("separation", 3)
	var labels := {
		"ui_scale": _t("ui.menu.ui_scale"),
		"window_mode": _t("ui.menu.window_mode"),
		"vsync": _t("ui.menu.vsync"),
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
		"fight_speed": _t("ui.settings.fight_speed"),
		"fight_auto_pace": _t_fallback("ui.settings.fight_auto_pace", "Fight auto-pace"),
		"outliner_open": _t("ui.menu.outliner_shown"),
		"spirit_stone_format": _t("ui.menu.spirit_stone_display"),
		"new_player_hints": _t("ui.menu.new_player_hints"),
		"quiet_season_mode": _t("ui.menu.quiet_season_mode"),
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
		"fullscreen": _t("ui.menu.window_mode.fullscreen"),
		"borderless": _t("ui.menu.window_mode.borderless"),
		"windowed": _t("ui.menu.window_mode.windowed"),
		"plain": _t("ui.menu.plain_integers"),
		"graded": _t("ui.barter.graded_100_tiers"),
		"toast": _t("ui.menu.quiet_season_toast"),
		"modal": _t("ui.menu.quiet_season_modal")
	}
	var setting_keys: Array = settings.keys()
	var has_hints_key: bool = setting_keys.has("new_player_hints")
	var use_two_col: bool = setting_keys.size() > 10
	var notif_parent: Control = _box
	var lang_header_added: bool = false
	if use_two_col:
		# Balanced 2-column grouping keeps all 25 Settings rows + section headers + Notification toggle
		# comfortably inside the 756 px 1080p scroll viewport without clipping (MP-20), while compact 720p
		# spacing lands the scroll fold cleanly between sections without slicing a dropdown top edge.
		var col_sep: int = COMPACT_SETTINGS_ROW_SEP if _layout_h <= COMPACT_HEIGHT else WIDE_SETTINGS_ROW_SEP
		var cols := _UI.hbox(_box, 18, "SettingsColumns", true)
		var left_col := _UI.vbox(cols, col_sep, "SettingsColLeft", true)
		var vdiv := ColorRect.new()
		vdiv.name = "SettingsColumnsDivider"
		vdiv.custom_minimum_size = Vector2(1.0, 0.0)
		vdiv.size_flags_vertical = Control.SIZE_EXPAND_FILL
		vdiv.color = Color(Illustrated.BRASS_DIM, 0.40)
		vdiv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cols.add_child(vdiv)
		var right_col := _UI.vbox(cols, col_sep, "SettingsColRight", true)
		var left_primary: Array = []
		var left_lang: Array = []
		var right_map: Array = []
		var right_audio: Array = []
		for key in setting_keys:
			var grp: String = str(SETTING_GROUPS.get(key, ""))
			match grp:
				"map_interface":
					right_map.append(key)
				"audio":
					right_audio.append(key)
				"language_notifications":
					left_lang.append(key)
				_:
					left_primary.append(key)
		var left_has_rows: bool = false
		if not left_primary.is_empty():
			_add_settings_section_header("accessibility_tooltips", false, left_col)
			for key in left_primary:
				_add_setting_row(left_col, str(key), labels, words, true)
			left_has_rows = true
		if not has_hints_key:
			_add_reset_hints_fallback_row(left_col)
			left_has_rows = true
		_add_settings_section_header("language_notifications", left_has_rows, left_col)
		lang_header_added = true
		for key in left_lang:
			_add_setting_row(left_col, str(key), labels, words, true)
		notif_parent = left_col
		var right_has_rows: bool = false
		if not right_map.is_empty():
			_add_settings_section_header("map_interface", false, right_col)
			for key in right_map:
				_add_setting_row(right_col, str(key), labels, words, true)
			right_has_rows = true
		if not right_audio.is_empty():
			_add_settings_section_header("audio", right_has_rows, right_col)
			for key in right_audio:
				_add_setting_row(right_col, str(key), labels, words, true)
	else:
		var prev_group: String = ""
		for key in setting_keys:
			var grp: String = str(SETTING_GROUPS.get(key, ""))
			if grp != "" and grp != prev_group:
				_add_settings_section_header(grp, prev_group != "", _box)
				if grp == "language_notifications":
					lang_header_added = true
				prev_group = grp
			_add_setting_row(_box, str(key), labels, words, false)
		if not has_hints_key:
			_add_reset_hints_fallback_row(_box)
		if not setting_keys.is_empty() and not lang_header_added:
			_add_settings_section_header("language_notifications", prev_group != "", _box)
			lang_header_added = true
	# Collapsible Notification Settings (mute non-blocking alert kinds; blocking alerts can never be muted).
	var muted_cnt: int = 0
	for mk in muted_alert_kinds:
		if bool(muted_alert_kinds.get(mk, false)):
			muted_cnt += 1
	var notif_btn := _UI.btn(
		notif_parent,
		(
			"%s (%d %s) · %s"
			% [
				_t("ui.menu.notification_settings_mute_alerts"),
				muted_cnt,
				_t("ui.menu.muted"),
				"−" if _notif_open else "+"
			]
		),
		Callable(),
		"NotificationSettingsToggle",
		&"",
		Vector2(0, 26),
		{
			"id": "setting_notifications_toggle",
			"title": _t("ui.menu.notification_settings"),
			"summary": _t("ui.menu.mute_or_unmute_non_blocking_z1a_alert_kinds")
		},
		false,
		13
	)
	notif_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	notif_btn.accessibility_name = notif_btn.text
	notif_btn.pressed.connect(
		func():
			_notif_open = not _notif_open
			_build()
	)
	if _notif_open:
		var notif_box := _UI.vbox(notif_parent, 4, "NotificationSettingsPanel")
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
	_add_reset_defaults_row()


## FP-76: the `Reset to Defaults` row under the Settings columns, confirmed in place like Quit.
func _add_reset_defaults_row() -> void:
	var rwrap := MarginContainer.new()
	rwrap.name = "SettingsResetWrap"
	rwrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rwrap.add_theme_constant_override(&"margin_top", 6)
	rwrap.add_theme_constant_override(&"margin_bottom", 4)
	_box.add_child(rwrap)
	var rrow := _UI.hbox(rwrap, 8, "SettingsResetRow")
	if _armed == "reset_settings":
		var ask_l := _UI.lbl(rrow, _t("ui.menu.reset_settings_confirm"), 13, null, false, &"", "ResetDefaultsAsk", true)
		ask_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var yes_b := _UI.btn(
			rrow, _t("ui.menu.reset_settings_yes"), reset_settings_to_defaults, "ConfirmResetDefaults", &"CommitButton",
			Vector2(0, 26), null, _busy, 13
		)
		yes_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var no_b := _UI.btn(
			rrow, _t("ui.dao_do.cancel"), _disarm, "CancelResetDefaults", &"", Vector2(0, 26), null, false, 13
		)
		no_b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_focus_now.bind(no_b).call_deferred()
		return
	var rb := _UI.btn(
		rrow,
		_t("ui.menu.reset_settings_defaults"),
		_arm.bind("reset_settings"),
		"ResetDefaultsBtn",
		&"",
		Vector2(0, 26),
		{
			"id": "setting_reset_defaults",
			"title": _t("ui.menu.reset_settings_defaults"),
			"summary": _t("ui.menu.reset_settings_defaults_tip")
		},
		_busy,
		13
	)
	rb.accessibility_name = _t("ui.menu.reset_settings_defaults")


## Restores every [PlayerSettings] key except `locale` to its `ui_windows.json` default (FP-76), writing only the
## keys that differ (each write emits [signal PlayerSettings.changed] so the screen applies it live), unmutes all
## [constant MUTABLE_ALERT_KINDS] (emitting [signal alert_kind_mute_changed]), then rebuilds.
func reset_settings_to_defaults() -> void:
	if settings == null or _busy:
		return
	for key in settings.keys():
		var k: String = str(key)
		if k == "locale":
			continue
		var d: Dictionary = settings.def(k)
		if not d.has("default"):
			continue
		var dv: Variant = d.get("default")
		if _setting_matches(settings.value(k), dv):
			continue
		settings.set_value(k, dv)
	var unmuted_kinds: Array[String] = []
	for pair in MUTABLE_ALERT_KINDS:
		var akind: String = str(pair[0])
		if bool(muted_alert_kinds.get(akind, false)):
			muted_alert_kinds[akind] = false
			unmuted_kinds.append(akind)
	for akind in unmuted_kinds:
		alert_kind_mute_changed.emit(akind, false)
	_armed = ""
	_build()
	show_status(_t("ui.menu.settings_reset_done"))


## FP-24: the Credits & Licenses page (reached from the Title and Pause footers): the title, the version, the credits,
## then the Godot Engine notice ([method Engine.get_license_text]), the shipped third-party notices from
## [member credits_cfg], Godot's third-party component list ([method Engine.get_copyright_info]) and, on demand, every
## full license text ([member credits_cfg] `license_texts` plus [method Engine.get_license_info]).
func _build_credits() -> void:
	var title_l := _UI.lbl(
		_box, _t("ui.credits.title_line"), 18, Illustrated.INK, false, &"HeadingLabel", "CreditsTitle", true
	)
	title_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var ver: String = str(ProjectSettings.get_setting("application/config/version", "1.0.0")).strip_edges()
	var ver_l := _UI.lbl(
		_box, _t("ui.credits.version", {"p0": ver}), 13, Illustrated.SEPIA, false, &"RowLabel", "CreditsVersion", true
	)
	ver_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_credits_header("credits", _t("ui.credits.section_credits"), true)
	_credits_para(_t("ui.credits.line_created"), 13, Illustrated.INK, "CreditsLineCreated")
	_credits_para(_t("ui.credits.line_engine"), 13, Illustrated.INK, "CreditsLineEngine")
	_credits_para(_t("ui.credits.line_fonts"), 13, Illustrated.INK, "CreditsLineFonts")
	_credits_para(_t("ui.credits.line_thanks"), 13, Illustrated.SEPIA, "CreditsLineThanks")
	_credits_header("licenses", _t("ui.credits.section_licenses"), true)
	_credits_para(_t("ui.credits.licenses_intro"), 12, Color(Illustrated.INK, 0.85), "CreditsLicensesIntro")
	_credits_entry("godot", "Godot Engine", "", "MIT", Engine.get_license_text())
	for e in Array(credits_cfg.get("licenses", [])):
		if not (e is Dictionary):
			continue
		var ed: Dictionary = e
		var ename: String = str(ed.get("name", "")).strip_edges()
		if ename == "":
			continue
		_credits_entry(
			_safe_node_suffix(str(ed.get("id", ename))), ename, str(ed.get("notice", "")), str(ed.get("license", "")), ""
		)
	var comp_lines: PackedStringArray = PackedStringArray()
	for info in Engine.get_copyright_info():
		if not (info is Dictionary):
			continue
		var cname: String = str((info as Dictionary).get("name", ""))
		for part in Array((info as Dictionary).get("parts", [])):
			if not (part is Dictionary):
				continue
			var holders: PackedStringArray = PackedStringArray()
			for h in (part as Dictionary).get("copyright", []):
				holders.append(str(h))
			comp_lines.append(
				"• %s: %s (%s)" % [cname, "; ".join(holders), str((part as Dictionary).get("license", ""))]
			)
	if not comp_lines.is_empty():
		_credits_header("godot_components", _t("ui.credits.godot_components"), true)
		_credits_para("\n".join(comp_lines), 11, Color(Illustrated.INK, 0.85), "CreditsGodotComponents")
	var tb := _UI.btn(
		_box,
		_t("ui.credits.hide_full_texts") if _credits_full_open else _t("ui.credits.show_full_texts"),
		_toggle_credits_full_texts,
		"CreditsFullTextsToggle",
		&"",
		Vector2(0, 28),
		null,
		false,
		13
	)
	tb.alignment = HORIZONTAL_ALIGNMENT_LEFT
	tb.accessibility_name = tb.text
	_set_btn_icon(tb, "sym_scroll", 16, 6)
	if not _credits_full_open:
		return
	var texts: Variant = credits_cfg.get("license_texts", {})
	if texts is Dictionary:
		for tid in (texts as Dictionary):
			_credits_entry("Text_" + _safe_node_suffix(str(tid)), str(tid), "", "", str((texts as Dictionary)[tid]))
	var linfo: Dictionary = Engine.get_license_info()
	for lname in linfo:
		_credits_entry("GodotText_" + _safe_node_suffix(str(lname)), str(lname), "", "", str(linfo[lname]))


func _toggle_credits_full_texts() -> void:
	var keep: int = _scroll.scroll_vertical
	_credits_full_open = not _credits_full_open
	_build()
	_reset_scroll_pending = false
	_restore_scroll.bind(keep).call_deferred()


func _restore_scroll(v: int) -> void:
	if visible and _page == "credits":
		_scroll.scroll_vertical = v


func _credits_header(id: String, title: String, add_top_gap: bool) -> void:
	var wrap := MarginContainer.new()
	wrap.name = "CreditsSection_" + id
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_theme_constant_override(&"margin_top", 6 if add_top_gap else 0)
	_box.add_child(wrap)
	var hdr := _UI.hbox(wrap, 6, "CreditsHeader_" + id, true)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tl := _UI.lbl(hdr, title.to_upper(), 11, Illustrated.GILT, false, &"RowLabel", "CreditsHeaderLabel_" + id)
	_UI.ctl(tl, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var rule := _UI.filigree_rule(hdr, 6.0, "CreditsDivider_" + id)
	rule.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _credits_para(text: String, font_sz: int, col: Color, node_name: String) -> Label:
	var l := _UI.wlbl(_box, text, font_sz, col, &"", node_name, true)
	l.custom_minimum_size = Vector2(400, 0)
	return l


## One license block: [param title], then its copyright [param notice], its license name and its full [param body].
func _credits_entry(id: String, title: String, notice: String, license_name: String, body: String) -> void:
	var col := _UI.vbox(_box, 1, "CreditsEntry_" + id, true)
	_UI.lbl(col, title, 13, Illustrated.INK, false, &"HeadingLabel", "CreditsEntryTitle_" + id)
	if notice.strip_edges() != "":
		var nl := _UI.wlbl(col, notice.strip_edges(), 12, Color(Illustrated.INK, 0.9), &"", "", true)
		nl.custom_minimum_size = Vector2(400, 0)
	if license_name.strip_edges() != "":
		_UI.lbl(col, _t("ui.credits.license_label", {"p0": license_name.strip_edges()}), 12, Illustrated.SEPIA)
	if body.strip_edges() != "":
		var bl := _UI.wlbl(col, body.strip_edges(), 11, Color(Illustrated.INK, 0.8), &"", "CreditsEntryBody_" + id, true)
		bl.custom_minimum_size = Vector2(400, 0)


func _add_reset_hints_fallback_row(parent: Control) -> void:
	var r_hint := _UI.hbox(parent, 8, "Setting_reset_hints_row")
	var r_lbl := _UI.lbl(r_hint, _t("ui.menu.contextual_onboarding_hints"), 13, null, false, &"", "", true)
	r_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rb2 := _UI.btn(r_hint, _t("ui.menu.reset_seen_hints"), Callable(), "ResetSeenHintsBtn", &"", Vector2.ZERO, null, false, 13)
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
	_pending_detach_replace_pid = ""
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
