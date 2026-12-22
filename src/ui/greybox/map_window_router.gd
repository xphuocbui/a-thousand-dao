extends RefCounted
## Cohesive window DTO reader, session-action resolver, and post-action enrichment helper
## extracted from MapScreen (`ADR-0006`). Pure RefCounted collaborator with zero back-pointer
## to MapScreen.

## Canonical World Legends window script path & kind key (`design/ux/observer-and-chronicle.md` Surface 7).
const WORLD_LEGENDS_SCRIPT_PATH := "res://src/ui/windows/world_legends_window.gd"
const WORLD_LEGENDS_KIND := "world_legends"

const _ACT_0 := [
	"end_playthrough",
	"promote",
	"raise_abode",
	"claim_abode",
	"multi_step",
	"multi_continue",
	"search",
	"retire_peacefully",
	"claim_sect_head_succession",
	"challenge_for_sect_head",
	"enter_evergreen_tournament",
	"meditate_heart_demon",
	"enable_sandbox_mode",
	"finalize_sandbox_death",
]
const _ACT_S1 := [
	"set_diagram",
	"raise_diagram",
	"learn_sect_diagram",
	"learn_sect_cong_phap",
	"atone_sect_expulsion",
	"discard_discovery_clue",
	"unequip",
	"nurture",
	"attune_natal",
	"learn_blueprint",
	"discard_bound_artifact",
	"learn",
	"tree_choose_start",
	"formation_build",
	"quest_accept",
	"quest_decline",
	"quest_abandon",
	"quest_drop",
	"quest_mission",
	"quest_start_stage",
	"quest_ask_work",
	"disband_colony",
	"hatch_beast",
	"bind_natal_beast",
	"unbind_natal_beast",
	"tend_beast",
	"hatch_insect",
	"auction_enter",
	"auction_pass",
	"auction_leave",
	"plant",
	"teleport",
	"blink",
]
const _ACT_S1_OPT := [
	"join_sect",
	"apply_plant_plan",
	"commission_own_great_project",
	"co_reside_dao_lu",
	"scavenge_ruin",
	"way_reroll_glimpse",
	"reroll_dao_way",
	"detach_to_observer",
]
const _ACT_B1 := ["set_diagram_lay", "leave_sect", "choose_mercy"]
const _ACT_D1 := [
	"succeed_rebirth",
	"multi_end",
	"cancel_sealing_job",
	"slot_talisman",
	"set_talisman_guard",
	"set_fight_prep_talisman",
	"set_combat_belt_pill",
	"toggle_utility_talisman",
	"sect_diplomacy_action",
	"attempt_ascension",
	"set_retreat_wake_prefs",
]
const _ACT_SS := ["fund_building", "rename_beast", "cancel_auction_consignment"]
const _ACT_SS_OPT := [
	"equip",
	"use_item",
	"build_work",
	"abode_sleep",
	"quest_deliver",
	"craft",
	"corroborate_discovery_clue",
	"dispatch_disciple_errand",
]
const _ACT_SI := [
	"reorder_colony",
	"set_colony_deploy",
	"set_colony_breed_target",
	"cull_colony",
	"auction_bid",
	"auction_proxy_bid",
	"reorder_plain_art",
]
const _ACT_SB := ["toggle_beast_active", "set_beast_active", "set_colony_stone_substitute", "observer_pin_replay"]
const _ACT_SA := ["advance_beast", "evolve_swarm", "side_tree_apply", "way_apply"]
const _ACT_SD := [
	"succeed_heir",
	"tier_raise",
	"commission_tier_raise",
	"temper_affixes",
	"elevate_grade",
	"reattune_masterwork_art",
	"call_sworn_sibling_help",
	"fence_shadow_item",
	"buy_shadow_lot",
	"track_set_rumor",
]
const _ACT_SID := ["custom_forge", "named_forge"]


static func _dict_arg(args: Array, idx: int, fallback: Dictionary = {}) -> Dictionary:
	return Dictionary(args[idx]) if (args.size() > idx and args[idx] is Dictionary) else fallback


static func _str_arg(args: Array, idx: int, fallback: String = "") -> String:
	return str(args[idx]) if args.size() > idx else fallback


static func _copay_arg(args: Array, idx: int) -> bool:
	if args.size() <= idx:
		return false
	var tail: Variant = args[idx]
	if tail is Dictionary:
		return bool((tail as Dictionary).get("use_treasury_copay", false))
	return bool(tail)


## Safely instantiates `WorldLegendsWindow` if present on disk and initializes it with [param loc_svc].
static func instantiate_world_legends_window(loc_svc: Loc = null) -> Control:
	if not ResourceLoader.exists(WORLD_LEGENDS_SCRIPT_PATH):
		return null
	var script_res: Resource = load(WORLD_LEGENDS_SCRIPT_PATH)
	if not (script_res is Script):
		return null
	var inst: Variant = (script_res as Script).new()
	if not (inst is Control):
		return null
	var ctrl: Control = inst as Control
	if loc_svc != null and ctrl.has_method(&"setup"):
		ctrl.call(&"setup", loc_svc)
	return ctrl


## Registers Observer / Chronicle windows (`WorldLegendsWindow`) on [param host] when available.
## Returns the instantiated window control (or null if the script is not yet present).
static func register_observer_windows(host: WindowHost, loc_svc: Loc = null) -> Control:
	var wl: Control = instantiate_world_legends_window(loc_svc)
	if wl != null and host != null and wl is GameWindow:
		host.register(wl as GameWindow)
	return wl


