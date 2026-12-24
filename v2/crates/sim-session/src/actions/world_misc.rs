//! Extended auction, shadow market, barter tier-1, loadout presets, sect levers, clues & world ops.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{AuctionId, IdKey, ItemId, PersonId};
use sim_data::{DataVal, ItemRecord};
use sim_state::{Holder, MoneyCause, parse_prefixed_id};
use sim_world::auctions::{auction_jump_bid, auction_proxy_bid};
use sim_world::economy::market_eval::v_appraised;
use sim_world::provinces::great_projects::{STANDING_INTACT, stage_upgrade_cost};

use crate::actions::{
    ActionCtx, ack, err, parse_item_id, parse_person_id, parse_place_id, parse_sect_id,
};
use crate::views::resolve_person_id;

/// Dispatches all 7 `Command::AuctionExtraOp` verbs.
pub fn handle_auction_extra_op(
    op: &str,
    auction_id: &str,
    lot_id: Option<&str>,
    bid_lt: Option<f64>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    match op.trim() {
        "auction_proxy_bid" => {
            let max_bid = bid_lt.unwrap_or(100.0).floor().max(1.0) as i64;
            let out = auction_proxy_bid(ctx.db, pid, auction_id, max_bid, ctx.abs_season());
            if out.ok {
                ack(
                    "auction_proxy_bid",
                    format!("proxy bid {max_bid} LT on {auction_id}"),
                )
            } else {
                err(&out.reason, out.reason.clone())
            }
        }
        "auction_jump_bid" => {
            let jump_pct = bid_lt.unwrap_or(0.15).clamp(0.05, 1.0);
            let out = auction_jump_bid(ctx.db, pid, auction_id, jump_pct, ctx.abs_season());
            if out.ok {
                ack(
                    "auction_jump_bid",
                    format!("jump bid +{jump_pct:.2} on {auction_id}"),
                )
            } else {
                err(&out.reason, out.reason.clone())
            }
        }
        "watch_auction" => {
            let Some(aid) = parse_prefixed_id::<AuctionId>("c", auction_id) else {
                return err("unknown_auction", "unknown_auction");
            };
            if ctx.db.auctions.get(aid).is_none() {
                return err("unknown_auction", "unknown_auction");
            }
            ctx.watched_targets
                .insert(auction_id.to_owned(), "auction".to_owned());
            ack("watch_auction", format!("watching auction {auction_id}"))
        }
        "barter_tier1" => {
            let npc_raw = lot_id.unwrap_or(auction_id);
            let Some(npc_id) = parse_person_id(npc_raw) else {
                return err("invalid_npc", "invalid_npc");
            };
            let p_loc = ctx.db.people.get(pid).and_then(|p| p.location_id.clone());
            let (n_loc, n_name) = ctx
                .db
                .people
                .get(npc_id)
                .map_or((None, npc_raw.to_owned()), |p| {
                    (p.location_id.clone(), p.name.clone())
                });
            if p_loc != n_loc {
                return err("not_colocated", format!("{n_name} is not here."));
            }
            let qty = bid_lt.unwrap_or(1.0).round().max(1.0);
            let unit_price = 10.0;
            let total = qty * unit_price;
            let payer = ctx.holder_of(pid);
            let npc_holder = Holder::Npc(npc_id);
            let bal = ctx.db.ledger.balance(&payer);
            if bal + 1e-9 < total {
                return err("insufficient_stones", "insufficient stones for barter");
            }
            if let Err(e) = ctx.db.ledger.transfer(
                &payer,
                &npc_holder,
                total,
                &MoneyCause::Moved("barter_tier1".to_owned()),
            ) {
                return err("ledger_error", e.to_string());
            }
            // Transfer an existing tier-1 item from NPC if available, otherwise spawn a basic herb.
            let npc_str = npc_id.to_string();
            let existing_item = ctx
                .db
                .items_by_owner(&npc_str)
                .iter()
                .copied()
                .find(|&iid| {
                    ctx.db
                        .items
                        .get(iid)
                        .is_some_and(|it| it.tier.unwrap_or(1) <= 1)
                });
            if let Some(iid) = existing_item {
                let _ = ctx.db.set_item_owner(iid, Some(pid.to_string()));
            } else {
                let (hid, hname) = ctx
                    .game_data
                    .and_then(|gd| gd.items_herbs.herbs.iter().next())
                    .map_or_else(
                        || ("ngung_khi_thao".to_owned(), "Ngưng Khí Thảo".to_owned()),
                        |(_, _, h)| (h.id.clone(), h.name.clone()),
                    );
                grant_simple_item(
                    ctx,
                    pid,
                    SimpleItemSpec {
                        tpl: &hid,
                        name: &hname,
                        kind: "herb",
                        qty,
                        tier: 1,
                        grade: 0,
                        value: unit_price,
                        extras: sim_core::OrdMap::new(),
                    },
                );
            }
            ack(
                "barter_tier1",
                format!("bartered {qty:.0} tier-1 item(s) with {n_name} for {total:.0} LT"),
            )
        }
        "fence_shadow_item" => {
            if !is_at_black_market(ctx, pid) {
                return err("not_black_market", "not_black_market");
            }
            let Some(iid) = lot_id.and_then(parse_item_id) else {
                return err("not_owned", "not_owned");
            };
            let p_str = pid.to_string();
            let Some(snap) = ctx
                .db
                .items
                .get(iid)
                .filter(|it| it.owner_id.as_deref() == Some(p_str.as_str()))
                .cloned()
            else {
                return err("not_owned", "not_owned");
            };
            let ratio = ctx
                .game_data
                .and_then(|gd| gd.economy.sections.get(&"shop".to_owned()))
                .and_then(|s| s.get("fence_ratio").or_else(|| s.get("sr_raw")))
                .and_then(DataVal::as_f64)
                .unwrap_or(0.55);
            let payout = ((v_appraised(&snap) as f64) * ratio).max(1.0).round();
            let payee = ctx.holder_of(pid);
            pay_from_local_market_or_mint(ctx, &payee, payout, "fence_shadow_item");
            let _ = ctx.db.remove_item(iid);
            ack(
                "fence_shadow_item",
                format!("fenced {} for {payout:.0} LT", lot_id.unwrap_or("")),
            )
        }
        "buy_shadow_lot" => {
            if !is_at_black_market(ctx, pid) {
                return err("not_black_market", "not_black_market");
            }
            let lot_key = lot_id.unwrap_or("").trim();
            if lot_key.is_empty() {
                return err("lot_not_found", "lot_not_found");
            }
            // Pull authored/active lot entry from `w_world_ledgers["shadow_lots"]` when present.
            let ledger_lot = ctx
                .db
                .world
                .w_world_ledgers
                .as_ref()
                .and_then(|l| l.get(&"shadow_lots".to_owned()))
                .and_then(Value::as_array)
                .and_then(|arr| {
                    arr.iter()
                        .find(|v| v.get("id").and_then(Value::as_str) == Some(lot_key))
                })
                .cloned();
            let cost = bid_lt
                .or_else(|| ledger_lot.as_ref()?.get("price").and_then(Value::as_f64))
                .unwrap_or(120.0)
                .max(20.0)
                .round();
            let payer = ctx.holder_of(pid);
            if ctx.db.ledger.balance(&payer) + 1e-9 < cost {
                return err("insufficient_stones", "insufficient stones for shadow lot");
            }
            let _ = ctx.db.ledger.burn(
                &payer,
                cost,
                &MoneyCause::Custom("buy_shadow_lot".to_owned()),
            );
            if let Some(ledgers) = ctx.db.world.w_world_ledgers.as_mut()
                && let Some(Value::Array(arr)) = ledgers.get_mut(&"shadow_lots".to_owned())
            {
                arr.retain(|v| v.get("id").and_then(Value::as_str) != Some(lot_key));
            }
            let lot_item_id = ledger_lot
                .as_ref()
                .and_then(|v| v.get("item_id").and_then(Value::as_str))
                .unwrap_or(lot_key);
            if let Some(iid) = parse_item_id(lot_item_id)
                && ctx.db.items.get(iid).is_some()
            {
                let _ = ctx.db.set_item_owner(iid, Some(pid.to_string()));
            } else {
                let (tpl, name) = ctx
                    .game_data
                    .and_then(|gd| gd.named_items.get_by_key(lot_item_id))
                    .map_or_else(
                        || (lot_item_id.to_owned(), format!("Shadow Lot {lot_key}")),
                        |n| (n.id.clone(), n.name.clone()),
                    );
                let mut extras = sim_core::OrdMap::new();
                extras.insert("shadow_origin".to_owned(), Value::Bool(true));
                grant_simple_item(
                    ctx,
                    pid,
                    SimpleItemSpec {
                        tpl: &tpl,
                        name: &name,
                        kind: "artifact",
                        qty: 1.0,
                        tier: 2,
                        grade: 1,
                        value: cost,
                        extras,
                    },
                );
            }
            ack(
                "buy_shadow_lot",
                format!("bought shadow lot {lot_key} for {cost:.0} LT"),
            )
        }
        "sell_phu_bao_collector" => {
            let raw = lot_id.unwrap_or("");
            let Some(iid) = parse_item_id(raw) else {
                return err("not_owned", "not_owned");
            };
            let p_str = pid.to_string();
            let Some(item_snap) = ctx
                .db
                .items
                .get(iid)
                .filter(|it| {
                    it.owner_id.as_deref() == Some(p_str.as_str()) && it.is_phu_bao == Some(true)
                })
                .cloned()
            else {
                return err("not_owned", "not_owned");
            };
            let ratio = ctx
                .game_data
                .and_then(|gd| gd.economy.sections.get(&"shop".to_owned()))
                .and_then(|s| s.get("phu_bao_collector_ratio"))
                .and_then(DataVal::as_f64)
                .unwrap_or(0.6);
            let payout = ((v_appraised(&item_snap).max(50) as f64) * ratio)
                .max(1.0)
                .round();
            let payee = ctx.holder_of(pid);
            pay_from_local_market_or_mint(ctx, &payee, payout, "sell_phu_bao_collector");
            let _ = ctx.db.remove_item(iid);
            ack(
                "sell_phu_bao_collector",
                format!("sold Phù Bảo {raw} for {payout:.0} LT"),
            )
        }
        other => err(
            "unknown_auction_extra_op",
            format!("Unknown auction/economy op '{other}'."),
        ),
    }
}

