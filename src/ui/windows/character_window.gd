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

## The section keys in jump order: the illustrated layout's reading order (left column first, then the right, the
## công pháp cards, the insets two by two), which replaced character-sheet.md's list order on 2026-11-24.
const SECTIONS := ["talents", "cultivation", "traits", "roots", "vitals", "cong_phap", "formation", "combat", "dao_do", "gear", "crafts", "fate", "lifespan"]
## The tabs (the round-3 mock-up's tab row, user 2026-11-24): [key, title, its sections]. Overview holds the mock-up's
## page; a jump to a section on another tab opens that tab first. Interact exists only for another person.
const TABS := [["interact", "Interact", ["interact", "verbs"]], ["overview", "Overview", ["talents", "cultivation", "traits", "roots", "vitals", "cong_phap"]],
	["combat", "Combat", ["formation", "combat"]], ["equipment", "Equipment", ["dao_do", "gear", "crafts"]], ["fate", "Fate & life", ["fate", "lifespan"]]]
## Hán marks per element (a shape beside the colour; accessibility-requirements.md colour audit).
const ELEMENT_MARKS := {"kim": "金", "moc": "木", "thuy": "水", "hoa": "火", "tho": "土"}
## Concise tile labels for Vitals (full Hán-Việt labels & formulas stay in TooltipLayer).
const VITAL_SHORT_LABELS := {
	"health": "Health",
	"linh_luc": "Linh lực",
	"than_thuc": "Thần thức",
	"vitality": "Vitality",
	"dan_doc": "Pill toxicity",
	"backlash": "Heart demon",
}
## Tie kinds that map to hostile / friendly parchment link colours (Art Bible Section 4).
const HOSTILE_TIES := ["feud", "enmity"]
const FRIENDLY_TIES := ["friend", "kin", "master", "disciple", "dao_lu", "ket_nghia", "companion"]
## Roman numerals for tiered talent micro-badges (Art Bible s7.6).
const ROMAN_TIERS := ["", "I", "II", "III", "IV", "V"]
## Layout height threshold below which non-compact Overview trims portrait height (e.g. 125% scale at 1080p -> 864 px).
const MID_LAYOUT_H := 920.0
const _RefiningWindow = preload("res://src/ui/windows/refining_window.gd")
const PORTRAIT_H_FULL := 295.0
const PORTRAIT_H_MID := 236.0
const PORTRAIT_H_COMPACT := 114.0

static var _talent_tier_cache: Dictionary = {}   # trait id -> {tier_name_lower -> tier int} (injected via GameQuery/GameData)
static var _icon_fallback_cache: Dictionary = {} # path -> Texture2D (or null) for disk-loaded icons

## The lifespan share left under which the age line warns (hud.md lifespan_warn_share).
var lifespan_warn_share: float = 0.1
## Optional layout height override (<= 0 reads the viewport height); used by tests and layout callers.
var layout_h: float = 0.0

const BLIND_AUTO_ARM_HELPER := "Applies to Blind fights only; Foreseen & Ambush fights always start SAFE on Fight Preparation."
const GUARD_PRESETS := [
	{"id": "emergency", "label": "Emergency — Own Health <= 50%", "guard_spec": [{"read": "own.hp_share", "op": "<=", "value": 0.50}]},
	{"id": "desperate", "label": "Desperate — Own Health <= 30%", "guard_spec": [{"read": "own.hp_share", "op": "<=", "value": 0.30}]},
	{"id": "low_power", "label": "Low Power — Own Spiritual Power <= 50%", "guard_spec": [{"read": "own.qi_share", "op": "<=", "value": 0.50}]},
	{"id": "ward", "label": "Ward — Own Health <= 60%", "guard_spec": [{"read": "own.hp_share", "op": "<=", "value": 0.60}]},
	{"id": "finisher", "label": "Finisher — Foe Health <= 35%", "guard_spec": [{"read": "foe.hp_share", "op": "<=", "value": 0.35}]},
	{"id": "opener", "label": "Opener — Fight Time >= 0 s", "guard_spec": [{"read": "fight.time", "op": ">=", "value": 0.0}]},
]
const GUARD_READ_OPTIONS := [
	{"read": "own.hp_share", "label": "Own Health %", "is_pct": true, "step": 0.10, "min": 0.05, "max": 1.00},
	{"read": "own.qi_share", "label": "Own Spiritual Power %", "is_pct": true, "step": 0.10, "min": 0.05, "max": 1.00},
	{"read": "foe.hp_share", "label": "Foe Health %", "is_pct": true, "step": 0.10, "min": 0.05, "max": 1.00},
	{"read": "fight.time", "label": "Fight Time (s)", "is_pct": false, "step": 2.0, "min": 0.0, "max": 60.0},
	{"read": "own.cleansable", "label": "Cleansable Debuffs", "is_pct": false, "step": 1.0, "min": 1.0, "max": 10.0},
]

var _chooser_slot: Dictionary = {}   # the slot whose chooser is open ({slot, index}), {} when none
var _armed: bool = false             # the breakthrough confirm is armed
var _bt_use_talisman: bool = true    # Breakthrough Preview pha_canh toggle (defaults ON on first pill attempt)
var _bt_talisman_synced: bool = false
var _tk_pool_open: bool = false      # the tribulation boss pool preview is expanded inside Bottleneck
var _tab: String = "overview"        # the open tab (TABS)
var _trigger_held: bool = false      # a trigger already stepped a tab and has not been released
var _event_locked: bool = false      # an event waits (timed verbs lock); `locked` also covers look-only
var _active_verb: String = ""        # verb id whose inline picker / confirm panel is open ("" when none)
var _verb_params: Dictionary = {}    # in-progress parameter selections for _active_verb
var _armed_natal_outbound: Dictionary = {}   # {pid, verb, params, text} when selling/gifting Natal item
var _guard_inspector_open: bool = false      # collapsible Guard & Phù Bảo Inspector in CombatTab
var _inspected_talisman_key: String = ""     # "phu_bao" or combat template_id currently inspected
var _custom_guard_preds: Array = [{"read": "own.hp_share", "op": "<=", "value": 0.50}]
var _custom_guard_combinator: String = "AND"
var _formation_preset_slot: String = "foreseen"   # "foreseen" | "ambush" (guidance-layer.md Rule 6 / W6 dual diagram presets)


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
static func enrich_from_talismans(char_view: Dictionary, tal_view: Dictionary, pouch_view: Dictionary, inv_view: Dictionary = {}) -> Dictionary:
	if char_view.is_empty() or not bool(char_view.get("is_player", true)):
		return char_view
	var out: Dictionary = char_view.duplicate(true)
	var pouch: Dictionary = pouch_view.duplicate(true) if not pouch_view.is_empty() else Dictionary(tal_view.get("pouch", {})).duplicate(true)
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
			owned_combat.append({
				"template": str(t.get("id", "")),
				"name": str(t.get("name", t.get("id", ""))),
				"tier": best_tier,
				"owned_qty": best_qty,
				"element": str(t.get("element", "")),
				"slotted": slotted_set.has(str(t.get("id", ""))),
			})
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
		if (bool(it.get("is_phu_bao", false)) or str(it.get("template", "")) == "phu_bao") and iid != "" and iid != slotted_pb_id:
			owned_pbs.append({
				"item_id": iid,
				"name": str(it.get("name", "Talisman Treasure")),
				"tier": int(it.get("tier", 2)),
				"charges": int(it.get("charges", 3)),
				"max_charges": int(it.get("max_charges", 3)),
				"slotted": false,
			})
	pouch["owned_combat"] = owned_combat
	pouch["owned_phu_baos"] = owned_pbs
	pouch["realm_index"] = p_realm
	pouch["blocker"] = Dictionary(tal_view.get("blocker", {})).duplicate(true)
	out["talisman_pouch"] = pouch
	return out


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


## Formats a guard specification array into a single-line human summary.
static func format_guard_spec(guard_spec: Array, combinator: String = "AND", loc_override: Loc = null) -> String:
	var loc: Loc = loc_override if loc_override != null else HudReadouts.default_loc()
	if guard_spec.is_empty():
		return loc.t("ui.char.guard.none")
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
				parts.append("%s %s %d%%" % [loc.t("ui.char.guard.stat.own_hp"), op, roundi(val * 100.0)])
			"own_health_pct":
				parts.append("%s %s %d%%" % [loc.t("ui.char.guard.stat.own_hp"), op, roundi(val)])
			"own.qi_share":
				parts.append("%s %s %d%%" % [loc.t("ui.char.guard.stat.own_qi"), op, roundi(val * 100.0)])
			"own_qi_pct":
				parts.append("%s %s %d%%" % [loc.t("ui.char.guard.stat.own_qi"), op, roundi(val)])
			"foe.hp_share":
				parts.append("%s %s %d%%" % [loc.t("ui.char.guard.stat.foe_hp"), op, roundi(val * 100.0)])
			"foe_health_pct":
				parts.append("%s %s %d%%" % [loc.t("ui.char.guard.stat.foe_hp"), op, roundi(val)])
			"fight.time", "fight_time":
				parts.append("%s %s %.0f %s" % [loc.t("ui.char.guard.stat.fight_time"), op, val, loc.t("ui.char.guard.unit_s")])
			"own.cleansable":
				parts.append("%s %s %d" % [loc.t("ui.char.guard.stat.own_cleansable"), op, roundi(val)])
			_:
				parts.append("%s %s %.2f" % [rk, op, val])
	var comb_s: String = loc.t("ui.char.guard.comb_or") if combinator == "OR" else loc.t("ui.char.guard.comb_and")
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
		"kin": return _t("ui.char.tie_kind.kin")
		"master": return _t("ui.char.tie_kind.master")
		"disciple": return _t("ui.char.tie_kind.disciple")
		"ket_nghia": return _t("ui.char.tie_kind.ket_nghia")
		"dao_lu": return _t("ui.char.tie_kind.dao_lu")
		"companion": return _t("ui.char.tie_kind.companion")
		"friend": return _t("ui.char.tie_kind.friend")
		"rival": return _t("ui.char.tie_kind.rival")
		"debt": return _t("ui.char.tie_kind.debt")
		"enmity": return _t("ui.char.tie_kind.enmity")
		"feud": return _t("ui.char.tie_kind.feud")
	return _t_dyn(raw)


func _guard_preset_label(pid: String, fallback: String) -> String:
	match pid:
		"emergency": return _t("ui.char.guard.preset.emergency")
		"desperate": return _t("ui.char.guard.preset.desperate")
		"low_power": return _t("ui.char.guard.preset.low_power")
		"ward": return _t("ui.char.guard.preset.ward")
		"finisher": return _t("ui.char.guard.preset.finisher")
		"opener": return _t("ui.char.guard.preset.opener")
	return _t_dyn(fallback)


func _guard_read_label(rk: String, fallback: String) -> String:
	match rk:
		"own.hp_share": return _t("ui.char.guard.read.own_hp_share")
		"own.qi_share": return _t("ui.char.guard.read.own_qi_share")
		"foe.hp_share": return _t("ui.char.guard.read.foe_hp_share")
		"fight.time": return _t("ui.char.guard.read.fight_time")
		"own.cleansable": return _t("ui.char.guard.read.own_cleansable")
	return _t_dyn(fallback)


## Expands or collapses the CombatTab Guard & Phù Bảo Inspector (for UI interaction and tests).
func set_guard_inspector_open(open: bool, target_key: String = "") -> void:
	_guard_inspector_open = open
	if target_key != "":
		_inspected_talisman_key = target_key
	if not view.is_empty():
		_rebuild_keep("formation")
func tab() -> String:
	return _tab


## The verb id whose inline picker or confirm panel is currently open ("" when none; for tests).
func active_verb() -> String:
	return _active_verb


## Opens tab [param key] (a TABS key).
func open_tab(key: String) -> void:
	if key == _tab:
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
	for t in TABS:
		if str(t[0]) == key or Array(t[2]).has(key):
			return str(t[0])
	return ""


func jump_to(key: String) -> void:
	var norm_key: String = key.strip_edges().to_lower()
	var t: String = tab_of(norm_key)
	if t != "" and t != _tab:
		_tab = t
		super.show_view(view, "", _event_locked)
	super.jump_to(norm_key)


func kind() -> String:
	return "character"


func window_title(v: Dictionary) -> String:
	var who: String = _t("ui.map.character") if bool(v.get("is_player", true)) else str(v.get("name", _t("ui.map.person")))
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


## Clears cross-session character tab, chooser, verb picker, and confirm state on Load / New Game.
func reset_session() -> void:
	_chooser_slot.clear()
	_armed = false
	_bt_use_talisman = true
	_bt_talisman_synced = false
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
	_sel_node = 0
	_active_board = null
	super.reset_session()


func show_view(v: Dictionary, section: String, is_locked: bool) -> void:
	if v.get("id", "") != view.get("id", "-"):
		_chooser_slot = {}
		_armed = false
		_tk_pool_open = false
		_active_verb = ""
		_verb_params = {}
		_armed_natal_outbound = {}
		_bt_talisman_synced = false
		_guard_inspector_open = false
		_inspected_talisman_key = ""
		_tab = "overview" if bool(v.get("is_player", true)) else "interact"
	if section != "" and tab_of(section) != "":
		_tab = tab_of(section)
	super.show_view(v, section, is_locked)


func _build() -> void:
	var v: Dictionary = view
	if bool(v.get("gone", false)):
		line(_t("ui.char.this_window_s_subject_is_gone"))
		return
	var mid_h: bool = _is_mid_height()
	add_theme_constant_override("separation", 3 if compact else (4 if mid_h else 6))
	header.add_theme_constant_override("separation", 3 if compact else (4 if mid_h else 6))
	_build_header(v)
	var dead: bool = not bool(v.get("alive", true))
	_event_locked = locked
	locked = locked or dead or not bool(v.get("is_player", true))   # another person's sheet is look-only
	_build_tabs()
	var g: VBoxContainer = Illustrated.ground(body, 4 if compact else (5 if mid_h else 8))
	if compact and g.get_parent() is PanelContainer:
		(g.get_parent() as PanelContainer).add_theme_stylebox_override("panel", Illustrated.box(Illustrated.GROUND, Illustrated.BRASS_DIM, 1, 4.0, 3))
	elif mid_h and g.get_parent() is PanelContainer:
		var gsb := Illustrated.recess(Illustrated.GROUND, Illustrated.SEPIA, 1, 6.0, 2)
		gsb.content_margin_top = 4.0
		gsb.content_margin_bottom = 4.0
		(g.get_parent() as PanelContainer).add_theme_stylebox_override("panel", gsb)
	if _tab == "interact":
		_build_interact(v, g)
		return
	if _tab != "overview":
		var rest: GridContainer = Illustrated.grid(g, 1 if compact else 2, 10)
		match _tab:
			"combat":
				_build_combat(v, g)   # alone on its tab: the full width
			"equipment":
				_build_dao_do(v, rest)
				_build_gear(v, rest)
				_build_crafts(v, rest)
			"fate":
				_build_fate(v, rest)
				_build_lifespan(v, rest)
		_bar_buttons()
		return
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6 if compact else 10)
	g.add_child(top)
	# left: the portrait (top-cropped so heads never clip), the name plaque, the Thiên phú tiles
	var pw: float = 180.0 if compact else 270.0
	var ph: float = _portrait_height()
	var left := VBoxContainer.new()
	left.name = "LeftColumn"
	left.add_theme_constant_override("separation", 4 if compact else (5 if mid_h else 8))
	left.custom_minimum_size = Vector2(pw, 0)
	top.add_child(left)
	var portrait: Control = Illustrated.portrait_frame(PortraitPicker.texture_for(v.get("portrait", {})), Vector2(pw, ph), "?")
	portrait.name = "Portrait"
	left.add_child(portrait)
	var plq: PanelContainer = Illustrated.plaque(str(v.get("name", "")))
	plq.name = "NamePlaque"
	if compact:
		var psb := Illustrated.box(Color("#2A1A12"), Illustrated.BRASS, 1, 4.0, 2)
		psb.content_margin_top = 2.0
		psb.content_margin_bottom = 2.0
		plq.add_theme_stylebox_override("panel", psb)
		var pl: Label = plq.find_child("PlaqueLabel", true, false) as Label
		if pl != null:
			pl.add_theme_font_size_override("font_size", 15)
	left.add_child(plq)
	_build_talents(v, left)
	# right: standing and cultivation, traits, roots and vitals side by side, công pháp below
	var right := VBoxContainer.new()
	right.name = "RightColumn"
	right.add_theme_constant_override("separation", 4 if compact else (5 if mid_h else 8))
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(right)
	_build_cultivation(v, right)
	_build_traits(v, right)
	var mid := HBoxContainer.new()
	mid.name = "RootsAndVitals"
	mid.add_theme_constant_override("separation", 4 if compact else (6 if mid_h else 8))
	right.add_child(mid)
	_build_roots(v, mid)
	_build_vitals(v, mid)
	# the công pháp cards under them (the mock-up's right column)
	_build_cong_phap(v, right)
	_bar_buttons()


func _bar_buttons() -> void:
	if shows_other():
		_person_bar()
		return
	bar_open(_t("ui.beasts.inventory"), "inventory")
	bar_open(_t("ui.dao_do.ao_o"), "dao_do")
	bar_open(_t("ui.char.rankings"), "rankings")
	bar_open(_t("ui.fight.companions"), "beasts")


# Another person's action bar (person.md P5): Pin / Unpin, Relations, Practice fight, Travel there.
func _person_bar() -> void:
	var v: Dictionary = view
	var p: Dictionary = v.get("person", {})
	var pid: String = str(v.get("id", ""))
	var pin := Button.new()
	pin.name = "Pin"
	var on: bool = bool(v.get("pinned", false))
	pin.text = _t("ui.char.unpin") if on else _t("ui.char.pin")
	TooltipLayer.set_tip(pin, _t("ui.char.follow_this_person_in_the_outliner_where_the"))
	pin.pressed.connect(func(): action_requested.emit("person_pin", [pid, not on]))
	bar.add_child(pin)
	var rel := Button.new()
	rel.name = "Relations"
	rel.text = _t("ui.char.relations")
	TooltipLayer.set_tip(rel, _t("ui.char.your_relationships_page_filtered_to_this_per"))
	var pname: String = str(v.get("name", ""))
	rel.pressed.connect(func(): action_requested.emit("person_relations", [pname]))
	bar.add_child(rel)
	if bool(v.get("alive", true)) and not bool(p.get("is_beast", false)):
		var fight := Button.new()
		fight.name = "PracticeFight"
		fight.text = _t("ui.map.practice_fight")
		TooltipLayer.set_tip(fight, _t("ui.char.watch_a_practice_fight_with_this_person_on_t"))
		fight.pressed.connect(func(): action_requested.emit("person_fight", [pid]))
		bar.add_child(fight)
	if not bool(p.get("here", false)) and str(p.get("place_id", "")) != "" and bool(v.get("alive", true)):
		var travel := Button.new()
		travel.name = "TravelThere"
		travel.text = _t("ui.char.travel_there")
		var plid: String = str(p.place_id)
		travel.pressed.connect(func(): action_requested.emit("person_travel", [plid]))
		bar.add_child(travel)


