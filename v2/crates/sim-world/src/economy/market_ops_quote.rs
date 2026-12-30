//! Market quote slippage, Formula G/L1/Presence/VIP modifiers, stock adjustments,
//! bought/sold item mutations, and trade telemetry.

use serde_json::{Value, json};
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, SectId, gmath};
use sim_data::ItemRecord;
use sim_state::{WorldDb, parse_prefixed_id};

use super::{BuyTarget, CLASSES, CRAFTED, SellLot, class_entry, place_kind};
use crate::economy::economy_config;
use crate::economy::goods::{SPIRIT_STONE_ORE, goods_catalogue, is_raw_class};
use crate::economy::market_eval::items_stack_compatible;
use crate::economy::outbound::{refund_departed_item_tree, release_outbound_refs};
use crate::economy::world_economy::{kind_of_class, local_price, scarcity_factor};
use crate::economy::world_economy_flows::sects_at_war;
use crate::provinces::great_projects::{STANDING_INTACT, cached_kind_spec, h_red, paying_sect};

/// Openness tariff (`None` when `openness == 0` / embargoed; never clamps `0 -> 1`).
pub fn import_tariff(db: &WorldDb, mkey: &str) -> Option<f64> {
    let openness = db
        .markets
        .get(&mkey.to_owned())
        .and_then(|m| m.fields.get("sect_id"))
        .and_then(Value::as_str)
        .and_then(|s| s.parse::<SectId>().ok())
        .and_then(|sid| db.sects.get(sid))
        .and_then(|s| s.dials.as_ref())
        .and_then(|d| d.get("openness"))
        .and_then(Value::as_i64)
        .unwrap_or(2);
    if openness <= 0 {
        return None;
    }
    let idx = openness.clamp(1, 4) as usize;
    economy_config()
        .links
        .tariff
        .get(idx)
        .and_then(|t| *t)
        .or(Some(0.12))
}

fn charm_offset(mi_luc: f64) -> f64 {
    let sh = &economy_config().shop;
    gmath::clamp_f64((mi_luc - 50.0) * sh.ch_step, -sh.ch_max, sh.ch_max)
}

fn m_buy_factor(b_pct: f64) -> f64 {
    if b_pct < 0.0 {
        let sh = &economy_config().shop;
        let x = -b_pct / 100.0;
        1.0 - sh.buy_discount_asym * x / (x + sh.buy_discount_half).max(1e-9)
    } else {
        1.0 + b_pct / 100.0
    }
}

fn m_sell_factor(s_pct: f64) -> f64 {
    let sh = &economy_config().shop;
    if s_pct > 0.0 {
        let x = s_pct / 100.0;
        1.0 + sh.sell_bonus_asym * x / (x + sh.sell_bonus_half).max(1e-9)
    } else {
        (1.0 + s_pct / 100.0).max(sh.sell_penalty_floor)
    }
}

fn actor_trade_mods(db: &WorldDb, actor_id: Option<PersonId>, mkey: &str) -> (f64, f64, f64, f64) {
    let Some(pid) = actor_id else {
        return (50.0, 0.0, 0.0, 0.0);
    };
    let Some(p) = db.people.get(pid) else {
        return (50.0, 0.0, 0.0, 0.0);
    };
    let mi_luc = p.thien_phu.as_ref().map_or(50.0, |tp| tp.mi_luc);
    let msid = db
        .markets
        .get(&mkey.to_owned())
        .and_then(|m| m.fields.get("sect_id"))
        .and_then(Value::as_str)
        .unwrap_or("");
    let standing = if msid.is_empty() {
        0.0
    } else {
        let key = format!("{msid}:{pid}");
        db.standing
            .get(&key)
            .map_or(0.0, |s| s.standing.clamp(-100.0, 100.0))
    };
    let b_pct = p
        .extras
        .get("buy_price_pct")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    let s_pct = p
        .extras
        .get("sell_price_pct")
        .and_then(Value::as_f64)
        .unwrap_or(0.0);
    (mi_luc, standing, b_pct, s_pct)
}

