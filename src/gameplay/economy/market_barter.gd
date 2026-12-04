class_name MarketBarter
extends RefCounted
## Tier-2 Direct NPC Barter (*Dĩ Vật Dịch Vật* — Phase C1):
## - Enforces `#30` Rule 9 (NPC equipped gear is NEVER offered or sold), attitude gates
##   (`warm` `att >= 10` for non-unique Tier-2 surplus; `friendly` `att >= 30` for named/unique),
##   and `0`-cash NPC pure item-for-item support (`V_npc >= 1`, `boot_max == 0`).
## - Supports bidirectional spirit-stone boot (`player_boot` OR `npc_boot <= min(cash_max, floor(0.30 * V_npc_received))`)
##   settled atomically via `MoneyLedger` (`gap == 0`), atomic `qty == 1` stack splitting, `AC-TG-45` cargo cap,
##   `origin_market` preservation, `market_bought: true` on received `cong_phap`, NPC equip iff
##   `g_eval > 0.0 and fit_raw >= 0.0`, unbound Natal confirm/clear, and outside-territory *chân truyền*
##   F16 leak discovery via `MarketPavilion.arm_manual_leak(..., "barter")`.
##
## Spec: design/gdd/market.md (Rules 7, 9, 10 Ch. 2B, 11, Formula F7, AC-MK-13a, AC-MK-13b).

const _MarketAppraisal := preload("res://src/gameplay/economy/market_appraisal.gd")
const _MarketPavilion := preload("res://src/gameplay/economy/market_pavilion.gd")
const _MarketEval := preload("res://src/gameplay/economy/market_eval.gd")


## Pure-peek catalog of an NPC's unequipped Tier-2 Barter surplus partitioned into `offered`
## (unlocked at current attitude) and `locked` (gated behind `warm`/`friendly`), strictly
## excluding equipped items (`#30` Rule 9), bound/reserved/consigned/shelf_protected items,
## spent *Phù Bảo*, and living companions (market.md Rule 10 Ch. 2B, AC-MK-13b).
static func npc_barter_items(gd: GameData, db: WorldDB, npc: Dictionary) -> Dictionary:
	if gd == null or db == null or npc.is_empty():
		return {
			"npc_id": "",
			"attitude": 0,
			"band": "neutral",
			"can_barter_non_unique": false,
			"can_barter_unique": false,
			"cash_max": 0,
			"offered": [],
			"locked": [],
		}
	var npc_id: String = str(npc.get("id", ""))
	var att: int = int(npc.get("attitude", 0))
	var band: String = InteractionRules.attitude_band(gd, att)
	var warm_min: int = _band_min_attitude(gd, "warm", 10)
	var friendly_min: int = _band_min_attitude(gd, "friendly", 30)
	var can_non_unique: bool = att >= warm_min
	var can_unique: bool = att >= friendly_min
	var equipped: Array = Array(npc.get("equipped", []))

	var offered: Array = []
	var locked: Array = []
	for it in db.items_of(npc_id):
		if _is_destroyed(it):
			continue
		var iid: String = str(it.get("id", ""))
		if equipped.has(iid):
			continue   # #30 Rule 9: NPC equipped items are NEVER offered
		if bool(it.get("bound", false)) or bool(it.get("reserved", false)) or bool(it.get("consigned", false)):
			continue
		if Market.is_npc_trade_banned(it):
			continue
		if bool(it.get("is_phu_bao", false)) and int(it.get("charges", 0)) <= 0:
			continue
		if str(it.get("kind", "")) == "herb" and int(it.get("plot", -1)) >= 0:
			continue
		if not _MarketAppraisal.is_non_fungible(gd, it):
			continue
		var is_named_or_uniq: bool = _is_named_or_unique(gd, it)
		var ask_info: Dictionary = _MarketEval.npc_surplus_ask(gd, it)
		var entry := {
			"id": iid,
			"name": str(it.get("name", iid)),
			"kind": str(it.get("kind", "")),
			"rarity": ItemRarity.of(gd, it),
			"qty": maxi(1, int(it.get("qty", 1))),
			"will_split": int(it.get("qty", 1)) > 1,
			"v_appraised": int(ask_info.v_appraised),
			"v_ask": int(ask_info.v_ask),
			"ask_mult": float(ask_info.ask_mult),
			"ask_breakdown": (ask_info.breakdown as Dictionary).duplicate(true),
			"is_unique": _is_unique(gd, it),
			"is_named": str(it.get("named", "")) != "",
			"is_named_or_unique": is_named_or_uniq,
			"market_bought_note": str(it.get("kind", "")) == "cong_phap",
			"weight_unit": Market.item_weight_unit(gd, it),
			"item": it.duplicate(true),
		}
		var need_att: int = friendly_min if is_named_or_uniq else warm_min
		var need_band: String = "friendly" if is_named_or_uniq else "warm"
		if att >= need_att:
			offered.append(entry)
		else:
			entry["band_needed"] = need_band
			entry["att_needed"] = need_att
			locked.append(entry)

	return {
		"npc_id": npc_id,
		"attitude": att,
		"band": band,
		"warm_min": warm_min,
		"friendly_min": friendly_min,
		"can_barter_non_unique": can_non_unique,
		"can_barter_unique": can_unique,
		"cash_max": _MarketEval.npc_cash_max(gd, db, npc),
		"offered": offered,
		"locked": locked,
	}


