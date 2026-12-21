class_name TribulationScreen
extends GameWindow
## Full-screen Heavenly Tribulation (Thiên Kiếp) flow UI (design/gdd/thien-kiep.md, AC-TK-80..83).
##
## Strictly read-only (ADR-0006): reads only the view Dictionary snapshot passed to [method show_view]
## (from [method GameQuery.tribulation_preview] or [method GameQuery.tribulation_result]) and never
## accesses or mutates [GameSession]. Emits clean signals for actions, replay handoff, and navigation.
## Every tooltip uses [TooltipLayer.set_tip] (ADR-0005, zero built-in tooltip_text).
##
## Two modes (auto-detected from [member view]):
## - **Confirmation mode** ([code]mode == "confirm"[/code] or a preview snapshot with [code]pool[/code]
##   and no [code]waves[/code]): shows breakthrough odds, high-stakes warning, [code]wave_count[/code],
##   full boss pool profiles & draw weights, player setup summary, and escape-art warning when slotted.
##   Never reveals any pre-rolled draw (AC-TK-80, AC-TK-81).
## - **Wave progression & result mode** ([code]mode == "result"[/code] or a result snapshot with
##   [code]waves[/code]): displays ordered wave headers ([code]Wave k / N — <Boss> | Start HP X% · Qi Y%[/code];
##   AC-TK-82), fight summary (ending, duration, HP/Qi left, deciding layer), [code]Watch Fight[/code]
##   handoff signal for [FightScreen], and survival buff ([code]tribulation_tempered[/code] 60 W) plus
##   selectable reward choice cards, or a failure summary naming the fatal wave and boss (AC-TK-83).

## Player pressed "Watch Fight" on wave [param wave_index] (0-based); [param fight_data] carries the
## wave's replay payload for [FightScreen].

signal watch_fight_requested(wave_index: int, fight_data: Dictionary)
## Player backed out of the attempt confirmation view.
signal confirm_cancelled
## Player pressed Continue on the final result view ([param survived] is true on survival, false on death).
signal continue_requested(survived: bool)
## The final outcome block became visible in result mode ([param survived] true on survival). Fires once per
## tribulation when the last step of a step-by-step reveal, "Reveal All", or a non-step result view shows it, so the
## host can move music and ambience off the storm onto the post-storm calm (FP-05).
signal final_outcome_revealed(survived: bool)
## Player committed the Lv 110 Ascension Ritual (*Phi Thăng Nghi Thức*).
signal ascension_requested(prep: Dictionary)
## Player chose Peaceful Retirement (*An nhiên tọa hóa*) at Lv 110 pinnacle.
signal retire_peacefully_requested

const MODE_CONFIRM := "confirm"
const MODE_RESULT := "result"
const MODE_ASCENSION := "ascension"

const THREAT_LABELS := {"body": "Body (Physical)", "qi": "Qi (Elemental)", "soul": "Soul"}

const DECIDING_LAYER_LABELS := {0: "Body (Physical)", 1: "Qi (Elemental)", 2: "Soul", 3: "Fatigue", -1: "None / Draw"}

const ENDING_LABELS := {
	"knockout": "Knockout", "draw": "Draw", "flight": "Flight", "time": "Time / Fatigue", "error": "Error"
}

## When true, waves reveal one at a time with Next Wave / View Final Result controls.
## Defaults to false (all waves and the outcome render immediately) unless [code]view.step_mode[/code] is true.
var step_mode: bool = false
## Reduced motion flag (also checks OS accessibility setting via [method is_reduced_motion]).
var reduced_motion: bool = false
## Optional injectable OS reduced-motion probe returning tri-state int (-1, 0, 1).
var os_reduce_animation_probe: Callable = Callable()
## Optional read-only breakthrough attempt quote reader: func(opts: Dictionary) -> Dictionary (GameQuery.breakthrough_attempt_quote).
var breakthrough_quote_reader: Callable = Callable()

var _last_tk_id: int = -1
var _revealed_count: int = 0
var _final_shown: bool = true
var _primary_focus: Control = null
var _audio_manager: AudioManager = null
var _outcome_sfx_key: String = ""
var _outcome_vfx_key: String = ""
var _outcome_signal_key: String = ""
var _storm_sky: ColorRect = null
var _armed_retire: bool = false
var _armed_retire_cancel_btn: Control = null
var _use_talisman: bool = true
var _use_talisman_synced: bool = false
var _burn_life: bool = false
var _burn_life_synced: bool = false


## Enriches a tribulation preview snapshot with Wave B pre-flight `no_heal` loadout warnings
## ([method GameQuery.tribulation_loadout_warnings]) and/or an optional Lv 110 Ascension preview
## ([method GameQuery.ascension_preview]) without mutating the source dictionary.
static func enrich_with_loadout_warnings(
	view_dict: Dictionary, warnings: Dictionary, ascension_prev: Dictionary = {}
) -> Dictionary:
	var out: Dictionary = view_dict.duplicate(true)
	if not warnings.is_empty():
		out["loadout_warnings"] = warnings.duplicate(true)
		if warnings.has("omen_checklist"):
			out["omen_checklist"] = Dictionary(warnings.get("omen_checklist", {})).duplicate(true)
	if not ascension_prev.is_empty():
		out["ascension_preview"] = ascension_prev.duplicate(true)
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


func _exit_tree() -> void:
	NonCombatVfxFx.cleanup_vfx_in(self)
	_storm_sky = null


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		NonCombatVfxFx.cleanup_vfx_in(self)
		_storm_sky = null


## True when Reduced Motion is active via settings or OS accessibility query.
func is_reduced_motion() -> bool:
	return _UI.is_reduced_motion(reduced_motion, os_reduce_animation_probe)


## Updates the reduced-motion flag and syncs the active storm-sky backdrop shader in place.
func set_reduced_motion(on: bool) -> void:
	reduced_motion = on
	if _storm_sky != null and is_instance_valid(_storm_sky):
		_sync_storm_sky(view)


## Applies accessibility settings from [PlayerSettings].
func apply_player_settings(settings: PlayerSettings) -> void:
	if settings == null:
		return
	set_reduced_motion(bool(settings.value("reduced_motion")))


## Returns the mounted Heavenly Tribulation storm-cloud backdrop [ColorRect] (null when unmounted).
func storm_sky_backdrop() -> ColorRect:
	return _storm_sky if (_storm_sky != null and is_instance_valid(_storm_sky)) else null


## Binds an explicit [AudioManager] for Heavenly Tribulation wave and outcome SFX playback.
func set_audio_manager(am: AudioManager) -> void:
	_audio_manager = am


## Window kind identifier for FullScreenHost routing (`"tribulation"`).
func kind() -> String:
	return "tribulation"


## Preferred parchment column width (`900` compact, `1360` widescreen).
func column_width() -> int:
	return 900 if compact else 1360


## Localized title reflecting confirm, Lv 110 Ascension Ritual, or survived/ended Heavenly Tribulation state.
func window_title(v: Dictionary) -> String:
	var raw: String = ""
	var det: String = _detect_mode(v)
	if det == MODE_ASCENSION:
		raw = _t("ui.trib.ascension_ritual_title")
	elif det == MODE_CONFIRM:
		raw = _t("ui.trib.heavenly_tribulation_thien_kiep_attempt_conf")
	elif bool(v.get("survived", false)):
		raw = _t("ui.trib.heavenly_tribulation_thien_kiep_survived")
	elif v.has("waves"):
		raw = _t("ui.trib.heavenly_tribulation_thien_kiep_result")
	else:
		raw = _t("ui.char.heavenly_tribulation_thien_kiep")
	return raw.replace(" (Thiên Kiếp)", "")


## Returns the primary focus target on the tribulation screen.
func first_focus() -> Control:
	if _primary_focus != null and is_instance_valid(_primary_focus):
		return _primary_focus
	var base: Control = super.first_focus()
	if base != null:
		return base
	return self


## Returns the active mode ("confirm" or "result") for the current [member view].
func active_mode() -> String:
	return _detect_mode(view)


## Number of waves currently revealed in result mode (for tests and step-by-step pacing).
func revealed_count() -> int:
	return _revealed_count


## True when the final outcome block (survival buff + rewards, or failure summary) is visible.
func showing_final() -> bool:
	return _final_shown


## Reveals the next wave in step-by-step mode, or reveals the final outcome once all waves are visible.
func reveal_next_wave() -> void:
	var waves: Array = Array(view.get("waves", []))
	var revealed_wave: bool = false
	var revealed_final: bool = false
	if _revealed_count < waves.size():
		_revealed_count += 1
		revealed_wave = true
	else:
		if not _final_shown:
			revealed_final = true
		_final_shown = true
	var had_focus: bool = _focus_inside()
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)
	_restore_focus_after_rebuild.call_deferred(had_focus)
	if revealed_wave:
		_play_tribulation_sfx("combat/tribulation/trib_wave_reveal")
		var w_idx: int = clampi(_revealed_count - 1, 0, maxi(0, waves.size() - 1))
		var w_dict: Dictionary = waves[w_idx] as Dictionary if (w_idx < waves.size() and waves[w_idx] is Dictionary) else {}
		_trigger_wave_reveal_vfx(w_dict)
	elif revealed_final:
		_maybe_play_outcome_sfx(view)
		_maybe_play_outcome_vfx(view)
		_maybe_emit_final_outcome(view)


## Reveals every wave and the final outcome immediately.
func reveal_all_waves() -> void:
	var waves: Array = Array(view.get("waves", []))
	var was_final: bool = _final_shown
	_revealed_count = waves.size()
	_final_shown = true
	var had_focus: bool = _focus_inside()
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)
	_restore_focus_after_rebuild.call_deferred(had_focus)
	if not was_final:
		_maybe_play_outcome_sfx(view)
		_maybe_play_outcome_vfx(view)
		_maybe_emit_final_outcome(view)


## True when keyboard/gamepad focus currently sits on a control inside this screen.
func _focus_inside() -> bool:
	if not is_inside_tree():
		return false
	var vp: Viewport = get_viewport()
	var fo: Control = vp.gui_get_focus_owner() if vp != null else null
	return fo != null and is_ancestor_of(fo)


## Step-by-step reveals rebuild the column and free the pressed Next Wave / View Final Result button; hand focus to
## the new primary control (next step, or Continue / reward pick) so keyboard players keep their place (FP-05).
func _restore_focus_after_rebuild(had_focus: bool) -> void:
	if not had_focus or not is_inside_tree() or not is_visible_in_tree():
		return
	var f: Control = first_focus()
	if f != null and f != self and is_instance_valid(f) and f.is_visible_in_tree() and f.focus_mode != Control.FOCUS_NONE:
		f.grab_focus()


## Clears cross-session tribulation wave-reveal progress, focus state, and VFX overlays on Load / New Game.
func reset_session() -> void:
	_last_tk_id = -1
	_revealed_count = 0
	_final_shown = true
	_primary_focus = null
	_outcome_sfx_key = ""
	_outcome_vfx_key = ""
	_outcome_signal_key = ""
	_armed_retire = false
	_armed_retire_cancel_btn = null
	_use_talisman = true
	_use_talisman_synced = false
	_burn_life = false
	_burn_life_synced = false
	NonCombatVfxFx.cleanup_vfx_in(self)
	_storm_sky = null
	super.reset_session()


## Cancels an armed Peaceful Retirement confirmation on Esc (FullScreenHost convention).
func cancel_inline() -> bool:
	if _armed_retire:
		_armed_retire = false
		_rebuild_inplace()
		return true
	return false


func _rebuild_inplace() -> void:
	var y: int = scroll.scroll_vertical
	super.show_view(view, "", locked)
	scroll.set_deferred("scroll_vertical", y)
	if _armed_retire and _armed_retire_cancel_btn != null and is_instance_valid(_armed_retire_cancel_btn):
		focus_later(_armed_retire_cancel_btn)


## Renders the Heavenly Tribulation confirm or wave-result view from [param v].
func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	if v != view:
		_armed_retire = false
		_use_talisman = bool(v.get("use_talisman", true))
		_use_talisman_synced = true
		_burn_life = bool(v.get("burn_life", false))
		_burn_life_synced = true
	var mode: String = _detect_mode(v)
	var play_initial_wave: bool = false
	var waves: Array = Array(v.get("waves", [])) if mode == MODE_RESULT else []
	if mode == MODE_RESULT:
		var tk_id: int = int(v.get("tribulation_id", -1))
		var use_step: bool = step_mode or bool(v.get("step_mode", false))
		var is_new_run: bool = (tk_id != _last_tk_id) or (tk_id == -1 and _revealed_count == 0)
		if is_new_run:
			_last_tk_id = tk_id
			if use_step and not waves.is_empty():
				_revealed_count = 1
				_final_shown = false
				play_initial_wave = true
			else:
				_revealed_count = waves.size()
				_final_shown = true
		elif not use_step:
			_revealed_count = waves.size()
			_final_shown = true
	else:
		_last_tk_id = -1
		_revealed_count = 0
		_final_shown = true
		_outcome_sfx_key = ""
		_outcome_vfx_key = ""
		_outcome_signal_key = ""
	super.show_view(v, section, is_locked)
	_UI.add_scroll_fade(scroll, Color("#241710"))
	_UI.sync_scroll_fade(scroll)
	if play_initial_wave:
		_play_tribulation_sfx("combat/tribulation/trib_wave_reveal")
		var w0: Dictionary = waves[0] as Dictionary if (not waves.is_empty() and waves[0] is Dictionary) else {}
		_trigger_wave_reveal_vfx(w0)
	elif mode == MODE_RESULT and _final_shown:
		_maybe_play_outcome_sfx(v)
		_maybe_play_outcome_vfx(v)
		_maybe_emit_final_outcome(v)


## True when the result view shows a survived tribulation with its final outcome block revealed: the storm is
## over, so the host plays post-storm calm music/ambience instead of the battle bed (FP-05).
func is_survived_final_shown() -> bool:
	return (
		visible
		and _final_shown
		and not view.is_empty()
		and _detect_mode(view) == MODE_RESULT
		and bool(view.get("survived", false))
	)


func _maybe_emit_final_outcome(v: Dictionary) -> void:
	if not _final_shown or v.is_empty() or _detect_mode(v) != MODE_RESULT:
		return
	var survived: bool = bool(v.get("survived", false))
	var tk_id: int = int(v.get("tribulation_id", -1))
	var dedupe_key: String = (
		"id:%d:%s" % [tk_id, "survived" if survived else "failed"]
		if tk_id >= 0
		else "sig:%s:%d:%s" % [str(v.get("step_id", "")), Array(v.get("waves", [])).size(), "survived" if survived else "failed"]
	)
	if _outcome_signal_key == dedupe_key:
		return
	_outcome_signal_key = dedupe_key
	final_outcome_revealed.emit(survived)


func _resolve_audio_manager() -> AudioManager:
	if _audio_manager != null and is_instance_valid(_audio_manager):
		return _audio_manager
	var cur: Node = get_parent()
	while cur != null:
		if cur.has_method(&"audio_manager"):
			var am_v: Variant = cur.call(&"audio_manager")
			if am_v is AudioManager and is_instance_valid(am_v as AudioManager):
				return am_v as AudioManager
		var direct: Node = cur.get_node_or_null("AudioManager")
		if direct is AudioManager and is_instance_valid(direct):
			return direct as AudioManager
		cur = cur.get_parent()
	if is_inside_tree():
		var tree: SceneTree = get_tree()
		if tree != null and tree.root != null:
			var found: Node = tree.root.find_child("AudioManager", true, false)
			if found is AudioManager and is_instance_valid(found):
				return found as AudioManager
	return null


func _play_tribulation_sfx(stem: String) -> void:
	var clean: String = stem.strip_edges()
	if clean == "":
		return
	var am: AudioManager = _resolve_audio_manager()
	if am == null:
		return
	var mixer: Node = am.get_combat_sfx()
	if mixer != null and is_instance_valid(mixer) and mixer.has_method(&"play_tribulation_transition"):
		mixer.call(&"play_tribulation_transition", clean)
		return
	var cue_id: String = clean.get_file().get_basename()
	if cue_id != "":
		am.play_sfx(cue_id)


func _maybe_play_outcome_sfx(v: Dictionary) -> void:
	if not _final_shown or v.is_empty() or _detect_mode(v) != MODE_RESULT:
		return
	var survived: bool = bool(v.get("survived", false))
	var tk_id: int = int(v.get("tribulation_id", -1))
	var dedupe_key: String = (
		"id:%d:%s" % [tk_id, "survived" if survived else "failed"]
		if tk_id >= 0
		else "sig:%s:%d:%s" % [str(v.get("step_id", "")), Array(v.get("waves", [])).size(), "survived" if survived else "failed"]
	)
	if _outcome_sfx_key == dedupe_key:
		return
	_outcome_sfx_key = dedupe_key
	_play_tribulation_sfx(
		"combat/tribulation/trib_survived_ascend" if survived else "combat/tribulation/trib_death_fall"
	)


## True when Đạo Đồ Capability #23 (*Thiêu Thọ Phá Cảnh*) burn-lifespan retry is currently toggled ON.
func burn_life_enabled() -> bool:
	return _burn_life


## True when Breakthrough Talisman usage is currently toggled ON for confirmation.
func use_talisman_enabled() -> bool:
	return _use_talisman


## True when wave [param w] is an Ascension Wave 4 Heavenly Gate / Realm Barrier climax wave (`tk_asc_*` or `realm_barrier`).
static func is_ascension_climax_wave(w: Dictionary) -> bool:
	var bid: String = str(w.get("boss_id", "")).strip_edges().to_lower()
	var mk: String = str(w.get("main_kind", "")).strip_edges().to_lower()
	var dom: String = str(w.get("domain", "")).strip_edges().to_lower()
	if mk == "realm_barrier" or mk == "ascension" or dom == "realm_barrier" or dom == "ascension":
		return true
	if bid.begins_with("tk_asc_"):
		return true
	return int(w.get("wave", 0)) >= 4 and bool(w.get("is_ascension", false))


static func _tribulation_accent_for_wave(w: Dictionary) -> Color:
	if is_ascension_climax_wave(w):
		return Color(0.96, 0.80, 0.36, 1.0)
	var bid: String = str(w.get("boss_id", "")).to_lower()
	var mk: String = str(w.get("main_kind", "")).to_lower()
	if bid.contains("ice") or bid.contains("frost") or bid.contains("glacial") or bid.contains("han") or bid.contains("bang"):
		return Color(0.38, 0.80, 0.96, 1.0)
	if bid.contains("fire") or bid.contains("flame") or bid.contains("crimson") or bid.contains("hoa") or bid.contains("blood") or bid.contains("huyet"):
		return Color(0.92, 0.34, 0.24, 1.0)
	if mk == "body":
		return Color(0.92, 0.44, 0.24, 1.0)
	if mk == "soul":
		return Color(0.46, 0.72, 0.96, 1.0)
	return Color(0.72, 0.50, 0.96, 1.0)


func _sync_storm_sky(v: Dictionary) -> void:
	var rm: bool = is_reduced_motion()
	_storm_sky = NonCombatVfxFx.attach_storm_sky_backdrop(self, rm)
	if _storm_sky == null:
		return
	var mode: String = _detect_mode(v)
	if mode == MODE_RESULT and _final_shown:
		if bool(v.get("survived", false)):
			NonCombatVfxFx.set_storm_sky_palette(
				_storm_sky, Color(0.88, 0.74, 0.38, 1.0), Color(0.08, 0.11, 0.14, 1.0), rm
			)
		else:
			NonCombatVfxFx.set_storm_sky_palette(
				_storm_sky, Color(0.80, 0.24, 0.34, 1.0), Color(0.11, 0.04, 0.09, 1.0), rm
			)
	elif mode == MODE_RESULT:
		var waves: Array = Array(v.get("waves", []))
		var idx: int = clampi(_revealed_count - 1, 0, maxi(0, waves.size() - 1))
		var w_dict: Dictionary = waves[idx] as Dictionary if (idx < waves.size() and waves[idx] is Dictionary) else {}
		var acc: Color = _tribulation_accent_for_wave(w_dict)
		var sky_bg: Color = Color(0.06, 0.05, 0.16, 1.0) if is_ascension_climax_wave(w_dict) else acc.darkened(0.82)
		NonCombatVfxFx.set_storm_sky_palette(_storm_sky, acc, sky_bg, rm)
	else:
		NonCombatVfxFx.set_storm_sky_palette(
			_storm_sky, Color(0.64, 0.46, 0.94, 1.0), Color(0.07, 0.05, 0.15, 1.0), rm
		)


