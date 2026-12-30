//! Sect treasury shopping and Scripture Pavilion manual learning split from `sects.rs`.

use serde_json::Value;
use sim_api::Reply;
use sim_data::DataVal;
use sim_world::sects::members::{
    buy_sect_item, learn_sect_manual, pavilion_manual_terms, standing_key,
};

use crate::actions::{ActionCtx, ack, can_alloc_table_ids, err, item_template_id, parse_item_id};
use crate::views::resolve_person_id;

#[path = "sects_shop_terms.rs"]
mod sects_shop_terms;
pub(crate) use sects_shop_terms::pavilion_diagram_terms;
use sects_shop_terms::{
    PavilionBuyer, check_pavilion_terms, check_treasury_item, find_taught_entry,
};

fn check_member_standing_ok(
    ctx: &ActionCtx<'_>,
    sid: sim_core::SectId,
    pid: sim_core::PersonId,
) -> Result<(), Box<Reply>> {
    let key = standing_key(sid, pid);
    if let Some(st) = ctx.db.standing.get(&key) {
        if st
            .extras
            .get("expelled_from_sect")
            .and_then(Value::as_bool)
            .unwrap_or(false)
        {
            return Err(Box::new(err(
                "expelled",
                "You are expelled from this sect and must atone first.",
            )));
        }
        if st.standing <= -30.0 {
            return Err(Box::new(err(
                "hostile_standing",
                "Your standing is too hostile to access sect services.",
            )));
        }
    }
    Ok(())
}

struct SectHqCtx {
    pid: sim_core::PersonId,
    sid: sim_core::SectId,
    sect_key: String,
    rank: String,
    realm: i64,
    tp_lv: i64,
    standing: f64,
}

fn resolve_sect_hq_ctx(ctx: &ActionCtx<'_>, hq_err: &str) -> Result<SectHqCtx, Box<Reply>> {
    let Some(pid) = resolve_person_id(None, ctx.session, ctx.db) else {
        return Err(Box::new(err("no_player", "no active character")));
    };
    let Some(sid) = ctx.db.people.get(pid).and_then(|p| p.parsed_sect_id()) else {
        return Err(Box::new(err("not_in_sect", "not_in_sect")));
    };
    if ctx.game_data.is_none() {
        return Err(Box::new(err("no_data", "game data not loaded")));
    }
    check_member_standing_ok(ctx, sid, pid)?;
    let Some(p) = ctx.db.people.get(pid) else {
        return Err(Box::new(err("no_player", "no active character")));
    };
    let loc = p.location_id.as_deref().unwrap_or("");
    let Some((sect_key, at_hq)) = ctx.db.sects.get(sid).map(|s| {
        (
            s.key.clone(),
            s.hq_place_id.is_none() || s.hq_place_id.as_deref() == Some(loc),
        )
    }) else {
        return Err(Box::new(err("unknown_sect", "sect missing")));
    };
    if !at_hq {
        return Err(Box::new(err("not_at_sect", hq_err)));
    }
    let tp_lv = p
        .skills
        .as_ref()
        .and_then(|m| m.get("tran_phap"))
        .map_or(0, |s| s.level);
    let standing = ctx
        .db
        .standing
        .get(&standing_key(sid, pid))
        .map_or(0.0, |s| s.standing);
    Ok(SectHqCtx {
        pid,
        sid,
        sect_key,
        rank: p
            .sect_rank
            .clone()
            .unwrap_or_else(|| "ngoai_mon".to_owned()),
        realm: p.realm_index,
        tp_lv,
        standing,
    })
}

fn check_cargo_space(
    db: &sim_state::WorldDb,
    pid: sim_core::PersonId,
    add_qty: u32,
) -> Result<(), Box<Reply>> {
    let cur_wt = sim_world::economy::market_eval::cargo_weight(db, pid);
    let cap_wt = sim_world::economy::market_eval::cargo_capacity(db, pid);
    if cap_wt > 0 && cur_wt + i64::from(add_qty) > cap_wt {
        return Err(Box::new(err(
            "cargo_full",
            format!("Not enough cargo space ({cur_wt}/{cap_wt})."),
        )));
    }
    Ok(())
}