# The Interact tab (person.md P3 Character and ties, Verbs, More): attitude and where, ties with portraits, recent
# history, and the verbs (only Greet runs; the rest say why not).
func _build_interact(v: Dictionary, g: Control) -> void:
	var p: Dictionary = v.get("person", {})
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10 if compact else 12)
	g.add_child(top)
	var pw: float = 140.0 if compact else 190.0
	var pf: Control = Illustrated.portrait_frame(PortraitPicker.texture_for(v.get("portrait", {})), Vector2(pw, pw * 1.2), "")
	pf.name = "Portrait"
	pf.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(pf)
	var who: VBoxContainer = section_in(top, "interact", _t("ui.char.who_they_are"))
	var realm := Label.new()
	realm.text = str(v.get("realm_label", ""))
	realm.theme_type_variation = &"HeadingLabel" if compact else &"TitleLabel"
	who.add_child(realm)
	var arch_s: String = _localize_archetype(str(p.get("archetype", "")))
	line(_standing_rest(v) + ((" · " + arch_s) if arch_s != "" else ""), who)
	var att: String = _t("ui.sect.gate_not_met") if not bool(p.get("met", false)) else "%s %+d" % [str(p.get("band", "")), int(p.get("attitude", 0))]
	row(_t("ui.char.attitude"), att, null, who)
	row(_t("ui.char.where"), str(p.get("place", "")) + ("  (" + _t("ui.map.here") + ")" if bool(p.get("here", false)) else ""), null, who)
	row(_t("ui.outliner.home"), str(p.get("home", "")) if str(p.get("home", "")) != "" else _t("ui.fight.none"), null, who)
	var ts: Array = Array(v.get("traits", []))
	if not ts.is_empty():
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 6)
		flow.add_theme_constant_override("v_separation", 6)
		who.add_child(flow)
		for t in ts:
			flow.add_child(_trait_chip(t, 36.0 if compact else 44.0))
	var cols: GridContainer = Illustrated.grid(g, 1 if compact else 2, 8)
	var ties_box: VBoxContainer = Illustrated.inset(cols, _t("ui.char.ties"))
	ties_box.name = "TiesBox"
	var ties: Array = Array(p.get("ties", []))
	if ties.is_empty():
		line(_t("ui.fight.none"), ties_box)
	for t in ties:
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 8)
		r.add_child(Illustrated.medallion(PortraitPicker.texture_for(t.get("portrait", {})), 34.0))
		var kinds: Array = Array(t.kinds)
		var l := Label.new()
		l.text = ", ".join(kinds.map(func(k): return _localize_tie_kind(str(k)))) + ":"
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(l)
		var b := LinkButton.new()
		b.name = "TieLink_" + str(t.partner_id)
		b.text = str(t.partner)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		_apply_paper_person_link(b, _tie_link_variant(kinds))
		var tid: String = str(t.partner_id)
		b.pressed.connect(func(): open_requested.emit("person", tid, ""))
		r.add_child(b)
		ties_box.add_child(r)
	var hist_box: VBoxContainer = Illustrated.inset(cols, _t("ui.char.recent_history"))
	var hist: Array = Array(p.get("history", []))
	if hist.is_empty():
		line(_t("ui.fight.none"), hist_box)
	for i in hist.size():
		if i > 0:
			var div := ColorRect.new()
			div.color = Color(Illustrated.BRASS_DIM, 0.32)
			div.custom_minimum_size = Vector2(0, 1)
			hist_box.add_child(div)
		var hl: Label = line("• " + str(hist[i]), hist_box)
		hl.add_theme_font_size_override("font_size", 14)
	# Live NPC Interaction & Dialogue (#30) + 19 Trait verb: hooks grouped panel (person.md P3, AC-NI-27).
	var verbs_heading: String = _t("ui.char.verbs") + (("  ·  " + _t("ui.char.look_only_an_event_waits")) if _event_locked else "")
	var vb: VBoxContainer = section_in(g, "verbs", verbs_heading)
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
			var manage_btn := Button.new()
			manage_btn.name = "ManageInCompanions"
			manage_btn.text = _t("ui.char.manage_in_companions")
			manage_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
			TooltipLayer.set_tip(manage_btn, {"title": _t("ui.fight.companions"), "summary": _t("ui.char.open_this_spirit_beast_in_the_companions_win")})
			manage_btn.pressed.connect(func(): open_requested.emit("beasts", bid, "beasts"))
			vb.add_child(manage_btn)
		_person_bar()
		return
	var v_block: Dictionary = Dictionary(p.get("verbs", {}))
	var used_cnt: int = int(v_block.get("interactions_used", 0))
	var max_cnt: int = int(v_block.get("interactions_max", 2))
	var focus_used: float = float(v_block.get("season_time_used", 0.0))
	var focus_pct: int = int(v_block.get("focus_yield_pct", int(roundf(clampf(1.0 - focus_used, 0.0, 1.0) * 100.0))))

	var meta_row := HBoxContainer.new()
	meta_row.name = "VerbsMeta"
	meta_row.add_theme_constant_override("separation", 14)
	vb.add_child(meta_row)
	var cnt_lbl := Label.new()
	cnt_lbl.name = "InteractionsCounter"
	cnt_lbl.text = _t("ui.char.interactions_this_season", {"p0": used_cnt, "p1": max_cnt})
	cnt_lbl.theme_type_variation = &"RowLabel"
	meta_row.add_child(cnt_lbl)
	if focus_used > 0.0 or focus_pct < 100:
		var fy_lbl := Label.new()
		fy_lbl.name = "FocusYieldLabel"
		fy_lbl.text = _t("ui.char.season_focus_left", {"p0": focus_pct})
		fy_lbl.theme_type_variation = &"RowLabel"
		fy_lbl.add_theme_color_override("font_color", Color("#9A5B00"))
		TooltipLayer.set_tip(fy_lbl, {
			"title": _t("ui.char.season_focus_yield"),
			"fact": _t("ui.char.remaining_season_spent", {"p0": focus_pct, "p1": ("%.2f" % (focus_used))}),
			"summary": _t("ui.char.timed_interactions_tax_this_season_s_focus_y"),
		})
		meta_row.add_child(fy_lbl)

	var open_loans: Array = Array(v_block.get("open_loans", p.get("loans", [])))
	var npc_flags: Array = Array(v_block.get("flags", p.get("flags", [])))
	if not open_loans.is_empty() or not npc_flags.is_empty():
		var fl_box := VBoxContainer.new()
		fl_box.name = "NpcFlagsLoans"
		fl_box.add_theme_constant_override("separation", 3)
		vb.add_child(fl_box)
		for loan in open_loans:
			if not (loan is Dictionary):
				continue
			var ld: Dictionary = loan as Dictionary
			var l_lbl := Label.new()
			l_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			if str(ld.get("status", "")) == "overdue":
				l_lbl.text = _t("ui.char.overdue_loan_linh_thach", {"p0": int(ld.get("amount", 0))})
				l_lbl.add_theme_color_override("font_color", Illustrated.CINNABAR)
			else:
				l_lbl.text = _t("ui.char.open_loan_linh_thach_due_in_season_s", {"p0": int(ld.get("amount", 0)), "p1": maxi(0, int(ld.get("seasons_left", 0)))})
			fl_box.add_child(l_lbl)
		if not npc_flags.is_empty():
			var flag_labels: Array = []
			for fl in npc_flags:
				if fl is Dictionary:
					flag_labels.append(str((fl as Dictionary).get("label", (fl as Dictionary).get("key", ""))))
				else:
					flag_labels.append(str(fl))
			var f_lbl := Label.new()
			f_lbl.name = "RememberedFlags"
			f_lbl.text = _t("ui.char.remembered", {"p0": ", ".join(flag_labels)})
			f_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			f_lbl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.78))
			fl_box.add_child(f_lbl)

	if not here:
		line(_t("ui.char.not_here_travel_there_to_interact", {"p0": str(p.get("place", "?"))}), vb)
		_person_bar()
		return

	var groups: Array = Array(v_block.get("groups", []))
	# Graceful fallback for synthetic views lacking a GameQuery.person_verbs payload.
	if groups.is_empty():
		groups = [{
			"id": "social",
			"label": "Social",
			"verbs": [{
				"id": "greet", "name": "Greet", "name_vi": "Hàn huyên", "group": "social",
				"trait_hook": "", "source_trait": "", "source_trait_name": "", "side": "",
				"time": 0.0, "cooldown_left": 0, "greyed": false, "grey_reason": "",
				"disabled": false, "disabled_reason": "", "will_accept": true, "always_accept": true,
				"score": 0.0, "score_parts": [], "confirm": false, "param_kind": "",
				"f7_warning": "", "threat_chance": -1.0, "loan_max": 0, "wager_max": 0, "options": [],
			}],
		}]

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
		var gbox := VBoxContainer.new()
		gbox.name = "VerbGroup_" + gid
		gbox.add_theme_constant_override("separation", 4)
		vb.add_child(gbox)
		var gh := Label.new()
		gh.name = "VerbGroupHeader_" + gid
		gh.text = _t_dyn(glabel).to_upper()
		gh.theme_type_variation = &"RowLabel"
		gbox.add_child(gh)

		for raw_vd in grp_verbs:
			if not (raw_vd is Dictionary):
				continue
			var vd: Dictionary = raw_vd as Dictionary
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
	var dis_reason: String = str(vd.get("grey_reason", "")) if is_greyed else str(vd.get("disabled_reason", ""))
	if not is_disabled and _event_locked and v_time > 0.0:
		is_disabled = true
		dis_reason = _t("ui.char.an_event_is_waiting")

	var row_wrap := VBoxContainer.new()
	row_wrap.name = "VerbRow_" + vid
	row_wrap.add_theme_constant_override("separation", 4)
	parent.add_child(row_wrap)

	var line_h := HBoxContainer.new()
	line_h.custom_minimum_size = Vector2(0, 32)
	line_h.add_theme_constant_override("separation", 8)
	row_wrap.add_child(line_h)

	var status_text: String = _verb_status_text(vd, is_greyed, is_disabled, dis_reason)
	var time_text: String = (_t("ui.char.season_focus", {"p0": ("%.2f" % (v_time)), "p1": int(roundf(v_time * 100.0))})) if v_time > 0.0 else _t("ui.char.free")
	var f7_warn: String = str(vd.get("f7_warning", ""))
	var tip: Dictionary = _verb_tooltip(vd, disp, is_greyed, is_disabled, dis_reason, time_text)

	var b := Button.new()
	b.name = "Verb_" + vid
	b.text = disp
	b.custom_minimum_size = Vector2(0, 32)
	b.disabled = is_disabled
	if not is_disabled and (bool(vd.get("always_accept", false)) or bool(vd.get("will_accept", false))):
		b.theme_type_variation = &"CommitButton"
	b.accessibility_name = "%s, %s, %s%s" % [disp, status_text, time_text, ((", " + f7_warn) if f7_warn != "" else "")]
	TooltipLayer.set_tip(b, tip)
	var vd_copy: Dictionary = vd.duplicate(true)
	b.pressed.connect(func(): _on_verb_pressed(pid, vd_copy, v_block))
	line_h.add_child(b)

	var thook: String = str(vd.get("trait_hook", ""))
	if thook != "":
		var tname: String = str(vd.get("source_trait_name", vd.get("source_trait", "")))
		var tside: String = str(vd.get("side", ""))
		var badge := PanelContainer.new()
		badge.name = "TraitBadge_" + vid
		badge.add_theme_stylebox_override("panel", Illustrated.box(Color("#3A2718"), Illustrated.BRASS, 1, 3.0, 2))
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bl := Label.new()
		bl.text = "[Trait: %s]" % tname
		bl.add_theme_color_override("font_color", Illustrated.BONE)
		bl.add_theme_font_size_override("font_size", 13)
		badge.add_child(bl)
		TooltipLayer.set_tip(badge, {
			"title": _t("ui.char.trait_interaction", {"p0": tname}),
			"fact": _t("ui.char.side", {"p0": tside}) if tside != "" else "",
			"summary": _t("ui.char.unlocked_by", {"p0": tname, "p1": thook}),
		})
		line_h.add_child(badge)

	var st_lbl := Label.new()
	st_lbl.name = "VerbStatus_" + vid
	st_lbl.text = status_text
	st_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	st_lbl.focus_mode = Control.FOCUS_ALL if is_disabled else Control.FOCUS_NONE
	st_lbl.accessibility_name = "%s: %s" % [disp, status_text]
	if is_greyed or is_disabled:
		st_lbl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.58))
	elif bool(vd.get("always_accept", false)) or bool(vd.get("will_accept", false)):
		st_lbl.add_theme_color_override("font_color", Color("#1F5E2E"))
	elif vid == "threaten":
		st_lbl.add_theme_color_override("font_color", Illustrated.CINNABAR)
	else:
		st_lbl.add_theme_color_override("font_color", Illustrated.CINNABAR)
	TooltipLayer.set_tip(st_lbl, tip)
	line_h.add_child(st_lbl)

	var cost_lbl := Label.new()
	cost_lbl.name = "VerbCost_" + vid
	cost_lbl.text = time_text
	cost_lbl.add_theme_color_override("font_color", Color("#8A4F00") if v_time > 0.0 else Color(Illustrated.INK, 0.65))
	TooltipLayer.set_tip(cost_lbl, tip)
	line_h.add_child(cost_lbl)

	if f7_warn != "":
		var fw := Label.new()
		fw.name = "VerbF7_" + vid
		fw.text = "[!] " + f7_warn
		fw.add_theme_color_override("font_color", Color("#9A5B00"))
		fw.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row_wrap.add_child(fw)

	if _active_verb == vid and not is_disabled:
		_build_verb_panel(pid, vd, v_block, row_wrap)
	return b


func _verb_status_text(vd: Dictionary, is_greyed: bool, is_disabled: bool, dis_reason: String) -> String:
	var vid: String = str(vd.get("id", ""))
	if is_greyed:
		return "[Locked] " + (dis_reason if dis_reason != "" else _t("ui.char.requirements_not_met"))
	if is_disabled:
		return "[Locked] " + (dis_reason if dis_reason != "" else _t("ui.centre.unavailable"))
	if vid == "threaten" and float(vd.get("threat_chance", -1.0)) >= 0.0:
		return "◆ %d%% %s" % [int(roundf(float(vd.threat_chance) * 100.0)), _t("ui.char.odds")]
	if bool(vd.get("always_accept", false)):
		return "✓ " + _t("ui.char.will_accept")
	var sc: int = int(roundf(float(vd.get("score", 0.0))))
	if bool(vd.get("will_accept", false)):
		return "✓ " + _t("ui.char.will_accept_2", {"p0": ("%+d" % (sc))})
	return "✗ " + _t("ui.char.won_t_accept", {"p0": ("%+d" % (sc))})


func _verb_tooltip(vd: Dictionary, disp: String, is_greyed: bool, is_disabled: bool, dis_reason: String, time_text: String) -> Dictionary:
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
		fact = _t("ui.char.will_accept_s", {"p0": ("%+d" % (int(roundf(sc))))})
	else:
		fact = _t("ui.char.won_t_accept_s", {"p0": ("%+d" % (int(roundf(sc))))})

	var summary_parts: Array = []
	if dis_reason != "" and (is_greyed or is_disabled):
		summary_parts.append(dis_reason)
	if str(vd.get("f7_warning", "")) != "":
		summary_parts.append(str(vd.f7_warning))
	if str(vd.get("trait_hook", "")) != "":
		summary_parts.append(_t("ui.char.unlocked_by_trait", {"p0": str(vd.get("source_trait_name", vd.get("source_trait", ""))), "p1": str(vd.get("side", ""))}))
	summary_parts.append(_t("ui.char.cost", {"p0": time_text}))

	var bd_lines: Array = []
	for raw_p in Array(vd.get("score_parts", [])):
		if raw_p is Dictionary:
			var pd: Dictionary = raw_p as Dictionary
			var val: float = float(pd.get("value", 0.0))
			bd_lines.append("%s: %+.1f" % [str(pd.get("label", pd.get("key", ""))), val])
	if not bd_lines.is_empty():
		bd_lines.append("Total score: %+.1f" % sc)

	return {
		"id": "verb:" + vid,
		"title": disp,
		"fact": fact,
		"summary": " · ".join(summary_parts),
		"lines": bd_lines,
	}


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
		"curio":
			return {"item_id": str((opts[0] as Dictionary).get("id", "")) if not opts.is_empty() else ""}
		"wager":
			return {"stake": maxi(1, int(vd.get("wager_max", 0)))}
	return {}


func _build_verb_panel(pid: String, vd: Dictionary, v_block: Dictionary, parent: Control) -> void:
	var vid: String = str(vd.get("id", ""))
	var pkind: String = str(vd.get("param_kind", ""))
	var panel := PanelContainer.new()
	panel.name = "VerbPanel_" + vid
	panel.add_theme_stylebox_override("panel", Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 8.0, 2))
	parent.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)

	var opts: Array = Array(vd.get("options", []))
	var can_confirm: bool = true

	match pkind:
		"gift":
			var p_stones: int = int(v_block.get("player_stones", 0))
			var presets: Array = Array(v_block.get("gift_presets", [{"stones": 50, "delta": 0}, {"stones": 100, "delta": 0}, {"stones": 300, "delta": 0}]))
			var cur_stones: int = int(_verb_params.get("stones", 0))
			var cur_item: String = str(_verb_params.get("item_id", ""))
			var st_head := Label.new()
			st_head.text = _t("ui.char.gift_spirit_stones_you_hold_linh_thach", {"p0": p_stones})
			st_head.theme_type_variation = &"RowLabel"
			col.add_child(st_head)
			var prow := HFlowContainer.new()
			prow.add_theme_constant_override("h_separation", 6)
			col.add_child(prow)
			for pr_rec in presets:
				if not (pr_rec is Dictionary):
					continue
				var amt: int = int((pr_rec as Dictionary).get("stones", 0))
				var dlt: int = int((pr_rec as Dictionary).get("delta", 0))
				var pb := Button.new()
				pb.name = "GiftPreset_%d" % amt
				pb.toggle_mode = true
				pb.button_pressed = (cur_item == "" and cur_stones == amt)
				pb.disabled = p_stones < amt
				pb.text = "%d LT (+%d att)" % [amt, dlt] if dlt > 0 else "%d LT" % amt
				pb.pressed.connect(func():
					_verb_params = {"stones": amt}
					_rebuild_keep("verbs"))
				prow.add_child(pb)
			var step_row := HBoxContainer.new()
			step_row.add_theme_constant_override("separation", 6)
			col.add_child(step_row)
			var dec := Button.new()
			dec.name = "GiftDec"
			dec.text = "−10"
			dec.disabled = p_stones <= 0 or (cur_item == "" and cur_stones <= 0)
			dec.pressed.connect(func():
				_verb_params = {"stones": maxi(0, cur_stones - 10)}
				_rebuild_keep("verbs"))
			step_row.add_child(dec)
			var amt_lbl := Label.new()
			amt_lbl.name = "GiftAmountLabel"
			amt_lbl.text = (_t("ui.char.selected_linh_thach", {"p0": cur_stones})) if cur_item == "" else _t("ui.char.selected_item", {"p0": cur_item})
			step_row.add_child(amt_lbl)
			var inc := Button.new()
			inc.name = "GiftInc"
			inc.text = "+10"
			inc.disabled = p_stones <= 0 or (cur_item == "" and cur_stones >= p_stones)
			inc.pressed.connect(func():
				_verb_params = {"stones": mini(p_stones, cur_stones + 10)}
				_rebuild_keep("verbs"))
			step_row.add_child(inc)

			var gitems: Array = Array(v_block.get("giftable_items", opts))
			var p_natal_id: String = str(v_block.get("player_natal_item_id", ""))
			var p_natal_s: int = int(v_block.get("player_natal_seasons", 0))
			var p_natal_pct: float = float(v_block.get("player_natal_bonus_pct", 0.0))
			var selected_gift_guard: Dictionary = {}
			if not gitems.is_empty():
				var ih := Label.new()
				ih.text = _t("ui.char.or_gift_an_unequipped_item")
				ih.theme_type_variation = &"RowLabel"
				col.add_child(ih)
				for it in gitems:
					if not (it is Dictionary):
						continue
					var itd: Dictionary = it as Dictionary
					var iid: String = str(itd.get("id", ""))
					var g_guard: Dictionary = _RefiningWindow.check_outbound_item_guard(itd, p_natal_id, p_natal_s, p_natal_pct, "give")
					var ib := Button.new()
					ib.name = "GiftItem_" + iid
					ib.toggle_mode = true
					ib.button_pressed = (cur_item == iid) and not bool(g_guard.blocked)
					ib.alignment = HORIZONTAL_ALIGNMENT_LEFT
					var pd: int = int(itd.get("predicted_delta", 0))
					if bool(g_guard.blocked):
						ib.disabled = true
						ib.text = "%s (Bound)" % str(itd.get("name", iid))
						ib.accessibility_name = "%s: %s" % [str(itd.get("name", iid)), str(g_guard.reason)]
						TooltipLayer.set_tip(ib, {"title": str(itd.get("name", iid)), "summary": str(g_guard.reason)})
					else:
						ib.text = "%s (val %d%s)" % [str(itd.get("name", iid)), int(itd.get("value", 0)), (", +%d att" % pd) if pd > 0 else ""]
						if cur_item == iid:
							selected_gift_guard = g_guard
						ib.pressed.connect(func():
							_verb_params = {"item_id": iid}
							_armed_natal_outbound = {}
							_rebuild_keep("verbs"))
					col.add_child(ib)
			if bool(selected_gift_guard.get("needs_confirm", false)):
				var gwarn := Label.new()
				gwarn.name = "GiftNatalConfirmNotice"
				gwarn.text = str(selected_gift_guard.confirm_text)
				gwarn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				gwarn.add_theme_color_override("font_color", Illustrated.CINNABAR)
				col.add_child(gwarn)
			can_confirm = (cur_item != "" and not bool(selected_gift_guard.get("blocked", false))) or (cur_item == "" and cur_stones <= p_stones)
		"lesson":
			var chosen_l: String = str(_verb_params.get("lesson", "insight"))
			var lh := Label.new()
			lh.text = _t("ui.char.choose_lesson_spends_0_25_season_focus")
			lh.theme_type_variation = &"RowLabel"
			col.add_child(lh)
			for o in opts:
				if not (o is Dictionary):
					continue
				var od: Dictionary = o as Dictionary
				var oid: String = str(od.get("id", ""))
				var ob := Button.new()
				ob.name = "LessonOpt_" + oid.replace(":", "_")
				ob.toggle_mode = true
				ob.button_pressed = (chosen_l == oid)
				ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
				ob.text = str(od.get("label", oid))
				ob.pressed.connect(func():
					_verb_params = {"lesson": oid}
					_rebuild_keep("verbs"))
				col.add_child(ob)
		"help":
			var cur_sub: String = str(_verb_params.get("sub", "loan"))
			var lmax: int = int(vd.get("loan_max", 0))
			var cur_amt: int = clampi(int(_verb_params.get("amount", lmax)), 0, lmax)
			var hrow := HFlowContainer.new()
			hrow.add_theme_constant_override("h_separation", 6)
			col.add_child(hrow)
			for o in opts:
				if not (o is Dictionary):
					continue
				var od: Dictionary = o as Dictionary
				var sid: String = str(od.get("id", ""))
				var sb := Button.new()
				sb.name = "HelpSub_" + sid
				sb.toggle_mode = true
				sb.button_pressed = (cur_sub == sid)
				sb.text = str(od.get("label", sid))
				sb.pressed.connect(func():
					if sid == "loan":
						_verb_params = {"sub": "loan", "amount": lmax}
					else:
						_verb_params = {"sub": sid}
					_rebuild_keep("verbs"))
				hrow.add_child(sb)
			if cur_sub == "loan":
				if lmax <= 0:
					line(_t("ui.char.they_have_nothing_to_lend"), col)
					can_confirm = false
				else:
					var lrow := HBoxContainer.new()
					lrow.add_theme_constant_override("separation", 6)
					col.add_child(lrow)
					var ldec := Button.new()
					ldec.name = "LoanDec"
					ldec.text = "−10"
					ldec.disabled = cur_amt <= 1
					ldec.pressed.connect(func():
						_verb_params = {"sub": "loan", "amount": maxi(1, cur_amt - 10)}
						_rebuild_keep("verbs"))
					lrow.add_child(ldec)
					var llbl := Label.new()
					llbl.name = "LoanAmountLabel"
					llbl.text = _t("ui.char.borrow_linh_thach", {"p0": cur_amt, "p1": lmax})
					lrow.add_child(llbl)
					var linc := Button.new()
					linc.name = "LoanInc"
					linc.text = "+10"
					linc.disabled = cur_amt >= lmax
					linc.pressed.connect(func():
						_verb_params = {"sub": "loan", "amount": mini(lmax, cur_amt + 10)}
						_rebuild_keep("verbs"))
					lrow.add_child(linc)
		"person":
			var ah := Label.new()
			ah.text = _t("ui.char.ask_about_whom")
			ah.theme_type_variation = &"RowLabel"
			col.add_child(ah)
			for o in opts:
				if not (o is Dictionary):
					continue
				var od: Dictionary = o as Dictionary
				var tid: String = str(od.get("id", ""))
				var pb := Button.new()
				pb.name = "AboutPerson_" + tid
				pb.alignment = HORIZONTAL_ALIGNMENT_LEFT
				pb.text = str(od.get("name", tid))
				pb.pressed.connect(func():
					_active_verb = ""
					_verb_params = {}
					action_requested.emit("person_verb", [pid, vid, {"target_id": tid}]))
				col.add_child(pb)
			var cancel_p := Button.new()
			cancel_p.name = "CancelVerb_" + vid
			cancel_p.text = _t("ui.dao_do.cancel")
			cancel_p.pressed.connect(func(): cancel_inline())
			col.add_child(cancel_p)
			return
		"trade":
			var p_stones_t: int = int(v_block.get("player_stones", 0))
			var n_stones_t: int = int(v_block.get("npc_stones", 0))
			var tr_prev: Dictionary = Dictionary(v_block.get("trade_preview", {}))
			var trade_cols: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
			trade_cols.add_theme_constant_override("separation", 10)
			col.add_child(trade_cols)
			var buy_col := VBoxContainer.new()
			buy_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			trade_cols.add_child(buy_col)
			var bh := Label.new()
			bh.text = _t("ui.char.buy_your_stones", {"p0": p_stones_t})
			bh.theme_type_variation = &"RowLabel"
			buy_col.add_child(bh)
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
					var lkl := Label.new()
					lkl.name = "TradeLocked_" + biid
					lkl.text = "[Locked] %s (%s %s)" % [str(bd_it.get("name", biid)), _t("ui.char.needs"), str(bd_it.get("band_needed", "friendly"))]
					lkl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.58))
					buy_col.add_child(lkl)
				else:
					var price: int = int(bd_it.get("price", 0))
					var bb := Button.new()
					bb.name = "TradeBuy_" + biid
					bb.alignment = HORIZONTAL_ALIGNMENT_LEFT
					bb.text = _t("ui.char.buy_lt", {"p0": str(bd_it.get("name", biid)), "p1": price})
					bb.disabled = p_stones_t < price
					bb.pressed.connect(func():
						action_requested.emit("person_verb", [pid, "trade", {"trade_action": "buy", "item_id": biid}]))
					buy_col.add_child(bb)

			var sell_col := VBoxContainer.new()
			sell_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			trade_cols.add_child(sell_col)
			var sh_lbl := Label.new()
			sh_lbl.text = _t("ui.char.sell_their_purse", {"p0": n_stones_t})
			sh_lbl.theme_type_variation = &"RowLabel"
			sell_col.add_child(sh_lbl)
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
				var s_guard: Dictionary = _RefiningWindow.check_outbound_item_guard(sd_it, t_natal_id, t_natal_s, t_natal_pct, "sell")
				var sb := Button.new()
				sb.name = "TradeSell_" + siid
				sb.alignment = HORIZONTAL_ALIGNMENT_LEFT
				if bool(s_guard.blocked):
					sb.text = "%s (Bound)" % str(sd_it.get("name", siid))
					sb.disabled = true
					sb.accessibility_name = "%s: %s" % [str(sd_it.get("name", siid)), str(s_guard.reason)]
					TooltipLayer.set_tip(sb, {"title": str(sd_it.get("name", siid)), "summary": str(s_guard.reason)})
				else:
					sb.text = _t("ui.char.sell_lt", {"p0": str(sd_it.get("name", siid)), "p1": sprice})
					sb.disabled = n_stones_t < sprice or sprice <= 0
					sb.pressed.connect(func():
						if bool(s_guard.needs_confirm):
							_armed_natal_outbound = {
								"pid": pid,
								"verb": "trade",
								"params": {"trade_action": "sell", "item_id": siid},
								"text": str(s_guard.confirm_text),
							}
							_rebuild_keep("verbs")
						else:
							action_requested.emit("person_verb", [pid, "trade", {"trade_action": "sell", "item_id": siid}]))
				sell_col.add_child(sb)
			if not _armed_natal_outbound.is_empty() and str(_armed_natal_outbound.get("verb", "")) == "trade":
				var nbox := PanelContainer.new()
				nbox.name = "TradeNatalConfirmBox"
				nbox.add_theme_stylebox_override("panel", Illustrated.recess(Color("#E8D2AA"), Illustrated.CINNABAR, 1, 6.0, 2))
				var nc := VBoxContainer.new()
				nc.add_theme_constant_override("separation", 4)
				nbox.add_child(nc)
				var nl := Label.new()
				nl.text = str(_armed_natal_outbound.get("text", ""))
				nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				nl.add_theme_color_override("font_color", Illustrated.INK)
				nc.add_child(nl)
				var nrow := HBoxContainer.new()
				nrow.add_theme_constant_override("separation", 6)
				nc.add_child(nrow)
				var nok := Button.new()
				nok.name = "ConfirmNatalSell"
				nok.text = _t("ui.dao_do.confirm")
				nok.theme_type_variation = &"CommitButton"
				var out_p: Dictionary = Dictionary(_armed_natal_outbound.get("params", {})).duplicate(true)
				nok.pressed.connect(func():
					_armed_natal_outbound = {}
					action_requested.emit("person_verb", [pid, "trade", out_p]))
				nrow.add_child(nok)
				var ncan := Button.new()
				ncan.name = "CancelNatalSell"
				ncan.text = _t("ui.dao_do.cancel")
				ncan.pressed.connect(func():
					_armed_natal_outbound = {}
					_rebuild_keep("verbs"))
				nrow.add_child(ncan)
				sell_col.add_child(nbox)
				focus_later(ncan)
			var close_t := Button.new()
			close_t.name = "CancelVerb_trade"
			close_t.text = _t("ui.char.close_trade")
			close_t.pressed.connect(func(): cancel_inline())
			col.add_child(close_t)
			return
		"obligation":
			var chosen_o: String = str(_verb_params.get("obligation_id", ""))
			for o in opts:
				if not (o is Dictionary):
					continue
				var od: Dictionary = o as Dictionary
				var oid: String = str(od.get("id", ""))
				var ob := Button.new()
				ob.name = "RepayOpt_" + oid.replace(":", "_")
				ob.toggle_mode = true
				ob.button_pressed = (chosen_o == oid)
				ob.alignment = HORIZONTAL_ALIGNMENT_LEFT
				ob.text = str(od.get("label", oid))
				ob.pressed.connect(func():
					_verb_params = {"obligation_id": oid}
					_rebuild_keep("verbs"))
				col.add_child(ob)
			can_confirm = chosen_o != ""
		"curio":
			var chosen_c: String = str(_verb_params.get("item_id", ""))
			for o in opts:
				if not (o is Dictionary):
					continue
				var od: Dictionary = o as Dictionary
				var cid: String = str(od.get("id", ""))
				var cb := Button.new()
				cb.name = "CurioOpt_" + cid
				cb.toggle_mode = true
				cb.button_pressed = (chosen_c == cid)
				cb.alignment = HORIZONTAL_ALIGNMENT_LEFT
				cb.text = "%s (rarity %d)" % [str(od.get("name", cid)), int(od.get("rarity", 2))]
				cb.pressed.connect(func():
					_verb_params = {"item_id": cid}
					_rebuild_keep("verbs"))
				col.add_child(cb)
			can_confirm = chosen_c != ""
		"wager":
			var wmax: int = int(vd.get("wager_max", 0))
			var stake: int = clampi(int(_verb_params.get("stake", wmax)), 0, wmax)
			if wmax <= 0:
				line(_t("ui.char.nothing_to_wager_empty_purse"), col)
				can_confirm = false
			else:
				var wrow := HBoxContainer.new()
				wrow.add_theme_constant_override("separation", 6)
				col.add_child(wrow)
				for frac in [[0.25, "25%"], [0.5, "50%"], [1.0, "Max"]]:
					var val_w: int = maxi(1, int(floorf(float(wmax) * float(frac[0]))))
					var wb := Button.new()
					wb.toggle_mode = true
					wb.button_pressed = (stake == val_w)
					wb.text = "%s (%d LT)" % [str(frac[1]), val_w]
					wb.pressed.connect(func():
						_verb_params = {"stake": val_w}
						_rebuild_keep("verbs"))
					wrow.add_child(wb)
				var wlbl := Label.new()
				wlbl.name = "WagerAmountLabel"
				wlbl.text = _t("ui.char.stake_linh_thach", {"p0": stake, "p1": wmax})
				col.add_child(wlbl)
		_:
			var notes: Array = []
			if float(vd.get("time", 0.0)) > 0.0:
				notes.append(_t("ui.char.spends_season_focus_yield", {"p0": ("%.2f" % (float(vd.time))), "p1": int(roundf(float(vd.time) * 100.0))}))
			if vid == "spar" or vid == "challenge":
				notes.append(_t("ui.char.foreseen_non_lethal_fight_neither_dies_loser"))
			elif vid == "threaten":
				notes.append(_t("ui.char.success_odds_drops_attitude_sharply_bold_tar", {"p0": int(roundf(maxf(0.0, float(vd.get("threat_chance", 0.0))) * 100.0))}))
			elif vid == "provoke":
				notes.append(_t("ui.char.opens_an_immediate_foreseen_duel_with_a_post"))
			elif vid == "declare_enmity":
				notes.append(_t("ui.char.declares_mutual_enmity_30_both_ways_and_drop"))
			elif str(vd.get("group", "")) == "bond":
				var evict: Dictionary = Dictionary(v_block.get("next_evict", {}))
				if not evict.is_empty():
					notes.append(_t("ui.char.tie_cap_full_forming_this_bond_would_evict", {"p0": str(evict.get("partner", "")), "p1": str(evict.get("kind", ""))}))
			if str(vd.get("f7_warning", "")) != "":
				notes.append("[!] " + str(vd.f7_warning))
			if notes.is_empty():
				notes.append(_t("ui.char.confirm", {"p0": _t_dyn(str(vd.get("name", vid)))}))
			line(" ".join(notes), col)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 8)
	col.add_child(btns)
	var confirm_b := Button.new()
	confirm_b.name = "ConfirmVerb_" + vid
	confirm_b.text = _t("ui.dao_do.confirm")
	confirm_b.theme_type_variation = &"CommitButton"
	confirm_b.disabled = not can_confirm
	confirm_b.pressed.connect(func():
		var payload: Dictionary = _verb_params.duplicate(true)
		_active_verb = ""
		_verb_params = {}
		action_requested.emit("person_verb", [pid, vid, payload]))
	btns.add_child(confirm_b)
	var cancel_b := Button.new()
	cancel_b.name = "CancelVerb_" + vid
	cancel_b.text = _t("ui.dao_do.cancel")
	cancel_b.pressed.connect(func(): cancel_inline())
	btns.add_child(cancel_b)
	focus_later(confirm_b if can_confirm else cancel_b)


