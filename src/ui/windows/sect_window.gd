class_name SectWindow
extends GameWindow
## The sect window (design/ux/sect-window.md) in the window host. Member view: rank, contribution and standing, the
## ladder, the next rank's gate as a checklist, Promote (confirm in place), the sect's facts, other sects' standing,
## Leave on good terms or Desert (each confirm names its consequence). Loose view: the sect seated here with the join
## checklist and Join, other sects, the great sects. Built from [method GameQuery.sect]; actions through
## [signal GameWindow.action_requested] ("promote", "join_sect", "leave_sect").
## Laid out as the approved round-3 mock-up (prototypes/ui-mood/out/r3-sect-l.png, user 2026-11-24): the sect's own
## place painting as a hero banner with its name, the head's portrait beside the facts as icon tiles, the notable
## members as portrait medallions, then each section as a parchment inset on the dark wood ground.

## Emitted in Observer Mode when the player clicks Watch Sect / Watching Sect for [param sect_id].
signal observer_watch_sect_toggled(sect_id: String, watched: bool)
## Emitted in Observer / Sandbox Mode when the player clicks Intervene on sect [param sid].
signal intervene_sect_requested(sid: String)

## High-contrast jade ink for met requirement rows on parchment (Art Bible Section 4).

const JADE_INK := Color("#1F6B3A")
const SECT_FOUNDED_ICON := "res://assets/icons/ui/sect_founded.png"
const _QueryGreatProjects := preload("res://src/gameplay/session/query_great_projects.gd")

## Reduced motion flag propagated from PlayerSettings.
var reduced_motion: bool = false
## Optional read-only callback returning [method GameQuery.tong_chu_steering_view] when not embedded in `view`.
var tong_chu_steering_reader: Callable = Callable()

var _armed: String = ""  # "promote", "join", "leave", "desert": the confirm row shown
var _g: VBoxContainer = null  # the wood ground of this build
var _into: Control = null  # the inset the builders write into
var _last_sect_id: String = ""
var _last_rank_idx: int = -1
var _roster_search_text: String = ""
var _roster_sort: String = "realm"  # "realm", "rank", "attitude"
var _roster_search: LineEdit = null
var _roster_grid: GridContainer = null
var _roster_data: Array = []
var _use_treasury_copay: bool = false
var _observer_mode: bool = false
var _sandbox_mode: bool = false
var _observer_sect_watched: bool = false
var _observer_busy: bool = false
var _session_ref: GameSession = null


## Enriches a [method GameQuery.sect] view snapshot with Wave B Scripture Pavilion & Treasury
## ([method GameQuery.sect_pavilion_and_treasury]), Sect Politics Detail ([method GameQuery.sect_politics_detail]),
## Enforcement Hall warning/atonement status, and optional Wave 2 `tong_chu` Sovereign Steering view
## ([method GameQuery.tong_chu_steering_view]) without mutating the source dictionary.
static func enrich_from_wave_b(
	sect_view: Dictionary,
	pavilion_treasury: Dictionary = {},
	politics_detail: Dictionary = {},
	enforcement: Dictionary = {},
	tong_chu_steering: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = sect_view.duplicate(true)
	if not pavilion_treasury.is_empty():
		out["pavilion_treasury"] = pavilion_treasury.duplicate(true)
		if not out.has("yearly_stipend_lt") and pavilion_treasury.has("yearly_stipend_lt"):
			out["yearly_stipend_lt"] = int(pavilion_treasury.get("yearly_stipend_lt", 0))
		if not out.has("yearly_stipend_cp") and pavilion_treasury.has("yearly_stipend_cp"):
			out["yearly_stipend_cp"] = int(pavilion_treasury.get("yearly_stipend_cp", 0))
		if not out.has("stipend_rank_mult") and pavilion_treasury.has("stipend_rank_mult"):
			out["stipend_rank_mult"] = float(pavilion_treasury.get("stipend_rank_mult", 1.0))
	if not politics_detail.is_empty():
		out["politics_detail"] = politics_detail.duplicate(true)
	if not enforcement.is_empty():
		out["enforcement"] = enforcement.duplicate(true)
	if not tong_chu_steering.is_empty():
		out["tong_chu_steering"] = tong_chu_steering.duplicate(true)
	return out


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


func _resolve_tong_chu_steering(v: Dictionary) -> Dictionary:
	var raw_v: Variant = v.get("tong_chu_steering", v.get("tong_chu_steering_view", null))
	if raw_v is Dictionary and not (raw_v as Dictionary).is_empty():
		return raw_v as Dictionary
	if tong_chu_steering_reader.is_valid():
		var argc: int = tong_chu_steering_reader.get_argument_count()
		var res: Variant = (
			tong_chu_steering_reader.call()
			if argc == 0
			else tong_chu_steering_reader.call(400, "")
		)
		if res is Dictionary:
			return res as Dictionary
	return {}


func _exit_tree() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and (not visible or (is_inside_tree() and not is_visible_in_tree())):
		NonCombatVfxFx.cleanup_vfx_in(self)


## True when Reduced Motion is active via settings or OS accessibility preference.
func is_reduced_motion() -> bool:
	return _UI.is_reduced_motion(reduced_motion)


## Fires the cinnabar-and-gold ceremonial seal burst when the player earns a Sect Rank-Up.
func play_sect_rank_up_vfx() -> Control:
	return NonCombatVfxFx.play_sect_rank_up_burst(self, is_reduced_motion())


static func _extract_rank_index(v: Dictionary) -> int:
	var ladder: Array = Array(v.get("ladder", []))
	for i in ladder.size():
		if ladder[i] is Dictionary and bool((ladder[i] as Dictionary).get("current", false)):
			return i
	var you_d: Dictionary = Dictionary(v.get("you", {}))
	if you_d.has("rank_index"):
		return int(you_d.get("rank_index", -1))
	return -1


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.is_pressed() and not event.is_echo():
		var ke := event as InputEventKey
		if ke.ctrl_pressed and ke.physical_keycode == KEY_F:
			if _roster_search != null and is_instance_valid(_roster_search):
				_roster_search.grab_focus()
				_roster_search.select_all()
				get_viewport().set_input_as_handled()
				return
	super._unhandled_input(event)


## Window kind identifier for WindowHost routing (`"sect"`).
func kind() -> String:
	return "sect"


## Refreshes localized sect headers, ranks, and actions in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		super.show_view(view, "", locked)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Localized title for the Sect window (appending the viewed sect name when non-empty).
func window_title(v: Dictionary) -> String:
	var sc: Dictionary = Dictionary(v.get("sect", {}))
	return (
		_t("ui.map.sect")
		+ ((": " + str(sc.get("name", ""))) if not sc.is_empty() and str(sc.get("name", "")) != "" else "")
	)


## The armed confirm ("" when none), for tests.
func armed() -> String:
	return _armed


func _copay_active(v: Dictionary = view) -> bool:
	if not _use_treasury_copay:
		return false
	var steering: Dictionary = _resolve_tong_chu_steering(v)
	var copay: Dictionary = Dictionary(steering.get("treasury_copay", {}))
	return bool(copay.get("eligible", false))


## Binds a read-only [GameSession] reference for Observer / Sandbox mode detection (ADR-0006).
func bind_session_context(s: GameSession) -> void:
	_session_ref = s
	if s != null:
		_observer_mode = s.is_observer_mode()
		_sandbox_mode = s.is_sandbox_mode()
	else:
		_observer_mode = false
		_sandbox_mode = false


## Sets Observer Mode context and confirmed Watchlist status for the currently displayed sect.
## Never optimistically flips watch state; updates strictly from confirmed session state.
func set_observer_context(is_observer: bool, watched: bool = false, is_sandbox: Variant = null) -> void:
	var next_sandbox: bool = (
		bool(is_sandbox)
		if is_sandbox != null
		else (_session_ref.is_sandbox_mode() if _session_ref != null else _sandbox_mode)
	)
	var prev_active: bool = _is_observer_or_sandbox()
	var changed: bool = (_observer_mode != is_observer) or (_sandbox_mode != next_sandbox) or (_observer_sect_watched != watched)
	_observer_mode = is_observer
	_sandbox_mode = next_sandbox
	_observer_sect_watched = watched
	if not changed or view.is_empty():
		return
	var next_active: bool = _is_observer_or_sandbox()
	var watch_btn: Button = find_child("ObserverWatchSectBtn", true, false) as Button
	if prev_active == next_active and next_active and watch_btn != null and is_instance_valid(watch_btn):
		_sync_observer_watch_sect_btn(watch_btn)
		_apply_observer_busy_state()
	else:
		_rebuild()


## Locks or unlocks Observer / God-Mode contextual sect controls while a background season tick
## is resolving (`TurnController.resolving == true`), matching the zero-queue safety contract.
func set_observer_busy(busy: bool) -> void:
	_observer_busy = busy
	_apply_observer_busy_state()


## Clears any armed confirmation and resets base window state when switching sessions.
func reset_session() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
	_armed = ""
	_last_sect_id = ""
	_last_rank_idx = -1
	_roster_search_text = ""
	_roster_sort = "realm"
	_roster_data.clear()
	_roster_search = null
	_roster_grid = null
	_use_treasury_copay = false
	_observer_mode = false
	_sandbox_mode = false
	_observer_sect_watched = false
	_observer_busy = false
	_session_ref = null
	super.reset_session()


## Disarms any pending inline sect confirmation if active, returning whether an inline state was cleared.
func cancel_inline() -> bool:
	if _armed == "":
		return false
	_armed = ""
	_rebuild()
	return true


## Renders the sect panel from [param v], disarming confirmation if the viewed sect changed.
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	if v.has("observer_mode"):
		_observer_mode = bool(v.get("observer_mode", _observer_mode))
	if v.has("sandbox_mode"):
		_sandbox_mode = bool(v.get("sandbox_mode", _sandbox_mode))
	if v.has("observer_watched"):
		_observer_sect_watched = bool(v.get("observer_watched", false))
	var new_id: String = str(Dictionary(v.get("sect", {})).get("id", ""))
	var old_id: String = str(Dictionary(view.get("sect", {})).get("id", "-"))
	if new_id != old_id:
		_armed = ""
		NonCombatVfxFx.cleanup_vfx_in(self)
	var is_gone: bool = bool(v.get("gone", false))
	var mode_s: String = str(v.get("mode", "loose"))
	var cur_ridx: int = _extract_rank_index(v) if (not is_gone and mode_s == "member") else -1
	var promoted: bool = (
		not is_gone
		and mode_s == "member"
		and new_id != ""
		and new_id == _last_sect_id
		and _last_rank_idx >= 0
		and cur_ridx > _last_rank_idx
	)
	if not is_gone:
		if mode_s == "member" and new_id != "":
			_last_sect_id = new_id
			_last_rank_idx = cur_ridx
		else:
			_last_sect_id = ""
			_last_rank_idx = -1
	super.show_view(v, section, is_locked)
	if promoted:
		play_sect_rank_up_vfx()


func _sec(key: String, title: String, icon_id: String = "") -> void:
	_into = section_in(_g, key, title, true, icon_id)
	if compact:
		_into.add_theme_constant_override("separation", 2)
		if _into.get_parent() is PanelContainer:
			var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 2)
			sb.content_margin_top = 4.0
			sb.content_margin_bottom = 4.0
			(_into.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)


static func _set_btn_icon(b: Button, sym_id: String, px: int = 15, sep: int = 5) -> void:
	if b == null or sym_id == "":
		return
	var t: Texture2D = UiSymbols.tex(sym_id)
	if t == null:
		return
	b.icon = t
	b.add_theme_constant_override(&"icon_max_width", px)
	b.add_theme_constant_override(&"h_separation", sep)


static func _path_icon_id(alignment_name: String) -> String:
	var f: String = TextNorm.fold(alignment_name.strip_edges())
	if f.contains("ma") or f.contains("demonic") or f.contains("unorthodox"):
		return "badge_combat_jian"
	if f.contains("trung") or f.contains("neutral"):
		return "badge_star_dao"
	return "win_dao_do"


static func _craft_icon_id(specialty: String, specialty_name: String) -> String:
	var f: String = TextNorm.fold((specialty + " " + specialty_name).strip_edges())
	if f.contains("formation") or f.contains("tran"):
		return "building:formation_hall"
	if f.contains("alchemy") or f.contains("dan"):
		return "building:alchemy_hall"
	if f.contains("forge") or f.contains("refin") or f.contains("khi"):
		return "building:artifact_forge"
	if f.contains("talisman") or f.contains("phu"):
		return "building:talisman_hall"
	if f.contains("beast") or f.contains("ngu thu") or f.contains("thu"):
		return "win_beasts"
	if f.contains("sword") or f.contains("kiem"):
		return "badge_combat_jian"
	if f.contains("botan") or f.contains("linh thuc") or f.contains("herb"):
		return "building:spirit_fields"
	if f.contains("body") or f.contains("the tu"):
		return "building:meditation_chamber"
	if f.contains("spell") or f.contains("phap"):
		return "building:scripture_pavilion"
	return "bubble_work"


static func _wonder_building_id(kind: String) -> String:
	match kind.strip_edges().to_lower():
		"ho_thanh_dai_tran":
			return "warding_wall"
		"tu_linh_dai_tran":
			return "gathering_array"
		"tang_kinh_cac":
			return "scripture_pavilion"
		"dan_lo":
			return "alchemy_hall"
		"tinh_that":
			return "meditation_chamber"
		"linh_dien":
			return "spirit_fields"
		"linh_mach_cu":
			return "qi_channel"
		"thuong_hoi_quan":
			return "market_hall"
		"hai_de":
			return "landing"
		"thien_the":
			return "road"
		_:
			return ""


static func _wonder_banner_tex(kind: String, stage: int) -> Texture2D:
	var k: String = kind.strip_edges().to_lower()
	if k == "":
		return null
	var stg_path: String = "res://assets/illustrations/great_projects/%s_s%d.png" % [k, maxi(0, stage)]
	var stg_tex: Texture2D = Illustrated.tex(stg_path)
	if stg_tex != null:
		return stg_tex
	return Illustrated.tex("res://assets/illustrations/great_projects/%s.png" % k)


static func _wonder_icon_tex(kind: String, stage: int) -> Texture2D:
	var b_id: String = _wonder_building_id(kind)
	if b_id != "":
		var b_tex: Texture2D = UiSymbols.tex("building:" + b_id)
		if b_tex != null:
			return b_tex
	var gp_tex: Texture2D = _wonder_banner_tex(kind, stage)
	if gp_tex != null:
		return gp_tex
	return UiSymbols.tex("prov_dev")


static func _building_icon_for_key(bkey: String) -> Texture2D:
	var slug: String = TextNorm.fold(bkey.strip_edges()).replace(" ", "_").replace("-", "_")
	if slug == "":
		return null
	var direct: Texture2D = UiSymbols.tex("building:" + slug)
	if direct != null:
		return direct
	if slug.contains("talisman") or slug.contains("phu"):
		return UiSymbols.tex("building:talisman_hall")
	if slug.contains("alchem") or slug.contains("dan"):
		return UiSymbols.tex("building:alchemy_hall")
	if slug.contains("forge") or slug.contains("khi") or slug.contains("artifact"):
		return UiSymbols.tex("building:artifact_forge")
	if slug.contains("formation") or slug.contains("tran"):
		return UiSymbols.tex("building:formation_hall")
	if slug.contains("scripture") or slug.contains("kinh") or slug.contains("library"):
		return UiSymbols.tex("building:scripture_pavilion")
	if slug.contains("beast") or slug.contains("thu"):
		return UiSymbols.tex("win_beasts")
	return UiSymbols.tex("building:recruitment_hall")


static func _realm_index_from_dict(d: Dictionary) -> int:
	return UiSymbols.realm_index_of(d)


func _active_locale() -> String:
	var l: Loc = _loc()
	return l.active_locale() if l != null else "en"


func _localize_sect_tier(sc: Dictionary) -> String:
	return _t("ui.sect.great_sect") if str(sc.get("kind", "")) == "great" else _t("ui.sect.minor_sect")


func _localize_alignment(raw: String) -> String:
	var s: String = raw.strip_edges()
	if s == "":
		return ""
	match TextNorm.fold(s):
		"trung_lap", "trung lap", "trung", "neutral":
			return _t("ui.dao_do.neutral")
		"chinh_dao", "chinh dao", "chinh", "righteous", "righteous path", "orthodox":
			return _t("ui.sect.alignment.chinh")
		"ma_dao", "ma dao", "ma", "demonic", "demonic path", "unorthodox":
			return _t("ui.sect.alignment.ma")
	return _t_dyn(s)


func _localize_craft(specialty: String, specialty_name: String) -> String:
	for candidate in [specialty.strip_edges(), specialty_name.strip_edges()]:
		if candidate == "":
			continue
		match TextNorm.fold(candidate):
			"kiem_tu", "kiem tu", "sword":
				return _t("ui.char.archetype.kiem_tu")
			"dan_su", "dan su", "alchemy":
				return _t("ui.char.archetype.dan_su")
			"the_tu", "the tu", "body":
				return _t("ui.char.archetype.the_tu")
			"tran_su", "tran su", "formation", "formations":
				return _t("ui.char.archetype.tran_su")
			"linh_thuc_su", "linh thuc su", "botany", "herbalism":
				return _t("ui.char.archetype.linh_thuc_su")
			"phap_tu", "phap tu", "spell":
				return _t("ui.char.archetype.phap_tu")
			"tan_tu", "tan tu", "rogue":
				return _t("ui.char.archetype.tan_tu")
			"khi_su", "khi su", "khi_dao", "forge", "refining", "artifact":
				return _t("ui.char.craft.khi_dao")
			"phu_su", "phu su", "phu_dao", "talisman", "talismans":
				return _t("ui.char.craft.phu_dao")
			"ngu_thu", "ngu thu", "beast", "beasts":
				return _t("ui.dyn.beasts")
	var raw_fallback: String = specialty_name.strip_edges() if specialty_name.strip_edges() != "" else specialty.strip_edges()
	return _t_dyn(raw_fallback) if raw_fallback != "" else ""


func _founded_tile_label() -> String:
	return _t("ui.sect.founded")


func _localize_building_name(bkey: String) -> String:
	var slug: String = bkey.strip_edges().to_lower()
	if slug == "":
		return ""
	var l: Loc = _loc()
	var fallback: String = slug.replace("_", " ").capitalize()
	if l != null:
		var resolved: String = l.resolve_data("province_buildings", slug, "name", {"name": fallback}, "en")
		if resolved != "" and not resolved.begins_with("[MISSING:"):
			return resolved
	return fallback


func _leader_title_for(sc: Dictionary) -> String:
	var sname: String = str(sc.get("name", "")).strip_edges()
	if sname == "":
		return _t("ui.sect.head")
	var head: Dictionary = Dictionary(sc.get("head", {}))
	var sex_s: String = str(head.get("sex", head.get("gender", ""))).strip_edges()
	if sex_s == "" and head.get("portrait") is Dictionary:
		sex_s = str((head["portrait"] as Dictionary).get("sex", "")).strip_edges()
	return SectMembers.leader_title_for_sect(null, sname, _active_locale(), sex_s)


func _ln(text: String) -> Label:
	return line(text, _into)


func _rw(label: String, value: String) -> void:
	row(label, value, null, _into)


func _update_scroll_cue() -> void:
	# Styled brass scrollbars carry overflow cleanly without a bottom fade caret artifact.
	_more.visible = false


func _rebuild() -> void:
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)