pub fn buy_item_cmd(item_id: &str, qty: u32, ctx: &mut ActionCtx<'_>) -> Reply {
    let sc = match resolve_sect_hq_ctx(
        ctx,
        "You must be at your sect's headquarters to buy from the treasury.",
    ) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let (pid, sid, sect_key) = (sc.pid, sc.sid, sc.sect_key.as_str());
    if let Err(r) = crate::actions::dao::check_righteous_sect_trade_for_sect(pid, sid, ctx) {
        return *r;
    }
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let (my_rank, my_realm, tp_lv, have_standing) =
        (sc.rank.as_str(), sc.realm, sc.tp_lv, sc.standing);
    let abs_s = ctx.abs_season();

    // First check deterministic seasonal treasury stock (`IC-16(5)`).
    if let Some(sect_snap) = ctx.db.sects.get(sid).cloned() {
        let seasonal_stock =
            sim_world::sects::economy::treasury_stock_for(&sect_snap, abs_s, gd, ctx.db);
        if let Some(entry) = seasonal_stock.into_iter().find(|e| e.item_id == item_id) {
            if sim_world::sects::members::rank_order(my_rank)
                < sim_world::sects::members::rank_order(&entry.min_rank)
            {
                return err("rank_too_low", format!("Requires rank {}.", entry.min_rank));
            }
            if let Some(tpl_id) = entry.template_id.as_deref() {
                let terms_opt = if entry.kind == "cong_phap" {
                    pavilion_manual_terms(gd, sect_key, tpl_id)
                } else if entry.kind == "diagram_manual" {
                    pavilion_diagram_terms(gd, sect_key, tpl_id)
                } else {
                    None
                };
                if let Some(terms) = terms_opt
                    && let Err(r) = check_pavilion_terms(my_rank, have_standing, &terms)
                {
                    return *r;
                }
            }
            if my_realm < i64::from(entry.min_realm) {
                return err("realm_too_low", format!("Needs realm {}.", entry.min_realm));
            }
            if entry.min_skill > 0
                && entry.kind == "diagram_manual"
                && tp_lv < i64::from(entry.min_skill)
            {
                return err(
                    "skill_too_low",
                    format!("Needs Trận Pháp level {}.", entry.min_skill),
                );
            }
            let dedup_key = format!("sect_shop_bought:{sid}:{}", entry.item_id);
            if ctx
                .db
                .people
                .get(pid)
                .and_then(|p| p.extras.get(&dedup_key))
                .and_then(Value::as_i64)
                == Some(abs_s)
            {
                return err(
                    "already_bought_this_season",
                    format!("You already bought '{}' this season.", entry.name),
                );
            }
            let buy_qty = entry.qty.max(1);
            if let Err(r) = check_cargo_space(ctx.db, pid, buy_qty) {
                return *r;
            }
            if !can_alloc_table_ids(ctx.db, "items", 1) {
                return err("alloc_failed", "item ID allocation failed");
            }
            let is_contrib_manual = entry.cost_lt <= 0.0
                && matches!(entry.kind.as_str(), "diagram_manual" | "cong_phap");
            return match buy_sect_item(ctx.db, sid, pid, entry.cost_lt, entry.cost_contrib) {
                Ok(res) if res.ok => {
                    if let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items")) {
                        let mut extras = sim_core::OrdMap::new();
                        extras.insert("sect_owner_id".to_owned(), Value::String(sid.to_string()));
                        ctx.db.upsert_item(
                            iid,
                            sim_data::ItemRecord {
                                id: iid.to_string(),
                                template_id: entry.template_id.clone(),
                                name: Some(entry.name.clone()),
                                kind: Some(entry.kind.clone()),
                                owner_id: Some(pid.to_string()),
                                diagram_id: (entry.kind == "diagram_manual")
                                    .then(|| entry.template_id.clone())
                                    .flatten(),
                                tech_id: (entry.kind == "cong_phap")
                                    .then(|| entry.template_id.clone())
                                    .flatten(),
                                age: entry.age,
                                quality: entry.quality.map(|qv| Value::Number(qv.into())),
                                rarity: Some(entry.rarity),
                                bound: (entry.bound || is_contrib_manual).then_some(true),
                                market_bought: Some(true),
                                shelf_protected: Some(true),
                                qty: Some(f64::from(buy_qty)),
                                value: Some(entry.market_value),
                                extras,
                                ..sim_data::ItemRecord::default()
                            },
                        );
                    }
                    if let Some(p) = ctx.db.people.get_mut(pid) {
                        p.extras.insert(dedup_key, Value::Number(abs_s.into()));
                    }
                    ack(
                        "sect_buy_item",
                        format!(
                            "bought {buy_qty}x {} ({:.0} LT, {:.0} contrib)",
                            entry.name, entry.cost_lt, entry.cost_contrib
                        ),
                    )
                }
                Ok(res) => err(&res.code, res.detail),
                Err(e) => err("sect_error", e.to_string()),
            };
        }
    }

    // Next check real owned sect treasury inventory (`sect:<sid>`).
    let sect_owner = format!("sect:{sid}");
    let usable_treasury = |it: &sim_data::ItemRecord| {
        it.owner_id.as_deref() == Some(sect_owner.as_str())
            && it.bound != Some(true)
            && it.reserved != Some(true)
            && it.consigned != Some(true)
            && it.lost != Some(true)
            && it.extras.get("destroyed_year").is_none_or(Value::is_null)
    };
    let treasury_iid = parse_item_id(item_id)
        .filter(|&iid| ctx.db.items.get(iid).is_some_and(usable_treasury))
        .or_else(|| {
            ctx.db
                .items_by_owner(&sect_owner)
                .iter()
                .copied()
                .find(|&iid| {
                    ctx.db.items.get(iid).is_some_and(|it| {
                        usable_treasury(it)
                            && (item_template_id(it) == item_id
                                || it.named.as_deref() == Some(item_id))
                    })
                })
        });
    if let Some(iid) = treasury_iid
        && let Some(snap) = ctx.db.items.get(iid).cloned()
    {
        let buyer = PavilionBuyer {
            sect_key,
            rank: my_rank,
            realm: my_realm,
            formation_skill: tp_lv,
            standing: have_standing,
        };
        if let Err(r) = check_treasury_item(gd, &buyer, &snap) {
            return *r;
        }
        let avail = snap.qty.unwrap_or(1.0).max(1.0);
        let buy_qty = qty.max(1).min(avail.floor().max(1.0) as u32);
        if let Err(r) = check_cargo_space(ctx.db, pid, buy_qty) {
            return *r;
        }
        if !can_alloc_table_ids(ctx.db, "items", 1) {
            return err("alloc_failed", "item ID allocation failed");
        }
        let unit_lt = (sim_world::economy::market_eval::v_appraised(&snap) as f64)
            .max(snap.value.unwrap_or(10.0))
            .max(1.0);
        let cost_lt = (unit_lt * f64::from(buy_qty)).round();
        return match buy_sect_item(ctx.db, sid, pid, cost_lt, 0.0) {
            Ok(res) if res.ok => {
                if f64::from(buy_qty) + 1e-6 >= avail {
                    let _ = ctx.db.set_item_owner(iid, Some(pid.to_string()));
                } else if let Some(new_id) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items")) {
                    if let Some(it) = ctx.db.items.get_mut(iid) {
                        it.qty = Some(avail - f64::from(buy_qty));
                    }
                    let mut copy = snap.clone();
                    copy.id = new_id.to_string();
                    copy.owner_id = Some(pid.to_string());
                    copy.qty = Some(f64::from(buy_qty));
                    ctx.db.upsert_item(new_id, copy);
                }
                ack(
                    "sect_buy_item",
                    format!(
                        "bought {buy_qty}x {} ({cost_lt:.0} LT)",
                        snap.name.as_deref().unwrap_or(item_id)
                    ),
                )
            }
            Ok(res) => err(&res.code, res.detail),
            Err(e) => err("sect_error", e.to_string()),
        };
    }

    let taught = find_taught_entry(gd, sect_key, item_id);
    if let Some((entry, _)) = taught {
        let need_rank = entry
            .get("rank")
            .and_then(DataVal::as_str)
            .unwrap_or("ngoai_mon");
        if sim_world::sects::members::rank_order(my_rank)
            < sim_world::sects::members::rank_order(need_rank)
        {
            return err("rank_too_low", format!("Requires rank {need_rank}."));
        }
    }
    let entry_price = taught
        .and_then(|(e, _)| e.get("price_lt").or_else(|| e.get("cost_lt")))
        .and_then(DataVal::as_f64);
    let entry_contrib = taught
        .and_then(|(e, _)| e.get("contrib_cost").or_else(|| e.get("cost_contrib")))
        .and_then(DataVal::as_f64);
    let single_price = |default_lt: f64| -> (f64, f64) {
        if let Some(lt) = entry_price {
            (lt.max(0.0), 0.0)
        } else if let Some(cp) = entry_contrib {
            (0.0, cp.max(0.0))
        } else {
            (default_lt.max(0.0), 0.0)
        }
    };
    let q = qty.max(1);
    let (item_name, item_kind, unit_lt, unit_contrib, stackable, diag_id, tech_id, tier, grade) =
        if let Some(d) = gd.crafting_diagrams.diagrams.get_by_key(item_id) {
            let Some(terms) = pavilion_diagram_terms(gd, sect_key, item_id) else {
                return err(
                    "not_in_catalog",
                    format!("'{item_id}' is not offered by this sect."),
                );
            };
            if let Err(r) = check_pavilion_terms(my_rank, have_standing, &terms) {
                return *r;
            }
            let tier0 = i64::from(d.grade).clamp(0, 4);
            let (lt, cp) =
                entry_price.map_or((0.0, terms.contrib_cost.max(0.0)), |p| (p.max(0.0), 0.0));
            (
                d.name.clone(),
                "diagram_manual",
                lt,
                cp,
                false,
                Some(d.id.clone()),
                None,
                Some(tier0),
                Some(tier0),
            )
        } else if let Some(cp_def) = gd.items_cong_phap.templates.get_by_key(item_id) {
            let Some(terms) = pavilion_manual_terms(gd, sect_key, item_id) else {
                return err(
                    "not_in_catalog",
                    format!("'{item_id}' is not offered by this sect."),
                );
            };
            if let Err(r) = check_pavilion_terms(my_rank, have_standing, &terms) {
                return *r;
            }
            let tier0 = i64::from(cp_def.tier).clamp(0, 4);
            let (lt, cp) =
                entry_price.map_or((0.0, terms.contrib_cost.max(0.0)), |p| (p.max(0.0), 0.0));
            (
                cp_def.name.clone(),
                "cong_phap",
                lt,
                cp,
                false,
                None,
                Some(cp_def.id.clone()),
                Some(tier0),
                None,
            )
        } else if let Some(r) = gd.items_recipes.recipes.get_by_key(item_id) {
            if taught.is_none() {
                return err(
                    "not_in_catalog",
                    format!("'{item_id}' is not stocked by this sect."),
                );
            }
            let (lt, cp) = single_price(r.price.max(20.0));
            (
                r.name.clone(),
                "pill",
                lt,
                cp,
                true,
                None,
                None,
                Some((i64::from(r.min_level) - 1).clamp(0, 4)),
                None,
            )
        } else if let Some(h) = gd.items_herbs.herbs.get_by_key(item_id) {
            if taught.is_none() {
                return err(
                    "not_in_catalog",
                    format!("'{item_id}' is not stocked by this sect."),
                );
            }
            let (lt, cp) = single_price(h.base_value.max(10.0));
            (h.name.clone(), "herb", lt, cp, true, None, None, None, None)
        } else if let Some(t) = gd.crafting_talismans.talismans.get_by_key(item_id) {
            if taught.is_none() {
                return err(
                    "not_in_catalog",
                    format!("'{item_id}' is not stocked by this sect."),
                );
            }
            let (lt, cp) = single_price(
                t.fields
                    .get("base_value")
                    .and_then(DataVal::as_f64)
                    .unwrap_or(25.0),
            );
            let ft = t
                .fields
                .get("fixed_tier")
                .and_then(DataVal::as_i64)
                .map(|v| v.clamp(0, 4));
            (
                t.name_en.clone(),
                "talisman",
                lt,
                cp,
                true,
                None,
                None,
                ft,
                None,
            )
        } else if let Some(m) = gd.items_materials.get_by_key(item_id) {
            if taught.is_none() {
                return err(
                    "not_in_catalog",
                    format!("'{item_id}' is not stocked by this sect."),
                );
            }
            let (lt, cp) = single_price(m.base_value.max(5.0));
            (
                m.name.clone(),
                "material",
                lt,
                cp,
                true,
                None,
                None,
                Some((i64::from(m.rarity) - 1).clamp(0, 4)),
                None,
            )
        } else {
            return err(
                "not_in_catalog",
                format!("Item '{item_id}' is not in the sect treasury catalog."),
            );
        };

    let dedup_key = format!("sect_shop_bought:{sid}:{item_id}");
    if !stackable
        && ctx
            .db
            .people
            .get(pid)
            .and_then(|p| p.extras.get(&dedup_key))
            .and_then(Value::as_i64)
            == Some(abs_s)
    {
        return err(
            "already_bought_this_season",
            format!("You already obtained '{item_name}' from the treasury this season."),
        );
    }
    let buy_qty = if stackable { q } else { 1 };
    if let Err(r) = check_cargo_space(ctx.db, pid, buy_qty) {
        return *r;
    }
    let (cost_lt, cost_contrib) = (
        unit_lt * f64::from(buy_qty),
        unit_contrib * f64::from(buy_qty),
    );
    if !can_alloc_table_ids(ctx.db, "items", 1) {
        return err("alloc_failed", "item ID allocation failed");
    }
    let bind_manual = cost_lt <= 0.0 && matches!(item_kind, "diagram_manual" | "cong_phap");
    match buy_sect_item(ctx.db, sid, pid, cost_lt, cost_contrib) {
        Ok(res) if res.ok => {
            if let Some(iid) = sim_core::ItemId::from_u32(ctx.db.alloc_id("items")) {
                let mut extras = sim_core::OrdMap::new();
                extras.insert("sect_owner_id".to_owned(), Value::String(sid.to_string()));
                ctx.db.upsert_item(
                    iid,
                    sim_data::ItemRecord {
                        id: iid.to_string(),
                        template_id: Some(item_id.to_owned()),
                        name: Some(item_name.clone()),
                        kind: Some(item_kind.to_owned()),
                        owner_id: Some(pid.to_string()),
                        diagram_id: diag_id,
                        tech_id,
                        tier,
                        grade,
                        bound: bind_manual.then_some(true),
                        market_bought: Some(true),
                        shelf_protected: Some(true),
                        qty: Some(f64::from(buy_qty)),
                        value: (unit_lt > 0.0).then_some(unit_lt),
                        extras,
                        ..sim_data::ItemRecord::default()
                    },
                );
            }
            if !stackable && let Some(p) = ctx.db.people.get_mut(pid) {
                p.extras.insert(dedup_key, Value::Number(abs_s.into()));
            }
            ack(
                "sect_buy_item",
                format!(
                    "bought {buy_qty}x {item_name} ({cost_lt:.0} LT, {cost_contrib:.0} contrib)"
                ),
            )
        }
        Ok(res) => err(&res.code, res.detail),
        Err(e) => err("sect_error", e.to_string()),
    }
}