func _trigger_wave_reveal_vfx(w: Dictionary) -> void:
	var acc: Color = _tribulation_accent_for_wave(w)
	NonCombatVfxFx.trigger_lightning_flash(self, acc, is_reduced_motion())


func _maybe_play_outcome_vfx(v: Dictionary) -> void:
	if not _final_shown or v.is_empty() or _detect_mode(v) != MODE_RESULT:
		return
	var survived: bool = bool(v.get("survived", false))
	var tk_id: int = int(v.get("tribulation_id", -1))
	var dedupe_key: String = (
		"id:%d:%s" % [tk_id, "survived" if survived else "failed"]
		if tk_id >= 0
		else "sig:%s:%d:%s" % [str(v.get("step_id", "")), Array(v.get("waves", [])).size(), "survived" if survived else "failed"]
	)
	if _outcome_vfx_key == dedupe_key:
		return
	_outcome_vfx_key = dedupe_key
	var rm: bool = is_reduced_motion()
	if survived:
		NonCombatVfxFx.trigger_lightning_flash(self, Color(0.95, 0.82, 0.42, 1.0), rm)
		NonCombatVfxFx.play_radial_celebration(
			self,
			Vector2(0.5, 0.36),
			Color(0.92, 0.74, 0.30, 1.0),
			NonCombatVfxFx.TEX_LOTUS_BLOOM,
			rm,
			"NonCombatVfxTribulationVictory",
			true
		)
	else:
		NonCombatVfxFx.trigger_lightning_flash(self, Color(0.84, 0.22, 0.28, 1.0), rm)
		NonCombatVfxFx.play_radial_celebration(
			self,
			Vector2(0.5, 0.36),
			Color(0.76, 0.22, 0.32, 1.0),
			NonCombatVfxFx.TEX_HEAVEN_SHATTER,
			rm,
			"NonCombatVfxTribulationFailure"
		)


## Refreshes localized tribulation headers, wave cards, and rewards in place on [signal Loc.locale_changed].
func refresh_locale() -> void:
	if not view.is_empty():
		var y: int = scroll.scroll_vertical
		super.show_view(view, "", locked)
		scroll.scroll_vertical = y
	else:
		super.refresh_locale()


## Resolves the Heavenly Tribulation boss visual portrait phase for recorded wave [param w]:
## Phase 2 (manifested avatar) when the boss was defeated or dropped to <= 50% HP; Phase 1 (stormy-sky vortex)
## when the boss remained above 50% HP; or [param fallback_phase] when boss HP data is unavailable.
static func wave_portrait_phase(w: Dictionary, fallback_phase: int = 1) -> int:
	if str(w.get("winner", "")) == "A" or bool(w.get("cleared", false)):
		return 2
	var b_hp: float = _wave_boss_hp_share(w)
	if b_hp >= 0.0:
		return 2 if b_hp <= 0.50 else 1
	return fallback_phase


static func _wave_boss_hp_share(w: Dictionary) -> float:
	if w.has("b_end_h"):
		return clampf(float(w.get("b_end_h", 1.0)), 0.0, 1.0)
	var rows: Array = Array(w.get("log_rows", []))
	if rows.is_empty() and w.get("fight") is Dictionary:
		rows = Array((w.fight as Dictionary).get("rows", []))
	if rows.is_empty():
		return -1.0
	var b_max: float = 0.0
	var b_min: float = INF
	for raw_r in rows:
		var r_dict: Dictionary = {}
		if raw_r is FightLogRow:
			var r_obj: FightLogRow = raw_r as FightLogRow
			r_dict = {
				"kind": FightLogRow.Kind.keys()[r_obj.kind].to_lower(),
				"side": r_obj.side,
				"other": r_obj.other,
				"values": Array(r_obj.values),
			}
		elif raw_r is Dictionary:
			r_dict = raw_r as Dictionary
		else:
			continue
		for reading in FightPlayback.hp_qi(r_dict):
			if str(reading[0]) == "B":
				var hp_val: float = maxf(0.0, float(reading[1]))
				b_max = maxf(b_max, hp_val)
				b_min = minf(b_min, hp_val)
	if b_max > 0.0 and b_min < INF:
		return clampf(b_min / b_max, 0.0, 1.0)
	return -1.0


## Formats a share (0..1) cleanly: whole percentages as "100%", fractional as "43.8%".
static func format_pct(share: float) -> String:
	var pct: float = clampf(share, 0.0, 1.0) * 100.0
	if absf(pct - roundf(pct)) < 0.05:
		return "%d%%" % int(roundf(pct))
	return "%.1f%%" % pct


## Canonical wave header (AC-TK-82): "Wave k / N — <Boss> | Start HP X% · Qi Y%".
static func format_wave_header(w: Dictionary, wave_count: int, loc: Loc = null) -> String:
	var k: int = int(w.get("wave", 1))
	var n: int = maxi(wave_count, k)
	var bname: String = str(w.get("boss_name", w.get("boss_id", "?")))
	var hp_s: String = format_pct(float(w.get("start_h", 1.0)))
	var qi_s: String = format_pct(float(w.get("start_q", 1.0)))
	if loc != null:
		return loc.t("ui.trib.wave_header", {"p0": k, "p1": n, "p2": bname, "p3": hp_s, "p4": qi_s})
	return "Wave %d / %d — %s | Start HP %s · Qi %s" % [k, n, bname, hp_s, qi_s]


## Human-readable main threat kind name ("body", "qi", "soul", "realm_barrier").
static func threat_label(mk: String, loc: Loc = null) -> String:
	var low: String = mk.strip_edges().to_lower()
	if loc != null:
		match low:
			"body":
				return loc.t("ui.trib.threat_body")
			"qi":
				return loc.t("ui.trib.threat_qi")
			"soul":
				return loc.t("ui.trib.threat_soul")
			"realm_barrier", "ascension":
				return loc.t("ui.trib.domain_realm_barrier")
	if low == "realm_barrier" or low == "ascension":
		return "Realm Barrier (Heavenly Gate)"
	return str(THREAT_LABELS.get(low, mk.capitalize()))


## Human-readable deciding layer name for [member FightResult.deciding_layer].
static func deciding_layer_label(layer: int, loc: Loc = null) -> String:
	if loc != null:
		match layer:
			0:
				return loc.t("ui.trib.layer_body")
			1:
				return loc.t("ui.trib.layer_qi")
			2:
				return loc.t("ui.trib.layer_soul")
			3:
				return loc.t("ui.trib.layer_fatigue")
			-1:
				return loc.t("ui.trib.layer_none")
			_:
				return loc.t("ui.trib.layer_num", {"p0": layer})
	return str(DECIDING_LAYER_LABELS.get(layer, "Layer %d" % layer))


## Human-readable ending name.
static func ending_label(ending: String, loc: Loc = null) -> String:
	if loc != null:
		match ending:
			"knockout":
				return loc.t("ui.trib.ending_knockout")
			"draw":
				return loc.t("ui.trib.ending_draw")
			"flight":
				return loc.t("ui.trib.ending_flight")
			"time":
				return loc.t("ui.trib.ending_time")
			"error":
				return loc.t("ui.trib.ending_error")
	return str(ENDING_LABELS.get(ending, ending.capitalize()))


## Human-readable damage / resistance type name.
static func dtype_label(dtype: String, loc: Loc = null) -> String:
	if loc != null:
		match dtype:
			"phys":
				return loc.t("ui.trib.dtype_phys")
			"lightning":
				return loc.t("ui.trib.dtype_lightning")
			"fire":
				return loc.t("ui.trib.dtype_fire")
			"cold":
				return loc.t("ui.trib.dtype_cold")
			"poison":
				return loc.t("ui.trib.dtype_poison")
			"wind":
				return loc.t("ui.trib.dtype_wind")
			"water":
				return loc.t("ui.trib.dtype_water")
			"wood":
				return loc.t("ui.trib.dtype_wood")
			"earth":
				return loc.t("ui.trib.dtype_earth")
			"metal":
				return loc.t("ui.trib.dtype_metal")
			"soul":
				return loc.t("ui.trib.dtype_soul")
			"chaos":
				return loc.t("ui.trib.dtype_chaos")
			"force":
				return loc.t("ui.trib.dtype_force")
	return dtype


## Human-readable reward item kind name.
static func reward_kind_label(rkind: String, loc: Loc = null) -> String:
	if loc != null:
		match rkind:
			"material":
				return loc.t("ui.trib.reward_kind_material")
			"treasure":
				return loc.t("ui.trib.reward_kind_treasure")
			"pill":
				return loc.t("ui.trib.reward_kind_pill")
			"talisman":
				return loc.t("ui.trib.reward_kind_talisman")
			"herb":
				return loc.t("ui.trib.reward_kind_herb")
			"artifact":
				return loc.t("ui.trib.reward_kind_artifact")
			"cong_phap":
				return loc.t("ui.trib.reward_kind_cong_phap")
	return rkind.capitalize()


## Formats one tempered-buff stat modifier dictionary ({stat, value}) for display.
static func format_mod_line(m: Dictionary, loc: Loc = null) -> String:
	var stat: String = str(m.get("stat", ""))
	var val: float = float(m.get("value", 0.0))
	var is_pct: bool = stat.ends_with("_pct")
	var num_s: String = ("%+d" % int(roundf(val))) if absf(val - roundf(val)) < 0.01 else ("%+.1f" % val)
	var suffix: String = "%" if is_pct else ""
	var label: String = ""
	if loc != null and stat != "":
		label = loc.resolve_optional_data("character_stat_labels", stat, "name")
	if label.is_empty():
		label = stat.trim_suffix("_pct").replace("_", " ").capitalize()
	return "%s%s %s" % [num_s, suffix, label]


func _site_tag_label(tg_low: String, raw_tg: String) -> String:
	match tg_low:
		"vein":
			return _t("ui.trib.site_tag.vein")
		"tribulation":
			return _t("ui.trib.site_tag.tribulation")
		"own_abode":
			return _t("ui.trib.site_tag.own_abode")
	return _humanize_id(raw_tg).capitalize()


func _build() -> void:
	_primary_focus = null
	_armed_retire_cancel_btn = null
	if view.is_empty():
		NonCombatVfxFx.cleanup_vfx_in(self)
		_storm_sky = null
		line(_t("ui.trib.no_heavenly_tribulation_data_to_show"))
		return
	_sync_storm_sky(view)
	var mode: String = _detect_mode(view)
	var g: VBoxContainer = Illustrated.ground(body, 5)
	if g.get_parent() is PanelContainer:
		(g.get_parent() as PanelContainer).add_theme_stylebox_override(
			"panel", Illustrated.recess(Color(0.05, 0.06, 0.11, 0.34), Illustrated.BRASS_DIM, 1, 6.0, 2)
		)
	if mode == MODE_ASCENSION:
		_build_ascension(view, g)
	elif mode == MODE_CONFIRM:
		_build_confirmation(view, g)
	else:
		_build_result(view, g)


static func _detect_mode(v: Dictionary) -> String:
	var explicit: String = str(v.get("mode", ""))
	if explicit == MODE_CONFIRM or explicit == MODE_RESULT or explicit == MODE_ASCENSION:
		return explicit
	if v.has("waves") and v.get("waves") is Array:
		return MODE_RESULT
	if bool(v.get("is_ascension", false)):
		return MODE_ASCENSION
	var sid: String = str(v.get("step_id", ""))
	if sid == TribulationRules.ASCENSION_STEP_ID:
		return MODE_ASCENSION
	if v.get("preview") is Dictionary and str((v.get("preview") as Dictionary).get("step_id", "")) == TribulationRules.ASCENSION_STEP_ID:
		return MODE_ASCENSION
	return MODE_CONFIRM


# --- Attempt Confirmation View (AC-TK-80, AC-TK-81) -------------------------------------------------------------


func _l10n_opt(domain: String, rec_id: String, field: String, fallback: String) -> String:
	var l: Loc = _loc()
	if l != null and rec_id != "":
		var hit: String = l.resolve_optional_data(domain, rec_id, field)
		if not hit.is_empty():
			return hit
	return fallback


static func _strip_ascii_prefix(raw: String) -> String:
	var s: String = raw.strip_edges()
	for pfx in ["[!] ", "[!]", "[i] ", "[i]"]:
		if s.begins_with(pfx):
			return s.substr(pfx.length()).strip_edges()
	return s


const _KNOWN_VI_DISPLAY_NAMES := {
	"ngu_hanh_tran": "Ngũ Hành Trận",
	"loi_phu": "Lôi Phù",
	"kim_giap_phu": "Kim Giáp Phù",
	"tam_tai_tran": "Tam Tài Trận",
	"bat_quai_tran": "Bát Quái Trận",
	"tu_tuong_tran": "Tứ Tượng Trận",
	"pha_canh_phu": "Phá Cảnh Phù",
	"kim_cuong_phu": "Kim Cương Phù",
	"huyen_thuan_phu": "Huyền Thuẫn Phù",
	"cuong_bao_phu": "Cuồng Bạo Phù",
	"than_hanh_phu": "Thần Hành Phù",
	"an_than_phu": "An Thần Phù",
	"suc_dia_phu": "Súc Địa Phù",
}


static func _humanize_id(raw: String) -> String:
	var s: String = raw.strip_edges()
	if s == "":
		return ""
	var norm_key: String = s.to_lower().replace("-", "_")
	if _KNOWN_VI_DISPLAY_NAMES.has(norm_key):
		return str(_KNOWN_VI_DISPLAY_NAMES[norm_key])
	if not s.contains("_") and not s.contains("-"):
		return s
	var parts: PackedStringArray = norm_key.split("_", false)
	var words: PackedStringArray = []
	for p in parts:
		if p != "":
			words.append(p.substr(0, 1).to_upper() + p.substr(1))
	return " ".join(words)


func _display_name_for(raw: Variant, domain: String = "") -> String:
	if raw is Dictionary:
		var d: Dictionary = raw as Dictionary
		var d_id: String = str(d.get("id", d.get("template", "")))
		var d_name: String = str(d.get("name", d.get("label", d.get("title", ""))))
		if domain != "" and d_id != "":
			var loc_hit: String = _l10n_opt(domain, d_id, "name", "")
			if loc_hit != "":
				return loc_hit
		if d_name != "":
			return _humanize_id(d_name)
		return _humanize_id(d_id)
	var s: String = str(raw).strip_edges()
	if s == "":
		return ""
	if domain != "":
		var hit: String = _l10n_opt(domain, s, "name", "")
		if hit != "":
			return hit
		var under: String = s.replace("-", "_")
		if under != s:
			hit = _l10n_opt(domain, under, "name", "")
			if hit != "":
				return hit
	return _humanize_id(s)


static func _resolve_realm_index(realm_raw: String, fallback_idx: int) -> int:
	var clean: String = realm_raw.strip_edges()
	if clean != "":
		var rid: String = UiSymbols.realm_id_from_text(clean)
		if rid != "":
			var found_i: int = UiSymbols.REALM_IDS.find(rid)
			if found_i >= 0:
				return found_i
		if clean.is_valid_int():
			return clampi(int(clean), 0, UiSymbols.REALM_IDS.size() - 1)
	return clampi(fallback_idx, 0, UiSymbols.REALM_IDS.size() - 1)


static func _infer_step_realms(v: Dictionary, prev: Dictionary) -> Vector2i:
	var setup: Dictionary = prev.get("setup", {}) if prev.get("setup") is Dictionary else {}
	var step_id: String = str(prev.get("step_id", v.get("step_id", ""))).to_lower()
	var from_raw: String = str(prev.get("from_realm", v.get("from_realm", "")))
	var to_raw: String = str(prev.get("to_realm", v.get("to_realm", "")))
	if (
		step_id == TribulationRules.ASCENSION_STEP_ID
		or step_id.contains("hoa_than_to_ascension")
		or to_raw.strip_edges().to_lower() == "ascension"
		or bool(prev.get("is_ascension", v.get("is_ascension", false)))
	):
		return Vector2i(4, 4)
	var fallback_from: int = int(setup.get("realm_index", prev.get("realm_index", v.get("realm_index", -1))))
	if fallback_from < 0:
		if step_id.contains("ket_dan_to_nguyen_anh") or step_id.contains("kim_dan_to_nguyen_anh"):
			fallback_from = 2
		elif step_id.contains("nguyen_anh_to_hoa_than"):
			fallback_from = 3
		else:
			var rlbl: String = Loc.en_realm(str(setup.get("realm_label", "")))
			var rid_lbl: String = UiSymbols.realm_id_from_text(rlbl)
			var idx_lbl: int = UiSymbols.REALM_IDS.find(rid_lbl) if rid_lbl != "" else -1
			fallback_from = idx_lbl if idx_lbl >= 0 else 3
	var from_idx: int = _resolve_realm_index(from_raw, fallback_from)
	var to_idx: int = _resolve_realm_index(to_raw, clampi(from_idx + 1, 0, UiSymbols.REALM_IDS.size() - 1))
	return Vector2i(from_idx, to_idx)


static func _art_icon_tex(art_id: String) -> Texture2D:
	var clean: String = art_id.strip_edges().to_lower()
	if clean != "":
		var slug: String = clean.replace("-", "_")
		var t: Texture2D = UiSymbols.tex("art:" + slug)
		if t != null:
			return t
	return UiSymbols.tex("sym_atk")


static func _talisman_icon_tex(tal_id: String) -> Texture2D:
	var clean: String = tal_id.strip_edges().to_lower()
	if clean != "":
		var slug: String = clean.replace("-", "_")
		var p1: String = "res://assets/icons/items/talisman_%s.png" % slug
		if ResourceLoader.exists(p1):
			var t1: Texture2D = load(p1) as Texture2D
			if t1 != null:
				return t1
		if slug.ends_with("_phu"):
			var p2: String = "res://assets/icons/items/talisman_%s.png" % slug.trim_suffix("_phu")
			if ResourceLoader.exists(p2):
				var t2: Texture2D = load(p2) as Texture2D
				if t2 != null:
					return t2
	return UiSymbols.tex("sym_talisman")


static func _boss_element_ids(b: Dictionary) -> Array[String]:
	var out: Array[String] = []
	var add_el := func(eid: String) -> void:
		if eid != "" and not out.has(eid) and out.size() < 2:
			out.append(eid)
	var raw_el: String = str(b.get("element", "")).strip_edges().to_lower()
	if raw_el != "" and RosewoodTheme.ELEMENT_HUES.has(raw_el):
		add_el.call(raw_el)
	var resist: Dictionary = b.get("resist", {}) if b.get("resist") is Dictionary else {}
	const DTYPE_TO_ELEM := {
		"lightning": "loi",
		"thunder": "loi",
		"loi": "loi",
		"fire": "hoa",
		"hoa": "hoa",
		"cold": "bang",
		"ice": "bang",
		"bang": "bang",
		"water": "thuy",
		"thuy": "thuy",
		"wood": "moc",
		"moc": "moc",
		"earth": "tho",
		"tho": "tho",
		"metal": "kim",
		"kim": "kim",
		"wind": "phong",
		"phong": "phong",
		"chaos": "hon_don",
		"hon_don": "hon_don",
		"dark": "am",
		"am": "am",
		"light": "quang",
		"quang": "quang",
	}
	for rk in resist.keys():
		var mapped: String = str(DTYPE_TO_ELEM.get(str(rk).strip_edges().to_lower(), ""))
		add_el.call(mapped)
	var bid: String = str(b.get("id", "")).to_lower()
	for pair in [
		["hoa", "hoa"], ["fire", "hoa"], ["flame", "hoa"],
		["bang", "bang"], ["han", "bang"], ["ice", "bang"], ["frost", "bang"],
		["kim", "kim"], ["iron", "kim"], ["metal", "kim"], ["canh", "kim"],
		["tho", "tho"], ["earth", "tho"], ["peak", "tho"], ["son", "tho"],
		["moc", "moc"], ["wood", "moc"],
		["thuy", "thuy"], ["water", "thuy"],
		["phong", "phong"], ["wind", "phong"],
		["am", "am"], ["tam_ma", "am"], ["shadow", "am"],
		["hon_don", "hon_don"], ["chaos", "hon_don"],
		["loi", "loi"], ["thunder", "loi"],
	]:
		if bid.contains(str(pair[0])):
			add_el.call(str(pair[1]))
	if out.is_empty():
		var mk: String = str(b.get("main_kind", "")).to_lower()
		if mk == "body":
			add_el.call("kim")
		elif mk == "soul":
			add_el.call("am")
		else:
			add_el.call("loi")
	return out