## Resolves an `entity_clicked` / `entity_selected` navigation event from `WorldLegendsWindow`,
## `SeasonPauseBanner`, `ObserverWatchlistPopover`, or `ObserverSpotlightStrip` into a normalized
## routing directive `{ok, action, window, tab, id}`.
static func resolve_entity_navigation(kind: String, entity_id: String) -> Dictionary:
	var norm_kind: String = kind.strip_edges().to_lower()
	var clean_id: String = entity_id.strip_edges()
	if clean_id == "":
		return {"ok": false, "action": "", "window": "", "tab": "", "id": ""}
	match norm_kind:
		"person", "npc", "cultivator", "character", "memorial":
			return {"ok": true, "action": "person", "window": "character", "tab": "biography", "id": clean_id}
		"sect", "faction", "dynasty":
			return {"ok": true, "action": "sect", "window": "sect", "tab": "", "id": clean_id}
		"place", "location", "settlement":
			return {"ok": true, "action": "place", "window": "place", "tab": "", "id": clean_id}
		"province", "region":
			return {"ok": true, "action": "province", "window": "provinces", "tab": "", "id": clean_id}
		"artifact", "relic", "item":
			return {
				"ok": true,
				"action": "world_legends",
				"window": WORLD_LEGENDS_KIND,
				"tab": "artifacts",
				"id": clean_id,
				"query": clean_id,
			}
		"war", "treaty":
			return {
				"ok": true,
				"action": "world_legends",
				"window": WORLD_LEGENDS_KIND,
				"tab": "wars",
				"id": clean_id,
				"query": clean_id,
			}
		"arc", "drama":
			return {
				"ok": true,
				"action": "world_legends",
				"window": WORLD_LEGENDS_KIND,
				"tab": "eras",
				"id": clean_id,
				"query": clean_id,
				"filter_kind": "arc",
			}
		"era", "chronicle", "event":
			return {
				"ok": true,
				"action": "world_legends",
				"window": WORLD_LEGENDS_KIND,
				"tab": "eras",
				"id": clean_id,
				"query": clean_id,
			}
	return {"ok": false, "action": "", "window": "", "tab": "", "id": clean_id}


## Connects Observer/Chronicle navigation signals (`entity_clicked`, `entity_selected`, `inspect_requested`,
## `locate_requested`) on [param widget] to [param entity_cb] (`func(kind: String, entity_id: String)`) and
## optional [param locate_cb] (`func(pid: String, place_id: String)`). Safe against repeated wiring.
static func wire_entity_navigation(
	widget: Object, entity_cb: Callable, locate_cb: Callable = Callable()
) -> bool:
	if widget == null or not entity_cb.is_valid():
		return false
	var wired: bool = false
	for sig_name in [&"entity_clicked", &"entity_selected"]:
		if widget.has_signal(sig_name):
			if not widget.is_connected(sig_name, entity_cb):
				widget.connect(sig_name, entity_cb)
			wired = true
	if widget.has_signal(&"inspect_requested"):
		var inspect_cb := func(pid: String) -> void: entity_cb.call("person", pid)
		if not widget.has_meta(&"_router_inspect_wired"):
			widget.connect(&"inspect_requested", inspect_cb)
			widget.set_meta(&"_router_inspect_wired", true)
		wired = true
	if locate_cb.is_valid() and widget.has_signal(&"locate_requested"):
		if not widget.is_connected(&"locate_requested", locate_cb):
			widget.connect(&"locate_requested", locate_cb)
		wired = true
	return wired


## Connects Phase 2 God-Mode & Chronicle launcher signals across `CharacterWindow`, `SectWindow`,
## `ProvinceWindow`, and `NewsWindow` (`handlers` keys: `intervene_npc`, `possess_npc`, `open_ripple`,
## `intervene_sect`, `intervene_place`, `last_digest`). Idempotent and safe to call repeatedly.
static func wire_god_mode_window_signals(
	host: WindowHost, province_win: Control, handlers: Dictionary
) -> void:
	var char_w: Object = host.window("character") if host != null else null
	if char_w != null:
		var cb_iv_npc: Callable = handlers.get("intervene_npc", Callable()) as Callable
		if cb_iv_npc.is_valid():
			if char_w.has_signal(&"intervene_npc_requested") and not char_w.is_connected(&"intervene_npc_requested", cb_iv_npc):
				char_w.connect(&"intervene_npc_requested", cb_iv_npc)
			if char_w.has_signal(&"meddle_requested") and not char_w.is_connected(&"meddle_requested", cb_iv_npc):
				char_w.connect(&"meddle_requested", cb_iv_npc)
		var cb_pos_npc: Callable = handlers.get("possess_npc", Callable()) as Callable
		if cb_pos_npc.is_valid() and char_w.has_signal(&"possess_npc_requested"):
			if not char_w.is_connected(&"possess_npc_requested", cb_pos_npc):
				char_w.connect(&"possess_npc_requested", cb_pos_npc)
		var cb_ripple: Callable = handlers.get("open_ripple", Callable()) as Callable
		if cb_ripple.is_valid() and char_w.has_signal(&"open_ripple_requested"):
			if not char_w.is_connected(&"open_ripple_requested", cb_ripple):
				char_w.connect(&"open_ripple_requested", cb_ripple)

	var sect_w: Object = host.window("sect") if host != null else null
	if sect_w != null:
		var cb_iv_sect: Callable = handlers.get("intervene_sect", Callable()) as Callable
		if cb_iv_sect.is_valid() and sect_w.has_signal(&"intervene_sect_requested"):
			if not sect_w.is_connected(&"intervene_sect_requested", cb_iv_sect):
				sect_w.connect(&"intervene_sect_requested", cb_iv_sect)

	var cb_iv_place: Callable = handlers.get("intervene_place", Callable()) as Callable
	if cb_iv_place.is_valid():
		var prov_targets: Array[Object] = []
		if province_win != null:
			prov_targets.append(province_win)
		var host_prov: Object = host.window("provinces") if host != null else null
		if host_prov != null and not prov_targets.has(host_prov):
			prov_targets.append(host_prov)
		for pw in prov_targets:
			if pw.has_signal(&"intervene_place_requested") and not pw.is_connected(&"intervene_place_requested", cb_iv_place):
				pw.connect(&"intervene_place_requested", cb_iv_place)

	var news_w: Object = host.window("news") if host != null else null
	if news_w != null:
		var cb_digest: Callable = handlers.get("last_digest", Callable()) as Callable
		if cb_digest.is_valid() and news_w.has_signal(&"last_digest_requested"):
			if not news_w.is_connected(&"last_digest_requested", cb_digest):
				news_w.connect(&"last_digest_requested", cb_digest)


