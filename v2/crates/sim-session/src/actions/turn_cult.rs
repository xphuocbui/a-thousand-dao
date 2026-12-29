//! Character loadout, item consumption, technique slotting, cultivation & breakthrough handlers.

#[path = "turn_cult_bt.rs"]
mod turn_cult_bt;
#[path = "turn_cult_death.rs"]
mod turn_cult_death;
#[path = "turn_cult_equip.rs"]
mod turn_cult_equip;
#[path = "turn_cult_items.rs"]
mod turn_cult_items;
#[path = "turn_cult_manuals.rs"]
mod turn_cult_manuals;
#[path = "turn_cult_rewards.rs"]
mod turn_cult_rewards;
#[path = "turn_cult_treasures.rs"]
mod turn_cult_treasures;
#[path = "turn_cult_trib.rs"]
mod turn_cult_trib;

#[cfg(test)]
#[path = "turn_cult_tests.rs"]
mod turn_cult_tests;

pub use self::turn_cult_bt::{
    attempt_breakthrough, attempt_breakthrough_ex, attempt_breakthrough_with,
};
pub(crate) use self::turn_cult_death::{
    PlayerDeathSettlement, end_player_life, settle_player_death_world_effects,
};
pub use self::turn_cult_manuals::{discard_bound_artifact, learn_manual, set_cong_phap_slot};
pub(crate) use self::turn_cult_rewards::build_tech_def_from_template;

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{ItemId, PersonId, SectId};
use sim_data::{DataVal, GameData, ItemRecord, PersonRecord};
use sim_rules::items::EquipConfig;
use sim_state::{Holder, MoneyCause, WorldDb};

use self::turn_cult_equip::{EquipArrayArgs, equip_item_array_with_sheet, unequip_item_array};
use self::turn_cult_items::apply_real_pill_effect;
pub(crate) use self::turn_cult_items::apply_tu_vi_gain;
use self::turn_cult_rewards::choose_tribulation_reward_inner;
use self::turn_cult_treasures::apply_real_treasure_effect;
use self::turn_cult_trib::attempt_ascension_inner;
use crate::actions::story::has_real_pending_event;
use crate::actions::{ActionCtx, ack, err, parse_item_id};
use crate::views::resolve_person_id;

/// Shared availability guard for owned items (`RC5A-P2-03`: enforces `qty > 0` and `!lost`).
pub(super) fn is_item_available(it: &ItemRecord, owner_str: &str) -> bool {
    let qty = it.qty.unwrap_or(1.0);
    it.owner_id.as_deref() == Some(owner_str)
        && it.lost != Some(true)
        && it.extras.get("destroyed_year").is_none_or(Value::is_null)
        && !it.reserved.unwrap_or(false)
        && !it.consigned.unwrap_or(false)
        && qty.is_finite()
        && qty > 0.0
}

/// Resolved `tinh_that` Breakthrough Pavilion bonus & fee recipient (`RC5A-P1-25`, `RC5A-P1-16`).
#[derive(Debug, Clone, Copy)]
pub(super) struct PavilionQuote {
    pub active: bool,
    pub tinh_that_pp: f64,
    pub backlash_mult: f64,
    pub fee_lt: f64,
    pub holding_sect: Option<SectId>,
}

impl PavilionQuote {
    pub(super) const fn inactive() -> Self {
        Self {
            active: false,
            tinh_that_pp: 0.0,
            backlash_mult: 1.0,
            fee_lt: 0.0,
            holding_sect: None,
        }
    }
}

