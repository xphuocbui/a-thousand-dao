//! Deterministic build-affinity glimpse draw rules for the 301-Way catalog.

use sim_core::{GodotPcg32, OrdMap, gmath};
use sim_data::{DataVal, GameData, PersonRecord};

use crate::character::linh_can::{LinhCan, element_cycle};
use crate::cultivation::cong_phap;
use crate::dao::RootState;
use crate::dao::way::{
    DaoWayCatalog, WayCharState, WayGraph, has_avatar_fifth_dao, held_effects, max_ways,
};
use crate::dao::way_tables::{
    AVATAR_GLIMPSE_KEY, DEFAULT_FOCUS_CATEGORY_WEIGHT, DYNAMIC_AFFINITY_TOP_BAND,
    INNATE_UNDERSTANDING_EFFECT, affinity_tag_ways, sect_signature_list,
};

/// Weighted build signals feeding the Slot 1 dynamic affinity score.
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

/// Elements, combat tags, and technique kinds of the slotted/known techniques, feeding the Slot 2
/// affinity pool and Way `tech_kinds` requirements.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct ManualAffinity {
    /// Elements/variants named by slotted techniques.
    pub elements: Vec<String>,
    /// Those elements plus the element and tags of every combat art the slotted techniques teach.
    pub tags: Vec<String>,
    /// Technique kinds (`"main"`, `"body"`, `"secret"`, `"aux"`) across all known techniques on `person`.
    pub tech_kinds: Vec<String>,
}

impl ManualAffinity {
    /// Collects the affinity of slotted techniques (`elements`/`tags`) and `tech_kinds` across all
    /// known `person.techniques` (`dao_way.gd:1584-1595`), falling back to `gd.items_cong_phap.templates`
    /// when a technique entry has no hydrated `def`.
    #[must_use]
    pub fn from_person(person: &PersonRecord, gd: &GameData) -> Self {
        let mut out = Self::default();
        let push = |list: &mut Vec<String>, id: &str| {
            if !id.is_empty() && !list.iter().any(|x| x == id) {
                list.push(id.to_owned());
            }
        };
        for key in person.techniques.keys() {
            if let Some(entry) = cong_phap::technique_entry_with_gd(person, key, gd) {
                push(&mut out.tech_kinds, &entry.tech_kind);
            }
        }
        let lc = LinhCan::from_person(person);
        let cfg = cong_phap::CongPhapConfig::from_game_data(gd);
        for key in cong_phap::slotted_with_gd(person, &lc, &cfg, gd) {
            let Some(entry) = person.techniques.get(&key) else {
                continue;
            };
            if let Some(def) = entry.def.as_deref() {
                for el in &def.names {
                    push(&mut out.elements, el);
                    push(&mut out.tags, el);
                }
                for art in def
                    .abilities
                    .iter()
                    .filter_map(|ab| gd.combat_arts.get_by_key(&ab.ability_id))
                {
                    push(&mut out.tags, &art.element);
                    for tag in &art.tags {
                        push(&mut out.tags, tag);
                    }
                }
            } else if let Some(tpl) = gd.items_cong_phap.templates.get_by_key(&key) {
                if let Some(list) = tpl.names.as_list() {
                    for el in list.iter().filter_map(DataVal::as_str) {
                        push(&mut out.elements, el);
                        push(&mut out.tags, el);
                    }
                }
                for ab in &tpl.abilities {
                    let ab_id = ab
                        .get("ability_id")
                        .or_else(|| ab.get("id"))
                        .and_then(DataVal::as_str)
                        .or_else(|| ab.as_str());
                    if let Some(art) = ab_id.and_then(|id| gd.combat_arts.get_by_key(id)) {
                        push(&mut out.tags, &art.element);
                        for tag in &art.tags {
                            push(&mut out.tags, tag);
                        }
                    }
                }
            }
        }
        out
    }
}

/// True iff `root` satisfies `w`'s spiritual root requirement (`req`).
#[must_use]
pub fn meets_requirement(w: &WayGraph, root: &RootState, gd: &GameData) -> bool {
    meets_requirement_with_techs(w, root, gd, &[])
}