## Synchronizes Observer / Sandbox session context, busy state, and digest availability across
## `CharacterWindow`, `SectWindow`, `ProvinceWindow`, and `NewsWindow` whenever windows open or refresh.
static func sync_observer_window_contexts(
	host: WindowHost,
	province_win: Control,
	session: GameSession,
	busy: bool,
	last_digest_available: bool
) -> void:
	var is_sandbox: bool = session != null and session.is_sandbox_mode()
	var char_w: Object = host.window("character") if host != null else null
	if char_w != null:
		if char_w.has_method(&"bind_session_context"):
			char_w.call(&"bind_session_context", session)
		if char_w.has_method(&"set_observer_busy"):
			char_w.call(&"set_observer_busy", busy)

	var sect_w: Object = host.window("sect") if host != null else null
	if sect_w != null:
		if sect_w.has_method(&"bind_session_context"):
			sect_w.call(&"bind_session_context", session)
		if sect_w.has_method(&"set_observer_busy"):
			sect_w.call(&"set_observer_busy", busy)

	var prov_targets: Array[Object] = []
	if province_win != null:
		prov_targets.append(province_win)
	var host_prov: Object = host.window("provinces") if host != null else null
	if host_prov != null and not prov_targets.has(host_prov):
		prov_targets.append(host_prov)
	for pw in prov_targets:
		if pw.has_method(&"bind_session_context"):
			pw.call(&"bind_session_context", session)
		if pw.has_method(&"set_observer_busy"):
			pw.call(&"set_observer_busy", busy)

	var news_w: Object = host.window("news") if host != null else null
	if news_w != null:
		if news_w.has_method(&"bind_session_context"):
			news_w.call(&"bind_session_context", session)
		if news_w.has_method(&"set_sandbox_mode"):
			news_w.call(&"set_sandbox_mode", is_sandbox)
		if news_w.has_method(&"set_last_digest_available"):
			news_w.call(&"set_last_digest_available", last_digest_available)

	var finder_w: Object = host.window("character_finder") if host != null else null
	if finder_w != null:
		if finder_w.has_method(&"bind_session_context"):
			finder_w.call(&"bind_session_context", session)
		if finder_w.has_method(&"set_busy"):
			finder_w.call(&"set_busy", busy)


