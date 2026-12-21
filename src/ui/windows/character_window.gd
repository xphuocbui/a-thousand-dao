class_name CharacterWindow
extends GameWindow
## The character sheet (design/ux/character-sheet.md) in the window host, laid out as the approved round-3 mock-up
## (prototypes/ui-mood/out/r3-character-l.png, user 2026-11-24): on a dark wood ground, a framed portrait with a name
## plaque and the Thiên phú tiles beside a standing inset (realm, cultivation gauge, the bottleneck block), the linh căn
## gauges in element colours and the vitals tiles, the công pháp slot cards (each with Change and an inline chooser),
## then the remaining sections as parchment insets two by two. Eleven sections in a fixed order, Breakdown tooltips on
## every derived number, a confirm-in-place breakthrough, an action bar to the inventory, Đạo Đồ and rankings.
##
## One window for everyone (user 2026-11-24: "why we cant reuse our character screen for other characters"): the
## subject is "" (the player) or a person id (GameQuery.character(s, id)); another person's sheet is look-only (no slot
## changes, no breakthrough) and gains an Interact tab first (attitude, where, ties, recent history, the verbs of
## npc-interaction-dialogue.md rules 8-11; only Greet runs) with Pin, Relations, Practice fight and Travel there. The
## Interact tab's requests are UI actions ("person_verb", "person_pin", "person_relations", "person_fight",
## "person_travel") the map screen handles itself. It replaced the separate person window (person_panel.gd).
## Built from [method GameQuery.character]; requests set_slot and breakthrough through [signal GameWindow.action_requested].

## Emitted in Observer Mode when the player toggles watching cultivator [param pid] on this character sheet.
signal observer_watch_toggled(pid: String, watched: bool)
## Emitted in Observer Mode when the player clicks Follow Camera on cultivator [param pid].
signal observer_follow_requested(pid: String)
## Emitted in Observer Mode when the player clicks Locate on a traveling cultivator's route inset
## (one-shot map pan to their current route step without latching persistent Follow-Cam).
signal observer_locate_requested(pid: String)
## Emitted in Mortal Play when the player clicks the overflow "Ascend to Observer View" CTA.
signal detach_to_observer_requested
## Emitted when the player activates a causal `cause_ref` breadcrumb inside Life Biography.
signal cause_ref_clicked(cause_ref: String, breadcrumb: Dictionary)
## Emitted in Observer / Sandbox Mode when the player clicks Intervene on cultivator [param pid].
signal intervene_npc_requested(pid: String)
## Emitted in Observer / Sandbox Mode when the player clicks Possess on cultivator [param pid].
signal possess_npc_requested(pid: String)
## Emitted when the player clicks a "Caused by your hand" divine ripple link inside Life Biography.
signal open_ripple_requested(intervention_id: String)
## Emitted in Observer / Sandbox Mode when the player clicks `[Meddle]` on the 2-Beat Ambition Strip.
signal meddle_requested(person_id: String)

## The section keys in jump order: the illustrated layout's reading order (left column first, then the right, the
## công pháp cards, the insets two by two), which replaced character-sheet.md's list order on 2026-11-24.

const SECTIONS := [
	"talents",
	"cultivation",
	"traits",
	"roots",
	"vitals",
	"cong_phap",
	"formation",
	"combat",
	"dao_do",
	"gear",
	"crafts",
	"fate",
	"lifespan"
]
## The tabs (the round-3 mock-up's tab row, user 2026-11-24): [key, title, its sections]. Overview holds the mock-up's
## page; a jump to a section on another tab opens that tab first. Interact exists only for another person.
const TABS := [
	["interact", "Interact", ["interact", "verbs"]],
	["overview", "Overview", ["talents", "cultivation", "traits", "roots", "vitals", "cong_phap"]],
	["combat", "Combat", ["formation", "combat"]],
	["equipment", "Equipment", ["dao_do", "gear", "crafts"]],
	["fate", "Fate & life", ["fate", "lifespan"]]
]
## Hán marks per element (fallback when painted emblems are absent).
const ELEMENT_MARKS := {"kim": "金", "moc": "木", "thuy": "水", "hoa": "火", "tho": "土"}
## Painted UiSymbols icon IDs per CharacterWindow tab (R-2: zero sym_* / status_* stickers on tabs).
const TAB_ICONS := {
	"interact": "bubble_people",
	"overview": "win_character",
	"combat": "badge_combat_jian",
	"equipment": "win_inventory",
	"fate": "badge_star_dao"
}
## Painted UiSymbols icon IDs for all 6 Vitals tiles (R-2: painted HUD/talent/brass icons, zero sym_* stickers).
const VITAL_SYM_IDS := {
	"health": "tp_can_cot",
	"linh_luc": "cultivation",
	"than_thuc": "tp_than_hon",
	"vitality": "lifespan",
	"dan_doc": "badge_lock_brass",
	"backlash": "tp_dao_tam",
	"heart_demon": "tp_dao_tam"
}
## Painted asset specifiers for Combat Numbers groups (R-2 / R-4: real ward/Jian/DaoWayIcons medallions).
const COMBAT_GROUP_ICONS := {
	"Defence": "ward:golden_light_shield",
	"Offence": "badge_combat_jian",
	"Sustain": "atlas:statc_health_regen_pct_small",
	"Resistances": "ward:resist"
}
## Painted ward and DaoWayIcons atlas medallions per Combat Numbers stat key (verified in icons.json & assets/icons/wards/).
const COMBAT_STAT_ART := {
	"ward_pts": "ward:common_ward",
	"ward_layer": "ward:thousand_layer_cloud",
	"block": "atlas:statc_block_rating_small",
	"body_shield": "ward:black_tortoise_shell",
	"evade": "atlas:statc_evade_pct_small",
	"soul_res": "ward:soul_guarding_lamp",
	"crit": "atlas:statc_crit_chance_pct_small",
	"crit_mult": "atlas:statc_crit_damage_pct_small",
	"hregen": "atlas:statc_health_regen_pct_small",
	"atk": "atlas:statc_attack_pct_small",
	"def": "atlas:statc_defense_pct_small",
	"speed": "atlas:statc_art_speed_pct_small",
	"penetration": "atlas:statc_resist_pen_pct_small",
	"hp": "atlas:statc_khi_huyet_pct_small",
	"qi": "atlas:statc_linh_luc_pct_small",
	"than_thuc": "atlas:statc_than_thuc_pct_small",
	"rating": "rating"
}
## Verified `icons.json` resistance medallion keys for typed combat resistances.
const RESIST_ATLAS_KEYS := {
	"fire": "statc_resist_pct__fire_small",
	"hoa": "statc_resist_pct__fire_small",
	"ice": "statc_resist_pct__cold_small",
	"cold": "statc_resist_pct__cold_small",
	"bang": "statc_resist_pct__cold_small",
	"thunder": "statc_resist_pct__lightning_small",
	"lightning": "statc_resist_pct__lightning_small",
	"loi": "statc_resist_pct__lightning_small",
	"light": "statc_resist_pct__light_small",
	"quang": "statc_resist_pct__light_small",
	"physical": "statc_resist_pct__physical_small",
	"force": "statc_resist_pct__force_small",
	"soul": "statc_soul_res_pct_small"
}
const RESIST_ELEM_SLUGS := {
	"metal": "kim", "kim": "kim",
	"wood": "moc", "moc": "moc",
	"water": "thuy", "thuy": "thuy",
	"fire": "hoa", "hoa": "hoa",
	"earth": "tho", "tho": "tho",
	"ice": "bang", "cold": "bang", "bang": "bang",
	"thunder": "loi", "lightning": "loi", "loi": "loi",
	"wind": "phong", "phong": "phong",
	"light": "quang", "quang": "quang",
	"dark": "am", "shadow": "am", "am": "am",
	"chaos": "hon_don", "hon_don": "hon_don"
}
const VERB_GROUP_ICONS := {
	"social": "bubble_people",
	"favour": "sym_reputation",
	"conflict": "status_combat",
	"bond": "win_relationships"
}
const CRAFT_ICONS := {
	"luyen_khi": "sym_forge",
	"khi_dao": "sym_forge",
	"dan_dao": "sym_alchemy",
	"phu_dao": "sym_talisman",
	"tran_dao": "sym_formation",
	"linh_thuc": "sym_herb"
}
## Concise tile labels for Vitals (full Hán-Việt labels & formulas stay in TooltipLayer).
const VITAL_SHORT_LABELS := {
	"health": "Health",
	"linh_luc": "Linh lực",
	"than_thuc": "Thần thức",
	"vitality": "Vitality",
	"dan_doc": "Pill toxicity",
	"backlash": "Heart demon"
}
## Tie kinds that map to hostile / friendly parchment link colours (Art Bible Section 4).
const HOSTILE_TIES := ["feud", "enmity"]
const FRIENDLY_TIES := ["friend", "kin", "master", "disciple", "dao_lu", "ket_nghia", "companion"]
## Roman numerals for tiered talent micro-badges (Art Bible s7.6).
const ROMAN_TIERS := ["", "I", "II", "III", "IV", "V"]
## Layout height threshold below which non-compact Overview trims portrait height (e.g. 125% scale at 1080p -> 864 px).
const MID_LAYOUT_H := 920.0
const _RefiningWindow = preload("res://src/ui/windows/refining_window.gd")
const _Preflight = preload("res://src/ui/windows/build_preflight_strip.gd")
const _PreflightAnalyzer = preload("res://src/gameplay/combat/fight/build_preflight_analyzer.gd")
const _QCommon = preload("res://src/gameplay/session/query_common.gd")
const _LineageTreeCanvas = preload("res://src/ui/widgets/lineage_tree_canvas.gd")
const PORTRAIT_H_FULL := 266.0
const PORTRAIT_H_MID := 228.0
const PORTRAIT_H_COMPACT := 118.0

static var _talent_tier_cache: Dictionary = {}  # trait id -> {tier_name_lower -> tier int} (injected via GameQuery/GameData)
static var _icon_fallback_cache: Dictionary = {}  # path -> Texture2D (or null) for disk-loaded icons
static var _history_vi_to_id: Dictionary = {}  # authored world_history VI text -> authored event id (for EN/localized Recent History)
static var _history_vi_indexed: bool = false

## Optional live [GameData] reference (injected by MapScreen; falls back to [Loc]'s bound GameData when unset).
var gd: GameData = null
## The lifespan share left under which the age line warns (hud.md lifespan_warn_share).
var lifespan_warn_share: float = 0.1
## Optional layout height override (<= 0 reads the viewport height); used by tests and layout callers.
var layout_h: float = 0.0
## Reduced motion flag (also checks OS accessibility setting via [method is_reduced_motion]).
var reduced_motion: bool = false
## Colourblind palette flag propagated from [PlayerSettings] (honoured by element emblems & semantic deltas).
var colourblind: bool = false
## Optional injectable OS reduced-motion probe returning tri-state int (-1, 0, 1).
var os_reduce_animation_probe: Callable = Callable()
## Optional read-only sustain telemetry reader: func() -> Dictionary (GameQuery.combat_sustain_telemetry).
var sustain_reader: Callable = Callable()
## Optional read-only on-demand 24-fight benchmark reader: func(samples: int) -> Dictionary (GameQuery.benchmark_vs_reference).
var benchmark_reader: Callable = Callable()
## Optional read-only breakthrough attempt quote reader: func(opts: Dictionary) -> Dictionary (GameQuery.breakthrough_attempt_quote).
var breakthrough_quote_reader: Callable = Callable()
## Optional read-only paginated biography reader: func(pid: String, opts: Dictionary) -> Dictionary (GameQuery.biography).
var biography_reader: Callable = Callable()
## Optional read-only Biography v2 reader: func(pid: String, opts: Dictionary) -> Dictionary (GameQuery.character_biography_v2).
var biography_v2_reader: Callable = Callable()
## True when the host session is in detached Observer Mode (omits Interact tab, defaults NPC sheet to Biography).
var observer_mode: bool = false
## True when sandbox interventions are latched on the active session.
var sandbox_mode: bool = false

const BLIND_AUTO_ARM_HELPER := "Applies to Blind fights only; Foreseen & Ambush fights always start SAFE on Fight Preparation."
const GUARD_PRESETS := [
	{
		"id": "emergency",
		"label": "Emergency — Own Health <= 50%",
		"guard_spec": [{"read": "own.hp_share", "op": "<=", "value": 0.50}]
	},
	{
		"id": "desperate",
		"label": "Desperate — Own Health <= 30%",
		"guard_spec": [{"read": "own.hp_share", "op": "<=", "value": 0.30}]
	},
	{
		"id": "low_power",
		"label": "Low Power — Own Spiritual Power <= 50%",
		"guard_spec": [{"read": "own.qi_share", "op": "<=", "value": 0.50}]
	},
	{
		"id": "ward",
		"label": "Ward — Own Health <= 60%",
		"guard_spec": [{"read": "own.hp_share", "op": "<=", "value": 0.60}]
	},
	{
		"id": "finisher",
		"label": "Finisher — Foe Health <= 35%",
		"guard_spec": [{"read": "foe.hp_share", "op": "<=", "value": 0.35}]
	},
	{
		"id": "opener",
		"label": "Opener — Fight Time >= 0 s",
		"guard_spec": [{"read": "fight.time", "op": ">=", "value": 0.0}]
	},
]
const GUARD_READ_OPTIONS := [
	{"read": "own.hp_share", "label": "Own Health %", "is_pct": true, "step": 0.10, "min": 0.05, "max": 1.00},
	{"read": "own.qi_share", "label": "Own Spiritual Power %", "is_pct": true, "step": 0.10, "min": 0.05, "max": 1.00},
	{"read": "foe.hp_share", "label": "Foe Health %", "is_pct": true, "step": 0.10, "min": 0.05, "max": 1.00},
	{"read": "fight.time", "label": "Fight Time (s)", "is_pct": false, "step": 2.0, "min": 0.0, "max": 60.0},
	{"read": "own.cleansable", "label": "Cleansable Debuffs", "is_pct": false, "step": 1.0, "min": 1.0, "max": 10.0},
]

var _chooser_slot: Dictionary = {}  # the slot whose chooser is open ({slot, index}), {} when none
var _armed: bool = false  # the breakthrough confirm is armed
var _bt_use_talisman: bool = true  # Breakthrough Preview pha_canh toggle (defaults ON on first pill attempt)
var _bt_talisman_synced: bool = false
var _bt_burn_life: bool = false  # Cap #23 (Thiêu Thọ Phá Cảnh) retry toggle — always defaults OFF
var _tk_pool_open: bool = false  # the tribulation boss pool preview is expanded inside Bottleneck
var _tab: String = "overview"  # the open tab (TABS)
var _trigger_held: bool = false  # a trigger already stepped a tab and has not been released
var _event_locked: bool = false  # an event waits (timed verbs lock); `locked` also covers look-only
var _active_verb: String = ""  # verb id whose inline picker / confirm panel is open ("" when none)
var _verb_params: Dictionary = {}  # in-progress parameter selections for _active_verb
var _armed_natal_outbound: Dictionary = {}  # {pid, verb, params, text} when selling/gifting Natal item
var _guard_inspector_open: bool = false  # collapsible Guard & Phù Bảo Inspector in CombatTab
var _inspected_talisman_key: String = ""  # "phu_bao" or combat template_id currently inspected
var _custom_guard_preds: Array = [{"read": "own.hp_share", "op": "<=", "value": 0.50}]
var _custom_guard_combinator: String = "AND"
var _formation_preset_slot: String = "foreseen"  # "foreseen" | "ambush" (guidance-layer.md Rule 6 / W6 dual diagram presets)
var _art_guard_presets: Dictionary = {}  # regular art_id -> curated guard preset id
var _plain_row_order: Array[String] = []  # ordered regular art IDs for Plain-Row priority
var _benchmark_result: Dictionary = {}
var _benchmark_busy: bool = false
var _sample_spar_include_consumables: bool = false  # false = Pure-Arena default; true = Zero-Consume Prep Sandbox
var _focused_art_guard_id: String = ""  # art_id highlighted by focus_art_guard() from FightScreen Autopsy
var _tracked_player_id: String = ""
var _tracked_realm_index: int = -1
var _tracked_stage: int = -1
var _tracked_level: int = -1
var _tracked_layer: int = -1
var _session_ref: GameSession = null
var _bio_page: int = 1
var _bio_page_size: int = 25
var _bio_chapter_filter: String = "all"
var _bio_search_query: String = ""
var _bio_ties_page: int = 1
var _bio_ties_page_size: int = 10
var _bio_lineage_expanded: bool = false
var _bio_ties_expanded: bool = false
var _bio_lineage_user_toggled: bool = false
var _bio_ties_user_toggled: bool = false
var _bio_new_entries: int = 0
var _bio_pinned_event_id: String = ""
var _bio_pinned_scroll_y: int = 0
var _bio_row_anchors: Dictionary = {}
var _bio_cached_data: Dictionary = {}
var _bio_v2_cached_data: Dictionary = {}
var _bio_lineage_filter_mode: String = "all"
var _watched_override: Dictionary = {}  # pid -> bool
var _observer_busy: bool = false
var _header_portrait_tex: Texture2D = null


func _exit_tree() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)


## True when Reduced Motion is active via settings or OS accessibility query.
func is_reduced_motion() -> bool:
	return _UI.is_reduced_motion(reduced_motion, os_reduce_animation_probe)


## Updates the reduced-motion preference for breakthrough celebration overlays.
func set_reduced_motion(on: bool) -> void:
	reduced_motion = on


## Applies accessibility settings from [PlayerSettings].
func apply_player_settings(settings: PlayerSettings) -> void:
	if settings == null:
		return
	reduced_motion = bool(settings.value("reduced_motion"))
	colourblind = str(settings.value("colourblind")) == "red_green"


## Binds a read-only [GameSession] reference for live [method GameQuery.biography] pagination,
## Observer Mode detection, and [method GameSession.pending_blocker] detach-lock checks (ADR-0006).
func bind_session_context(s: GameSession) -> void:
	_session_ref = s
	if s != null:
		observer_mode = s.is_observer_mode()
		sandbox_mode = s.is_sandbox_mode()
	else:
		observer_mode = false
		sandbox_mode = false


## Explicitly sets Observer / Sandbox presentation flags when no [GameSession] is bound directly.
func set_observer_context(is_observer: bool, is_sandbox: bool = false) -> void:
	observer_mode = is_observer
	sandbox_mode = is_sandbox


## True when this character sheet is currently operating in Observer Mode.
func is_observer_mode_active() -> bool:
	return _is_observer_context(view)


## Refreshes paginated Life Biography data via [method GameQuery.biography] for the current subject.
## Safe in both Mortal Play and detached Observer Mode (`s.player == null`).
func refresh_biography(s: GameSession = null, opts: Dictionary = {}) -> Dictionary:
	if s != null:
		bind_session_context(s)
	if opts.has("page"):
		_bio_page = maxi(1, int(opts.get("page", 1)))
	if opts.has("query"):
		_bio_search_query = str(opts.get("query", "")).strip_edges()
	if opts.has("filter"):
		var raw_f: String = str(opts.get("filter", "")).strip_edges()
		_bio_chapter_filter = raw_f if raw_f != "" else "all"
	var pid: String = str(view.get("id", "")).strip_edges()
	if pid == "":
		return {}
	_bio_cached_data = _query_biography(pid, opts)
	if _tab == "biography" and not view.is_empty():
		var keep_anchor: String = _bio_pinned_event_id
		var keep_scroll: int = _bio_pinned_scroll_y
		super.show_view(view, "", _event_locked)
		if keep_anchor != "" and _bio_row_anchors.has(keep_anchor):
			var anchor_ctl: Control = _bio_row_anchors[keep_anchor] as Control
			if anchor_ctl != null and is_instance_valid(anchor_ctl):
				scroll.set_deferred("scroll_vertical", int(anchor_ctl.position.y))
		elif keep_scroll > 0 and _bio_new_entries > 0:
			scroll.set_deferred("scroll_vertical", keep_scroll)
	return _bio_cached_data.duplicate(true)


## Updates the confirmed Observer Watchlist state for cultivator [param pid] from session state
## (no optimistic local flipping before confirmation).
func set_observer_watched_state(pid: String, watched: bool) -> void:
	var clean: String = pid.strip_edges()
	if clean == "":
		return
	_watched_override[clean] = watched
	if not view.is_empty() and str(view.get("id", "")).strip_edges() == clean:
		view["observer_watched"] = watched
		var watch_btn: Button = find_child("ObserverWatchBtn", true, false) as Button
		if watch_btn != null and is_instance_valid(watch_btn):
			watch_btn.text = _tf("ui.observer.watching", "Watching") if watched else _tf("ui.observer.watch", "Watch")
			watch_btn.set_pressed_no_signal(watched)
			_UI.style_tab_active(watch_btn, watched, 10.0, 4.0, true)
			watch_btn.accessibility_name = watch_btn.text
			_apply_observer_busy_state()
		else:
			super.show_view(view, "", _event_locked)


## Locks or unlocks Observer / God-Mode contextual sheet buttons while a background season tick
## is resolving (`TurnController.resolving == true`), matching the zero-queue safety contract.
func set_observer_busy(busy: bool) -> void:
	_observer_busy = busy
	_apply_observer_busy_state()


## Pinned Fast-Forward Reading for Life Biography: preserves current scroll by top visible event ID
## and increments the `"+N new entries"` jump-to-top badge on the Biography tab.
func notify_new_biography_entries(count: int) -> void:
	if count <= 0:
		return
	if _bio_new_entries == 0:
		_capture_bio_scroll_anchor()
	_bio_new_entries += count
	var badge: Button = body.find_child("BioNewEntriesBadge", true, false) as Button
	if badge != null and is_instance_valid(badge):
		var txt: String = _tf("ui.legends.new_entries_badge", "+{n} new entries", {"n": _bio_new_entries})
		badge.text = txt
		badge.accessibility_name = txt
		badge.visible = true


## Returns the count of buffered fast-forward biography entries awaiting refresh.
func pending_new_biography_entries() -> int:
	return _bio_new_entries


static func _resolve_realm_index(v: Dictionary) -> int:
	return UiSymbols.realm_index_of(v)


static func _set_btn_icon(b: Button, sym_id: String, px: int = 16, cb: bool = false, sep: int = 5) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id, cb)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _add_sym_icon(
	parent: Control, sym_id: String, px: int = 16, cb: bool = false, node_name: String = ""
) -> TextureRect:
	if sym_id == "":
		return null
	var t: Texture2D = UiSymbols.tex(sym_id, cb)
	if t == null:
		return null
	var tr: TextureRect = _UI.tex_rect(
		parent, t, Vector2(px, px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, node_name
	)
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


static func _resolve_painted_ref(ref: String, cb: bool = false) -> Texture2D:
	if ref == "":
		return null
	if ref.begins_with("atlas:"):
		return DaoWayIcons.atlas_texture(ref.trim_prefix("atlas:"))
	if ref.begins_with("res://"):
		return Illustrated.tex(ref)
	return UiSymbols.tex(ref, cb)


static func _combat_group_texture(grp_id: String, cb: bool = false) -> Texture2D:
	var ref: String = str(COMBAT_GROUP_ICONS.get(grp_id, "badge_combat_jian"))
	var t: Texture2D = _resolve_painted_ref(ref, cb)
	return t if t != null else UiSymbols.tex("badge_combat_jian", cb)


static func _combat_stat_texture(k: String, cb: bool = false) -> Texture2D:
	if COMBAT_STAT_ART.has(k):
		var t: Texture2D = _resolve_painted_ref(str(COMBAT_STAT_ART[k]), cb)
		if t != null:
			return t
	if k.begins_with("resist:"):
		var sub: String = k.substr(7).strip_edges().to_lower()
		if RESIST_ATLAS_KEYS.has(sub):
			var at: Texture2D = DaoWayIcons.atlas_texture(str(RESIST_ATLAS_KEYS[sub]))
			if at != null:
				return at
		if RESIST_ELEM_SLUGS.has(sub):
			var eslug: String = str(RESIST_ELEM_SLUGS[sub])
			var et: Texture2D = RosewoodTheme.element_icon_texture(eslug, cb)
			if et != null:
				return et
		var rt: Texture2D = DaoWayIcons.atlas_texture("statc_resist_pct_small")
		if rt != null:
			return rt
		return UiSymbols.tex("ward:resist", cb)
	var fb: Texture2D = UiSymbols.tex("ward:shield", cb)
	return fb if fb != null else UiSymbols.tex("badge_combat_jian", cb)


static func _verb_icon_id(vd: Dictionary) -> String:
	var vid: String = str(vd.get("id", "")).to_lower()
	match vid:
		"trade", "haggle":
			return "bubble_market"
		"gift":
			return "lt"
		"teach", "ask_history":
			return "sym_scroll"
		"help", "repay":
			return "sym_reputation"
		"wager":
			return "sym_odds"
		"spar", "challenge", "provoke":
			return "status_combat"
		"threaten":
			return "status_warn"
		"declare_enmity":
			return "tie_enmity"
		"companion", "dao_lu", "ket_nghia", "swear_brotherhood":
			return "win_relationships"
		"greet", "chat", "share_tea", "ask_about":
			return "bubble_people"
	return str(VERB_GROUP_ICONS.get(str(vd.get("group", "social")), "bubble_people"))


static func _talent_grade_color(grade: String, cb: bool = false) -> Color:
	var g: String = grade.strip_edges().to_lower()
	if g.contains("thiên") or g.contains("thánh") or g.contains("cực") or g.contains("heaven"):
		return RosewoodTheme.rarity_color_paper(4, cb)
	if g.contains("thượng") or g.contains("high") or g.contains("superior"):
		return RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if cb else RosewoodTheme.SEMANTIC_GOOD_PAPER
	if g.contains("trung") or g.contains("mid"):
		return Illustrated.GILT
	return Color(Illustrated.INK, 0.72)


static func _talent_grade_rank(grade: String) -> int:
	var g: String = grade.strip_edges().to_lower()
	if g == "":
		return -1
	if g.contains("thiên") or g.contains("thánh") or g.contains("heaven"):
		return 4
	if g.contains("cực") or g.contains("supreme") or g.contains("extreme") or g.contains("peerless"):
		return 3
	if g.contains("thượng") or g.contains("high") or g.contains("superior"):
		return 2
	if g.contains("trung") or g.contains("mid") or g.contains("average"):
		return 1
	if g.contains("hạ") or g.contains("low") or g.contains("inferior"):
		return 0
	return -1


## Formats a compact-mode Thiên Phú grade note with signed direction arrow (`↑` / `↓`).
## Evaluates signed `bonus` first (then `value - base` when `bonus == 0` and `base` is set),
## falling back to directional grade-rank comparison only when numeric delta is zero.
static func _compact_talent_note(t: Dictionary) -> String:
	var eff_grade_s: String = str(t.get("grade", "")).strip_edges()
	var gd_text: String = str(t.get("grade_display", eff_grade_s)).strip_edges()
	var base_note: String = eff_grade_s if eff_grade_s != "" else gd_text
	var bonus_v: int = int(t.get("bonus", 0))
	var delta_dir: int = 0
	if bonus_v < 0:
		delta_dir = -1
	elif bonus_v > 0:
		delta_dir = 1
	elif t.has("base") and t.has("value"):
		var diff: float = float(t.get("value", 0.0)) - float(t.get("base", 0.0))
		if diff < -1e-6:
			delta_dir = -1
		elif diff > 1e-6:
			delta_dir = 1
	if delta_dir == 0:
		var orig_grade_s: String = str(t.get("base_grade", "")).strip_edges()
		if orig_grade_s != "" and eff_grade_s != "" and orig_grade_s != eff_grade_s:
			var eff_rank: int = _talent_grade_rank(eff_grade_s)
			var orig_rank: int = _talent_grade_rank(orig_grade_s)
			if eff_rank >= 0 and orig_rank >= 0 and eff_rank != orig_rank:
				delta_dir = 1 if eff_rank > orig_rank else -1
	if delta_dir > 0:
		return base_note + " ↑"
	if delta_dir < 0:
		return base_note + " ↓"
	return base_note


func _icon_row(
	label: String,
	value: String,
	sym_id: String,
	tip: Variant = null,
	parent: Control = null,
	val_col: Variant = null
) -> HBoxContainer:
	var target: Control = parent if parent != null else body
	var r := HBoxContainer.new()
	r.add_theme_constant_override(&"separation", 6)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lbl_box := _UI.hbox(r, 5, "RowLabelGroup")
	lbl_box.custom_minimum_size = Vector2(170, 0)
	lbl_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add_sym_icon(lbl_box, sym_id, 16, colourblind, "RowIcon")
	var l := _UI.wlbl(lbl_box, label, 0, null, &"", "", true)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v_lbl := _UI.wlbl(r, value, 0, val_col, &"", "", true)
	v_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	v_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tip != null:
		_UI.ctl(
			r, {"tip": tip, "mf": Control.MOUSE_FILTER_STOP, "fm": Control.FOCUS_ALL, "a11y": "%s %s" % [label, value]}
		)
	target.add_child(r)
	return r


## Fires a non-blocking additive realm/stage breakthrough celebration over the character sheet.
## Major realm breakthroughs trigger a grand Golden Dao-Lotus shockwave with calligraphy gold aura;
## minor stage breakthroughs trigger a crisp jade-gold qi-bloom pulse.
func play_breakthrough_celebration(is_major_realm: bool = false) -> Control:
	var rm: bool = is_reduced_motion()
	if is_major_realm:
		return NonCombatVfxFx.play_radial_celebration(
			self,
			Vector2(0.56, 0.30),
			Color(0.95, 0.76, 0.28, 1.0),
			NonCombatVfxFx.TEX_LOTUS_BLOOM,
			rm,
			"NonCombatVfxBreakthroughMajor",
			true
		)
	return NonCombatVfxFx.play_radial_celebration(
		self,
		Vector2(0.56, 0.30),
		Color(0.36, 0.84, 0.62, 1.0),
		NonCombatVfxFx.TEX_JADE_RAIN,
		rm,
		"NonCombatVfxBreakthroughMinor",
		false
	)


## Returns the currently active Formation Diagram preset slot ("foreseen" or "ambush").
func formation_preset_slot() -> String:
	return _formation_preset_slot


## Switches the Formation Diagram editor between "foreseen" and "ambush" presets and rebuilds in place.
func set_formation_preset_slot(slot: String) -> void:
	var norm: String = "ambush" if slot.strip_edges().to_lower() == "ambush" else "foreseen"
	if _formation_preset_slot == norm:
		return
	_formation_preset_slot = norm
	_sel_node = 0
	if not view.is_empty():
		_rebuild_keep("formation")


## Enriches a pure-peek [method GameQuery.character] view with [method GameQuery.refining_view] data (ADR-0006):
## player sheet gains Khí Đạo crafter + Natal badge metadata; NPC sheet gains player bound/Natal outbound trade guards.
static func enrich_from_refining(char_view: Dictionary, ref_view: Dictionary) -> Dictionary:
	if char_view.is_empty() or ref_view.is_empty():
		return char_view
	var out: Dictionary = char_view.duplicate(true)
	var natal: Dictionary = Dictionary(ref_view.get("natal", {})).duplicate(true)
	var natal_id: String = str(natal.get("natal_item_id", ""))
	var natal_seasons: int = int(natal.get("natal_seasons", 0))
	var natal_paused: bool = bool(natal.get("natal_paused", false))
	var natal_pct: float = float(natal.get("natal_bonus_pct", 0.0))
	if bool(out.get("is_player", true)):
		out["refining_crafter"] = Dictionary(ref_view.get("crafter", {})).duplicate(true)
		out["natal"] = natal
		for raw_g in Array(out.get("gear", [])):
			if raw_g is Dictionary:
				var g: Dictionary = raw_g as Dictionary
				var is_n: bool = natal_id != "" and str(g.get("id", "")) == natal_id
				g["is_natal"] = is_n
				if is_n:
					g["natal_seasons"] = natal_seasons
					g["natal_paused"] = natal_paused
					g["natal_bonus_pct"] = natal_pct
	else:
		var person: Dictionary = Dictionary(out.get("person", {}))
		var vb: Dictionary = Dictionary(person.get("verbs", {}))
		if not vb.is_empty():
			vb["player_natal_item_id"] = natal_id
			vb["player_natal_seasons"] = natal_seasons
			vb["player_natal_bonus_pct"] = natal_pct
			var bound_ids: Dictionary = {}
			for raw_a in Array(ref_view.get("artifacts", [])):
				if raw_a is Dictionary and bool((raw_a as Dictionary).get("bound", false)):
					bound_ids[str((raw_a as Dictionary).get("item_id", ""))] = true
			for raw_m in Array(ref_view.get("materials", [])):
				if raw_m is Dictionary and bool((raw_m as Dictionary).get("bound", false)):
					bound_ids[str((raw_m as Dictionary).get("item_id", ""))] = true
			for list_key in ["giftable_items", "player_sellable"]:
				for raw_it in Array(vb.get(list_key, [])):
					if raw_it is Dictionary:
						var iid: String = str((raw_it as Dictionary).get("id", ""))
						if bound_ids.has(iid):
							(raw_it as Dictionary)["bound"] = true
						if natal_id != "" and iid == natal_id:
							(raw_it as Dictionary)["is_natal"] = true
			person["verbs"] = vb
			out["person"] = person
	return out


## Enriches a pure-peek [method GameQuery.character] view with [method GameQuery.talismans] and
## [method GameQuery.talisman_pouch] data (ADR-0006) for CombatTab pouch/inspector and Breakthrough Preview.
static func enrich_from_talismans(
	char_view: Dictionary, tal_view: Dictionary, pouch_view: Dictionary, inv_view: Dictionary = {}
) -> Dictionary:
	if char_view.is_empty() or not bool(char_view.get("is_player", true)):
		return char_view
	var out: Dictionary = char_view.duplicate(true)
	var pouch: Dictionary = (
		pouch_view.duplicate(true)
		if not pouch_view.is_empty()
		else Dictionary(tal_view.get("pouch", {})).duplicate(true)
	)
	if pouch.is_empty():
		return out
	var owned_combat: Array = []
	var slotted_set: Dictionary = {}
	for raw_sc in Array(pouch.get("slotted_combat", [])):
		if raw_sc is Dictionary:
			slotted_set[str((raw_sc as Dictionary).get("template", ""))] = true
	var p_realm: int = int(tal_view.get("realm_index", out.get("realm_index", 0)))
	for raw_tpl in Array(tal_view.get("templates", [])):
		if not (raw_tpl is Dictionary):
			continue
		var t: Dictionary = raw_tpl as Dictionary
		var cat: String = str(t.get("category", ""))
		if cat != "slotted_combat" and not bool(t.get("dual_use_combat", false)):
			continue
		var obt: Dictionary = Dictionary(t.get("owned_by_tier", {}))
		var best_tier: int = -1
		var best_qty: int = 0
		for tk in obt.keys():
			var ti: int = int(tk)
			var q: int = int(obt[tk])
			if q > 0 and (str(t.get("tier_mode", "scaled")) == "fixed" or ti <= p_realm):
				if ti > best_tier:
					best_tier = ti
					best_qty = q
		if best_tier >= 0:
			owned_combat.append(
				{
					"template": str(t.get("id", "")),
					"name": str(t.get("name", t.get("id", ""))),
					"tier": best_tier,
					"owned_qty": best_qty,
					"element": str(t.get("element", "")),
					"slotted": slotted_set.has(str(t.get("id", "")))
				}
			)
	var owned_pbs: Array = []
	var slotted_pb_id: String = str(Dictionary(pouch.get("slotted_phu_bao", {})).get("item_id", ""))
	if slotted_pb_id != "":
		var spb: Dictionary = Dictionary(pouch.get("slotted_phu_bao", {})).duplicate(true)
		spb["slotted"] = true
		owned_pbs.append(spb)
	for raw_it in Array(inv_view.get("items", [])):
		if not (raw_it is Dictionary):
			continue
		var it: Dictionary = raw_it as Dictionary
		var iid: String = str(it.get("id", ""))
		if (
			(bool(it.get("is_phu_bao", false)) or str(it.get("template", "")) == "phu_bao")
			and iid != ""
			and iid != slotted_pb_id
		):
			owned_pbs.append(
				{
					"item_id": iid,
					"name": str(it.get("name", "Talisman Treasure")),
					"tier": int(it.get("tier", 2)),
					"charges": int(it.get("charges", 3)),
					"max_charges": int(it.get("max_charges", 3)),
					"slotted": false
				}
			)
	pouch["owned_combat"] = owned_combat
	pouch["owned_phu_baos"] = owned_pbs
	pouch["realm_index"] = p_realm
	pouch["blocker"] = Dictionary(tal_view.get("blocker", {})).duplicate(true)
	out["talisman_pouch"] = pouch
	return out


## Enriches a pure-peek [method GameQuery.character] view with deterministic Tier-4 Pre-Flight
## findings ([method BuildPreflightAnalyzer.analyze]) covering E7, E8, E9, and E10.
static func enrich_from_preflight(
	char_view: Dictionary, character: Variant, gd: GameData, db: Variant = null, sheet: StatSheet = null
) -> Dictionary:
	if char_view.is_empty():
		return char_view
	var out: Dictionary = char_view.duplicate(true)
	out["preflight"] = _PreflightAnalyzer.analyze(character, gd, db, sheet)
	return out


## Enriches a pure-peek [method GameQuery.character] view with [method GameQuery.combat_sustain_telemetry] output.
static func enrich_from_sustain(char_view: Dictionary, sustain: Dictionary) -> Dictionary:
	if char_view.is_empty() or sustain.is_empty():
		return char_view
	var out: Dictionary = char_view.duplicate(true)
	out["sustain_telemetry"] = sustain.duplicate(true)
	return out


func _tf(key: String, fallback: String, params: Dictionary = {}) -> String:
	var l: Loc = _loc()
	if l != null:
		if l.has_key(key):
			return l.t(key, params)
		return l.substitute_tokens(fallback, params) if not params.is_empty() else fallback
	var out: String = fallback
	for pk in params:
		out = out.replace("{%s}" % str(pk), str(params[pk]))
	return out


## Updates the Benchmark button busy state while `BackgroundCall` simulates fights off-thread.
func set_benchmark_busy(on: bool) -> void:
	_benchmark_busy = on
	var btn: Button = find_child("CharBenchmarkBtn", true, false) as Button
	if btn != null and is_instance_valid(btn):
		btn.disabled = on or locked
		btn.text = (
			_tf("ui.dao_do.benchmark_running", "Running benchmark...")
			if on
			else _tf("ui.char.benchmark_btn", "Benchmark (24 Fights)")
		)


## True while an asynchronous arena benchmark is running.
func is_benchmark_busy() -> bool:
	return _benchmark_busy


## Runs the on-demand 24-fight arena benchmark (`GameQuery.benchmark_vs_reference`) and refreshes the Combat tab.
func run_benchmark(samples: int = 24) -> Dictionary:
	if _benchmark_busy:
		return {}
	var n: int = maxi(1, samples)
	if benchmark_reader.is_valid():
		var raw: Variant = benchmark_reader.call(n)
		if raw is Dictionary:
			var rd: Dictionary = raw as Dictionary
			if bool(rd.get("_async", false)):
				set_benchmark_busy(true)
				return {}
			if rd.is_empty():
				return {}
			show_benchmark_result(rd)
			return _benchmark_result
	set_benchmark_busy(true)
	action_requested.emit("benchmark_vs_reference", [n])
	return {}


## Displays a pre-computed [method GameQuery.benchmark_vs_reference] result dictionary on the Combat tab.
func show_benchmark_result(res: Dictionary) -> void:
	_benchmark_busy = false
	_benchmark_result = res.duplicate(true)
	if not view.is_empty() and _tab == "combat":
		_rebuild_keep("combat")


## True when a Phù Bảo guard specification is empty or always-true/trivial (`Fight Time >= 0 s`,
## `Own Health <= 100%`, `Foe Health <= 100%`; design/ux/talisman-screen.md §5.7).
static func is_trivial_guard(guard_spec: Array) -> bool:
	if guard_spec.is_empty():
		return true
	var all_trivial: bool = true
	for raw_p in guard_spec:
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var rk: String = str(p.get("read", p.get("lhs", ""))).strip_edges().to_lower()
		var op: String = str(p.get("op", "")).strip_edges()
		var val: float = float(p.get("value", p.get("rhs", 0.0)))
		var is_triv: bool = false
		if (rk == "fight.time" or rk == "fight_time") and (op == ">=" or op == ">") and val <= 0.0 + 1e-6:
			is_triv = true
		elif (rk in ["own.hp_share", "foe.hp_share"]) and op == "<=" and val >= 1.0 - 1e-6:
			is_triv = true
		elif (rk in ["own_health_pct", "foe_health_pct"]) and op == "<=" and val >= 100.0 - 1e-6:
			is_triv = true
		if not is_triv:
			all_trivial = false
	return all_trivial


static func _tr(key: String, loc: Loc) -> String:
	return loc.t(key) if loc != null else key


## Formats a guard specification array into a single-line human summary.
static func format_guard_spec(guard_spec: Array, combinator: String = "AND", loc_override: Loc = null) -> String:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if guard_spec.is_empty():
		return _tr("ui.char.guard.none", loc)
	var parts: PackedStringArray = PackedStringArray()
	for raw_p in guard_spec:
		if not (raw_p is Dictionary):
			continue
		var p: Dictionary = raw_p as Dictionary
		var rk: String = str(p.get("read", p.get("lhs", "")))
		var op: String = str(p.get("op", "<="))
		var val: float = float(p.get("value", p.get("rhs", 0.0)))
		match rk:
			"own.hp_share":
				parts.append("%s %s %d%%" % [_tr("ui.char.guard.stat.own_hp", loc), op, roundi(val * 100.0)])
			"own_health_pct":
				parts.append("%s %s %d%%" % [_tr("ui.char.guard.stat.own_hp", loc), op, roundi(val)])
			"own.qi_share":
				parts.append("%s %s %d%%" % [_tr("ui.char.guard.stat.own_qi", loc), op, roundi(val * 100.0)])
			"own_qi_pct":
				parts.append("%s %s %d%%" % [_tr("ui.char.guard.stat.own_qi", loc), op, roundi(val)])
			"foe.hp_share":
				parts.append("%s %s %d%%" % [_tr("ui.char.guard.stat.foe_hp", loc), op, roundi(val * 100.0)])
			"foe_health_pct":
				parts.append("%s %s %d%%" % [_tr("ui.char.guard.stat.foe_hp", loc), op, roundi(val)])
			"fight.time", "fight_time":
				parts.append(
					(
						"%s %s %.0f %s"
						% [_tr("ui.char.guard.stat.fight_time", loc), op, val, _tr("ui.char.guard.unit_s", loc)]
					)
				)
			"own.cleansable":
				parts.append("%s %s %d" % [_tr("ui.char.guard.stat.own_cleansable", loc), op, roundi(val)])
			_:
				parts.append("%s %s %.2f" % [rk, op, val])
	var comb_s: String = _tr("ui.char.guard.comb_or", loc) if combinator == "OR" else _tr("ui.char.guard.comb_and", loc)
	return (" " + comb_s + " ").join(parts)


func _localize_archetype(raw: String) -> String:
	var s: String = raw.strip_edges()
	if s == "":
		return ""
	match TextNorm.fold(s):
		"kiem_tu", "kiem tu":
			return _t("ui.char.archetype.kiem_tu")
		"dan_su", "dan su":
			return _t("ui.char.archetype.dan_su")
		"the_tu", "the tu":
			return _t("ui.char.archetype.the_tu")
		"tran_su", "tran su":
			return _t("ui.char.archetype.tran_su")
		"linh_thuc_su", "linh thuc su":
			return _t("ui.char.archetype.linh_thuc_su")
		"phap_tu", "phap tu":
			return _t("ui.char.archetype.phap_tu")
		"tan_tu", "tan tu":
			return _t("ui.char.archetype.tan_tu")
	return _t_dyn(s)


func _localize_tie_kind(raw: String) -> String:
	match raw:
		"kin":
			return _t("ui.char.tie_kind.kin")
		"master":
			return _t("ui.char.tie_kind.master")
		"disciple":
			return _t("ui.char.tie_kind.disciple")
		"ket_nghia":
			return _t("ui.char.tie_kind.ket_nghia")
		"dao_lu":
			return _t("ui.char.tie_kind.dao_lu")
		"companion":
			return _t("ui.char.tie_kind.companion")
		"friend":
			return _t("ui.char.tie_kind.friend")
		"rival":
			return _t("ui.char.tie_kind.rival")
		"debt":
			return _t("ui.char.tie_kind.debt")
		"enmity":
			return _t("ui.char.tie_kind.enmity")
		"feud":
			return _t("ui.char.tie_kind.feud")
	return _t_dyn(raw)


func _guard_preset_label(pid: String, fallback: String) -> String:
	match pid:
		"emergency":
			return _t("ui.char.guard.preset.emergency")
		"desperate":
			return _t("ui.char.guard.preset.desperate")
		"low_power":
			return _t("ui.char.guard.preset.low_power")
		"ward":
			return _t("ui.char.guard.preset.ward")
		"finisher":
			return _t("ui.char.guard.preset.finisher")
		"opener":
			return _t("ui.char.guard.preset.opener")
	return _t_dyn(fallback)


func _guard_read_label(rk: String, fallback: String) -> String:
	match rk:
		"own.hp_share":
			return _t("ui.char.guard.read.own_hp_share")
		"own.qi_share":
			return _t("ui.char.guard.read.own_qi_share")
		"foe.hp_share":
			return _t("ui.char.guard.read.foe_hp_share")
		"fight.time":
			return _t("ui.char.guard.read.fight_time")
		"own.cleansable":
			return _t("ui.char.guard.read.own_cleansable")
	return _t_dyn(fallback)


## Expands or collapses the CombatTab Guard & Phù Bảo Inspector (for UI interaction and tests).
func set_guard_inspector_open(open: bool, target_key: String = "") -> void:
	_guard_inspector_open = open
	if target_key != "":
		_inspected_talisman_key = target_key
	if not view.is_empty():
		_rebuild_keep("formation")


## Opens the Combat tab, selects/scrolls to [param art_id], highlights its art slot or opens its guard inspector.
## Wired for FightScreen Autopsy `"Set guard / reorder ▸"` one-click jumps.
func focus_art_guard(art_id: String) -> void:
	var target: String = art_id.strip_edges()
	_focused_art_guard_id = target
	_tab = "combat"
	var pouch: Dictionary = view.get("talisman_pouch", {}) if view.get("talisman_pouch") is Dictionary else {}
	var is_pouch_target: bool = target == "phu_bao"
	if not is_pouch_target and target != "":
		for raw_sc in Array(pouch.get("slotted_combat", [])):
			if raw_sc is Dictionary and str((raw_sc as Dictionary).get("template", "")) == target:
				is_pouch_target = true
				break
	if is_pouch_target:
		_guard_inspector_open = true
		_inspected_talisman_key = target
	if not view.is_empty():
		super.show_view(view, "", _event_locked)
		var target_ctl: Control = null
		if is_pouch_target:
			target_ctl = find_child("GuardInspectorPanel", true, false) as Control
		if target_ctl == null and target != "":
			var slot_box: Control = find_child("ArtSlotBox_" + target, true, false) as Control
			if slot_box != null:
				target_ctl = slot_box.find_child("ArtGuardSelect_" + target, true, false) as Control
				if target_ctl == null:
					target_ctl = slot_box
		if target_ctl != null:
			_scroll_to_control_if_valid.call_deferred(target_ctl)
			focus_later(target_ctl)


func _scroll_to_control_if_valid(target_ctl: Control) -> void:
	if (
		target_ctl != null
		and is_instance_valid(target_ctl)
		and scroll != null
		and is_instance_valid(scroll)
		and scroll.is_ancestor_of(target_ctl)
	):
		scroll.ensure_control_visible(target_ctl)


## Returns the art ID currently focused by [method focus_art_guard] (`""` when none).
func focused_art_guard_id() -> String:
	return _focused_art_guard_id


## True when the Watch Sample Spar sandbox toggle includes combat belt & talismans (0 items consumed).
func sample_spar_include_consumables() -> bool:
	return _sample_spar_include_consumables


## True when Đạo Đồ Capability #23 (*Thiêu Thọ Phá Cảnh*) burn-lifespan retry is currently toggled ON.
func breakthrough_burn_life_enabled() -> bool:
	return _bt_burn_life


## Active tab key on the character sheet (e.g. `"overview"`, `"formation"`, `"fate"`, or `"interact"`).
func tab() -> String:
	return _tab


## The verb id whose inline picker or confirm panel is currently open ("" when none; for tests).
func active_verb() -> String:
	return _active_verb


## Opens tab [param key] (a TABS key or section/alias resolved via [method tab_of], e.g. `"fight"` -> `"combat"`).
func open_tab(key: String) -> void:
	key = tab_of(key)
	if key == "" or key == _tab:
		return
	_tab = key
	_chooser_slot = {}
	_armed = false
	_tk_pool_open = false
	_active_verb = ""
	_verb_params = {}
	_armed_natal_outbound = {}
	_sel_node = 0
	super.show_view(view, "", _event_locked)


## The tab that holds section or tab key [param section_key] ("" when none does).
static func tab_of(section_key: String) -> String:
	var key: String = section_key.strip_edges().to_lower()
	if key == "":
		return ""
	if key == "fight":
		return "combat"
	if key in ["biography", "lineage", "epitaph"]:
		return "biography"
	for t in TABS:
		if str(t[0]) == key or Array(t[2]).has(key):
			return str(t[0])
	return ""


## Switches to the tab owning [param key] if needed, then scrolls to and focuses section [param key].
func jump_to(key: String) -> void:
	var norm_key: String = key.strip_edges().to_lower()
	var t: String = tab_of(norm_key)
	if t != "" and t != _tab:
		_tab = t
		super.show_view(view, "", _event_locked)
	super.jump_to(norm_key)


## Window kind identifier for WindowHost routing (`"character"`).
func kind() -> String:
	return "character"


## Localized title for the character sheet (player or inspected NPC, with death suffix when deceased).
func window_title(v: Dictionary) -> String:
	var who: String = (
		_t("ui.map.character") if bool(v.get("is_player", true)) else str(v.get("name", _t("ui.map.person")))
	)
	return who + ("" if bool(v.get("alive", true)) else " (" + _t("ui.outliner.died") + ")")


## True while the window shows someone other than the player.
func shows_other() -> bool:
	return not bool(view.get("is_player", true)) and not view.is_empty()


## Opens the Interact tab and focuses its first live verb (the V key).
func jump_to_verbs() -> void:
	if shows_other():
		jump_to("verbs")


## The chooser state, for tests: {slot, index} or {}.
func chooser_open() -> Dictionary:
	return _chooser_slot.duplicate()


## True while the breakthrough confirm is armed.
func armed() -> bool:
	return _armed


## Focuses the active section tab on open rather than the bottom action bar so `[Inventory >]` never shows a stuck
## focus outline box on initial open while keeping full keyboard/gamepad navigation from the top tab strip.
func first_focus() -> Control:
	if not is_inside_tree() or not visible:
		return null
	var active_tab: Control = header.find_child("Tab_" + _tab, true, false) as Control
	if active_tab != null and active_tab.visible and active_tab.focus_mode != Control.FOCUS_NONE:
		return active_tab
	return null


## Clears cross-session character tab, chooser, verb picker, and confirm state on Load / New Game.
func reset_session() -> void:
	_chooser_slot.clear()
	_armed = false
	_bt_use_talisman = true
	_bt_talisman_synced = false
	_bt_burn_life = false
	_tk_pool_open = false
	_tab = "overview"
	_trigger_held = false
	_event_locked = false
	_active_verb = ""
	_verb_params.clear()
	_armed_natal_outbound.clear()
	_guard_inspector_open = false
	_inspected_talisman_key = ""
	_custom_guard_preds = [{"read": "own.hp_share", "op": "<=", "value": 0.50}]
	_custom_guard_combinator = "AND"
	_formation_preset_slot = "foreseen"
	_art_guard_presets.clear()
	_plain_row_order.clear()
	_benchmark_result.clear()
	_benchmark_busy = false
	_sample_spar_include_consumables = false
	_focused_art_guard_id = ""
	_sel_node = 0
	_active_board = null
	_tracked_player_id = ""
	_tracked_realm_index = -1
	_tracked_stage = -1
	_tracked_level = -1
	_tracked_layer = -1
	_session_ref = null
	observer_mode = false
	sandbox_mode = false
	_bio_page = 1
	_bio_chapter_filter = "all"
	_bio_search_query = ""
	_bio_ties_page = 1
	_bio_lineage_expanded = false
	_bio_ties_expanded = false
	_bio_lineage_user_toggled = false
	_bio_ties_user_toggled = false
	_bio_new_entries = 0
	_bio_pinned_event_id = ""
	_bio_pinned_scroll_y = 0
	_bio_row_anchors.clear()
	_bio_cached_data.clear()
	_watched_override.clear()
	_observer_busy = false
	_header_portrait_tex = null
	NonCombatVfxFx.cleanup_vfx_in(self)
	super.reset_session()


## Renders the character sheet from [param v], switching to the tab matching [param section] when supplied.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	if v.get("id", "") != view.get("id", "-"):
		_chooser_slot = {}
		_armed = false
		_tk_pool_open = false
		_active_verb = ""
		_verb_params = {}
		_armed_natal_outbound = {}
		_bt_talisman_synced = false
		_bt_burn_life = false
		_focused_art_guard_id = ""
		_guard_inspector_open = false
		_inspected_talisman_key = ""
		_art_guard_presets.clear()
		_plain_row_order.clear()
		_benchmark_result.clear()
		_benchmark_busy = false
		_bio_page = 1
		_bio_chapter_filter = "all"
		_bio_search_query = ""
		_bio_ties_page = 1
		_bio_lineage_expanded = false
		_bio_ties_expanded = false
		_bio_lineage_user_toggled = false
		_bio_ties_user_toggled = false
		_bio_new_entries = 0
		_bio_pinned_event_id = ""
		_bio_pinned_scroll_y = 0
		_bio_row_anchors.clear()
		_bio_cached_data.clear()
		if bool(v.get("is_player", true)):
			_tab = "overview"
		elif _is_detached_observer(v):
			_tab = "biography"
		else:
			_tab = "interact"
	var new_pid: String = str(v.get("id", "")).strip_edges()
	if new_pid != "" and v.has("observer_watched"):
		_watched_override[new_pid] = bool(v.get("observer_watched", false))
	if section != "" and tab_of(section) != "":
		_tab = tab_of(section)
	if _tab == "interact" and _is_detached_observer(v):
		_tab = "biography"
	super.show_view(v, section, is_locked)
	_check_breakthrough_progression(v)


func _check_breakthrough_progression(v: Dictionary) -> void:
	if v.is_empty() or bool(v.get("gone", false)) or not bool(v.get("is_player", true)) or not bool(v.get("alive", true)):
		return
	var pid: String = str(v.get("id", ""))
	var pouch: Dictionary = v.get("talisman_pouch", {}) if v.get("talisman_pouch") is Dictionary else {}
	var r_idx: int = int(v.get("realm_index", pouch.get("realm_index", -1)))
	var st: int = int(v.get("stage", v.get("stage_index", -1)))
	var lv: int = int(v.get("level", -1))
	var ly: int = int(v.get("layer", -1))
	var explicit_major: bool = bool(v.get("breakthrough_major", false))
	var explicit_ok: bool = bool(v.get("breakthrough_succeeded", false))

	if pid != "" and pid == _tracked_player_id:
		var major_up: bool = (
			explicit_major
			or (r_idx >= 0 and _tracked_realm_index >= 0 and r_idx > _tracked_realm_index)
			or (lv > _tracked_level and _tracked_level > 0 and ly > 0 and _tracked_layer > 0 and ly < _tracked_layer)
		)
		var minor_up: bool = (
			not major_up
			and (
				explicit_ok
				or (lv > _tracked_level and _tracked_level > 0)
				or (ly > _tracked_layer and _tracked_layer > 0)
				or (st >= 0 and _tracked_stage >= 0 and st > _tracked_stage)
			)
		)
		if major_up:
			play_breakthrough_celebration(true)
		elif minor_up:
			play_breakthrough_celebration(false)
	elif explicit_major or explicit_ok:
		play_breakthrough_celebration(explicit_major)

	if pid != "":
		_tracked_player_id = pid
		_tracked_realm_index = r_idx
		_tracked_stage = st
		_tracked_level = lv
		_tracked_layer = ly


## Refreshes localized character sheet headers, tabs, and stats in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		super.show_view(view, "", locked)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


func _build() -> void:
	var v: Dictionary = view
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	var mid_h: bool = _is_mid_height()
	add_theme_constant_override("separation", 1 if compact else (4 if mid_h else 6))
	header.add_theme_constant_override("separation", 1 if compact else (4 if mid_h else 6))
	_build_header(v)
	var dead: bool = not bool(v.get("alive", true))
	_event_locked = locked
	locked = locked or dead or not bool(v.get("is_player", true))  # another person's sheet is look-only
	_build_tabs()
	var g: VBoxContainer = Illustrated.ground(body, 2 if compact else (5 if mid_h else 8))
	if compact and g.get_parent() is PanelContainer:
		var cgsb := Illustrated.box(Illustrated.GROUND, Illustrated.BRASS_DIM, 1, 4.0, 3)
		cgsb.content_margin_top = 2.0
		cgsb.content_margin_bottom = 2.0
		(g.get_parent() as PanelContainer).add_theme_stylebox_override("panel", cgsb)
	elif mid_h and g.get_parent() is PanelContainer:
		var gsb := Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 6.0, 2)
		gsb.content_margin_top = 4.0
		gsb.content_margin_bottom = 4.0
		(g.get_parent() as PanelContainer).add_theme_stylebox_override("panel", gsb)
	if _tab == "interact":
		if _is_detached_observer(v):
			_tab = "biography"
			_build_biography(v, g)
			_bar_buttons()
			return
		_build_interact(v, g)
		return
	if _tab == "biography":
		_build_biography(v, g)
		_bar_buttons()
		return
	if _tab != "overview":
		var rest: GridContainer = Illustrated.grid(g, 1 if compact else 2, 10)
		match _tab:
			"combat":
				_build_combat(v, g)  # alone on its tab: the full width
			"equipment":
				_build_dao_do(v, rest)
				_build_gear(v, rest)
				_build_crafts(v, rest)
			"fate":
				_build_fate(v, rest)
				_build_lifespan(v, rest)
		_bar_buttons()
		return
	var top := _UI.hbox(g, 6 if compact else 10)
	# left: the portrait (top-cropped so heads never clip), the name plaque, the Thiên phú tiles
	var pw: float = 180.0 if compact else 270.0
	var ph: float = _portrait_height()
	var portrait_h: float = ph
	var portrait_w: float = 92.0 if compact else minf(pw, roundf(portrait_h * 0.78))
	var left := _UI.vbox(top, 2 if compact else (4 if mid_h else 6), "LeftColumn")
	left.custom_minimum_size = Vector2(pw, 0)
	var portrait: Control = Illustrated.portrait_frame(
		PortraitPicker.texture_for(v.get("portrait", {})), Vector2(portrait_w, portrait_h), "?"
	)
	portrait.name = "Portrait"
	portrait.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	Illustrated.attach_realm_portrait_frame(portrait, _resolve_realm_index(v), "PortraitHeroFrameOverlay", dead)
	left.add_child(portrait)
	var plq: PanelContainer = Illustrated.plaque(str(v.get("name", "")))
	plq.name = "NamePlaque"
	if compact:
		var psb := Illustrated.box(Color("#2A1A12"), Illustrated.BRASS, 1, 4.0, 2)
		psb.content_margin_top = 1.0
		psb.content_margin_bottom = 1.0
		plq.add_theme_stylebox_override("panel", psb)
		var pl: Label = plq.find_child("PlaqueLabel", true, false) as Label
		if pl != null:
			pl.add_theme_font_size_override("font_size", 14)
	left.add_child(plq)
	_build_talents(v, left)
	# right: standing and cultivation, traits, roots and vitals side by side, công pháp below
	var right := _UI.vbox(top, 2 if compact else (4 if mid_h else 6), "RightColumn", true)
	_build_cultivation(v, right)
	_build_traits(v, right)
	var mid := _UI.hbox(right, 4 if compact else (6 if mid_h else 8), "RootsAndVitals", true)
	_build_roots(v, mid)
	_build_vitals(v, mid)
	# the công pháp cards under them (the mock-up's right column)
	_build_cong_phap(v, right)
	_bar_buttons()


func _bar_buttons() -> void:
	if shows_other():
		_person_bar()
		return
	_set_btn_icon(bar_open(_t("ui.beasts.inventory"), "inventory"), "win_inventory", 15, colourblind)
	_set_btn_icon(bar_open(_t("ui.dao_do.ao_o"), "dao_do"), "win_dao_do", 15, colourblind)
	_set_btn_icon(bar_open(_t("ui.char.rankings"), "rankings"), "win_rankings", 15, colourblind)
	_set_btn_icon(bar_open(_t("ui.fight.companions"), "beasts"), "win_beasts", 15, colourblind)
	if not _is_observer_context(view):
		var blk_info: Dictionary = _detach_blocker_info(view)
		var is_blk: bool = bool(blk_info.get("blocked", false))
		var detach_btn := _UI.btn(
			bar,
			_tf("ui.char.ascend_to_observer", "Ascend to Observer View"),
			func(): detach_to_observer_requested.emit(),
			"AscendObserverBtn",
			&"",
			Vector2.ZERO,
			{
				"title": _tf("ui.char.ascend_to_observer", "Ascend to Observer View"),
				"summary": (
					str(blk_info.get("reason", _tf("err.observer.detach_blocked", "Cannot detach while an event or action is pending.")))
					if is_blk
					else _tf(
						"ui.char.ascend_to_observer_tip",
						"Detach from your mortal vessel and watch the world unfold in Observer Mode."
					)
				),
			},
			is_blk
		)
		var d_ic: String = "badge_lock_brass" if is_blk else ("badge_observer_eye" if UiSymbols.tex("badge_observer_eye") != null else "win_places")
		_set_btn_icon(detach_btn, d_ic, 15, colourblind)
		detach_btn.accessibility_name = detach_btn.text + (" (" + _t("ui.char.locked") + ")" if is_blk else "")


# Another person's action bar (person.md P5): Pin / Unpin, Relations, Practice fight, Travel there,
# plus contextual Observer Mode Watch toggle & God-Mode actions in wrapping HFlowContainers so all
# buttons remain 100% visible even when CharacterWindow is clamped to 540 px at 1280x720.
func _person_bar() -> void:
	var v: Dictionary = view
	var p: Dictionary = v.get("person", {}) if v.get("person") is Dictionary else {}
	var pid: String = str(v.get("id", ""))
	var is_obs_or_sandbox: bool = _is_observer_or_sandbox_context(v)
	var is_detached: bool = _is_detached_observer(v)
	var narrow_bar: bool = compact or (size.x > 0.0 and size.x < 600.0)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bar_stack: VBoxContainer = null
	if not is_detached and is_obs_or_sandbox and pid != "":
		bar_stack = VBoxContainer.new()
		bar_stack.name = "PersonBarStack"
		bar_stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar_stack.add_theme_constant_override(&"separation", 4)
		bar.add_child(bar_stack)
	if not is_detached:
		var base_flow := HFlowContainer.new()
		base_flow.name = "PersonBaseBarFlow"
		base_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		base_flow.add_theme_constant_override(&"h_separation", 4 if narrow_bar else 6)
		base_flow.add_theme_constant_override(&"v_separation", 4)
		if bar_stack != null:
			bar_stack.add_child(base_flow)
		else:
			bar.add_child(base_flow)
		var pin := _UI.btn(base_flow, "", Callable(), "Pin")
		var on: bool = bool(v.get("pinned", false))
		pin.text = _t("ui.char.unpin") if on else _t("ui.char.pin")
		_set_btn_icon(pin, "status_star", 15, colourblind)
		TooltipLayer.set_tip(pin, _t("ui.char.follow_this_person_in_the_outliner_where_the"))
		pin.pressed.connect(func(): action_requested.emit("person_pin", [pid, not on]))
		var rel := _UI.btn(
			base_flow,
			_t("ui.char.relations"),
			Callable(),
			"Relations",
			&"",
			Vector2.ZERO,
			_t("ui.char.your_relationships_page_filtered_to_this_per")
		)
		_set_btn_icon(rel, "win_relationships", 15, colourblind)
		var pname: String = str(v.get("name", ""))
		rel.pressed.connect(func(): action_requested.emit("person_relations", [pname]))
		if bool(v.get("alive", true)) and not bool(p.get("is_beast", false)):
			var pf_btn := _UI.btn(
				base_flow,
				_t("ui.map.practice_fight"),
				func(): action_requested.emit("person_fight", [pid]),
				"PracticeFight",
				&"",
				Vector2.ZERO,
				_t("ui.char.watch_a_practice_fight_with_this_person_on_t")
			)
			_set_btn_icon(pf_btn, "status_combat", 15, colourblind)
		if not bool(p.get("here", false)) and str(p.get("place_id", "")) != "" and bool(v.get("alive", true)):
			var travel := _UI.btn(base_flow, _t("ui.char.travel_there"), Callable(), "TravelThere")
			_set_btn_icon(travel, "sym_travel", 15, colourblind)
			var plid: String = str(p.place_id)
			travel.pressed.connect(func(): action_requested.emit("person_travel", [plid]))
	if is_obs_or_sandbox and pid != "":
		var obs_flow := HFlowContainer.new()
		obs_flow.name = "ObserverActionBarFlow"
		obs_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		obs_flow.add_theme_constant_override(&"h_separation", 4 if narrow_bar else 6)
		obs_flow.add_theme_constant_override(&"v_separation", 4)
		if bar_stack != null:
			bar_stack.add_child(obs_flow)
		else:
			bar.add_child(obs_flow)
		var watched: bool = _is_person_watched(v, pid)
		var pname_obs: String = str(v.get("name", pid))
		var alive_obs: bool = bool(v.get("alive", true))
		var follow_base_disabled: bool = not alive_obs
		var follow_base_tip: String = (
			_tf("ui.observer.follow_tip", "Follow {name} on the map", {"name": pname_obs})
			if alive_obs
			else _tf("ui.observer.fallen_cannot_follow", "{name} has fallen and cannot be followed on the map.", {"name": pname_obs})
		)
		var follow_btn := _UI.btn(
			obs_flow,
			_tf("ui.observer.follow", "Follow"),
			func():
				if _observer_busy:
					return
				observer_follow_requested.emit(pid),
			"ObserverFollowBtn",
			&"",
			Vector2.ZERO,
			follow_base_tip,
			follow_base_disabled
		)
		var f_ic: String = "badge_observer_eye" if UiSymbols.tex("badge_observer_eye") != null else "win_places"
		_set_btn_icon(follow_btn, f_ic, 14 if narrow_bar else 15, colourblind)
		_UI.style_wood_btn(follow_btn, false)
		follow_btn.set_meta(&"_obs_base_disabled", follow_base_disabled)
		follow_btn.set_meta(&"_obs_base_tip", follow_base_tip)
		follow_btn.accessibility_name = _tf("ui.observer.follow_a11y", "Follow {name}", {"name": pname_obs})

		var watch_base_tip: Dictionary = {
			"title": _tf("ui.observer.watch_toggle_title", "Observer Watchlist"),
			"summary": _tf(
				"ui.observer.watch_toggle_tip",
				"Pin or unpin this cultivator on your Observer Watchlist without affecting world simulation."
			),
		}
		var watch_btn := _UI.btn(
			obs_flow,
			_tf("ui.observer.watching", "Watching") if watched else _tf("ui.observer.watch", "Watch"),
			Callable(),
			"ObserverWatchBtn",
			&"",
			Vector2.ZERO,
			watch_base_tip
		)
		watch_btn.toggle_mode = true
		watch_btn.set_pressed_no_signal(watched)
		watch_btn.pressed.connect(
			func():
				if _observer_busy:
					watch_btn.set_pressed_no_signal(_is_person_watched(view, pid))
					return
				var cur_watched: bool = _is_person_watched(view, pid)
				watch_btn.set_pressed_no_signal(cur_watched)
				_on_observer_watch_clicked(pid, not cur_watched)
		)
		var w_ic: String = "badge_watch_star_double" if watched and UiSymbols.tex("badge_watch_star_double") != null else ("badge_watch_star" if UiSymbols.tex("badge_watch_star") != null else "badge_star_dao")
		_set_btn_icon(watch_btn, w_ic, 14 if narrow_bar else 15, colourblind)
		_UI.style_tab_active(watch_btn, watched, 8.0 if narrow_bar else 10.0, 4.0, true)
		watch_btn.set_meta(&"_obs_base_disabled", false)
		watch_btn.set_meta(&"_obs_base_tip", watch_base_tip)
		watch_btn.accessibility_name = watch_btn.text

		var intervene_lbl: String = _tf("ui.god.btn_intervene", "Intervene")
		var intervene_base_tip: Dictionary = {
			"title": intervene_lbl,
			"summary": _tf(
				"ui.god.btn_intervene_npc_tip",
				"Open the Thiên Đạo drawer targeted to {name}.",
				{"name": pname_obs}
			),
		}
		var intervene_btn := _UI.btn(
			obs_flow,
			intervene_lbl,
			func():
				if _observer_busy:
					return
				intervene_npc_requested.emit(pid),
			"ObserverInterveneBtn",
			&"",
			Vector2.ZERO,
			intervene_base_tip
		)
		var iv_ic: String = "seal_thien_dao" if UiSymbols.tex("seal_thien_dao") != null else "badge_star_dao"
		_set_btn_icon(intervene_btn, iv_ic, 14 if narrow_bar else 15, colourblind)
		_UI.style_wood_btn(intervene_btn, false)
		intervene_btn.set_meta(&"_obs_base_disabled", false)
		intervene_btn.set_meta(&"_obs_base_tip", intervene_base_tip)
		intervene_btn.accessibility_name = intervene_lbl

		var possess_lbl: String = _tf("ui.god.btn_possess", "Possess")
		var possess_block_reason: String = _possess_disable_reason(v, p)
		var possess_base_disabled: bool = possess_block_reason != ""
		var possess_base_tip: Variant = (
			possess_block_reason
			if possess_base_disabled
			else {
				"title": possess_lbl,
				"summary": _tf(
					"ui.god.btn_possess_tip",
					"Open the Incarnate comparison card to possess {name}.",
					{"name": pname_obs}
				),
			}
		)
		var possess_btn := _UI.btn(
			obs_flow,
			possess_lbl,
			func():
				if _observer_busy:
					return
				possess_npc_requested.emit(pid),
			"ObserverPossessBtn",
			&"",
			Vector2.ZERO,
			possess_base_tip,
			possess_base_disabled
		)
		var pos_ic: String = (
			"badge_possess"
			if UiSymbols.tex("badge_possess") != null
			else ("seal_sandbox" if UiSymbols.tex("seal_sandbox") != null else "tp_than_hon")
		)
		_set_btn_icon(possess_btn, pos_ic, 14 if narrow_bar else 15, colourblind)
		_UI.style_wood_btn(possess_btn, false)
		possess_btn.set_meta(&"_obs_base_disabled", possess_base_disabled)
		possess_btn.set_meta(&"_obs_base_tip", possess_base_tip)
		possess_btn.accessibility_name = possess_lbl
		_apply_observer_busy_state()


# The Interact tab (person.md P3 Character and ties, Verbs, More): attitude and where, ties with portraits, recent
# history, and the verbs (only Greet runs; the rest say why not).
func _build_interact(v: Dictionary, g: Control) -> void:
	var p: Dictionary = v.get("person", {})
	var who: VBoxContainer = section_in(g, "interact", _t("ui.char.who_they_are"), true, "win_character")
	var portrait_sz: Vector2 = Vector2(136.0, 152.0) if compact else Vector2(164.0, 184.0)
	var banner: Dictionary = Illustrated.portrait_banner_row(
		who,
		PortraitPicker.texture_for(v.get("portrait", {})),
		portrait_sz,
		str(v.get("name", ""))
	)
	var pf: Control = banner.get("portrait_frame", null) as Control
	if pf != null:
		pf.name = "Portrait"
		Illustrated.attach_realm_portrait_frame(
			pf, _resolve_realm_index(v), "PortraitHeroFrameOverlay", not bool(v.get("alive", true))
		)
	var info_col: VBoxContainer = banner.get("info_col", who) as VBoxContainer
	var footer_col: VBoxContainer = banner.get("footer_col", who) as VBoxContainer
	var npc_hero := _UI.hbox(info_col, 8 if compact else 10, "NpcRealmHeroRow")
	npc_hero.add_child(Illustrated.realm_crest(_resolve_realm_index(v), 38.0 if compact else 46.0, true))
	var npc_hero_col := _UI.vbox(npc_hero, 2, "NpcRealmHeroText", true)
	npc_hero_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.lbl(
		npc_hero_col,
		str(v.get("realm_label", "")),
		0,
		null,
		false,
		&"HeadingLabel" if compact else &"TitleLabel"
	)
	var arch_s: String = _localize_archetype(str(p.get("archetype", "")))
	line(_standing_rest(v) + ((" · " + arch_s) if arch_s != "" else ""), npc_hero_col)
	var met_flag: bool = bool(p.get("met", false))
	var att_val: int = int(p.get("attitude", 0))
	var att_bb: String = ""
	if not met_flag:
		att_bb = "[color=#5A4E3E]%s[/color]" % UiSymbols.escape_bbcode(_t("ui.sect.gate_not_met"))
	else:
		var att_raw: String = "%s %+d" % [str(p.get("band", "")), att_val]
		var att_hex: String = (
			UiSymbols.good_hex(true, colourblind)
			if att_val > 0
			else (UiSymbols.bad_hex(true, colourblind) if att_val < 0 else "")
		)
		var att_esc: String = UiSymbols.escape_bbcode(att_raw)
		att_bb = ("[color=%s][b]%s[/b][/color]" % [att_hex, att_esc]) if att_hex != "" else att_esc
	rich_row(_t("ui.char.attitude"), att_bb, null, info_col, "win_relationships", true, colourblind)
	var where_place: String = UiSymbols.escape_bbcode(str(p.get("place", "")))
	var where_bb: String = (
		"%s  [color=%s](%s)[/color]"
		% [where_place, UiSymbols.good_hex(true, colourblind), UiSymbols.escape_bbcode(_t("ui.map.here"))]
		if bool(p.get("here", false))
		else where_place
	)
	rich_row(_t("ui.char.where"), where_bb, null, info_col, "win_places", true, colourblind)
	var home_s: String = str(p.get("home", "")) if str(p.get("home", "")) != "" else _t("ui.fight.none")
	rich_row(_t("ui.outliner.home"), UiSymbols.escape_bbcode(home_s), null, info_col, "win_abode", true, colourblind)
	var ts: Array = Array(v.get("traits", []))
	if not ts.is_empty():
		_UI.rule(footer_col, Color(Illustrated.BRASS_DIM, 0.42), 1.0, "NpcTraitsDivider")
		var flow := _UI.hflow(footer_col, 6, 6, "NpcTraitsStrip")
		flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for t in ts:
			flow.add_child(_trait_chip(t, 36.0 if compact else 42.0))
	else:
		footer_col.visible = false
	var cols: GridContainer = Illustrated.grid(g, 1 if compact else 2, 8)
	var ties_box: VBoxContainer = Illustrated.inset(cols, _t("ui.char.ties"), true, "win_relationships")
	ties_box.name = "TiesBox"
	var ties: Array = Array(p.get("ties", []))
	if ties.is_empty():
		line(_t("ui.fight.none"), ties_box)
	for t in ties:
		var r := _UI.hbox(ties_box, 8)
		var tp: Dictionary = t.get("portrait", {}) if t.get("portrait") is Dictionary else {}
		var tie_ridx: int = int(t.get("realm_index", tp.get("realm", -1)))
		r.add_child(Illustrated.medallion(PortraitPicker.texture_for(tp), 34.0, false, null, tie_ridx))
		var kinds: Array = Array(t.kinds)
		if not kinds.is_empty():
			_add_sym_icon(r, "tie:" + str(kinds[0]).to_lower(), 16, colourblind, "TieKindIcon")
		var l := _UI.lbl(r, ", ".join(kinds.map(func(k): return _localize_tie_kind(str(k)))) + ":")
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var b := _UI.link(null, str(t.partner), Callable(), "TieLink_" + str(t.partner_id))
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_apply_paper_person_link(b, _tie_link_variant(kinds))
		var tid: String = str(t.partner_id)
		b.pressed.connect(func(): open_requested.emit("person", tid, ""))
		r.add_child(b)
	var hist_box: VBoxContainer = Illustrated.inset(cols, _t("ui.char.recent_history"), true, "sym_chronicle")
	var hist_events: Array = Array(p.get("history_events", []))
	var hist: Array = hist_events if not hist_events.is_empty() else Array(p.get("history", []))
	if hist.is_empty():
		line(_t("ui.fight.none"), hist_box)
	for i in hist.size():
		if i > 0:
			var div := ColorRect.new()
			div.color = Color(Illustrated.BRASS_DIM, 0.32)
			div.custom_minimum_size = Vector2(0, 1)
			hist_box.add_child(div)
		var hl: Label = line("• " + _format_recent_history_line(hist[i]), hist_box)
		hl.add_theme_font_size_override("font_size", 14)
	var full_bio_btn := _UI.link(
		hist_box,
		_tf("ui.char.full_biography_jump", "Full Biography"),
		func(): open_tab("biography"),
		"FullBiographyLink"
	)
	_apply_paper_person_link(full_bio_btn, "neutral")
	TooltipLayer.set_tip(
		full_bio_btn,
		_tf("ui.char.full_biography_jump_tip", "Open unrestricted paginated Life Biography, Chapters, and 2-Generation Lineage Tree.")
	)
	# Live NPC Interaction & Dialogue (#30) + 19 Trait verb: hooks grouped panel (person.md P3, AC-NI-27).
	var verbs_heading: String = (
		_t("ui.char.verbs") + (("  ·  " + _t("ui.char.look_only_an_event_waits")) if _event_locked else "")
	)
	var vb: VBoxContainer = section_in(g, "verbs", verbs_heading, true, "bubble_people")
	var alive: bool = bool(v.get("alive", true))
	var is_beast: bool = bool(p.get("is_beast", false))
	var here: bool = bool(p.get("here", false))
	if not alive:
		line(_t("ui.char.they_are_gone"), vb)
		_person_bar()
		return
	if is_beast:
		line(_t("ui.char.only_growls", {"p0": str(v.get("name", ""))}), vb)
		if bool(p.get("owned_by_player", false)):
			var bid: String = str(v.get("id", ""))
			var manage_btn := _UI.btn(
				vb,
				_t("ui.char.manage_in_companions"),
				func(): open_requested.emit("beasts", bid, "beasts"),
				"ManageInCompanions",
				&"",
				Vector2.ZERO,
				{
					"title": _t("ui.fight.companions"),
					"summary": _t("ui.char.open_this_spirit_beast_in_the_companions_win")
				}
			)
			manage_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_person_bar()
		return
	var v_block: Dictionary = Dictionary(p.get("verbs", {}))
	var used_cnt: int = int(v_block.get("interactions_used", 0))
	var max_cnt: int = int(v_block.get("interactions_max", 2))
	var focus_used: float = float(v_block.get("season_time_used", 0.0))
	var focus_pct: int = int(v_block.get("focus_yield_pct", int(roundf(clampf(1.0 - focus_used, 0.0, 1.0) * 100.0))))
	var meta_row := _UI.hbox(vb, 14, "VerbsMeta")
	var ic_wrap := _UI.hbox(meta_row, 5)
	_add_sym_icon(ic_wrap, "bubble_people", 15, colourblind)
	_UI.lbl(
		ic_wrap,
		_t("ui.char.interactions_this_season", {"p0": used_cnt, "p1": max_cnt}),
		0,
		null,
		false,
		&"RowLabel",
		"InteractionsCounter"
	)
	if focus_used > 0.0 or focus_pct < 100:
		var fy_wrap := _UI.hbox(meta_row, 5)
		_add_sym_icon(fy_wrap, "sym_time", 15, colourblind)
		var fy_lbl := _UI.lbl(
			fy_wrap,
			_t("ui.char.season_focus_left", {"p0": focus_pct}),
			0,
			Color("#9A5B00"),
			false,
			&"RowLabel",
			"FocusYieldLabel"
		)
		TooltipLayer.set_tip(
			fy_lbl,
			{
				"title": _t("ui.char.season_focus_yield"),
				"fact": _t("ui.char.remaining_season_spent", {"p0": focus_pct, "p1": "%.2f" % (focus_used)}),
				"summary": _t("ui.char.timed_interactions_tax_this_season_s_focus_y")
			}
		)
	var open_loans: Array = Array(v_block.get("open_loans", p.get("loans", [])))
	var npc_flags: Array = Array(v_block.get("flags", p.get("flags", [])))
	if not open_loans.is_empty() or not npc_flags.is_empty():
		var fl_box := _UI.vbox(vb, 3, "NpcFlagsLoans")
		for loan in open_loans:
			if not (loan is Dictionary):
				continue
			var ld: Dictionary = loan as Dictionary
			var is_overdue: bool = str(ld.get("status", "")) == "overdue"
			var l_raw: String = (
				_t("ui.char.overdue_loan_linh_thach", {"p0": int(ld.get("amount", 0))})
				if is_overdue
				else _t(
					"ui.char.open_loan_linh_thach_due_in_season_s",
					{"p0": int(ld.get("amount", 0)), "p1": maxi(0, int(ld.get("seasons_left", 0)))}
				)
			)
			var l_bb: String = UiSymbols.auto_decorate_line(l_raw, 14, true, colourblind)
			if is_overdue:
				var warn_bb: String = UiSymbols.bb("status_warn", 16, colourblind)
				l_bb = ("%s %s" % [warn_bb, l_bb]) if warn_bb != "" else l_bb
			_UI.rtxt(
				fl_box,
				l_bb,
				14,
				(RosewoodTheme.SEMANTIC_BAD_PAPER_CB if colourblind else Illustrated.CINNABAR) if is_overdue else Illustrated.INK,
				true,
				"",
				true
			)
		if not npc_flags.is_empty():
			var flag_labels: Array = []
			for fl in npc_flags:
				if fl is Dictionary:
					flag_labels.append(str((fl as Dictionary).get("label", (fl as Dictionary).get("key", ""))))
				else:
					flag_labels.append(str(fl))
			_UI.wlbl(
				fl_box,
				_t("ui.char.remembered", {"p0": ", ".join(flag_labels)}),
				0,
				Color(Illustrated.INK, 0.78),
				&"",
				"RememberedFlags"
			)
	if not here:
		line(_t("ui.char.not_here_travel_there_to_interact", {"p0": str(p.get("place", "?"))}), vb)
		_person_bar()
		return
	var groups: Array = Array(v_block.get("groups", []))
	# Graceful fallback for synthetic views lacking a GameQuery.person_verbs payload.
	if groups.is_empty():
		groups = [
			{
				"id": "social",
				"label": "Social",
				"verbs":
				[
					{
						"id": "greet",
						"name": "Greet",
						"name_vi": "Hàn huyên",
						"group": "social",
						"trait_hook": "",
						"source_trait": "",
						"source_trait_name": "",
						"side": "",
						"time": 0.0,
						"cooldown_left": 0,
						"greyed": false,
						"grey_reason": "",
						"disabled": false,
						"disabled_reason": "",
						"will_accept": true,
						"always_accept": true,
						"score": 0.0,
						"score_parts": [],
						"confirm": false,
						"param_kind": "",
						"f7_warning": "",
						"threat_chance": -1.0,
						"loan_max": 0,
						"wager_max": 0,
						"options": [],
					}
				],
			}
		]
	var pid: String = str(v.get("id", ""))
	var first_btn: Button = null
	for raw_grp in groups:
		if not (raw_grp is Dictionary):
			continue
		var grp: Dictionary = raw_grp as Dictionary
		var grp_verbs: Array = Array(grp.get("verbs", []))
		if grp_verbs.is_empty():
			continue
		var gid: String = str(grp.get("id", "social"))
		var glabel: String = str(grp.get("label", gid.capitalize()))
		var gbox := _UI.vbox(vb, 4, "VerbGroup_" + gid)
		var gh_row := _UI.hbox(gbox, 5)
		_add_sym_icon(gh_row, str(VERB_GROUP_ICONS.get(gid, "bubble_people")), 16, colourblind)
		_UI.lbl(gh_row, _t_dyn(glabel).to_upper(), 0, null, false, &"RowLabel", "VerbGroupHeader_" + gid)
		for raw_vd in grp_verbs:
			if not (raw_vd is Dictionary):
				continue
			var vd: Dictionary = raw_vd as Dictionary
			if bool(vd.get("structural_block", false)) or not bool(vd.get("shown", true)):
				continue
			var b: Button = _build_verb_row(pid, vd, v_block, gbox)
			if first_btn == null and b != null and not b.disabled:
				first_btn = b
	if first_btn != null and _active_verb == "":
		focus_later(first_btn)
	_person_bar()


func _build_verb_row(pid: String, vd: Dictionary, v_block: Dictionary, parent: Control) -> Button:
	var vid: String = str(vd.get("id", ""))
	var v_name: String = str(vd.get("name", vid))
	var v_vi: String = str(vd.get("name_vi", ""))
	var disp: String = _t_dyn(v_name) + ((" (%s)" % v_vi) if v_vi != "" and v_vi != v_name else "")
	var v_time: float = float(vd.get("time", 0.0))
	var is_greyed: bool = bool(vd.get("greyed", false))
	var is_disabled: bool = is_greyed or bool(vd.get("disabled", false))
	var dis_reason: String = _localized_verb_lock_reason(vd, is_greyed)
	if not is_disabled and _event_locked and v_time > 0.0:
		is_disabled = true
		dis_reason = _t("ui.char.an_event_is_waiting")
	var row_wrap := _UI.vbox(parent, 4, "VerbRow_" + vid)
	var line_h := _UI.hbox(row_wrap, 8)
	line_h.custom_minimum_size = Vector2(0, 32)
	var status_text: String = _verb_status_text(vd, is_greyed, is_disabled, dis_reason)
	var time_text: String = (
		(_t("ui.char.season_focus", {"p0": "%.2f" % (v_time), "p1": int(roundf(v_time * 100.0))}))
		if v_time > 0.0
		else _t("ui.char.free")
	)
	var f7_warn: String = str(vd.get("f7_warning", ""))
	var tip: Dictionary = _verb_tooltip(vd, disp, is_greyed, is_disabled, dis_reason, time_text)
	var b := _UI.btn(null, disp, Callable(), "Verb_" + vid, &"", Vector2(0, 32), null, is_disabled)
	_set_btn_icon(b, _verb_icon_id(vd), 15, colourblind)
	if not is_disabled and (bool(vd.get("always_accept", false)) or bool(vd.get("will_accept", false))):
		b.theme_type_variation = &"CommitButton"
	_UI.ctl(
		b,
		{"a11y": "%s, %s, %s%s" % [disp, status_text, time_text, (", " + f7_warn) if f7_warn != "" else ""], "tip": tip}
	)
	var vd_copy: Dictionary = vd.duplicate(true)
	b.pressed.connect(func(): _on_verb_pressed(pid, vd_copy, v_block))
	line_h.add_child(b)
	var thook: String = str(vd.get("trait_hook", ""))
	if thook != "":
		var tname: String = str(vd.get("source_trait_name", vd.get("source_trait", "")))
		var tside: String = str(vd.get("side", ""))
		var badge := _UI.panel(
			line_h, Illustrated.box(Color("#3A2718"), Illustrated.BRASS, 1, 3.0, 2), "TraitBadge_" + vid
		)
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var tb_row := _UI.hbox(badge, 4)
		_add_sym_icon(tb_row, "status_star", 14, colourblind)
		_UI.lbl(tb_row, "[Trait: %s]" % tname, 13, Illustrated.BONE)
		TooltipLayer.set_tip(
			badge,
			{
				"title": _t("ui.char.trait_interaction", {"p0": tname}),
				"fact": _t("ui.char.side", {"p0": tside}) if tside != "" else "",
				"summary": _t("ui.char.unlocked_by", {"p0": tname, "p1": thook})
			}
		)
	var st_wrap := _UI.hbox(line_h, 4, "", true)
	st_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var st_icon_id: String = (
		"status_lock"
		if (is_greyed or is_disabled)
		else (
			"sym_odds"
			if (vid == "threaten" and float(vd.get("threat_chance", -1.0)) >= 0.0)
			else (
				"sym_check_ok"
				if (bool(vd.get("always_accept", false)) or bool(vd.get("will_accept", false)))
				else "sym_cross_no"
			)
		)
	)
	_add_sym_icon(st_wrap, st_icon_id, 15, colourblind)
	var st_lbl := _UI.wlbl(null, status_text, 0, null, &"", "VerbStatus_" + vid, true)
	st_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.ctl(
		st_lbl, {"fm": Control.FOCUS_ALL if is_disabled else Control.FOCUS_NONE, "a11y": "%s: %s" % [disp, status_text]}
	)
	var good_col: Color = RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else RosewoodTheme.SEMANTIC_GOOD_PAPER
	var bad_col: Color = RosewoodTheme.SEMANTIC_BAD_PAPER_CB if colourblind else Illustrated.CINNABAR
	if is_greyed or is_disabled:
		st_lbl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.58))
	elif bool(vd.get("always_accept", false)) or bool(vd.get("will_accept", false)):
		st_lbl.add_theme_color_override("font_color", good_col)
	elif vid == "threaten":
		st_lbl.add_theme_color_override("font_color", bad_col)
	else:
		st_lbl.add_theme_color_override("font_color", bad_col)
	TooltipLayer.set_tip(st_lbl, tip)
	st_wrap.add_child(st_lbl)
	var cost_wrap := _UI.hbox(line_h, 4)
	cost_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if v_time > 0.0:
		_add_sym_icon(cost_wrap, "sym_time", 15, colourblind)
	var cost_lbl := _UI.lbl(
		cost_wrap,
		time_text,
		0,
		Color("#8A4F00") if v_time > 0.0 else Color(Illustrated.INK, 0.65),
		false,
		&"",
		"VerbCost_" + vid
	)
	cost_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	TooltipLayer.set_tip(cost_lbl, tip)
	if f7_warn != "":
		var f7_row := _UI.hbox(row_wrap, 5)
		_add_sym_icon(f7_row, "status_warn", 16, colourblind)
		_UI.wlbl(f7_row, f7_warn, 0, Color("#9A5B00"), &"", "VerbF7_" + vid, true)
	if _active_verb == vid and not is_disabled:
		_build_verb_panel(pid, vd, v_block, row_wrap)
	return b


func _locked_tag() -> String:
	var l: Loc = _loc()
	if l != null and l.has_key("ui.char.locked_tag"):
		return l.t("ui.char.locked_tag")
	return "[Locked]"


func _localized_verb_lock_reason(vd: Dictionary, is_greyed: bool) -> String:
	var raw_items: Variant = (
		vd.get("grey_reason_items", vd.get("reason_items", []))
		if is_greyed
		else vd.get("disabled_reason_items", vd.get("reason_items", []))
	)
	if raw_items is Array and not (raw_items as Array).is_empty():
		var resolved: String = InteractionRules.localized_reasons(raw_items as Array, _loc())
		if resolved != "":
			return resolved
	return str(vd.get("grey_reason", "")) if is_greyed else str(vd.get("disabled_reason", ""))


func _verb_status_text(vd: Dictionary, is_greyed: bool, is_disabled: bool, dis_reason: String) -> String:
	var vid: String = str(vd.get("id", ""))
	if is_greyed:
		return _locked_tag() + " " + (dis_reason if dis_reason != "" else _t("ui.char.requirements_not_met"))
	if is_disabled:
		return _locked_tag() + " " + (dis_reason if dis_reason != "" else _t("ui.centre.unavailable"))
	if vid == "threaten" and float(vd.get("threat_chance", -1.0)) >= 0.0:
		return "◆ %d%% %s" % [int(roundf(float(vd.threat_chance) * 100.0)), _t("ui.char.odds")]
	if bool(vd.get("always_accept", false)):
		return "✓ " + _t("ui.char.will_accept")
	var sc: int = int(roundf(float(vd.get("score", 0.0))))
	if bool(vd.get("will_accept", false)):
		return "✓ " + _t("ui.char.will_accept_2", {"p0": "%+d" % (sc)})
	return "✗ " + _t("ui.char.won_t_accept", {"p0": "%+d" % (sc)})


func _verb_tooltip(
	vd: Dictionary, disp: String, is_greyed: bool, is_disabled: bool, dis_reason: String, time_text: String
) -> Dictionary:
	var vid: String = str(vd.get("id", ""))
	var sc: float = float(vd.get("score", 0.0))
	var fact: String = ""
	if is_greyed or is_disabled:
		fact = _t("ui.char.locked", {"p0": dis_reason})
	elif vid == "threaten" and float(vd.get("threat_chance", -1.0)) >= 0.0:
		fact = _t("ui.char.threat_success_odds", {"p0": int(roundf(float(vd.threat_chance) * 100.0))})
	elif bool(vd.get("always_accept", false)):
		fact = _t("ui.char.always_accepts")
	elif bool(vd.get("will_accept", false)):
		fact = _t("ui.char.will_accept_s", {"p0": "%+d" % (int(roundf(sc)))})
	else:
		fact = _t("ui.char.won_t_accept_s", {"p0": "%+d" % (int(roundf(sc)))})
	var summary_parts: Array = []
	if dis_reason != "" and (is_greyed or is_disabled):
		summary_parts.append(dis_reason)
	if str(vd.get("f7_warning", "")) != "":
		summary_parts.append(str(vd.f7_warning))
	if str(vd.get("trait_hook", "")) != "":
		summary_parts.append(
			_t(
				"ui.char.unlocked_by_trait",
				{"p0": str(vd.get("source_trait_name", vd.get("source_trait", ""))), "p1": str(vd.get("side", ""))}
			)
		)
	summary_parts.append(_t("ui.char.cost", {"p0": time_text}))
	var bd_lines: Array = []
	for raw_p in Array(vd.get("score_parts", [])):
		if raw_p is Dictionary:
			var pd: Dictionary = raw_p as Dictionary
			var val: float = float(pd.get("value", 0.0))
			bd_lines.append("%s: %+.1f" % [str(pd.get("label", pd.get("key", ""))), val])
	if not bd_lines.is_empty():
		bd_lines.append("Total score: %+.1f" % sc)
	return {"id": "verb:" + vid, "title": disp, "fact": fact, "summary": " · ".join(summary_parts), "lines": bd_lines}


func _on_verb_pressed(pid: String, vd: Dictionary, v_block: Dictionary) -> void:
	var vid: String = str(vd.get("id", ""))
	if vid == "trade":
		_active_verb = ""
		_verb_params = {}
		open_requested.emit("barter", pid, "")
		return
	var pkind: String = str(vd.get("param_kind", ""))
	var needs_confirm: bool = bool(vd.get("confirm", false))
	if pkind == "" and not needs_confirm:
		_active_verb = ""
		_verb_params = {}
		action_requested.emit("person_verb", [pid, vid])
		return
	if _active_verb == vid:
		_active_verb = ""
		_verb_params = {}
		_rebuild_keep("verbs")
		return
	_active_verb = vid
	_verb_params = _default_verb_params(vd, v_block)
	_rebuild_keep("verbs")


static func _call_favour_list(vd: Dictionary, opts: Array) -> Array:
	var raw: Variant = vd.get("favours", null)
	if raw is Array and not (raw as Array).is_empty():
		return raw as Array
	for o in opts:
		if o is Dictionary:
			var favs: Variant = (o as Dictionary).get("favours", null)
			if favs is Array and not (favs as Array).is_empty():
				return favs as Array
	return []


func _default_verb_params(vd: Dictionary, v_block: Dictionary) -> Dictionary:
	var pkind: String = str(vd.get("param_kind", ""))
	var opts: Array = Array(vd.get("options", []))
	match pkind:
		"gift":
			var stones: int = int(v_block.get("player_stones", 0))
			if stones >= 50:
				return {"stones": 50}
			if stones > 0:
				return {"stones": stones}
			var gitems: Array = Array(v_block.get("giftable_items", opts))
			if not gitems.is_empty():
				return {"item_id": str((gitems[0] as Dictionary).get("id", ""))}
			return {"stones": 0}
		"lesson":
			return {"lesson": str((opts[0] as Dictionary).get("id", "insight")) if not opts.is_empty() else "insight"}
		"help":
			var lmax: int = int(vd.get("loan_max", 0))
			if lmax > 0:
				return {"sub": "loan", "amount": lmax}
			return {"sub": "guide"}
		"person":
			return {"target_id": str((opts[0] as Dictionary).get("id", "")) if not opts.is_empty() else ""}
		"obligation":
			return {"obligation_id": str((opts[0] as Dictionary).get("id", "")) if not opts.is_empty() else ""}
		"call_favour":
			var def_boon: String = (
				str((opts[0] as Dictionary).get("id", "insight"))
				if not opts.is_empty() and opts[0] is Dictionary
				else "insight"
			)
			var favs: Array = _call_favour_list(vd, opts)
			var def_fav: String = (
				str((favs[0] as Dictionary).get("id", (favs[0] as Dictionary).get("kind", "")))
				if not favs.is_empty() and favs[0] is Dictionary
				else ""
			)
			return {"boon": def_boon, "favour_id": def_fav} if def_fav != "" else {"boon": def_boon}
		"curio":
			return {"item_id": str((opts[0] as Dictionary).get("id", "")) if not opts.is_empty() else ""}
		"wager":
			return {"stake": maxi(1, int(vd.get("wager_max", 0)))}
	return {}


func _build_verb_panel(pid: String, vd: Dictionary, v_block: Dictionary, parent: Control) -> void:
	var vid: String = str(vd.get("id", ""))
	var pkind: String = str(vd.get("param_kind", ""))
	var panel := _UI.panel(
		parent, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 8.0, 2), "VerbPanel_" + vid
	)
	var col := _UI.vbox(panel, 6)
	var opts: Array = Array(vd.get("options", []))
	var can_confirm: bool = true
	match pkind:
		"gift":
			var p_stones: int = int(v_block.get("player_stones", 0))
			var presets: Array = Array(
				v_block.get(
					"gift_presets",
					[{"stones": 50, "delta": 0}, {"stones": 100, "delta": 0}, {"stones": 300, "delta": 0}]
				)
			)
			var cur_stones: int = int(_verb_params.get("stones", 0))
			var cur_item: String = str(_verb_params.get("item_id", ""))
			_UI.lbl(
				col, _t("ui.char.gift_spirit_stones_you_hold_linh_thach", {"p0": p_stones}), 0, null, false, &"RowLabel"
			)
			var prow := _UI.hflow(col, 6)
			for pr_rec in presets:
				if not (pr_rec is Dictionary):
					continue
				var amt: int = int((pr_rec as Dictionary).get("stones", 0))
				var dlt: int = int((pr_rec as Dictionary).get("delta", 0))
				var pb := _UI.btn(
					prow,
					"%d LT (+%d att)" % [amt, dlt] if dlt > 0 else "%d LT" % amt,
					Callable(),
					"GiftPreset_%d" % amt,
					&"",
					Vector2.ZERO,
					null,
					p_stones < amt
				)
				_set_btn_icon(pb, "lt", 14, colourblind, 4)
				_UI.ctl(pb, {"toggle": true, "pressed": cur_item == "" and cur_stones == amt})
				pb.pressed.connect(
					func():
						_verb_params = {"stones": amt}
						_rebuild_keep("verbs")
				)
			var step_row := _UI.hbox(col, 6)
			var dec := _UI.btn(
				step_row,
				"−10",
				Callable(),
				"GiftDec",
				&"",
				Vector2.ZERO,
				null,
				p_stones <= 0 or (cur_item == "" and cur_stones <= 0)
			)
			dec.pressed.connect(
				func():
					_verb_params = {"stones": maxi(0, cur_stones - 10)}
					_rebuild_keep("verbs")
			)
			_UI.lbl(
				step_row,
				(
					(_t("ui.char.selected_linh_thach", {"p0": cur_stones}))
					if cur_item == ""
					else _t("ui.char.selected_item", {"p0": cur_item})
				),
				0,
				null,
				false,
				&"",
				"GiftAmountLabel"
			)
			var inc := _UI.btn(
				step_row,
				"+10",
				Callable(),
				"GiftInc",
				&"",
				Vector2.ZERO,
				null,
				p_stones <= 0 or (cur_item == "" and cur_stones >= p_stones)
			)
			inc.pressed.connect(
				func():
					_verb_params = {"stones": mini(p_stones, cur_stones + 10)}
					_rebuild_keep("verbs")
			)
			var gitems: Array = Array(v_block.get("giftable_items", opts))
			var p_natal_id: String = str(v_block.get("player_natal_item_id", ""))
			var p_natal_s: int = int(v_block.get("player_natal_seasons", 0))
			var p_natal_pct: float = float(v_block.get("player_natal_bonus_pct", 0.0))
			var selected_gift_guard: Dictionary = {}
			if not gitems.is_empty():
				_UI.lbl(col, _t("ui.char.or_gift_an_unequipped_item"), 0, null, false, &"RowLabel")
				for it in gitems:
					if not (it is Dictionary):
						continue
					var itd: Dictionary = it as Dictionary
					var iid: String = str(itd.get("id", ""))
					var g_guard: Dictionary = _RefiningWindow.check_outbound_item_guard(
						itd, p_natal_id, p_natal_s, p_natal_pct, "give"
					)
					var ib := _UI.btn(null, "", Callable(), "GiftItem_" + iid)
					_UI.ctl(
						ib,
						{
							"toggle": true,
							"pressed": (cur_item == iid) and not bool(g_guard.blocked),
							"align": HORIZONTAL_ALIGNMENT_LEFT
						}
					)
					var pd: int = int(itd.get("predicted_delta", 0))
					if bool(g_guard.blocked):
						ib.disabled = true
						ib.text = "%s (Bound)" % str(itd.get("name", iid))
						_UI.ctl(
							ib,
							{
								"a11y": "%s: %s" % [str(itd.get("name", iid)), str(g_guard.reason)],
								"tip": {"title": str(itd.get("name", iid)), "summary": str(g_guard.reason)}
							}
						)
					else:
						ib.text = (
							"%s (val %d%s)"
							% [
								str(itd.get("name", iid)),
								int(itd.get("value", 0)),
								(", +%d att" % pd) if pd > 0 else ""
							]
						)
						if cur_item == iid:
							selected_gift_guard = g_guard
						ib.pressed.connect(
							func():
								_verb_params = {"item_id": iid}
								_armed_natal_outbound = {}
								_rebuild_keep("verbs")
						)
					col.add_child(ib)
			if bool(selected_gift_guard.get("needs_confirm", false)):
				var gn_row := _UI.hbox(col, 5)
				_add_sym_icon(gn_row, "status_warn", 16, colourblind)
				_UI.wlbl(
					gn_row, str(selected_gift_guard.confirm_text), 0, Illustrated.CINNABAR, &"", "GiftNatalConfirmNotice", true
				)
			can_confirm = (
				(cur_item != "" and not bool(selected_gift_guard.get("blocked", false)))
				or (cur_item == "" and cur_stones <= p_stones)
			)
		"lesson":
			var chosen_l: String = str(_verb_params.get("lesson", "insight"))
			_UI.lbl(col, _t("ui.char.choose_lesson_spends_0_25_season_focus"), 0, null, false, &"RowLabel")
			for o in opts:
				if not (o is Dictionary):
					continue
				var od: Dictionary = o as Dictionary
				var oid: String = str(od.get("id", ""))
				var ob := _UI.btn(col, str(od.get("label", oid)), Callable(), "LessonOpt_" + oid.replace(":", "_"))
				_UI.ctl(ob, {"toggle": true, "pressed": chosen_l == oid, "align": HORIZONTAL_ALIGNMENT_LEFT})
				ob.pressed.connect(
					func():
						_verb_params = {"lesson": oid}
						_rebuild_keep("verbs")
				)
		"help":
			var cur_sub: String = str(_verb_params.get("sub", "loan"))
			var lmax: int = int(vd.get("loan_max", 0))
			var cur_amt: int = clampi(int(_verb_params.get("amount", lmax)), 0, lmax)
			var hrow := _UI.hflow(col, 6)
			for o in opts:
				if not (o is Dictionary):
					continue
				var od: Dictionary = o as Dictionary
				var sid: String = str(od.get("id", ""))
				var sb := _UI.btn(hrow, str(od.get("label", sid)), Callable(), "HelpSub_" + sid)
				_UI.ctl(sb, {"toggle": true, "pressed": cur_sub == sid})
				sb.pressed.connect(
					func():
						_verb_params = {"sub": "loan", "amount": lmax} if sid == "loan" else {"sub": sid}
						_rebuild_keep("verbs")
				)
			if cur_sub == "loan":
				if lmax <= 0:
					line(_t("ui.char.they_have_nothing_to_lend"), col)
					can_confirm = false
				else:
					var lrow := _UI.hbox(col, 6)
					var ldec := _UI.btn(lrow, "−10", Callable(), "LoanDec", &"", Vector2.ZERO, null, cur_amt <= 1)
					ldec.pressed.connect(
						func():
							_verb_params = {"sub": "loan", "amount": maxi(1, cur_amt - 10)}
							_rebuild_keep("verbs")
					)
					_UI.lbl(
						lrow,
						_t("ui.char.borrow_linh_thach", {"p0": cur_amt, "p1": lmax}),
						0,
						null,
						false,
						&"",
						"LoanAmountLabel"
					)
					var linc := _UI.btn(lrow, "+10", Callable(), "LoanInc", &"", Vector2.ZERO, null, cur_amt >= lmax)
					linc.pressed.connect(
						func():
							_verb_params = {"sub": "loan", "amount": mini(lmax, cur_amt + 10)}
							_rebuild_keep("verbs")
					)
		"person":
			_UI.lbl(col, _t("ui.char.ask_about_whom"), 0, null, false, &"RowLabel")
			for o in opts:
				if not (o is Dictionary):
					continue
				var od: Dictionary = o as Dictionary
				var tid: String = str(od.get("id", ""))
				var pb := _UI.btn(col, str(od.get("name", tid)), Callable(), "AboutPerson_" + tid)
				pb.alignment = HORIZONTAL_ALIGNMENT_LEFT
				pb.pressed.connect(
					func():
						_active_verb = ""
						_verb_params = {}
						action_requested.emit("person_verb", [pid, vid, {"target_id": tid}])
				)
			_UI.btn(col, _t("ui.dao_do.cancel"), func(): cancel_inline(), "CancelVerb_" + vid)
			return
		"trade":
			var p_stones_t: int = int(v_block.get("player_stones", 0))
			var n_stones_t: int = int(v_block.get("npc_stones", 0))
			var tr_prev: Dictionary = Dictionary(v_block.get("trade_preview", {}))
			var trade_cols: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
			trade_cols.add_theme_constant_override("separation", 10)
			col.add_child(trade_cols)
			var buy_col := _UI.vbox(trade_cols, -1, "", true)
			_UI.lbl(buy_col, _t("ui.char.buy_your_stones", {"p0": p_stones_t}), 0, null, false, &"RowLabel")
			var buy_items: Array = Array(opts)
			if buy_items.is_empty():
				for s_it in Array(tr_prev.get("shown", [])):
					buy_items.append((s_it as Dictionary).merged({"locked": false}, true))
				for l_it in Array(tr_prev.get("locked", [])):
					buy_items.append((l_it as Dictionary).merged({"locked": true}, true))
			if buy_items.is_empty():
				line(_t("ui.char.no_spare_goods_offered"), buy_col)
			for bit in buy_items:
				if not (bit is Dictionary):
					continue
				var bd_it: Dictionary = bit as Dictionary
				var biid: String = str(bd_it.get("id", ""))
				if bool(bd_it.get("locked", false)):
					_UI.lbl(
						buy_col,
						(
							"%s %s (%s %s)"
							% [
								_locked_tag(),
								str(bd_it.get("name", biid)),
								_t("ui.char.needs"),
								InteractionRules.localized_band(str(bd_it.get("band_needed", "friendly")), _loc())
							]
						),
						0,
						Color(Illustrated.INK, 0.58),
						false,
						&"",
						"TradeLocked_" + biid
					)
				else:
					var price: int = int(bd_it.get("price", 0))
					var bb := _UI.btn(
						buy_col,
						_t("ui.char.buy_lt", {"p0": str(bd_it.get("name", biid)), "p1": price}),
						Callable(),
						"TradeBuy_" + biid,
						&"",
						Vector2.ZERO,
						null,
						p_stones_t < price
					)
					_set_btn_icon(bb, "lt", 14, colourblind, 4)
					bb.alignment = HORIZONTAL_ALIGNMENT_LEFT
					bb.pressed.connect(
						func():
							action_requested.emit(
								"person_verb", [pid, "trade", {"trade_action": "buy", "item_id": biid}]
							)
					)
			var sell_col := _UI.vbox(trade_cols, -1, "", true)
			_UI.lbl(sell_col, _t("ui.char.sell_their_purse", {"p0": n_stones_t}), 0, null, false, &"RowLabel")
			var sellable: Array = Array(v_block.get("player_sellable", []))
			var t_natal_id: String = str(v_block.get("player_natal_item_id", ""))
			var t_natal_s: int = int(v_block.get("player_natal_seasons", 0))
			var t_natal_pct: float = float(v_block.get("player_natal_bonus_pct", 0.0))
			if sellable.is_empty():
				line(_t("ui.char.no_unequipped_spare_items_to_sell"), sell_col)
			for sit in sellable:
				if not (sit is Dictionary):
					continue
				var sd_it: Dictionary = sit as Dictionary
				var siid: String = str(sd_it.get("id", ""))
				var sprice: int = int(sd_it.get("sell_price", 0))
				var s_guard: Dictionary = _RefiningWindow.check_outbound_item_guard(
					sd_it, t_natal_id, t_natal_s, t_natal_pct, "sell"
				)
				var sb := _UI.btn(null, "", Callable(), "TradeSell_" + siid)
				sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
				if bool(s_guard.blocked):
					sb.text = "%s (Bound)" % str(sd_it.get("name", siid))
					sb.disabled = true
					_UI.ctl(
						sb,
						{
							"a11y": "%s: %s" % [str(sd_it.get("name", siid)), str(s_guard.reason)],
							"tip": {"title": str(sd_it.get("name", siid)), "summary": str(s_guard.reason)}
						}
					)
				else:
					sb.text = _t("ui.char.sell_lt", {"p0": str(sd_it.get("name", siid)), "p1": sprice})
					_set_btn_icon(sb, "lt", 14, colourblind, 4)
					sb.disabled = n_stones_t < sprice or sprice <= 0
					sb.pressed.connect(
						func():
							if bool(s_guard.needs_confirm):
								_armed_natal_outbound = {
									"pid": pid,
									"verb": "trade",
									"params": {"trade_action": "sell", "item_id": siid},
									"text": str(s_guard.confirm_text)
								}
								_rebuild_keep("verbs")
							else:
								action_requested.emit(
									"person_verb", [pid, "trade", {"trade_action": "sell", "item_id": siid}]
								)
					)
				sell_col.add_child(sb)
			if not _armed_natal_outbound.is_empty() and str(_armed_natal_outbound.get("verb", "")) == "trade":
				var nbox := _UI.panel(
					null, Illustrated.recess(Color("#E8D2AA"), Illustrated.CINNABAR, 1, 6.0, 2), "TradeNatalConfirmBox"
				)
				var nc := _UI.vbox(nbox, 4)
				_UI.wlbl(nc, str(_armed_natal_outbound.get("text", "")), 0, Illustrated.INK)
				var nrow := _UI.hbox(nc, 6)
				var nok := _UI.btn(nrow, _t("ui.dao_do.confirm"), Callable(), "ConfirmNatalSell", &"CommitButton")
				var out_p: Dictionary = Dictionary(_armed_natal_outbound.get("params", {})).duplicate(true)
				nok.pressed.connect(
					func():
						_armed_natal_outbound = {}
						action_requested.emit("person_verb", [pid, "trade", out_p])
				)
				var ncan := _UI.btn(nrow, _t("ui.dao_do.cancel"), Callable(), "CancelNatalSell")
				ncan.pressed.connect(
					func():
						_armed_natal_outbound = {}
						_rebuild_keep("verbs")
				)
				sell_col.add_child(nbox)
				focus_later(ncan)
			_UI.btn(col, _t("ui.char.close_trade"), func(): cancel_inline(), "CancelVerb_trade")
			return
		"obligation":
			var chosen_o: String = str(_verb_params.get("obligation_id", ""))
			for o in opts:
				if not (o is Dictionary):
					continue
				var od: Dictionary = o as Dictionary
				var oid: String = str(od.get("id", ""))
				var ob := _UI.btn(col, str(od.get("label", oid)), Callable(), "RepayOpt_" + oid.replace(":", "_"))
				_UI.ctl(ob, {"toggle": true, "pressed": chosen_o == oid, "align": HORIZONTAL_ALIGNMENT_LEFT})
				ob.pressed.connect(
					func():
						_verb_params = {"obligation_id": oid}
						_rebuild_keep("verbs")
				)
			can_confirm = chosen_o != ""
		"call_favour":
			var chosen_b: String = str(_verb_params.get("boon", ""))
			var favs: Array = _call_favour_list(vd, opts)
			var chosen_f: String = str(_verb_params.get("favour_id", ""))
			if chosen_f == "" and not favs.is_empty() and favs[0] is Dictionary:
				chosen_f = str((favs[0] as Dictionary).get("id", (favs[0] as Dictionary).get("kind", "")))
			_UI.lbl(col, _t("ui.char.call_favour.choose_boon"), 0, null, false, &"RowLabel")
			for o in opts:
				if not (o is Dictionary):
					continue
				var od: Dictionary = o as Dictionary
				var bid: String = str(od.get("id", ""))
				if bid == "":
					continue
				var blbl: String = ""
				match bid:
					"sect_intro":
						blbl = _t("ui.char.call_favour.boon_sect_intro")
					"trade_boon":
						blbl = _t("ui.char.call_favour.boon_trade_boon")
					"guide":
						blbl = _t("ui.char.call_favour.boon_guide")
					"insight":
						blbl = _t("ui.char.call_favour.boon_insight")
					_:
						var raw_blbl: String = str(od.get("label", ""))
						blbl = _t_dyn(raw_blbl) if raw_blbl != "" else _t("ui.char.call_favour.boon_insight")
				var bdesc: String = str(od.get("desc", od.get("description", "")))
				var ob := _UI.btn(col, blbl, Callable(), "FavourBoonOpt_" + bid.replace(":", "_"))
				_UI.ctl(ob, {"toggle": true, "pressed": chosen_b == bid, "align": HORIZONTAL_ALIGNMENT_LEFT})
				if bdesc != "":
					TooltipLayer.set_tip(ob, {"title": blbl, "summary": _t_dyn(bdesc)})
				ob.pressed.connect(
					func():
						var np: Dictionary = _verb_params.duplicate(true)
						np["boon"] = bid
						if chosen_f != "":
							np["favour_id"] = chosen_f
						_verb_params = np
						_rebuild_keep("verbs")
				)
			if favs.size() > 1:
				_UI.lbl(col, _t("ui.char.call_favour.settle_owed_favour"), 0, null, false, &"RowLabel")
				for f_raw in favs:
					if not (f_raw is Dictionary):
						continue
					var fd: Dictionary = f_raw as Dictionary
					var fid: String = str(fd.get("id", fd.get("kind", "")))
					if fid == "":
						continue
					var fkind: String = str(fd.get("kind", fid))
					var flbl: String = ""
					match fkind:
						"favour":
							flbl = _t("ui.char.call_favour.source_favour")
						"debt":
							flbl = _t("ui.char.call_favour.source_debt")
						"spared":
							flbl = _t("ui.char.call_favour.source_spared")
						_:
							flbl = _t_dyn(str(fd.get("label", fid)))
					var fb := _UI.btn(col, flbl, Callable(), "FavourSourceOpt_" + fid.replace(":", "_"))
					_UI.ctl(fb, {"toggle": true, "pressed": chosen_f == fid, "align": HORIZONTAL_ALIGNMENT_LEFT})
					fb.pressed.connect(
						func():
							var np: Dictionary = _verb_params.duplicate(true)
							np["favour_id"] = fid
							if chosen_b != "":
								np["boon"] = chosen_b
							_verb_params = np
							_rebuild_keep("verbs")
					)
			can_confirm = chosen_b != "" and (favs.is_empty() or chosen_f != "")
		"curio":
			var chosen_c: String = str(_verb_params.get("item_id", ""))
			for o in opts:
				if not (o is Dictionary):
					continue
				var od: Dictionary = o as Dictionary
				var cid: String = str(od.get("id", ""))
				var cb := _UI.btn(
					col,
					"%s (rarity %d)" % [str(od.get("name", cid)), int(od.get("rarity", 2))],
					Callable(),
					"CurioOpt_" + cid
				)
				_UI.ctl(cb, {"toggle": true, "pressed": chosen_c == cid, "align": HORIZONTAL_ALIGNMENT_LEFT})
				cb.pressed.connect(
					func():
						_verb_params = {"item_id": cid}
						_rebuild_keep("verbs")
				)
			can_confirm = chosen_c != ""
		"wager":
			var wmax: int = int(vd.get("wager_max", 0))
			var stake: int = clampi(int(_verb_params.get("stake", wmax)), 0, wmax)
			if wmax <= 0:
				line(_t("ui.char.nothing_to_wager_empty_purse"), col)
				can_confirm = false
			else:
				var wrow := _UI.hbox(col, 6)
				for frac in [[0.25, "25%"], [0.5, "50%"], [1.0, "Max"]]:
					var val_w: int = maxi(1, int(floorf(float(wmax) * float(frac[0]))))
					var wb := _UI.btn(wrow, "%s (%d LT)" % [str(frac[1]), val_w])
					_UI.ctl(wb, {"toggle": true, "pressed": stake == val_w})
					wb.pressed.connect(
						func():
							_verb_params = {"stake": val_w}
							_rebuild_keep("verbs")
					)
				_UI.lbl(
					col,
					_t("ui.char.stake_linh_thach", {"p0": stake, "p1": wmax}),
					0,
					null,
					false,
					&"",
					"WagerAmountLabel"
				)
		_:
			var notes: Array = []
			if float(vd.get("time", 0.0)) > 0.0:
				notes.append(
					_t(
						"ui.char.spends_season_focus_yield",
						{"p0": "%.2f" % (float(vd.time)), "p1": int(roundf(float(vd.time) * 100.0))}
					)
				)
			if vid == "spar" or vid == "challenge":
				notes.append(_t("ui.char.foreseen_non_lethal_fight_neither_dies_loser"))
			elif vid == "threaten":
				notes.append(
					_t(
						"ui.char.success_odds_drops_attitude_sharply_bold_tar",
						{"p0": int(roundf(maxf(0.0, float(vd.get("threat_chance", 0.0))) * 100.0))}
					)
				)
			elif vid == "provoke":
				notes.append(_t("ui.char.opens_an_immediate_foreseen_duel_with_a_post"))
			elif vid == "declare_enmity":
				notes.append(_t("ui.char.declares_mutual_enmity_30_both_ways_and_drop"))
			elif str(vd.get("group", "")) == "bond":
				var evict: Dictionary = Dictionary(v_block.get("next_evict", {}))
				if not evict.is_empty():
					notes.append(
						_t(
							"ui.char.tie_cap_full_forming_this_bond_would_evict",
							{"p0": str(evict.get("partner", "")), "p1": str(evict.get("kind", ""))}
						)
					)
			if str(vd.get("f7_warning", "")) != "":
				notes.append("{sym:status_warn} " + str(vd.f7_warning))
			if notes.is_empty():
				notes.append(_t("ui.char.confirm", {"p0": _t_dyn(str(vd.get("name", vid)))}))
			var note_bb: String = UiSymbols.auto_decorate_line(" ".join(notes), 14, true, colourblind)
			var note_r: RichTextLabel = _UI.rtxt(col, note_bb, 14, Illustrated.INK, true, "", true)
			note_r.theme_type_variation = &"PaperRichText"
	var btns := _UI.hbox(col, 8)
	var confirm_b := _UI.btn(
		btns,
		_t("ui.dao_do.confirm"),
		Callable(),
		"ConfirmVerb_" + vid,
		&"CommitButton",
		Vector2.ZERO,
		null,
		not can_confirm
	)
	confirm_b.pressed.connect(
		func():
			var payload: Dictionary = _verb_params.duplicate(true)
			_active_verb = ""
			_verb_params = {}
			action_requested.emit("person_verb", [pid, vid, payload])
	)
	var cancel_b := _UI.btn(btns, _t("ui.dao_do.cancel"), func(): cancel_inline(), "CancelVerb_" + vid)
	focus_later(confirm_b if can_confirm else cancel_b)


# The tab row in the sticky header: R-3 Single Tab-Bar SSOT via WindowUiHelpers.tab_strip() / style_active_tab()
# (Ctrl+Tab / Ctrl+Shift+Tab step them; Tab_<id> names and toggle signals preserved).
func _visible_tab_specs() -> Array:
	var specs: Array = []
	var is_detached: bool = _is_detached_observer(view)
	var show_bio: bool = _should_show_biography_tab(view)
	var bio_icon: String = (
		"badge_biography_scroll" if UiSymbols.tex("badge_biography_scroll") != null else "sym_chronicle"
	)
	var bio_lbl: String = _tf("ui.char.tab_biography", "Biography")
	var bio_spec := {
		"id": "biography",
		"label": bio_lbl,
		"name": "Tab_biography",
		"icon_id": bio_icon,
		"a11y": bio_lbl + ((", " + _t("ui.dao_do.selected")) if _tab == "biography" else ""),
	}
	if is_detached and show_bio:
		specs.append(bio_spec)
	for t in TABS:
		var tkey: String = str(t[0])
		if tkey == "interact" and (not shows_other() or is_detached):
			continue
		var lbl_s: String = _t_dyn(str(t[1]))
		var is_act: bool = tkey == _tab
		specs.append(
			{
				"id": tkey,
				"label": lbl_s,
				"name": "Tab_" + tkey,
				"icon_id": str(TAB_ICONS.get(tkey, "")),
				"a11y": lbl_s + ((", " + _t("ui.dao_do.selected")) if is_act else ""),
			}
		)
		if tkey == "overview" and show_bio and not is_detached:
			specs.append(bio_spec)
	return specs


func _build_tabs() -> void:
	var tab_specs: Array = _visible_tab_specs()
	var narrow_tabs: bool = compact or (size.x > 0.0 and size.x < 600.0)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var strip: Control = _UI.tab_strip(header, tab_specs, _tab, open_tab, narrow_tabs)
	strip.name = "Tabs"
	strip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip.custom_minimum_size = Vector2.ZERO
	if strip is HFlowContainer:
		(strip as HFlowContainer).add_theme_constant_override(&"h_separation", 4 if narrow_tabs else 6)
		(strip as HFlowContainer).add_theme_constant_override(&"v_separation", 4)
	var btn_map: Dictionary = Dictionary(strip.get_meta(&"tab_buttons", {}))
	for tkey in btn_map:
		var b: Button = btn_map[tkey] as Button
		if b == null:
			continue
		var is_active: bool = str(tkey) == _tab
		_style_tab_button(b, narrow_tabs, is_active)
		if is_active:
			for rail_spec in [
				["ActiveTabTopGilt", Control.PRESET_TOP_WIDE, 0.0, 2.0],
				["ActiveTabUnderline", Control.PRESET_BOTTOM_WIDE, -2.0, 0.0],
			]:
				var rail := ColorRect.new()
				rail.name = str(rail_spec[0])
				rail.color = Color("#E8C166")
				rail.set_anchors_preset(rail_spec[1] as Control.LayoutPreset)
				rail.offset_top = float(rail_spec[2])
				rail.offset_bottom = float(rail_spec[3])
				rail.offset_left = 2.0
				rail.offset_right = -2.0
				rail.mouse_filter = Control.MOUSE_FILTER_IGNORE
				b.add_child(rail)


## Styles a section tab button through [method WindowUiHelpers.style_active_tab] while preserving compact density
## and the antique-brass 2 px pressed-state contract for active tabs.
static func _style_tab_button(b: Button, is_compact: bool = false, is_active: bool = false) -> void:
	_UI.style_active_tab(b, is_active, is_compact)
	if is_compact:
		b.custom_minimum_size = Vector2(0.0, 26.0)
		b.add_theme_constant_override(&"icon_max_width", 14)
		b.add_theme_constant_override(&"h_separation", 4)
		for st in [&"normal", &"hover", &"pressed", &"hover_pressed"]:
			var sb: StyleBoxFlat = b.get_theme_stylebox(st) as StyleBoxFlat
			if sb != null:
				sb.content_margin_top = 2.0
				sb.content_margin_bottom = 2.0
	if is_active:
		var act_prs := _UI.sb(
			Color("#422819"),
			Illustrated.BRASS,
			2,
			3,
			8.0 if is_compact else 11.0,
			2.0 if is_compact else 5.0,
			1,
			Color(0.06, 0.03, 0.01, 0.35)
		)
		b.add_theme_stylebox_override(&"pressed", act_prs)
		b.add_theme_color_override(&"font_pressed_color", Color("#FFF4D8"))
		b.add_theme_color_override(&"font_hover_pressed_color", Color("#FFF9E8"))
		# Suppress the stark focus outline on the already-highlighted active tab when focused on initial open.
		b.add_theme_stylebox_override(&"focus", StyleBoxEmpty.new())


func _unhandled_input(event: InputEvent) -> void:
	if (
		is_visible_in_tree()
		and event is InputEventKey
		and event.is_pressed()
		and (event as InputEventKey).ctrl_pressed
		and (event as InputEventKey).physical_keycode == KEY_TAB
	):
		step_tab(-1 if (event as InputEventKey).shift_pressed else 1)
		get_viewport().set_input_as_handled()
		return
	if (
		is_visible_in_tree()
		and _tab == "combat"
		and _sel_node > 0
		and event is InputEventKey
		and event.is_pressed()
		and not event.is_echo()
	):
		var k := event as InputEventKey
		if k.physical_keycode == KEY_DELETE or k.physical_keycode == KEY_BACKSPACE:
			var f_cfg: Dictionary = view.get("formations", {}) if view.get("formations") is Dictionary else {}
			var look_only: bool = locked or bool(f_cfg.get("event_waiting", false))
			var foc: Control = get_viewport().gui_get_focus_owner() if get_viewport() != null else null
			var editing_text: bool = foc is LineEdit or foc is TextEdit or foc is SpinBox
			if not look_only and not editing_text:
				var cur: Dictionary = f_cfg.get("current", {}) if f_cfg.get("current") is Dictionary else {}
				var held: String = ""
				for nd in Array(cur.get("nodes", [])):
					if nd is Dictionary and int((nd as Dictionary).get("n", 0)) == _sel_node:
						held = str((nd as Dictionary).get("art", ""))
						break
				if held != "":
					var nsel: int = _sel_node
					_sel_node = 0
					action_requested.emit("place_diagram_art", [nsel, ""])
					_rebuild_keep("formation")
					get_viewport().set_input_as_handled()
					return
	# the gamepad's LT / RT step the tabs here (a tab's sections are short; decided 2026-11-24, round-2 review)
	if is_visible_in_tree() and _owns_focus() and event is InputEventJoypadMotion:
		var m := event as InputEventJoypadMotion
		if m.axis == JOY_AXIS_TRIGGER_LEFT or m.axis == JOY_AXIS_TRIGGER_RIGHT:
			if m.axis_value > 0.6 and not _trigger_held:
				_trigger_held = true
				step_tab(-1 if m.axis == JOY_AXIS_TRIGGER_LEFT else 1)
			elif m.axis_value < 0.3:
				_trigger_held = false
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(event)


## Opens the next ([param dir] 1) or previous (-1) tab, wrapping; Interact only exists for another person in mortal play.
func step_tab(dir: int) -> void:
	var keys: Array = _visible_tab_specs().map(func(sp): return str((sp as Dictionary).get("id", "")))
	if keys.is_empty():
		return
	open_tab(str(keys[posmod(keys.find(_tab) + dir, keys.size())]))


func _build_header(v: Dictionary) -> void:
	_header_portrait_tex = resolve_header_portrait_texture(v)
	call_deferred(&"sync_host_title_portrait")
	var who_name: String = str(v.get("name", ""))
	var nums: HBoxContainer = _UI.header_meta_bar(header, &"paper")
	nums.name = "HeaderMeta"
	nums.add_theme_constant_override(&"separation", 8)
	var ic_px: int = 14 if compact else 16
	var age_group := _UI.hbox(nums, 5 if compact else 6, "", true)
	_add_sym_icon(age_group, "lifespan", ic_px, colourblind, "HeaderLifespanIcon")
	var age := Label.new()
	var age_v: float = float(v.get("age", 0.0))
	var life: float = float(v.get("lifespan", 0.0))
	var warn: bool = HudReadouts.lifespan_warning(age_v, life, lifespan_warn_share)
	age.text = (
		_t("ui.char.age", {"p0": int(age_v), "p1": int(life)}) + " (" + HudReadouts.years_left_text(age_v, life) + ")"
	)
	age.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.apply_surface_ink(age, &"paper", false, &"bad" if warn else &"")
	if warn:
		age.add_theme_color_override(&"font_color", RosewoodTheme.semantic_bad_paper(colourblind))
	if compact:
		age.add_theme_font_size_override("font_size", 13)
	var life_tip: Dictionary = breakdown_tip(
		_t("ui.map.lifespan_tho_nguyen"),
		v.get("breakdowns", {}).get("lifespan", {}),
		_t("ui.map.when_age_reaches_lifespan_this_life_ends"),
		_loc()
	)
	TooltipLayer.set_tip(age, life_tip)
	age_group.add_child(age)
	if warn:
		var badge: PanelContainer = _lifespan_warning_badge(compact, _loc())
		TooltipLayer.set_tip(badge, life_tip)
		age_group.add_child(badge)
	var power_group := _UI.hbox(nums, 5, "HeaderRatingGroup")
	power_group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_add_sym_icon(power_group, "rating", ic_px, colourblind, "HeaderRatingIcon")
	var power := Label.new()
	var p: int = int(v.get("power", -1))
	power.text = (
		_t("ui.hud.box.power")
		+ " "
		+ (
			"—"
			if p < 0
			else (("~" if bool(v.get("provisional", false)) else "") + HudReadouts.stones_text(float(p), _loc()))
		)
	)
	power.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.apply_surface_ink(power, &"paper", false)
	if compact:
		power.add_theme_font_size_override("font_size", 13)
	var power_tip := {
		"title": _t("ui.hud.box.power"),
		"summary": _t("ui.char.your_power_number_from_rated_fights_while_pr")
	}
	TooltipLayer.set_tip(power, power_tip)
	TooltipLayer.set_tip(power_group, power_tip)
	power_group.add_child(power)
	var ss: Dictionary = _resolve_social_status(v)
	var ss_label: String = str(ss.get("label", "")).strip_edges()
	if ss_label != "":
		var ss_badge: PanelContainer = _social_status_badge(ss, compact, colourblind)
		nums.add_child(ss_badge)
	header.accessibility_name = _t("ui.char.character_sheet") + ((", " + who_name) if who_name != "" else "")


static func _normalize_portrait_sex(raw_sex: String) -> String:
	var low: String = raw_sex.strip_edges().to_lower()
	if low in ["f", "female", "nu", "nữ", "woman", "girl"]:
		return "f"
	return "m"


## Resolves the subject's painted portrait texture via [method PortraitPicker.texture_for] from the
## pure-peek sheet / biography DTOs (`portrait`, `portrait_fields`, `person`, or `lineage_tree.subject`
## sex/realm/role/age metadata — zero `WorldDB` access per `ADR-0006`).
func resolve_header_portrait_texture(v: Dictionary = {}) -> Texture2D:
	var src: Dictionary = v if not v.is_empty() else view
	if src.is_empty():
		return null
	var raw_p: Variant = src.get("portrait", null)
	if raw_p is Texture2D:
		return raw_p as Texture2D
	if raw_p is Dictionary and not (raw_p as Dictionary).is_empty():
		var t_p: Texture2D = PortraitPicker.texture_for(raw_p as Dictionary)
		if t_p != null:
			return t_p
	var raw_pf: Variant = src.get("portrait_fields", null)
	if raw_pf is Dictionary and not (raw_pf as Dictionary).is_empty():
		var t_pf: Texture2D = PortraitPicker.texture_for(raw_pf as Dictionary)
		if t_pf != null:
			return t_pf
	var person_d: Dictionary = src.get("person", {}) as Dictionary if src.get("person") is Dictionary else {}
	for pk in ["portrait", "portrait_fields"]:
		var pv: Variant = person_d.get(pk, null)
		if pv is Dictionary and not (pv as Dictionary).is_empty():
			var t_pp: Texture2D = PortraitPicker.texture_for(pv as Dictionary)
			if t_pp != null:
				return t_pp
	var subj_d: Dictionary = {}
	var b2_v: Variant = _bio_v2_cached_data if not _bio_v2_cached_data.is_empty() else src.get("biography_v2", null)
	if b2_v is Dictionary:
		var lt_v: Variant = (b2_v as Dictionary).get("lineage_tree", null)
		if lt_v is Dictionary and (lt_v as Dictionary).get("subject") is Dictionary:
			subj_d = (lt_v as Dictionary)["subject"] as Dictionary
			for sk in ["portrait_fields", "portrait"]:
				var sv: Variant = subj_d.get(sk, null)
				if sv is Dictionary and not (sv as Dictionary).is_empty():
					var t_sp: Texture2D = PortraitPicker.texture_for(sv as Dictionary)
					if t_sp != null:
						return t_sp
	var pid_s: String = str(src.get("id", person_d.get("id", subj_d.get("id", "")))).strip_edges()
	var cast_s: String = str(src.get("cast", src.get("cast_key", subj_d.get("cast", subj_d.get("cast_key", ""))))).strip_edges()
	var sex_raw: String = str(src.get("sex", src.get("gender", ""))).strip_edges()
	if sex_raw == "" and raw_p is Dictionary:
		sex_raw = str((raw_p as Dictionary).get("sex", "")).strip_edges()
	if sex_raw == "":
		sex_raw = str(person_d.get("sex", person_d.get("gender", subj_d.get("sex", subj_d.get("gender", ""))))).strip_edges()
	if pid_s == "" and cast_s == "" and sex_raw == "":
		return null
	var r_idx: int = _resolve_realm_index(src)
	if r_idx < 0:
		r_idx = int(subj_d.get("realm_index", 0))
	var age_v: float = float(src.get("age", subj_d.get("age", 28.0)))
	var life_v: float = float(src.get("lifespan", 0.0))
	var look_s: String = str(src.get("look", subj_d.get("look", ""))).strip_edges()
	if look_s == "":
		if life_v > 0.0 and age_v / life_v >= 0.92:
			look_s = "elder"
		elif age_v < 24.0:
			look_s = "youth"
		else:
			look_s = "prime"
	var role_s: String = str(src.get("role", src.get("rank", subj_d.get("role", "")))).strip_edges().to_lower()
	var dress_s: String = str(src.get("dress", subj_d.get("dress", ""))).strip_edges()
	if dress_s == "":
		dress_s = "sect" if (str(src.get("sect", src.get("sect_name", subj_d.get("sect_id", "")))).strip_edges() != "" or role_s != "") else "loose"
	var tier_s: String = str(src.get("tier", subj_d.get("tier", "high" if r_idx >= 2 else "low"))).strip_edges()
	var query_d := {
		"id": pid_s,
		"cast": cast_s,
		"sex": _normalize_portrait_sex(sex_raw),
		"look": look_s,
		"dress": dress_s,
		"tier": tier_s,
		"realm": maxi(0, r_idx),
		"age": int(age_v),
	}
	var tex: Texture2D = PortraitPicker.texture_for(query_d)
	if tex == null and cast_s != "":
		query_d["cast"] = ""
		tex = PortraitPicker.texture_for(query_d)
	return tex


## Returns the resolved painted portrait texture for the active CharacterWindow header, or null if unavailable.
func get_header_portrait_texture() -> Texture2D:
	if _header_portrait_tex == null and not view.is_empty():
		_header_portrait_tex = resolve_header_portrait_texture(view)
	return _header_portrait_tex


## Synchronizes the parent [WindowHost] title-bar emblem (`WindowIcon`) with the subject's crisp
## top-cropped painted portrait instead of the generic silhouette icon (only while this window is active).
func sync_host_title_portrait() -> void:
	if not is_inside_tree() or not visible:
		return
	var tex: Texture2D = get_header_portrait_texture()
	if tex == null or tex == PlaceholderArt.texture():
		return
	var host: Node = get_parent()
	while host != null and not (host is WindowHost):
		host = host.get_parent()
	if host == null or not (host is WindowHost):
		return
	var wh: WindowHost = host as WindowHost
	if wh.current() != self:
		return
	var icon_tr: TextureRect = wh.find_child("WindowIcon", true, false) as TextureRect
	var icon_frame: Control = wh.find_child("WindowIconFrame", true, false) as Control
	if icon_tr != null:
		icon_tr.texture = Illustrated.top_crop_square(tex)
	if icon_frame != null:
		icon_frame.visible = true


func _resolve_social_status(v: Dictionary) -> Dictionary:
	var raw_ss: Variant = v.get("social_status", null)
	if not (raw_ss is Dictionary) or (raw_ss as Dictionary).is_empty():
		var p_d: Variant = v.get("person", null)
		if p_d is Dictionary and (p_d as Dictionary).get("social_status", null) is Dictionary:
			raw_ss = (p_d as Dictionary).get("social_status")
	if not (raw_ss is Dictionary) or (raw_ss as Dictionary).is_empty():
		var port_d: Variant = v.get("portrait", null)
		if port_d is Dictionary and (port_d as Dictionary).get("social_status", null) is Dictionary:
			raw_ss = (port_d as Dictionary).get("social_status")
	if not (raw_ss is Dictionary) or (raw_ss as Dictionary).is_empty():
		return {}
	return _QCommon.format_social_status(raw_ss as Dictionary, _loc())


## Concise 1-line themed social-status pill for CharacterWindow HeaderMeta (Dao Companion of X,
## Vowed Widow, Vowed Celibate, Solitary Dao-Seeker, Widowed).
static func _social_status_badge(ss: Dictionary, is_compact: bool = false, cb: bool = false) -> PanelContainer:
	var pill := _UI.panel(null, null, "SocialStatusBadge")
	var status_k: String = str(ss.get("status", ""))
	var bg_col: Color = Color("#3A2718") if status_k == "married" else Color("#2B221B")
	var bd_col: Color = Illustrated.BRASS if status_k == "married" else Illustrated.BRASS_DIM
	var sb := _UI.sb(bg_col, bd_col, 1, 3, 6, 1)
	_UI.ctl(pill, {"sb": sb, "sfv": Control.SIZE_SHRINK_CENTER})
	var row_box := _UI.hbox(pill, 4)
	var sym_id: String = "tie_dao_lu" if status_k == "married" else "win_relationships"
	_add_sym_icon(row_box, sym_id, 12 if is_compact else 14, cb, "SocialStatusIcon")
	var lbl := _UI.lbl(row_box, str(ss.get("label", "")), 0, null, false, &"", "SocialStatusLabel")
	lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_UI.ctl(lbl, {"fc": Illustrated.BONE, "fs": 11 if is_compact else 13})
	var summary_s: String = str(ss.get("summary", ""))
	var late_s: String = str(ss.get("late_spouse_name", "")).strip_edges()
	var tip_dict := {
		"title": str(ss.get("label", "")),
		"summary": summary_s,
	}
	if late_s != "" and status_k in ["vowed_widow", "widowed_open"]:
		tip_dict["fact"] = late_s
	TooltipLayer.set_tip(pill, tip_dict)
	TooltipLayer.set_tip(lbl, tip_dict)
	return pill


## Themed brass-and-cinnabar warning pill replacing raw OS hourglass emoji on low remaining lifespan.
static func _lifespan_warning_badge(is_compact: bool = false, loc_override: Loc = null) -> PanelContainer:
	var pill := _UI.panel(null, null, "LifespanWarnBadge")
	var sb := _UI.sb(Illustrated.CINNABAR, Illustrated.BRASS, 1, 3, 5, 1)
	_UI.ctl(pill, {"sb": sb, "sfv": Control.SIZE_SHRINK_CENTER})
	var row_box := _UI.hbox(pill, 4)
	_add_sym_icon(row_box, "status_warn", 12 if is_compact else 14, false, "LifespanWarnIcon")
	var lbl := _UI.lbl(row_box, "", 0, null, false, &"", "LifespanWarnLabel")
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	lbl.text = l.t("ui.char.low") if l != null else "low"
	_UI.ctl(lbl, {"fc": Illustrated.BONE, "fs": 11 if is_compact else 13})
	return pill


func _ensure_history_vi_index(l: Loc) -> void:
	if _history_vi_indexed:
		return
	if l != null:
		var vi_doc: Dictionary = l.load_overlay_document("world_history", "vi")
		var recs: Variant = vi_doc.get("records", null)
		if recs is Dictionary:
			for raw_id in (recs as Dictionary).keys():
				var rv: Variant = (recs as Dictionary)[raw_id]
				if rv is Dictionary:
					var txt: String = str((rv as Dictionary).get("text", "")).strip_edges()
					if txt != "" and not _history_vi_to_id.has(txt):
						_history_vi_to_id[txt] = str(raw_id)
	var live_gd: GameData = gd if gd != null else (l._gd if l != null else null)
	if live_gd != null and live_gd.registry != null and live_gd.registry.has_file("world_history"):
		for raw_ev in Array(live_gd.file("world_history").get("events", [])):
			if raw_ev is Dictionary:
				var ev_d: Dictionary = raw_ev as Dictionary
				var txt_vi: String = str(ev_d.get("text_vi", "")).strip_edges()
				var eid: String = str(ev_d.get("id", "")).strip_edges()
				if txt_vi != "" and eid != "" and not _history_vi_to_id.has(txt_vi):
					_history_vi_to_id[txt_vi] = eid
	if not _history_vi_to_id.is_empty():
		_history_vi_indexed = true


func _format_recent_history_line(entry: Variant) -> String:
	var l: Loc = _loc()
	if entry is Dictionary:
		var ed: Dictionary = entry as Dictionary
		if l != null:
			var rendered: String = l.render_chronicle(ed)
			if rendered != "":
				return rendered
		return str(ed.get("text", ""))
	var raw_txt: String = str(entry).strip_edges()
	if raw_txt == "" or l == null:
		return raw_txt
	_ensure_history_vi_index(l)
	var authored_id: String = str(_history_vi_to_id.get(raw_txt, ""))
	if authored_id != "":
		var rendered: String = l.render_chronicle({"data": {"id": authored_id}, "text": raw_txt})
		if rendered != "":
			return rendered
	return raw_txt


func _sect_rank_label(v: Dictionary) -> String:
	var raw_rank: String = str(v.get("rank", "")).strip_edges()
	var sname: String = str(v.get("sect", "")).strip_edges()
	var low: String = raw_rank.to_lower()
	if sname != "" and (low == "tong_chu" or low == "sect head" or low == "tông chủ" or low == "sect head (tông chủ)"):
		var l: Loc = _loc()
		var loc_code: String = l.active_locale() if l != null else ""
		var live_gd: GameData = gd if gd != null else (l._gd if l != null else null)
		var sex_s: String = str(v.get("gender", v.get("sex", ""))).strip_edges()
		if sex_s == "" and v.get("portrait") is Dictionary:
			sex_s = str((v["portrait"] as Dictionary).get("sex", "")).strip_edges()
		return SectMembers.leader_title_for_sect(live_gd, sname, "vi" if loc_code == "vi" else "", sex_s)
	return raw_rank


func _standing(v: Dictionary) -> String:
	var parts: Array = [
		(
			str(v.get("realm_label", ""))
			+ " L%d" % int(v.get("level", 1))
			+ ((" (" + _t("ui.char.tang", {"p0": int(v.layer)}) + ")") if int(v.get("layer", 0)) > 0 else "")
		)
	]
	if str(v.get("sect", "")) != "":
		var rank_s: String = _sect_rank_label(v)
		parts.append(str(v.sect) + ((", " + rank_s) if rank_s != "" else ""))
	else:
		parts.append(_t("ui.char.loose_cultivator_tan_tu"))
	return " · ".join(parts)


## Maps tie kind keys to a LinkStyle person relation variant (always non-empty so parchment links never fall back to white).
static func _tie_link_variant(kinds: Array) -> String:
	for k in kinds:
		var ks: String = str(k).to_lower()
		if ks in HOSTILE_TIES:
			return "hostile"
	for k in kinds:
		var ks: String = str(k).to_lower()
		if ks in FRIENDLY_TIES:
			return "friend"
	return "neutral"


## Applies dark-on-parchment LinkStyle for a person link and enforces an Art Bible Section 4 fallback (>= 5.5:1 contrast).
static func _apply_paper_person_link(b: LinkButton, variant: String) -> void:
	LinkStyle.apply(b, "person", variant, "paper")
	if not b.has_theme_color_override(&"font_color"):
		var col: Color = Illustrated.INK
		if variant == "hostile":
			col = Color("#8E1B2A")
		elif variant == "friend":
			col = Color("#1F6B3A")
		for cname in [
			&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"
		]:
			b.add_theme_color_override(cname, col)
	b.underline = LinkButton.UNDERLINE_MODE_ALWAYS


func _build_cultivation(v: Dictionary, parent: Control) -> void:
	var mid_h: bool = _is_mid_height()
	var box: VBoxContainer = section_in(parent, "cultivation", _t("ui.hud.box.cultivation"), true, "cultivation")
	if compact:
		box.add_theme_constant_override("separation", 1)
		if box.get_parent() is PanelContainer:
			var sb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 5.0, 2)
			sb.content_margin_top = 2.0
			sb.content_margin_bottom = 2.0
			(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
		var crule: Control = box.find_child("FiligreeRule", true, false) as Control
		if crule != null:
			crule.custom_minimum_size.y = 3.0
	elif mid_h:
		box.add_theme_constant_override("separation", 3)
		if box.get_parent() is PanelContainer:
			var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 2)
			sb.content_margin_top = 5.0
			sb.content_margin_bottom = 5.0
			(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
	var hero_row := _UI.hbox(box, 6 if compact else 10, "RealmHeroRow")
	var crest_px: float = 34.0 if compact else (46.0 if mid_h else 54.0)
	hero_row.add_child(Illustrated.realm_crest(_resolve_realm_index(v), crest_px, true))
	var hero_col := _UI.vbox(hero_row, 0 if compact else 2, "RealmHeroText", true)
	hero_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var realm := _UI.lbl(
		null,
		(
			str(v.get("realm_label", ""))
			+ ((" · " + _t("ui.char.tang", {"p0": int(v.layer)})) if int(v.get("layer", 0)) > 0 else "")
			+ "  L%d" % int(v.get("level", 1))
		),
		0,
		null,
		false,
		&"HeadingLabel" if (compact or mid_h) else &"TitleLabel"
	)
	if compact:
		realm.add_theme_font_size_override("font_size", 15)
	hero_col.add_child(realm)
	var standing_l: Label = line(_standing_rest(v), hero_col)
	if compact:
		standing_l.add_theme_font_size_override("font_size", 12)
	_build_tribulation_buff_badge(v, box)
	var cu: Dictionary = v.get("cultivation", {})
	var bds: Dictionary = v.get("breakdowns", {})
	if bool(cu.get("top", false)):
		line(_t("ui.char.the_highest_realm_there_is_no_next_level"), box)
		return
	var req: float = float(cu.get("requirement", 0.0))
	var share: float = HudReadouts.cultivation_share(float(cu.get("tu_vi", 0.0)), req)
	var bar_box: ProgressBar = Illustrated.gauge(
		share, Illustrated.BRASS, 8.0 if compact else (12.0 if mid_h else 15.0)
	)
	bar_box.accessibility_name = _t(
		"ui.char.cultivation_percent_of", {"p0": int(share * 100.0), "p1": num(float(cu.tu_vi)), "p2": num(req)}
	)
	box.add_child(bar_box)
	# tu vi and rate on one line under the bar (weak-point review 2026-11-24 #2: two rows pushed the sections below off
	# screen): "[cult] Tu vi 120 / 400 (30%) · +12 a season here · [time] next level in 24 seasons"
	var is_held: bool = bool(cu.get("held", false))
	var rate_part: String = (
		("+" + num(float(cu.get("rate", 0.0))) + " " + _t("ui.char.a_season_here"))
		if not is_held
		else _t("ui.char.held_at_the_bottleneck_or_a_realm_cap")
	)
	var nxt: int = int(cu.get("seasons_to_next", -1))
	var next_part: String = (
		_t("ui.char.next_level_in_seasons", {"p0": nxt}) if (nxt > 0 and not is_held) else ""
	)
	var tuvi_base: String = (
		_t("ui.char.tu_vi") + " %s / %s (%d%%)" % [num(float(cu.tu_vi)), num(req), int(share * 100.0)]
	)
	var tuvi_plain: String = (
		"%s · %s%s" % [tuvi_base, rate_part, (" · " + next_part) if next_part != "" else ""]
	)
	var tuvi_fs: int = 12 if compact else (14 if mid_h else 15)
	var tuvi_ic_px: int = UiSymbols.icon_px(tuvi_fs)
	var cult_bb: String = UiSymbols.bb("cult", tuvi_ic_px, colourblind)
	var rate_hex: String = UiSymbols.gilt_hex(true) if is_held else UiSymbols.good_hex(true, colourblind)
	var tuvi_bb: String = (
		("%s " % cult_bb if cult_bb != "" else "")
		+ UiSymbols.escape_bbcode(tuvi_base)
		+ " · [color=%s][b]%s[/b][/color]" % [rate_hex, UiSymbols.escape_bbcode(rate_part)]
	)
	if next_part != "":
		var time_bb: String = UiSymbols.bb("time", tuvi_ic_px, colourblind)
		tuvi_bb += " · " + (("%s " % time_bb) if time_bb != "" else "") + UiSymbols.escape_bbcode(next_part)
	var tl: RichTextLabel = _UI.rtxt(box, tuvi_bb, tuvi_fs, Illustrated.INK, true, "TuViRate", true, tuvi_plain)
	tl.theme_type_variation = &"PaperRichText"
	tl.mouse_filter = Control.MOUSE_FILTER_STOP
	tl.focus_mode = Control.FOCUS_ALL
	TooltipLayer.set_tip(tl, breakdown_tip(_t("ui.char.cultivation_per_season_here"), bds.get("rate", {}), "", _loc()))
	var bn: Dictionary = cu.get("bottleneck", {})
	if bn.is_empty():
		return
	var block := _UI.vbox(box, -1, "Bottleneck")
	var bn_hdr := _UI.hbox(block, 5)
	_add_sym_icon(bn_hdr, "sym_bottleneck", 16, colourblind)
	line(_t("ui.char.bottleneck_great_perfection"), bn_hdr).theme_type_variation = &"RowLabel"
	row(
		_t("ui.char.bar"),
		(
			"%s / %s%s"
			% [
				num(float(bn.tu_vi)),
				num(float(bn.bar_cost)),
				(" (" + _t("ui.char.full") + ")") if bool(bn.full) else ""
			]
		),
		null,
		block
	)
	if str(bn.get("condition", "")) != "":
		row(
			_t("ui.char.condition"),
			(
				("✓ " if bool(bn.condition_met) else "✗ ")
				+ str(bn.condition)
				+ " — "
				+ (_t("ui.sect.gate_met") if bool(bn.condition_met) else _t("ui.sect.gate_not_met"))
			),
			null,
			block
		)
	var has_pill: bool = str(bn.get("pill", "")) != ""
	var pouch: Dictionary = v.get("talisman_pouch", {}) if v.get("talisman_pouch") is Dictionary else {}
	var bt_state: String = str(bn.get("talisman", "none"))
	var bt_used: bool = bt_state == "used" or bool(pouch.get("breakthrough_used_this_step", false))
	var bt_held: bool = bt_state == "held" or int(Dictionary(pouch.get("held_utilities", {})).get("pha_canh", 0)) > 0
	var util_toggles: Dictionary = Dictionary(pouch.get("utility_toggles", {}))
	if not _bt_talisman_synced:
		if util_toggles.has("breakthrough_override"):
			_bt_use_talisman = bool(util_toggles.get("breakthrough_override", true))
		else:
			# Default ON on first pill attempt when a Breakthrough Talisman is held and unused this step.
			_bt_use_talisman = has_pill and bt_held and not bt_used
		_bt_talisman_synced = true
	_icon_row(
		_t("ui.char.pill"),
		(
			(str(bn.pill) + " (" + _t("ui.char.quality", {"p0": int(bn.pill_quality)}) + ")")
			if has_pill
			else _t("ui.char.none_held_a_bare_attempt")
		),
		"sym_pill",
		null,
		block
	)
	_icon_row(
		_t("ui.char.talisman"),
		(
			{
				"used": _t("ui.char.used_this_breakthrough"),
				"held": _t("ui.char.held_burns_on_a_pill_attempt"),
				"none": _t("ui.char.none_held")
			}
			. get(bt_state, "")
		),
		"sym_talisman",
		null,
		block
	)
	if bt_used:
		var step_lock := _UI.panel(
			block, Illustrated.box(Color("#261B14"), Illustrated.BRASS_DIM, 1, 4.0, 2), "BreakthroughTalismanStepLock"
		)
		var sl_lbl := _UI.wlbl(
			step_lock, _t("ui.char.locked_breakthrough_talisman_used_this_break"), 12, Color(Illustrated.BONE, 0.78)
		)
		_UI.ctl(
			step_lock,
			{
				"a11y": sl_lbl.text,
				"tip":
				{
					"title": _t("ui.char.breakthrough_talisman_pha_canh_phu"),
					"summary": _t("ui.char.already_consumed_on_this_realm_step_another")
				}
			}
		)
	elif bt_held:
		var bt_row := _UI.hbox(null, 6, "BreakthroughTalismanRow")
		var bt_toggle := CheckButton.new()
		bt_toggle.name = "BreakthroughTalismanToggle"
		bt_toggle.text = _t("ui.char.use_breakthrough_talisman_pha_canh_phu")
		bt_toggle.button_pressed = _bt_use_talisman and has_pill
		bt_toggle.disabled = locked or not has_pill
		bt_toggle.add_theme_color_override("font_color", Illustrated.BONE)
		bt_toggle.add_theme_color_override("font_pressed_color", Color("#F4E5C0"))
		bt_toggle.add_theme_color_override("font_hover_color", Color("#F4E5C0"))
		bt_toggle.add_theme_color_override("font_hover_pressed_color", Color("#F4E5C0"))
		bt_toggle.add_theme_color_override("font_disabled_color", RosewoodTheme.DISABLED_PAPER_INK)
		var bt_tip: Dictionary = {
			"title": _t("ui.char.breakthrough_talisman_pha_canh_phu"),
			"fact": _t("ui.char.pill_attempts_only_default_on_first_pill_att"),
			"summary":
			(
				_t("ui.char.locked_while_an_event_waits_look_only_lock")
				if locked
				else (
					_t("ui.char.requires_a_breakthrough_pill_bare_attempts_c")
					if not has_pill
					else _t("ui.char.burns_on_a_pill_breakthrough_attempt_to_add")
				)
			),
		}
		bt_toggle.accessibility_name = (
			"%s: %s"
			% [
				bt_toggle.text,
				(
					_t("ui.char.locked_2")
					if locked
					else (
						_t("ui.char.pill_required")
						if not has_pill
						else (_t("ui.char.on") if bt_toggle.button_pressed else _t("ui.char.off"))
					)
				)
			]
		)
		TooltipLayer.set_tip(bt_toggle, bt_tip)
		bt_toggle.toggled.connect(
			func(on: bool):
				_bt_use_talisman = on
				action_requested.emit(
					"toggle_utility_talisman", [{"context": "breakthrough", "template_id": "pha_canh", "on": on}]
				)
				if breakthrough_quote_reader.is_valid():
					_rebuild_keep("cultivation")
		)
		bt_row.add_child(bt_toggle)
		if locked:
			var lbadge: PanelContainer = lock_badge(bt_tip)
			bt_row.add_child(lbadge)
			bt_toggle.set_meta(&"lock_badge", lbadge)
		block.add_child(bt_row)
	var use_tal_live: bool = has_pill and bt_held and not bt_used and _bt_use_talisman
	var force_bare_live: bool = has_pill and not bool(bn.get("condition_met", true))
	var bt_quote: Dictionary = _resolve_breakthrough_quote(bn, use_tal_live, force_bare_live)
	var has_quote: bool = not bt_quote.is_empty() and bool(bt_quote.get("ok", true))
	var chance: float = (
		float(bt_quote.get("chance", bn.get("chance", 0.0))) * 100.0
		if has_quote
		else float(bn.get("chance", 0.0)) * 100.0
	)
	var burn_avail: bool = has_quote and bool(bt_quote.get("burn_life_available", false))
	var burn_active: bool = burn_avail and _bt_burn_life
	var combined_pct: float = (
		float(bt_quote.get("combined_chance", bt_quote.get("chance", 0.0))) * 100.0 if has_quote else chance
	)
	var risk: float = (
		float(bt_quote.get("backlash_after_fail", bn.get("backlash", 0.0)))
		if has_quote
		else float(bn.get("backlash", 0.0))
	)
	var attempt_val_txt: String = "%.1f%% " % chance + _t("ui.char.success")
	if burn_active and combined_pct > chance + 0.05:
		attempt_val_txt = _tf(
			"ui.char.bt_attempt_combined",
			"{base}% (→ {combined}% w/ burn-life retry)",
			{"base": "%.1f" % chance, "combined": "%.1f" % combined_pct}
		)
	var bt_bd_src: Variant = (
		bt_quote.get("breakdown_dict", bds.get("breakthrough", {}))
		if (has_quote and bt_quote.get("breakdown_dict", null) is Dictionary and not (bt_quote["breakdown_dict"] as Dictionary).is_empty())
		else bds.get("breakthrough", {})
	)
	var bt_attempt_row: HBoxContainer = _icon_row(
		_t("ui.char.this_attempt"),
		attempt_val_txt,
		"sym_breakthrough",
		breakthrough_breakdown_tip(_t("ui.char.breakthrough_chance"), bt_bd_src, "", _loc()),
		block,
		RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else RosewoodTheme.SEMANTIC_GOOD_PAPER
	)
	bt_attempt_row.name = "BreakthroughAttemptRow"
	var bn_extras_v: Variant = bn.get("extras", null)
	if bn_extras_v is Dictionary and not (bn_extras_v as Dictionary).is_empty():
		_Preflight.build_breakthrough_soft_knee_badge(bn_extras_v as Dictionary, block, _loc(), compact)
	if has_quote and bool(bt_quote.get("gp_pavilion_available", false)):
		var gp_lbl: String = str(bt_quote.get("gp_pavilion_label", "Tĩnh Thất"))
		var gp_fee: int = int(bt_quote.get("gp_fee", 0))
		var gp_aff: bool = bool(bt_quote.get("gp_pavilion_affordable", true))
		var gp_bl_mult: float = float(bt_quote.get("gp_backlash_mult", 1.0))
		var gp_bl_pct: int = int(roundf((1.0 - gp_bl_mult) * 100.0))
		var gp_val: String = (
			_tf(
				"ui.char.bt_pavilion_active",
				"{label} · {fee} Spirit Stones{bl}",
				{
					"label": gp_lbl,
					"fee": HudReadouts.stones_text(float(gp_fee)),
					"bl": (" · −%d%% Heart Demon" % gp_bl_pct) if gp_bl_pct > 0 else "",
				}
			)
			if gp_aff
			else _tf(
				"ui.char.bt_pavilion_unaffordable",
				"{label} · needs {fee} Spirit Stones (unaffordable)",
				{"label": gp_lbl, "fee": HudReadouts.stones_text(float(gp_fee))}
			)
		)
		var gp_row: HBoxContainer = _icon_row(
			_tf("ui.char.bt_pavilion_label", "Tĩnh Thất Pavilion"),
			gp_val,
			"win_abode",
			{
				"title": gp_lbl,
				"fact": _tf(
					"ui.centre.cost.linh_thach",
					"{p0} Spirit Stones",
					{"p0": HudReadouts.stones_text(float(gp_fee))}
				),
				"summary": _tf(
					"ui.char.bt_pavilion_tip",
					"Great Project breakthrough sanctuary bonus and backlash damping when fee is affordable."
				),
			},
			block,
			(RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else RosewoodTheme.SEMANTIC_GOOD_PAPER)
			if gp_aff
			else (RosewoodTheme.SEMANTIC_BAD_PAPER_CB if colourblind else Illustrated.CINNABAR)
		)
		gp_row.name = "BreakthroughPavilionRow"
	if has_quote and bt_quote.get("protector", null) is Dictionary and bool((bt_quote["protector"] as Dictionary).get("active", false)):
		var prot: Dictionary = bt_quote["protector"] as Dictionary
		var p_name: String = str(prot.get("protector_name", "Hộ Pháp"))
		var p_bond: String = str(prot.get("bond_kind", ""))
		var tv_save_pct: int = int(roundf((1.0 - float(prot.get("tu_vi_loss_mult", 1.0))) * 100.0))
		var tm_save_pct: int = int(roundf((1.0 - float(prot.get("tam_ma_gain_mult", 1.0))) * 100.0))
		var prot_txt: String = _tf(
			"ui.char.bt_protector_shield",
			"{name} (−{tv}% Tu Vi loss · −{tm}% Heart Demon · 0% odds Δ)",
			{"name": p_name, "tv": tv_save_pct, "tm": tm_save_pct}
		)
		var prot_row: HBoxContainer = _icon_row(
			_tf("ui.char.bt_protector_label", "Hộ Pháp Protector"),
			prot_txt,
			"win_relationships",
			{
				"title": _tf("ui.char.bt_protector_title", "Hộ Pháp Backlash Shield"),
				"fact": "%s (%s)" % [p_name, p_bond] if p_bond != "" else p_name,
				"summary": _tf(
					"ui.char.bt_protector_tip",
					"Co-located Master/Dao Companion shields breakthrough failure backlash without changing breakthrough odds."
				),
			},
			block,
			RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else RosewoodTheme.SEMANTIC_GOOD_PAPER
		)
		prot_row.name = "BreakthroughProtectorRow"
	var bl_bd_src: Variant = (
		bt_quote.get("backlash_after_fail_breakdown", bds.get("backlash", {}))
		if (has_quote and bt_quote.get("backlash_after_fail_breakdown", null) is Dictionary and not (bt_quote["backlash_after_fail_breakdown"] as Dictionary).is_empty())
		else bds.get("backlash", {})
	)
	var risk_val_txt: String = "%.0f%% " % risk + _t("ui.char.if_it_fails")
	if has_quote and (float(bt_quote.get("projected_fail_tam_ma", 0.0)) > 0.0 or float(bt_quote.get("projected_fail_tam_ma_gain", 0.0)) > 0.0):
		var fail_tm: float = float(bt_quote.get("projected_fail_tam_ma", 0.0))
		var fail_tm_gain: float = float(bt_quote.get("projected_fail_tam_ma_gain", 0.0))
		risk_val_txt = _tf(
			"ui.char.bt_post_fail_risk",
			"{risk}% after failure (Heart Demon +{gain} → {tm})",
			{"risk": "%.0f" % risk, "gain": "%.0f" % fail_tm_gain, "tm": "%.0f" % fail_tm}
		)
	var risk_row: HBoxContainer = _icon_row(
		_t("ui.char.qi_deviation"),
		risk_val_txt,
		"sym_heart_demon",
		breakdown_tip(_t("ui.char.qi_deviation_chance"), bl_bd_src, "", _loc()),
		block,
		(RosewoodTheme.SEMANTIC_BAD_PAPER_CB if colourblind else Illustrated.CINNABAR) if risk > 0.0 else null
	)
	risk_row.name = "BreakthroughPostFailRow"
	if has_quote and bool(bt_quote.get("failure_is_lethal", false)):
		var lethal_thresh: float = float(bt_quote.get("backlash_death_threshold", 90.0))
		var fail_tm_l: float = float(bt_quote.get("projected_fail_tam_ma", 0.0))
		var lethal_pct: float = float(bt_quote.get("lethal_chance", 0.0)) * 100.0
		var lethal_box := _UI.panel(
			block,
			Illustrated.box(Color("#4A1416"), Color("#E6A94C"), 2, 6.0, 3),
			"BreakthroughLethalWarning",
			true
		)
		var lethal_row := _UI.hbox(lethal_box, 6, "", true)
		_add_sym_icon(lethal_row, "status_warn", 16, colourblind)
		var lethal_txt: String = _tf(
			"ui.char.bt_lethal_warning",
			"LETHAL THRESHOLD: Projected failure reaches {tm} Heart Demon (≥ {thresh}) — {pct}% fatal Qi deviation risk!",
			{"tm": "%.0f" % fail_tm_l, "thresh": "%.0f" % lethal_thresh, "pct": "%.1f" % lethal_pct}
		)
		var lethal_lbl := _UI.wlbl(lethal_row, lethal_txt, 12, Color("#FFD98A"), &"", "BreakthroughLethalLabel", true)
		_UI.ctl(
			lethal_box,
			{
				"a11y": lethal_lbl.text,
				"tip": {
					"title": _tf("ui.char.bt_lethal_title", "Fatal Qi Deviation Threshold"),
					"fact": "%.0f / %.0f Heart Demon" % [fail_tm_l, lethal_thresh],
					"summary": lethal_txt,
				},
			}
		)
	if burn_avail:
		var age_cost: float = float(bt_quote.get("burn_life_age_cost", bt_quote.get("age_cost_years", 0.0)))
		var life_before: float = float(bt_quote.get("lifespan_remaining_before", 0.0))
		var life_after: float = float(bt_quote.get("lifespan_remaining_after", 0.0))
		var retry_pct: float = float(bt_quote.get("retry_chance", 0.0)) * 100.0
		var burn_comb_pct: float = float(bt_quote.get("burn_life_combined_chance", bt_quote.get("combined_chance", 0.0))) * 100.0
		var burn_box := _UI.panel(
			block,
			Illustrated.box(Color("#2B1A12"), Color("#E6A94C") if _bt_burn_life else Illustrated.BRASS_DIM, 1, 6.0, 3),
			"BreakthroughBurnLifeBox",
			true
		)
		var burn_col := _UI.vbox(burn_box, 2, "", true)
		var burn_cb := CheckBox.new()
		burn_cb.name = "BreakthroughBurnLifeToggle"
		burn_cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		burn_cb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		burn_cb.text = _tf(
			"ui.char.bt_burn_life_label",
			"Thiêu Thọ Phá Cảnh (Burn {cost}y lifespan on failure for immediate retry)",
			{"cost": "%.1f" % age_cost}
		)
		burn_cb.button_pressed = _bt_burn_life
		burn_cb.disabled = locked
		burn_cb.add_theme_color_override("font_color", Color("#F5E6C4"))
		burn_cb.add_theme_color_override("font_pressed_color", Color("#FFD98A"))
		burn_cb.add_theme_color_override("font_hover_color", Color("#FFE8B0"))
		var burn_detail_txt: String = _tf(
			"ui.char.bt_burn_life_detail",
			"Age cost: −{cost}y · Lifespan left: {before}y → {after}y · Retry: {retry}% · Combined: {combined}%",
			{
				"cost": "%.1f" % age_cost,
				"before": "%.1f" % life_before,
				"after": "%.1f" % life_after,
				"retry": "%.1f" % retry_pct,
				"combined": "%.1f" % burn_comb_pct,
			}
		)
		TooltipLayer.set_tip(
			burn_cb,
			{
				"title": _tf("ui.char.bt_burn_life_tip_title", "Đạo Đồ Cap #23 — Thiêu Thọ Phá Cảnh"),
				"fact": "%.1f%% → %.1f%%" % [chance, burn_comb_pct],
				"summary": burn_detail_txt,
			}
		)
		burn_cb.accessibility_name = "%s. %s" % [burn_cb.text, burn_detail_txt]
		burn_cb.toggled.connect(
			func(on: bool):
				_bt_burn_life = on
				_rebuild_keep("cultivation")
		)
		burn_col.add_child(burn_cb)
		_UI.wlbl(burn_col, burn_detail_txt, 12, Color("#E5D1A4"), &"", "BreakthroughBurnLifeDetail", true)
	row(_t("ui.char.bare_attempts"), "%d / %d" % [int(bn.bare_attempts), int(bn.bare_cap)], null, block)
	var tk: Dictionary = bn.get("tribulation", {}) if bn.get("tribulation") is Dictionary else {}
	var tk_active: bool = bool(tk.get("active", false))
	if tk_active:
		_build_tribulation_bottleneck(tk, block)
	var actions := _UI.hbox(block)
	if not bool(bn.full):
		line(_t("ui.char.fill_the_bar_to_attempt"), block)
		return
	if _armed and not locked:
		var disp_chance: float = combined_pct if burn_active else chance
		var ask := _UI.wlbl(
			block,
			_t(
				"ui.char.attempt_the_breakthrough_success_qi_deviatio", {"p0": "%.0f" % (disp_chance), "p1": "%.0f" % (risk)}
			),
			0,
			null,
			&"",
			"",
			true
		)
		ask.accessibility_name = ask.text + " " + _t("ui.abode.confirm_or_cancel")
		block.move_child(ask, actions.get_index())
		if tk_active:
			var tk_warn := _UI.lbl(null, "", 0, null, false, &"", "TribulationArmedWarning")
			var wcnt: int = int(tk.get("wave_count", 3))
			var warn_txt: String = _t("ui.char.on_success_heavenly_tribulation_begins_immed", {"p0": wcnt})
			if bool(tk.get("has_escape_art", false)):
				warn_txt += " " + _t("ui.char.escape_arts_cannot_flee_a_heavenly_tribulati")
			tk_warn.text = warn_txt
			tk_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tk_warn.add_theme_color_override("font_color", Illustrated.CINNABAR)
			block.add_child(tk_warn)
			block.move_child(tk_warn, actions.get_index())
		var use_tal_on_confirm: bool = has_pill and bt_held and not bt_used and _bt_use_talisman
		var use_burn_on_confirm: bool = burn_avail and _bt_burn_life
		var confirm := action_button(
			_t("ui.dao_do.confirm"),
			"breakthrough",
			[has_pill and not bool(bn.condition_met), use_tal_on_confirm, use_burn_on_confirm],
			actions
		)
		confirm.name = "ConfirmBreakthrough"
		confirm.theme_type_variation = &"CommitButton"
		confirm.pressed.connect(func(): _armed = false)
		var cancel := _UI.btn(actions, "", _disarm, "CancelBreakthrough")
		cancel.text = _t("ui.dao_do.cancel")
		focus_later(cancel)
	else:
		var attempt := _UI.btn(
			null, _t("ui.char.attempt_breakthrough"), Callable(), "AttemptBreakthrough", &"", Vector2.ZERO, null, locked
		)
		attempt.accessibility_name = (
			_t("ui.char.attempt_breakthrough") + ((": " + _t("ui.window.locked_event_waits")) if locked else "")
		)
		var attempt_tip: Variant = (
			{"title": _t("ui.char.attempt_breakthrough"), "summary": _t("ui.window.locked_event_waits")}
			if locked
			else null
		)
		if attempt_tip != null:
			TooltipLayer.set_tip(attempt, attempt_tip)
		attempt.pressed.connect(_arm)
		actions.add_child(attempt)
		if locked:
			actions.add_theme_constant_override(&"separation", 6)
			var badge: PanelContainer = lock_badge(attempt_tip)
			actions.add_child(badge)
			attempt.set_meta(&"lock_badge", badge)


func _resolve_breakthrough_quote(bn: Dictionary, use_talisman: bool, force_bare: bool) -> Dictionary:
	if breakthrough_quote_reader.is_valid():
		var raw_q: Variant = breakthrough_quote_reader.call(
			{
				"use_talisman": use_talisman,
				"burn_life": _bt_burn_life,
				"force_bare": force_bare,
			}
		)
		if raw_q is Dictionary and not (raw_q as Dictionary).is_empty():
			return raw_q as Dictionary
	if bn.get("quote", null) is Dictionary and not (bn["quote"] as Dictionary).is_empty():
		return bn["quote"] as Dictionary
	if view.get("breakthrough_quote", null) is Dictionary and not (view["breakthrough_quote"] as Dictionary).is_empty():
		return view["breakthrough_quote"] as Dictionary
	return {}


func _build_tribulation_bottleneck(tk: Dictionary, block: Control) -> void:
	var wcnt: int = int(tk.get("wave_count", 3))
	var pool: Array = Array(tk.get("pool", []))
	var status := _UI.panel(block, Illustrated.box(Color("#3B1618"), Illustrated.BRASS, 1, 6.0, 2), "TribulationStatus")
	status.focus_mode = Control.FOCUS_ALL
	var scol := _UI.vbox(status, 4)
	var slbl := _UI.wlbl(
		scol,
		_t("ui.char.thien_kiep_heavenly_tribulation_waves_losing", {"p0": wcnt}),
		0,
		Illustrated.BONE,
		&"",
		"TribulationStatusLabel"
	)
	_UI.ctl(
		status,
		{
			"a11y": slbl.text,
			"tip":
			{
				"title": _t("ui.char.heavenly_tribulation_thien_kiep"),
				"fact": _t("ui.char.waves_bosses_in_pool", {"p0": wcnt, "p1": pool.size()}),
				"summary": _t("ui.char.foreseen_fight_series_with_no_healing_betwee")
			}
		}
	)
	if bool(tk.get("has_escape_art", false)):
		var esc_row := _UI.hbox(scol, 5)
		_add_sym_icon(esc_row, "status_warn", 16, colourblind)
		_UI.wlbl(
			esc_row,
			_t("ui.char.escape_arts_cannot_flee_a_heavenly_tribulati"),
			0,
			Color("#FFD98A"),
			&"",
			"TribulationEscapeWarning",
			true
		)
	var toggle := _UI.btn(
		scol,
		_t("ui.char.hide_boss_pool_d" if _tk_pool_open else "ui.char.inspect_boss_pool_d_bosses", {"p0": pool.size()}),
		Callable(),
		"ToggleTribulationPool",
		&"",
		Vector2.ZERO,
		_t("ui.char.show_every_boss_in_the_tribulation_pool_with")
	)
	_UI.ctl(
		toggle,
		{
			"toggle": true,
			"pressed": _tk_pool_open,
			"a11y": _t("ui.char.toggle_heavenly_tribulation_boss_pool_previe", {"p0": pool.size()})
		}
	)
	toggle.pressed.connect(
		func():
			_tk_pool_open = not _tk_pool_open
			_rebuild_keep("cultivation")
	)
	if _tk_pool_open and not pool.is_empty():
		var pbox := _UI.vbox(scol, 3, "TribulationPoolPreview")
		var total_w: float = 0.0
		for raw_b in pool:
			if raw_b is Dictionary:
				total_w += maxf(0.0, float((raw_b as Dictionary).get("weight", 0.0)))
		var l_cw: Loc = _loc()
		for raw_b in pool:
			if not (raw_b is Dictionary):
				continue
			var b: Dictionary = raw_b as Dictionary
			var bid: String = str(b.get("id", ""))
			var bname: String = str(b.get("name", bid if bid != "" else "?"))
			if l_cw != null and bid != "":
				var loc_bn: String = l_cw.resolve_optional_data("tribulation_bosses", bid, "name")
				if not loc_bn.is_empty():
					bname = loc_bn
			var bw: float = float(b.get("weight", 1.0))
			var share_s: String = TribulationScreen.format_pct(bw / total_w) if total_w > 0.0 else "—"
			var art_labels: PackedStringArray = []
			for raw_a in Array(b.get("arts", [])):
				var aid: String = str(raw_a)
				var albl: String = (
					l_cw.resolve_optional_data("combat_library", aid, "name") if (l_cw != null and aid != "") else ""
				)
				art_labels.append(albl if not albl.is_empty() else aid)
			var arts_s: String = ", ".join(art_labels) if not art_labels.is_empty() else _t("ui.fight.none")
			var mk_lbl: String = TribulationScreen.threat_label(str(b.get("main_kind", "")), l_cw)
			_UI.wlbl(
				pbox,
				(
					"• %s [%s · w=%.1f (%s) · ×%.2f] — %s"
					% [
						bname,
						mk_lbl,
						bw,
						share_s,
						float(b.get("boss_pool_mult", 1.0)),
						arts_s
					]
				),
				0,
				Illustrated.BONE
			)


func _tribulation_buffs_of(v: Dictionary) -> Array:
	var raw: Array = Array(v.get("tribulation_buffs", []))
	if raw.is_empty() and v.get("fate") is Dictionary:
		raw = Array((v.fate as Dictionary).get("tribulation_buffs", []))
	if not raw.is_empty():
		return raw
	# Fallback: detect tribulation_tempered lines inside breakdowns if no explicit array was attached.
	var found_lines: Array = []
	var bds: Dictionary = v.get("breakdowns", {}) if v.get("breakdowns") is Dictionary else {}
	for bk in bds.keys():
		var bd_v: Variant = bds[bk]
		if bd_v is Dictionary:
			for ln in Array((bd_v as Dictionary).get("lines", [])):
				var s: String = str(ln)
				if s.contains("tribulation_tempered"):
					found_lines.append(s)
	if not found_lines.is_empty():
		return [
			{
				"source": "tribulation_tempered",
				"label": "Thiên Kiếp tôi luyện (Tribulation-Tempered)",
				"lines": found_lines
			}
		]
	return []


func _build_tribulation_buff_badge(v: Dictionary, parent: Control) -> void:
	var buffs: Array = _tribulation_buffs_of(v)
	if buffs.is_empty():
		return
	var badge := _UI.panel(
		parent, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 6.0, 2), "TribulationTemperedBadge"
	)
	badge.focus_mode = Control.FOCUS_ALL
	var col := _UI.vbox(badge, 2)
	var all_lines: Array = []
	var l_tb: Loc = _loc()
	for raw_b in buffs:
		if not (raw_b is Dictionary):
			continue
		var b: Dictionary = raw_b as Dictionary
		var b_sid: String = str(b.get("step_id", ""))
		var lbl: String = str(b.get("label", _t("ui.char.thien_kiep_toi_luyen_tribulation_tempered")))
		if l_tb != null and b_sid != "":
			var loc_lbl: String = l_tb.resolve_optional_data("tribulation_rules", b_sid, "tempered_buff_label")
			if not loc_lbl.is_empty():
				lbl = loc_lbl
		var parts: Array = []
		for raw_m in Array(b.get("mods", [])):
			if raw_m is Dictionary:
				parts.append(TribulationScreen.format_mod_line(raw_m as Dictionary, l_tb))
		for ln in Array(b.get("lines", [])):
			parts.append(str(ln))
		all_lines.append_array(parts)
		_UI.wlbl(col, "✦ " + lbl + ((" · " + ", ".join(parts)) if not parts.is_empty() else ""), 0, Illustrated.GILT)
	_UI.ctl(
		badge,
		{
			"a11y":
			(
				_t("ui.char.tribulation_tempered_lasting_buff")
				+ ((": " + ", ".join(all_lines)) if not all_lines.is_empty() else "")
			),
			"tip":
			{
				"id": "tribulation_tempered",
				"title": _t("ui.char.thien_kiep_toi_luyen_tribulation_tempered"),
				"fact": _t("ui.char.lasting_buff_tribulation_tempered"),
				"summary": _t("ui.char.granted_permanently_upon_surviving_heavenly"),
				"lines": all_lines
			}
		}
	)


func _arm() -> void:
	_armed = true
	_rebuild_keep("cultivation")


func _disarm() -> void:
	_armed = false
	_rebuild_keep("cultivation")


## Esc closes an open chooser, active verb panel, or disarms first (character-sheet.md Interaction Map). Returns true when it did.
func cancel_inline() -> bool:
	if not _armed_natal_outbound.is_empty():
		_armed_natal_outbound = {}
		_rebuild_keep("verbs")
		return true
	if _active_verb != "":
		_active_verb = ""
		_verb_params = {}
		_rebuild_keep("verbs")
		return true
	if _armed:
		_disarm()
		return true
	if _tk_pool_open:
		_tk_pool_open = false
		_rebuild_keep("cultivation")
		return true
	if not _chooser_slot.is_empty():
		_chooser_slot = {}
		_rebuild_keep("cong_phap")
		return true
	if _sel_node > 0:
		_sel_node = 0
		_rebuild_keep("formation")
		return true
	return false


func _rebuild_keep(sect: String) -> void:
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", _event_locked)
	scroll.set_deferred("scroll_vertical", y)
	if sect != "":
		pass


# The traits row (the mock-up's medallions): personality, calling, fate and gained traits as chips.
func _build_traits(v: Dictionary, parent: Control) -> void:
	var mid_h: bool = _is_mid_height()
	var box: VBoxContainer = section_in(parent, "traits", _t("ui.char.traits"), true, "status_star")
	var ts: Array = Array(v.get("traits", []))
	if ts.is_empty():
		box.add_theme_constant_override("separation", 0 if compact else (2 if mid_h else 3))
		if box.get_parent() is PanelContainer:
			var sb := Illustrated.box(
				Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 1.0 if compact else (4.0 if mid_h else 5.0), 2
			)
			sb.content_margin_left = 6.0 if compact else 8.0
			sb.content_margin_right = 6.0 if compact else 8.0
			(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
		var note_text: String = _t("ui.char.none_yet_deeds_and_fate_give_traits_as_your")
		if compact and box.get_child_count() >= 2:
			# Collapse empty TRAITS into one slim header + note line so Linh căn and Vitals stay clear at 720p
			var heading: Control = box.get_child(0) as Control
			var rule: Control = box.get_child(1) as Control
			rule.visible = false
			box.remove_child(heading)
			heading.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			for hc in heading.get_children():
				if hc is Label:
					(hc as Label).size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
					(hc as Label).autowrap_mode = TextServer.AUTOWRAP_OFF
					(hc as Label).add_theme_font_size_override("font_size", 12)
				elif hc is TextureRect:
					(hc as TextureRect).custom_minimum_size = Vector2(14, 14)
			var slim := _UI.hbox(box, 5, "EmptyTraitsRow")
			slim.add_child(heading)
			var empty := _UI.lbl(slim, "·  " + note_text, 12, Color(Illustrated.INK, 0.72), false, &"", "", true)
			_UI.ctl(
				empty,
				{
					"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
					"tip": {"title": _t("ui.char.traits"), "summary": note_text}
				}
			)
			box.move_child(slim, 0)
			return
		var empty: Label = line(note_text, box)
		_UI.ctl(empty, {"fs": 14, "fc": Color(Illustrated.INK, 0.72)})
		return
	if compact:
		box.add_theme_constant_override("separation", 1)
		if box.get_parent() is PanelContainer:
			var tsb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 5.0, 2)
			tsb.content_margin_top = 2.0
			tsb.content_margin_bottom = 2.0
			(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", tsb)
		var trule: Control = box.find_child("FiligreeRule", true, false) as Control
		if trule != null:
			trule.custom_minimum_size.y = 3.0
	elif mid_h:
		box.add_theme_constant_override("separation", 3)
		if box.get_parent() is PanelContainer:
			var tsb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 2)
			tsb.content_margin_top = 4.0
			tsb.content_margin_bottom = 4.0
			(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", tsb)
	var flow := _UI.hflow(box, 5 if compact else 6, 3 if compact else (4 if mid_h else 6))
	for t in ts:  # icons only; hover (or Q) shows the trait (user 2026-11-24: "much like in ck")
		flow.add_child(_trait_chip(_localize_trait_row(t), 32.0 if compact else (38.0 if mid_h else 44.0)))


func _localize_trait_row(raw_t: Variant) -> Dictionary:
	if not (raw_t is Dictionary):
		return {}
	var t: Dictionary = (raw_t as Dictionary).duplicate(true)
	var tid: String = str(t.get("id", ""))
	if tid.is_empty():
		return t
	var l: Loc = _loc()
	var nm: String = l.resolve_data("traits", tid, "name", t, "en")
	if not nm.is_empty() and not nm.begins_with("[MISSING:"):
		t["name"] = nm
	var sm: String = l.resolve_data("traits", tid, "summary", t, "en")
	if not sm.is_empty() and not sm.begins_with("[MISSING:"):
		t["summary"] = sm
		if t.has("meaning"):
			t["meaning"] = sm
	return t


## Injects a precomputed talent tier-name lookup map ({trait_id: {tier_name_lower: tier_int}}) from
## [method GameQuery.talent_tier_map] / [method GameQuery.talent_tier_map_from_data] (ADR-0012: zero
## direct FileAccess reads of res://assets/data/*.json in UI code).
static func configure_talent_tiers(tier_map: Dictionary) -> void:
	_talent_tier_cache = tier_map.duplicate(true)


## Resolves the 1-based tier rank of a trait row [param t] (0 when untiered).
## Prefers the explicit [code]tier[/code] field supplied by [method GameQuery.traits_view], falling
## back to the injected [member _talent_tier_cache] if a synthetic row omitted [code]tier[/code].
static func trait_tier(t: Dictionary) -> int:
	var explicit: int = int(t.get("tier", 0))
	if explicit > 0:
		return explicit
	if str(t.get("group", "")) != "talent":
		return 0
	var tid: String = str(t.get("id", ""))
	var by_name: Dictionary = _talent_tier_cache.get(tid, {})
	if by_name.is_empty():
		return 0
	var nm: String = str(t.get("name", "")).to_lower()
	if by_name.has(nm):
		return int(by_name[nm])
	var nm_vi: String = str(t.get("name_vi", "")).to_lower()
	if by_name.has(nm_vi):
		return int(by_name[nm_vi])
	return 0


## Formats a positive tier rank as a Roman numeral ("I", "II", "III", ...).
static func tier_roman(tier: int) -> String:
	if tier <= 0:
		return ""
	return str(ROMAN_TIERS[tier]) if tier < ROMAN_TIERS.size() else str(tier)


## Builds a trait medallion via Illustrated.trait_chip and overlays a crisp Art Bible s7.6 near-black #0B0D10
## Roman-numeral micro-badge in the bottom-right corner for tiered talents.
static func _trait_chip(t: Dictionary, d: float = 40.0) -> PanelContainer:
	var chip: PanelContainer = Illustrated.trait_chip(t, d)
	chip.name = "TraitChip_" + str(t.get("id", ""))
	var tier: int = trait_tier(t)
	var roman: String = tier_roman(tier)
	if roman != "":
		var badge := _UI.panel(chip, null, "TierBadge")
		var sb := _UI.sb(Color(0.043, 0.051, 0.063, 0.90), Color("#1E2227"), 1, 2, 3.0, 0.0)
		_UI.ctl(
			badge,
			{
				"sb": sb,
				"sfh": Control.SIZE_SHRINK_END,
				"sfv": Control.SIZE_SHRINK_END,
				"mf": Control.MOUSE_FILTER_IGNORE
			}
		)
		var lbl := _UI.lbl(badge, roman, 12, Color("#F4F1E8"), false, &"", "TierLabel")
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chip.accessibility_name += ", tier " + roman
	return chip


# The standing line without the realm (the inset's title shows it): sect and rank, or loose; age.
func _standing_rest(v: Dictionary) -> String:
	var parts: Array = []
	if str(v.get("sect", "")) != "":
		var rank_s: String = _sect_rank_label(v)
		parts.append(str(v.sect) + ((", " + rank_s) if rank_s != "" else ""))
	else:
		parts.append(_t("ui.char.loose_cultivator_tan_tu"))
	parts.append(_t("ui.char.age_2", {"p0": int(float(v.get("age", 0.0))), "p1": int(float(v.get("lifespan", 0.0)))}))
	return " · ".join(parts)


func _build_roots(v: Dictionary, parent: Control) -> void:
	var mid_h: bool = _is_mid_height()
	var r: Dictionary = v.get("roots", {})
	var elements_arr: Array = Array(r.get("elements", []))
	var tier_s: String = str(r.get("tier", ""))
	var spd_f: float = float(r.get("speed", 1.0))
	var full_roots_title: String = _t("ui.char.linh_can") + " · %s · x%.2f" % [tier_s, spd_f]
	var roots_title: String = full_roots_title
	if compact:
		var n_roots: int = 0
		for raw_e in elements_arr:
			if raw_e is Dictionary and float((raw_e as Dictionary).get("purity", 0.0)) > 0.0:
				n_roots += 1
		var spd_s: String = (
			("%.1f" % spd_f)
			if is_equal_approx(spd_f * 10.0, roundf(spd_f * 10.0))
			else ("%.2f" % spd_f)
		)
		var l_rc: Loc = _loc()
		if n_roots > 0:
			if l_rc != null and l_rc.has_key("ui.char.linh_can_compact_hdr"):
				roots_title = l_rc.t("ui.char.linh_can_compact_hdr", {"n": n_roots, "speed": spd_s})
			else:
				roots_title = "%s · %d-Root ×%s" % [_t("ui.char.linh_can"), n_roots, spd_s]
		else:
			roots_title = "%s · ×%s" % [_t("ui.char.linh_can"), spd_s]
	var box: VBoxContainer = section_in(
		parent,
		"roots",
		roots_title,
		true,
		"seal_way_keystoned"
	)
	if box.get_parent() is Control:
		var root_panel := box.get_parent() as Control
		root_panel.size_flags_stretch_ratio = 1.05
		root_panel.custom_minimum_size.x = 0.0
	if compact and box.get_parent() is PanelContainer:
		var sb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 4.0, 2)
		sb.content_margin_top = 1.0
		sb.content_margin_bottom = 1.0
		(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
		box.add_theme_constant_override("separation", 1)
		var rh: Label = _headings.get("roots") as Label
		if rh != null:
			rh.add_theme_font_size_override("font_size", 12)
			rh.autowrap_mode = TextServer.AUTOWRAP_OFF
			rh.clip_text = true
			rh.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			rh.accessibility_name = full_roots_title
			TooltipLayer.set_tip(rh, {"title": _t("ui.char.linh_can"), "fact": full_roots_title})
		var rh_ic: Control = box.find_child("SectionIcon", true, false) as Control
		if rh_ic != null:
			rh_ic.custom_minimum_size = Vector2(14, 14)
		var rrule: Control = box.find_child("FiligreeRule", true, false) as Control
		if rrule != null:
			rrule.custom_minimum_size.y = 2.0
	elif mid_h and box.get_parent() is PanelContainer:
		var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 2)
		sb.content_margin_top = 5.0
		sb.content_margin_bottom = 5.0
		(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
		box.add_theme_constant_override("separation", 3)
	var cols: Dictionary = style.get("element_colours", {})
	var elem_px: float = 16.0 if compact else 20.0
	for e in elements_arr:
		var rr := _UI.hbox(null, 4 if compact else 6)
		var elem_id: String = str(e.id).to_lower()
		var elem_tex: Texture2D = RosewoodTheme.element_icon_texture(elem_id, colourblind)
		if elem_tex == null:
			elem_tex = UiSymbols.tex("elem_" + elem_id, colourblind)
		var mark: Control = null
		if elem_tex != null:
			var ic := _UI.tex_rect(
				rr, elem_tex, Vector2(elem_px, elem_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "ElemIcon_" + elem_id
			)
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			mark = ic
		else:
			var ml := _UI.lbl(rr, str(ELEMENT_MARKS.get(elem_id, "·")))
			ml.custom_minimum_size = Vector2(16 if compact else 20, 0)
			if compact:
				ml.add_theme_font_size_override("font_size", 13)
			mark = ml
		var nm := _UI.lbl(null, str(e.name))
		nm.custom_minimum_size = Vector2(38 if compact else 52, 0)
		nm.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if compact:
			nm.add_theme_font_size_override("font_size", 13)
		rr.add_child(nm)
		var col_hex: String = str(cols.get(elem_id, "#C9A25A"))
		var bar_col: Color = (
			Color("#4E5A68")
			if elem_id == "kim" and col_hex.to_upper() in ["", "#D8C27A", "#C9A25A", "#EAE8E2", "#FFFFFF"]
			else Color(col_hex)
		)
		var pb: ProgressBar = Illustrated.gauge(
			float(e.purity) / 100.0, bar_col, 10.0 if compact else (12.0 if mid_h else 14.0)
		)
		pb.custom_minimum_size = Vector2(44 if compact else 82, 10 if compact else (12 if mid_h else 14))
		if float(e.purity) <= 0.0:  # an absent element: an empty trough, its name and emblem faded
			nm.modulate.a = 0.55
			mark.modulate.a = 0.45
		rr.add_child(pb)
		var val := _UI.lbl(
			null, ("%s %s" % [LinhCan.fmt(float(e.purity)), str(e.grade)]) if float(e.purity) > 0.0 else "—"
		)
		val.custom_minimum_size = Vector2(88 if compact else 80, 0)
		val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if compact:
			val.add_theme_font_size_override("font_size", 12)
			val.clip_text = true
			val.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		rr.add_child(val)
		_UI.ctl(
			rr,
			{
				"a11y":
				(
					("%s purity %s, %s" % [str(e.name), LinhCan.fmt(float(e.purity)), str(e.grade)])
					if float(e.purity) > 0.0
					else "%s: none" % str(e.name)
				),
				"fm": Control.FOCUS_ALL,
				"tip": {"title": str(e.name), "fact": val.text.strip_edges(), "summary": str(e.get("role", ""))}
			}
		)
		box.add_child(rr)
	var variants: Array = Array(r.get("variants", []))
	if not variants.is_empty():
		var div := ColorRect.new()
		div.color = Color(Illustrated.BRASS_DIM, 0.45)
		div.custom_minimum_size = Vector2(0, 1)
		box.add_child(div)
		for x in variants:
			var vid: String = str(x.get("id", str(x.name)))
			var vcard := _UI.panel(
				null,
				Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.7), 1, 6.0, 2),
				"Variant_" + vid,
				true
			)
			vcard.focus_mode = Control.FOCUS_ALL
			var vcol := _UI.vbox(vcard, 2)
			var vh := _UI.hbox(vcol, 6)
			var v_tex: Texture2D = RosewoodTheme.element_icon_texture(vid.to_lower(), colourblind)
			if v_tex == null:
				v_tex = UiSymbols.tex("elem_" + vid.to_lower(), colourblind)
			if v_tex != null:
				var vic := _UI.tex_rect(
					vh, v_tex, Vector2(elem_px, elem_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "VariantIcon_" + vid
				)
				vic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				vic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var vname_l := _UI.wlbl(vh, str(x.name), 13 if compact else 15, Illustrated.INK, &"", "", true)
			vname_l.custom_minimum_size.x = 0.0
			var origin_s: String = str(x.get("origin", ""))
			var vmeta_text: String = LinhCan.fmt(float(x.purity)) + ((" · " + origin_s) if origin_s != "" else "")
			if compact or origin_s != "":
				var vmeta_w := _UI.wlbl(
					vcol, vmeta_text, 12 if compact else 13, Color(Illustrated.INK, 0.78), &"RowLabel", "", true
				)
				vmeta_w.custom_minimum_size.x = 0.0
			else:
				var vmeta := Label.new()
				vmeta.text = vmeta_text
				vmeta.theme_type_variation = &"RowLabel"
				vmeta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				vh.add_child(vmeta)
			var vlines_s: String = ", ".join(Array(x.get("lines", [])))
			if vlines_s != "":
				var vlines_l := _UI.wlbl(vcol, vlines_s, 12 if compact else 14, Color(Illustrated.INK, 0.85), &"", "", true)
				vlines_l.custom_minimum_size.x = 0.0
			_UI.ctl(
				vcard,
				{
					"a11y": "%s %s %s" % [str(x.name), vmeta_text, vlines_s],
					"tip": {"title": str(x.name), "fact": vmeta_text, "summary": vlines_s}
				}
			)
			box.add_child(vcard)


func _build_talents(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "talents", _t("ui.char.thien_phu"), true, "tp_khi_van")
	if box.get_parent() is PanelContainer:
		if compact:
			var sb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 3.0, 2)
			sb.content_margin_top = 1.0
			sb.content_margin_bottom = 1.0
			(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
			box.add_theme_constant_override("separation", 0)
			var th: Label = _headings.get("talents") as Label
			if th != null:
				th.add_theme_font_size_override("font_size", 12)
			var th_ic: Control = box.find_child("SectionIcon", true, false) as Control
			if th_ic != null:
				th_ic.custom_minimum_size = Vector2(14, 14)
		else:
			var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 2)
			sb.content_margin_top = 4.0
			sb.content_margin_bottom = 4.0
			(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
			box.add_theme_constant_override("separation", 3)
		var rule_ctl: Control = box.find_child("FiligreeRule", true, false) as Control
		if rule_ctl != null:
			rule_ctl.custom_minimum_size.y = 2.0 if compact else 6.0
	var bds: Dictionary = v.get("breakdowns", {})
	var icons: Dictionary = style.get("talent_icons", {})
	var g: GridContainer = Illustrated.grid(box, 2, 2 if compact else 4)
	if compact:
		g.add_theme_constant_override("v_separation", 1)
		g.add_theme_constant_override("h_separation", 2)
	for t in Array(v.get("talents", [])):
		var gd_text: String = str(t.get("grade_display", str(t.get("grade", ""))))
		var bonus_v: int = int(t.get("bonus", 0))
		var note: String = gd_text
		if compact:
			note = _compact_talent_note(t)
		elif not t.has("grade_display"):
			note = str(t.grade) + (("  %+d" % bonus_v) if bonus_v != 0 else "")
		var tid_s: String = str(t.id)
		var t_tex: Texture2D = Illustrated.tex(_icon_path(str(icons.get(tid_s, ""))))
		if t_tex == null:
			t_tex = UiSymbols.tex("tp_" + tid_s, colourblind)
		var tl: PanelContainer = Illustrated.tile(t_tex, str(t.name), "%d" % int(t.value), note, 0.0)
		tl.name = "Talent_" + tid_s
		var nl_grade: Label = tl.find_child("TileNote", true, false) as Label
		if nl_grade != null:
			nl_grade.add_theme_color_override("font_color", _talent_grade_color(str(t.get("grade", "")), colourblind))
		var outer_vb: VBoxContainer = tl.get_child(0) as VBoxContainer if tl.get_child_count() > 0 else null
		if outer_vb != null:
			outer_vb.add_theme_constant_override("separation", 0 if compact else 1)
		if compact:
			var tsb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 3.0, 2)
			tsb.content_margin_top = 0.0
			tsb.content_margin_bottom = 0.0
			tl.add_theme_stylebox_override("panel", tsb)
			tl.custom_minimum_size = Vector2(0.0, 34.0)
			var ic: Control = tl.find_child("TileIcon", true, false) as Control
			if ic != null:
				ic.custom_minimum_size = Vector2(14, 14)
				if ic.get_parent() is PanelContainer:
					(ic.get_parent() as PanelContainer).add_theme_stylebox_override(
						&"panel", Illustrated.recess(Color("#24150E"), Illustrated.BRASS_DIM, 1, 1.0, 2)
					)
				if ic.get_parent() is HBoxContainer:
					(ic.get_parent() as HBoxContainer).add_theme_constant_override("separation", 3)
				elif ic.get_parent() != null and ic.get_parent().get_parent() is HBoxContainer:
					(ic.get_parent().get_parent() as HBoxContainer).add_theme_constant_override("separation", 3)
			var ll: Label = tl.find_child("TileLabel", true, false) as Label
			if ll != null:
				_UI.ctl(ll, {"fs": 12, "overrun": TextServer.OVERRUN_NO_TRIMMING})
			var vl: Label = tl.find_child("TileValue", true, false) as Label
			if vl != null:
				vl.add_theme_font_size_override("font_size", 13)
			if nl_grade != null:
				nl_grade.add_theme_font_size_override("font_size", 11)
				nl_grade.add_theme_constant_override("line_spacing", -2)
				nl_grade.autowrap_mode = TextServer.AUTOWRAP_OFF
				nl_grade.clip_text = true
				nl_grade.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		else:
			var tsb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.76), 1, 4.0, 3)
			tsb.border_width_bottom = 2
			tsb.content_margin_top = 2.0
			tsb.content_margin_bottom = 2.0
			tl.add_theme_stylebox_override("panel", tsb)
			tl.custom_minimum_size = Vector2(0.0, 44.0)
			var ic: Control = tl.find_child("TileIcon", true, false) as Control
			if ic != null:
				ic.custom_minimum_size = Vector2(20, 20)
				if ic.get_parent() != null and ic.get_parent().get_parent() is HBoxContainer:
					(ic.get_parent().get_parent() as HBoxContainer).add_theme_constant_override("separation", 4)
			var ll: Label = tl.find_child("TileLabel", true, false) as Label
			if ll != null:
				_UI.ctl(ll, {"fs": 12, "overrun": TextServer.OVERRUN_NO_TRIMMING})
			var vl: Label = tl.find_child("TileValue", true, false) as Label
			if vl != null:
				vl.add_theme_font_size_override("font_size", 16)
			if nl_grade != null:
				nl_grade.add_theme_font_size_override("font_size", 12)
		_UI.ctl(
			tl,
			{
				"a11y": "%s %d, %s" % [str(t.name), int(t.value), gd_text],
				"tip": breakdown_tip(str(t.name), bds.get("talent:" + tid_s, {}))
			}
		)
		g.add_child(tl)


func _icon_path(rel: String) -> String:
	return ("res://assets/icons/" + rel) if rel != "" else ""


static func _vital_short_label(key: String, raw_label: String, loc_override: Loc = null) -> String:
	var l: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	var skey: String = "ui.char.vital_short." + key
	if l.has_key(skey):
		return l.t(skey)
	if VITAL_SHORT_LABELS.has(key):
		return HudReadouts.t_dyn(str(VITAL_SHORT_LABELS[key]), l)
	return HudReadouts.t_dyn(raw_label, l)


static func _compact_vital_num(val: float) -> String:
	if absf(val) >= 1_000_000.0:
		return "%.1fM" % (val / 1_000_000.0)
	if absf(val) >= 100_000.0:
		return "%.1fk" % (val / 1000.0)
	return num(val)


static func _clean_vital_note(key: String, raw_note: String, val: float) -> String:
	var s: String = raw_note.replace(" %", "%")
	if (key == "dan_doc" and absf(val) < 0.05) or s.contains("−0%") or s.contains("-0%") or s.contains("−0.0%") or s.contains("-0.0%"):
		s = s.replace("−0.0%", "0%").replace("-0.0%", "0%").replace("−0%", "0%").replace("-0%", "0%")
	return s


func _build_vitals(v: Dictionary, parent: Control) -> void:
	var mid_h: bool = _is_mid_height()
	var box: VBoxContainer = section_in(parent, "vitals", _t("ui.char.vitals"), true, "lifespan")
	if box.get_parent() is PanelContainer:
		var vitals_panel := box.get_parent() as PanelContainer
		vitals_panel.size_flags_stretch_ratio = 1.0
		vitals_panel.custom_minimum_size.x = 0.0
		if compact:
			var sb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 4.0, 2)
			sb.content_margin_top = 2.0
			sb.content_margin_bottom = 2.0
			vitals_panel.add_theme_stylebox_override("panel", sb)
			box.add_theme_constant_override("separation", 1)
		elif mid_h:
			var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 2)
			sb.content_margin_top = 3.0
			sb.content_margin_bottom = 3.0
			vitals_panel.add_theme_stylebox_override("panel", sb)
			box.add_theme_constant_override("separation", 2)
		else:
			var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 2)
			sb.content_margin_top = 4.0
			sb.content_margin_bottom = 4.0
			vitals_panel.add_theme_stylebox_override("panel", sb)
			box.add_theme_constant_override("separation", 3)
		var vrule: Control = box.find_child("FiligreeRule", true, false) as Control
		if vrule != null:
			vrule.custom_minimum_size.y = 3.0 if compact else 6.0
	var bds: Dictionary = v.get("breakdowns", {})
	var icons: Dictionary = style.get("vital_icons", {})
	var g: GridContainer = Illustrated.grid(box, 2, 2 if compact else (3 if mid_h else 4))
	if compact:
		g.add_theme_constant_override("v_separation", 1)
		g.add_theme_constant_override("h_separation", 2)
	for st in Array(v.get("vitals", [])):
		var key: String = str(st.key)
		var full_label: String = _t_dyn(str(st.label))
		var short_label: String = _vital_short_label(key, str(st.label))
		var val_f: float = float(st.value)
		var exact_text: String = num(val_f)
		var shown_text: String = _compact_vital_num(val_f) if (compact and absf(val_f) >= 100_000.0) else exact_text
		if st.has("max"):
			exact_text = "%s / %s" % [num(val_f), num(float(st.max))]
			var max_exact_len: int = 11 if compact else 15
			shown_text = (
				exact_text
				if exact_text.length() <= max_exact_len
				else ("%s / %s" % [_compact_vital_num(val_f), _compact_vital_num(float(st.max))])
			)
		if str(st.get("unit", "")) != "":
			var u: String = str(st.unit)
			exact_text = ("%d%%" % int(roundf(val_f))) if u == "%" else ("%d %s" % [int(val_f), u])
			shown_text = exact_text
		var dd_immune: bool = key == "dan_doc" and bool(st.get("dan_doc_immune", false))
		var clean_note: String = _clean_vital_note(key, str(st.get("note", "")), val_f)
		if key == "dan_doc":
			if dd_immune:
				clean_note = _tf("ui.char.dan_doc_immune_note", "Immune (0% pill penalty)")
			elif st.has("pill_penalty_pct"):
				var pp_pct: int = maxi(0, int(st.get("pill_penalty_pct", 0)))
				clean_note = (
					_tf("ui.char.dan_doc_no_penalty_note", "0% pill penalty")
					if pp_pct == 0
					else _tf("ui.char.dan_doc_penalty_note", "pills −{pct}%", {"pct": pp_pct})
				)
		var sym_id: String = str(VITAL_SYM_IDS.get(key, ""))
		var v_tex: Texture2D = UiSymbols.tex(sym_id, colourblind) if sym_id != "" else null
		if v_tex == null and sym_id == "":
			v_tex = Illustrated.tex(_icon_path(str(icons.get(key, ""))))
		var tl: PanelContainer = Illustrated.tile(v_tex, short_label, shown_text, clean_note, 0.0)
		tl.name = "Vital_" + key
		var outer_vb: VBoxContainer = tl.get_child(0) as VBoxContainer if tl.get_child_count() > 0 else null
		if outer_vb != null:
			outer_vb.add_theme_constant_override("separation", 0 if compact else 1)
		var vl: Label = tl.find_child("TileValue", true, false) as Label
		if vl != null:
			var vfs: int = (
				12 if compact else (15 if shown_text.length() >= 11 else (17 if shown_text.length() >= 8 else 18))
			)
			_UI.ctl(
				vl,
				{
					"fs": vfs,
					"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS if compact else TextServer.OVERRUN_NO_TRIMMING
				}
			)
			if compact:
				vl.clip_text = true
				vl.custom_minimum_size.x = 0.0
				vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if dd_immune:
				vl.add_theme_color_override(
					"font_color", RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else RosewoodTheme.SEMANTIC_GOOD_PAPER
				)
			elif key in ["dan_doc", "backlash"] and val_f > 0.0:
				vl.add_theme_color_override(
					"font_color", RosewoodTheme.SEMANTIC_BAD_PAPER_CB if colourblind else Illustrated.CINNABAR
				)
		var ll: Label = tl.find_child("TileLabel", true, false) as Label
		if ll != null:
			_UI.ctl(ll, {"fs": 12 if (compact or mid_h) else 13, "overrun": TextServer.OVERRUN_TRIM_ELLIPSIS})
			ll.clip_text = true
			ll.custom_minimum_size.x = 0.0
			ll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if compact:
			var vsb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 3.0, 2)
			vsb.content_margin_top = 1.0
			vsb.content_margin_bottom = 1.0
			tl.add_theme_stylebox_override("panel", vsb)
			tl.custom_minimum_size = Vector2(0.0, 34.0)
			var ic: Control = tl.find_child("TileIcon", true, false) as Control
			if ic != null:
				ic.custom_minimum_size = Vector2(16, 16)
				if ic.get_parent() is HBoxContainer:
					(ic.get_parent() as HBoxContainer).add_theme_constant_override("separation", 3)
				elif ic.get_parent() != null and ic.get_parent().get_parent() is HBoxContainer:
					(ic.get_parent().get_parent() as HBoxContainer).add_theme_constant_override("separation", 3)
			var nl: Label = tl.find_child("TileNote", true, false) as Label
			if nl != null:
				nl.add_theme_font_size_override("font_size", 12)
				nl.add_theme_constant_override("line_spacing", -2)
		elif mid_h:
			var vsb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 4.0, 2)
			vsb.content_margin_top = 2.0
			vsb.content_margin_bottom = 2.0
			tl.add_theme_stylebox_override("panel", vsb)
			tl.custom_minimum_size = Vector2(0.0, 48.0)
			var ic: Control = tl.find_child("TileIcon", true, false) as Control
			if ic != null:
				ic.custom_minimum_size = Vector2(22, 22)
			var nl: Label = tl.find_child("TileNote", true, false) as Label
			if nl != null:
				nl.add_theme_font_size_override("font_size", 12)
		else:
			var vsb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.76), 1, 4.0, 3)
			vsb.border_width_bottom = 2
			vsb.content_margin_top = 3.0
			vsb.content_margin_bottom = 3.0
			tl.add_theme_stylebox_override("panel", vsb)
			tl.custom_minimum_size = Vector2(0.0, 50.0)
			var ic: Control = tl.find_child("TileIcon", true, false) as Control
			if ic != null:
				ic.custom_minimum_size = Vector2(24, 24)
				if ic.get_parent() != null and ic.get_parent().get_parent() is HBoxContainer:
					(ic.get_parent().get_parent() as HBoxContainer).add_theme_constant_override("separation", 5)
			var nl: Label = tl.find_child("TileNote", true, false) as Label
			if nl != null:
				nl.add_theme_font_size_override("font_size", 12)
		var rec_s: int = int(st.get("recovery_seasons", 0))
		var rec_hint: String = (
			_t("ui.char.recovery_seasons_hint", {"p0": rec_s}) if rec_s > 0 else ""
		)
		var dd_tip_extra: String = ""
		if key == "dan_doc":
			var dd_parts: PackedStringArray = []
			if dd_immune:
				dd_parts.append(
					_tf(
						"ui.char.dan_doc_immune_tip",
						"Pill toxicity immunity active: 0% pill potency penalty."
					)
				)
			if st.has("cleanse_potency_floor"):
				var cf_pct: int = int(roundf(float(st.get("cleanse_potency_floor", 0.3)) * 100.0))
				var cm_pct: int = int(roundf(float(st.get("cleanse_potency_mult", 1.0)) * 100.0))
				dd_parts.append(
					_tf(
						"ui.char.dan_doc_cleanse_floor_tip",
						"Cleanse potency floor: ≥{floor}% (current: {cur}%).",
						{"floor": cf_pct, "cur": cm_pct}
					)
				)
			dd_tip_extra = " ".join(dd_parts)
		if bds.has(key):
			var tip_bd: Dictionary = breakdown_tip(full_label, bds.get(key, {}), exact_text)
			var extra_lines: PackedStringArray = []
			if dd_tip_extra != "":
				extra_lines.append(dd_tip_extra)
			if rec_hint != "":
				extra_lines.append(rec_hint)
			if not extra_lines.is_empty():
				var prev_sum: String = str(tip_bd.get("summary", ""))
				var joined_ext: String = "\n".join(extra_lines)
				tip_bd["summary"] = (prev_sum + "\n" + joined_ext) if prev_sum != "" else joined_ext
			TooltipLayer.set_tip(tl, tip_bd)
		else:
			var sum_parts: PackedStringArray = []
			if clean_note != "":
				sum_parts.append(clean_note)
			if dd_tip_extra != "":
				sum_parts.append(dd_tip_extra)
			if rec_hint != "":
				sum_parts.append(rec_hint)
			TooltipLayer.set_tip(tl, {"title": full_label, "fact": exact_text, "summary": " · ".join(sum_parts)})
		g.add_child(tl)
	var q_pills: Array = Array(v.get("quick_heal_pills", []))
	if not q_pills.is_empty() and not shows_other() and not locked:
		var qrow := _UI.hflow(box, 6, 3, "VitalsQuickHealRow")
		for raw_qp in q_pills:
			if not (raw_qp is Dictionary):
				continue
			var qp: Dictionary = raw_qp as Dictionary
			var qid: String = str(qp.get("item_id", ""))
			var qnm: String = str(qp.get("name", ""))
			var qqty: int = int(qp.get("qty", 1))
			if qid == "" or qnm == "":
				continue
			var qb := _UI.btn(
				qrow,
				_t("ui.char.use_pill_short", {"p0": qnm}),
				func(): action_requested.emit("use_item", [qid, ""]),
				"QuickHealBtn_" + qid,
				&"CommitButton",
				Vector2(0, 26),
				{
					"title": _t("ui.char.use_pill_short", {"p0": qnm}),
					"fact": "×%d" % qqty,
					"summary": _t("ui.char.use_pill_quick_heal_tip"),
				},
				false,
				11 if compact else 12
			)
			var pic: Texture2D = UiSymbols.tex("sym_alchemy", colourblind)
			if pic != null:
				qb.icon = pic
				qb.add_theme_constant_override(&"icon_max_width", 14)


## The Combat tab's groups (weak-point review 2026-11-24: "a bare table in a dark void"): [title, keys]; a key not
## listed (a typed resistance) goes under Resistances. Shares show as %; block, wards and resistances are points.
const COMBAT_GROUPS := [
	["Defence", ["ward_pts", "ward_layer", "block", "body_shield", "evade", "soul_res"]],
	["Offence", ["crit", "crit_mult"]],
	["Sustain", ["hregen"]]
]
const COMBAT_SHARES := ["evade", "crit", "body_shield"]
const COMBAT_HINTS := {
	"ward_pts": "Main ward resistance points: they count only while your linh lực lasts.",
	"ward_layer": "How many layers your main ward has.",
	"block": "Block points, times your realm's block unit: blocked damage is taken off each hit.",
	"body_shield": "A shield bar as a share of your health; Chaos and Soul damage pass it.",
	"evade": "The chance a hit misses you outright.",
	"soul_res": "Resistance to Soul damage.",
	"crit": "The chance a hit of yours is critical.",
	"crit_mult": "How much a critical hit multiplies damage.",
	"hregen": "Health you regain each second of a fight.",
}


# The Combat tab (the user's pick 2026-11-24, mock-up r5-tab-a; design/ux/diagram-editor.md): the formation editor,
# then every combat number in its groups.
func _build_combat(v: Dictionary, parent: Control) -> void:
	var pf_v: Variant = v.get("preflight", {})
	if pf_v is Dictionary and not (pf_v as Dictionary).is_empty():
		_Preflight.build_summary_strip(pf_v as Dictionary, parent, _loc(), compact)
	if v.has("formations") and not (v.formations as Dictionary).is_empty():
		_build_formations(v.formations, parent)
	_build_combat_numbers(v, parent)
	_build_sustain_telemetry(v, parent)


var _sel_node: int = 0  # the formation node selected for placing an art (1-based; 0 none)
var _active_board: FormationBoard = null  # current Combat tab FormationBoard (null on Plain Row)


# Shared helper for carved rosewood buttons on the Combat tab with distinct bone focus rings (Art Bible §4 & §7.12).
static func _style_combat_button(b: Button, min_h: float = 34.0, accent: bool = false, font_px: int = 13) -> void:
	b.custom_minimum_size = Vector2(b.custom_minimum_size.x, maxf(b.custom_minimum_size.y, min_h))
	_UI.ctl(b, {"fs": font_px, "fc": Color("#F4E5C0") if accent else Color("#E8DFC8")})
	b.add_theme_color_override("font_hover_color", Color("#FFF5D6"))
	b.add_theme_color_override("font_pressed_color", Color("#FFF5D6"))
	b.add_theme_color_override("font_hover_pressed_color", Color("#FFF5D6"))
	b.add_theme_color_override("font_focus_color", Color("#FFF5D6"))
	b.add_theme_color_override("font_disabled_color", Color("#A89A82"))
	var make_sb := func(bg: Color, edge: Color, bw: int) -> StyleBoxFlat:
		var sb := Illustrated.box(bg, edge, bw, 6.0, 3)
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		return sb
	_UI.apply_btn_styles(
		b,
		make_sb.call(
			Color("#342215") if accent else Color("#231710"),
			Color("#E3B860") if accent else Color("#9E7F45"),
			2 if accent else 1
		),
		make_sb.call(
			Color("#412B1B") if accent else Color("#342216"),
			Color("#F0CC7A") if accent else Color("#C9A25A"),
			2 if accent else 1
		),
		make_sb.call(Color("#1A110C"), Color("#E3B860"), 2),
		make_sb.call(Color("#1C130D"), Color("#5E4D37"), 1),
		true,
		{},
		0,
		make_sb.call(Color("#2D1D13"), Color("#F0CC7A"), 2)
	)


# Applies warm Xuan parchment tile styling, uniform height, high-contrast border, double focus ring, and crisp linear icon filtering.
static func _polish_xuan_tile(tl: PanelContainer, min_h: float = 0.0, pad: float = 8.0) -> void:
	tl.add_theme_stylebox_override("panel", Illustrated.recess(Color("#EFE9D8"), Color("#8C724A"), 1, pad, 3))
	if min_h > 0.0:
		_UI.ctl(tl, {"min": Vector2(0, min_h), "sfv": Control.SIZE_EXPAND_FILL})
	var ic: TextureRect = tl.find_child("TileIcon", true, false) as TextureRect
	if ic != null:
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var lbl: Label = tl.find_child("TileLabel", true, false) as Label
	if lbl != null:
		lbl.add_theme_color_override("font_color", Color("#5A4E3E"))
	var val: Label = tl.find_child("TileValue", true, false) as Label
	if val != null:
		val.add_theme_color_override("font_color", Color("#1E1812"))
	var note: Label = tl.find_child("TileNote", true, false) as Label
	if note != null:
		note.add_theme_color_override("font_color", Color("#4E4234"))
	var ring_ov := Control.new()
	ring_ov.name = "TileFocusRing"
	ring_ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring_sb: StyleBoxTexture = RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER)
	ring_ov.draw.connect(
		func():
			if tl.has_focus():
				ring_sb.draw(ring_ov.get_canvas_item(), Rect2(Vector2(-pad, -pad), tl.size))
	)
	tl.focus_entered.connect(ring_ov.queue_redraw)
	tl.focus_exited.connect(ring_ov.queue_redraw)
	tl.add_child(ring_ov)


# The formation editor: dual Foreseen vs. Ambush/Blind preset switcher, notices, collection (left), board (centre), arts (right), prices.
func _build_formations(f: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "formation", _t("ui.char.formation_tran_o"), true, "sym_formation")
	var look_only: bool = locked or bool(f.get("event_waiting", false))
	var presets: Dictionary = Dictionary(f.get("presets", {}))
	var fp: Dictionary = Dictionary(presets.get("foreseen", {}))
	var ap: Dictionary = Dictionary(presets.get("ambush", {}))
	var foreseen_id: String = str(fp.get("id", f.get("foreseen_set", f.get("set", ""))))
	var ambush_id: String = str(ap.get("id", f.get("ambush_set", "")))
	var foreseen_cur: Dictionary = Dictionary(fp.get("current", f.get("current", {})))
	var ambush_cur: Dictionary = Dictionary(ap.get("current", f.get("ambush_current", {})))
	var foreseen_lay: bool = bool(fp.get("lay", f.get("lay", true)))
	var foreseen_fuel: int = int(fp.get("fuel", f.get("fuel", 0)))
	var foreseen_res: float = float(fp.get("reserved", f.get("reserved", 0.0)))
	var ambush_res: float = float(ap.get("reserved", f.get("ambush_reserved", 0.0)))
	var stones: int = int(f.get("stones", 0))
	var slots_cap: int = int(f.get("slots", 0))
	var reserve_cap: float = float(f.get("reserve_cap", 0.9))
	var is_ambush_slot: bool = _formation_preset_slot == "ambush"
	var active_id: String = ambush_id if is_ambush_slot else foreseen_id
	var cur: Dictionary = ambush_cur if is_ambush_slot else foreseen_cur
	var active_fuel: int = 0 if is_ambush_slot else foreseen_fuel
	var active_reserved: float = ambush_res if is_ambush_slot else foreseen_res
	var active_lay: bool = false if is_ambush_slot else foreseen_lay
	var active_placement: Array = Array(ap.get("placement", [])) if is_ambush_slot else Array(fp.get("placement", []))
	# Dual Preset Switcher (Foreseen vs. Ambush/Blind; guidance-layer.md Rule 6)
	var preset_row: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	preset_row.name = "PresetSwitcherRow"
	preset_row.add_theme_constant_override("separation", 6 if compact else 8)
	box.add_child(preset_row)
	var foreseen_nm: String = (
		str(foreseen_cur.get("name", _t("ui.fight.plain_row")))
		if not foreseen_cur.is_empty()
		else _t("ui.fight.plain_row")
	)
	var ambush_nm: String = (
		str(ambush_cur.get("name", _t("ui.fight.plain_row"))) if not ambush_cur.is_empty() else _t("ui.fight.plain_row")
	)
	var f_btn := _UI.btn(preset_row, "", Callable(), "PresetBtn_foreseen")
	_UI.ctl(
		f_btn,
		{
			"toggle": true,
			"pressed": not is_ambush_slot,
			"sfh": Control.SIZE_EXPAND_FILL,
			"clip": true,
			"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS
		}
	)
	var f_mode_txt: String = (
		_t("ui.char.laid_100")
		if (foreseen_lay and not foreseen_cur.is_empty())
		else (_t("ui.char.carried_70") if not foreseen_cur.is_empty() else _t("ui.barter.plain"))
	)
	f_btn.text = _t("ui.char.foreseen", {"p0": foreseen_nm, "p1": f_mode_txt})
	_style_combat_button(f_btn, 34.0, not is_ambush_slot, 13)
	_set_btn_icon(f_btn, "sym_formation", 15, colourblind)
	TooltipLayer.set_tip(
		f_btn,
		{
			"title": _t("ui.char.foreseen_fight_preset"),
			"fact": "%s · %s" % [foreseen_nm, f_mode_txt],
			"summary": _t("ui.char.used_when_you_foresee_a_battle_can_be_laid_a")
		}
	)
	f_btn.pressed.connect(func(): set_formation_preset_slot("foreseen"))
	var a_btn := _UI.btn(preset_row, "", Callable(), "PresetBtn_ambush")
	_UI.ctl(
		a_btn,
		{
			"toggle": true,
			"pressed": is_ambush_slot,
			"sfh": Control.SIZE_EXPAND_FILL,
			"clip": true,
			"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS
		}
	)
	var a_mode_txt: String = _t("ui.char.carried_70_50_0_lt") if not ambush_cur.is_empty() else _t("ui.char.plain_0_lt")
	var a_full_txt: String = _t("ui.char.ambush_blind", {"p0": ambush_nm, "p1": a_mode_txt})
	a_btn.text = ""
	a_btn.accessibility_name = a_full_txt
	_style_combat_button(a_btn, 34.0, is_ambush_slot, 13)
	var a_inner := _UI.hbox(a_btn, 5, "AmbushPresetInner")
	a_inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	a_inner.offset_left = 10
	a_inner.offset_right = -10
	a_inner.alignment = BoxContainer.ALIGNMENT_CENTER
	a_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add_sym_icon(a_inner, "status_warn", 15, colourblind, "AmbushPresetIcon")
	var a_lt_ic: String = UiSymbols.bb("linh_thach", 14, colourblind)
	var a_bb: String = UiSymbols.escape_bbcode(a_full_txt)
	if a_lt_ic != "":
		a_bb = a_bb.replace("0 LT", "%s 0" % a_lt_ic).replace("0 lt", "%s 0" % a_lt_ic)
	var a_rtl: RichTextLabel = _UI.rtxt(
		a_inner,
		a_bb,
		13,
		Color("#FFF5D6") if is_ambush_slot else Illustrated.BONE,
		false,
		"AmbushPresetLabel",
		false,
		a_full_txt
	)
	a_rtl.theme_type_variation = &"WoodRichText"
	a_rtl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	a_rtl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TooltipLayer.set_tip(
		a_btn,
		{
			"title": _t("ui.char.ambush_blind_preset"),
			"fact": "%s · %s" % [ambush_nm, a_mode_txt],
			"summary": _t("ui.char.used_automatically_when_ambushed_70_carried")
		}
	)
	a_btn.pressed.connect(func(): set_formation_preset_slot("ambush"))
	# Preset Notices (unset, invalid, or fuel-short; non-colour-only badges)
	var notices: Array[Dictionary] = []
	var known_arr: Array = Array(f.get("known", []))
	var known_by_id: Dictionary = {}
	for k in known_arr:
		if k is Dictionary:
			known_by_id[str((k as Dictionary).get("id", ""))] = k as Dictionary
	if known_arr.size() > 1:
		if foreseen_id == "":
			notices.append({"level": "info", "text": _t("ui.char.i_foreseen_preset_is_unset_plain_row_pick_a")})
		if ambush_id == "":
			notices.append({"level": "info", "text": _t("ui.char.i_ambush_blind_preset_is_unset_plain_row_ass")})
	if foreseen_id != "":
		var fk: Dictionary = Dictionary(known_by_id.get(foreseen_id, {}))
		var foreseen_placed: int = _effective_diagram_placed_count(foreseen_cur, fk)
		if not fk.is_empty() and not bool(fk.get("can", true)):
			notices.append(
				{
					"level": "warn",
					"text":
					_t(
						"ui.char.foreseen_preset_invalid",
						{"p0": str(fk.get("reason", _t("ui.char.exceeds_current_limits")))}
					)
				}
			)
		elif slots_cap > 0 and foreseen_placed > slots_cap:
			notices.append(
				{
					"level": "warn",
					"text":
					_t(
						"ui.char.foreseen_preset_invalid_needs_slots_you_have",
						{"p0": foreseen_placed, "p1": slots_cap}
					)
				}
			)
		elif foreseen_res > reserve_cap + 0.0001:
			notices.append(
				{
					"level": "warn",
					"text":
					_t(
						"ui.char.foreseen_preset_invalid_reserves_linh_luc_ca",
						{"p0": "%.0f" % (foreseen_res * 100.0), "p1": "%.0f" % (reserve_cap * 100.0)}
					)
				}
			)
		elif foreseen_lay and foreseen_fuel > stones:
			notices.append(
				{
					"level": "warn",
					"text":
					_t(
						"ui.char.foreseen_fuel_short_lt_will_be_carried_at_70",
						{"p0": stones, "p1": foreseen_fuel, "p2": foreseen_fuel}
					)
				}
			)
	if ambush_id != "":
		var ak: Dictionary = Dictionary(known_by_id.get(ambush_id, {}))
		var ambush_placed: int = _effective_diagram_placed_count(ambush_cur, ak)
		if not ak.is_empty() and not bool(ak.get("can", true)):
			notices.append(
				{
					"level": "warn",
					"text":
					_t(
						"ui.char.ambush_blind_preset_invalid",
						{"p0": str(ak.get("reason", _t("ui.char.exceeds_current_limits")))}
					)
				}
			)
		elif slots_cap > 0 and ambush_placed > slots_cap:
			notices.append(
				{
					"level": "warn",
					"text":
					_t(
						"ui.char.ambush_blind_preset_invalid_needs_slots_you",
						{"p0": ambush_placed, "p1": slots_cap}
					)
				}
			)
		elif ambush_res > reserve_cap + 0.0001:
			notices.append(
				{
					"level": "warn",
					"text":
					_t(
						"ui.char.ambush_blind_preset_invalid_reserves_linh_lu",
						{"p0": "%.0f" % (ambush_res * 100.0), "p1": "%.0f" % (reserve_cap * 100.0)}
					)
				}
			)
	if not notices.is_empty():
		var nbox := _UI.vbox(box, 4, "PresetNoticesBox")
		for ni in notices.size():
			var nd_info: Dictionary = notices[ni]
			var is_warn: bool = str(nd_info.get("level", "info")) == "warn"
			var np := _UI.panel(
				nbox,
				Illustrated.box(
					Color("#352212") if is_warn else Color("#1D1A15"),
					Color("#E8A444") if is_warn else Color("#8C7B60"),
					1,
					6.0,
					3
				),
				"PresetNotice_%d" % ni
			)
			var n_row := _UI.hbox(np, 6, "", true)
			_add_sym_icon(n_row, "status_warn" if is_warn else "status_star", 16, colourblind)
			var n_txt: String = str(nd_info.get("text", "")).trim_prefix("[!] ").trim_prefix("[i] ")
			_UI.wlbl(n_row, n_txt, 12, Color("#FFE4B5") if is_warn else Color("#E5D8BF"), &"", "", true)
	var stage := _UI.panel(box, null, "FormationStage")
	var stage_sb: StyleBoxFlat = Illustrated.box(Color("#1D130D"), Color("#9E7F45"), 1, 8.0 if compact else 10.0, 3)
	stage_sb.content_margin_top = 5.0 if compact else 8.0
	stage_sb.content_margin_bottom = 5.0 if compact else 8.0
	_UI.ctl(stage, {"sb": stage_sb, "sfh": Control.SIZE_EXPAND_FILL})
	var cols: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	cols.add_theme_constant_override("separation", 6 if compact else 10)
	stage.add_child(cols)
	# C1 the collection
	var coll := _UI.vbox(cols, 4 if compact else 6, "Collection")
	coll.custom_minimum_size = Vector2(0 if compact else 230, 0)
	var ch := _UI.lbl(coll, _t("ui.char.formations"), 12 if compact else 13, Color("#E5D1A4"))
	ch.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if compact else HORIZONTAL_ALIGNMENT_CENTER
	var ch_rule := ColorRect.new()
	ch_rule.color = Color("#9E7F45", 0.42)
	ch_rule.custom_minimum_size = Vector2(0, 1)
	coll.add_child(ch_rule)
	var list: Container = HFlowContainer.new() if compact else VBoxContainer.new()
	list.add_theme_constant_override("separation", 4 if compact else 6)
	if list is HFlowContainer:
		(list as HFlowContainer).add_theme_constant_override("h_separation", 5)
		(list as HFlowContainer).add_theme_constant_override("v_separation", 4)
	coll.add_child(list)
	for k in known_arr:
		list.add_child(_formation_card(k, look_only, active_id))
	if not compact:
		var vsep1 := ColorRect.new()
		vsep1.color = Color("#9E7F45", 0.32)
		_UI.ctl(vsep1, {"min": Vector2(1, 0), "sfv": Control.SIZE_EXPAND_FILL})
		cols.add_child(vsep1)
	# C2 the board
	var centre := _UI.vbox(cols, 4 if compact else 5, "", true)
	centre.size_flags_stretch_ratio = 1.8
	var plaque_prefix: String = _t("ui.char.ambush_blind_2") if is_ambush_slot else _t("odds.foreseen.label")
	var plaque: PanelContainer = Illustrated.plaque(
		(
			("%s · %s · %s" % [plaque_prefix, str(cur.name), str(cur.name_vi)])
			if not cur.is_empty()
			else _t("ui.char.plain_row", {"p0": plaque_prefix})
		)
	)
	plaque.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if compact:
		plaque.add_theme_stylebox_override("panel", Illustrated.box(Color("#2A1A12"), Illustrated.BRASS, 2, 3.0, 2))
		var pl_lbl: Label = plaque.find_child("PlaqueLabel", true, false) as Label
		if pl_lbl != null:
			pl_lbl.add_theme_font_size_override("font_size", 18)
	centre.add_child(plaque)
	if cur.is_empty():
		_active_board = null
		var row := _UI.hflow(centre, 8, 8, "PlainRow")
		var l_plain: Loc = _loc()
		for a in Array(f.get("pool", [])):
			var aid: String = str(a.get("id", ""))
			var plain_tip: Dictionary = {"title": str(a.name)}
			var plain_lore: String = (
				l_plain.resolve_optional_data("combat_library", aid, "lore")
				if (l_plain != null and aid != "")
				else ""
			)
			if plain_lore != "":
				plain_tip["lore"] = plain_lore
			row.add_child(_art_icon(str(a.get("icon", "")), 56.0, plain_tip, a))
		var plain_note := _UI.wlbl(
			centre, _t("ui.char.no_rules_no_reservation_no_fuel_choose_a_for"), 13, Color("#E8DFC8"), &"", "", true
		)
		plain_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	else:
		var board_frame := _UI.panel(
			centre, Illustrated.box(Color("#140E0B"), Color("#9E7F45"), 1, 2.0, 2), "BoardFrame", true
		)
		var pool_by_id: Dictionary = {}
		for raw_pa in Array(f.get("pool", [])):
			if raw_pa is Dictionary:
				var pa: Dictionary = raw_pa as Dictionary
				var paid: String = str(pa.get("id", ""))
				if paid != "":
					pool_by_id[paid] = pa
		var board_cur: Dictionary = cur.duplicate(false)
		var enriched_nodes: Array = []
		for raw_nd in Array(cur.get("nodes", [])):
			if not (raw_nd is Dictionary):
				enriched_nodes.append(raw_nd)
				continue
			var nd_d: Dictionary = (raw_nd as Dictionary).duplicate(false)
			var nd_art_id: String = str(nd_d.get("art", "")).strip_edges()
			var nd_art_name: String = str(nd_d.get("art_name", "")).strip_edges()
			var nd_icon: String = str(nd_d.get("icon", "")).strip_edges()
			if (nd_art_id != "" or nd_art_name != "") and (nd_icon == "" or not ResourceLoader.exists(nd_icon)):
				var art_meta: Dictionary = Dictionary(pool_by_id.get(nd_art_id, {})).duplicate(false)
				if not art_meta.has("id") and nd_art_id != "":
					art_meta["id"] = nd_art_id
				if not art_meta.has("name") and nd_art_name != "":
					art_meta["name"] = nd_art_name
				if not art_meta.has("words") and str(nd_d.get("words", "")) != "":
					art_meta["words"] = str(nd_d.get("words", ""))
				if nd_icon != "":
					art_meta["icon"] = nd_icon
				var resolved_nd_icon: String = _resolve_art_icon_path(art_meta, colourblind)
				if resolved_nd_icon != "":
					nd_d["icon"] = resolved_nd_icon
			enriched_nodes.append(nd_d)
		board_cur["nodes"] = enriched_nodes
		var board := FormationBoard.new()
		board.name = "Board"
		board.loc = _loc()
		_UI.ctl(board, {"min": Vector2(0, 220 if compact else 320), "sfh": Control.SIZE_EXPAND_FILL})
		board.node_px = 21.0 if compact else 34.0
		board.selected = _sel_node
		board.dim = 0.88 if is_ambush_slot else 1.0
		board.preset_badge_text = (
			_t("ui.char.ambush_blind_carried_70_50_0_lt")
			if is_ambush_slot
			else (_t("ui.char.foreseen_laid_100") if active_lay else _t("ui.char.foreseen_carried_70"))
		)
		board.show_view(board_cur)
		board.node_pressed.connect(_on_formation_node.bind(look_only))
		_active_board = board
		board_frame.add_child(board)
		# the level track: centered luminous pips on their own row, caption and Raise action crisply aligned beneath
		var lt := _UI.hbox(centre, 6, "LevelTrack")
		lt.alignment = BoxContainer.ALIGNMENT_CENTER
		for L in range(1, int(cur.max_level) + 1):
			_UI.lbl(
				lt,
				"●" if L <= int(cur.level_eff) else "○",
				24,
				Color("#E3B860") if L <= int(cur.level_eff) else Color("#8A7A5A")
			)
		var lt_meta := _UI.hflow(centre, 10, 4, "LevelMeta")
		lt_meta.alignment = FlowContainer.ALIGNMENT_CENTER
		lt_meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_UI.ctl(
			_UI.lbl(lt_meta, _level_words(cur), 13, Color("#E8DFC8"), false, &"", "LevelCaption"),
			{"halign": HORIZONTAL_ALIGNMENT_CENTER, "valign": VERTICAL_ALIGNMENT_CENTER}
		)
		var rz: Dictionary = f.get("raise", {})
		if not is_ambush_slot and int(cur.max_level) > 1 and not rz.is_empty():
			var rb := _UI.btn(
				lt_meta,
				(
					_t("ui.char.raise_to_level_linh_thach", {"p0": int(rz.target), "p1": int(rz.cost)})
					if int(rz.target) <= int(cur.max_level)
					else _t("ui.char.raise")
				),
				Callable(),
				"RaiseFormation",
				&"",
				Vector2.ZERO,
				{
					"title": _t("ui.char.raise_the_formation"),
					"summary":
					str(rz.reason) if not bool(rz.ok) else _t("ui.char.raises_it_a_level_now_higher_levels_are_stro")  # F3: raise it a level (at home, for linh thạch)
				},
				look_only or not bool(rz.ok)
			)
			rb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			_style_combat_button(rb, 32.0, bool(rz.ok) and not look_only, 13)
			var rid: String = str(cur.id)
			rb.pressed.connect(func(): action_requested.emit("raise_diagram", [rid]))
		if str(cur.get("idea", "")) != "":
			var idea := _UI.wlbl(centre, "", 13, Color("#D4C5A6"), &"", "FormationIdea", true)
			idea.text = str(cur.idea)
			idea.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var cur_origin: String = _resolve_diagram_origin(str(cur.get("id", "")), str(cur.get("origin", "")))
		if cur_origin != "":
			var origin_lbl := _UI.wlbl(centre, cur_origin, 12, Color("#C9B896"), &"", "FormationOrigin", true)
			origin_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var fp_pct_val: float = float(cur.get("formation_power_pct", 0.0))
		var cur_str_val: float = float(cur.get("strength", 1.0))
		var placed_cnt_val: int = board.placed_art_count()
		var open_cnt_val: int = int(cur.get("open_nodes", 0))
		var fp_summary_row := _UI.hflow(centre, 6, 4, "FormationPowerWarningsRow")
		fp_summary_row.alignment = FlowContainer.ALIGNMENT_CENTER
		fp_summary_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fp_str_s: String = ("%+.0f%%" % fp_pct_val) if not is_zero_approx(fp_pct_val) else "+0%"
		_UI.icon_pill(
			fp_summary_row,
			"rating",
			_tf(
				"ui.formation.power_and_placed_pill",
				"Formation Power {fp} (×{str}) · Placed {placed}/{open} open nodes",
				{"fp": fp_str_s, "str": "%.2f" % cur_str_val, "placed": placed_cnt_val, "open": open_cnt_val}
			),
			Color("#231710"),
			Illustrated.BRASS,
			Color("#F6E4BE"),
			11,
			14,
			"FormationPowerPill"
		)
		if slots_cap > 0 and placed_cnt_val > slots_cap:
			_UI.icon_pill(
				fp_summary_row,
				"status_warn",
				_tf(
					"ui.formation.placed_exceeds_slots",
					"Placed arts ({placed}) exceed combat slots ({slots})",
					{"placed": placed_cnt_val, "slots": slots_cap}
				),
				Color("#3D1619"),
				Color("#E06668"),
				Color("#FFE5E5"),
				11,
				14,
				"FormationPlacedOverflowPill"
			)
		elif slots_cap > 0 and open_cnt_val > slots_cap:
			_UI.icon_pill(
				fp_summary_row,
				"status_star",
				_tf(
					"ui.formation.partial_fill_note",
					"{placed}/{slots} slots used; empty open nodes stay inert",
					{"placed": placed_cnt_val, "slots": slots_cap}
				),
				Color("#1D1A15"),
				Color("#8C7B60"),
				Color("#E5D8BF"),
				11,
				14,
				"FormationPartialFillPill"
			)
		var cur_warns: Array = Array(cur.get("node_warnings", []))
		if not cur_warns.is_empty():
			var wbox := _UI.panel(
				centre,
				Illustrated.box(Color("#352212"), Color("#E8A444"), 1, 6.0, 3),
				"FormationWarningsBox",
				true
			)
			var wcol := _UI.vbox(wbox, 3, "FormationWarningsList", true)
			for wi in cur_warns.size():
				var nw: Variant = cur_warns[wi]
				var wmsg: String = str((nw as Dictionary).get("message", "")) if nw is Dictionary else str(nw)
				if wmsg == "":
					continue
				var wrow := _UI.hbox(wcol, 5, "FormationWarnRow_%d" % wi, true)
				_add_sym_icon(wrow, "status_warn", 14, colourblind)
				_UI.wlbl(wrow, wmsg, 12, Color("#FFE4B5"), &"", "FormationWarnText_%d" % wi, true)
	var pouch: Dictionary = view.get("talisman_pouch", {}) if view.get("talisman_pouch") is Dictionary else {}
	if not pouch.is_empty():
		_build_talisman_pouch_subrow(pouch, centre, look_only)
	if not compact:
		var vsep2 := ColorRect.new()
		vsep2.color = Color("#9E7F45", 0.32)
		_UI.ctl(vsep2, {"min": Vector2(1, 0), "sfv": Control.SIZE_EXPAND_FILL})
		cols.add_child(vsep2)
	# C3 the arts
	var arts := _UI.vbox(cols, 6, "Arts")
	arts.custom_minimum_size = Vector2(0 if compact else 224, 0)
	var ah := _UI.lbl(arts, _t("ui.char.your_arts"), 13, Color("#E5D1A4"))
	ah.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if compact else HORIZONTAL_ALIGNMENT_CENTER
	var ah_rule := ColorRect.new()
	ah_rule.color = Color("#9E7F45", 0.42)
	ah_rule.custom_minimum_size = Vector2(0, 1)
	arts.add_child(ah_rule)
	var alist: Container = HFlowContainer.new() if compact else VBoxContainer.new()
	alist.add_theme_constant_override("separation", 6)
	if alist is HFlowContainer:
		(alist as HFlowContainer).add_theme_constant_override("h_separation", 6)
		(alist as HFlowContainer).add_theme_constant_override("v_separation", 6)
	arts.add_child(alist)
	var raw_pool: Array = Array(f.get("pool", []))
	var has_dto_guards: bool = f.has("art_guards") and f.get("art_guards") is Dictionary
	var pool_guards: Dictionary = Dictionary(f.get("art_guards", {}))
	var has_dto_order: bool = f.has("plain_order") and f.get("plain_order") is Array
	var regular_by_aid: Dictionary = {}
	var regular_pool_ids: Array[String] = []
	var special_pool: Array = []
	for raw_a in raw_pool:
		if not (raw_a is Dictionary):
			continue
		var ad: Dictionary = raw_a as Dictionary
		var aid_s: String = str(ad.get("id", ""))
		if aid_s == "":
			continue
		var is_reg: bool = (
			not bool(ad.get("is_talisman", false))
			and not bool(ad.get("is_free_slot", false))
			and not bool(ad.get("talisman_free_slot", false))
			and aid_s != "phu_bao"
		)
		if is_reg:
			if not regular_by_aid.has(aid_s):
				regular_by_aid[aid_s] = ad
				regular_pool_ids.append(aid_s)
		else:
			special_pool.append(ad)
	# Derive _plain_row_order cleanly from refreshed DTO, restricted strictly to present regular arts.
	var next_order: Array[String] = []
	if has_dto_order:
		for raw_oid in f.get("plain_order") as Array:
			var oid_s: String = str(raw_oid)
			if oid_s != "" and regular_by_aid.has(oid_s) and not next_order.has(oid_s):
				next_order.append(oid_s)
	else:
		for prev_id in _plain_row_order:
			if regular_by_aid.has(prev_id) and not next_order.has(prev_id):
				next_order.append(prev_id)
	for aid_s in regular_pool_ids:
		if not next_order.has(aid_s):
			next_order.append(aid_s)
	_plain_row_order = next_order
	# Derive _art_guard_presets cleanly from refreshed DTO and prune any removed or non-regular arts.
	if has_dto_guards:
		var next_guards: Dictionary = {}
		for aid_s in regular_pool_ids:
			if pool_guards.has(aid_s) and pool_guards[aid_s] is Array:
				next_guards[aid_s] = FormationBoard.guard_preset_for_spec(pool_guards[aid_s] as Array)
		_art_guard_presets = next_guards
	else:
		var pruned_guards: Dictionary = {}
		for gk in _art_guard_presets.keys():
			var gks: String = str(gk)
			if regular_by_aid.has(gks):
				pruned_guards[gks] = _art_guard_presets[gk]
		_art_guard_presets = pruned_guards
	var reg_total: int = _plain_row_order.size()
	for pi in reg_total:
		var aid_s: String = _plain_row_order[pi]
		var a_view: Dictionary = (regular_by_aid[aid_s] as Dictionary).duplicate()
		var preset_key: String = "ambush" if is_ambush_slot else "foreseen"
		if is_ambush_slot:
			var at_idx: int = active_placement.find(aid_s)
			a_view["node"] = at_idx + 1 if at_idx >= 0 else 0
		var dg_map: Dictionary = Dictionary(a_view.get("diagram_guard_by_preset", {}))
		var ng_map: Dictionary = Dictionary(a_view.get("node_gate_by_preset", {}))
		if dg_map.has(preset_key):
			a_view["diagram_guard"] = str(dg_map.get(preset_key, ""))
		elif is_ambush_slot:
			a_view["diagram_guard"] = ""
		if ng_map.has(preset_key):
			a_view["node_gate"] = str(ng_map.get(preset_key, ""))
		elif is_ambush_slot:
			a_view["node_gate"] = ""
		var slot_parent: Control = alist
		if _focused_art_guard_id != "" and _focused_art_guard_id == aid_s:
			var hi_panel := _UI.panel(
				alist,
				Illustrated.box(Color("#362413"), Color("#F2C95C"), 2, 4.0, 3),
				"FocusedArtGuardHighlight_" + aid_s,
				not compact
			)
			slot_parent = hi_panel
		var slot_box := _UI.vbox(slot_parent, 3, "ArtSlotBox_" + aid_s, not compact)
		slot_box.add_child(_art_card(a_view, look_only or cur.is_empty(), _active_board))
		var cur_preset_id: String = str(_art_guard_presets.get(aid_s, ""))
		if cur_preset_id == "" and pool_guards.has(aid_s) and pool_guards[aid_s] is Array:
			cur_preset_id = FormationBoard.guard_preset_for_spec(pool_guards[aid_s] as Array)
		var show_reorder: bool = cur.is_empty() or int(a_view.get("node", 0)) == 0
		var ctrl_row: HBoxContainer = FormationBoard.build_art_controls_row(
			a_view,
			pi,
			reg_total,
			not look_only,
			show_reorder,
			_loc(),
			func(art_id: String, preset_id: String, guard_spec: Array):
				_art_guard_presets[art_id] = preset_id
				if _active_board != null and is_instance_valid(_active_board):
					_active_board.art_guard_changed.emit(art_id, preset_id, guard_spec)
				action_requested.emit("set_art_guard", [art_id, guard_spec]),
			func(art_id: String, delta: int):
				var cur_i: int = _plain_row_order.find(art_id)
				var next_i: int = cur_i + delta
				if cur_i >= 0 and next_i >= 0 and next_i < _plain_row_order.size():
					var tmp_id: String = _plain_row_order[cur_i]
					_plain_row_order[cur_i] = _plain_row_order[next_i]
					_plain_row_order[next_i] = tmp_id
					if _active_board != null and is_instance_valid(_active_board):
						_active_board.plain_row_reordered.emit(art_id, delta)
					action_requested.emit("reorder_plain_art", [art_id, delta])
					_rebuild_keep("formation"),
			cur_preset_id
		)
		slot_box.add_child(ctrl_row)
	for raw_sp in special_pool:
		var sp_view: Dictionary = (raw_sp as Dictionary).duplicate()
		var sp_id: String = str(sp_view.get("id", ""))
		var sp_preset_key: String = "ambush" if is_ambush_slot else "foreseen"
		if is_ambush_slot:
			var sp_at_idx: int = active_placement.find(sp_id)
			sp_view["node"] = sp_at_idx + 1 if sp_at_idx >= 0 else 0
		var sp_dg_map: Dictionary = Dictionary(sp_view.get("diagram_guard_by_preset", {}))
		var sp_ng_map: Dictionary = Dictionary(sp_view.get("node_gate_by_preset", {}))
		if sp_dg_map.has(sp_preset_key):
			sp_view["diagram_guard"] = str(sp_dg_map.get(sp_preset_key, ""))
		elif is_ambush_slot:
			sp_view["diagram_guard"] = ""
		if sp_ng_map.has(sp_preset_key):
			sp_view["node_gate"] = str(sp_ng_map.get(sp_preset_key, ""))
		elif is_ambush_slot:
			sp_view["node_gate"] = ""
		alist.add_child(_art_card(sp_view, look_only or cur.is_empty(), _active_board))
	if _sel_node > 0 and not cur.is_empty():
		var held: String = ""
		for nd in Array(cur.nodes):
			if int(nd.n) == _sel_node:
				held = str(nd.art)
		var hint_box := _UI.panel(
			arts, Illustrated.box(Color("#2A1C12"), Color("#C9A25A"), 1, 7.0, 3), "NodeSelectedHint", true
		)
		_UI.wlbl(
			hint_box,
			_t("ui.char.node_selected_click_an_art_to_place_it", {"p0": _sel_node}),
			12,
			Color("#F4E5C0"),
			&"",
			"",
			true
		)
		if held != "":
			var empty := _UI.btn(
				arts,
				_t("ui.char.empty_node", {"p0": _sel_node}),
				Callable(),
				"EmptyNode",
				&"",
				Vector2.ZERO,
				null,
				look_only
			)
			empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_style_combat_button(empty, 34.0, false, 13)
			var nsel: int = _sel_node
			var slot_name: String = _formation_preset_slot
			empty.pressed.connect(
				func():
					_sel_node = 0
					if slot_name == "ambush":
						action_requested.emit("place_diagram_preset_art", ["ambush", nsel, ""])
					else:
						action_requested.emit("place_diagram_art", [nsel, ""])
			)
	if not pouch.is_empty():
		_build_pouch_assign_cards(pouch, arts, look_only)
	if not pouch.is_empty():
		_build_guard_inspector(pouch, box, look_only)
	# C4 the price of the choice (4 uniform-height tiles across)
	var prices: GridContainer = Illustrated.grid(box, 2 if compact else 4, 8)
	prices.name = "Prices"
	var short: bool = (not is_ambush_slot) and active_fuel > stones and not cur.is_empty()
	var fuel_val: String = (
		_t("ui.char.n_0_linh_thach_carried")
		if is_ambush_slot
		else (
			(_t("ui.char.of_linh_thach", {"p0": active_fuel, "p1": stones}))
			if not cur.is_empty()
			else _t("ui.fight.none")
		)
	)
	var fuel_note: String = (
		_t("ui.char.ambush_blind_never_burns_fuel")
		if is_ambush_slot
		else (_t("ui.char.short_carried_at_70") if short else _t("ui.char.burnt_when_a_foreseen_fight_begins"))
	)
	var fuel_ic_tex: Texture2D = UiSymbols.tex("sym_formation", colourblind)
	if fuel_ic_tex == null:
		fuel_ic_tex = UiSymbols.tex("linh_thach", colourblind)
	var t_fuel: PanelContainer = Illustrated.tile(
		fuel_ic_tex, _t("ui.char.lay_fuel"), fuel_val, fuel_note, 0.0
	)
	t_fuel.name = "FormationFuelTile"
	_polish_xuan_tile(t_fuel, 76.0, 8.0)
	var fuel_outer: VBoxContainer = t_fuel.get_child(0) as VBoxContainer if t_fuel.get_child_count() > 0 else null
	if fuel_outer != null and not cur.is_empty():
		var fuel_bar_row := _UI.hbox(null, 5, "FormationFuelBarRow", true)
		fuel_bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_add_sym_icon(fuel_bar_row, "sym_qi", 13, colourblind, "FormationFuelQiIcon")
		var fuel_share: float = (
			1.0
			if (is_ambush_slot or active_fuel <= 0)
			else clampf(float(stones) / float(maxi(1, active_fuel)), 0.0, 1.0)
		)
		var fuel_fill_col: Color = (
			(Color("#2D74A8") if colourblind else Color("#2F7D55"))
			if (is_ambush_slot or not short)
			else (Color("#C98A28") if stones > 0 else Illustrated.CINNABAR)
		)
		var fuel_pb: ProgressBar = Illustrated.gauge(fuel_share, fuel_fill_col, 9.0)
		fuel_pb.name = "FormationFuelBar"
		fuel_pb.add_theme_stylebox_override("background", Illustrated.recess(Color("#24150E"), Illustrated.BRASS, 1, 0.0, 2))
		fuel_pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fuel_bar_row.add_child(fuel_pb)
		var fuel_ratio_txt: String = "0 / 0" if is_ambush_slot else ("%d / %d" % [stones, active_fuel])
		var fuel_ratio_lbl := _UI.lbl(
			fuel_bar_row,
			fuel_ratio_txt,
			11,
			Color("#6E4600") if short else Color("#1E5E3A"),
			false,
			&"RowLabel",
			"FormationFuelRatio"
		)
		fuel_ratio_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fuel_ratio_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fuel_outer.add_child(fuel_bar_row)
		var fn_node: Node = fuel_outer.find_child("TileNote", false, false)
		if fn_node != null:
			fuel_outer.move_child(fuel_bar_row, fn_node.get_index())
	if short:
		var fn: Label = t_fuel.find_child("TileNote", true, false) as Label
		if fn != null:
			fn.add_theme_color_override("font_color", Color("#6E4600"))
	prices.add_child(t_fuel)
	var res_ic_tex: Texture2D = UiSymbols.tex("sym_qi", colourblind)
	if res_ic_tex == null:
		res_ic_tex = Illustrated.tex("res://assets/icons/hud/res_cultivation.png")
	var t_res: PanelContainer = Illustrated.tile(
		res_ic_tex,
		_t("ui.char.linh_luc_reserved"),
		"%.0f%%" % (active_reserved * 100.0),
		_t("ui.char.cap_with_wards", {"p0": "%.0f" % (reserve_cap * 100.0)}),
		0.0
	)
	_polish_xuan_tile(t_res, 76.0, 8.0)
	prices.add_child(t_res)
	var sh: Dictionary = f.get("shares", {})
	var str_ic_tex: Texture2D = UiSymbols.tex("rating", colourblind)
	if str_ic_tex == null:
		str_ic_tex = Illustrated.tex("res://assets/icons/hud/res_rating.png")
	var cur_fp_pct: float = float(cur.get("formation_power_pct", 0.0)) if not cur.is_empty() else 0.0
	var cur_str_mult: float = float(cur.get("strength", 1.0)) if not cur.is_empty() else 1.0
	var str_note_base: String = (
		_t("ui.char.always_carried_never_laid")
		if is_ambush_slot
		else (
			_t(
				"ui.char.ambush_blind_3",
				{
					"p0": "%.0f" % (float(sh.get("carried", 0.7)) * 100.0),
					"p1": "%.0f" % (float(sh.get("blind", 0.5)) * 100.0)
				}
			)
		)
	)
	if not cur.is_empty():
		var fp_fmt: String = ("%+.0f%%" % cur_fp_pct) if not is_zero_approx(cur_fp_pct) else "+0%"
		str_note_base = (
			_tf("ui.formation.strength_tile_fp", "FP {fp} · ×{str}", {"fp": fp_fmt, "str": "%.2f" % cur_str_mult})
			+ " · "
			+ str_note_base
		)
	var t_str: PanelContainer = Illustrated.tile(
		str_ic_tex,
		_t("ui.char.strength"),
		(
			_t(
				"ui.char.ambush_blind_3",
				{
					"p0": "%.0f" % (float(sh.get("carried", 0.7)) * 100.0),
					"p1": "%.0f" % (float(sh.get("blind", 0.5)) * 100.0)
				}
			)
			if is_ambush_slot
			else (_t("ui.char.laid", {"p0": "%.0f" % (float(sh.get("laid", 1.0)) * 100.0)}))
		),
		str_note_base,
		0.0
	)
	_polish_xuan_tile(t_str, 76.0, 8.0)
	prices.add_child(t_str)
	var lay := _UI.btn(null, "", Callable(), "LayToggle")
	lay.toggle_mode = true
	var lay_on: bool = active_lay
	lay.button_pressed = lay_on
	lay.text = ""
	lay.disabled = look_only or cur.is_empty() or is_ambush_slot
	_UI.ctl(lay, {"sfh": Control.SIZE_EXPAND_FILL, "sfv": Control.SIZE_EXPAND_FILL, "min": Vector2(0, 76)})
	var lay_norm_edge: Color = Color("#7A5C38") if lay_on else Color("#8A7355")
	_UI.apply_btn_styles(
		lay,
		Illustrated.recess(Color("#EFE9D8"), lay_norm_edge, 2 if lay_on else 1, 8.0, 3),
		Illustrated.recess(Color("#E6D9BC"), Color("#5E4316"), 2 if lay_on else 1, 8.0, 3),
		Illustrated.recess(Color("#E4D7B8"), Color("#5E4316"), 2, 8.0, 3),
		Illustrated.recess(Color("#E6DEC9"), Color("#8C724A"), 1, 8.0, 3),
		true,
		{},
		0,
		Illustrated.recess(Color("#E4D7B8"), Color("#4A3316"), 2, 8.0, 3)
	)
	var lay_row := _UI.hbox(lay, 8)
	lay_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lay_row.offset_left = 8
	lay_row.offset_right = -8
	lay_row.offset_top = 6
	lay_row.offset_bottom = -6
	lay_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lay_ic := TextureRect.new()
	lay_ic.name = "LayIcon"
	var lay_tex: Texture2D = Illustrated.tex("res://assets/icons/hud/res_renown.png")
	if lay_tex == null:
		lay_tex = UiSymbols.tex("renown", colourblind)
	lay_ic.texture = lay_tex
	lay_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lay_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lay_ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_UI.ctl(lay_ic, {"min": Vector2(34, 34), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	lay_row.add_child(lay_ic)
	var lay_col := _UI.vbox(lay_row, 1, "", true)
	_UI.ctl(lay_col, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var lay_title := _UI.lbl(
		lay_col,
		_t("ui.char.ambush_blind_mode") if is_ambush_slot else _t("ui.char.lay_when_foreseen"),
		0,
		Color("#5A4E3E"),
		false,
		&"RowLabel",
		"LayTitle"
	)
	_UI.ctl(lay_title, {"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE})
	if is_ambush_slot:
		var amb_st_raw: String = _t("ui.char.carried_0_lt")
		var amb_lt_ic: String = UiSymbols.bb("linh_thach", 14, colourblind)
		var amb_st_bb: String = UiSymbols.escape_bbcode(amb_st_raw)
		if amb_lt_ic != "":
			amb_st_bb = amb_st_bb.replace("0 LT", "%s 0" % amb_lt_ic).replace("0 lt", "%s 0" % amb_lt_ic)
		var lay_status_r: RichTextLabel = _UI.rtxt(
			lay_col, amb_st_bb, 16, Color("#4E4234"), false, "LayStatus", false, amb_st_raw
		)
		lay_status_r.theme_type_variation = &"PaperRichText"
		lay_status_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		var lay_status := _UI.lbl(
			lay_col,
			_t("ui.char.on_100_laid") if lay_on else _t("ui.char.off_70_carried"),
			16,
			Color("#1B5E20") if lay_on else Color("#4E4234"),
			false,
			&"",
			"LayStatus"
		)
		_UI.ctl(lay_status, {"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE})
	var lay_hint := _UI.lbl(
		lay_col,
		(
			_t("ui.char.locked_carried_in_surprise_fights")
			if is_ambush_slot
			else (_t("ui.char.burns_fuel_click_to_toggle") if lay_on else _t("ui.char.burns_no_fuel_click_to_toggle"))
		),
		12,
		Color("#4E4234"),
		false,
		&"",
		"LayHint"
	)
	_UI.ctl(lay_hint, {"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS, "mf": Control.MOUSE_FILTER_IGNORE})
	_UI.ctl(
		lay,
		{
			"a11y":
			(
				_t("ui.char.ambush_blind_mode_carried_only_0_linh_thach")
				if is_ambush_slot
				else (_t(
					"ui.char.lay_when_foreseen_2",
					{"p0": _t("ui.char.on_100_laid_2") if lay_on else _t("ui.char.off_70_carried_2")}
				))
			),
			"tip":
			{
				"title": _t("ui.char.ambush_blind_mode") if is_ambush_slot else _t("ui.char.lay_when_foreseen"),
				"summary":
				(
					_t("ui.char.surprise_encounters_never_allow_laying_a_dia")
					if is_ambush_slot
					else _t("ui.char.on_in_a_foreseen_fight_the_formation_is_laid")
				)
			}
		}
	)
	lay.toggled.connect(func(on: bool): action_requested.emit("set_diagram_lay", [on]))
	prices.add_child(lay)


func _build_talisman_pouch_subrow(pouch: Dictionary, parent: Control, look_only: bool) -> void:
	var col := _UI.panel_vbox(
		parent, Illustrated.box(Color("#140E0B"), Color("#9E7F45"), 1, 6.0, 3), 4, "TalismanPouchRow", true
	)
	var hdr := _UI.hbox(col, 8)
	_UI.wlbl(
		hdr,
		_t("ui.char.outside_formation_dedicated_talisman_slots"),
		12,
		Color("#E5D1A4"),
		&"",
		"OutsideFormationLabel",
		true
	)
	var slotted_combat: Array = Array(pouch.get("slotted_combat", []))
	var slot_cap: int = maxi(1, int(pouch.get("slot_cap", 2)))
	var fight_cap: int = maxi(1, int(pouch.get("fight_stock_cap", 3)))
	var free_slots: int = int(pouch.get("free_slots_talisman", 0))
	_UI.lbl(
		hdr,
		_t(
			"ui.char.slots_cap",
			{
				"p0": slotted_combat.size(),
				"p1": slot_cap,
				"p2": fight_cap,
				"p3": (" · +%d free" % free_slots) if free_slots > 0 else ""
			}
		),
		12,
		Color("#D8CFC0"),
		false,
		&"",
		"TalismanSlotCount"
	)
	var bar := _UI.hflow(col, 6, 6, "TalismanSlotBar")
	for raw_s in slotted_combat:
		if not (raw_s is Dictionary):
			continue
		var sl: Dictionary = raw_s as Dictionary
		var tmpl: String = str(sl.get("template", ""))
		var nm: String = str(sl.get("name", tmpl))
		var tier: int = int(sl.get("tier", 0))
		var owned_q: int = int(sl.get("owned_qty", 0))
		var stock: int = mini(owned_q, fight_cap)
		var b := _UI.btn(
			bar,
			"%s · ×%d/%d" % [nm, stock, fight_cap],
			Callable(),
			"SlottedTalisman_" + tmpl,
			&"",
			Vector2(0, 32),
			null,
			false,
			12
		)
		b.add_theme_color_override("font_color", Color("#F4F1E8"))
		b.add_theme_color_override("font_hover_color", Color("#FFF5D6"))
		b.add_theme_color_override("font_focus_color", Color("#FFF5D6"))
		var edge_col: Color = Color("#BFB39A") if tmpl == "kim_cuong" else Color("#B08D57")
		var make_slot_sb := func(bg: Color, edge: Color, bw: int) -> StyleBoxFlat:
			var sb := Illustrated.box(bg, edge, bw, 6.0, 3)
			sb.content_margin_left = 8.0
			sb.content_margin_right = 8.0
			return sb
		_UI.apply_btn_styles(
			b,
			make_slot_sb.call(Color("#1D130D"), edge_col, 1),
			make_slot_sb.call(Color("#2F2016"), Color("#E3B860"), 1),
			make_slot_sb.call(Color("#140E0B"), Color("#E3B860"), 2),
			make_slot_sb.call(Color("#16100C"), Color(edge_col, 0.45), 1)
		)
		var g_spec: Array = Array(sl.get("guard_spec", []))
		var g_spec_s: String = format_guard_spec(g_spec, "AND", _loc())
		_UI.ctl(
			b,
			{
				"a11y":
				_t(
					"ui.char.talisman_slot_a11y",
					{"name": nm, "tier": tier, "stock": stock, "cap": fight_cap, "guard": g_spec_s}
				),
				"tip":
				{
					"title": "%s (T%d)" % [nm, tier],
					"fact": _t("ui.char.owned_per_fight_cap_outside_formation", {"p0": owned_q, "p1": fight_cap}),
					"summary": _t("ui.char.guard_click_to_configure_guard_in_inspector", {"p0": g_spec_s})
				}
			}
		)
		b.pressed.connect(func(): set_guard_inspector_open(true, tmpl))
	for ei in range(slotted_combat.size(), slot_cap):
		var empty_chip := _UI.panel(
			bar, Illustrated.box(Color("#1A120D"), Color("#7A6342"), 1, 6.0, 3), "EmptyTalismanSlot_%d" % ei
		)
		empty_chip.custom_minimum_size = Vector2(0, 32)
		var el := _UI.lbl(empty_chip, _t("ui.char.empty_talisman_slot"), 12, Color("#C8B89A"))
		el.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var spb: Dictionary = Dictionary(pouch.get("slotted_phu_bao", {}))
	if not spb.is_empty() and str(spb.get("item_id", "")) != "":
		var pb_name: String = str(spb.get("name", "Talisman Treasure"))
		var chg: int = int(spb.get("charges", 3))
		var mchg: int = maxi(1, int(spb.get("max_charges", 3)))
		var pb_tier: int = int(spb.get("tier", 2))
		var p_realm: int = int(pouch.get("realm_index", 0))
		var gap: int = maxi(0, pb_tier - p_realm)
		var pb_btn := _UI.btn(bar, "", Callable(), "SlottedPhuBao")
		# Slot tile shows numeral `2/3` ONLY — NO `● ● ○` pips on compact slot tiles.
		pb_btn.text = "%s · %d/%d" % [pb_name, chg, mchg]
		_UI.ctl(pb_btn, {"min": Vector2(0, 32), "fs": 12, "fc": Color("#F4F1E8")})
		pb_btn.add_theme_color_override("font_hover_color", Color("#FFF5D6"))
		pb_btn.add_theme_color_override("font_focus_color", Color("#FFF5D6"))
		var pb_edge: Color = Color("#D8CFC0") if chg > 0 else Color("#9E9689", 0.55)
		var make_pb_sb := func(bg: Color, edge: Color, bw: int) -> StyleBoxFlat:
			var sb := Illustrated.box(bg, edge, bw, 6.0, 3)
			sb.content_margin_left = 8.0
			sb.content_margin_right = 8.0
			return sb
		_UI.apply_btn_styles(
			pb_btn,
			make_pb_sb.call(Color("#1D130D"), pb_edge, 1),
			make_pb_sb.call(Color("#2D241C"), Color("#F4E5C0"), 1),
			make_pb_sb.call(Color("#140E0B"), Color("#E3B860"), 2),
			make_pb_sb.call(Color("#16100C"), Color("#7A7065"), 1)
		)
		var risk_note: String = (
			_t("ui.char.gap_1_realm_requires_pb_windup_channel_qi_co", {"p0": "%+d" % (gap)})
			if gap >= 1
			else _t("ui.char.same_tier_seal_no_blood_essence_windup_penal")
		)
		pb_btn.accessibility_name = "%s, %d of %d charges, %s" % [pb_name, chg, mchg, risk_note]
		(
			TooltipLayer
			. set_tip(
				pb_btn,
				{
					"title": "%s (T%d · %d/%d)" % [pb_name, pb_tier, chg, mchg],
					"fact":
					_t(
						"ui.char.phu_bao_max_1",
						{
							"p0":
							(
								_t("ui.char.blind_auto_arm_on")
								if bool(spb.get("blind_auto_arm", true))
								else _t("ui.char.blind_auto_arm_off")
							)
						}
					),
					"summary": "%s %s" % [risk_note, _t("ui.char.click_to_open_guard_phu_bao_inspector")],
				}
			)
		)
		pb_btn.pressed.connect(func(): set_guard_inspector_open(true, "phu_bao"))
	else:
		var pb_empty := _UI.panel(
			bar, Illustrated.box(Color("#1A120D"), Color("#7A6342"), 1, 6.0, 3), "EmptyPhuBaoSlot"
		)
		pb_empty.custom_minimum_size = Vector2(0, 32)
		var pel := _UI.lbl(pb_empty, _t("ui.char.phu_bao_slot_0_1"), 12, Color("#C8B89A"))
		pel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	if look_only:
		_UI.wlbl(
			col,
			_t("ui.char.locked_look_only_lock_pouch_changes_disabled"),
			12,
			Color("#E8B058"),
			&"",
			"PouchLookOnlyNote"
		)


func _build_pouch_assign_cards(pouch: Dictionary, parent: Control, look_only: bool) -> void:
	var owned_combat: Array = Array(pouch.get("owned_combat", []))
	var owned_pbs: Array = Array(pouch.get("owned_phu_baos", []))
	if owned_combat.is_empty() and owned_pbs.is_empty():
		return
	_UI.wlbl(parent, _t("ui.char.combat_talismans_phu_bao"), 12, Color("#E5D1A4"), &"", "PouchAssignHeading")
	var th_rule := ColorRect.new()
	th_rule.color = Color("#9E7F45", 0.42)
	th_rule.custom_minimum_size = Vector2(0, 1)
	parent.add_child(th_rule)
	var fight_cap: int = maxi(1, int(pouch.get("fight_stock_cap", 3)))
	for raw_ct in owned_combat:
		if not (raw_ct is Dictionary):
			continue
		var ct: Dictionary = raw_ct as Dictionary
		var tmpl: String = str(ct.get("template", ""))
		var nm: String = str(ct.get("name", tmpl))
		var tier: int = int(ct.get("tier", 0))
		var qty: int = int(ct.get("owned_qty", 0))
		var is_slotted: bool = bool(ct.get("slotted", false))
		var card := _UI.panel(
			parent,
			Illustrated.box(
				Color("#2E1E14") if is_slotted else Color("#22160F"),
				Color("#E3B860") if is_slotted else Color("#8A7355"),
				2 if is_slotted else 1,
				6.0,
				3
			),
			"PouchCombatCard_" + tmpl
		)
		var vstack := _UI.vbox(card, 5)
		var nl := _UI.wlbl(
			vstack,
			"%s (T%d) · Owned %d / Cap %d" % [nm, tier, qty, fight_cap],
			12,
			Color("#FFF5D6") if is_slotted else Color("#E8DFC8")
		)
		var r := _UI.hbox(vstack, 6)
		var btn := _UI.btn(
			r,
			_t("ui.char.unslot") if is_slotted else _t("ui.char.slot"),
			Callable(),
			"SlotTalismanBtn_" + tmpl,
			&"",
			Vector2(60, 32),
			null,
			look_only
		)
		_style_combat_button(btn, 32.0, not is_slotted and not look_only, 12)
		var tip_c: Dictionary = {
			"title": nm,
			"fact": _t("ui.char.owned_per_fight_cap", {"p0": qty, "p1": fight_cap}),
			"summary":
			(
				_t("ui.side_tree.locked_while_an_event_waits")
				if look_only
				else (
					_t("ui.char.click_to_remove_from_combat_pouch")
					if is_slotted
					else _t("ui.char.click_to_assign_into_a_dedicated_combat_tali")
				)
			),
		}
		TooltipLayer.set_tip(btn, tip_c)
		btn.accessibility_name = "%s %s%s" % [btn.text, nm, (", " + _t("ui.char.locked_2")) if look_only else ""]
		btn.pressed.connect(
			func(): action_requested.emit("slot_talisman", [{"template_id": tmpl, "tier": tier, "unslot": is_slotted}])
		)
		if look_only:
			r.add_child(lock_badge(tip_c))
		if is_slotted:
			var ib := _UI.btn(
				r,
				_t("ui.char.guard"),
				func(): set_guard_inspector_open(true, tmpl),
				"InspectTalismanBtn_" + tmpl,
				&"",
				Vector2(58, 32),
				{
					"title": _t("ui.char.guard_inspector"),
					"summary": _t("ui.char.configure_firing_guard_for", {"p0": nm})
				}
			)
			_style_combat_button(ib, 32.0, false, 12)
	for raw_pb in owned_pbs:
		if not (raw_pb is Dictionary):
			continue
		var pb: Dictionary = raw_pb as Dictionary
		var iid: String = str(pb.get("item_id", ""))
		var nm: String = str(pb.get("name", "Talisman Treasure"))
		var chg: int = int(pb.get("charges", 3))
		var mchg: int = maxi(1, int(pb.get("max_charges", 3)))
		var tier: int = int(pb.get("tier", 2))
		var is_slotted: bool = bool(pb.get("slotted", false))
		var vstack := _UI.panel_vbox(
			parent,
			Illustrated.box(
				Color("#28211B") if is_slotted else Color("#1E1713"),
				Color("#D8CFC0") if is_slotted else Color("#8A7355"),
				2 if is_slotted else 1,
				6.0,
				3
			),
			5,
			"PouchPhuBaoCard_" + iid
		)
		_UI.wlbl(
			vstack,
			"%s · %d/%d (T%d · max 1)" % [nm, chg, mchg, tier],
			12,
			Color("#FFF5D6") if is_slotted else Color("#E8DFC8")
		)
		var r := _UI.hbox(vstack, 6)
		var btn := _UI.btn(
			r,
			_t("ui.char.unslot") if is_slotted else _t("ui.char.slot"),
			Callable(),
			"SlotPhuBaoBtn_" + iid,
			&"",
			Vector2(60, 32),
			null,
			look_only
		)
		_style_combat_button(btn, 32.0, not is_slotted and not look_only, 12)
		var tip_pb: Dictionary = {
			"title": "%s (%d/%d)" % [nm, chg, mchg],
			"fact": _t("ui.char.phu_bao_t_max_1_slotted", {"p0": tier}),
			"summary":
			(
				_t("ui.side_tree.locked_while_an_event_waits")
				if look_only
				else (
					_t("ui.char.click_to_unslot_phu_bao")
					if is_slotted
					else _t("ui.char.click_to_equip_phu_bao_into_combat_pouch")
				)
			),
		}
		TooltipLayer.set_tip(btn, tip_pb)
		btn.accessibility_name = "%s %s%s" % [btn.text, nm, (", " + _t("ui.char.locked_2")) if look_only else ""]
		btn.pressed.connect(
			func(): action_requested.emit("slot_talisman", [{"item_id": iid, "is_phu_bao": true, "unslot": is_slotted}])
		)
		if look_only:
			r.add_child(lock_badge(tip_pb))
		if is_slotted:
			var ib := _UI.btn(
				r,
				_t("ui.char.inspect"),
				func(): set_guard_inspector_open(true, "phu_bao"),
				"InspectPhuBaoBtn_" + iid,
				&"",
				Vector2(62, 32),
				{
					"title": _t("ui.char.guard_phu_bao_inspector"),
					"summary": _t("ui.char.inspect_charges_guard_rules_and_blind_fight")
				}
			)
			_style_combat_button(ib, 32.0, false, 12)


func _build_guard_inspector(pouch: Dictionary, parent: Control, look_only: bool) -> void:
	var slotted_combat: Array = Array(pouch.get("slotted_combat", []))
	var spb: Dictionary = Dictionary(pouch.get("slotted_phu_bao", {}))
	var has_pb: bool = not spb.is_empty() and str(spb.get("item_id", "")) != ""
	var wrap := _UI.vbox(parent, 6, "GuardInspectorWrap")
	var toggle := _UI.btn(null, "", Callable(), "GuardInspectorToggle")
	var insp_parts: Array[String] = []
	if not slotted_combat.is_empty():
		insp_parts.append(
			(
				_t("ui.char.talisman_2", {"p0": slotted_combat.size()})
				if slotted_combat.size() == 1
				else _t("ui.char.talismans", {"p0": slotted_combat.size()})
			)
		)
	if has_pb:
		insp_parts.append(_t("ui.char.n_1_phu_bao"))
	var insp_summary: String = ("  ·  " + " · ".join(insp_parts)) if not insp_parts.is_empty() else ""
	toggle.text = (
		(_t("ui.char.guard_phu_bao_inspector_2") if _guard_inspector_open else _t("ui.char.guard_phu_bao_inspector_3"))
		+ insp_summary
	)
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_combat_button(toggle, 34.0, _guard_inspector_open, 13)
	_set_btn_icon(toggle, "sym_talisman", 15, colourblind)
	TooltipLayer.set_tip(
		toggle,
		{
			"title": _t("ui.char.guard_phu_bao_inspector"),
			"summary": _t("ui.char.collapsible_drawer_for_owned_per_fight_cap_f")
		}
	)
	toggle.pressed.connect(
		func():
			set_guard_inspector_open(not _guard_inspector_open)
			var tb: Control = find_child("GuardInspectorToggle", true, false) as Control
			if tb != null:
				focus_later(tb)
	)
	wrap.add_child(toggle)
	if not _guard_inspector_open:
		return
	var panel := _UI.panel(wrap, Illustrated.box(Color("#EFE9D8"), Color("#8C724A"), 1, 10.0, 3), "GuardInspectorPanel")
	var pcol := _UI.vbox(panel, 6)
	if slotted_combat.is_empty() and not has_pb:
		line(_t("ui.char.slot_a_combat_talisman_or_phu_bao_to_configu"), pcol)
		return
	# Resolve active inspected target.
	var active_key: String = _inspected_talisman_key
	var is_pb_target: bool = false
	var target_entry: Dictionary = {}
	if active_key == "phu_bao" and has_pb:
		is_pb_target = true
		target_entry = spb
	else:
		for raw_s in slotted_combat:
			if raw_s is Dictionary and str((raw_s as Dictionary).get("template", "")) == active_key:
				target_entry = raw_s as Dictionary
				break
		if target_entry.is_empty():
			if has_pb:
				is_pb_target = true
				active_key = "phu_bao"
				target_entry = spb
			else:
				target_entry = slotted_combat[0] as Dictionary
				active_key = str(target_entry.get("template", ""))
	# Selector pills for slotted targets.
	var sel_row := _UI.hflow(pcol, 6, 4, "InspectorTargetRow")
	for raw_s in slotted_combat:
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s as Dictionary
		var tk: String = str(s.get("template", ""))
		var sb := _UI.btn(
			sel_row, str(s.get("name", tk)), func(): set_guard_inspector_open(true, tk), "InspectorSelect_" + tk
		)
		_UI.ctl(sb, {"toggle": true, "pressed": not is_pb_target and active_key == tk})
		_style_combat_button(sb, 32.0, sb.button_pressed, 12)
	if has_pb:
		var pb_sel := _UI.btn(
			sel_row,
			str(spb.get("name", "Phù Bảo")),
			func(): set_guard_inspector_open(true, "phu_bao"),
			"InspectorSelect_phu_bao"
		)
		_UI.ctl(pb_sel, {"toggle": true, "pressed": is_pb_target})
		_style_combat_button(pb_sel, 32.0, is_pb_target, 12)
	var fight_cap: int = maxi(1, int(pouch.get("fight_stock_cap", 3)))
	var active_guard: Array = Array(target_entry.get("guard_spec", []))
	var cap_lbl := _UI.lbl(null, "", 0, null, false, &"", "InspectorOwnedCap")
	if is_pb_target:
		cap_lbl.text = _t(
			"ui.char.tier_charges",
			{
				"p0": str(spb.get("name", "Phù Bảo")),
				"p1": int(spb.get("tier", 2)),
				"p2": int(spb.get("charges", 3)),
				"p3": maxi(1, int(spb.get("max_charges", 3)))
			}
		)
	else:
		cap_lbl.text = _t(
			"ui.char.t_owned_per_fight_cap",
			{
				"p0": str(target_entry.get("name", active_key)),
				"p1": int(target_entry.get("tier", 0)),
				"p2": int(target_entry.get("owned_qty", 0)),
				"p3": fight_cap
			}
		)
	cap_lbl.theme_type_variation = &"HeadingLabel"
	cap_lbl.add_theme_color_override("font_color", Color("#1E1812"))
	pcol.add_child(cap_lbl)
	if is_pb_target:
		var pips_row: HBoxContainer = ItemCardView.make_phu_bao_pips_row(
			int(spb.get("charges", 3)), maxi(1, int(spb.get("max_charges", 3))), false
		)
		pips_row.name = "InspectorPhuBaoPips"
		pcol.add_child(pips_row)
		var pb_tier: int = int(spb.get("tier", 2))
		var p_realm: int = int(pouch.get("realm_index", 0))
		var gap: int = maxi(0, pb_tier - p_realm)
		if gap >= 1:
			var risk_box := _UI.panel(
				pcol, Illustrated.box(Color("#F2E4C4"), Color("#B08D57"), 1, 6.0, 2), "PhuBaoRiskDisclosure"
			)
			var risk_row := _UI.hbox(risk_box, 6, "", true)
			_add_sym_icon(risk_row, "status_warn", 16, colourblind)
			var rl := Label.new()
			var wu_s: float = float(spb.get("pb_windup_s", 1.5 if gap == 1 else 2.5))
			var qi_pct: int = roundi(float(spb.get("qi_cost_share", 0.35 if gap == 1 else 0.60)) * 100.0)
			rl.text = _t(
				"ui.char.gap_seal_pb_windup_s_channel_spiritual_power", {"p0": gap, "p1": "%.1f" % (wu_s), "p2": qi_pct}
			)
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_UI.ctl(rl, {"fc": Color("#4A2F00"), "fs": 12})
			risk_row.add_child(rl)
		if is_trivial_guard(active_guard):
			var warn_box := _UI.panel(
				pcol, Illustrated.box(Color("#F2E4C4"), Color("#C98A28"), 1, 6.0, 2), "PhuBaoGuardWarning"
			)
			var warn_row := _UI.hbox(warn_box, 6, "", true)
			_add_sym_icon(warn_row, "status_warn", 16, colourblind)
			var wl := _UI.wlbl(
				warn_row, _t("ui.char.always_true_guard_this_phu_bao_will_fire_imm"), 12, Color("#6E4600"), &"", "", true
			)
			warn_box.accessibility_name = wl.text
		var blind_row := _UI.hbox(null, 6, "BlindAutoArmRow")
		var blind_chk := CheckButton.new()
		blind_chk.name = "BlindAutoArmToggle"
		blind_chk.text = _t("ui.char.blind_fight_auto_arm")
		blind_chk.button_pressed = bool(spb.get("blind_auto_arm", true))
		blind_chk.disabled = look_only
		_style_combat_button(blind_chk, 34.0, blind_chk.button_pressed, 13)
		var btip: Dictionary = {
			"title": _t("ui.char.blind_fight_auto_arm"),
			"summary":
			_t("ui.side_tree.locked_while_an_event_waits") if look_only else _t("ui.char.guard.blind_auto_arm_helper")
		}
		TooltipLayer.set_tip(blind_chk, btip)
		blind_chk.toggled.connect(func(on: bool): action_requested.emit("set_phu_bao_blind_auto_arm", [on]))
		blind_row.add_child(blind_chk)
		if look_only:
			blind_row.add_child(lock_badge(btip))
		pcol.add_child(blind_row)
		_UI.wlbl(pcol, _t("ui.char.guard.blind_auto_arm_helper"), 12, Color("#4E4234"), &"", "BlindAutoArmHelper")
	_UI.wlbl(
		pcol,
		_t("ui.char.active_guard", {"p0": format_guard_spec(active_guard, "AND", _loc())}),
		0,
		Color("#1E1812"),
		&"",
		"InspectorCurrentGuard"
	)
	# 6 canonical Guard Presets (including Low Power — Own Spiritual Power <= 50%).
	_UI.lbl(pcol, _t("ui.char.guard_presets"), 0, Color("#5A4E3E"), false, &"RowLabel")
	var prow := _UI.hflow(pcol, 6, 4, "GuardPresetRow")
	for preset in GUARD_PRESETS:
		var pid: String = str(preset.get("id", ""))
		var plbl: String = _guard_preset_label(pid, str(preset.get("label", pid)))
		var pspec: Array = Array(preset.get("guard_spec", [])).duplicate(true)
		var pb := _UI.btn(prow, plbl, Callable(), "GuardPreset_" + pid, &"", Vector2.ZERO, null, look_only)
		_style_combat_button(pb, 32.0, false, 12)
		var ptip: Dictionary = {
			"title": plbl,
			"summary":
			(
				_t("ui.side_tree.locked_while_an_event_waits")
				if look_only
				else _t("ui.char.apply_this_firing_guard_preset")
			)
		}
		TooltipLayer.set_tip(pb, ptip)
		pb.pressed.connect(
			func():
				var payload: Dictionary = {"guard_spec": pspec}
				if is_pb_target:
					payload["is_phu_bao"] = true
				else:
					payload["template_id"] = active_key
				action_requested.emit("set_talisman_guard", [payload])
		)
	# Custom 1–2 AND/OR Predicate Guard Editor.
	_UI.lbl(pcol, _t("ui.char.custom_guard_12_predicates"), 0, Color("#5A4E3E"), false, &"RowLabel")
	var ed := _UI.vbox(pcol, 4, "CustomGuardEditor")
	if _custom_guard_preds.is_empty():
		_custom_guard_preds = [{"read": "own.hp_share", "op": "<=", "value": 0.50}]
	var p1_dict: Dictionary = _custom_guard_preds[0] as Dictionary
	var p1_row := _UI.hbox(ed, 6)
	var configure_guard_spin := func(sp: SpinBox, opt_idx: int, raw_val: float, preserve_raw: bool) -> void:
		var opt: Dictionary = GUARD_READ_OPTIONS[clampi(opt_idx, 0, GUARD_READ_OPTIONS.size() - 1)]
		var is_pct: bool = bool(opt.get("is_pct", false))
		var mult: float = 100.0 if is_pct else 1.0
		sp.min_value = float(opt.get("min", 0.0)) * mult
		sp.max_value = float(opt.get("max", 1.0)) * mult
		sp.step = maxf(1.0, float(opt.get("step", 0.05)) * mult)
		sp.suffix = (
			"%" if is_pct else ((" " + _t("ui.char.guard.unit_s")) if str(opt.get("read", "")) == "fight.time" else "")
		)
		sp.value = (
			clampf(roundf(raw_val * mult), sp.min_value, sp.max_value)
			if preserve_raw
			else clampf(sp.value, sp.min_value, sp.max_value)
		)
	var r1 := OptionButton.new()
	r1.name = "CustomGuardPred1Read"
	r1.accessibility_name = _t("ui.char.condition_1_stat")
	r1.disabled = look_only
	r1.custom_minimum_size = Vector2(0, 32)
	var r1_sel: int = 0
	for i in GUARD_READ_OPTIONS.size():
		var opt1: Dictionary = GUARD_READ_OPTIONS[i]
		r1.add_item(_guard_read_label(str(opt1.get("read", "")), str(opt1.get("label", ""))))
		if str(opt1.get("read", "")) == str(p1_dict.get("read", "")):
			r1_sel = i
	r1.selected = r1_sel
	p1_row.add_child(r1)
	var op1 := OptionButton.new()
	op1.name = "CustomGuardPred1Op"
	op1.accessibility_name = _t("ui.char.condition_1_comparison")
	op1.disabled = look_only
	op1.custom_minimum_size = Vector2(0, 32)
	var ops := ["<=", "<", ">=", ">"]
	for i in ops.size():
		op1.add_item(ops[i])
		if ops[i] == str(p1_dict.get("op", "<=")):
			op1.selected = i
	p1_row.add_child(op1)
	var v1 := SpinBox.new()
	v1.name = "CustomGuardPred1Val"
	v1.accessibility_name = _t("ui.char.condition_1_threshold")
	v1.editable = not look_only
	v1.custom_minimum_size = Vector2(0, 32)
	configure_guard_spin.call(v1, r1_sel, float(p1_dict.get("value", 0.5)), true)
	r1.item_selected.connect(func(idx: int): configure_guard_spin.call(v1, idx, 0.0, false))
	p1_row.add_child(v1)
	var comb_row := _UI.hbox(ed, 6)
	var comb_btn := _UI.btn(
		comb_row,
		_t("ui.char.combinator", {"p0": _custom_guard_combinator}),
		Callable(),
		"CustomGuardCombinator",
		&"",
		Vector2.ZERO,
		null,
		look_only
	)
	_style_combat_button(comb_btn, 32.0, false, 12)
	comb_btn.pressed.connect(
		func():
			_custom_guard_combinator = "OR" if _custom_guard_combinator == "AND" else "AND"
			_rebuild_keep("formation")
			var cb: Control = find_child("CustomGuardCombinator", true, false) as Control
			if cb != null:
				focus_later(cb)
	)
	var has_p2: bool = _custom_guard_preds.size() >= 2
	var p2_toggle := _UI.btn(
		comb_row,
		_t("ui.char.remove_2nd_condition") if has_p2 else _t("ui.char.add_2nd_condition"),
		Callable(),
		"CustomGuardSecondToggle",
		&"",
		Vector2.ZERO,
		null,
		look_only
	)
	_style_combat_button(p2_toggle, 32.0, false, 12)
	p2_toggle.pressed.connect(
		func():
			if _custom_guard_preds.size() >= 2:
				_custom_guard_preds = [_custom_guard_preds[0]]
			else:
				_custom_guard_preds.append({"read": "fight.time", "op": ">=", "value": 10.0})
			_rebuild_keep("formation")
			var pt: Control = find_child("CustomGuardSecondToggle", true, false) as Control
			if pt != null:
				focus_later(pt)
	)
	var r2: OptionButton = null
	var op2: OptionButton = null
	var v2: SpinBox = null
	if has_p2:
		var p2_dict: Dictionary = _custom_guard_preds[1] as Dictionary
		var p2_row := _UI.hbox(ed, 6)
		r2 = OptionButton.new()
		r2.name = "CustomGuardPred2Read"
		r2.accessibility_name = _t("ui.char.condition_2_stat")
		r2.disabled = look_only
		r2.custom_minimum_size = Vector2(0, 32)
		var r2_sel: int = 3
		for i in GUARD_READ_OPTIONS.size():
			var opt2: Dictionary = GUARD_READ_OPTIONS[i]
			r2.add_item(_guard_read_label(str(opt2.get("read", "")), str(opt2.get("label", ""))))
			if str(opt2.get("read", "")) == str(p2_dict.get("read", "")):
				r2_sel = i
		r2.selected = r2_sel
		p2_row.add_child(r2)
		op2 = OptionButton.new()
		op2.name = "CustomGuardPred2Op"
		op2.accessibility_name = _t("ui.char.condition_2_comparison")
		op2.disabled = look_only
		op2.custom_minimum_size = Vector2(0, 32)
		for i in ops.size():
			op2.add_item(ops[i])
			if ops[i] == str(p2_dict.get("op", ">=")):
				op2.selected = i
		p2_row.add_child(op2)
		v2 = SpinBox.new()
		v2.name = "CustomGuardPred2Val"
		v2.accessibility_name = _t("ui.char.condition_2_threshold")
		v2.editable = not look_only
		v2.custom_minimum_size = Vector2(0, 32)
		configure_guard_spin.call(v2, r2_sel, float(p2_dict.get("value", 10.0)), true)
		r2.item_selected.connect(func(idx: int): configure_guard_spin.call(v2, idx, 0.0, false))
		p2_row.add_child(v2)
	var apply_btn := _UI.btn(
		ed,
		_t("ui.char.apply_custom_guard"),
		Callable(),
		"ApplyCustomGuardBtn",
		&"CommitButton",
		Vector2(0, 34),
		null,
		look_only
	)
	apply_btn.add_theme_stylebox_override(
		"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER)
	)
	apply_btn.pressed.connect(
		func():
			var built: Array = []
			var k1: Dictionary = GUARD_READ_OPTIONS[clampi(r1.selected, 0, GUARD_READ_OPTIONS.size() - 1)]
			var val1: float = float(v1.value) / (100.0 if bool(k1.get("is_pct", false)) else 1.0)
			built.append(
				{
					"read": str(k1.get("read", "own.hp_share")),
					"op": ops[clampi(op1.selected, 0, ops.size() - 1)],
					"value": val1
				}
			)
			if r2 != null and op2 != null and v2 != null:
				var k2: Dictionary = GUARD_READ_OPTIONS[clampi(r2.selected, 0, GUARD_READ_OPTIONS.size() - 1)]
				var val2: float = float(v2.value) / (100.0 if bool(k2.get("is_pct", false)) else 1.0)
				built.append(
					{
						"read": str(k2.get("read", "fight.time")),
						"op": ops[clampi(op2.selected, 0, ops.size() - 1)],
						"value": val2
					}
				)
			_custom_guard_preds = built.duplicate(true)
			var payload: Dictionary = {"guard_spec": built, "combinator": _custom_guard_combinator}
			if is_pb_target:
				payload["is_phu_bao"] = true
			else:
				payload["template_id"] = active_key
			action_requested.emit("set_talisman_guard", [payload])
	)


func _level_words(cur: Dictionary) -> String:
	if int(cur.max_level) <= 1:
		return _t("ui.char.one_level_complete_as_taught")
	var L: int = int(cur.level_eff)
	if L >= int(cur.max_level):
		return _t("ui.char.level_of_the_highest", {"p0": L, "p1": int(cur.max_level)})
	var opens: Array = Array(cur.nodes).filter(func(n): return int(n.unlock) == L + 1).map(func(n): return str(n.n))
	var links: int = Array(cur.links).filter(func(l): return int(l.unlock) == L + 1).size()
	var next: String = (
		(_t("ui.char.opens_node", {"p0": ", ".join(opens)}))
		if not opens.is_empty()
		else (_t("ui.char.opens_links", {"p0": links}) if links > 0 else _t("ui.char.more_strength"))
	)
	return _t("ui.char.level_of_next_level", {"p0": L, "p1": int(cur.max_level), "p2": next})


func _on_formation_node(n: int, look_only: bool) -> void:
	if look_only:
		return
	var f_cfg: Dictionary = view.get("formations", {}) if view.get("formations") is Dictionary else {}
	var presets: Dictionary = Dictionary(f_cfg.get("presets", {}))
	var cur: Dictionary = (
		Dictionary(Dictionary(presets.get("ambush", {})).get("current", f_cfg.get("ambush_current", {})))
		if _formation_preset_slot == "ambush"
		else Dictionary(Dictionary(presets.get("foreseen", {})).get("current", f_cfg.get("current", {})))
	)
	var is_open: bool = false
	for nd in Array(cur.get("nodes", [])):
		if nd is Dictionary and int((nd as Dictionary).get("n", 0)) == n:
			is_open = bool((nd as Dictionary).get("open", true))
			break
	if not is_open:
		return
	_sel_node = 0 if _sel_node == n else n
	_rebuild_keep("formation")
	if _sel_node > 0:
		var board: FormationBoard = find_child("Board", true, false) as FormationBoard
		if board != null:
			var nb: Button = board.node_button(_sel_node)
			if nb != null:
				focus_later(nb)


static func _effective_diagram_placed_count(cur: Dictionary, known_entry: Dictionary) -> int:
	if cur.has("placed_arts_count"):
		return maxi(0, int(cur.get("placed_arts_count", 0)))
	if known_entry.has("placed_arts_count"):
		return maxi(0, int(known_entry.get("placed_arts_count", 0)))
	var nodes_v: Variant = cur.get("nodes", null)
	if nodes_v is Array and not (nodes_v as Array).is_empty():
		var cnt: int = 0
		for raw_nd in nodes_v as Array:
			if raw_nd is Dictionary and str((raw_nd as Dictionary).get("art", "")).strip_edges() != "":
				cnt += 1
		return cnt
	var saved_pl_v: Variant = known_entry.get("saved_placement", null)
	if saved_pl_v is Array and not (saved_pl_v as Array).is_empty():
		var scnt: int = 0
		for raw_s in saved_pl_v as Array:
			if str(raw_s).strip_edges() != "":
				scnt += 1
		return scnt
	return maxi(0, int(cur.get("open_nodes", 0)))


# A collection card: the formation's shape as a small gold drawing, its name, and what it is now.
func _formation_card(k: Dictionary, look_only: bool, active_id: String = "") -> Button:
	var b := _UI.btn(
		null,
		"",
		Callable(),
		"Formation_" + (str(k.id) if str(k.id) != "" else "plain"),
		&"",
		Vector2(225, 62) if not compact else Vector2(186, 46)
	)
	if not compact:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var is_set: bool = (
		(str(k.id) == active_id)
		if active_id != ""
		else (bool(k.get("ambush_set", false)) if _formation_preset_slot == "ambush" else bool(k.set))
	)
	var can_use: bool = bool(k.can)
	_UI.ctl(b, {"toggle": true, "pressed": is_set})
	b.disabled = look_only or not can_use
	if is_set:
		_UI.apply_btn_styles(
			b,
			Illustrated.box(Color("#342215"), Color("#E3B860"), 2, 4.0, 3),
			Illustrated.box(Color("#412B1B"), Color("#F0CC7A"), 2, 4.0, 3),
			Illustrated.box(Color("#342215"), Color("#E3B860"), 2, 4.0, 3),
			Illustrated.box(Color("#2A1C12"), Color("#A58A5D"), 2, 4.0, 3),
			true,
			{},
			0,
			Illustrated.box(Color("#412B1B"), Color("#F0CC7A"), 2, 4.0, 3)
		)
	else:
		_UI.apply_btn_styles(
			b,
			Illustrated.box(Color("#22160F"), Color("#8A7355"), 1, 4.0, 3),
			Illustrated.box(Color("#322116"), Color("#C9A25A"), 1, 4.0, 3),
			Illustrated.box(Color("#342215"), Color("#E3B860"), 2, 4.0, 3),
			Illustrated.box(Color("#1A110C"), Color("#5E4D37"), 1, 4.0, 3),
			true,
			{},
			0,
			Illustrated.box(Color("#412B1B"), Color("#F0CC7A"), 2, 4.0, 3)
		)
	var row := _UI.hbox(b, 6 if compact else 8)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 5 if compact else 6
	row.offset_right = -5 if compact else -6
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var th := FormationBoard.new()
	th.thumb = true
	_UI.ctl(
		th,
		{
			"min": Vector2(34, 34) if compact else Vector2(44, 44),
			"sfv": Control.SIZE_SHRINK_CENTER,
			"mf": Control.MOUSE_FILTER_IGNORE
		}
	)
	th.dim = 1.0 if can_use else 0.45
	var kv: Dictionary = k.view
	if Array(kv.get("nodes", [])).is_empty():  # the Plain Row: a row of dots
		kv = {
			"nodes": [{"pos": [0, 0], "open": true}, {"pos": [1, 0], "open": true}, {"pos": [2, 0], "open": true}],
			"links": [],
			"figure": []
		}
	th.show_view(kv)
	row.add_child(th)
	var col := _UI.vbox(row, 0 if compact else 1, "", true)
	_UI.ctl(col, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var nm := _UI.lbl(col, str(k.name) + ("  ✓" if is_set else ""), 0, null, false, &"", "FormationName")
	var title_col: Color = Color("#FFF5D6") if is_set else (Color("#E8DFC8") if can_use else Color("#A89A82"))
	_UI.ctl(nm, {"fc": title_col, "fs": 13 if compact else 14, "sfh": Control.SIZE_EXPAND_FILL})
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sub := Label.new()
	var vv: Dictionary = k.view
	var open_n_card: int = int(vv.get("open_nodes", 0))
	var placed_n_card: int = _effective_diagram_placed_count(vv, k)
	var base_nodes_sub: String = (
		str(k.get("name_vi", ""))
		if str(k.id) == ""
		else (_t("ui.char.nodes_l", {"p0": open_n_card, "p1": int(vv.get("level_eff", 1))}))
	)
	if str(k.id) != "" and k.has("placed_arts_count") and placed_n_card > 0 and placed_n_card < open_n_card:
		sub.text = _tf(
			"ui.char.nodes_partial_fill",
			"{placed}/{open} arts · L{lv}",
			{"placed": placed_n_card, "open": open_n_card, "lv": int(vv.get("level_eff", 1))}
		)
	else:
		sub.text = base_nodes_sub
	var sub_col: Color = Color("#E3D2AE") if is_set else (Color("#C8B89A") if can_use else Color("#8E816C"))
	_UI.ctl(sub, {"fc": sub_col, "fs": 11 if compact else 12, "mf": Control.MOUSE_FILTER_IGNORE})
	col.add_child(sub)
	var card_origin: String = _resolve_diagram_origin(str(k.id), str(vv.get("origin", "")))
	var card_tip: Dictionary = {
		"title": "%s · %s" % [str(k.name), str(k.get("name_vi", ""))],
		"fact": str(k.reason) if not can_use else "",
		"summary":
		(
			str(vv.get("idea", ""))
			+ (
				("  " + _t("ui.char.taught_by", {"p0": str(vv.taught_by)}))
				if str(vv.get("taught_by", "")) != ""
				else ""
			)
		)
	}
	if card_origin != "":
		card_tip["lore"] = card_origin
	TooltipLayer.set_tip(b, card_tip)
	b.accessibility_name = (
		"%s, %s%s"
		% [
			str(k.name),
			_t("ui.char.set") if is_set else _t("ui.char.known"),
			(", " + str(k.reason)) if not can_use else ""
		]
	)
	var id: String = str(k.id)
	var slot_name: String = _formation_preset_slot
	b.pressed.connect(
		func():
			_sel_node = 0
			if slot_name == "ambush":
				action_requested.emit("set_diagram_preset", ["ambush", id, false])
			else:
				action_requested.emit("set_diagram", [id])
	)
	return b


## Resolves localized school-lineage origin stamp for a combat formation diagram via Tier-2 L10n overlay.
func _resolve_diagram_origin(diag_id: String, fallback: String = "") -> String:
	var id_clean: String = diag_id.strip_edges()
	if id_clean == "":
		return ""
	var l: Loc = _loc()
	if l != null:
		var hit: String = l.resolve_optional_data("crafting_diagrams", id_clean, "origin").strip_edges()
		if hit != "":
			return hit
	return fallback.strip_edges()


# An art card: its painted icon, name, and where it sits; with a node selected, a click places it there.
func _art_card(a: Dictionary, disabled: bool, board: FormationBoard = null) -> Button:
	var b := _UI.btn(null, "", Callable(), "Art_" + str(a.id), &"", Vector2(220 if not compact else 196, 72))
	if not compact:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var can_place: bool = not disabled and _sel_node > 0
	b.disabled = not can_place
	if can_place:
		_UI.apply_btn_styles(
			b,
			Illustrated.recess(Color("#EFE9D8"), Color("#5E4316"), 2, 4.0, 3),
			Illustrated.recess(Color("#E6D9BC"), Color("#4A3316"), 2, 4.0, 3),
			Illustrated.recess(Color("#DDD0B0"), Color("#4A3316"), 2, 4.0, 3),
			Illustrated.recess(Color("#EFE9D8"), Color("#8C724A"), 1, 4.0, 3)
		)
	else:
		_UI.apply_btn_styles(
			b,
			Illustrated.recess(Color("#EFE9D8"), Color("#8C724A"), 1, 4.0, 3),
			Illustrated.recess(Color("#E6D9BC"), Color("#7A5C38"), 1, 4.0, 3),
			Illustrated.recess(Color("#DDD0B0"), Color("#7A5C38"), 1, 4.0, 3),
			Illustrated.recess(Color("#EFE9D8"), Color("#8C724A"), 1, 4.0, 3)
		)
	var row := _UI.hbox(b, 8)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 6
	row.offset_right = -6
	row.offset_top = 4
	row.offset_bottom = -4
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := _art_icon(str(a.get("icon", "")), 48.0, null, a)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)
	var col := _UI.vbox(row, 2, "", true)
	_UI.ctl(col, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var nm := _UI.wlbl(col, str(a.name), 14, Color("#1E1812"), &"", "ArtName", true)
	nm.add_theme_constant_override("line_spacing", -2)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var where := _UI.lbl(null, "", 0, null, false, &"", "ArtWhere")
	var cur_node: int = int(a.get("node", 0))
	var base_where: String = (_t("ui.char.in_node", {"p0": cur_node})) if cur_node > 0 else _t("ui.char.plain_slot")
	if can_place:
		if cur_node == _sel_node:
			where.text = base_where + " · " + _t("ui.char.placed_here")
		elif cur_node > 0:
			where.text = base_where + " · " + _t("ui.char.click_to_move")
		else:
			where.text = base_where + " · " + _t("ui.char.click_to_place")
		where.add_theme_color_override("font_color", Color("#5E4316"))
	else:
		where.text = base_where
		where.add_theme_color_override("font_color", Color("#5A4E3E"))
	where.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	where.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_UI.ctl(where, {"fs": 12, "mf": Control.MOUSE_FILTER_IGNORE})
	col.add_child(where)
	var aid: String = str(a.id)
	var l_art: Loc = _loc()
	var pf: Dictionary = view.get("preflight", {}) if view.get("preflight") is Dictionary else {}
	var pf_extra_tip: PackedStringArray = PackedStringArray()
	if not pf.is_empty():
		var badges_row: HFlowContainer = null
		var ensure_badges := func() -> HFlowContainer:
			if badges_row == null:
				badges_row = _UI.hflow(col, 4, 2, "ArtPreflightBadges_" + aid)
				badges_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
				b.custom_minimum_size = Vector2(b.custom_minimum_size.x, maxf(b.custom_minimum_size.y, 90.0))
			return badges_row
		var stripped_ids: PackedStringArray = PackedStringArray(pf.get("stripped_art_ids", PackedStringArray()))
		if stripped_ids.has(aid):
			b.modulate = Color(1.0, 1.0, 1.0, 0.88)
			var use_cb_art: bool = colourblind or UiSymbols.is_colourblind()
			var strip_edge: Color = Color("#C96B1E") if use_cb_art else Color("#B83B3B")
			var strip_sb := Illustrated.recess(Color("#EDE2DC"), strip_edge, 1, 5.0, 3)
			_UI.apply_btn_styles(b, strip_sb, strip_sb, strip_sb)
			nm.add_theme_color_override("font_color", Color("#4A230D") if use_cb_art else Color("#4A1818"))
			_Preflight.add_strikethrough_overlay(nm)
			var reasons: Dictionary = Dictionary(pf.get("stripped_art_reasons", {}))
			var sr: Dictionary = Dictionary(reasons.get(aid, {}))
			var strip_tip: String = _Preflight.pf_text(
				l_art,
				"ui.preflight.stripped_tip",
				{"source": str(sr.get("source_name", "")), "tag": str(sr.get("only_tag", ""))}
			)
			pf_extra_tip.append(strip_tip)
			_Preflight.make_pill(
				ensure_badges.call(),
				_Preflight.pf_text(l_art, "ui.preflight.stripped_badge"),
				"error",
				"ArtStrippedBadge_" + aid,
				"strike",
				null,
				10
			)
		for raw_rl in Array(pf.get("root_locked_arts", [])):
			if raw_rl is Dictionary and str((raw_rl as Dictionary).get("art_id", "")) == aid:
				var rl: Dictionary = raw_rl as Dictionary
				var el_lbl: String = _Preflight.elem_label(l_art, str(rl.get("elem_key", rl.get("elem", ""))))
				var cur_s: String = _Preflight.format_stat_val(rl.get("current", 0.0))
				var req_s: String = _Preflight.format_stat_val(rl.get("required", 40))
				var lock_txt: String = _Preflight.pf_text(
					l_art,
					"ui.preflight.root_locked_badge",
					{"elem": el_lbl, "cur": cur_s, "req": req_s}
				)
				pf_extra_tip.append(
					_Preflight.pf_text(
						l_art,
						"ui.preflight.root_locked_tip",
						{"elem": el_lbl, "cur": cur_s, "req": req_s}
					)
				)
				_Preflight.make_pill(
					ensure_badges.call(), lock_txt, "error", "ArtRootLockBadge_" + aid, "lock", null, 10
				)
				break
		var is_coex: bool = false
		for raw_cp in Array(pf.get("coexisting_stance_pairs", [])):
			if raw_cp is Dictionary:
				var cp: Dictionary = raw_cp as Dictionary
				if str(cp.get("art_a", "")) == aid or str(cp.get("art_b", "")) == aid:
					is_coex = true
					break
		var is_clash: bool = false
		for raw_cl in Array(pf.get("stance_clashes", [])):
			if raw_cl is Dictionary:
				var cl: Dictionary = raw_cl as Dictionary
				if str(cl.get("art_a", "")) == aid or str(cl.get("art_b", "")) == aid:
					is_clash = true
					break
		if is_clash:
			_Preflight.make_pill(
				ensure_badges.call(),
				_Preflight.pf_text(l_art, "ui.preflight.clash_chip"),
				"warn",
				"ArtClashBadge_" + aid,
				"warn",
				null,
				10
			)
		elif is_coex:
			_Preflight.make_pill(
				ensure_badges.call(),
				_Preflight.pf_text(l_art, "ui.preflight.coexists_chip"),
				"ok",
				"ArtCoexistsBadge_" + aid,
				"",
				null,
				10
			)
	var art_lore: String = l_art.resolve_optional_data("combat_library", aid, "lore") if l_art != null else ""
	var art_summary: String = (
		_t("ui.char.select_a_node_on_the_board_then_click_this_a")
		if _sel_node == 0
		else _t("ui.char.place_it_in_node", {"p0": _sel_node})
	)
	if not pf_extra_tip.is_empty():
		art_summary = " ".join(pf_extra_tip) + " " + art_summary
	var art_tip := {
		"title": str(a.name),
		"fact": where.text,
		"summary": art_summary
	}
	if art_lore != "":
		art_tip["lore"] = art_lore
	_UI.ctl(
		b,
		{
			"a11y": "%s, %s" % [str(a.name), where.text],
			"tip": art_tip
		}
	)
	var slot_name: String = _formation_preset_slot
	b.pressed.connect(
		func():
			var n: int = _sel_node
			_sel_node = 0
			if slot_name == "ambush":
				action_requested.emit("place_diagram_preset_art", ["ambush", n, aid])
			else:
				action_requested.emit("place_diagram_art", [n, aid])
	)
	var placed_node: int = int(a.get("node", 0))
	if placed_node > 0 and board != null:
		var on_hover_in := func():
			if is_instance_valid(board):
				board.set_hovered_node(placed_node)
		var on_hover_out := func():
			if is_instance_valid(board) and board.active_feed_node() == placed_node:
				board.set_hovered_node(0)
		b.mouse_entered.connect(on_hover_in)
		b.focus_entered.connect(on_hover_in)
		b.mouse_exited.connect(on_hover_out)
		b.focus_exited.connect(on_hover_out)
	return b


static func _art_is_ward(art: Dictionary) -> bool:
	var kind_s: String = str(art.get("kind", "")).to_lower()
	if kind_s.contains("ward") or kind_s.contains("shield") or kind_s.contains("guard"):
		return true
	for raw_tag in Array(art.get("tags", [])):
		var ts: String = str(raw_tag).to_lower()
		if ts == "ward" or ts == "shield" or ts == "defence" or ts == "defense":
			return true
	var text_s: String = (
		"%s %s %s" % [str(art.get("name", "")), str(art.get("art_name", "")), str(art.get("words", ""))]
	).to_lower()
	return text_s.contains("ward") or text_s.contains("shield") or text_s.contains("hộ thuẫn") or text_s.contains("barrier")


static func _resolve_art_icon_path(art: Dictionary, cb: bool = false) -> String:
	var raw_icon: String = str(art.get("icon", "")).strip_edges()
	if raw_icon != "" and ResourceLoader.exists(raw_icon):
		return raw_icon
	for slug_src in [str(art.get("id", "")), str(art.get("art", "")), str(art.get("name", art.get("art_name", "")))]:
		var slug: String = slug_src.strip_edges().to_lower().replace(" ", "_").replace("-", "_")
		if slug != "":
			var p_art: String = UiSymbols.path("art:" + slug, cb)
			if p_art != "":
				return p_art
	var elem: String = str(art.get("element", art.get("elem", ""))).strip_edges().to_lower()
	if elem == "":
		for raw_tag in Array(art.get("tags", [])):
			var ts: String = str(raw_tag).strip_edges().to_lower()
			if RESIST_ELEM_SLUGS.has(ts):
				elem = str(RESIST_ELEM_SLUGS[ts])
				break
	if elem != "":
		var p_elem: String = UiSymbols.path("elem:" + elem, cb)
		if p_elem != "":
			return p_elem
	return UiSymbols.path("sym_ward" if _art_is_ward(art) else "sym_atk", cb)


static func _resolve_art_icon_tex(art: Dictionary, cb: bool = false) -> Texture2D:
	var p: String = _resolve_art_icon_path(art, cb)
	if p != "":
		var loaded: Texture2D = Illustrated.tex(p)
		if loaded != null:
			return loaded
	var fb: Texture2D = UiSymbols.tex("sym_ward" if _art_is_ward(art) else "sym_atk", cb)
	return fb if fb != null else UiSymbols.tex("status_combat", cb)


func _art_icon(path: String, px: float, tip: Variant = null, art_ctx: Dictionary = {}) -> Control:
	var frame := _UI.panel(null, Illustrated.box(Color("#120B07"), Color("#9E7F45"), 1, 2.0, 3))
	_UI.ctl(frame, {"min": Vector2(px, px), "sfv": Control.SIZE_SHRINK_CENTER})
	var t := TextureRect.new()
	var tex: Texture2D = Illustrated.tex(path) if (path != "" and ResourceLoader.exists(path)) else null
	if tex == null:
		var ctx: Dictionary = art_ctx.duplicate(false)
		if path != "" and not ctx.has("icon"):
			ctx["icon"] = path
		tex = _resolve_art_icon_tex(ctx, colourblind)
	t.texture = tex
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(t)
	if tip != null:
		TooltipLayer.set_tip(frame, tip)
	return frame


func _combat_group_label(group_id: String) -> String:
	match group_id:
		"Defence":
			return _t("ui.char.combat_group.defence")
		"Offence":
			return _t("ui.char.combat_group.offence")
		"Sustain":
			return _t("ui.char.combat_group.sustain")
		"Resistances":
			return _t("ui.char.combat_group.resistances")
	return _t_dyn(group_id)


func _combat_hint_text(k: String) -> String:
	match k:
		"ward_pts":
			return _t("ui.char.combat_hint.ward_pts")
		"ward_layer":
			return _t("ui.char.combat_hint.ward_layer")
		"block":
			return _t("ui.char.combat_hint.block")
		"body_shield":
			return _t("ui.char.combat_hint.body_shield")
		"evade":
			return _t("ui.char.combat_hint.evade")
		"soul_res":
			return _t("ui.char.combat_hint.soul_res")
		"crit":
			return _t("ui.char.combat_hint.crit")
		"crit_mult":
			return _t("ui.char.combat_hint.crit_mult")
		"hregen":
			return _t("ui.char.combat_hint.hregen")
	return _t("ui.char.combat_hint.resistance_default")


func _build_combat_numbers(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "combat", _t("ui.char.combat_numbers"), true, "badge_combat_jian")
	if compact:
		box.add_theme_constant_override(&"separation", 4)
		if box.get_parent() is PanelContainer:
			var csb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 2)
			csb.content_margin_top = 4.0
			csb.content_margin_bottom = 5.0
			(box.get_parent() as PanelContainer).add_theme_stylebox_override(&"panel", csb)
		var crule: Control = box.find_child("FiligreeRule", true, false) as Control
		if crule != null:
			crule.custom_minimum_size.y = 5.0
	var rows: Array = Array(v.get("combat", []))
	if rows.is_empty():
		line("—", box)
		return
	var by_key: Dictionary = {}
	for st in rows:
		by_key[str(st.key)] = st
	var groups: Array = COMBAT_GROUPS.duplicate(true)
	var res_keys: Array = (
		rows.filter(func(st): return str(st.key).begins_with("resist:")).map(func(st): return str(st.key))
	)
	if not res_keys.is_empty():
		groups.append(["Resistances", res_keys])
	var stat_ic_px: float = 22.0 if compact else 24.0
	var tile_h: float = 44.0 if compact else 46.0
	var tile_pad: float = 5.0 if compact else 6.0
	var pf_c: Dictionary = v.get("preflight", {}) if v.get("preflight") is Dictionary else {}
	for g in groups:
		var keys: Array = Array(g[1]).filter(func(k): return by_key.has(k))
		if keys.is_empty():
			continue
		var grp_id: String = str(g[0])
		var gh: HBoxContainer = Illustrated.brass_section_header(
			box, _combat_group_label(grp_id), _combat_group_texture(grp_id, colourblind)
		)
		gh.custom_minimum_size = Vector2(0.0, 24.0 if compact else 28.0)
		var gh_title: Label = gh.find_child("HeaderTitle", true, false) as Label
		if gh_title != null and compact:
			gh_title.add_theme_font_size_override(&"font_size", 12)
		var tile_items: Array = []
		var meta_by_name: Dictionary = {}
		for k in keys:
			var ks: String = str(k)
			var st: Dictionary = by_key[k]
			var val: float = float(st.value)
			var shown: String = ("%.0f%%" % (val * 100.0)) if ks in COMBAT_SHARES else num(val)
			if ks == "crit_mult":
				shown = "x%.2f" % val
			var label: String = _t_dyn(str(st.label)).trim_prefix(_t("ui.char.resistance"))
			var st_tex: Texture2D = _combat_stat_texture(ks, colourblind)
			var node_nm: String = "Stat_" + ks.replace(":", "_")
			var a11y_s: String = (
				("%s %.0f %%" % [label, val * 100.0]) if ks in COMBAT_SHARES else ("%s %s" % [label, shown])
			)
			tile_items.append(
				{
					"name": node_nm,
					"label": label,
					"value": shown,
					"icon": st_tex,
					"a11y": a11y_s,
					"tip":
					{
						"title": _t_dyn(str(st.label)),
						"fact": shown,
						"summary":
						_combat_hint_text(ks) + " " + _t("ui.char.from_the_fighter_the_game_compiles_for_your")
					},
				}
			)
			meta_by_name[node_nm] = {"key": ks, "val": val, "shown": shown, "full_label": _t_dyn(str(st.label))}
		var target_cols: int = 3 if compact else 4
		var grid: GridContainer = Illustrated.responsive_stat_grid(
			box, tile_items, 540.0 if compact else 720.0, 140.0, target_cols
		)
		grid.columns = target_cols
		grid.name = "CombatGroup_" + grp_id.replace(" ", "_")
		for child in grid.get_children():
			if not (child is PanelContainer):
				continue
			var tl: PanelContainer = child as PanelContainer
			var info: Dictionary = Dictionary(meta_by_name.get(tl.name, {}))
			var ks: String = str(info.get("key", ""))
			var val_f: float = float(info.get("val", 0.0))
			var shown_s: String = str(info.get("shown", ""))
			var full_lbl: String = str(info.get("full_label", ""))
			var st_lbl: Label = tl.find_child("StatLabel", true, false) as Label
			if st_lbl != null:
				st_lbl.name = "TileLabel"
			var st_val: Label = tl.find_child("StatValue", true, false) as Label
			if st_val != null:
				st_val.name = "TileValue"
				st_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			var st_ic: TextureRect = tl.find_child("StatIcon", true, false) as TextureRect
			if st_ic != null:
				st_ic.name = "TileIcon"
				st_ic.custom_minimum_size = Vector2(stat_ic_px, stat_ic_px)
			_polish_xuan_tile(tl, tile_h, tile_pad)
			tl.custom_minimum_size = Vector2(115.0, tile_h)
			if st_val != null and st_val.get_parent() is VBoxContainer and (
				ks in COMBAT_SHARES or ks == "soul_res" or ks.begins_with("resist:")
			):
				var share_v: float = clampf(val_f if ks in COMBAT_SHARES else (val_f / 100.0), 0.0, 1.0)
				var gauge_col: Color = (
					RosewoodTheme.semantic_good_paper(colourblind)
					if share_v > 0.0
					else Illustrated.BRASS_DIM
				)
				var micro_pb: ProgressBar = Illustrated.gauge(share_v, gauge_col, 3.0)
				micro_pb.name = "CombatStatGauge"
				micro_pb.mouse_filter = Control.MOUSE_FILTER_IGNORE
				st_val.get_parent().add_child(micro_pb)
			if not pf_c.is_empty() and ks != "":
				var ov_c: Dictionary = _Preflight.override_for_combat_key(pf_c, ks)
				if not ov_c.is_empty():
					_Preflight.apply_stat_tile_override(tl, ov_c, shown_s, full_lbl, _loc())


func _build_sustain_telemetry(v: Dictionary, parent: Control) -> void:
	var sustain: Dictionary = {}
	if v.get("sustain_telemetry", null) is Dictionary and not (v["sustain_telemetry"] as Dictionary).is_empty():
		sustain = Dictionary(v["sustain_telemetry"])
	elif sustain_reader.is_valid():
		var raw_s: Variant = sustain_reader.call()
		if raw_s is Dictionary:
			sustain = raw_s as Dictionary
	var has_sustain: bool = not sustain.is_empty() and bool(sustain.get("ok", true))
	var is_player_sheet: bool = bool(v.get("is_player", true))
	var show_bench: bool = is_player_sheet and (benchmark_reader.is_valid() or has_sustain or not _benchmark_result.is_empty())
	var show_spar: bool = is_player_sheet
	if not has_sustain and not show_bench and not show_spar:
		return
	var sec_box: VBoxContainer
	if has_sustain or show_bench:
		sec_box = section_in(
			parent,
			"sustain",
			_tf("ui.char.sustain_telemetry_title", "Combat Sustain & Cap Telemetry"),
			true,
			"sym_qi"
		)
		sec_box.name = "SustainTelemetrySection"
	else:
		sec_box = _UI.panel_vbox(
			parent,
			Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 8.0, 3),
			6,
			"SampleSparPanel"
		)
	if has_sustain:
		var q_reg: float = float(sustain.get("qi_regen_per_s", 0.0))
		var q_burn: float = float(sustain.get("qi_burn_per_s", 0.0))
		var q_net: float = float(sustain.get("net_qi_per_s", q_reg - q_burn))
		var dry_s: float = float(sustain.get("dry_at_s", sustain.get("est_oom_s", -1.0)))
		var is_sust: bool = bool(sustain.get("sustainable", dry_s < 0.0))
		var no_reg: bool = bool(sustain.get("no_regen", false))

		# 1. Qi Sustain Strip (Regen/s vs Burn/s, Sustainable / Dry-at badge)
		var q_row := _UI.hflow(sec_box, 8, 4, "SustainQiRow")
		q_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sust_tone: String = "ok" if is_sust else "warn"
		var sust_txt: String = (
			_tf("ui.char.sustain_sustainable", "Sustainable Qi")
			if is_sust
			else _tf("ui.char.sustain_dry_at", "Dry at ~{sec}s", {"sec": "%.1f" % dry_s})
		)
		_Preflight.make_pill(
			q_row,
			sust_txt,
			sust_tone,
			"SustainStatusBadge",
			"sym_check_ok" if is_sust else "status_warn",
			null,
			12
		)
		_Preflight.make_pill(
			q_row,
			_tf(
				"ui.char.sustain_qi_rates",
				"Qi Regen {regen}/s vs Burn {burn}/s (Net {net}/s)",
				{
					"regen": "%.2f" % q_reg,
					"burn": "%.2f" % q_burn,
					"net": "%+.2f" % q_net,
				}
			),
			"neutral",
			"SustainQiRatesBadge",
			"sym_qi",
			null,
			12
		)
		if no_reg:
			_Preflight.make_pill(
				q_row,
				_tf("ui.char.sustain_no_regen", "Passive Qi Regen Disabled"),
				"error",
				"SustainNoRegenBadge",
				"status_warn",
				null,
				11
			)

		# 2. Combat Caps & Speed (art_speed, signed cost_red_eff, evade, crit, pierce, reserved)
		var caps: Dictionary = Dictionary(sustain.get("caps", {}))
		var cap_flow := _UI.hflow(sec_box, 6, 4, "SustainCapsGrid")
		cap_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var spd_pct: float = float(sustain.get("art_speed_eff_pct", 0.0))
		_Preflight.make_pill(
			cap_flow,
			_tf("ui.char.sustain_art_speed", "Art Speed {val}%", {"val": "%+.1f" % spd_pct}),
			"neutral",
			"SustainArtSpeedBadge",
			"sym_speed",
			null,
			11
		)
		var cr_d: Dictionary = Dictionary(caps.get("cost_red", {}))
		var cr_val: float = float(cr_d.get("value_pct", float(sustain.get("cost_red_eff", 0.0)) * 100.0))
		var cr_cap: float = float(cr_d.get("cap_pct", 50.0))
		var cr_capped: bool = bool(cr_d.get("capped", false))
		var cr_tone: String = "error" if cr_val < -0.05 else ("warn" if cr_capped else "neutral")
		var cr_txt: String = _tf(
			"ui.char.sustain_cap_signed",
			"Cost Red {val}% / {cap}%",
			{"val": "%+.1f" % cr_val, "cap": "%.0f" % cr_cap}
		)
		if cr_capped:
			cr_txt += " [" + _tf("ui.char.sustain_capped_tag", "CAP") + "]"
		_Preflight.make_pill(cap_flow, cr_txt, cr_tone, "SustainCostRedBadge", "sym_qi", null, 11)
		for cspec in [
			["evade", _tf("ui.char.sustain_cap_evade", "Evade"), "sym_dodge"],
			["crit", _tf("ui.char.sustain_cap_crit", "Crit"), "sym_crit"],
			["pierce", _tf("ui.char.sustain_cap_pierce", "Pierce"), "sym_penetration"],
			["reserved", _tf("ui.char.sustain_cap_reserved", "Reserved"), "sym_ward"],
		]:
			var ck: String = str(cspec[0])
			if not caps.has(ck) or not (caps[ck] is Dictionary):
				continue
			var cd: Dictionary = caps[ck] as Dictionary
			var cv: float = float(cd.get("value_pct", 0.0))
			var cm: float = float(cd.get("cap_pct", 100.0))
			var is_c: bool = bool(cd.get("capped", false))
			var ctxt: String = "%s %.1f%% / %.0f%%" % [str(cspec[1]), cv, cm]
			if is_c:
				ctxt += " [" + _tf("ui.char.sustain_capped_tag", "CAP") + "]"
			_Preflight.make_pill(
				cap_flow,
				ctxt,
				"warn" if is_c else "neutral",
				"SustainCap_" + ck,
				str(cspec[2]),
				null,
				11
			)

		# 3. Damage Layers L1..L5 Caps
		var layers_arr: Array = Array(sustain.get("layers", []))
		if not layers_arr.is_empty():
			var l_flow := _UI.hflow(sec_box, 6, 4, "SustainLayersRow")
			l_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for raw_l in layers_arr:
				if not (raw_l is Dictionary):
					continue
				var ld: Dictionary = raw_l as Dictionary
				var lk: String = str(ld.get("layer", ""))
				var lv: float = float(ld.get("value", 0.0))
				var lcap: float = float(ld.get("cap", 100.0))
				var is_lcap: bool = bool(ld.get("capped", false))
				var past_soft: bool = bool(ld.get("past_soft_cap", false))
				var ltxt: String = "%s: %.1f / %.0f" % [lk, lv, lcap]
				if is_lcap:
					ltxt += " [" + _tf("ui.char.sustain_capped_tag", "CAP") + "]"
				elif past_soft:
					ltxt += " [" + _tf("ui.char.sustain_soft_cap_tag", "SOFT") + "]"
				_Preflight.make_pill(
					l_flow,
					ltxt,
					"warn" if (is_lcap or past_soft) else "neutral",
					"SustainLayer_" + lk,
					"sym_atk",
					null,
					11
				)

	# 4. On-Demand Benchmark (24 Fights) + 1-Click Watch Sample Spar & Zero-Consume Prep Sandbox
	if show_bench or show_spar:
		var bench_row := _UI.hflow(sec_box, 8, 6, "CharBenchmarkRow")
		bench_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if show_bench:
			var bench_btn := _UI.btn(
				bench_row,
				(
					_tf("ui.dao_do.benchmark_running", "Running benchmark...")
					if _benchmark_busy
					else _tf("ui.char.benchmark_btn", "Benchmark (24 Fights)")
				),
				run_benchmark.bind(24),
				"CharBenchmarkBtn",
				&"",
				Vector2(0, 32),
				{
					"title": _tf("ui.dao_do.benchmark_title", "Arena Benchmark (24 Fights)"),
					"summary": _tf(
						"ui.dao_do.benchmark_tip",
						"Simulates 24 pure-arena fights each against Typical and Top-End realm references (excludes consumables)."
					),
				},
				locked or _benchmark_busy
			)
			_style_combat_button(bench_btn, 32.0, false, 12)
			_set_btn_icon(bench_btn, "badge_combat_jian", 15, colourblind)
		if show_spar:
			var est_burn_lt: int = _estimate_sample_spar_lt_burn(v, sustain)
			var typ_btn := _UI.btn(
				bench_row,
				_tf("ui.char.watch_sample_spar_typical", "Watch Sample Spar (Typical)"),
				func():
					action_requested.emit(
						"watch_sample_spar",
						["typical", {"include_consumables": _sample_spar_include_consumables}]
					),
				"WatchSampleSparTypicalBtn",
				&"",
				Vector2(0, 32),
				{
					"title": _tf("ui.char.watch_sample_spar_typical", "Watch Sample Spar (Typical)"),
					"summary": _tf(
						"ui.char.watch_sample_spar_tip",
						"Watches a practice replay against a realm benchmark opponent without spending items or changing state. Mode: {mode}.",
						{
							"mode": (
								_tf("ui.char.spar_mode_prep", "With Belt & Talismans (0 consumed)")
								if _sample_spar_include_consumables
								else _tf("ui.char.spar_mode_arena", "Pure-duel (0 consumables)")
							)
						}
					),
				},
				locked
			)
			_style_combat_button(typ_btn, 32.0, false, 12)
			_set_btn_icon(typ_btn, "status_combat", 15, colourblind)
			var top_btn := _UI.btn(
				bench_row,
				_tf("ui.char.watch_sample_spar_top_end", "Watch Sample Spar (Top-End)"),
				func():
					action_requested.emit(
						"watch_sample_spar",
						["top_end", {"include_consumables": _sample_spar_include_consumables}]
					),
				"WatchSampleSparTopEndBtn",
				&"",
				Vector2(0, 32),
				{
					"title": _tf("ui.char.watch_sample_spar_top_end", "Watch Sample Spar (Top-End)"),
					"summary": _tf(
						"ui.char.watch_sample_spar_tip",
						"Watches a practice replay against a realm benchmark opponent without spending items or changing state. Mode: {mode}.",
						{
							"mode": (
								_tf("ui.char.spar_mode_prep", "With Belt & Talismans (0 consumed)")
								if _sample_spar_include_consumables
								else _tf("ui.char.spar_mode_arena", "Pure-duel (0 consumables)")
							)
						}
					),
				},
				locked
			)
			_style_combat_button(top_btn, 32.0, false, 12)
			_set_btn_icon(top_btn, "badge_star_dao", 15, colourblind)
			var sb_row := _UI.hbox(sec_box, 8, "SampleSparSandboxRow", true)
			var sb_toggle := CheckButton.new()
			sb_toggle.name = "SampleSparSandboxToggle"
			sb_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sb_toggle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			sb_toggle.button_pressed = _sample_spar_include_consumables
			sb_toggle.disabled = locked
			sb_toggle.text = (
				_tf(
					"ui.char.spar_sandbox_with_prep",
					"Practice Prep Mode: With Belt & Talismans (est. ~{lt} Spirit Stones burn, 0 consumed)",
					{"lt": HudReadouts.stones_text(float(est_burn_lt))}
				)
				if _sample_spar_include_consumables
				else _tf(
					"ui.char.spar_sandbox_pure_arena",
					"Sample Spar Mode: Pure-duel (excludes Belt & Talismans; toggle ON for Practice Prep)"
				)
			)
			sb_toggle.add_theme_color_override("font_color", Illustrated.INK)
			sb_toggle.add_theme_color_override("font_pressed_color", Illustrated.INK)
			sb_toggle.add_theme_color_override("font_hover_color", Illustrated.GILT)
			sb_toggle.add_theme_color_override("font_hover_pressed_color", Illustrated.GILT)
			TooltipLayer.set_tip(
				sb_toggle,
				{
					"title": _tf("ui.char.spar_sandbox_tip_title", "Practice Prep Mode"),
					"fact": (
						_tf("ui.char.spar_projected_burn_fact", "Projected real-fight burn: ~{lt} Spirit Stones", {"lt": HudReadouts.stones_text(float(est_burn_lt))})
						if _sample_spar_include_consumables
						else _tf("ui.char.spar_mode_arena", "Pure-duel (0 consumables)")
					),
					"summary": _tf(
						"ui.char.spar_sandbox_tip_body",
						"Pure-duel matches Power Rankings with 0 consumables. Turn ON to test your Combat Belt, Formation fuel, and slotted Talismans in a sample spar without consuming any items."
					),
				}
			)
			sb_toggle.toggled.connect(
				func(on: bool):
					_sample_spar_include_consumables = on
					_rebuild_keep("combat")
			)
			sb_row.add_child(sb_toggle)
		if show_bench and not _benchmark_result.is_empty():
			var bres: Dictionary = _benchmark_result
			var bcard := _UI.panel(
				sec_box,
				Illustrated.box(Color("#23160F"), Illustrated.BRASS, 1, 7.0, 3),
				"CharBenchmarkResult",
				true
			)
			var bcol := _UI.vbox(bcard, 3, "CharBenchmarkResultCol", true)
			if not bool(bres.get("ok", false)):
				_UI.wlbl(
					bcol,
					_tf("ui.dao_do.benchmark_unavailable", "Benchmark unavailable for the current build."),
					12,
					Color("#FFE4B5")
				)
			else:
				for bspec in [
					["typical", _tf("ui.dao_do.benchmark_typical", "Typical Realm Foe")],
					["top_end", _tf("ui.dao_do.benchmark_top_end", "Top-End Realm Foe")],
				]:
					var bk: String = str(bspec[0])
					var blbl: String = str(bspec[1])
					var bd: Dictionary = Dictionary(bres.get(bk, {}))
					_UI.wlbl(
						bcol,
						"%s: " % blbl
						+ _tf(
							"ui.dao_do.benchmark_bucket_stats",
							"Win {win}% · Draw {draw}% · Score {score}% ± {ci}% (95% Wilson CI)",
							{
								"win": "%.1f" % float(bd.get("win_pct", 0.0)),
								"draw": "%.1f" % float(bd.get("draw_pct", 0.0)),
								"score": "%.1f" % float(bd.get("score_pct", 0.0)),
								"ci": "%.1f" % float(bd.get("ci_half", 0.0)),
							}
						),
						12,
						Color("#F4E5C0"),
						&"",
						"CharBenchLine_" + bk,
						true
					)
			_UI.wlbl(
				bcol,
				_tf(
					"ui.dao_do.benchmark_pure_arena_note",
					"Pure-arena benchmark (exclude_consumables: consumables & talismans excluded; matches Power Rankings)."
				),
				11,
				Color("#D4C5A6"),
				&"",
				"CharBenchNote",
				true
			)


static func _estimate_sample_spar_lt_burn(v: Dictionary, sustain: Dictionary) -> int:
	if sustain.has("projected_consumable_lt_burn"):
		return maxi(0, int(sustain.get("projected_consumable_lt_burn", 0)))
	if v.has("projected_consumable_lt_burn"):
		return maxi(0, int(v.get("projected_consumable_lt_burn", 0)))
	var total: int = 0
	var f: Dictionary = (
		v.get("formations", {})
		if v.get("formations", null) is Dictionary
		else (v.get("formation", {}) if v.get("formation", null) is Dictionary else {})
	)
	if bool(f.get("lay", true)) and int(f.get("fuel", 0)) > 0:
		total += int(f.get("fuel", 0))
	var pouch: Dictionary = v.get("talisman_pouch", {}) if v.get("talisman_pouch") is Dictionary else {}
	for raw_sc in Array(pouch.get("slotted_combat", [])):
		if raw_sc is Dictionary:
			var sc: Dictionary = raw_sc as Dictionary
			var cap_n: int = maxi(1, int(sc.get("per_fight_cap", 1)))
			var unit_lt: int = maxi(0, int(sc.get("unit_lt", sc.get("value", 0))))
			total += unit_lt * cap_n
	return total


func _build_cong_phap(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "cong_phap", _t("ui.char.cong_phap"), true, "sym_scroll")
	var speed_raw: String = _t("ui.char.speed_factor") + " " + str(v.get("speed_label", ""))
	var speed_ic: String = UiSymbols.bb("cult", UiSymbols.icon_px(14), colourblind)
	var speed_bb: String = (
		("%s " % speed_ic if speed_ic != "" else "") + UiSymbols.auto_decorate_line(speed_raw, 14, true, colourblind)
	)
	var speed_r: RichTextLabel = _UI.rtxt(box, speed_bb, 14, Illustrated.INK, true, "", true, speed_raw)
	speed_r.theme_type_variation = &"PaperRichText"
	var slot_names := {"main": _t("ui.char.main"), "second": _t("ui.char.second_main"), "aux": _t("ui.char.art")}
	var slot_list: Array = Array(v.get("slots", []))
	var cards: Container = Illustrated.grid(box, 2, 6) if compact else HBoxContainer.new()
	if not compact:
		cards.add_theme_constant_override("separation", 8)
		box.add_child(cards)
	var chooser_for: Array = []
	for s in slot_list:
		var slot_id: String = str(s.slot)
		var idx: int = int(s.index)
		var is_active_slot: bool = (
			_chooser_slot.get("slot", "") == slot_id and int(_chooser_slot.get("index", -1)) == idx
		)
		var label: String = str(slot_names.get(slot_id, slot_id)) + ((" %d" % (idx + 1)) if slot_id == "aux" else "")
		var t: Dictionary = s.get("tech", {})
		var col := _UI.vbox(cards, -1, "", true)
		var sub: String = ""
		if not t.is_empty():
			sub = "L%d/%d" % [int(t.get("layer", 0)), int(t.get("layers", 0))]
		var cd: PanelContainer = Illustrated.card(
			_tech_icon(t), label, str(t.get("name", "")) if not t.is_empty() else _t("ui.char.empty"), sub
		)
		cd.name = "SlotCard_%s_%d" % [slot_id, idx]
		cd.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if is_active_slot:
			cd.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#EFE2BE"), Illustrated.BRASS, 2, 6.0, 2))
		var l_cp: Loc = _loc()
		var t_lore: String = (
			l_cp.resolve_optional_data("items_cong_phap", str(t.get("id", "")), "lore")
			if (l_cp != null and not t.is_empty())
			else ""
		)
		var slot_tip := {
			"title": str(t.get("name", label)),
			"summary": _tech_text(t) if not t.is_empty() else _t("ui.char.an_empty_slot")
		}
		if t_lore != "":
			slot_tip["lore"] = t_lore
		TooltipLayer.set_tip(cd, slot_tip)
		col.add_child(cd)
		var change := _UI.btn(null, "", Callable(), "Change_%s_%d" % [slot_id, idx], &"", Vector2.ZERO, null, locked)
		change.text = _t("ui.char.change")
		change.accessibility_name = (
			_t("ui.char.change_2", {"p0": label.to_lower()})
			+ ((": " + _t("ui.window.locked_event_waits")) if locked else "")
		)
		if is_active_slot and not locked:
			var act_sb := Illustrated.box(Color("#422819"), Illustrated.BRASS, 2, 5.0, 3)
			var act_hov := Illustrated.box(Color("#4C2F1E"), Color("#E6C882"), 2, 5.0, 3)
			_UI.apply_btn_styles(
				change, act_sb, act_hov, act_sb, null, false, {"c": Color("#FFF5D6"), "h": Color("#FFF5D6")}
			)
		var change_tip: Variant = (
			{"title": _t("ui.char.change"), "summary": _t("ui.window.locked_event_waits")} if locked else null
		)
		if change_tip != null:
			TooltipLayer.set_tip(change, change_tip)
		change.pressed.connect(_open_chooser.bind(slot_id, idx))
		if locked:
			change.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var ch_row := _UI.hbox(col, 6, "LockedActionRow")
			ch_row.add_child(change)
			var badge: PanelContainer = lock_badge(change_tip)
			ch_row.add_child(badge)
			change.set_meta(&"lock_badge", badge)
		else:
			col.add_child(change)
		if is_active_slot:
			chooser_for = [slot_id, idx, t]
	if not chooser_for.is_empty():
		_build_chooser(v, chooser_for[0], chooser_for[1], chooser_for[2], box)
	var spare: Array = Array(v.get("known", [])).filter(func(k): return not bool(k.get("slotted", false)))
	if spare.is_empty():
		row(_t("ui.char.not_slotted"), _t("ui.fight.none"), null, box)
	for k in spare:
		var r: HBoxContainer = row(
			_t("ui.char.known_2"),
			(
				_tech_text(k)
				+ ("" if bool(k.get("usable", true)) else "  — " + _t("ui.char.unusable_your_root_lacks_what_it_names"))
			),
			null,
			box
		)
		var icon_path: String = str(k.get("icon", ""))
		var tex: Texture2D = _load_icon_tex(icon_path)
		if tex != null:
			_prepend_row_icon(r, tex, "KnownTechIcon", 24.0)
		var l_sp: Loc = _loc()
		var sp_lore: String = (
			l_sp.resolve_optional_data("items_cong_phap", str(k.get("id", "")), "lore") if l_sp != null else ""
		)
		if sp_lore != "":
			TooltipLayer.set_tip(r, {"title": str(k.get("name", "")), "summary": _tech_text(k), "lore": sp_lore})


# A technique card's icon: its own painted icon when one exists (assets/icons/techniques/tech_<id>.png), else its first
# element's (ui_windows.json illustrated element_icons); null for an empty slot.
func _tech_icon(t: Dictionary) -> Texture2D:
	if t.is_empty():
		return null
	var own: Texture2D = Illustrated.tex(str(t.get("icon", "")))  # GameQuery.tech_icon: its own, else its type's
	if own != null:
		return own
	var els: Array = Array(t.get("elements", []))
	var icons: Dictionary = style.get("element_icons", {})
	return Illustrated.tex(_icon_path(str(icons.get(str(els[0]).to_lower(), "")))) if not els.is_empty() else null


func _tech_text(t: Dictionary) -> String:
	var parts: Array = ["%s  L%d/%d" % [str(t.get("name", "")), int(t.get("layer", 0)), int(t.get("layers", 0))]]
	if float(t.get("next_cost", -1.0)) > 0.0:
		parts.append(
			(
				_t("ui.char.mastery", {"p0": num(float(t.get("mastery", 0.0))), "p1": num(float(t.next_cost))})
				+ (" " + _t("ui.char.gated_a_higher_realm") if bool(t.get("gated", false)) else "")
			)
		)
	elif int(t.get("layers", 0)) > 0:
		parts.append(_t("ui.char.great_completion"))
	return " · ".join(parts)


func _open_chooser(slot: String, index: int) -> void:
	if locked:
		return
	_chooser_slot = {"slot": slot, "index": index}
	_rebuild_keep("cong_phap")


## The inline chooser (pattern): the known techniques that fit the slot, then Empty; picking one requests set_slot.
func _build_chooser(v: Dictionary, slot: String, index: int, current: Dictionary, parent: Control) -> void:
	var box := _UI.vbox(parent, -1, "Chooser")
	var first: Button = null
	for k in Array(v.get("known", [])):
		var fits: bool = (str(k.get("kind", "")) == "main") == (slot != "aux")
		if not fits:
			continue
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var why: String = ""
		if not bool(k.get("usable", true)):
			why = _t("ui.char.unusable_your_root_lacks_what_it_names")
		elif bool(k.get("slotted", false)) and str(k.key) != str(current.get("key", "")):
			why = _t("ui.char.already_in_a_slot")
		elif str(k.key) == str(current.get("key", "")):
			why = _t("ui.char.in_this_slot_now")
		b.text = "    " + str(k.name) + (("  — " + why) if why != "" else "")
		b.disabled = why != ""
		var l_ch: Loc = _loc()
		var ch_lore: String = (
			l_ch.resolve_optional_data("items_cong_phap", str(k.get("id", "")), "lore") if l_ch != null else ""
		)
		if ch_lore != "":
			TooltipLayer.set_tip(b, {"title": str(k.get("name", "")), "summary": _tech_text(k), "lore": ch_lore})
		var key: String = str(k.key)
		b.pressed.connect(func(): _pick(slot, index, key))
		box.add_child(b)
		if first == null and not b.disabled:
			first = b
	if box.get_child_count() == 0:
		line("    " + _t("ui.char.no_technique_you_know_fits_this_slot"), box)
	var empty := _UI.btn(
		box,
		"    " + _t("ui.char.empty_the_slot"),
		func(): _pick(slot, index, ""),
		"",
		&"",
		Vector2.ZERO,
		null,
		current.is_empty()
	)
	empty.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var cancel := _UI.btn(box, "    " + _t("ui.char.cancel_esc"), func(): cancel_inline())
	focus_later(first if first != null else cancel)


func _pick(slot: String, index: int, key: String) -> void:
	_chooser_slot = {}
	action_requested.emit("set_slot", [slot, index, key, false])


func _build_dao_do(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "dao_do", _t("ui.dao_do.ao_o"), true, "win_dao_do")
	var d: Dictionary = v.get("dao_do", {})
	var unspent_pts: int = int(d.get("unspent", 0))
	var good_col: Color = RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else RosewoodTheme.SEMANTIC_GOOD_PAPER
	_icon_row(_t("ui.char.dao_marks_open"), "%d" % int(d.get("open", 0)), "sym_dao_mark", null, box)
	_icon_row(
		_t("ui.char.points_unspent"),
		"%d" % unspent_pts,
		"status_star",
		null,
		box,
		good_col if unspent_pts > 0 else null
	)
	var pf_d: Dictionary = v.get("preflight", {}) if v.get("preflight") is Dictionary else {}
	if not pf_d.is_empty():
		var nm_map: Dictionary = Dictionary(pf_d.get("notable_matches", {}))
		var ph_d: Dictionary = Dictionary(pf_d.get("phantom_companions", {}))
		if not nm_map.is_empty() or bool(ph_d.get("detected", false)):
			var dd_pills := _UI.hflow(box, 6, 4, "DaoDoPreflightPills")
			dd_pills.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var nkeys: Array = nm_map.keys()
			nkeys.sort()
			for nk in nkeys:
				var nm: Dictionary = nm_map[nk] as Dictionary
				_Preflight.make_match_pill(
					dd_pills,
					int(nm.get("matched_art_count", 0)),
					_loc(),
					"DaoDoNotablePill_" + str(nk).replace(":", "_"),
					str(nm.get("source_name", nk))
				)
			if bool(ph_d.get("detected", false)):
				_Preflight.make_pill(
					dd_pills,
					"✗ " + _Preflight.pf_text(_loc(), "ui.preflight.no_bonded_beast"),
					"error",
					"DaoDoNoBeastPill",
					"",
					null,
					11
				)
	var dd_btn := _UI.btn(box, _t("ui.char.open_ao_o"), func(): open_requested.emit("dao_do", "", ""))
	_set_btn_icon(dd_btn, "win_dao_do", 15, colourblind)


func _gear_slot_label(slot_raw: String) -> String:
	match slot_raw:
		"weapon":
			return _t("ui.item_card.slot.weapon")
		"armour":
			return _t("ui.item_card.slot.armour")
		"ring":
			return _t("ui.item_card.slot.ring")
		"necklace":
			return _t("ui.item_card.slot.necklace")
		"extra":
			return _t("ui.item_card.slot.extra")
		"unslotted":
			return _t("ui.item_card.slot.unslotted")
	return _t_dyn(slot_raw).capitalize() if slot_raw != "" else _t("ui.char.piece")


func _craft_label(cid: String) -> String:
	match cid:
		"dan_dao":
			return _t("ui.char.craft.dan_dao")
		"khi_dao":
			return _t("ui.char.craft.khi_dao")
		"phu_dao":
			return _t("ui.char.craft.phu_dao")
		"tran_dao":
			return _t("ui.char.craft.tran_dao")
		"linh_thuc":
			return _t("ui.char.craft.linh_thuc")
	return _t_dyn(cid).capitalize()


func _build_gear(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "gear", _t("ui.char.gear"), true, "win_inventory")
	var gear: Array = Array(v.get("gear", []))
	var occupied_counts: Dictionary = {}
	for g in gear:
		var g_slot_k: String = str(g.get("slot", "")).strip_edges().to_lower()
		occupied_counts[g_slot_k] = int(occupied_counts.get(g_slot_k, 0)) + 1
		var g_card: Variant = g.get("card")
		var tip: Dictionary = (
			{"id": str(g.get("id", g.name)), "title": str(g.name), "item_card": g_card}
			if (g_card is Dictionary and not (g_card as Dictionary).is_empty())
			else {"title": str(g.name), "summary": str(g.get("text", ""))}
		)
		var slot_lbl_txt: String = _gear_slot_label(str(g.slot))
		var r := HBoxContainer.new()
		r.add_theme_constant_override(&"separation", 8)
		r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_UI.ctl(
			r,
			{
				"tip": tip,
				"mf": Control.MOUSE_FILTER_STOP,
				"fm": Control.FOCUS_ALL,
				"a11y": "%s %s" % [slot_lbl_txt, str(g.name)]
			}
		)
		box.add_child(r)
		var slot_lbl := _UI.lbl(
			r, slot_lbl_txt, 12 if compact else 13, Color(Illustrated.INK, 0.74), false, &"RowLabel", "GearSlotLabel"
		)
		_UI.ctl(
			slot_lbl,
			{
				"min": Vector2(64 if compact else 76, 0),
				"sfv": Control.SIZE_SHRINK_CENTER,
				"overrun": TextServer.OVERRUN_TRIM_ELLIPSIS,
				"mf": Control.MOUSE_FILTER_IGNORE
			}
		)
		var icon_path: String = str(g.get("icon", ""))
		var tex: Texture2D = _load_icon_tex(icon_path)
		if tex != null:
			_prepend_row_icon(r, tex, "GearIcon", 24.0)
		var center_col := _UI.vbox(r, 2, "GearInfoCol", true)
		_UI.ctl(
			center_col,
			{
				"min": Vector2(0.0 if compact else 180.0, 0.0),
				"sfh": Control.SIZE_EXPAND_FILL,
				"sfv": Control.SIZE_SHRINK_CENTER,
				"mf": Control.MOUSE_FILTER_IGNORE
			}
		)
		var g_rarity: int = int(g.get("rarity", 0))
		var name_col: Variant = null
		if g_rarity > 0:
			var st: Dictionary = LinkStyle.style_of("item", str(g_rarity), "paper")
			if st.colour is Color:
				name_col = st.colour
		var name_lbl := _UI.wlbl(center_col, str(g.name), 0, name_col, &"", "GearItemName", true)
		_UI.ctl(
			name_lbl,
			{
				"min": Vector2(0.0 if compact else 180.0, 0.0),
				"sfh": Control.SIZE_EXPAND_FILL,
				"mf": Control.MOUSE_FILTER_IGNORE
			}
		)
		var g_is_natal: bool = bool(g.get("is_natal", false))
		if not g_is_natal:
			var nat_d: Dictionary = Dictionary(v.get("natal", {}))
			if (
				str(nat_d.get("natal_item_id", "")) != ""
				and str(nat_d.get("natal_item_id", "")) == str(g.get("id", ""))
			):
				g_is_natal = true
		var pf_g: Dictionary = v.get("preflight", {}) if v.get("preflight") is Dictionary else {}
		var im_hit: Dictionary = {}
		var gid_key: String = str(g.get("id", ""))
		var gname_key: String = str(g.get("name", ""))
		if not pf_g.is_empty():
			var im_map: Dictionary = Dictionary(pf_g.get("item_matches", {}))
			if gid_key != "" and im_map.has(gid_key):
				im_hit = im_map[gid_key] as Dictionary
			elif gname_key != "" and im_map.has(gname_key):
				im_hit = im_map[gname_key] as Dictionary
		if g_is_natal or not im_hit.is_empty():
			var badge_row := _UI.hflow(center_col, 6, 3, "GearBadgesRow")
			badge_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			badge_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			if g_is_natal:
				var nat_d2: Dictionary = Dictionary(v.get("natal", {}))
				var npaused: bool = bool(g.get("natal_paused", nat_d2.get("natal_paused", false)))
				var nseasons: int = int(g.get("natal_seasons", nat_d2.get("natal_seasons", 0)))
				var npct: float = float(g.get("natal_bonus_pct", nat_d2.get("natal_bonus_pct", 0.0)))
				var nbadge := _UI.panel(badge_row, null, "GearNatalBadge_" + gid_key)
				nbadge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				var nsb := _UI.sb(
					Color(0.043, 0.051, 0.063, 0.90), Color("#DB686A") if npaused else Illustrated.BRASS, 1, 3, 5.0, 1.0
				)
				nbadge.add_theme_stylebox_override(&"panel", nsb)
				var nb_row := _UI.hbox(nbadge, 3)
				_add_sym_icon(nb_row, "status_warn" if npaused else "status_star", 13, colourblind)
				_UI.lbl(
					nb_row,
					_t("ui.item_card.natal_paused") if npaused else _t("ui.char.natal_active_pct", {"pct": "%.1f" % npct}),
					11,
					Color("#F4F1E8")
				)
				nbadge.focus_mode = Control.FOCUS_ALL
				var n_tenure: String = _RefiningWindow.format_natal_tenure(nseasons, _loc())
				var n_state_s: String = _t("ui.char.natal_state_paused") if npaused else _t("ui.char.natal_state_active")
				_UI.ctl(
					nbadge,
					{
						"a11y":
						_t(
							"ui.char.natal_a11y",
							{"name": str(g.name), "state": n_state_s, "tenure": n_tenure, "pct": "%.1f" % npct}
						),
						"tip":
						{
							"title": _t("ui.char.natal_title"),
							"fact":
							(
								_t("ui.char.natal_state_paused")
								if npaused
								else _t("ui.char.natal_fact_active", {"pct": "%.1f" % npct})
							),
							"summary": _t("ui.char.natal_summary", {"tenure": n_tenure})
						}
					}
				)
			if not im_hit.is_empty():
				_Preflight.make_match_pill(
					badge_row,
					int(im_hit.get("matched_art_count", 0)),
					_loc(),
					"GearMatchPill_" + (gid_key if gid_key != "" else gname_key)
				)
		var g_summary: String = str(g.get("text", "")).strip_edges()
		if g_summary != "":
			var g_pad := _UI.margin(box, 30, 0, 0, 2, true)
			var g_bb: String = UiSymbols.auto_decorate_line(g_summary, 13, true, colourblind)
			var g_rtl: RichTextLabel = _UI.rtxt(g_pad, g_bb, 13, Color(Illustrated.INK, 0.80), true, "", true)
			g_rtl.theme_type_variation = &"PaperRichText"
	# Render etched RPG paper-doll silhouettes for unoccupied slots so Equipment never sits as a blank parchment slab.
	var slot_specs: Array = [
		["weapon", 0, _gear_slot_label("weapon"), "sym_artifact"],
		["armour", 0, _gear_slot_label("armour"), "sym_def"],
		["ring", 0, "%s 1" % _gear_slot_label("ring"), "sym_rarity_star"],
		["ring", 1, "%s 2" % _gear_slot_label("ring"), "sym_rarity_star"],
		["necklace", 0, _gear_slot_label("necklace"), "sym_rarity_star"],
		["extra", 0, _gear_slot_label("extra"), "sym_ward"],
	]
	var empty_specs: Array = []
	for sp in slot_specs:
		var sk: String = str(sp[0])
		var idx: int = int(sp[1])
		if int(occupied_counts.get(sk, 0)) <= idx:
			empty_specs.append(sp)
	if not empty_specs.is_empty():
		var empty_grid: GridContainer = Illustrated.grid(box, 1 if compact else 2, 6)
		empty_grid.name = "EmptyGearSlotsGrid"
		var can_open_inv: bool = not shows_other()
		var hint_txt: String = "Empty slot — equip from Inventory" if can_open_inv else _t("ui.fight.none")
		var etch_col := Color(0.45, 0.35, 0.24, 0.58)
		for sp in empty_specs:
			var sk: String = str(sp[0])
			var idx: int = int(sp[1])
			var sl_title: String = str(sp[2])
			var sym_id: String = str(sp[3])
			var slot_node_name: String = "EmptyGearSlot_%s_%d" % [sk, idx]
			var card_sb := Illustrated.recess(Color("#D9CAA6"), Color(Illustrated.SEPIA, 0.55), 1, 6.0, 3)
			var card: Control
			if can_open_inv:
				var btn := Button.new()
				btn.name = slot_node_name
				btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn.custom_minimum_size = Vector2(0.0, 48.0 if compact else 54.0)
				_UI.apply_btn_styles(
					btn,
					card_sb,
					Illustrated.recess(Color("#E3D5B4"), Illustrated.BRASS, 1, 6.0, 3),
					Illustrated.recess(Color("#D1C098"), Illustrated.BRASS, 1, 6.0, 3)
				)
				btn.pressed.connect(func(): open_requested.emit("inventory", "", "artifact"))
				card = btn
			else:
				var pnl := _UI.panel(null, card_sb, slot_node_name, true)
				pnl.custom_minimum_size = Vector2(0.0, 46.0)
				card = pnl
			_UI.ctl(
				card,
				{
					"a11y": "%s: %s" % [sl_title, hint_txt],
					"tip": {"title": sl_title, "summary": hint_txt}
				}
			)
			var row := _UI.hbox(card, 8, "EmptySlotRow", true)
			if card is Button:
				row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
				row.offset_left = 8
				row.offset_right = -8
				row.offset_top = 4
				row.offset_bottom = -4
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sock := _UI.panel(row, Illustrated.box(Color("#C9B890"), Illustrated.BRASS_DIM, 1, 0.0, 3), "EmptySlotSocket")
			sock.custom_minimum_size = Vector2(30, 30)
			sock.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sock.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var stex: Texture2D = UiSymbols.tex(sym_id, colourblind)
			if stex != null:
				var sic := _UI.tex_rect(
					sock, stex, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "EmptySlotIcon"
				)
				sic.modulate = etch_col
				sic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var tcol := _UI.vbox(row, 1, "", true)
			tcol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tcol.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var t_lbl := _UI.lbl(tcol, sl_title, 13, Color(Illustrated.INK, 0.85), false, &"RowLabel")
			t_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var h_lbl := _UI.wlbl(tcol, hint_txt, 12, Color(Illustrated.INK, 0.62), &"", "", true)
			h_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			empty_grid.add_child(card)


func _effective_layout_h() -> float:
	if layout_h > 0.0:
		return layout_h
	if is_inside_tree():
		return get_viewport_rect().size.y
	return 0.0


func _is_mid_height() -> bool:
	if compact:
		return false
	var vh: float = _effective_layout_h()
	return vh > 0.0 and vh < MID_LAYOUT_H


## Portrait frame height in layout pixels: shrinks slightly when non-compact layout_h < 920 (e.g. 125% UI scale at 1080p)
## so Thiên phú row 1 and Vitals row 3 sit cleanly above the bottom fold without bisecting.
func _portrait_height() -> float:
	if compact:
		return PORTRAIT_H_COMPACT
	if _is_mid_height():
		return PORTRAIT_H_MID
	return PORTRAIT_H_FULL


static func _load_icon_tex(path: String) -> Texture2D:
	if path == "":
		return null
	var tex: Texture2D = Illustrated.tex(path)
	if tex != null:
		return tex
	if _icon_fallback_cache.has(path):
		return _icon_fallback_cache[path] as Texture2D
	var loaded: Texture2D = null
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(ProjectSettings.globalize_path(path))
		if img != null and not img.is_empty():
			loaded = ImageTexture.create_from_image(img)
	_icon_fallback_cache[path] = loaded
	return loaded


static func _prepend_row_icon(r: HBoxContainer, tex: Texture2D, tile_name: String, px: float = 24.0) -> PanelContainer:
	r.add_theme_constant_override("separation", 6)
	var frame := _UI.panel(r, Illustrated.box(Color("#1B120C"), Illustrated.BRASS_DIM, 1, 1.0, 2), tile_name)
	_UI.ctl(frame, {"min": Vector2(px, px), "sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
	var ic := _UI.tex_rect(frame, tex, Vector2(px - 4.0, px - 4.0), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "Icon")
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.move_child(frame, 0)
	for ch in r.get_children():
		if ch is Label:
			(ch as Label).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return frame


func _build_crafts(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "crafts", _t("ui.char.crafts_ao_nghe"), true, "sym_forge")
	var crafts: Array = Array(v.get("crafts", [])).duplicate(true)
	var ref_c: Dictionary = Dictionary(v.get("refining_crafter", {}))
	var has_kd: bool = false
	for raw_c in crafts:
		if raw_c is Dictionary and str((raw_c as Dictionary).get("id", "")) == "luyen_khi":
			has_kd = true
			break
	if not has_kd and not ref_c.is_empty():
		crafts.push_front({"id": "luyen_khi", "level": int(ref_c.get("level", 0))})
	if crafts.is_empty():
		line(_t("ui.char.none_yet_practice_raises_them"), box)
		return
	for c in crafts:
		var cid: String = str(c.get("id", ""))
		var clv: int = int(c.get("level", 0))
		if cid == "luyen_khi":
			# Terminology Rule C1: NEVER bare "Luyện Khí" as a refining label; use Way of Artifacts (Khí Đạo).
			var max_lv: int = int(ref_c.get("max_level", 9)) if not ref_c.is_empty() else 9
			var xp_v: float = float(ref_c.get("xp", 0.0))
			var xp_next: float = float(ref_c.get("xp_next", 100.0))
			var rs_v: float = float(ref_c.get("rs_total", 0.0))
			var rgc_v: float = float(ref_c.get("rgc", 0.0))
			var val_txt: String = _t("ui.char.craft_lv_ratio", {"lv": clv, "max": max_lv})
			if not ref_c.is_empty():
				var xp_part: String = (
					_t("ui.char.craft_max")
					if clv >= max_lv
					else _t("ui.char.craft_xp", {"xp": int(xp_v), "next": int(xp_next)})
				)
				val_txt += " · %s" % xp_part
			var kd_tip := {
				"title": _t("ui.char.khi_dao.title"),
				"fact": val_txt,
				"summary":
				(
					_t("ui.char.khi_dao.summary_stats", {"rs": "%+.1f" % rs_v, "rgc": "%+.2f" % rgc_v})
					if not ref_c.is_empty()
					else _t("ui.char.khi_dao.summary")
				)
			}
			if not shows_other():
				var r_kd := _UI.hbox(box, 8, "CraftRow_luyen_khi")
				var btn := _UI.btn(
					r_kd,
					"",
					func(): open_requested.emit("refining", "tab:0|return:map", ""),
					"OpenRefiningFromCrafts",
					&"TextButton",
					Vector2.ZERO,
					kd_tip
				)
				btn.text = _t("ui.char.khi_dao.btn", {"val": val_txt})
				_set_btn_icon(btn, "sym_forge", 15, colourblind)
				_UI.ctl(
					btn,
					{
						"align": HORIZONTAL_ALIGNMENT_LEFT,
						"sfh": Control.SIZE_EXPAND_FILL,
						"a11y": _t("ui.char.khi_dao.btn_a11y", {"val": val_txt})
					}
				)
			else:
				# NPC Look-Only Guard: strictly read-only text row on NPC CharacterWindow (never opens RefiningWindow).
				var ro_row: HBoxContainer = _icon_row(_t("ui.char.khi_dao.row_label"), val_txt, "sym_forge", kd_tip, box)
				ro_row.name = "CraftRow_luyen_khi"
		else:
			_icon_row(
				_craft_label(cid),
				_t("ui.abode.level", {"p0": clv}),
				str(CRAFT_ICONS.get(cid, "sym_forge")),
				null,
				box
			)


## Formats a Breakthrough Preview `Breakdown.to_dict()` dictionary into lockable [TooltipLayer] content
## strictly from structured `steps` metadata routed through [GameWindow.structured_breakdown_tip] and
## [LocaleFormat] (ADR-0005, ADR-0013, AC-PE-10a — never calls `Breakdown._fmt()` or `Breakdown.lines()`).
static func breakthrough_breakdown_tip(
	title: String, bd: Variant, summary: String = "", loc_override: Loc = null
) -> Dictionary:
	var tip: Dictionary = structured_breakdown_tip(title, bd, summary, loc_override, {"probability_pct": true})
	var extras_d: Dictionary = (
		Dictionary((bd as Dictionary).get("extras", {}))
		if (bd is Dictionary and (bd as Dictionary).get("extras", null) is Dictionary)
		else {}
	)
	var lines: Array = Array(tip.get("lines", [])).duplicate()
	for sk_l in _Preflight.format_breakthrough_soft_knee_lines(extras_d, loc_override):
		if not lines.has(sk_l):
			lines.append(sk_l)
	tip["lines"] = lines
	return tip


## Resolves the golden emblem symbol ID for a Destiny Perk (matching PerkPickerOverlay._perk_emblem_icon_id).
static func _destiny_perk_sym_id(pd: Dictionary) -> String:
	var pid: String = str(pd.get("id", "")).strip_edges().to_lower()
	match pid:
		"dao_cot":
			return "sym_breakthrough"
		"bat_diet_dao_tam":
			return "tp_dao_tam"
		"to_truyen_linh_dien":
			return "sym_herb"
		"co_ngoc_tan_hon":
			return "tp_ngo_tinh"
		"thien_do_ky_duyen":
			return "tp_khi_van"
		"dan_tam":
			return "sym_alchemy"
		"tho_nguyen":
			return "lifespan"
		"linh_can_thuan_tinh":
			return "sym_dao_mark"
	var blob_parts: PackedStringArray = PackedStringArray([pid, str(pd.get("name", "")), str(pd.get("text", ""))])
	for raw_fx in Array(pd.get("lines", pd.get("effects", []))):
		blob_parts.append(str(raw_fx))
	var blob: String = TextNorm.fold(" ".join(blob_parts))
	if blob.contains("can cot") or blob.contains("can_cot") or blob.contains("physique"):
		return "tp_can_cot"
	if blob.contains("ngo tinh") or blob.contains("ngo_tinh") or blob.contains("comprehension"):
		return "tp_ngo_tinh"
	if blob.contains("than hon") or blob.contains("than_hon") or blob.contains("soul"):
		return "tp_than_hon"
	if blob.contains("dao tam") or blob.contains("dao_tam") or blob.contains("dao heart"):
		return "tp_dao_tam"
	if blob.contains("khi van") or blob.contains("khi_van") or blob.contains("fortune") or blob.contains("co duyen"):
		return "tp_khi_van"
	if blob.contains("mi luc") or blob.contains("mi_luc") or blob.contains("presence") or blob.contains("charm"):
		return "tp_mi_luc"
	if blob.contains("tho nguyen") or blob.contains("tho_nguyen") or blob.contains("lifespan"):
		return "lifespan"
	if blob.contains("breakthrough") or blob.contains("dot pha"):
		return "sym_breakthrough"
	if blob.contains("cultivation") or blob.contains("tu vi"):
		return "cultivation"
	if blob.contains("dao mark") or blob.contains("dao_mark") or blob.contains("linh can") or blob.contains("root"):
		return "sym_dao_mark"
	if blob.contains("alchemy") or blob.contains("luyen dan") or blob.contains("pill"):
		return "sym_alchemy"
	if blob.contains("herb") or blob.contains("linh dien") or blob.contains("spirit field"):
		return "sym_herb"
	if blob.contains("forge") or blob.contains("craft") or blob.contains("artifact"):
		return "sym_forge"
	if blob.contains("beast") or blob.contains("linh thu"):
		return "win_beasts"
	return "status_star"


func _build_destiny_perk_card(pd: Dictionary, parent: Control) -> PanelContainer:
	var pid: String = str(pd.get("id", ""))
	var pname: String = str(pd.get("name", pid))
	var ptext: String = str(pd.get("text", "")).strip_edges()
	var card_sb := _UI.sb(Color("#E8DCBC"), Illustrated.BRASS, 2, 4, 0.0, 0.0, 2, Color(0.10, 0.06, 0.03, 0.22))
	var card := _UI.panel(parent, card_sb, "FatePerkRow_" + (pid if pid != "" else "perk"), true)
	_UI.ctl(
		card,
		{
			"mf": Control.MOUSE_FILTER_STOP,
			"fm": Control.FOCUS_ALL,
			"a11y": "%s: %s" % [_t("ui.char.thien_menh"), pname],
			"tip": {"id": "fate_perk:" + pid, "title": pname, "fact": _t("ui.char.destiny_perk_thien_menh"), "summary": ptext}
		}
	)
	var col := _UI.vbox(card, 0, "DestinyPerkCol", true)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Dark-rosewood top plaque with antique-brass bottom trim
	var plaque_sb := _UI.sb(Color("#24150E"), Illustrated.BRASS, 0, 2, 10.0, 5.0)
	plaque_sb.border_width_bottom = 2
	var plaque := _UI.panel(col, plaque_sb, "DestinyPerkPlaque", true)
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var prow := _UI.hbox(plaque, 6, "DestinyPerkPlaqueRow", true)
	prow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var perk_sym_id: String = _destiny_perk_sym_id(pd)
	_add_sym_icon(prow, perk_sym_id, 16, colourblind, "DestinyPerkStar")
	var title_lbl := _UI.wlbl(prow, pname, 15, Illustrated.BONE, &"RowLabel", "DestinyPerkTitle", true)
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag_pill := _UI.panel(prow, _UI.sb(Color("#342014"), Illustrated.BRASS_DIM, 1, 3, 6.0, 1.0), "DestinyPerkTag")
	tag_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tag_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tag_lbl := _UI.lbl(tag_pill, _t("ui.char.thien_menh"), 11, Color("#F0D99E"), false, &"RowLabel")
	tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Parchment body with 40x40 golden perk medallion + effect lines
	var body_pad := _UI.margin(col, 10, 8, 10, 8, true)
	body_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var brow := _UI.hbox(body_pad, 10, "DestinyPerkBodyRow", true)
	brow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var med_frame := _UI.panel(brow, _UI.sb(Color("#1A0F0A"), Illustrated.BRASS, 2, 4, 2.0, 2.0), "DestinyPerkMedallionFrame")
	_UI.ctl(med_frame, {"min": Vector2(44, 44), "sfv": Control.SIZE_SHRINK_BEGIN, "mf": Control.MOUSE_FILTER_IGNORE})
	var med_tex: Texture2D = _load_icon_tex(str(pd.get("icon", "")))
	if med_tex == null:
		med_tex = UiSymbols.tex(perk_sym_id, colourblind)
	if med_tex == null and pid != "":
		med_tex = UiSymbols.tex("trait:" + pid, colourblind)
	if med_tex == null:
		med_tex = UiSymbols.tex("status_star", colourblind)
	var med_ic := _UI.tex_rect(
		med_frame, med_tex, Vector2(40, 40), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "DestinyPerkMedallion"
	)
	med_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	med_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bullets_col := _UI.vbox(brow, 3, "DestinyPerkEffects", true)
	bullets_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bullets_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var effect_lines: Array = []
	for raw_el in Array(pd.get("lines", pd.get("effects", []))):
		var es: String = str(raw_el).strip_edges()
		if es != "":
			effect_lines.append({"text": es, "is_effect": true})
	if ptext != "":
		for seg in ptext.split("\n", false):
			var ss: String = seg.strip_edges()
			if ss != "":
				var dup: bool = false
				for existing in effect_lines:
					if str((existing as Dictionary).get("text", "")) == ss:
						dup = true
						break
				if not dup:
					effect_lines.append({"text": ss, "is_effect": false})
	if effect_lines.is_empty():
		effect_lines.append({"text": _t("ui.char.destiny_perk_thien_menh"), "is_effect": false})
	for i in effect_lines.size():
		var entry: Dictionary = effect_lines[i] as Dictionary
		var raw_line: String = str(entry.get("text", ""))
		var bb: String = (
			UiSymbols.auto_decorate_line(raw_line, 13, true, colourblind)
			if bool(entry.get("is_effect", false))
			else UiSymbols.escape_bbcode(raw_line)
		)
		var rtxt: RichTextLabel = _UI.rtxt(bullets_col, bb, 13, Illustrated.INK, true, "DestinyPerkLine_%d" % i, true)
		rtxt.theme_type_variation = &"PaperRichText"
	# Brass corner flourishes overlay
	var fl_tex: Texture2D = UiSymbols.ornament_tex("corner_flourish_brass", true)
	if fl_tex != null:
		var fl_ov := Control.new()
		fl_ov.name = "DestinyPerkFlourishes"
		fl_ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(fl_ov)
		for spec in [
			[0.0, 0.0, 0.0, 0.0, 2.0, 2.0, 16.0, 16.0, false, false],
			[1.0, 0.0, 1.0, 0.0, -16.0, 2.0, -2.0, 16.0, true, false],
			[0.0, 1.0, 0.0, 1.0, 2.0, -16.0, 16.0, -2.0, false, true],
			[1.0, 1.0, 1.0, 1.0, -16.0, -16.0, -2.0, -2.0, true, true],
		]:
			var ft := TextureRect.new()
			ft.texture = fl_tex
			ft.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ft.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ft.anchor_left = float(spec[0])
			ft.anchor_top = float(spec[1])
			ft.anchor_right = float(spec[2])
			ft.anchor_bottom = float(spec[3])
			ft.offset_left = float(spec[4])
			ft.offset_top = float(spec[5])
			ft.offset_right = float(spec[6])
			ft.offset_bottom = float(spec[7])
			ft.flip_h = bool(spec[8])
			ft.flip_v = bool(spec[9])
			ft.modulate = Color(1.0, 1.0, 1.0, 0.72)
			ft.mouse_filter = Control.MOUSE_FILTER_IGNORE
			fl_ov.add_child(ft)
	return card


func _build_fate(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "fate", _t("ui.char.fate"), true, "sym_karma")
	var f: Dictionary = v.get("fate", {})
	var good_col: Color = RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else RosewoodTheme.SEMANTIC_GOOD_PAPER
	_icon_row(_t("ui.char.origin"), str(f.get("origin", "")), "win_places", null, box)
	if str(f.get("background", "")) != "":
		_icon_row(_t("ui.char.background"), str(f.background), "sym_chronicle", null, box)
	_icon_row(
		_t("ui.char.birth"),
		(
			_t("ui.char.thien_inh_achievements_on")
			if str(f.get("birth_mode", "")) == "thien_dinh"
			else _t("ui.char.tu_inh_casual")
		),
		"sym_karma",
		null,
		box
	)
	var perks: Array = Array(f.get("perks", []))
	if perks.is_empty():
		var alt_perk: Variant = f.get("destiny_perk", f.get("thien_menh", null))
		if alt_perk is Dictionary and not (alt_perk as Dictionary).is_empty():
			perks = [alt_perk]
	if perks.is_empty():
		var none_row: HBoxContainer = _icon_row(_t("ui.char.thien_menh"), _t("ui.fight.none"), "status_star", null, box)
		none_row.name = "FatePerkRow_none"
	for p in perks:
		var pd: Dictionary = p if p is Dictionary else {}
		_build_destiny_perk_card(pd, box)
	# Pillar 2 Protagonist Edge visibility (design/gdd/progression-edges.md Rule 8c, AC-PE-10a):
	# Shown strictly for a protagonist (`is_player == true` and `fate.edge_on == true`) at realms with a next gate;
	# automatically omitted at r = 4 (Deity Transformation), on `edge == false` runs, and on all NPC sheets.
	var is_protagonist: bool = bool(v.get("is_player", true)) and bool(f.get("edge_on", false))
	if is_protagonist:
		var gate_bonus_pp: float = float(f.get("gate_bonus_pp", 0.0))
		if gate_bonus_pp > 0.0:
			var gb_val: String = "+%s pp" % num(gate_bonus_pp)
			var gb_row: HBoxContainer = _icon_row(
				_t("ui.char.protagonist_bonus"),
				_t("ui.char.next_pill_breakthrough", {"p0": gb_val}),
				"sym_breakthrough",
				{
					"id": "fate_gate_bonus",
					"title": _t("ui.char.thien_menh_nhan_vat_chinh"),
					"fact": gb_val,
					"summary": _t("ui.char.protagonist_breakthrough_edge_on_pill_attemp")
				},
				box,
				good_col
			)
			gb_row.name = "FateGateBonusRow"
		var cd_limit: int = int(f.get("co_duyen_limit", 0))
		if cd_limit > 0:
			var cd_left: int = clampi(int(f.get("co_duyen_left", 0)), 0, cd_limit)
			var cd_val: String = "%d / %d" % [cd_left, cd_limit]
			var cd_row: HBoxContainer = _icon_row(
				_t("ui.char.co_duyen_left"),
				_t("ui.char.remaining_this_realm", {"p0": cd_val}),
				"tp_khi_van",
				{
					"id": "fate_co_duyen",
					"title": _t("ui.char.fortuitous_encounters_co_duyen"),
					"fact": _t("ui.char.remaining", {"p0": cd_val}),
					"summary": _t("ui.char.bottleneck_fortuitous_gift_encounters_remain")
				},
				box,
				good_col if cd_left > 0 else Color(Illustrated.INK, 0.72)
			)
			cd_row.name = "FateCoDuyenRow"
	var l_fate_tk: Loc = _loc()
	var tk_buff_idx: int = 0
	for raw_b in _tribulation_buffs_of(v):
		if raw_b is Dictionary:
			var b: Dictionary = raw_b as Dictionary
			var b_sid: String = str(b.get("step_id", ""))
			var b_lbl: String = str(b.get("label", _t("ui.char.thien_kiep_toi_luyen_tribulation_tempered")))
			if l_fate_tk != null and b_sid != "":
				var loc_bl: String = l_fate_tk.resolve_optional_data("tribulation_rules", b_sid, "tempered_buff_label")
				if not loc_bl.is_empty():
					b_lbl = loc_bl
			var bparts: Array = []
			for raw_m in Array(b.get("mods", [])):
				if raw_m is Dictionary:
					bparts.append(TribulationScreen.format_mod_line(raw_m as Dictionary, l_fate_tk))
			var btext: String = b_lbl + ((" · " + ", ".join(bparts)) if not bparts.is_empty() else "")
			var r_tk: HBoxContainer = _icon_row(
				_t("ui.char.thien_kiep"),
				btext,
				"sym_tribulation",
				{"title": b_lbl, "lines": bparts},
				box,
				Illustrated.GILT
			)
			r_tk.name = "FateTribulationBuff" if tk_buff_idx == 0 else ("FateTribulationBuff_%d" % tk_buff_idx)
			tk_buff_idx += 1
	var raw_renown: Variant = f.get("renown", v.get("renown", null))
	var renown_str: String = str(raw_renown).strip_edges() if raw_renown != null else ""
	if renown_str != "" and not renown_str.to_lower().contains("not tracked"):
		_icon_row(_t("ui.map.renown_danh_vong"), renown_str, "renown", null, box, Illustrated.GILT)
	else:
		_icon_row(_t("ui.map.renown_danh_vong"), "—", "renown", null, box, Color(Illustrated.INK, 0.55))


## Parses a Breakdown.lines() entry into {label, value, is_step} for aligned two-column rendering.
static func parse_breakdown_line(raw: String) -> Dictionary:
	var is_step: bool = raw.begins_with("  ")
	var s: String = raw.strip_edges()
	var eq_idx: int = s.rfind(" = ")
	if eq_idx > 0:
		return {
			"label": s.substr(0, eq_idx).strip_edges(), "value": s.substr(eq_idx + 3).strip_edges(), "is_step": is_step
		}
	var arrow_idx: int = s.rfind("->")
	if arrow_idx > 0:
		var left_part: String = s.substr(0, arrow_idx).strip_edges()
		var after_val: String = s.substr(arrow_idx + 2).strip_edges()
		var sp: int = left_part.rfind(" ")
		if sp > 0:
			var op_tok: String = left_part.substr(sp + 1)
			if op_tok.length() >= 2 and op_tok.substr(0, 1) in ["+", "-", "x"] and op_tok.substr(1).is_valid_float():
				var shown_op: String = ("×" + op_tok.substr(1)) if op_tok.begins_with("x") else op_tok
				return {
					"label": left_part.substr(0, sp).strip_edges(),
					"value": "%s → %s" % [shown_op, after_val],
					"is_step": is_step
				}
		return {"label": left_part, "value": "→ " + after_val, "is_step": is_step}
	return {"label": s, "value": "", "is_step": is_step}


static func _make_meridian_gradient_sb(cb: bool = false) -> StyleBoxTexture:
	var grad := Gradient.new()
	grad.colors = PackedColorArray(
		[
			Color("#1E6EA8") if cb else Color("#2F7D55"),
			Color("#D4A843"),
			Color("#A84A14") if cb else Color("#9E2A2B"),
		]
	)
	grad.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.width = 128
	gtex.height = 14
	gtex.fill_from = Vector2(0.0, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)
	var sbt := StyleBoxTexture.new()
	sbt.texture = gtex
	return sbt


## Canonical realm longevity ceilings matching `assets/data/cultivation_realms.json` (no FileAccess in UI, ADR-0012).
const REALM_LONGEVITY_MILESTONES := [
	{"idx": 0, "name": "Qi Refining (Luyện Khí)", "short": "Luyện Khí", "years": 120},
	{"idx": 1, "name": "Foundation (Trúc Cơ)", "short": "Trúc Cơ", "years": 200},
	{"idx": 2, "name": "Core Formation (Kết Đan)", "short": "Kết Đan", "years": 500},
	{"idx": 3, "name": "Nascent Soul (Nguyên Anh)", "short": "Nguyên Anh", "years": 1000},
	{"idx": 4, "name": "Deity Transformation (Hóa Thần)", "short": "Hóa Thần", "years": 2000},
]


func _build_lifespan(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "lifespan", _t("ui.hud.box.lifespan"), true, "lifespan")
	var bd: Dictionary = v.get("breakdowns", {}).get("lifespan", {})
	var age_v: float = float(v.get("age", 0.0))
	var life_v: float = float(v.get("lifespan", 0.0))
	var warn: bool = HudReadouts.lifespan_warning(age_v, life_v, lifespan_warn_share)
	var good_col: Color = RosewoodTheme.SEMANTIC_GOOD_PAPER_CB if colourblind else RosewoodTheme.SEMANTIC_GOOD_PAPER
	var bad_col: Color = RosewoodTheme.SEMANTIC_BAD_PAPER_CB if colourblind else Illustrated.CINNABAR
	# Single deduplicated Lifespan Meridian Bar card (jade -> gold -> cinnabar gradient + current realm header)
	var mer_card := _UI.panel(
		box, Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 8.0, 3), "LifespanMeridianCard", true
	)
	TooltipLayer.set_tip(
		mer_card,
		breakdown_tip(
			_t("ui.map.lifespan_tho_nguyen"),
			bd,
			_t("ui.map.when_age_reaches_lifespan_this_life_ends"),
			_loc()
		)
	)
	var mer_col := _UI.vbox(mer_card, 5, "LifespanMeridianCol", true)
	var mer_hdr := _UI.hbox(mer_col, 6, "LifespanMeridianHeader", true)
	_add_sym_icon(mer_hdr, "lifespan", 16, colourblind, "LifespanMeridianIcon")
	var age_cap: String = (
		_t("ui.char.age", {"p0": int(age_v), "p1": int(life_v)})
		+ " · "
		+ HudReadouts.years_left_text(age_v, life_v, _loc())
	)
	var age_lbl := _UI.wlbl(mer_hdr, age_cap, 13, bad_col if warn else Illustrated.INK, &"RowLabel", "LifespanMeridianAge", true)
	age_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var age_share: float = clampf(age_v / maxf(1.0, life_v), 0.0, 1.0)
	var rem_pct: int = roundi((1.0 - age_share) * 100.0)
	var rem_pill := _UI.panel(
		mer_hdr,
		_UI.sb(Color("#E6C5BC") if warn else Color("#D3DFCE"), bad_col if warn else Color("#4E7D5E"), 1, 3, 6.0, 1.0),
		"LifespanRemainPill"
	)
	rem_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.lbl(rem_pill, "%d%%" % rem_pct, 12, bad_col if warn else good_col, false, &"RowLabel")
	var mer_bar := ProgressBar.new()
	mer_bar.name = "LifespanMeridianBar"
	mer_bar.min_value = 0.0
	mer_bar.max_value = 1.0
	mer_bar.value = age_share
	mer_bar.show_percentage = false
	mer_bar.custom_minimum_size = Vector2(0.0, 14.0)
	mer_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mer_bar.add_theme_stylebox_override("background", Illustrated.recess(Color("#24150E"), Illustrated.BRASS, 1, 0.0, 3))
	mer_bar.add_theme_stylebox_override("fill", _make_meridian_gradient_sb(colourblind))
	mer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mer_col.add_child(mer_bar)
	var mile_row := _UI.hbox(mer_col, 6, "LifespanMilestoneRow", true)
	var r_idx: int = _resolve_realm_index(v)
	var r_tex: Texture2D = UiSymbols.realm_tex(r_idx)
	if r_tex != null:
		var ric := _UI.tex_rect(
			mile_row, r_tex, Vector2(16, 16), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "LifespanRealmCrest"
		)
		ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var realm_lbl: String = str(v.get("realm_label", "")).strip_edges()
	var mile_txt: String = realm_lbl if realm_lbl != "" else str(REALM_LONGEVITY_MILESTONES[clampi(r_idx, 0, 4)].name)
	_UI.wlbl(mile_row, mile_txt, 12, Color(Illustrated.INK, 0.78), &"", "LifespanMilestoneLabel", true)
	var bd_lines: Array = Array(bd.get("lines", []))
	var has_modifiers: bool = bd_lines.size() > 2
	if not has_modifiers:
		for raw_l in bd_lines:
			var sl: String = str(raw_l)
			if sl.contains("->") or sl.contains("+") or sl.contains("×") or sl.contains(" x"):
				has_modifiers = true
				break
	if has_modifiers and not bd_lines.is_empty():
		var div := ColorRect.new()
		div.color = Color(Illustrated.BRASS_DIM, 0.42)
		div.custom_minimum_size = Vector2(0, 1)
		box.add_child(div)
		var rows_col := _UI.vbox(box, 3, "LifespanBreakdown")
		for i in bd_lines.size():
			var parsed: Dictionary = parse_breakdown_line(str(bd_lines[i]))
			var r := _UI.hbox(null, 8, "LifespanBreakdownRow_%d" % i)
			var is_step: bool = bool(parsed.get("is_step", false))
			var lbl_wrap: Control = null
			var lbl := _UI.wlbl(null, str(parsed.get("label", "")), 0, null, &"", "BreakdownLabel", true)
			if not is_step:
				_add_sym_icon(r, "lifespan", 15, colourblind)
				lbl.theme_type_variation = &"RowLabel"
				lbl.add_theme_color_override("font_color", Illustrated.INK)
			else:
				lbl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.85))
				var pad := MarginContainer.new()
				pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				pad.add_theme_constant_override("margin_left", 14)
				pad.add_child(lbl)
				lbl_wrap = pad
			r.add_child(lbl_wrap if lbl_wrap != null else lbl)
			var val_s: String = str(parsed.get("value", ""))
			if val_s != "":
				var val := _UI.lbl(null, val_s, 0, null, false, &"", "BreakdownValue")
				_UI.ctl(val, {"halign": HORIZONTAL_ALIGNMENT_RIGHT, "sfh": Control.SIZE_SHRINK_END, "min": Vector2(76, 0)})
				if not is_step:
					val.theme_type_variation = &"RowLabel"
					val.add_theme_color_override("font_color", Illustrated.GILT)
				elif val_s.begins_with("+") or val_s.begins_with("×"):
					val.add_theme_color_override("font_color", good_col)
				elif val_s.begins_with("-") or val_s.begins_with("−"):
					val.add_theme_color_override("font_color", bad_col)
				else:
					val.add_theme_color_override("font_color", Illustrated.INK)
				r.add_child(val)
			rows_col.add_child(r)
	# Next Realm Longevity Milestone card filling the lower Lifespan panel purposefully
	var next_card := _UI.panel(
		box,
		Illustrated.recess(Color("#E8DCBC"), Illustrated.BRASS, 1, 8.0, 3),
		"NextRealmMilestoneCard",
		true
	)
	var next_col := _UI.vbox(next_card, 6, "NextRealmMilestoneCol", true)
	var next_hdr := _UI.hbox(next_col, 5, "NextRealmMilestoneHeader", true)
	_add_sym_icon(next_hdr, "sym_breakthrough", 15, colourblind, "NextRealmMilestoneIcon")
	_UI.lbl(next_hdr, "NEXT REALM LONGEVITY MILESTONE", 12, Illustrated.GILT, false, &"RowLabel")
	var cur_base_y: int = int(REALM_LONGEVITY_MILESTONES[clampi(r_idx, 0, 4)].years)
	if r_idx < REALM_LONGEVITY_MILESTONES.size() - 1:
		var next_idx: int = r_idx + 1
		var nm: Dictionary = REALM_LONGEVITY_MILESTONES[next_idx]
		var next_y: int = int(nm.years)
		var bonus_y: int = maxi(0, next_y - cur_base_y)
		var hero := _UI.hbox(next_col, 10, "NextRealmMilestoneHero", true)
		var crest_box := _UI.panel(hero, _UI.sb(Color("#1A0F0A"), Illustrated.BRASS, 2, 4, 2.0, 2.0), "NextRealmCrestFrame")
		crest_box.custom_minimum_size = Vector2(40, 40)
		crest_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var nr_tex: Texture2D = UiSymbols.realm_tex(next_idx)
		if nr_tex != null:
			var nric := _UI.tex_rect(
				crest_box, nr_tex, Vector2(34, 34), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "NextRealmCrest"
			)
			nric.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			nric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			nric.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ncol := _UI.vbox(hero, 2, "", true)
		ncol.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_UI.wlbl(ncol, str(nm.name), 14, Illustrated.INK, &"RowLabel", "NextRealmName", true)
		var ceiling_txt: String = "%s years · +%sy lifespan" % [
			HudReadouts.stones_text(float(next_y), _loc()),
			HudReadouts.stones_text(float(bonus_y), _loc())
		]
		var pills_row := _UI.hflow(ncol, 6, 3, "NextRealmPills")
		_UI.icon_pill(
			pills_row,
			"lifespan",
			ceiling_txt,
			Color("#D3DFCE"),
			Color("#4E7D5E", 0.78),
			good_col,
			12,
			14,
			"NextRealmBonusPill",
			colourblind
		)
		# Compact longevity ladder for realms ahead
		if next_idx < REALM_LONGEVITY_MILESTONES.size() - 1:
			var lad_div := ColorRect.new()
			lad_div.color = Color(Illustrated.BRASS_DIM, 0.36)
			lad_div.custom_minimum_size = Vector2(0, 1)
			next_col.add_child(lad_div)
			var ladder := _UI.hflow(next_col, 8, 4, "LongevityLadder")
			for li in range(next_idx + 1, REALM_LONGEVITY_MILESTONES.size()):
				var lm: Dictionary = REALM_LONGEVITY_MILESTONES[li]
				var lrow := _UI.hbox(ladder, 4, "LadderRealm_%d" % li)
				var ltex: Texture2D = UiSymbols.realm_tex(li)
				if ltex != null:
					var lic := _UI.tex_rect(lrow, ltex, Vector2(15, 15), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
					lic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					lic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_UI.lbl(
					lrow,
					"%s: %sy" % [str(lm.short), HudReadouts.stones_text(float(lm.years), _loc())],
					11,
					Color(Illustrated.INK, 0.76)
				)
	else:
		var peak_row := _UI.hbox(next_col, 8, "PeakLongevityRow", true)
		var ptex: Texture2D = UiSymbols.realm_tex(4)
		if ptex != null:
			var pic := _UI.tex_rect(peak_row, ptex, Vector2(28, 28), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
			pic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(
			peak_row,
			"Deity Transformation (Hóa Thần) · %s years peak mortal longevity" % HudReadouts.stones_text(2000.0, _loc()),
			13,
			Illustrated.GILT,
			&"RowLabel",
			"PeakLongevityLabel",
			true
		)


## Synthetic dual-preset formations payload for tests and evidence fixtures (Foreseen laid + Ambush/Blind carried + fuel-short notice).
static func sample_dual_presets_formations() -> Dictionary:
	var tri_nodes := [
		{
			"n": 1,
			"pos": [0.0, -0.8],
			"open": true,
			"unlock": 1,
			"polarity": "+",
			"art": "art_a",
			"art_name": "Azure Sword Qi",
			"words": "Node 1 (+12% damage)",
			"icon": ""
		},
		{
			"n": 2,
			"pos": [-0.85, 0.65],
			"open": true,
			"unlock": 1,
			"polarity": "+",
			"art": "art_b",
			"art_name": "Jade Shield Ward",
			"words": "Node 2 (+15% ward)",
			"icon": ""
		},
		{
			"n": 3,
			"pos": [0.85, 0.65],
			"open": true,
			"unlock": 1,
			"polarity": "-",
			"art": "",
			"art_name": "",
			"words": "Node 3 (-10% cooldown, +8% qi cost)",
			"icon": ""
		},
	]
	var tri_view := {
		"id": "tam_tai",
		"name": "Three Powers Array",
		"name_vi": "Tam Tài Trận",
		"nodes": tri_nodes,
		"links": [{"a": 1, "b": 2, "kind": "feed", "seconds": 2.0, "open": true, "unlock": 1}],
		"figure": [{"shape": "poly", "points": [[0.0, -0.8], [-0.85, 0.65], [0.85, 0.65]], "closed": true}],
		"open_nodes": 3,
		"total_nodes": 3,
		"level": 2,
		"level_eff": 2,
		"max_level": 3,
		"idea": "Balanced three-point array: strong laid in foreseen fights.",
	}
	var line_nodes := [
		{
			"n": 1,
			"pos": [-0.7, 0.0],
			"open": true,
			"unlock": 1,
			"polarity": "+",
			"art": "art_b",
			"art_name": "Jade Shield Ward",
			"words": "Node 1 (+10% ward)",
			"icon": ""
		},
		{
			"n": 2,
			"pos": [0.7, 0.0],
			"open": true,
			"unlock": 1,
			"polarity": "?",
			"art": "art_a",
			"art_name": "Azure Sword Qi",
			"words": "Node 2 (+10% first strike)",
			"icon": ""
		},
	]
	var line_view := {
		"id": "luong_nghi",
		"name": "Two Forces Array",
		"name_vi": "Lưỡng Nghi Trận",
		"nodes": line_nodes,
		"links": [{"a": 1, "b": 2, "kind": "adj", "open": true, "unlock": 1}],
		"figure": [{"shape": "circle", "c": [0.0, 0.0], "r": 0.85}],
		"open_nodes": 2,
		"total_nodes": 2,
		"level": 1,
		"level_eff": 1,
		"max_level": 2,
		"idea": "Compact two-node defensive array ideal for carried ambush defence.",
	}
	return {
		"slots": 4,
		"set": "tam_tai",
		"lay": true,
		"fuel": 180,
		"stones": 120,
		"reserved": 0.25,
		"reserve_cap": 0.90,
		"shares": {"laid": 1.0, "carried": 0.7, "blind": 0.5},
		"event_waiting": false,
		"current": tri_view,
		"foreseen_set": "tam_tai",
		"ambush_set": "luong_nghi",
		"ambush_current": line_view,
		"ambush_reserved": 0.15,
		"presets":
		{
			"foreseen":
			{
				"id": "tam_tai",
				"lay": true,
				"fuel": 180,
				"reserved": 0.25,
				"current": tri_view,
				"placement": ["art_a", "art_b", ""]
			},
			"ambush":
			{
				"id": "luong_nghi",
				"lay": false,
				"fuel": 0,
				"reserved": 0.15,
				"current": line_view,
				"placement": ["art_b", "art_a"]
			}
		},
		"known":
		[
			{
				"id": "",
				"name": "Plain Row",
				"name_vi": "Nhất Tự Trận",
				"set": false,
				"ambush_set": false,
				"can": true,
				"reason": "",
				"view":
				{
					"id": "",
					"name": "Plain Row",
					"nodes": [],
					"links": [],
					"figure": [],
					"open_nodes": 0,
					"total_nodes": 0,
					"level": 1,
					"level_eff": 1,
					"max_level": 1
				}
			},
			{
				"id": "tam_tai",
				"name": "Three Powers Array",
				"name_vi": "Tam Tài Trận",
				"set": true,
				"ambush_set": false,
				"can": true,
				"reason": "",
				"view": tri_view
			},
			{
				"id": "luong_nghi",
				"name": "Two Forces Array",
				"name_vi": "Lưỡng Nghi Trận",
				"set": false,
				"ambush_set": true,
				"can": true,
				"reason": "",
				"view": line_view
			},
		],
		"pool":
		[
			{"id": "art_a", "name": "Azure Sword Qi", "icon": "", "node": 1},
			{"id": "art_b", "name": "Jade Shield Ward", "icon": "", "node": 2}
		],
		"raise": {"ok": false, "target": 3, "cost": 300, "reason": "Need 300 linh thạch."},
	}


# --- Life Biography, Lineage Tree & Observer Context (Story 1.4, ADR-0006, ADR-0017) ---


func _is_observer_context(v: Dictionary) -> bool:
	if observer_mode or bool(v.get("observer_mode", false)):
		return true
	if _session_ref != null and _session_ref.is_observer_mode():
		return true
	return false


func _is_sandbox_context(v: Dictionary) -> bool:
	if sandbox_mode or bool(v.get("sandbox_mode", false)):
		return true
	if _session_ref != null and _session_ref.is_sandbox_mode():
		return true
	return false


func _is_observer_or_sandbox_context(v: Dictionary) -> bool:
	return _is_observer_context(v) or _is_sandbox_context(v)


func _is_embodied_context(v: Dictionary) -> bool:
	if v.has("embodied"):
		return bool(v.get("embodied", false))
	if v.has("has_player"):
		return bool(v.get("has_player", false))
	if _session_ref != null:
		return not _session_ref.is_observer_mode()
	return (not observer_mode and not bool(v.get("observer_mode", false))) and _is_sandbox_context(v)


func _possess_disable_reason(v: Dictionary, p: Dictionary) -> String:
	if not bool(v.get("alive", true)):
		return _tf("ui.god.possess_disabled_dead", "Cannot possess a fallen cultivator.")
	if bool(p.get("is_beast", false)) or bool(v.get("is_beast", false)):
		return _tf("ui.god.possess_disabled_beast", "Spirit beasts cannot be possessed.")
	if (
		bool(v.get("compacted", false))
		or bool(v.get("archived", false))
		or bool(p.get("compacted", false))
		or bool(p.get("archived", false))
		or bool(v.get("gone", false))
	):
		return _tf("ui.god.possess_disabled_archived", "Archived life records cannot be possessed.")
	if _is_embodied_context(v):
		return _tf("ui.god.possess_disabled_embodied", "Detach to Observer View first.")
	return ""


func _finishing_season_tip() -> String:
	var l: Loc = _loc()
	if l != null:
		if l.has_key("ui.observer.finishing_season"):
			return l.t("ui.observer.finishing_season")
		if l.has_key("ui.observer.busy_finishing_season"):
			return l.t("ui.observer.busy_finishing_season")
	return _tf("ui.observer.finishing_season", "Finishing current season…")


func _apply_observer_busy_state() -> void:
	var busy_tip: String = _finishing_season_tip()
	for btn_name in ["ObserverFollowBtn", "AmbitionLocateBtn", "AmbitionMeddleBtn", "ObserverWatchBtn", "ObserverInterveneBtn", "ObserverPossessBtn"]:
		var btn: Button = find_child(btn_name, true, false) as Button
		if btn == null or not is_instance_valid(btn):
			continue
		if _observer_busy:
			btn.disabled = true
			TooltipLayer.set_tip(btn, busy_tip)
		else:
			var base_dis: bool = bool(btn.get_meta(&"_obs_base_disabled", false))
			btn.disabled = base_dis
			var base_tip: Variant = btn.get_meta(&"_obs_base_tip", null)
			if base_tip != null:
				TooltipLayer.set_tip(btn, base_tip)


func _is_detached_observer(v: Dictionary) -> bool:
	return _is_observer_context(v) and not bool(v.get("is_player", true))


func _should_show_biography_tab(v: Dictionary) -> bool:
	return (
		_tab == "biography"
		or shows_other()
		or _is_observer_context(v)
		or v.has("biography")
		or v.has("biography_v2")
		or _session_ref != null
		or biography_reader.is_valid()
		or biography_v2_reader.is_valid()
	)


func _detach_blocker_info(v: Dictionary) -> Dictionary:
	if _session_ref != null:
		var blk: Dictionary = _session_ref.pending_blocker()
		var kind_s: String = str(blk.get("kind", "none")).strip_edges().to_lower()
		if kind_s != "" and kind_s != "none":
			return {
				"blocked": true,
				"kind": kind_s,
				"reason": str(blk.get("reason", _tf("err.observer.detach_blocked", "Cannot ascend to Observer View while an action or event awaits."))),
			}
	var vblk: Variant = v.get("pending_blocker", null)
	if vblk is Dictionary:
		var vk: String = str((vblk as Dictionary).get("kind", "none")).strip_edges().to_lower()
		if vk != "" and vk != "none":
			return {
				"blocked": true,
				"kind": vk,
				"reason": str((vblk as Dictionary).get("reason", _tf("err.observer.detach_blocked", "Cannot ascend to Observer View while an action or event awaits."))),
			}
	if _event_locked or locked:
		return {
			"blocked": true,
			"kind": "locked",
			"reason": _tf("err.observer.detach_blocked", "Cannot ascend to Observer View while an event awaits (look only)."),
		}
	return {"blocked": false, "kind": "none", "reason": ""}


func _is_person_watched(v: Dictionary, pid: String) -> bool:
	if _watched_override.has(pid):
		return bool(_watched_override[pid])
	if v.has("observer_watched"):
		return bool(v.get("observer_watched", false))
	var p: Dictionary = v.get("person", {}) if v.get("person") is Dictionary else {}
	if p.has("observer_watched"):
		return bool(p.get("observer_watched", false))
	if not _bio_cached_data.is_empty() and str(_bio_cached_data.get("person_id", "")) == pid:
		return bool(_bio_cached_data.get("observer_watched", false))
	return false


func _on_observer_watch_clicked(pid: String, next_watched: bool) -> void:
	observer_watch_toggled.emit(pid, next_watched)


func _gl(record_id: String, fallback: String, params: Dictionary = {}, field: String = "name") -> String:
	var l: Loc = _loc()
	if l != null and record_id != "":
		var hit: String = l.resolve_optional_data("grand_sim_ledger", record_id, field)
		if hit != "":
			return l.substitute_tokens(hit, params) if not params.is_empty() else hit
	var tpl: String = fallback
	if l != null:
		if l.active_locale() == Loc.PSEUDO_LOCALE:
			tpl = l.pseudo_transform(tpl)
		if not params.is_empty():
			return l.substitute_tokens(tpl, params)
		return tpl
	for pk in params:
		tpl = tpl.replace("{" + str(pk) + "}", str(params[pk]))
	return tpl


func _query_biography_v2(pid: String, extra_opts: Dictionary = {}) -> Dictionary:
	if pid == "":
		return {}
	var cached_matches: bool = (
		not _bio_v2_cached_data.is_empty()
		and str(_bio_v2_cached_data.get("person_id", "")).strip_edges() == pid
	)
	if _observer_busy:
		return _bio_v2_cached_data.duplicate(true) if cached_matches else {}
	var opts: Dictionary = {}
	var l: Loc = _loc()
	if l != null:
		opts["locale"] = l.active_locale()
		opts["loc"] = l
	for k in extra_opts:
		opts[k] = extra_opts[k]
	if biography_v2_reader.is_valid():
		var raw: Variant = biography_v2_reader.call(pid, opts)
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			return (raw as Dictionary).duplicate(true)
		# Never fall through to direct GameQuery.character_biography_v2() when a busy-guarded
		# reader is configured and returns `{}`; preserve matching cached DTO instead.
		return _bio_v2_cached_data.duplicate(true) if cached_matches else {}
	if _session_ref != null:
		return GameQuery.character_biography_v2(_session_ref, pid, opts)
	var embedded: Variant = view.get("biography_v2", null)
	if embedded is Dictionary:
		return (embedded as Dictionary).duplicate(true)
	return _bio_v2_cached_data.duplicate(true) if cached_matches else {}


static func _memory_kind_icon_id(kind: String) -> String:
	match kind.strip_edges().to_lower():
		"tribulation_scar":
			return "badge_cat_tribulation"
		"duel_win", "duel_defeat", "usurped_elder":
			return "badge_cat_duel"
		"relic_claim", "forged_relic":
			return "badge_cat_relic"
		"forged_art", "seclusion_insight", "prestige_gain":
			return "badge_star_dao"
		"realm_breakthrough":
			return "badge_cat_realm"
		"dao_lu_bond", "took_protege", "sought_protege", "founded_clan":
			return "badge_cat_bond"
		"sect_fall":
			return "badge_war_banner"
		"betrayal":
			return "badge_warn_brass"
		"ruin_pilgrimage":
			return "badge_memorial_tablet"
		"arc_climax":
			return "seal_thien_dao"
	return "badge_biography_scroll"


func _query_biography(pid: String, extra_opts: Dictionary = {}) -> Dictionary:
	if pid == "":
		return {}
	var opts: Dictionary = {
		"page": _bio_page,
		"page_size": _bio_page_size,
		"query": _bio_search_query,
		"filter": "" if _bio_chapter_filter == "all" else _bio_chapter_filter,
		"sort": "oldest",
	}
	var l: Loc = _loc()
	if l != null:
		opts["locale"] = l.active_locale()
	for k in extra_opts:
		opts[k] = extra_opts[k]
	if biography_reader.is_valid():
		var raw: Variant = biography_reader.call(pid, opts)
		if raw is Dictionary and not (raw as Dictionary).is_empty():
			return (raw as Dictionary).duplicate(true)
	if _session_ref != null:
		return GameQuery.biography(_session_ref, pid, opts)
	var embedded: Variant = view.get("biography", null)
	if embedded is Dictionary:
		return _filter_and_paginate_embedded_bio((embedded as Dictionary).duplicate(true), opts)
	return {}


func _filter_and_paginate_embedded_bio(bio: Dictionary, opts: Dictionary) -> Dictionary:
	var all_events: Array = Array(bio.get("events", []))
	var filt_s: String = str(opts.get("filter", "")).strip_edges().to_lower()
	var q_fold: String = TextNorm.fold(str(opts.get("query", "")).strip_edges())
	var filtered: Array = []
	for raw_ev in all_events:
		if not (raw_ev is Dictionary):
			continue
		var ev: Dictionary = raw_ev as Dictionary
		if filt_s != "" and filt_s != "all":
			if filt_s == "divine":
				if not bool(ev.get("divine", false)):
					continue
			elif str(ev.get("chapter", "")).to_lower() != filt_s and str(ev.get("type", "")).to_lower() != filt_s:
				continue
		if q_fold != "":
			var matched_q: bool = (
				TextNorm.fold(str(ev.get("text", ""))).contains(q_fold)
				or TextNorm.fold(str(ev.get("chapter_label", ""))).contains(q_fold)
				or TextNorm.fold(str(ev.get("type", ""))).contains(q_fold)
			)
			if not matched_q:
				continue
		filtered.append(ev)
	var pg_sz: int = maxi(1, int(opts.get("page_size", _bio_page_size)))
	var tot: int = filtered.size()
	var tot_p: int = int(ceili(float(tot) / float(pg_sz))) if tot > 0 else 0
	var pg: int = clampi(int(opts.get("page", 1)), 1, maxi(1, tot_p))
	var start_i: int = (pg - 1) * pg_sz
	var page_slice: Array = filtered.slice(start_i, mini(tot, start_i + pg_sz)) if start_i < tot else []
	bio["events"] = page_slice
	bio["total_events"] = tot
	bio["page"] = pg
	bio["page_size"] = pg_sz
	bio["total_pages"] = tot_p
	bio["has_more"] = (start_i + page_slice.size()) < tot
	return bio


func _reload_biography_tab(scroll_top: bool = false) -> void:
	var pid: String = str(view.get("id", "")).strip_edges()
	if pid != "":
		_bio_cached_data = _query_biography(pid)
	super.show_view(view, "", _event_locked)
	if scroll_top and scroll != null:
		scroll.scroll_vertical = 0


func _capture_bio_scroll_anchor() -> void:
	_bio_pinned_scroll_y = scroll.scroll_vertical if scroll != null else 0
	_bio_pinned_event_id = ""
	if scroll == null or _bio_row_anchors.is_empty():
		return
	var top_y: float = float(scroll.scroll_vertical)
	var best_id: String = ""
	var best_dist: float = INF
	for eid in _bio_row_anchors:
		var ctl: Control = _bio_row_anchors[eid] as Control
		if ctl == null or not is_instance_valid(ctl):
			continue
		var dist: float = absf(_y_in_body(ctl) - top_y)
		if dist < best_dist:
			best_dist = dist
			best_id = str(eid)
	_bio_pinned_event_id = best_id


func _bio_season_label(s_idx: int) -> String:
	const KEYS := ["ui.season.spring", "ui.season.summer", "ui.season.autumn", "ui.season.winter"]
	const EN := ["Spring", "Summer", "Autumn", "Winter"]
	var i: int = clampi(s_idx, 0, 3)
	return _tf(KEYS[i], EN[i])


func _bio_chapter_label(cid: String) -> String:
	match cid:
		"youth":
			return _tf("ui.bio.chapter.youth", "Youth")
		"sect":
			return _tf("ui.bio.chapter.sect", "Sect")
		"rise":
			return _tf("ui.bio.chapter.rise", "Rise")
		"bonds":
			return _tf("ui.bio.chapter.bonds", "Bonds")
		"fall":
			return _tf("ui.bio.chapter.fall", "Fall")
		"divine":
			return _tf("ui.bio.chapter.divine", "Divine")
	return _tf("ui.bio.chapter.all", "All")


func _bio_event_icon_id(ev: Dictionary) -> String:
	if bool(ev.get("divine", false)):
		return "seal_thien_dao" if UiSymbols.tex("seal_thien_dao") != null else "badge_star_dao"
	var ch: String = str(ev.get("chapter", "")).to_lower()
	match ch:
		"fall":
			return "badge_cat_death" if UiSymbols.tex("badge_cat_death") != null else "status_warn"
		"bonds":
			return "badge_cat_bond" if UiSymbols.tex("badge_cat_bond") != null else "win_relationships"
		"sect":
			return "win_sect"
		"rise":
			return "badge_cat_realm" if UiSymbols.tex("badge_cat_realm") != null else "badge_combat_jian"
	return "badge_biography_scroll" if UiSymbols.tex("badge_biography_scroll") != null else "badge_cat_era"


func _build_biography(v: Dictionary, g: Control) -> void:
	_bio_row_anchors.clear()
	var pid: String = str(v.get("id", "")).strip_edges()
	var bio: Dictionary = _query_biography(pid)
	if not bio.is_empty():
		_bio_cached_data = bio
	var bio_v2: Dictionary = _query_biography_v2(pid)
	if not bio_v2.is_empty():
		_bio_v2_cached_data = bio_v2
	elif not _bio_v2_cached_data.is_empty() and str(_bio_v2_cached_data.get("person_id", "")).strip_edges() == pid:
		bio_v2 = _bio_v2_cached_data.duplicate(true)
	var alive_flag: bool = bool(bio.get("alive", v.get("alive", true)))
	var ep: Dictionary = Dictionary(bio.get("epitaph", {})) if bio.get("epitaph") is Dictionary else {}
	var has_bio_entries: bool = int(bio.get("total_events", Array(bio.get("events", [])).size())) > 0
	var lineage: Dictionary = Dictionary(bio.get("lineage", {})) if bio.get("lineage") is Dictionary else {}
	var tree_v2: Dictionary = _resolve_lineage_tree_v2(v, lineage, bio_v2)
	var has_tree_relatives: bool = _count_lineage_tree_v2_members(tree_v2) > 0
	if not _bio_lineage_user_toggled:
		_bio_lineage_expanded = has_tree_relatives or not has_bio_entries
	if not _bio_ties_user_toggled:
		_bio_ties_expanded = not has_bio_entries

	# 1. Top Fallen Legend Epitaph Banner when alive == false
	if not alive_flag or not ep.is_empty():
		_build_fallen_epitaph_banner(g, v, bio, ep)

	# 1a/1b. Unified Life Trajectory Card (merges 2-Beat Life Milestone + Active Goal & Route into one
	# clean card without duplicate "Ambition" boxes/headers when both are active & visible).
	if alive_flag:
		_build_life_trajectory_section(g, v, bio, bio_v2)

	# 1c. Structured Memories Timeline (<= 16, localized via ProseComposer)
	_build_memories_timeline_section(g, bio_v2)

	# 2. Clickable 3-Generation Blood & Master-Disciple Lineage Tree (`LineageTreeCanvas`)
	_build_lineage_tree_section(g, v, lineage, bio_v2, tree_v2)

	# 3. Compact collapsible Unrestricted Full Ties List with Pagination (collapsed by default when Biography has entries)
	var all_ties: Array = Array(bio.get("ties", []))
	if all_ties.is_empty() and v.get("person") is Dictionary:
		all_ties = Array((v.get("person") as Dictionary).get("ties", []))
	_build_biography_ties_section(g, all_ties)

	# 4. Scrollable Realm / Life Chapters & Paginated Events (above the fold!)
	_build_biography_chapters_section(g, bio)


func _resolve_agency_readout(v: Dictionary, bio: Dictionary) -> Dictionary:
	if bool(v.get("is_player", false)):
		return {}
	var ar_v: Variant = bio.get("agency_readout", null)
	if not (ar_v is Dictionary) or (ar_v as Dictionary).is_empty():
		ar_v = v.get("agency_readout", null)
	if (not (ar_v is Dictionary) or (ar_v as Dictionary).is_empty()) and v.get("person") is Dictionary:
		ar_v = (v.get("person") as Dictionary).get("agency_readout", null)
	return (ar_v as Dictionary) if (ar_v is Dictionary and not (ar_v as Dictionary).is_empty()) else {}


func _build_life_trajectory_section(parent: Control, v: Dictionary, bio: Dictionary, bio_v2: Dictionary) -> void:
	var ms_v: Variant = bio_v2.get("active_milestone", null)
	var ms: Dictionary = ms_v as Dictionary if ms_v is Dictionary else {}
	var has_ms: bool = not ms.is_empty() and bool(ms.get("active", false)) and bool(ms.get("visible", false))
	var ar: Dictionary = _resolve_agency_readout(v, bio)
	var has_ar: bool = not ar.is_empty()
	var ar_visible: bool = has_ar and bool(ar.get("visible", false))

	if has_ms and ar_visible:
		_build_unified_life_trajectory_card(parent, v, bio, bio_v2, ms, ar)
		return
	if has_ms:
		_build_ambition_v2_strip(parent, v, bio_v2)
	if has_ar:
		_build_ambition_route_inset(parent, v, bio)


func _build_unified_life_trajectory_card(
	parent: Control, v: Dictionary, bio: Dictionary, bio_v2: Dictionary, ms: Dictionary, ar: Dictionary
) -> void:
	var sub_ink := Color("#4E3E2E")
	var inset := _UI.panel(
		parent,
		Illustrated.recess(Color("#EDE1C3"), Color(Illustrated.GILT, 0.85), 1, 7.0 if compact else 8.0, 3),
		"AmbitionRouteInset",
		true
	)
	var col := _UI.vbox(inset, 5, "AmbitionRouteCol", true)

	# Unified Header Row: Icon + "Life Trajectory" + Prominence Badge + [Meddle]
	var hdr_bar := _UI.hbox(col, 6, "AmbitionHeaderBar", true)
	var hdr_flow := _UI.hflow(hdr_bar, 6, 2, "AmbitionHeaderRow")
	hdr_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr_flow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_add_sym_icon(hdr_flow, "badge_star_dao", 16, colourblind, "AmbitionV2Icon")
	var h_lbl_vis := _UI.lbl(
		hdr_flow,
		_tf("ui.char.life_trajectory_header", "Life Trajectory"),
		13 if compact else 14,
		Illustrated.INK,
		false,
		&"HeadingLabel",
		"AmbitionHeaderLabel"
	)
	h_lbl_vis.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_add_prominence_badge(hdr_flow, ar, sub_ink)

	var pid: String = str(v.get("id", bio_v2.get("person_id", ""))).strip_edges()
	var allow_meddle: bool = (_is_observer_context(v) or sandbox_mode) and pid != ""
	if allow_meddle:
		_add_ambition_meddle_button(hdr_bar, v, pid)

	# Sub-row 1: Life Milestone (borderless inner container keeping AmbitionV2* node contract)
	var ms_box := _UI.vbox(col, 3, "AmbitionV2Strip", true)
	var ms_top := _UI.hbox(ms_box, 6, "AmbitionV2TopRow", true)
	var raw_lbl: String = str(ms.get("label", "")).strip_edges()
	var prog: int = maxi(0, int(ms.get("progress", 0)))
	var dur: int = maxi(1, int(ms.get("duration", 4)))
	var prog_s: String = _gl("bio_ambition_progress_fmt", "{prog}/{dur} seasons", {"prog": prog, "dur": dur})
	var base_title: String = raw_lbl if raw_lbl != "" else str(ms.get("kind", "")).replace("_", " ").capitalize()
	var headline_txt: String = _tf("ui.char.life_milestone_fmt", "Life Milestone: {label}", {"label": base_title})
	if not headline_txt.contains("(%d/%d" % [prog, dur]):
		headline_txt = "%s (%s)" % [headline_txt, prog_s]
	else:
		headline_txt = headline_txt.replace("(%d/%d)" % [prog, dur], "(%s)" % prog_s)
	var hl := _UI.wlbl(ms_top, headline_txt, 12 if compact else 13, Illustrated.INK, &"", "AmbitionV2Label", true)
	hl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var intent_txt: String = str(ms.get("intent_text", "")).strip_edges()
	if intent_txt != "":
		_UI.wlbl(ms_box, intent_txt, 12, sub_ink, &"", "AmbitionV2IntentLabel", true)

	_add_ambition_progress_bar(ms_box, prog, dur)

	# Sub-row 2: Active Goal & Route (hidden cleanly whenever BOTH goal and route text are empty)
	var route_sub := _UI.vbox(col, 3, "AmbitionGoalSubRow", true)
	var populated_n: int = _populate_ambition_goal_and_route(route_sub, v, bio, ar, sub_ink)
	if populated_n > 0:
		var rule_sep := _UI.rule(col, Color(Illustrated.SEPIA, 0.45), 1.0, "LifeTrajectoryRule")
		col.move_child(rule_sep, route_sub.get_index())
		var sub_hdr := _UI.wlbl(
			route_sub,
			_tf("ui.char.active_goal_route_label", "Active Goal & Route:"),
			11,
			Illustrated.GILT,
			&"RowLabel",
			"AmbitionGoalSubHeader",
			true
		)
		route_sub.move_child(sub_hdr, 0)
	else:
		col.remove_child(route_sub)
		route_sub.free()


func _add_ambition_meddle_button(parent: Control, v: Dictionary, pid: String) -> void:
	var pname_s: String = str(v.get("name", pid)).strip_edges()
	var med_lbl: String = _gl("bio_meddle_btn", "Intervene")
	if med_lbl.strip_edges().to_lower() == "meddle":
		med_lbl = "Intervene"
	var med_tip: String = _gl("bio_meddle_tip", "Open Thiên Đạo intervention drawer targeted on {name}.", {"name": pname_s})
	var med_btn := _UI.btn(
		parent,
		med_lbl,
		func():
			if _observer_busy:
				return
			meddle_requested.emit(pid),
		"AmbitionMeddleBtn",
		&"",
		Vector2(88, 30),
		med_tip,
		_observer_busy
	)
	_set_btn_icon(med_btn, "seal_thien_dao", 16, colourblind)
	_UI.style_wood_btn(med_btn, true)
	med_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	med_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	med_btn.set_meta(&"_obs_base_disabled", false)
	med_btn.set_meta(&"_obs_base_tip", med_tip)
	med_btn.accessibility_name = "%s %s" % [med_lbl, pname_s]


func _add_ambition_progress_bar(parent: Control, prog: int, dur: int) -> void:
	var bar_bg := PanelContainer.new()
	bar_bg.name = "AmbitionV2ProgressTrack"
	bar_bg.custom_minimum_size = Vector2(0.0, 6.0)
	bar_bg.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_bg.add_theme_stylebox_override(&"panel", _UI.sb(Color("#D4C29A"), Color(Illustrated.SEPIA, 0.65), 1, 2, 0.0, 0.0))
	var pb := ProgressBar.new()
	pb.name = "AmbitionV2ProgressBar"
	pb.min_value = 0.0
	pb.max_value = float(dur)
	pb.value = float(clampi(prog, 0, dur))
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0.0, 6.0)
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pb.add_theme_stylebox_override(&"background", _UI.sb(Color("#D4C29A"), Color.TRANSPARENT, 0, 2, 0.0, 0.0))
	pb.add_theme_stylebox_override(&"fill", _UI.sb(Illustrated.GILT, Color.TRANSPARENT, 0, 2, 0.0, 0.0))
	bar_bg.add_child(pb)
	parent.add_child(bar_bg)


func _add_prominence_badge(hdr_flow: Control, ar: Dictionary, sub_ink: Color) -> void:
	var prom_key: String = str(ar.get("prominence_key", "")).strip_edges()
	if prom_key == "":
		return
	var tier_i: int = int(ar.get("tier", 2))
	var pill_bg: Color = Color("#DFCFA8") if tier_i <= 0 else (Color("#E6DAC0") if tier_i == 1 else Color("#ECE2CA"))
	var pill_bd: Color = (
		Color(Illustrated.GILT, 0.85)
		if tier_i <= 0
		else (Color(Illustrated.SEPIA, 0.75) if tier_i == 1 else Color(Illustrated.SEPIA, 0.55))
	)
	var pill_fg: Color = Illustrated.GILT if tier_i <= 0 else (Illustrated.INK if tier_i == 1 else sub_ink)
	var pill := PanelContainer.new()
	pill.name = "AmbitionProminenceBadge"
	var psb := Illustrated.recess(pill_bg, pill_bd, 1, 3.0, 3)
	psb.content_margin_left = 6.0
	psb.content_margin_right = 6.0
	psb.content_margin_top = 1.0
	psb.content_margin_bottom = 1.0
	_UI.ctl(pill, {"sb": psb, "sfv": Control.SIZE_SHRINK_CENTER})
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.lbl(pill, _t(prom_key), 12, pill_fg, false, &"RowLabel", "AmbitionProminenceLabel")
	hdr_flow.add_child(pill)


func _build_ambition_v2_strip(parent: Control, v: Dictionary, bio_v2: Dictionary) -> void:
	var ms_v: Variant = bio_v2.get("active_milestone", null)
	if not (ms_v is Dictionary):
		return
	var ms: Dictionary = ms_v as Dictionary
	if not bool(ms.get("active", false)) or not bool(ms.get("visible", false)):
		return

	var strip := _UI.panel(
		parent,
		Illustrated.recess(Color("#EDE1C3"), Color(Illustrated.GILT, 0.85), 1, 8.0, 3),
		"AmbitionV2Strip",
		true
	)
	var col := _UI.vbox(strip, 4, "AmbitionV2Col", true)
	var top_row := _UI.hbox(col, 8, "AmbitionV2TopRow", true)
	_add_sym_icon(top_row, "badge_star_dao", 18, colourblind, "AmbitionV2Icon")

	var raw_lbl: String = str(ms.get("label", "")).strip_edges()
	var prog: int = maxi(0, int(ms.get("progress", 0)))
	var dur: int = maxi(1, int(ms.get("duration", 4)))
	var prog_s: String = _gl("bio_ambition_progress_fmt", "{prog}/{dur} seasons", {"prog": prog, "dur": dur})
	var base_title: String = raw_lbl
	if base_title == "":
		base_title = str(ms.get("kind", "")).replace("_", " ").capitalize()
	var headline_txt: String = _tf("ui.char.life_milestone_fmt", "Life Milestone: {label}", {"label": base_title})
	if not headline_txt.contains("(%d/%d" % [prog, dur]):
		headline_txt = "%s (%s)" % [headline_txt, prog_s]
	else:
		headline_txt = headline_txt.replace("(%d/%d)" % [prog, dur], "(%s)" % prog_s)
	var hl := _UI.wlbl(top_row, headline_txt, 13, Illustrated.INK, &"HeadingLabel", "AmbitionV2Label", true)
	hl.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var pid: String = str(v.get("id", bio_v2.get("person_id", ""))).strip_edges()
	var allow_meddle: bool = (_is_observer_context(v) or sandbox_mode) and pid != ""
	if allow_meddle:
		_add_ambition_meddle_button(top_row, v, pid)

	var intent_txt: String = str(ms.get("intent_text", "")).strip_edges()
	if intent_txt != "":
		_UI.wlbl(col, intent_txt, 12, Color("#4E3E2E"), &"", "AmbitionV2IntentLabel", true)

	_add_ambition_progress_bar(col, prog, dur)


func _build_memories_timeline_section(parent: Control, bio_v2: Dictionary) -> void:
	var raw_mems: Array = Array(bio_v2.get("memories", []))
	var cap_n: int = mini(raw_mems.size(), 16)
	var heading_txt: String = _gl("bio_memories_heading", "Memories Timeline ({n}/16)", {"n": cap_n})
	var box: VBoxContainer = section_in(parent, "memories", heading_txt, true, "badge_biography_scroll")
	box.get_parent().name = "MemoriesTimelineInset"

	if cap_n <= 0:
		_UI.wlbl(
			box,
			_gl("bio_memories_empty", "No formative memories recorded yet."),
			12,
			Color(Illustrated.INK, 0.74),
			&"RowLabel",
			"MemoriesEmptyLabel",
			true
		)
		return

	for i in cap_n:
		var mv: Variant = raw_mems[i]
		if not (mv is Dictionary):
			continue
		var mem: Dictionary = mv as Dictionary
		var row := _UI.hbox(box, 6, "MemoryRow_%d" % i, true)
		var yr_i: int = int(mem.get("yr", 1200))
		var sea_lbl: String = str(mem.get("season_label", "")).strip_edges()
		if sea_lbl == "":
			sea_lbl = _bio_season_label(int(mem.get("s", 0)))
		var stamp: String = "Y%d %s" % [yr_i, sea_lbl]
		var yr_l := _UI.lbl(row, stamp, 11, Illustrated.GILT, false, &"HeadingLabel")
		yr_l.custom_minimum_size = Vector2(82.0, 0.0)
		yr_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		var mkind: String = str(mem.get("kind", "")).strip_edges()
		var ic_id: String = _memory_kind_icon_id(mkind)
		_add_sym_icon(row, ic_id, 16, colourblind, "MemoryIcon_%d" % i)

		var txt: String = str(mem.get("text", "")).strip_edges()
		if txt == "":
			txt = mkind.replace("_", " ").capitalize()
		var tl := _UI.wlbl(row, txt, 12, Illustrated.INK, &"", "MemoryText_%d" % i, true)
		tl.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _build_fallen_epitaph_banner(parent: Control, v: Dictionary, bio: Dictionary, ep: Dictionary) -> void:
	var banner := _UI.panel(
		parent,
		_UI.sb(Color("#24150E"), Illustrated.BRASS, 2, 4, 12.0, 8.0),
		"FallenEpitaphBanner",
		true
	)
	var row := _UI.hbox(banner, 10, "FallenEpitaphRow", true)
	var mem_tex: Texture2D = UiSymbols.tex("badge_memorial_tablet")
	if mem_tex == null:
		mem_tex = UiSymbols.tex("win_codex")
	if mem_tex != null:
		var mic := _UI.tex_rect(
			row, mem_tex, Vector2(28, 28), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "FallenEpitaphIcon"
		)
		mic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mic.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var col := _UI.vbox(row, 3, "FallenEpitaphText", true)
	var nm: String = str(bio.get("name", v.get("name", "")))
	var life_yrs: int = int(roundf(float(ep.get("lifespan_years", bio.get("age", v.get("age", 0.0))))))
	var peak_lbl: String = str(ep.get("peak_realm_label", bio.get("realm_label", v.get("realm_label", ""))))
	var death_yr: int = int(ep.get("death_year", -1))
	var head_parts: PackedStringArray = PackedStringArray([nm])
	if life_yrs > 0:
		head_parts.append(_tf("ui.bio.epitaph_lived", "Lived {n} Years", {"n": life_yrs}))
	if peak_lbl != "":
		head_parts.append(_tf("ui.bio.epitaph_peak", "Peak: {r}", {"r": peak_lbl}))
	if death_yr >= 0:
		head_parts.append(_tf("ui.bio.epitaph_died_year", "Fell Y{y}", {"y": death_yr}))
	_UI.wlbl(col, " · ".join(head_parts), 14, Illustrated.BONE, &"WoodHeading", "FallenEpitaphHeading", true)

	var detail_flow := _UI.hflow(col, 8, 2, "FallenEpitaphDetails")
	var cause_s: String = str(ep.get("death_cause", "")).strip_edges()
	if cause_s != "":
		_UI.lbl(
			detail_flow,
			_tf("ui.bio.epitaph_cause", "Cause: {c}", {"c": cause_s.replace("_", " ")}),
			12,
			Color("#E8C89E"),
			false,
			&"WoodRowLabel"
		)
	var killer_id: String = str(ep.get("killer_id", "")).strip_edges()
	var killer_name: String = str(ep.get("killer_name", killer_id)).strip_edges()
	if killer_id != "":
		_UI.lbl(detail_flow, _tf("ui.bio.epitaph_slain_by", "Slain by:"), 12, Color("#E88A78"), false, &"WoodRowLabel")
		var kbtn := _UI.link(
			detail_flow,
			killer_name,
			func(): open_requested.emit("person", killer_id, ""),
			"EpitaphKillerLink_" + killer_id
		)
		LinkStyle.apply(kbtn, "person", "hostile", "wood")
		TooltipLayer.set_tip(kbtn, killer_name)

	var relics: Array = Array(ep.get("relics_held", []))
	if not relics.is_empty():
		var r_names: PackedStringArray = PackedStringArray()
		for raw_r in relics:
			if raw_r is Dictionary:
				r_names.append(str((raw_r as Dictionary).get("name", (raw_r as Dictionary).get("item_id", ""))))
		if not r_names.is_empty():
			_UI.wlbl(
				col,
				_tf("ui.bio.epitaph_relics", "Relics Held: {list}", {"list": ", ".join(r_names)}),
				12,
				Illustrated.BRASS,
				&"WoodRowLabel",
				"FallenEpitaphRelics",
				true
			)


func _build_ambition_route_inset(parent: Control, v: Dictionary, bio: Dictionary) -> void:
	var ar: Dictionary = _resolve_agency_readout(v, bio)
	if ar.is_empty():
		return
	var inset := _UI.panel(
		parent,
		Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 7.0 if compact else 8.0, 3),
		"AmbitionRouteInset",
		true
	)
	var col := _UI.vbox(inset, 4, "AmbitionRouteCol", true)
	var header_txt: String = _t("ui.char.ambition_header")
	var sub_ink := Color("#4E3E2E")

	if not bool(ar.get("visible", false)):
		var h_lbl := _UI.wlbl(col, header_txt, 13 if compact else 14, Illustrated.INK, &"HeadingLabel", "AmbitionHeaderLabel", true)
		h_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var v_key: String = str(ar.get("veiled_key", "ui.char.ambition_veiled")).strip_edges()
		if v_key == "":
			v_key = "ui.char.ambition_veiled"
		var veiled_txt: String = _t(v_key)
		var veiled_rt := _UI.rtl(
			col, "[i]%s[/i]" % veiled_txt, sub_ink, 12 if compact else 13, "AmbitionVeiledLabel", true
		)
		veiled_rt.add_theme_font_size_override(&"italics_font_size", 12 if compact else 13)
		return

	var hdr_flow := _UI.hflow(col, 6, 2, "AmbitionHeaderRow")
	hdr_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var h_lbl_vis := _UI.lbl(hdr_flow, header_txt, 13 if compact else 14, Illustrated.INK, false, &"HeadingLabel", "AmbitionHeaderLabel")
	h_lbl_vis.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_add_prominence_badge(hdr_flow, ar, sub_ink)
	_populate_ambition_goal_and_route(col, v, bio, ar, sub_ink)


func _populate_ambition_goal_and_route(
	col: Control, v: Dictionary, bio: Dictionary, ar: Dictionary, sub_ink: Color
) -> int:
	var added: int = 0
	var goal_lbl_s: String = str(ar.get("goal_label", "")).strip_edges()
	if goal_lbl_s != "":
		var gl := _UI.wlbl(
			col,
			_t("ui.char.ambition_goal_label", {"goal": goal_lbl_s}),
			13,
			Illustrated.INK,
			&"",
			"AmbitionGoalLabel",
			true
		)
		gl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		added += 1

	var goal_desc_s: String = str(ar.get("goal_desc", "")).strip_edges()
	if goal_desc_s != "":
		var gdl := _UI.wlbl(col, goal_desc_s, 12, sub_ink, &"", "AmbitionGoalDescLabel", true)
		gdl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		added += 1

	var travel_d: Dictionary = Dictionary(ar.get("travel", {})) if ar.get("travel") is Dictionary else {}
	if bool(travel_d.get("active", false)):
		var orig_s: String = str(travel_d.get("origin_name", travel_d.get("origin_id", ""))).strip_edges()
		var dest_s: String = str(travel_d.get("dest_name", travel_d.get("dest_id", ""))).strip_edges()
		var eta_i: int = int(travel_d.get("eta_seasons", 0))
		var route_txt: String = (
			_t("ui.char.ambition_route_one", {"origin": orig_s, "dest": dest_s})
			if eta_i <= 1
			else _t("ui.char.ambition_route_label", {"origin": orig_s, "dest": dest_s, "eta": eta_i})
		)
		var route_row := _UI.hbox(col, 8, "AmbitionRouteRow", true)
		var rl := _UI.wlbl(route_row, route_txt, 13, Illustrated.INK, &"", "AmbitionRouteLabel", true)
		rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		added += 1

		var pid: String = str(v.get("id", bio.get("id", ""))).strip_edges()
		if _is_observer_context(v) and pid != "":
			var pname_s: String = str(v.get("name", bio.get("name", pid))).strip_edges()
			var loc_lbl: String = _tf("ui.char.btn_locate", "Locate")
			var loc_tip: String = _tf(
				"ui.char.btn_locate_tip",
				"Center the map on {name}'s current route step",
				{"name": pname_s}
			)
			var loc_btn := _UI.btn(
				route_row,
				loc_lbl,
				func():
					if _observer_busy:
						return
					observer_locate_requested.emit(pid),
				"AmbitionLocateBtn",
				&"",
				Vector2(68, 32),
				loc_tip,
				_observer_busy
			)
			var loc_ic: String = "win_places" if UiSymbols.tex("win_places") != null else "badge_cat_travel"
			_set_btn_icon(loc_btn, loc_ic, 14, colourblind)
			_UI.style_wood_btn(loc_btn, true)
			loc_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
			loc_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			loc_btn.set_meta(&"_obs_base_disabled", false)
			loc_btn.set_meta(&"_obs_base_tip", loc_tip)
			loc_btn.accessibility_name = "%s %s" % [loc_lbl, pname_s]
	else:
		var p_dict: Dictionary = Dictionary(v.get("person", {})) if v.get("person") is Dictionary else {}
		var place_s: String = str(bio.get("location_name", "")).strip_edges()
		if place_s == "":
			place_s = str(v.get("location_name", "")).strip_edges()
		if place_s == "":
			place_s = str(p_dict.get("place_name", p_dict.get("where", ""))).strip_edges()
		if place_s == "":
			place_s = str(v.get("where", "")).strip_edges()
		if place_s != "":
			var sl := _UI.wlbl(
				col,
				_t("ui.char.ambition_stationary", {"place": place_s}),
				13,
				sub_ink,
				&"",
				"AmbitionRouteLabel",
				true
			)
			sl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			added += 1
	return added


func _count_lineage_members(lineage: Dictionary) -> int:
	var n: int = 0
	for k in ["grandparents", "parents", "children", "grandchildren", "disciples", "granddisciples"]:
		n += Array(lineage.get(k, [])).size()
	for single_k in ["grandmaster", "master"]:
		var d: Variant = lineage.get(single_k, null)
		if d is Dictionary and not (d as Dictionary).is_empty():
			n += 1
	return n


func _resolve_lineage_tree_v2(v: Dictionary, legacy_lineage: Dictionary, bio_v2: Dictionary) -> Dictionary:
	var tv: Variant = bio_v2.get("lineage_tree", null)
	if tv is Dictionary and not (tv as Dictionary).is_empty():
		var td: Dictionary = (tv as Dictionary).duplicate(true)
		var subj_v: Variant = td.get("subject", null)
		if not (subj_v is Dictionary) or (subj_v as Dictionary).is_empty():
			td["subject"] = _subject_tree_stub_from_view(v)
		return td
	# Defensive bridge from legacy 2-gen `bio.lineage` shape when `bio_v2` is absent.
	var gm_d: Dictionary = Dictionary(legacy_lineage.get("grandmaster", {})) if legacy_lineage.get("grandmaster") is Dictionary else {}
	var m_d: Dictionary = Dictionary(legacy_lineage.get("master", {})) if legacy_lineage.get("master") is Dictionary else {}
	return {
		"subject": _subject_tree_stub_from_view(v),
		"lineage": {},
		"su_mon_lineage": {},
		"bonus": {"cult_bonus": 0.0, "bt_bonus": 0.0},
		"blood": {
			"grandparents": Array(legacy_lineage.get("grandparents", [])).duplicate(true),
			"parents": Array(legacy_lineage.get("parents", [])).duplicate(true),
			"siblings": Array(legacy_lineage.get("siblings", [])).duplicate(true),
			"children": Array(legacy_lineage.get("children", [])).duplicate(true),
			"grandchildren": Array(legacy_lineage.get("grandchildren", [])).duplicate(true),
		},
		"su_mon": {
			"grandmasters": [gm_d.duplicate(true)] if not gm_d.is_empty() else [],
			"masters": [m_d.duplicate(true)] if not m_d.is_empty() else [],
			"disciples": Array(legacy_lineage.get("disciples", [])).duplicate(true),
			"granddisciples": Array(legacy_lineage.get("granddisciples", [])).duplicate(true),
		},
	}


func _subject_tree_stub_from_view(v: Dictionary) -> Dictionary:
	var sid: String = str(v.get("id", "")).strip_edges()
	if sid == "":
		return {}
	return {
		"id": sid,
		"name": str(v.get("name", sid)),
		"alive": bool(v.get("alive", true)),
		"realm_index": _resolve_realm_index(v),
		"realm_label": str(v.get("realm_label", "")),
		"sect_name": str(v.get("sect_name", "")),
		"portrait": v.get("portrait", {}),
	}


static func _count_lineage_tree_v2_members(tree_v2: Dictionary) -> int:
	var n: int = 0
	var b: Dictionary = tree_v2.get("blood", {}) as Dictionary if tree_v2.get("blood") is Dictionary else {}
	for bk in ["grandparents", "parents", "siblings", "children", "grandchildren"]:
		n += Array(b.get(bk, [])).size()
	var sm: Dictionary = tree_v2.get("su_mon", {}) as Dictionary if tree_v2.get("su_mon") is Dictionary else {}
	for sk in ["grandmasters", "masters", "disciples", "granddisciples"]:
		n += Array(sm.get(sk, [])).size()
	return n


func _build_lineage_tree_section(
	parent: Control, v: Dictionary, lineage: Dictionary, bio_v2: Dictionary = {}, tree_v2: Dictionary = {}
) -> void:
	var eff_tree: Dictionary = tree_v2 if not tree_v2.is_empty() else _resolve_lineage_tree_v2(v, lineage, bio_v2)
	var lin_count: int = _count_lineage_tree_v2_members(eff_tree)
	# Use generation-agnostic `ui.bio.lineage.title` ("Lineage & Disciple Tree" / "Gia Phả & Sư Đồ Truyền Thừa")
	# so 4- or 5-generation trees never display an inaccurate "3-Generation" / "TAM ĐẠI" heading.
	var heading_txt: String = _tf("ui.bio.lineage.title", "Lineage & Disciple Tree")
	if lin_count > 0:
		heading_txt = "%s (%d)" % [heading_txt, lin_count]
	if not _bio_lineage_expanded:
		var bar_panel := _UI.panel(
			parent,
			Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.8), 1, 6.0, 2),
			"LineageTreeInset",
			true
		)
		var hrow := _UI.hbox(bar_panel, 8, "LineageCollapsedRow", true)
		_add_sym_icon(hrow, "win_relationships", 15, colourblind, "LineageIcon")
		var hlbl := _UI.lbl(hrow, heading_txt, 13, Illustrated.INK, false, &"HeadingLabel", "", true)
		hlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var tog_c := _UI.btn(
			hrow,
			_tf("ui.bio.show_lineage_short", "Expand"),
			func():
				_bio_lineage_user_toggled = true
				_bio_lineage_expanded = true
				super.show_view(view, "", _event_locked),
			"LineageTreeToggleBtn",
			&"",
			Vector2(72, 24)
		)
		_UI.style_wood_btn(tog_c, true)
		TooltipLayer.set_tip(tog_c, heading_txt)
		return

	var box: VBoxContainer = section_in(parent, "lineage", heading_txt, true, "win_relationships")
	box.get_parent().name = "LineageTreeInset"

	# Optional Dao Lineage header pill (renown & inheritable bonuses)
	var dao_lin_v: Variant = bio_v2.get("dao_lineage", eff_tree.get("lineage", {}))
	var dao_lin: Dictionary = dao_lin_v as Dictionary if dao_lin_v is Dictionary else {}
	if dao_lin.is_empty():
		var sm_lin_v: Variant = bio_v2.get("su_mon_lineage", eff_tree.get("su_mon_lineage", {}))
		if sm_lin_v is Dictionary:
			dao_lin = sm_lin_v as Dictionary
	if not dao_lin.is_empty():
		var lin_nm: String = str(dao_lin.get("name", dao_lin.get("id", ""))).strip_edges()
		if lin_nm != "":
			var bonus_d: Dictionary = (
				bio_v2.get("lineage_bonus", eff_tree.get("bonus", {})) as Dictionary
				if bio_v2.get("lineage_bonus", eff_tree.get("bonus", {})) is Dictionary
				else {}
			)
			var cult_p: int = int(roundf(float(bonus_d.get("cult_bonus", dao_lin.get("cult_bonus", 0.0))) * 100.0))
			var bt_p: int = int(roundf(float(bonus_d.get("bt_bonus", dao_lin.get("bt_bonus", 0.0))) * 100.0))
			var ren_i: int = int(roundf(float(dao_lin.get("renown_points", dao_lin.get("renown", 0)))))
			var lin_pill := _UI.panel(
				box,
				_UI.sb(Color("#EDE2C8"), Color(Illustrated.GILT, 0.8), 1, 3, 8.0, 3.0),
				"DaoLineageHeaderPill"
			)
			var lprow := _UI.hflow(lin_pill, 6, 2)
			_add_sym_icon(lprow, "badge_star_dao", 14, colourblind, "DaoLineageIcon")
			_UI.wlbl(
				lprow,
				_gl(
					"bio_lineage_dao_header",
					"Dao Lineage: {name} · Renown {renown} · +{cult}% Cult / +{bt}% Bt",
					{"name": lin_nm, "renown": ren_i, "cult": cult_p, "bt": bt_p}
				),
				12,
				Illustrated.GILT,
				&"RowLabel",
				"DaoLineageHeaderLabel",
				true
			)
			if bool(dao_lin.get("blessed", false)):
				var b_tag := _UI.panel(lprow, _UI.sb(Color("#4D301C"), Illustrated.BRASS, 1, 3, 6.0, 1.0))
				_UI.lbl(b_tag, _gl("lineage_blessed_tag", "Blessed"), 10, Illustrated.BONE, false, &"WoodLabel")

	# Top toolbar: filter pills (All / Bloodline / Master-Disciple) left-aligned + Collapse toggle right-aligned
	var ctrl_row := _UI.hbox(box, 6, "LineageTreeControls", true)
	var filter_flow := _UI.hflow(ctrl_row, 6, 4, "LineageFilterFlow")
	filter_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var tree_canvas: Control = _LineageTreeCanvas.new()
	tree_canvas.name = "LineageTreeCanvas"
	var filter_specs := [
		["all", _gl("bio_lineage_mode_all", "All")],
		["blood", _gl("bio_lineage_mode_blood", "Bloodline")],
		["su_mon", _gl("bio_lineage_mode_sumon", "Master-Disciple")],
	]
	var filter_btns: Dictionary = {}
	for fs in filter_specs:
		var fid: String = str(fs[0])
		var flbl: String = str(fs[1])
		var fb := _UI.btn(
			filter_flow,
			flbl,
			func():
				_bio_lineage_filter_mode = fid
				tree_canvas.set_filter_mode(fid)
				for k in filter_btns:
					var b2: Button = filter_btns[k] as Button
					if b2 != null and is_instance_valid(b2):
						b2.button_pressed = (str(k) == fid)
						_UI.style_active_tab(b2, str(k) == fid, true),
			"LineageFilterBtn_" + fid,
			&"",
			Vector2(0, 26)
		)
		fb.toggle_mode = true
		fb.button_pressed = (_bio_lineage_filter_mode == fid)
		_UI.style_active_tab(fb, _bio_lineage_filter_mode == fid, true)
		fb.add_theme_font_size_override(&"font_size", 11)
		filter_btns[fid] = fb

	var tog := _UI.btn(
		ctrl_row,
		_tf("ui.bio.hide_lineage", "Collapse Lineage Tree"),
		func():
			_bio_lineage_user_toggled = true
			_bio_lineage_expanded = false
			super.show_view(view, "", _event_locked),
		"LineageTreeToggleBtn",
		&"",
		Vector2(0, 26)
	)
	tog.size_flags_horizontal = Control.SIZE_SHRINK_END
	tog.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_UI.style_wood_btn(tog, true)
	TooltipLayer.set_tip(tog, heading_txt)

	# Procedural clickable 3-Gen LineageTreeCanvas forwarding person_clicked -> open_requested
	tree_canvas.set_lineage_tree(eff_tree, _loc())
	tree_canvas.set_filter_mode(_bio_lineage_filter_mode)
	var subj_pid: String = str(v.get("id", "")).strip_edges()
	tree_canvas.person_clicked.connect(
		func(target_pid: String):
			if target_pid != "" and target_pid != subj_pid:
				open_requested.emit("person", target_pid, "")
	)
	box.add_child(tree_canvas)
	var is_vi_lin: bool = _loc().active_locale().strip_edges().to_lower().begins_with("vi") if _loc() != null else false
	var lin_key_txt: String = (
		"Chú giải: nét liền = huyết mạch · nét đứt = sư môn · viền mờ = đã quy tiên"
		if is_vi_lin
		else "Key: solid = bloodline · dashed = master-disciple · faded ring = fallen"
	)
	var lin_key_lbl := _UI.wlbl(box, lin_key_txt, 10, Illustrated.GILT, &"RowLabel", "LineageTreeMiniLegend", true)
	lin_key_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _add_lineage_stub_row(parent: Control, label: String, stubs: Array) -> void:
	var row := _UI.hflow(parent, 6, 2)
	var lbl := _UI.lbl(row, label + ":", 12, Illustrated.GILT, false, &"RowLabel")
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for raw_s in stubs:
		if not (raw_s is Dictionary):
			continue
		var st: Dictionary = raw_s as Dictionary
		var sid: String = str(st.get("id", "")).strip_edges()
		if sid == "":
			continue
		var snm: String = str(st.get("name", sid))
		if not bool(st.get("alive", true)):
			snm += " (%s)" % _t("ui.outliner.died")
		var btn := _UI.link(
			row,
			snm,
			func(): open_requested.emit("person", sid, ""),
			"LineageLink_" + sid
		)
		_apply_paper_person_link(btn, "friendly")
		var tip_parts: PackedStringArray = PackedStringArray()
		var rlbl: String = str(st.get("realm_label", "")).strip_edges()
		if rlbl != "":
			tip_parts.append(rlbl)
		var sname: String = str(st.get("sect_name", "")).strip_edges()
		if sname != "":
			tip_parts.append(sname)
		TooltipLayer.set_tip(btn, {"title": snm, "summary": " · ".join(tip_parts)})


func _build_biography_ties_section(parent: Control, all_ties: Array) -> void:
	var total_ties: int = all_ties.size()
	var ties_heading: String = _tf("ui.bio.all_ties_heading", "Ties ({n})", {"n": total_ties})
	if not _bio_ties_expanded:
		var bar_panel := _UI.panel(
			parent,
			Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.8), 1, 6.0, 2),
			"BiographyTiesInset",
			true
		)
		var hrow := _UI.hbox(bar_panel, 8, "BioTiesCollapsedRow", true)
		_add_sym_icon(hrow, "win_relationships", 15, colourblind, "BioTiesIcon")
		var hlbl := _UI.lbl(hrow, ties_heading, 13, Illustrated.INK, false, &"HeadingLabel", "", true)
		hlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var tog_c := _UI.btn(
			hrow,
			_tf("ui.bio.show_ties_short", "Expand"),
			func():
				_bio_ties_user_toggled = true
				_bio_ties_expanded = true
				super.show_view(view, "", _event_locked),
			"BiographyTiesToggleBtn",
			&"",
			Vector2(72, 24)
		)
		_UI.style_wood_btn(tog_c, true)
		TooltipLayer.set_tip(tog_c, _tf("ui.bio.ties_toggle_tip", "Show or hide this cultivator's relationships and ties."))
		return

	var box: VBoxContainer = Illustrated.inset(
		parent,
		ties_heading,
		true,
		"win_relationships"
	)
	box.get_parent().name = "BiographyTiesInset"
	var tog := _UI.btn(
		box,
		_tf("ui.bio.hide_ties", "Collapse Ties"),
		func():
			_bio_ties_user_toggled = true
			_bio_ties_expanded = false
			super.show_view(view, "", _event_locked),
		"BiographyTiesToggleBtn",
		&"",
		Vector2(0, 24)
	)
	_UI.style_wood_btn(tog, true)
	TooltipLayer.set_tip(tog, _tf("ui.bio.ties_toggle_tip", "Show or hide this cultivator's relationships and ties."))
	if total_ties == 0:
		line(_t("ui.fight.none"), box)
		return
	var total_tpages: int = int(ceili(float(total_ties) / float(_bio_ties_page_size)))
	_bio_ties_page = clampi(_bio_ties_page, 1, maxi(1, total_tpages))
	var start_i: int = (_bio_ties_page - 1) * _bio_ties_page_size
	var end_i: int = mini(total_ties, start_i + _bio_ties_page_size)
	for i in range(start_i, end_i):
		if not (all_ties[i] is Dictionary):
			continue
		var t: Dictionary = all_ties[i] as Dictionary
		var trow := _UI.hbox(box, 6, "", true)
		var kinds: Array = Array(t.get("kinds", []))
		if not kinds.is_empty():
			_add_sym_icon(trow, "tie:" + str(kinds[0]).to_lower(), 15, colourblind, "BioTieIcon")
		var ktxt: String = ", ".join(kinds.map(func(k): return _localize_tie_kind(str(k))))
		_UI.lbl(trow, ktxt + ":", 12, Illustrated.GILT, false, &"RowLabel")
		var tid: String = str(t.get("partner_id", ""))
		var tnm: String = str(t.get("partner", tid))
		if t.has("partner_alive") and not bool(t.get("partner_alive", true)):
			tnm += " (%s)" % _t("ui.outliner.died")
		var tbtn := _UI.link(
			trow,
			tnm,
			func(): open_requested.emit("person", tid, ""),
			"BioTieLink_" + tid
		)
		_apply_paper_person_link(tbtn, _tie_link_variant(kinds))
		var rlbl: String = str(t.get("partner_realm_label", "")).strip_edges()
		if rlbl != "":
			_UI.lbl(trow, rlbl, 11, Color(Illustrated.INK, 0.72), false, &"RowLabel")
		TooltipLayer.set_tip(tbtn, {"title": tnm, "summary": ktxt})
	if total_tpages > 1:
		var p_row := _UI.hbox(box, 8, "BioTiesPagination", true)
		var tp_prev := _UI.btn(
			p_row,
			_tf("ui.legends.prev", "Prev"),
			func():
				_bio_ties_page = maxi(1, _bio_ties_page - 1)
				super.show_view(view, "", _event_locked),
			"BioTiesPrevBtn",
			&"",
			Vector2(64, 24),
			null,
			_bio_ties_page <= 1
		)
		_UI.style_wood_btn(tp_prev, true)
		var tp_lbl := _UI.lbl(
			p_row,
			"%d / %d" % [_bio_ties_page, total_tpages],
			12,
			Illustrated.INK,
			false,
			&"RowLabel",
			"BioTiesPageLabel",
			true
		)
		tp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var tp_next := _UI.btn(
			p_row,
			_tf("ui.legends.next", "Next"),
			func():
				_bio_ties_page = mini(total_tpages, _bio_ties_page + 1)
				super.show_view(view, "", _event_locked),
			"BioTiesNextBtn",
			&"",
			Vector2(64, 24),
			null,
			_bio_ties_page >= total_tpages
		)
		_UI.style_wood_btn(tp_next, true)


func _build_biography_chapters_section(parent: Control, bio: Dictionary) -> void:
	var total_ev: int = int(bio.get("total_events", 0))
	var bio_sec_ic: String = "badge_biography_scroll" if UiSymbols.tex("badge_biography_scroll") != null else "badge_cat_era"
	var box: VBoxContainer = section_in(
		parent,
		"biography_chapters",
		_tf("ui.bio.life_biography_heading", "Life Biography ({n})", {"n": total_ev}),
		true,
		bio_sec_ic
	)
	box.get_parent().name = "BiographyEventsInset"

	# Top toolbar: Pinned Fast-Forward "+N new entries" badge + Search input + Search button
	var top_bar := _UI.hbox(box, 6, "BioToolbar", true)
	var search_le := LineEdit.new()
	search_le.name = "BioSearchInput"
	search_le.text = _bio_search_query
	search_le.placeholder_text = _tf("ui.bio.search_placeholder", "Search biography...")
	search_le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_le.custom_minimum_size = Vector2(180.0, 28.0)
	search_le.clear_button_enabled = true
	TooltipLayer.set_tip(search_le, _tf("ui.bio.search_tip", "Filter biography entries (diacritic-insensitive)."))
	search_le.text_submitted.connect(
		func(txt: String):
			_bio_search_query = txt.strip_edges()
			_bio_page = 1
			_bio_pinned_event_id = ""
			_reload_biography_tab(false)
	)
	search_le.text_changed.connect(
		func(txt: String):
			if txt.strip_edges() == "" and _bio_search_query != "":
				_bio_search_query = ""
				_bio_page = 1
				_bio_pinned_event_id = ""
				_reload_biography_tab(false)
	)
	top_bar.add_child(search_le)

	var search_go := _UI.btn(
		top_bar,
		_tf("ui.common.search", "Search"),
		func():
			_bio_search_query = search_le.text.strip_edges()
			_bio_page = 1
			_bio_pinned_event_id = ""
			_reload_biography_tab(false),
		"BioSearchBtn",
		&"",
		Vector2(66, 28)
	)
	_UI.style_wood_btn(search_go, true)
	TooltipLayer.set_tip(search_go, _tf("ui.bio.search_tip", "Filter biography entries (diacritic-insensitive)."))

	var new_btn := _UI.btn(
		top_bar,
		_tf("ui.legends.new_entries_badge", "+{n} new entries", {"n": _bio_new_entries}),
		func():
			_bio_new_entries = 0
			_bio_pinned_event_id = ""
			_bio_pinned_scroll_y = 0
			_bio_page = 1
			_reload_biography_tab(true),
		"BioNewEntriesBadge",
		&"",
		Vector2(0, 28)
	)
	new_btn.visible = _bio_new_entries > 0
	_UI.style_tab_active(new_btn, true, 8.0, 2.0, true)
	TooltipLayer.set_tip(new_btn, _tf("ui.legends.new_entries_tip", "Refresh and jump to the latest biography entries."))

	# Chapter Filter Chips (All, Youth, Sect, Rise, Bonds, Fall, Divine)
	var ch_flow := _UI.hflow(box, 5, 3, "BioChapterFilters")
	for cid in ["all", "youth", "sect", "rise", "bonds", "fall", "divine"]:
		var is_act: bool = _bio_chapter_filter == cid
		var cb := _UI.btn(
			ch_flow,
			_bio_chapter_label(cid),
			func():
				_bio_chapter_filter = cid
				_bio_page = 1
				_bio_pinned_event_id = ""
				_reload_biography_tab(false),
			"BioFilter_" + cid,
			&"",
			Vector2(0, 24)
		)
		_UI.style_tab_active(cb, is_act, 7.0, 2.0, true)
		TooltipLayer.set_tip(cb, _bio_chapter_label(cid))

	# Grouped Realm / Life Chapter Event Rows
	var events: Array = Array(bio.get("events", []))
	if events.is_empty():
		line(_tf("ui.bio.empty_events", "No biography records match this filter."), box)
	else:
		var last_chapter: String = ""
		for raw_ev in events:
			if not (raw_ev is Dictionary):
				continue
			var ev: Dictionary = raw_ev as Dictionary
			var ch_id: String = str(ev.get("chapter", "youth"))
			var ch_lbl: String = str(ev.get("chapter_label", _bio_chapter_label(ch_id)))
			if ch_id != last_chapter:
				last_chapter = ch_id
				var div_box := _UI.hbox(box, 6, "ChapterDivider_" + ch_id, true)
				_UI.lbl(div_box, ch_lbl.to_upper(), 11, Illustrated.GILT, false, &"HeadingLabel")
				_UI.rule(div_box, Color(Illustrated.BRASS_DIM, 0.55), 1.0)
			var ev_id: String = str(ev.get("id", ""))
			var erow := _UI.vbox(box, 2, "BioEventRow_" + (ev_id if ev_id != "" else str(_bio_row_anchors.size())), true)
			if ev_id != "":
				_bio_row_anchors[ev_id] = erow
			var line_row := _UI.hbox(erow, 6, "", true)
			var date_txt: String = "Y%d %s" % [int(ev.get("year", 0)), _bio_season_label(int(ev.get("season", 0)))]
			_UI.lbl(line_row, date_txt, 12, Illustrated.GILT, false, &"RowLabel")
			_add_sym_icon(line_row, _bio_event_icon_id(ev), 14, colourblind, "BioEvIcon")
			_UI.wlbl(line_row, str(ev.get("text", "")), 13, Illustrated.INK, &"", "", true)

			var cause_ref: String = str(ev.get("cause_ref", "")).strip_edges()
			var intervention_id: String = str(ev.get("intervention_id", "")).strip_edges()
			var is_divine_ev: bool = bool(ev.get("divine", false)) or cause_ref.begins_with("div:") or intervention_id != ""
			var crumb: Dictionary = (
				(ev.get("cause_breadcrumb") as Dictionary)
				if ev.get("cause_breadcrumb") is Dictionary
				else {}
			)
			if cause_ref != "" or is_divine_ev:
				var sub_row := _UI.hflow(erow, 8, 2)
				if is_divine_ev:
					var ripple_ref: String = cause_ref if cause_ref != "" else (intervention_id if intervention_id != "" else ev_id)
					var hand_lbl: String = _tf("ui.god.caused_by_hand", _tf("ui.bio.divine_ripple", "Caused by your hand"))
					var hand_btn := _UI.btn(
						sub_row,
						hand_lbl,
						func(): open_ripple_requested.emit(ripple_ref),
						"BioDivineRipple_" + (ripple_ref if ripple_ref != "" else str(_bio_row_anchors.size())),
						&"",
						Vector2(0.0, 22.0),
						{
							"title": hand_lbl,
							"summary": str(crumb.get("text", ripple_ref)) if ripple_ref != "" else hand_lbl,
						},
						false,
						11
					)
					var seal_ic: String = "seal_thien_dao" if UiSymbols.tex("seal_thien_dao") != null else "badge_star_dao"
					_set_btn_icon(hand_btn, seal_ic, 13, colourblind)
					var hand_norm := _UI.sb(Color(Illustrated.PAPER_TILE, 0.92), Color(Illustrated.BRASS, 0.78), 1, 3, 6.0, 1.0)
					var hand_hov := _UI.sb(Color("#EDE0C2"), Illustrated.GILT, 1, 3, 6.0, 1.0)
					_UI.apply_btn_styles(hand_btn, hand_norm, hand_hov, hand_hov, null, true)
					for cname in [&"font_color", &"font_focus_color", &"font_hover_color", &"font_pressed_color"]:
						hand_btn.add_theme_color_override(cname, Illustrated.GILT if cname == &"font_color" else Illustrated.INK)
					hand_btn.accessibility_name = hand_lbl
				if cause_ref != "":
					var why_b := _UI.link(
						sub_row,
						_tf("ui.bio.why_link", "Why?"),
						func(): cause_ref_clicked.emit(cause_ref, crumb),
						"BioCauseRef_" + cause_ref
					)
					_apply_paper_person_link(why_b, "neutral")
					var crumb_txt: String = str(crumb.get("text", cause_ref))
					TooltipLayer.set_tip(
						why_b,
						{"title": _tf("ui.legends.why_happened", "Why did this happen?"), "summary": crumb_txt}
					)

	# Event Pagination Controls
	var cur_p: int = maxi(1, int(bio.get("page", _bio_page)))
	var tot_p: int = int(bio.get("total_pages", 0))
	if tot_p > 1:
		var pag := _UI.hbox(box, 8, "BioEventsPagination", true)
		var bp_prev := _UI.btn(
			pag,
			_tf("ui.legends.prev", "Prev"),
			func():
				_bio_page = maxi(1, cur_p - 1)
				_bio_pinned_event_id = ""
				_reload_biography_tab(false),
			"BioPrevPageBtn",
			&"",
			Vector2(72, 26),
			null,
			cur_p <= 1
		)
		_UI.style_wood_btn(bp_prev, true)
		var bp_lbl := _UI.lbl(
			pag,
			_tf("ui.bio.page_of", "Page {p} of {t}", {"p": cur_p, "t": tot_p}),
			12,
			Illustrated.INK,
			false,
			&"RowLabel",
			"BioPageLabel",
			true
		)
		bp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var bp_next := _UI.btn(
			pag,
			_tf("ui.legends.next", "Next"),
			func():
				_bio_page = mini(tot_p, cur_p + 1)
				_bio_pinned_event_id = ""
				_reload_biography_tab(false),
			"BioNextPageBtn",
			&"",
			Vector2(72, 26),
			null,
			cur_p >= tot_p
		)
		_UI.style_wood_btn(bp_next, true)