static func _add_corner_flourishes(host: PanelContainer, alpha: float = 0.72, sz: float = 18.0) -> void:
	var c_tex: Texture2D = UiSymbols.ornament_tex("corner_flourish_brass", true)
	if c_tex == null:
		return
	var corners := Control.new()
	corners.name = "HeroCornerFlourishes"
	corners.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for spec in [
		["CornerTL", 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, sz, sz, false, false],
		["CornerTR", 1.0, 0.0, 1.0, 0.0, -sz, 0.0, 0.0, sz, true, false],
		["CornerBL", 0.0, 1.0, 0.0, 1.0, 0.0, -sz, sz, 0.0, false, true],
		["CornerBR", 1.0, 1.0, 1.0, 1.0, -sz, -sz, 0.0, 0.0, true, true],
	]:
		var c := TextureRect.new()
		c.name = str(spec[0])
		c.texture = c_tex
		c.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		c.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		c.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		c.anchor_left = float(spec[1])
		c.anchor_top = float(spec[2])
		c.anchor_right = float(spec[3])
		c.anchor_bottom = float(spec[4])
		c.offset_left = float(spec[5])
		c.offset_top = float(spec[6])
		c.offset_right = float(spec[7])
		c.offset_bottom = float(spec[8])
		c.flip_h = bool(spec[9])
		c.flip_v = bool(spec[10])
		c.modulate = Color(1.0, 0.94, 0.80, alpha)
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		corners.add_child(c)
	host.add_child(corners)


static func _make_icon_chip(tex: Texture2D, text: String, chip_name: String = "") -> PanelContainer:
	var p := _UI.panel(null, _UI.sb(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 3, 6.0, 3.0), chip_name)
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r := _UI.hbox(p, 5)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex != null:
		var fr := _UI.panel(r, _UI.sb(Color("#1A110B"), Illustrated.BRASS_DIM, 1, 2, 1.0, 1.0))
		fr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic: TextureRect = _UI.tex_rect(fr, tex, Vector2(20, 20))
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.lbl(r, text, 14, Illustrated.INK)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.accessibility_name = text
	return p


func _icon_kv_row(
	parent: Control,
	icon_id: String,
	label_txt: String,
	value_txt: String,
	val_col: Variant = null,
	tip: Variant = null,
	extra_ctl: Control = null
) -> HBoxContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override(&"separation", 6)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lbl_group := _UI.hbox(r, 5)
	lbl_group.custom_minimum_size = Vector2(168, 0)
	lbl_group.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lbl_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_id != "":
		var ic_tex: Texture2D = UiSymbols.tex(icon_id)
		if ic_tex != null:
			var ic: TextureRect = _UI.tex_rect(lbl_group, ic_tex, Vector2(18, 18))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.wlbl(lbl_group, label_txt, 0, null, &"", "", true)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if extra_ctl != null:
		var val_box := _UI.hbox(r, 8, "", true)
		val_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		val_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var v_lbl := _UI.lbl(val_box, value_txt, 0, val_col)
		v_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		v_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		extra_ctl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		val_box.add_child(extra_ctl)
	else:
		var v_lbl := _UI.wlbl(r, value_txt, 0, val_col, &"", "", true)
		v_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		v_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tip != null:
		_UI.ctl(
			r,
			{
				"tip": tip,
				"mf": Control.MOUSE_FILTER_STOP,
				"fm": Control.FOCUS_ALL,
				"a11y": "%s %s" % [label_txt, value_txt],
			}
		)
	else:
		r.accessibility_name = "%s %s" % [label_txt, value_txt]
	parent.add_child(r)
	return r


func _icon_flow_row(parent: Control, icon_id: String, label_txt: String) -> HFlowContainer:
	var r := HBoxContainer.new()
	r.add_theme_constant_override(&"separation", 6)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lbl_group := _UI.hbox(r, 5)
	lbl_group.custom_minimum_size = Vector2(168, 0)
	lbl_group.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	lbl_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon_id != "":
		var ic_tex: Texture2D = UiSymbols.tex(icon_id)
		if ic_tex != null:
			var ic: TextureRect = _UI.tex_rect(lbl_group, ic_tex, Vector2(18, 18))
			ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := _UI.wlbl(lbl_group, label_txt, 0, null, &"", "", true)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var flow := _UI.hflow(r, 5, 4)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(r)
	return flow


static func _make_element_badge(elem_id: String, px: float = 18.0, loc_override: Loc = null) -> PanelContainer:
	var meta: Dictionary = RosewoodTheme.element_meta(elem_id, false, loc_override)
	var col: Color = meta.color as Color
	var badge := _UI.panel(null, _UI.sb(RosewoodTheme.ELEMENT_CHIP_BG, col, 2, 3, 2.0, 2.0), "BossElem_" + elem_id)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ic_tex: Texture2D = RosewoodTheme.element_icon_texture(elem_id)
	var ic: TextureRect = _UI.tex_rect(badge, ic_tex, Vector2(px, px))
	ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.mouse_filter = Control.MOUSE_FILTER_STOP
	badge.accessibility_name = str(meta.get("a11y_label", str(meta.label)))
	TooltipLayer.set_tip(badge, str(meta.get("a11y_label", str(meta.label))))
	return badge


static func _make_offence_share_bar(shares: Dictionary) -> HBoxContainer:
	var bar_row := _UI.hbox(null, 2, "OffenceShareBar", true)
	bar_row.custom_minimum_size = Vector2(0.0, 6.0)
	bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var body_s: float = maxf(0.0, float(shares.get("body", 0.0)))
	var qi_s: float = maxf(0.0, float(shares.get("qi", 0.0)))
	var soul_s: float = maxf(0.0, float(shares.get("soul", 0.0)))
	var total: float = body_s + qi_s + soul_s
	if total <= 0.001:
		return bar_row
	for seg in [
		[body_s, Color("#B04A2A")],
		[qi_s, Color("#2B6E8C")],
		[soul_s, Color("#6D4298")],
	]:
		var w: float = float(seg[0])
		if w <= 0.001:
			continue
		var cr := ColorRect.new()
		cr.color = seg[1] as Color
		cr.custom_minimum_size = Vector2(0.0, 6.0)
		cr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cr.size_flags_stretch_ratio = w / total
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_row.add_child(cr)
	return bar_row


static func _attach_hero_storm_backdrop(hero: PanelContainer) -> void:
	const STORM_BANNER_PATH := "res://assets/art/ui_banners/tribulation_storm.png"
	if not ResourceLoader.exists(STORM_BANNER_PATH):
		return
	var tex: Texture2D = Illustrated.tex(STORM_BANNER_PATH)
	if tex == null:
		tex = load(STORM_BANNER_PATH) as Texture2D
	if tex == null:
		return
	var host := Control.new()
	host.name = "HeroStormBackdrop"
	host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.clip_contents = true
	var bg_rect := TextureRect.new()
	bg_rect.name = "HeroStormTexture"
	bg_rect.texture = tex
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(bg_rect)
	var scrim := ColorRect.new()
	scrim.name = "HeroStormScrim"
	scrim.color = Color(0.06, 0.04, 0.09, 0.62)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(scrim)
	hero.add_child(host)


static func _roman_numeral(n: int) -> String:
	const ROMANS := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"]
	if n >= 1 and n <= ROMANS.size():
		return ROMANS[n - 1]
	return str(n)


func _build_wave_seal_tracker(wave_count: int) -> HBoxContainer:
	var row := _UI.hbox(null, 6, "WaveSealTracker")
	row.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	row.mouse_filter = Control.MOUSE_FILTER_STOP
	var total: int = clampi(wave_count, 1, 9)
	for i in range(1, total + 1):
		if i > 1:
			var sep := _UI.lbl(row, "·", 14, Color("#E6C068"))
			sep.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var seal_sb := _UI.sb(
			Color("#2B1610"), Color("#E6C068"), 2, 13, 6.0, 2.0, 3, Color(0.90, 0.72, 0.28, 0.36)
		)
		var seal := _UI.panel(row, seal_sb, "WaveSeal_%d" % i)
		seal.custom_minimum_size = Vector2(28, 26)
		seal.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		seal.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var num_lbl := _UI.lbl(seal, _roman_numeral(i), 13, Color("#FFF4D6"))
		num_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num_lbl.add_theme_color_override(&"font_outline_color", Color("#140B06"))
		num_lbl.add_theme_constant_override(&"outline_size", 2)
		num_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	TooltipLayer.set_tip(
		row,
		{
			"title": _t("ui.trib.wave_count"),
			"fact": "%d" % total,
			"summary": _t("ui.trib.distinct_bosses_drawn_weighted_without_repla"),
		}
	)
	return row


static func _style_ceremonial_confirm_btn(btn: Button, thunder_tex: Texture2D) -> void:
	btn.custom_minimum_size = Vector2(216, 42)
	var norm := _UI.sb(Color("#841619"), Color("#ECC66D"), 2, 4, 18.0, 7.0, 3, Color(0.08, 0.02, 0.02, 0.50))
	var hov := _UI.sb_dup(norm, Color("#9F1E22"), Color("#F8DE94"))
	var prs := _UI.sb_dup(norm, Color("#681013"), Illustrated.BRASS)
	var dis := _UI.sb_dup(norm, Color("#3B251F"), Illustrated.SEPIA)
	_UI.apply_btn_styles(
		btn,
		norm,
		hov,
		prs,
		dis,
		true,
		{"all": Color("#FFF4D6"), "d": Color("#B8A890")},
		15
	)
	for ic_key in [&"icon_normal_color", &"icon_hover_color", &"icon_focus_color", &"icon_pressed_color"]:
		btn.add_theme_color_override(ic_key, Color.WHITE)
	const SEAL_PATH := "res://assets/ui/ornaments/seal_vermilion.png"
	var icon_tex: Texture2D = null
	if ResourceLoader.exists(SEAL_PATH):
		icon_tex = Illustrated.tex(SEAL_PATH)
		if icon_tex == null:
			icon_tex = load(SEAL_PATH) as Texture2D
	if icon_tex == null:
		icon_tex = thunder_tex
	if icon_tex != null:
		btn.icon = icon_tex
		btn.expand_icon = false
		btn.add_theme_constant_override(&"icon_max_width", 22)
		btn.add_theme_constant_override(&"h_separation", 8)


static func _reward_kind_icon(rkind: String) -> String:
	match rkind:
		"pill":
			return "sym_pill"
		"talisman":
			return "sym_talisman"
		"herb":
			return "sym_herb"
		"artifact":
			return "sym_artifact"
		"cong_phap":
			return "sym_scroll"
		"treasure":
			return "sym_rarity_star"
		"material":
			return "sym_forge"
	return "sym_reward"


func _build_confirmation(v: Dictionary, g: VBoxContainer) -> void:
	var prev: Dictionary = v.get("preview", v) if v.get("preview") is Dictionary else v
	var step_id: String = str(prev.get("step_id", v.get("step_id", "")))
	var wave_count: int = int(prev.get("wave_count", v.get("wave_count", 3)))
	var from_realm: String = str(prev.get("from_realm", ""))
	var to_realm: String = str(prev.get("to_realm", ""))
	var realm_pair: Vector2i = _infer_step_realms(v, prev)
	var from_realm_idx: int = realm_pair.x
	var to_realm_idx: int = realm_pair.y
	var step_name: String = _l10n_opt("tribulation_rules", step_id, "name", str(prev.get("step_name", "")))
	var step_lore: String = _l10n_opt("tribulation_rules", step_id, "lore", str(prev.get("step_lore", "")))
	var has_escape: bool = bool(prev.get("has_escape_art", false))
	var escape_warn: String = ""
	if has_escape:
		escape_warn = _t("ui.char.escape_arts_cannot_flee_a_heavenly_tribulati")
		if escape_warn == "ui.char.escape_arts_cannot_flee_a_heavenly_tribulati":
			escape_warn = str(prev.get("escape_warning", escape_warn))
		escape_warn = _strip_ascii_prefix(escape_warn)

	# Dramatic Realm-Transition Hero Crest Banner in sticky header
	var confirm_title_txt: String = (
		_t("ui.trib.step_header_waves", {"p0": step_name, "p1": wave_count})
		if step_name != ""
		else _t("ui.trib.heavenly_tribulation_thien_kiep_waves", {"p0": wave_count}).replace(" (Thiên Kiếp)", "")
	)
	var from_lbl: String = (
		_l10n_opt("cultivation_realms", from_realm, "name", from_realm.replace("_", " ").capitalize())
		if from_realm != ""
		else ""
	)
	var to_lbl: String = (
		_l10n_opt("cultivation_realms", to_realm, "name", to_realm.replace("_", " ").capitalize())
		if to_realm != ""
		else ""
	)
	var hero_sb := _UI.sb(Color("#1D110E"), Illustrated.BRASS, 2, 4, 14.0, 5.0, 3, Color(0.04, 0.02, 0.01, 0.48))
	var hero := _UI.panel(header, hero_sb, "TribulationHeroBanner", true)
	hero.clip_contents = true
	_attach_hero_storm_backdrop(hero)
	var hero_row := _UI.hbox(hero, 14, "HeroBannerRow", true)
	var from_crest: Control = Illustrated.realm_crest(from_realm_idx, 48.0, true)
	from_crest.name = "FromRealmCrest"
	if from_lbl != "":
		from_crest.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(from_crest, from_lbl)
	hero_row.add_child(from_crest)
	var center_col := _UI.vbox(hero_row, 2, "HeroCenterCol", true)
	center_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title_row := _UI.hbox(center_col, 8, "HeroTitleRow", true)
	var thunder_tex: Texture2D = UiSymbols.tex("sym_tribulation")
	if thunder_tex != null:
		var t_ic: TextureRect = _UI.tex_rect(title_row, thunder_tex, Vector2(24, 24))
		t_ic.name = "HeroThunderSeal"
		t_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		t_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_lbl := _UI.wlbl(
		title_row,
		confirm_title_txt,
		0,
		Color("#F5E6C4"),
		&"HeadingLabel",
		"ConfirmTitle",
		true
	)
	title_lbl.add_theme_color_override(&"font_outline_color", Color("#140B06"))
	title_lbl.add_theme_constant_override(&"outline_size", 2)
	title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var sub_base: String = _t("ui.trib.foreseen_no_healing_between_waves_boss_draw")
	var sub_spec: String = (
		"{gold:%s} {sym:sym_breakthrough} {gold:%s}  ·  {sym:sym_warning} %s" % [from_lbl, to_lbl, sub_base]
		if (from_lbl != "" and to_lbl != "")
		else "{sym:sym_warning} %s" % sub_base
	)
	_UI.sym_rtxt(center_col, sub_spec, 14, false, true, "ConfirmSubtitle", true)
	if step_lore != "":
		_UI.wlbl(center_col, step_lore, 13, Color(Illustrated.BONE, 0.88), &"", "StepLoreLabel", true)
	center_col.add_child(_build_wave_seal_tracker(wave_count))
	var to_halo := _UI.panel(
		hero_row,
		_UI.sb(Color(0.24, 0.16, 0.08, 0.88), Color("#E6C068"), 2, 32, 3.0, 3.0, 4, Color(0.88, 0.68, 0.25, 0.38)),
		"ToRealmHalo"
	)
	to_halo.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var to_crest: Control = Illustrated.realm_crest(to_realm_idx, 56.0, true)
	to_crest.name = "ToRealmCrest"
	if to_lbl != "":
		to_halo.mouse_filter = Control.MOUSE_FILTER_STOP
		TooltipLayer.set_tip(to_halo, to_lbl)
	else:
		to_halo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	to_halo.add_child(to_crest)
	_add_corner_flourishes(hero, 0.72, 18.0)

	# High-stakes warning banner (compact vertical padding so Boss Pool cards reveal names & portraits at 1600×900)
	var warn_box := _UI.panel(
		g, _UI.sb(Illustrated.CINNABAR, Illustrated.BRASS, 2, 3, 10.0, 4.0), "TribulationWarningBanner", true
	)
	var wcol := _UI.vbox(warn_box, 2)
	var warn_head_row := _UI.hbox(wcol, 8, "WarningHeadRow", true)
	var warn_ic_tex: Texture2D = UiSymbols.tex("status_warn")
	if warn_ic_tex != null:
		var w_ic: TextureRect = _UI.tex_rect(warn_head_row, warn_ic_tex, Vector2(18, 18))
		w_ic.name = "WarningStatusIcon"
		w_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		w_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var warn_title_txt: String = _strip_ascii_prefix(_t("ui.trib.high_stakes_warning_heavenly_tribulation"))
	var warn_title_lbl := _UI.wlbl(warn_head_row, warn_title_txt, 0, Illustrated.BONE, &"TitleLabel", "", true)
	warn_title_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if thunder_tex != null:
		var wt_ic: TextureRect = _UI.tex_rect(warn_head_row, thunder_tex, Vector2(18, 18))
		wt_ic.name = "WarningTribulationIcon"
		wt_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wt_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(
		wcol,
		_t("ui.trib.if_your_breakthrough_roll_succeeds_you_immed", {"p0": wave_count, "p1": wave_count}),
		13,
		Illustrated.BONE
	)
	TooltipLayer.set_tip(
		warn_box,
		{
			"title": _t("ui.trib.heavenly_tribulation_rules"),
			"fact": _t("ui.trib.waves_foreseen_death_on_failure", {"p0": wave_count}),
			"summary": _t("ui.trib.only_a_knockout_win_clears_a_wave_draw_time")
		}
	)

	# Escape-art warning (AC-TK-81, painted 18x18 status_warn, zero raw ASCII "[!]", compact vertical padding)
	if has_escape:
		var esc_box := _UI.panel(
			g, _UI.sb(Color("#4A1416"), Color("#E6A94C"), 2, 3, 10.0, 4.0), "EscapeArtWarning", true
		)
		var esc_row := _UI.hbox(esc_box, 8, "EscapeArtWarningRow", true)
		if warn_ic_tex != null:
			var e_ic: TextureRect = _UI.tex_rect(esc_row, warn_ic_tex, Vector2(18, 18))
			e_ic.name = "EscapeArtWarningIcon"
			e_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			e_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var esc_lbl := _UI.wlbl(esc_row, escape_warn, 14, Color("#FFD98A"), &"", "EscapeArtWarningLabel", true)
		esc_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_UI.ctl(
			esc_box,
			{
				"fm": Control.FOCUS_ALL,
				"a11y": esc_lbl.text,
				"tip":
				{
					"title": _t("ui.trib.slotted_escape_art_warning"),
					"fact": _t("ui.trib.wasted_slot_in_tribulation"),
					"summary": _t("ui.trib.a_successful_flight_fails_the_heavenly_tribu")
				}
			}
		)

	# Pre-flight `no_heal` Loadout Warnings & Omen Checklist (Codex GP01)
	_build_preflight_warnings_and_omens(v, prev, g)

	# Odds + Setup side by side
	var top_grid: GridContainer = Illustrated.grid(g, 1 if compact else 2, 8)
	_build_odds_inset(v, prev, wave_count, top_grid)
	_build_setup_inset(Dictionary(prev.get("setup", {})), top_grid, from_realm_idx)

	# Full Boss Pool (AC-TK-80: full profile & draw weight, NEVER any pre-rolled draw)
	var baseline_ref: Dictionary = (
		prev.get("baseline_ref", {}) if prev.get("baseline_ref") is Dictionary else {}
	)
	_build_boss_pool_inset(Array(prev.get("pool", [])), wave_count, g, baseline_ref)

	# Optional embedded Lv 110 Ascension & Retirement Ritual summary if supplied alongside confirm view
	var embedded_asc: Dictionary = Dictionary(v.get("ascension_preview", {}))
	if not embedded_asc.is_empty():
		_build_ascension_ritual_panel(embedded_asc, g, false)

	# Action bar: Back Out & Prepare Combat on left; bold crimson-gold Confirm Attempt CTA on right!
	var back_btn := _UI.btn(
		bar,
		_t("ui.trib.back_out"),
		func(): confirm_cancelled.emit(),
		"BackOut",
		&"",
		Vector2.ZERO,
		_t("ui.trib.cancel_without_attempting_the_breakthrough")
	)
	back_btn.accessibility_name = _t("ui.trib.back_out_of_attempt_confirmation")
	var prep_btn: Button = bar_open(_t("ui.trib.prepare_combat"), "character", "", "combat")
	prep_btn.name = "PrepareCombat"
	TooltipLayer.set_tip(prep_btn, _t("ui.trib.adjust_your_formation_arts_and_equipment_bef"))
	var bar_spacer := Control.new()
	bar_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(bar_spacer)
	var confirm_bare: bool = bool(v.get("confirm_bare", false))
	var use_talisman: bool = _use_talisman if _use_talisman_synced else bool(v.get("use_talisman", true))
	var bt_q_confirm: Dictionary = _resolve_breakthrough_quote(v, prev)
	var burn_avail_confirm: bool = (
		not bt_q_confirm.is_empty() and bool(bt_q_confirm.get("burn_life_available", false))
	)
	var burn_life: bool = (
		(_burn_life if _burn_life_synced else bool(v.get("burn_life", false)))
		if (burn_avail_confirm or bt_q_confirm.is_empty())
		else false
	)
	var confirm_btn: Button = action_button(
		_t("ui.trib.confirm_attempt"), "breakthrough", [confirm_bare, use_talisman, burn_life], bar
	)
	confirm_btn.name = "ConfirmAttempt"
	if _armed_retire and not locked:
		confirm_btn.theme_type_variation = &""
		confirm_btn.disabled = true
		_UI.style_wood_btn(confirm_btn, false)
	else:
		confirm_btn.theme_type_variation = &"CommitButton"
		_style_ceremonial_confirm_btn(confirm_btn, thunder_tex)
	_UI.ctl(
		confirm_btn,
		{
			"a11y": _t("ui.trib.confirm_heavenly_tribulation_breakthrough_at", {"p0": wave_count}),
			"tip":
			{
				"title": _t("ui.trib.confirm_attempt"),
				"fact": _t("ui.trib.commits_your_current_setup"),
				"summary": _t("ui.trib.rolls_the_breakthrough_and_on_success_runs_a", {"p0": wave_count})
			}
		}
	)
	if not _armed_retire or _primary_focus == null:
		_primary_focus = confirm_btn