## Reads and enriches the view Dictionary for window [param kind] and [param subject] from
## read-only `GameQuery` / `Advisor` / `WikiData` endpoints.
static func read_window(kind: String, subject: String, ctx: Dictionary) -> Dictionary:
	var session: GameSession = ctx.get("session", null) as GameSession
	var gd: GameData = ctx.get("gd", null) as GameData
	var loc_svc: Loc = ctx.get("loc", null) as Loc
	var stone_fmt: String = str(ctx.get("stone_format", "plain"))
	var pins: Variant = ctx.get("pins", null)
	var world_key: String = str(ctx.get("world_key", ""))
	var is_obs: bool = session != null and session.is_observer_mode()
	match kind:
		"character":
			if is_obs and subject.strip_edges() == "":
				return {}
			var cv: Dictionary = GameQuery.character(session, subject)
			if subject != "" and pins != null and not is_obs and not cv.is_empty():
				cv["pinned"] = pins.has(world_key, subject)
			if not cv.is_empty():
				if is_obs:
					cv["observer_mode"] = true
					cv["sandbox_mode"] = session.is_sandbox_mode()
					cv["biography"] = GameQuery.biography(session, subject, {"page": 1, "page_size": 25})
					var obs_st: Dictionary = session.observer_state()
					var watched_star: int = 0
					for raw_w in Array(obs_st.get("watchlist_npcs", [])):
						if raw_w is Dictionary and str((raw_w as Dictionary).get("id", (raw_w as Dictionary).get("pid", ""))) == subject:
							watched_star = int((raw_w as Dictionary).get("star_level", 2))
							break
						elif str(raw_w) == subject:
							watched_star = 2
							break
					cv["observer_watched"] = watched_star > 0
					cv["observer_star_level"] = watched_star
				else:
					cv["observer_mode"] = false
					cv["sandbox_mode"] = session.is_sandbox_mode()
					cv = CharacterWindow.enrich_from_refining(cv, GameQuery.refining_view(session))
					if subject == "" or bool(cv.get("is_player", false)):
						cv = CharacterWindow.enrich_from_talismans(
							cv,
							GameQuery.talismans(session),
							GameQuery.talisman_pouch(session),
							GameQuery.inventory(session)
						)
						cv = CharacterWindow.enrich_from_sustain(cv, GameQuery.combat_sustain_telemetry(session))
						if cv.get("formations") is Dictionary:
							var form_copy: Dictionary = (cv["formations"] as Dictionary).duplicate(true)
							form_copy["art_guards"] = session.player_art_guards()
							form_copy["plain_order"] = session.player_plain_art_order()
							cv["formations"] = form_copy
						if not Dictionary(Dictionary(cv.get("cultivation", {})).get("bottleneck", {})).is_empty():
							var bt_bd: Variant = Advisor.breakthrough_odds(session).get("breakdown", null)
							if bt_bd is Breakdown:
								var bds_copy: Dictionary = Dictionary(cv.get("breakdowns", {})).duplicate(true)
								bds_copy["breakthrough"] = (bt_bd as Breakdown).to_dict()
								cv["breakdowns"] = bds_copy
					var pdict: Dictionary = Dictionary(cv.get("person", {}))
					if bool(pdict.get("is_beast", false)):
						for raw_b in Array(GameQuery.beasts(session, subject).get("beasts", [])):
							if raw_b is Dictionary and str((raw_b as Dictionary).get("id", "")) == subject:
								pdict["owned_by_player"] = true
								cv["person"] = pdict
								break
			return cv
		"inventory":
			var iv: Dictionary = InventoryWindow.enrich_from_refining(
				GameQuery.inventory(session), GameQuery.refining_view(session)
			)
			iv = InventoryWindow.enrich_from_beasts(iv, GameQuery.beasts(session))
			iv = InventoryWindow.enrich_from_talismans(
				iv, GameQuery.talismans(session), GameQuery.talisman_pouch(session)
			)
			if not iv.is_empty():
				iv["spirit_stone_format"] = stone_fmt
			return iv
		"market":
			var mv: Dictionary = GameQuery.market_view(session, subject)
			if not mv.is_empty():
				mv["spirit_stone_format"] = stone_fmt
				var aucs: Array = Array(mv.get("auctions", []))
				if not aucs.is_empty() and aucs[0] is Dictionary:
					var aid: String = str((aucs[0] as Dictionary).get("id", ""))
					if aid != "":
						mv["auction_detail"] = GameQuery.auction_view(session, aid)
				mv = MarketWindow.enrich_from_wave_b(
					mv,
					GameQuery.continental_auctions_view(session, loc_svc),
					GameQuery.net_arbitrage_view(session)
				)
			return mv
		"barter":
			var btv: Dictionary = GameQuery.barter_view(session, subject)
			if not btv.is_empty():
				btv["spirit_stone_format"] = stone_fmt
				var ch_npc: Dictionary = GameQuery.character(session, subject)
				if not ch_npc.is_empty():
					var p_d: Dictionary = Dictionary(ch_npc.get("person", {}))
					var vb_d: Dictionary = Dictionary(p_d.get("verbs", {}))
					var tp_d: Dictionary = Dictionary(vb_d.get("trade_preview", {}))
					(
						btv
						. merge(
							{
								"npc_realm": str(ch_npc.get("realm_label", "")),
								"portrait": Dictionary(ch_npc.get("portrait", {})).duplicate(true),
								"npc_archetype": str(p_d.get("archetype", "")),
								"npc_stones": int(vb_d.get("npc_stones", btv.get("cash_max", 0))),
								"tier1_haggled": bool(tp_d.get("haggled", false)),
								"tier1_buy": Array(tp_d.get("shown", [])).duplicate(true),
								"tier1_sell": Array(vb_d.get("player_sellable", [])).duplicate(true),
							},
							true
						)
					)
			return btv
		"auction":
			var av: Dictionary = GameQuery.auction_view(session, subject)
			if not av.is_empty():
				av["spirit_stone_format"] = stone_fmt
				av["player_id"] = str(GameQuery.player(session).get("id", ""))
				var esc_sum: int = 0
				for raw_l in Array(av.get("lots", [])):
					if (
						raw_l is Dictionary
						and bool((raw_l as Dictionary).get("is_player_consignor", false))
						and str((raw_l as Dictionary).get("status", "pending")) == "pending"
					):
						esc_sum += int((raw_l as Dictionary).get("reserved_listing_fee", 0))
				av["locked_escrow"] = esc_sum
				var ls_a: Dictionary = Dictionary(av.get("live_state", {}))
				var b_names: Dictionary = {}
				var rich_bidders: Array = []
				for raw_b in Array(ls_a.get("bidders", [])):
					if raw_b is Dictionary:
						var bd_b: Dictionary = (raw_b as Dictionary).duplicate(true)
						var bnid: String = str(bd_b.get("npc_id", ""))
						b_names[bnid] = str(bd_b.get("name", bnid))
						var ch_b: Dictionary = GameQuery.character(session, bnid)
						if not ch_b.is_empty():
							bd_b["realm_label"] = str(ch_b.get("realm_label", ""))
							bd_b["portrait"] = Dictionary(ch_b.get("portrait", {})).duplicate(true)
							bd_b["attitude"] = int(Dictionary(ch_b.get("person", {})).get("attitude", 0))
						rich_bidders.append(bd_b)
				ls_a["bidders"] = rich_bidders
				av["live_state"] = ls_a
				av["bidder_names"] = b_names
				av["continental_auctions"] = GameQuery.continental_auctions_view(session, loc_svc)
			return av
		"beasts":
			var bv: Dictionary = GameQuery.beasts(session, subject)
			if not bv.is_empty() and pins != null:
				var pmap: Dictionary = {}
				for pid in pins.pins(world_key):
					pmap[str(pid)] = true
				bv["pinned_ids"] = pmap
			return bv
		"refining":
			var rv: Dictionary = GameQuery.refining_view(session)
			if subject != "":
				rv["_deeplink"] = subject
			return rv
		"talismans":
			var tv: Dictionary = GameQuery.talismans(session)
			if subject != "":
				tv["_deeplink"] = subject
			return tv
		"relationships":
			var rel_v: Dictionary = GameQuery.relationships(session)
			if not rel_v.is_empty() and session != null:
				rel_v = RelationshipsWindow.enrich_with_adoptable_candidates(
					rel_v, session.adoptable_child_candidates()
				)
			return rel_v
		"sect":
			var sect_target: String = subject
			var sv: Dictionary = GameQuery.sect(session, sect_target)
			if sv.is_empty() and is_obs and sect_target == "":
				var dyn: Dictionary = GameQuery.world_ledgers(session, "dynasties", {"page": 1, "page_size": 1})
				var dyn_rows: Array = Array(dyn.get("items", dyn.get("rows", [])))
				if not dyn_rows.is_empty() and dyn_rows[0] is Dictionary:
					var first_sid: String = str((dyn_rows[0] as Dictionary).get("sect_id", (dyn_rows[0] as Dictionary).get("id", "")))
					if first_sid != "":
						sect_target = first_sid
						sv = GameQuery.sect(session, sect_target)
			if not sv.is_empty():
				var sc_d: Dictionary = Dictionary(sv.get("sect", {}))
				var hall_cb: Callable = ctx.get("sect_beast_hall_cb", Callable())
				if not is_obs and not sc_d.is_empty() and str(sc_d.get("status", "active")) == "active" and hall_cb.is_valid():
					sv["beast_hall"] = hall_cb.call(sv, sc_d)
				var sid: String = str(sc_d.get("id", sect_target))
				if sid != "":
					sv = SectWindow.enrich_from_wave_b(
						sv,
						GameQuery.sect_pavilion_and_treasury(session, sid),
						GameQuery.sect_politics_detail(session, sid),
						_read_sect_enforcement(session, sid)
					)
				sv["observer_mode"] = is_obs
				sv["sandbox_mode"] = session.is_sandbox_mode()
				if is_obs or session.is_sandbox_mode():
					var sect_watched: bool = false
					if sid != "":
						var obs_st_s: Dictionary = session.observer_state()
						for raw_ws in Array(obs_st_s.get("watchlist_sects", [])):
							var wsid: String = (
								str((raw_ws as Dictionary).get("id", (raw_ws as Dictionary).get("sect_id", ""))).strip_edges()
								if raw_ws is Dictionary
								else str(raw_ws).strip_edges()
							)
							if wsid == sid:
								sect_watched = true
								break
					sv["observer_watched"] = sect_watched
			return sv
		"abode":
			var abv: Dictionary = GameQuery.abode(session)
			if not abv.is_empty():
				abv["plant_plan"] = GameQuery.plant_plan(session)
				abv["great_project"] = GameQuery.abode_great_project(session)
				abv["field_plots"] = GameQuery.field_plots(session)
				abv["alchemy"] = GameQuery.alchemy_view(session)
			return abv
		"dao_do":
			return GameQuery.dao_do(session)
		"wiki":
			var wv: Dictionary = WikiData.view(gd, subject, loc_svc)
			if subject != "":
				wv["nav"] = WikiData.categories(gd, loc_svc)
			return wv
		"provinces":
			var pid: int = int(subject) if subject != "" else int(ctx.get("map_center_province_id", 0))
			var pv: Dictionary = GameQuery.province(session, pid)
			if not pv.is_empty():
				var gp_list: Array = GameQuery.province_great_projects(session, pid)
				pv["great_projects"] = gp_list
				var gp_acc: Dictionary = {}
				for raw_gp in gp_list:
					if raw_gp is Dictionary:
						var gpid: String = str((raw_gp as Dictionary).get("place_id", ""))
						if gpid != "":
							gp_acc[gpid] = GameQuery.great_project_access(session, gpid)
				pv["great_project_access"] = gp_acc
				pv["observer_mode"] = is_obs
				pv["sandbox_mode"] = session != null and session.is_sandbox_mode()
			return pv
		"rankings":
			var rk_realm: int = maxi(0, int(StateSnapshot.take(session).get("realm_index", 0)))
			var rkv: Dictionary = GameQuery.rankings(session, subject if subject != "" else str(rk_realm))
			if is_obs and not rkv.is_empty():
				rkv["observer_mode"] = true
			return rkv
		"world_legends", "legends":
			if session == null:
				return {}
			var tab_id: String = subject.strip_edges().to_lower()
			if tab_id == "":
				tab_id = "eras"
			return {
				"tab": tab_id,
				"observer_mode": is_obs,
				"sandbox_mode": session.is_sandbox_mode(),
				"clock": GameQuery.clock(session),
				"eras": GameQuery.world_ledgers(session, "eras", {"page": 1, "page_size": 30}),
				"wars": GameQuery.world_ledgers(session, "wars", {"page": 1, "page_size": 30}),
				"dynasties": GameQuery.world_ledgers(session, "dynasties", {"page": 1, "page_size": 30}),
				"artifacts": GameQuery.world_ledgers(session, "artifacts", {"page": 1, "page_size": 30}),
			}
		"character_finder":
			if session == null:
				return {}
			return {
				"observer_mode": is_obs,
				"sandbox_mode": session.is_sandbox_mode(),
				"preset": subject.strip_edges().to_lower(),
			}
		"codex":
			var cxv: Dictionary = GameQuery.codex_view(session)
			if subject != "":
				cxv["active_book"] = subject
			return cxv
		"quests":
			var qv: Dictionary = GameQuery.quests_journal(session)
			for list_k in ["offers", "board"]:
				var rich: Array = []
				for raw_q in Array(qv.get(list_k, [])):
					if raw_q is Dictionary:
						var full_q: Dictionary = GameQuery.quest_offer_view(
							session, str((raw_q as Dictionary).get("id", ""))
						)
						rich.append(full_q if not full_q.is_empty() else raw_q)
				qv[list_k] = rich
			if not qv.is_empty():
				qv = QuestsWindow.enrich_with_rumor_leads(qv, GameQuery.board_rumor_leads(session))
			if subject != "":
				qv["focus_id"] = subject
			return qv
		"news":
			var nv: Dictionary = GameQuery.event_news(session, 250)
			if not nv.is_empty() and session != null:
				nv["observer_mode"] = is_obs
				nv["sandbox_mode"] = session.is_sandbox_mode()
				if ctx.has("last_digest_available"):
					nv["last_digest_available"] = bool(ctx.get("last_digest_available", false))
			return nv
		"economy":
			var ev: Dictionary = GameQuery.economy_view(session)
			if not ev.is_empty():
				# net_arbitrage_view(session) hits the session _read_cache populated during economy_view(session).
				ev = EconomyWindow.enrich_from_wave_b(
					ev,
					GameQuery.net_arbitrage_view(session),
					GameQuery.continental_auctions_view(session, loc_svc),
					GameQuery.great_wonders_ledger(session, loc_svc),
					GameQuery.active_evergreen_cycles(session)
				)
			return ev
		"tribulation":
			var trib_cb: Callable = ctx.get("tribulation_view_cb", Callable())
			if trib_cb.is_valid():
				return trib_cb.call(subject)
			return build_tribulation_view(session, subject, loc_svc)
		"succession":
			return GameQuery.succession_view(session)
	return {}