## Pure read-only Barter appraisal for a proposed exchange of [param player_ids] and [param npc_ids]
## with [param npc_id] (ADR-0006 pure-peek; leaves `WorldDB` and `session.rng` bit-identical).
##
## Optional [param item_cache] (stored strictly inside non-serialized `GameSession._read_cache`)
## memoizes per-item `MarketEval.evaluate_item` outputs keyed by `cache_prefix + "|" + item_id`.
static func appraise_barter(
	gd: GameData,
	db: WorldDB,
	player: Character,
	npc_id: String,
	player_ids: Array,
	npc_ids: Array,
	s_abs: int,
	game_seed: int,
	builds: BuildGenerator = null,
	item_cache: Dictionary = {},
	cache_prefix: String = ""
) -> Dictionary:
	if gd == null or db == null or player == null or npc_id == "":
		return _invalid_appraisal("invalid_args", "Missing session or NPC for Barter appraisal.")
	var npc: Dictionary = db.peek_record("people", npc_id)
	if npc.is_empty() or not bool(npc.get("alive", false)) or bool(npc.get("is_player", false)) or bool(npc.get("is_beast", false)):
		return _invalid_appraisal("invalid_npc", "No living cultivator %s available for Barter." % npc_id)
	if str(npc.get("location_id", "")) != player.location_id:
		return _invalid_appraisal("not_colocated", "%s is not at your current location." % str(npc.get("name", npc_id)))

	var att: int = int(npc.get("attitude", 0))
	var band: String = InteractionRules.attitude_band(gd, att)
	var warm_min: int = _band_min_attitude(gd, "warm", 10)
	var friendly_min: int = _band_min_attitude(gd, "friendly", 30)
	var cash_max: int = _MarketEval.npc_cash_max(gd, db, npc)
	var build_sig: String = _MarketEval.npc_build_sig(gd, db, npc)
	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var boot_cap_frac: float = float(app_cfg.get("barter_boot_cap_frac", 0.30))

	if att < warm_min:
		return {
			"ok": true,
			"valid": false,
			"reason": "attitude_too_low",
			"code": "attitude_too_low",
			"message": "%s requires at least Warm attitude (%d) for Tier-2 Barter." % [str(npc.get("name", npc_id)), warm_min],
			"npc_id": npc_id,
			"npc_name": str(npc.get("name", npc_id)),
			"attitude": att,
			"band": band,
			"npc_build_sig": build_sig,
			"cash_max": cash_max,
			"v_npc_received": 0,
			"v_npc_ask_total": 0,
			"npc_boot_max": 0,
			"player_boot_max": maxi(0, player.linh_thach),
			"balance_delta": 0,
			"will_accept_no_boot": false,
			"player_items": [],
			"npc_items": [],
			"warnings": [],
			"cache_hits": 0,
			"mirror_fights_run": 0,
			"max_fight_ms": 0.0,
		}

	var items := ItemFactory.new(gd)
	var mkt := Market.new(gd, db, items)
	var equipped_npc: Array = Array(npc.get("equipped", []))

	var p_seen: Dictionary = {}
	var n_seen: Dictionary = {}
	var p_rows: Array = []
	var n_rows: Array = []
	var warnings: Array[String] = []
	var v_npc_received: int = 0
	var v_npc_ask_total: int = 0
	var vstate := {"valid": true, "reason": "", "message": ""}
	var cache_hits: int = 0
	var mirror_fights_run: int = 0
	var max_fight_ms: float = 0.0

	var set_invalid := func(rsn: String, msg: String) -> void:
		if bool(vstate["valid"]):
			vstate["valid"] = false
			vstate["reason"] = rsn
			vstate["message"] = msg

	for pid_v in player_ids:
		var pid: String = str(pid_v)
		if pid == "" or p_seen.has(pid):
			set_invalid.call("duplicate_item", "Duplicate player item id %s." % pid)
			continue
		p_seen[pid] = true
		var vchk: Dictionary = mkt.validate_outbound_item(player, player.location_id, pid, false)
		if not bool(vchk.ok):
			set_invalid.call(str(vchk.reason), str(vchk.message))
			continue
		var item: Dictionary = vchk.item as Dictionary
		if _is_destroyed(item):
			set_invalid.call("not_owned", "That item is no longer available.")
			continue
		if Market.is_npc_trade_banned(item):
			set_invalid.call("npc_trade_banned", "That item cannot be bartered.")
			continue
		if mkt.is_forbidden_manual_here(item, player.location_id):
			set_invalid.call("forbidden_sect_manual", "Forbidden sect manual — cannot be bartered inside owner territory.")
			continue
		if not _MarketAppraisal.is_non_fungible(gd, item):
			set_invalid.call("not_tier2", "%s is a Tier-1 item; use Spare Goods trade instead." % str(item.get("name", pid)))
			continue

		var ev: Dictionary
		var ckey: String = "%s|%s" % [cache_prefix, pid] if cache_prefix != "" else ""
		if ckey != "" and item_cache.has(ckey):
			ev = (item_cache[ckey] as Dictionary).duplicate(true)
			cache_hits += 1
		else:
			ev = _MarketEval.evaluate_item(gd, db, npc, item, "barter", s_abs, game_seed, player.id, builds, false)
			if ckey != "":
				item_cache[ckey] = ev.duplicate(true)
			var m_info: Variant = ev.get("mirror", null)
			if m_info is Dictionary and not (m_info as Dictionary).is_empty():
				mirror_fights_run += int((m_info as Dictionary).get("n_mirror", 0))
				max_fight_ms = maxf(max_fight_ms, float((m_info as Dictionary).get("max_fight_ms", 0.0)))

		var is_nat: bool = bool(vchk.get("is_natal", false))
		var is_forb_out: bool = str(item.get("sect_owner_id", "")) != "" and not mkt.is_forbidden_manual_here(item, player.location_id)
		if is_nat and not warnings.has("natal_treasure"):
			warnings.append("natal_treasure")
		if is_forb_out and not warnings.has("forbidden_leak"):
			warnings.append("forbidden_leak")
		ev["will_split"] = int(item.get("qty", 1)) > 1
		ev["is_natal"] = is_nat
		ev["natal_seasons"] = int(vchk.get("natal_seasons", 0))
		ev["is_forbidden_outside"] = is_forb_out
		ev["weight_unit"] = Market.item_weight_unit(gd, item)
		v_npc_received += int(ev.get("v_npc", 0))
		p_rows.append(ev)

	for nid_v in npc_ids:
		var nid: String = str(nid_v)
		if nid == "" or n_seen.has(nid):
			set_invalid.call("duplicate_item", "Duplicate NPC item id %s." % nid)
			continue
		n_seen[nid] = true
		var n_item: Dictionary = db.get_record("items", nid)
		if n_item.is_empty() or _is_destroyed(n_item) or str(n_item.get("owner_id", "")) != npc_id:
			set_invalid.call("npc_item_unavailable", "%s does not hold %s." % [str(npc.get("name", npc_id)), nid])
			continue
		if equipped_npc.has(nid):
			set_invalid.call("npc_equipped_item", "%s will not trade equipped gear (#30 Rule 9)." % str(npc.get("name", npc_id)))
			continue
		if bool(n_item.get("bound", false)) or bool(n_item.get("reserved", false)) or bool(n_item.get("consigned", false)):
			set_invalid.call("npc_item_unavailable", "%s cannot trade %s." % [str(npc.get("name", npc_id)), str(n_item.get("name", nid))])
			continue
		if Market.is_npc_trade_banned(n_item):
			set_invalid.call("npc_trade_banned", "That item cannot be bartered.")
			continue
		if bool(n_item.get("is_phu_bao", false)) and int(n_item.get("charges", 0)) <= 0:
			set_invalid.call("spent_phu_bao", "Spent Phù Bảo cannot be bartered.")
			continue
		if not _MarketAppraisal.is_non_fungible(gd, n_item):
			set_invalid.call("not_tier2", "%s is a Tier-1 item; use Spare Goods trade instead." % str(n_item.get("name", nid)))
			continue
		var is_named_or_uniq: bool = _is_named_or_unique(gd, n_item)
		if is_named_or_uniq and att < friendly_min:
			set_invalid.call("attitude_too_low", "%s requires Friendly attitude (%d) to barter named or unique treasures." % [str(npc.get("name", npc_id)), friendly_min])
			continue
		var ask_info: Dictionary = _MarketEval.npc_surplus_ask(gd, n_item)
		v_npc_ask_total += int(ask_info.v_ask)
		n_rows.append({
			"item_id": nid,
			"item_name": str(n_item.get("name", nid)),
			"kind": str(n_item.get("kind", "")),
			"v_appraised": int(ask_info.v_appraised),
			"v_ask": int(ask_info.v_ask),
			"ask_mult": float(ask_info.ask_mult),
			"breakdown": (ask_info.breakdown as Dictionary).duplicate(true),
			"is_unique": _is_unique(gd, n_item),
			"is_named": str(n_item.get("named", "")) != "",
			"is_named_or_unique": is_named_or_uniq,
			"will_split": int(n_item.get("qty", 1)) > 1,
			"market_bought_note": str(n_item.get("kind", "")) == "cong_phap",
			"weight_unit": Market.item_weight_unit(gd, n_item),
		})

	if p_rows.is_empty() and n_rows.is_empty() and bool(vstate["valid"]):
		set_invalid.call("empty_barter", "Select at least one Tier-2 item to barter.")

	var valid: bool = bool(vstate["valid"])
	var first_reason: String = str(vstate["reason"])
	var first_message: String = str(vstate["message"])
	var boot_share_cap: int = int(floor(boot_cap_frac * float(v_npc_received)))
	var npc_boot_max: int = mini(cash_max, boot_share_cap)
	var player_boot_max: int = maxi(0, player.linh_thach)
	var balance_delta: int = v_npc_received - v_npc_ask_total
	var cargo_check: Dictionary = _check_post_barter_cargo(gd, db, player.id, player_ids, npc_ids)

	return {
		"ok": true,
		"valid": valid,
		"reason": first_reason,
		"code": first_reason,
		"message": first_message,
		"npc_id": npc_id,
		"npc_name": str(npc.get("name", npc_id)),
		"attitude": att,
		"band": band,
		"npc_build_sig": build_sig,
		"cash_max": cash_max,
		"v_npc_received": v_npc_received,
		"v_npc_ask_total": v_npc_ask_total,
		"npc_boot_share_cap": boot_share_cap,
		"npc_boot_max": npc_boot_max,
		"player_boot_max": player_boot_max,
		"balance_delta": balance_delta,
		"will_accept_no_boot": valid and (v_npc_received >= v_npc_ask_total),
		"cargo_ok": bool(cargo_check.ok),
		"post_cargo_weight": int(cargo_check.post_weight),
		"post_cargo_capacity": int(cargo_check.post_capacity),
		"player_items": p_rows,
		"npc_items": n_rows,
		"warnings": warnings,
		"cache_hits": cache_hits,
		"mirror_fights_run": mirror_fights_run,
		"max_fight_ms": max_fight_ms,
	}


