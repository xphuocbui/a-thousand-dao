//! Tier-2 non-fungible item classification, Option A appraisal (`V_appraised`),
//! atomic `qty == 1` stack splitting, and carry-capacity calculations.
//!
//! Mirrors `src/gameplay/economy/market_appraisal.gd` & `market_eval.gd`.

use serde_json::Value;
use sim_core::{ItemId, PersonId, gmath};
use sim_data::{ItemRecord, PersonRecord};
use sim_state::WorldDb;

use crate::provinces::item_rarity_of;

use super::economy_config;
use super::goods::{goods_catalogue, item_template};
use super::outbound::{is_destroyed, is_planted_herb};

fn pill_template_key(item: &ItemRecord) -> &str {
    let tpl = item_template(item);
    if !tpl.is_empty() {
        return tpl;
    }
    if let Some(r) = item.extras.get("recipe_id").and_then(Value::as_str)
        && !r.is_empty()
    {
        return r;
    }
    item.name.as_deref().unwrap_or("")
}

/// True iff `item` belongs to one of the 10 Tier-2 non-fungible treasure channels.
#[must_use]
pub fn is_non_fungible(item: &ItemRecord) -> bool {
    let kind = item.kind.as_deref().unwrap_or("");
    match kind {
        "artifact" => {
            item.tier.unwrap_or(0) >= 2
                || item.grade.unwrap_or(0) >= 3
                || item.named.as_deref().is_some_and(|s| !s.is_empty())
                || item.unique == Some(true)
        }
        "talisman" => item.is_phu_bao == Some(true),
        "cong_phap" => {
            item.tier.unwrap_or(0) >= 2
                || item.origin.as_ref().and_then(Value::as_str) == Some("authored")
                || item
                    .extras
                    .get("sect_owner_id")
                    .and_then(Value::as_str)
                    .is_some_and(|s| !s.is_empty())
        }
        "diagram_manual" | "artifact_blueprint" => item.grade.unwrap_or(0) >= 2,
        "talisman_pattern" => item.is_phu_bao_pattern == Some(true) || item_rarity_of(item) >= 4,
        "storage" | "beast_egg" => item.rarity.unwrap_or(1) >= 3,
        "insect_brood" => item.tier.unwrap_or(0) >= 1,
        "pill" => {
            item.extras
                .get("max_uses")
                .and_then(Value::as_i64)
                .is_some_and(|m| m > 0)
                || goods_catalogue().is_some_and(|c| c.is_permanent_pill(pill_template_key(item)))
        }
        "treasure" => item_rarity_of(item) >= 3,
        _ => false,
    }
}

/// True iff `item` is low-grade Tier-2 gear rejected by Auction House & Showcase.
#[must_use]
pub fn is_t2_low_grade_junk(item: &ItemRecord) -> bool {
    let sc = &economy_config().showcase;
    item.kind.as_deref() == Some("artifact")
        && item.tier.unwrap_or(0) == sc.t2_junk_tier
        && item.grade.unwrap_or(0) <= sc.t2_junk_max_grade
        && item.named.as_deref().is_none_or(str::is_empty)
        && item.unique != Some(true)
}

/// Canonical base value precedence across economy helpers (`value > 0`, else `v_q0 > 0`, `RC6-03-P3-03`).
#[must_use]
pub fn item_base_value(item: &ItemRecord) -> Option<f64> {
    item.value
        .filter(|&v| v > 0.0)
        .or_else(|| item.v_q0.filter(|&v| v > 0.0))
}