## Resolves an allowlisted window [param action] and [param args] into `{"ok": true, "callable": Callable}`
## for execution via `session.run(...)`, or `{"ok": false}` when unrecognized.
static func resolve_session_action(
	session: GameSession, action: String, args: Array, barter_batch_cb: Callable
) -> Dictionary:
	var c := Callable(session, action)
	if action in _ACT_0:
		return {"ok": true, "callable": c}
	if action in _ACT_S1:
		return {"ok": true, "callable": c.bind(str(args[0]))}
	if action in _ACT_S1_OPT:
		return {"ok": true, "callable": c.bind(_str_arg(args, 0))}
	if action in _ACT_B1:
		return {"ok": true, "callable": c.bind(bool(args[0]))}
	if action in _ACT_D1:
		return {"ok": true, "callable": c.bind(_dict_arg(args, 0))}
	if action in _ACT_SS:
		return {"ok": true, "callable": c.bind(str(args[0]), str(args[1]))}
	if action in _ACT_SS_OPT:
		return {"ok": true, "callable": c.bind(str(args[0]), _str_arg(args, 1))}
	if action in _ACT_SI:
		return {"ok": true, "callable": c.bind(str(args[0]), int(args[1]))}
	if action in _ACT_SB:
		return {"ok": true, "callable": c.bind(str(args[0]), bool(args[1]))}
	if action in _ACT_SA:
		return {"ok": true, "callable": c.bind(str(args[0]), Array(args[1]))}
	if action in _ACT_SD:
		return {"ok": true, "callable": c.bind(str(args[0]), _dict_arg(args, 1))}
	if action in _ACT_SID:
		return {"ok": true, "callable": c.bind(str(args[0]), int(args[1]), _dict_arg(args, 2))}
	var act: Callable
	match action:
		"set_slot":
			act = c.bind(str(args[0]), int(args[1]), str(args[2]), bool(args[3]))
		"place_diagram_art":
			act = c.bind(int(args[0]), str(args[1]))
		"set_diagram_preset":
			act = c.bind(_str_arg(args, 0, "foreseen"), _str_arg(args, 1), args[2] if args.size() > 2 else null)
		"place_diagram_preset_art":
			act = c.bind(_str_arg(args, 0, "foreseen"), int(args[1]) if args.size() > 1 else 1, _str_arg(args, 2))
		"set_diagram_preset_lay":
			act = c.bind(_str_arg(args, 0, "foreseen"), bool(args[1]) if args.size() > 1 else false)
		"breakthrough", "attempt_breakthrough":
			var bt_bare: bool = bool(args[0]) if args.size() > 0 else false
			var bt_tal: Variant = args[1] if (args.size() > 1 and args[1] == null) else (bool(args[1]) if args.size() > 1 else null)
			var bt_burn: bool = bool(args[2]) if args.size() > 2 else false
			if args.size() > 3 and args[3] is Dictionary:
				act = c.bind(bt_bare, bt_tal, bt_burn, _dict_arg(args, 3))
			else:
				act = c.bind(bt_bare, bt_tal, bt_burn)
		"choose_tribulation_reward":
			act = c.bind(int(args[0]))
		"take_residence":
			act = c.bind(int(args[0]), bool(args[1]) if args.size() > 1 else false)
		"release_beast":
			act = c.bind(str(args[0]), bool(args[1]) if args.size() > 1 else true)
		"set_colony_mode":
			act = c.bind(str(args[0]), str(args[1]), bool(args[2]) if args.size() > 2 else true)
		"buy_sect_starter_companion":
			act = c.bind(str(args[0]), _str_arg(args, 1, "beast_egg"), _dict_arg(args, 2))
		"tree_step":
			act = session.tree_allocate.bind(int(args[0]), false)
		"tree_mastery_apply":
			act = c.bind(args[0])
		"learn_talisman_pattern":
			var pat_iid: String = (
				str(args[0].get("item_id", "")) if (args.size() > 0 and args[0] is Dictionary) else _str_arg(args, 0)
			)
			act = c.bind(pat_iid)
		"multi_begin":
			act = c.bind(_str_arg(args, 0, "seal_phu_bao"), _dict_arg(args, 1))
		"set_phu_bao_blind_auto_arm", "set_phu_bao_safety_latch":
			act = c.bind(args[0] if args.size() > 0 else false)
		"set_fight_prep_choice":
			act = c.bind(args[0] if args.size() > 0 else {})
		"set_prep_choice_preset":
			act = c.bind(_str_arg(args, 0), args[1] if args.size() > 1 else null)
		"apply_advisor_prep_preset":
			act = c.bind(args[0] if args.size() > 0 else "foreseen")
		"set_si_chosen_tag":
			act = c.bind(args[0] if args.size() > 0 else "")
		"buy_bulk":
			act = c.bind(str(args[1]) if args.size() > 1 else str(args[0]), int(args[2]) if args.size() > 2 else 1)
		"sell_bulk":
			act = c.bind(
				str(args[1]) if args.size() > 1 else str(args[0]),
				int(args[2]) if args.size() > 2 else 1,
				_dict_arg(args, 3)
			)
		"sell_phu_bao_collector", "pawn_item":
			act = c.bind(str(args[1]) if args.size() > 1 else str(args[0]), _dict_arg(args, 2))
		"buy_showcase":
			act = c.bind(str(args[1]) if args.size() > 1 else str(args[0]), args[2] if args.size() > 2 else true)
		"consign_auction_item":
			act = c.bind(str(args[0]), str(args[1]), int(args[2]), _dict_arg(args, 3))
		"collect_claim_box":
			act = c.bind(_str_arg(args, 0), Array(args[1]) if args.size() > 1 else [])
		"barter_tier1":
			act = barter_batch_cb.bind(
				_str_arg(args, 0),
				_str_arg(args, 1, "buy"),
				_str_arg(args, 2),
				maxi(1, int(args[3]) if args.size() > 3 else 1),
				_dict_arg(args, 4, {"confirm_natal": true})
			)
		"commit_barter":
			act = c.bind(
				_str_arg(args, 0),
				Array(args[1]).duplicate() if args.size() > 1 else [],
				Array(args[2]).duplicate() if args.size() > 2 else [],
				_str_arg(args, 3),
				int(args[4]) if args.size() > 4 else 0,
				args[5] if args.size() > 5 else true
			)
		"pledge_great_project":
			act = c.bind(_str_arg(args, 0), int(args[1]) if args.size() > 1 else 0)
		"start_great_project_work":
			act = c.bind(_str_arg(args, 0), _str_arg(args, 1), _str_arg(args, 2))
		"toggle_great_project_access":
			act = c.bind(_str_arg(args, 0), bool(args[1]) if args.size() > 1 else false)
		"harvest":
			act = c.bind(int(args[0]) if args.size() > 0 else -1)
		"open_abode":
			act = c.bind(int(args[0]), int(args[1]), int(args[2]) if args.size() > 2 else -1)
		"tree_unallocate":
			act = c.bind(int(args[0]), bool(args[1]) if args.size() > 1 else false)
		"side_tree_unallocate":
			act = c.bind(_str_arg(args, 0), _str_arg(args, 1), bool(args[2]) if args.size() > 2 else false)
		"unallocate_way_node":
			act = c.bind(_str_arg(args, 0), int(args[1]), bool(args[2]) if args.size() > 2 else false)
		"unallocate_mastery":
			act = c.bind(args[0] if args.size() > 0 else -1, bool(args[1]) if args.size() > 1 else false)
		"respec_subtree":
			act = c.bind(int(args[0]), bool(args[1]) if args.size() > 1 else false)
		"set_art_guard":
			act = c.bind(_str_arg(args, 0), Array(args[1]).duplicate(true) if (args.size() > 1 and args[1] is Array) else [])
		"buy_sect_treasury_item":
			act = c.bind(int(args[0]))
		"watch_auction":
			act = c.bind(_str_arg(args, 0), bool(args[1]) if args.size() > 1 else true)
		"adopt_disciple_as_child":
			act = c.bind(_str_arg(args, 0), bool(args[1]) if args.size() > 1 else true)
		"allocate_dao_do_plan":
			act = c.bind(
				Array(args[0]).duplicate() if (args.size() > 0 and args[0] is Array) else [],
				args[1] if args.size() > 1 else []
			)
		"glimpse_dao_way":
			act = c.bind(_str_arg(args, 0), _str_arg(args, 1))
		"pin_sovereign_priority":
			act = c.bind(_str_arg(args, 0), _str_arg(args, 1))
		"use_sect_lever_vassal":
			act = c.bind(_str_arg(args, 0), _str_arg(args, 1), _copay_arg(args, 2))
		"use_sect_lever_dial":
			act = c.bind(_str_arg(args, 0), int(args[1]) if args.size() > 1 else 0, _copay_arg(args, 2))
		"use_sect_lever_petition_thien_xu":
			act = c.bind(_str_arg(args, 0), _copay_arg(args, 1))
		"use_sovereign_treasury_copay":
			act = c.bind(_str_arg(args, 0), int(args[1]) if args.size() > 1 else 0, _str_arg(args, 2))
		"feed_beast_core":
			act = c.bind(_str_arg(args, 0), _str_arg(args, 1), maxi(1, int(args[2]) if args.size() > 2 else 1))
		"auction_jump_bid":
			act = c.bind(_str_arg(args, 0), float(args[1]) if args.size() > 1 else 0.15)
		"harvest_and_replant":
			act = c.bind(int(args[0]) if args.size() > 0 else 0)
		"enter_observer_mode":
			act = c.bind(_str_arg(args, 0, "detach"), _str_arg(args, 1))
		"observer_set_watch":
			act = c.bind(
				_str_arg(args, 0, "npc"),
				_str_arg(args, 1),
				bool(args[2]) if args.size() > 2 else true,
				int(args[3]) if args.size() > 3 else 2
			)
		_:
			return {"ok": false}
	return {"ok": true, "callable": act}


