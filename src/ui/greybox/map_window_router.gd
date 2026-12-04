extends RefCounted
## Cohesive window DTO reader, session-action resolver, and post-action enrichment helper
## extracted from MapScreen (`ADR-0006`). Pure RefCounted collaborator with zero back-pointer
## to MapScreen.


## Reads and enriches the view Dictionary for window [param kind] and [param subject] from
## read-only `GameQuery` / `Advisor` / `WikiData` endpoints.
static func read_window(kind: String, subject: String, ctx: Dictionary) -> Dictionary:
	var session: GameSession = ctx.get("session", null) as GameSession
	var gd: GameData = ctx.get("gd", null) as GameData
	var loc_svc: Loc = ctx.get("loc", null) as Loc
	var stone_fmt: String = str(ctx.get("stone_format", "plain"))
	var pins: Variant = ctx.get("pins", null)
	var world_key: String = str(ctx.get("world_key", ""))
	match kind:
		"character":
			var cv: Dictionary = GameQuery.character(session, subject)
			if subject != "" and pins != null and not cv.is_empty():
				cv["pinned"] = pins.has(world_key, subject)
			if not cv.is_empty():
				cv = CharacterWindow.enrich_from_refining(cv, GameQuery.refining_view(session))
				if subject == "" or bool(cv.get("is_player", false)):
					cv = CharacterWindow.enrich_from_talismans(cv, GameQuery.talismans(session), GameQuery.talisman_pouch(session), GameQuery.inventory(session))
					var bn_d: Dictionary = Dictionary(Dictionary(cv.get("cultivation", {})).get("bottleneck", {}))
					if not bn_d.is_empty():
						var bt_odds: Dictionary = Advisor.breakthrough_odds(session)
						var bt_bd: Variant = bt_odds.get("breakdown", null)
						if bt_bd is Breakdown:
							var bds_copy: Dictionary = Dictionary(cv.get("breakdowns", {})).duplicate(true)
							bds_copy["breakthrough"] = (bt_bd as Breakdown).to_dict()
							cv["breakdowns"] = bds_copy
				var pdict: Dictionary = Dictionary(cv.get("person", {}))
				if bool(pdict.get("is_beast", false)):
					var bv_c: Dictionary = GameQuery.beasts(session, subject)
					for raw_b in Array(bv_c.get("beasts", [])):
						if raw_b is Dictionary and str((raw_b as Dictionary).get("id", "")) == subject:
							pdict["owned_by_player"] = true
							cv["person"] = pdict
							break
			return cv
		"inventory":
			var iv: Dictionary = InventoryWindow.enrich_from_refining(GameQuery.inventory(session), GameQuery.refining_view(session))
			iv = InventoryWindow.enrich_from_beasts(iv, GameQuery.beasts(session))
			iv = InventoryWindow.enrich_from_talismans(iv, GameQuery.talismans(session), GameQuery.talisman_pouch(session))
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
			return mv
		"barter":
			var btv: Dictionary = GameQuery.barter_view(session, subject)
			if not btv.is_empty():
				btv["spirit_stone_format"] = stone_fmt
				var ch_npc: Dictionary = GameQuery.character(session, subject)
				if not ch_npc.is_empty():
					btv["npc_realm"] = str(ch_npc.get("realm_label", ""))
					btv["portrait"] = Dictionary(ch_npc.get("portrait", {})).duplicate(true)
					var p_d: Dictionary = Dictionary(ch_npc.get("person", {}))
					btv["npc_archetype"] = str(p_d.get("archetype", ""))
					var vb_d: Dictionary = Dictionary(p_d.get("verbs", {}))
					btv["npc_stones"] = int(vb_d.get("npc_stones", btv.get("cash_max", 0)))
					var tp_d: Dictionary = Dictionary(vb_d.get("trade_preview", {}))
					btv["tier1_haggled"] = bool(tp_d.get("haggled", false))
					btv["tier1_buy"] = Array(tp_d.get("shown", [])).duplicate(true)
					btv["tier1_sell"] = Array(vb_d.get("player_sellable", [])).duplicate(true)
			return btv
		"auction":
			var av: Dictionary = GameQuery.auction_view(session, subject)
			if not av.is_empty():
				av["spirit_stone_format"] = stone_fmt
				av["player_id"] = str(GameQuery.player(session).get("id", ""))
				var esc_sum: int = 0
				for raw_l in Array(av.get("lots", [])):
					if raw_l is Dictionary:
						var ld: Dictionary = raw_l as Dictionary
						if bool(ld.get("is_player_consignor", false)) and str(ld.get("status", "pending")) == "pending":
							esc_sum += int(ld.get("reserved_listing_fee", 0))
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
							var pb_d: Dictionary = Dictionary(ch_b.get("person", {}))
							bd_b["attitude"] = int(pb_d.get("attitude", 0))
						rich_bidders.append(bd_b)
				ls_a["bidders"] = rich_bidders
				av["live_state"] = ls_a
				av["bidder_names"] = b_names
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
			return GameQuery.relationships(session)
		"sect":
			var sv: Dictionary = GameQuery.sect(session, subject)
			if not sv.is_empty():
				var sc_d: Dictionary = Dictionary(sv.get("sect", {}))
				var hall_cb: Callable = ctx.get("sect_beast_hall_cb", Callable())
				if not sc_d.is_empty() and str(sc_d.get("status", "active")) == "active" and hall_cb.is_valid():
					sv["beast_hall"] = hall_cb.call(sv, sc_d)
			return sv
		"abode":
			var abv: Dictionary = GameQuery.abode(session)
			if not abv.is_empty():
				abv["plant_plan"] = GameQuery.plant_plan(session)
				abv["great_project"] = GameQuery.abode_great_project(session)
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
			return pv
		"rankings":
			return GameQuery.rankings(session, subject if subject != "" else str(StateSnapshot.take(session).get("realm_index", 0)))
		"codex":
			var cxv: Dictionary = GameQuery.codex_view(session)
			if subject != "":
				cxv["active_book"] = subject
			return cxv
		"quests":
			var qv: Dictionary = GameQuery.quests_journal(session)
			var rich_offers: Array = []
			for raw_o in Array(qv.get("offers", [])):
				if raw_o is Dictionary:
					var oid: String = str((raw_o as Dictionary).get("id", ""))
					var full_o: Dictionary = GameQuery.quest_offer_view(session, oid)
					rich_offers.append(full_o if not full_o.is_empty() else raw_o)
			qv["offers"] = rich_offers
			var rich_board: Array = []
			for raw_b in Array(qv.get("board", [])):
				if raw_b is Dictionary:
					var bid: String = str((raw_b as Dictionary).get("id", ""))
					var full_b: Dictionary = GameQuery.quest_offer_view(session, bid)
					rich_board.append(full_b if not full_b.is_empty() else raw_b)
			qv["board"] = rich_board
			if subject != "":
				qv["focus_id"] = subject
			return qv
		"news":
			return GameQuery.event_news(session)
		"economy":
			return GameQuery.economy_view(session)
		"tribulation":
			var trib_cb: Callable = ctx.get("tribulation_view_cb", Callable())
			return trib_cb.call(subject) if trib_cb.is_valid() else {}
		"succession":
			return GameQuery.succession_view(session)
	return {}


