//! House auction lot generation: FIFO vault carryover, regional NPC surplus consignments,
//! and template-backed curated house lots weighted by `economy.json:auction.house_category_weights`
//! and grand-venue specialties.

use serde_json::{Value, json};
use sim_core::{GodotPcg32, ItemId, PersonId, PlaceId, gmath};
use sim_data::{ItemRecord, PersonRecord};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::economy::outbound::{
    is_destroyed, is_spent_phu_bao, protected_item_ids_in_db, refund_departed_item_tree,
    release_outbound_refs,
};
use crate::economy::pavilion_curate::{CuratedItemReq, generate_curated_item, weighted_pick_key};
use crate::economy::{
    economy_config, is_non_fungible, is_permanent_max_uses_pill, is_t2_low_grade_junk,
    split_single_unit, v_appraised, vault_owner,
};

use super::pool::{house_reserve_of, market_regions_for, npc_reserve_of};

/// Canonical house auction lot category names (`market_auctions.gd:19-30` + `max_uses_pill`).
const HOUSE_CATS: &[&str] = &[
    "artifact",
    "phu_bao",
    "artifact_blueprint",
    "diagram_manual",
    "talisman_pattern",
    "storage",
    "beast_egg",
    "insect_brood",
    "treasure",
    "max_uses_pill",
];

/// Context for populating vault carryover, NPC surplus, and house auction lots.
pub(super) struct PopulateLotsCtx<'a> {
    pub(super) place_id: &'a str,
    pub(super) region_id: &'a str,
    pub(super) auc_id_str: &'a str,
    pub(super) owner_key: &'a str,
    pub(super) is_great_seat: bool,
    pub(super) specialty_categories: &'a [String],
    pub(super) n_lots: usize,
}

/// Reads active era `auction_mult` from `db.world.w_world_ledgers` (`eras`, explicit override,
/// or canonical `active_era_id`), defaulting to `1.0` (`RC17-3A-03`).
pub(super) fn era_auction_mult(db: &WorldDb) -> f64 {
    let Some(ledgers) = db.world.w_world_ledgers.as_ref() else {
        return 1.0;
    };
    let pos_num = |v: Option<&Value>| {
        v.and_then(Value::as_f64)
            .filter(|&x| x.is_finite() && x > 0.0)
    };
    let from_obj = |obj: &serde_json::Map<String, Value>| {
        pos_num(obj.get("auction_mult"))
            .or_else(|| pos_num(obj.get("modifiers").and_then(|m| m.get("auction_mult"))))
            .or_else(|| {
                pos_num(
                    obj.get("active_modifiers")
                        .and_then(|m| m.get("auction_mult")),
                )
            })
    };
    if let Some(eras) = ledgers.get("eras") {
        if let Some(obj) = eras.as_object()
            && let Some(m) = from_obj(obj)
        {
            return m;
        }
        if let Some(arr) = eras.as_array()
            && let Some(last_obj) = arr.iter().rev().find_map(Value::as_object)
            && let Some(m) = from_obj(last_obj)
        {
            return m;
        }
    }
    if let Some(m) = pos_num(ledgers.get("auction_mult"))
        .or_else(|| pos_num(ledgers.get("modifiers").and_then(|m| m.get("auction_mult"))))
    {
        return m;
    }
    match ledgers.get("active_era_id").and_then(Value::as_str) {
        Some("golden_trade") => 1.20,
        _ => 1.0,
    }
}

fn has_sect_owner(it: &ItemRecord) -> bool {
    it.extras
        .get("sect_owner_id")
        .and_then(Value::as_str)
        .is_some_and(|s| !s.is_empty())
}

