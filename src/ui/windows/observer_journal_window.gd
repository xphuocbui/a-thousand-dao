class_name ObserverJournalWindow
extends PanelContainer
## Isolated Thiên Đạo Journal Z7 center dialog (`design/ux/observer-and-chronicle.md`, Story 2.3).
##
## Displays optional sandbox milestones stored strictly in `ObserverJournalStore`
## (`user://observer_journal.json`), completely isolated from Fated Achievements,
## Karmic Carryover, and Codex profile records.
##
## Compact Rosewood & Parchment dialog (`520 px` wide, max `560 px` tall, `1280x720` safe,
## zero horizontal scroll). All tooltips route through [TooltipLayer] and all chrome icons
## render painted [UiSymbols] textures with zero raw Unicode dingbats.

## Emitted when the player closes the journal dialog (`[Close]` button or `Esc`).
signal close_requested()

const _W := preload("res://src/ui/windows/window_ui_helpers.gd")
const _STORE_SCRIPT_PATH := "res://src/gameplay/meta/observer_journal_store.gd"

const DIALOG_WIDTH: float = 520.0
const DIALOG_MAX_HEIGHT: float = 560.0

const CATEGORY_ORDER: Array[String] = [
	"all",
	"observe",
	"intervene",
	"sculpt",
	"world",
	"incarnate",
]

const CATEGORY_LABELS := {
	"all": ["ui.observer_journal.cat.all", "All"],
	"observe": ["ui.observer_journal.cat.observe", "Observe"],
	"intervene": ["ui.observer_journal.cat.intervene", "Intervene"],
	"sculpt": ["ui.observer_journal.cat.sculpt", "Sculpt"],
	"world": ["ui.observer_journal.cat.world", "World"],
	"incarnate": ["ui.observer_journal.cat.incarnate", "Incarnate"],
}

const CATEGORY_MEDALLIONS := {
	"observe": "medallion_world_happenings",
	"intervene": "medallion_divine_decree",
	"sculpt": "medallion_breakthrough",
	"world": "medallion_battle_clash",
	"incarnate": "medallion_realm_power",
}

static var _art_cache: Dictionary = {}
static var _banner_scrim_tex: GradientTexture2D = null

## Friendly English fallbacks for canonical Thiên Đạo Journal milestone IDs when l10n keys are absent.
const FALLBACK_COPY := {
	"first_century_watched": [
		"A Century of Turning Seasons",
		"Watch one hundred years unfold across the continent in Observer View.",
	],
	"first_divine_intervention": [
		"First Decree of Thiên Đạo",
		"Enact your first divine intervention in Sandbox Mode.",
	],
	"first_possession": [
		"Mortal Incarnation",
		"Step into a living cultivator's vessel through Nhập Thể.",
	],
	"sparked_great_war": [
		"Spark of a Great Sect War",
		"Ignite an open war between rival sects across the continent.",
	],
	"anointed_underdog": [
		"Anointed Underdog",
		"Elevate a humble cultivator with divine spirit stones, realm, or art.",
	],
	"witnessed_ascension": [
		"Witness to Deity Transformation",
		"Observe a cultivator ascend to Hóa Thần or beyond.",
	],
	"spectated_duel": [
		"Spectator of the Blade",
		"Watch a full duel replay from Observer View.",
	],
	"shifted_dragon_vein": [
		"Dragon Vein Reshaped",
		"Bless or reshape the natural Spirit Qi density of a named place.",
	],
	"rebuilt_dynasty": [
		"Dynasty Rewritten",
		"Direct a sect master succession or vassal upheaval.",
	],
	"chronicled_artifact": [
		"Relic of Fate",
		"Bestow or transfer a named treasure whose path echoes in the chronicles.",
	],
}

var _store: Object = null
var _loc_ref: Loc = null
var _active_category: String = "all"
var _clamping_budget: bool = false