func _build() -> void:
	var v: Dictionary = view
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	var sc: Dictionary = Dictionary(v.get("sect", {}))
	var mode: String = str(v.get("mode", "loose"))
	add_theme_constant_override("separation", 3 if compact else 6)
	header.add_theme_constant_override("separation", 2 if compact else 4)
	if sc.is_empty():  # loose overview: title + compact right-aligned status pill on one row
		var hrow: HBoxContainer = _UI.header_meta_bar(header, &"paper")
		var top := _UI.wlbl(hrow, _t("ui.sect.loose_cultivator_tan_tu"), 0, Illustrated.INK, &"HeadingLabel", "", true)
		top.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hrow.add_child(_header_pill(_t("ui.sect.you_belong_to_no_sect_tan_tu"), ""))
	elif mode == "member":
		var hrow: HBoxContainer = _UI.header_meta_bar(header, &"paper")
		var y: Dictionary = Dictionary(v.get("you", {}))
		var rname: String = str(y.get("rank_name", "")).replace("{", "").replace("}", "")
		var contrib: float = float(y.get("contribution", 0.0))
		var st_val: int = int(y.get("standing", 0))
		var is_hostile: bool = bool(y.get("hostile", false))
		var st_tok: String = (
			"{good:%d}" % st_val
			if st_val > 0
			else ("{bad:%d}" % st_val if st_val < 0 else str(st_val))
		)
		var you_spec: String = _t(
			"ui.sect.you_contribution_standing",
			{
				"p0": "{sym:badge_star_dao} {b:%s}" % rname,
				"p1": "{sym:sect} {gold:%s}" % HudReadouts.stones_text(contrib),
				"p2": "{sym:renown} %s" % st_tok,
				"p3": ("  ({bad:%s})" % _t("ui.sect.hostile")) if is_hostile else ""
			}
		)
		var you_rtl: RichTextLabel = _UI.sym_rtxt(
			hrow, you_spec, 13 if compact else 15, true, true, "MemberSummary", true
		)
		_UI.ctl(
			you_rtl,
			{
				"mf": Control.MOUSE_FILTER_STOP,
				"fm": Control.FOCUS_ALL,
				"tip":
				{
					"title": _t("ui.sect.contribution_and_standing"),
					"summary":
					_t(
						"ui.sect.contribution_cong_hien_is_earned_by_sect_dut",
						{"p0": int(Dictionary(view.get("leave_preview", {})).get("hostile_threshold", -30))}
					)
				}
			}
		)
		if _is_observer_or_sandbox():
			_add_observer_watch_sect_btn(hrow, str(sc.get("id", "")))
			_add_observer_intervene_sect_btn(hrow, str(sc.get("id", "")))
	else:
		# outsider detail view: compact right-aligned header pill so hero & notables sit higher above the fold
		var hrow: HBoxContainer = _UI.header_meta_bar(header, &"paper")
		hrow.add_theme_constant_override(&"separation", 8)
		var sp := Control.new()
		_UI.ctl(sp, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
		hrow.add_child(sp)
		if _is_observer_or_sandbox():
			_add_observer_watch_sect_btn(hrow, str(sc.get("id", "")))
			_add_observer_intervene_sect_btn(hrow, str(sc.get("id", "")))
		var join_d: Dictionary = Dictionary(v.get("join", {}))
		var standing_known: bool = join_d.has("standing")
		var join_standing: int = int(join_d.get("standing", 0))
		var pill_text: String = (
			_t("ui.sect.not_of_this_sect")
			+ ((" · " + _t("ui.auction.standing", {"p0": join_standing})) if standing_known else "")
		)
		var pill_tip: String = (
			_t("ui.sect.you_are_not_of_this_sect")
			+ ((" " + _t("ui.sect.its_standing_with_you", {"p0": join_standing})) if standing_known else "")
		)
		hrow.add_child(_header_pill(pill_text, pill_tip))
	_g = Illustrated.ground(body, 4 if compact else 6)
	if compact and _g.get_parent() is PanelContainer:
		(_g.get_parent() as PanelContainer).add_theme_stylebox_override(
			"panel", Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 4.0, 2)
		)
	_into = _g
	if not sc.is_empty():
		_build_hero(v, sc)
	if str(sc.get("status", "active")) == "fallen":
		_sec("fallen", _t("ui.sect.fallen"), "badge_combat_jian")
		_ln(_t("ui.sect.fell_in_year", {"p0": int(sc.get("fell_year", 0)), "p1": str(sc.get("cause", ""))}))
	if not sc.is_empty():
		_build_enforcement_hall(v, sc)
	if mode == "member":
		_build_place(v)
	if not sc.is_empty():
		_build_notables(sc)
	var jn: Dictionary = v.get("join", {})
	var others: Array = Array(v.get("others", []))
	var loose_no_seat: bool = mode == "loose" and jn.is_empty()
	if mode != "member" and not jn.is_empty():
		_build_join(v)
	if not sc.is_empty():
		_build_facts(sc)
		_build_diplomacy(v, sc)
		_build_politics_and_levers(v, sc)
	if loose_no_seat and others.is_empty():
		# Collapse both empty SECT HERE and OTHER SECTS boxes into one slim recessed strip so Great Sects fit cleanly.
		_status_strip(
			"LooseStatusBanner",
			_t("ui.sect.sect_here_none_other_sects_here_none"),
			_t("ui.sect.no_sect_has_its_seat_here_sects_recruit_only")
		)
	else:
		if loose_no_seat:
			_status_strip(
				"SectHereBanner",
				_t("ui.sect.sect_here_none"),
				_t("ui.sect.no_sect_has_its_seat_here_sects_recruit_only_2")
			)
		if not others.is_empty():
			_sec("others", _t("ui.sect.other_sects"), "win_sect")
			for raw_o in others:
				if not (raw_o is Dictionary):
					continue
				var o: Dictionary = raw_o as Dictionary
				_link_row(
					str(o.get("name", "")),
					"sect",
					str(o.get("id", "")),
					("  (" + _t("ui.sect.hostile") + ")") if bool(o.get("hostile", false)) else "",
					-1,
					"win_sect"
				)
				_standing_meter(float(o.get("standing", 0.0)), _into)
		else:
			_status_strip(
				"OtherSectsBanner",
				_t("ui.sect.other_sects_none"),
				_t("ui.sect.no_other_sect_has_a_standing_with_you_yet")
			)
	if mode == "loose":
		_sec("great", _t("ui.sect.great_sects"), "win_sect")
		var hint := _ln(_t("ui.sect.sects_recruit_only_at_their_seat_travel_ther"))
		hint.theme_type_variation = &"RowLabel"
		hint.add_theme_color_override("font_color", Color(Illustrated.INK, 0.8))
		var cards: GridContainer = Illustrated.grid(_into, 1 if compact else 2, 6)
		for g in Array(v.get("great", [])):
			cards.add_child(_great_card(g))
	if (
		(not Array(v.get("teaching", [])).is_empty() or not Array(v.get("teaching_manuals", [])).is_empty())
		and not (v.get("sect", {}) as Dictionary).is_empty()
	):
		_build_teaching(v)
	if not sc.is_empty():
		_build_pavilion_and_treasury(v, sc)
	if mode == "member":
		_sec("services", _t("ui.sect.services"), "bubble_sect")
		_build_beast_hall(v, sc)
		_build_talisman_hall(v, sc)
		_ln(_t("ui.sect.other_contribution_services_residence_treasu"))
		_build_leave()
	elif (
		not sc.is_empty()
		and str(sc.get("status", "active")) == "active"
		and (not Dictionary(v.get("beast_hall", {})).is_empty() or _has_talisman_hall(v, sc))
	):
		_sec("services", _t("ui.sect.services"), "bubble_sect")
		_build_beast_hall(v, sc)
		_build_talisman_hall(v, sc)
	bar.add_theme_constant_override(&"separation", 6)
	var char_btn: Button = bar_open(_t("ui.map.character"), "character")
	_style_carved_footer_btn(char_btn)
	_set_btn_icon(char_btn, "win_character", 15)
	var places_btn: Button = bar_open(_t("ui.outliner.places"), "places")
	_style_carved_footer_btn(places_btn)
	_set_btn_icon(places_btn, "win_places", 15)
	# Pin the primary commit/action button cleanly on the far right, separated from the footer buttons on the left.
	var primary: Button = null
	if mode != "member" and not jn.is_empty():
		primary = bar_jump(
			_t("ui.sect.join"), "here", "" if bool(jn.get("ok", false)) else _t("ui.sect.not_now_see_the_reasons")
		)
		_set_btn_icon(primary, "win_sect", 15)
	elif mode == "member":
		var nx: Dictionary = v.get("next", {}) if v.get("next") is Dictionary else {}
		if not nx.is_empty() and not bool(nx.get("top", false)):
			var eligible: bool = _can_promote(nx) and not locked
			var why: String = (
				""
				if eligible
				else (_t("ui.window.locked_event_waits") if locked else "; ".join(Array(nx.get("missing", []))))
			)
			primary = bar_jump(_t("ui.sect.promote"), "place", why)
			_set_btn_icon(primary, "badge_star_dao", 15)
			if not eligible:
				primary.theme_type_variation = &""
				_style_subdued_promote(primary)
	if primary != null:
		var bar_spacer := Control.new()
		bar_spacer.name = "BarSpacer"
		_UI.ctl(bar_spacer, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
		bar.add_child(bar_spacer)
		bar.move_child(primary, bar.get_child_count() - 1)


func _is_observer_or_sandbox() -> bool:
	if _observer_mode or _sandbox_mode:
		return true
	if _session_ref != null and (_session_ref.is_observer_mode() or _session_ref.is_sandbox_mode()):
		return true
	if bool(view.get("observer_mode", false)) or bool(view.get("sandbox_mode", false)):
		return true
	return false


func _finishing_season_tip() -> String:
	var l: Loc = _loc()
	if l != null:
		if l.has_key("ui.observer.finishing_season"):
			return l.t("ui.observer.finishing_season")
		if l.has_key("ui.observer.busy_finishing_season"):
			return l.t("ui.observer.busy_finishing_season")
	return _t_or("ui.observer.finishing_season", "Finishing current season…", "Đang hoàn tất mùa hiện tại…")


func _add_observer_watch_sect_btn(parent: Control, sect_id: String) -> void:
	var sid: String = sect_id.strip_edges()
	if sid == "":
		return
	var btn := _UI.btn(
		parent,
		"",
		Callable(),
		"ObserverWatchSectBtn",
		&"",
		Vector2(0.0, 28.0)
	)
	btn.toggle_mode = true
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(
		func() -> void:
			if _observer_busy:
				btn.set_pressed_no_signal(_observer_sect_watched)
				return
			btn.set_pressed_no_signal(_observer_sect_watched)
			observer_watch_sect_toggled.emit(sid, not _observer_sect_watched)
	)
	_sync_observer_watch_sect_btn(btn)
	_apply_observer_busy_state()


func _add_observer_intervene_sect_btn(parent: Control, sect_id: String) -> void:
	var sid: String = sect_id.strip_edges()
	if sid == "":
		return
	var lbl: String = _t_or("ui.god.btn_intervene", "Intervene", "Can thiệp")
	var btn := _UI.btn(
		parent,
		lbl,
		func() -> void:
			if _observer_busy:
				return
			intervene_sect_requested.emit(sid),
		"ObserverInterveneSectBtn",
		&"",
		Vector2(0.0, 28.0)
	)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ic_id: String = "seal_thien_dao" if UiSymbols.tex("seal_thien_dao") != null else "badge_star_dao"
	_set_btn_icon(btn, ic_id, 15, 5)
	_UI.style_wood_btn(btn, false)
	btn.accessibility_name = lbl
	_sync_observer_intervene_sect_btn(btn)
	_apply_observer_busy_state()


func _sync_observer_intervene_sect_btn(btn: Button) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var lbl: String = _t_or("ui.god.btn_intervene", "Intervene", "Can thiệp")
	btn.text = lbl
	btn.accessibility_name = lbl
	var base_tip: Dictionary = {
		"title": lbl,
		"summary": _t_or(
			"ui.god.btn_intervene_sect_tip",
			"Open the Thiên Đạo drawer targeted to this sect.",
			"Mở ngăn kéo Thiên Đạo hướng tới tông môn này."
		),
	}
	btn.set_meta(&"_obs_base_tip", base_tip)
	TooltipLayer.set_tip(btn, base_tip)


func _sync_observer_watch_sect_btn(btn: Button) -> void:
	if btn == null or not is_instance_valid(btn):
		return
	var watched: bool = _observer_sect_watched
	btn.text = (
		_t_or("ui.sect.watching_sect", "Watching Sect", "Đang theo dõi Tông Môn")
		if watched
		else _t_or("ui.sect.watch_sect", "Watch Sect", "Theo dõi Tông Môn")
	)
	btn.set_pressed_no_signal(watched)
	var ic_id: String = (
		"badge_watch_star_double"
		if watched and UiSymbols.tex("badge_watch_star_double") != null
		else ("badge_watch_star" if UiSymbols.tex("badge_watch_star") != null else "badge_star_dao")
	)
	_set_btn_icon(btn, ic_id, 16, 5)
	_UI.style_tab_active(btn, watched, 10.0, 4.0, true)
	btn.accessibility_name = btn.text
	var base_tip: Dictionary = {
		"title": btn.text,
		"summary": _t_or(
			"ui.sect.watch_sect_tip",
			"Watch this sect in Observer Mode to trigger Auto-Pause on its wars, treaties, succession, or rebellion.",
			"Theo dõi tông môn này ở chế độ Quan Sát để tự động tạm dừng khi có chiến tranh, hòa ước, kế vị hoặc phản loạn."
		),
	}
	btn.set_meta(&"_obs_base_tip", base_tip)
	TooltipLayer.set_tip(btn, base_tip)


func _apply_observer_busy_state() -> void:
	var busy_tip: String = _finishing_season_tip()
	for btn_name in ["ObserverWatchSectBtn", "ObserverInterveneSectBtn"]:
		var btn: Button = find_child(btn_name, true, false) as Button
		if btn == null or not is_instance_valid(btn):
			continue
		if _observer_busy:
			btn.disabled = true
			TooltipLayer.set_tip(btn, busy_tip)
		else:
			btn.disabled = false
			var base_tip: Variant = btn.get_meta(&"_obs_base_tip", null)
			if base_tip != null:
				TooltipLayer.set_tip(btn, base_tip)


func _header_pill(text: String, tip: String) -> PanelContainer:
	var pill := _UI.panel(null, null, "StatusPill")
	var sb: StyleBoxFlat = Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.8), 1, 3.0, 3)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 2.0
	sb.content_margin_bottom = 2.0
	_UI.ctl(pill, {"sb": sb, "sfv": Control.SIZE_SHRINK_CENTER})
	var prow := _UI.hbox(pill, 5)
	var stex: Texture2D = UiSymbols.tex("win_sect")
	if stex != null:
		var sic: TextureRect = _UI.tex_rect(prow, stex, Vector2(14, 14))
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.lbl(prow, text, 0, Illustrated.INK, false, &"RowLabel")
	if tip != "":
		TooltipLayer.set_tip(pill, {"title": _t("ui.sect.standing"), "summary": tip})
	return pill


func _status_strip(node_name: String, text: String, tip: String) -> PanelContainer:
	var p := _UI.panel(_g, null, node_name)
	var sb: StyleBoxFlat = Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 4.0, 2)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 4.0
	sb.content_margin_bottom = 4.0
	_UI.ctl(p, {"sb": sb, "sfh": Control.SIZE_EXPAND_FILL})
	_UI.wlbl(p, text, 0, Color(Illustrated.INK, 0.85), &"RowLabel")
	TooltipLayer.set_tip(p, {"title": text, "summary": tip})
	return p


## True when every promotion gate requirement for [param nx] is satisfied and the next rank is reachable.
static func _can_promote(nx: Dictionary) -> bool:
	if nx.is_empty() or bool(nx.get("top", false)) or not bool(nx.get("reachable", false)):
		return false
	var gate: Array = Array(nx.get("gate", []))
	if gate.is_empty():
		return Array(nx.get("missing", [])).is_empty()
	for g in gate:
		if not bool(g.get("met", false)):
			return false
	return true


## Carved rosewood plaque style for bottom footer navigation buttons (`Character ›`, `Places ›`) with >= 4.5:1 contrast.
static func _style_carved_footer_btn(b: Button) -> void:
	if b == null:
		return
	b.theme_type_variation = &""
	var norm := _UI.sb(Color("#2A1A12"), Color("#A88647"), 1, 3, 11.0, 4.0, 1, Color(0.06, 0.03, 0.02, 0.32))
	var hov := _UI.sb_dup(norm, Color("#3D2619"), Color("#E8C166"))
	var prs := _UI.sb_dup(norm, Color("#1D120C"), Illustrated.BRASS)
	var dis := _UI.sb_dup(norm, Color("#241710"), Illustrated.SEPIA)
	dis.shadow_size = 0
	_UI.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		true,
		{
			"c": Color("#F2E5C6"),
			"h": Color("#FFF6DF"),
			"f": Color("#F2E5C6"),
			"p": Color("#E8C166"),
			"hp": Color("#E8C166"),
			"d": Color("#B8A586"),
		}
	)


## Carved muted-walnut wood style for the Promote jump button while promotion requirements are not yet met (>= 7:1 contrast).
static func _style_subdued_promote(b: Button) -> void:
	var norm := _UI.sb(Color("#362419"), Color("#9C7C42"), 1, 3, 11.0, 4.0, 1, Color(0.06, 0.03, 0.02, 0.28))
	var hov := _UI.sb_dup(norm, Color("#473022"), Color("#D9B266"))
	var prs := _UI.sb_dup(norm, Color("#261810"), Illustrated.BRASS)
	var dis := _UI.sb_dup(norm, Color("#2B1D14"), Illustrated.SEPIA)
	dis.shadow_size = 0
	_UI.apply_btn_styles(
		b,
		norm,
		hov,
		prs,
		dis,
		true,
		{
			"c": Illustrated.BONE,
			"h": Color("#FFF4D8"),
			"f": Illustrated.BONE,
			"p": Color("#E8C166"),
			"hp": Color("#E8C166"),
			"d": Color("#C2B08E"),
		}
	)