fn npc_has_element(npc: &PersonRecord, el: &str) -> bool {
    let lc = npc.linh_can.as_ref().or(npc.root.as_ref());
    let Some(obj) = lc.and_then(Value::as_object) else {
        return false;
    };
    let check_map = |k: &str| {
        obj.get(k)
            .and_then(Value::as_object)
            .and_then(|m| m.get(el))
            .and_then(Value::as_f64)
            .is_some_and(|v| v > 0.0)
    };
    check_map("elements") || check_map("variants")
}

fn npc_element_mismatch(npc: &PersonRecord, it: &ItemRecord) -> bool {
    let kind = it.kind.as_deref().unwrap_or("");
    if kind == "cong_phap" {
        let Some(names) = it.names.as_ref().and_then(Value::as_array) else {
            return false;
        };
        let elems: Vec<&str> = names
            .iter()
            .filter_map(Value::as_str)
            .filter(|s| !s.is_empty())
            .collect();
        return !elems.is_empty() && elems.iter().all(|el| !npc_has_element(npc, el));
    }
    if it.is_phu_bao == Some(true) || kind == "treasure" {
        return false;
    }
    let el = it.element.as_deref().unwrap_or("");
    !el.is_empty() && !npc_has_element(npc, el)
}

fn is_npc_surplus_lot(npc: &PersonRecord, it: &ItemRecord) -> bool {
    let kind = it.kind.as_deref().unwrap_or("");
    if matches!(kind, "herb" | "material")
        || is_destroyed(it)
        || is_spent_phu_bao(it)
        || has_sect_owner(it)
        || it.bound == Some(true)
        || it.reserved == Some(true)
        || it.consigned == Some(true)
        || it.shelf_protected == Some(true)
        || it.lost == Some(true)
        || !is_non_fungible(it)
        || (kind == "artifact" && is_t2_low_grade_junk(it))
        || (kind == "pill" && is_permanent_max_uses_pill(it))
    {
        return false;
    }
    (kind == "artifact" && it.tier.unwrap_or(0) > npc.realm_index) || npc_element_mismatch(npc, it)
}

fn regional_consignor_candidates(db: &WorldDb, region_id: &str, cap: usize) -> Vec<PersonId> {
    let mkt_regs = market_regions_for(db, region_id);
    let mut out: Vec<PersonId> = Vec::new();
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_player || p.is_beast {
            continue;
        }
        if !region_id.is_empty() {
            let p_reg = p
                .location_id
                .as_deref()
                .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.region_id.as_deref())
                .unwrap_or("");
            if !mkt_regs.iter().any(|r| r == p_reg) {
                continue;
            }
        }
        out.push(pid);
    }
    out.sort_by(|a, b| a.cmp_lex(*b));
    out.truncate(cap);
    out
}

fn map_specialty_to_house_cat(spec_cat: &str, local_rng: &mut GodotPcg32) -> Option<&'static str> {
    if let Some(&known) = HOUSE_CATS.iter().find(|&&c| c == spec_cat) {
        return Some(known);
    }
    match spec_cat {
        "pill" => Some("max_uses_pill"),
        "herb" => Some(if (local_rng.randf() as f64) < 0.6 {
            "max_uses_pill"
        } else {
            "storage"
        }),
        "ore" => Some(if (local_rng.randf() as f64) < 0.5 {
            "artifact_blueprint"
        } else {
            "artifact"
        }),
        _ => None,
    }
}