# The tab row in the sticky header: one toggle per tab, the open one pressed (Ctrl+Tab / Ctrl+Shift+Tab step them).
func _build_tabs() -> void:
	var row := HBoxContainer.new()
	row.name = "Tabs"
	row.add_theme_constant_override("separation", 4)
	header.add_child(row)
	for t in TABS:
		if str(t[0]) == "interact" and not shows_other():
			continue
		var b := Button.new()
		b.name = "Tab_" + str(t[0])
		b.toggle_mode = true
		b.text = _t_dyn(str(t[1]))
		b.button_pressed = str(t[0]) == _tab
		b.accessibility_name = b.text + ((", " + _t("ui.dao_do.selected")) if b.button_pressed else "")
		_style_tab_button(b, compact)
		b.pressed.connect(open_tab.bind(str(t[0])))
		row.add_child(b)


## Styles a section tab toggle so the active tab shows a crisp 2 px antique-brass (#C9A25A) border and lit wood fill.
static func _style_tab_button(b: Button, is_compact: bool = false) -> void:
	var hpad: float = 8.0 if is_compact else 11.0
	var vpad: float = 3.0 if is_compact else 5.0
	var norm := StyleBoxFlat.new()
	norm.bg_color = Color("#24160F")
	norm.border_color = Illustrated.BRASS_DIM
	norm.set_border_width_all(1)
	norm.set_corner_radius_all(3)
	norm.content_margin_left = hpad
	norm.content_margin_right = hpad
	norm.content_margin_top = vpad
	norm.content_margin_bottom = vpad
	var hov := norm.duplicate() as StyleBoxFlat
	hov.bg_color = Color("#362116")
	hov.border_color = Color("#DFB967")
	var prs := norm.duplicate() as StyleBoxFlat
	prs.bg_color = Color("#422819")
	prs.border_color = Illustrated.BRASS
	prs.set_border_width_all(2)
	var hov_prs := prs.duplicate() as StyleBoxFlat
	hov_prs.bg_color = Color("#4C2F1E")
	b.add_theme_stylebox_override(&"normal", norm)
	b.add_theme_stylebox_override(&"hover", hov)
	b.add_theme_stylebox_override(&"pressed", prs)
	b.add_theme_stylebox_override(&"hover_pressed", hov_prs)
	b.add_theme_stylebox_override(&"focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_color_override(&"font_color", Illustrated.BONE)
	b.add_theme_color_override(&"font_hover_color", Color("#FFF3D0"))
	b.add_theme_color_override(&"font_focus_color", Color("#FFF3D0"))
	b.add_theme_color_override(&"font_pressed_color", Color("#FFF5D6"))
	b.add_theme_color_override(&"font_hover_pressed_color", Color("#FFF5D6"))


func _unhandled_input(event: InputEvent) -> void:
	if is_visible_in_tree() and event is InputEventKey and event.is_pressed() and (event as InputEventKey).ctrl_pressed \
			and (event as InputEventKey).physical_keycode == KEY_TAB:
		step_tab(-1 if (event as InputEventKey).shift_pressed else 1)
		get_viewport().set_input_as_handled()
		return
	if is_visible_in_tree() and _tab == "combat" and _sel_node > 0 and event is InputEventKey and event.is_pressed() and not event.is_echo():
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


## Opens the next ([param dir] 1) or previous (-1) tab, wrapping; Interact only exists for another person.
func step_tab(dir: int) -> void:
	var keys: Array = TABS.map(func(t): return str(t[0])).filter(func(k): return k != "interact" or shows_other())
	open_tab(str(keys[posmod(keys.find(_tab) + dir, keys.size())]))


func _build_header(v: Dictionary) -> void:
	var who_name: String = str(v.get("name", ""))
	var nums := HBoxContainer.new()
	nums.name = "HeaderMeta"
	var age_group := HBoxContainer.new()
	age_group.add_theme_constant_override("separation", 6)
	age_group.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var age := Label.new()
	var age_v: float = float(v.get("age", 0.0))
	var life: float = float(v.get("lifespan", 0.0))
	var warn: bool = HudReadouts.lifespan_warning(age_v, life, lifespan_warn_share)
	age.text = _t("ui.char.age", {"p0": int(age_v), "p1": int(life)}) + " (" + HudReadouts.years_left_text(age_v, life) + ")"
	if compact:
		age.add_theme_font_size_override("font_size", 13)
	var life_tip: Dictionary = breakdown_tip(_t("ui.map.lifespan_tho_nguyen"), v.get("breakdowns", {}).get("lifespan", {}), _t("ui.map.when_age_reaches_lifespan_this_life_ends"))
	if warn:
		age.add_theme_color_override("font_color", Illustrated.CINNABAR)
	TooltipLayer.set_tip(age, life_tip)
	age_group.add_child(age)
	if warn:
		var badge: PanelContainer = _lifespan_warning_badge(compact)
		TooltipLayer.set_tip(badge, life_tip)
		age_group.add_child(badge)
	nums.add_child(age_group)
	var power := Label.new()
	var p: int = int(v.get("power", -1))
	power.text = _t("ui.hud.box.power") + " " + ("—" if p < 0 else (("~" if bool(v.get("provisional", false)) else "") + HudReadouts.stones_text(float(p))))
	if compact:
		power.add_theme_font_size_override("font_size", 13)
	TooltipLayer.set_tip(power, {"title": _t("ui.hud.box.power"), "summary": _t("ui.char.your_power_number_from_rated_fights_while_pr")})
	nums.add_child(power)
	header.add_child(nums)
	header.accessibility_name = _t("ui.char.character_sheet") + ((", " + who_name) if who_name != "" else "")


## Themed brass-and-cinnabar warning pill replacing raw OS hourglass emoji on low remaining lifespan.
static func _lifespan_warning_badge(is_compact: bool = false) -> PanelContainer:
	var pill := PanelContainer.new()
	pill.name = "LifespanWarnBadge"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Illustrated.CINNABAR
	sb.border_color = Illustrated.BRASS
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 5
	sb.content_margin_right = 5
	sb.content_margin_top = 1
	sb.content_margin_bottom = 1
	pill.add_theme_stylebox_override(&"panel", sb)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var lbl := Label.new()
	lbl.name = "LifespanWarnLabel"
	lbl.text = "[!] " + HudReadouts.default_loc().t("ui.char.low")
	lbl.add_theme_color_override("font_color", Illustrated.BONE)
	lbl.add_theme_font_size_override("font_size", 11 if is_compact else 13)
	pill.add_child(lbl)
	return pill


func _standing(v: Dictionary) -> String:
	var parts: Array = [str(v.get("realm_label", "")) + " L%d" % int(v.get("level", 1)) + ((" (" + _t("ui.char.tang", {"p0": int(v.layer)})+ ")") if int(v.get("layer", 0)) > 0 else "")]
	if str(v.get("sect", "")) != "":
		parts.append(str(v.sect) + ((", " + str(v.rank)) if str(v.get("rank", "")) != "" else ""))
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
		for cname in [&"font_color", &"font_hover_color", &"font_focus_color", &"font_pressed_color", &"font_hover_pressed_color"]:
			b.add_theme_color_override(cname, col)
	b.underline = LinkButton.UNDERLINE_MODE_ALWAYS


func _build_cultivation(v: Dictionary, parent: Control) -> void:
	var mid_h: bool = _is_mid_height()
	var box: VBoxContainer = section_in(parent, "cultivation", _t("ui.hud.box.cultivation"))
	if compact:
		box.add_theme_constant_override("separation", 2)
		if box.get_parent() is PanelContainer:
			var sb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 6.0, 2)
			sb.content_margin_top = 4.0
			sb.content_margin_bottom = 4.0
			(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
	elif mid_h:
		box.add_theme_constant_override("separation", 3)
		if box.get_parent() is PanelContainer:
			var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 2)
			sb.content_margin_top = 5.0
			sb.content_margin_bottom = 5.0
			(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
	var realm := Label.new()
	realm.text = str(v.get("realm_label", "")) + ((" · " + _t("ui.char.tang", {"p0": int(v.layer)})) if int(v.get("layer", 0)) > 0 else "") + "  L%d" % int(v.get("level", 1))
	realm.theme_type_variation = &"HeadingLabel" if (compact or mid_h) else &"TitleLabel"
	if compact:
		realm.add_theme_font_size_override("font_size", 16)
	box.add_child(realm)
	var standing_l: Label = line(_standing_rest(v), box)
	if compact:
		standing_l.add_theme_font_size_override("font_size", 13)
	_build_tribulation_buff_badge(v, box)
	var cu: Dictionary = v.get("cultivation", {})
	var bds: Dictionary = v.get("breakdowns", {})
	if bool(cu.get("top", false)):
		line(_t("ui.char.the_highest_realm_there_is_no_next_level"), box)
		return
	var req: float = float(cu.get("requirement", 0.0))
	var share: float = HudReadouts.cultivation_share(float(cu.get("tu_vi", 0.0)), req)
	var bar_box: ProgressBar = Illustrated.gauge(share, Illustrated.BRASS, 10.0 if compact else (12.0 if mid_h else 15.0))
	bar_box.accessibility_name = _t("ui.char.cultivation_percent_of", {"p0": int(share * 100.0), "p1": num(float(cu.tu_vi)), "p2": num(req)})
	box.add_child(bar_box)
	# tu vi and rate on one line under the bar (weak-point review 2026-11-24 #2: two rows pushed the sections below off
	# screen): "tu vi 120 / 400 (30 %) · +12 a season here · next level in 24 seasons"
	var rate_text: String = ("+" + num(float(cu.get("rate", 0.0))) + " " + _t("ui.char.a_season_here")) if not bool(cu.get("held", false)) else _t("ui.char.held_at_the_bottleneck_or_a_realm_cap")
	var nxt: int = int(cu.get("seasons_to_next", -1))
	if nxt > 0 and not bool(cu.get("held", false)):
		rate_text += " · " + _t("ui.char.next_level_in_seasons", {"p0": nxt})
	var tl: Label = line(_t("ui.char.tu_vi") + " %s / %s (%d %%) · %s" % [num(float(cu.tu_vi)), num(req), int(share * 100.0), rate_text], box)
	tl.name = "TuViRate"
	if compact:
		tl.add_theme_font_size_override("font_size", 13)
	TooltipLayer.set_tip(tl, breakdown_tip(_t("ui.char.cultivation_per_season_here"), bds.get("rate", {})))
	var bn: Dictionary = cu.get("bottleneck", {})
	if bn.is_empty():
		return
	var block := VBoxContainer.new()
	block.name = "Bottleneck"
	box.add_child(block)
	line(_t("ui.char.bottleneck_great_perfection"), block).theme_type_variation = &"RowLabel"
	row(_t("ui.char.bar"), "%s / %s%s" % [num(float(bn.tu_vi)), num(float(bn.bar_cost)), (" (" + _t("ui.char.full") + ")") if bool(bn.full) else ""], null, block)
	if str(bn.get("condition", "")) != "":
		row(_t("ui.char.condition"), ("✓ " if bool(bn.condition_met) else "✗ ") + str(bn.condition) + " — " + (_t("ui.sect.gate_met") if bool(bn.condition_met) else _t("ui.sect.gate_not_met")), null, block)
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
	row(_t("ui.char.pill"), (str(bn.pill) + " (" + _t("ui.char.quality", {"p0": int(bn.pill_quality)})+ ")") if has_pill else _t("ui.char.none_held_a_bare_attempt"), null, block)
	row(_t("ui.char.talisman"), {"used": _t("ui.char.used_this_breakthrough"), "held": _t("ui.char.held_burns_on_a_pill_attempt"), "none": _t("ui.char.none_held")}.get(bt_state, ""), null, block)
	if bt_used:
		var step_lock := PanelContainer.new()
		step_lock.name = "BreakthroughTalismanStepLock"
		step_lock.add_theme_stylebox_override("panel", Illustrated.box(Color("#261B14"), Illustrated.BRASS_DIM, 1, 4.0, 2))
		var sl_lbl := Label.new()
		sl_lbl.text = _t("ui.char.locked_breakthrough_talisman_used_this_break")
		sl_lbl.add_theme_color_override("font_color", Color(Illustrated.BONE, 0.78))
		sl_lbl.add_theme_font_size_override("font_size", 12)
		sl_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		step_lock.add_child(sl_lbl)
		step_lock.accessibility_name = sl_lbl.text
		TooltipLayer.set_tip(step_lock, {
			"title": _t("ui.char.breakthrough_talisman_pha_canh_phu"),
			"summary": _t("ui.char.already_consumed_on_this_realm_step_another"),
		})
		block.add_child(step_lock)
	elif bt_held:
		var bt_row := HBoxContainer.new()
		bt_row.name = "BreakthroughTalismanRow"
		bt_row.add_theme_constant_override("separation", 6)
		var bt_toggle := CheckButton.new()
		bt_toggle.name = "BreakthroughTalismanToggle"
		bt_toggle.text = _t("ui.char.use_breakthrough_talisman_pha_canh_phu")
		bt_toggle.button_pressed = _bt_use_talisman and has_pill
		bt_toggle.disabled = locked or not has_pill
		bt_toggle.add_theme_color_override("font_color", Illustrated.BONE)
		bt_toggle.add_theme_color_override("font_pressed_color", Color("#F4E5C0"))
		bt_toggle.add_theme_color_override("font_hover_color", Color("#F4E5C0"))
		bt_toggle.add_theme_color_override("font_hover_pressed_color", Color("#F4E5C0"))
		bt_toggle.add_theme_color_override("font_disabled_color", Color(Illustrated.BONE, 0.52))
		var bt_tip: Dictionary = {
			"title": _t("ui.char.breakthrough_talisman_pha_canh_phu"),
			"fact": _t("ui.char.pill_attempts_only_default_on_first_pill_att"),
			"summary": _t("ui.char.locked_while_an_event_waits_look_only_lock") if locked else (_t("ui.char.requires_a_breakthrough_pill_bare_attempts_c") if not has_pill else _t("ui.char.burns_on_a_pill_breakthrough_attempt_to_add")),
		}
		bt_toggle.accessibility_name = "%s: %s" % [bt_toggle.text, _t("ui.char.locked_2") if locked else (_t("ui.char.pill_required") if not has_pill else (_t("ui.char.on") if bt_toggle.button_pressed else _t("ui.char.off")))]
		TooltipLayer.set_tip(bt_toggle, bt_tip)
		bt_toggle.toggled.connect(func(on: bool):
			_bt_use_talisman = on
			action_requested.emit("toggle_utility_talisman", [{"context": "breakthrough", "template_id": "pha_canh", "on": on}]))
		bt_row.add_child(bt_toggle)
		if locked:
			var lbadge: PanelContainer = lock_badge(bt_tip)
			bt_row.add_child(lbadge)
			bt_toggle.set_meta(&"lock_badge", lbadge)
		block.add_child(bt_row)
	var chance: float = float(bn.get("chance", 0.0)) * 100.0
	var risk: float = float(bn.get("backlash", 0.0))
	var bt_attempt_row: HBoxContainer = row(_t("ui.char.this_attempt"), "%.1f %% " % chance + _t("ui.char.success"), breakthrough_breakdown_tip(_t("ui.char.breakthrough_chance"), bds.get("breakthrough", {})), block)
	bt_attempt_row.name = "BreakthroughAttemptRow"
	row(_t("ui.char.qi_deviation"), "%.0f %% " % risk + _t("ui.char.if_it_fails"), breakdown_tip(_t("ui.char.qi_deviation_chance"), bds.get("backlash", {})), block)
	row(_t("ui.char.bare_attempts"), "%d / %d" % [int(bn.bare_attempts), int(bn.bare_cap)], null, block)
	var tk: Dictionary = bn.get("tribulation", {}) if bn.get("tribulation") is Dictionary else {}
	var tk_active: bool = bool(tk.get("active", false))
	if tk_active:
		_build_tribulation_bottleneck(tk, block)
	var actions := HBoxContainer.new()
	block.add_child(actions)
	if not bool(bn.full):
		line(_t("ui.char.fill_the_bar_to_attempt"), block)
		return
	if _armed and not locked:
		var ask := Label.new()
		ask.text = _t("ui.char.attempt_the_breakthrough_success_qi_deviatio", {"p0": ("%.0f" % (chance)), "p1": ("%.0f" % (risk))})
		ask.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ask.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ask.accessibility_name = ask.text + " " + _t("ui.abode.confirm_or_cancel")
		block.add_child(ask)
		block.move_child(ask, actions.get_index())
		if tk_active:
			var tk_warn := Label.new()
			tk_warn.name = "TribulationArmedWarning"
			var wcnt: int = int(tk.get("wave_count", 3))
			var warn_txt: String = _t("ui.char.on_success_heavenly_tribulation_begins_immed", {"p0": wcnt})
			if bool(tk.get("has_escape_art", false)):
				warn_txt += " " + str(tk.get("escape_warning", _t("ui.char.escape_arts_cannot_flee_a_heavenly_tribulati")))
			tk_warn.text = warn_txt
			tk_warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			tk_warn.add_theme_color_override("font_color", Illustrated.CINNABAR)
			block.add_child(tk_warn)
			block.move_child(tk_warn, actions.get_index())
		var use_tal_on_confirm: bool = has_pill and bt_held and not bt_used and _bt_use_talisman
		var confirm := action_button(_t("ui.dao_do.confirm"), "breakthrough", [has_pill and not bool(bn.condition_met), use_tal_on_confirm], actions)
		confirm.name = "ConfirmBreakthrough"
		confirm.theme_type_variation = &"CommitButton"
		confirm.pressed.connect(func(): _armed = false)
		var cancel := Button.new()
		cancel.name = "CancelBreakthrough"
		cancel.text = _t("ui.dao_do.cancel")
		cancel.pressed.connect(_disarm)
		actions.add_child(cancel)
		focus_later(cancel)
	else:
		var attempt := Button.new()
		attempt.name = "AttemptBreakthrough"
		attempt.text = _t("ui.char.attempt_breakthrough")
		attempt.disabled = locked
		attempt.accessibility_name = _t("ui.char.attempt_breakthrough") + ((": " + _t("ui.window.locked_event_waits")) if locked else "")
		var attempt_tip: Variant = {"title": _t("ui.char.attempt_breakthrough"), "summary": _t("ui.window.locked_event_waits")} if locked else null
		if attempt_tip != null:
			TooltipLayer.set_tip(attempt, attempt_tip)
		attempt.pressed.connect(_arm)
		actions.add_child(attempt)
		if locked:
			actions.add_theme_constant_override(&"separation", 6)
			var badge: PanelContainer = lock_badge(attempt_tip)
			actions.add_child(badge)
			attempt.set_meta(&"lock_badge", badge)


func _build_tribulation_bottleneck(tk: Dictionary, block: Control) -> void:
	var wcnt: int = int(tk.get("wave_count", 3))
	var pool: Array = Array(tk.get("pool", []))
	var status := PanelContainer.new()
	status.name = "TribulationStatus"
	status.add_theme_stylebox_override("panel", Illustrated.box(Color("#3B1618"), Illustrated.BRASS, 1, 6.0, 2))
	status.focus_mode = Control.FOCUS_ALL
	block.add_child(status)
	var scol := VBoxContainer.new()
	scol.add_theme_constant_override("separation", 4)
	status.add_child(scol)
	var slbl := Label.new()
	slbl.name = "TribulationStatusLabel"
	slbl.text = _t("ui.char.thien_kiep_heavenly_tribulation_waves_losing", {"p0": wcnt})
	slbl.add_theme_color_override("font_color", Illustrated.BONE)
	slbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scol.add_child(slbl)
	status.accessibility_name = slbl.text
	TooltipLayer.set_tip(status, {
		"title": _t("ui.char.heavenly_tribulation_thien_kiep"),
		"fact": _t("ui.char.waves_bosses_in_pool", {"p0": wcnt, "p1": pool.size()}),
		"summary": _t("ui.char.foreseen_fight_series_with_no_healing_betwee"),
	})
	if bool(tk.get("has_escape_art", false)):
		var esc := Label.new()
		esc.name = "TribulationEscapeWarning"
		esc.text = "[!] " + str(tk.get("escape_warning", _t("ui.char.escape_arts_cannot_flee_a_heavenly_tribulati")))
		esc.add_theme_color_override("font_color", Color("#FFD98A"))
		esc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		scol.add_child(esc)
	var toggle := Button.new()
	toggle.name = "ToggleTribulationPool"
	toggle.toggle_mode = true
	toggle.button_pressed = _tk_pool_open
	toggle.text = _t("ui.char.hide_boss_pool_d" if _tk_pool_open else "ui.char.inspect_boss_pool_d_bosses", {"p0": pool.size()})
	toggle.accessibility_name = _t("ui.char.toggle_heavenly_tribulation_boss_pool_previe", {"p0": pool.size()})
	TooltipLayer.set_tip(toggle, _t("ui.char.show_every_boss_in_the_tribulation_pool_with"))
	toggle.pressed.connect(func():
		_tk_pool_open = not _tk_pool_open
		_rebuild_keep("cultivation"))
	scol.add_child(toggle)
	if _tk_pool_open and not pool.is_empty():
		var pbox := VBoxContainer.new()
		pbox.name = "TribulationPoolPreview"
		pbox.add_theme_constant_override("separation", 3)
		scol.add_child(pbox)
		var total_w: float = 0.0
		for raw_b in pool:
			if raw_b is Dictionary:
				total_w += maxf(0.0, float((raw_b as Dictionary).get("weight", 0.0)))
		for raw_b in pool:
			if not (raw_b is Dictionary):
				continue
			var b: Dictionary = raw_b as Dictionary
			var bw: float = float(b.get("weight", 1.0))
			var share_s: String = TribulationScreen.format_pct(bw / total_w) if total_w > 0.0 else "—"
			var arts_s: String = ", ".join(Array(b.get("arts", [])).map(func(a): return str(a)))
			var bl := Label.new()
			bl.text = "• %s [%s · w=%.1f (%s) · ×%.2f] — %s" % [
				str(b.get("name", b.get("id", "?"))), str(b.get("main_kind", "")), bw, share_s,
				float(b.get("boss_pool_mult", 1.0)), arts_s]
			bl.add_theme_color_override("font_color", Illustrated.BONE)
			bl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			pbox.add_child(bl)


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
		return [{"source": "tribulation_tempered", "label": "Thiên Kiếp tôi luyện (Tribulation-Tempered)", "lines": found_lines}]
	return []


func _build_tribulation_buff_badge(v: Dictionary, parent: Control) -> void:
	var buffs: Array = _tribulation_buffs_of(v)
	if buffs.is_empty():
		return
	var badge := PanelContainer.new()
	badge.name = "TribulationTemperedBadge"
	badge.add_theme_stylebox_override("panel", Illustrated.box(Illustrated.PAPER_TILE, Illustrated.BRASS, 1, 6.0, 2))
	badge.focus_mode = Control.FOCUS_ALL
	parent.add_child(badge)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	badge.add_child(col)
	var all_lines: Array = []
	for raw_b in buffs:
		if not (raw_b is Dictionary):
			continue
		var b: Dictionary = raw_b as Dictionary
		var lbl: String = str(b.get("label", _t("ui.char.thien_kiep_toi_luyen_tribulation_tempered")))
		var parts: Array = []
		for raw_m in Array(b.get("mods", [])):
			if raw_m is Dictionary:
				parts.append(TribulationScreen.format_mod_line(raw_m as Dictionary))
		for ln in Array(b.get("lines", [])):
			parts.append(str(ln))
		all_lines.append_array(parts)
		var l := Label.new()
		l.text = "✦ " + lbl + ((" · " + ", ".join(parts)) if not parts.is_empty() else "")
		l.add_theme_color_override("font_color", Illustrated.GILT)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(l)
	badge.accessibility_name = _t("ui.char.tribulation_tempered_lasting_buff") + ((": " + ", ".join(all_lines)) if not all_lines.is_empty() else "")
	TooltipLayer.set_tip(badge, {
		"id": "tribulation_tempered",
		"title": _t("ui.char.thien_kiep_toi_luyen_tribulation_tempered"),
		"fact": _t("ui.char.lasting_buff_tribulation_tempered"),
		"summary": _t("ui.char.granted_permanently_upon_surviving_heavenly"),
		"lines": all_lines,
	})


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
	var box: VBoxContainer = section_in(parent, "traits", _t("ui.char.traits"))
	var ts: Array = Array(v.get("traits", []))
	if ts.is_empty():
		box.add_theme_constant_override("separation", 2 if (compact or mid_h) else 3)
		if box.get_parent() is PanelContainer:
			var sb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 3.0 if compact else (4.0 if mid_h else 5.0), 2)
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
			var slim := HBoxContainer.new()
			slim.name = "EmptyTraitsRow"
			slim.add_theme_constant_override("separation", 6)
			slim.add_child(heading)
			var empty := Label.new()
			empty.text = "·  " + note_text
			empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			empty.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			empty.add_theme_font_size_override("font_size", 12)
			empty.add_theme_color_override("font_color", Color(Illustrated.INK, 0.72))
			TooltipLayer.set_tip(empty, {"title": _t("ui.char.traits"), "summary": note_text})
			slim.add_child(empty)
			box.add_child(slim)
			box.move_child(slim, 0)
			return
		var empty: Label = line(note_text, box)
		empty.add_theme_font_size_override("font_size", 14)
		empty.add_theme_color_override("font_color", Color(Illustrated.INK, 0.72))
		return
	if mid_h:
		box.add_theme_constant_override("separation", 3)
		if box.get_parent() is PanelContainer:
			var tsb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 2)
			tsb.content_margin_top = 4.0
			tsb.content_margin_bottom = 4.0
			(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", tsb)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 4 if mid_h else 6)
	box.add_child(flow)
	for t in ts:   # icons only; hover (or Q) shows the trait (user 2026-11-24: "much like in ck")
		flow.add_child(_trait_chip(_localize_trait_row(t), 36.0 if compact else (38.0 if mid_h else 44.0)))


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
		var badge := PanelContainer.new()
		badge.name = "TierBadge"
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.043, 0.051, 0.063, 0.90)   # Art Bible s7.6 #0B0D10 near-black micro-badge plate
		sb.border_color = Color("#1E2227")
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(2)
		sb.content_margin_left = 3.0
		sb.content_margin_right = 3.0
		sb.content_margin_top = 0.0
		sb.content_margin_bottom = 0.0
		badge.add_theme_stylebox_override(&"panel", sb)
		badge.size_flags_horizontal = Control.SIZE_SHRINK_END
		badge.size_flags_vertical = Control.SIZE_SHRINK_END
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var lbl := Label.new()
		lbl.name = "TierLabel"
		lbl.text = roman
		lbl.add_theme_color_override("font_color", Color("#F4F1E8"))
		lbl.add_theme_font_size_override("font_size", 11)   # Art Bible s7.6 11 px micro-badge minimum
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(lbl)
		chip.add_child(badge)
		chip.accessibility_name += ", tier " + roman
	return chip