func _build_place(v: Dictionary) -> void:
	_sec("place", _t("ui.sect.your_place"), "badge_star_dao")
	var ladder: Array = Array(v.get("ladder", []))
	var ladder_row := _UI.hflow(_into, 4 if compact else 6, 2 if compact else 4, "LadderRow")
	var lad_lbl := _UI.lbl(null, _t("ui.sect.ladder"), 0, Color(Illustrated.INK, 0.85), false, &"RowLabel")
	if compact:
		lad_lbl.add_theme_font_size_override(&"font_size", 13)
	lad_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ladder_row.add_child(lad_lbl)
	var sc_cur: Dictionary = Dictionary(v.get("sect", {}))
	var sc_name: String = str(sc_cur.get("name", "")).strip_edges()
	var head_title: String = _leader_title_for(sc_cur)
	for i in ladder.size():
		if i > 0:
			var sep := _UI.lbl(null, "·", 0, Color(Illustrated.INK, 0.6))
			if compact:
				sep.add_theme_font_size_override(&"font_size", 13)
			sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ladder_row.add_child(sep)
		var r: Dictionary = ladder[i]
		var r_disp: String = (
			head_title
			if (str(r.get("rank", "")) == "tong_chu" and sc_name != "" and head_title != "")
			else str(r.name)
		)
		if bool(r.current):
			var pill := _UI.panel(ladder_row, null, "CurrentRankPill")
			var psb := Illustrated.recess(Color("#EFE2BE"), Illustrated.BRASS, 1, 2.0, 3)
			psb.content_margin_left = 5.0 if compact else 6.0
			psb.content_margin_right = 5.0 if compact else 6.0
			psb.content_margin_top = 1.0
			psb.content_margin_bottom = 1.0
			_UI.ctl(pill, {"sb": psb, "sfv": Control.SIZE_SHRINK_CENTER})
			var pbox := _UI.hbox(pill, 4)
			var rtex: Texture2D = UiSymbols.tex("badge_star_dao")
			if rtex != null:
				var ric: TextureRect = _UI.tex_rect(pbox, rtex, Vector2(13 if compact else 15, 13 if compact else 15))
				ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_UI.lbl(
				pbox, r_disp, 13 if compact else 15, Illustrated.INK, false, &"RowLabel", "CurrentRankLabel"
			)
		else:
			var rl := _UI.lbl(null, r_disp, 0, Color(Illustrated.INK, 0.75))
			if compact:
				rl.add_theme_font_size_override(&"font_size", 13)
			rl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ladder_row.add_child(rl)
	var nx: Dictionary = v.get("next", {})
	var you_d: Dictionary = Dictionary(v.get("you", {}))
	var pt_d: Dictionary = Dictionary(v.get("pavilion_treasury", {}))
	var stip_lt: int = int(you_d.get("yearly_stipend_lt", v.get("yearly_stipend_lt", pt_d.get("yearly_stipend_lt", 0))))
	var stip_cp: int = int(you_d.get("yearly_stipend_cp", v.get("yearly_stipend_cp", pt_d.get("yearly_stipend_cp", 0))))
	var stip_mult: float = float(
		you_d.get("stipend_rank_mult", v.get("stipend_rank_mult", pt_d.get("stipend_rank_mult", 1.0)))
	)
	if stip_lt > 0 or stip_cp > 0:
		var stip_row := _UI.hbox(_into, 6, "YearlyStipendRow")
		var stip_txt: String = _t("ui.sect.yearly_stipend_summary", {
				"mult": "%.2f" % stip_mult,
				"lt": HudReadouts.stones_text(float(stip_lt)),
				"cp": str(stip_cp),
			})
		var stip_spec: String = "{sym:linh_thach} %s" % stip_txt
		var stip_r: RichTextLabel = _UI.sym_rtxt(stip_row, stip_spec, 12 if compact else 13, true, true, "YearlyStipendLabel", true)
		stip_r.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(
			stip_r,
			{
				"title": _t("ui.sect.yearly_stipend_title"),
				"fact": _t("ui.sect.stipend_fact", {"lt": HudReadouts.stones_text(float(stip_lt)), "cp": stip_cp}),
				"summary": _t("ui.sect.yearly_stipend_tip", {"mult": "%.2f" % stip_mult}),
			}
		)
	if bool(nx.get("top", false)):
		_ln(_t("ui.sect.you_hold_the_highest_rank"))
		return
	var nxt_l := _ln(_t("ui.sect.next", {"p0": str(nx.get("rank_name", ""))}))
	if compact:
		nxt_l.add_theme_font_size_override(&"font_size", 13)
	var gate_ic_px: float = 13.0 if compact else 15.0
	if not bool(nx.get("reachable", false)):
		var lock_t: Texture2D = UiSymbols.tex("badge_lock_brass")
		for m in Array(nx.get("missing", [])):
			var mrow := _UI.hbox(_into, 5)
			if lock_t != null:
				var lic: TextureRect = _UI.tex_rect(mrow, lock_t, Vector2(gate_ic_px, gate_ic_px))
				lic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				lic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ml := _UI.wlbl(mrow, str(m), 13 if compact else 0, Illustrated.CINNABAR, &"", "", true)
			ml.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var trial_l := _ln("   " + _t("ui.sect.the_head_s_trial_is_not_in_the_game_yet"))
		if compact:
			trial_l.add_theme_font_size_override(&"font_size", 13)
		return
	var all_met: bool = true
	var gate_list: Array = Array(nx.get("gate", []))
	var ok_t: Texture2D = UiSymbols.ornament_tex("seal_jade")
	var no_t: Texture2D = UiSymbols.tex("badge_lock_brass")
	for gi in gate_list.size():
		var g: Dictionary = gate_list[gi]
		var is_met: bool = bool(g.met)
		all_met = all_met and is_met
		var gate_lbl: String = _t_dyn(str(g.label))
		var gate_status: String = _t("ui.sect.gate_met") if is_met else _t("ui.sect.gate_not_met")
		var grow := _UI.hbox(_into, 6, "GateLine_%d" % gi)
		var st_tex: Texture2D = ok_t if is_met else no_t
		if st_tex != null:
			var sic: TextureRect = _UI.tex_rect(
				grow, st_tex, Vector2(gate_ic_px, gate_ic_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "GateIcon_%d" % gi
			)
			sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var gate_row_text: String = _t(
			"ui.sect.gate_row",
			{
				"mark": "",
				"label": gate_lbl,
				"have": str(g.have),
				"need": str(g.need),
				"status": gate_status
			}
		).strip_edges()
		var l := _UI.wlbl(
			grow,
			gate_row_text,
			13 if compact else 0,
			RosewoodTheme.polarity_color(is_met, "paper"),
			&"",
			"GateRow_%d" % gi,
			true
		)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		l.accessibility_name = _t(
			"ui.sect.gate_row_a11y",
			{"label": gate_lbl, "have": str(g.have), "need": str(g.need), "status": gate_status}
		)
	var mission_l := _ln(_t("ui.sect.missions_are_a_season_focus_choose_mission_i"))
	if compact:
		mission_l.add_theme_font_size_override(&"font_size", 12)
	var row := _UI.hbox(_into)
	if _armed == "promote" and not locked:
		_confirm_row(
			_t(
				"ui.sect.promote_to_spends_contribution",
				{"p0": str(nx.rank_name), "p1": HudReadouts.stones_text(float(nx.cost))}
			),
			"promote",
			[],
			"badge_star_dao"
		)
	else:
		var b := _arm_button(
			_t("ui.sect.promote"), "promote", row, "" if all_met else "; ".join(Array(nx.get("missing", [])))
		)
		b.name = "Promote"
		_set_btn_icon(b, "badge_star_dao", 15)
		if all_met and not locked:
			b.theme_type_variation = &"CommitButton"
		else:
			_style_subdued_promote(b)


func _build_join(v: Dictionary) -> void:
	var j: Dictionary = Dictionary(v.get("join", {}))
	var sc_d: Dictionary = Dictionary(v.get("sect", {}))
	_sec("here", _t("ui.sect.sect_here") if bool(j.get("here", false)) else _t("ui.sect.joining"), "win_sect")
	var st_row := _UI.hbox(_into, 5)
	var ren_t: Texture2D = UiSymbols.tex("renown")
	if ren_t != null:
		var ric: TextureRect = _UI.tex_rect(st_row, ren_t, Vector2(15, 15))
		ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(st_row, _t("ui.sect.its_standing_with_you", {"p0": int(j.get("standing", 0))}), 0, null, &"", "", true)
	var lock_t: Texture2D = UiSymbols.tex("status_lock")
	for r in Array(j.get("reasons", [])):
		var rrow := _UI.hbox(_into, 5)
		if lock_t != null:
			var lic: TextureRect = _UI.tex_rect(rrow, lock_t, Vector2(15, 15))
			lic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(rrow, "   ✗ " + str(r), 0, RosewoodTheme.semantic_bad_paper(), &"", "", true)
	if bool(j.get("ok", false)):
		var ok_row := _UI.hbox(_into, 5)
		var ok_t: Texture2D = UiSymbols.ornament_tex("seal_jade")
		if ok_t != null:
			var oic: TextureRect = _UI.tex_rect(ok_row, ok_t, Vector2(15, 15))
			oic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			oic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(ok_row, "   ✓ " + _t("ui.sect.it_would_take_you_as_an_outer_disciple"), 0, RosewoodTheme.semantic_good_paper(), &"", "", true)
	var row := _UI.hbox(_into)
	if _armed == "join" and not locked:
		_confirm_row(
			_t("ui.sect.join_as_an_outer_disciple_a_sect_asks_duties", {"p0": str(sc_d.get("name", ""))}),
			"join_sect",
			[str(sc_d.get("id", ""))],
			"win_sect"
		)
	else:
		var b := _arm_button(
			_t("ui.sect.join"),
			"join",
			row,
			"" if bool(j.get("ok", false)) else _t("ui.sect.not_now_see_the_reasons_above")
		)
		b.name = "Join"
		_set_btn_icon(b, "win_sect", 15)


# The banner: the seat's painting (assets/art/places) with the sect's name on a dark cartouche and a bottom-right
# Heraldry Seal + carved wood Tier/Path ribbon, followed by an R-5 proportion-locked portrait_banner_row inset.
func _build_hero(v: Dictionary, sc: Dictionary) -> void:
	var is_great: bool = str(sc.get("kind", "")) == "great"
	var tier_text: String = _localize_sect_tier(sc)
	var path_text: String = _localize_alignment(str(sc.get("alignment_name", "")))
	var craft_text: String = _localize_craft(str(sc.get("specialty", "")), str(sc.get("specialty_name", "")))
	var art: Texture2D = PortraitPicker.place_painting(int(sc.get("seat_art", -1)))
	var hero: PanelContainer = Illustrated.framed(
		art, Vector2(0, 78 if compact else 158), str(sc.get("name", "")), false, _loc(), true, true
	)
	hero.name = "Hero"
	_g.add_child(hero)
	var plate := PanelContainer.new()
	plate.name = "HeroTitlePlate"
	var plate_sb: StyleBoxFlat = Illustrated.box(Color(0.06, 0.09, 0.07, 0.86), Illustrated.BRASS, 2, 8.0, 2)
	if compact:
		plate_sb.content_margin_left = 8.0
		plate_sb.content_margin_right = 8.0
		plate_sb.content_margin_top = 3.0
		plate_sb.content_margin_bottom = 3.0
	_UI.ctl(plate, {"sb": plate_sb, "sfh": Control.SIZE_SHRINK_BEGIN, "sfv": Control.SIZE_SHRINK_END})
	var pc := _UI.vbox(plate, 0)
	var han_s: String = str(sc.get("name_han", ""))
	var nm := _UI.lbl(
		null,
		str(sc.get("name", "")) + ((" " + han_s) if han_s != "" else ""),
		0,
		Illustrated.BONE,
		false,
		&"TitleLabel"
	)
	if compact:
		nm.add_theme_font_size_override(&"font_size", 18)
	pc.add_child(nm)
	var gloss_s: String = str(sc.get("gloss", ""))
	if gloss_s != "":
		var gl := _UI.lbl(null, gloss_s, 0, Illustrated.BONE, false, &"WoodLabel")
		if compact:
			gl.add_theme_font_size_override(&"font_size", 12)
		pc.add_child(gl)

	var heraldry := _UI.hbox(null, 6, "HeroHeraldry")
	heraldry.size_flags_horizontal = Control.SIZE_SHRINK_END
	heraldry.size_flags_vertical = Control.SIZE_SHRINK_END
	heraldry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ribbon_txt: String = tier_text + ((" · " + path_text) if path_text != "" else "")
	var ribbon := _UI.panel(heraldry, null, "HeroTierRibbon")
	var ribbon_sb: StyleBox = RosewoodTheme.header_ribbon_stylebox()
	if ribbon_sb != null:
		ribbon_sb.content_margin_left = 10.0 if compact else 14.0
		ribbon_sb.content_margin_right = 10.0 if compact else 14.0
		ribbon_sb.content_margin_top = 2.0 if compact else 4.0
		ribbon_sb.content_margin_bottom = 2.0 if compact else 4.0
		ribbon.add_theme_stylebox_override(&"panel", ribbon_sb)
	else:
		ribbon.add_theme_stylebox_override(
			&"panel", Illustrated.box(Color("#24150E"), Illustrated.BRASS, 1, 6.0, 3)
		)
	_UI.ctl(
		ribbon,
		{
			"sfv": Control.SIZE_SHRINK_CENTER,
			"mf": Control.MOUSE_FILTER_STOP,
			"a11y": ribbon_txt,
			"tip": {"title": ribbon_txt, "summary": _t("ui.sect.righteous_chinh_ao_demonic_ma_ao_or_neutral")}
		}
	)
	var rlbl := _UI.lbl(ribbon, ribbon_txt, 12 if compact else 13, Illustrated.BONE, false, &"", "HeroTierLabel")
	rlbl.add_theme_color_override(&"font_outline_color", Color("#1A0F0A"))
	rlbl.add_theme_constant_override(&"outline_size", 1)
	rlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var seal_tex: Texture2D = UiSymbols.ornament_texture("seal_vermilion" if is_great else "seal_jade")
	if seal_tex != null:
		var seal_px: float = 38.0 if compact else 50.0
		var seal_ic: TextureRect = _UI.tex_rect(
			heraldry,
			seal_tex,
			Vector2(seal_px, seal_px),
			TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"HeroHeraldrySeal"
		)
		seal_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seal_ic.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(
			seal_ic, {"title": ribbon_txt, "summary": _t("ui.sect.righteous_chinh_ao_demonic_ma_ao_or_neutral")}
		)

	var pad := MarginContainer.new()
	pad.name = "HeroOverlayPad"
	pad.add_theme_constant_override(&"margin_left", 10 if compact else 14)
	pad.add_theme_constant_override(&"margin_right", 10 if compact else 14)
	pad.add_theme_constant_override(&"margin_bottom", 6 if compact else 10)
	pad.add_theme_constant_override(&"margin_top", 4 if compact else 6)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var overlay_row := _UI.hbox(pad, 10, "HeroBottomRow", true)
	overlay_row.size_flags_vertical = Control.SIZE_SHRINK_END
	overlay_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_row.add_child(plate)
	var hero_sp := Control.new()
	_UI.ctl(hero_sp, {"sfh": Control.SIZE_EXPAND_FILL, "mf": Control.MOUSE_FILTER_IGNORE})
	overlay_row.add_child(hero_sp)
	overlay_row.add_child(heraldry)
	hero.add_child(pad)

	# Head block inset: R-5 proportion-locked portrait_banner_row with docked 28 px nameplate, compact identity &
	# Path/Craft pills, responsive_stat_grid (Founded/Members/Treasury/Holds), Seat Wonders & Facilities chips, and
	# full-width Holds + Lore footer beneath a brass filigree rule.
	var head_inset: VBoxContainer = Illustrated.inset(_g, "")
	head_inset.add_theme_constant_override(&"separation", 3 if compact else 5)
	if compact and head_inset.get_parent() is PanelContainer:
		var fsb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 6.0, 2)
		fsb.content_margin_top = 4.0
		fsb.content_margin_bottom = 4.0
		(head_inset.get_parent() as PanelContainer).add_theme_stylebox_override(&"panel", fsb)

	var head: Dictionary = (sc.get("head") as Dictionary) if sc.get("head") is Dictionary else {}
	var head_id: String = str(head.get("id", ""))
	var head_name: String = str(head.get("name", ""))
	var head_realm: String = Loc.en_realm(str(head.get("realm_label", "")), _loc())
	var head_title: String = _leader_title_for(sc)
	var head_ridx: int = _realm_index_from_dict(head)
	var has_head: bool = head_id != ""
	var info_col: VBoxContainer = null
	var footer_col: VBoxContainer = null
	if has_head:
		var head_crest: Texture2D = UiSymbols.realm_tex(head_ridx) if head_ridx >= 0 else null
		var portrait_sz: Vector2 = Vector2(90, 110) if compact else Vector2(130, 166)
		var head_portrait_d: Dictionary = (
			(head.get("portrait") as Dictionary) if head.get("portrait") is Dictionary else {}
		)
		var banner: Dictionary = Illustrated.portrait_banner_row(
			head_inset,
			PortraitPicker.texture_for(head_portrait_d),
			portrait_sz,
			head_name if head_name != "" else head_title,
			"",
			null if compact else head_crest
		)
		var banner_root := banner["root"] as VBoxContainer
		var banner_row := banner["row"] as HBoxContainer
		var hp := banner["portrait_frame"] as PanelContainer
		info_col = banner["info_col"] as VBoxContainer
		footer_col = banner["footer_col"] as VBoxContainer
		banner_root.add_theme_constant_override(&"separation", 3 if compact else 6)
		banner_row.add_theme_constant_override(&"separation", 8 if compact else 10)
		info_col.add_theme_constant_override(&"separation", 3 if compact else 5)
		footer_col.add_theme_constant_override(&"separation", 2 if compact else 4)
		hp.name = "HeadPortrait"
		if compact:
			var portrait_col := banner["portrait_col"] as VBoxContainer
			var np_plate: PanelContainer = portrait_col.find_child("PortraitNameplate", false, false) as PanelContainer
			if np_plate != null:
				np_plate.custom_minimum_size = Vector2(portrait_sz.x, 24.0)
				var plate_sb_cur: StyleBox = np_plate.get_theme_stylebox(&"panel")
				if plate_sb_cur is StyleBoxFlat:
					var plate_sb_c := (plate_sb_cur as StyleBoxFlat).duplicate() as StyleBoxFlat
					plate_sb_c.content_margin_left = 2.0
					plate_sb_c.content_margin_right = 2.0
					plate_sb_c.content_margin_top = 2.0
					plate_sb_c.content_margin_bottom = 2.0
					np_plate.add_theme_stylebox_override(&"panel", plate_sb_c)
				var prow: HBoxContainer = np_plate.find_child("NameplateRow", false, false) as HBoxContainer
				if prow != null:
					prow.add_theme_constant_override(&"separation", 2)
				var name_lbl: Label = np_plate.find_child("NameplateTitle", true, false) as Label
				if name_lbl != null:
					name_lbl.add_theme_font_size_override(&"font_size", 10)
					name_lbl.add_theme_constant_override(&"line_spacing", -1)
					name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					name_lbl.clip_text = false
					name_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
					name_lbl.max_lines_visible = 2
		Illustrated.attach_realm_portrait_frame(hp, head_ridx)
		var tip_fact: String = head_title if head_title != "" else _t("ui.sect.head_of_the_sect")
		if head_realm != "":
			tip_fact += " · " + head_realm
		TooltipLayer.set_tip(hp, {"title": head_name, "fact": tip_fact})
	else:
		info_col = _UI.vbox(head_inset, 3 if compact else 5, "InfoColumn", true)
		footer_col = _UI.vbox(head_inset, 2 if compact else 4, "FooterColumn", true)

	_into = info_col
	# Row 1: Compact clickable Leader + Seat identity row
	var seat_d: Dictionary = (sc.get("seat") as Dictionary) if sc.get("seat") is Dictionary else {}
	var seat_name: String = str(seat_d.get("name", ""))
	var seat_id: String = str(seat_d.get("id", ""))
	var region_s: String = str(sc.get("region", ""))
	if head_name != "" or seat_name != "":
		var id_flow := _UI.hflow(info_col, 6, 2, "HeadIdentityRow")
		var id_fs: int = 12 if compact else 14
		if head_name != "":
			var head_link_txt: String = (head_title if head_title != "" else _t("ui.sect.head")) + ": " + head_name
			var hbtn := _UI.link(id_flow, head_link_txt, func(): open_requested.emit("person", head_id, ""), "HeadLink")
			LinkStyle.apply(hbtn, "person", "neutral", "paper")
			hbtn.add_theme_font_size_override(&"font_size", id_fs)
			hbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if head_realm != "":
				var r_lbl := _UI.lbl(id_flow, "(" + head_realm + ")", id_fs - 1, Illustrated.GILT, false, &"RowLabel")
				r_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if head_name != "" and seat_name != "":
			var dot_l := _UI.lbl(id_flow, "·", id_fs, Color(Illustrated.INK, 0.55))
			dot_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if seat_name != "":
			var seat_grp := _UI.hbox(id_flow, 4, "SeatLinkGroup")
			seat_grp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var seat_tex: Texture2D = UiSymbols.tex("win_places")
			if seat_tex != null:
				var sic: TextureRect = _UI.tex_rect(
					seat_grp, seat_tex, Vector2(14 if compact else 15, 14 if compact else 15)
				)
				sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sbtn := _UI.link(
				seat_grp,
				_t("ui.outliner.seat") + ": " + seat_name,
				func(): open_requested.emit("place", seat_id, ""),
				"SeatLink"
			)
			LinkStyle.apply(sbtn, "person", "neutral", "paper")
			sbtn.add_theme_font_size_override(&"font_size", id_fs)
			sbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			if region_s != "":
				var reg_l := _UI.lbl(
					seat_grp, "· " + region_s, id_fs - 1, Color(Illustrated.INK, 0.78), false, &"RowLabel"
				)
				reg_l.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	# Row 2: Localized Alignment/Path & Craft/Specialty painted pills
	var pills_row := _UI.hflow(info_col, 6, 3, "SectTraitPills")
	var path_disp: String = path_text if path_text != "" else "—"
	var craft_disp: String = craft_text if craft_text != "" else "—"
	_add_sect_meta_pill(
		pills_row,
		_path_icon_id(str(sc.get("alignment_name", ""))),
		_t("ui.sect.path") + ": " + path_disp,
		{"title": _t("ui.sect.path"), "fact": path_disp, "summary": _t("ui.sect.righteous_chinh_ao_demonic_ma_ao_or_neutral")},
		"SectPathPill"
	)
	_add_sect_meta_pill(
		pills_row,
		_craft_icon_id(str(sc.get("specialty", "")), str(sc.get("specialty_name", ""))),
		_t("ui.sect.craft") + ": " + craft_disp,
		{"title": _t("ui.sect.craft"), "fact": craft_disp},
		"SectCraftPill"
	)

	# Row 3: R-6 responsive_stat_grid — Founded, Members, Treasury, Holds
	var founded_yr: int = int(sc.get("founded_year", 0))
	var founded_short: String = _t("ui.sect.yr_short", {"p0": founded_yr})
	var founded_note: String = _t("ui.sect.founded_yr", {"p0": founded_yr})
	var members_v: String = "%d" % int(sc.get("members", 0))
	var treasury_v: String = HudReadouts.stones_text(float(sc.get("treasury", 0)))
	var regions: Array = Array(sc.get("regions", []))
	var holds_count_v: String = str(regions.size())
	var holds_summary: String = ", ".join(regions) if not regions.is_empty() else _t("ui.sect.no_region")
	var stat_items: Array = [
		{
			"name": "FoundedTile",
			"icon": SECT_FOUNDED_ICON,
			"label": _founded_tile_label(),
			"value": founded_short,
			"tip": {"title": _founded_tile_label(), "fact": founded_note},
		},
		{
			"name": "MembersTile",
			"icon": "sect_members",
			"label": _t("ui.sect.members"),
			"value": members_v,
			"tip": {"title": _t("ui.sect.members"), "fact": _t("ui.sect.members_2", {"p0": int(sc.get("members", 0))})},
		},
		{
			"name": "TreasuryTile",
			"icon": "linh_thach",
			"label": _t("ui.sect.treasury"),
			"value": treasury_v,
			"tip": {"title": _t("ui.sect.treasury"), "fact": treasury_v},
		},
		{
			"name": "HoldsTile",
			"icon": "win_places",
			"label": _t("ui.sect.holds_2"),
			"value": holds_count_v,
			"tip": {"title": _t("ui.sect.holds_2"), "summary": holds_summary},
		},
	]
	var win_w: float = size.x if size.x > 120.0 else (780.0 if compact else 1120.0)
	var portrait_w: float = (90.0 if compact else 130.0) if has_head else 0.0
	var avail_w: float = maxf(240.0, win_w - portrait_w - 64.0)
	var tile_min_w: float = 115.0 if compact else 140.0
	var tiles: GridContainer = Illustrated.responsive_stat_grid(info_col, stat_items, avail_w, tile_min_w, 4)
	tiles.name = "FactTiles"
	tiles.set_meta(&"tile_min_w", tile_min_w)
	if compact:
		for ch_tile in tiles.get_children():
			if ch_tile is PanelContainer:
				var ct := ch_tile as PanelContainer
				ct.custom_minimum_size = Vector2(115.0, 42.0)
				var tsb: StyleBox = ct.get_theme_stylebox(&"panel")
				if tsb is StyleBoxFlat:
					var fsb_t := (tsb as StyleBoxFlat).duplicate() as StyleBoxFlat
					fsb_t.content_margin_top = 3.0
					fsb_t.content_margin_bottom = 3.0
					ct.add_theme_stylebox_override(&"panel", fsb_t)
	var founded_tile: Node = tiles.find_child("FoundedTile", false, false)
	if founded_tile != null:
		var fic: TextureRect = founded_tile.find_child("StatIcon", true, false) as TextureRect
		if fic != null:
			fic.name = "FoundedIcon"
	var info_id: int = info_col.get_instance_id()
	var tiles_id: int = tiles.get_instance_id()
	info_col.resized.connect(SectWindow._sync_fact_tiles_columns.bind(info_id, tiles_id))

	# Row 4: Compact Seat Wonders & Facilities clickable chip row (balances portrait height within <= 24 px)
	_build_seat_facilities_row(info_col, v, sc)

	# Full-width footer_col beneath portrait row inside the same framed inset
	_UI.filigree_rule(footer_col, 4.0 if compact else 10.0, "HeadFooterRule")
	var holds_l := _UI.wlbl(footer_col, _t("ui.sect.holds", {"p0": holds_summary}), 12 if compact else 0)
	holds_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lore_s: String = str(sc.get("lore", ""))
	if lore_s != "":
		var lore := _UI.wlbl(footer_col, lore_s, 12 if compact else 0, Color(Illustrated.INK, 0.85), &"", "Lore", true)
		lore.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_into = _g


static func _sync_fact_tiles_columns(info_id: int, tiles_id: int) -> void:
	var info_obj: Object = instance_from_id(info_id)
	var tiles_obj: Object = instance_from_id(tiles_id)
	if not (info_obj is Control) or not (tiles_obj is GridContainer):
		return
	var w: float = (info_obj as Control).size.x
	if w <= 10.0:
		return
	var g := tiles_obj as GridContainer
	var tile_min_w: float = float(g.get_meta(&"tile_min_w", 115.0))
	var h_sep: float = float(g.get_theme_constant(&"h_separation"))
	var needed_4: float = maxf(480.0, tile_min_w * 4.0 + h_sep * 3.0)
	var target_cols: int = 4 if w >= needed_4 else 2
	if g.columns != target_cols:
		g.columns = target_cols