/// Reference appraisal value (`V_appraised`, Option A, per single unit `qty == 1`).
///
/// Returns `0` only for spent `is_phu_bao` (`charges <= 0`), and `>= 1` otherwise.
#[must_use]
pub fn v_appraised(item: &ItemRecord) -> i64 {
    if item.is_phu_bao == Some(true) {
        let charges = item.charges.unwrap_or(0.0);
        if charges <= 0.0 {
            return 0;
        }
        let max_c = item.max_charges.unwrap_or(charges).max(charges).max(1.0);
        let base = item_base_value(item).unwrap_or(1.0).max(1.0);
        return gmath::floori(base * (charges / max_c).clamp(0.0, 1.0) + 0.5).max(1);
    }
    let app = &economy_config().appraisal;
    let kind = item.kind.as_deref().unwrap_or("");
    let base = item_base_value(item).unwrap_or(1.0).max(1.0);
    match kind {
        "artifact" => {
            let cat = goods_catalogue();
            let base_id = item.base.as_deref().unwrap_or_else(|| item_template(item));
            let Some(base_val) = cat.and_then(|c| c.artifact_base_value(base_id)) else {
                // Match v1 `market_appraisal.gd:91-93`: without template `base_value`, never double-multiply `item.value`.
                return gmath::floori(base + 0.5).max(1);
            };
            let named_id = item.named.as_deref().unwrap_or("");
            let is_unique = item.unique == Some(true)
                || (!named_id.is_empty() && cat.is_some_and(|c| c.is_named_unique(named_id)));
            let class_idx = if is_unique {
                2usize
            } else if !named_id.is_empty() {
                1usize
            } else {
                0usize
            };
            let tier_scale = cat.map_or(1.0, |c| c.artifact_tier_scale(item.tier.unwrap_or(0)));
            let grade_mult = cat.map_or(1.0, |c| c.artifact_grade_mult(item.grade.unwrap_or(0)));
            let class_mult = app.tier2_class_mult.get(class_idx).copied().unwrap_or(1.0);
            let in_set = (!named_id.is_empty()
                && cat.is_some_and(|c| c.named_set_of(named_id).is_some()))
                || item
                    .extras
                    .get("set_id")
                    .and_then(Value::as_str)
                    .is_some_and(|s| !s.is_empty());
            let set_mult = if in_set {
                1.0 + app.set_piece_bonus
            } else {
                1.0
            };
            let raw = base_val * tier_scale * grade_mult * class_mult * set_mult;
            gmath::floori(raw + 0.5).max(1)
        }
        "diagram_manual" => {
            let g = item.grade.unwrap_or(0).max(0) as usize;
            let tbl_v = app
                .diagram_manual_base_value
                .get(g)
                .copied()
                .unwrap_or(base);
            gmath::floori(item_base_value(item).unwrap_or(tbl_v).max(1.0) + 0.5).max(1)
        }
        "storage" => {
            let r = (item.rarity.unwrap_or(1).max(1) - 1) as usize;
            let tbl_v = app
                .storage_base_value_by_rarity
                .get(r)
                .copied()
                .unwrap_or(base);
            gmath::floori(item_base_value(item).unwrap_or(tbl_v).max(1.0) + 0.5).max(1)
        }
        "pill" => {
            let pill_v = goods_catalogue()
                .and_then(|c| c.pill_price(pill_template_key(item)))
                .unwrap_or(base);
            gmath::floori(item_base_value(item).unwrap_or(pill_v).max(1.0) + 0.5).max(1)
        }
        _ => gmath::floori(base + 0.5).max(1),
    }
}

/// True iff `item` is unique (either directly flagged or via its `items_named` template).
#[must_use]
pub fn is_item_unique(item: &ItemRecord) -> bool {
    if item.unique == Some(true) {
        return true;
    }
    let named_id = item.named.as_deref().unwrap_or("");
    !named_id.is_empty() && goods_catalogue().is_some_and(|c| c.is_named_unique(named_id))
}

/// Uncapped Pavilion Pawn offer (`pawn_offer_raw`).
#[must_use]
pub fn pawn_offer_raw(item: &ItemRecord, is_forbidden_outside: bool) -> i64 {
    let v = v_appraised(item);
    if v <= 0 {
        return 0;
    }
    let app = &economy_config().appraisal;
    let shelf_origin = item
        .extras
        .get("shelf_origin")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let mut rate = app.pawn_rate;
    if is_forbidden_outside && !shelf_origin && item.market_bought != Some(true) {
        rate *= app.pawn_forbidden_mult;
    }
    gmath::floori((v as f64) * rate).max(1)
}