/// Populates vault carryover lots (up to 2, FIFO sorted by `(vault_seq, id)`, excluding destroyed,
/// low-grade junk, sect heirlooms, and non-great-seat permanent pills), regional NPC surplus
/// consignments (up to 2, capped at `n_lots - 1`), and template-backed house lots honoring
/// `house_category_weights` and `specialty_categories`.
pub(super) fn populate_auction_lots(
    db: &mut WorldDb,
    ctx: &PopulateLotsCtx<'_>,
    local_rng: &mut GodotPcg32,
) -> Vec<Value> {
    let place_id = ctx.place_id;
    let auc_id_str = ctx.auc_id_str;
    let owner_key = ctx.owner_key;
    let is_great_seat = ctx.is_great_seat;
    let specialty_categories = ctx.specialty_categories;
    let n_lots = ctx.n_lots;
    let cfg = &economy_config().auction;
    let mut lots = Vec::with_capacity(n_lots);

    // (a) Vault carryover: filtered non-destroyed items sorted ascending by `(vault_seq, id)`.
    let vault_key = vault_owner(place_id);
    let mut fifo: Vec<(i64, String, ItemId)> = db
        .items_by_owner(&vault_key)
        .iter()
        .filter_map(|&iid| {
            let it = db.items.get(iid)?;
            if is_destroyed(it)
                || is_t2_low_grade_junk(it)
                || has_sect_owner(it)
                || (is_permanent_max_uses_pill(it) && !is_great_seat)
            {
                return None;
            }
            let vseq = it
                .extras
                .get("vault_seq")
                .and_then(Value::as_i64)
                .unwrap_or(i64::MAX);
            Some((vseq, it.id.clone(), iid))
        })
        .collect();
    fifo.sort_by(|a, b| a.0.cmp(&b.0).then_with(|| a.1.cmp(&b.1)));
    fifo.truncate(2.min(n_lots));

    let mut seq = 0usize;
    for (_, _, vit) in fifo {
        let (v_app, unsold_cnt) = match db.items.get(vit) {
            Some(it) => (
                v_appraised(it),
                it.extras
                    .get("auction_unsold_count")
                    .and_then(Value::as_i64)
                    .unwrap_or(0),
            ),
            None => continue,
        };
        let v_res = if unsold_cnt >= 1 {
            gmath::ceili(cfg.returning_lot_reserve_mult * (v_app.max(1) as f64) - 1e-6)
                .max(1)
                .min(house_reserve_of(v_app))
        } else {
            house_reserve_of(v_app)
        };
        let item_id_str = vit.to_string();
        if let Some(it) = db.items.get_mut(vit) {
            it.consigned = Some(true);
            it.consignor_id = None;
            it.consigned_auction_id = Some(auc_id_str.to_owned());
        }
        let _ = db.set_item_owner(vit, Some(owner_key.to_owned()));
        seq += 1;
        lots.push(json!({
            "lot_id": format!("lot_{seq}"),
            "item_id": item_id_str,
            "consignor_id": "",
            "consignor_sect_id": "",
            "source": "vault_carryover",
            "returning_unsold": unsold_cnt >= 1,
            "unsold_count": unsold_cnt,
            "v_appraised": v_app,
            "reserve": v_res,
            "listing_fee": 0,
            "reserved_listing_fee": 0,
            "escrow_held": false,
            "hammer": 0,
            "winner_id": "",
            "status": "pending",
        }));
    }

    // (b) Regional NPC surplus consignments (up to 2 lots, capped at `n_lots - 1`).
    let npc_cap = (lots.len() + 2).min(n_lots.saturating_sub(1));
    if lots.len() < npc_cap {
        let candidates = regional_consignor_candidates(db, ctx.region_id, 48);
        for npc_pid in candidates {
            if lots.len() >= npc_cap {
                break;
            }
            let nid = npc_pid.to_string();
            let (chosen_iid, npc_sect) = {
                let Some(npc) = db.people.get(npc_pid) else {
                    continue;
                };
                let protected = protected_item_ids_in_db(db, npc);
                let natal = npc.natal_item_id.as_deref().unwrap_or("");
                let mut owned: Vec<ItemId> = db.items_by_owner(&nid).to_vec();
                owned.sort_by(|a, b| a.cmp_lex(*b));
                let picked = owned.into_iter().find(|&iid| {
                    let Some(it) = db.items.get(iid) else {
                        return false;
                    };
                    if it.owner_id.as_deref() != Some(nid.as_str())
                        || it.id == natal
                        || protected.contains(&it.id)
                    {
                        return false;
                    }
                    is_npc_surplus_lot(npc, it)
                });
                (picked, npc.sect_id.clone().unwrap_or_default())
            };
            let Some(raw_iid) = chosen_iid else {
                continue;
            };
            let Some(single_iid) = split_single_unit(db, raw_iid) else {
                continue;
            };
            let v_app = db.items.get(single_iid).map_or(100, v_appraised).max(1);
            let reserve = npc_reserve_of(v_app);
            if single_iid == raw_iid {
                release_outbound_refs(db, npc_pid, single_iid);
                refund_departed_item_tree(db, npc_pid, single_iid);
            }
            if let Some(it) = db.items.get_mut(single_iid) {
                it.consigned = Some(true);
                it.consignor_id = Some(nid.clone());
                it.consigned_auction_id = Some(auc_id_str.to_owned());
            }
            let _ = db.set_item_owner(single_iid, Some(owner_key.to_owned()));
            seq += 1;
            lots.push(json!({
                "lot_id": format!("lot_{seq}"),
                "item_id": single_iid.to_string(),
                "consignor_id": nid,
                "consignor_sect_id": npc_sect,
                "source": "npc",
                "v_appraised": v_app,
                "reserve": reserve,
                "listing_fee": 0,
                "reserved_listing_fee": 0,
                "escrow_held": false,
                "hammer": 0,
                "winner_id": "",
                "status": "pending",
            }));
        }
    }

    // (c) Template-backed house lots honoring `house_category_weights` + grand-venue specialty bias.
    let default_weights: [(&str, u32); 9] = [
        ("artifact", 34),
        ("storage", 21),
        ("diagram_manual", 11),
        ("phu_bao", 10),
        ("artifact_blueprint", 7),
        ("insect_brood", 5),
        ("talisman_pattern", 5),
        ("treasure", 4),
        ("beast_egg", 3),
    ];
    let cat_weights: Vec<(&str, u32)> = if cfg.house_category_weights.is_empty() {
        default_weights.to_vec()
    } else {
        cfg.house_category_weights
            .iter()
            .map(|(k, &w)| (k.as_str(), w))
            .collect()
    };
    let bias = cfg.grand_venue_specialty_bias.clamp(0.0, 1.0);

    while seq < n_lots {
        seq += 1;
        let category = if !specialty_categories.is_empty() && (local_rng.randf() as f64) < bias {
            let mut spec_w: Vec<(&str, u32)> = Vec::with_capacity(specialty_categories.len());
            for sc in specialty_categories {
                if let Some(mapped) = map_specialty_to_house_cat(sc, local_rng) {
                    let base_w = cat_weights
                        .iter()
                        .find(|(k, _)| *k == mapped)
                        .map_or(15, |(_, w)| *w);
                    spec_w.push((mapped, base_w.max(8)));
                }
            }
            if spec_w.is_empty() {
                weighted_pick_key(&cat_weights, local_rng)
            } else {
                weighted_pick_key(&spec_w, local_rng)
            }
        } else {
            weighted_pick_key(&cat_weights, local_rng)
        };
        let Some(iid) = generate_curated_item(
            db,
            &CuratedItemReq {
                category,
                is_great_seat,
                owner_key,
                extra_tags: &[],
                seq,
                for_showcase: false,
            },
            local_rng,
        ) else {
            break;
        };
        let v_app = db.items.get(iid).map_or(100, v_appraised).max(100);
        lots.push(json!({
            "lot_id": format!("lot_{seq}"),
            "item_id": iid.to_string(),
            "consignor_id": "",
            "consignor_sect_id": "",
            "source": "house",
            "v_appraised": v_app,
            "reserve": house_reserve_of(v_app),
            "listing_fee": 0,
            "reserved_listing_fee": 0,
            "escrow_held": false,
            "hammer": 0,
            "winner_id": "",
            "status": "pending",
        }));
    }
    lots
}