func _add_sect_meta_pill(
	parent: Control, icon_id: String, text: String, tip: Variant = null, node_name: String = ""
) -> PanelContainer:
	var sb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.82), 1, 0.0, 3)
	sb.content_margin_left = 6.0 if compact else 8.0
	sb.content_margin_right = 7.0 if compact else 9.0
	sb.content_margin_top = 2.0 if compact else 3.0
	sb.content_margin_bottom = 2.0 if compact else 3.0
	var p := _UI.panel(parent, sb, node_name)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var row := _UI.hbox(p, 5)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var itex: Texture2D = UiSymbols.tex(icon_id) if icon_id != "" else null
	if itex != null:
		var ic_px: float = 15.0 if compact else 17.0
		var ic := _UI.tex_rect(row, itex, Vector2(ic_px, ic_px), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := _UI.lbl(row, text, 12 if compact else 13, Illustrated.INK, false, &"RowLabel")
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.accessibility_name = text
	if tip != null:
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(p, tip)
	else:
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _sect_wonders_list(sc: Dictionary) -> Array:
	if sc.has("wonders"):
		var explicit_w: Variant = sc.get("wonders", [])
		return explicit_w as Array if explicit_w is Array else []
	return GreatProjects.starting_wonders_for_sect(null, str(sc.get("key", "")), int(sc.get("seat_art", -1)))


func _resolve_wonder_name_and_lore(w: Dictionary) -> Dictionary:
	var l: Loc = _loc()
	var wid: Dictionary = _QueryGreatProjects.resolve_wonder_identity(null, w, l)
	var wname: String = str(wid.get("name", "")).strip_edges()
	var wlore: String = str(wid.get("lore", "")).strip_edges()
	if wlore == "":
		wlore = str(wid.get("kind_desc", "")).strip_edges()
	if wname == "":
		wname = GreatProjects.project_display_name(null, w, _active_locale())
	if wlore == "":
		wlore = GreatProjects.project_lore(null, w, _active_locale())
	return {"name": wname, "lore": wlore}


func _build_seat_facilities_row(parent: Control, v: Dictionary, sc: Dictionary) -> void:
	var chips: Array[Dictionary] = []
	var max_chips: int = 3 if compact else 4
	var seat_d: Dictionary = (sc.get("seat") as Dictionary) if sc.get("seat") is Dictionary else {}
	var seat_id: String = str(seat_d.get("id", ""))
	var seat_name: String = str(seat_d.get("name", ""))

	for raw_w in _sect_wonders_list(sc):
		if chips.size() >= max_chips:
			break
		if not (raw_w is Dictionary):
			continue
		var w: Dictionary = raw_w as Dictionary
		var wres: Dictionary = _resolve_wonder_name_and_lore(w)
		var wname: String = str(wres["name"])
		if wname == "":
			continue
		var wkind: String = str(w.get("kind", ""))
		var stg: int = int(w.get("stage", 0))
		var max_stg: int = int(w.get("max_stages", 0))
		var ref_i: int = int(w.get("refinement", 0))
		var wlore: String = str(wres["lore"])
		var stg_fact: String = ("%d/%d" % [stg, max_stg]) if max_stg > 0 else ""
		if stg_fact != "" and ref_i > 0:
			stg_fact += " +%d" % ref_i
		chips.append(
			{
				"name": "SeatChip_wonder_%d" % int(w.get("continent_id", chips.size())),
				"label": wname,
				"icon": _wonder_icon_tex(wkind, stg),
				"tip": {
					"title": wname,
					"fact": stg_fact,
					"summary": wlore,
				},
				"on_press": func(): jump_to("facts"),
			}
		)

	if chips.size() < max_chips and _has_talisman_hall(v, sc):
		var th_name: String = _localize_building_name("talisman_hall")
		chips.append(
			{
				"name": "SeatChip_talisman_hall",
				"label": th_name,
				"icon": UiSymbols.tex("building:talisman_hall"),
				"tip": {"title": th_name, "summary": _t("ui.sect.open_the_talisman_workshop_tab_1_using_this")},
				"on_press": func(): jump_to("services"),
			}
		)

	if chips.size() < max_chips and (
		str(v.get("mode", "")) == "member" or not Dictionary(v.get("beast_hall", {})).is_empty()
	):
		var bh_name: String = _t("ui.sect.beast_hall")
		chips.append(
			{
				"name": "SeatChip_beast_hall",
				"label": bh_name,
				"icon": UiSymbols.tex("building:hunting_lodge") if UiSymbols.tex("building:hunting_lodge") != null else UiSymbols.tex("win_beasts"),
				"tip": {"title": bh_name, "summary": _t("ui.sect.sect_beast_hall_ngu_thu_uong_0_seasons_1_sta")},
				"on_press": func(): jump_to("services"),
			}
		)

	if chips.size() < max_chips and (
		not Array(v.get("teaching", [])).is_empty() or not Array(v.get("teaching_manuals", [])).is_empty()
	):
		var fh_name: String = _localize_building_name("formation_hall")
		chips.append(
			{
				"name": "SeatChip_formation_hall",
				"label": fh_name,
				"icon": UiSymbols.tex("building:formation_hall"),
				"tip": {"title": fh_name, "summary": _t("ui.sect.learned_formations_appear_in_your_combat_tab")},
				"on_press": func(): jump_to("teaching"),
			}
		)

	var halls_d: Dictionary = (sc.get("halls") as Dictionary) if sc.get("halls") is Dictionary else {}
	for hkey in halls_d:
		if chips.size() >= max_chips:
			break
		var hks: String = str(hkey)
		if hks == "talisman_hall" or int(halls_d[hkey]) <= 0:
			continue
		var hname: String = _localize_building_name(hks)
		chips.append(
			{
				"name": "SeatChip_" + hks,
				"label": hname,
				"icon": _building_icon_for_key(hks),
				"tip": {"title": hname, "fact": "Lv.%d" % int(halls_d[hkey])},
				"on_press": func(): jump_to("facts"),
			}
		)

	if chips.is_empty() and seat_id != "":
		var spec_ic_id: String = _craft_icon_id(str(sc.get("specialty", "")), str(sc.get("specialty_name", "")))
		var b_key: String = (
			spec_ic_id.substr("building:".length()) if spec_ic_id.begins_with("building:") else "recruitment_hall"
		)
		var b_name: String = _localize_building_name(b_key)
		chips.append(
			{
				"name": "SeatChip_seat_hall",
				"label": b_name,
				"icon": _building_icon_for_key(b_key),
				"tip": {"title": b_name, "summary": _t("ui.sect.seat", {"p0": seat_name}) if seat_name != "" else ""},
				"on_press": func(): open_requested.emit("place", seat_id, ""),
			}
		)

	if chips.is_empty():
		return
	var flow := _UI.hflow(parent, 5, 3, "SeatFacilitiesRow")
	var chip_norm := _UI.sb(Color("#2A1A12"), Illustrated.BRASS_DIM, 1, 3, 7.0 if compact else 9.0, 1.0 if compact else 3.0)
	var chip_hov := _UI.sb_dup(chip_norm, Color("#3D2619"), Illustrated.BRASS)
	var chip_prs := _UI.sb_dup(chip_norm, Color("#1D120C"), Color("#E8C166"))
	var chip_fs: int = 11 if compact else 12
	var chip_ic_px: int = 15 if compact else 18
	for ch in chips:
		var lbl_s: String = str(ch.get("label", ""))
		var b := _UI.btn(flow, lbl_s, ch["on_press"] as Callable, str(ch.get("name", "")), &"", Vector2(0.0, 22.0 if compact else 28.0), ch.get("tip", null))
		_UI.apply_btn_styles(
			b,
			chip_norm,
			chip_hov,
			chip_prs,
			null,
			true,
			{"c": Illustrated.BONE, "h": Color("#FFF5D8"), "f": Illustrated.BONE, "p": Color("#E8C166"), "hp": Color("#E8C166")},
			chip_fs
		)
		var ctex: Texture2D = ch.get("icon", null) as Texture2D
		if ctex != null:
			b.icon = ctex
			b.add_theme_constant_override(&"icon_max_width", chip_ic_px)
			b.add_theme_constant_override(&"h_separation", 5)
		b.accessibility_name = lbl_s


# The notable members as portrait medallions (in the member view after "Your place", so Promote stays near the top at
# 1280x720: round-2 review, decided 2026-11-24).
func _build_notables(sc: Dictionary) -> void:
	_roster_search = null
	_roster_grid = null
	var notables: Array = Array(sc.get("notables", []))
	_roster_data = notables
	if not notables.is_empty():
		var nc: VBoxContainer = section_in(_g, "members", _t("ui.sect.notable_members"), true, "sect_members")
		nc.add_theme_constant_override("separation", 4)
		var ctrl_row := _UI.hbox(nc, 6, "SectRosterControls")
		var s_ed := LineEdit.new()
		s_ed.name = "SectRosterSearch"
		s_ed.placeholder_text = _t("ui.sect.search_roster")
		s_ed.text = _roster_search_text
		s_ed.clear_button_enabled = true
		s_ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s_ed.custom_minimum_size = Vector2(156, 28)
		s_ed.text_changed.connect(
			func(txt: String):
				_roster_search_text = txt
				_populate_roster_grid()
		)
		ctrl_row.add_child(s_ed)
		_roster_search = s_ed
		var sort_opt := OptionButton.new()
		sort_opt.name = "SectRosterSort"
		sort_opt.custom_minimum_size = Vector2(118, 28)
		_UI.style_sort_option(sort_opt, compact)
		var sort_keys: Array[String] = ["realm", "rank", "attitude"]
		var sort_lbls: Array[String] = [
			_t("ui.sect.sort_realm"), _t("ui.sect.sort_rank"), _t("ui.sect.sort_attitude")
		]
		for si in sort_keys.size():
			sort_opt.add_item(sort_lbls[si], si)
			if sort_keys[si] == _roster_sort:
				sort_opt.select(si)
		sort_opt.item_selected.connect(
			func(idx: int):
				if idx >= 0 and idx < sort_keys.size():
					_roster_sort = sort_keys[idx]
					_populate_roster_grid()
		)
		ctrl_row.add_child(sort_opt)
		var ng: GridContainer = Illustrated.grid(nc, 1 if compact else 2, 6)
		ng.name = "SectRosterGrid"
		_roster_grid = ng
		_populate_roster_grid()
	_into = _g


func _populate_roster_grid() -> void:
	if _roster_grid == null or not is_instance_valid(_roster_grid):
		return
	for ch in _roster_grid.get_children():
		_roster_grid.remove_child(ch)
		ch.queue_free()
	var q: String = TextNorm.fold(_roster_search_text.strip_edges())
	var items: Array = []
	for raw_m in _roster_data:
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		if q != "":
			var hay: String = TextNorm.fold(
				"%s %s %s" % [str(m.get("name", "")), str(m.get("rank", "")), Loc.en_realm(str(m.get("realm_label", "")), _loc())]
			)
			if not hay.contains(q):
				continue
		items.append(m)
	items.sort_custom(
		func(a: Variant, b: Variant) -> bool:
			var da: Dictionary = a as Dictionary
			var db: Dictionary = b as Dictionary
			match _roster_sort:
				"rank":
					var ra: int = int(da.get("rank_index", da.get("rank_order", 0)))
					var rb: int = int(db.get("rank_index", db.get("rank_order", 0)))
					if ra != rb:
						return ra > rb
					var rla: String = TextNorm.fold(str(da.get("rank", "")))
					var rlb: String = TextNorm.fold(str(db.get("rank", "")))
					if rla != rlb:
						return rla < rlb
				"attitude":
					var aa: int = int(da.get("attitude", 0))
					var ab: int = int(db.get("attitude", 0))
					if aa != ab:
						return aa > ab
				_:
					var ma: int = _realm_index_from_dict(da)
					var mb: int = _realm_index_from_dict(db)
					if ma != mb:
						return ma > mb
			return TextNorm.fold(str(da.get("name", ""))) < TextNorm.fold(str(db.get("name", "")))
	)
	var sc_d: Dictionary = Dictionary(view.get("sect", {}))
	var head_id: String = str(Dictionary(sc_d.get("head", {})).get("id", ""))
	var head_title: String = _leader_title_for(sc_d) if head_id != "" else ""
	for m in items:
		var mr := _UI.hbox(null, 8)
		var m_ridx: int = _realm_index_from_dict(m)
		mr.add_child(
			Illustrated.medallion(
				PortraitPicker.texture_for(m.get("portrait", {})), 44.0 if compact else 48.0, false, null, m_ridx
			)
		)
		var mc := _UI.vbox(mr, 0)
		mc.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var l := _UI.link(null, str(m.name))
		LinkStyle.apply(l, "person", "neutral", "paper")
		var pid: String = str(m.id)
		l.pressed.connect(func(): open_requested.emit("person", pid, ""))
		mc.add_child(l)
		var sub_row := _UI.hbox(mc, 4)
		if m_ridx >= 0:
			var m_crest: Texture2D = UiSymbols.realm_tex(m_ridx)
			if m_crest != null:
				var mic: TextureRect = _UI.tex_rect(sub_row, m_crest, Vector2(16, 16))
				mic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				mic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var m_rank: String = ""
		if head_id != "" and pid == head_id and head_title != "":
			m_rank = head_title
		else:
			var m_rk: String = str(m.get("authored_rank", "")).strip_edges()
			if m_rk == "":
				m_rk = str(m.get("rank_key", m.get("sect_rank", ""))).strip_edges()
			if m_rk != "":
				m_rank = SectMembers.rank_title(
					null, m_rk, str(sc_d.get("name", "")), _active_locale(), str(m.get("gender", m.get("sex", "")))
				)
			if m_rank == "":
				m_rank = str(m.get("rank", ""))
		_UI.lbl(
			sub_row,
			" · ".join(
				[m_rank, Loc.en_realm(str(m.get("realm_label", "")), _loc())].filter(func(x): return str(x) != "")
			),
			0,
			null,
			false,
			&"RowLabel"
		)
		_roster_grid.add_child(mr)


func _build_facts(sc: Dictionary) -> void:
	_sec("facts", _t("ui.sect.the_sect"), "win_wiki")
	var levels: Dictionary = sc.get("levels", {})
	if not levels.is_empty():
		var parts: Array = []
		for k in levels:
			parts.append("%s %s" % [str(k), str(levels[k])])
		_rw(_t("ui.sect.levels"), ", ".join(parts))
	var regions: Array = Array(sc.get("regions", []))
	_rw(
		_t("ui.sect.holds_2"),
		(
			(_t("ui.sect.regions", {"p0": regions.size()}) + ", ".join(regions))
			if not regions.is_empty()
			else _t("ui.sect.no_region")
		)
	)
	var liege_d: Dictionary = Dictionary(sc.get("liege", {}))
	if str(liege_d.get("name", "")) != "":
		_link_row(_t("ui.sect.liege") + ": " + str(liege_d.get("name", "")), "sect", str(liege_d.get("id", "")), "")
	_build_sect_wonders(sc)


func _build_sect_wonders(sc: Dictionary) -> void:
	var wonders: Array = _sect_wonders_list(sc)
	var former_founded: Array = []
	if sc.has("founded_wonders") and sc.get("founded_wonders") is Array:
		for raw_fw in sc["founded_wonders"] as Array:
			if raw_fw is Dictionary and not bool((raw_fw as Dictionary).get("currently_held", true)):
				former_founded.append(raw_fw as Dictionary)
	if wonders.is_empty() and former_founded.is_empty():
		return
	for raw_w in wonders:
		if not (raw_w is Dictionary):
			continue
		var w: Dictionary = raw_w as Dictionary
		var wres: Dictionary = _resolve_wonder_name_and_lore(w)
		var wname: String = str(wres["name"])
		if wname == "":
			continue
		var wlore: String = str(wres["lore"])
		var wkind: String = str(w.get("kind", ""))
		var stg: int = int(w.get("stage", 0))
		var max_stg: int = int(w.get("max_stages", 0))
		var ref_i: int = int(w.get("refinement", 0))
		var ss: String = str(w.get("standing_state", "")).strip_edges()
		var cid: int = int(w.get("continent_id", -1))
		var card_panel := _UI.panel(
			_into,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 5.0 if compact else 6.0, 2),
			"SectWonder_%d" % cid,
			true
		)
		var hrow := _UI.hbox(card_panel, 8, "", true)
		var wtex: Texture2D = _wonder_banner_tex(wkind, stg)
		if wtex == null:
			wtex = _wonder_icon_tex(wkind, stg)
		if wtex != null:
			var thumb: PanelContainer = Illustrated.framed(
				wtex, Vector2(74, 48) if compact else Vector2(96, 60), wname
			)
			thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hrow.add_child(thumb)
		var col := _UI.vbox(hrow, 2, "", true)
		col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var stg_s: String = ("%d/%d" % [stg, max_stg]) if max_stg > 0 else ""
		if stg_s != "" and ref_i > 0:
			stg_s += " +%d" % ref_i
		var title_bits: PackedStringArray = PackedStringArray([wname])
		if stg_s != "":
			title_bits.append(stg_s)
		if ss != "" and ss != GreatProjects.STANDING_INTACT and _loc() != null and _loc().has_key("gp.state." + ss):
			title_bits.append(_t("gp.state." + ss))
		_UI.wlbl(col, " · ".join(title_bits), 13 if compact else 14, Illustrated.INK, &"HeadingLabel", "WonderTitle", true)
		if wlore != "":
			_UI.wlbl(col, wlore, 12 if compact else 13, Color(Illustrated.INK, 0.85), &"", "WonderLore", true)
	for fw in former_founded:
		var fwres: Dictionary = _resolve_wonder_name_and_lore(fw)
		var fwname: String = str(fwres["name"])
		if fwname == "":
			continue
		var holder_nm: String = str(fw.get("holder_name", "")).strip_edges()
		var f_cid: int = int(fw.get("continent_id", -1))
		var hist_panel := _UI.panel(
			_into,
			Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.65), 1, 5.0 if compact else 6.0, 2),
			"SectFoundedWonder_%d" % f_cid,
			true
		)
		var hcol := _UI.vbox(hist_panel, 2, "", true)
		var note_txt: String = (
			_t("ui.sect.founded_wonders_former", {"p0": holder_nm})
			if holder_nm != ""
			else _t("ui.sect.founded_wonders_unheld")
		)
		_UI.wlbl(hcol, "%s · %s" % [fwname, note_txt], 12 if compact else 13, Color(Illustrated.INK, 0.8), &"", "FoundedWonderLabel", true)


func _diplomacy_goal_label(gkind: String, gname: String, opp_name: String) -> String:
	match gkind:
		"compact_enforce":
			return _t("ui.sect.diplomacy_goal_compact")
		"border_clash":
			return _t("ui.sect.diplomacy_goal_border")
		"rebellion":
			return _t("ui.sect.diplomacy_goal_rebellion")
		_:
			var clean_g: String = gname.strip_edges()
			return clean_g if (clean_g != "" and clean_g != opp_name) else ""


func _build_diplomacy(v: Dictionary, sc: Dictionary) -> void:
	var dip: Dictionary = Dictionary(v.get("diplomacy", sc.get("diplomacy", {})))
	var wars: Array = Array(dip.get("wars", []))
	var allies: Array = Array(dip.get("allies", []))
	var truces: Array = Array(dip.get("truces", []))
	var rivals: Array = Array(dip.get("rivals", []))
	var actions: Array = Array(dip.get("actions", [])) if str(v.get("mode", "")) == "member" else []
	_sec("diplomacy", _t("ui.sect.diplomacy"), "badge_combat_jian" if not wars.is_empty() else "win_sect")
	if wars.is_empty() and allies.is_empty() and truces.is_empty() and rivals.is_empty():
		var peace_lbl: Label = _ln(_t("ui.sect.diplomacy_at_peace"))
		peace_lbl.name = "DiplomacyAtPeace"
		peace_lbl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
		if not actions.is_empty():
			_build_diplomacy_actions(actions)
		return
	var sub_fs: int = 12 if compact else 13
	if not wars.is_empty():
		var whdr := _UI.hbox(_into, 6)
		var war_col: Color = RosewoodTheme.semantic_bad_paper()
		var wlbl: Label = _UI.lbl(whdr, _t("ui.sect.diplomacy_wars"), sub_fs, war_col, false, &"HeadingLabel")
		wlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var wbadge := _UI.icon_pill(
			whdr,
			"status_warn",
			_t("ui.sect.diplomacy_badge_at_war", {"count": wars.size()}),
			Color("#3A1512"),
			war_col,
			Illustrated.BONE,
			12 if compact else 13,
			13 if compact else 14,
			"AtWarBadge"
		)
		wbadge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for raw_w in wars:
			if not (raw_w is Dictionary):
				continue
			var w: Dictionary = raw_w as Dictionary
			var opp_id: String = str(w.get("opponent_id", ""))
			var opp_name: String = str(w.get("opponent_name", opp_id))
			var role_txt: String = (
				_t("ui.sect.diplomacy_war_attacker")
				if str(w.get("role", "attacker")) == "attacker"
				else _t("ui.sect.diplomacy_war_defender")
			)
			var goal_txt: String = _diplomacy_goal_label(
				str(w.get("goal_kind", "")), str(w.get("goal_name", "")), opp_name
			)
			var ws_str: String = "%+d" % int(w.get("warscore", 0))
			var thr_i: int = maxi(1, int(w.get("threshold", 30)))
			var yr_i: int = int(w.get("began_year", 0))
			var rest: String = (
				_t(
					"ui.sect.diplomacy_war_row_goal",
					{"role": role_txt, "goal": goal_txt, "score": ws_str, "threshold": thr_i, "year": yr_i}
				)
				if goal_txt != ""
				else _t(
					"ui.sect.diplomacy_war_row",
					{"role": role_txt, "score": ws_str, "threshold": thr_i, "year": yr_i}
				)
			)
			_link_row(opp_name, "sect", opp_id, rest, -1, "status_warn")
	if not allies.is_empty():
		_UI.lbl(_into, _t("ui.sect.diplomacy_allies"), sub_fs, RosewoodTheme.semantic_good_paper(), false, &"HeadingLabel")
		for raw_a in allies:
			if not (raw_a is Dictionary):
				continue
			var a: Dictionary = raw_a as Dictionary
			var att_s: String = "%+d" % int(a.get("attitude", 0))
			_link_row(
				str(a.get("name", a.get("id", ""))),
				"sect",
				str(a.get("id", "")),
				_t("ui.sect.diplomacy_attitude", {"att": att_s}),
				-1,
				"sym_check_ok"
			)
	if not truces.is_empty():
		_UI.lbl(_into, _t("ui.sect.diplomacy_truces"), sub_fs, Color(Illustrated.INK, 0.85), false, &"HeadingLabel")
		for raw_tr in truces:
			if not (raw_tr is Dictionary):
				continue
			var tr: Dictionary = raw_tr as Dictionary
			var sl: int = maxi(0, int(tr.get("seasons_left", 0)))
			var yl: int = int(tr.get("years_left", 0))
			var tr_rest: String = (
				_t("ui.sect.diplomacy_truce_years", {"years": yl, "seasons": sl})
				if (sl >= 4 and yl > 0)
				else _t("ui.sect.diplomacy_truce_seasons", {"seasons": sl})
			)
			_link_row(
				str(tr.get("name", tr.get("id", ""))),
				"sect",
				str(tr.get("id", "")),
				tr_rest,
				-1,
				"sym_scroll"
			)
	if not rivals.is_empty():
		_UI.lbl(_into, _t("ui.sect.diplomacy_rivals"), sub_fs, Color("#7A331C"), false, &"HeadingLabel")
		for raw_r in rivals:
			if not (raw_r is Dictionary):
				continue
			var rv: Dictionary = raw_r as Dictionary
			var att_s: String = "%+d" % int(rv.get("attitude", 0))
			_link_row(
				str(rv.get("name", rv.get("id", ""))),
				"sect",
				str(rv.get("id", "")),
				_t("ui.sect.diplomacy_attitude", {"att": att_s}),
				-1,
				"sym_karma"
			)
	if not actions.is_empty():
		_build_diplomacy_actions(actions)


func _diplomacy_reason_text(reason: String, rparams: Dictionary) -> String:
	match reason:
		"rank_required":
			return _t("ui.sect.diplomacy.reason_rank", {"rank": str(rparams.get("rank", ""))})
		"cooldown":
			return _t("ui.sect.diplomacy.reason_cooldown", {"seasons": int(rparams.get("seasons", 0))})
		"insufficient_contribution":
			return _t(
				"ui.sect.diplomacy.reason_contrib",
				{"need": int(rparams.get("need", 0)), "have": int(rparams.get("have", 0))}
			)
		"insufficient_stones":
			return _t(
				"ui.sect.diplomacy.reason_stones",
				{
					"need": HudReadouts.stones_text(float(rparams.get("need", 0))),
					"have": HudReadouts.stones_text(float(rparams.get("have", 0))),
				}
			)
		"truce_rejected_score":
			return _t("ui.sect.diplomacy.reason_truce_score", {"score": "%+d" % int(rparams.get("warscore", 0))})
		"hostile_standing":
			return _t("ui.sect.diplomacy.reason_hostile")
		_:
			return _t("ui.centre.unavailable")


func _build_diplomacy_actions(actions: Array) -> void:
	var box := _UI.panel_vbox(
		_into,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 5.0 if compact else 6.0, 2),
		4 if compact else 6,
		"SectDiplomacyActions"
	)
	var hdr_row := _UI.hbox(box, 5)
	var htex: Texture2D = UiSymbols.tex("sym_scroll")
	if htex != null:
		var hic: TextureRect = _UI.tex_rect(hdr_row, htex, Vector2(14 if compact else 16, 14 if compact else 16))
		hic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		hic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(
		hdr_row,
		_t("ui.sect.diplomacy.actions_heading"),
		13 if compact else 14,
		Illustrated.INK,
		&"HeadingLabel",
		"",
		true
	)
	var body_fs: int = 12 if compact else 13
	for raw_act in actions:
		if not (raw_act is Dictionary):
			continue
		var act: Dictionary = raw_act as Dictionary
		var aid: String = str(act.get("id", ""))
		var tid: String = str(act.get("target_sect_id", ""))
		var tname: String = str(act.get("target_sect_name", tid))
		var extra: Dictionary = Dictionary(act.get("extra", {}))
		var contrib_cost: int = int(act.get("contribution_cost", 0))
		var use_cp: bool = _copay_active() and act.has("ok_with_copay")
		var stone_cost: int = (
			int(act.get("player_share_with_copay", act.get("stone_cost", 0)))
			if use_cp
			else int(act.get("stone_cost", 0))
		)
		var stones_s: String = HudReadouts.stones_text(float(stone_cost))
		var act_ok: bool = bool(act.get("ok_with_copay", false)) if use_cp else bool(act.get("ok", false))
		var act_reason: String = (
			str(act.get("reason_with_copay", act.get("reason", "")))
			if use_cp
			else str(act.get("reason", ""))
		)
		var act_rparams: Dictionary = (
			Dictionary(act.get("reason_params_with_copay", act.get("reason_params", {})))
			if use_cp
			else Dictionary(act.get("reason_params", {}))
		)
		var why: String = "" if act_ok else _diplomacy_reason_text(act_reason, act_rparams)
		var icon_id: String = "sym_scroll"
		var title_s: String = ""
		var desc_s: String = ""
		var btn_s: String = ""
		var confirm_s: String = ""
		match aid:
			"rally_war_banner":
				icon_id = "status_warn"
				title_s = _t("ui.sect.diplomacy.action_rally", {"sect": tname})
				desc_s = _t(
					"ui.sect.diplomacy.desc_rally",
					{
						"shift": int(extra.get("warscore_shift", 6)),
						"contrib": int(extra.get("contribution_gain", 120)),
						"stones": stones_s,
					}
				)
				btn_s = _t("ui.sect.diplomacy.btn_rally")
				confirm_s = _t(
					"ui.sect.diplomacy.confirm_rally",
					{
						"sect": tname,
						"stones": stones_s,
						"shift": int(extra.get("warscore_shift", 6)),
						"contrib": int(extra.get("contribution_gain", 120)),
					}
				)
			"propose_truce":
				icon_id = "sym_scroll"
				title_s = _t("ui.sect.diplomacy.action_truce", {"sect": tname})
				desc_s = _t(
					"ui.sect.diplomacy.desc_truce",
					{
						"seasons": int(extra.get("truce_seasons", 15)),
						"contrib": contrib_cost,
						"stones": stones_s,
					}
				)
				btn_s = _t("ui.sect.diplomacy.btn_truce")
				confirm_s = _t(
					"ui.sect.diplomacy.confirm_truce",
					{
						"sect": tname,
						"seasons": int(extra.get("truce_seasons", 15)),
						"contrib": contrib_cost,
						"stones": stones_s,
					}
				)
			"send_pact_envoy":
				icon_id = "sym_check_ok"
				title_s = _t("ui.sect.diplomacy.action_envoy", {"sect": tname})
				desc_s = _t(
					"ui.sect.diplomacy.desc_envoy",
					{
						"gain": int(extra.get("attitude_gain", 12)),
						"att": "%+d" % int(extra.get("attitude", 0)),
						"line": int(extra.get("pact_line", 40)),
						"contrib": contrib_cost,
						"stones": stones_s,
					}
				)
				btn_s = _t("ui.sect.diplomacy.btn_envoy")
				confirm_s = _t(
					"ui.sect.diplomacy.confirm_envoy",
					{
						"sect": tname,
						"contrib": contrib_cost,
						"stones": stones_s,
						"gain": int(extra.get("attitude_gain", 12)),
					}
				)
			_:
				continue
		var arm_key: String = "diplo:%s:%s" % [aid, tid]
		var card := _UI.vbox(box, 2, "DiploCard_%s_%s" % [aid, tid])
		var trow := _UI.hbox(card, 5)
		var itex: Texture2D = UiSymbols.tex(icon_id)
		if itex != null:
			var ic: TextureRect = _UI.tex_rect(trow, itex, Vector2(14 if compact else 15, 14 if compact else 15))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(trow, title_s, body_fs, Illustrated.INK, &"RowLabel", "", true)
		_UI.wlbl(card, desc_s, 11 if compact else 12, Color(Illustrated.INK, 0.8), &"", "", true)
		if _armed == arm_key and not locked:
			var cbox := _UI.vbox(card, 3, "ConfirmDiplo_%s_%s" % [aid, tid])
			_UI.wlbl(cbox, confirm_s, body_fs, Illustrated.INK, &"", "", true)
			var crow := _UI.hbox(cbox, 6)
			var ok_b := _UI.btn(
				crow,
				_t("ui.dao_do.confirm"),
				func():
					var diplo_payload: Dictionary = {"action": aid, "target_sect_id": tid}
					if _use_treasury_copay:
						diplo_payload["use_treasury_copay"] = true
					_confirm("sect_diplomacy_action", [diplo_payload]),
				"ConfirmDiploBtn_%s_%s" % [aid, tid],
				&"CommitButton"
			)
			_set_btn_icon(ok_b, icon_id, 14)
			var ca_b := _UI.btn(crow, _t("ui.dao_do.cancel"), cancel_inline, "CancelDiploBtn_%s_%s" % [aid, tid])
			focus_later(ca_b)
		else:
			var brow := _UI.hbox(card, 6)
			var act_b := _arm_button(btn_s, arm_key, brow, why)
			act_b.name = "DiploAction_%s_%s" % [aid, tid]
			act_b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			_set_btn_icon(act_b, icon_id, 14)
			_UI.style_wood_btn(act_b, false)