# The standing line without the realm (the inset's title shows it): sect and rank, or loose; age.
func _standing_rest(v: Dictionary) -> String:
	var parts: Array = []
	if str(v.get("sect", "")) != "":
		parts.append(str(v.sect) + ((", " + str(v.rank)) if str(v.get("rank", "")) != "" else ""))
	else:
		parts.append(_t("ui.char.loose_cultivator_tan_tu"))
	parts.append(_t("ui.char.age_2", {"p0": int(float(v.get("age", 0.0))), "p1": int(float(v.get("lifespan", 0.0)))}))
	return " · ".join(parts)


func _build_roots(v: Dictionary, parent: Control) -> void:
	var mid_h: bool = _is_mid_height()
	var r: Dictionary = v.get("roots", {})
	var box: VBoxContainer = section_in(parent, "roots", _t("ui.char.linh_can") + " · %s · x%.2f" % [str(r.get("tier", "")), float(r.get("speed", 1.0))])
	if compact and box.get_parent() is PanelContainer:
		var sb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 5.0, 2)
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
		box.add_theme_constant_override("separation", 2)
	elif mid_h and box.get_parent() is PanelContainer:
		var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 2)
		sb.content_margin_top = 5.0
		sb.content_margin_bottom = 5.0
		(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
		box.add_theme_constant_override("separation", 3)
	var cols: Dictionary = style.get("element_colours", {})
	for e in Array(r.get("elements", [])):
		var rr := HBoxContainer.new()
		rr.add_theme_constant_override("separation", 3 if compact else 6)
		var mark := Label.new()
		mark.text = str(ELEMENT_MARKS.get(str(e.id), "·"))
		mark.custom_minimum_size = Vector2(16 if compact else 20, 0)
		if compact:
			mark.add_theme_font_size_override("font_size", 13)
		rr.add_child(mark)
		var nm := Label.new()
		nm.text = str(e.name)
		nm.custom_minimum_size = Vector2(38 if compact else 52, 0)
		if compact:
			nm.add_theme_font_size_override("font_size", 13)
		rr.add_child(nm)
		var col_hex: String = str(cols.get(str(e.id), "#C9A25A"))
		var bar_col: Color = Color("#EAE8E2") if str(e.id) == "kim" and col_hex.to_upper() in ["", "#D8C27A", "#C9A25A"] else Color(col_hex)
		var pb: ProgressBar = Illustrated.gauge(float(e.purity) / 100.0, bar_col, 10.0 if compact else (12.0 if mid_h else 14.0))
		pb.custom_minimum_size = Vector2(52 if compact else 82, 10 if compact else (12 if mid_h else 14))
		if float(e.purity) <= 0.0:   # an absent element: an empty trough, its name and mark faded
			nm.modulate.a = 0.55
			mark.modulate.a = 0.55
		rr.add_child(pb)
		var val := Label.new()
		val.text = ("%s %s" % [LinhCan.fmt(float(e.purity)), str(e.grade)]) if float(e.purity) > 0.0 else "—"
		val.custom_minimum_size = Vector2(62 if compact else 80, 0)
		if compact:
			val.add_theme_font_size_override("font_size", 12)
		rr.add_child(val)
		rr.accessibility_name = ("%s purity %s, %s" % [str(e.name), LinhCan.fmt(float(e.purity)), str(e.grade)]) if float(e.purity) > 0.0 else "%s: none" % str(e.name)
		rr.focus_mode = Control.FOCUS_ALL
		TooltipLayer.set_tip(rr, {"title": str(e.name), "fact": val.text.strip_edges(), "summary": str(e.get("role", ""))})
		box.add_child(rr)
	var variants: Array = Array(r.get("variants", []))
	if not variants.is_empty():
		var div := ColorRect.new()
		div.color = Color(Illustrated.BRASS_DIM, 0.45)
		div.custom_minimum_size = Vector2(0, 1)
		box.add_child(div)
		for x in variants:
			var vcard := PanelContainer.new()
			vcard.name = "Variant_" + str(x.get("id", str(x.name)))
			vcard.add_theme_stylebox_override("panel", Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.7), 1, 6.0, 2))
			vcard.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vcard.focus_mode = Control.FOCUS_ALL
			var vcol := VBoxContainer.new()
			vcol.add_theme_constant_override("separation", 2)
			vcard.add_child(vcol)
			var vh := HBoxContainer.new()
			vh.add_theme_constant_override("separation", 6)
			vcol.add_child(vh)
			var vname := Label.new()
			vname.text = str(x.name)
			vname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			vname.add_theme_color_override("font_color", Illustrated.INK)
			vname.add_theme_font_size_override("font_size", 14 if compact else 15)
			vh.add_child(vname)
			var vmeta := Label.new()
			var origin_s: String = str(x.get("origin", ""))
			vmeta.text = LinhCan.fmt(float(x.purity)) + ((" · " + origin_s) if origin_s != "" else "")
			vmeta.theme_type_variation = &"RowLabel"
			vmeta.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			vh.add_child(vmeta)
			var vlines_s: String = ", ".join(Array(x.get("lines", [])))
			if vlines_s != "":
				var vl := Label.new()
				vl.text = vlines_s
				vl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				vl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				vl.add_theme_font_size_override("font_size", 13 if compact else 14)
				vl.add_theme_color_override("font_color", Color(Illustrated.INK, 0.85))
				vcol.add_child(vl)
			vcard.accessibility_name = "%s %s %s" % [str(x.name), vmeta.text, vlines_s]
			TooltipLayer.set_tip(vcard, {"title": str(x.name), "fact": vmeta.text, "summary": vlines_s})
			box.add_child(vcard)


func _build_talents(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "talents", _t("ui.char.thien_phu"))
	if compact and box.get_parent() is PanelContainer:
		var sb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 4.0, 2)
		sb.content_margin_top = 3.0
		sb.content_margin_bottom = 4.0
		(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
		box.add_theme_constant_override("separation", 2)
	var bds: Dictionary = v.get("breakdowns", {})
	var icons: Dictionary = style.get("talent_icons", {})
	var g: GridContainer = Illustrated.grid(box, 2, 3 if compact else 6)
	for t in Array(v.get("talents", [])):
		var gd_text: String = str(t.get("grade_display", str(t.get("grade", ""))))
		var note: String = gd_text
		if not t.has("grade_display"):
			var bonus: int = int(t.get("bonus", 0))
			note = str(t.grade) + (("  %+d" % bonus) if bonus != 0 else "")
		var tl: PanelContainer = Illustrated.tile(Illustrated.tex(_icon_path(str(icons.get(str(t.id), "")))), str(t.name), "%d" % int(t.value), note, 0.0)
		tl.name = "Talent_" + str(t.id)
		if compact:
			var tsb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 3.0, 2)
			tsb.content_margin_top = 2.0
			tsb.content_margin_bottom = 2.0
			tl.add_theme_stylebox_override("panel", tsb)
			var ic: Control = tl.find_child("TileIcon", true, false) as Control
			if ic != null:
				ic.custom_minimum_size = Vector2(16, 16)
				if ic.get_parent() is HBoxContainer:
					(ic.get_parent() as HBoxContainer).add_theme_constant_override("separation", 3)
			var ll: Label = tl.find_child("TileLabel", true, false) as Label
			if ll != null:
				ll.add_theme_font_size_override("font_size", 11)
				ll.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			var vl: Label = tl.find_child("TileValue", true, false) as Label
			if vl != null:
				vl.add_theme_font_size_override("font_size", 15)
			var nl: Label = tl.find_child("TileNote", true, false) as Label
			if nl != null:
				nl.add_theme_font_size_override("font_size", 10)
		tl.accessibility_name = "%s %d, %s" % [str(t.name), int(t.value), gd_text]
		TooltipLayer.set_tip(tl, breakdown_tip(str(t.name), bds.get("talent:" + str(t.id), {})))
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


func _build_vitals(v: Dictionary, parent: Control) -> void:
	var mid_h: bool = _is_mid_height()
	var box: VBoxContainer = section_in(parent, "vitals", _t("ui.char.vitals"))
	if compact and box.get_parent() is PanelContainer:
		var sb := Illustrated.box(Illustrated.PAPER, Illustrated.BRASS_DIM, 1, 5.0, 2)
		sb.content_margin_top = 4.0
		sb.content_margin_bottom = 4.0
		(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
		box.add_theme_constant_override("separation", 2)
	elif mid_h and box.get_parent() is PanelContainer:
		var sb := Illustrated.recess(Illustrated.PAPER, Color(Illustrated.SEPIA, 0.85), 1, 8.0, 2)
		sb.content_margin_top = 5.0
		sb.content_margin_bottom = 5.0
		(box.get_parent() as PanelContainer).add_theme_stylebox_override("panel", sb)
		box.add_theme_constant_override("separation", 3)
	var bds: Dictionary = v.get("breakdowns", {})
	var icons: Dictionary = style.get("vital_icons", {})
	var g: GridContainer = Illustrated.grid(box, 2, 3 if compact else (4 if mid_h else 6))
	for st in Array(v.get("vitals", [])):
		var key: String = str(st.key)
		var full_label: String = _t_dyn(str(st.label))
		var short_label: String = _vital_short_label(key, str(st.label))
		var exact_text: String = num(float(st.value))
		var shown_text: String = exact_text
		if st.has("max"):
			exact_text = "%s / %s" % [num(float(st.value)), num(float(st.max))]
			shown_text = exact_text if exact_text.length() <= 15 else ("%s / %s" % [_compact_vital_num(float(st.value)), _compact_vital_num(float(st.max))])
		if str(st.get("unit", "")) != "":
			exact_text = "%d %s" % [int(float(st.value)), str(st.unit)]
			shown_text = exact_text
		var tl: PanelContainer = Illustrated.tile(Illustrated.tex(_icon_path(str(icons.get(key, "")))), short_label, shown_text, str(st.get("note", "")), 0.0)
		tl.name = "Vital_" + key
		var vl: Label = tl.find_child("TileValue", true, false) as Label
		if vl != null:
			var vfs: int = 14 if compact else (16 if shown_text.length() >= 11 else (18 if shown_text.length() >= 8 else 20))
			vl.add_theme_font_size_override("font_size", vfs)
			vl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		var ll: Label = tl.find_child("TileLabel", true, false) as Label
		if ll != null:
			ll.add_theme_font_size_override("font_size", 11 if compact else 14)
			ll.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		if compact:
			var vsb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.BRASS_DIM, 0.72), 1, 3.0, 2)
			vsb.content_margin_top = 2.0
			vsb.content_margin_bottom = 2.0
			tl.add_theme_stylebox_override("panel", vsb)
			var ic: Control = tl.find_child("TileIcon", true, false) as Control
			if ic != null:
				ic.custom_minimum_size = Vector2(20, 20)
				if ic.get_parent() is HBoxContainer:
					(ic.get_parent() as HBoxContainer).add_theme_constant_override("separation", 4)
			var nl: Label = tl.find_child("TileNote", true, false) as Label
			if nl != null:
				nl.add_theme_font_size_override("font_size", 11)
		elif mid_h:
			var vsb := Illustrated.recess(Illustrated.PAPER_TILE, Color(Illustrated.SEPIA, 0.72), 1, 6.0, 2)
			vsb.content_margin_top = 4.0
			vsb.content_margin_bottom = 4.0
			tl.add_theme_stylebox_override("panel", vsb)
			var ic: Control = tl.find_child("TileIcon", true, false) as Control
			if ic != null:
				ic.custom_minimum_size = Vector2(28, 28)
			var nl: Label = tl.find_child("TileNote", true, false) as Label
			if nl != null:
				nl.add_theme_font_size_override("font_size", 12)
		if bds.has(key):
			TooltipLayer.set_tip(tl, breakdown_tip(full_label, bds.get(key, {}), exact_text))
		else:
			TooltipLayer.set_tip(tl, {"title": full_label, "fact": exact_text, "summary": str(st.get("note", ""))})
		g.add_child(tl)


## The Combat tab's groups (weak-point review 2026-11-24: "a bare table in a dark void"): [title, keys]; a key not
## listed (a typed resistance) goes under Resistances. Shares show as %; block, wards and resistances are points.
const COMBAT_GROUPS := [["Defence", ["ward_pts", "ward_layer", "block", "body_shield", "evade", "soul_res"]],
	["Offence", ["crit", "crit_mult"]], ["Sustain", ["hregen"]]]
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
	if v.has("formations") and not (v.formations as Dictionary).is_empty():
		_build_formations(v.formations, parent)
	_build_combat_numbers(v, parent)


var _sel_node: int = 0   # the formation node selected for placing an art (1-based; 0 none)
var _active_board: FormationBoard = null   # current Combat tab FormationBoard (null on Plain Row)


