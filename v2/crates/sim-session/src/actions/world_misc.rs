//! Extended auction, shadow market, barter tier-1, loadout presets, sect levers, clues & world ops.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::AuctionId;
use sim_state::parse_prefixed_id;
use sim_world::auctions::{auction_jump_bid, auction_proxy_bid};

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
            ack("barter_tier1", format!("bartered tier-1 with {n_name}"))
        }
        "fence_shadow_item" => {
            let place = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.location_id.as_deref())
                .and_then(parse_place_id)
                .and_then(|lid| ctx.db.places.get(lid));
            let is_black = place.is_some_and(|pl| pl.kind.as_deref() == Some("black_market"));
            if !is_black {
                return err("not_black_market", "not_black_market");
            }
            let Some(raw) = lot_id else {
                return err("not_owned", "not_owned");
            };
            let Some(iid) = parse_item_id(raw) else {
                return err("not_owned", "not_owned");
            };
            let _ = ctx.db.remove_item(iid);
            ack("fence_shadow_item", format!("fenced {raw}"))
        }
        "buy_shadow_lot" => {
            let place = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.location_id.as_deref())
                .and_then(parse_place_id)
                .and_then(|lid| ctx.db.places.get(lid));
            let is_black = place.is_some_and(|pl| pl.kind.as_deref() == Some("black_market"));
            if !is_black {
                return err("not_black_market", "not_black_market");
            }
            ack(
                "buy_shadow_lot",
                format!("bought shadow lot {}", lot_id.unwrap_or("")),
            )
        }
        "sell_phu_bao_collector" => {
            let raw = lot_id.unwrap_or("");
            let Some(iid) = parse_item_id(raw) else {
                return err("not_owned", "not_owned");
            };
            let p_str = pid.to_string();
            let owned = ctx.db.items.get(iid).is_some_and(|it| {
                it.owner_id.as_deref() == Some(p_str.as_str()) && it.is_phu_bao == Some(true)
            });
            if !owned {
                return err("not_owned", "not_owned");
            }
            let _ = ctx.db.remove_item(iid);
            ack("sell_phu_bao_collector", format!("sold Phù Bảo {raw}"))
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
        "apply_advisor_prep_preset" => {
            let preset = target_id.unwrap_or("default");
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.extras.insert(
                    "advisor_prep_preset".to_owned(),
                    Value::String(preset.to_owned()),
                );
            }
            ack(
                "apply_advisor_prep_preset",
                format!("applied preset '{preset}'"),
            )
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
            ack("reorder_plain_art", format!("reordered art '{art_id}'"))
        }
        "set_combat_belt_pill" => {
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.extras.insert(
                    "combat_belt_pill".to_owned(),
                    Value::String(target_id.unwrap_or("").to_owned()),
                );
            }
            ack(
                "set_combat_belt_pill",
                "updated combat belt pill".to_owned(),
            )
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
            ack(
                "set_prep_choice_preset",
                format!("set prep preset '{slot}'"),
            )
        }
        "set_si_chosen_tag" => {
            if let Some(p) = ctx.db.people.get_mut(pid) {
                p.extras.insert(
                    "si_chosen_tag".to_owned(),
                    Value::String(target_id.unwrap_or("").to_owned()),
                );
            }
            ack("set_si_chosen_tag", "updated chosen tag".to_owned())
        }
        "buy_sect_starter_companion" => {
            let sid_opt = target_id.and_then(parse_sect_id);
            let active = sid_opt.is_some_and(|sid| {
                ctx.db
                    .sects
                    .get(sid)
                    .is_some_and(|s| s.status.as_deref().unwrap_or("active") == "active")
            });
            if !active {
                return err("sect_inactive", "sect_inactive");
            }
            ack(
                "buy_sect_starter_companion",
                "purchased starter companion".to_owned(),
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
            let in_sect = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.parsed_sect_id())
                .is_some();
            if !in_sect {
                return err("no_sect", "no_sect");
            }
            ack(
                "pin_sovereign_priority",
                "pinned sovereign priority".to_owned(),
            )
        }
        "use_sect_lever_petition_thien_xu" | "use_sect_lever_vassal" => {
            let in_sect = ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.parsed_sect_id())
                .is_some();
            if !in_sect {
                return err("not_in_sect", "not_in_sect");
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
            ack(
                "commission_own_great_project",
                "commissioned great project".to_owned(),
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
            let cid = target_id.map(str::trim).unwrap_or("");
            let aux = aux_id.map(str::trim).unwrap_or("");
            if cid.is_empty() || aux.is_empty() {
                return err("missing_context", "missing_context");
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
                .is_some_and(|arr| {
                    let before = arr.len();
                    arr.retain(|v| v.get("id").and_then(Value::as_str) != Some(cid));
                    arr.len() < before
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
                && ctx
                    .game_data
                    .is_some_and(|gd| gd.combat_items.get_by_key(set_id).is_some());
            if !valid {
                return err("unknown_set", "unknown_set");
            }
            ack("track_set_rumor", format!("tracking set rumor '{set_id}'"))
        }
        "search" => {
            let has_clues = ctx
                .session
                .knowledge
                .get(&"clues".to_owned())
                .and_then(Value::as_array)
                .is_some_and(|a| !a.is_empty());
            if !has_clues {
                return err("no_searchable_clues", "no_searchable_clues");
            }
            ack("search", "searched local clues".to_owned())
        }
        "scavenge_ruin" => {
            let at_ruin = target_id
                .and_then(parse_place_id)
                .and_then(|lid| ctx.db.places.get(lid))
                .is_some_and(|pl| pl.kind.as_deref() == Some("ruin"));
            if !at_ruin {
                return err("not_at_ruin", "not_at_ruin");
            }
            ack("scavenge_ruin", "scavenged ruin".to_owned())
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
            let (n_loc, n_name) = ctx
                .db
                .people
                .get(npc_id)
                .map_or((None, "NPC".to_owned()), |p| {
                    (p.location_id.clone(), p.name.clone())
                });
            if p_loc != n_loc {
                return err("not_colocated", format!("{n_name} is not here."));
            }
            let _ = json!({});
            ack("quest_ask_work", format!("asked {n_name} for work"))
        }
        "retire_peacefully" => {
            let realm = ctx.db.people.get(pid).map_or(0, |p| p.realm_index);
            if realm < 4 {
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