## Atomically validates and commits a Tier-2 Direct NPC Barter exchange with bidirectional boot
## (`boot_dir` in `["", "none", "player_to_npc", "player", "npc_to_player", "npc"]`, `boot_amt >= 0`;
## market.md Rule 10 Ch. 2B, Formula F7, AC-MK-13b).
##
## Guarantees Formula H exact integer conservation (`gap == 0`), atomic `qty == 1` splitting,
## `AC-TG-45` cargo cap, `origin_market` preservation, `market_bought: true` on received `cong_phap`,
## NPC auto-equip iff `g_eval > 0.0 and fit_raw >= 0.0`, Natal bond clear, and F16 leak arming.
static func commit_barter(
	gd: GameData,
	db: WorldDB,
	player: Character,
	npc_id: String,
	player_ids: Array,
	npc_ids: Array,
	boot_dir: String,
	boot_amt: int,
	year: int,
	season: int,
	game_seed: int,
	confirmed: Variant = true,
	builds: BuildGenerator = null
) -> Dictionary:
	if boot_amt < 0:
		return {"ok": false, "reason": "invalid_boot", "code": "invalid_boot", "message": "Boot amount cannot be negative."}
	var norm_dir: String = boot_dir.strip_edges().to_lower()
	var player_boot: int = 0
	var npc_boot: int = 0
	if boot_amt > 0:
		if norm_dir == "player_to_npc" or norm_dir == "player":
			player_boot = boot_amt
		elif norm_dir == "npc_to_player" or norm_dir == "npc":
			npc_boot = boot_amt
		else:
			return {"ok": false, "reason": "invalid_boot_dir", "code": "invalid_boot_dir", "message": "Specify boot direction 'player_to_npc' or 'npc_to_player'."}

	var spy: int = maxi(1, int(gd.cultivation_rules().get("seasons_per_year", 4))) if gd != null else 4
	var s_abs: int = year * spy + season
	var ap: Dictionary = appraise_barter(gd, db, player, npc_id, player_ids, npc_ids, s_abs, game_seed, builds)
	if not bool(ap.get("valid", false)):
		return {
			"ok": false,
			"reason": str(ap.get("reason", "invalid_barter")),
			"code": str(ap.get("code", ap.get("reason", "invalid_barter"))),
			"message": str(ap.get("message", "Barter proposal is not valid.")),
			"appraisal": ap,
		}

	if player_boot > player.linh_thach:
		return {
			"ok": false,
			"reason": "insufficient_stones",
			"code": "insufficient_stones",
			"message": "You offered %d linh thạch boot but only have %d." % [player_boot, player.linh_thach],
			"appraisal": ap,
		}
	var boot_share_cap: int = int(ap.get("npc_boot_share_cap", 0))
	var cash_max: int = int(ap.get("cash_max", 0))
	if npc_boot > boot_share_cap:
		return {
			"ok": false,
			"reason": "npc_boot_exceeds_cap",
			"code": "npc_boot_exceeds_cap",
			"message": "NPC cash boot (%d) exceeds 30%% cap (%d) of received valuation." % [npc_boot, boot_share_cap],
			"appraisal": ap,
		}
	if npc_boot > cash_max:
		return {
			"ok": false,
			"reason": "npc_insufficient_stones",
			"code": "npc_insufficient_stones",
			"message": "%s only has %d disposable linh thạch available for boot." % [str(ap.npc_name), cash_max],
			"appraisal": ap,
		}

	var v_recv: int = int(ap.get("v_npc_received", 0))
	var v_ask: int = int(ap.get("v_npc_ask_total", 0))
	if v_recv + player_boot < v_ask + npc_boot:
		var shortfall: int = (v_ask + npc_boot) - (v_recv + player_boot)
		return {
			"ok": false,
			"reason": "insufficient_offer",
			"code": "insufficient_offer",
			"shortfall": shortfall,
			"message": "%s refuses: offer is short by %d linh thạch." % [str(ap.npc_name), shortfall],
			"appraisal": ap,
		}

	if not bool(ap.get("cargo_ok", true)):
		return {
			"ok": false,
			"reason": "cargo_full",
			"code": "cargo_full",
			"post_cargo_weight": int(ap.get("post_cargo_weight", 0)),
			"post_cargo_capacity": int(ap.get("post_cargo_capacity", 0)),
			"message": "Not enough carry capacity for the bartered items.",
			"appraisal": ap,
		}

	var warnings: Array = Array(ap.get("warnings", []))
	if not warnings.is_empty():
		var missing: Array[String] = _missing_confirmations(warnings, confirmed)
		if not missing.is_empty():
			return {
				"ok": false,
				"needs_confirm": true,
				"reason": missing[0],
				"code": missing[0],
				"warnings": warnings.duplicate(),
				"missing_confirmations": missing,
				"message": "Confirm Tier-2 Barter warnings (%s)." % ", ".join(missing),
				"appraisal": ap,
			}

	# --- Atomic Commit Phase ---
	var npc: Dictionary = db.get_record("people", npc_id)
	var items := ItemFactory.new(gd)
	var mkt := Market.new(gd, db, items)

	if player_boot > 0:
		var moved_p: float = MoneyLedger.new(db, player).transfer(MoneyLedger.PLAYER, "npc:" + npc_id, float(player_boot), "npc_barter")
		if int(moved_p) < player_boot:
			return {"ok": false, "reason": "insufficient_stones", "code": "insufficient_stones", "message": "Could not settle player boot."}
	elif npc_boot > 0:
		var moved_n: float = MoneyLedger.new(db, player).transfer("npc:" + npc_id, MoneyLedger.PLAYER, float(npc_boot), "npc_barter")
		if int(moved_n) < npc_boot:
			return {"ok": false, "reason": "npc_insufficient_stones", "code": "npc_insufficient_stones", "message": "Could not settle NPC boot."}

	var given_ids: Array[String] = []
	var received_ids: Array[String] = []
	var npc_equipped_ids: Array[String] = []
	var leak_ids: Array[String] = []
	var sync_events: Array = []

	# 1. Player -> NPC transfers (qty == 1 split, origin_market preserved, F16 leak, conditional NPC equip).
	for pe_v in Array(ap.get("player_items", [])):
		var pe: Dictionary = pe_v as Dictionary
		var src_id: String = str(pe.get("item_id", ""))
		var src_it: Dictionary = db.get_record("items", src_id)
		var unit_it: Dictionary = _MarketAppraisal.split_single_unit(db, src_it)
		var unit_id: String = str(unit_it.get("id", src_id))
		var was_split: bool = (unit_id != src_id)
		var iname: String = str(unit_it.get("name", unit_id))

		db.set_owner(unit_it, npc_id)
		given_ids.append(unit_id)

		if not was_split:
			mkt.clear_natal_on_voluntary_outbound(player, unit_id)
		if str(unit_it.get("kind", "")) == "talisman":
			sync_events.append_array(Array(Talismans.sync_slotted_loadout(db, player, [unit_id]).get("events", [])))

		if bool(pe.get("is_forbidden_outside", false)):
			var owner_sect_id: String = str(unit_it.get("sect_owner_id", ""))
			var lid: String = _MarketPavilion.arm_manual_leak(
				gd, db, owner_sect_id, player.id, npc_id, player.location_id,
				unit_id, iname, year, season, "barter"
			)
			if lid != "":
				leak_ids.append(lid)

		# NPC equips won artifact iff g_eval > 0.0 and fit_raw >= 0.0 (market.md Rule 11 & Edge Cases).
		if str(unit_it.get("kind", "")) == "artifact" and float(pe.get("g_eval", 0.0)) > 0.0 and float(pe.get("fit_raw", -1.0)) >= 0.0:
			var eq: Array = Array(npc.get("equipped", [])).duplicate()
			var eslots: Dictionary = Dictionary(npc.get("equip_slots", {})).duplicate()
			var disp_id: String = str(pe.get("displaced_id", ""))
			var planned_slot: String = str(pe.get("target_slot", ""))
			var sim_npc: Character = Character.from_dict(npc)
			if disp_id != "" and sim_npc.equipped.has(disp_id):
				sim_npc.equipped.erase(disp_id)
				sim_npc.equip_slots.erase(disp_id)
			var sim_tree: DaoDoTree = builds.dao_do_tree() if builds != null else null
			var sim_sh: StatSheet = StatSheet.build_combat(sim_npc, gd, db, sim_tree)
			var resolved_slot: String = ""
			if planned_slot != "":
				resolved_slot = EquipSlots.slot_for(sim_npc, gd, db, sim_sh, unit_it, planned_slot, true)
			if resolved_slot == "":
				resolved_slot = EquipSlots.slot_for(sim_npc, gd, db, sim_sh, unit_it, "", true)
			if resolved_slot != "":
				if disp_id != "" and eq.has(disp_id):
					eq.erase(disp_id)
					eslots.erase(disp_id)
				if not eq.has(unit_id):
					eq.append(unit_id)
				eslots[unit_id] = resolved_slot
				npc["equipped"] = eq
				npc["equip_slots"] = eslots
				db.put("people", npc)
				npc_equipped_ids.append(unit_id)

	# 2. NPC -> Player transfers (qty == 1 split, origin_market preserved, market_bought on cong_phap).
	for ne_v in Array(ap.get("npc_items", [])):
		var ne: Dictionary = ne_v as Dictionary
		var src_nid: String = str(ne.get("item_id", ""))
		var src_nit: Dictionary = db.get_record("items", src_nid)
		var unit_nit: Dictionary = _MarketAppraisal.split_single_unit(db, src_nit)
		var unit_nid: String = str(unit_nit.get("id", src_nid))

		if str(unit_nit.get("kind", "")) == "cong_phap":
			unit_nit["market_bought"] = true

		if ItemFactory.is_stackable(unit_nit):
			db.remove("items", unit_nid)
			unit_nit.erase("id")
			var merged_id: String = mkt.add_or_merge(player, unit_nit)
			received_ids.append(merged_id)
		else:
			db.set_owner(unit_nit, player.id)
			received_ids.append(unit_nid)

	return {
		"ok": true,
		"reason": "",
		"code": "",
		"npc_id": npc_id,
		"npc_name": str(npc.get("name", npc_id)),
		"given_ids": given_ids,
		"received_ids": received_ids,
		"npc_equipped_ids": npc_equipped_ids,
		"player_boot": player_boot,
		"npc_boot": npc_boot,
		"v_npc_received": v_recv,
		"v_npc_ask_total": v_ask,
		"leak_ids": leak_ids,
		"leak_armed": not leak_ids.is_empty(),
		"sync_events": sync_events,
		"message": "Completed Tier-2 Barter with %s." % str(npc.get("name", npc_id)),
	}


