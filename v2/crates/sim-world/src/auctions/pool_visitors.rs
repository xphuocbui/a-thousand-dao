//! Great-Seat cross-market bidder visitor pools and post-acquisition NPC artifact auto-equip.
//!
//! Extracted from `auctions/pool.rs` to keep every module well below the 780 LOC cap
//! (`RC15-3A-P2-03`, matching `market_auctions_bidding.gd:268-286`, `auction_fast_helpers.gd:1411-1451`,
//! `market_auctions_clearing.gd:1707-1720`, and `market_barter.gd:483-513`).

use serde_json::Value;
use sim_core::{ItemId, OrdMap, PersonId, PlaceId, gmath};
use sim_data::{GameData, ItemRecord};
use sim_rules::items::slots::{
    ControlOptions, EXTRA_SLOT, EquipConfig, can_equip_in_slot, controlled, extract_equipped_ids,
};
use sim_state::{WorldDb, parse_prefixed_id};

use crate::economy::{economy_config, market_id, reserve_by_realm};

use super::pool::{is_scheduled_season, regional_bidder_pool};

/// Looks up the authored [`crate::economy::GrandVenueCfg`] for `place` from `economy.json`.
/// Treats a non-negative `continent_id` as authoritative; falls back to numeric `id` then
/// case-insensitive `name` strictly when `continent_id` is absent or negative (`RC-W5AR4-05`).
#[must_use]
pub fn grand_venue_cfg_for_place(
    place: &sim_data::PlaceRecord,
) -> Option<&'static crate::economy::GrandVenueCfg> {
    let venues = &economy_config().grand_auctions.venues;
    if venues.is_empty() {
        return None;
    }
    if let Some(cid) = place.continent_id.filter(|&c| c >= 0) {
        return venues.iter().find(|v| v.place_id == cid);
    }
    if let Some(pid_num) = place
        .id
        .strip_prefix('l')
        .unwrap_or(&place.id)
        .trim()
        .parse::<i64>()
        .ok()
        .filter(|&n| n >= 0)
        && let Some(v) = venues.iter().find(|v| v.place_id == pid_num)
    {
        return Some(v);
    }
    let p_name_l = place.name.trim().to_lowercase();
    if !p_name_l.is_empty() {
        return venues
            .iter()
            .find(|v| v.place_name.trim().to_lowercase() == p_name_l);
    }
    None
}

/// True when `place` matches one of the 10 continental Grand Auction venues (`T-041`).
#[must_use]
pub fn is_grand_venue_place(place: &sim_data::PlaceRecord) -> bool {
    grand_venue_cfg_for_place(place).is_some()
}

/// Looks up `(grand_venue_id, specialty_categories, sealed_screen)` for `place` from `economy.json`.
#[must_use]
pub fn grand_venue_for_place(place: &sim_data::PlaceRecord) -> Option<(i64, Vec<String>, bool)> {
    let venue = grand_venue_cfg_for_place(place)?;
    let sealed = venue.flagship || venue.co_host_sect == "thien_bao";
    Some((venue.place_id, venue.specialty_categories.clone(), sealed))
}

/// True when a Grand Venue fires on `s_abs`, honoring its 4-year `(year_offset, season)` circuit
/// at standard cadence and falling back to [`is_scheduled_season`] under modified cadences (`T-041`).
#[must_use]
pub fn is_grand_venue_scheduled_season(
    place_id: &str,
    venue: &crate::economy::GrandVenueCfg,
    s_abs: i64,
    stagger_mod: i64,
) -> bool {
    let period_years = economy_config().grand_auctions.circuit_period_years.max(1);
    let season_idx = match venue.season.trim().to_ascii_lowercase().as_str() {
        "spring" => Some(0_i64),
        "summer" => Some(1_i64),
        "autumn" => Some(2_i64),
        "winter" => Some(3_i64),
        _ => None,
    };
    if let Some(s_idx) = season_idx
        && stagger_mod == period_years * 4
    {
        return gmath::posmod(s_abs.div_euclid(4), period_years)
            == gmath::posmod(venue.year_offset, period_years)
            && gmath::posmod(s_abs, 4) == s_idx;
    }
    is_scheduled_season(place_id, s_abs, stagger_mod)
}