func _build_beast_hall(v: Dictionary, sc: Dictionary) -> void:
	var bh: Dictionary = Dictionary(v.get("beast_hall", {}))
	var sect_id: String = str(sc.get("id", ""))
	if sect_id == "":
		return
	var min_standing: int = int(bh.get("min_standing", 10))
	var standing: int = int(bh.get("standing", v.get("you", {}).get("standing", v.get("join", {}).get("standing", 0))))
	var already_bought: bool = bool(bh.get("bought", false))
	var stones: float = float(bh.get("stones", -1.0))
	var offers: Array = Array(bh.get("offers", []))
	if offers.is_empty():
		var price_lt: int = int(bh.get("price_lt", 144))
		offers = [
			{
				"kind": "beast_egg",
				"name": _t("ui.map.starter_spirit_beast_egg_t0"),
				"price_lt": price_lt,
				"summary": _t("ui.map.tier_0_spirit_beast_egg_hatch_in_inventory_1")
			},
			{
				"kind": "insect_brood",
				"name": _t("ui.map.starter_spirit_insect_brood_t0"),
				"price_lt": price_lt,
				"summary": _t("ui.map.tier_0_spirit_insect_brood_hatch_in_inventor")
			},
		]
	var col := _UI.panel_vbox(
		_into, Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2), 4, "SectBeastHall"
	)
	var hdr_row := _UI.hbox(col, 6)
	var bh_tex: Texture2D = UiSymbols.tex("win_beasts")
	if bh_tex != null:
		var bh_ic: TextureRect = _UI.tex_rect(hdr_row, bh_tex, Vector2(18, 18))
		bh_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bh_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hdr := _UI.lbl(
		hdr_row, _t("ui.sect.sect_beast_hall_ngu_thu_uong_0_seasons_1_sta"), 14 if compact else 0, null, true, &"HeadingLabel", "", true
	)
	hdr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if already_bought:
		var done_row := _UI.hbox(col, 5)
		var ok_t: Texture2D = UiSymbols.tex("sym_check_ok")
		if ok_t != null:
			var oic: TextureRect = _UI.tex_rect(done_row, ok_t, Vector2(15, 15))
			oic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			oic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(done_row, "✓ " + _t("ui.sect.already_claimed_this_sect_s_starter_companio"), 0, RosewoodTheme.semantic_good_paper(), &"", "BeastHallUsed", true)
		return
	for raw_o in offers:
		if not (raw_o is Dictionary):
			continue
		var o: Dictionary = raw_o as Dictionary
		var okind: String = str(o.get("kind", "beast_egg"))
		var oname: String = str(o.get("name", okind))
		var oprice: int = int(o.get("price_lt", 144))
		var arm_key: String = "beast_hall:" + okind
		var why: String = ""
		if standing < min_standing:
			why = _t("ui.sect.needs_standing_have", {"p0": min_standing, "p1": standing})
		elif stones >= 0.0 and stones < float(oprice):
			why = _t("ui.sect.needs_linh_thach", {"p0": HudReadouts.stones_text(float(oprice))})
		elif bool(o.get("disabled", false)):
			why = str(o.get("reason", _t("ui.centre.unavailable")))
		var orow := _UI.hbox(col, 6, "BeastHallOffer_" + okind)
		var otex: Texture2D = UiSymbols.tex("sym_insect" if okind == "insect_brood" else "win_beasts")
		if otex != null:
			var oic: TextureRect = _UI.tex_rect(orow, otex, Vector2(16, 16))
			oic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			oic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var stones_unit: String = _t("ui.hud.box.stones")
		var zero_seasons: String = _t("ui.outliner.seasons", {"p0": 0})
		var offer_raw: String = "%s · %s %s (%s)" % [oname, HudReadouts.stones_text(float(oprice)), stones_unit, zero_seasons]
		var olbl: RichTextLabel = _UI.rtxt(
			orow, UiSymbols.auto_decorate_line(offer_raw, 14, true), 14, Illustrated.INK, true, "", true
		)
		olbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		if str(o.get("summary", "")) != "":
			olbl.mouse_filter = Control.MOUSE_FILTER_STOP
			TooltipLayer.set_tip(
				olbl,
				{
					"title": oname,
					"fact": "%s %s · %s" % [HudReadouts.stones_text(float(oprice)), stones_unit, zero_seasons],
					"summary": str(o.get("summary", ""))
				}
			)
		if _armed == arm_key and not locked:
			var cbox := _UI.vbox(col, -1, "ConfirmBeastHall_" + okind)
			_UI.wlbl(
				cbox,
				_t(
					"ui.sect.buy_from_for_linh_thach_0_seasons_limit_1_pe",
					{"p0": oname, "p1": str(sc.get("name", "")), "p2": HudReadouts.stones_text(float(oprice))}
				)
			)
			var cr := _UI.hbox(cbox, 6)
			var conf_b := _UI.btn(
				cr,
				_t("ui.sect.buy_lt", {"p0": HudReadouts.stones_text(float(oprice))}),
				_confirm.bind("buy_sect_starter_companion", [sect_id, okind]),
				"Confirm",
				&"CommitButton"
			)
			_set_btn_icon(conf_b, "lt", 14)
			var ca_b := _UI.btn(cr, _t("ui.dao_do.cancel"), cancel_inline, "Cancel")
			focus_later(ca_b)
		else:
			var buy_b := _arm_button(_t("ui.sect.buy"), arm_key, orow, why)
			buy_b.name = "BuyBeastHall_" + okind
			_set_btn_icon(buy_b, "lt", 14)


func _has_talisman_hall(v: Dictionary, sc: Dictionary) -> bool:
	var halls: Dictionary = Dictionary(sc.get("halls", {}))
	if int(halls.get("talisman_hall", 0)) > 0:
		return true
	return bool(Dictionary(v.get("talisman_hall", {})).get("present", false))


func _build_talisman_hall(v: Dictionary, sc: Dictionary) -> void:
	if not _has_talisman_hall(v, sc):
		return
	var halls: Dictionary = Dictionary(sc.get("halls", {}))
	var hall_lv: int = maxi(1, int(halls.get("talisman_hall", Dictionary(v.get("talisman_hall", {})).get("level", 1))))
	var wrap := _UI.vbox(_into, 4, "SectTalismanHall")
	var trow := _UI.hbox(wrap, 6)
	var ttex: Texture2D = UiSymbols.tex("sym_talisman")
	if ttex != null:
		var tic: TextureRect = _UI.tex_rect(trow, ttex, Vector2(16, 16))
		tic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t_raw: String = _t("ui.sect.sect_talisman_hall_level_draw_success_at_sec", {"p0": hall_lv, "p1": hall_lv * 3})
	_UI.rtxt(trow, UiSymbols.auto_decorate_line(t_raw, 14, true), 14, Illustrated.INK, true, "", true)
	var open_ts := _UI.btn(
		wrap,
		_t("ui.abode.open_talisman_workshop"),
		func(): open_requested.emit("talismans", "tab:0|return:map", ""),
		"OpenTalismanWorkshop_sect_hall",
		&"",
		Vector2.ZERO,
		{
			"title": _t("ui.abode.talisman_workshop"),
			"summary": _t("ui.sect.open_the_talisman_workshop_tab_1_using_this")
		}
	)
	_UI.style_wood_btn(open_ts, false)
	_set_btn_icon(open_ts, "building:talisman_hall", 15)
	_UI.ctl(
		open_ts, {"sfh": Control.SIZE_SHRINK_BEGIN, "a11y": _t("ui.sect.open_talisman_workshop_from_sect_talisman_ha")}
	)


func _build_leave() -> void:
	_sec("leave", _t("ui.sect.leaving"), "win_sect")
	var lp: Dictionary = view.get("leave_preview", {})
	_ln(_t("ui.sect.either_way_you_leave_your_rank_your_standing"))
	if _armed == "leave" and not locked:
		_confirm_row(
			_t("ui.sect.leave_on_good_terms_you_lose_your_rank_the_s", {"p0": int(lp.get("standing_now", 0))}),
			"leave_sect",
			[false],
			"status_warn"
		)
	elif _armed == "desert" and not locked:
		_confirm_row(
			_t(
				"ui.sect.desert_the_sect_s_standing_with_you_falls_fr",
				{
					"p0": int(lp.get("standing_now", 0)),
					"p1": int(lp.get("desert_standing", 0)),
					"p2":
					(
						(" " + _t("ui.sect.and_it_will_treat_you_as_hostile"))
						if bool(lp.get("desert_hostile", false))
						else ""
					)
				}
			),
			"leave_sect",
			[true],
			"status_warn"
		)
	else:
		var row := _UI.hbox(_into)
		_arm_button(_t("ui.sect.leave_on_good_terms"), "leave", row, "").name = "Leave"
		_arm_button(_t("ui.sect.desert"), "desert", row, "").name = "Desert"


func _arm_button(text: String, what: String, parent: Control, reason: String) -> Button:
	var b := Button.new()
	var why: String = reason
	if locked:
		why = _t("ui.window.locked_event_waits")
	b.text = text + ((" — " + why) if why != "" and not locked else "")
	b.disabled = why != ""
	b.accessibility_name = text + ((": " + why) if why != "" else "")
	var tip: Variant = {"title": text, "summary": why} if why != "" else null
	if tip != null:
		TooltipLayer.set_tip(b, tip)
	b.pressed.connect(_arm.bind(what))
	if locked:
		var wrap := _UI.hbox(parent, 6, "LockedActionRow")
		wrap.add_child(b)
		var badge: PanelContainer = lock_badge(tip)
		wrap.add_child(badge)
		b.set_meta(&"lock_badge", badge)
	else:
		parent.add_child(b)
	return b


func _arm(what: String) -> void:
	_armed = what
	_rebuild()


func _confirm_row(text: String, action: String, args: Array, icon_id: String = "") -> void:
	var arow := _UI.hbox(_into, 6)
	if icon_id != "":
		var itex: Texture2D = UiSymbols.tex(icon_id)
		if itex != null:
			var ic: TextureRect = _UI.tex_rect(arow, itex, Vector2(16, 16))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ask := _UI.wlbl(arow, "  " + text, 0, null, &"", "", true)
	ask.accessibility_name = text + " " + _t("ui.abode.confirm_or_cancel")
	var row := _UI.hbox(_into)
	_UI.btn(row, _t("ui.dao_do.confirm"), _confirm.bind(action, args), "Confirm", &"CommitButton")
	var cancel := _UI.btn(row, "", cancel_inline, "Cancel")
	cancel.text = _t("ui.dao_do.cancel")
	focus_later(cancel)


func _confirm(action: String, args: Array) -> void:
	_armed = ""
	action_requested.emit(action, args)


# A great sect's card on the loose view: horizontal split card (framed seat painting on the left, name, path/craft/size,
# seat/region, and Visit button on the right) so all 7 Great Sects fit cleanly at 1080p and full cards sit above the fold
# at 720p without slicing through hero art.
func _great_card(g: Dictionary) -> PanelContainer:
	var card := _UI.panel(
		null, Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2), "Great_" + str(g.id), true
	)
	var hrow := _UI.hbox(card, 10)
	var art_size := Vector2(140, 86) if compact else Vector2(156, 100)
	var art: PanelContainer = Illustrated.framed(
		PortraitPicker.place_painting(int(g.get("seat_art", -1))), art_size, str(g.get("seat", ""))
	)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(art)
	var col := _UI.vbox(hrow, 2, "", true)
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var nm := _UI.link(null, str(g.name) + ((" " + str(g.name_han)) if str(g.get("name_han", "")) != "" else ""))
	LinkStyle.apply(nm, "person", "neutral", "paper")
	nm.add_theme_font_size_override("font_size", 18)
	var gid: String = str(g.id)
	nm.pressed.connect(func(): open_requested.emit("sect", gid, ""))
	col.add_child(nm)
	var g_align: String = _localize_alignment(str(g.get("alignment", "")))
	var g_craft: String = _localize_craft(str(g.get("specialty", "")), str(g.get("specialty_name", "")))
	_UI.wlbl(
		col,
		" · ".join(
			[g_align, g_craft, _t("ui.sect.members_2", {"p0": int(g.get("members", 0))})].filter(
				func(x): return str(x) != "" and str(x) != _t("ui.sect.members_2", {"p0": 0})
			)
		),
		0,
		null,
		&"RowLabel"
	)
	_UI.wlbl(
		col,
		" · ".join(
			[_t("ui.sect.seat", {"p0": str(g.seat)}) if str(g.get("seat", "")) != "" else "", str(g.get("region", ""))].filter(
				func(x): return str(x) != ""
			)
		),
		0,
		Color(Illustrated.INK, 0.85),
		&"RowLabel"
	)
	var b := _UI.btn(null, "", Callable(), "Visit_" + gid)
	if bool(g.get("here", false)):
		b.text = _t("ui.sect.you_are_at_its_seat")
		b.disabled = true
		_set_btn_icon(b, "win_places", 14)
		TooltipLayer.set_tip(
			b,
			{"title": _t("ui.sect.visit_the_seat"), "summary": _t("ui.sect.you_are_here_open_the_sect_to_ask_to_join")}
		)
	else:
		b.text = _t("ui.sect.visit_the_seat_2")
		_set_btn_icon(b, "win_places", 14)
		var seat_id: String = str(g.get("seat_id", ""))
		b.disabled = locked or seat_id == ""
		TooltipLayer.set_tip(
			b,
			{
				"title": _t("ui.sect.visit_the_seat"),
				"summary":
				(
					_t("ui.window.locked_event_waits")
					if locked
					else _t("ui.sect.choose_travel_to_as_this_season_s_focus", {"p0": str(g.seat)})
				)
			}
		)
		b.pressed.connect(func(): action_requested.emit("travel_place", [seat_id]))
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.add_child(b)
	return card


# Standing (−100 to 100) as a meter under its row: the bar from the centre, red below 0, green above, the number in it.
func _standing_meter(st: float, parent: Control) -> void:
	var r := _UI.hbox(null, 6)
	var neg: ProgressBar = Illustrated.gauge(clampf(-st / 100.0, 0.0, 1.0), RosewoodTheme.semantic_bad_bar(), 10.0)
	neg.fill_mode = ProgressBar.FILL_END_TO_BEGIN
	neg.custom_minimum_size = Vector2(90, 10)
	var pos: ProgressBar = Illustrated.gauge(clampf(st / 100.0, 0.0, 1.0), RosewoodTheme.semantic_good_bar(), 10.0)
	pos.custom_minimum_size = Vector2(90, 10)
	for g in [neg, pos]:
		g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(g)
	_UI.lbl(r, _t("ui.sect.standing_2", {"p0": "%+d" % (int(st))}), 0, null, false, &"RowLabel")
	r.accessibility_name = _t("ui.sect.standing_of_100_to_100", {"p0": int(st)})
	parent.add_child(r)


# The sect's formation teaching (Formations rule 8; sects_teaching.json) and authored Công Pháp manuals
# (Tàng Kinh Các / Scripture Pavilion): formations carry their shape, rank gate, contribution cost, and Learn confirm;
# manuals surface their signature badge, required rank, grade, eligibility, and pavilion source (informational).
func _build_teaching(v: Dictionary) -> void:
	var formations: Array = Array(v.get("teaching", []))
	var manuals: Array = Array(v.get("teaching_manuals", []))
	if formations.is_empty() and manuals.is_empty():
		return
	if not formations.is_empty():
		_sec("teaching", _t("ui.sect.formations_taught_tran_o"), "building:formation_hall")
		_ln(_t("ui.sect.learned_formations_appear_in_your_combat_tab"))
		var grid: GridContainer = Illustrated.grid(_into, 1 if compact else 2, 8)
		grid.name = "Teaching"
		for t in formations:
			var card := _UI.panel(
				null, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2), "Teach_" + str(t.id), true
			)
			var row := _UI.hbox(card, 8)
			var th := FormationBoard.new()
			th.thumb = true
			th.custom_minimum_size = Vector2(64, 64)
			th.dim = 1.0 if bool(t.ok) or bool(t.known) else 0.55
			th.show_view(t.view)
			var thb := _UI.panel(row, Illustrated.box(Color("#1B120C"), Illustrated.BRASS_DIM, 1, 2.0, 3))
			thb.add_child(th)
			var col := _UI.vbox(row, -1, "", true)
			_UI.wlbl(col, "%s · %s" % [str(t.name), str(t.name_vi)])
			var req_raw: String = _t(
				"ui.sect.grade_and_above_contribution", {"p0": int(t.grade), "p1": str(t.rank_name), "p2": int(t.cost)}
			)
			_UI.rtxt(col, UiSymbols.auto_decorate_line(req_raw, 14, true), 14, Illustrated.INK, true, "", true)
			var tid: String = str(t.id)
			if bool(t.known):
				var krow := _UI.hbox(col, 4)
				var ok_t: Texture2D = UiSymbols.tex("sym_check_ok")
				if ok_t != null:
					var kic: TextureRect = _UI.tex_rect(krow, ok_t, Vector2(14, 14))
					kic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					kic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_UI.lbl(krow, "✓ " + _t("ui.char.known"), 0, RosewoodTheme.semantic_good_paper())
			elif _armed == "teach:" + tid and not locked:
				var rr := _UI.hbox(col)
				var ok := _UI.btn(
					rr,
					_t("ui.sect.learn_for_contribution", {"p0": int(t.cost)}),
					Callable(),
					"ConfirmLearn",
					&"CommitButton"
				)
				_set_btn_icon(ok, "sect", 14)
				ok.pressed.connect(
					func():
						_armed = ""
						action_requested.emit("learn_sect_diagram", [tid])
				)
				var no := _UI.btn(rr, _t("ui.dao_do.cancel"))
				no.pressed.connect(
					func():
						_armed = ""
						show_view(view, "teaching", locked)
				)
			else:
				var b := _UI.btn(
					col,
					_t("ui.sect.learn"),
					Callable(),
					"Learn_" + tid,
					&"",
					Vector2.ZERO,
					{
						"title": str(t.name),
						"fact": str(t.reason) if not bool(t.ok) else _t("ui.sect.contribution", {"p0": int(t.cost)}),
						"summary": str(t.idea)
					},
					locked or not bool(t.ok)
				)
				_set_btn_icon(b, "sym_formation", 14)
				b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				b.pressed.connect(
					func():
						_armed = "teach:" + tid
						show_view(view, "teaching", locked)
				)
			TooltipLayer.set_tip(card, {"title": "%s · %s" % [str(t.name), str(t.name_vi)], "summary": str(t.idea)})
			grid.add_child(card)
	else:
		_sec(
			"teaching",
			_t("ui.sect.teaching_manuals_heading"),
			"building:scripture_pavilion"
		)
	if not manuals.is_empty():
		_build_teaching_manuals(manuals, not formations.is_empty())


func _build_teaching_manuals(manuals: Array, show_subheading: bool) -> void:
	if show_subheading:
		var hdr := _UI.hbox(_into, 6, "TeachingManualsHeader", true)
		var pav_ic: Texture2D = UiSymbols.tex("building:scripture_pavilion")
		if pav_ic != null:
			var ic := _UI.tex_rect(hdr, pav_ic, Vector2(18, 18), TextureRect.STRETCH_KEEP_ASPECT_CENTERED)
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(
			hdr,
			_t("ui.sect.teaching_manuals_heading"),
			14 if compact else 15,
			Illustrated.INK,
			&"HeadingLabel",
			"TeachingManualsTitle",
			true
		)
	_ln(_t("ui.sect.teaching_manuals_note"))
	var m_grid: GridContainer = Illustrated.grid(_into, 1 if compact else 2, 8)
	m_grid.name = "TeachingManuals"
	var l: Loc = _loc()
	var lang: String = _active_locale()
	var pavilion_lbl: String = _t("ui.sect.scripture_pavilion")
	var sig_lbl: String = _t("ui.sect.manual_signature")
	for raw_m in manuals:
		if not (raw_m is Dictionary):
			continue
		var m: Dictionary = raw_m as Dictionary
		var mid: String = str(m.get("id", "")).strip_edges()
		if mid == "":
			continue
		var m_name: String = str(m.get("name", mid)).strip_edges()
		var m_lore: String = str(m.get("summary", "")).strip_edges()
		if l != null:
			var ov_nm: String = l.resolve_optional_data("items_cong_phap", mid, "name").strip_edges()
			if ov_nm != "" and not ov_nm.begins_with("[MISSING:"):
				m_name = ov_nm
			var ov_lr: String = l.resolve_optional_data("items_cong_phap", mid, "lore").strip_edges()
			if ov_lr != "" and not ov_lr.begins_with("[MISSING:"):
				m_lore = ov_lr
		var rank_key: String = str(m.get("rank", "")).strip_edges()
		var req_rank: String = (
			SectMembers.rank_title(null, rank_key, "", lang)
			if rank_key != ""
			else str(m.get("rank_name", "")).strip_edges()
		)
		var grade_lbl: String = str(m.get("grade_name", "")).strip_edges()
		if grade_lbl == "":
			grade_lbl = "Grade %d" % int(m.get("grade", 0))
		else:
			grade_lbl = _t_dyn(grade_lbl)
		var is_sig: bool = bool(m.get("is_signature", false))
		var is_known: bool = bool(m.get("known", false))
		var is_elig: bool = bool(m.get("eligible", false))

		var card := _UI.panel(
			null,
			Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS if is_sig else Illustrated.BRASS_DIM, 1, 6.0, 2),
			"TeachManual_" + mid,
			true
		)
		var row := _UI.hbox(card, 8)
		var icon_p: String = str(m.get("icon", "")).strip_edges()
		var m_tex: Texture2D = Illustrated.tex(icon_p) if icon_p != "" else null
		if m_tex == null:
			m_tex = UiSymbols.tex("building:scripture_pavilion")
		if m_tex != null:
			var thumb_px: float = 44.0 if compact else 52.0
			var thumb := Illustrated.framed(m_tex, Vector2(thumb_px, thumb_px), m_name)
			thumb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(thumb)
		var col := _UI.vbox(row, 2, "", true)
		var title_flow := HFlowContainer.new()
		title_flow.add_theme_constant_override("h_separation", 6)
		title_flow.add_theme_constant_override("v_separation", 2)
		col.add_child(title_flow)
		_UI.lbl(title_flow, m_name, 13 if compact else 14, Illustrated.INK, false, &"RowLabel", "ManualName_" + mid)
		if is_sig:
			var sig_pill := _UI.panel(
				title_flow,
				Illustrated.box(Color("#EFE2C2"), Illustrated.BRASS, 1, 3.0, 2),
				"ManualSignature_" + mid
			)
			sig_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_UI.lbl(sig_pill, sig_lbl, 11, Illustrated.INK, false, &"RowLabel")
		var meta_parts: PackedStringArray = PackedStringArray()
		if grade_lbl != "":
			meta_parts.append(grade_lbl)
		if req_rank != "":
			meta_parts.append(req_rank)
		if not meta_parts.is_empty():
			_UI.wlbl(col, " · ".join(meta_parts), 12 if compact else 13, Color(Illustrated.INK, 0.88), &"", "", true)
		if is_known:
			var krow := _UI.hbox(col, 4)
			var ok_t: Texture2D = UiSymbols.tex("sym_check_ok")
			if ok_t != null:
				var kic: TextureRect = _UI.tex_rect(krow, ok_t, Vector2(14, 14))
				kic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				kic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_UI.lbl(krow, "✓ " + _t("ui.char.known"), 12 if compact else 13, RosewoodTheme.semantic_good_paper())
		elif is_elig:
			_UI.wlbl(
				col,
				_t("ui.sect.manual_eligible_source", {"p0": pavilion_lbl}),
				12 if compact else 13,
				RosewoodTheme.semantic_good_paper(),
				&"",
				"ManualStatus_" + mid,
				true
			)
		else:
			_UI.wlbl(
				col,
				_t("ui.sect.manual_rank_required", {"p0": req_rank, "p1": pavilion_lbl}),
				12 if compact else 13,
				Color(Illustrated.INK, 0.72),
				&"",
				"ManualStatus_" + mid,
				true
			)
		var tip_fact_parts: PackedStringArray = PackedStringArray()
		if is_sig:
			tip_fact_parts.append(sig_lbl)
		if grade_lbl != "":
			tip_fact_parts.append(grade_lbl)
		if req_rank != "":
			tip_fact_parts.append(req_rank)
		tip_fact_parts.append(pavilion_lbl)
		TooltipLayer.set_tip(
			card,
			{
				"title": m_name,
				"fact": " · ".join(tip_fact_parts),
				"summary": m_lore,
			}
		)
		m_grid.add_child(card)