var _title_lbl: Label = null
var _progress_pill_lbl: Label = null
var _btn_close_hdr: Button = null
var _banner_prog_lbl: Label = null
var _banner_gauge: ProgressBar = null
var _isolation_lbl: Label = null
var _cat_flow: HFlowContainer = null
var _cat_buttons: Dictionary = {}  # cat_id -> Button
var _body_scroll: ScrollContainer = null
var _cards_list: VBoxContainer = null
var _footer_progress_lbl: Label = null
var _btn_close_footer: Button = null
var _live_polite: Label = null


func _init() -> void:
	name = "ObserverJournalWindow"
	visible = false
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(DIALOG_WIDTH, 460.0)
	size = Vector2(DIALOG_WIDTH, DIALOG_MAX_HEIGHT)
	add_theme_stylebox_override(
		&"panel",
		_W.sb(
			Color("#2A1A12"),
			Illustrated.BRASS,
			2,
			5,
			12.0,
			10.0,
			12,
			Color(0.03, 0.01, 0.01, 0.72)
		)
	)
	_build_ui()
	resized.connect(_clamp_height_to_budget)
	visibility_changed.connect(_on_visibility_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_SORT_CHILDREN:
		_clamp_height_to_budget()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			close_dialog()
			get_viewport().set_input_as_handled()


## Injects an optional [ObserverJournalStore] instance [param store_ref] and [Loc] service [param loc_ref].
## If [param store_ref] is null, lazily loads `res://src/gameplay/meta/observer_journal_store.gd` on demand.
func setup(store_ref: Object = null, loc_ref: Object = null) -> void:
	if store_ref != null:
		_store = store_ref
	if _loc_ref != null and _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.disconnect(_on_locale_changed)
	_loc_ref = loc_ref as Loc if loc_ref is Loc else null
	if _loc_ref != null and not _loc_ref.locale_changed.is_connected(_on_locale_changed):
		_loc_ref.locale_changed.connect(_on_locale_changed)
	_ensure_store()
	_update_chrome_labels()
	refresh(_store)


## Refreshes all milestone cards and progress counters from [param store_ref] (or the bound store).
func refresh(store_ref: Object = null) -> void:
	if store_ref != null:
		_store = store_ref
	_ensure_store()
	_update_chrome_labels()
	_rebuild_cards()
	_clamp_height_to_budget()
	_clamp_height_to_budget.call_deferred()


## Opens the dialog, refreshes milestone progress from [param store_ref], and focuses `[Close]`.
func open_dialog(store_ref: Object = null) -> void:
	refresh(store_ref)
	visible = true
	_clamp_height_to_budget()
	_clamp_height_to_budget.call_deferred()
	if _live_polite != null:
		_live_polite.text = "%s — %s" % [_title_lbl.text, _footer_progress_lbl.text]
	if _btn_close_footer != null and is_instance_valid(_btn_close_footer):
		_W.focus_now(_btn_close_footer)


## Hides the dialog cleanly and emits [signal close_requested].
func close_dialog() -> void:
	if visible:
		visible = false
	close_requested.emit()


## Returns the active category filter slug (`"all"`, `"observe"`, `"intervene"`, `"sculpt"`, `"world"`, `"incarnate"`).
func active_category() -> String:
	return _active_category


func _ensure_store() -> void:
	if _store != null and is_instance_valid(_store):
		return
	if not ResourceLoader.exists(_STORE_SCRIPT_PATH):
		return
	var script_res: Variant = load(_STORE_SCRIPT_PATH)
	if script_res is Script:
		var s_obj: Object = script_res as Object
		if s_obj.has_method(&"load_from"):
			_store = s_obj.call(&"load_from", "")
		elif (script_res as Script).can_instantiate():
			_store = (script_res as Script).new("")


func _loc() -> Loc:
	return _loc_ref if _loc_ref != null else HudReadouts.default_loc()


func _t(key: String, params: Dictionary = {}, fallback: String = "") -> String:
	var l: Loc = _loc()
	if l != null and l.has_key(key):
		return l.t(key, params)
	var tpl: String = fallback if fallback != "" else key
	if l != null:
		if l.active_locale() == Loc.PSEUDO_LOCALE:
			tpl = l.pseudo_transform(tpl)
		if not params.is_empty():
			return l.substitute_tokens(tpl, params)
		return tpl
	for pk in params:
		tpl = tpl.replace("{" + str(pk) + "}", str(params[pk]))
	return tpl


static func _icon(primary_id: String, fallback_id: String = "") -> Texture2D:
	var t: Texture2D = UiSymbols.tex(primary_id)
	if t != null:
		return t
	var direct_p: String = "res://assets/icons/ui/%s.png" % primary_id
	var cached_d: Texture2D = _load_png_cached(direct_p)
	if cached_d != null:
		return cached_d
	if fallback_id != "":
		var fb: Texture2D = UiSymbols.tex(fallback_id)
		if fb != null:
			return fb
		var fb_p: String = "res://assets/icons/ui/%s.png" % fallback_id
		var cached_fb: Texture2D = _load_png_cached(fb_p)
		if cached_fb != null:
			return cached_fb
	return PlaceholderArt.texture()


static func _load_png_cached(res_path: String) -> Texture2D:
	if res_path == "":
		return null
	if _art_cache.has(res_path):
		return _art_cache[res_path] as Texture2D
	var loaded: Texture2D = null
	if ResourceLoader.exists(res_path, "Texture2D"):
		loaded = load(res_path) as Texture2D
	if loaded == null and FileAccess.file_exists(res_path):
		var img: Image = Image.load_from_file(ProjectSettings.globalize_path(res_path))
		if img != null and not img.is_empty():
			loaded = ImageTexture.create_from_image(img)
	if loaded != null:
		_art_cache[res_path] = loaded
	return loaded


static func _banner_tex(banner_name: String) -> Texture2D:
	if banner_name == "":
		return null
	return _load_png_cached("res://assets/art/ui_banners/%s.png" % banner_name)


static func _scrim_texture() -> GradientTexture2D:
	if _banner_scrim_tex == null:
		var grad := Gradient.new()
		grad.colors = PackedColorArray([
			Color(0.04, 0.02, 0.01, 0.28),
			Color(0.04, 0.02, 0.01, 0.72),
			Color(0.04, 0.02, 0.01, 0.94),
		])
		grad.offsets = PackedFloat32Array([0.0, 0.38, 1.0])
		_banner_scrim_tex = GradientTexture2D.new()
		_banner_scrim_tex.gradient = grad
		_banner_scrim_tex.width = 4
		_banner_scrim_tex.height = 64
		_banner_scrim_tex.fill_from = Vector2(0.5, 0.0)
		_banner_scrim_tex.fill_to = Vector2(0.5, 1.0)
	return _banner_scrim_tex


static func _focus_ring() -> StyleBoxTexture:
	return RosewoodTheme.focus_ring(Illustrated.BONE, Illustrated.INK)


func _on_locale_changed(_new_locale: String) -> void:
	_update_chrome_labels()
	_rebuild_cards()


func _on_visibility_changed() -> void:
	if visible:
		_clamp_height_to_budget()


func _clamp_height_to_budget() -> void:
	if _clamping_budget:
		return
	_clamping_budget = true
	var max_w: float = DIALOG_WIDTH
	var max_h: float = DIALOG_MAX_HEIGHT
	if is_inside_tree():
		var vp: Vector2 = get_viewport_rect().size
		if vp.x > 0.0 and vp.y > 0.0:
			max_w = minf(DIALOG_WIDTH, maxf(340.0, vp.x - 32.0))
			max_h = minf(DIALOG_MAX_HEIGHT, maxf(320.0, vp.y - 64.0))
	var min_h: float = minf(460.0, max_h)
	custom_minimum_size = Vector2(max_w, min_h)
	var target_sz := Vector2(max_w, max_h)
	if not size.is_equal_approx(target_sz):
		size = target_sz
	_clamping_budget = false


func _build_ui() -> void:
	var root_col := VBoxContainer.new()
	root_col.name = "JournalLayout"
	root_col.clip_contents = true
	root_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_col.add_theme_constant_override(&"separation", 8)
	add_child(root_col)

	# Header bar
	var header := HBoxContainer.new()
	header.name = "HeaderBar"
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_theme_constant_override(&"separation", 8)
	root_col.add_child(header)

	var hdr_ic := _W.tex_rect(
		header,
		_icon("badge_biography_scroll", "seal_thien_dao"),
		Vector2(22, 22),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"HeaderIcon"
	)
	hdr_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_title_lbl = Label.new()
	_title_lbl.name = "JournalTitle"
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override(&"font_size", 17)
	_title_lbl.add_theme_color_override(&"font_color", Illustrated.BRASS)
	header.add_child(_title_lbl)

	var prog_pill := PanelContainer.new()
	prog_pill.name = "ProgressPill"
	prog_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prog_pill.add_theme_stylebox_override(
		&"panel", _W.sb(Color("#3C2618"), Illustrated.BRASS_DIM, 1, 3, 8.0, 3.0)
	)
	header.add_child(prog_pill)

	_progress_pill_lbl = Label.new()
	_progress_pill_lbl.name = "ProgressPillLabel"
	_progress_pill_lbl.add_theme_font_size_override(&"font_size", 12)
	_progress_pill_lbl.add_theme_color_override(&"font_color", Illustrated.BONE)
	prog_pill.add_child(_progress_pill_lbl)

	_btn_close_hdr = Button.new()
	_btn_close_hdr.name = "BtnCloseHeader"
	_btn_close_hdr.text = "×"
	_btn_close_hdr.focus_mode = Control.FOCUS_ALL
	_W.style_chrome_btn(_btn_close_hdr, Vector2(32, 32))
	_btn_close_hdr.add_theme_font_size_override(&"font_size", 18)
	_btn_close_hdr.add_theme_color_override(&"font_color", Color("#FFF6DE"))
	_btn_close_hdr.add_theme_color_override(&"font_hover_color", Color("#FFFFFF"))
	_btn_close_hdr.add_theme_color_override(&"font_focus_color", Color("#FFF6DE"))
	_btn_close_hdr.add_theme_color_override(&"font_pressed_color", Color("#F5D684"))
	_btn_close_hdr.add_theme_stylebox_override(&"focus", _focus_ring())
	_btn_close_hdr.pressed.connect(close_dialog)
	header.add_child(_btn_close_hdr)

	# Framed Thiên Đạo Hero Banner (h = 74 px) with Milestone Progress Gauge Bar
	var hero_frame := PanelContainer.new()
	hero_frame.name = "JournalHeroBanner"
	hero_frame.clip_contents = true
	hero_frame.custom_minimum_size = Vector2(0.0, 74.0)
	hero_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_frame.add_theme_stylebox_override(
		&"panel", _W.sb(Color("#1A110B"), Illustrated.BRASS, 2, 3, 0.0, 0.0)
	)
	root_col.add_child(hero_frame)

	var hero_overlay := Control.new()
	hero_overlay.name = "HeroArtHost"
	hero_overlay.clip_contents = true
	hero_overlay.custom_minimum_size = Vector2(0.0, 70.0)
	hero_overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero_overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hero_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero_frame.add_child(hero_overlay)

	var banner_art := TextureRect.new()
	banner_art.name = "JournalBannerArt"
	banner_art.texture = _banner_tex("thien_dao_header")
	banner_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	banner_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	banner_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hero_overlay.add_child(banner_art)

	var banner_scrim := TextureRect.new()
	banner_scrim.name = "JournalBannerScrim"
	banner_scrim.texture = _scrim_texture()
	banner_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	banner_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	banner_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_scrim.anchor_left = 0.0
	banner_scrim.anchor_right = 1.0
	banner_scrim.anchor_top = 0.0
	banner_scrim.anchor_bottom = 1.0
	banner_scrim.offset_left = 0.0
	banner_scrim.offset_right = 0.0
	banner_scrim.offset_top = 0.0
	banner_scrim.offset_bottom = 0.0
	hero_overlay.add_child(banner_scrim)

	var banner_pad := MarginContainer.new()
	banner_pad.name = "JournalBannerOverlay"
	banner_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_pad.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	banner_pad.add_theme_constant_override(&"margin_left", 10)
	banner_pad.add_theme_constant_override(&"margin_right", 10)
	banner_pad.add_theme_constant_override(&"margin_top", 6)
	banner_pad.add_theme_constant_override(&"margin_bottom", 6)
	hero_overlay.add_child(banner_pad)

	var banner_col := VBoxContainer.new()
	banner_col.alignment = BoxContainer.ALIGNMENT_END
	banner_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_col.add_theme_constant_override(&"separation", 4)
	banner_pad.add_child(banner_col)

	var prog_scrim_pill := PanelContainer.new()
	prog_scrim_pill.name = "BannerProgressScrimPill"
	prog_scrim_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prog_scrim_pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	prog_scrim_pill.add_theme_stylebox_override(
		&"panel", _W.sb(Color(0.05, 0.02, 0.01, 0.78), Color(Illustrated.BRASS_DIM, 0.45), 1, 3, 7.0, 2.0)
	)
	banner_col.add_child(prog_scrim_pill)

	_banner_prog_lbl = Label.new()
	_banner_prog_lbl.name = "BannerProgressLabel"
	_banner_prog_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_prog_lbl.add_theme_font_size_override(&"font_size", 12)
	_banner_prog_lbl.add_theme_color_override(&"font_color", Color("#FFF6DE"))
	_banner_prog_lbl.add_theme_color_override(&"font_outline_color", Color("#120905"))
	_banner_prog_lbl.add_theme_constant_override(&"outline_size", 2)
	prog_scrim_pill.add_child(_banner_prog_lbl)

	_banner_gauge = Illustrated.gauge(0.0, Illustrated.BRASS, 10.0)
	_banner_gauge.name = "BannerProgressGauge"
	_banner_gauge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner_col.add_child(_banner_gauge)

	# Isolation banner (clear sandbox separation notice on parchment inset)
	var iso_panel := PanelContainer.new()
	iso_panel.name = "IsolationNoticeBanner"
	iso_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	iso_panel.add_theme_stylebox_override(
		&"panel", _W.sb(Color("#E3D4AE"), Color(Illustrated.SEPIA, 0.85), 1, 3, 10.0, 6.0)
	)
	root_col.add_child(iso_panel)

	var iso_row := HBoxContainer.new()
	iso_row.name = "IsolationRow"
	iso_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	iso_row.add_theme_constant_override(&"separation", 8)
	iso_panel.add_child(iso_row)

	var iso_ic := _W.tex_rect(
		iso_row,
		_icon("badge_sandbox_shield", "seal_sandbox"),
		Vector2(20, 20),
		TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
		"IsolationIcon"
	)
	iso_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	iso_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	_isolation_lbl = Label.new()
	_isolation_lbl.name = "IsolationNoticeLabel"
	_isolation_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_isolation_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_isolation_lbl.add_theme_font_size_override(&"font_size", 13)
	_isolation_lbl.add_theme_color_override(&"font_color", Illustrated.INK)
	iso_row.add_child(_isolation_lbl)

	# Category filter strip
	_cat_flow = HFlowContainer.new()
	_cat_flow.name = "CategoryStrip"
	_cat_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cat_flow.add_theme_constant_override(&"h_separation", 4)
	_cat_flow.add_theme_constant_override(&"v_separation", 4)
	root_col.add_child(_cat_flow)

	for cat_id in CATEGORY_ORDER:
		var cb := Button.new()
		cb.name = "Cat_" + cat_id
		cb.focus_mode = Control.FOCUS_ALL
		cb.custom_minimum_size = Vector2(0.0, 28.0)
		var captured_cat: String = cat_id
		cb.pressed.connect(
			func() -> void:
				_active_category = captured_cat
				_update_category_styles()
				_rebuild_cards()
		)
		_cat_flow.add_child(cb)
		_cat_buttons[cat_id] = cb

	# Parchment milestone list scroll area (strictly vertical; zero horizontal scroll)
	var body_panel := PanelContainer.new()
	body_panel.name = "JournalParchmentBody"
	body_panel.clip_contents = true
	body_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_panel.custom_minimum_size = Vector2(460.0, 148.0)
	body_panel.add_theme_stylebox_override(
		&"panel", Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 3)
	)
	root_col.add_child(body_panel)

	_body_scroll = ScrollContainer.new()
	_body_scroll.name = "JournalScroll"
	_body_scroll.clip_contents = true
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_scroll.custom_minimum_size = Vector2(460.0, 148.0)
	_body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_body_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_body_scroll.follow_focus = true
	_W.style_scrollbar(_body_scroll.get_v_scroll_bar())
	body_panel.add_child(_body_scroll)

	_cards_list = VBoxContainer.new()
	_cards_list.name = "MilestoneList"
	_cards_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cards_list.add_theme_constant_override(&"separation", 6)
	_body_scroll.add_child(_cards_list)
	_W.add_scroll_fade(_body_scroll, Illustrated.PAPER)

	# Pinned footer bar
	var footer := HBoxContainer.new()
	footer.name = "FooterBar"
	footer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_theme_constant_override(&"separation", 8)
	root_col.add_child(footer)

	_footer_progress_lbl = Label.new()
	_footer_progress_lbl.name = "FooterProgressLabel"
	_footer_progress_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_progress_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer_progress_lbl.add_theme_font_size_override(&"font_size", 12)
	_footer_progress_lbl.add_theme_color_override(&"font_color", Illustrated.BONE)
	footer.add_child(_footer_progress_lbl)

	_btn_close_footer = Button.new()
	_btn_close_footer.name = "BtnCloseFooter"
	_btn_close_footer.focus_mode = Control.FOCUS_ALL
	_btn_close_footer.custom_minimum_size = Vector2(92.0, 32.0)
	_W.style_wood_btn(_btn_close_footer, false)
	_btn_close_footer.add_theme_stylebox_override(&"focus", _focus_ring())
	_btn_close_footer.pressed.connect(close_dialog)
	footer.add_child(_btn_close_footer)

	# Off-layout AccessKit polite live region
	var live_host := Control.new()
	live_host.name = "JournalLiveHost"
	live_host.clip_contents = true
	live_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(live_host)
	_live_polite = _W.make_live_label(live_host, "JournalLivePolite", AccessibilityServer.LIVE_POLITE)

	_update_chrome_labels()
	_rebuild_cards()