## Resolves an allowlisted window [param action] and [param args] into `{"ok": true, "callable": Callable}`
## for execution via `session.run(...)`, or `{"ok": false}` when unrecognized.
static func resolve_session_action(session: GameSession, action: String, args: Array, barter_batch_cb: Callable) -> Dictionary:
	var act: Callable
	match action:
		"set_slot":
			act = session.set_slot.bind(str(args[0]), int(args[1]), str(args[2]), bool(args[3]))
		"set_diagram":
			act = session.set_diagram.bind(str(args[0]))
		"place_diagram_art":
			act = session.place_diagram_art.bind(int(args[0]), str(args[1]))
		"set_diagram_lay":
			act = session.set_diagram_lay.bind(bool(args[0]))
		"set_diagram_preset":
			var dp_slot: String = str(args[0]) if args.size() > 0 else "foreseen"
			var dp_id: String = str(args[1]) if args.size() > 1 else ""
			var dp_lay: Variant = args[2] if args.size() > 2 else null
			act = session.set_diagram_preset.bind(dp_slot, dp_id, dp_lay)
		"place_diagram_preset_art":
			var pa_slot: String = str(args[0]) if args.size() > 0 else "foreseen"
			var pa_node: int = int(args[1]) if args.size() > 1 else 1
			var pa_art: String = str(args[2]) if args.size() > 2 else ""
			act = session.place_diagram_preset_art.bind(pa_slot, pa_node, pa_art)
		"set_diagram_preset_lay":
			var pl_slot: String = str(args[0]) if args.size() > 0 else "foreseen"
			var pl_on: bool = bool(args[1]) if args.size() > 1 else false
			act = session.set_diagram_preset_lay.bind(pl_slot, pl_on)
		"apply_plant_plan":
			var pp_rec: String = str(args[0]) if args.size() > 0 else ""
			act = session.apply_plant_plan.bind(pp_rec)
		"raise_diagram":
			act = session.raise_diagram.bind(str(args[0]))
		"learn_sect_diagram":
			act = session.learn_sect_diagram.bind(str(args[0]))
		"breakthrough":
			act = session.breakthrough.bind(bool(args[0]), bool(args[1]), bool(args[2]) if args.size() > 2 else false)
		"choose_tribulation_reward":
			act = session.choose_tribulation_reward.bind(int(args[0]))
		"succeed_heir":
			var h_opts: Dictionary = Dictionary(args[1]) if args.size() > 1 and args[1] is Dictionary else {}
			act = session.succeed_heir.bind(str(args[0]), h_opts)
		"succeed_rebirth":
			var r_opts: Dictionary = Dictionary(args[0]) if args.size() > 0 and args[0] is Dictionary else {}
			act = session.succeed_rebirth.bind(r_opts)
		"end_playthrough":
			act = session.end_playthrough
		"equip":
			act = session.equip.bind(str(args[0]), str(args[1]) if args.size() > 1 else "")
		"unequip":
			act = session.unequip.bind(str(args[0]))
		"nurture":
			act = session.nurture.bind(str(args[0]))
		"attune_natal":
			act = session.attune_natal.bind(str(args[0]))
		"custom_forge":
			act = session.custom_forge.bind(str(args[0]), int(args[1]), Dictionary(args[2]) if args.size() > 2 and args[2] is Dictionary else {})
		"named_forge":
			act = session.named_forge.bind(str(args[0]), int(args[1]), Dictionary(args[2]) if args.size() > 2 and args[2] is Dictionary else {})
		"tier_raise":
			act = session.tier_raise.bind(str(args[0]), Dictionary(args[1]) if args.size() > 1 and args[1] is Dictionary else {})
		"commission_tier_raise":
			act = session.commission_tier_raise.bind(str(args[0]), Dictionary(args[1]) if args.size() > 1 and args[1] is Dictionary else {})
		"temper_affixes":
			act = session.temper_affixes.bind(str(args[0]), Dictionary(args[1]) if args.size() > 1 and args[1] is Dictionary else {})
		"elevate_grade":
			act = session.elevate_grade.bind(str(args[0]), Dictionary(args[1]) if args.size() > 1 and args[1] is Dictionary else {})
		"learn_blueprint":
			act = session.learn_blueprint.bind(str(args[0]))
		"discard_bound_artifact":
			act = session.discard_bound_artifact.bind(str(args[0]))
		"use_item":
			act = session.use_item.bind(str(args[0]), str(args[1]) if args.size() > 1 else "")
		"learn":
			act = session.learn.bind(str(args[0]))
		"promote":
			act = session.promote
		"join_sect":
			act = session.join_sect.bind(str(args[0]) if args.size() > 0 else "")
		"leave_sect":
			act = session.leave_sect.bind(bool(args[0]))
		"tree_choose_start":
			act = session.tree_choose_start.bind(str(args[0]))
		"raise_abode":
			act = session.raise_abode
		"build_work":
			act = session.build_work.bind(str(args[0]), str(args[1]) if args.size() > 1 else "")
		"formation_build":
			act = session.formation_build.bind(str(args[0]))
		"abode_sleep":
			act = session.abode_sleep.bind(str(args[0]), str(args[1]) if args.size() > 1 else "")
		"take_residence":
			act = session.take_residence.bind(int(args[0]), bool(args[1]) if args.size() > 1 else false)
		"fund_building":
			act = session.fund_building.bind(str(args[0]), str(args[1]))
		"claim_abode":
			act = session.claim_abode
		"choose_mercy":
			act = session.choose_mercy.bind(bool(args[0]))
		"quest_accept":
			act = session.quest_accept.bind(str(args[0]))
		"quest_decline":
			act = session.quest_decline.bind(str(args[0]))
		"quest_abandon":
			act = session.quest_abandon.bind(str(args[0]))
		"quest_drop":
			act = session.quest_drop.bind(str(args[0]))
		"quest_deliver":
			act = session.quest_deliver.bind(str(args[0]), str(args[1]) if args.size() > 1 else "")
		"quest_mission":
			act = session.quest_mission.bind(str(args[0]))
		"quest_start_stage":
			act = session.quest_start_stage.bind(str(args[0]))
		"quest_ask_work":
			act = session.quest_ask_work.bind(str(args[0]))
		"toggle_beast_active":
			act = session.toggle_beast_active.bind(str(args[0]), bool(args[1]))
		"set_beast_active":
			act = session.set_beast_active.bind(str(args[0]), bool(args[1]))
		"rename_beast":
			act = session.rename_beast.bind(str(args[0]), str(args[1]))
		"release_beast":
			act = session.release_beast.bind(str(args[0]), bool(args[1]) if args.size() > 1 else true)
		"set_colony_mode":
			act = session.set_colony_mode.bind(str(args[0]), str(args[1]), bool(args[2]) if args.size() > 2 else true)
		"reorder_colony":
			act = session.reorder_colony.bind(str(args[0]), int(args[1]))
		"set_colony_deploy":
			act = session.set_colony_deploy.bind(str(args[0]), int(args[1]))
		"set_colony_breed_target":
			act = session.set_colony_breed_target.bind(str(args[0]), int(args[1]))
		"set_colony_stone_substitute":
			act = session.set_colony_stone_substitute.bind(str(args[0]), bool(args[1]))
		"cull_colony":
			act = session.cull_colony.bind(str(args[0]), int(args[1]))
		"disband_colony":
			act = session.disband_colony.bind(str(args[0]))
		"buy_sect_starter_companion":
			act = session.buy_sect_starter_companion.bind(str(args[0]), str(args[1]) if args.size() > 1 else "beast_egg", Dictionary(args[2]) if args.size() > 2 and args[2] is Dictionary else {})
		"hatch_beast":
			act = session.hatch_beast.bind(str(args[0]))
		"advance_beast":
			act = session.advance_beast.bind(str(args[0]), Array(args[1]))
		"bind_natal_beast":
			act = session.bind_natal_beast.bind(str(args[0]))
		"unbind_natal_beast":
			act = session.unbind_natal_beast.bind(str(args[0]))
		"tend_beast":
			act = session.tend_beast.bind(str(args[0]))
		"hatch_insect":
			act = session.hatch_insect.bind(str(args[0]))
		"evolve_swarm":
			act = session.evolve_swarm.bind(str(args[0]), Array(args[1]))
		"tree_step":
			act = session.tree_allocate.bind(int(args[0]), false)
		"side_tree_apply":
			act = session.side_tree_apply.bind(str(args[0]), Array(args[1]))
		"way_apply":
			act = session.way_apply.bind(str(args[0]), Array(args[1]))
		"tree_mastery_apply":
			act = session.tree_mastery_apply.bind(args[0])
		"learn_talisman_pattern":
			var pat_iid: String = str(args[0].get("item_id", "")) if (args.size() > 0 and args[0] is Dictionary) else (str(args[0]) if args.size() > 0 else "")
			act = session.learn_talisman_pattern.bind(pat_iid)
		"multi_begin":
			var mb_kind: String = str(args[0]) if args.size() > 0 else "seal_phu_bao"
			var mb_params: Dictionary = Dictionary(args[1]) if (args.size() > 1 and args[1] is Dictionary) else {}
			act = session.multi_begin.bind(mb_kind, mb_params)
		"multi_step":
			act = session.multi_step
		"multi_continue":
			act = session.multi_continue
		"multi_end":
			var me_opts: Dictionary = Dictionary(args[0]) if (args.size() > 0 and args[0] is Dictionary) else {}
			act = session.multi_end.bind(me_opts)
		"cancel_sealing_job":
			var cs_opts: Dictionary = Dictionary(args[0]) if (args.size() > 0 and args[0] is Dictionary) else {}
			act = session.cancel_sealing_job.bind(cs_opts)
		"slot_talisman":
			act = session.slot_talisman.bind(Dictionary(args[0]) if (args.size() > 0 and args[0] is Dictionary) else {})
		"set_talisman_guard":
			act = session.set_talisman_guard.bind(Dictionary(args[0]) if (args.size() > 0 and args[0] is Dictionary) else {})
		"set_phu_bao_blind_auto_arm":
			act = session.set_phu_bao_blind_auto_arm.bind(args[0] if args.size() > 0 else false)
		"set_fight_prep_talisman":
			act = session.set_fight_prep_talisman.bind(Dictionary(args[0]) if (args.size() > 0 and args[0] is Dictionary) else {})
		"set_phu_bao_safety_latch":
			act = session.set_phu_bao_safety_latch.bind(args[0] if args.size() > 0 else false)
		"set_fight_prep_choice":
			act = session.set_fight_prep_choice.bind(args[0] if args.size() > 0 else {})
		"set_prep_choice_preset":
			act = session.set_prep_choice_preset.bind(str(args[0]) if args.size() > 0 else "", args[1] if args.size() > 1 else null)
		"apply_advisor_prep_preset":
			act = session.apply_advisor_prep_preset.bind(args[0] if args.size() > 0 else "foreseen")
		"set_si_chosen_tag":
			act = session.set_si_chosen_tag.bind(args[0] if args.size() > 0 else "")
		"toggle_utility_talisman":
			act = session.toggle_utility_talisman.bind(Dictionary(args[0]) if (args.size() > 0 and args[0] is Dictionary) else {})
		"buy_bulk":
			act = session.buy_bulk.bind(str(args[1]) if args.size() > 1 else str(args[0]), int(args[2]) if args.size() > 2 else 1)
		"sell_bulk":
			var sb_opts: Dictionary = Dictionary(args[3]) if (args.size() > 3 and args[3] is Dictionary) else {}
			act = session.sell_bulk.bind(str(args[1]) if args.size() > 1 else str(args[0]), int(args[2]) if args.size() > 2 else 1, sb_opts)
		"sell_phu_bao_collector":
			var pb_opts: Dictionary = Dictionary(args[2]) if (args.size() > 2 and args[2] is Dictionary) else {}
			act = session.sell_phu_bao_collector.bind(str(args[1]) if args.size() > 1 else str(args[0]), pb_opts)
		"pawn_item":
			var pw_flags: Dictionary = Dictionary(args[2]) if (args.size() > 2 and args[2] is Dictionary) else {}
			act = session.pawn_item.bind(str(args[1]) if args.size() > 1 else str(args[0]), pw_flags)
		"buy_showcase":
			act = session.buy_showcase.bind(str(args[1]) if args.size() > 1 else str(args[0]), args[2] if args.size() > 2 else true)
		"consign_auction_item":
			var ca_flags: Dictionary = Dictionary(args[3]) if (args.size() > 3 and args[3] is Dictionary) else {}
			act = Callable(session, "consign_auction_item").bind(str(args[0]), str(args[1]), int(args[2]), ca_flags)
		"cancel_auction_consignment":
			act = Callable(session, "cancel_auction_consignment").bind(str(args[0]), str(args[1]))
		"auction_enter":
			act = Callable(session, "auction_enter").bind(str(args[0]))
		"auction_bid":
			act = Callable(session, "auction_bid").bind(str(args[0]), int(args[1]))
		"auction_pass":
			act = Callable(session, "auction_pass").bind(str(args[0]))
		"auction_leave":
			act = Callable(session, "auction_leave").bind(str(args[0]))
		"collect_claim_box":
			var cb_ids: Array = Array(args[1]) if args.size() > 1 else []
			act = Callable(session, "collect_claim_box").bind(str(args[0]) if args.size() > 0 else "", cb_ids)
		"barter_tier1":
			var t1_npc: String = str(args[0]) if args.size() > 0 else ""
			var t1_side: String = str(args[1]) if args.size() > 1 else "buy"
			var t1_item: String = str(args[2]) if args.size() > 2 else ""
			var t1_qty: int = maxi(1, int(args[3]) if args.size() > 3 else 1)
			var t1_flags: Dictionary = Dictionary(args[4]) if (args.size() > 4 and args[4] is Dictionary) else {"confirm_natal": true}
			act = barter_batch_cb.bind(t1_npc, t1_side, t1_item, t1_qty, t1_flags)
		"commit_barter":
			var cb_npc: String = str(args[0]) if args.size() > 0 else ""
			var cb_pids: Array = Array(args[1]).duplicate() if args.size() > 1 else []
			var cb_nids: Array = Array(args[2]).duplicate() if args.size() > 2 else []
			var cb_dir: String = str(args[3]) if args.size() > 3 else ""
			var cb_amt: int = int(args[4]) if args.size() > 4 else 0
			var cb_conf: Variant = args[5] if args.size() > 5 else true
			act = session.commit_barter.bind(cb_npc, cb_pids, cb_nids, cb_dir, cb_amt, cb_conf)
		"pledge_great_project":
			var gp_pid: String = str(args[0]) if args.size() > 0 else ""
			var gp_amt: int = int(args[1]) if args.size() > 1 else 0
			act = session.pledge_great_project.bind(gp_pid, gp_amt)
		"start_great_project_work":
			var sw_pid: String = str(args[0]) if args.size() > 0 else ""
			var sw_mode: String = str(args[1]) if args.size() > 1 else ""
			var sw_kind: String = str(args[2]) if args.size() > 2 else ""
			act = session.start_great_project_work.bind(sw_pid, sw_mode, sw_kind)
		"commission_own_great_project":
			var cg_kind: String = str(args[0]) if args.size() > 0 else ""
			act = session.commission_own_great_project.bind(cg_kind)
		"toggle_great_project_access":
			var tg_pid: String = str(args[0]) if args.size() > 0 else ""
			var tg_on: bool = bool(args[1]) if args.size() > 1 else false
			act = session.toggle_great_project_access.bind(tg_pid, tg_on)
		_:
			return {"ok": false}
	return {"ok": true, "callable": act}