/// Maximum effective raw-good sell multiplier under T-042 actor trade mods (`0.98` for
/// `bm_raw = 1.10, sr_raw = 0.90`). Shared SSOT with `sects::economy_treasury::max_sell_total_for`.
#[must_use]
pub fn raw_sell_eff_ceil(bm_raw: f64, sr_raw: f64) -> f64 {
    (bm_raw.min(1.0) - 0.02).max(sr_raw)
}

/// Request parameters for [`simulate_sell_batch_payouts`].
pub struct SellBatchSimReq<'a> {
    pub seller_id: Option<PersonId>,
    pub place_id: &'a str,
    pub good_id: &'a str,
    pub origin_market: Option<&'a str>,
    pub max_qty: u32,
    pub tariff_override: Option<f64>,
}

/// Simulates exact cumulative integer sell payouts for selling `1..=max_qty` units of `good_id`
/// at `place_id`, sharing the exact Formula G + VIP `dp_mult` + per-unit `floori` inner loop of
/// [`quote_sell_lots`] and [`super::bulk_sell`] (`RC-W5AR4-04`).
#[must_use]
pub fn simulate_sell_batch_payouts(db: &WorldDb, req: &SellBatchSimReq<'_>) -> Option<Vec<i64>> {
    let (mkey, _) = super::market_for_place(db, req.place_id)?;
    let t = super::resolve_buy_target(db, &mkey, req.good_id, 0.0)?;
    if req.max_qty == 0 {
        return Some(Vec::new());
    }
    let cfg = economy_config();
    let mut out = Vec::with_capacity(req.max_qty as usize);
    if t.template_id == SPIRIT_STONE_ORE {
        let fixed = cfg.shop.linh_thach_khoang_sell;
        for q in 1..=req.max_qty {
            out.push(gmath::floori(fixed * f64::from(q) + 1e-6));
        }
        return Some(out);
    }
    let tar = req
        .tariff_override
        .unwrap_or_else(|| import_tariff(db, &mkey).unwrap_or(0.0));
    let dp_mult = vip_broker_terms(db, req.seller_id, req.place_id).map_or(1.0, |(_, dp)| dp);
    let (bucket, p_idx) = lookup_market_price(db, &mkey, &t.class_id);
    let tar_mult = if req
        .origin_market
        .is_some_and(|o| !o.is_empty() && o != mkey)
    {
        (1.0 - tar).max(0.0)
    } else {
        1.0
    };
    let unit = effective_shop_unit_price(
        db,
        &ShopUnitPriceReq {
            actor_id: req.seller_id,
            place_id: req.place_id,
            mkey: &mkey,
            class_id: &t.class_id,
            bucket,
            p_idx,
            unit_value: t.unit_value,
            template_id: &t.template_id,
            buy: false,
        },
    ) * tar_mult;
    let Some(base_demand) = place_demand(db, &mkey, req.place_id, &t.class_id) else {
        for q in 1..=req.max_qty {
            out.push(gmath::floori(unit * f64::from(q) + 1e-6));
        }
        return Some(out);
    };
    let demand = (base_demand * dp_mult).max(1.0);
    let eps = cfg
        .classes
        .eps
        .get(kind_of_class(&t.class_id))
        .copied()
        .unwrap_or(0.6);
    let mut sold = sold_at(db, &mkey, req.place_id, &t.class_id);
    let mut total = 0.0_f64;
    for _ in 0..req.max_qty {
        sold += t.unit_value;
        let raw = unit * gmath::pow(1.0 + sold / demand, -eps);
        if raw >= 1e-6 {
            let unit_out = if raw >= 1.0 {
                gmath::floori(raw + 1e-9) as f64
            } else {
                raw
            };
            total += unit_out;
        }
        out.push(gmath::floori(total + 1e-6));
    }
    Some(out)
}