/// Arbitrage-proof Showcase buy price (`max(1, ceil(V_appraised * showcase_markup - 1e-6))`).
#[must_use]
pub fn showcase_buy_price(item: &ItemRecord) -> i64 {
    let v = v_appraised(item);
    if v <= 0 {
        return 1;
    }
    gmath::ceili((v as f64) * economy_config().appraisal.showcase_markup - 1e-6).max(1)
}

/// NPC surplus asking price (`max(1, ceil(V_appraised * ask_mult - 1e-6))`).
#[must_use]
pub fn npc_surplus_ask(item: &ItemRecord) -> i64 {
    let v = v_appraised(item);
    let ask_mult = economy_config().appraisal.ask_mult;
    gmath::ceili((v as f64) * ask_mult - 1e-6).max(1)
}

/// Reserve spirit-stone array indexed by realm (`economy.json:money.reserve_by_realm`).
#[must_use]
pub fn reserve_by_realm() -> &'static [f64] {
    economy_config().money.reserve_by_realm.as_slice()
}

/// Spendable cash above realm reserve for an NPC.
#[must_use]
pub fn npc_cash_max(db: &WorldDb, npc: &PersonRecord) -> i64 {
    let Some(pid) = npc.parsed_id() else {
        return 0;
    };
    let bal = db.ledger.person_balance(pid);
    let reserves = reserve_by_realm();
    let idx = (npc.realm_index.max(0) as usize).min(reserves.len().saturating_sub(1));
    let reserve = reserves.get(idx).copied().unwrap_or(0.0);
    gmath::floori((bal - reserve).max(0.0)).max(0)
}

/// Atomically splits one unit (`qty == 1`) from `item_id` when `qty > 1`.
///
/// Returns the original `ItemId` if `qty <= 1`, or the newly allocated single-unit `ItemId`.
pub fn split_single_unit(db: &mut WorldDb, item_id: ItemId) -> Option<ItemId> {
    let cur_qty = db.items.get(item_id)?.qty.unwrap_or(1.0);
    if cur_qty <= 1.0 {
        return Some(item_id);
    }
    let raw = db.alloc_id("items");
    let new_id = ItemId::from_u32(raw)?;
    let mut rec = {
        let orig = db.items.get_mut(item_id)?;
        orig.qty = Some(cur_qty - 1.0);
        let mut single = orig.clone();
        single.qty = Some(1.0);
        single
    };
    rec.id = new_id.to_string();
    db.upsert_item(new_id, rec);
    Some(new_id)
}

/// True iff `item` is a permanent `max_uses` pill (`AC-MK-13a`, `market_appraisal.gd`).
#[must_use]
pub fn is_permanent_max_uses_pill(item: &ItemRecord) -> bool {
    if item.kind.as_deref() != Some("pill") {
        return false;
    }
    item.extras
        .get("max_uses")
        .and_then(Value::as_i64)
        .is_some_and(|m| m > 0)
        || goods_catalogue().is_some_and(|c| c.is_permanent_pill(pill_template_key(item)))
}

/// True iff `npc` holds trait `slug` in typed `npc_traits` (falling back to legacy `traits`).
fn npc_has_trait(npc: &PersonRecord, slug: &str) -> bool {
    if let Some(nt) = npc.npc_traits.as_ref()
        && (nt.personality.iter().any(|t| t == slug)
            || nt.calling.as_deref() == Some(slug)
            || nt.upbringing.as_deref() == Some(slug)
            || nt.lifestyle.as_deref() == Some(slug)
            || nt.fate.iter().any(|t| t == slug)
            || nt.path.iter().any(|t| t == slug)
            || nt.health.iter().any(|t| t == slug)
            || nt.gained.iter().any(|g| g.id == slug)
            || nt.talent.iter().any(|t| t.id == slug)
            || nt.coping.as_ref().is_some_and(|c| c.id == slug))
    {
        return true;
    }
    npc.traits.iter().any(|t| t.as_str() == Some(slug))
}