func _treasury_reason_text(reason: String) -> String:
	match reason:
		"not_in_sect":
			return _t("ui.sect.reason.not_in_sect")
		"not_at_sect_location":
			return _t("ui.sect.reason.not_at_sect")
		"hostile_or_expelled", "hostile_standing":
			return _t("ui.sect.reason.hostile_or_expelled")
		"rank_too_low", "rank_required":
			return _t("ui.sect.reason.rank_too_low")
		"already_purchased":
			return _t("ui.sect.reason.already_purchased")
		"insufficient_contribution":
			return _t("ui.sect.reason.insufficient_cp")
		"insufficient_stones":
			return _t("ui.sect.reason.insufficient_lt")
		"cooldown":
			return _t("ui.sect.reason.cooldown")
		"no_vassals":
			return _t("ui.sect.reason.no_vassals")
		"no_compact_keeper":
			return _t("ui.sect.reason.no_compact_keeper")
		"no_eligible_target":
			return _t("ui.sect.reason.no_petition_target")
		"contested_seat":
			return _t("ui.sect.reason.contested_seat")
		"already_head":
			return _t("ui.sect.reason.already_head")
		"realm_too_low":
			return _t("ui.sect.reason.realm_too_low")
		"insufficient_standing":
			return _t("ui.sect.reason.insufficient_standing")
		"succession_expired", "head_succession_expired":
			return _t("ui.sect.reason.succession_expired")
		"no_open_succession":
			return _t("ui.sect.reason.no_open_succession")
		"head_trial_cooldown":
			return _t("ui.sect.reason.head_trial_cooldown")
		"admission_refused":
			return _t("ui.sect.reason.admission_refused")
		"ineligible":
			return _t("ui.sect.reason.ineligible")
		_:
			return reason.replace("_", " ").capitalize() if reason != "" else _t("ui.centre.unavailable")


func _vassal_state_label(st: String) -> String:
	match st.strip_edges().to_lower():
		"loyal":
			return _t("ui.sect.vassal_state.loyal")
		"restless":
			return _t("ui.sect.vassal_state.restless")
		"defiant":
			return _t("ui.sect.vassal_state.defiant")
		_:
			return st.capitalize()


func _format_rule28_reasons(raw_reasons: Array, fallback_reason: String, is_elder_or_head: bool) -> String:
	var out: PackedStringArray = PackedStringArray()
	for r in raw_reasons:
		var rs: String = str(r).strip_edges()
		if rs != "":
			out.append(_localize_rule28_reason(rs))
	if out.is_empty() and fallback_reason.strip_edges() != "":
		out.append(_localize_rule28_reason(fallback_reason.strip_edges()))
	if out.is_empty():
		out.append(_treasury_reason_text("rank_too_low" if not is_elder_or_head else "ineligible"))
	return "; ".join(out)


func _localize_rule28_reason(raw: String) -> String:
	var low: String = raw.strip_edges().to_lower()
	if not low.contains(" "):
		return _treasury_reason_text(low)
	if low.contains("must hold") or low.contains("rank"):
		return _treasury_reason_text("rank_too_low")
	if low.contains("realm"):
		return _treasury_reason_text("realm_too_low")
	if low.contains("standing"):
		return _treasury_reason_text("insufficient_standing")
	if low.contains("contribution"):
		return _treasury_reason_text("insufficient_contribution")
	if low.contains("hostile") or low.contains("expelled"):
		return _treasury_reason_text("hostile_or_expelled")
	if low.contains("cooldown"):
		return _treasury_reason_text("head_trial_cooldown")
	if low.contains("expired"):
		return _treasury_reason_text("succession_expired")
	if low.contains("no open head"):
		return _treasury_reason_text("no_open_succession")
	if low.contains("already hold"):
		return _treasury_reason_text("already_head")
	return raw


func _treasury_category_label(cat: String) -> String:
	match cat:
		"specialty_herb":
			return _t("ui.sect.treasury.cat_herb")
		"cleansing_pill":
			return _t("ui.sect.treasury.cat_pill")
		"refining_material":
			return _t("ui.sect.treasury.cat_material")
		"breakthrough_ingredient":
			return _t("ui.sect.treasury.cat_breakthrough")
		_:
			return cat.replace("_", " ").capitalize()


func _dial_display_name(dial_key: String) -> String:
	match dial_key:
		"tax":
			return _t("ui.sect.dial.tax")
		"expansion":
			return _t("ui.sect.dial.expansion")
		"openness":
			return _t("ui.sect.dial.openness")
		"war_readiness":
			return _t("ui.sect.dial.war_readiness")
		"recruitment":
			return _t("ui.sect.dial.recruitment")
		_:
			return dial_key.replace("_", " ").capitalize()


func _build_enforcement_hall(v: Dictionary, sc: Dictionary) -> void:
	var enf: Dictionary = Dictionary(v.get("enforcement", {}))
	var pt: Dictionary = Dictionary(v.get("pavilion_treasury", {}))
	var you_d: Dictionary = Dictionary(v.get("you", {}))
	var enf_status: String = str(enf.get("status", "")).to_lower()
	var has_warn: bool = bool(enf.get("warning", enf.get("enforcement_warning", you_d.get("enforcement_warning", false)))) or enf_status == "warning" or int(enf.get("warning_count", 0)) > 0
	var is_expelled: bool = bool(enf.get("expelled", enf.get("expelled_from_sect", false))) or enf_status == "expelled"
	var is_hostile_pt: bool = bool(pt.get("hostile_or_expelled", false))
	if not has_warn and not is_expelled and not is_hostile_pt:
		return
	var sect_id: String = str(sc.get("id", ""))
	_sec(
		"enforcement",
		_t("ui.sect.enforcement_hall_title"),
		"status_warn"
	)
	var panel := _UI.panel_vbox(
		_into,
		Illustrated.box(Color("#F3DFD6"), Illustrated.CINNABAR, 2, 6.0, 3),
		4,
		"SectEnforcementPanel"
	)
	if is_expelled:
		var reason_s: String = str(enf.get("reason", "")).strip_edges()
		var exp_hdr := _UI.hbox(panel, 6)
		var wt: Texture2D = UiSymbols.tex("status_warn")
		if wt != null:
			var wic := _UI.tex_rect(exp_hdr, wt, Vector2(16, 16))
			wic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			wic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(
			exp_hdr,
			_t("ui.sect.enforcement_expelled_status"),
			13 if compact else 14,
			Illustrated.CINNABAR,
			&"HeadingLabel",
			"EnforcementExpelledLabel",
			true
		)
		if reason_s != "":
			_UI.wlbl(
				panel,
				_t("ui.sect.enforcement_reason_line", {"p0": reason_s}),
				12 if compact else 13,
				Illustrated.INK,
				&"",
				"EnforcementReasonLabel",
				true
			)
		var cd_left: int = maxi(0, int(enf.get("cooldown_left", 0)))
		var stone_cost: int = maxi(0, int(enf.get("stone_cost", enf.get("atone_cost_lt", 0))))
		var can_atone: bool = bool(enf.get("can_atone", cd_left == 0))
		var why_atone: String = ""
		if locked:
			why_atone = _t("ui.window.locked_event_waits")
		elif cd_left > 0:
			why_atone = _t("ui.sect.enforcement_cooldown", {"p0": cd_left})
		elif not can_atone:
			why_atone = _t("ui.sect.enforcement_need_stones", {"p0": HudReadouts.stones_text(float(stone_cost))})
		var atone_lbl: String = _t("ui.sect.atone_expulsion_stones_btn", {"p0": HudReadouts.stones_text(float(stone_cost))})
		var atone_btn := _UI.btn(
			panel,
			atone_lbl if why_atone == "" else ("%s — %s" % [atone_lbl, why_atone]),
			func(): action_requested.emit("atone_sect_expulsion", [sect_id]),
			"AtoneExpulsionBtn",
			&"",
			Vector2.ZERO,
			{
				"title": _t("ui.sect.atone_expulsion_title"),
				"fact": _t("ui.sect.stones_amount", {"p0": HudReadouts.stones_text(float(stone_cost))}),
				"summary": why_atone if why_atone != "" else _t("ui.sect.atone_expulsion_tip"),
			},
			locked or not can_atone
		)
		atone_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		_UI.style_wood_btn(atone_btn, false)
		_set_btn_icon(atone_btn, "lt", 14)
	elif has_warn:
		_UI.wlbl(
			panel,
			_t("ui.sect.enforcement_warning_banner"),
			13 if compact else 14,
			Illustrated.CINNABAR,
			&"HeadingLabel",
			"EnforcementWarningLabel",
			true
		)
	else:
		_UI.wlbl(
			panel,
			_t("ui.sect.enforcement_hostile_banner"),
			13 if compact else 14,
			Illustrated.CINNABAR,
			&"RowLabel",
			"EnforcementHostileLabel",
			true
		)


func _build_pavilion_and_treasury(v: Dictionary, sc: Dictionary) -> void:
	var pt: Dictionary = Dictionary(v.get("pavilion_treasury", {}))
	var manuals: Array = Array(pt.get("pavilion_manuals", v.get("pavilion_manuals", [])))
	var stock: Array = Array(pt.get("treasury_stock", v.get("treasury_stock", [])))
	if manuals.is_empty() and stock.is_empty():
		return
	var is_member: bool = bool(pt.get("is_member", str(v.get("mode", "")) == "member"))
	var at_loc: bool = bool(pt.get("at_sect_location", true))
	var hostile_exp: bool = bool(pt.get("hostile_or_expelled", false))
	var have_cp: int = int(pt.get("contribution", Dictionary(v.get("you", {})).get("contribution", 0)))
	var have_lt: int = int(pt.get("player_stones", 0))

	if not manuals.is_empty():
		_sec(
			"pavilion",
			_t("ui.sect.pavilion_heading"),
			"building:scripture_pavilion"
		)
		var pav_meta := _UI.hflow(_into, 8, 3, "PavilionStatusRow")
		if not at_loc:
			_UI.icon_pill(
				pav_meta,
				"badge_lock_brass",
				_treasury_reason_text("not_at_sect_location"),
				Color("#F3DFD6"),
				Illustrated.CINNABAR,
				Illustrated.CINNABAR,
				12,
				14,
				"PavilionNotAtLocationPill"
			)
		if hostile_exp:
			_UI.icon_pill(
				pav_meta,
				"status_warn",
				_treasury_reason_text("hostile_or_expelled"),
				Color("#F3DFD6"),
				Illustrated.CINNABAR,
				Illustrated.CINNABAR,
				12,
				14,
				"PavilionHostilePill"
			)
		var p_grid: GridContainer = Illustrated.grid(_into, 1 if compact else 2, 8)
		p_grid.name = "ScripturePavilionGrid"
		for raw_m in manuals:
			if not (raw_m is Dictionary):
				continue
			var m: Dictionary = raw_m as Dictionary
			var tech_id: String = str(m.get("tech_id", "")).strip_edges()
			if tech_id == "":
				continue
			var m_name: String = str(m.get("name", tech_id))
			var tier_name: String = str(m.get("tier_name", ""))
			var req_rank_name: String = str(m.get("required_rank_name", m.get("required_rank", "")))
			var cp_cost: int = maxi(0, int(m.get("contribution_cost", 0)))
			var known: bool = bool(m.get("already_known", false))
			var rank_ok: bool = bool(m.get("rank_ok", false))
			var can_acq: bool = bool(m.get("can_acquire", false)) and at_loc and not hostile_exp
			var rlist: Array = Array(m.get("reasons", []))
			var why_s: String = ""
			if known:
				why_s = _t("ui.char.known")
			elif not is_member:
				why_s = _treasury_reason_text("not_in_sect")
			elif not at_loc:
				why_s = _treasury_reason_text("not_at_sect_location")
			elif hostile_exp:
				why_s = _treasury_reason_text("hostile_or_expelled")
			elif not can_acq:
				why_s = "; ".join(rlist) if not rlist.is_empty() else _treasury_reason_text("rank_too_low" if not rank_ok else "insufficient_contribution")

			var card := _UI.panel_vbox(
				p_grid,
				Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS if can_acq else Illustrated.BRASS_DIM, 1, 6.0, 2),
				3,
				"PavilionManual_" + tech_id
			)
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_UI.wlbl(card, m_name, 13 if compact else 14, Illustrated.INK, &"HeadingLabel", "PavilionManualName_" + tech_id, true)
			var meta_bits: PackedStringArray = PackedStringArray()
			if tier_name != "":
				meta_bits.append(tier_name)
			if req_rank_name != "":
				meta_bits.append(req_rank_name)
			meta_bits.append(_t("ui.sect.cost_cp", {"p0": cp_cost}))
			_UI.wlbl(card, " · ".join(meta_bits), 12 if compact else 13, Color(Illustrated.INK, 0.85), &"", "", true)
			if known:
				var krow := _UI.hbox(card, 4)
				var ok_t: Texture2D = UiSymbols.tex("sym_check_ok")
				if ok_t != null:
					var kic := _UI.tex_rect(krow, ok_t, Vector2(14, 14))
					kic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					kic.mouse_filter = Control.MOUSE_FILTER_IGNORE
				_UI.lbl(krow, _t("ui.char.known"), 12 if compact else 13, RosewoodTheme.semantic_good_paper())
			else:
				var btn_lbl: String = _t("ui.sect.study_manual_contrib_btn", {"p0": cp_cost})
				var b := _UI.btn(
					card,
					btn_lbl,
					func(): action_requested.emit("learn_sect_cong_phap", [tech_id]),
					"LearnPavilionManual_" + tech_id,
					&"",
					Vector2.ZERO,
					{
						"title": m_name,
						"fact": _t("ui.sect.contrib_cost_have", {"cost": cp_cost, "have": have_cp}),
						"summary": why_s if why_s != "" else _t("ui.sect.study_manual_tip"),
					},
					locked or not can_acq
				)
				b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				_UI.style_wood_btn(b, false)
				_set_btn_icon(b, "building:scripture_pavilion", 14)
				if why_s != "":
					_UI.wlbl(card, why_s, 11 if compact else 12, RosewoodTheme.semantic_bad_paper(), &"", "PavilionReason_" + tech_id, true)

	if not stock.is_empty():
		_sec(
			"treasury",
			_t("ui.sect.treasury_heading"),
			"linh_thach"
		)
		var t_meta := _UI.hflow(_into, 8, 3, "TreasuryStatusRow")
		_UI.icon_pill(
			t_meta,
			"sect",
			_t("ui.sect.have_contrib_stones", {"cp": have_cp, "lt": HudReadouts.stones_text(float(have_lt))}),
			Illustrated.PAPER_TILE,
			Illustrated.BRASS_DIM,
			Illustrated.INK,
			12,
			14,
			"TreasuryPursePill"
		)
		if not at_loc:
			_UI.icon_pill(
				t_meta,
				"badge_lock_brass",
				_treasury_reason_text("not_at_sect_location"),
				Color("#F3DFD6"),
				Illustrated.CINNABAR,
				Illustrated.CINNABAR,
				12,
				14,
				"TreasuryNotAtLocationPill"
			)
		if hostile_exp:
			_UI.icon_pill(
				t_meta,
				"status_warn",
				_treasury_reason_text("hostile_or_expelled"),
				Color("#F3DFD6"),
				Illustrated.CINNABAR,
				Illustrated.CINNABAR,
				12,
				14,
				"TreasuryHostilePill"
			)
		var t_grid: GridContainer = Illustrated.grid(_into, 1 if compact else 2, 8)
		t_grid.name = "SectTreasuryGrid"
		for raw_s in stock:
			if not (raw_s is Dictionary):
				continue
			var sl: Dictionary = raw_s as Dictionary
			var s_idx: int = int(sl.get("slot_idx", 0))
			var sname: String = str(sl.get("name", sl.get("template", "Slot %d" % s_idx)))
			var qty: int = maxi(1, int(sl.get("qty", 1)))
			var cat: String = str(sl.get("category", ""))
			var min_rank: String = str(sl.get("min_rank", "ngoai_mon"))
			var min_rank_disp: String = SectMembers.rank_title(null, min_rank, str(sc.get("name", "")), _active_locale())
			var cp_cost: int = maxi(0, int(sl.get("contribution_cost", sl.get("contrib_cost", 0))))
			var lt_cost: int = maxi(0, int(sl.get("stone_cost", sl.get("lt_cost", 0))))
			var can_buy: bool = bool(sl.get("can_purchase", false))
			var bought: bool = bool(sl.get("already_purchased", false))
			var rank_ok: bool = bool(sl.get("rank_ok", false))
			var slot_at_loc: bool = bool(sl.get("at_sect_location", at_loc))
			var slot_hostile: bool = bool(sl.get("hostile_or_expelled", hostile_exp))
			var reason_code: String = str(sl.get("reason", ""))
			var reason_disp: String = _treasury_reason_text(reason_code) if reason_code != "" else ""

			var card := _UI.panel_vbox(
				t_grid,
				Illustrated.box(
					Illustrated.PAPER_TILE,
					Illustrated.BRASS if can_buy else (RosewoodTheme.semantic_good_paper() if bought else Illustrated.BRASS_DIM),
					1,
					6.0,
					2
				),
				3,
				"TreasurySlot_%d" % s_idx
			)
			card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var title_s: String = ("%s ×%d" % [sname, qty]) if qty > 1 else sname
			_UI.wlbl(card, title_s, 13 if compact else 14, Illustrated.INK, &"HeadingLabel", "TreasurySlotName_%d" % s_idx, true)
			var sub_bits: PackedStringArray = PackedStringArray()
			if cat != "":
				sub_bits.append(_treasury_category_label(cat))
			if min_rank_disp != "":
				sub_bits.append(min_rank_disp)
			_UI.wlbl(card, " · ".join(sub_bits), 12, Color(Illustrated.INK, 0.82), &"", "", true)
			var cost_s: String = _t("ui.sect.treasury_cost_stones_line", {"cp": cp_cost, "lt": HudReadouts.stones_text(float(lt_cost))})
			_UI.sym_rtxt(card, "{sym:sect} {sym:linh_thach} %s" % cost_s, 12 if compact else 13, true, true, "", true)
			if bought:
				_UI.icon_pill(
					card,
					"sym_check_ok",
					_t("ui.sect.treasury_claimed"),
					RosewoodTheme.semantic_good_bg(),
					RosewoodTheme.semantic_good_paper(),
					RosewoodTheme.semantic_good_paper(),
					12,
					14,
					"TreasuryClaimed_%d" % s_idx
				)
			else:
				var buy_btn := _UI.btn(
					card,
					_t("ui.sect.treasury_exchange_btn"),
					func(): action_requested.emit("buy_sect_treasury_item", [s_idx]),
					"BuyTreasurySlot_%d" % s_idx,
					&"",
					Vector2.ZERO,
					{
						"title": title_s,
						"fact": cost_s,
						"summary": reason_disp if reason_disp != "" else _t("ui.sect.treasury_exchange_tip"),
					},
					locked or not can_buy or not rank_ok or not slot_at_loc or slot_hostile
				)
				buy_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
				_UI.style_wood_btn(buy_btn, false)
				_set_btn_icon(buy_btn, "lt", 14)
				if reason_disp != "":
					_UI.wlbl(card, reason_disp, 11 if compact else 12, RosewoodTheme.semantic_bad_paper(), &"", "TreasuryReason_%d" % s_idx, true)


func _dial_effect_description(dial_key: String) -> String:
	match dial_key:
		"tax":
			return _t_or(
				"ui.sect.dial_tip.tax",
				"Scale 0..4 (neutral 2). Higher Tax (3..4) swells sect treasury faster but lowers vassal loyalty; lower Tax (0..1) eases burden.",
				"Thang 0..4 (trung tính 2). Thuế cao (3..4) tăng ngân khố nhanh hơn nhưng giảm trung thành chư hầu; thuế thấp (0..1) giúp an dân."
			)
		"expansion":
			return _t_or(
				"ui.sect.dial_tip.expansion",
				"Scale 0..4 (neutral 2; Compact Keeper max 1). Higher Expansion (3..4) pushes border claims and aggressive works; lower (0..1) consolidates inward.",
				"Thang 0..4 (trung tính 2; Thiên Xu tối đa 1). Mở rộng cao (3..4) đẩy mạnh tranh đoạt lãnh thổ; thấp (0..1) ưu tiên củng cố nội trị."
			)
		"openness":
			return _t_or(
				"ui.sect.dial_tip.openness",
				"Scale 0..4 (neutral 2). Higher Openness (3..4) encourages trade, envoys, and outside recruits; lower Openness (0..1) keeps secrets insular.",
				"Thang 0..4 (trung tính 2). Cởi mở cao (3..4) thúc đẩy giao thương, sứ giả và thu nạp ngoại nhân; thấp (0..1) giữ kín bí truyền."
			)
		"war_readiness":
			return _t_or(
				"ui.sect.dial_tip.war_readiness",
				"Scale 0..4 (neutral 2). Higher War Readiness (3..4) boosts military mobilization and deterrence at higher upkeep; lower (0..1) saves treasury.",
				"Thang 0..4 (trung tính 2). Bị chiến cao (3..4) tăng sức huy động quân lực và răn đe nhưng tốn ngân khố; thấp (0..1) tiết kiệm tài lực."
			)
		"recruitment":
			return _t_or(
				"ui.sect.dial_tip.recruitment",
				"Scale 0..4 (neutral 2). Higher Recruitment (3..4) widens disciple intake and lowers entry friction; lower (0..1) favors elite selectivity.",
				"Thang 0..4 (trung tính 2). Chiêu mộ cao (3..4) mở rộng thu nạp đệ tử; thấp (0..1) tuyển chọn tinh anh khắt khe hơn."
			)
		_:
			return _t_or(
				"ui.sect.dial_tip.generic",
				"Nudges this sect stance dial within bounds 0..4 (neutral 2).",
				"Điều chỉnh chính sách tông môn trong giới hạn 0..4 (trung tính 2)."
			)


func _thien_xu_warning_reason_text(reason: String) -> String:
	match reason.strip_edges():
		"keeper_outmatched":
			return _t_or("ui.sect.tx_warn.keeper_outmatched", "outmatched by rival pact", "yếu thế hơn liên minh đối thủ")
		"keeper_strained":
			return _t_or("ui.sect.tx_warn.keeper_strained", "treasury or forces strained", "tài lực và binh lực căng thẳng")
		"keeper_at_war":
			return _t_or("ui.sect.tx_warn.keeper_at_war", "currently engaged in war", "đang có chiến sự")
		"no_compact_keeper":
			return _t_or("ui.sect.tx_warn.no_compact_keeper", "Compact Keeper inactive", "Thiên Xu Tông không hoạt động")
		_:
			return _treasury_reason_text(reason) if reason.strip_edges() != "" else _t_or(
				"ui.sect.tx_warn.generic", "overextended", "đang quá tải"
			)