/// Request parameters for [`effective_shop_unit_price`].
pub(super) struct ShopUnitPriceReq<'a> {
    pub(super) actor_id: Option<PersonId>,
    pub(super) place_id: &'a str,
    pub(super) mkey: &'a str,
    pub(super) class_id: &'a str,
    pub(super) bucket: &'a str,
    pub(super) p_idx: f64,
    pub(super) unit_value: f64,
    pub(super) template_id: &'a str,
    pub(super) buy: bool,
}

/// Great Project VIP Broker (`thuong_hoi_quan`) terms `(bm_eff, dp_mult)` when intact, completed,
/// and Formula F5 access passes (`RC6-03-P2-03`: own-ground, host/lord sect member, GP patron,
/// honored standing >= 75, or active seasonal `gp_access_toggles` pass; refused on hostile <= -30
/// or bilateral war).
fn vip_broker_terms(
    db: &WorldDb,
    actor_id: Option<PersonId>,
    place_id: &str,
) -> Option<(f64, f64)> {
    let gp = db.great_projects.get(&place_id.to_owned())?;
    let spec = cached_kind_spec(&gp.kind);
    if gp.kind != "thuong_hoi_quan"
        || gp.standing_state != STANDING_INTACT
        || gp.stage < spec.max_stages
    {
        return None;
    }
    let pid = actor_id?;
    let p = db.people.get(pid)?;
    let is_vip = if let Some(owner_p) = gp.owner_player_id.as_deref().filter(|s| !s.is_empty()) {
        owner_p == p.id
    } else if let Some(h_sid) = paying_sect(db, gp) {
        let holder_s = h_sid.to_string();
        let sect = db.sects.get(h_sid)?;
        let o_dial = sect
            .dials
            .as_ref()
            .and_then(|d| d.get("openness"))
            .and_then(Value::as_i64)
            .unwrap_or(2);
        let st_key = format!("{holder_s}:{pid}");
        let standing = db
            .standing
            .get(&st_key)
            .map_or(0.0, |s| s.standing.clamp(-100.0, 100.0));
        let at_war = p
            .sect_id
            .as_deref()
            .is_some_and(|ps| sects_at_war(db, ps, &holder_s));
        if standing <= -30.0 || at_war {
            false
        } else {
            let lord_id = sect.lord_id.as_deref().unwrap_or("");
            let is_member_or_lord = p.sect_id.as_deref().is_some_and(|ps| {
                !ps.is_empty() && (ps == holder_s || (!lord_id.is_empty() && ps == lord_id))
            });
            let is_patron = gp
                .patron_ids
                .as_ref()
                .or_else(|| gp.extras.get("patron_ids"))
                .and_then(Value::as_object)
                .and_then(|m| m.get(&p.id))
                .and_then(Value::as_bool)
                .unwrap_or(false);
            let has_pass = p
                .gp_access_toggles
                .as_ref()
                .or_else(|| p.extras.get("gp_access_toggles"))
                .and_then(Value::as_object)
                .is_some_and(|m| m.contains_key(place_id));
            if is_member_or_lord || is_patron {
                true
            } else if o_dial <= 0 {
                false
            } else {
                standing >= 75.0 || has_pass
            }
        }
    } else {
        true
    };
    if !is_vip {
        return None;
    }
    let perk_num = |k: &str, fb: f64| {
        spec.perk
            .as_ref()
            .and_then(|dv| dv.get(k))
            .and_then(sim_data::DataVal::as_f64)
            .unwrap_or(fb)
    };
    let bm_floor = perk_num("bm_floor", 1.30);
    let bm_base = perk_num("bm_base", economy_config().shop.bm_fin);
    let bm_c = perk_num("bm_c", 0.25);
    let slip_dp_c = perk_num("slip_dp_c", 0.35);
    let r_eff = (1 + gp.refinement.max(0)) as f64;
    let bm_eff = bm_floor + (bm_base - bm_floor) * h_red(r_eff, bm_c);
    let dp_mult = 1.0 + slip_dp_c * r_eff;
    Some((bm_eff, dp_mult))
}