# Shared helper for carved rosewood buttons on the Combat tab with distinct bone focus rings (Art Bible §4 & §7.12).
static func _style_combat_button(b: Button, min_h: float = 34.0, accent: bool = false, font_px: int = 13) -> void:
	b.custom_minimum_size = Vector2(b.custom_minimum_size.x, maxf(b.custom_minimum_size.y, min_h))
	b.add_theme_font_size_override("font_size", font_px)
	b.add_theme_color_override("font_color", Color("#F4E5C0") if accent else Color("#E8DFC8"))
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
	b.add_theme_stylebox_override("normal", make_sb.call(Color("#342215") if accent else Color("#231710"), Color("#E3B860") if accent else Color("#9E7F45"), 2 if accent else 1))
	b.add_theme_stylebox_override("hover", make_sb.call(Color("#412B1B") if accent else Color("#342216"), Color("#F0CC7A") if accent else Color("#C9A25A"), 2 if accent else 1))
	b.add_theme_stylebox_override("pressed", make_sb.call(Color("#1A110C"), Color("#E3B860"), 2))
	b.add_theme_stylebox_override("hover_pressed", make_sb.call(Color("#2D1D13"), Color("#F0CC7A"), 2))
	b.add_theme_stylebox_override("focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	b.add_theme_stylebox_override("disabled", make_sb.call(Color("#1C130D"), Color("#5E4D37"), 1))


# Applies warm Xuan parchment tile styling, uniform height, high-contrast border, double focus ring, and crisp linear icon filtering.
static func _polish_xuan_tile(tl: PanelContainer, min_h: float = 0.0, pad: float = 8.0) -> void:
	tl.add_theme_stylebox_override("panel", Illustrated.recess(Color("#EFE9D8"), Color("#8C724A"), 1, pad, 3))
	if min_h > 0.0:
		tl.custom_minimum_size = Vector2(0, min_h)
		tl.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
	ring_ov.draw.connect(func():
		if tl.has_focus():
			ring_sb.draw(ring_ov.get_canvas_item(), Rect2(Vector2(-pad, -pad), tl.size)))
	tl.focus_entered.connect(ring_ov.queue_redraw)
	tl.focus_exited.connect(ring_ov.queue_redraw)
	tl.add_child(ring_ov)


# The formation editor: dual Foreseen vs. Ambush/Blind preset switcher, notices, collection (left), board (centre), arts (right), prices.
func _build_formations(f: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "formation", _t("ui.char.formation_tran_o"))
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
	var is_ambush_slot: bool = (_formation_preset_slot == "ambush")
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
	var foreseen_nm: String = str(foreseen_cur.get("name", _t("ui.fight.plain_row"))) if not foreseen_cur.is_empty() else _t("ui.fight.plain_row")
	var ambush_nm: String = str(ambush_cur.get("name", _t("ui.fight.plain_row"))) if not ambush_cur.is_empty() else _t("ui.fight.plain_row")
	var f_btn := Button.new()
	f_btn.name = "PresetBtn_foreseen"
	f_btn.toggle_mode = true
	f_btn.button_pressed = not is_ambush_slot
	f_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_btn.clip_text = true
	f_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var f_mode_txt: String = _t("ui.char.laid_100") if (foreseen_lay and not foreseen_cur.is_empty()) else (_t("ui.char.carried_70") if not foreseen_cur.is_empty() else _t("ui.barter.plain"))
	f_btn.text = _t("ui.char.foreseen", {"p0": foreseen_nm, "p1": f_mode_txt})
	_style_combat_button(f_btn, 34.0, not is_ambush_slot, 13)
	TooltipLayer.set_tip(f_btn, {
		"title": _t("ui.char.foreseen_fight_preset"),
		"fact": "%s · %s" % [foreseen_nm, f_mode_txt],
		"summary": _t("ui.char.used_when_you_foresee_a_battle_can_be_laid_a"),
	})
	f_btn.pressed.connect(func(): set_formation_preset_slot("foreseen"))
	preset_row.add_child(f_btn)
	var a_btn := Button.new()
	a_btn.name = "PresetBtn_ambush"
	a_btn.toggle_mode = true
	a_btn.button_pressed = is_ambush_slot
	a_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	a_btn.clip_text = true
	a_btn.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var a_mode_txt: String = _t("ui.char.carried_70_50_0_lt") if not ambush_cur.is_empty() else _t("ui.char.plain_0_lt")
	a_btn.text = _t("ui.char.ambush_blind", {"p0": ambush_nm, "p1": a_mode_txt})
	_style_combat_button(a_btn, 34.0, is_ambush_slot, 13)
	TooltipLayer.set_tip(a_btn, {
		"title": _t("ui.char.ambush_blind_preset"),
		"fact": "%s · %s" % [ambush_nm, a_mode_txt],
		"summary": _t("ui.char.used_automatically_when_ambushed_70_carried"),
	})
	a_btn.pressed.connect(func(): set_formation_preset_slot("ambush"))
	preset_row.add_child(a_btn)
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
		if not fk.is_empty() and not bool(fk.get("can", true)):
			notices.append({"level": "warn", "text": _t("ui.char.foreseen_preset_invalid", {"p0": str(fk.get("reason", _t("ui.char.exceeds_current_limits")))})})
		elif slots_cap > 0 and int(foreseen_cur.get("open_nodes", 0)) > slots_cap:
			notices.append({"level": "warn", "text": _t("ui.char.foreseen_preset_invalid_needs_slots_you_have", {"p0": int(foreseen_cur.get("open_nodes", 0)), "p1": slots_cap})})
		elif foreseen_res > reserve_cap + 0.0001:
			notices.append({"level": "warn", "text": _t("ui.char.foreseen_preset_invalid_reserves_linh_luc_ca", {"p0": ("%.0f" % (foreseen_res * 100.0)), "p1": ("%.0f" % (reserve_cap * 100.0))})})
		elif foreseen_lay and foreseen_fuel > stones:
			notices.append({"level": "warn", "text": _t("ui.char.foreseen_fuel_short_lt_will_be_carried_at_70", {"p0": stones, "p1": foreseen_fuel, "p2": foreseen_fuel})})
	if ambush_id != "":
		var ak: Dictionary = Dictionary(known_by_id.get(ambush_id, {}))
		if not ak.is_empty() and not bool(ak.get("can", true)):
			notices.append({"level": "warn", "text": _t("ui.char.ambush_blind_preset_invalid", {"p0": str(ak.get("reason", _t("ui.char.exceeds_current_limits")))})})
		elif slots_cap > 0 and int(ambush_cur.get("open_nodes", 0)) > slots_cap:
			notices.append({"level": "warn", "text": _t("ui.char.ambush_blind_preset_invalid_needs_slots_you", {"p0": int(ambush_cur.get("open_nodes", 0)), "p1": slots_cap})})
		elif ambush_res > reserve_cap + 0.0001:
			notices.append({"level": "warn", "text": _t("ui.char.ambush_blind_preset_invalid_reserves_linh_lu", {"p0": ("%.0f" % (ambush_res * 100.0)), "p1": ("%.0f" % (reserve_cap * 100.0))})})
	if not notices.is_empty():
		var nbox := VBoxContainer.new()
		nbox.name = "PresetNoticesBox"
		nbox.add_theme_constant_override("separation", 4)
		box.add_child(nbox)
		for ni in notices.size():
			var nd_info: Dictionary = notices[ni]
			var is_warn: bool = str(nd_info.get("level", "info")) == "warn"
			var np := PanelContainer.new()
			np.name = "PresetNotice_%d" % ni
			np.add_theme_stylebox_override("panel", Illustrated.box(
				Color("#352212") if is_warn else Color("#1D1A15"),
				Color("#E8A444") if is_warn else Color("#8C7B60"), 1, 6.0, 3))
			var nl := Label.new()
			nl.text = str(nd_info.get("text", ""))
			nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			nl.add_theme_font_size_override("font_size", 12)
			nl.add_theme_color_override("font_color", Color("#FFE4B5") if is_warn else Color("#E5D8BF"))
			np.add_child(nl)
			nbox.add_child(np)
	var stage := PanelContainer.new()
	stage.name = "FormationStage"
	var stage_sb: StyleBoxFlat = Illustrated.box(Color("#1D130D"), Color("#9E7F45"), 1, 8.0 if compact else 10.0, 3)
	stage_sb.content_margin_top = 5.0 if compact else 8.0
	stage_sb.content_margin_bottom = 5.0 if compact else 8.0
	stage.add_theme_stylebox_override("panel", stage_sb)
	stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(stage)
	var cols: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	cols.add_theme_constant_override("separation", 6 if compact else 10)
	stage.add_child(cols)
	# C1 the collection
	var coll := VBoxContainer.new()
	coll.name = "Collection"
	coll.custom_minimum_size = Vector2(0 if compact else 230, 0)
	coll.add_theme_constant_override("separation", 4 if compact else 6)
	cols.add_child(coll)
	var ch := Label.new()
	ch.text = _t("ui.char.formations")
	ch.add_theme_font_size_override("font_size", 12 if compact else 13)
	ch.add_theme_color_override("font_color", Color("#E5D1A4"))
	ch.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if compact else HORIZONTAL_ALIGNMENT_CENTER
	coll.add_child(ch)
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
		vsep1.custom_minimum_size = Vector2(1, 0)
		vsep1.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cols.add_child(vsep1)
	# C2 the board
	var centre := VBoxContainer.new()
	centre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	centre.size_flags_stretch_ratio = 1.8
	centre.add_theme_constant_override("separation", 4 if compact else 5)
	cols.add_child(centre)
	var plaque_prefix: String = _t("ui.char.ambush_blind_2") if is_ambush_slot else _t("odds.foreseen.label")
	var plaque: PanelContainer = Illustrated.plaque(("%s · %s · %s" % [plaque_prefix, str(cur.name), str(cur.name_vi)]) if not cur.is_empty() else _t("ui.char.plain_row", {"p0": plaque_prefix}))
	plaque.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if compact:
		plaque.add_theme_stylebox_override("panel", Illustrated.box(Color("#2A1A12"), Illustrated.BRASS, 2, 3.0, 2))
		var pl_lbl: Label = plaque.find_child("PlaqueLabel", true, false) as Label
		if pl_lbl != null:
			pl_lbl.add_theme_font_size_override("font_size", 18)
	centre.add_child(plaque)
	if cur.is_empty():
		_active_board = null
		var row := HFlowContainer.new()
		row.name = "PlainRow"
		row.add_theme_constant_override("h_separation", 8)
		row.add_theme_constant_override("v_separation", 8)
		centre.add_child(row)
		for a in Array(f.get("pool", [])):
			row.add_child(_art_icon(str(a.icon), 56.0, str(a.name)))
		var plain_note := Label.new()
		plain_note.text = _t("ui.char.no_rules_no_reservation_no_fuel_choose_a_for")
		plain_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		plain_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plain_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		plain_note.add_theme_font_size_override("font_size", 13)
		plain_note.add_theme_color_override("font_color", Color("#E8DFC8"))
		centre.add_child(plain_note)
	else:
		var board_frame := PanelContainer.new()
		board_frame.name = "BoardFrame"
		board_frame.add_theme_stylebox_override("panel", Illustrated.box(Color("#140E0B"), Color("#9E7F45"), 1, 2.0, 2))
		board_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var board := FormationBoard.new()
		board.name = "Board"
		board.custom_minimum_size = Vector2(0, 220 if compact else 320)
		board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		board.node_px = 21.0 if compact else 34.0
		board.selected = _sel_node
		board.dim = 0.88 if is_ambush_slot else 1.0
		board.preset_badge_text = _t("ui.char.ambush_blind_carried_70_50_0_lt") if is_ambush_slot else (_t("ui.char.foreseen_laid_100") if active_lay else _t("ui.char.foreseen_carried_70"))
		board.show_view(cur)
		board.node_pressed.connect(_on_formation_node.bind(look_only))
		_active_board = board
		board_frame.add_child(board)
		centre.add_child(board_frame)
		# the level track: centered luminous pips on their own row, caption and Raise action crisply aligned beneath
		var lt := HBoxContainer.new()
		lt.name = "LevelTrack"
		lt.alignment = BoxContainer.ALIGNMENT_CENTER
		lt.add_theme_constant_override("separation", 6)
		centre.add_child(lt)
		for L in range(1, int(cur.max_level) + 1):
			var pip := Label.new()
			pip.text = "●" if L <= int(cur.level_eff) else "○"
			pip.add_theme_color_override("font_color", Color("#E3B860") if L <= int(cur.level_eff) else Color("#8A7A5A"))
			pip.add_theme_font_size_override("font_size", 24)
			lt.add_child(pip)
		var lt_meta := HFlowContainer.new()
		lt_meta.name = "LevelMeta"
		lt_meta.alignment = FlowContainer.ALIGNMENT_CENTER
		lt_meta.add_theme_constant_override("h_separation", 10)
		lt_meta.add_theme_constant_override("v_separation", 4)
		lt_meta.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		centre.add_child(lt_meta)
		var lw := Label.new()
		lw.name = "LevelCaption"
		lw.text = _level_words(cur)
		lw.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lw.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		lw.add_theme_font_size_override("font_size", 13)
		lw.add_theme_color_override("font_color", Color("#E8DFC8"))
		lt_meta.add_child(lw)
		var rz: Dictionary = f.get("raise", {})
		if not is_ambush_slot and int(cur.max_level) > 1 and not rz.is_empty():   # F3: raise it a level (at home, for linh thạch)
			var rb := Button.new()
			rb.name = "RaiseFormation"
			rb.text = _t("ui.char.raise_to_level_linh_thach", {"p0": int(rz.target), "p1": int(rz.cost)}) if int(rz.target) <= int(cur.max_level) else _t("ui.char.raise")
			rb.disabled = look_only or not bool(rz.ok)
			rb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			_style_combat_button(rb, 32.0, bool(rz.ok) and not look_only, 13)
			TooltipLayer.set_tip(rb, {"title": _t("ui.char.raise_the_formation"), "summary": str(rz.reason) if not bool(rz.ok) else _t("ui.char.raises_it_a_level_now_higher_levels_are_stro")})
			var rid: String = str(cur.id)
			rb.pressed.connect(func(): action_requested.emit("raise_diagram", [rid]))
			lt_meta.add_child(rb)
		if str(cur.get("idea", "")) != "":
			var idea := Label.new()
			idea.name = "FormationIdea"
			idea.text = str(cur.idea)
			idea.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			idea.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			idea.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			idea.add_theme_font_size_override("font_size", 13)
			idea.add_theme_color_override("font_color", Color("#D4C5A6"))
			centre.add_child(idea)
	var pouch: Dictionary = view.get("talisman_pouch", {}) if view.get("talisman_pouch") is Dictionary else {}
	if not pouch.is_empty():
		_build_talisman_pouch_subrow(pouch, centre, look_only)
	if not compact:
		var vsep2 := ColorRect.new()
		vsep2.color = Color("#9E7F45", 0.32)
		vsep2.custom_minimum_size = Vector2(1, 0)
		vsep2.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cols.add_child(vsep2)
	# C3 the arts
	var arts := VBoxContainer.new()
	arts.name = "Arts"
	arts.custom_minimum_size = Vector2(0 if compact else 224, 0)
	arts.add_theme_constant_override("separation", 6)
	cols.add_child(arts)
	var ah := Label.new()
	ah.text = _t("ui.char.your_arts")
	ah.add_theme_font_size_override("font_size", 13)
	ah.add_theme_color_override("font_color", Color("#E5D1A4"))
	ah.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if compact else HORIZONTAL_ALIGNMENT_CENTER
	arts.add_child(ah)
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
	for raw_a in Array(f.get("pool", [])):
		var a_view: Dictionary = (raw_a as Dictionary).duplicate()
		if is_ambush_slot:
			var at_idx: int = active_placement.find(str(a_view.get("id", "")))
			a_view["node"] = at_idx + 1 if at_idx >= 0 else 0
		alist.add_child(_art_card(a_view, look_only or cur.is_empty(), _active_board))
	if _sel_node > 0 and not cur.is_empty():
		var held: String = ""
		for nd in Array(cur.nodes):
			if int(nd.n) == _sel_node:
				held = str(nd.art)
		var hint_box := PanelContainer.new()
		hint_box.name = "NodeSelectedHint"
		hint_box.add_theme_stylebox_override("panel", Illustrated.box(Color("#2A1C12"), Color("#C9A25A"), 1, 7.0, 3))
		hint_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hint := Label.new()
		hint.text = _t("ui.char.node_selected_click_an_art_to_place_it", {"p0": _sel_node})
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hint.add_theme_font_size_override("font_size", 12)
		hint.add_theme_color_override("font_color", Color("#F4E5C0"))
		hint_box.add_child(hint)
		arts.add_child(hint_box)
		if held != "":
			var empty := Button.new()
			empty.name = "EmptyNode"
			empty.text = _t("ui.char.empty_node", {"p0": _sel_node})
			empty.disabled = look_only
			empty.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_style_combat_button(empty, 34.0, false, 13)
			var nsel: int = _sel_node
			var slot_name: String = _formation_preset_slot
			empty.pressed.connect(func():
				_sel_node = 0
				if slot_name == "ambush":
					action_requested.emit("place_diagram_preset_art", ["ambush", nsel, ""])
				else:
					action_requested.emit("place_diagram_art", [nsel, ""]))
			arts.add_child(empty)
	if not pouch.is_empty():
		_build_pouch_assign_cards(pouch, arts, look_only)
	if not pouch.is_empty():
		_build_guard_inspector(pouch, box, look_only)
	# C4 the price of the choice (4 uniform-height tiles across)
	var prices: GridContainer = Illustrated.grid(box, 2 if compact else 4, 8)
	prices.name = "Prices"
	var short: bool = (not is_ambush_slot) and active_fuel > stones and not cur.is_empty()
	var fuel_val: String = _t("ui.char.n_0_linh_thach_carried") if is_ambush_slot else ((_t("ui.char.of_linh_thach", {"p0": active_fuel, "p1": stones})) if not cur.is_empty() else _t("ui.fight.none"))
	var fuel_note: String = _t("ui.char.ambush_blind_never_burns_fuel") if is_ambush_slot else (_t("ui.char.short_carried_at_70") if short else _t("ui.char.burnt_when_a_foreseen_fight_begins"))
	var t_fuel: PanelContainer = Illustrated.tile(Illustrated.tex("res://assets/icons/hud/res_linh_thach.png"), _t("ui.char.lay_fuel"),
		fuel_val, fuel_note, 0.0)
	_polish_xuan_tile(t_fuel, 68.0, 8.0)
	if short:
		var fn: Label = t_fuel.find_child("TileNote", true, false) as Label
		if fn != null:
			fn.add_theme_color_override("font_color", Color("#6E4600"))
	prices.add_child(t_fuel)
	var t_res: PanelContainer = Illustrated.tile(Illustrated.tex("res://assets/icons/hud/res_cultivation.png"), _t("ui.char.linh_luc_reserved"),
		"%.0f %%" % (active_reserved * 100.0), _t("ui.char.cap_with_wards", {"p0": ("%.0f" % ((reserve_cap * 100.0)))}), 0.0)
	_polish_xuan_tile(t_res, 68.0, 8.0)
	prices.add_child(t_res)
	var sh: Dictionary = f.get("shares", {})
	var t_str: PanelContainer = Illustrated.tile(Illustrated.tex("res://assets/icons/hud/res_rating.png"), _t("ui.char.strength"),
		_t("ui.char.ambush_blind_3", {"p0": ("%.0f" % (float(sh.get("carried", 0.7)) * 100.0)), "p1": ("%.0f" % (float(sh.get("blind", 0.5)) * 100.0))}) if is_ambush_slot else (_t("ui.char.laid", {"p0": ("%.0f" % ((float(sh.get("laid", 1.0)) * 100.0)))})),
		_t("ui.char.always_carried_never_laid") if is_ambush_slot else (_t("ui.char.ambush_blind_3", {"p0": ("%.0f" % (float(sh.get("carried", 0.7)) * 100.0)), "p1": ("%.0f" % (float(sh.get("blind", 0.5)) * 100.0))})), 0.0)
	_polish_xuan_tile(t_str, 68.0, 8.0)
	prices.add_child(t_str)
	var lay := Button.new()
	lay.name = "LayToggle"
	lay.toggle_mode = true
	var lay_on: bool = active_lay
	lay.button_pressed = lay_on
	lay.text = ""
	lay.disabled = look_only or cur.is_empty() or is_ambush_slot
	lay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lay.custom_minimum_size = Vector2(0, 68)
	var lay_norm_edge: Color = Color("#7A5C38") if lay_on else Color("#8A7355")
	lay.add_theme_stylebox_override("normal", Illustrated.recess(Color("#EFE9D8"), lay_norm_edge, 2 if lay_on else 1, 8.0, 3))
	lay.add_theme_stylebox_override("pressed", Illustrated.recess(Color("#E4D7B8"), Color("#5E4316"), 2, 8.0, 3))
	lay.add_theme_stylebox_override("hover", Illustrated.recess(Color("#E6D9BC"), Color("#5E4316"), 2 if lay_on else 1, 8.0, 3))
	lay.add_theme_stylebox_override("hover_pressed", Illustrated.recess(Color("#E4D7B8"), Color("#4A3316"), 2, 8.0, 3))
	lay.add_theme_stylebox_override("focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	lay.add_theme_stylebox_override("disabled", Illustrated.recess(Color("#E6DEC9"), Color("#8C724A"), 1, 8.0, 3))
	var lay_row := HBoxContainer.new()
	lay_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	lay_row.offset_left = 8
	lay_row.offset_right = -8
	lay_row.offset_top = 6
	lay_row.offset_bottom = -6
	lay_row.add_theme_constant_override("separation", 8)
	lay_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay.add_child(lay_row)
	var lay_ic := TextureRect.new()
	lay_ic.name = "LayIcon"
	lay_ic.texture = Illustrated.tex("res://assets/icons/hud/res_renown.png")
	lay_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lay_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	lay_ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	lay_ic.custom_minimum_size = Vector2(34, 34)
	lay_ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lay_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay_row.add_child(lay_ic)
	var lay_col := VBoxContainer.new()
	lay_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lay_col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lay_col.add_theme_constant_override("separation", 1)
	lay_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay_row.add_child(lay_col)
	var lay_title := Label.new()
	lay_title.name = "LayTitle"
	lay_title.text = _t("ui.char.ambush_blind_mode") if is_ambush_slot else _t("ui.char.lay_when_foreseen")
	lay_title.theme_type_variation = &"RowLabel"
	lay_title.add_theme_color_override("font_color", Color("#5A4E3E"))
	lay_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lay_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay_col.add_child(lay_title)
	var lay_status := Label.new()
	lay_status.name = "LayStatus"
	lay_status.text = _t("ui.char.carried_0_lt") if is_ambush_slot else (_t("ui.char.on_100_laid") if lay_on else _t("ui.char.off_70_carried"))
	lay_status.add_theme_font_size_override("font_size", 16)
	lay_status.add_theme_color_override("font_color", Color("#1B5E20") if lay_on else Color("#4E4234"))
	lay_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lay_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay_col.add_child(lay_status)
	var lay_hint := Label.new()
	lay_hint.name = "LayHint"
	lay_hint.text = _t("ui.char.locked_carried_in_surprise_fights") if is_ambush_slot else (_t("ui.char.burns_fuel_click_to_toggle") if lay_on else _t("ui.char.burns_no_fuel_click_to_toggle"))
	lay_hint.add_theme_font_size_override("font_size", 12)
	lay_hint.add_theme_color_override("font_color", Color("#4E4234"))
	lay_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lay_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lay_col.add_child(lay_hint)
	lay.accessibility_name = _t("ui.char.ambush_blind_mode_carried_only_0_linh_thach") if is_ambush_slot else (_t("ui.char.lay_when_foreseen_2", {"p0": (_t("ui.char.on_100_laid_2") if lay_on else _t("ui.char.off_70_carried_2"))}))
	TooltipLayer.set_tip(lay, {"title": _t("ui.char.ambush_blind_mode") if is_ambush_slot else _t("ui.char.lay_when_foreseen"),
		"summary": _t("ui.char.surprise_encounters_never_allow_laying_a_dia") if is_ambush_slot else _t("ui.char.on_in_a_foreseen_fight_the_formation_is_laid")})
	lay.toggled.connect(func(on: bool): action_requested.emit("set_diagram_lay", [on]))
	prices.add_child(lay)


func _build_talisman_pouch_subrow(pouch: Dictionary, parent: Control, look_only: bool) -> void:
	var wrap := PanelContainer.new()
	wrap.name = "TalismanPouchRow"
	wrap.add_theme_stylebox_override("panel", Illustrated.box(Color("#140E0B"), Color("#9E7F45"), 1, 6.0, 3))
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(wrap)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	wrap.add_child(col)
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	col.add_child(hdr)
	var tag := Label.new()
	tag.name = "OutsideFormationLabel"
	tag.text = _t("ui.char.outside_formation_dedicated_talisman_slots")
	tag.add_theme_font_size_override("font_size", 12)
	tag.add_theme_color_override("font_color", Color("#E5D1A4"))
	tag.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tag.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.add_child(tag)
	var slotted_combat: Array = Array(pouch.get("slotted_combat", []))
	var slot_cap: int = maxi(1, int(pouch.get("slot_cap", 2)))
	var fight_cap: int = maxi(1, int(pouch.get("fight_stock_cap", 3)))
	var free_slots: int = int(pouch.get("free_slots_talisman", 0))
	var cnt := Label.new()
	cnt.name = "TalismanSlotCount"
	cnt.text = _t("ui.char.slots_cap", {"p0": slotted_combat.size(), "p1": slot_cap, "p2": fight_cap, "p3": (" · +%d free" % free_slots) if free_slots > 0 else ""})
	cnt.add_theme_font_size_override("font_size", 12)
	cnt.add_theme_color_override("font_color", Color("#D8CFC0"))
	hdr.add_child(cnt)
	var bar := HFlowContainer.new()
	bar.name = "TalismanSlotBar"
	bar.add_theme_constant_override("h_separation", 6)
	bar.add_theme_constant_override("v_separation", 6)
	col.add_child(bar)
	for raw_s in slotted_combat:
		if not (raw_s is Dictionary):
			continue
		var sl: Dictionary = raw_s as Dictionary
		var tmpl: String = str(sl.get("template", ""))
		var nm: String = str(sl.get("name", tmpl))
		var tier: int = int(sl.get("tier", 0))
		var owned_q: int = int(sl.get("owned_qty", 0))
		var stock: int = mini(owned_q, fight_cap)
		var b := Button.new()
		b.name = "SlottedTalisman_" + tmpl
		b.text = "%s · ×%d/%d" % [nm, stock, fight_cap]
		b.custom_minimum_size = Vector2(0, 32)
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", Color("#F4F1E8"))
		b.add_theme_color_override("font_hover_color", Color("#FFF5D6"))
		b.add_theme_color_override("font_focus_color", Color("#FFF5D6"))
		var edge_col: Color = Color("#BFB39A") if tmpl == "kim_cuong" else Color("#B08D57")
		var make_slot_sb := func(bg: Color, edge: Color, bw: int) -> StyleBoxFlat:
			var sb := Illustrated.box(bg, edge, bw, 6.0, 3)
			sb.content_margin_left = 8.0
			sb.content_margin_right = 8.0
			return sb
		b.add_theme_stylebox_override("normal", make_slot_sb.call(Color("#1D130D"), edge_col, 1))
		b.add_theme_stylebox_override("hover", make_slot_sb.call(Color("#2F2016"), Color("#E3B860"), 1))
		b.add_theme_stylebox_override("pressed", make_slot_sb.call(Color("#140E0B"), Color("#E3B860"), 2))
		b.add_theme_stylebox_override("focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
		b.add_theme_stylebox_override("disabled", make_slot_sb.call(Color("#16100C"), Color(edge_col, 0.45), 1))
		var g_spec: Array = Array(sl.get("guard_spec", []))
		var g_spec_s: String = format_guard_spec(g_spec, "AND", _loc())
		b.accessibility_name = _t("ui.char.talisman_slot_a11y", {"name": nm, "tier": tier, "stock": stock, "cap": fight_cap, "guard": g_spec_s})
		TooltipLayer.set_tip(b, {
			"title": "%s (T%d)" % [nm, tier],
			"fact": _t("ui.char.owned_per_fight_cap_outside_formation", {"p0": owned_q, "p1": fight_cap}),
			"summary": _t("ui.char.guard_click_to_configure_guard_in_inspector", {"p0": g_spec_s}),
		})
		b.pressed.connect(func(): set_guard_inspector_open(true, tmpl))
		bar.add_child(b)
	for ei in range(slotted_combat.size(), slot_cap):
		var empty_chip := PanelContainer.new()
		empty_chip.name = "EmptyTalismanSlot_%d" % ei
		empty_chip.custom_minimum_size = Vector2(0, 32)
		empty_chip.add_theme_stylebox_override("panel", Illustrated.box(Color("#1A120D"), Color("#7A6342"), 1, 6.0, 3))
		var el := Label.new()
		el.text = _t("ui.char.empty_talisman_slot")
		el.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		el.add_theme_font_size_override("font_size", 12)
		el.add_theme_color_override("font_color", Color("#C8B89A"))
		empty_chip.add_child(el)
		bar.add_child(empty_chip)
	var spb: Dictionary = Dictionary(pouch.get("slotted_phu_bao", {}))
	if not spb.is_empty() and str(spb.get("item_id", "")) != "":
		var pb_name: String = str(spb.get("name", "Talisman Treasure"))
		var chg: int = int(spb.get("charges", 3))
		var mchg: int = maxi(1, int(spb.get("max_charges", 3)))
		var pb_tier: int = int(spb.get("tier", 2))
		var p_realm: int = int(pouch.get("realm_index", 0))
		var gap: int = maxi(0, pb_tier - p_realm)
		var pb_btn := Button.new()
		pb_btn.name = "SlottedPhuBao"
		# Slot tile shows numeral `2/3` ONLY — NO `● ● ○` pips on compact slot tiles.
		pb_btn.text = "%s · %d/%d" % [pb_name, chg, mchg]
		pb_btn.custom_minimum_size = Vector2(0, 32)
		pb_btn.add_theme_font_size_override("font_size", 12)
		pb_btn.add_theme_color_override("font_color", Color("#F4F1E8"))
		pb_btn.add_theme_color_override("font_hover_color", Color("#FFF5D6"))
		pb_btn.add_theme_color_override("font_focus_color", Color("#FFF5D6"))
		var pb_edge: Color = Color("#D8CFC0") if chg > 0 else Color("#9E9689", 0.55)
		var make_pb_sb := func(bg: Color, edge: Color, bw: int) -> StyleBoxFlat:
			var sb := Illustrated.box(bg, edge, bw, 6.0, 3)
			sb.content_margin_left = 8.0
			sb.content_margin_right = 8.0
			return sb
		pb_btn.add_theme_stylebox_override("normal", make_pb_sb.call(Color("#1D130D"), pb_edge, 1))
		pb_btn.add_theme_stylebox_override("hover", make_pb_sb.call(Color("#2D241C"), Color("#F4E5C0"), 1))
		pb_btn.add_theme_stylebox_override("pressed", make_pb_sb.call(Color("#140E0B"), Color("#E3B860"), 2))
		pb_btn.add_theme_stylebox_override("focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
		pb_btn.add_theme_stylebox_override("disabled", make_pb_sb.call(Color("#16100C"), Color("#7A7065"), 1))
		var risk_note: String = _t("ui.char.gap_1_realm_requires_pb_windup_channel_qi_co", {"p0": ("%+d" % (gap))}) if gap >= 1 else _t("ui.char.same_tier_seal_no_blood_essence_windup_penal")
		pb_btn.accessibility_name = "%s, %d of %d charges, %s" % [pb_name, chg, mchg, risk_note]
		TooltipLayer.set_tip(pb_btn, {
			"title": "%s (T%d · %d/%d)" % [pb_name, pb_tier, chg, mchg],
			"fact": _t("ui.char.phu_bao_max_1", {"p0": (_t("ui.char.blind_auto_arm_on") if bool(spb.get("blind_auto_arm", true)) else _t("ui.char.blind_auto_arm_off"))}),
			"summary": "%s %s" % [risk_note, _t("ui.char.click_to_open_guard_phu_bao_inspector")],
		})
		pb_btn.pressed.connect(func(): set_guard_inspector_open(true, "phu_bao"))
		bar.add_child(pb_btn)
	else:
		var pb_empty := PanelContainer.new()
		pb_empty.name = "EmptyPhuBaoSlot"
		pb_empty.custom_minimum_size = Vector2(0, 32)
		pb_empty.add_theme_stylebox_override("panel", Illustrated.box(Color("#1A120D"), Color("#7A6342"), 1, 6.0, 3))
		var pel := Label.new()
		pel.text = _t("ui.char.phu_bao_slot_0_1")
		pel.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		pel.add_theme_font_size_override("font_size", 12)
		pel.add_theme_color_override("font_color", Color("#C8B89A"))
		pb_empty.add_child(pel)
		bar.add_child(pb_empty)
	if look_only:
		var lnote := Label.new()
		lnote.name = "PouchLookOnlyNote"
		lnote.text = _t("ui.char.locked_look_only_lock_pouch_changes_disabled")
		lnote.add_theme_font_size_override("font_size", 12)
		lnote.add_theme_color_override("font_color", Color("#E8B058"))
		lnote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(lnote)


func _build_pouch_assign_cards(pouch: Dictionary, parent: Control, look_only: bool) -> void:
	var owned_combat: Array = Array(pouch.get("owned_combat", []))
	var owned_pbs: Array = Array(pouch.get("owned_phu_baos", []))
	if owned_combat.is_empty() and owned_pbs.is_empty():
		return
	var th := Label.new()
	th.name = "PouchAssignHeading"
	th.text = _t("ui.char.combat_talismans_phu_bao")
	th.add_theme_font_size_override("font_size", 12)
	th.add_theme_color_override("font_color", Color("#E5D1A4"))
	th.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(th)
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
		var card := PanelContainer.new()
		card.name = "PouchCombatCard_" + tmpl
		card.add_theme_stylebox_override("panel", Illustrated.box(Color("#2E1E14") if is_slotted else Color("#22160F"), Color("#E3B860") if is_slotted else Color("#8A7355"), 2 if is_slotted else 1, 6.0, 3))
		parent.add_child(card)
		var vstack := VBoxContainer.new()
		vstack.add_theme_constant_override("separation", 5)
		card.add_child(vstack)
		var nl := Label.new()
		nl.text = "%s (T%d) · Owned %d / Cap %d" % [nm, tier, qty, fight_cap]
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.add_theme_color_override("font_color", Color("#FFF5D6") if is_slotted else Color("#E8DFC8"))
		nl.add_theme_font_size_override("font_size", 12)
		vstack.add_child(nl)
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 6)
		vstack.add_child(r)
		var btn := Button.new()
		btn.name = "SlotTalismanBtn_" + tmpl
		btn.text = _t("ui.char.unslot") if is_slotted else _t("ui.char.slot")
		btn.disabled = look_only
		btn.custom_minimum_size = Vector2(60, 32)
		_style_combat_button(btn, 32.0, not is_slotted and not look_only, 12)
		var tip_c: Dictionary = {
			"title": nm,
			"fact": _t("ui.char.owned_per_fight_cap", {"p0": qty, "p1": fight_cap}),
			"summary": _t("ui.side_tree.locked_while_an_event_waits") if look_only else (_t("ui.char.click_to_remove_from_combat_pouch") if is_slotted else _t("ui.char.click_to_assign_into_a_dedicated_combat_tali")),
		}
		TooltipLayer.set_tip(btn, tip_c)
		btn.accessibility_name = "%s %s%s" % [btn.text, nm, (", " + _t("ui.char.locked_2")) if look_only else ""]
		btn.pressed.connect(func(): action_requested.emit("slot_talisman", [{"template_id": tmpl, "tier": tier, "unslot": is_slotted}]))
		r.add_child(btn)
		if look_only:
			r.add_child(lock_badge(tip_c))
		if is_slotted:
			var ib := Button.new()
			ib.name = "InspectTalismanBtn_" + tmpl
			ib.text = _t("ui.char.guard")
			ib.custom_minimum_size = Vector2(58, 32)
			_style_combat_button(ib, 32.0, false, 12)
			TooltipLayer.set_tip(ib, {"title": _t("ui.char.guard_inspector"), "summary": _t("ui.char.configure_firing_guard_for", {"p0": nm})})
			ib.pressed.connect(func(): set_guard_inspector_open(true, tmpl))
			r.add_child(ib)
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
		var card := PanelContainer.new()
		card.name = "PouchPhuBaoCard_" + iid
		card.add_theme_stylebox_override("panel", Illustrated.box(Color("#28211B") if is_slotted else Color("#1E1713"), Color("#D8CFC0") if is_slotted else Color("#8A7355"), 2 if is_slotted else 1, 6.0, 3))
		parent.add_child(card)
		var vstack := VBoxContainer.new()
		vstack.add_theme_constant_override("separation", 5)
		card.add_child(vstack)
		var nl := Label.new()
		nl.text = "%s · %d/%d (T%d · max 1)" % [nm, chg, mchg, tier]
		nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nl.add_theme_color_override("font_color", Color("#FFF5D6") if is_slotted else Color("#E8DFC8"))
		nl.add_theme_font_size_override("font_size", 12)
		vstack.add_child(nl)
		var r := HBoxContainer.new()
		r.add_theme_constant_override("separation", 6)
		vstack.add_child(r)
		var btn := Button.new()
		btn.name = "SlotPhuBaoBtn_" + iid
		btn.text = _t("ui.char.unslot") if is_slotted else _t("ui.char.slot")
		btn.disabled = look_only
		btn.custom_minimum_size = Vector2(60, 32)
		_style_combat_button(btn, 32.0, not is_slotted and not look_only, 12)
		var tip_pb: Dictionary = {
			"title": "%s (%d/%d)" % [nm, chg, mchg],
			"fact": _t("ui.char.phu_bao_t_max_1_slotted", {"p0": tier}),
			"summary": _t("ui.side_tree.locked_while_an_event_waits") if look_only else (_t("ui.char.click_to_unslot_phu_bao") if is_slotted else _t("ui.char.click_to_equip_phu_bao_into_combat_pouch")),
		}
		TooltipLayer.set_tip(btn, tip_pb)
		btn.accessibility_name = "%s %s%s" % [btn.text, nm, (", " + _t("ui.char.locked_2")) if look_only else ""]
		btn.pressed.connect(func(): action_requested.emit("slot_talisman", [{"item_id": iid, "is_phu_bao": true, "unslot": is_slotted}]))
		r.add_child(btn)
		if look_only:
			r.add_child(lock_badge(tip_pb))
		if is_slotted:
			var ib := Button.new()
			ib.name = "InspectPhuBaoBtn_" + iid
			ib.text = _t("ui.char.inspect")
			ib.custom_minimum_size = Vector2(62, 32)
			_style_combat_button(ib, 32.0, false, 12)
			TooltipLayer.set_tip(ib, {"title": _t("ui.char.guard_phu_bao_inspector"), "summary": _t("ui.char.inspect_charges_guard_rules_and_blind_fight")})
			ib.pressed.connect(func(): set_guard_inspector_open(true, "phu_bao"))
			r.add_child(ib)


func _build_guard_inspector(pouch: Dictionary, parent: Control, look_only: bool) -> void:
	var slotted_combat: Array = Array(pouch.get("slotted_combat", []))
	var spb: Dictionary = Dictionary(pouch.get("slotted_phu_bao", {}))
	var has_pb: bool = not spb.is_empty() and str(spb.get("item_id", "")) != ""
	var wrap := VBoxContainer.new()
	wrap.name = "GuardInspectorWrap"
	wrap.add_theme_constant_override("separation", 6)
	parent.add_child(wrap)
	var toggle := Button.new()
	toggle.name = "GuardInspectorToggle"
	var insp_parts: Array[String] = []
	if not slotted_combat.is_empty():
		insp_parts.append(_t("ui.char.talisman_2", {"p0": slotted_combat.size()}) if slotted_combat.size() == 1 else _t("ui.char.talismans", {"p0": slotted_combat.size()}))
	if has_pb:
		insp_parts.append(_t("ui.char.n_1_phu_bao"))
	var insp_summary: String = ("  ·  " + " · ".join(insp_parts)) if not insp_parts.is_empty() else ""
	toggle.text = (_t("ui.char.guard_phu_bao_inspector_2") if _guard_inspector_open else _t("ui.char.guard_phu_bao_inspector_3")) + insp_summary
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_combat_button(toggle, 34.0, _guard_inspector_open, 13)
	TooltipLayer.set_tip(toggle, {
		"title": _t("ui.char.guard_phu_bao_inspector"),
		"summary": _t("ui.char.collapsible_drawer_for_owned_per_fight_cap_f"),
	})
	toggle.pressed.connect(func():
		set_guard_inspector_open(not _guard_inspector_open)
		var tb: Control = find_child("GuardInspectorToggle", true, false) as Control
		if tb != null:
			focus_later(tb))
	wrap.add_child(toggle)
	if not _guard_inspector_open:
		return
	var panel := PanelContainer.new()
	panel.name = "GuardInspectorPanel"
	panel.add_theme_stylebox_override("panel", Illustrated.box(Color("#EFE9D8"), Color("#8C724A"), 1, 10.0, 3))
	wrap.add_child(panel)
	var pcol := VBoxContainer.new()
	pcol.add_theme_constant_override("separation", 6)
	panel.add_child(pcol)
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
	var sel_row := HFlowContainer.new()
	sel_row.name = "InspectorTargetRow"
	sel_row.add_theme_constant_override("h_separation", 6)
	sel_row.add_theme_constant_override("v_separation", 4)
	pcol.add_child(sel_row)
	for raw_s in slotted_combat:
		if not (raw_s is Dictionary):
			continue
		var s: Dictionary = raw_s as Dictionary
		var tk: String = str(s.get("template", ""))
		var sb := Button.new()
		sb.name = "InspectorSelect_" + tk
		sb.text = str(s.get("name", tk))
		sb.toggle_mode = true
		sb.button_pressed = (not is_pb_target and active_key == tk)
		_style_combat_button(sb, 32.0, sb.button_pressed, 12)
		sb.pressed.connect(func(): set_guard_inspector_open(true, tk))
		sel_row.add_child(sb)
	if has_pb:
		var pb_sel := Button.new()
		pb_sel.name = "InspectorSelect_phu_bao"
		pb_sel.text = str(spb.get("name", "Phù Bảo"))
		pb_sel.toggle_mode = true
		pb_sel.button_pressed = is_pb_target
		_style_combat_button(pb_sel, 32.0, is_pb_target, 12)
		pb_sel.pressed.connect(func(): set_guard_inspector_open(true, "phu_bao"))
		sel_row.add_child(pb_sel)
	var fight_cap: int = maxi(1, int(pouch.get("fight_stock_cap", 3)))
	var active_guard: Array = Array(target_entry.get("guard_spec", []))
	var cap_lbl := Label.new()
	cap_lbl.name = "InspectorOwnedCap"
	if is_pb_target:
		cap_lbl.text = _t("ui.char.tier_charges", {"p0": str(spb.get("name", "Phù Bảo")), "p1": int(spb.get("tier", 2)), "p2": int(spb.get("charges", 3)), "p3": maxi(1, int(spb.get("max_charges", 3)))})
	else:
		cap_lbl.text = _t("ui.char.t_owned_per_fight_cap", {"p0": str(target_entry.get("name", active_key)), "p1": int(target_entry.get("tier", 0)), "p2": int(target_entry.get("owned_qty", 0)), "p3": fight_cap})
	cap_lbl.theme_type_variation = &"HeadingLabel"
	cap_lbl.add_theme_color_override("font_color", Color("#1E1812"))
	pcol.add_child(cap_lbl)
	if is_pb_target:
		var pips_row: HBoxContainer = ItemCardView.make_phu_bao_pips_row(int(spb.get("charges", 3)), maxi(1, int(spb.get("max_charges", 3))), false)
		pips_row.name = "InspectorPhuBaoPips"
		pcol.add_child(pips_row)
		var pb_tier: int = int(spb.get("tier", 2))
		var p_realm: int = int(pouch.get("realm_index", 0))
		var gap: int = maxi(0, pb_tier - p_realm)
		if gap >= 1:
			var risk_box := PanelContainer.new()
			risk_box.name = "PhuBaoRiskDisclosure"
			risk_box.add_theme_stylebox_override("panel", Illustrated.box(Color("#F2E4C4"), Color("#B08D57"), 1, 6.0, 2))
			var rl := Label.new()
			var wu_s: float = float(spb.get("pb_windup_s", 1.5 if gap == 1 else 2.5))
			var qi_pct: int = roundi(float(spb.get("qi_cost_share", 0.35 if gap == 1 else 0.60)) * 100.0)
			rl.text = _t("ui.char.gap_seal_pb_windup_s_channel_spiritual_power", {"p0": gap, "p1": ("%.1f" % (wu_s)), "p2": qi_pct})
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rl.add_theme_color_override("font_color", Color("#4A2F00"))
			rl.add_theme_font_size_override("font_size", 12)
			risk_box.add_child(rl)
			pcol.add_child(risk_box)
		if is_trivial_guard(active_guard):
			var warn_box := PanelContainer.new()
			warn_box.name = "PhuBaoGuardWarning"
			warn_box.add_theme_stylebox_override("panel", Illustrated.box(Color("#F2E4C4"), Color("#C98A28"), 1, 6.0, 2))
			var wl := Label.new()
			wl.text = _t("ui.char.always_true_guard_this_phu_bao_will_fire_imm")
			wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			wl.add_theme_color_override("font_color", Color("#6E4600"))
			wl.add_theme_font_size_override("font_size", 12)
			warn_box.add_child(wl)
			warn_box.accessibility_name = wl.text
			pcol.add_child(warn_box)
		var blind_row := HBoxContainer.new()
		blind_row.name = "BlindAutoArmRow"
		blind_row.add_theme_constant_override("separation", 6)
		var blind_chk := CheckButton.new()
		blind_chk.name = "BlindAutoArmToggle"
		blind_chk.text = _t("ui.char.blind_fight_auto_arm")
		blind_chk.button_pressed = bool(spb.get("blind_auto_arm", true))
		blind_chk.disabled = look_only
		_style_combat_button(blind_chk, 34.0, blind_chk.button_pressed, 13)
		var btip: Dictionary = {"title": _t("ui.char.blind_fight_auto_arm"), "summary": _t("ui.side_tree.locked_while_an_event_waits") if look_only else _t("ui.char.guard.blind_auto_arm_helper")}
		TooltipLayer.set_tip(blind_chk, btip)
		blind_chk.toggled.connect(func(on: bool): action_requested.emit("set_phu_bao_blind_auto_arm", [on]))
		blind_row.add_child(blind_chk)
		if look_only:
			blind_row.add_child(lock_badge(btip))
		pcol.add_child(blind_row)
		var bhelp := Label.new()
		bhelp.name = "BlindAutoArmHelper"
		bhelp.text = _t("ui.char.guard.blind_auto_arm_helper")
		bhelp.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bhelp.add_theme_font_size_override("font_size", 12)
		bhelp.add_theme_color_override("font_color", Color("#4E4234"))
		pcol.add_child(bhelp)
	var cur_g := Label.new()
	cur_g.name = "InspectorCurrentGuard"
	cur_g.text = _t("ui.char.active_guard", {"p0": format_guard_spec(active_guard, "AND", _loc())})
	cur_g.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	cur_g.add_theme_color_override("font_color", Color("#1E1812"))
	pcol.add_child(cur_g)
	# 6 canonical Guard Presets (including Low Power — Own Spiritual Power <= 50%).
	var ph := Label.new()
	ph.text = _t("ui.char.guard_presets")
	ph.theme_type_variation = &"RowLabel"
	ph.add_theme_color_override("font_color", Color("#5A4E3E"))
	pcol.add_child(ph)
	var prow := HFlowContainer.new()
	prow.name = "GuardPresetRow"
	prow.add_theme_constant_override("h_separation", 6)
	prow.add_theme_constant_override("v_separation", 4)
	pcol.add_child(prow)
	for preset in GUARD_PRESETS:
		var pid: String = str(preset.get("id", ""))
		var plbl: String = _guard_preset_label(pid, str(preset.get("label", pid)))
		var pspec: Array = Array(preset.get("guard_spec", [])).duplicate(true)
		var pb := Button.new()
		pb.name = "GuardPreset_" + pid
		pb.text = plbl
		pb.disabled = look_only
		_style_combat_button(pb, 32.0, false, 12)
		var ptip: Dictionary = {"title": plbl, "summary": _t("ui.side_tree.locked_while_an_event_waits") if look_only else _t("ui.char.apply_this_firing_guard_preset")}
		TooltipLayer.set_tip(pb, ptip)
		pb.pressed.connect(func():
			var payload: Dictionary = {"guard_spec": pspec}
			if is_pb_target:
				payload["is_phu_bao"] = true
			else:
				payload["template_id"] = active_key
			action_requested.emit("set_talisman_guard", [payload]))
		prow.add_child(pb)
	# Custom 1–2 AND/OR Predicate Guard Editor.
	var ch_lbl := Label.new()
	ch_lbl.text = _t("ui.char.custom_guard_12_predicates")
	ch_lbl.theme_type_variation = &"RowLabel"
	ch_lbl.add_theme_color_override("font_color", Color("#5A4E3E"))
	pcol.add_child(ch_lbl)
	var ed := VBoxContainer.new()
	ed.name = "CustomGuardEditor"
	ed.add_theme_constant_override("separation", 4)
	pcol.add_child(ed)
	if _custom_guard_preds.is_empty():
		_custom_guard_preds = [{"read": "own.hp_share", "op": "<=", "value": 0.50}]
	var p1_dict: Dictionary = _custom_guard_preds[0] as Dictionary
	var p1_row := HBoxContainer.new()
	p1_row.add_theme_constant_override("separation", 6)
	ed.add_child(p1_row)
	var configure_guard_spin := func(sp: SpinBox, opt_idx: int, raw_val: float, preserve_raw: bool) -> void:
		var opt: Dictionary = GUARD_READ_OPTIONS[clampi(opt_idx, 0, GUARD_READ_OPTIONS.size() - 1)]
		var is_pct: bool = bool(opt.get("is_pct", false))
		var mult: float = 100.0 if is_pct else 1.0
		sp.min_value = float(opt.get("min", 0.0)) * mult
		sp.max_value = float(opt.get("max", 1.0)) * mult
		sp.step = maxf(1.0, float(opt.get("step", 0.05)) * mult)
		sp.suffix = "%" if is_pct else ((" " + _t("ui.char.guard.unit_s")) if str(opt.get("read", "")) == "fight.time" else "")
		if preserve_raw:
			sp.value = clampf(roundf(raw_val * mult), sp.min_value, sp.max_value)
		else:
			sp.value = clampf(sp.value, sp.min_value, sp.max_value)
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
	var comb_row := HBoxContainer.new()
	comb_row.add_theme_constant_override("separation", 6)
	ed.add_child(comb_row)
	var comb_btn := Button.new()
	comb_btn.name = "CustomGuardCombinator"
	comb_btn.text = _t("ui.char.combinator", {"p0": _custom_guard_combinator})
	comb_btn.disabled = look_only
	_style_combat_button(comb_btn, 32.0, false, 12)
	comb_btn.pressed.connect(func():
		_custom_guard_combinator = "OR" if _custom_guard_combinator == "AND" else "AND"
		_rebuild_keep("formation")
		var cb: Control = find_child("CustomGuardCombinator", true, false) as Control
		if cb != null:
			focus_later(cb))
	comb_row.add_child(comb_btn)
	var has_p2: bool = _custom_guard_preds.size() >= 2
	var p2_toggle := Button.new()
	p2_toggle.name = "CustomGuardSecondToggle"
	p2_toggle.text = _t("ui.char.remove_2nd_condition") if has_p2 else _t("ui.char.add_2nd_condition")
	p2_toggle.disabled = look_only
	_style_combat_button(p2_toggle, 32.0, false, 12)
	p2_toggle.pressed.connect(func():
		if _custom_guard_preds.size() >= 2:
			_custom_guard_preds = [_custom_guard_preds[0]]
		else:
			_custom_guard_preds.append({"read": "fight.time", "op": ">=", "value": 10.0})
		_rebuild_keep("formation")
		var pt: Control = find_child("CustomGuardSecondToggle", true, false) as Control
		if pt != null:
			focus_later(pt))
	comb_row.add_child(p2_toggle)
	var r2: OptionButton = null
	var op2: OptionButton = null
	var v2: SpinBox = null
	if has_p2:
		var p2_dict: Dictionary = _custom_guard_preds[1] as Dictionary
		var p2_row := HBoxContainer.new()
		p2_row.add_theme_constant_override("separation", 6)
		ed.add_child(p2_row)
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
	var apply_btn := Button.new()
	apply_btn.name = "ApplyCustomGuardBtn"
	apply_btn.text = _t("ui.char.apply_custom_guard")
	apply_btn.disabled = look_only
	apply_btn.theme_type_variation = &"CommitButton"
	apply_btn.custom_minimum_size = Vector2(0, 34)
	apply_btn.add_theme_stylebox_override("focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
	apply_btn.pressed.connect(func():
		var built: Array = []
		var k1: Dictionary = GUARD_READ_OPTIONS[clampi(r1.selected, 0, GUARD_READ_OPTIONS.size() - 1)]
		var val1: float = float(v1.value) / (100.0 if bool(k1.get("is_pct", false)) else 1.0)
		built.append({"read": str(k1.get("read", "own.hp_share")), "op": ops[clampi(op1.selected, 0, ops.size() - 1)], "value": val1})
		if r2 != null and op2 != null and v2 != null:
			var k2: Dictionary = GUARD_READ_OPTIONS[clampi(r2.selected, 0, GUARD_READ_OPTIONS.size() - 1)]
			var val2: float = float(v2.value) / (100.0 if bool(k2.get("is_pct", false)) else 1.0)
			built.append({"read": str(k2.get("read", "fight.time")), "op": ops[clampi(op2.selected, 0, ops.size() - 1)], "value": val2})
		_custom_guard_preds = built.duplicate(true)
		var payload: Dictionary = {"guard_spec": built, "combinator": _custom_guard_combinator}
		if is_pb_target:
			payload["is_phu_bao"] = true
		else:
			payload["template_id"] = active_key
		action_requested.emit("set_talisman_guard", [payload]))
	ed.add_child(apply_btn)


func _level_words(cur: Dictionary) -> String:
	if int(cur.max_level) <= 1:
		return _t("ui.char.one_level_complete_as_taught")
	var L: int = int(cur.level_eff)
	if L >= int(cur.max_level):
		return _t("ui.char.level_of_the_highest", {"p0": L, "p1": int(cur.max_level)})
	var opens: Array = Array(cur.nodes).filter(func(n): return int(n.unlock) == L + 1).map(func(n): return str(n.n))
	var links: int = Array(cur.links).filter(func(l): return int(l.unlock) == L + 1).size()
	var next: String = (_t("ui.char.opens_node", {"p0": ", ".join(opens)})) if not opens.is_empty() else (_t("ui.char.opens_links", {"p0": links}) if links > 0 else _t("ui.char.more_strength"))
	return _t("ui.char.level_of_next_level", {"p0": L, "p1": int(cur.max_level), "p2": next})


func _on_formation_node(n: int, look_only: bool) -> void:
	if look_only:
		return
	var f_cfg: Dictionary = view.get("formations", {}) if view.get("formations") is Dictionary else {}
	var presets: Dictionary = Dictionary(f_cfg.get("presets", {}))
	var cur: Dictionary = Dictionary(Dictionary(presets.get("ambush", {})).get("current", f_cfg.get("ambush_current", {}))) if _formation_preset_slot == "ambush" else Dictionary(Dictionary(presets.get("foreseen", {})).get("current", f_cfg.get("current", {})))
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


# A collection card: the formation's shape as a small gold drawing, its name, and what it is now.
func _formation_card(k: Dictionary, look_only: bool, active_id: String = "") -> Button:
	var b := Button.new()
	b.name = "Formation_" + (str(k.id) if str(k.id) != "" else "plain")
	b.custom_minimum_size = Vector2(225, 62) if not compact else Vector2(186, 46)
	if not compact:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var is_set: bool = (str(k.id) == active_id) if active_id != "" else (bool(k.get("ambush_set", false)) if _formation_preset_slot == "ambush" else bool(k.set))
	var can_use: bool = bool(k.can)
	b.toggle_mode = true
	b.button_pressed = is_set
	b.disabled = look_only or not can_use
	if is_set:
		b.add_theme_stylebox_override("normal", Illustrated.box(Color("#342215"), Color("#E3B860"), 2, 4.0, 3))
		b.add_theme_stylebox_override("pressed", Illustrated.box(Color("#342215"), Color("#E3B860"), 2, 4.0, 3))
		b.add_theme_stylebox_override("hover", Illustrated.box(Color("#412B1B"), Color("#F0CC7A"), 2, 4.0, 3))
		b.add_theme_stylebox_override("hover_pressed", Illustrated.box(Color("#412B1B"), Color("#F0CC7A"), 2, 4.0, 3))
		b.add_theme_stylebox_override("focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
		b.add_theme_stylebox_override("disabled", Illustrated.box(Color("#2A1C12"), Color("#A58A5D"), 2, 4.0, 3))
	else:
		b.add_theme_stylebox_override("normal", Illustrated.box(Color("#22160F"), Color("#8A7355"), 1, 4.0, 3))
		b.add_theme_stylebox_override("pressed", Illustrated.box(Color("#342215"), Color("#E3B860"), 2, 4.0, 3))
		b.add_theme_stylebox_override("hover", Illustrated.box(Color("#322116"), Color("#C9A25A"), 1, 4.0, 3))
		b.add_theme_stylebox_override("hover_pressed", Illustrated.box(Color("#412B1B"), Color("#F0CC7A"), 2, 4.0, 3))
		b.add_theme_stylebox_override("focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
		b.add_theme_stylebox_override("disabled", Illustrated.box(Color("#1A110C"), Color("#5E4D37"), 1, 4.0, 3))
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 5 if compact else 6
	row.offset_right = -5 if compact else -6
	row.add_theme_constant_override("separation", 6 if compact else 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var th := FormationBoard.new()
	th.thumb = true
	th.custom_minimum_size = Vector2(34, 34) if compact else Vector2(44, 44)
	th.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.mouse_filter = Control.MOUSE_FILTER_IGNORE
	th.dim = 1.0 if can_use else 0.45
	var kv: Dictionary = k.view
	if Array(kv.get("nodes", [])).is_empty():   # the Plain Row: a row of dots
		kv = {"nodes": [{"pos": [0, 0], "open": true}, {"pos": [1, 0], "open": true}, {"pos": [2, 0], "open": true}], "links": [], "figure": []}
	th.show_view(kv)
	row.add_child(th)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", 0 if compact else 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var nm := Label.new()
	nm.name = "FormationName"
	nm.text = str(k.name) + ("  ✓" if is_set else "")
	var title_col: Color = Color("#FFF5D6") if is_set else (Color("#E8DFC8") if can_use else Color("#A89A82"))
	nm.add_theme_color_override("font_color", title_col)
	nm.add_theme_font_size_override("font_size", 13 if compact else 14)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(nm)
	var sub := Label.new()
	var vv: Dictionary = k.view
	sub.text = str(k.get("name_vi", "")) if str(k.id) == "" else (_t("ui.char.nodes_l", {"p0": int(vv.get("open_nodes", 0)), "p1": int(vv.get("level_eff", 1))}))
	var sub_col: Color = Color("#E3D2AE") if is_set else (Color("#C8B89A") if can_use else Color("#8E816C"))
	sub.add_theme_color_override("font_color", sub_col)
	sub.add_theme_font_size_override("font_size", 11 if compact else 12)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(sub)
	TooltipLayer.set_tip(b, {"title": "%s · %s" % [str(k.name), str(k.get("name_vi", ""))], "fact": str(k.reason) if not can_use else "",
		"summary": str(vv.get("idea", "")) + (("  " + _t("ui.char.taught_by", {"p0": str(vv.taught_by)})) if str(vv.get("taught_by", "")) != "" else "")})
	b.accessibility_name = "%s, %s%s" % [str(k.name), _t("ui.char.set") if is_set else _t("ui.char.known"), (", " + str(k.reason)) if not can_use else ""]
	var id: String = str(k.id)
	var slot_name: String = _formation_preset_slot
	b.pressed.connect(func():
		_sel_node = 0
		if slot_name == "ambush":
			action_requested.emit("set_diagram_preset", ["ambush", id, false])
		else:
			action_requested.emit("set_diagram", [id]))
	return b


# An art card: its painted icon, name, and where it sits; with a node selected, a click places it there.
func _art_card(a: Dictionary, disabled: bool, board: FormationBoard = null) -> Button:
	var b := Button.new()
	b.name = "Art_" + str(a.id)
	b.custom_minimum_size = Vector2(220 if not compact else 196, 72)
	if not compact:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var can_place: bool = not disabled and _sel_node > 0
	b.disabled = not can_place
	if can_place:
		b.add_theme_stylebox_override("normal", Illustrated.recess(Color("#EFE9D8"), Color("#5E4316"), 2, 4.0, 3))
		b.add_theme_stylebox_override("hover", Illustrated.recess(Color("#E6D9BC"), Color("#4A3316"), 2, 4.0, 3))
		b.add_theme_stylebox_override("pressed", Illustrated.recess(Color("#DDD0B0"), Color("#4A3316"), 2, 4.0, 3))
		b.add_theme_stylebox_override("focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
		b.add_theme_stylebox_override("disabled", Illustrated.recess(Color("#EFE9D8"), Color("#8C724A"), 1, 4.0, 3))
	else:
		b.add_theme_stylebox_override("normal", Illustrated.recess(Color("#EFE9D8"), Color("#8C724A"), 1, 4.0, 3))
		b.add_theme_stylebox_override("hover", Illustrated.recess(Color("#E6D9BC"), Color("#7A5C38"), 1, 4.0, 3))
		b.add_theme_stylebox_override("pressed", Illustrated.recess(Color("#DDD0B0"), Color("#7A5C38"), 1, 4.0, 3))
		b.add_theme_stylebox_override("focus", RosewoodTheme.focus_ring(Illustrated.BONE, RosewoodTheme.FOCUS_INNER))
		b.add_theme_stylebox_override("disabled", Illustrated.recess(Color("#EFE9D8"), Color("#8C724A"), 1, 4.0, 3))
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 6
	row.offset_right = -6
	row.offset_top = 4
	row.offset_bottom = -4
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var ic := _art_icon(str(a.icon), 48.0, str(a.name))
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(ic)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", 2)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(col)
	var nm := Label.new()
	nm.name = "ArtName"
	nm.text = str(a.name)
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nm.add_theme_color_override("font_color", Color("#1E1812"))
	nm.add_theme_font_size_override("font_size", 14)
	nm.add_theme_constant_override("line_spacing", -2)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(nm)
	var where := Label.new()
	where.name = "ArtWhere"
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
	where.add_theme_font_size_override("font_size", 12)
	where.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(where)
	b.accessibility_name = "%s, %s" % [str(a.name), where.text]
	TooltipLayer.set_tip(b, {"title": str(a.name), "fact": where.text, "summary": _t("ui.char.select_a_node_on_the_board_then_click_this_a") if _sel_node == 0 else _t("ui.char.place_it_in_node", {"p0": _sel_node})})
	var aid: String = str(a.id)
	var slot_name: String = _formation_preset_slot
	b.pressed.connect(func():
		var n: int = _sel_node
		_sel_node = 0
		if slot_name == "ambush":
			action_requested.emit("place_diagram_preset_art", ["ambush", n, aid])
		else:
			action_requested.emit("place_diagram_art", [n, aid]))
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


func _art_icon(path: String, px: float, what: String) -> Control:
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Illustrated.box(Color("#120B07"), Color("#9E7F45"), 1, 2.0, 3))
	frame.custom_minimum_size = Vector2(px, px)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var t := TextureRect.new()
	t.texture = Illustrated.tex(path)
	if t.texture == null:
		t.texture = PlaceholderArt.texture()
		t.stretch_mode = TextureRect.STRETCH_TILE
	else:
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	frame.add_child(t)
	TooltipLayer.set_tip(frame, what)
	return frame


func _combat_group_label(group_id: String) -> String:
	match group_id:
		"Defence": return _t("ui.char.combat_group.defence")
		"Offence": return _t("ui.char.combat_group.offence")
		"Sustain": return _t("ui.char.combat_group.sustain")
		"Resistances": return _t("ui.char.combat_group.resistances")
	return _t_dyn(group_id)


func _combat_hint_text(k: String) -> String:
	match k:
		"ward_pts": return _t("ui.char.combat_hint.ward_pts")
		"ward_layer": return _t("ui.char.combat_hint.ward_layer")
		"block": return _t("ui.char.combat_hint.block")
		"body_shield": return _t("ui.char.combat_hint.body_shield")
		"evade": return _t("ui.char.combat_hint.evade")
		"soul_res": return _t("ui.char.combat_hint.soul_res")
		"crit": return _t("ui.char.combat_hint.crit")
		"crit_mult": return _t("ui.char.combat_hint.crit_mult")
		"hregen": return _t("ui.char.combat_hint.hregen")
	return _t("ui.char.combat_hint.resistance_default")


func _build_combat_numbers(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "combat", _t("ui.char.combat_numbers"))
	var rows: Array = Array(v.get("combat", []))
	if rows.is_empty():
		line("—", box)
		return
	var by_key: Dictionary = {}
	for st in rows:
		by_key[str(st.key)] = st
	var groups: Array = COMBAT_GROUPS.duplicate(true)
	var res_keys: Array = rows.filter(func(st): return str(st.key).begins_with("resist:")).map(func(st): return str(st.key))
	if not res_keys.is_empty():
		groups.append(["Resistances", res_keys])
	for g in groups:
		var keys: Array = Array(g[1]).filter(func(k): return by_key.has(k))
		if keys.is_empty():
			continue
		var h := Label.new()
		h.text = _combat_group_label(str(g[0]))
		h.theme_type_variation = &"RowLabel"
		box.add_child(h)
		var grid: GridContainer = Illustrated.grid(box, 2 if compact else 4, 8)
		grid.name = "CombatGroup_" + str(g[0]).replace(" ", "_")
		for k in keys:
			var st: Dictionary = by_key[k]
			var val: float = float(st.value)
			var shown: String = ("%.0f %%" % (val * 100.0)) if k in COMBAT_SHARES else num(val)
			if k == "crit_mult":
				shown = "x%.2f" % val
			var label: String = _t_dyn(str(st.label)).trim_prefix(_t("ui.char.resistance"))
			var tl: PanelContainer = Illustrated.tile(null, label, shown, "", 0.0)
			_polish_xuan_tile(tl, 0.0, 7.0)
			tl.name = "Stat_" + str(k).replace(":", "_")
			TooltipLayer.set_tip(tl, {"title": _t_dyn(str(st.label)), "fact": shown,
				"summary": _combat_hint_text(str(k)) + " " + _t("ui.char.from_the_fighter_the_game_compiles_for_your")})
			grid.add_child(tl)


func _build_cong_phap(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "cong_phap", _t("ui.char.cong_phap"))
	line(_t("ui.char.speed_factor") + " " + str(v.get("speed_label", "")), box)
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
		var is_active_slot: bool = _chooser_slot.get("slot", "") == slot_id and int(_chooser_slot.get("index", -1)) == idx
		var label: String = str(slot_names.get(slot_id, slot_id)) + ((" %d" % (idx + 1)) if slot_id == "aux" else "")
		var t: Dictionary = s.get("tech", {})
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cards.add_child(col)
		var sub: String = ""
		if not t.is_empty():
			sub = "L%d/%d" % [int(t.get("layer", 0)), int(t.get("layers", 0))]
		var cd: PanelContainer = Illustrated.card(_tech_icon(t), label, str(t.get("name", "")) if not t.is_empty() else _t("ui.char.empty"), sub)
		cd.name = "SlotCard_%s_%d" % [slot_id, idx]
		cd.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if is_active_slot:
			cd.add_theme_stylebox_override(&"panel", Illustrated.recess(Color("#EFE2BE"), Illustrated.BRASS, 2, 6.0, 2))
		TooltipLayer.set_tip(cd, {"title": str(t.get("name", label)), "summary": _tech_text(t) if not t.is_empty() else _t("ui.char.an_empty_slot")})
		col.add_child(cd)
		var change := Button.new()
		change.name = "Change_%s_%d" % [slot_id, idx]
		change.text = _t("ui.char.change")
		change.disabled = locked
		change.accessibility_name = _t("ui.char.change_2", {"p0": label.to_lower()})+ ((": " + _t("ui.window.locked_event_waits")) if locked else "")
		if is_active_slot and not locked:
			var act_sb := Illustrated.box(Color("#422819"), Illustrated.BRASS, 2, 5.0, 3)
			var act_hov := Illustrated.box(Color("#4C2F1E"), Color("#E6C882"), 2, 5.0, 3)
			change.add_theme_stylebox_override(&"normal", act_sb)
			change.add_theme_stylebox_override(&"hover", act_hov)
			change.add_theme_stylebox_override(&"pressed", act_sb)
			change.add_theme_color_override(&"font_color", Color("#FFF5D6"))
			change.add_theme_color_override(&"font_hover_color", Color("#FFF5D6"))
		var change_tip: Variant = {"title": _t("ui.char.change"), "summary": _t("ui.window.locked_event_waits")} if locked else null
		if change_tip != null:
			TooltipLayer.set_tip(change, change_tip)
		change.pressed.connect(_open_chooser.bind(slot_id, idx))
		if locked:
			change.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var ch_row := HBoxContainer.new()
			ch_row.name = "LockedActionRow"
			ch_row.add_theme_constant_override(&"separation", 6)
			ch_row.add_child(change)
			var badge: PanelContainer = lock_badge(change_tip)
			ch_row.add_child(badge)
			change.set_meta(&"lock_badge", badge)
			col.add_child(ch_row)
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
		var r: HBoxContainer = row(_t("ui.char.known_2"), _tech_text(k) + ("" if bool(k.get("usable", true)) else "  — " + _t("ui.char.unusable_your_root_lacks_what_it_names")), null, box)
		var icon_path: String = str(k.get("icon", ""))
		var tex: Texture2D = _load_icon_tex(icon_path)
		if tex != null:
			_prepend_row_icon(r, tex, "KnownTechIcon", 24.0)


# A technique card's icon: its own painted icon when one exists (assets/icons/techniques/tech_<id>.png), else its first
# element's (ui_windows.json illustrated element_icons); null for an empty slot.
func _tech_icon(t: Dictionary) -> Texture2D:
	if t.is_empty():
		return null
	var own: Texture2D = Illustrated.tex(str(t.get("icon", "")))   # GameQuery.tech_icon: its own, else its type's
	if own != null:
		return own
	var els: Array = Array(t.get("elements", []))
	var icons: Dictionary = style.get("element_icons", {})
	return Illustrated.tex(_icon_path(str(icons.get(str(els[0]).to_lower(), "")))) if not els.is_empty() else null


func _tech_text(t: Dictionary) -> String:
	var parts: Array = ["%s  L%d/%d" % [str(t.get("name", "")), int(t.get("layer", 0)), int(t.get("layers", 0))]]
	if float(t.get("next_cost", -1.0)) > 0.0:
		parts.append(_t("ui.char.mastery", {"p0": num(float(t.get("mastery", 0.0))), "p1": num(float(t.next_cost))}) + (" " + _t("ui.char.gated_a_higher_realm") if bool(t.get("gated", false)) else ""))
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
	var box := VBoxContainer.new()
	box.name = "Chooser"
	parent.add_child(box)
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
		var key: String = str(k.key)
		b.pressed.connect(func(): _pick(slot, index, key))
		box.add_child(b)
		if first == null and not b.disabled:
			first = b
	if box.get_child_count() == 0:
		line("    " + _t("ui.char.no_technique_you_know_fits_this_slot"), box)
	var empty := Button.new()
	empty.alignment = HORIZONTAL_ALIGNMENT_LEFT
	empty.text = "    " + _t("ui.char.empty_the_slot")
	empty.disabled = current.is_empty()
	empty.pressed.connect(func(): _pick(slot, index, ""))
	box.add_child(empty)
	var cancel := Button.new()
	cancel.text = "    " + _t("ui.char.cancel_esc")
	cancel.pressed.connect(func(): cancel_inline())
	box.add_child(cancel)
	focus_later(first if first != null else cancel)


func _pick(slot: String, index: int, key: String) -> void:
	_chooser_slot = {}
	action_requested.emit("set_slot", [slot, index, key, false])


func _build_dao_do(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "dao_do", _t("ui.dao_do.ao_o"))
	var d: Dictionary = v.get("dao_do", {})
	row(_t("ui.char.dao_marks_open"), "%d" % int(d.get("open", 0)), null, box)
	row(_t("ui.char.points_unspent"), "%d" % int(d.get("unspent", 0)), null, box)
	var b := Button.new()
	b.text = _t("ui.char.open_ao_o")
	b.pressed.connect(func(): open_requested.emit("dao_do", "", ""))
	box.add_child(b)


func _gear_slot_label(slot_raw: String) -> String:
	match slot_raw:
		"weapon": return _t("ui.item_card.slot.weapon")
		"armour": return _t("ui.item_card.slot.armour")
		"ring": return _t("ui.item_card.slot.ring")
		"necklace": return _t("ui.item_card.slot.necklace")
		"extra": return _t("ui.item_card.slot.extra")
		"unslotted": return _t("ui.item_card.slot.unslotted")
	return _t_dyn(slot_raw).capitalize() if slot_raw != "" else _t("ui.char.piece")


func _craft_label(cid: String) -> String:
	match cid:
		"dan_dao": return _t("ui.char.craft.dan_dao")
		"khi_dao": return _t("ui.char.craft.khi_dao")
		"phu_dao": return _t("ui.char.craft.phu_dao")
		"tran_dao": return _t("ui.char.craft.tran_dao")
		"linh_thuc": return _t("ui.char.craft.linh_thuc")
	return _t_dyn(cid).capitalize()


func _build_gear(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "gear", _t("ui.char.gear"))
	var gear: Array = Array(v.get("gear", []))
	if gear.is_empty():
		line(_t("ui.fight.none"), box)
	for g in gear:
		var g_card: Variant = g.get("card")
		var tip: Dictionary = {"id": str(g.get("id", g.name)), "title": str(g.name), "item_card": g_card} \
			if (g_card is Dictionary and not (g_card as Dictionary).is_empty()) \
			else {"title": str(g.name), "summary": str(g.get("text", ""))}
		var r: HBoxContainer = row(_gear_slot_label(str(g.slot)), str(g.name), tip, box)
		var g_rarity: int = int(g.get("rarity", 0))
		if g_rarity > 0 and r.get_child_count() >= 2 and r.get_child(1) is Label:
			var st: Dictionary = LinkStyle.style_of("item", str(g_rarity), "paper")
			if st.colour is Color:
				(r.get_child(1) as Label).add_theme_color_override("font_color", st.colour)
		var icon_path: String = str(g.get("icon", ""))
		var tex: Texture2D = _load_icon_tex(icon_path)
		if tex != null:
			_prepend_row_icon(r, tex, "GearIcon", 24.0)
		var g_is_natal: bool = bool(g.get("is_natal", false))
		if not g_is_natal:
			var nat_d: Dictionary = Dictionary(v.get("natal", {}))
			if str(nat_d.get("natal_item_id", "")) != "" and str(nat_d.get("natal_item_id", "")) == str(g.get("id", "")):
				g_is_natal = true
		if g_is_natal:
			var nat_d2: Dictionary = Dictionary(v.get("natal", {}))
			var npaused: bool = bool(g.get("natal_paused", nat_d2.get("natal_paused", false)))
			var nseasons: int = int(g.get("natal_seasons", nat_d2.get("natal_seasons", 0)))
			var npct: float = float(g.get("natal_bonus_pct", nat_d2.get("natal_bonus_pct", 0.0)))
			var nbadge := PanelContainer.new()
			nbadge.name = "GearNatalBadge_" + str(g.get("id", ""))
			nbadge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			var nsb := StyleBoxFlat.new()
			nsb.bg_color = Color(0.043, 0.051, 0.063, 0.90)
			nsb.border_color = Color("#DB686A") if npaused else Illustrated.BRASS
			nsb.set_border_width_all(1)
			nsb.set_corner_radius_all(3)
			nsb.content_margin_left = 5.0
			nsb.content_margin_right = 5.0
			nsb.content_margin_top = 1.0
			nsb.content_margin_bottom = 1.0
			nbadge.add_theme_stylebox_override(&"panel", nsb)
			var nl := Label.new()
			nl.text = _t("ui.item_card.natal_paused") if npaused else _t("ui.char.natal_active_pct", {"pct": ("%.1f" % npct)})
			nl.add_theme_color_override(&"font_color", Color("#F4F1E8"))
			nl.add_theme_font_size_override(&"font_size", 11)
			nbadge.add_child(nl)
			nbadge.focus_mode = Control.FOCUS_ALL
			var n_tenure: String = _RefiningWindow.format_natal_tenure(nseasons, _loc())
			var n_state_s: String = _t("ui.char.natal_state_paused") if npaused else _t("ui.char.natal_state_active")
			nbadge.accessibility_name = _t("ui.char.natal_a11y", {
				"name": str(g.name),
				"state": n_state_s,
				"tenure": n_tenure,
				"pct": ("%.1f" % npct),
			})
			TooltipLayer.set_tip(nbadge, {
				"title": _t("ui.char.natal_title"),
				"fact": _t("ui.char.natal_state_paused") if npaused else _t("ui.char.natal_fact_active", {"pct": ("%.1f" % npct)}),
				"summary": _t("ui.char.natal_summary", {"tenure": n_tenure}),
			})
			r.add_child(nbadge)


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
	var frame := PanelContainer.new()
	frame.name = tile_name
	frame.add_theme_stylebox_override("panel", Illustrated.box(Color("#1B120C"), Illustrated.BRASS_DIM, 1, 1.0, 2))
	frame.custom_minimum_size = Vector2(px, px)
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := TextureRect.new()
	ic.name = "Icon"
	ic.texture = tex
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	ic.custom_minimum_size = Vector2(px - 4.0, px - 4.0)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(ic)
	r.add_child(frame)
	r.move_child(frame, 0)
	for ch in r.get_children():
		if ch is Label:
			(ch as Label).size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return frame


func _build_crafts(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "crafts", _t("ui.char.crafts_ao_nghe"))
	var crafts: Array = Array(v.get("crafts", [])).duplicate(true)
	var ref_c: Dictionary = Dictionary(v.get("refining_crafter", {}))
	var has_kd: bool = false
	for raw_c in crafts:
		if raw_c is Dictionary and str((raw_c as Dictionary).get("id", "")) == "luyen_khi":
			has_kd = true
			break
	if not has_kd and not ref_c.is_empty():
		crafts.push_front({
			"id": "luyen_khi",
			"level": int(ref_c.get("level", 0)),
		})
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
				var xp_part: String = _t("ui.char.craft_max") if clv >= max_lv else _t("ui.char.craft_xp", {"xp": int(xp_v), "next": int(xp_next)})
				val_txt += " · %s" % xp_part
			var kd_tip := {
				"title": _t("ui.char.khi_dao.title"),
				"fact": val_txt,
				"summary": _t("ui.char.khi_dao.summary_stats", {"rs": ("%+.1f" % rs_v), "rgc": ("%+.2f" % rgc_v)}) if not ref_c.is_empty() else _t("ui.char.khi_dao.summary"),
			}
			if not shows_other():
				var r_kd := HBoxContainer.new()
				r_kd.name = "CraftRow_luyen_khi"
				r_kd.add_theme_constant_override("separation", 8)
				var btn := Button.new()
				btn.name = "OpenRefiningFromCrafts"
				btn.text = _t("ui.char.khi_dao.btn", {"val": val_txt})
				btn.theme_type_variation = &"TextButton"
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				btn.accessibility_name = _t("ui.char.khi_dao.btn_a11y", {"val": val_txt})
				TooltipLayer.set_tip(btn, kd_tip)
				btn.pressed.connect(func(): open_requested.emit("refining", "tab:0|return:map", ""))
				r_kd.add_child(btn)
				box.add_child(r_kd)
			else:
				# NPC Look-Only Guard: strictly read-only text row on NPC CharacterWindow (never opens RefiningWindow).
				var ro_row: HBoxContainer = row(_t("ui.char.khi_dao.row_label"), val_txt, kd_tip, box)
				ro_row.name = "CraftRow_luyen_khi"
		else:
			row(_craft_label(cid), _t("ui.abode.level", {"p0": clv}), null, box)


## Formats a Breakthrough Preview `Breakdown.to_dict()` dictionary into lockable [TooltipLayer] content
## strictly from structured `steps` metadata (ADR-0005, ADR-0013, AC-PE-10a — never calls `Breakdown._fmt()`
## or `Breakdown.lines()`). Preserves itemized per-source `KIND_PERK` labels (`"Thiên mệnh: <perk name>"`,
## `"Thiên mệnh: nhân vật chính"`) and displays percentage-point values cleanly.
static func breakthrough_breakdown_tip(title: String, bd: Variant, summary: String = "") -> Dictionary:
	var d: Dictionary = bd if bd is Dictionary else {}
	var has_steps: bool = d.has("steps") and d["steps"] is Array and not (d["steps"] as Array).is_empty()
	var fact_str: String = ""
	if d.has("total"):
		var tot_pct: float = float(d.get("total", 0.0)) * 100.0
		fact_str = "%.1f%%" % tot_pct
	var out_lines: Array[String] = []
	if has_steps:
		for raw_s in Array(d["steps"]):
			if not (raw_s is Dictionary):
				continue
			var s: Dictionary = raw_s as Dictionary
			var lbl: String = str(s.get("label", ""))
			var op: String = str(s.get("op", ""))
			var val: float = float(s.get("value", 0.0))
			var after: float = float(s.get("after", 0.0))
			match op:
				"=":
					out_lines.append("%s: %.1f%%" % [lbl, val * 100.0])
				"+":
					var pp: float = val * 100.0
					var sign_ch: String = "+" if pp >= 0.0 else "−"
					out_lines.append("%s: %s%.1f pp → %.1f%%" % [lbl, sign_ch, absf(pp), after * 100.0])
				"x":
					if s.has("pct"):
						var p: float = float(s.get("pct", 0.0))
						var psign: String = "+" if p >= 0.0 else ""
						out_lines.append("%s (%s%.1f%%): ×%.2f → %.1f%%" % [lbl, psign, p, val, after * 100.0])
					else:
						out_lines.append("%s: ×%.2f → %.1f%%" % [lbl, val, after * 100.0])
				"clamp":
					var clbl: String = lbl
					if clbl == "" or clbl == "clamp":
						var loc: Loc = HudReadouts.default_loc()
						if s.has("lo") and s.has("hi"):
							clbl = loc.t("ui.char.breakthrough.clamped_range", {"lo": ("%.1f" % (float(s.get("lo", 0.0)) * 100.0)), "hi": ("%.1f" % (float(s.get("hi", 0.0)) * 100.0))})
						else:
							clbl = loc.t("ui.char.breakthrough.clamped")
					out_lines.append("%s → %.1f%%" % [clbl, after * 100.0])
				_:
					out_lines.append("%s → %.1f%%" % [lbl, after * 100.0])
	elif d.has("lines") and d["lines"] is Array:
		# Graceful read-only fallback for synthetic unit fixtures that provide pre-built lines without steps.
		for raw_l in Array(d["lines"]):
			out_lines.append(str(raw_l))
	return {
		"title": title,
		"fact": fact_str,
		"summary": summary,
		"lines": out_lines,
	}


func _build_fate(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "fate", _t("ui.char.fate"))
	var f: Dictionary = v.get("fate", {})
	row(_t("ui.char.origin"), str(f.get("origin", "")), null, box)
	if str(f.get("background", "")) != "":
		row(_t("ui.char.background"), str(f.background), null, box)
	row(_t("ui.char.birth"), _t("ui.char.thien_inh_achievements_on") if str(f.get("birth_mode", "")) == "thien_dinh" else _t("ui.char.tu_inh_casual"), null, box)
	var perks: Array = Array(f.get("perks", []))
	if perks.is_empty():
		var none_row: HBoxContainer = row(_t("ui.char.thien_menh"), _t("ui.fight.none"), null, box)
		none_row.name = "FatePerkRow_none"
	for p in perks:
		var pd: Dictionary = p if p is Dictionary else {}
		var pid: String = str(pd.get("id", ""))
		var pname: String = str(pd.get("name", pid))
		var ptext: String = str(pd.get("text", ""))
		var p_row: HBoxContainer = row(_t("ui.char.thien_menh"), pname, {
			"id": "fate_perk:" + pid,
			"title": pname,
			"fact": _t("ui.char.destiny_perk_thien_menh"),
			"summary": ptext,
		}, box)
		p_row.name = "FatePerkRow_" + (pid if pid != "" else "perk")
	# Pillar 2 Protagonist Edge visibility (design/gdd/progression-edges.md Rule 8c, AC-PE-10a):
	# Shown strictly for a protagonist (`is_player == true` and `fate.edge_on == true`) at realms with a next gate;
	# automatically omitted at r = 4 (Deity Transformation), on `edge == false` runs, and on all NPC sheets.
	var is_protagonist: bool = bool(v.get("is_player", true)) and bool(f.get("edge_on", false))
	if is_protagonist:
		var gate_bonus_pp: float = float(f.get("gate_bonus_pp", 0.0))
		if gate_bonus_pp > 0.0:
			var gb_val: String = "+%s pp" % num(gate_bonus_pp)
			var gb_row: HBoxContainer = row(
				_t("ui.char.protagonist_bonus"),
				_t("ui.char.next_pill_breakthrough", {"p0": gb_val}),
				{
					"id": "fate_gate_bonus",
					"title": _t("ui.char.thien_menh_nhan_vat_chinh"),
					"fact": gb_val,
					"summary": _t("ui.char.protagonist_breakthrough_edge_on_pill_attemp"),
				},
				box
			)
			gb_row.name = "FateGateBonusRow"
		var cd_limit: int = int(f.get("co_duyen_limit", 0))
		if cd_limit > 0:
			var cd_left: int = clampi(int(f.get("co_duyen_left", 0)), 0, cd_limit)
			var cd_val: String = "%d / %d" % [cd_left, cd_limit]
			var cd_row: HBoxContainer = row(
				_t("ui.char.co_duyen_left"),
				_t("ui.char.remaining_this_realm", {"p0": cd_val}),
				{
					"id": "fate_co_duyen",
					"title": _t("ui.char.fortuitous_encounters_co_duyen"),
					"fact": _t("ui.char.remaining", {"p0": cd_val}),
					"summary": _t("ui.char.bottleneck_fortuitous_gift_encounters_remain"),
				},
				box
			)
			cd_row.name = "FateCoDuyenRow"
	for raw_b in _tribulation_buffs_of(v):
		if raw_b is Dictionary:
			var b: Dictionary = raw_b as Dictionary
			var bparts: Array = []
			for raw_m in Array(b.get("mods", [])):
				if raw_m is Dictionary:
					bparts.append(TribulationScreen.format_mod_line(raw_m as Dictionary))
			var btext: String = str(b.get("label", _t("ui.char.thien_kiep_toi_luyen_tribulation_tempered"))) + ((" · " + ", ".join(bparts)) if not bparts.is_empty() else "")
			var r_tk: HBoxContainer = row(_t("ui.char.thien_kiep"), btext, {"title": str(b.get("label", "tribulation_tempered")), "lines": bparts}, box)
			r_tk.name = "FateTribulationBuff"
	row(_t("ui.map.renown_danh_vong"), _t("ui.char.not_tracked_yet"), null, box)


## Parses a Breakdown.lines() entry into {label, value, is_step} for aligned two-column rendering.
static func parse_breakdown_line(raw: String) -> Dictionary:
	var is_step: bool = raw.begins_with("  ")
	var s: String = raw.strip_edges()
	var eq_idx: int = s.rfind(" = ")
	if eq_idx > 0:
		return {
			"label": s.substr(0, eq_idx).strip_edges(),
			"value": s.substr(eq_idx + 3).strip_edges(),
			"is_step": is_step,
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
					"is_step": is_step,
				}
		return {
			"label": left_part,
			"value": "→ " + after_val,
			"is_step": is_step,
		}
	return {"label": s, "value": "", "is_step": is_step}


func _build_lifespan(v: Dictionary, parent: Control) -> void:
	var box: VBoxContainer = section_in(parent, "lifespan", _t("ui.hud.box.lifespan"))
	var bd: Dictionary = v.get("breakdowns", {}).get("lifespan", {})
	row(_t("ui.hud.box.lifespan"), _t("ui.char.years", {"p0": int(float(v.get("lifespan", 0.0)))})+ " · " + _t("ui.char.age_3", {"p0": int(float(v.get("age", 0.0)))}), null, box)
	var bd_lines: Array = Array(bd.get("lines", []))
	if bd_lines.is_empty():
		return
	var div := ColorRect.new()
	div.color = Color(Illustrated.BRASS_DIM, 0.42)
	div.custom_minimum_size = Vector2(0, 1)
	box.add_child(div)
	var rows_col := VBoxContainer.new()
	rows_col.name = "LifespanBreakdown"
	rows_col.add_theme_constant_override("separation", 3)
	box.add_child(rows_col)
	for i in bd_lines.size():
		var parsed: Dictionary = parse_breakdown_line(str(bd_lines[i]))
		var r := HBoxContainer.new()
		r.name = "LifespanBreakdownRow_%d" % i
		r.add_theme_constant_override("separation", 8)
		var is_step: bool = bool(parsed.get("is_step", false))
		var lbl_wrap: Control = null
		var lbl := Label.new()
		lbl.name = "BreakdownLabel"
		lbl.text = str(parsed.get("label", ""))
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not is_step:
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
			var val := Label.new()
			val.name = "BreakdownValue"
			val.text = val_s
			val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			val.size_flags_horizontal = Control.SIZE_SHRINK_END
			val.custom_minimum_size = Vector2(76, 0)
			if not is_step:
				val.theme_type_variation = &"RowLabel"
				val.add_theme_color_override("font_color", Illustrated.GILT)
			else:
				val.add_theme_color_override("font_color", Illustrated.INK)
			r.add_child(val)
		rows_col.add_child(r)


## Synthetic dual-preset formations payload for tests and evidence fixtures (Foreseen laid + Ambush/Blind carried + fuel-short notice).
static func sample_dual_presets_formations() -> Dictionary:
	var tri_nodes := [
		{"n": 1, "pos": [0.0, -0.8], "open": true, "unlock": 1, "polarity": "+", "art": "art_a", "art_name": "Azure Sword Qi", "words": "Node 1 (+12% damage)", "icon": ""},
		{"n": 2, "pos": [-0.85, 0.65], "open": true, "unlock": 1, "polarity": "+", "art": "art_b", "art_name": "Jade Shield Ward", "words": "Node 2 (+15% ward)", "icon": ""},
		{"n": 3, "pos": [0.85, 0.65], "open": true, "unlock": 1, "polarity": "-", "art": "", "art_name": "", "words": "Node 3 (-10% cooldown, +8% qi cost)", "icon": ""},
	]
	var tri_view := {
		"id": "tam_tai", "name": "Three Powers Array", "name_vi": "Tam Tài Trận",
		"nodes": tri_nodes,
		"links": [{"a": 1, "b": 2, "kind": "feed", "seconds": 2.0, "open": true, "unlock": 1}],
		"figure": [{"shape": "poly", "points": [[0.0, -0.8], [-0.85, 0.65], [0.85, 0.65]], "closed": true}],
		"open_nodes": 3, "total_nodes": 3, "level": 2, "level_eff": 2, "max_level": 3,
		"idea": "Balanced three-point array: strong laid in foreseen fights.",
	}
	var line_nodes := [
		{"n": 1, "pos": [-0.7, 0.0], "open": true, "unlock": 1, "polarity": "+", "art": "art_b", "art_name": "Jade Shield Ward", "words": "Node 1 (+10% ward)", "icon": ""},
		{"n": 2, "pos": [0.7, 0.0], "open": true, "unlock": 1, "polarity": "?", "art": "art_a", "art_name": "Azure Sword Qi", "words": "Node 2 (+10% first strike)", "icon": ""},
	]
	var line_view := {
		"id": "luong_nghi", "name": "Two Forces Array", "name_vi": "Lưỡng Nghi Trận",
		"nodes": line_nodes,
		"links": [{"a": 1, "b": 2, "kind": "adj", "open": true, "unlock": 1}],
		"figure": [{"shape": "circle", "c": [0.0, 0.0], "r": 0.85}],
		"open_nodes": 2, "total_nodes": 2, "level": 1, "level_eff": 1, "max_level": 2,
		"idea": "Compact two-node defensive array ideal for carried ambush defence.",
	}
	return {
		"slots": 4, "set": "tam_tai", "lay": true, "fuel": 180, "stones": 120,
		"reserved": 0.25, "reserve_cap": 0.90,
		"shares": {"laid": 1.0, "carried": 0.7, "blind": 0.5},
		"event_waiting": false,
		"current": tri_view,
		"foreseen_set": "tam_tai", "ambush_set": "luong_nghi",
		"ambush_current": line_view, "ambush_reserved": 0.15,
		"presets": {
			"foreseen": {"id": "tam_tai", "lay": true, "fuel": 180, "reserved": 0.25, "current": tri_view, "placement": ["art_a", "art_b", ""]},
			"ambush": {"id": "luong_nghi", "lay": false, "fuel": 0, "reserved": 0.15, "current": line_view, "placement": ["art_b", "art_a"]},
		},
		"known": [
			{"id": "", "name": "Plain Row", "name_vi": "Nhất Tự Trận", "set": false, "ambush_set": false, "can": true, "reason": "", "view": {"id": "", "name": "Plain Row", "nodes": [], "links": [], "figure": [], "open_nodes": 0, "total_nodes": 0, "level": 1, "level_eff": 1, "max_level": 1}},
			{"id": "tam_tai", "name": "Three Powers Array", "name_vi": "Tam Tài Trận", "set": true, "ambush_set": false, "can": true, "reason": "", "view": tri_view},
			{"id": "luong_nghi", "name": "Two Forces Array", "name_vi": "Lưỡng Nghi Trận", "set": false, "ambush_set": true, "can": true, "reason": "", "view": line_view},
		],
		"pool": [
			{"id": "art_a", "name": "Azure Sword Qi", "icon": "", "node": 1},
			{"id": "art_b", "name": "Jade Shield Ward", "icon": "", "node": 2},
		],
		"raise": {"ok": false, "target": 3, "cost": 300, "reason": "Need 300 linh thạch."},
	}