/// Computes active `tinh_that` Breakthrough Pavilion bonus, outsider fee, and holding sect
/// via M2 `3A` GP SSOT helpers (`IC-W14-M2-06`, `RC14-5A-16`).
pub(super) fn tinh_that_pavilion_quote(
    gd: &GameData,
    db: &WorldDb,
    person: &PersonRecord,
    place_id: &str,
) -> PavilionQuote {
    sim_world::provinces::init_province_configs_from_gd(gd);
    let Some(gp) = db.great_projects.get(place_id) else {
        return PavilionQuote::inactive();
    };
    if gp.kind != "tinh_that" || !sim_world::provinces::is_gp_complete_active(gp) {
        return PavilionQuote::inactive();
    }
    let Ok(pid) = person.id.parse::<PersonId>() else {
        return PavilionQuote::inactive();
    };
    if sim_world::provinces::check_gp_access(db, gp, pid).is_err() {
        return PavilionQuote::inactive();
    }
    let eff_r = gp.refinement.max(0) as f64;
    let kd = gd.great_projects.kinds.get_by_key("tinh_that");
    let perk = kd.map(|k| &k.perk);
    let q_m = perk
        .and_then(|p| p.get("q_extras_pp_m"))
        .and_then(DataVal::as_f64)
        .unwrap_or(3.0);
    let q_c = perk
        .and_then(|p| p.get("q_extras_c"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.5);
    let bl_c = perk
        .and_then(|p| p.get("backlash_c"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let z = q_c * (1.0 + eff_r);
    let q_pp = (q_m * (z / (1.0 + z))).max(0.0);
    let bl_mult = (1.0 / (1.0 + bl_c * (1.0 + eff_r))).clamp(0.5, 1.0);
    let holding_sect = sim_world::provinces::great_projects::paying_sect(db, gp).or_else(|| {
        if gp.owner_player_id.as_deref().is_some_and(|s| !s.is_empty()) {
            return None;
        }
        gp.founder_sect_id
            .as_deref()
            .and_then(|s| s.parse::<SectId>().ok())
            .filter(|&sid| {
                db.sects
                    .get(sid)
                    .is_some_and(|s| s.status.as_deref() == Some("active"))
            })
    });
    let fee = sim_world::provinces::compute_gp_use_fee(db, Some(gd), gp, pid).max(0) as f64;
    PavilionQuote {
        active: true,
        tinh_that_pp: q_pp,
        backlash_mult: bl_mult,
        fee_lt: fee,
        holding_sect,
    }
}

/// Transfers `fee_lt` to the holding sect treasury (or burns if unheld), returning `(paid, sect_opt)`.
pub(super) fn pay_pavilion_fee(
    db: &mut WorldDb,
    payer: &Holder,
    fee_lt: f64,
    holding_sect: Option<SectId>,
) -> Option<(f64, Option<SectId>)> {
    if fee_lt <= 0.0 {
        return None;
    }
    if let Some(sid) = holding_sect
        && db
            .sects
            .get(sid)
            .is_some_and(|s| s.status.as_deref() == Some("active"))
    {
        return db
            .ledger
            .transfer(
                payer,
                &Holder::Sect(sid),
                fee_lt,
                &MoneyCause::Moved("great_project_fee".to_owned()),
            )
            .ok()
            .filter(|&paid| paid > 0.0)
            .map(|paid| (paid, Some(sid)));
    }
    db.ledger
        .burn(
            payer,
            fee_lt,
            &MoneyCause::Custom("tinh_that_fee".to_owned()),
        )
        .ok()
        .filter(|&paid| paid > 0.0)
        .map(|paid| (paid, None))
}

/// Refunds a previously collected pavilion fee on tribulation error rollback (`RC5A-P1-25`).
pub(super) fn refund_pavilion_fee(
    db: &mut WorldDb,
    payer: &Holder,
    paid: f64,
    holding_sect: Option<SectId>,
) {
    if paid <= 0.0 {
        return;
    }
    if let Some(sid) = holding_sect {
        let _ = db.ledger.transfer(
            &Holder::Sect(sid),
            payer,
            paid,
            &MoneyCause::Moved("tinh_that_fee_refund".to_owned()),
        );
    } else {
        let _ = db.ledger.mint(
            payer,
            paid,
            &MoneyCause::Custom("tinh_that_fee_refund".to_owned()),
        );
    }
}

/// Finds a co-located living `su_do` or `dao_lu` breakthrough protector (`ties.gd:1334-1391`).
pub(super) fn breakthrough_protector(
    db: &WorldDb,
    person: &PersonRecord,
) -> Option<sim_rules::cultivation::attempt::ProtectorMitigation> {
    let loc = person.location_id.as_deref().filter(|s| !s.is_empty())?;
    let pid = person.id.parse::<PersonId>().ok()?;
    let has_prot = db.ties_by_person(pid).iter().any(|&tid| {
        let Some(tie) = db.ties.get(tid) else {
            return false;
        };
        let is_bond = tie
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|p| p.contains_key("su_do") || p.contains_key("dao_lu"));
        if !is_bond {
            return false;
        }
        let other = if tie.a == person.id { &tie.b } else { &tie.a };
        other
            .parse::<PersonId>()
            .ok()
            .and_then(|oid| db.people.get(oid))
            .is_some_and(|o| o.alive && o.location_id.as_deref() == Some(loc))
    });
    has_prot
        .then(|| sim_rules::cultivation::attempt::ProtectorMitigation::from_reductions(0.30, 0.30))
}

/// Auto-picks the best owned breakthrough pill matching the next realm's `item_tag`.
pub(super) fn auto_pick_breakthrough_pill(
    pid: PersonId,
    person: &PersonRecord,
    gd: &GameData,
    ctx: &ActionCtx<'_>,
) -> Option<(ItemId, i64)> {
    let req_tag = gd
        .realms
        .iter()
        .nth((person.realm_index + 1).max(0) as usize)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
        .and_then(|er| er.get("item_tag"))
        .and_then(DataVal::as_str)?;
    let p_str = pid.to_string();
    let mut best: Option<(ItemId, i64)> = None;
    for &iid in ctx.db.items_by_owner(&p_str) {
        let Some(it) = ctx.db.items.get(iid) else {
            continue;
        };
        if it.kind.as_deref() != Some("pill") || !is_item_available(it, &p_str) {
            continue;
        }
        let tpl = it
            .template_id
            .as_deref()
            .filter(|s| !s.is_empty())
            .or_else(|| it.template.as_ref().and_then(Value::as_str))
            .unwrap_or("");
        if tpl != req_tag {
            continue;
        }
        let q = it
            .quality
            .as_ref()
            .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
            .unwrap_or(0)
            .max(0);
        if best.is_none_or(|(_, bq)| q > bq) {
            best = Some((iid, q));
        }
    }
    best
}

pub(super) fn check_realm_condition(
    person: &PersonRecord,
    gd: &GameData,
    density: f64,
) -> sim_rules::cultivation::attempt::BreakthroughCondition {
    sim_rules::cultivation::attempt::breakthrough_condition(person, gd, density)
}

pub(super) fn is_valid_pha_canh(it: &ItemRecord, owner_str: &str) -> bool {
    is_item_available(it, owner_str)
        && it.kind.as_deref() == Some("talisman")
        && it.is_phu_bao != Some(true)
        && (it.template_id.as_deref() == Some("pha_canh")
            || it.template.as_ref().and_then(Value::as_str) == Some("pha_canh"))
}

pub(super) fn find_pha_canh_talisman(pid: PersonId, ctx: &ActionCtx<'_>) -> Option<ItemId> {
    let p_str = pid.to_string();
    ctx.db.items_by_owner(&p_str).iter().copied().find(|&iid| {
        ctx.db
            .items
            .get(iid)
            .is_some_and(|it| is_valid_pha_canh(it, &p_str))
    })
}

pub(super) fn consume_one_item(ctx: &mut ActionCtx<'_>, iid: ItemId) {
    let qty = ctx.db.items.get(iid).and_then(|it| it.qty).unwrap_or(1.0);
    if qty <= 1.0 {
        let _ = ctx.db.remove_item(iid);
    } else if let Some(it) = ctx.db.items.get_mut(iid) {
        it.qty = Some(qty - 1.0);
    }
}

pub fn equip_item(item_id: &str, slot: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("not_owned", format!("You own no pháp bảo {item_id}."));
    };
    let p_str = pid.to_string();
    let Some(it) = ctx
        .db
        .items
        .get(iid)
        .filter(|it| is_item_available(it, &p_str))
        .cloned()
    else {
        return err("not_owned", format!("You own no pháp bảo {item_id}."));
    };
    if it.kind.as_deref() != Some("artifact") {
        return err("not_equippable", format!("You own no pháp bảo {item_id}."));
    }
    let eq_cfg = ctx.game_data.map(EquipConfig::from_game_data);
    let owned_items: Vec<ItemRecord> = ctx
        .db
        .items_by_owner(&p_str)
        .iter()
        .filter_map(|&id| ctx.db.items.get(id).cloned())
        .collect();
    let sheet_opt = ctx.game_data.and_then(|gd| {
        let snap = ctx.db.people.get(pid)?;
        Some(crate::views::fight::fight_compile::build_full_sheet(
            snap,
            ctx.db,
            gd,
            crate::views::fight::fight_compile::CompileGraphs {
                dao_graph: ctx.dao_graph,
                mastery_idx: ctx.mastery_idx,
                way_catalog: ctx.way_catalog,
                ..crate::views::fight::fight_compile::CompileGraphs::default()
            },
        ))
    });
    let gd_opt = ctx.game_data;
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let item_id_str = iid.to_string();
    match equip_item_array_with_sheet(
        person,
        &EquipArrayArgs {
            item_id: &item_id_str,
            item: &it,
            slot,
            eq_cfg: eq_cfg.as_ref(),
            all_items: &owned_items,
            gd: gd_opt,
            sheet: sheet_opt.as_ref(),
        },
    ) {
        Ok(target_slot) => ack("equip_item", format!("equipped {item_id} in {target_slot}")),
        Err((code, msg)) => err(code, msg),
    }
}

pub fn unequip_item(slot_or_item: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(person) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    match unequip_item_array(person, slot_or_item) {
        Some(removed) => ack(
            "unequip_item",
            format!("unequipped {removed} ({slot_or_item})"),
        ),
        None => err("not_equipped", format!("{slot_or_item} is not equipped.")),
    }
}

pub fn use_item(item_id: &str, target_id: Option<&str>, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    let Some(iid) = parse_item_id(item_id) else {
        return err("not_owned", format!("You have no pill {item_id}."));
    };
    let p_str = pid.to_string();
    let Some(item) = ctx
        .db
        .items
        .get(iid)
        .filter(|it| it.owner_id.as_deref() == Some(p_str.as_str()))
        .cloned()
    else {
        return err("not_owned", format!("You have no pill {item_id}."));
    };
    if item
        .extras
        .get("destroyed_year")
        .is_some_and(|v| !v.is_null())
        || item.lost == Some(true)
        || item.reserved.unwrap_or(false)
        || item.consigned.unwrap_or(false)
    {
        return err(
            "unavailable",
            format!("{item_id} is currently unavailable."),
        );
    }
    let qty = item.qty.unwrap_or(1.0);
    if !qty.is_finite() || qty <= 0.0 {
        return err(
            "empty_item",
            format!("{item_id} has no remaining quantity."),
        );
    }
    let kind = item.kind.as_deref().unwrap_or("");
    let tpl_id = item
        .template_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| item.template.as_ref().and_then(Value::as_str))
        .unwrap_or("")
        .to_owned();

    let msg = match kind {
        "pill" => {
            let Some(gd) = ctx.game_data else {
                return err("game_data_not_loaded", "pill effects require GameData");
            };
            match apply_real_pill_effect(pid, &item, &tpl_id, gd, ctx) {
                Ok(m) => m,
                Err((code, msg)) => return err(code, msg),
            }
        }
        "treasure" => {
            let Some(gd) = ctx.game_data else {
                return err("game_data_not_loaded", "treasure effects require GameData");
            };
            match apply_real_treasure_effect(pid, &item, &tpl_id, target_id, gd, ctx) {
                Ok(m) => m,
                Err((code, msg)) => return err(code, msg),
            }
        }
        _ => {
            return err(
                "not_usable",
                format!("Item {item_id} cannot be consumed directly."),
            );
        }
    };

    if qty <= 1.0 {
        let _ = ctx.db.remove_item(iid);
    } else if let Some(it) = ctx.db.items.get_mut(iid) {
        it.qty = Some(qty - 1.0);
    }
    ack("use_item", msg)
}