/// Formula G + L1 + scarcity + Presence + standing + `buy/sell_price_pct` + VIP Broker unit price.
pub(super) fn effective_shop_unit_price(db: &WorldDb, req: &ShopUnitPriceReq<'_>) -> f64 {
    let sh = &economy_config().shop;
    let region_id = parse_prefixed_id::<PlaceId>("l", req.place_id)
        .and_then(|pl| db.places.get(pl))
        .and_then(|p| p.region_id.as_deref())
        .unwrap_or("");
    let p_loc = if !region_id.is_empty()
        && let Ok(rid) = region_id.parse::<sim_core::RegionId>()
        && let Some(pi) = db.regions.get(rid).and_then(|r| r.price_index.as_ref())
        && let Some(v) = pi.get(req.class_id).and_then(Value::as_f64)
    {
        v
    } else if !region_id.is_empty() && req.bucket == CLASSES {
        let lp = local_price(db, region_id, req.class_id);
        lp.clamp(1e-6, 100.0) * if lp == 1.0 { req.p_idx } else { 1.0 }
    } else {
        req.p_idx
    };
    let sf = if req.bucket == CLASSES && !req.template_id.is_empty() {
        scarcity_factor(db, req.mkey, req.template_id)
    } else {
        1.0
    };
    let kind = place_kind(db, req.place_id);
    let (mi_luc, st, b_pct, s_pct) = actor_trade_mods(db, req.actor_id, req.mkey);
    let ch = charm_offset(mi_luc);
    if req.bucket != CRAFTED {
        // T-042: Apply `actor_trade_mods` consistently on raw goods while enforcing strict
        // anti-roundtrip clamps (`raw_buy_eff >= 1.02 > 0.98 >= raw_sell_eff`).
        if req.buy {
            let mg = sh.mg_buy.get(&kind).copied().unwrap_or(1.05);
            let stp = 1.0 - sh.st_buy_step * st;
            let raw_floor = sh.sr_raw.max(1.0) + 0.02;
            let eff = (sh.bm_raw * (1.0 - ch) * stp * m_buy_factor(b_pct)).max(raw_floor);
            return req.unit_value * p_loc * sf * eff * mg;
        }
        let mg = sh.mg_sell.get(&kind).copied().unwrap_or(0.95);
        let sts = 1.0 + sh.st_sell_step * st;
        let raw_ceil = raw_sell_eff_ceil(sh.bm_raw, sh.sr_raw);
        let eff = (sh.sr_raw * (1.0 + ch) * sts * m_sell_factor(s_pct)).min(raw_ceil);
        return req.unit_value * p_loc * sf * eff * mg;
    }
    if req.buy {
        let mg = sh.mg_buy.get(&kind).copied().unwrap_or(1.05);
        let stp = 1.0 - sh.st_buy_step * st;
        let bm_base = vip_broker_terms(db, req.actor_id, req.place_id)
            .map_or(sh.bm_fin, |(bm_eff, _)| bm_eff);
        let eff =
            (bm_base * (1.0 - ch) * stp * m_buy_factor(b_pct)).max(sh.bm_fin * sh.f_buy_floor);
        req.unit_value * p_loc * sf * eff * mg
    } else {
        let mg = sh.mg_sell.get(&kind).copied().unwrap_or(0.95);
        let sts = 1.0 + sh.st_sell_step * st;
        let eff = ((1.0 + ch) * sts * m_sell_factor(s_pct)).min(sh.f_sell_ceil);
        req.unit_value * p_loc * sf * sh.sr_fin * eff * mg
    }
}