fn is_elder_npc(p: &sim_data::PersonRecord) -> bool {
    matches!(p.sect_rank.as_deref(), Some("truong_lao" | "tong_chu"))
        && p.sect_id.as_deref().is_some_and(|s| !s.is_empty())
}

fn market_regions_of_sect(db: &WorldDb, market_sect_id: &str) -> Vec<String> {
    if market_sect_id.is_empty() {
        return Vec::new();
    }
    let mk = market_id(market_sect_id);
    let Some(rec) = db.markets.get(&mk) else {
        return Vec::new();
    };
    match rec.fields.get("regions") {
        Some(Value::Object(m)) => m.keys().cloned().collect(),
        Some(Value::Array(arr)) => arr
            .iter()
            .filter_map(Value::as_str)
            .map(str::to_owned)
            .collect(),
        _ => Vec::new(),
    }
}

/// Appends Great-Seat cross-market visitors into `pool` (deduplicated, sorted by cash desc then ID asc).
///
/// Matches oracle `auction_fast_helpers.gd:1411-1451`:
/// - Continent-wide `realm_index >= 4` cultivators
/// - Continent-wide `realm_index >= 3` Sect Elders (`truong_lao` / `tong_chu`)
/// - Host Great-Sect market `realm_index >= 2` cultivators across all regions of `mk:<market_sect_id>`.
pub(crate) fn append_great_seat_visitors(
    db: &WorldDb,
    region_id: &str,
    market_sect_id_opt: Option<&str>,
    pool: &mut Vec<(PersonId, i64)>,
) {
    let mut seen: OrdMap<PersonId, ()> = OrdMap::new();
    for &(pid, _) in pool.iter() {
        seen.insert(pid, ());
    }
    let host_regs = market_sect_id_opt
        .filter(|s| !s.is_empty())
        .map(|s| market_regions_of_sect(db, s))
        .unwrap_or_default();
    let reserves = reserve_by_realm();
    let max_rl = reserves.len().saturating_sub(1);
    let mut added = false;

    for &pid in db.living() {
        if seen.contains_key(&pid) {
            continue;
        }
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_player || p.is_beast {
            continue;
        }
        let r = p.realm_index.max(0);
        let elder = is_elder_npc(p);
        let eligible = if r >= 4 || (r >= 3 && elder) {
            true
        } else if r >= 2 && !host_regs.is_empty() {
            let p_reg = p
                .location_id
                .as_deref()
                .and_then(|s| parse_prefixed_id::<PlaceId>("l", s))
                .and_then(|pl| db.places.get(pl))
                .and_then(|pl| pl.region_id.as_deref())
                .unwrap_or("");
            !p_reg.is_empty() && p_reg != region_id && host_regs.iter().any(|hr| hr == p_reg)
        } else {
            false
        };
        if !eligible {
            continue;
        }
        let bal = db.ledger.person_balance(pid);
        let idx = (r as usize).min(max_rl);
        let reserve = reserves.get(idx).copied().unwrap_or(0.0);
        let cash = gmath::floori((bal - reserve).max(0.0)).max(0);
        if cash > 0 || elder {
            seen.insert(pid, ());
            pool.push((pid, cash));
            added = true;
        }
    }
    if added {
        pool.sort_by(|a, b| b.1.cmp(&a.1).then_with(|| a.0.cmp_lex(b.0)));
    }
}

/// Returns local market bidders plus Great-Seat cross-market visitors sorted by cash desc then ID asc.
#[must_use]
pub fn great_seat_bidder_pool(
    db: &WorldDb,
    region_id: &str,
    market_sect_id: &str,
    exclude_id: Option<PersonId>,
) -> Vec<PersonId> {
    let mut pairs: Vec<(PersonId, i64)> = regional_bidder_pool(db, region_id, exclude_id)
        .into_iter()
        .filter_map(|pid| {
            let p = db.people.get(pid)?;
            Some((pid, crate::economy::npc_cash_max(db, p)))
        })
        .collect();
    append_great_seat_visitors(db, region_id, Some(market_sect_id), &mut pairs);
    if let Some(ex) = exclude_id {
        pairs.retain(|(pid, _)| *pid != ex);
    }
    pairs.into_iter().map(|(pid, _)| pid).collect()
}