## Executes [param qty] Tier-1 NPC spare-goods trade units inside a single off-thread `session.run()` job.
static func run_barter_tier1_batch(
	session: GameSession, loc_svc: Loc, npc_id: String, side: String, item_id: String, qty: int, flags: Dictionary
) -> Dictionary:
	var lines: Array = []
	var fail_text: String = loc_svc.t("ui.map.trade_failed") if loc_svc != null else "ui.map.trade_failed"
	var last_res: Dictionary = {"ok": false, "lines": [fail_text]}
	var completed: int = 0
	for _i in maxi(1, qty):
		var r: Dictionary = session.interact(
			npc_id,
			"trade",
			{"trade_action": side, "item_id": item_id, "confirm_natal": bool(flags.get("confirm_natal", true))}
		)
		last_res = r
		if not bool(r.get("ok", false)) or not bool(r.get("accepted", true)):
			if completed == 0:
				return r
			var reason_line: String = str(Array(r.get("lines", [""]))[0])
			lines.append(
				(
					loc_svc.t("ui.map.stopped_after_unit_s", {"p0": completed, "p1": reason_line})
					if loc_svc != null
					else ("Stopped after %d unit(s): %s" % [completed, reason_line])
				)
			)
			break
		completed += 1
		for ln in Array(r.get("lines", [])):
			lines.append(str(ln))
	var out: Dictionary = last_res.duplicate(true)
	out["ok"] = completed > 0
	if not lines.is_empty():
		out["lines"] = lines.slice(-3) if lines.size() > 3 else lines
	return out


