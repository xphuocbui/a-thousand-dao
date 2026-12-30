//! Shadow-market pool, hub, scandal, and item-grant helpers split from `world_misc_auction.rs`.

use serde_json::{Value, json};
use sim_api::Reply;
use sim_core::{ItemId, PersonId};
use sim_data::{DataVal, ItemRecord, NamedItemDef};
use sim_state::{Holder, MarketKey, MoneyCause};

use crate::actions::{ActionCtx, err, parse_place_id};

pub(super) fn build_shadow_named_item(
    gd_opt: Option<&sim_data::GameData>,
    iid: ItemId,
    n: &NamedItemDef,
    tier0: i64,
    pid: PersonId,
    cost: f64,
    maker_id: Option<String>,
) -> ItemRecord {
    let grade_i = i64::from(n.grade.max(1));
    let (atk, def) = gd_opt.map_or((0.0, 0.0), |gd| {
        let base_dv = gd
            .items_artifacts
            .bases
            .iter()
            .find(|b| b.get("id").and_then(DataVal::as_str) == Some(n.base.as_str()));
        let g_pm = gd
            .items_artifacts
            .grades
            .iter()
            .find(|g| g.get("rank").and_then(DataVal::as_i64) == Some(grade_i))
            .and_then(|g| g.get("power_mult"))
            .and_then(DataVal::as_f64)
            .unwrap_or(1.0);
        let t_ps = gd
            .items_artifacts
            .tiers
            .get(tier0 as usize)
            .and_then(|t| t.get("power_scale"))
            .and_then(DataVal::as_f64)
            .unwrap_or(1.0);
        let scale = g_pm * t_ps;
        let ba = base_dv
            .and_then(|b| b.get("attack"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0);
        let bd = base_dv
            .and_then(|b| b.get("defense"))
            .and_then(DataVal::as_f64)
            .unwrap_or(0.0);
        (ba * scale, bd * scale)
    });
    let mut rec = ItemRecord {
        id: iid.to_string(),
        kind: Some("artifact".to_owned()),
        owner_id: Some(pid.to_string()),
        maker_id,
        qty: Some(1.0),
        tier: Some(tier0),
        attack: (atk > 0.0).then_some(atk),
        defense: (def > 0.0).then_some(def),
        value: Some(cost),
        ..ItemRecord::default()
    };
    crate::actions::refining::hydrate_named_item_fields(&mut rec, n);
    rec.extras
        .insert("shadow_origin".to_owned(), Value::Bool(true));
    rec
}

pub(crate) fn is_at_black_market(ctx: &ActionCtx<'_>, pid: PersonId) -> bool {
    let Some(pl) = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .and_then(parse_place_id)
        .and_then(|lid| ctx.db.places.get(lid))
    else {
        return false;
    };
    if pl.kind.as_deref() == Some("black_market")
        || pl.extras.get("black_market_hub").and_then(Value::as_bool) == Some(true)
    {
        return true;
    }
    // RC-W5AR4-05: Authoritative non-negative `continent_id`, falling back to numeric `id` only
    // when `continent_id` is absent or negative (matching `world_market_shadow.rs`).
    let id_num = pl.id.strip_prefix('l').and_then(|s| s.parse::<i64>().ok());
    let eff_pid = pl.continent_id.filter(|&c| c >= 0).or(id_num);
    ctx.game_data
        .and_then(|gd| gd.economy.sections.get("black_markets"))
        .and_then(|bm| bm.get("hubs"))
        .and_then(DataVal::as_list)
        .is_some_and(|hubs| {
            hubs.iter().any(|h| {
                h.get("place_id")
                    .and_then(DataVal::as_i64)
                    .is_some_and(|hub_pid| eff_pid == Some(hub_pid))
            })
        })
}

pub(super) fn black_market_hub_params(
    ctx: &ActionCtx<'_>,
    loc_s: &str,
) -> (f64, f64, f64, f64, f64, Option<String>) {
    let bm = ctx
        .game_data
        .and_then(|gd| gd.economy.sections.get("black_markets"));
    let def_ratio = bm
        .and_then(|s| s.get("default_fence_buyback_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.72);
    let cap_frac = bm
        .and_then(|s| s.get("fence_pool_cap_frac"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.25);
    let def_risk = bm
        .and_then(|s| s.get("scandal_risk_base"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.15);
    let per_stack = bm
        .and_then(|s| s.get("thien_xu_heat_risk_per_stack"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.05);
    let heat_cap = bm
        .and_then(|s| s.get("thien_xu_heat_risk_cap"))
        .and_then(DataVal::as_f64)
        .unwrap_or(0.30);
    let loc_num = loc_s.strip_prefix('l').and_then(|s| s.parse::<i64>().ok());
    let cont_id = parse_place_id(loc_s)
        .and_then(|lid| ctx.db.places.get(lid))
        .and_then(|pl| pl.continent_id)
        .filter(|&c| c >= 0);
    let eff_pid = cont_id.or(loc_num);
    let hub = bm
        .and_then(|s| s.get("hubs"))
        .and_then(DataVal::as_list)
        .and_then(|list| {
            list.iter().find(|h| {
                h.get("place_id")
                    .and_then(DataVal::as_i64)
                    .is_some_and(|hp| eff_pid == Some(hp))
            })
        });
    let ratio = hub
        .and_then(|h| h.get("fence_buyback_mult"))
        .and_then(DataVal::as_f64)
        .unwrap_or(def_ratio);
    let risk = hub
        .and_then(|h| h.get("scandal_risk"))
        .and_then(DataVal::as_f64)
        .unwrap_or(def_risk);
    let sov = hub
        .and_then(|h| h.get("sovereign_sect"))
        .and_then(DataVal::as_str)
        .map(str::to_owned);
    (ratio, cap_frac, risk, per_stack, heat_cap, sov)
}

pub(super) fn apply_scandal_roll(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    sov_key: Option<&str>,
    base_risk: f64,
    per_stack: f64,
    heat_cap: f64,
) -> bool {
    let cur_heat = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.extras.get("thien_xu_heat"))
        .and_then(Value::as_i64)
        .unwrap_or(0)
        .max(0);
    let risk = (base_risk + (cur_heat as f64 * per_stack).min(heat_cap)).clamp(0.0, 1.0);
    let busted = f64::from(ctx.rng.randf()) < risk;
    if !busted {
        return false;
    }
    let bm = ctx
        .game_data
        .and_then(|gd| gd.economy.sections.get("black_markets"));
    let sov_hit = bm
        .and_then(|s| s.get("black_market_scandal_standing_hit"))
        .and_then(DataVal::as_f64)
        .unwrap_or(-15.0);
    let tx_hit = bm
        .and_then(|s| s.get("black_market_thien_xu_standing_hit"))
        .and_then(DataVal::as_f64)
        .unwrap_or(-10.0);
    let sov_sid = sov_key.and_then(|sk| {
        ctx.db
            .sects
            .iter()
            .find(|(_, s)| s.key == sk)
            .map(|(id, _)| id)
    });
    if let Some(sid) = sov_sid {
        let _ = sim_world::sects::members::change_standing(ctx.db, sid, pid, sov_hit, 0.0);
    }
    let tx_sid = ctx
        .db
        .sects
        .iter()
        .find(|(_, s)| s.key == "thien_xu")
        .map(|(id, _)| id);
    if let Some(sid) = tx_sid
        && Some(sid) != sov_sid
    {
        let _ = sim_world::sects::members::change_standing(ctx.db, sid, pid, tx_hit, 0.0);
    }
    if let Some(p) = ctx.db.people.get_mut(pid) {
        p.extras
            .insert("thien_xu_heat".to_owned(), json!(cur_heat + 1));
        p.extras
            .insert("thien_xu_heat_last_decay_year".to_owned(), json!(ctx.year));
    }
    true
}

pub(crate) struct SimpleItemSpec<'a> {
    pub(crate) tpl: &'a str,
    pub(crate) name: &'a str,
    pub(crate) kind: &'a str,
    pub(crate) qty: f64,
    pub(crate) tier: i64,
    pub(crate) grade: i64,
    pub(crate) value: f64,
    pub(crate) rarity: Option<i64>,
    pub(crate) element: Option<&'a str>,
    pub(crate) extras: sim_core::OrdMap<String, Value>,
}

pub(crate) fn grant_simple_item(ctx: &mut ActionCtx<'_>, pid: PersonId, spec: SimpleItemSpec<'_>) {
    if let Some(iid) = ItemId::from_u32(ctx.db.alloc_id("items")) {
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
                rarity: spec.rarity,
                element: spec.element.map(str::to_owned),
                extras: spec.extras,
                ..ItemRecord::default()
            },
        );
    }
}

/// Strictly resolves the local market pool (NO remote market fallback).
pub(crate) fn resolve_local_market_key(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    sov_key: Option<&str>,
) -> Option<MarketKey> {
    if let Some(sk) = sov_key
        && let Some((sid, _)) = ctx.db.sects.iter().find(|(_, s)| s.key == sk)
    {
        let s_str = sid.to_string();
        if ctx.db.markets.contains_key(&format!("mk:{s_str}")) {
            return Some(MarketKey(s_str));
        }
    }
    let reg_id = ctx
        .db
        .people
        .get(pid)
        .and_then(|p| p.location_id.as_deref())
        .and_then(parse_place_id)
        .and_then(|l| ctx.db.places.get(l)?.region_id.clone());
    if let Some(rid) = reg_id.as_deref() {
        let mk_id = sim_world::economy::market_of_region(ctx.db, rid);
        if let Some(ms) = mk_id.strip_prefix("mk:")
            && ctx.db.markets.contains_key(&mk_id)
        {
            return Some(MarketKey(ms.to_owned()));
        }
        if let Some((k, _)) = ctx
            .db
            .markets
            .iter()
            .find(|(_, m)| match m.fields.get("regions") {
                Some(Value::Array(arr)) => arr.iter().any(|v| v.as_str() == Some(rid)),
                Some(Value::Object(map)) => map.contains_key(rid),
                _ => false,
            })
            && let Some(ms) = k.strip_prefix("mk:")
        {
            return Some(MarketKey(ms.to_owned()));
        }
    }
    None
}

pub(super) fn pay_from_local_market_pool(
    ctx: &mut ActionCtx<'_>,
    pid: PersonId,
    payee: &Holder,
    amount: f64,
    cause: &str,
) -> Result<(), Box<Reply>> {
    let Some(mk) = resolve_local_market_key(ctx, pid, None) else {
        return Err(Box::new(err(
            "no_market_pool",
            "No local market pool can cover this payout.",
        )));
    };
    let pool = Holder::Pool(mk.clone());
    let floor = ctx.db.ledger.pool_reserve_floor(&mk);
    if ctx.db.ledger.balance(&pool) - floor < amount {
        return Err(Box::new(err(
            "insufficient_market_pool",
            "Local market pool lacks spirit stones above its reserve floor.",
        )));
    }
    ctx.db
        .ledger
        .transfer(&pool, payee, amount, &MoneyCause::Moved(cause.to_owned()))
        .map(|_| ())
        .map_err(|e| Box::new(err("ledger_error", e.to_string())))
}