fn artifact_equip_score(it: &ItemRecord) -> (i64, i64, i64, i64) {
    let rarity_cls = if it.unique == Some(true) {
        2
    } else if it.named.as_deref().is_some_and(|s| !s.is_empty()) {
        1
    } else {
        0
    };
    (
        it.tier.unwrap_or(0),
        it.grade.unwrap_or(0),
        rarity_cls,
        gmath::floori(it.value.unwrap_or(0.0)),
    )
}

fn preferred_base_slot(item: &ItemRecord, cfg: &EquipConfig) -> Option<&'static str> {
    for (slot, _) in &cfg.base_slots {
        if can_equip_in_slot(item, slot, cfg) {
            return match slot.as_str() {
                "weapon" => Some("weapon"),
                "armour" => Some("armour"),
                "ring" => Some("ring"),
                "necklace" => Some("necklace"),
                _ => None,
            };
        }
    }
    let base = item.base.as_deref().unwrap_or("").to_ascii_lowercase();
    if base.is_empty() {
        return None;
    }
    if matches!(
        base.as_str(),
        "sword"
            | "saber"
            | "blade"
            | "spear"
            | "staff"
            | "bow"
            | "fan"
            | "halberd"
            | "dagger"
            | "kiem"
            | "dao"
            | "thuong"
            | "cung"
            | "phien"
    ) {
        Some("weapon")
    } else if matches!(
        base.as_str(),
        "armour" | "armor" | "robe" | "giap" | "bao" | "y" | "dao_bao"
    ) {
        Some("armour")
    } else if matches!(base.as_str(), "ring" | "nhan" | "gioi_chi") {
        Some("ring")
    } else if matches!(
        base.as_str(),
        "necklace" | "pendant" | "lien" | "ngoc_boi" | "day_chuyen" | "phu_boi"
    ) {
        Some("necklace")
    } else {
        None
    }
}

fn fallback_equip_cfg() -> EquipConfig {
    let mut cfg = EquipConfig::default();
    for (bases, role) in [
        (
            &[
                "weapon", "sword", "saber", "spear", "staff", "bow", "blade", "kiem", "phi_kiem",
                "dao", "thuong", "con", "phu", "cung", "quyen", "phien",
            ][..],
            "weapon",
        ),
        (
            &["armour", "armor", "robe", "giap", "bao", "y", "dao_bao"][..],
            "body_gear",
        ),
        (&["ring", "nhan", "gioi_chi"][..], "ring"),
        (
            &[
                "necklace",
                "pendant",
                "lien",
                "ngoc_boi",
                "day_chuyen",
                "phu_boi",
            ][..],
            "necklace",
        ),
    ] {
        for &b in bases {
            cfg.base_roles.insert(b.to_owned(), vec![role.to_owned()]);
        }
    }
    cfg
}

fn derived_npc_base_than_thuc(p: &sim_data::PersonRecord, cfg: &EquipConfig) -> f64 {
    if let Some(tt) = p
        .extras
        .get("than_thuc")
        .and_then(Value::as_f64)
        .filter(|&v| v.is_finite() && v > 0.0)
    {
        return tt;
    }
    let than_hon = p
        .thien_phu
        .as_ref()
        .map(|tp| tp.than_hon)
        .filter(|&v| v.is_finite() && v > 0.0)
        .unwrap_or(50.0);
    let rl = (p.realm_index.max(0) as usize).min(cfg.ds_ref_by_realm.len().saturating_sub(1));
    let realm_mult = cfg.ds_ref_by_realm.get(rl).copied().unwrap_or(1.0).max(1.0);
    than_hon * realm_mult
}