## Computes state-delta toast lines for same-season actions comparing [param pre_snap] to current state.
static func collect_action_toasts(
	session: GameSession, gd: GameData, pre_snap: Dictionary, pre_season_idx: int
) -> Array[String]:
	var out: Array[String] = []
	if session == null or pre_snap.is_empty() or int(GameQuery.clock(session).get("index", -1)) != pre_season_idx:
		return out
	for ad in StateSnapshot.diff(pre_snap, StateSnapshot.take(session), gd, "action"):
		if ad is Dictionary:
			var dl: String = str((ad as Dictionary).get("line", ""))
			if dl != "":
				out.append(dl)
	return out


## Enriches a refining action result dictionary with `action_verb` and the updated `item_card`
## for `RefiningWindow.show_attempt_result()`.
static func enrich_refining_result(session: GameSession, done_action: String, result: Dictionary) -> Dictionary:
	var r6_res: Dictionary = result.duplicate(true)
	r6_res["action_verb"] = done_action
	var res_iid: String = str(r6_res.get("item_id", ""))
	if res_iid != "" and session != null:
		for raw_it in Array(GameQuery.inventory(session).get("items", [])):
			if (
				raw_it is Dictionary
				and str((raw_it as Dictionary).get("id", "")) == res_iid
				and (raw_it as Dictionary).get("card") is Dictionary
			):
				r6_res["item_card"] = ((raw_it as Dictionary)["card"] as Dictionary).duplicate(true)
				break
	return r6_res