# --- Internal Helpers -------------------------------------------------------------

static func _invalid_appraisal(rsn: String, msg: String) -> Dictionary:
	return {
		"ok": true,
		"valid": false,
		"reason": rsn,
		"code": rsn,
		"message": msg,
		"npc_id": "",
		"npc_name": "",
		"attitude": 0,
		"band": "neutral",
		"npc_build_sig": "",
		"cash_max": 0,
		"v_npc_received": 0,
		"v_npc_ask_total": 0,
		"npc_boot_share_cap": 0,
		"npc_boot_max": 0,
		"player_boot_max": 0,
		"balance_delta": 0,
		"will_accept_no_boot": false,
		"cargo_ok": false,
		"post_cargo_weight": 0,
		"post_cargo_capacity": 0,
		"player_items": [],
		"npc_items": [],
		"warnings": [],
		"cache_hits": 0,
		"mirror_fights_run": 0,
		"max_fight_ms": 0.0,
	}


static func _band_min_attitude(gd: GameData, band_name: String, fallback: int) -> int:
	if gd == null:
		return fallback
	var bands: Array = Array(InteractionRules.knobs(gd).get("attitude_bands", []))
	for entry in bands:
		if entry is Array and (entry as Array).size() >= 2 and str((entry as Array)[1]) == band_name:
			return int((entry as Array)[0])
	return fallback