static func _style_peaceful_retirement_btn(btn: Button, min_size: Vector2 = Vector2(210, 42)) -> void:
	btn.custom_minimum_size = min_size
	var norm := _UI.sb(Color("#1B3127"), Color("#9EC4A6"), 2, 4, 16.0, 7.0, 2, Color(0.03, 0.07, 0.05, 0.42))
	var hov := _UI.sb_dup(norm, Color("#244234"), Color("#CBE5CE"))
	var prs := _UI.sb_dup(norm, Color("#13231C"), Color("#9EC4A6"))
	var dis := _UI.sb_dup(norm, Color("#232B27"), Illustrated.SEPIA)
	_UI.apply_btn_styles(
		btn,
		norm,
		hov,
		prs,
		dis,
		true,
		{"all": Color("#EBF5EC"), "d": Color("#9FB0A4")},
		14
	)
	var seal_tex: Texture2D = UiSymbols.ornament_texture("seal_jade")
	if seal_tex != null:
		btn.icon = seal_tex
		btn.expand_icon = false
		btn.add_theme_constant_override(&"icon_max_width", 20)
		btn.add_theme_constant_override(&"h_separation", 7)


func _suppressed_category_label(cat: String) -> String:
	match cat.strip_edges().to_lower():
		"art_heal":
			return _t("ui.trib.no_heal.cat_art_heal")
		"health_regen", "regen", "hp_regen":
			return _t("ui.trib.no_heal.cat_regen")
		"life_leech", "leech", "lifesteal":
			return _t("ui.trib.no_heal.cat_leech")
		"pill_heal", "pill", "heal_pill":
			return _t("ui.trib.no_heal.cat_pill")
		"healing_bonus":
			return _t("ui.trib.no_heal.cat_healing_bonus")
		"effect_heal", "effect":
			return _t("ui.trib.no_heal.cat_effect")
		_:
			return cat.replace("_", " ").capitalize()


func _suppressed_category_detail(cat: String, raw_det: String) -> String:
	match cat.strip_edges().to_lower():
		"art_heal":
			return _t("ui.trib.no_heal.det_art_heal")
		"health_regen", "regen", "hp_regen":
			return _t("ui.trib.no_heal.det_regen")
		"life_leech", "leech", "lifesteal":
			return _t("ui.trib.no_heal.det_leech")
		"pill_heal", "pill", "heal_pill":
			return _t("ui.trib.no_heal.det_pill")
		"healing_bonus":
			return _t("ui.trib.no_heal.det_healing_bonus")
		"effect_heal", "effect":
			return _t("ui.trib.no_heal.det_effect")
		_:
			return raw_det


func _wave_domain_label(domain: String, wave_num: int = 0, raw_fallback: String = "") -> String:
	var dom_lbl: String = ""
	match domain.strip_edges().to_lower():
		"body", "phys", "physical":
			dom_lbl = _t("ui.trib.domain_body")
		"qi", "elemental":
			dom_lbl = _t("ui.trib.domain_qi")
		"soul", "heart_demon":
			dom_lbl = _t("ui.trib.domain_soul")
		"realm_barrier", "ascension":
			dom_lbl = _t("ui.trib.domain_realm_barrier")
		"lightning", "thunder", "loi":
			dom_lbl = _t("ui.trib.domain_lightning")
		_:
			dom_lbl = raw_fallback if raw_fallback != "" else domain.replace("_", " ").capitalize()
	if wave_num > 0:
		return _t("ui.trib.wave_domain_numbered", {"w": wave_num, "domain": dom_lbl})
	return dom_lbl


func _dao_tam_band_label(band: String) -> String:
	match band.strip_edges().to_lower():
		"steady":
			return _t("ui.trib.dao_tam_band_steady")
		"caution":
			return _t("ui.trib.dao_tam_band_caution")
		"fragile":
			return _t("ui.trib.dao_tam_band_fragile")
		_:
			return _t("ui.trib.dao_tam_band_generic", {"p0": band.capitalize()})


func _dao_tam_summary_text(dt_d: Dictionary) -> String:
	var band: String = str(dt_d.get("band", "steady")).strip_edges().to_lower()
	var has_nums: bool = dt_d.has("dao_tam") or dt_d.has("dao_tam_target") or dt_d.has("tam_ma")
	if has_nums:
		var dt_val: float = float(dt_d.get("dao_tam", 0.0))
		var tm_val: float = float(dt_d.get("tam_ma", 0.0))
		var dt_tgt: float = float(dt_d.get("dao_tam_target", 70.0))
		var dt_dng: float = float(dt_d.get("dao_tam_danger", 45.0))
		var tm_warn: float = float(dt_d.get("tam_ma_warn", 25.0))
		var p := {
			"dt": "%.0f" % dt_val,
			"target": "%.0f" % dt_tgt,
			"danger": "%.0f" % dt_dng,
			"tm": "%.0f" % tm_val,
			"warn": "%.0f" % tm_warn,
		}
		match band:
			"fragile":
				return _t("ui.trib.dao_tam_summary_fragile", p)
			"caution":
				return _t("ui.trib.dao_tam_summary_caution", p)
			_:
				return _t("ui.trib.dao_tam_summary_steady", p)
	match band:
		"fragile":
			return _t("ui.trib.dao_tam_summary_fragile_short")
		"caution":
			return _t("ui.trib.dao_tam_summary_caution_short")
		_:
			return _t("ui.trib.dao_tam_summary_steady_short")


func _build_preflight_warnings_and_omens(v: Dictionary, prev: Dictionary, parent: Control) -> void:
	var warnings: Dictionary = {}
	if v.get("loadout_warnings") is Dictionary and not (v.get("loadout_warnings") as Dictionary).is_empty():
		warnings = v.get("loadout_warnings") as Dictionary
	elif prev.get("loadout_warnings") is Dictionary and not (prev.get("loadout_warnings") as Dictionary).is_empty():
		warnings = prev.get("loadout_warnings") as Dictionary
	elif v.has("suppressed_heal_sources") or v.has("hp_carry_note") or v.has("qi_recovery_note"):
		warnings = v
	elif prev.has("suppressed_heal_sources") or prev.has("hp_carry_note") or prev.has("qi_recovery_note"):
		warnings = prev
	var omen: Dictionary = {}
	if v.get("omen_checklist") is Dictionary and not (v.get("omen_checklist") as Dictionary).is_empty():
		omen = v.get("omen_checklist") as Dictionary
	elif prev.get("omen_checklist") is Dictionary and not (prev.get("omen_checklist") as Dictionary).is_empty():
		omen = prev.get("omen_checklist") as Dictionary
	elif warnings.get("omen_checklist") is Dictionary:
		omen = warnings.get("omen_checklist") as Dictionary
	if warnings.is_empty() and omen.is_empty():
		return

	var grid: GridContainer = Illustrated.grid(parent, 1 if compact else 2, 8)
	grid.name = "PreflightWarningsAndOmensGrid"

	var suppressed: Array = Array(warnings.get("suppressed_heal_sources", []))
	var no_heal_active: bool = bool(
		warnings.get("no_heal_active", warnings.get("tribulation_enabled", omen.get("tribulation_enabled", true)))
	)
	var hp_note: Dictionary = Dictionary(warnings.get("hp_carry_note", {}))
	var qi_note: Dictionary = Dictionary(warnings.get("qi_recovery_note", {}))
	var disabled_preflight_txt: String = _t("ui.trib.disabled_preflight_note")
	var hp_txt: String = (
		_t("ui.trib.hp_carry_clarification")
		if no_heal_active
		else disabled_preflight_txt
	)
	var rp: int = int(qi_note.get("rest_pulses", warnings.get("rest_pulses", omen.get("rest_pulses", 0))))
	var base_rp: int = int(qi_note.get("base_rest_pulses", rp))
	var bonus_rp: int = int(qi_note.get("bonus_rest_pulses", 0))
	var qi_txt: String = disabled_preflight_txt
	if no_heal_active:
		if bonus_rp > 0:
			qi_txt = _t("ui.trib.qi_recovery_clarification_sanctuary", {"p0": rp, "p1": base_rp, "p2": bonus_rp})
		else:
			qi_txt = _t("ui.trib.qi_recovery_clarification", {"p0": rp})

	# Left card: `no_heal` Pre-Flight Loadout Warning + HP Carry / Qi Recovery Clarification
	if not warnings.is_empty():
		var w_box: VBoxContainer = section_in(
			grid,
			"no_heal_loadout",
			_t("ui.trib.no_heal_panel_title"),
			true,
			"status_warn" if (no_heal_active and not suppressed.is_empty()) else "sym_check_ok"
		)
		w_box.name = "NoHealLoadoutWarningPanel"
		w_box.add_theme_constant_override(&"separation", 4)
		if not suppressed.is_empty():
			var alert_p := _UI.panel_vbox(
				w_box,
				Illustrated.box(Color("#F3DFD6"), Illustrated.CINNABAR, 1, 5.0, 2),
				3,
				"SuppressedHealSourcesBox"
			)
			_UI.wlbl(
				alert_p,
				_t("ui.trib.no_heal_suppressed_count", {"p0": suppressed.size()}),
				13,
				Illustrated.CINNABAR,
				&"HeadingLabel",
				"SuppressedHealCountLabel",
				true
			)
			for si in suppressed.size():
				if not (suppressed[si] is Dictionary):
					continue
				var src: Dictionary = suppressed[si] as Dictionary
				var srow := _UI.hbox(alert_p, 6, "SuppressedHealSource_%d" % si)
				var raw_cat: String = str(src.get("category", src.get("kind", "")))
				var s_lbl: String = str(src.get("label", src.get("id", "")))
				var s_cat: String = _suppressed_category_label(raw_cat)
				var s_det: String = _suppressed_category_detail(raw_cat, str(src.get("detail", "")))
				_UI.icon_pill(
					srow,
					"status_warn",
					s_cat,
					Color("#4A1416"),
					Color("#E6A94C"),
					Color("#FFF4D6"),
					11,
					13
				)
				var txt_lbl := _UI.wlbl(srow, s_lbl, 13, Illustrated.INK, &"RowLabel", "", true)
				txt_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				if s_det != "":
					srow.mouse_filter = Control.MOUSE_FILTER_STOP
					TooltipLayer.set_tip(srow, {"title": s_lbl, "fact": s_cat, "summary": s_det})
		else:
			_UI.wlbl(
				w_box,
				_t("ui.trib.no_heal_clean"),
				13,
				RosewoodTheme.semantic_good_paper(),
				&"RowLabel",
				"NoHealCleanLabel",
				true
			)

		# Explicit HP carry vs Qi recovery clarification
		var clar_box := _UI.panel_vbox(
			w_box,
			Illustrated.recess(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 5.0, 2),
			3,
			"HpCarryQiClarificationBox"
		)
		_UI.sym_rtxt(clar_box, "{sym:sym_hp} %s" % hp_txt, 12 if compact else 13, true, true, "HpCarryNoteLabel", true)
		var qi_r: RichTextLabel = _UI.sym_rtxt(
			clar_box, "{sym:sym_qi} {good:%s}" % qi_txt.replace("{", "").replace("}", ""), 12 if compact else 13, true, true, "QiRecoveryNoteLabel", true
		)
		qi_r.add_theme_color_override(&"default_color", RosewoodTheme.semantic_good_paper())

	# Right card: Omen Checklist (Boss Secrecy Preserved)
	if not omen.is_empty():
		var o_box: VBoxContainer = section_in(
			grid,
			"omen_checklist",
			_t("ui.trib.omen_checklist_title"),
			true,
			"sym_tribulation"
		)
		o_box.name = "OmenChecklistPanel"
		o_box.add_theme_constant_override(&"separation", 4)
		var dt_d: Dictionary = Dictionary(omen.get("dao_tam_readiness", {}))
		var dt_summary_loc: String = ""
		if not dt_d.is_empty():
			var band: String = str(dt_d.get("band", "steady")).strip_edges().to_lower()
			var band_col: Color = (
				RosewoodTheme.semantic_good_paper()
				if band == "steady"
				else (Color("#8B5A1E") if band == "caution" else Illustrated.CINNABAR)
			)
			dt_summary_loc = _dao_tam_summary_text(dt_d)
			var dt_row := _UI.hbox(o_box, 6, "DaoTamReadinessRow")
			_UI.icon_pill(
				dt_row,
				"tp_dao_tam",
				_dao_tam_band_label(band),
				Illustrated.PAPER_TILE,
				band_col,
				band_col,
				12,
				14,
				"DaoTamBandPill"
			)
			_UI.wlbl(dt_row, dt_summary_loc, 12, band_col, &"", "DaoTamSummaryLabel", true)
		var domains: Array = Array(omen.get("wave_domains", []))
		var localized_domains: PackedStringArray = PackedStringArray()
		if not domains.is_empty():
			var dom_flow := _UI.hflow(o_box, 5, 3, "OmenWaveDomains")
			for raw_wd in domains:
				if raw_wd is Dictionary:
					var wd: Dictionary = raw_wd as Dictionary
					var d_code: String = str(wd.get("domain", ""))
					var d_wave: int = int(wd.get("wave", 0))
					var d_lbl: String = _wave_domain_label(d_code, d_wave, str(wd.get("label", d_code)))
					if d_lbl != "":
						localized_domains.append(d_lbl)
						_UI.icon_pill(
							dom_flow, "sym_tribulation", d_lbl, Color("#24150E"), Illustrated.BRASS, Illustrated.BONE, 11, 13
						)
		var omen_waves: int = int(omen.get("wave_count", warnings.get("wave_count", prev.get("wave_count", 3))))
		var omen_has_esc: bool = bool(omen.get("has_escape_art", warnings.get("has_escape_art", false)))
		for raw_chk in Array(omen.get("checks", [])):
			if not (raw_chk is Dictionary):
				continue
			var chk: Dictionary = raw_chk as Dictionary
			var cid: String = str(chk.get("id", ""))
			var cst: String = str(chk.get("status", "info"))
			var clbl: String = str(chk.get("label", cid))
			var cdet: String = str(chk.get("detail", ""))
			match cid:
				"no_heal_loadout", "no_heal":
					clbl = _t("ui.trib.omen.check_no_heal_label")
					if not no_heal_active:
						cdet = disabled_preflight_txt
					elif not suppressed.is_empty():
						cdet = _t("ui.trib.omen.check_no_heal_warn", {"p0": suppressed.size()})
					else:
						cdet = _t("ui.trib.no_heal_clean")
				"hp_carry_and_qi_rest":
					clbl = _t("ui.trib.omen.check_hp_qi_label")
					cdet = ("%s %s" % [hp_txt, qi_txt]) if no_heal_active else disabled_preflight_txt
				"dao_tam_vs_tam_ma", "dao_tam":
					clbl = _t("ui.trib.omen.check_dao_tam_label")
					if dt_summary_loc != "":
						cdet = dt_summary_loc
				"escape_art":
					clbl = _t("ui.trib.omen.check_escape_label")
					if not no_heal_active:
						cdet = disabled_preflight_txt
					elif omen_has_esc:
						cdet = _strip_ascii_prefix(_t("ui.char.escape_arts_cannot_flee_a_heavenly_tribulati"))
					else:
						cdet = _t("ui.trib.omen.check_escape_ok")
				"wave_domains":
					clbl = _t("ui.trib.omen.check_domains_label", {"p0": omen_waves})
					if not no_heal_active:
						cdet = disabled_preflight_txt
					else:
						var dom_str: String = (
							", ".join(localized_domains)
							if not localized_domains.is_empty()
							else "%s, %s, %s" % [
								_wave_domain_label("body"),
								_wave_domain_label("qi"),
								_wave_domain_label("soul"),
							]
						)
						cdet = _t("ui.trib.omen.check_domains_detail", {"p0": dom_str})
			var c_sym: String = "sym_check_ok" if cst == "ok" else ("status_warn" if cst in ["warn", "danger"] else "badge_star_dao")
			var c_col: Color = (
				RosewoodTheme.semantic_good_paper()
				if cst == "ok"
				else (Illustrated.CINNABAR if cst == "danger" else (Color("#8B5A1E") if cst == "warn" else Illustrated.INK))
			)
			var crow := _UI.hbox(o_box, 5, "OmenCheck_" + cid)
			var ctex: Texture2D = UiSymbols.tex(c_sym)
			if ctex != null:
				var cic := _UI.tex_rect(crow, ctex, Vector2(15, 15))
				cic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				cic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_UI.wlbl(crow, "%s: %s" % [clbl, cdet] if cdet != "" else clbl, 12, c_col, &"", "", true)