/// Evaluates `(g_eval, fit_raw)` for `npc` considering `item` (`market_eval.gd`).
///
/// `g_eval > 0.0 && fit_raw >= 0.0` indicates a genuine usable upgrade; otherwise the NPC evaluates
/// the item as fodder only (`sect_support == 0`).
#[must_use]
pub fn evaluate_npc_item_fit(db: &WorldDb, npc: &PersonRecord, item: &ItemRecord) -> (f64, f64) {
    let kind = item.kind.as_deref().unwrap_or("");
    let realm = npc.realm_index.max(0);
    match kind {
        "artifact" => {
            let art_tier = item.tier.unwrap_or(0).max(0);
            if art_tier > realm {
                return (0.0, -1.0);
            }
            let art_grade = item.grade.unwrap_or(0).max(0);
            let best_held_score = db
                .items_by_owner(&npc.id)
                .iter()
                .filter_map(|&iid| db.items.get(iid))
                .filter(|it| it.kind.as_deref() == Some("artifact"))
                .map(|it| it.tier.unwrap_or(0) * 10 + it.grade.unwrap_or(0))
                .max()
                .unwrap_or(-1);
            let cand_score = art_tier * 10 + art_grade;
            if cand_score > best_held_score {
                let delta = ((cand_score - best_held_score).max(1) as f64 / 15.0).clamp(0.15, 0.70);
                (delta, (delta * 1.6).clamp(0.1, 1.0))
            } else {
                (0.0, -0.5)
            }
        }
        "cong_phap" => {
            let tier = item.tier.unwrap_or(0).max(0);
            if tier > realm {
                return (0.0, -1.0);
            }
            let tpl = item_template(item);
            let known = !tpl.is_empty()
                && npc
                    .techniques
                    .iter()
                    .any(|(k, t)| k == tpl || t.id.as_deref() == Some(tpl));
            if known { (0.0, -0.5) } else { (0.35, 0.5) }
        }
        "pill" => {
            let req_realm = item
                .tier
                .or_else(|| item.extras.get("realm_index").and_then(Value::as_i64))
                .unwrap_or(0)
                .max(0);
            if req_realm > realm {
                return (0.0, -1.0);
            }
            if is_permanent_max_uses_pill(item) {
                (0.35, 0.5)
            } else {
                (0.0, -0.25)
            }
        }
        "storage" => {
            let Some(pid) = npc.parsed_id() else {
                return (0.0, -0.5);
            };
            let app = &economy_config().appraisal;
            let cand_cap = item
                .capacity
                .as_ref()
                .and_then(Value::as_i64)
                .unwrap_or_else(|| {
                    let r = (item.rarity.unwrap_or(1).max(1) - 1) as usize;
                    app.storage_capacity_by_rarity.get(r).copied().unwrap_or(0)
                });
            let cur_cap = cargo_capacity(db, pid);
            if cand_cap > cur_cap {
                (0.35, 0.5)
            } else {
                (0.0, -0.5)
            }
        }
        "talisman" => {
            // Oracle `market_eval.gd:1674-1679`: Phù Bảo requires `charges >= 1` and
            // `pb_th - 2 <= realm <= pb_th`.
            let pb_th = item.tier.unwrap_or(0).max(0);
            let charges = item.charges.unwrap_or(0.0);
            if item.is_phu_bao == Some(true)
                && charges >= 1.0
                && realm >= pb_th - 2
                && realm <= pb_th
            {
                (0.30, 0.45)
            } else {
                (0.0, -0.5)
            }
        }
        "diagram_manual" | "artifact_blueprint" | "talisman_pattern" | "beast_egg"
        | "insect_brood" | "treasure" => {
            let req = item
                .tier
                .or(item.grade)
                .map(|v| (v - 1).max(0))
                .unwrap_or(0);
            if req <= realm {
                (0.25, 0.35)
            } else {
                (0.0, -0.5)
            }
        }
        _ => (0.0, -0.5),
    }
}