/// Triggers the 4-wave Lv 110 Ascension tribulation (`hoa_than_to_ascension`).
pub fn attempt_ascension(ctx: &mut ActionCtx<'_>) -> Reply {
    attempt_ascension_inner(ctx)
}

/// Tĩnh Tâm Điều Tức (`RC5A-P1-14`): reduces `tam_ma` using `gd.session_actions` config
/// and home abode grade without touching `person.heart_demon_used` (F7 interaction cap).
/// `host_commands.rs` advances 1 idle season after `ActionAck` (`PFP-01`).
pub fn meditate_heart_demon(ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return err("no_player", "no active character");
    };
    if has_real_pending_event(&ctx.session.pending_event) {
        return err("event_waiting", crate::actions::guards::EVENT_WAITING_MSG);
    }
    let Some(snap) = ctx.db.people.get(pid).cloned() else {
        return err("no_player", "character missing");
    };
    let loc = snap.location_id.as_deref().unwrap_or("");
    let is_home = !loc.is_empty() && snap.home_id.as_deref() == Some(loc);
    let is_safe = is_home
        || sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", loc)
            .and_then(|lid| ctx.db.places.get(lid))
            .is_some_and(|pl| {
                let k = pl.kind.as_deref().or(pl.place_type.as_deref());
                matches!(
                    k,
                    Some(
                        "city"
                            | "town"
                            | "village"
                            | "market"
                            | "sect_hall"
                            | "great_seat"
                            | "minor_seat"
                            | "thanh"
                            | "tran"
                            | "phuong_thi"
                            | "cave_abode"
                            | "abode"
                    )
                ) || pl.hall_of.is_some()
            });
    if !is_safe {
        return err(
            "unsafe_seclusion_location",
            "Return to your home, a settled town/city, or your sect seat to meditate.",
        );
    }
    let mcfg = ctx
        .game_data
        .and_then(|gd| gd.session_actions.sections.get("meditate_heart_demon"));
    let base_red = mcfg
        .and_then(|c| c.get("base_reduction"))
        .and_then(DataVal::as_f64)
        .unwrap_or(6.0)
        .max(0.0);
    let max_red = mcfg
        .and_then(|c| c.get("max_reduction"))
        .and_then(DataVal::as_f64)
        .unwrap_or(10.0)
        .max(base_red);
    let dt_eff = if let Some(gd) = ctx.game_data {
        let sh = crate::views::fight::fight_compile::build_full_sheet(
            &snap,
            ctx.db,
            gd,
            crate::views::fight::fight_compile::CompileGraphs {
                dao_graph: ctx.dao_graph,
                mastery_idx: ctx.mastery_idx,
                way_catalog: ctx.way_catalog,
                ..crate::views::fight::fight_compile::CompileGraphs::default()
            },
        );
        sh.effective("dao_tam", &snap).max(0.0)
    } else {
        snap.thien_phu.as_ref().map_or(45.0, |t| t.dao_tam)
    };
    let abode_bonus = if is_home {
        let place_grade = sim_state::parse_prefixed_id::<sim_core::PlaceId>("l", loc)
            .and_then(|lid| ctx.db.places.get(lid))
            .and_then(|pl| pl.qi.as_ref())
            .and_then(|q| q.get("abode"))
            .filter(|ab| {
                ab.get("owner")
                    .and_then(Value::as_str)
                    .is_none_or(|o| o.is_empty() || o == snap.id)
            })
            .and_then(|ab| ab.get("grade"))
            .and_then(Value::as_i64);
        let grade = place_grade.or(snap.abode_grade).unwrap_or(0).max(0);
        0.75 + ((grade as f64) * 0.25).clamp(0.0, 0.75)
    } else {
        0.0
    };
    let dt_bonus = (dt_eff / 100.0).clamp(0.0, 1.0) * 2.5;
    let drop = (base_red + dt_bonus + abode_bonus).clamp(base_red, max_red);
    let Some(p) = ctx.db.people.get_mut(pid) else {
        return err("no_player", "character missing");
    };
    let before = p.tam_ma;
    p.tam_ma = (before - drop).max(0.0);
    ack(
        "meditate_heart_demon",
        format!("tam_ma {before:.1} -> {:.1}", p.tam_ma),
    )
}