func _build_ascension(v: Dictionary, g: VBoxContainer) -> void:
	var asc: Dictionary = v.get("ascension_preview", v) if v.get("ascension_preview") is Dictionary else v
	var wave_count: int = int(asc.get("wave_count", 4))
	var req_lv: int = int(asc.get("required_level", 110))
	var cur_lv: int = int(asc.get("current_level", 0))
	var eligible: bool = bool(asc.get("eligible", false))
	var enabled: bool = bool(asc.get("tribulation_enabled", true))
	var step_name: String = str(asc.get("step_name", "Cửu Thiên Phi Thăng Kiếp"))
	var step_lore: String = str(asc.get("step_lore", ""))
	var thunder_tex: Texture2D = UiSymbols.tex("sym_tribulation")

	# Ascension Hero Banner in sticky header
	var hero_sb := _UI.sb(Color("#1D110E"), Color("#ECC66D"), 2, 4, 14.0, 6.0, 3, Color(0.04, 0.02, 0.01, 0.48))
	var hero := _UI.panel(header, hero_sb, "AscensionHeroBanner", true)
	hero.clip_contents = true
	_attach_hero_storm_backdrop(hero)
	var hero_row := _UI.hbox(hero, 14, "AscensionHeroRow", true)
	var from_crest: Control = Illustrated.realm_crest(4, 52.0, true)
	from_crest.name = "AscensionFromCrest"
	hero_row.add_child(from_crest)
	var center_col := _UI.vbox(hero_row, 3, "AscensionCenterCol", true)
	center_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var title_lbl := _UI.wlbl(
		center_col,
		_t("ui.trib.ascension_hero_title", {"p0": step_name, "p1": wave_count}),
		0,
		Color("#F5E6C4"),
		&"HeadingLabel",
		"AscensionHeroTitle",
		true
	)
	title_lbl.add_theme_color_override(&"font_outline_color", Color("#140B06"))
	title_lbl.add_theme_constant_override(&"outline_size", 2)
	var lv_sub: String = _t("ui.trib.ascension_level_gate", {
			"cur": cur_lv,
			"req": req_lv,
			"status": (
				_t("ui.trib.ascension_ready")
				if eligible
				else _t("ui.trib.ascension_locked_lv", {"req": req_lv})
			),
		})
	_UI.wlbl(center_col, lv_sub, 14, Color("#F4D47C") if eligible else Color("#F0B8A8"), &"RowLabel", "AscensionLevelStatus", true)
	if step_lore != "":
		_UI.wlbl(center_col, step_lore, 13, Color(Illustrated.BONE, 0.88), &"", "AscensionLoreLabel", true)
	if enabled and wave_count > 0:
		center_col.add_child(_build_wave_seal_tracker(wave_count))
	_add_corner_flourishes(hero, 0.78, 18.0)

	# Ascension Ritual Details + Sanctuary Quote + Disabled Note
	_build_ascension_ritual_panel(asc, g, true)

	# Full Pre-Flight `no_heal` Loadout Warnings & Omen Checklist (boss secrecy preserved)
	_build_preflight_warnings_and_omens(asc, asc, g)

	# Action bar: Back Out + Prepare Combat on left; visually distinct Peaceful Retirement & Attempt Ascension on right
	var back_btn := _UI.btn(
		bar,
		_t("ui.trib.back_out"),
		func(): confirm_cancelled.emit(),
		"BackOut",
		&"",
		Vector2.ZERO,
		_t("ui.trib.cancel_without_attempting_the_breakthrough")
	)
	back_btn.accessibility_name = _t("ui.trib.back_out_of_attempt_confirmation")
	var prep_btn: Button = bar_open(_t("ui.trib.prepare_combat"), "character", "", "combat")
	prep_btn.name = "PrepareCombat"
	var retire_armed_active: bool = _armed_retire and eligible and not locked
	if not retire_armed_active:
		var bar_spacer := Control.new()
		bar_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(bar_spacer)

	_build_retire_control(bar, eligible, req_lv, Vector2(0, 42) if compact else Vector2(200, 42), false)

	var asc_btn := _UI.btn(
		bar,
		_t("ui.trib.attempt_ascension_btn"),
		func():
			ascension_requested.emit({})
			action_requested.emit("attempt_ascension", [{}]),
		"AttemptAscensionBtn",
		&"" if retire_armed_active else &"CommitButton",
		Vector2(0, 42) if (retire_armed_active or compact) else Vector2(224, 42),
		_attempt_ascension_tip(req_lv, wave_count, enabled),
		locked or not eligible or retire_armed_active
	)
	if retire_armed_active:
		_UI.style_wood_btn(asc_btn, false)
	else:
		_style_ceremonial_confirm_btn(asc_btn, thunder_tex)
		_primary_focus = asc_btn


func _peaceful_retirement_tip(req_lv: int) -> Dictionary:
	return {
		"title": _t("ui.trib.retire_peacefully_title"),
		"fact": _t("ui.trib.retire_peacefully_fact"),
		"summary": _t("ui.trib.retire_peacefully_tip_lv", {"req": req_lv}),
	}


func _attempt_ascension_tip(req_lv: int, wave_count: int, enabled: bool) -> Dictionary:
	return {
		"title": _t("ui.trib.attempt_ascension_btn"),
		"fact": (
			_t("ui.trib.ascension_waves_fact", {"p0": wave_count})
			if enabled
			else _t("ui.trib.ascension_bypass_fact")
		),
		"summary": _t("ui.trib.attempt_ascension_tip_lv", {"req": req_lv}),
	}


func _build_retire_control(
	parent: Control, eligible: bool, req_lv: int, min_size: Vector2, on_paper: bool
) -> void:
	var tip: Dictionary = _peaceful_retirement_tip(req_lv)
	if _armed_retire and eligible and not locked:
		var crow := _UI.hbox(parent, 6, "RetireConfirmRow")
		if not on_paper:
			crow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var prompt_lbl: Label
		if on_paper:
			prompt_lbl = _UI.lbl(
				crow,
				_t("ui.trib.retire_confirm_prompt"),
				12 if compact else 13,
				Illustrated.CINNABAR,
				false,
				&"RowLabel",
				"RetireConfirmPrompt"
			)
		else:
			prompt_lbl = _UI.wlbl(
				crow,
				_t("ui.trib.retire_confirm_prompt"),
				12 if compact else 13,
				Color("#FFD98A"),
				&"RowLabel",
				"RetireConfirmPrompt",
				true
			)
			prompt_lbl.custom_minimum_size = Vector2(120, 0)
			prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		prompt_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var conf_min := Vector2(0, min_size.y)
		var conf_btn := _UI.btn(
			crow,
			_t("ui.trib.retire_confirm_btn"),
			func():
				_armed_retire = false
				retire_peacefully_requested.emit()
				action_requested.emit("retire_peacefully", []),
			"RetirePeacefullyBtn",
			&"CommitButton",
			conf_min,
			tip,
			locked
		)
		_style_peaceful_retirement_btn(conf_btn, conf_min)
		var cancel_btn := _UI.btn(
			crow,
			_t("ui.dao_do.cancel"),
			func():
				_armed_retire = false
				_rebuild_inplace(),
			"CancelRetirePeacefullyBtn",
			&"",
			Vector2(0, min_size.y),
			_t("ui.trib.retire_cancel_tip"),
			false
		)
		_UI.style_wood_btn(cancel_btn, false)
		_armed_retire_cancel_btn = cancel_btn
		_primary_focus = cancel_btn
	else:
		var retire_btn := _UI.btn(
			parent,
			_t("ui.trib.retire_peacefully_btn"),
			func():
				_armed_retire = true
				_rebuild_inplace(),
			"RetirePeacefullyBtn",
			&"",
			min_size,
			tip,
			locked or not eligible
		)
		_style_peaceful_retirement_btn(retire_btn, min_size)


func _build_ascension_ritual_panel(asc: Dictionary, parent: Control, is_primary_mode: bool) -> void:
	var wave_count: int = int(asc.get("wave_count", 4))
	var req_lv: int = int(asc.get("required_level", 110))
	var enabled: bool = bool(asc.get("tribulation_enabled", true))
	var disabled_note: String = str(asc.get("disabled_note", "")).strip_edges()
	var sanc_q: Dictionary = Dictionary(asc.get("sanctuary_quote", {}))
	var sanc_mult: float = float(asc.get("sanctuary_prep_mult", sanc_q.get("mult", 1.0)))
	var sanc_fee: float = float(asc.get("sanctuary_fee_lt", sanc_q.get("fee_lt", 0.0)))
	var sanc_afford: bool = bool(asc.get("sanctuary_affordable", sanc_q.get("affordable", true)))
	var sanc_elig: bool = bool(sanc_q.get("eligible", sanc_mult > 1.0 + 1e-6))
	var rest_p: int = int(asc.get("rest_pulses", 0))
	var base_rp: int = int(asc.get("base_rest_pulses", rest_p))
	var bonus_rp: int = int(asc.get("bonus_rest_pulses", 0))

	var box: VBoxContainer = section_in(
		parent,
		"ascension_ritual",
		_t("ui.trib.ascension_panel_heading"),
		true,
		"medal_rank_1_gold"
	)
	box.name = "AscensionSanctuaryCard"
	box.add_theme_constant_override(&"separation", 4)

	if not enabled:
		var is_vi: bool = _loc() != null and _loc().active_locale() == "vi"
		var note_txt: String = (
			disabled_note
			if (disabled_note != "" and not is_vi)
			else _t("ui.trib.ascension_tribulation_disabled_note")
		)
		var dis_p := _UI.panel_vbox(
			box,
			Illustrated.box(Color("#E3EFE7"), RosewoodTheme.semantic_good_paper(), 1, 5.0, 2),
			2,
			"AscensionDisabledNote"
		)
		_UI.wlbl(dis_p, note_txt, 13, RosewoodTheme.semantic_good_paper(), &"RowLabel", "", true)
	else:
		_icon_kv_row(
			box,
			"sym_tribulation",
			_t("ui.trib.ascension_crucible_waves"),
			_t("ui.trib.ascension_waves_summary", {"p0": wave_count, "p1": rest_p, "p2": base_rp, "p3": bonus_rp})
		)

	var sanc_val_txt: String = ""
	var sanc_col: Color = Illustrated.INK
	if sanc_elig:
		if sanc_fee > 0.0:
			sanc_val_txt = _t("ui.trib.sanctuary_quote_stones", {
					"mult": "%.2f" % sanc_mult,
					"fee": HudReadouts.stones_text(sanc_fee),
					"status": (
						_t("ui.trib.sanctuary_affordable_ok")
						if sanc_afford
						else _t("ui.trib.sanctuary_unaffordable")
					),
				})
			sanc_col = RosewoodTheme.semantic_good_paper() if sanc_afford else Illustrated.CINNABAR
		else:
			sanc_val_txt = _t("ui.trib.sanctuary_quote_free", {"mult": "%.2f" % sanc_mult})
			sanc_col = RosewoodTheme.semantic_good_paper()
	else:
		sanc_val_txt = _t("ui.trib.sanctuary_none")
		sanc_col = Color(Illustrated.INK, 0.78)
	var sanc_row: HBoxContainer = _icon_kv_row(
		box,
		"building:meditation_chamber",
		_t("ui.trib.sanctuary_label"),
		sanc_val_txt,
		sanc_col
	)
	sanc_row.name = "AscensionSanctuaryQuoteRow"

	if not is_primary_mode:
		var eligible: bool = bool(asc.get("eligible", false))
		var retire_armed_emb: bool = _armed_retire and eligible and not locked
		var act_row := _UI.hflow(box, 8, 4, "EmbeddedAscensionActions")
		_build_retire_control(act_row, eligible, req_lv, Vector2(0, 38) if compact else Vector2(180, 38), true)
		var a_btn := _UI.btn(
			act_row,
			_t("ui.trib.attempt_ascension_btn"),
			func():
				ascension_requested.emit({})
				action_requested.emit("attempt_ascension", [{}]),
			"AttemptAscensionBtn",
			&"",
			Vector2(0, 38) if (retire_armed_emb or compact) else Vector2(216, 38),
			_attempt_ascension_tip(req_lv, wave_count, enabled),
			locked or not eligible or retire_armed_emb
		)
		_UI.style_wood_btn(a_btn, not retire_armed_emb)


func _resolve_breakthrough_quote(v: Dictionary, prev: Dictionary) -> Dictionary:
	var confirm_bare: bool = bool(v.get("confirm_bare", false))
	var use_tal: bool = _use_talisman if _use_talisman_synced else bool(v.get("use_talisman", true))
	var want_burn: bool = _burn_life if _burn_life_synced else bool(v.get("burn_life", false))
	if breakthrough_quote_reader.is_valid():
		var raw_q: Variant = breakthrough_quote_reader.call(
			{
				"use_talisman": use_tal,
				"burn_life": want_burn,
				"force_bare": confirm_bare,
			}
		)
		if raw_q is Dictionary and not (raw_q as Dictionary).is_empty():
			return raw_q as Dictionary
	if v.get("breakthrough_quote", null) is Dictionary and not (v["breakthrough_quote"] as Dictionary).is_empty():
		return v["breakthrough_quote"] as Dictionary
	if v.get("quote", null) is Dictionary and not (v["quote"] as Dictionary).is_empty():
		return v["quote"] as Dictionary
	if prev.get("quote", null) is Dictionary and not (prev["quote"] as Dictionary).is_empty():
		return prev["quote"] as Dictionary
	return {}