/// True iff `npc` receives the `+0.25` collector/refiner/heir fodder baseline (`market_eval.gd:1645-1717`).
fn is_collector_or_heir_fit(db: &WorldDb, npc: &PersonRecord, item: &ItemRecord) -> bool {
    let kind = item.kind.as_deref().unwrap_or("");
    if npc_has_trait(npc, "collector")
        || ((kind == "artifact" || kind == "artifact_blueprint") && npc_has_trait(npc, "refiner"))
    {
        return true;
    }
    if item.shelf_protected == Some(true) {
        return false;
    }
    let Some(npc_pid) = npc.parsed_id() else {
        return false;
    };
    let (min_r, max_r) = match kind {
        "artifact" | "insect_brood" => (item.tier.unwrap_or(0), i64::MAX),
        "cong_phap" => (item.tier.unwrap_or(0) - 1, i64::MAX),
        "beast_egg" => (
            item.extras
                .get("realm_index")
                .and_then(Value::as_i64)
                .unwrap_or(0),
            i64::MAX,
        ),
        "talisman" if item.is_phu_bao == Some(true) => {
            if item.charges.unwrap_or(0.0) < 1.0 {
                return false;
            }
            let pb_th = item.tier.unwrap_or(0);
            (pb_th - 2, pb_th)
        }
        _ => (i64::MIN, i64::MAX),
    };
    for &tid in db.ties_by_person(npc_pid) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let is_master = tie
            .pin
            .as_ref()
            .and_then(|p| p.get("su_do"))
            .and_then(Value::as_str)
            == Some(npc.id.as_str());
        if !is_master {
            continue;
        }
        let disc_s = if tie.a == npc.id {
            tie.b.as_str()
        } else {
            tie.a.as_str()
        };
        if let Ok(disc_pid) = disc_s.parse::<PersonId>()
            && let Some(disc) = db.people.get(disc_pid)
            && disc.alive
            && !disc.is_beast
            && disc.realm_index >= min_r
            && disc.realm_index <= max_r
        {
            let (dg, dfit) = evaluate_npc_item_fit(db, disc, item);
            if dg > 0.0 && dfit >= 0.0 {
                return true;
            }
        }
    }
    false
}

/// Output of shared Formula F7 NPC willingness-to-pay valuation (`market_eval.gd:1723-1840`).
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct NpcWtpResult {
    pub v_appraised: i64,
    pub v_npc: i64,
    pub wtp_mult: f64,
    pub fodder_mult: f64,
    pub is_upgrade: bool,
    pub collector_fit: bool,
    pub provenance_cap: Option<&'static str>,
}

/// Options for [`compute_npc_wtp_with_eval`].
#[derive(Debug, Clone, Copy, Default)]
pub struct NpcWtpOptions {
    pub s_abs: i64,
    pub is_auction: bool,
    pub consignor_is_house: bool,
    pub v_app_override: Option<i64>,
    /// Optional Stage-2A `(g_eval, fit_raw)` override from mirror duels.
    pub eval_override: Option<(f64, f64)>,
}

/// Shared Formula F7 `MarketEval.compute_wtp` SSOT used by BOTH barter (`RC3A-P1-05`) and
/// auctions (`RC3A-P1-06`), matching `market_eval.gd:1723-1840`.
#[must_use]
pub fn compute_npc_wtp(
    db: &WorldDb,
    npc: &PersonRecord,
    item: &ItemRecord,
    s_abs: i64,
    is_auction: bool,
    consignor_is_house: bool,
    v_app_override: Option<i64>,
) -> NpcWtpResult {
    compute_npc_wtp_with_eval(
        db,
        npc,
        item,
        NpcWtpOptions {
            s_abs,
            is_auction,
            consignor_is_house,
            v_app_override,
            eval_override: None,
        },
    )
}