/// True iff `root` and `tech_kinds` satisfy `w`'s requirement (`req`), including
/// list-form `elements`/`elements_any`/`variants`/`variant`, `min_base_elements`, and `tech_kinds`.
#[must_use]
pub fn meets_requirement_with_techs(
    w: &WayGraph,
    root: &RootState,
    gd: &GameData,
    tech_kinds: &[String],
) -> bool {
    let min_purity = if gd.dao_constants.dao_req_purity_min == 0 && gd.dao_constants.raw.is_empty()
    {
        30.0
    } else {
        f64::from(gd.dao_constants.dao_req_purity_min)
    };
    let holds = |id: &str, need: f64| root.purity(id) >= need.max(min_purity) - 1e-6;
    let count_base = |need: f64| {
        element_cycle(gd)
            .iter()
            .filter(|el| holds(el, need))
            .count() as i64
    };
    let entries = |key: &str| -> Vec<(&str, f64)> {
        match w.req.get(key) {
            Some(DataVal::Map(m)) => m
                .iter()
                .map(|(k, v)| (k.as_str(), v.as_f64().unwrap_or(0.0)))
                .collect(),
            Some(DataVal::List(list)) => list
                .iter()
                .filter_map(|v| v.as_str().map(|s| (s, min_purity)))
                .collect(),
            _ => Vec::new(),
        }
    };
    let owns_variant = |id: &str| root.variants.contains_key(id);
    if !entries("elements")
        .into_iter()
        .all(|(el, need)| holds(el, need))
    {
        return false;
    }
    let any_entries = entries("elements_any");
    if !any_entries.is_empty() && !any_entries.into_iter().any(|(el, need)| holds(el, need)) {
        return false;
    }
    if !["variants", "variant"].iter().all(|key| {
        entries(key)
            .into_iter()
            .all(|(id, need)| owns_variant(id) && holds(id, need))
    }) {
        return false;
    }
    let at_least = w.req.get("elements_at_least");
    let field = |k: &str| at_least.and_then(|v| v.get(k)).and_then(DataVal::as_f64);
    if let Some(count) = field("count")
        && count as i64 > 0
        && count_base(field("purity").unwrap_or(min_purity)) < count as i64
    {
        return false;
    }
    if let Some(min_base) = w
        .req
        .get("min_base_elements")
        .and_then(DataVal::as_f64)
        .map(|v| v as i64)
        && min_base > 0
        && count_base(min_purity) < min_base
    {
        return false;
    }
    if let Some(DataVal::List(wanted)) = w.req.get("tech_kinds")
        && !wanted.is_empty()
    {
        let matched = wanted.iter().any(|v| {
            v.as_str()
                .is_some_and(|want| tech_kinds.iter().any(|tk| tk == want))
        });
        if !matched {
            return false;
        }
    }
    true
}

/// Returns the active glimpse slot key (`"1"`, `"avatar"`, etc.), or `None` if unavailable.
#[must_use]
pub fn glimpse_slot_key(
    catalog: &DaoWayCatalog,
    state: &WayCharState,
    gd: &GameData,
) -> Option<String> {
    let empty_dc = gd.dao_constants.raw.is_empty();
    let realm_min = if empty_dc && gd.dao_constants.dao_glimpse_realm_min == 0 {
        1
    } else {
        gd.dao_constants.dao_glimpse_realm_min
    };
    let per_realm = if empty_dc && gd.dao_constants.dao_glimpses_per_realm == 0 {
        1
    } else {
        gd.dao_constants.dao_glimpses_per_realm
    };
    if state.realm_index < realm_min
        || per_realm == 0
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

/// Parameters for drawing a Way glimpse offer with [`glimpse_offers_with_manuals`].
#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub struct GlimpseDrawParams<'a> {
    /// Deterministic game seed string.
    pub game_seed: &'a str,
    /// Bonus offer slots beyond `dao_offer_size`.
    pub offer_bonus: u32,
    /// Optional focus category weight override for Slot 1.
    pub focus_category: &'a str,
}