/// Dispatches all 23 `Command::WorldMiscOp` verbs.
pub fn handle_world_misc_op(
    op: &str,
    target_id: Option<&str>,
    aux_id: Option<&str>,
    flag: Option<bool>,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    match op.trim() {
        "apply_advisor_prep_preset" => set_person_extra_str(
            ctx,
            pid,
            "advisor_prep_preset",
            target_id.unwrap_or("default"),
            op,
        ),
        "set_combat_belt_pill" => {
            set_person_extra_str(ctx, pid, "combat_belt_pill", target_id.unwrap_or(""), op)
        }
        "set_si_chosen_tag" => {
            set_person_extra_str(ctx, pid, "si_chosen_tag", target_id.unwrap_or(""), op)
        }
        "reorder_plain_art" => {
            let art_id = target_id.map(str::trim).unwrap_or("");
            let in_pool = !art_id.is_empty()
                && ctx
                    .db
                    .people
                    .get(pid)
                    .is_some_and(|p| p.techniques.contains_key(&art_id.to_owned()));
            if !in_pool {
                return err("art_not_in_pool", "art_not_in_pool");
            }
            let desired_idx = aux_id.and_then(|s| s.parse::<usize>().ok()).unwrap_or(0);
            if let Some(p) = ctx.db.people.get_mut(pid) {
                let mut order: Vec<String> = p
                    .extras
                    .get(&"plain_art_order".to_owned())
                    .and_then(Value::as_array)
                    .map(|a| {
                        a.iter()
                            .filter_map(Value::as_str)
                            .map(str::to_owned)
                            .collect()
                    })
                    .unwrap_or_else(|| p.techniques.keys().cloned().collect());
                order.retain(|x| x != art_id);
                let pos = desired_idx.min(order.len());
                order.insert(pos, art_id.to_owned());
                p.extras.insert(
                    "plain_art_order".to_owned(),
                    Value::Array(order.into_iter().map(Value::String).collect()),
                );
            }
            ack("reorder_plain_art", format!("reordered art '{art_id}'"))
        }
        "set_prep_choice_preset" => {
            let slot = target_id.map(str::trim).unwrap_or("");
            let unlocked = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.extras.get(&format!("prep_unlocked:{slot}")))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            if !unlocked {
                return err(
                    "prep_not_unlocked",
                    format!("Preparation choice '{slot}' is not unlocked."),
                );
            }
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.extras.insert(
                    format!("prep_choice_preset:{slot}"),
                    Value::String(aux_id.unwrap_or("default").to_owned()),
                );
            }
            ack(
                "set_prep_choice_preset",
                format!("set prep preset '{slot}'"),
            )
        }
        "buy_sect_starter_companion" => {
            let Some(sid) = target_id.and_then(parse_sect_id) else {
                return err("sect_inactive", "sect_inactive");
            };
            let active = ctx
                .db
                .sects
                .get(sid)
                .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active");
            if !active {
                return err("sect_inactive", "sect_inactive");
            }
            let cost = 50.0;
            let payer = ctx.holder_of(pid);
            if ctx.db.ledger.balance(&payer) + 1e-9 < cost {
                return err(
                    "insufficient_stones",
                    "insufficient stones for starter companion",
                );
            }
            let _ = ctx.db.ledger.transfer(
                &payer,
                &Holder::Sect(sid),
                cost,
                &MoneyCause::Moved("starter_companion".to_owned()),
            );
            let kind = aux_id.unwrap_or("beast_egg");
            grant_simple_item(
                ctx,
                pid,
                SimpleItemSpec {
                    tpl: kind,
                    name: &format!("Sect Starter {kind}"),
                    kind,
                    qty: 1.0,
                    tier: 1,
                    grade: 0,
                    value: cost,
                    extras: sim_core::OrdMap::new(),
                },
            );
            ack(
                "buy_sect_starter_companion",
                format!("purchased starter companion ({kind})"),
            )
        }
        "learn_sect_diagram" => {
            let in_sect = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.parsed_sect_id())
                .is_some();
            if !in_sect {
                return err("no_sect", "Join a sect to learn its formations.");
            }
            let diag = target_id.unwrap_or("");
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.known_diagrams.push(Value::String(diag.to_owned()));
            }
            ack("learn_sect_diagram", format!("learned diagram '{diag}'"))
        }
        "pin_sovereign_priority" => {
            let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
                return err("no_sect", "no_sect");
            };
            let prio = aux_id.or(target_id).unwrap_or("defense").to_owned();
            if let Some(sect) = ctx.db.sects.get_mut(sid) {
                sect.extras
                    .insert("sovereign_priority".to_owned(), Value::String(prio.clone()));
            }
            ack(
                "pin_sovereign_priority",
                format!("pinned sovereign priority '{prio}'"),
            )
        }
        "use_sect_lever_petition_thien_xu" => {
            let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
                return err("not_in_sect", "not_in_sect");
            };
            let _ = sim_world::sects::members::change_standing(ctx.db, sid, pid, 2.0, 0.0);
            let abs_s = ctx.abs_season();
            if let Some(sect) = ctx.db.sects.get_mut(sid) {
                sect.extras
                    .insert("last_petition_season".to_owned(), json!(abs_s));
            }
            ack(op, "petitioned Thiên Xu Tông".to_owned())
        }
        "use_sect_lever_vassal" => {
            let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
                return err("not_in_sect", "not_in_sect");
            };
            if let Some(v_sid) = target_id.and_then(parse_sect_id)
                && let Some(vs) = ctx.db.sects.get_mut(v_sid)
            {
                let cur = vs.loyalty.unwrap_or(50.0);
                let action = aux_id.unwrap_or("reassure");
                if action == "demand_tribute" {
                    vs.loyalty = Some((cur - 10.0).clamp(0.0, 100.0));
                    let trib = 100.0_f64.min(ctx.db.ledger.balance(&Holder::Sect(v_sid)).max(0.0));
                    if trib > 0.0 {
                        let _ = ctx.db.ledger.transfer(
                            &Holder::Sect(v_sid),
                            &Holder::Sect(sid),
                            trib,
                            &MoneyCause::Moved("vassal_tribute".to_owned()),
                        );
                    }
                } else {
                    vs.loyalty = Some((cur + 6.0).clamp(0.0, 100.0));
                }
            }
            ack(op, format!("executed {op}"))
        }
        "use_sovereign_treasury_copay" => {
            err("deprecated_standalone_copay", "deprecated_standalone_copay")
        }
        "blink" => {
            let has_mark = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.extras.get(&"blink_mark".to_owned()))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            if !has_mark {
                return err("no_blink_mark", "You hold no Blink Mark.");
            }
            if let Some(lid) = target_id.and_then(parse_place_id) {
                let _ = ctx.db.set_person_location(pid, Some(lid));
            }
            ack("blink", format!("blinked to {}", target_id.unwrap_or("")))
        }
        "teleport" => {
            let dest_opt = target_id.and_then(parse_place_id);
            let cur_has_arr = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.location_id.as_deref())
                .and_then(parse_place_id)
                .and_then(|lid| ctx.db.places.get(lid))
                .and_then(|pl| pl.array.as_ref())
                .is_some_and(|v| v.get("teleport").and_then(Value::as_bool).unwrap_or(false));
            let dest_has_arr = dest_opt
                .and_then(|lid| ctx.db.places.get(lid))
                .and_then(|pl| pl.array.as_ref())
                .is_some_and(|v| v.get("teleport").and_then(Value::as_bool).unwrap_or(false));
            if !cur_has_arr || !dest_has_arr {
                return err(
                    "no_teleport_array",
                    "A jump needs a teleport array here and at the destination.",
                );
            }
            if let Some(lid) = dest_opt {
                let _ = ctx.db.set_person_location(pid, Some(lid));
            }
            ack(
                "teleport",
                format!("teleported to {}", target_id.unwrap_or("")),
            )
        }
        "commission_own_great_project" => {
            let abode_grade = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.abode_grade)
                .unwrap_or(0);
            if abode_grade < 4 {
                return err("abode_requirements_not_met", "abode_requirements_not_met");
            }
            let place_id = target_id
                .filter(|s| s.starts_with('l'))
                .map(str::to_owned)
                .or_else(|| ctx.db.people.get(pid).and_then(|p| p.home_id.clone()))
                .unwrap_or_default();
            let kind = aux_id.unwrap_or("tu_linh_dai_tran").to_owned();
            let cost = ctx
                .game_data
                .map_or(15_000.0, |gd| stage_upgrade_cost(gd, &kind, 1));
            let payer = ctx.holder_of(pid);
            let down = (cost * 0.1).min(ctx.db.ledger.balance(&payer).max(0.0));
            if down > 0.0 {
                let _ = ctx
                    .db
                    .ledger
                    .burn(&payer, down, &MoneyCause::BurnGreatProject);
            }
            ctx.db.great_projects.insert(
                place_id.clone(),
                sim_data::GreatProjectRecord {
                    id: place_id.clone(),
                    place_id: place_id.clone(),
                    kind,
                    stage: 1,
                    damaged_stage: 0,
                    refinement: 0,
                    standing_state: STANDING_INTACT.to_owned(),
                    work_phase: "building".to_owned(),
                    founder_sect_id: ctx.db.people.get(pid).and_then(|p| p.sect_id.clone()),
                    target_cost: cost,
                    pool_lt: down,
                    extras: sim_core::OrdMap::new(),
                    ..sim_data::GreatProjectRecord::default()
                },
            );
            ack(
                "commission_own_great_project",
                format!("commissioned great project at {place_id}"),
            )
        }
        "toggle_great_project_access" => {
            let gp_key = target_id.map(str::trim).unwrap_or("");
            let open = flag.unwrap_or(false);
            if let Some(rec) = ctx.db.great_projects.get_mut(&gp_key.to_owned()) {
                rec.extras
                    .insert("public_access".to_owned(), Value::Bool(open));
            }
            ack(
                "toggle_great_project_access",
                format!("{gp_key}: public_access={open}"),
            )
        }
        "corroborate_discovery_clue" => {
            let (cid, aux) = (
                target_id.map(str::trim).unwrap_or(""),
                aux_id.map(str::trim).unwrap_or(""),
            );
            if cid.is_empty() || aux.is_empty() {
                return err("missing_context", "missing_context");
            }
            if let Some(Value::Array(arr)) = ctx.session.knowledge.get_mut(&"clues".to_owned()) {
                for clue in arr.iter_mut() {
                    if clue.get("id").and_then(Value::as_str) == Some(cid)
                        && let Some(o) = clue.as_object_mut()
                    {
                        o.insert("corroborated".to_owned(), Value::Bool(true));
                        o.insert("corroborated_by".to_owned(), Value::String(aux.to_owned()));
                    }
                }
            }
            ack(
                "corroborate_discovery_clue",
                format!("corroborated clue '{cid}'"),
            )
        }
        "discard_discovery_clue" => {
            let cid = target_id.map(str::trim).unwrap_or("");
            let removed = ctx
                .session
                .knowledge
                .get_mut(&"clues".to_owned())
                .and_then(Value::as_array_mut)
                .is_some_and(|a| {
                    let before = a.len();
                    a.retain(|v| v.get("id").and_then(Value::as_str) != Some(cid));
                    a.len() < before
                });
            if !removed {
                return err("clue_not_found", "clue_not_found");
            }
            ack("discard_discovery_clue", format!("discarded clue '{cid}'"))
        }
        "track_set_rumor" => {
            let set_id = target_id.map(str::trim).unwrap_or("");
            let valid = !set_id.is_empty()
                && !set_id.starts_with("r_missing")
                && ctx.game_data.is_some_and(|gd| {
                    gd.combat_items.get_by_key(set_id).is_some()
                        || gd.items_sets.sets.get_by_key(set_id).is_some()
                });
            if !valid {
                return err("unknown_set", "unknown_set");
            }
            ctx.session.knowledge.insert(
                "tracked_set_rumor".to_owned(),
                Value::String(set_id.to_owned()),
            );
            ack("track_set_rumor", format!("tracking set rumor '{set_id}'"))
        }
        "search" => {
            let Some(Value::Array(arr)) = ctx.session.knowledge.get_mut(&"clues".to_owned()) else {
                return err("no_searchable_clues", "no_searchable_clues");
            };
            if arr.is_empty() {
                return err("no_searchable_clues", "no_searchable_clues");
            }
            for clue in arr.iter_mut() {
                if let Some(obj) = clue.as_object_mut()
                    && obj.get("searched").and_then(Value::as_bool) != Some(true)
                {
                    obj.insert("searched".to_owned(), Value::Bool(true));
                    break;
                }
            }
            ack("search", "searched local clues".to_owned())
        }
        "scavenge_ruin" => {
            let at_ruin = target_id
                .and_then(parse_place_id)
                .and_then(|l| ctx.db.places.get(l))
                .is_some_and(|pl| pl.kind.as_deref() == Some("ruin"));
            if !at_ruin {
                return err("not_at_ruin", "not_at_ruin");
            }
            let qty = 1 + ctx.rng.rand_bounded(2);
            let (mid, mname, mval) = ctx
                .game_data
                .and_then(|gd| gd.items_materials.iter().next())
                .map_or_else(
                    || ("tinh_thiet".to_owned(), "Tinh Thiết".to_owned(), 15.0),
                    |(_, _, m)| (m.id.clone(), m.name.clone(), m.base_value.max(5.0)),
                );
            grant_simple_item(
                ctx,
                pid,
                SimpleItemSpec {
                    tpl: &mid,
                    name: &mname,
                    kind: "material",
                    qty: f64::from(qty),
                    tier: 1,
                    grade: 0,
                    value: mval,
                    extras: sim_core::OrdMap::new(),
                },
            );
            ack("scavenge_ruin", format!("scavenged ruin ({qty}x material)"))
        }
        "enter_evergreen_tournament" => {
            let open = ctx
                .db
                .world
                .w_world_ledgers
                .as_ref()
                .and_then(|l| l.get(&"open_tournament".to_owned()))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            if !open {
                return err("no_open_tournament", "no_open_tournament");
            }
            let ledgers = ctx
                .db
                .world
                .w_world_ledgers
                .get_or_insert_with(Default::default);
            let mut parts = ledgers
                .get(&"tournament_participants".to_owned())
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            let p_str = pid.to_string();
            if !parts.iter().any(|v| v.as_str() == Some(p_str.as_str())) {
                parts.push(Value::String(p_str));
            }
            ledgers.insert("tournament_participants".to_owned(), Value::Array(parts));
            ack(
                "enter_evergreen_tournament",
                "entered tournament".to_owned(),
            )
        }
        "quest_ask_work" => {
            let Some(npc_id) = target_id.and_then(parse_person_id) else {
                return err("person_not_found", "person_not_found");
            };
            let p_loc = ctx.db.people.get(pid).and_then(|p| p.location_id.clone());
            let (n_loc, n_name, n_realm) = ctx
                .db
                .people
                .get(npc_id)
                .map_or((None, "NPC".to_owned(), 0), |p| {
                    (p.location_id.clone(), p.name.clone(), p.realm_index)
                });
            if p_loc != n_loc {
                return err("not_colocated", format!("{n_name} is not here."));
            }
            let offer = ctx
                .game_data
                .and_then(|gd| {
                    gd.quest_templates
                        .iter()
                        .find(|(_, _, q)| i64::from(q.realm_min) <= n_realm + 1)
                        .map(|(_, _, q)| (q.id.clone(), q.name.clone()))
                })
                .unwrap_or_else(|| ("errand".to_owned(), "Local Errand".to_owned()));
            let mut arr = ctx
                .session
                .knowledge
                .get(&"offered_quests".to_owned())
                .and_then(Value::as_array)
                .cloned()
                .unwrap_or_default();
            arr.push(json!({"template_id": offer.0, "title": offer.1, "issuer_id": npc_id.to_string(), "place_id": p_loc.unwrap_or_default(), "season": ctx.abs_season()}));
            ctx.session
                .knowledge
                .insert("offered_quests".to_owned(), Value::Array(arr));
            ack(
                "quest_ask_work",
                format!("asked {n_name} for work: {}", offer.1),
            )
        }
        "retire_peacefully" => {
            if ctx.db.people.get(pid).map_or(0, |p| p.realm_index) < 4 {
                return err("not_at_pinnacle", "not_at_pinnacle");
            }
            *ctx.observer_mode = true;
            ctx.session.playthrough_mode = "observer".to_owned();
            ack("retire_peacefully", "retired peacefully".to_owned())
        }
        "end_playthrough" => {
            if !ctx.session.life_over {
                return err("no_succession_waiting", "No succession is waiting to end.");
            }
            *ctx.observer_mode = true;
            ctx.session.playthrough_mode = "observer".to_owned();
            ack("end_playthrough", "playthrough ended".to_owned())
        }
        other => err(
            "unknown_world_misc_op",
            format!("Unknown world misc op '{other}'."),
        ),
    }
}