/// Shared Formula F7 `MarketEval.compute_wtp` SSOT accepting an optional Stage-2A
/// `(g_eval, fit_raw)` override (falling back to [`evaluate_npc_item_fit`] when `None`).
#[must_use]
pub fn compute_npc_wtp_with_eval(
    db: &WorldDb,
    npc: &PersonRecord,
    item: &ItemRecord,
    opts: NpcWtpOptions,
) -> NpcWtpResult {
    let app = &economy_config().appraisal;
    let v_app = opts.v_app_override.unwrap_or_else(|| v_appraised(item));
    if v_app <= 0 {
        return NpcWtpResult {
            v_appraised: 0,
            v_npc: 0,
            wtp_mult: 0.0,
            fodder_mult: app.fodder_mult_base,
            is_upgrade: false,
            collector_fit: false,
            provenance_cap: None,
        };
    }
    let kind = item.kind.as_deref().unwrap_or("");
    let is_shelf_origin = item
        .extras
        .get("shelf_origin")
        .and_then(Value::as_bool)
        .unwrap_or(false);
    let is_market_bought_cp = kind == "cong_phap" && item.market_bought == Some(true);
    let (raw_g, raw_fit) = opts
        .eval_override
        .unwrap_or_else(|| evaluate_npc_item_fit(db, npc, item));
    let g_eval = if raw_g.is_finite() { raw_g } else { 0.0 };
    let fit_raw = if raw_fit.is_finite() { raw_fit } else { -1.0 };
    let is_upgrade = g_eval > 0.0 && fit_raw >= 0.0;
    let is_max_uses = is_permanent_max_uses_pill(item);
    let max_uses_clamped = is_max_uses && !(opts.is_auction && opts.consignor_is_house);
    let upgrade_cap = if max_uses_clamped {
        app.max_uses_upgrade_cap
    } else if opts.is_auction {
        app.auction_bid_cap
    } else {
        app.barter_bid_cap
    };
    let eval_half = app.eval_half.max(1e-6);
    let u = if is_upgrade {
        ((1.0 + eval_half) * g_eval / (g_eval + eval_half)).clamp(0.0, 1.0)
    } else {
        0.0
    };
    let collector_fit = is_collector_or_heir_fit(db, npc, item);
    let fodder_mult = app.fodder_mult_base
        + if collector_fit {
            app.fodder_mult_collector_bonus
        } else {
            0.0
        };
    let mut wtp_mult = if is_upgrade {
        (fodder_mult + (upgrade_cap - fodder_mult).max(0.0) * u).min(upgrade_cap)
    } else {
        fodder_mult.min(upgrade_cap)
    };
    let mut provenance_cap = None;
    if is_shelf_origin {
        wtp_mult = app.provenance_resale_cap;
        provenance_cap = Some("shelf_origin");
    } else if is_market_bought_cp {
        wtp_mult = app.provenance_resale_cap;
        provenance_cap = Some("market_bought");
    } else if !opts.is_auction
        && let Some(abs_b) = item.auction_bought_s
        && opts.s_abs - abs_b < app.auction_resale_lock_seasons
        && wtp_mult > app.auction_resale_barter_cap
    {
        wtp_mult = app.auction_resale_barter_cap;
        provenance_cap = Some("auction_resale_lock");
    }
    let v_npc = gmath::floori((v_app as f64) * wtp_mult).max(1);
    NpcWtpResult {
        v_appraised: v_app,
        v_npc,
        wtp_mult,
        fodder_mult,
        is_upgrade,
        collector_fit,
        provenance_cap,
    }
}