/// Draws deterministic glimpse offers: **2 Build Affinity slots + 1 Sect Signature slot** (plus wild-card if `k > 3`),
/// adding `+1` offer when *Innate Understanding* is held. Uses [`GodotPcg32::keyed_str`].
///
/// Slot 2 sees only the spiritual root here; pass the slotted techniques through
/// [`glimpse_offers_with_manuals`] to match v1 for a character that has them.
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
    let manuals = ManualAffinity::default();
    let params = GlimpseDrawParams {
        game_seed,
        offer_bonus,
        focus_category,
    };
    glimpse_offers_with_manuals(catalog, state, signals, &manuals, gd, &params)
}

/// [`glimpse_offers`] with the elements and art tags of the slotted techniques in Slot 2.
#[must_use]
pub fn glimpse_offers_with_manuals(
    catalog: &DaoWayCatalog,
    state: &WayCharState,
    signals: &BuildSignals,
    manuals: &ManualAffinity,
    gd: &GameData,
    params: &GlimpseDrawParams<'_>,
) -> Vec<String> {
    let game_seed = params.game_seed;
    let offer_bonus = params.offer_bonus;
    let focus_category = params.focus_category;
    let pool: Vec<String> = catalog
        .way_ids
        .iter()
        .filter(|wid| {
            !state.ways_unlocked.contains(*wid)
                && catalog.way(wid).is_some_and(|w| {
                    meets_requirement_with_techs(w, &state.root, gd, &manuals.tech_kinds)
                })
        })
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
    let base_sz = if gd.dao_constants.raw.is_empty() && gd.dao_constants.dao_offer_size == 0 {
        3
    } else {
        gd.dao_constants.dao_offer_size.max(1)
    };
    let k = (base_sz + offer_bonus + innate_bonus).min(pool.len() as u32) as usize;
    let slot_k =
        glimpse_slot_key(catalog, state, gd).unwrap_or_else(|| state.realm_index.to_string());
    let fcat = focus_category.trim();

    let dyn_pool = dynamic_slot1_candidates(catalog, &pool, signals, fcat);
    let root_pool = root_affinity_ways(catalog, &pool, &state.root, manuals);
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
    for (ek, &el_wt) in signals.elems.iter() {
        if w.id == *ek || w.req_elems.contains(ek) {
            score += el_wt * 1.6;
        }
    }
    if let Some(&ptw) = pref_tag_ways.get(&w.id) {
        score += ptw;
    }
    if !focus_category.is_empty() && w.category == focus_category {
        score += DEFAULT_FOCUS_CATEGORY_WEIGHT;
    }
    score
}

/// Slot 2 pool: Ways matching the strong spiritual roots or the slotted techniques.
fn root_affinity_ways(
    catalog: &DaoWayCatalog,
    pool: &[String],
    root: &RootState,
    manuals: &ManualAffinity,
) -> Vec<String> {
    let strong_roots: Vec<&String> = root
        .elements
        .keys()
        .filter(|el| root.purity(el) >= 35.0)
        .chain(root.variants.keys().filter(|v| root.purity(v) >= 30.0))
        .collect();
    let preferred: Vec<&str> = manuals
        .tags
        .iter()
        .chain(strong_roots.iter().copied())
        .flat_map(|tag| affinity_tag_ways(tag).iter().copied())
        .collect();
    let has_element = |id: &String| manuals.elements.contains(id) || strong_roots.contains(&id);
    let requires_held = |w: &WayGraph| {
        ["elements", "elements_any", "variants", "variant"]
            .iter()
            .any(|grp| match w.req.get(grp) {
                Some(DataVal::Map(m)) => m.keys().any(has_element),
                Some(DataVal::List(list)) => list.iter().filter_map(DataVal::as_str).any(|s| {
                    manuals.elements.iter().any(|e| e == s)
                        || strong_roots.iter().any(|e| e.as_str() == s)
                }),
                _ => false,
            })
    };
    pool.iter()
        .filter(|wid| {
            preferred.contains(&wid.as_str()) || catalog.way(wid).is_some_and(requires_held)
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