pub fn choose_tribulation_reward(reward_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    choose_tribulation_reward_inner(reward_id, ctx)
}

pub fn set_retreat_wake_prefs(
    wake_on_event: bool,
    wake_on_season_cap: bool,
    max_seasons: u32,
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    set_retreat_wake_prefs_ex(wake_on_event, wake_on_season_cap, max_seasons, [], ctx)
}

pub fn set_retreat_wake_prefs_ex<const N: usize>(
    wake_on_event: bool,
    wake_on_season_cap: bool,
    max_seasons: u32,
    granular: [(&str, Option<bool>); N],
    ctx: &mut ActionCtx<'_>,
) -> Reply {
    const ALL_WAKE_KEYS: [&str; 6] = [
        "quest_deadline",
        "heart_demon",
        "watched_auction",
        "upkeep_shortfall",
        "open_secret_realm",
        "ripe_herb",
    ];
    let clamped = max_seasons.clamp(1, 200);
    let any_granular = granular.iter().any(|(_, v)| v.is_some());
    ctx.session
        .retreat_wake_prefs
        .insert("wake_on_season_cap".to_owned(), wake_on_season_cap);
    if any_granular {
        for (k, opt_v) in granular {
            if let Some(v) = opt_v {
                ctx.session.retreat_wake_prefs.insert(k.to_owned(), v);
            }
        }
        for k in ALL_WAKE_KEYS {
            if !ctx.session.retreat_wake_prefs.contains_key(k) {
                ctx.session
                    .retreat_wake_prefs
                    .insert(k.to_owned(), wake_on_event);
            }
        }
        let all_six_explicit = ALL_WAKE_KEYS
            .iter()
            .all(|k| granular.iter().any(|(gk, gv)| gk == k && gv.is_some()));
        let any_six_on = ALL_WAKE_KEYS
            .iter()
            .any(|k| ctx.session.retreat_wake_prefs.get(*k).copied().unwrap_or(false));
        let eff_event = if all_six_explicit {
            any_six_on
        } else {
            wake_on_event || any_six_on
        };
        ctx.session
            .retreat_wake_prefs
            .insert("wake_on_event".to_owned(), eff_event);
    } else {
        ctx.session
            .retreat_wake_prefs
            .insert("wake_on_event".to_owned(), wake_on_event);
        for k in ALL_WAKE_KEYS {
            ctx.session
                .retreat_wake_prefs
                .insert(k.to_owned(), wake_on_event);
        }
    }
    ctx.session
        .knowledge
        .insert("retreat_max_seasons".to_owned(), json!(clamped));
    if let Some(pid) = resolve_person_id(None, ctx.session, ctx.db)
        && let Some(p) = ctx.db.people.get_mut(pid)
    {
        p.extras
            .insert("retreat_max_seasons".to_owned(), json!(clamped));
    }
    let eff_event = ctx
        .session
        .retreat_wake_prefs
        .get("wake_on_event")
        .copied()
        .unwrap_or(wake_on_event);
    ack(
        "set_retreat_wake_prefs",
        format!("event={eff_event} cap={wake_on_season_cap} max={clamped}"),
    )
}