func _copay_reason_text(reason: String, next_season: int = -1) -> String:
	match reason:
		"requires_tong_chu":
			return _t_or(
				"ui.sect.copay_reason.requires_tong_chu",
				"Only the Sect Head (Tông Chủ) may authorize Treasury Co-Pay.",
				"Chỉ Tông Chủ mới có thể phê duyệt Đồng Chi Ngân Khố."
			)
		"copay_on_cooldown":
			if next_season > 0:
				return _t_or(
					"ui.sect.copay_reason.cooldown_season",
					"Annual Treasury Co-Pay already used (<= 1/yr; next eligible season {p0}).",
					"Đồng Chi Ngân Khố năm nay đã dùng (<= 1 lần/năm; mùa khả dụng tiếp theo: {p0}).",
					{"p0": next_season}
				)
			return _t_or(
				"ui.sect.copay_reason.cooldown",
				"Annual Treasury Co-Pay already used (limit: once per year).",
				"Đồng Chi Ngân Khố năm nay đã dùng (giới hạn 1 lần/năm)."
			)
		"treasury_below_solvency_floor":
			return _t_or(
				"ui.sect.copay_reason.solvency_floor",
				"Sect treasury is at or below the 25% solvency floor.",
				"Ngân khố tông môn đã chạm hoặc dưới mức sàn thanh khoản 25%."
			)
		"no_copay_available":
			return _t_or(
				"ui.sect.copay_reason.no_copay",
				"Insufficient surplus above the 25% solvency floor for co-pay.",
				"Không đủ thặng dư trên mức sàn 25% để đồng chi."
			)
		_:
			return _treasury_reason_text(reason)


func _resolve_succession_rival_preview(v: Dictionary, sc: Dictionary, pend_succ: Dictionary) -> Dictionary:
	var head_d: Dictionary = Dictionary(sc.get("head", {}))
	var cont_id: String = str(pend_succ.get("contender_id", "")).strip_edges()
	var head_id: String = str(head_d.get("id", "")).strip_edges()
	var target_id: String = cont_id if cont_id != "" else head_id
	var notable_match: Dictionary = {}
	if target_id != "":
		for raw_n in Array(sc.get("notables", [])):
			if raw_n is Dictionary and str((raw_n as Dictionary).get("id", "")) == target_id:
				notable_match = raw_n as Dictionary
				break
	var r_name: String = str(pend_succ.get("contender_name", pend_succ.get("rival_name", ""))).strip_edges()
	if r_name == "":
		r_name = str(notable_match.get("name", head_d.get("name", target_id))).strip_edges()
	var r_realm: String = str(
		pend_succ.get(
			"rival_realm_label",
			pend_succ.get(
				"contender_realm_label",
				pend_succ.get("rival_realm", pend_succ.get("contender_realm", ""))
			)
		)
	).strip_edges()
	if r_realm == "":
		r_realm = Loc.en_realm(str(notable_match.get("realm_label", notable_match.get("realm", head_d.get("realm_label", "")))).strip_edges(), _loc())
	var r_ridx: int = int(
		pend_succ.get(
			"rival_realm_index",
			pend_succ.get(
				"contender_realm_index",
				notable_match.get("realm_index", head_d.get("realm_index", -1))
			)
		)
	)
	var r_power: float = float(
		pend_succ.get(
			"rival_power",
			pend_succ.get(
				"contender_power",
				pend_succ.get(
					"rival_strength",
					pend_succ.get("rival_rating", notable_match.get("power", head_d.get("power", 0.0)))
				)
			)
		)
	)
	var p_power: float = float(Dictionary(v.get("you", {})).get("power", 0.0))
	return {
		"id": target_id,
		"name": r_name,
		"realm_label": r_realm,
		"realm_index": r_ridx,
		"power": r_power,
		"player_power": p_power,
	}


func _build_sovereign_steering_panel(
	parent: Control, v: Dictionary, sc: Dictionary, pol: Dictionary, steering: Dictionary
) -> void:
	if steering.is_empty():
		return
	var is_tong_chu: bool = bool(steering.get("is_tong_chu", false))
	var prio: Dictionary = Dictionary(steering.get("sovereign_priority", {}))
	var pinned_wid: String = str(prio.get("pinned_wonder_id", "")).strip_edges()
	var pinned_wname: String = str(prio.get("pinned_wonder_name", pinned_wid)).strip_edges()
	var pinned_wkey: String = str(prio.get("pinned_work_key", "")).strip_edges()
	var copay: Dictionary = Dictionary(steering.get("treasury_copay", {}))
	if not is_tong_chu and pinned_wid == "" and pinned_wkey == "":
		return

	var sov_box := _UI.panel_vbox(
		parent,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 2 if is_tong_chu else 1, 6.0, 2),
		5,
		"SectSovereignSteeringPanel"
	)
	var hdr_row := _UI.hbox(sov_box, 6, "SovereignSteeringHeaderRow")
	var star_t: Texture2D = UiSymbols.tex("badge_star_dao")
	if star_t != null:
		var sic := _UI.tex_rect(hdr_row, star_t, Vector2(16, 16))
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(
		hdr_row,
		_t_or("ui.sect.sovereign_steering_heading", "Sovereign Steering (Tông Chủ)", "Điều Hành Tông Chủ"),
		13 if compact else 14,
		Illustrated.INK,
		&"HeadingLabel",
		"SovereignSteeringTitle",
		true
	)

	var active_pin_txt: String = _t_or("ui.sect.sovereign_pin_none", "No priority pinned", "Chưa ghim ưu tiên")
	if pinned_wid != "":
		active_pin_txt = _t_or(
			"ui.sect.sovereign_pin_active_wonder",
			"Pinned Wonder: {p0}",
			"Kỳ Quan đang ghim: {p0}",
			{"p0": pinned_wname if pinned_wname != "" else pinned_wid}
		)
	elif pinned_wkey != "":
		active_pin_txt = _t_or(
			"ui.sect.sovereign_pin_active_work",
			"Pinned Sect Work: {p0}",
			"Công Trình đang ghim: {p0}",
			{"p0": _localize_building_name(pinned_wkey)}
		)
	_UI.wlbl(
		sov_box,
		active_pin_txt,
		12 if compact else 13,
		RosewoodTheme.semantic_good_paper() if (pinned_wid != "" or pinned_wkey != "") else Color(Illustrated.INK, 0.78),
		&"RowLabel",
		"SovereignPriorityStatus",
		true
	)

	if not is_tong_chu:
		return

	# Head-Only Wonder & SectWorks Priority Pin controls
	var pin_flow := _UI.hflow(sov_box, 6, 4, "SovereignPriorityButtons")
	var wonders_list: Array = _sect_wonders_list(sc)
	var seen_wids: Dictionary = {}
	for raw_w in wonders_list:
		if not (raw_w is Dictionary):
			continue
		var wd: Dictionary = raw_w as Dictionary
		var wid: String = str(wd.get("id", wd.get("place_id", ""))).strip_edges()
		if wid == "" or seen_wids.has(wid):
			continue
		seen_wids[wid] = true
		var resolved_w: Dictionary = _resolve_wonder_name_and_lore(wd)
		var wlabel: String = str(resolved_w.get("name", wd.get("name", wid)))
		var is_pinned_w: bool = pinned_wid == wid
		var pw_btn := _UI.btn(
			pin_flow,
			_t_or("ui.sect.pin_wonder_btn", "Pin Wonder: {p0}", "Ghim Kỳ Quan: {p0}", {"p0": wlabel}),
			func(): action_requested.emit("pin_sovereign_priority", [wid, ""]),
			"PinWonderBtn_" + wid,
			&"",
			Vector2.ZERO,
			{
				"title": _t_or("ui.sect.pin_priority_title", "Sovereign Priority Pin", "Ghim Ưu Tiên Tông Chủ"),
				"fact": wlabel,
				"summary": _t_or(
					"ui.sect.pin_wonder_tip",
					"Directs sect elders and treasury works to prioritize this Great Wonder.",
					"Chỉ đạo trưởng lão và công trình tông môn ưu tiên Kỳ Quan này."
				),
			},
			locked or is_pinned_w
		)
		_UI.style_wood_btn(pw_btn, is_pinned_w)
		_set_btn_icon(pw_btn, "badge_star_dao", 14)

	var works_cands: Array = Array(pol.get("works_candidates", []))
	var seen_wkeys: Dictionary = {}
	for raw_wk in works_cands:
		if not (raw_wk is Dictionary):
			continue
		var wk: Dictionary = raw_wk as Dictionary
		var wkey: String = str(wk.get("work", wk.get("kind", wk.get("id", "")))).strip_edges()
		if wkey == "" or seen_wkeys.has(wkey):
			continue
		seen_wkeys[wkey] = true
		var wname: String = str(wk.get("name", "")).strip_edges()
		var wdisp: String = wname if wname != "" else _localize_building_name(wkey)
		var is_pinned_wk: bool = pinned_wkey == wkey
		var pwk_btn := _UI.btn(
			pin_flow,
			_t_or("ui.sect.pin_work_btn", "Pin Work: {p0}", "Ghim Công Trình: {p0}", {"p0": wdisp}),
			func(): action_requested.emit("pin_sovereign_priority", ["", wkey]),
			"PinWorkBtn_" + wkey,
			&"",
			Vector2.ZERO,
			{
				"title": _t_or("ui.sect.pin_priority_title", "Sovereign Priority Pin", "Ghim Ưu Tiên Tông Chủ"),
				"fact": wdisp,
				"summary": _t_or(
					"ui.sect.pin_work_tip",
					"Elevates this SectWorks candidate so the sect builds it next.",
					"Đưa công trình tông môn này lên đầu danh sách ưu tiên xây dựng."
				),
			},
			locked or is_pinned_wk
		)
		_UI.style_wood_btn(pwk_btn, is_pinned_wk)
		_set_btn_icon(pwk_btn, "win_sect", 14)

	if pinned_wid != "" or pinned_wkey != "":
		var clear_btn := _UI.btn(
			pin_flow,
			_t_or("ui.sect.clear_priority_btn", "Clear Priority", "Bỏ Ghim Ưu Tiên"),
			func(): action_requested.emit("pin_sovereign_priority", ["", ""]),
			"ClearSovereignPinBtn",
			&"",
			Vector2.ZERO,
			{
				"title": _t_or("ui.sect.clear_priority_btn", "Clear Priority", "Bỏ Ghim Ưu Tiên"),
				"summary": _t_or(
					"ui.sect.clear_priority_tip",
					"Return sect work selection to autonomous elder judgment.",
					"Trả việc chọn công trình về cho trưởng lão tự quyết."
				),
			},
			locked
		)
		_UI.style_wood_btn(clear_btn, false)

	# Conserved Treasury Co-Pay opt-in (<= 1/yr, >= 25% solvency floor)
	if not copay.is_empty():
		var copay_box := _UI.panel_vbox(
			sov_box,
			Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 5.0, 2),
			3,
			"SovereignTreasuryCopayBox"
		)
		var eligible: bool = bool(copay.get("eligible", false))
		var cp_reason: String = str(copay.get("reason", ""))
		var copay_lt: int = maxi(0, int(copay.get("copay_lt", 0)))
		var player_lt: int = maxi(0, int(copay.get("player_lt", 0)))
		var tr_amt: float = float(copay.get("treasury", steering.get("treasury", 0.0)))
		var floor_amt: float = float(copay.get("solvency_floor", 0.0))
		var next_s: int = int(copay.get("next_eligible_season", -1))
		var cp_reason_disp: String = _copay_reason_text(cp_reason, next_s) if not eligible and cp_reason != "" else ""
		if not eligible:
			_use_treasury_copay = false

		_UI.wlbl(
			copay_box,
			_t_or(
				"ui.sect.treasury_copay_heading",
				"Conserved Treasury Co-Pay (<= 1/yr · >= 25% Solvency Floor)",
				"Đồng Chi Ngân Khố (<= 1 lần/năm · Sàn Thanh Khoản >= 25%)"
			),
			12 if compact else 13,
			Illustrated.INK,
			&"HeadingLabel",
			"SovereignCopayHeading",
			true
		)
		_UI.wlbl(
			copay_box,
			_t_or(
				"ui.sect.treasury_copay_quote_line",
				"Treasury {tr} Spirit Stones (Floor {fl}) · Sample Split: {copay} Treasury + {player} Personal",
				"Ngân khố {tr} Linh thạch (Sàn {fl}) · Chia mẫu: {copay} Ngân khố + {player} Cá nhân",
				{
					"tr": HudReadouts.stones_text(tr_amt),
					"fl": HudReadouts.stones_text(floor_amt),
					"copay": HudReadouts.stones_text(float(copay_lt)),
					"player": HudReadouts.stones_text(float(player_lt)),
				}
			),
			11 if compact else 12,
			Color(Illustrated.INK, 0.86),
			&"",
			"SovereignCopayQuoteLabel",
			true
		)
		var cp_toggle := CheckBox.new()
		cp_toggle.name = "SovereignCopayToggle"
		cp_toggle.text = _t_or(
			"ui.sect.treasury_copay_toggle",
			"Split 50% with Sect Treasury (<= 1/yr, >= 25% solvency floor)",
			"Chia 50% với Ngân Khố Tông Môn (<= 1 lần/năm, sàn thanh khoản >= 25%)"
		)
		cp_toggle.disabled = locked or not eligible
		cp_toggle.button_pressed = _use_treasury_copay and eligible
		cp_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cp_toggle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cp_toggle.add_theme_font_size_override(&"font_size", 11 if compact else 12)
		cp_toggle.add_theme_color_override(&"font_color", Illustrated.INK)
		cp_toggle.add_theme_color_override(&"font_hover_color", Illustrated.INK)
		cp_toggle.add_theme_color_override(&"font_pressed_color", Illustrated.INK)
		cp_toggle.toggled.connect(
			func(on: bool):
				if _use_treasury_copay == on:
					return
				_use_treasury_copay = on
				_rebuild()
		)
		TooltipLayer.set_tip(
			cp_toggle,
			{
				"title": _t_or("ui.sect.treasury_copay_title", "Conserved Treasury Co-Pay", "Đồng Chi Ngân Khố"),
				"fact": _t_or(
					"ui.sect.treasury_copay_fact",
					"{copay} Spirit Stones sect + {player} Spirit Stones personal (<= 1/yr)",
					"{copay} Linh thạch tông môn + {player} Linh thạch cá nhân (<= 1 lần/năm)",
					{
						"copay": HudReadouts.stones_text(float(copay_lt)),
						"player": HudReadouts.stones_text(float(player_lt)),
					}
				),
				"summary": cp_reason_disp if cp_reason_disp != "" else _t_or(
					"ui.sect.treasury_copay_tip",
					"When checked, your next diplomacy action or strategic lever splits its Spirit Stone cost 50/50 with the sect treasury without breaching the 25% solvency floor.",
					"Khi bật, hành động ngoại giao hoặc đòn bẩy chiến lược tiếp theo sẽ chia đôi 50/50 chi phí Linh thạch với ngân khố tông môn mà không chạm sàn thanh khoản 25%."
				),
			}
		)
		copay_box.add_child(cp_toggle)
		if cp_reason_disp != "":
			_UI.wlbl(
				copay_box,
				cp_reason_disp,
				11 if compact else 12,
				RosewoodTheme.semantic_bad_paper(),
				&"",
				"SovereignCopayReason",
				true
			)
	else:
		_use_treasury_copay = false