func _build_odds_inset(v: Dictionary, prev: Dictionary, wave_count: int, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "odds", _t("ui.trib.attempt_odds"), true, "sym_odds")
	box.name = "OddsSummary"
	box.add_theme_constant_override(&"separation", 3)
	var bt_q: Dictionary = _resolve_breakthrough_quote(v, prev)
	var has_q: bool = not bt_q.is_empty() and bool(bt_q.get("ok", true))
	var chance: float = (
		float(bt_q.get("chance", v.get("chance", prev.get("chance", -1.0))))
		if has_q
		else float(v.get("chance", prev.get("chance", -1.0)))
	)
	var burn_avail: bool = has_q and bool(bt_q.get("burn_life_available", false))
	var burn_on: bool = burn_avail and (_burn_life if _burn_life_synced else bool(v.get("burn_life", false)))
	var combined_c: float = float(bt_q.get("combined_chance", chance)) if has_q else chance
	if chance >= 0.0:
		var pct: float = chance * 100.0 if chance <= 1.0 else chance
		var comb_pct: float = combined_c * 100.0 if combined_c <= 1.0 else combined_c
		var pct_col: Color = (
			RosewoodTheme.semantic_good_paper()
			if pct >= 60.0
			else (Illustrated.GILT if pct >= 30.0 else RosewoodTheme.semantic_bad_paper())
		)
		var pct_bar: ProgressBar = Illustrated.gauge(clampf((comb_pct if burn_on else pct) / 100.0, 0.0, 1.0), pct_col, 10.0)
		pct_bar.name = "PillRollChanceGauge"
		pct_bar.custom_minimum_size = Vector2(96.0, 10.0)
		pct_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var chance_txt: String = (
			_t_or(
				"ui.char.bt_attempt_combined",
				"{base}% (→ {combined}% w/ burn-life retry)",
				"{base}% (→ {combined}% khi Thiêu Thọ thử lại)",
				{"base": "%.1f" % pct, "combined": "%.1f" % comb_pct}
			)
			if (burn_on and comb_pct > pct + 0.05)
			else ("%.1f%%" % pct)
		)
		var bd_src: Variant = (
			bt_q.get("breakdown_dict", v.get("breakthrough_breakdown", {}))
			if (has_q and bt_q.get("breakdown_dict", null) is Dictionary and not (bt_q["breakdown_dict"] as Dictionary).is_empty())
			else v.get("breakthrough_breakdown", {})
		)
		_icon_kv_row(
			box,
			"sym_odds",
			_t("ui.trib.pill_roll_chance"),
			chance_txt,
			pct_col,
			breakdown_tip(_t("ui.char.breakthrough_chance"), bd_src),
			pct_bar
		)
		var pct_meta := _UI.lbl(box, "%.1f %%" % pct, 0, null, false, &"", "PillRollChanceMeta")
		pct_meta.visible = false
		pct_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	else:
		_icon_kv_row(box, "sym_odds", _t("ui.trib.pill_roll_chance"), _t("ui.trib.see_bottleneck_sheet"))
	if has_q and bool(bt_q.get("gp_pavilion_available", false)):
		var gp_lbl: String = str(bt_q.get("gp_pavilion_label", "Tĩnh Thất"))
		var gp_fee: int = int(bt_q.get("gp_fee", 0))
		var gp_aff: bool = bool(bt_q.get("gp_pavilion_affordable", true))
		var gp_bl_pct: int = int(roundf((1.0 - float(bt_q.get("gp_backlash_mult", 1.0))) * 100.0))
		var gp_txt: String = (
			_t_or(
				"ui.char.bt_pavilion_active",
				"{label} · {fee} Spirit Stones{bl}",
				"{label} · {fee} linh thạch{bl}",
				{
					"label": gp_lbl,
					"fee": HudReadouts.stones_text(float(gp_fee)),
					"bl": (" · −%d%% Heart Demon" % gp_bl_pct) if gp_bl_pct > 0 else "",
				}
			)
			if gp_aff
			else _t_or(
				"ui.char.bt_pavilion_unaffordable",
				"{label} · needs {fee} Spirit Stones (unaffordable)",
				"{label} · cần {fee} linh thạch (không đủ)",
				{"label": gp_lbl, "fee": HudReadouts.stones_text(float(gp_fee))}
			)
		)
		var gp_row := _icon_kv_row(
			box,
			"win_abode",
			_t_or("ui.char.bt_pavilion_label", "Tĩnh Thất Pavilion", "Tĩnh Thất"),
			gp_txt,
			RosewoodTheme.semantic_good_paper() if gp_aff else RosewoodTheme.semantic_bad_paper()
		)
		gp_row.name = "TribPavilionRow"
	if has_q and bt_q.get("protector", null) is Dictionary and bool((bt_q["protector"] as Dictionary).get("active", false)):
		var prot: Dictionary = bt_q["protector"] as Dictionary
		var p_name: String = str(prot.get("protector_name", "Hộ Pháp"))
		var tv_save_pct: int = int(roundf((1.0 - float(prot.get("tu_vi_loss_mult", 1.0))) * 100.0))
		var tm_save_pct: int = int(roundf((1.0 - float(prot.get("tam_ma_gain_mult", 1.0))) * 100.0))
		var prot_row := _icon_kv_row(
			box,
			"win_relationships",
			_t_or("ui.char.bt_protector_label", "Hộ Pháp Protector", "Hộ Pháp"),
			_t_or(
				"ui.char.bt_protector_shield",
				"{name} (−{tv}% Tu Vi loss · −{tm}% Heart Demon · 0% odds Δ)",
				"{name} (−{tv}% tổn thất Tu Vi · −{tm}% Tâm Ma · 0% tỉ lệ đột phá)",
				{"name": p_name, "tv": tv_save_pct, "tm": tm_save_pct}
			),
			RosewoodTheme.semantic_good_paper()
		)
		prot_row.name = "TribProtectorRow"
	if has_q or v.has("backlash"):
		var bl_val: float = float(bt_q.get("backlash_after_fail", v.get("backlash", 0.0))) if has_q else float(v.get("backlash", 0.0))
		var bl_txt: String = "%.0f%%" % bl_val
		if has_q and (float(bt_q.get("projected_fail_tam_ma", 0.0)) > 0.0 or float(bt_q.get("projected_fail_tam_ma_gain", 0.0)) > 0.0):
			bl_txt = _t_or(
				"ui.char.bt_post_fail_risk",
				"{risk}% after failure (Heart Demon +{gain} → {tm})",
				"{risk}% sau thất bại (Tâm Ma +{gain} → {tm})",
				{
					"risk": "%.0f" % bl_val,
					"gain": "%.0f" % float(bt_q.get("projected_fail_tam_ma_gain", 0.0)),
					"tm": "%.0f" % float(bt_q.get("projected_fail_tam_ma", 0.0)),
				}
			)
		var bl_row := _icon_kv_row(
			box,
			"sym_heart_demon",
			_t("ui.trib.qi_deviation_if_roll_fails"),
			bl_txt,
			RosewoodTheme.semantic_bad_paper() if bl_val > 0.0 else Illustrated.INK,
			breakdown_tip(_t("ui.char.qi_deviation_chance"), bt_q.get("backlash_after_fail_breakdown", {})) if has_q else null
		)
		bl_row.name = "TribPostFailRow"
	if has_q and bool(bt_q.get("failure_is_lethal", false)):
		var lethal_thresh: float = float(bt_q.get("backlash_death_threshold", 90.0))
		var fail_tm_l: float = float(bt_q.get("projected_fail_tam_ma", 0.0))
		var lethal_pct: float = float(bt_q.get("lethal_chance", 0.0)) * 100.0
		var lbox := _UI.panel(
			box, Illustrated.box(Color("#4A1416"), Color("#E6A94C"), 2, 6.0, 3), "TribLethalWarning", true
		)
		var lrow := _UI.hbox(lbox, 6, "", true)
		var ltex: Texture2D = UiSymbols.tex("status_warn")
		if ltex != null:
			var lic := _UI.tex_rect(lrow, ltex, Vector2(16, 16))
			lic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			lic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ltxt: String = _t_or(
			"ui.char.bt_lethal_warning",
			"LETHAL THRESHOLD: Projected failure reaches {tm} Heart Demon (≥ {thresh}) — {pct}% fatal Qi deviation risk!",
			"NGƯỠNG TỬ VONG: Nếu thất bại Tâm Ma đạt {tm} (≥ {thresh}) — nguy cơ tẩu hỏa tử vong {pct}%!",
			{"tm": "%.0f" % fail_tm_l, "thresh": "%.0f" % lethal_thresh, "pct": "%.1f" % lethal_pct}
		)
		_UI.wlbl(lrow, ltxt, 12, Color("#FFD98A"), &"", "TribLethalWarningLabel", true)
		TooltipLayer.set_tip(
			lbox,
			{
				"title": _t_or("ui.char.bt_lethal_title", "Fatal Qi Deviation Threshold", "Ngưỡng Tẩu Hỏa Tử Vong"),
				"fact": "%.0f / %.0f Heart Demon" % [fail_tm_l, lethal_thresh],
				"summary": ltxt,
			}
		)
	var pill_name: String = str(v.get("pill", ""))
	if pill_name == "" and has_q and bt_q.get("pill", null) is Dictionary:
		pill_name = str((bt_q["pill"] as Dictionary).get("name", ""))
	if pill_name != "":
		var pq: int = int(v.get("pill_quality", (bt_q.get("pill", {}) as Dictionary).get("quality", -1) if has_q else -1))
		_icon_kv_row(
			box,
			"sym_pill",
			_t("ui.focus.breakthrough_pill"),
			_t("ui.trib.pill_with_quality", {"p0": pill_name, "p1": pq}) if pq >= 0 else pill_name,
			Illustrated.GILT
		)
	elif v.has("pill"):
		_icon_kv_row(
			box,
			"sym_pill",
			_t("ui.focus.breakthrough_pill"),
			_t("ui.trib.none_held_bare_attempt"),
			Color(Illustrated.INK, 0.72)
		)
	var can_toggle_tal: bool = (
		(has_q and bool(bt_q.get("talisman_available", false)) and bool(bt_q.get("is_pill", true)))
		or (breakthrough_quote_reader.is_valid() and str(v.get("talisman", "")) == "held")
	)
	if can_toggle_tal:
		var tal_cb := CheckBox.new()
		tal_cb.name = "TribTalismanToggle"
		tal_cb.text = _t("ui.char.use_breakthrough_talisman_pha_canh_phu")
		tal_cb.button_pressed = _use_talisman if _use_talisman_synced else bool(v.get("use_talisman", true))
		tal_cb.disabled = locked
		tal_cb.add_theme_color_override("font_color", Illustrated.INK)
		tal_cb.add_theme_color_override("font_pressed_color", Illustrated.INK)
		tal_cb.add_theme_color_override("font_hover_color", Illustrated.GILT)
		TooltipLayer.set_tip(
			tal_cb,
			{
				"title": _t("ui.char.breakthrough_talisman_pha_canh_phu"),
				"summary": _t("ui.char.burns_on_a_pill_breakthrough_attempt_to_add"),
			}
		)
		tal_cb.toggled.connect(
			func(on: bool):
				_use_talisman = on
				_use_talisman_synced = true
				_rebuild_inplace()
		)
		box.add_child(tal_cb)
	elif v.has("talisman"):
		var tal_raw: String = str(v.get("talisman", "none"))
		var tal_disp: String = tal_raw
		var tal_bg: Color = Illustrated.PAPER_TILE
		var tal_bd: Color = Illustrated.BRASS_DIM
		var tal_fg: Color = Illustrated.INK
		match tal_raw:
			"held":
				tal_disp = _t("ui.trib.talisman_held")
				tal_bg = RosewoodTheme.semantic_good_bg()
				tal_bd = RosewoodTheme.semantic_good_paper()
				tal_fg = RosewoodTheme.semantic_good_paper()
			"used":
				tal_disp = _t("ui.trib.talisman_used")
				tal_bg = Color("#EFE5CC")
				tal_bd = Illustrated.BRASS
				tal_fg = Illustrated.GILT
			"none":
				tal_disp = _t("ui.trib.talisman_none")
				tal_bg = Illustrated.PAPER_TILE
				tal_bd = Illustrated.SEPIA
				tal_fg = Color(Illustrated.INK, 0.72)
		var tal_flow: HFlowContainer = _icon_flow_row(box, "sym_talisman", _t("ui.trib.breakthrough_talisman"))
		_UI.icon_pill(tal_flow, "sym_talisman", tal_disp, tal_bg, tal_bd, tal_fg, 13, 15, "BreakthroughTalismanPill")
	if burn_avail:
		var age_cost: float = float(bt_q.get("burn_life_age_cost", bt_q.get("age_cost_years", 0.0)))
		var life_before: float = float(bt_q.get("lifespan_remaining_before", 0.0))
		var life_after: float = float(bt_q.get("lifespan_remaining_after", 0.0))
		var retry_pct: float = float(bt_q.get("retry_chance", 0.0)) * 100.0
		var burn_comb_pct: float = float(bt_q.get("burn_life_combined_chance", bt_q.get("combined_chance", 0.0))) * 100.0
		var burn_panel := _UI.panel(
			box,
			Illustrated.box(Color("#EFE2BE") if burn_on else Illustrated.PAPER_TILE, Illustrated.BRASS if burn_on else Illustrated.BRASS_DIM, 1, 6.0, 3),
			"TribBurnLifeBox",
			true
		)
		var burn_col := _UI.vbox(burn_panel, 2, "", true)
		var burn_cb := CheckBox.new()
		burn_cb.name = "TribBurnLifeToggle"
		burn_cb.text = _t_or(
			"ui.char.bt_burn_life_label",
			"Thiêu Thọ Phá Cảnh (Burn {cost}y lifespan on failure for immediate retry)",
			"Thiêu Thọ Phá Cảnh (Đốt {cost} năm thọ nguyên khi thất bại để thử lại ngay)",
			{"cost": "%.1f" % age_cost}
		)
		burn_cb.button_pressed = burn_on
		burn_cb.disabled = locked
		burn_cb.add_theme_color_override("font_color", Illustrated.INK)
		burn_cb.add_theme_color_override("font_pressed_color", Illustrated.INK)
		burn_cb.add_theme_color_override("font_hover_color", Illustrated.GILT)
		var burn_detail: String = _t_or(
			"ui.char.bt_burn_life_detail",
			"Age cost: −{cost}y · Lifespan left: {before}y → {after}y · Retry: {retry}% · Combined: {combined}%",
			"Tốn thọ: −{cost} năm · Thọ nguyên còn: {before} → {after} năm · Thử lại: {retry}% · Tổng: {combined}%",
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
				"title": _t_or("ui.char.bt_burn_life_tip_title", "Đạo Đồ Cap #23 — Thiêu Thọ Phá Cảnh", "Đạo Đồ Năng Lực #23 — Thiêu Thọ Phá Cảnh"),
				"fact": "%.1f%% → %.1f%%" % [chance * 100.0 if chance <= 1.0 else chance, burn_comb_pct],
				"summary": burn_detail,
			}
		)
		burn_cb.toggled.connect(
			func(on: bool):
				_burn_life = on
				_burn_life_synced = true
				_rebuild_inplace()
		)
		burn_col.add_child(burn_cb)
		_UI.wlbl(burn_col, burn_detail, 12, Color(Illustrated.INK, 0.85), &"", "TribBurnLifeDetail", true)
	_icon_kv_row(
		box,
		"sym_tribulation",
		_t("ui.trib.tribulation_waves"),
		_t("ui.trib.consecutive_boss_waves", {"p0": wave_count}),
		Illustrated.INK,
		{
			"title": _t("ui.trib.wave_count"),
			"fact": "%d" % wave_count,
			"summary": _t("ui.trib.distinct_bosses_drawn_weighted_without_repla")
		}
	)
	var draw_row := _UI.hbox(box, 6, "DrawHiddenRow", true)
	var lock_tex: Texture2D = UiSymbols.tex("status_lock")
	if lock_tex != null:
		var lock_ic: TextureRect = _UI.tex_rect(draw_row, lock_tex, Vector2(15, 15))
		lock_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lock_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var draw_note := _UI.wlbl(
		draw_row,
		_t("ui.trib.boss_draw_is_sealed_until_each_wave_starts_n"),
		13,
		Color(Illustrated.INK, 0.78),
		&"",
		"DrawHiddenNote",
		true
	)
	draw_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER


func _build_setup_inset(setup: Dictionary, parent: Control, realm_idx: int = 3) -> void:
	var box: VBoxContainer = section_in(parent, "setup", _t("ui.trib.your_setup_locked_on_confirm"), true, "status_combat")
	box.name = "SetupSummary"
	box.add_theme_constant_override(&"separation", 3)
	if setup.is_empty():
		line(_t("ui.trib.current_character_build_and_equipment"), box)
		return
	var rlabel: String = Loc.en_realm(str(setup.get("realm_label", "")), _loc())
	if rlabel != "":
		_icon_kv_row(
			box,
			UiSymbols.realm_id(realm_idx),
			_t("ui.trib.fighting_as"),
			rlabel,
			Illustrated.INK,
			{
				"title": _t("ui.trib.pre_breakthrough_realm"),
				"summary": _t("ui.trib.you_fight_every_wave_at_your_pre_breakthroug")
			}
		)
	var vit: float = clampf(float(setup.get("vitality", 1.0)), 0.0, 1.0)
	var vit_col: Color = (
		RosewoodTheme.semantic_good_paper()
		if vit >= 0.80
		else (Color("#8B5A1E") if vit >= 0.50 else RosewoodTheme.semantic_bad_paper())
	)
	var vit_bar: ProgressBar = Illustrated.gauge(vit, vit_col, 9.0)
	vit_bar.name = "StartingVitalityGauge"
	vit_bar.custom_minimum_size = Vector2(88.0, 9.0)
	vit_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icon_kv_row(box, "sym_hp", _t("ui.trib.starting_vitality"), format_pct(vit), vit_col, null, vit_bar)
	var diag_id: String = str(setup.get("diagram_id", ""))
	var diag_disp: String = _display_name_for(diag_id, "combat_diagrams") if diag_id != "" else _t("ui.fight.plain_row")
	_icon_kv_row(box, "sym_formation", _t("ui.trib.formation"), diag_disp)
	if diag_id != "" and not diag_disp.contains(diag_id):
		var id_meta := _UI.lbl(box, diag_id, 0, null, false, &"", "FormationIdMeta")
		id_meta.visible = false
		id_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ptags: Array = Array(setup.get("place_tags", []))
	var tag_strs: PackedStringArray = []
	for pt in ptags:
		tag_strs.append(str(pt))
	if not tag_strs.has("tribulation"):
		tag_strs.append("tribulation")
	var tags_flow: HFlowContainer = _icon_flow_row(box, "win_places", _t("ui.trib.ground_tags"))
	for tg in tag_strs:
		var tg_low: String = tg.strip_edges().to_lower()
		var tg_sym: String = "sym_tribulation" if tg_low == "tribulation" else ("sym_qi" if tg_low == "vein" else "win_places")
		var tg_bg: Color = Color("#341714") if tg_low == "tribulation" else Illustrated.PAPER_TILE
		var tg_bd: Color = Illustrated.BRASS if tg_low == "tribulation" else Illustrated.BRASS_DIM
		var tg_fg: Color = Color("#F5E6C4") if tg_low == "tribulation" else Illustrated.INK
		var tg_disp: String = _site_tag_label(tg_low, tg)
		_UI.icon_pill(tags_flow, tg_sym, tg_disp, tg_bg, tg_bd, tg_fg, 13, 14, "GroundTagPill_" + tg_low)
	var tags_meta := _UI.lbl(box, ", ".join(tag_strs), 0, null, false, &"", "GroundTagsMeta")
	tags_meta.visible = false
	tags_meta.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var arts: Array = Array(setup.get("arts", []))
	if arts.is_empty():
		_icon_kv_row(box, "sym_atk", _t("ui.trib.slotted_arts", {"p0": 0}), _t("ui.fight.none"), Color(Illustrated.INK, 0.72))
	else:
		var arts_flow: HFlowContainer = _icon_flow_row(box, "sym_atk", _t("ui.trib.slotted_arts", {"p0": arts.size()}))
		for raw_a in arts:
			var a_id: String = str((raw_a as Dictionary).get("id", "")) if raw_a is Dictionary else str(raw_a)
			var a_disp: String = _display_name_for(raw_a, "combat_library")
			arts_flow.add_child(_make_icon_chip(_art_icon_tex(a_id), a_disp))
	var tals: Dictionary = setup.get("talismans", {}) if setup.get("talismans") is Dictionary else {}
	if tals.is_empty():
		_icon_kv_row(box, "sym_talisman", _t("ui.trib.prepared_talismans"), _t("ui.fight.none"), Color(Illustrated.INK, 0.72))
	else:
		var tals_flow: HFlowContainer = _icon_flow_row(box, "sym_talisman", _t("ui.trib.prepared_talismans"))
		for tk in tals.keys():
			var tk_s: String = str(tk)
			var tk_disp: String = _display_name_for(tk_s, "talismans")
			tals_flow.add_child(_make_icon_chip(_talisman_icon_tex(tk_s), "%s ×%d" % [tk_disp, int(tals[tk])]))
	if setup.has("run_pb_charges") or setup.get("slotted_phu_bao") is Dictionary:
		var spb: Dictionary = Dictionary(setup.get("slotted_phu_bao", {}))
		var pb_c: int = int(setup.get("run_pb_charges", spb.get("charges", 0)))
		var pb_m: int = maxi(1, int(setup.get("max_pb_charges", spb.get("max_charges", 3))))
		var pb_armed: bool = bool(setup.get("phu_bao_armed", false))
		_icon_kv_row(
			box,
			"sym_rarity_star",
			_t("ui.trib.phu_bao_carry_over"),
			"%d/%d · %s" % [pb_c, pb_m, _t("ui.fight.armed") if pb_armed else _t("ui.fight.safe")],
			Illustrated.GILT if pb_armed else Illustrated.INK,
			{
				"title": _t("ui.trib.tribulation_phu_bao_carry_over"),
				"summary": _t("ui.trib.phu_bao_charges_and_combat_talisman_per_figh")
			}
		)


func _build_boss_pool_inset(
	pool: Array, wave_count: int, parent: Control, baseline_ref: Dictionary = {}
) -> void:
	var box: VBoxContainer = section_in(
		parent,
		"pool",
		_t("ui.trib.tribulation_boss_pool_bosses_drawn_without_r", {"p0": pool.size(), "p1": wave_count}),
		true,
		"sym_tribulation"
	)
	box.name = "BossPool"
	if pool.is_empty():
		line(_t("ui.trib.no_bosses_configured_for_this_tribulation_st"), box)
		return
	var total_weight: float = 0.0
	for raw_b in pool:
		if raw_b is Dictionary:
			total_weight += maxf(0.0, float((raw_b as Dictionary).get("weight", 0.0)))
	var grid: GridContainer = Illustrated.grid(box, 1 if compact else 3, 8)
	for raw_b in pool:
		if not (raw_b is Dictionary):
			continue
		grid.add_child(_boss_pool_card(raw_b as Dictionary, total_weight, baseline_ref))


