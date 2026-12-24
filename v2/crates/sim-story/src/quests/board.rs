//! Standing quest board management mirroring `quest_board.gd`.

use serde_json::Value;
use sim_core::{PersonId, PlaceId};
use sim_data::QuestBoardRecord;
use sim_state::WorldDb;

use crate::quests::generator::{QuestOffer, QuestOfferParams, QuestTemplate, generate_offer};

/// Default board capacity per settlement/sect hall.
const DEFAULT_BOARD_SIZE: usize = 3;

/// Returns `true` when `place_id` hosts a standing quest board.
#[must_use]
pub fn has_board(db: &WorldDb, place_id: &str) -> bool {
    let Some(pl_id) = parse_place_id(place_id) else {
        return false;
    };
    let Some(place) = db.places.get(pl_id) else {
        return false;
    };
    if place.bounties.unwrap_or(false)
        || place
            .holder
            .as_ref()
            .and_then(Value::as_str)
            .is_some_and(|s| !s.is_empty())
    {
        return true;
    }
    matches!(
        place.kind.as_deref().or(place.place_type.as_deref()),
        Some("city" | "town" | "sect_hall" | "market" | "fortress" | "hub")
    )
}

/// Lists all open quest offers currently posted on `place_id`'s board.
#[must_use]
pub fn list_board(db: &WorldDb, place_id: &str) -> Vec<QuestOffer> {
    let Some(rec) = db.quest_boards.get(&place_id.to_owned()) else {
        return Vec::new();
    };
    rec.slots
        .iter()
        .filter_map(|v| serde_json::from_value(v.clone()).ok())
        .collect()
}

/// Lists rumor leads posted on `place_id`'s board.
#[must_use]
pub fn list_rumor_leads(db: &WorldDb, place_id: &str) -> Vec<Value> {
    db.quest_boards
        .get(&place_id.to_owned())
        .map_or_else(Vec::new, |r| r.rumor_leads.clone())
}

/// Refreshes `place_id`'s quest board for `abs_season`, pruning stale targets and rotating oldest slot.
pub fn refresh_place_board(
    db: &mut WorldDb,
    place_id: &str,
    templates: &[QuestTemplate],
    applicant_realm: i64,
    seed: u64,
    abs_season: i64,
    board_size: usize,
) -> Vec<QuestOffer> {
    if !has_board(db, place_id) {
        return Vec::new();
    }
    let cap = if board_size == 0 {
        DEFAULT_BOARD_SIZE
    } else {
        board_size
    };
    let key = place_id.to_owned();
    let mut rec = db
        .quest_boards
        .get(&key)
        .cloned()
        .unwrap_or_else(|| QuestBoardRecord {
            id: key.clone(),
            place_id: key.clone(),
            last_refresh_season: -1,
            next_offer_idx: 0,
            rumor_leads: Vec::new(),
            slots: Vec::new(),
            spent_pairs: Value::Object(serde_json::Map::new()),
            extras: sim_core::OrdMap::new(),
        });

    let mut offers: Vec<QuestOffer> = rec
        .slots
        .iter()
        .filter_map(|v| serde_json::from_value::<QuestOffer>(v.clone()).ok())
        .filter(|q| offer_still_valid(db, q, abs_season))
        .collect();

    if rec.last_refresh_season >= 0 && abs_season > rec.last_refresh_season && offers.len() >= cap {
        offers.remove(0);
    }

    let mut open_tpls: Vec<String> = offers.iter().map(|q| q.template_id.clone()).collect();
    while offers.len() < cap {
        let params = QuestOfferParams {
            templates,
            source: "board",
            place_id,
            issuer_id: "",
            sect_id: "",
            applicant_realm,
            seed,
            abs_season,
            offer_idx: rec.next_offer_idx,
            exclude_template_ids: &open_tpls,
        };
        rec.next_offer_idx += 1;
        let Some(offer) = generate_offer(db, &params) else {
            break;
        };
        open_tpls.push(offer.template_id.clone());
        offers.push(offer);
    }

    rec.last_refresh_season = abs_season;
    rec.slots = offers
        .iter()
        .filter_map(|q| serde_json::to_value(q).ok())
        .collect();
    db.quest_boards.insert(key, rec);
    offers
}

/// Removes and returns `quest_id` from `place_id`'s board when present.
pub fn take_from_board(db: &mut WorldDb, place_id: &str, quest_id: &str) -> Option<QuestOffer> {
    let key = place_id.to_owned();
    let rec = db.quest_boards.get_mut(&key)?;
    let mut found_idx = None;
    let mut found_offer = None;
    for (idx, val) in rec.slots.iter().enumerate() {
        if let Ok(offer) = serde_json::from_value::<QuestOffer>(val.clone())
            && offer.id == quest_id
        {
            found_idx = Some(idx);
            found_offer = Some(offer);
            break;
        }
    }
    let idx = found_idx?;
    rec.slots.remove(idx);
    found_offer
}

fn offer_still_valid(db: &WorldDb, offer: &QuestOffer, abs_season: i64) -> bool {
    if offer.deadline_season <= abs_season {
        return false;
    }
    if !offer.target_id.is_empty() {
        let target_alive = offer
            .target_id
            .parse::<PersonId>()
            .ok()
            .and_then(|id| db.people.get(id))
            .is_some_and(|p| p.alive);
        if !target_alive {
            return false;
        }
    }
    true
}

fn parse_place_id(place_id: &str) -> Option<PlaceId> {
    let digits = place_id
        .strip_prefix("pl")
        .or_else(|| place_id.strip_prefix('l'))?;
    let n: u32 = digits.parse().ok()?;
    PlaceId::from_u32(n)
}