fn set_person_extra_str(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    key: &str,
    val: &str,
    op: &str,
) -> Reply {
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras
            .insert(key.to_owned(), Value::String(val.to_owned()));
    }
    ack(op, format!("set {key}='{val}'"))
}

fn is_at_black_market(ctx: &ActionCtx<'_>, pid: PersonId) -> bool {
    ctx.db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .and_then(parse_place_id)
        .and_then(|lid| ctx.db.places.get(lid))
        .is_some_and(|pl| pl.kind.as_deref() == Some("black_market"))
}

struct SimpleItemSpec<'a> {
    tpl: &'a str,
    name: &'a str,
    kind: &'a str,
    qty: f64,
    tier: i64,
    grade: i64,
    value: f64,
    extras: sim_core::OrdMap<String, Value>,
}

fn grant_simple_item(ctx: &mut ActionCtx<'_>, pid: PersonId, spec: SimpleItemSpec<'_>) {
    if let Some(iid) = ItemId::from_raw(ctx.db.alloc_id("items")) {
        ctx.db.upsert_item(
            iid,
            ItemRecord {
                id: iid.to_string(),
                template_id: Some(spec.tpl.to_owned()),
                name: Some(spec.name.to_owned()),
                kind: Some(spec.kind.to_owned()),
                owner_id: Some(pid.to_string()),
                qty: Some(spec.qty),
                tier: Some(spec.tier),
                grade: Some(spec.grade),
                value: Some(spec.value),
                extras: spec.extras,
                ..ItemRecord::default()
            },
        );
    }
}

fn pay_from_local_market_or_mint(
    ctx: &mut ActionCtx<'_>,
    payee: &Holder,
    amount: f64,
    cause: &str,
) {
    let msid = ctx
        .db
        .markets
        .iter()
        .find(|(k, _)| k.starts_with("mk:"))
        .and_then(|(k, _)| k.strip_prefix("mk:").map(str::to_owned));
    if let Some(m) = msid {
        let pool = Holder::Pool(sim_state::MarketKey(m));
        if ctx.db.ledger.balance(&pool) >= amount
            && ctx
                .db
                .ledger
                .transfer(&pool, payee, amount, &MoneyCause::Moved(cause.to_owned()))
                .is_ok()
        {
            return;
        }
    }
    let _ = ctx
        .db
        .ledger
        .mint(payee, amount, &MoneyCause::Custom(cause.to_owned()));
}