/// Persisted opt-in key on `SessionState::retreat_wake_prefs` allowing crafting and retreat
/// verbs hitting the `>=50%` focus-yield cliff (or `spent > 1e-9` full-season gate) to roll the
/// remaining season into the next season before executing at full yield (`T-050`).
pub const FOCUS_ROLLOVER_PREF_KEY: &str = "focus_rollover_next_season";
/// Persistent per-character opt-in flag on `PersonRecord::extras` (`T-050`).
pub const FOCUS_ROLLOVER_EXTRA_KEY: &str = "roll_into_next_season";
/// One-shot confirmation flag on `PersonRecord::extras`, consumed when a rollover runs (`T-050`).
pub const FOCUS_ROLLOVER_ONCE_KEY: &str = "roll_into_next_season_once";
/// Rule 9 Group 3 focus-yield cliff (`season_time_used > 0.50` leaves `< 50%` focus yield).
pub const FOCUS_FULL_YIELD_CLIFF: f64 = 0.50;

/// Result of checking remaining season focus against an action's season cost.
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum FocusBudgetDecision {
    /// Enough time remains in the current season (`spent + cost <= 1.0`).
    Fits { next_used: f64 },
    /// Opt-in absent/false: preserve exact default refusal (`"season_spent"`).
    Refuse { remaining_fraction: f64 },
    /// Opt-in enabled: roll the remaining fraction into the next season first.
    RollNextSeason { remaining_fraction: f64 },
}