/// Auto-equips a won or bartered superior artifact on a living non-player NPC (`RC15-3A-P2-03`).
pub(crate) fn maybe_auto_equip_npc_item(db: &mut WorldDb, npc_pid: PersonId, iid: ItemId) -> bool {
    let Some(npc_snap) = db.people.get(npc_pid).cloned() else {
        return false;
    };
    if !npc_snap.alive || npc_snap.is_player || npc_snap.is_beast {
        return false;
    }
    let Some(cand) = db.items.get(iid).cloned() else {
        return false;
    };
    if cand.kind.as_deref() != Some("artifact")
        || cand.owner_id.as_deref() != Some(npc_snap.id.as_str())
        || cand.bound == Some(true)
        || cand.reserved == Some(true)
        || cand.consigned == Some(true)
        || cand
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
        || cand.tier.unwrap_or(0) > npc_snap.realm_index.max(0)
    {
        return false;
    }
    let mut eq_ids = extract_equipped_ids(&npc_snap);
    if eq_ids.iter().any(|id| id == &cand.id) {
        return false;
    }
    let owned_items: Vec<ItemRecord> = db
        .items_by_owner(&npc_snap.id)
        .iter()
        .filter_map(|&oid| db.items.get(oid).cloned())
        .collect();
    let eq_cfg = crate::economy::goods::goods_catalogue()
        .filter(|c| !c.equip_cfg.base_roles.is_empty())
        .map_or_else(fallback_equip_cfg, |c| c.equip_cfg.clone());
    let base_tt = derived_npc_base_than_thuc(&npc_snap, &eq_cfg);
    let ctrl = controlled(
        &npc_snap,
        &GameData::default(),
        &owned_items,
        &eq_ids,
        &ControlOptions {
            base_than_thuc: base_tt,
            extra_artifact_slots: 0,
            single_artifact: false,
            cfg: &eq_cfg,
        },
    );
    let cand_score = artifact_equip_score(&cand);
    let natal_id = npc_snap.natal_item_id.as_deref().unwrap_or("");
    let score_of_id = |id: &str| {
        owned_items
            .iter()
            .find(|it| it.id == id)
            .map(artifact_equip_score)
            .unwrap_or((i64::MIN, i64::MIN, i64::MIN, i64::MIN))
    };

    let mut chosen: Option<(String, Option<String>)> = None;
    if let Some(base_slot) = preferred_base_slot(&cand, &eq_cfg) {
        let cap = eq_cfg
            .base_slots
            .iter()
            .find(|(s, _)| s == base_slot)
            .map_or(1, |&(_, c)| c as usize);
        let in_slot: Vec<&String> = ctrl
            .base_used
            .iter()
            .filter(|id| ctrl.slot_of.get(*id).is_some_and(|s| s == base_slot))
            .collect();
        if in_slot.len() < cap {
            chosen = Some((base_slot.to_owned(), None));
        } else if let Some(weakest) = in_slot
            .into_iter()
            .filter(|id| id.as_str() != natal_id)
            .min_by_key(|id| score_of_id(id))
            && score_of_id(weakest) < cand_score
        {
            chosen = Some((base_slot.to_owned(), Some(weakest.clone())));
        }
    }
    if chosen.is_none() {
        if (ctrl.extra.len() as i64) < ctrl.limit {
            chosen = Some((EXTRA_SLOT.to_owned(), None));
        } else if let Some(weakest) = ctrl
            .extra
            .iter()
            .filter(|id| id.as_str() != natal_id)
            .min_by_key(|id| score_of_id(id))
            && score_of_id(weakest) < cand_score
        {
            chosen = Some((EXTRA_SLOT.to_owned(), Some(weakest.clone())));
        }
    }

    let Some((target_slot, displaced)) = chosen else {
        return false;
    };
    let mut eslots = npc_snap.equip_slots.unwrap_or_default();
    if let Some(disp) = displaced {
        eq_ids.retain(|id| id != &disp);
        eslots.shift_remove(&disp);
    }
    eq_ids.push(cand.id.clone());
    eslots.insert(cand.id, target_slot);
    if let Some(npc) = db.people.get_mut(npc_pid) {
        npc.equipped = Some(Value::Array(
            eq_ids.into_iter().map(Value::String).collect(),
        ));
        npc.equip_slots = Some(eslots);
        return true;
    }
    false
}
