//! House auction lot generation (FIFO vault carryover + template-backed curated house lots
//! weighted by `economy.json:auction.house_category_weights` and grand-venue specialties).

use serde_json::{Value, json};
use sim_core::{GodotPcg32, ItemId, gmath};
use sim_state::WorldDb;

use crate::economy::outbound::is_destroyed;
use crate::economy::pavilion_curate::{CuratedItemReq, generate_curated_item, weighted_pick_key};
use crate::economy::{economy_config, v_appraised, vault_owner};

use super::pool::house_reserve_of;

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

/// Context for populating vault carryover and house auction lots.
pub(super) struct PopulateLotsCtx<'a> {
    pub(super) place_id: &'a str,
    pub(super) auc_id_str: &'a str,
    pub(super) owner_key: &'a str,
    pub(super) is_great_seat: bool,
    pub(super) specialty_categories: &'a [String],
    pub(super) n_lots: usize,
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

/// Populates vault carryover lots (up to 2, FIFO sorted by `(vault_seq, id)`, excluding destroyed)
/// plus template-backed house lots honoring `house_category_weights` and `specialty_categories`.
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

    // (a) Vault carryover: non-destroyed items sorted ascending by `(vault_seq, id)`.
    let vault_key = vault_owner(place_id);
    let mut fifo: Vec<(i64, String, ItemId)> = db
        .items_by_owner(&vault_key)
        .iter()
        .filter_map(|&iid| {
            let it = db.items.get(iid)?;
            if is_destroyed(it) {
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
            it.consignor_id = Some(String::new());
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

    // (b) Template-backed house lots honoring `house_category_weights` + grand-venue specialty bias.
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