/// Returns `true` when the player explicitly opted in to next-season focus rollover.
#[must_use]
pub(crate) fn focus_rollover_opted_in(
    session: &sim_state::SessionState,
    person: &PersonRecord,
) -> bool {
    session
        .retreat_wake_prefs
        .get(FOCUS_ROLLOVER_PREF_KEY)
        .copied()
        .unwrap_or(false)
        || person
            .extras
            .get(FOCUS_ROLLOVER_EXTRA_KEY)
            .and_then(Value::as_bool)
            == Some(true)
        || person
            .extras
            .get(FOCUS_ROLLOVER_ONCE_KEY)
            .and_then(Value::as_bool)
            == Some(true)
}

/// Consumes any one-shot rollover confirmation flag on `person`, returning `true` if removed.
pub(crate) fn consume_focus_rollover_once(person: &mut PersonRecord) -> bool {
    person.extras.shift_remove(FOCUS_ROLLOVER_ONCE_KEY).is_some()
}

/// Evaluates whether `cost` fits in the current season, refuses, or rolls into the next season.
#[must_use]
pub fn evaluate_focus_rollover(spent: f64, cost: f64, opt_in: bool) -> FocusBudgetDecision {
    let clamped = if spent.is_finite() { spent.clamp(0.0, 1.0) } else { 1.0 };
    let remaining_fraction = (1.0 - clamped).clamp(0.0, 1.0);
    if clamped + cost <= 1.0 + 1e-9 {
        return FocusBudgetDecision::Fits {
            next_used: (clamped + cost).min(1.0),
        };
    }
    if opt_in {
        FocusBudgetDecision::RollNextSeason { remaining_fraction }
    } else {
        FocusBudgetDecision::Refuse { remaining_fraction }
    }
}

