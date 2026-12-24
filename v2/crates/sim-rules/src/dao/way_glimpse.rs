//! Deterministic build-affinity glimpse draw rules for the 301-Way catalog.

use sim_core::{GodotPcg32, OrdMap, gmath};
use sim_data::GameData;

use crate::dao::RootState;
use crate::dao::way::{
    DaoWayCatalog, WayCharState, WayGraph, has_avatar_fifth_dao, held_effects, max_ways,
};
use crate::dao::way_tables::{
    AVATAR_GLIMPSE_KEY, DEFAULT_FOCUS_CATEGORY_WEIGHT, DYNAMIC_AFFINITY_TOP_BAND,
    INNATE_UNDERSTANDING_EFFECT, affinity_tag_ways, sect_signature_list,
};

#[derive(Debug, Default, Clone, PartialEq)]
pub struct BuildSignals {
    /// Stat key -> weight.
    pub stats: OrdMap<String, f64>,
    /// Combat/modifier scope tag -> weight.
    pub scopes: OrdMap<String, f64>,
    /// Way category -> weight.
    pub categories: OrdMap<String, f64>,
    /// Element slug -> weight.
    pub elems: OrdMap<String, f64>,
    /// Tag slug -> weight (feeds curated `affinity_tag_ways`).
    pub tags: OrdMap<String, f64>,
}

/// Returns the active glimpse slot key (`"1"`, `"avatar"`, etc.), or `None` if unavailable.
#[must_use]
pub fn glimpse_slot_key(
    catalog: &DaoWayCatalog,
    state: &WayCharState,
    gd: &GameData,
) -> Option<String> {
    if state.realm_index < gd.dao_constants.dao_glimpse_realm_min
        || gd.dao_constants.dao_glimpses_per_realm == 0
        || state.ways_unlocked.len() >= max_ways(catalog, state)
    {
        return None;
    }
    let rkey = state.realm_index.to_string();
    if !state.way_glimpses_used.get(&rkey).copied().unwrap_or(false) {
        return Some(rkey);
    }
    if has_avatar_fifth_dao(catalog, state)
        && state.avatar_way_id.is_none()
        && !state
            .way_glimpses_used
            .get(&AVATAR_GLIMPSE_KEY.to_owned())
            .copied()
            .unwrap_or(false)
    {
        return Some(AVATAR_GLIMPSE_KEY.to_owned());
    }
    None
}

/// Returns `true` iff `state` has an unused Way glimpse slot available right now.
#[must_use]
pub fn can_glimpse(catalog: &DaoWayCatalog, state: &WayCharState, gd: &GameData) -> bool {
    glimpse_slot_key(catalog, state, gd).is_some()
}

/// Draws deterministic glimpse offers: **2 Build Affinity slots + 1 Sect Signature slot** (plus wild-card if `k > 3`),
/// adding `+1` offer when *Innate Understanding* is held. Uses [`GodotPcg32::keyed_str`].
#[must_use]
pub fn glimpse_offers(
    catalog: &DaoWayCatalog,
    state: &WayCharState,
    signals: &BuildSignals,
    gd: &GameData,
    game_seed: &str,
    offer_bonus: u32,
    focus_category: &str,
) -> Vec<String> {
    let pool: Vec<String> = catalog
        .way_ids
        .iter()
        .filter(|wid| !state.ways_unlocked.contains(*wid))
        .cloned()
        .collect();
    if pool.is_empty() {
        return Vec::new();
    }
    let innate_bonus = u32::from(
        held_effects(catalog, state)
            .iter()
            .any(|e| e == INNATE_UNDERSTANDING_EFFECT),
    );
    let base_sz = gd.dao_constants.dao_offer_size.max(1);
    let k = (base_sz + offer_bonus + innate_bonus).min(pool.len() as u32) as usize;
    let slot_k =
        glimpse_slot_key(catalog, state, gd).unwrap_or_else(|| state.realm_index.to_string());
    let fcat = focus_category.trim();

    let dyn_pool = dynamic_slot1_candidates(catalog, &pool, signals, fcat);
    let root_pool = root_affinity_ways(catalog, &pool, &state.root);
    let mut offer = Vec::with_capacity(k);

    // Slot 1: Dynamic 301-Way live-build match (top-band cap 12, optional focus_category weight 4.0).
    if offer.len() < k {
        let src = if dyn_pool.is_empty() {
            &root_pool
        } else {
            &dyn_pool
        };
        let key = if fcat.is_empty() {
            format!("dao_offer_dyn:{game_seed}:{}:{slot_k}", state.id)
        } else {
            format!("dao_offer_dyn:{game_seed}:{}:{slot_k}:{fcat}", state.id)
        };
        for wid in keyed_shuffle(src, &key) {
            if !offer.contains(&wid) {
                offer.push(wid);
                break;
            }
        }
    }
    // Slot 2: Spiritual roots affinity fallback.
    if offer.len() < k {
        let src = if root_pool.is_empty() {
            &dyn_pool
        } else {
            &root_pool
        };
        let key = format!("dao_offer_aff:{game_seed}:{}:{slot_k}", state.id);
        for wid in keyed_shuffle(src, &key) {
            if !offer.contains(&wid) {
                offer.push(wid);
                break;
            }
        }
    }
    if offer.len() < k.min(2) && !dyn_pool.is_empty() {
        let key = format!("dao_offer_dyn2:{game_seed}:{}:{slot_k}", state.id);
        for wid in keyed_shuffle(&dyn_pool, &key) {
            if !offer.contains(&wid) {
                offer.push(wid);
                break;
            }
        }
    }
    // Slot 3: Sect Signature Way (1 slot).
    if offer.len() < k {
        let sect_cands: Vec<String> = sect_signature_list(&state.sect_key)
            .iter()
            .filter(|&&wid| pool.iter().any(|p| p == wid))
            .map(|&wid| wid.to_owned())
            .collect();
        let key = format!("dao_offer_sect:{game_seed}:{}:{slot_k}", state.id);
        for wid in keyed_shuffle(&sect_cands, &key) {
            if !offer.contains(&wid) {
                offer.push(wid);
                break;
            }
        }
    }
    // Slots 4..k: Deterministic wild-card discovery.
    if offer.len() < k {
        let wild: Vec<String> = pool
            .iter()
            .filter(|wid| !offer.contains(*wid))
            .cloned()
            .collect();
        let key = format!("dao_offer:{game_seed}:{}:{slot_k}", state.id);
        for wid in keyed_shuffle(&wild, &key) {
            offer.push(wid);
            if offer.len() >= k {
                break;
            }
        }
    }
    offer
}