func _catalog_entries() -> Array:
	if _store != null and is_instance_valid(_store) and _store.has_method(&"list_catalog"):
		var raw: Variant = _store.call(&"list_catalog")
		if raw is Array:
			return raw as Array
	# Graceful static fallback if store script could not be loaded
	var out: Array = []
	for mid in FALLBACK_COPY:
		out.append({
			"id": mid,
			"title_key": "ui.observer_journal.%s.title" % mid,
			"desc_key": "ui.observer_journal.%s.desc" % mid,
			"category": "observe",
			"unlocked": false,
			"entry": {},
		})
	return out


func _update_chrome_labels() -> void:
	_title_lbl.text = _t("ui.observer_journal.title", {}, "Thiên Đạo Journal")
	_isolation_lbl.text = _t(
		"ui.observer_journal.isolation_note",
		{},
		"Isolated Sandbox Journal (does not affect Fated Achievements or Codex)"
	)
	var close_txt: String = _t("ui.common.close", {}, "Close")
	_btn_close_hdr.accessibility_name = close_txt
	TooltipLayer.set_tip(_btn_close_hdr, close_txt)
	_btn_close_footer.text = close_txt
	_btn_close_footer.accessibility_name = close_txt
	TooltipLayer.set_tip(_btn_close_footer, close_txt)

	for cat_id in CATEGORY_ORDER:
		if not _cat_buttons.has(cat_id):
			continue
		var cb: Button = _cat_buttons[cat_id] as Button
		var spec: Array = CATEGORY_LABELS.get(cat_id, ["", cat_id.capitalize()])
		cb.text = _t(str(spec[0]), {}, str(spec[1]))
		cb.accessibility_name = cb.text
		TooltipLayer.set_tip(cb, cb.text)
	_update_category_styles()