/// Updates the persistent next-season focus-rollover opt-in flag (`T-050`).
pub fn set_focus_rollover_opt_in(enabled: bool, ctx: &mut ActionCtx<'_>) -> Reply {
    ctx.session.retreat_wake_prefs.insert(FOCUS_ROLLOVER_PREF_KEY.to_owned(), enabled);
    if let Some(pid) = crate::actions::strict_player_id(ctx)
        && let Some(p) = ctx.db.people.get_mut(pid)
    {
        p.extras.insert(FOCUS_ROLLOVER_EXTRA_KEY.to_owned(), Value::Bool(enabled));
        if !enabled {
            p.extras.shift_remove(FOCUS_ROLLOVER_ONCE_KEY);
        }
    }
    ack("set_focus_rollover_opt_in", format!("focus_rollover={enabled}"))
}

/// Sets or clears the one-shot next-season focus-rollover confirmation flag (`T-050`).
pub fn set_focus_rollover_once(enabled: bool, ctx: &mut ActionCtx<'_>) -> Reply {
    let Some(pid) = crate::actions::strict_player_id(ctx) else {
        return err("no_player", "No active embodied player character.");
    };
    if let Some(p) = ctx.db.people.get_mut(pid) {
        if enabled {
            p.extras.insert(FOCUS_ROLLOVER_ONCE_KEY.to_owned(), Value::Bool(true));
        } else {
            p.extras.shift_remove(FOCUS_ROLLOVER_ONCE_KEY);
        }
    }
    ack("set_focus_rollover_opt_in", format!("focus_rollover_once={enabled}"))
}