func _boss_pool_card(b: Dictionary, total_weight: float, baseline_ref: Dictionary = {}) -> PanelContainer:
	var bid: String = str(b.get("id", "boss"))
	var bname: String = _l10n_opt("tribulation_bosses", bid, "name", str(b.get("name", bid)))
	var blore: String = _l10n_opt("tribulation_bosses", bid, "lore", str(b.get("lore", "")))
	var btact: String = _l10n_opt("tribulation_bosses", bid, "tactical_note", str(b.get("tactical_note", "")))
	var mk: String = str(b.get("main_kind", ""))
	var l_card: Loc = _loc()
	var mk_label: String = threat_label(mk, l_card)
	var w: float = float(b.get("weight", 1.0))
	var w_share: float = (w / total_weight) if total_weight > 0.0 else 0.0
	var mult: float = float(b.get("boss_pool_mult", 1.0))
	var off_est: float = float(b.get("off_estimate", 0.0))
	var ehp_est: float = float(b.get("ehp_estimate", 0.0))
	var ref_f: float = float(baseline_ref.get("off", 0.0)) * float(baseline_ref.get("ehp", 0.0))
	var r_b: float = (off_est * ehp_est) / ref_f if (ref_f > 0.0 and off_est > 0.0 and ehp_est > 0.0) else -1.0
	var arts: Array = Array(b.get("arts", []))
	var effects: Array = Array(b.get("effects", []))
	var shares: Dictionary = b.get("off_shares", {}) if b.get("off_shares") is Dictionary else {}
	var resist: Dictionary = b.get("resist", {}) if b.get("resist") is Dictionary else {}
	var reward_lbl: String = _l10n_opt("tribulation_bosses", bid, "reward_label", str(b.get("reward_label", "")))
	var elem_ids: Array[String] = _boss_element_ids(b)
	var accent_col: Color = Color("#9A4024") if mk == "body" else (Color("#6A4094") if mk == "soul" else Illustrated.GILT)
	var card_sb := _UI.sb(Illustrated.PAPER_TILE, Illustrated.BRASS_DIM, 1, 3, 9.0, 8.0, 1, Color(0.10, 0.06, 0.03, 0.14))
	card_sb.border_width_left = 3
	card_sb.border_color = accent_col
	var card := _UI.panel(null, card_sb, "BossCard_" + bid, true)
	card.focus_mode = Control.FOCUS_ALL
	var col := _UI.vbox(card, 4)
	var boss_tex: Texture2D = PortraitPicker.tribulation_texture(bid, 1)
	var head_col: VBoxContainer = col
	if boss_tex != null:
		var head_row := _UI.hbox(col, 8, "", true)
		var med: Control = Illustrated.medallion(boss_tex, 50.0 if compact else 56.0, false, l_card)
		med.name = "BossPortrait_" + bid
		_UI.ctl(med, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		head_row.add_child(med)
		head_col = _UI.vbox(head_row, 2, "", true)
	var top := _UI.hbox(head_col, 6)
	var prov_tag: String = (" " + _t("ui.trib.provisional_tag")) if bool(b.get("provisional", false)) else ""
	_UI.wlbl(top, bname + prov_tag, 0, null, &"HeadingLabel", "", true)
	if not elem_ids.is_empty():
		var elem_row := _UI.hbox(top, 3)
		elem_row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		for eid in elem_ids:
			elem_row.add_child(_make_element_badge(eid, 16.0, l_card))
	var weight_row := _UI.hbox(head_col, 6, "", true)
	var w_lbl := _UI.lbl(
		weight_row,
		_t("ui.trib.weight", {"p0": "%.1f" % (w), "p1": format_pct(w_share)}),
		13,
		Illustrated.GILT,
		false,
		&"RowLabel",
		"BossWeight_" + bid
	)
	w_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var w_bar: ProgressBar = Illustrated.gauge(clampf(w_share * 2.5, 0.08, 1.0), accent_col, 7.0)
	w_bar.name = "BossWeightBar_" + bid
	w_bar.custom_minimum_size = Vector2(44.0, 7.0)
	w_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	weight_row.add_child(w_bar)
	var threat_row := _UI.hbox(head_col, 5, "", true)
	var threat_sym: String = "sym_atk" if mk == "body" else ("sym_than_thuc" if mk == "soul" else "sym_qi")
	var th_tex: Texture2D = UiSymbols.tex(threat_sym)
	if th_tex != null:
		var th_ic: TextureRect = _UI.tex_rect(threat_row, th_tex, Vector2(15, 15))
		th_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		th_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if r_b > 0.0:
		_UI.wlbl(
			threat_row,
			_t(
				"ui.trib.threat_pool_power",
				{"p0": mk_label, "p1": "%.2f" % (mult), "p2": format_pct(r_b)}
			),
			14,
			null,
			&"",
			"",
			true
		)
	else:
		_UI.wlbl(
			threat_row,
			_t(
				"ui.trib.threat_pool_off_ehp",
				{"p0": mk_label, "p1": "%.2f" % (mult), "p2": "%.0f" % (off_est), "p3": "%.0f" % (ehp_est)}
			),
			14,
			null,
			&"",
			"",
			true
		)
	if not shares.is_empty():
		col.add_child(_make_offence_share_bar(shares))
		_UI.wlbl(
			col,
			_t(
				"ui.trib.offence_shares_body_s_qi_s_soul_s",
				{
					"p0": format_pct(float(shares.get("body", 0.0))),
					"p1": format_pct(float(shares.get("qi", 0.0))),
					"p2": format_pct(float(shares.get("soul", 0.0)))
				}
			),
			13,
			Color(Illustrated.INK, 0.8)
		)
	if btact != "":
		var tact_row := _UI.hbox(col, 5, "", true)
		var star_tex: Texture2D = UiSymbols.tex("status_star")
		if star_tex != null:
			var s_ic: TextureRect = _UI.tex_rect(tact_row, star_tex, Vector2(14, 14))
			s_ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			s_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(tact_row, _t("ui.trib.tactical_cue", {"p0": btact}), 12, Color("#5C4018"), &"", "BossTactical_" + bid, true)
	var art_labels: PackedStringArray = []
	for raw_a in arts:
		var aid: String = str(raw_a)
		art_labels.append(_l10n_opt("combat_library", aid, "name", _humanize_id(aid)))
	var arts_text: String = ", ".join(art_labels) if not art_labels.is_empty() else _t("ui.fight.none")
	_UI.wlbl(col, _t("ui.trib.arts", {"p0": arts.size(), "p1": arts_text}), 13)
	var res_parts: PackedStringArray = []
	for rk in resist.keys():
		res_parts.append("%s %+.0f" % [dtype_label(str(rk), l_card), float(resist[rk])])
	if not res_parts.is_empty():
		var res_row := _UI.hbox(col, 5, "", true)
		var sh_tex: Texture2D = UiSymbols.tex("sym_def")
		if sh_tex != null:
			var sh_ic: TextureRect = _UI.tex_rect(res_row, sh_tex, Vector2(14, 14))
			sh_ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			sh_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(res_row, _t("ui.trib.resistances", {"p0": ", ".join(res_parts)}), 13, Color(Illustrated.INK, 0.82), &"", "", true)
	if reward_lbl != "":
		var rew_row := _UI.hbox(col, 5, "", true)
		var rw_tex: Texture2D = UiSymbols.tex("sym_reward")
		if rw_tex != null:
			var rw_ic: TextureRect = _UI.tex_rect(rew_row, rw_tex, Vector2(14, 14))
			rw_ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			rw_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(rew_row, _t("ui.trib.defeat_reward_offer", {"p0": reward_lbl}), 13, Illustrated.GILT, &"", "", true)
	card.accessibility_name = (
		"%s, %s, weight %.1f (%s), pool mult %.2f, arts %s" % [bname, mk_label, w, format_pct(w_share), mult, arts_text]
	)
	var tip_lines: Array = []
	if btact != "":
		tip_lines.append(_t("ui.trib.tactical_cue", {"p0": btact}))
	var est_tip_line: String = (
		_t(
			"ui.trib.estimates_rel_power",
			{"p0": format_pct(r_b), "p1": "%.0f" % (off_est), "p2": "%.0f" % (ehp_est)}
		)
		if r_b > 0.0
		else _t("ui.trib.estimates_off_ehp", {"p0": "%.0f" % (off_est), "p1": "%.0f" % (ehp_est)})
	)
	tip_lines.append_array(
		[
			_t("ui.trib.main_threat", {"p0": mk_label}),
			_t("ui.trib.draw_weight_of_pool", {"p0": "%.1f" % (w), "p1": format_pct(w_share)}),
			_t("ui.trib.base_pool_mult", {"p0": "%.2f" % (mult)}),
			est_tip_line,
			_t("ui.trib.arts_2", {"p0": arts_text}),
		]
	)
	if not effects.is_empty():
		var eff_labels: PackedStringArray = []
		for raw_e in effects:
			var eid: String = str(raw_e)
			if eid != "":
				eff_labels.append(_l10n_opt("combat_effects", eid, "name", _humanize_id(eid)))
		if not eff_labels.is_empty():
			tip_lines.append(_t("ui.trib.effects", {"p0": ", ".join(eff_labels)}))
	if not res_parts.is_empty():
		tip_lines.append(_t("ui.trib.resist", {"p0": ", ".join(res_parts)}))
	if reward_lbl != "":
		tip_lines.append(_t("ui.trib.reward_if_beaten", {"p0": reward_lbl}))
	TooltipLayer.set_tip(
		card,
		{
			"id": "tk_boss:" + bid,
			"title": bname,
			"fact": _t("ui.trib.boss_tip_fact", {"p0": mk_label, "p1": "%.1f" % (w)}),
			"summary": blore if blore != "" else _t("ui.trib.part_of_the_step_s_visible_boss_pool_may_app"),
			"lines": tip_lines
		}
	)
	return card


# --- Wave-by-Wave Progression & Result View (AC-TK-82, AC-TK-83) ------------------------------------------------


func _build_result(v: Dictionary, g: VBoxContainer) -> void:
	var waves: Array = Array(v.get("waves", []))
	var wave_count: int = int(v.get("wave_count", waves.size()))
	var waves_cleared: int = int(v.get("waves_cleared", 0))
	var survived: bool = bool(v.get("survived", false))
	var shown_n: int = clampi(_revealed_count, 0, waves.size())
	if shown_n == 0 and not waves.is_empty():
		shown_n = waves.size()
	var realm_pair: Vector2i = _infer_step_realms(v, v)

	# Dramatic Outcome Crest Banner in sticky header
	var hero_bg: Color = (
		Color("#172C1E") if (_final_shown and survived) else (Color("#2B1113") if _final_shown else Color("#1D110E"))
	)
	var hero_edge: Color = Color("#E6C068") if (_final_shown and survived) else Illustrated.BRASS
	var res_hero := _UI.panel(
		header, _UI.sb(hero_bg, hero_edge, 2, 4, 14.0, 9.0, 2, Color(0.04, 0.02, 0.01, 0.42)), "TribulationResultHero", true
	)
	var rrow := _UI.hbox(res_hero, 12, "ResultHeroRow", true)
	var left_sym_id: String = (
		"achievement_earned" if (_final_shown and survived) else ("status_warn" if _final_shown else "sym_tribulation")
	)
	var left_tex: Texture2D = UiSymbols.tex(left_sym_id)
	if left_tex != null:
		var lic_fr := _UI.panel(rrow, _UI.sb(Color("#1A0F0A"), hero_edge, 1, 4, 4.0, 4.0))
		lic_fr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		lic_fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lic: TextureRect = _UI.tex_rect(lic_fr, left_tex, Vector2(36, 36))
		lic.name = "ResultOutcomeCrest"
		lic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var htitle := _UI.wlbl(rrow, "", 0, Color("#F5E6C4"), &"HeadingLabel", "ResultTitle", true)
	htitle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if _final_shown:
		htitle.text = (
			(_t("ui.trib.heavenly_tribulation_survived_waves_cleared", {"p0": waves_cleared, "p1": wave_count}))
			if survived
			else (_t("ui.trib.heavenly_tribulation_failed_waves_cleared", {"p0": waves_cleared, "p1": wave_count}))
		)
	else:
		htitle.text = _t("ui.trib.heavenly_tribulation_wave_of", {"p0": shown_n, "p1": wave_count})
	if _final_shown and survived:
		var rcrest: Control = Illustrated.realm_crest(realm_pair.y, 44.0, true)
		rcrest.name = "ResultTargetRealmCrest"
		rrow.add_child(rcrest)
	else:
		var rt_tex: Texture2D = UiSymbols.tex("sym_tribulation")
		if rt_tex != null:
			var ric: TextureRect = _UI.tex_rect(rrow, rt_tex, Vector2(32, 32))
			ric.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_add_corner_flourishes(res_hero, 0.65, 16.0)

	# Waves section
	var waves_box: VBoxContainer = section_in(
		g, "waves", _t("ui.trib.tribulation_waves_2", {"p0": shown_n, "p1": wave_count}), true, "sym_tribulation"
	)
	waves_box.name = "WavesSection"
	if waves.is_empty():
		line(_t("ui.trib.no_waves_recorded"), waves_box)
	else:
		for i in shown_n:
			if waves[i] is Dictionary:
				waves_box.add_child(_wave_card(i, waves[i] as Dictionary, wave_count))

	# Step-by-step progression button when waves remain hidden or final outcome is pending
	if not _final_shown:
		var prog_row := _UI.hbox(g, 8, "WaveProgressionRow")
		if shown_n < waves.size():
			var next_btn := _UI.btn(
				prog_row,
				_t("ui.trib.next_wave", {"p0": shown_n + 1, "p1": wave_count}),
				reveal_next_wave,
				"NextWave",
				&"CommitButton",
				Vector2.ZERO,
				_t("ui.trib.advance_to_the_next_tribulation_wave")
			)
			next_btn.accessibility_name = _t("ui.trib.reveal_wave_of", {"p0": shown_n + 1, "p1": wave_count})
			_primary_focus = next_btn
		else:
			var fin_btn := _UI.btn(
				prog_row,
				_t("ui.trib.view_final_result"),
				reveal_next_wave,
				"ShowResult",
				&"CommitButton",
				Vector2.ZERO,
				_t("ui.trib.show_the_survival_buff_reward_choice_or_fail")
			)
			fin_btn.accessibility_name = _t("ui.trib.view_final_heavenly_tribulation_outcome")
			_primary_focus = fin_btn
		var skip_btn := _UI.btn(
			prog_row,
			_t("ui.market.show_all"),
			reveal_all_waves,
			"RevealAllWaves",
			&"",
			Vector2.ZERO,
			_t("ui.trib.show_every_wave_and_the_final_result_at_once")
		)
		skip_btn.accessibility_name = _t("ui.trib.reveal_all_waves_and_the_final_result")
		return

	# Final outcome section (AC-TK-83)
	if survived:
		_build_survival_outcome(v, g)
	else:
		_build_failure_outcome(v, g)
	var notes: Array = Array(v.get("notes", []))
	if not notes.is_empty():
		var notes_box: VBoxContainer = section_in(g, "notes", _t("ui.trib.tribulation_log_notes"), true, "sym_chronicle")
		for n in notes:
			var note_bb: String = UiSymbols.auto_decorate_line("• " + str(n), 14, true)
			var note_r: RichTextLabel = _UI.rtxt(notes_box, note_bb, 14, Illustrated.INK, true, "", true)
			note_r.theme_type_variation = &"PaperRichText"

	# Action bar
	var is_asc_result: bool = (
		bool(v.get("is_ascension", false))
		or str(v.get("step_id", "")).strip_edges().to_lower() == TribulationRules.ASCENSION_STEP_ID
	)
	var cont_tip: String = (
		_t("ui.trib.continue_after_ascension_tip")
		if (survived and is_asc_result)
		else (_t("ui.trib.return_to_the_map") if survived else _t("ui.trib.proceed_to_the_life_ended_succession_view"))
	)
	var cont := _UI.btn(
		bar,
		_t("ui.map.continue"),
		func(): continue_requested.emit(survived),
		"ContinueAfterTribulation",
		&"CommitButton",
		Vector2.ZERO,
		cont_tip
	)
	cont.accessibility_name = _t("ui.trib.continue_after_heavenly_tribulation")
	if _primary_focus == null:
		_primary_focus = cont


func _wave_card(idx: int, w: Dictionary, wave_count: int) -> PanelContainer:
	var k: int = int(w.get("wave", idx + 1))
	var bid: String = str(w.get("boss_id", ""))
	var bname: String = _l10n_opt("tribulation_bosses", bid, "name", str(w.get("boss_name", bid if bid != "" else "?")))
	var mk: String = str(w.get("main_kind", ""))
	var cleared: bool = bool(w.get("cleared", false))
	var ending: String = str(w.get("ending", ""))
	var secs: float = float(w.get("seconds", 0.0))
	var hp_end: float = float(w.get("health_end", 0.0))
	var hp_max: float = float(w.get("health_max", 0.0))
	var qi_end: float = float(w.get("qi_end", 0.0))
	var qi_max: float = float(w.get("qi_max", 0.0))
	var layer: int = int(w.get("deciding_layer", -1))
	var m_eff: float = float(w.get("m_eff", 1.0))
	var m_capped: bool = bool(w.get("m_capped", false))
	var l_wave: Loc = _loc()
	var w_disp: Dictionary = w.duplicate()
	w_disp["boss_name"] = bname
	var header_text: String = format_wave_header(w_disp, wave_count, l_wave)
	var is_climax: bool = is_ascension_climax_wave(w)
	var card := _UI.panel(null, null, "WaveCard_%d" % k)
	var edge: Color = Color("#F5CC5C") if is_climax else RosewoodTheme.polarity_color(cleared, "paper")
	var card_bg: Color = Color("#181326") if is_climax else Illustrated.PAPER_TILE
	var card_ink: Color = Color("#FFF4D6") if is_climax else Illustrated.INK
	var card_sub_ink: Color = Color("#E5D1A4") if is_climax else Color(Illustrated.INK, 0.78)
	_UI.ctl(card, {"sb": Illustrated.box(card_bg, edge, 3 if is_climax else 2, 7.0, 4 if is_climax else 3), "sfh": Control.SIZE_EXPAND_FILL})
	var boss_tex: Texture2D = PortraitPicker.tribulation_texture(bid, wave_portrait_phase(w, 1))
	var col: VBoxContainer
	if boss_tex != null:
		var outer := _UI.hbox(card, 10, "", true)
		var med: Control = Illustrated.medallion(boss_tex, 56.0 if compact else 64.0, false, l_wave)
		med.name = "WaveBossPortrait_%d" % k
		_UI.ctl(med, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		outer.add_child(med)
		col = _UI.vbox(outer, 3, "", true)
	else:
		col = _UI.vbox(card, 3)
	if is_climax:
		var gate_bar := _UI.panel(
			col,
			_UI.sb(Color("#271B3B"), Color("#F5CC5C"), 1, 3, 8.0, 3.0),
			"HeavenlyGateBanner_%d" % k,
			true
		)
		var gate_row := _UI.hbox(gate_bar, 6, "", true)
		var gate_tex: Texture2D = UiSymbols.tex("medal_rank_1_gold")
		if gate_tex != null:
			var gic := _UI.tex_rect(gate_row, gate_tex, Vector2(16, 16))
			gic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			gic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(
			gate_row,
			_t_or(
				"ui.trib.heavenly_gate_banner",
				"HEAVENLY GATE CLIMAX — REALM BARRIER (THIÊN MÔN)",
				"CAO TRÀO THIÊN MÔN — CỬU THIÊN GIỚI BÍCH"
			),
			12,
			Color("#F8DC88"),
			&"HeadingLabel",
			"HeavenlyGateLabel_%d" % k,
			true
		)
	var top := _UI.hbox(col, 8)
	_UI.wlbl(top, header_text, 0, card_ink if is_climax else null, &"HeadingLabel", "WaveHeader_%d" % k, true)
	var st_box := _UI.hbox(top, 4)
	st_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var st_tex: Texture2D = UiSymbols.tex("sym_check_ok" if cleared else "sym_cross_no")
	if st_tex != null:
		var st_ic: TextureRect = _UI.tex_rect(st_box, st_tex, Vector2(16, 16))
		st_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		st_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.lbl(
		st_box,
		("✓ " + _t("ui.trib.cleared")) if cleared else ("✗ " + _t("ui.trib.failed")),
		0,
		(Color("#8DE8B0") if cleared else Color("#FF8A80")) if is_climax else RosewoodTheme.polarity_color(cleared, "paper"),
		false,
		&"RowLabel",
		"WaveStatus_%d" % k
	)

	# Health / Qi start-vs-end summary + compact visual gauges
	var hp_share: float = clampf(hp_end / hp_max, 0.0, 1.0) if hp_max > 0.0 else 0.0
	var qi_share: float = clampf(qi_end / qi_max, 0.0, 1.0) if qi_max > 0.0 else 0.0
	var hp_pct: String = format_pct(hp_share) if hp_max > 0.0 else "—"
	var qi_pct: String = format_pct(qi_share) if qi_max > 0.0 else "—"
	_UI.wlbl(
		col,
		_t(
			"ui.trib.ending_s_time_1f_s_hp_left_0f_0f_s_qi_left_0",
			{
				"p0": ending_label(ending, l_wave),
				"p1": "%.1f" % (secs),
				"p2": "%.0f" % (hp_end),
				"p3": "%.0f" % (hp_max),
				"p4": hp_pct,
				"p5": "%.0f" % (qi_end),
				"p6": "%.0f" % (qi_max),
				"p7": qi_pct,
				"p8": deciding_layer_label(layer, l_wave)
			}
		),
		0,
		card_ink if is_climax else null,
		&"",
		"WaveSummary_%d" % k
	)
	if hp_max > 0.0 or qi_max > 0.0:
		var bars_row := _UI.hbox(col, 10, "WaveVitalsRow_%d" % k, true)
		if hp_max > 0.0:
			var hp_tex: Texture2D = UiSymbols.tex("sym_hp")
			if hp_tex != null:
				var hp_ic: TextureRect = _UI.tex_rect(bars_row, hp_tex, Vector2(14, 14))
				hp_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				hp_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var hp_col: Color = (
				RosewoodTheme.semantic_good_paper()
				if hp_share >= 0.50
				else (Color("#9C6822") if hp_share >= 0.25 else RosewoodTheme.semantic_bad_paper())
			)
			var hp_bar: ProgressBar = Illustrated.gauge(hp_share, hp_col, 8.0)
			hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bars_row.add_child(hp_bar)
		if qi_max > 0.0:
			var qi_tex: Texture2D = UiSymbols.tex("sym_qi")
			if qi_tex != null:
				var qi_ic: TextureRect = _UI.tex_rect(bars_row, qi_tex, Vector2(14, 14))
				qi_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				qi_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var qi_bar: ProgressBar = Illustrated.gauge(qi_share, Color("#2B6E8C"), 8.0)
			qi_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			bars_row.add_child(qi_bar)
	var has_run_pb: bool = w.has("run_pb_charges")
	var run_rem: Dictionary = w.get("run_remaining", {}) if w.get("run_remaining") is Dictionary else {}
	if has_run_pb or not run_rem.is_empty():
		var tal_bits: PackedStringArray = []
		if has_run_pb:
			var max_pb: int = maxi(1, int(w.get("max_pb_charges", 3)))
			tal_bits.append(_t("ui.trib.phu_bao", {"p0": int(w.get("run_pb_charges", 0)), "p1": max_pb}))
		for slot_k in run_rem.keys():
			tal_bits.append("%s ×%d" % [str(slot_k), int(run_rem[slot_k])])
		var wtal_row := _UI.hbox(col, 5, "", true)
		var tal_tex: Texture2D = UiSymbols.tex("sym_talisman")
		if tal_tex != null:
			var tic: TextureRect = _UI.tex_rect(wtal_row, tal_tex, Vector2(15, 15))
			tic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			tic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_UI.wlbl(
			wtal_row,
			_t("ui.trib.carry_over_stock_after_wave", {"p0": " · ".join(tal_bits)}),
			12,
			Color("#5C4018"),
			&"",
			"WaveTalismans_%d" % k,
			true
		)
	var meta_row := _UI.hbox(col, 10)
	var meta_lbl := Label.new()
	var mk_txt: String = threat_label(mk, l_wave) if mk != "" else _t("ui.text_panel.unknown")
	var cap_txt: String = (" " + _t("ui.trib.capped_tag")) if m_capped else ""
	meta_lbl.text = _t("ui.trib.threat_pool_mult", {"p0": mk_txt, "p1": "%.2f" % (m_eff), "p2": cap_txt})
	_UI.ctl(meta_lbl, {"fc": card_sub_ink, "sfh": Control.SIZE_EXPAND_FILL})
	meta_row.add_child(meta_lbl)
	var watch := _UI.btn(meta_row, _t("ui.trib.watch_fight"), Callable(), "WatchFight_%d" % k)
	var combat_tex: Texture2D = UiSymbols.tex("status_combat")
	if combat_tex != null:
		watch.icon = combat_tex
		watch.add_theme_constant_override(&"icon_max_width", 16)
	watch.accessibility_name = _t("ui.trib.watch_fight_wave_of_against", {"p0": k, "p1": wave_count, "p2": bname})
	var log_n: int = Array(w.get("log_rows", [])).size()
	TooltipLayer.set_tip(
		watch,
		{
			"title": _t("ui.trib.watch_fight_wave", {"p0": k}),
			"fact": _t("ui.trib.s_log_rows", {"p0": bname, "p1": "%.1f" % (secs), "p2": log_n}),
			"summary": _t("ui.trib.opens_this_wave_s_recorded_combat_in_the_fig")
		}
	)
	var payload: Dictionary = _wave_replay_payload(idx, w_disp, wave_count, l_wave)
	watch.pressed.connect(func(): watch_fight_requested.emit(idx, payload))
	return card


static func _wave_replay_payload(idx: int, w: Dictionary, wave_count: int, loc: Loc = null) -> Dictionary:
	var out: Dictionary = {
		"wave_index": idx,
		"wave": int(w.get("wave", idx + 1)),
		"wave_count": wave_count,
		"header": format_wave_header(w, wave_count, loc),
		"boss_id": str(w.get("boss_id", "")),
		"boss_name": str(w.get("boss_name", "")),
		"main_kind": str(w.get("main_kind", "")),
		"fight_seed": int(w.get("fight_seed", 0)),
		"winner": str(w.get("winner", "")),
		"ending": str(w.get("ending", "")),
		"seconds": float(w.get("seconds", 0.0)),
		"start_h": float(w.get("start_h", 1.0)),
		"start_q": float(w.get("start_q", 1.0)),
		"health_end": float(w.get("health_end", 0.0)),
		"health_max": float(w.get("health_max", 0.0)),
		"qi_end": float(w.get("qi_end", 0.0)),
		"qi_max": float(w.get("qi_max", 0.0)),
		"deciding_layer": int(w.get("deciding_layer", -1)),
		"log_rows": Array(w.get("log_rows", [])).duplicate(),
	}
	if w.get("fight") is Dictionary:
		out["fight"] = (w.fight as Dictionary).duplicate(true)
	for tk_key in [
		"run_pb_charges",
		"max_pb_charges",
		"run_remaining",
		"talisman_usages",
		"phu_bao_charges_used",
		"blood_essence_hp_paid",
		"talisman_non_fire_reasons"
	]:
		if w.has(tk_key):
			out[tk_key] = w[tk_key].duplicate(true) if (w[tk_key] is Dictionary or w[tk_key] is Array) else w[tk_key]
	return out


func _build_survival_outcome(v: Dictionary, g: VBoxContainer) -> void:
	var is_asc_result: bool = (
		bool(v.get("is_ascension", false))
		or str(v.get("step_id", "")).strip_edges().to_lower() == TribulationRules.ASCENSION_STEP_ID
	)
	var box: VBoxContainer = section_in(
		g,
		"outcome",
		_t("ui.trib.ascension_ritual_title") if is_asc_result else _t("ui.trib.tribulation_survived_ascension_spoils"),
		true,
		"achievement_earned"
	)
	box.name = "TribulationOutcome"
	var banner := _UI.panel(box, Illustrated.box(Color("#1F3B28"), Illustrated.BRASS, 2, 10.0, 3), "SurvivalBanner", true)
	var b_row := _UI.hbox(banner, 10, "SurvivalBannerRow", true)
	var ach_tex: Texture2D = UiSymbols.tex("achievement_earned")
	if ach_tex != null:
		var a_ic: TextureRect = _UI.tex_rect(b_row, ach_tex, Vector2(36, 36))
		a_ic.name = "SurvivalCrestIcon"
		a_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		a_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var headline_txt: String = (
		_t_or(
			"ui.trib.ascension_victory_headline",
			"Nine Heavens Cleared! You Ascend to the Upper Realm.",
			"Cửu Thiên Khai Mở! Bạn chính thức Phi Thăng Thượng Giới."
		)
		if is_asc_result
		else _t(
			"ui.trib.all_waves_cleared_you_cross_into_the_next_re",
			{"p0": int(v.get("waves_cleared", v.get("wave_count", 3)))}
		)
	)
	var s_lbl := _UI.wlbl(
		b_row,
		headline_txt,
		0,
		Illustrated.BONE,
		&"TitleLabel",
		"AscensionVictoryHeadline" if is_asc_result else "",
		true
	)
	s_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bt_tex: Texture2D = UiSymbols.tex("sym_breakthrough")
	if bt_tex != null:
		var bt_ic: TextureRect = _UI.tex_rect(b_row, bt_tex, Vector2(32, 32))
		bt_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bt_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if is_asc_result:
		var asc_panel := _UI.panel(
			box, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 8.0, 3), "AscensionVictoryPanel", true
		)
		var acol := _UI.vbox(asc_panel, 6)
		_UI.wlbl(
			acol,
			_t_or(
				"ui.trib.ascension_victory_body",
				"Your mortal path culminates in glory at the pinnacle of heaven and earth. Your Ascension is inscribed in the Upper-Realm chronicle, and your Ascension karma bonus is secured for your lineage.",
				"Đạo đồ phàm trần viên mãn nơi đỉnh phong thiên địa. Đại lễ Phi Thăng được khắc ghi nơi thượng giới, đồng thời bảo toàn phần thưởng nghiệp lực phi thăng cho dòng tộc."
			),
			14,
			Illustrated.INK,
			&"RowLabel",
			"AscensionVictoryBody",
			true
		)
		var escrowed: Array = Array(v.get("ascension_heirlooms_escrowed", v.get("ascension_heirlooms", [])))
		var is_one_life: bool = str(v.get("playthrough_mode", "")).strip_edges().to_lower() == "one_life"
		if not is_one_life or not escrowed.is_empty():
			var esc_txt: String = (
				_t_or(
					"ui.trib.ascension_victory_escrow_count",
					"Continue Mode Escrow: {p0} Ascension heirloom(s) have been sealed into your lineage estate for the next successor.",
					"Ký gửi Chế độ Kế Thừa: {p0} bảo vật Phi Thăng đã được niêm phong vào kho gia bảo cho hậu duệ kế nhiệm.",
					{"p0": escrowed.size()}
				)
				if not escrowed.is_empty()
				else _t_or(
					"ui.trib.ascension_victory_escrow_note",
					"In Continue mode, your Ascension treasures are escrowed into the lineage heirloom pool for your next heir.",
					"Ở chế độ Kế Thừa, kỳ bảo Phi Thăng sẽ được ký gửi vào kho gia bảo cho hậu duệ kế nhiệm."
				)
			)
			var esc_row := _UI.hbox(acol, 6, "AscensionEscrowNote", true)
			var mark_ic_tex: Texture2D = UiSymbols.tex("sym_reward")
			if mark_ic_tex != null:
				var e_ic: TextureRect = _UI.tex_rect(esc_row, mark_ic_tex, Vector2(18, 18))
				e_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				e_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_UI.wlbl(esc_row, esc_txt, 13, RosewoodTheme.SEMANTIC_GOOD_PAPER, &"", "AscensionEscrowNoteLabel", true)
		return

	# Lasting Buff (per-step W budget, e.g. 40 W Step 1 / 60 W Step 2)
	var pend: Dictionary = v.get("pending_reward", {}) if v.get("pending_reward") is Dictionary else {}
	var buff: Dictionary = v.get("tempered_buff", {}) if v.get("tempered_buff") is Dictionary else {}
	if buff.is_empty() and pend.get("buff") is Dictionary:
		buff = pend.buff
	var buff_panel := _UI.panel(
		box, Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 8.0, 3), "TemperedBuffPanel", true
	)
	buff_panel.focus_mode = Control.FOCUS_ALL
	var bcol := _UI.vbox(buff_panel, 4)
	var bhead_row := _UI.hbox(bcol, 6, "", true)
	if bt_tex != null:
		var bi_ic: TextureRect = _UI.tex_rect(bhead_row, bt_tex, Vector2(20, 20))
		bi_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bi_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var btitle := Label.new()
	var buff_step_id: String = str(buff.get("step_id", pend.get("step_id", v.get("step_id", ""))))
	var buff_src: String = str(buff.get("source", "tribulation_tempered"))
	var buff_label: String = _l10n_opt(
		"tribulation_rules",
		buff_step_id,
		"tempered_buff_label",
		str(buff.get("label", _t("ui.char.thien_kiep_toi_luyen_tribulation_tempered")))
	)
	var budget_w: int = int(roundf(float(buff.get("budget_w", v.get("tempered_buff_w", 60.0)))))
	btitle.name = "TemperedBuffTitle"
	btitle.text = _t("ui.trib.lasting_buff_w", {"p0": buff_label, "p1": buff_src, "p2": budget_w})
	btitle.theme_type_variation = &"HeadingLabel"
	btitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bhead_row.add_child(btitle)
	_UI.filigree_rule(bcol, 8.0)
	var l_buff: Loc = _loc()
	var mod_lines: Array = []
	for raw_m in Array(buff.get("mods", [])):
		if raw_m is Dictionary:
			mod_lines.append(format_mod_line(raw_m as Dictionary, l_buff))
	var m_row := _UI.hbox(bcol, 6, "", true)
	var mark_tex: Texture2D = UiSymbols.tex("sym_dao_mark")
	if mark_tex != null:
		var mk_ic: TextureRect = _UI.tex_rect(m_row, mark_tex, Vector2(16, 16))
		mk_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mk_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m_lbl := _UI.wlbl(m_row, "", 0, RosewoodTheme.SEMANTIC_GOOD_PAPER, &"", "", true)
	m_lbl.text = (
		"  • " + _t("ui.trib.tribulation_tempered_active_for_the_rest_of")
		if mod_lines.is_empty()
		else "  • " + "   ·   ".join(mod_lines)
	)
	_UI.ctl(
		buff_panel,
		{
			"a11y": "%s: %s" % [btitle.text, ", ".join(mod_lines)],
			"tip":
			{
				"id": "tk_buff:" + buff_src,
				"title": buff_label,
				"fact": _t("ui.trib.buff_budget_fact", {"p0": buff_src, "p1": budget_w}),
				"summary": _t("ui.trib.permanent_sheet_modifier_line_carried_for_th"),
				"lines": mod_lines
			}
		}
	)

	# Reward Choice Picker (AC-TK-83)
	var choices: Array = Array(pend.get("choices", []))
	var claimed: bool = bool(v.get("reward_claimed", false))
	if choices.is_empty() and not claimed:
		choices = Array(v.get("reward_choices", []))
	var picker := _UI.vbox(box, 6, "RewardPicker")
	var pick_head := _UI.hbox(picker, 6)
	var rw_tex: Texture2D = UiSymbols.tex("sym_reward")
	if rw_tex != null:
		var rw_ic: TextureRect = _UI.tex_rect(pick_head, rw_tex, Vector2(16, 16))
		rw_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		rw_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.lbl(pick_head, _t("ui.trib.choose_one_tribulation_reward"), 0, null, false, &"RowLabel")
	if claimed:
		line(_t("ui.trib.tribulation_reward_claimed"), picker)
	elif choices.is_empty():
		line(_t("ui.trib.no_reward_choices_pending"), picker)
	else:
		var rgrid: GridContainer = Illustrated.grid(picker, 1 if compact else mini(3, choices.size()), 8)
		for i in choices.size():
			if not (choices[i] is Dictionary):
				continue
			var ch: Dictionary = choices[i] as Dictionary
			rgrid.add_child(_reward_choice_card(i, ch))