/// Sums unit prices with Formula G slippage using raw-float proceeds accumulation without a
/// per-unit `.max(1)` floor (`RC6-03-P1-02`, `RC3A-P3-04`).
pub(super) fn quote_sell_lots(
    db: &WorldDb,
    seller_id: Option<PersonId>,
    place_id: &str,
    mkey: &str,
    lots: &[SellLot],
) -> f64 {
    let cfg = economy_config();
    let tar = import_tariff(db, mkey).unwrap_or(0.0);
    let dp_mult = vip_broker_terms(db, seller_id, place_id).map_or(1.0, |(_, dp)| dp);
    let mut total = 0.0;
    let mut sold_here: OrdMap<String, f64> = OrdMap::new();
    for lot in lots {
        if let Some(fixed) = lot.fixed_price {
            total += fixed * lot.take;
            continue;
        }
        let (bucket, p_idx) = lookup_market_price(db, mkey, &lot.class_id);
        let tar_mult = if lot
            .origin_market
            .as_deref()
            .is_some_and(|o| !o.is_empty() && o != mkey)
        {
            (1.0 - tar).max(0.0)
        } else {
            1.0
        };
        let unit = effective_shop_unit_price(
            db,
            &ShopUnitPriceReq {
                actor_id: seller_id,
                place_id,
                mkey,
                class_id: &lot.class_id,
                bucket,
                p_idx,
                unit_value: lot.unit_value,
                template_id: &lot.template_id,
                buy: false,
            },
        ) * tar_mult;
        let Some(base_demand) = place_demand(db, mkey, place_id, &lot.class_id) else {
            total += unit * lot.take;
            continue;
        };
        let demand = (base_demand * dp_mult).max(1.0);
        let eps = cfg
            .classes
            .eps
            .get(kind_of_class(&lot.class_id))
            .copied()
            .unwrap_or(0.6);
        let mut sold = sold_here
            .get(&lot.class_id)
            .copied()
            .unwrap_or_else(|| sold_at(db, mkey, place_id, &lot.class_id));
        let mut left = lot.take;
        while left > 1e-6 {
            let step = left.min(1.0);
            sold += step * lot.unit_value;
            let raw = step * unit * gmath::pow(1.0 + sold / demand, -eps);
            // Match oracle per-unit integer floor on `>= 1` LT units (`RC15-3A-P2-09`) while
            // keeping sub-1-LT micro-sales free of `.max(1)` stone printing (`RC6-03-P1-02`).
            if raw < 1e-6 {
                break;
            }
            let unit_out = if step >= 1.0 - 1e-9 && raw >= 1.0 {
                gmath::floori(raw + 1e-9) as f64
            } else {
                raw
            };
            total += unit_out;
            left -= step;
        }
        sold_here.insert(lot.class_id.clone(), sold);
    }
    total
}

/// This place's share of its region's seasonal demand for `class_id` (`v1:market.gd:1744-1768`).
pub fn place_demand(db: &WorldDb, mkey: &str, place_id: &str, class_id: &str) -> Option<f64> {
    let (bucket, e) = class_entry(db, mkey, class_id)?;
    let region_id = parse_prefixed_id::<PlaceId>("l", place_id)
        .and_then(|pl| db.places.get(pl))?
        .region_id
        .clone()?;
    let mkt = db.markets.get(&mkey.to_owned())?;
    let base_d = if bucket == CLASSES {
        mkt.fields
            .get("regions")
            .and_then(|r| r.get(&region_id))
            .and_then(|rv| rv.get("d_r"))
            .and_then(|dr| dr.get(class_id))
            .and_then(Value::as_f64)
            .or_else(|| {
                e.get("d_last")
                    .or_else(|| e.get("d"))
                    .and_then(Value::as_f64)
            })?
    } else {
        e.get("d")
            .or_else(|| e.get("d_last"))
            .and_then(Value::as_f64)?
    };
    let weights = &economy_config().shop.w_place;
    let w_of = |kind: &str| weights.get(&kind.to_owned()).copied().unwrap_or(1.0);
    let mut total = 0.0;
    if let Ok(rid) = region_id.parse::<sim_core::RegionId>()
        && let Some(reg) = db.regions.get(rid)
    {
        for pid_s in &reg.places {
            if let Some(pl) =
                parse_prefixed_id::<PlaceId>("l", pid_s).and_then(|id| db.places.get(id))
            {
                let pk = pl.kind.as_deref().unwrap_or("market");
                if pl.market == Some(true) || weights.contains_key(&pk.to_owned()) {
                    total += w_of(pk);
                }
            }
        }
    }
    if total <= 0.0 {
        for (_, pl) in db.places.iter() {
            if pl.region_id.as_deref() == Some(region_id.as_str()) {
                let pk = pl.kind.as_deref().unwrap_or("market");
                if pl.market == Some(true) || weights.contains_key(&pk.to_owned()) {
                    total += w_of(pk);
                }
            }
        }
    }
    let w = w_of(&place_kind(db, place_id));
    Some((base_d * w / total.max(w).max(1.0)).max(1.0))
}