static func _read_sect_enforcement(session: GameSession, sid: String) -> Dictionary:
	if session == null or sid == "":
		return {}
	return GameQuery.sect_enforcement_view(session, sid)


## Builds an enriched read-only [TribulationScreen] view dictionary for [param subject] (`"confirm"`,
## `"ascension"`, `"result"`, or auto-detect `""`), injecting `loadout_warnings` and `ascension_preview`.
static func build_tribulation_view(
	session: GameSession,
	subject: String = "",
	loc_svc: Loc = null,
	pending_bt_args: Array = [],
	step_mode: bool = false
) -> Dictionary:
	if session == null:
		return {}
	if subject == TribulationScreen.MODE_ASCENSION:
		var asc_prev: Dictionary = GameQuery.ascension_preview(session, loc_svc)
		var asc_lw: Dictionary = GameQuery.tribulation_loadout_warnings(session, TribulationRules.ASCENSION_STEP_ID)
		return TribulationScreen.enrich_with_loadout_warnings(
			{"mode": TribulationScreen.MODE_ASCENSION}, asc_lw, asc_prev
		)
	if subject == TribulationScreen.MODE_CONFIRM:
		var ch: Dictionary = GameQuery.character(session)
		var bn: Dictionary = Dictionary(ch.get("cultivation", {}).get("bottleneck", {}))
		var prev_d: Dictionary = GameQuery.tribulation_preview(session)
		var step_key: String = str(prev_d.get("step_id", ""))
		var lw: Dictionary = GameQuery.tribulation_loadout_warnings(session, step_key)
		var asc_p: Dictionary = GameQuery.ascension_preview(session, loc_svc)
		var base_confirm: Dictionary = {
			"mode": TribulationScreen.MODE_CONFIRM,
			"preview": prev_d,
			"chance": float(bn.get("chance", -1.0)),
			"backlash": float(bn.get("backlash", 0.0)),
			"pill": str(bn.get("pill", "")),
			"pill_quality": int(bn.get("pill_quality", -1)),
			"talisman": str(bn.get("talisman", "none")),
			"breakthrough_breakdown": Dictionary(Dictionary(ch.get("breakdowns", {})).get("breakthrough", {})),
			"confirm_bare": bool(pending_bt_args[0]) if pending_bt_args.size() > 0 else false,
			"use_talisman": bool(pending_bt_args[1]) if pending_bt_args.size() > 1 else true,
			"burn_life": bool(pending_bt_args[2]) if pending_bt_args.size() > 2 else false,
		}
		return TribulationScreen.enrich_with_loadout_warnings(
			base_confirm, lw, asc_p if bool(asc_p.get("eligible", false)) else {}
		)
	var res: Dictionary = GameQuery.tribulation_result(session, loc_svc)
	if subject == TribulationScreen.MODE_RESULT or not res.is_empty():
		res["mode"] = TribulationScreen.MODE_RESULT
		res["step_mode"] = step_mode
		return res
	if bool(GameQuery.tribulation_preview(session).get("active", false)):
		return build_tribulation_view(session, TribulationScreen.MODE_CONFIRM, loc_svc, pending_bt_args, step_mode)
	if bool(GameQuery.ascension_preview(session, loc_svc).get("eligible", false)):
		return build_tribulation_view(session, TribulationScreen.MODE_ASCENSION, loc_svc, pending_bt_args, step_mode)
	return {}