pub fn learn_manual_cmd(manual_id: &str, ctx: &mut ActionCtx<'_>) -> Reply {
    let sc = match resolve_sect_hq_ctx(
        ctx,
        "Visit your sect's headquarters to study in the Scripture Pavilion.",
    ) {
        Ok(v) => v,
        Err(r) => return *r,
    };
    let (pid, sid, sect_key) = (sc.pid, sc.sid, sc.sect_key.as_str());
    if let Err(r) = crate::actions::dao::check_righteous_sect_trade_for_sect(pid, sid, ctx) {
        return *r;
    }
    let Some(gd) = ctx.game_data else {
        return err("no_data", "game data not loaded");
    };
    let st_key = standing_key(sid, pid);
    if let Some(ddef) = gd.crafting_diagrams.diagrams.get_by_key(manual_id) {
        let Some(terms) = pavilion_diagram_terms(gd, sect_key, manual_id) else {
            return err(
                "manual_not_found",
                format!("'{manual_id}' is not taught in your sect's Scripture Pavilion."),
            );
        };
        if let Err(r) = check_pavilion_terms(&sc.rank, sc.standing, &terms) {
            return *r;
        }
        let already = ctx.db.people.get(pid).is_some_and(|p| {
            p.known_diagrams.iter().any(|v| {
                v.as_str() == Some(manual_id)
                    || v.get("id").and_then(Value::as_str) == Some(manual_id)
            })
        });
        if already {
            return err("already_known", format!("You already know '{manual_id}'."));
        }
        let min_realm = ddef
            .fields
            .get("realm_min")
            .and_then(DataVal::as_i64)
            .unwrap_or(0);
        let min_skill = ddef
            .fields
            .get("skill_min")
            .and_then(DataVal::as_i64)
            .unwrap_or(0);
        if sc.realm < min_realm {
            return err("realm_too_low", format!("Needs realm {min_realm}."));
        }
        if sc.tp_lv < min_skill {
            return err(
                "skill_too_low",
                format!("Needs Trận Pháp level {min_skill}."),
            );
        }
        let have = ctx.db.standing.get(&st_key).map_or(0.0, |s| s.contribution);
        if have < terms.contrib_cost {
            return err(
                "insufficient_contribution",
                format!(
                    "Need {:.0} contribution (have {have:.0}).",
                    terms.contrib_cost
                ),
            );
        }
        if let Some(st) = ctx.db.standing.get_mut(&st_key) {
            st.contribution = (have - terms.contrib_cost).max(0.0);
        }
        if let Some(p) = ctx.db.people.get_mut(pid) {
            p.known_diagrams.push(Value::String(manual_id.to_owned()));
        }
        crate::codex_discovery::note_recipe(ctx.session, ctx.db, manual_id);
        return ack(
            "sect_learn_manual",
            format!(
                "learned diagram {manual_id} ({:.0} contrib)",
                terms.contrib_cost
            ),
        );
    }
    let Some(terms) = pavilion_manual_terms(gd, sect_key, manual_id) else {
        return err(
            "manual_not_found",
            format!("'{manual_id}' is not taught in your sect's Scripture Pavilion."),
        );
    };
    if let Err(r) = check_pavilion_terms(&sc.rank, sc.standing, &terms) {
        return *r;
    }
    let Some(cp) = gd.items_cong_phap.templates.get_by_key(manual_id) else {
        return err(
            "manual_not_found",
            format!("Manual '{manual_id}' is not in the Scripture Pavilion."),
        );
    };
    if ctx
        .db
        .people
        .get(pid)
        .is_some_and(|p| p.techniques.contains_key(manual_id))
    {
        return err("already_known", format!("You already know '{manual_id}'."));
    }
    if let Some(person) = ctx.db.people.get(pid) {
        let lc = sim_rules::character::linh_can::LinhCan::from_person(person);
        let names: Vec<String> = cp
            .names
            .as_list()
            .map(|l| {
                l.iter()
                    .filter_map(DataVal::as_str)
                    .map(str::to_owned)
                    .collect()
            })
            .unwrap_or_default();
        if !names.is_empty() && !names.iter().any(|n| lc.has(n)) {
            return err(
                "unusable_technique",
                "Your spiritual root does not match this technique.",
            );
        }
    }
    let res = learn_sect_manual(ctx.db, sid, pid, manual_id, terms.contrib_cost);
    if res.ok {
        let def = crate::actions::turn_cult::build_tech_def_from_template(cp, false);
        if let Some(p) = ctx.db.people.get_mut(pid)
            && let Some(rec) = p.techniques.get_mut(manual_id)
        {
            rec.def = Some(std::sync::Arc::new(def));
        }
        crate::codex_discovery::note_technique(ctx.session, ctx.db, manual_id);
        ack("sect_learn_manual", format!("learned {manual_id}"))
    } else {
        err(&res.code, res.detail)
    }
}