pub fn sold_at(db: &WorldDb, mkey: &str, place_id: &str, class_id: &str) -> f64 {
    db.markets
        .get(&mkey.to_owned())
        .and_then(|m| m.fields.get("player"))
        .and_then(|p| p.get("sold_at"))
        .and_then(|s| s.get(place_id))
        .and_then(|s| s.get(class_id))
        .and_then(Value::as_f64)
        .unwrap_or(0.0)
}

pub(super) fn record_sold_at(
    db: &mut WorldDb,
    mkey: &str,
    place_id: &str,
    class_id: &str,
    value: f64,
) {
    let total = sold_at(db, mkey, place_id, class_id) + value;
    let Some(m) = db.markets.get_mut(&mkey.to_owned()) else {
        return;
    };
    let mut root = m
        .fields
        .get("player")
        .filter(|v| v.is_object())
        .cloned()
        .unwrap_or_else(|| json!({}));
    if !root["sold_at"][place_id].is_object() {
        if !root["sold_at"].is_object() {
            root["sold_at"] = json!({});
        }
        root["sold_at"][place_id] = json!({});
    }
    root["sold_at"][place_id][class_id] = json!(total);
    m.fields.insert("player".to_owned(), root);
}

pub(crate) fn lookup_market_price(db: &WorldDb, mkey: &str, class_id: &str) -> (&'static str, f64) {
    if let Some((bucket, e)) = class_entry(db, mkey, class_id) {
        return (bucket, e.get("p").and_then(Value::as_f64).unwrap_or(1.0));
    }
    let bucket = if is_raw_class(class_id) {
        CLASSES
    } else {
        CRAFTED
    };
    (bucket, 1.0)
}