func _reward_choice_card(idx: int, ch: Dictionary) -> PanelContainer:
	var ch_boss_id: String = str(ch.get("boss_id", ""))
	var label: String = _l10n_opt(
		"tribulation_bosses",
		ch_boss_id,
		"reward_label",
		str(ch.get("label", ch.get("template", "Reward %d" % (idx + 1))))
	)
	var rkind: String = str(ch.get("kind", "item"))
	var rkind_lbl: String = reward_kind_label(rkind, _loc())
	var qty: int = int(ch.get("qty", 1))
	var rarity: int = int(ch.get("rarity", 1))
	var rar_col: Color = RosewoodTheme.rarity_bar_color(clampi(rarity - 1, 0, 5))
	var card_sb := _UI.sb(Illustrated.PAPER_TILE, rar_col, 2, 3, 8.0, 8.0, 1, Color(0.10, 0.06, 0.03, 0.14))
	var card := _UI.panel(null, card_sb, "RewardCard_%d" % idx, true)
	var col := _UI.vbox(card, 4)
	var top_row := _UI.hbox(col, 6, "", true)
	var rk_tex: Texture2D = UiSymbols.tex(_reward_kind_icon(rkind))
	if rk_tex != null:
		var fr := _UI.panel(top_row, _UI.sb(Color("#1A110B"), rar_col, 1, 3, 2.0, 2.0))
		fr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ric: TextureRect = _UI.tex_rect(fr, rk_tex, Vector2(22, 22))
		ric.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(top_row, "%d) %s" % [idx + 1, label], 0, null, &"HeadingLabel", "", true)
	var meta_row := _UI.hbox(col, 5, "", true)
	var star_tex: Texture2D = UiSymbols.tex("sym_rarity_star")
	if star_tex != null:
		var sic: TextureRect = _UI.tex_rect(meta_row, star_tex, Vector2(15, 15))
		sic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.lbl(
		meta_row,
		_t("ui.trib.qty_rarity", {"p0": rkind_lbl, "p1": qty, "p2": rarity}),
		0,
		RosewoodTheme.rarity_color_paper(clampi(rarity - 1, 0, 5))
	)
	var pick: Button = action_button(_t("ui.trib.choose_reward"), "choose_tribulation_reward", [idx], col)
	pick.name = "ChooseReward_%d" % idx
	pick.theme_type_variation = &"CommitButton"
	_UI.ctl(
		pick,
		{
			"a11y": _t("ui.trib.choose_reward_rarity", {"p0": idx + 1, "p1": label, "p2": rkind_lbl, "p3": rarity}),
			"tip":
			{
				"id": "tk_reward:%d" % idx,
				"title": label,
				"fact": _t("ui.trib.qty_rarity", {"p0": rkind_lbl, "p1": qty, "p2": rarity}),
				"summary": _t("ui.trib.claims_this_reward_into_your_inventory_you_m")
			}
		}
	)
	if _primary_focus == null and not pick.disabled:
		_primary_focus = pick
	return card


func _build_failure_outcome(v: Dictionary, g: VBoxContainer) -> void:
	var box: VBoxContainer = section_in(g, "outcome", _t("ui.trib.tribulation_failed"), true, "status_warn")
	box.name = "TribulationOutcome"
	var panel := _UI.panel(box, Illustrated.box(Illustrated.CINNABAR, Illustrated.BRASS, 2, 10.0, 3), "FailureSummary", true)
	var fatal_wave: int = int(v.get("fatal_wave", int(v.get("waves_cleared", 0)) + 1))
	var fb: Dictionary = v.get("fatal_boss", {}) if v.get("fatal_boss") is Dictionary else {}
	var fb_id: String = str(fb.get("id", ""))
	var waves: Array = Array(v.get("waves", []))
	var last_wave: Dictionary = (
		waves[-1] as Dictionary if (not waves.is_empty() and waves[-1] is Dictionary) else {}
	)
	var fb_tex: Texture2D = PortraitPicker.tribulation_texture(fb_id, wave_portrait_phase(last_wave, 2))
	var col: VBoxContainer
	if fb_tex != null:
		var frow := _UI.hbox(panel, 10, "", true)
		var fmed: Control = Illustrated.medallion(fb_tex, 56.0 if compact else 64.0, false, _loc())
		fmed.name = "FatalBossPortrait"
		_UI.ctl(fmed, {"sfv": Control.SIZE_SHRINK_CENTER, "mf": Control.MOUSE_FILTER_IGNORE})
		frow.add_child(fmed)
		col = _UI.vbox(frow, 4, "", true)
	else:
		col = _UI.vbox(panel, 4)
	var fb_name: String = _l10n_opt(
		"tribulation_bosses", fb_id, "name", str(fb.get("name", fb_id if fb_id != "" else "?"))
	)
	var fail_reason: String = str(v.get("fail_reason", "failed"))
	var last_layer: int = int(last_wave.get("deciding_layer", -1))
	var head_row := _UI.hbox(col, 8, "", true)
	var warn_tex: Texture2D = UiSymbols.tex("status_warn")
	if warn_tex != null:
		var wic: TextureRect = _UI.tex_rect(head_row, warn_tex, Vector2(26, 26))
		wic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		wic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_UI.wlbl(
		head_row,
		_t("ui.trib.fallen_under_heavenly_tribulation_on_wave_ag", {"p0": fatal_wave, "p1": fb_name}),
		0,
		Illustrated.BONE,
		&"TitleLabel",
		"FailureHeadline",
		true
	)
	var trib_tex: Texture2D = UiSymbols.tex("sym_tribulation")
	if trib_tex != null:
		var tic: TextureRect = _UI.tex_rect(head_row, trib_tex, Vector2(26, 26))
		tic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l_fail: Loc = _loc()
	_UI.wlbl(
		col,
		_t(
			"ui.trib.cause_tribulation_ending_s_deciding_layer_s",
			{
				"p0": ending_label(fail_reason, l_fail),
				"p1": deciding_layer_label(last_layer, l_fail),
				"p2": int(v.get("waves_cleared", 0)),
				"p3": int(v.get("wave_count", waves.size()))
			}
		),
		0,
		Illustrated.BONE,
		&"",
		"FailureDetail"
	)
	TooltipLayer.set_tip(
		panel,
		{
			"title": _t("ui.trib.tribulation_failure"),
			"fact": _t("ui.trib.wave", {"p0": fatal_wave, "p1": fb_name}),
			"summary": _t("ui.trib.losing_any_heavenly_tribulation_wave_kills_t")
		}
	)