static func _is_destroyed(item: Dictionary) -> bool:
	if item.is_empty():
		return true
	if not item.has("destroyed_year"):
		return false
	var dy: Variant = item.get("destroyed_year", null)
	return dy != null and int(dy) >= 0


static func _is_unique(gd: GameData, item: Dictionary) -> bool:
	if bool(item.get("unique", false)):
		return true
	var nid: String = str(item.get("named", ""))
	if nid == "" or gd == null:
		return false
	var tpl: Dictionary = gd.named_item(nid)
	if tpl.is_empty():
		return false
	if bool(tpl.get("unique", false)):
		return true
	var named_cfg: Dictionary = gd.artifacts_file().get("named", {})
	var offset: int = int(named_cfg.get("rarity_offset", 1))
	var uniq_min: int = int(named_cfg.get("unique_rarity_min", 5))
	return int(tpl.get("grade", 0)) + offset >= uniq_min


static func _is_named_or_unique(gd: GameData, item: Dictionary) -> bool:
	return _is_unique(gd, item) or str(item.get("named", "")) != ""


static func _check_post_barter_cargo(
	gd: GameData,
	db: WorldDB,
	player_id: String,
	player_ids: Array,
	npc_ids: Array
) -> Dictionary:
	var out_set: Dictionary = {}
	var out_w: int = 0
	for pid_v in player_ids:
		var pid: String = str(pid_v)
		out_set[pid] = true
		var pit: Dictionary = db.get_record("items", pid)
		if not pit.is_empty():
			out_w += Market.item_weight_unit(gd, pit)
	var in_w: int = 0
	var in_storage_cap: int = 0
	var app_cfg: Dictionary = _MarketAppraisal.config(gd)
	var base_cap: int = int(app_cfg.get("base_cargo_capacity", 30))
	var caps_by_r: Array = Array(app_cfg.get("storage_capacity_by_rarity", [150, 400, 1000, 2500, 6000, 15000]))
	for nid_v in npc_ids:
		var nit: Dictionary = db.get_record("items", str(nid_v))
		if nit.is_empty():
			continue
		in_w += Market.item_weight_unit(gd, nit)
		if str(nit.get("kind", "")) == "storage":
			var r: int = clampi(int(nit.get("rarity", 1)), 1, maxi(1, caps_by_r.size()))
			var def_c: int = int(caps_by_r[r - 1]) if not caps_by_r.is_empty() else 150
			in_storage_cap = maxi(in_storage_cap, int(nit.get("capacity", def_c)))

	var cur_w: int = Market.cargo_weight(gd, db, player_id)
	var post_w: int = maxi(0, cur_w - out_w + in_w)
	var post_cap: int = maxi(base_cap, in_storage_cap)
	for own in db.items_of(player_id):
		if str(own.get("kind", "")) != "storage":
			continue
		var oid: String = str(own.get("id", ""))
		if out_set.has(oid) and int(own.get("qty", 1)) <= 1:
			continue
		var r: int = clampi(int(own.get("rarity", 1)), 1, maxi(1, caps_by_r.size()))
		var def_c: int = int(caps_by_r[r - 1]) if not caps_by_r.is_empty() else 150
		post_cap = maxi(post_cap, int(own.get("capacity", def_c)))
	var ok: bool = (in_w <= 0) or (post_w <= post_cap)
	return {"ok": ok, "post_weight": post_w, "post_capacity": post_cap}


static func _missing_confirmations(warnings: Array, confirmed: Variant) -> Array[String]:
	if confirmed is bool:
		if bool(confirmed):
			return []
		var all_w: Array[String] = []
		for w_v in warnings:
			all_w.append(str(w_v))
		return all_w
	if confirmed is Dictionary:
		var cd: Dictionary = confirmed as Dictionary
		if bool(cd.get("confirmed", false)) or bool(cd.get("confirm_all", false)):
			return []
		var missing: Array[String] = []
		for w_v in warnings:
			var w: String = str(w_v)
			match w:
				"natal_treasure":
					if not bool(cd.get("confirm_natal", false)):
						missing.append(w)
				"forbidden_leak":
					if not bool(cd.get("confirm_forbidden_leak", false)):
						missing.append(w)
				_:
					missing.append(w)
		return missing
	return []