/// Builds the real item a purchase delivers (one unit, no ID or owner yet).
pub(super) fn make_bought_item(mkey: &str, t: &BuyTarget) -> ItemRecord {
    if t.template_id == SPIRIT_STONE_ORE {
        return ItemRecord {
            kind: Some("material".to_owned()),
            template_id: Some(SPIRIT_STONE_ORE.to_owned()),
            name: Some("Linh Thạch Khoáng".to_owned()),
            tier: Some(1),
            rarity: Some(1),
            value: Some(t.unit_value),
            v_q0: Some(t.unit_value),
            qty: Some(1.0),
            origin_market: Some(mkey.to_owned()),
            ..ItemRecord::default()
        };
    }
    let good = goods_catalogue().and_then(|c| {
        c.class_good(&t.class_id)
            .filter(|g| g.template_id == t.template_id)
            .or_else(|| c.good(&t.template_id))
    });
    let band = t
        .class_id
        .chars()
        .last()
        .and_then(|c| c.to_digit(10))
        .map_or(1, i64::from);
    let item_kind = good.map_or_else(|| kind_of_class(&t.class_id), |g| g.item_kind);
    let art_stats = good.filter(|g| g.item_kind == "artifact").and_then(|g| {
        goods_catalogue().and_then(|c| c.artifact_combat_stats(&g.template_id, g.tier, g.grade))
    });
    let mut extras = OrdMap::new();
    extras.insert("market_class".to_owned(), json!(t.class_id));
    if let Some(age) = good.and_then(|g| g.age) {
        extras.insert("age".to_owned(), json!(age));
    }
    if let Some(st) = art_stats.as_ref() {
        extras.insert("damage_type".to_owned(), json!(st.damage_type));
        extras.insert("weight".to_owned(), json!(st.weight));
    }
    // Stamp `shelf_origin = true` on bought blueprints/manuals/patterns/techniques (`RC6-03-P2-09`).
    if matches!(
        item_kind,
        "artifact_blueprint" | "diagram_manual" | "talisman_pattern" | "cong_phap"
    ) {
        extras.insert("shelf_origin".to_owned(), Value::Bool(true));
    }
    ItemRecord {
        kind: Some(item_kind.to_owned()),
        base: good
            .filter(|g| g.item_kind == "artifact")
            .map(|g| g.template_id.clone()),
        template_id: Some(t.template_id.clone()),
        name: Some(good.map_or_else(|| t.template_id.clone(), |g| g.name.clone())),
        element: good.map(|g| g.element.clone()).filter(|e| !e.is_empty()),
        tier: Some(good.map_or(band, |g| g.tier)),
        grade: good.filter(|g| g.item_kind == "artifact").map(|g| g.grade),
        rarity: Some(good.map_or(band, |g| g.rarity)),
        age: good.and_then(|g| g.age),
        attack: art_stats.as_ref().map(|s| s.attack),
        defense: art_stats.as_ref().map(|s| s.defense),
        value: Some(t.unit_value),
        v_q0: Some(t.unit_value),
        qty: Some(1.0),
        origin_market: Some(mkey.to_owned()),
        // Match v1 `market.gd:1806-1810`: only `cong_phap` manuals receive `market_bought: true`.
        market_bought: (item_kind == "cong_phap").then_some(true),
        extras,
        ..ItemRecord::default()
    }
}

pub(super) fn grant_bought_items(
    db: &mut WorldDb,
    buyer_id: PersonId,
    template: ItemRecord,
    qty: i64,
) {
    let buyer_key = buyer_id.to_string();
    let single = template.kind.as_deref() == Some("artifact");
    if !single {
        let existing = db.items_by_owner(&buyer_key).iter().copied().find(|&iid| {
            db.items
                .get(iid)
                .is_some_and(|it| items_stack_compatible(it, &template))
        });
        if let Some(iid) = existing
            && let Some(it) = db.items.get_mut(iid)
        {
            it.qty = Some(it.qty.unwrap_or(1.0) + qty as f64);
            return;
        }
    }
    let (records, each) = if single { (qty, 1.0) } else { (1, qty as f64) };
    for _ in 0..records {
        let Some(new_id) = ItemId::from_u32(db.alloc_id("items")) else {
            return;
        };
        let mut rec = template.clone();
        rec.id = new_id.to_string();
        rec.owner_id = Some(buyer_key.clone());
        rec.qty = Some(each);
        db.upsert_item(new_id, rec);
    }
}

pub(super) fn consume_sold_item(db: &mut WorldDb, seller_id: PersonId, iid: ItemId, take: f64) {
    let left = db.items.get(iid).map_or(0.0, |it| it.qty.unwrap_or(1.0)) - take;
    if left <= 1e-6 {
        release_outbound_refs(db, seller_id, iid);
        refund_departed_item_tree(db, seller_id, iid);
        let _ = db.remove_item(iid);
    } else if let Some(it) = db.items.get_mut(iid) {
        it.qty = Some(left);
    }
}