fn dynamic_slot1_candidates(
    catalog: &DaoWayCatalog,
    pool: &[String],
    signals: &BuildSignals,
    focus_category: &str,
) -> Vec<String> {
    let mut pref_tag_ways: OrdMap<String, f64> = OrdMap::new();
    for tk in signals.tags.keys() {
        for &wid in affinity_tag_ways(tk) {
            let key = wid.to_owned();
            let cur = pref_tag_ways.get(&key).copied().unwrap_or(0.0);
            if 1.8 > cur {
                pref_tag_ways.insert(key, 1.8);
            }
        }
    }
    let mut scored: Vec<(i64, f64, String)> = Vec::new();
    for wid in pool {
        let Some(w) = catalog.way(wid) else {
            continue;
        };
        let sc = score_way(w, signals, &pref_tag_ways, focus_category);
        if sc > 1e-6 {
            let q = gmath::roundf(sc * 10_000.0) as i64;
            scored.push((q, sc, wid.clone()));
        }
    }
    if scored.is_empty() {
        return Vec::new();
    }
    scored.sort_by(|a, b| b.0.cmp(&a.0).then_with(|| a.2.cmp(&b.2)));
    let floor_score = scored[0].1 * 0.60;
    let mut out = Vec::new();
    for item in scored.into_iter().take(DYNAMIC_AFFINITY_TOP_BAND) {
        if out.len() >= 4 && item.1 < floor_score {
            break;
        }
        out.push(item.2);
    }
    out
}

fn score_way(
    w: &WayGraph,
    signals: &BuildSignals,
    pref_tag_ways: &OrdMap<String, f64>,
    focus_category: &str,
) -> f64 {
    let mut score = 0.0_f64;
    let mut stat_sum = 0.0_f64;
    for (st, &wt) in signals.stats.iter() {
        if w.theme_stats.contains(st) {
            stat_sum += wt;
        }
    }
    if stat_sum > 0.0 {
        let denom = gmath::sqrt((w.theme_stats.len().max(1)) as f64);
        score += stat_sum * 1.4 / denom;
    }
    for (sc, &wt) in signals.scopes.iter() {
        if w.scopes.contains(sc) {
            score += wt * 2.4;
        }
    }
    if let Some(&cat_wt) = signals.categories.get(&w.category) {
        score += cat_wt * 1.9;
    }
    if let Some(&el_wt) = signals.elems.get(&w.id) {
        score += el_wt * 1.6;
    }
    if let Some(&ptw) = pref_tag_ways.get(&w.id) {
        score += ptw;
    }
    if !focus_category.is_empty() && w.category == focus_category {
        score += DEFAULT_FOCUS_CATEGORY_WEIGHT;
    }
    score
}

fn root_affinity_ways(catalog: &DaoWayCatalog, pool: &[String], root: &RootState) -> Vec<String> {
    let mut pref = Vec::new();
    for el in root.elements.keys() {
        if root.purity(el) >= 35.0 {
            for &wid in affinity_tag_ways(el) {
                if !pref.contains(&wid) {
                    pref.push(wid);
                }
            }
        }
    }
    for vid in root.variants.keys() {
        if root.purity(vid) >= 30.0 {
            for &wid in affinity_tag_ways(vid) {
                if !pref.contains(&wid) {
                    pref.push(wid);
                }
            }
        }
    }
    pool.iter()
        .filter(|wid| {
            pref.contains(&wid.as_str())
                || catalog.way(wid).is_some_and(|w| {
                    root.elements
                        .get(&w.id)
                        .is_some_and(|_| root.purity(&w.id) >= 35.0)
                })
        })
        .cloned()
        .collect()
}

fn keyed_shuffle(items: &[String], hash_key: &str) -> Vec<String> {
    let mut out = items.to_vec();
    if out.len() <= 1 {
        return out;
    }
    let mut rng = GodotPcg32::keyed_str(hash_key);
    for i in 0..out.len() - 1 {
        let j = i + rng.randi_range(0, (out.len() - 1 - i) as i32) as usize;
        out.swap(i, j);
    }
    out
}