func _build_politics_and_levers(v: Dictionary, sc: Dictionary) -> void:
	var pol: Dictionary = Dictionary(v.get("politics_detail", {}))
	var steering: Dictionary = _resolve_tong_chu_steering(v)
	if pol.is_empty() and steering.is_empty():
		return
	var is_member: bool = bool(pol.get("is_member", str(v.get("mode", "")) == "member"))
	var is_elder_or_head: bool = bool(pol.get("is_elder_or_head", bool(steering.get("is_tong_chu", false))))
	var dials: Dictionary = Dictionary(pol.get("dials", {}))
	var vassals: Array = Array(pol.get("vassals", []))
	var weariness: float = float(pol.get("weariness", 0.0))
	var breach: float = float(pol.get("compact_breach", 0.0))
	var breach_thr: float = maxf(0.1, float(pol.get("compact_intervene_threshold", 2.0)))
	var works: Array = Array(pol.get("works_candidates", []))
	var pend_succ: Dictionary = Dictionary(pol.get("pending_head_succession", {}))
	var levers: Dictionary = Dictionary(pol.get("levers", {}))

	_sec(
		"politics",
		_t("ui.sect.geopolitics_heading"),
		"win_sect"
	)

	if not steering.is_empty():
		_build_sovereign_steering_panel(_into, v, sc, pol, steering)

	if pol.is_empty():
		return

	# 1. Rule 28 Sect Head Succession (claim uncontested vs challenge contested duel)
	if is_member:
		var head_d: Dictionary = Dictionary(sc.get("head", {}))
		var head_id: String = str(head_d.get("id", "")).strip_edges()
		var head_name: String = str(head_d.get("name", "")).strip_edges()
		var cont_id: String = str(pend_succ.get("contender_id", "")).strip_edges()
		var cont_name: String = str(pend_succ.get("contender_name", cont_id)).strip_edges()
		var cur_rank: String = str(Dictionary(v.get("you", {})).get("rank", ""))
		var is_already_head: bool = SectMembers.canonical_ladder_rank(cur_rank) == "tong_chu"
		var succ_mode: String = str(pend_succ.get("mode", "")).to_lower()
		var is_contested: bool = (
			false
			if succ_mode == "uncontested"
			else (true if succ_mode == "contested" else (head_id != "" or cont_id != ""))
		)
		var succ_box := _UI.panel_vbox(
			_into,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 6.0, 2),
			4,
			"SectHeadSuccessionPanel"
		)
		_UI.wlbl(
			succ_box,
			_t("ui.sect.rule28_heading"),
			13 if compact else 14,
			Illustrated.INK,
			&"HeadingLabel",
			"",
			true
		)
		if is_already_head:
			_UI.wlbl(
				succ_box,
				_t("ui.sect.rule28_you_are_head"),
				12 if compact else 13,
				RosewoodTheme.semantic_good_paper(),
				&"",
				"SectHeadSelfStatus",
				true
			)
		elif not is_contested:
			var can_claim: bool = is_elder_or_head
			if pend_succ.has("can_claim"):
				can_claim = can_claim and bool(pend_succ.get("can_claim", false))
			elif pol.has("can_claim_head"):
				can_claim = can_claim and bool(pol.get("can_claim_head", false))
			var claim_why: String = ""
			if not can_claim:
				var raw_cr: Array = Array(pend_succ.get("reasons", pol.get("head_claim_reasons", [])))
				var raw_cr_s: String = str(pend_succ.get("reason", pol.get("head_claim_reason", "")))
				claim_why = _format_rule28_reasons(raw_cr, raw_cr_s, is_elder_or_head)
			_UI.wlbl(
				succ_box,
				_t("ui.sect.rule28_vacant_desc"),
				12 if compact else 13,
				Illustrated.INK,
				&"",
				"SectHeadVacantDesc",
				true
			)
			var claim_btn := _UI.btn(
				succ_box,
				_t("ui.sect.claim_head_btn"),
				func(): action_requested.emit("claim_sect_head_succession", []),
				"ClaimSectHeadBtn",
				&"",
				Vector2.ZERO,
				{
					"title": _t("ui.sect.claim_head_btn"),
					"summary": claim_why if claim_why != "" else _t("ui.sect.claim_head_tip"),
				},
				locked or not can_claim
			)
			claim_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			_UI.style_wood_btn(claim_btn, false)
			_set_btn_icon(claim_btn, "badge_star_dao", 14)
			if claim_why != "":
				_UI.wlbl(succ_box, claim_why, 11 if compact else 12, RosewoodTheme.semantic_bad_paper(), &"", "ClaimSectHeadReason", true)
		else:
			var rival_name: String = str(pend_succ.get("rival_name", "")).strip_edges()
			var opp_disp: String = (
				cont_name
				if cont_id != ""
				else (rival_name if rival_name != "" else (head_name if head_name != "" else head_id))
			)
			var can_challenge: bool = is_elder_or_head
			if pend_succ.has("can_challenge"):
				can_challenge = can_challenge and bool(pend_succ.get("can_challenge", false))
			elif pol.has("can_challenge_head"):
				can_challenge = can_challenge and bool(pol.get("can_challenge_head", false))
			var chal_why: String = ""
			if not can_challenge:
				var raw_chr: Array = Array(pend_succ.get("reasons", pol.get("head_challenge_reasons", [])))
				var raw_chr_s: String = str(pend_succ.get("reason", pol.get("head_challenge_reason", "")))
				chal_why = _format_rule28_reasons(raw_chr, raw_chr_s, is_elder_or_head)
			_UI.wlbl(
				succ_box,
				_t("ui.sect.rule28_contested_desc", {"p0": opp_disp}),
				12 if compact else 13,
				Illustrated.INK,
				&"",
				"SectHeadContestedDesc",
				true
			)
			var rival_prev: Dictionary = _resolve_succession_rival_preview(v, sc, pend_succ)
			var rp_realm: String = Loc.en_realm(str(rival_prev.get("realm_label", "")).strip_edges(), _loc())
			var rp_ridx: int = int(rival_prev.get("realm_index", -1))
			var rp_power: float = float(rival_prev.get("power", 0.0))
			var rp_player_power: float = float(rival_prev.get("player_power", 0.0))
			var preview_bits: PackedStringArray = PackedStringArray()
			if rp_realm != "":
				preview_bits.append(rp_realm)
			if rp_power > 0.0:
				preview_bits.append(
					_t_or(
						"ui.sect.rival_power_val",
						"Strength {p0}",
						"Chiến lực {p0}",
						{"p0": HudReadouts.stones_text(rp_power)}
					)
				)
			if rp_power > 0.0 and rp_player_power > 0.0:
				preview_bits.append(
					_t_or(
						"ui.sect.rival_vs_you_power",
						"You {p0}",
						"Bản thân {p0}",
						{"p0": HudReadouts.stones_text(rp_player_power)}
					)
				)
			var rival_preview_box := _UI.panel_vbox(
				succ_box,
				Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 5.0, 2),
				2,
				"SectHeadRivalPreview"
			)
			var rp_row := _UI.hbox(rival_preview_box, 6, "SectHeadRivalPreviewRow")
			if rp_ridx >= 0:
				var rp_crest: Control = Illustrated.realm_crest(rp_ridx, 20.0 if compact else 24.0, true)
				rp_crest.name = "RivalRealmCrest"
				rp_row.add_child(rp_crest)
			var rp_summary: String = (
				"%s · %s" % [opp_disp, " · ".join(preview_bits)]
				if not preview_bits.is_empty()
				else _t_or(
					"ui.sect.rival_preview_fallback",
					"Rival: {p0} — Review opponent strength before entering the War Room.",
					"Đối thủ: {p0} — Xem thực lực đối thủ trước khi vào Chiến Cục.",
					{"p0": opp_disp}
				)
			)
			_UI.wlbl(
				rp_row,
				rp_summary,
				12 if compact else 13,
				Illustrated.INK,
				&"RowLabel",
				"SectHeadRivalPreviewLabel",
				true
			)
			_UI.wlbl(
				rival_preview_box,
				_t_or(
					"ui.sect.rival_war_room_note",
					"Challenging opens the War Room for pre-duel preparation.",
					"Khiêu chiến sẽ mở Chiến Cục chuẩn bị trước trận đấu."
				),
				11,
				Color(Illustrated.INK, 0.78),
				&"",
				"SectHeadWarRoomNote",
				true
			)
			var chal_fact: String = "%s%s" % [opp_disp, (" · " + " · ".join(preview_bits)) if not preview_bits.is_empty() else ""]
			var chal_btn := _UI.btn(
				succ_box,
				_t("ui.sect.challenge_head_btn"),
				func(): action_requested.emit("challenge_for_sect_head", []),
				"ChallengeSectHeadBtn",
				&"",
				Vector2.ZERO,
				{
					"title": _t("ui.sect.challenge_head_btn"),
					"fact": chal_fact,
					"summary": chal_why if chal_why != "" else _t("ui.sect.challenge_head_tip"),
				},
				locked or not can_challenge
			)
			chal_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			_UI.style_wood_btn(chal_btn, false)
			_set_btn_icon(chal_btn, "badge_combat_jian", 14)
			if chal_why != "":
				_UI.wlbl(succ_box, chal_why, 11 if compact else 12, RosewoodTheme.semantic_bad_paper(), &"", "ChallengeSectHeadReason", true)

	# 2. Geopolitics Meters: War Weariness, Compact Breach, Stance Dials, Vassals, Top 5 SectWorks
	var geo_box := _UI.panel_vbox(
		_into,
		Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 6.0, 2),
		4,
		"SectGeopoliticsPanel"
	)
	var meters_grid: GridContainer = Illustrated.grid(geo_box, 1 if compact else 2, 8)
	var wear_col := _UI.vbox(meters_grid, 2, "WearinessMeter")
	wear_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_UI.lbl(
		wear_col,
		_t("ui.sect.war_weariness_val", {"p0": "%.1f" % weariness}),
		12 if compact else 13,
		Illustrated.CINNABAR if weariness >= 40.0 else Illustrated.INK,
		false,
		&"RowLabel"
	)
	wear_col.add_child(Illustrated.gauge(clampf(weariness / 100.0, 0.0, 1.0), Illustrated.CINNABAR if weariness >= 40.0 else Illustrated.BRASS, 8.0))

	var br_col := _UI.vbox(meters_grid, 2, "CompactBreachMeter")
	br_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_UI.lbl(
		br_col,
		_t("ui.sect.compact_breach_val", {"p0": "%.2f" % breach, "p1": "%.1f" % breach_thr}),
		12 if compact else 13,
		Illustrated.CINNABAR if breach >= breach_thr else Illustrated.INK,
		false,
		&"RowLabel"
	)
	br_col.add_child(Illustrated.gauge(clampf(breach / breach_thr, 0.0, 1.0), Illustrated.CINNABAR if breach >= breach_thr else Illustrated.BRASS, 8.0))

	var is_compact_keeper: bool = bool(
		pol.get(
			"is_compact_keeper",
			str(sc.get("key", "")) == "thien_xu" or bool(sc.get("compact_keeper", false))
		)
	)
	var ck_exp_max: int = clampi(int(pol.get("compact_keeper_expansion_max", 1)), 0, 4)
	if not dials.is_empty():
		var dial_flow := _UI.hflow(geo_box, 6, 4, "SectDialsSummary")
		for dk in ["tax", "expansion", "openness", "war_readiness", "recruitment"]:
			if dials.has(dk):
				var dv_sum: int = int(dials[dk])
				var cap_hi_sum: int = ck_exp_max if (is_compact_keeper and dk == "expansion") else 4
				var dpill := _UI.icon_pill(
					dial_flow,
					"win_sect",
					"%s: %d" % [_dial_display_name(dk), dv_sum],
					Illustrated.PAPER,
					Illustrated.BRASS_DIM,
					Illustrated.INK,
					12,
					13,
					"DialPill_" + dk
				)
				dpill.mouse_filter = Control.MOUSE_FILTER_STOP
				TooltipLayer.set_tip(
					dpill,
					{
						"title": "%s (%d / 0..%d)" % [_dial_display_name(dk), dv_sum, cap_hi_sum],
						"summary": _dial_effect_description(dk),
					}
				)

	if not vassals.is_empty():
		_UI.wlbl(
			geo_box,
			_t("ui.sect.vassals_heading", {"p0": vassals.size()}),
			12 if compact else 13,
			Illustrated.INK,
			&"HeadingLabel",
			"",
			true
		)
		for raw_v in vassals:
			if not (raw_v is Dictionary):
				continue
			var vd: Dictionary = raw_v as Dictionary
			var v_loy: float = float(vd.get("loyalty", 50.0))
			var v_st: String = str(vd.get("loyalty_state", "restless"))
			var v_col: Color = (
				RosewoodTheme.semantic_good_paper()
				if v_st == "loyal"
				else (Illustrated.CINNABAR if v_st == "defiant" else Illustrated.GILT)
			)
			var vrow := _UI.hbox(geo_box, 6, "VassalRow_" + str(vd.get("key", vd.get("id", ""))))
			_UI.wlbl(
				vrow,
				"%s (%s · %.0f)" % [str(vd.get("name", "")), _vassal_state_label(v_st), v_loy],
				12,
				v_col,
				&"RowLabel",
				"",
				true
			)
			var vg: ProgressBar = Illustrated.gauge(clampf(v_loy / 100.0, 0.0, 1.0), v_col, 7.0)
			vg.custom_minimum_size = Vector2(80, 7)
			vg.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			vrow.add_child(vg)

	if not works.is_empty():
		_UI.wlbl(
			geo_box,
			_t("ui.sect.works_top5_heading", {"p0": works.size()}),
			12 if compact else 13,
			Illustrated.INK,
			&"HeadingLabel",
			"SectWorksHeading",
			true
		)
		for wi in works.size():
			if not (works[wi] is Dictionary):
				continue
			var wk: Dictionary = works[wi] as Dictionary
			var w_name: String = str(wk.get("name", "")).strip_edges()
			var w_kind: String = str(wk.get("kind", wk.get("work", wk.get("id", ""))))
			var w_disp: String = w_name if w_name != "" else _localize_building_name(w_kind)
			var w_prov: String = str(wk.get("province_name", wk.get("province", "")))
			var w_score: float = float(wk.get("score", wk.get("weight", 0.0)))
			var w_txt: String = "#%d · %s%s%s" % [
				wi + 1,
				w_disp,
				(" (%s)" % w_prov) if w_prov != "" else "",
				(" · %.1f" % w_score) if w_score > 0.0 else "",
			]
			_UI.wlbl(geo_box, w_txt, 12, Color(Illustrated.INK, 0.88), &"", "SectWorkCand_%d" % wi, true)

	# 3. 3 Strategic Elder/Head Levers (Vassal Decree, Nudge Dial, Petition Thiên Xu)
	if is_member and not levers.is_empty():
		var lev_box := _UI.panel_vbox(
			_into,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 6.0, 2),
			6,
			"SectStrategicLeversPanel"
		)
		_UI.wlbl(
			lev_box,
			_t("ui.sect.strategic_levers_heading"),
			13 if compact else 14,
			Illustrated.INK,
			&"HeadingLabel",
			"",
			true
		)

		# Lever 1: Vassal Decree (independent press = Free 0 LT / 0 CP vs soothe = priced)
		var vd_lev: Dictionary = Dictionary(levers.get(SectPolitics.LEVER_VASSAL_DECREE, {}))
		if not vd_lev.is_empty():
			var md: Dictionary = Dictionary(vd_lev.get("mode_details", {}))
			var press_d: Dictionary = Dictionary(md.get("press", {}))
			var soothe_d: Dictionary = Dictionary(md.get("soothe", {}))
			var press_avail: bool = bool(press_d.get("available", false))
			var soothe_use_cp: bool = _copay_active() and soothe_d.has("ok_with_copay")
			var soothe_avail: bool = (
				bool(soothe_d.get("ok_with_copay", soothe_d.get("available_with_copay", false)))
				if soothe_use_cp
				else bool(soothe_d.get("available", false))
			)
			var soothe_cp: int = int(soothe_d.get("contrib_cost", vd_lev.get("contrib_cost", 0)))
			var soothe_lt: int = (
				int(soothe_d.get("player_share_with_copay", soothe_d.get("stone_cost", vd_lev.get("stone_cost", 0))))
				if soothe_use_cp
				else int(soothe_d.get("stone_cost", vd_lev.get("stone_cost", 0)))
			)
			var press_reason: String = str(press_d.get("reason", ""))
			var soothe_reason: String = (
				str(soothe_d.get("reason_with_copay", soothe_d.get("reason", "")))
				if soothe_use_cp
				else str(soothe_d.get("reason", ""))
			)

			var l1_box := _UI.vbox(lev_box, 3, "LeverVassalDecreeBox")
			_UI.wlbl(
				l1_box,
				_t("ui.sect.lever_vassal_stones_title", {"cp": soothe_cp, "lt": HudReadouts.stones_text(float(soothe_lt))}),
				12 if compact else 13,
				Illustrated.INK,
				&"RowLabel",
				"LeverVassalHeader",
				true
			)
			if vassals.is_empty():
				_UI.wlbl(l1_box, _treasury_reason_text("no_vassals"), 12, Color(Illustrated.INK, 0.72), &"", "", true)
			else:
				for raw_v in vassals:
					if not (raw_v is Dictionary):
						continue
					var vd_i: Dictionary = raw_v as Dictionary
					var vkey: String = str(vd_i.get("key", vd_i.get("id", "")))
					if vkey == "":
						continue
					var vrow := _UI.hflow(l1_box, 6, 3, "LeverVassalRow_" + vkey)
					var vlbl := _UI.lbl(vrow, str(vd_i.get("name", vkey)), 12, Illustrated.INK, false, &"RowLabel")
					vlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					var press_btn := _UI.btn(
						vrow,
						_t("ui.sect.lever_vassal_press_free_btn"),
						func(): action_requested.emit("use_sect_lever_vassal", [vkey, "press"]),
						"LeverVassalPress_" + vkey,
						&"",
						Vector2.ZERO,
						{
							"title": _t("ui.sect.lever_vassal_press_free_btn"),
							"summary": _treasury_reason_text(press_reason) if not press_avail and press_reason != "" else _t("ui.sect.lever_vassal_press_tip"),
						},
						locked or not press_avail
					)
					_UI.style_wood_btn(press_btn, false)
					var soothe_btn := _UI.btn(
						vrow,
						_t("ui.sect.lever_vassal_soothe_stones_btn", {"cp": soothe_cp, "lt": HudReadouts.stones_text(float(soothe_lt))}),
						func(): action_requested.emit(
							"use_sect_lever_vassal",
							[vkey, "soothe", {"use_treasury_copay": true}] if _use_treasury_copay else [vkey, "soothe"]
						),
						"LeverVassalSoothe_" + vkey,
						&"",
						Vector2.ZERO,
						{
							"title": _t("ui.sect.lever_vassal_soothe_title"),
							"summary": _treasury_reason_text(soothe_reason) if not soothe_avail and soothe_reason != "" else _t("ui.sect.lever_vassal_soothe_tip"),
						},
						locked or not soothe_avail
					)
					_UI.style_wood_btn(soothe_btn, false)

		# Lever 2: Nudge Stance Dial
		var dl_lev: Dictionary = Dictionary(levers.get(SectPolitics.LEVER_NUDGE_DIAL, {}))
		if not dl_lev.is_empty():
			var dl_use_cp: bool = _copay_active() and dl_lev.has("ok_with_copay")
			var dl_avail: bool = (
				bool(dl_lev.get("ok_with_copay", dl_lev.get("available_with_copay", false)))
				if dl_use_cp
				else bool(dl_lev.get("available", false))
			)
			var dl_cp: int = int(dl_lev.get("contrib_cost", 0))
			var dl_lt: int = (
				int(dl_lev.get("player_share_with_copay", dl_lev.get("stone_cost", 0)))
				if dl_use_cp
				else int(dl_lev.get("stone_cost", 0))
			)
			var dl_reason: String = (
				str(dl_lev.get("reason_with_copay", dl_lev.get("reason", "")))
				if dl_use_cp
				else str(dl_lev.get("reason", ""))
			)
			var l2_box := _UI.vbox(lev_box, 3, "LeverNudgeDialBox")
			_UI.wlbl(
				l2_box,
				_t("ui.sect.lever_dial_stones_title", {"cp": dl_cp, "lt": HudReadouts.stones_text(float(dl_lt))}),
				12 if compact else 13,
				Illustrated.INK,
				&"RowLabel",
				"LeverDialHeader",
				true
			)
			var dflow := _UI.hflow(l2_box, 6, 4, "LeverDialButtons")
			for raw_dk in Array(dl_lev.get("allowed_dials", ["tax", "expansion", "openness", "war_readiness", "recruitment"])):
				var dk: String = str(raw_dk)
				var cur_dial: int = int(dials.get(dk, 2))
				var cap_hi: int = ck_exp_max if (is_compact_keeper and dk == "expansion") else 4
				var at_min_bound: bool = cur_dial <= 0
				var at_max_bound: bool = cur_dial >= cap_hi
				var dial_name: String = _dial_display_name(dk)
				var dial_desc: String = _dial_effect_description(dk)
				var cost_fact: String = _t_or(
					"ui.sect.dial_cost_bounds_fact",
					"Value {val} (Bounds 0..{max}) · Cost {cp} Contribution, {lt} Spirit Stones",
					"Mức {val} (Giới hạn 0..{max}) · Chi phí {cp} Cống hiến, {lt} Linh thạch",
					{"val": str(cur_dial), "max": cap_hi, "cp": dl_cp, "lt": HudReadouts.stones_text(float(dl_lt))}
				)
				var dpair := _UI.hbox(dflow, 3, "LeverDial_" + dk)
				var dlbl := _UI.lbl(dpair, "%s (%d)" % [dial_name, cur_dial], 12, Illustrated.INK)
				dlbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				dlbl.mouse_filter = Control.MOUSE_FILTER_STOP
				TooltipLayer.set_tip(dlbl, {"title": dial_name, "fact": cost_fact, "summary": dial_desc})
				var dn_summary: String = dial_desc
				if at_min_bound:
					dn_summary = _t_or(
						"ui.sect.dial_at_min_bound",
						"Already at minimum bound (0). {desc}",
						"Đã ở mức tối thiểu (0). {desc}",
						{"desc": dial_desc}
					)
				elif not dl_avail and dl_reason != "":
					dn_summary = "%s — %s" % [_treasury_reason_text(dl_reason), dial_desc]
				var dn_b := _UI.btn(
					dpair,
					"-1",
					func(): action_requested.emit(
						"use_sect_lever_dial",
						[dk, -1, {"use_treasury_copay": true}] if _use_treasury_copay else [dk, -1]
					),
					"LeverDialDown_" + dk,
					&"",
					Vector2(30, 24),
					{"title": "%s (-1)" % dial_name, "fact": cost_fact, "summary": dn_summary},
					locked or not dl_avail or at_min_bound,
					12
				)
				_UI.style_wood_btn(dn_b, false)
				var up_summary: String = dial_desc
				if at_max_bound:
					up_summary = _t_or(
						"ui.sect.dial_at_max_bound",
						"Already at maximum bound ({max}). {desc}",
						"Đã ở mức tối đa ({max}). {desc}",
						{"max": cap_hi, "desc": dial_desc}
					)
				elif not dl_avail and dl_reason != "":
					up_summary = "%s — %s" % [_treasury_reason_text(dl_reason), dial_desc]
				var up_b := _UI.btn(
					dpair,
					"+1",
					func(): action_requested.emit(
						"use_sect_lever_dial",
						[dk, 1, {"use_treasury_copay": true}] if _use_treasury_copay else [dk, 1]
					),
					"LeverDialUp_" + dk,
					&"",
					Vector2(30, 24),
					{"title": "%s (+1)" % dial_name, "fact": cost_fact, "summary": up_summary},
					locked or not dl_avail or at_max_bound,
					12
				)
				_UI.style_wood_btn(up_b, false)
			if not dl_avail and dl_reason != "":
				_UI.wlbl(l2_box, _treasury_reason_text(dl_reason), 11, RosewoodTheme.semantic_bad_paper(), &"", "", true)

		# Lever 3: Petition Thiên Xu Tông (using filtered eligible_targets + pre-flight outmatched warning)
		var pt_lev: Dictionary = Dictionary(levers.get(SectPolitics.LEVER_PETITION_THIEN_XU, {}))
		if not pt_lev.is_empty():
			var pt_use_cp: bool = _copay_active() and pt_lev.has("ok_with_copay")
			var pt_avail: bool = (
				bool(pt_lev.get("ok_with_copay", pt_lev.get("available_with_copay", false)))
				if pt_use_cp
				else bool(pt_lev.get("available", false))
			)
			var pt_cp: int = int(pt_lev.get("contrib_cost", 0))
			var pt_lt: int = (
				int(pt_lev.get("player_share_with_copay", pt_lev.get("stone_cost", 0)))
				if pt_use_cp
				else int(pt_lev.get("stone_cost", 0))
			)
			var pt_reason: String = (
				str(pt_lev.get("reason_with_copay", pt_lev.get("reason", "")))
				if pt_use_cp
				else str(pt_lev.get("reason", ""))
			)
			var targets: Array = Array(pt_lev.get("eligible_targets", []))
			var focused_tx: Dictionary = Dictionary(steering.get("thien_xu_readiness", {}))
			var tx_by_rival: Dictionary = Dictionary(steering.get("thien_xu_by_rival", {}))
			var l3_box := _UI.vbox(lev_box, 3, "LeverPetitionThienXuBox")
			_UI.wlbl(
				l3_box,
				_t("ui.sect.lever_petition_stones_title", {"cp": pt_cp, "lt": HudReadouts.stones_text(float(pt_lt))}),
				12 if compact else 13,
				Illustrated.INK,
				&"RowLabel",
				"LeverPetitionHeader",
				true
			)
			# Pre-flight warning banner when Thiên Xu is outmatched (sk / so < 1.15) or strained
			var warn_tx: Dictionary = {}
			if bool(focused_tx.get("outmatched", false)) or bool(focused_tx.get("warning_flag", false)):
				warn_tx = focused_tx
			else:
				for raw_t0 in targets:
					if raw_t0 is Dictionary:
						var tid0: String = str((raw_t0 as Dictionary).get("id", (raw_t0 as Dictionary).get("key", "")))
						var tx0: Dictionary = Dictionary(tx_by_rival.get(tid0, {}))
						if bool(tx0.get("outmatched", false)) or bool(tx0.get("warning_flag", false)):
							warn_tx = tx0
							break
			if not warn_tx.is_empty():
				var ratio_v: float = float(warn_tx.get("strength_ratio", 0.0))
				var req_odds: float = float(warn_tx.get("intervene_odds", 1.15))
				var is_outmatched: bool = bool(warn_tx.get("outmatched", false))
				var warn_panel := _UI.panel_vbox(
					l3_box,
					Illustrated.box(Color("#F3DFD6"), Illustrated.CINNABAR, 2, 5.0, 2),
					2,
					"ThienXuOutmatchedBanner"
				)
				var warn_row := _UI.hbox(warn_panel, 5, "ThienXuOutmatchedRow")
				var wt_ic: Texture2D = UiSymbols.tex("status_warn")
				if wt_ic != null:
					var wtr := _UI.tex_rect(warn_row, wt_ic, Vector2(15, 15))
					wtr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
					wtr.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var warn_msg: String = (
					_t_or(
						"ui.sect.thien_xu_outmatched_banner",
						"Warning: Thiên Xu is outmatched (strength ratio {ratio}x < {req}x) — petitioning will shift attitude only and is unlikely to trigger military intervention.",
						"Cảnh báo: Thiên Xu Tông yếu thế hơn (tỉ lệ thực lực {ratio}x < {req}x) — thỉnh nguyện chỉ ảnh hưởng thái độ, khó kích hoạt can thiệp quân sự.",
						{"ratio": "%.2f" % ratio_v, "req": "%.2f" % req_odds}
					)
					if is_outmatched
					else _t_or(
						"ui.sect.thien_xu_strained_banner",
						"Caution: Thiên Xu is currently strained or at war ({reason}) and may hesitate to intervene militarily.",
						"Thận trọng: Thiên Xu Tông đang căng thẳng hoặc có chiến sự ({reason}), khó điều binh can thiệp.",
						{"reason": _thien_xu_warning_reason_text(str(warn_tx.get("warning_reason", "")))}
					)
				)
				_UI.wlbl(
					warn_row,
					warn_msg,
					11 if compact else 12,
					Illustrated.CINNABAR,
					&"RowLabel",
					"ThienXuOutmatchedLabel",
					true
				)
			if targets.is_empty():
				_UI.wlbl(
					l3_box,
					_treasury_reason_text(pt_reason if pt_reason != "" else "no_eligible_target"),
					12,
					Color(Illustrated.INK, 0.72),
					&"",
					"LeverPetitionEmpty",
					true
				)
			else:
				var tflow := _UI.hflow(l3_box, 6, 4, "LeverPetitionTargets")
				for raw_t in targets:
					if not (raw_t is Dictionary):
						continue
					var td: Dictionary = raw_t as Dictionary
					var tkey: String = str(td.get("key", td.get("id", "")))
					var tid: String = str(td.get("id", tkey))
					if tkey == "":
						continue
					var tname: String = str(td.get("name", tkey))
					var tbr: float = float(td.get("compact_breach", 0.0))
					var tx_t: Dictionary = Dictionary(tx_by_rival.get(tid, tx_by_rival.get(tkey, {})))
					if tx_t.is_empty() and str(focused_tx.get("target_sect_id", "")) in [tid, tkey]:
						tx_t = focused_tx
					var t_outmatched: bool = bool(tx_t.get("outmatched", false))
					var p_tip_summary: String = _treasury_reason_text(pt_reason) if not pt_avail and pt_reason != "" else _t("ui.sect.lever_petition_tip")
					if t_outmatched:
						p_tip_summary = _t_or(
							"ui.sect.lever_petition_outmatched_tip",
							"Outmatched ({ratio}x < {req}x): Thiên Xu lacks military edge over {p0}'s pact; petition shifts attitude only.",
							"Yếu thế ({ratio}x < {req}x): Thiên Xu không đủ thực lực áp đảo liên minh {p0}; thỉnh nguyện chỉ đổi thái độ.",
							{
								"p0": tname,
								"ratio": "%.2f" % float(tx_t.get("strength_ratio", 0.0)),
								"req": "%.2f" % float(tx_t.get("intervene_odds", 1.15)),
							}
						)
					var pb_txt: String = _t("ui.sect.lever_petition_btn", {"p0": tname, "p1": "%.2f" % tbr})
					if t_outmatched:
						pb_txt += " [!]"
					var pb := _UI.btn(
						tflow,
						pb_txt,
						func(): action_requested.emit(
							"use_sect_lever_petition_thien_xu",
							[tkey, {"use_treasury_copay": true}] if _use_treasury_copay else [tkey]
						),
						"LeverPetition_" + tkey,
						&"",
						Vector2.ZERO,
						{
							"title": tname,
							"fact": "%.2f" % tbr,
							"summary": p_tip_summary,
						},
						locked or not pt_avail
					)
					_UI.style_wood_btn(pb, false)
					_set_btn_icon(pb, "status_warn" if t_outmatched else "sym_scroll", 14)


func _link_row(
	text: String, target: String, id: String, rest: String, realm_index: int = -1, lead_icon_id: String = ""
) -> void:
	var r := _UI.hbox(_into, 5)
	if lead_icon_id != "":
		var ltex: Texture2D = UiSymbols.tex(lead_icon_id)
		if ltex != null:
			var lic: TextureRect = _UI.tex_rect(r, ltex, Vector2(14 if compact else 15, 14 if compact else 15))
			lic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.link(null, text)
	# on parchment a sect link uses the ink person style (the sect style's own colours are for the map, art bible 7.14)
	LinkStyle.apply(l, "person", "neutral", "paper")  # ink links on parchment (the place style is for the map)
	if compact:
		l.add_theme_font_size_override("font_size", 13)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.pressed.connect(func(): open_requested.emit(target, id, ""))
	r.add_child(l)
	if realm_index >= 0 and rest != "":
		var crest: Control = Illustrated.realm_crest(realm_index, 20.0 if compact else 28.0, true)
		crest.name = "HeadRealmCrest"
		r.add_child(crest)
	if rest != "":
		var x := _UI.lbl(null, (" " if realm_index >= 0 else "  ") + rest)
		if compact:
			x.add_theme_font_size_override("font_size", 13)
		x.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		x.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		x.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(x)