/// Shared stack-merge compatibility predicate enforcing full provenance & custody equality
/// (`RC3A-P2-06`: prevents merging looted/crafted items with provenance-capped, named, lost,
/// sect-owned, auction-locked, or shelf-protected stacks).
#[must_use]
pub fn items_stack_compatible(dst: &ItemRecord, src: &ItemRecord) -> bool {
    !is_destroyed(dst)
        && !is_destroyed(src)
        && !is_planted_herb(dst)
        && !is_planted_herb(src)
        && dst.bound != Some(true)
        && src.bound != Some(true)
        && dst.reserved != Some(true)
        && src.reserved != Some(true)
        && dst.consigned != Some(true)
        && src.consigned != Some(true)
        && dst.lost != Some(true)
        && src.lost != Some(true)
        && dst.is_phu_bao != Some(true)
        && src.is_phu_bao != Some(true)
        && dst.unique != Some(true)
        && src.unique != Some(true)
        && dst.named.as_deref().unwrap_or("") == src.named.as_deref().unwrap_or("")
        && dst.named.as_deref().is_none_or(str::is_empty)
        && dst.shelf_protected == src.shelf_protected
        && dst.auction_bought_s == src.auction_bought_s
        && dst.template_id == src.template_id
        && dst.kind == src.kind
        && dst.tier == src.tier
        && dst.grade == src.grade
        && dst.rarity == src.rarity
        && dst.value == src.value
        && dst.age == src.age
        && dst.element == src.element
        && dst.origin_market == src.origin_market
        && dst.market_bought == src.market_bought
        && dst.extras.get("shelf_origin") == src.extras.get("shelf_origin")
        && dst.extras.get("sect_owner_id") == src.extras.get("sect_owner_id")
        && dst.extras.get("max_uses") == src.extras.get("max_uses")
        && dst.extras.get("market_class") == src.extras.get("market_class")
}

/// Unit carry weight for an item (`storage` containers and planted herbs weigh `0`).
#[must_use]
pub fn item_weight_unit(item: &ItemRecord) -> i64 {
    if item.kind.as_deref() == Some("storage") || is_planted_herb(item) {
        return 0;
    }
    if let Some(w) = item.extras.get("weight").and_then(Value::as_i64) {
        return w.max(0);
    }
    1
}

/// Total carry weight of an item stack (`item_weight_unit(it) * ceili(qty).max(1)` for `qty > 0`,
/// `RC3A-P3-03` / `RC6-03-P3-05`).
#[must_use]
pub fn item_stack_weight(item: &ItemRecord) -> i64 {
    let unit_w = item_weight_unit(item);
    if unit_w <= 0 {
        return 0;
    }
    let qty = item
        .qty
        .map_or(1, |q| if q > 0.0 { gmath::ceili(q).max(1) } else { 0 });
    unit_w * qty
}

/// Total carried item weight for `person_id` (fractional `0 < q < 1` weighs `ceil(q)`, `RC6-03-P3-05`).
#[must_use]
pub fn cargo_weight(db: &WorldDb, person_id: PersonId) -> i64 {
    let owner_key = person_id.to_string();
    db.items_by_owner(&owner_key)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| !is_destroyed(it) && !is_planted_herb(it))
        .map(item_stack_weight)
        .sum()
}

/// Total carry capacity for `person_id` (base or single best owned non-destroyed storage ring).
#[must_use]
pub fn cargo_capacity(db: &WorldDb, person_id: PersonId) -> i64 {
    let app = &economy_config().appraisal;
    let owner_key = person_id.to_string();
    let best_storage: i64 = db
        .items_by_owner(&owner_key)
        .iter()
        .filter_map(|&iid| db.items.get(iid))
        .filter(|it| !is_destroyed(it) && it.kind.as_deref() == Some("storage"))
        .map(|it| {
            if let Some(cap) = it.capacity.as_ref().and_then(Value::as_i64) {
                cap
            } else {
                let r = (it.rarity.unwrap_or(1).max(1) - 1) as usize;
                app.storage_capacity_by_rarity.get(r).copied().unwrap_or(0)
            }
        })
        .max()
        .unwrap_or(0);
    app.base_cargo_capacity.max(best_storage)
}