func _update_category_styles() -> void:
	for cat_id in _cat_buttons:
		var cb: Button = _cat_buttons[cat_id] as Button
		var active: bool = str(cat_id) == _active_category
		_W.style_tab_active(cb, active, 8.0, 3.0, false)
		cb.add_theme_stylebox_override(&"focus", _focus_ring())
		cb.add_theme_font_size_override(&"font_size", 12)


func _rebuild_cards() -> void:
	_W.clear(_cards_list)
	var catalog: Array = _catalog_entries()
	var total_n: int = catalog.size()
	var unlocked_n: int = 0
	for raw_item in catalog:
		if raw_item is Dictionary and bool((raw_item as Dictionary).get("unlocked", false)):
			unlocked_n += 1

	var prog_short: String = "%d / %d" % [unlocked_n, total_n]
	_progress_pill_lbl.text = prog_short
	if _banner_prog_lbl != null:
		_banner_prog_lbl.text = _t(
			"ui.observer_pulse.journal_banner_sub",
			{"unlocked": unlocked_n, "total": total_n},
			"{unlocked} / {total} Sandbox Milestones"
		)
	if _banner_gauge != null:
		_banner_gauge.value = float(unlocked_n) / float(maxi(1, total_n))
	_footer_progress_lbl.text = _t(
		"ui.observer_journal.progress_summary",
		{"unlocked": unlocked_n, "total": total_n},
		"Journal Progress: {unlocked} / {total} milestones recorded"
	)

	var shown: int = 0
	for raw_item in catalog:
		if not (raw_item is Dictionary):
			continue
		var item: Dictionary = raw_item as Dictionary
		var cat: String = str(item.get("category", "observe")).strip_edges().to_lower()
		if _active_category != "all" and cat != _active_category:
			continue
		shown += 1
		_add_milestone_card(item)

	if shown == 0:
		var empty_lbl := Label.new()
		empty_lbl.name = "EmptyCategoryNote"
		empty_lbl.text = _t(
			"ui.observer_journal.empty_category",
			{},
			"No journal milestones in this category yet."
		)
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override(&"font_size", 13)
		empty_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
		_cards_list.add_child(empty_lbl)
	_W.sync_scroll_fade(_body_scroll)