## Executes [param qty] Tier-1 NPC spare-goods trade units inside a single off-thread `session.run()` job.
static func run_barter_tier1_batch(
	session: GameSession,
	loc_svc: Loc,
	npc_id: String,
	side: String,
	item_id: String,
	qty: int,
	flags: Dictionary
) -> Dictionary:
	var lines: Array = []
	var fail_text: String = loc_svc.t("ui.map.trade_failed") if loc_svc != null else "ui.map.trade_failed"
	var last_res: Dictionary = {"ok": false, "lines": [fail_text]}
	var completed: int = 0
	for _i in maxi(1, qty):
		var opts: Dictionary = {"trade_action": side, "item_id": item_id, "confirm_natal": bool(flags.get("confirm_natal", true))}
		var r: Dictionary = session.interact(npc_id, "trade", opts)
		last_res = r
		if not bool(r.get("ok", false)) or not bool(r.get("accepted", true)):
			if completed == 0:
				return r
			var reason_line: String = str(Array(r.get("lines", [""]))[0])
			var stop_msg: String = loc_svc.t("ui.map.stopped_after_unit_s", {"p0": completed, "p1": reason_line}) \
				if loc_svc != null else ("Stopped after %d unit(s): %s" % [completed, reason_line])
			lines.append(stop_msg)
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
static func collect_action_toasts(session: GameSession, gd: GameData, pre_snap: Dictionary, pre_season_idx: int) -> Array[String]:
	var out: Array[String] = []
	if session == null or pre_snap.is_empty():
		return out
	var cur_sidx: int = int(GameQuery.clock(session).get("index", -1))
	if cur_sidx != pre_season_idx:
		return out
	var after_snap: Dictionary = StateSnapshot.take(session)
	var act_deltas: Array = StateSnapshot.diff(pre_snap, after_snap, gd, "action")
	for ad in act_deltas:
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
		var inv_now: Dictionary = GameQuery.inventory(session)
		for raw_it in Array(inv_now.get("items", [])):
			if raw_it is Dictionary and str((raw_it as Dictionary).get("id", "")) == res_iid and (raw_it as Dictionary).get("card") is Dictionary:
				r6_res["item_card"] = ((raw_it as Dictionary)["card"] as Dictionary).duplicate(true)
				break
	return r6_res