func _add_milestone_card(item: Dictionary) -> void:
	var mid: String = str(item.get("id", ""))
	var unlocked: bool = bool(item.get("unlocked", false))
	var cat: String = str(item.get("category", "observe")).strip_edges().to_lower()
	var fb_arr: Array = FALLBACK_COPY.get(mid, [mid.replace("_", " ").capitalize(), ""])
	var title_txt: String = _t(str(item.get("title_key", "")), {}, str(fb_arr[0]))
	var desc_txt: String = _t(str(item.get("desc_key", "")), {}, str(fb_arr[1]))
	var cat_spec: Array = CATEGORY_LABELS.get(cat, ["", cat.capitalize()])
	var cat_txt: String = _t(str(cat_spec[0]), {}, str(cat_spec[1]))

	var card := PanelContainer.new()
	card.name = "Milestone_" + mid
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bg_col: Color = Color("#EAE0C2") if unlocked else Illustrated.PAPER_TILE
	var border_col: Color = (
		RosewoodTheme.semantic_good_paper() if unlocked else Color(Illustrated.SEPIA, 0.72)
	)
	card.add_theme_stylebox_override(
		&"panel", _W.sb(bg_col, border_col, 2 if unlocked else 1, 3, 10.0, 8.0)
	)
	_cards_list.add_child(card)

	var hbox := HBoxContainer.new()
	hbox.name = "CardRow"
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_theme_constant_override(&"separation", 10)
	card.add_child(hbox)

	var med_id: String = str(CATEGORY_MEDALLIONS.get(cat, "medallion_world_happenings"))
	var med_socket := PanelContainer.new()
	med_socket.name = "MedallionSocket"
	med_socket.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	med_socket.mouse_filter = Control.MOUSE_FILTER_IGNORE
	med_socket.add_theme_stylebox_override(
		&"panel",
		_W.sb(
			Color("#24150E"),
			Illustrated.BRASS if unlocked else Color(Illustrated.BRASS_DIM, 0.72),
			2 if unlocked else 1,
			4,
			2.0,
			2.0
		)
	)
	hbox.add_child(med_socket)

	var med_holder := Control.new()
	med_holder.custom_minimum_size = Vector2(44.0, 44.0)
	med_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	med_socket.add_child(med_holder)

	var ic := TextureRect.new()
	ic.name = "StatusIcon"
	ic.texture = _icon(med_id, "badge_verdict_yes" if unlocked else "badge_lock_brass")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not unlocked:
		ic.modulate = Color(0.65, 0.59, 0.50, 0.78)
	med_holder.add_child(ic)

	var state_badge := TextureRect.new()
	state_badge.name = "StatusCornerBadge"
	state_badge.texture = _icon("badge_verdict_yes") if unlocked else _icon("badge_lock_brass")
	state_badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	state_badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	state_badge.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	state_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	state_badge.anchor_left = 1.0
	state_badge.anchor_top = 1.0
	state_badge.anchor_right = 1.0
	state_badge.anchor_bottom = 1.0
	state_badge.offset_left = -16.0
	state_badge.offset_top = -16.0
	state_badge.offset_right = 0.0
	state_badge.offset_bottom = 0.0
	med_holder.add_child(state_badge)

	var col := VBoxContainer.new()
	col.name = "CardTextCol"
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override(&"separation", 2)
	hbox.add_child(col)

	var top_row := HBoxContainer.new()
	top_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_theme_constant_override(&"separation", 6)
	col.add_child(top_row)

	var t_lbl := Label.new()
	t_lbl.name = "TitleLabel"
	t_lbl.text = title_txt
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t_lbl.add_theme_font_size_override(&"font_size", 14)
	t_lbl.add_theme_color_override(
		&"font_color", Illustrated.INK if unlocked else Color("#4F3F2E")
	)
	top_row.add_child(t_lbl)

	var status_word: String = (
		_t("ui.observer_journal.status_recorded", {}, "Recorded")
		if unlocked
		else _t("ui.observer_journal.status_locked", {}, "Unrecorded")
	)
	var badge_lbl := Label.new()
	badge_lbl.name = "StatusWord"
	badge_lbl.text = "%s · %s" % [cat_txt, status_word]
	badge_lbl.add_theme_font_size_override(&"font_size", 11)
	badge_lbl.add_theme_color_override(
		&"font_color",
		RosewoodTheme.semantic_good_paper() if unlocked else Illustrated.GILT
	)
	top_row.add_child(badge_lbl)

	if desc_txt != "":
		var d_lbl := Label.new()
		d_lbl.name = "DescLabel"
		d_lbl.text = desc_txt
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.add_theme_font_size_override(&"font_size", 12)
		d_lbl.add_theme_color_override(
			&"font_color", Color("#3A2D20") if unlocked else Color("#63523D")
		)
		col.add_child(d_lbl)

	if unlocked:
		var entry: Dictionary = (
			item.get("entry", {}) as Dictionary if item.get("entry", null) is Dictionary else {}
		)
		var meta: Dictionary = (
			entry.get("meta", {}) as Dictionary if entry.get("meta", null) is Dictionary else {}
		)
		var note_parts: PackedStringArray = PackedStringArray()
		if meta.has("year"):
			note_parts.append(
				_t("ui.observer_journal.recorded_year", {"year": int(meta.get("year", 0))}, "Year {year}")
			)
		if str(meta.get("summary", "")).strip_edges() != "":
			note_parts.append(str(meta.get("summary", "")).strip_edges())
		if not note_parts.is_empty():
			var m_lbl := Label.new()
			m_lbl.name = "MetaLabel"
			m_lbl.text = " · ".join(note_parts)
			m_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			m_lbl.add_theme_font_size_override(&"font_size", 11)
			m_lbl.add_theme_color_override(&"font_color", Illustrated.GILT)
			col.add_child(m_lbl)

	var tip_txt: String = "%s (%s)\n%s" % [title_txt, status_word, desc_txt]
	TooltipLayer.set_tip(card, tip_txt)
