//! Category-aware NPC & player trait granting (`RC17-4A-04`).
//!
//! Routes every authored trait grant across `events`, `scripted`, and `cast_life`
//! through `traits.json` categories (`gained`, `path`, `health`, `lifestyle`, `coping`,
//! `fate`, `personality`, `upbringing`, `callings`, `talent`), matching oracle
//! `npc_traits.gd:1776-1925` fade rules, 2-slot cap, and opposed-trait eviction.

use serde_json::Value;
use sim_data::records_entities::{
    CopingTraitRecord, GainedTraitRecord, NpcTraitsRecord, TalentTraitRecord,
};
use sim_data::{DataVal, GameData, PersonRecord};

const DEFAULT_FADE_SEASONS: i64 = 40;
const GAINED_SLOT_CAP: usize = 2;
const PATH_SLOT_CAP: usize = 2;
const HEALTH_SLOT_CAP: usize = 2;

/// Grants `trait_id` to `p` using `traits.json` category dispatch (`gd` if populated,
/// falling back to `data_cache::story_data().facts.rules`).
///
/// - Typed permanent categories (`path`, `health`, `lifestyle`, `fate`, `personality`,
///   `upbringing`, `callings`, `talent`) write strictly to their typed `npc_traits` buckets
///   (never expiring inside `npc_traits.gained`).
/// - `"coping"` delegates to [`crate::scripted::mutations::grant_coping_trait`].
/// - `"gained"` (and unknown IDs when `traits.json` is unloaded) defaults to temporary
///   (`expires = abs_season + fade_seasons`, `authored = false`) unless explicitly overridden
///   by `permanent_override == Some(true)` (or negative `ttl_seasons`), enforcing opposed
///   eviction and the 2-slot cap.
pub(crate) fn grant_person_trait_with_gd(
    p: &mut PersonRecord,
    gd: Option<&GameData>,
    trait_id: &str,
    permanent_override: Option<bool>,
    ttl_seasons: Option<i64>,
    abs_season: i64,
) {
    if trait_id.is_empty() {
        return;
    }
    let cached = crate::data_cache::story_data();
    let rules = gd
        .filter(|d| !d.traits.is_empty())
        .unwrap_or(&cached.facts.rules);
    let category = rules
        .traits
        .get_by_key(trait_id)
        .map_or("gained", |d| d.category.as_str());

    match category {
        "path" => grant_path_trait(p, rules, trait_id),
        "health" => grant_health_trait(p, trait_id),
        "lifestyle" => grant_lifestyle_trait(p, trait_id),
        "coping" => grant_coping_trait(p, rules, trait_id, abs_season),
        "fate" => grant_perm_vec_trait(p, |nt| &mut nt.fate, trait_id),
        "personality" => grant_perm_vec_trait(p, |nt| &mut nt.personality, trait_id),
        "upbringing" => {
            let nt = p.npc_traits.get_or_insert_with(Default::default);
            nt.upbringing = Some(trait_id.to_owned());
        }
        "callings" => {
            let nt = p.npc_traits.get_or_insert_with(Default::default);
            nt.calling = Some(trait_id.to_owned());
        }
        "talent" => {
            let nt = p.npc_traits.get_or_insert_with(Default::default);
            if !nt.talent.iter().any(|t| t.id == trait_id) {
                nt.talent.push(TalentTraitRecord {
                    id: trait_id.to_owned(),
                    tier: 1,
                });
            }
            push_flat_trait(p, trait_id);
        }
        _ => grant_gained_trait(
            p,
            rules,
            trait_id,
            permanent_override,
            ttl_seasons,
            abs_season,
        ),
    }
}

/// Legacy 5-arg wrapper delegating to [`grant_person_trait_with_gd`] so callers outside
/// `4A` (`cast_life::convert`, `events::effects_budget`) automatically gain category routing.
pub(crate) fn grant_person_trait(
    p: &mut PersonRecord,
    trait_id: &str,
    permanent: bool,
    ttl_seasons: Option<i64>,
    abs_season: i64,
) {
    grant_person_trait_with_gd(p, None, trait_id, Some(permanent), ttl_seasons, abs_season);
}

fn push_flat_trait(p: &mut PersonRecord, trait_id: &str) {
    let v = Value::String(trait_id.to_owned());
    if !p.traits.contains(&v) {
        p.traits.push(v);
    }
}

fn remove_flat_trait(p: &mut PersonRecord, trait_id: &str) {
    p.traits
        .retain(|v| v.as_str().or_else(|| v.get("id").and_then(Value::as_str)) != Some(trait_id));
}

fn is_opposed_pair(rules: &GameData, a: &str, b: &str) -> bool {
    if a == b || a.is_empty() || b.is_empty() {
        return false;
    }
    if rules
        .traits
        .get_by_key(a)
        .is_some_and(|d| d.opposed.iter().any(|x| x == b))
        || rules
            .traits
            .get_by_key(b)
            .is_some_and(|d| d.opposed.iter().any(|x| x == a))
    {
        return true;
    }
    rules
        .traits_meta
        .opposed_v2
        .iter()
        .any(|pair| pair.iter().any(|x| x == a) && pair.iter().any(|x| x == b))
}

fn gained_grade_rank(rules: &GameData, trait_id: &str) -> u8 {
    let is_notable = rules
        .traits
        .get_by_key(trait_id)
        .and_then(|d| d.fields.get("grade"))
        .and_then(DataVal::as_str)
        == Some("notable");
    u8::from(is_notable)
}

fn grant_perm_vec_trait(
    p: &mut PersonRecord,
    bucket: impl FnOnce(&mut NpcTraitsRecord) -> &mut Vec<String>,
    trait_id: &str,
) {
    let nt = p.npc_traits.get_or_insert_with(Default::default);
    let vec = bucket(nt);
    if !vec.iter().any(|x| x == trait_id) {
        vec.push(trait_id.to_owned());
    }
    push_flat_trait(p, trait_id);
}

fn grant_path_trait(p: &mut PersonRecord, rules: &GameData, trait_id: &str) {
    let nt = p.npc_traits.get_or_insert_with(Default::default);
    if nt.path.iter().any(|x| x == trait_id) {
        push_flat_trait(p, trait_id);
        return;
    }
    if let Some(pos) = nt
        .path
        .iter()
        .position(|x| is_opposed_pair(rules, trait_id, x))
    {
        let old = std::mem::replace(&mut nt.path[pos], trait_id.to_owned());
        remove_flat_trait(p, &old);
        push_flat_trait(p, trait_id);
        return;
    }
    if nt.path.len() < PATH_SLOT_CAP {
        nt.path.push(trait_id.to_owned());
        push_flat_trait(p, trait_id);
    }
}

fn grant_health_trait(p: &mut PersonRecord, trait_id: &str) {
    let nt = p.npc_traits.get_or_insert_with(Default::default);
    if nt.health.iter().any(|x| x == trait_id) {
        push_flat_trait(p, trait_id);
        return;
    }
    if nt.health.len() < HEALTH_SLOT_CAP {
        nt.health.push(trait_id.to_owned());
        push_flat_trait(p, trait_id);
        return;
    }
    if trait_id == "waning_years" {
        let old = nt.health.remove(0);
        nt.health.push(trait_id.to_owned());
        remove_flat_trait(p, &old);
        push_flat_trait(p, trait_id);
    }
}

fn grant_lifestyle_trait(p: &mut PersonRecord, trait_id: &str) {
    let nt = p.npc_traits.get_or_insert_with(Default::default);
    if nt.lifestyle.as_deref() == Some(trait_id) {
        return;
    }
    if let Some(old) = nt.lifestyle.replace(trait_id.to_owned()) {
        remove_flat_trait(p, &old);
    }
}

fn grant_gained_trait(
    p: &mut PersonRecord,
    rules: &GameData,
    trait_id: &str,
    permanent_override: Option<bool>,
    ttl_seasons: Option<i64>,
    abs_season: i64,
) {
    let fade_seasons = rules
        .traits_meta
        .config
        .get("fade_seasons")
        .and_then(DataVal::as_i64)
        .filter(|&v| v > 0)
        .unwrap_or(DEFAULT_FADE_SEASONS);
    let is_perm = if ttl_seasons.is_some_and(|t| t >= 0) {
        false
    } else {
        permanent_override == Some(true) || ttl_seasons.is_some_and(|t| t < 0)
    };
    let expires = if is_perm {
        -1
    } else {
        abs_season + ttl_seasons.filter(|&t| t >= 0).unwrap_or(fade_seasons)
    };
    let nt = p.npc_traits.get_or_insert_with(Default::default);

    // 1. Refresh existing identical gained trait.
    if let Some(existing) = nt.gained.iter_mut().find(|g| g.id == trait_id) {
        if is_perm {
            existing.expires = -1;
            existing.authored = true;
            push_flat_trait(p, trait_id);
        } else if existing.expires >= 0 && !existing.authored && expires > existing.expires {
            existing.expires = expires;
        }
        return;
    }

    let new_rank = gained_grade_rank(rules, trait_id);

    // 2. Evict opposed gained trait when permitted by permanence and grade rank.
    if let Some(pos) = nt
        .gained
        .iter()
        .position(|g| is_opposed_pair(rules, trait_id, &g.id))
    {
        let existing = &nt.gained[pos];
        let existing_perm = existing.expires < 0 || existing.authored;
        if existing_perm && !is_perm {
            return;
        }
        if !is_perm && new_rank < gained_grade_rank(rules, &existing.id) {
            return;
        }
        let old_id = existing.id.clone();
        nt.gained[pos] = GainedTraitRecord {
            id: trait_id.to_owned(),
            expires,
            target: String::new(),
            authored: is_perm,
        };
        remove_flat_trait(p, &old_id);
        if is_perm {
            push_flat_trait(p, trait_id);
        }
        return;
    }

    // 3. Free slot available within the 2-slot cap.
    if nt.gained.len() < GAINED_SLOT_CAP {
        nt.gained.push(GainedTraitRecord {
            id: trait_id.to_owned(),
            expires,
            target: String::new(),
            authored: is_perm,
        });
        if is_perm {
            push_flat_trait(p, trait_id);
        }
        return;
    }

    // 4. Cap full: evict oldest non-authored/non-permanent slot of `<= new_rank`.
    let is_grieving = trait_id == "grieving";
    let mut oldest_idx: Option<usize> = None;
    for (idx, slot) in nt.gained.iter().enumerate() {
        let slot_perm = slot.expires < 0 || slot.authored;
        if slot_perm {
            continue;
        }
        if is_grieving && slot.id != "grieving" && slot.expires > abs_season {
            continue;
        }
        if !is_perm && gained_grade_rank(rules, &slot.id) > new_rank {
            continue;
        }
        if oldest_idx.is_none_or(|best| slot.expires < nt.gained[best].expires) {
            oldest_idx = Some(idx);
        }
    }
    if let Some(evict_idx) = oldest_idx {
        let old_id = nt.gained[evict_idx].id.clone();
        nt.gained[evict_idx] = GainedTraitRecord {
            id: trait_id.to_owned(),
            expires,
            target: String::new(),
            authored: is_perm,
        };
        remove_flat_trait(p, &old_id);
        if is_perm {
            push_flat_trait(p, trait_id);
        }
    } else if is_grieving
        && nt.coping.is_none()
        && rules.traits.get_by_key("buried_in_seclusion").is_some()
    {
        grant_coping_trait(p, rules, "buried_in_seclusion", abs_season);
    }
}

/// Applies coping trait duration, refresh-to-harden threshold, and hardened-refusal rules
/// matching v1 `npc_traits.gd:1895-1925` (`RC4A-P2-13` / `IC-W14-M2-06`).
pub(crate) fn grant_coping_trait(
    p: &mut PersonRecord,
    gd: &GameData,
    coping_id: &str,
    abs_season: i64,
) {
    if coping_id.is_empty() {
        return;
    }
    if !gd.traits.is_empty() {
        let valid = gd
            .traits
            .get_by_key(coping_id)
            .is_some_and(|t| t.category == "coping");
        if !valid {
            return;
        }
    }
    let roll_v2 = gd.traits_meta.config.get("roll_v2");
    let fade_c = roll_v2
        .and_then(|r| r.get("coping_fade_seasons"))
        .and_then(DataVal::as_i64)
        .filter(|&v| v > 0)
        .unwrap_or(20);
    let harden_n = roll_v2
        .and_then(|r| r.get("coping_harden_refreshes"))
        .and_then(DataVal::as_i64)
        .filter(|&v| v > 0)
        .unwrap_or(3);
    let nt = p.npc_traits.get_or_insert_with(Default::default);
    match nt.coping.as_mut() {
        None => {
            nt.coping = Some(CopingTraitRecord {
                id: coping_id.to_owned(),
                expires: abs_season + fade_c,
                refreshes: 0,
                hardened: false,
            });
        }
        Some(cur) if cur.id == coping_id => {
            if !cur.hardened {
                cur.refreshes += 1;
                if cur.refreshes >= harden_n {
                    cur.hardened = true;
                    cur.expires = -1;
                } else {
                    cur.expires = abs_season + fade_c;
                }
            }
        }
        Some(cur) => {
            if !cur.hardened {
                *cur = CopingTraitRecord {
                    id: coping_id.to_owned(),
                    expires: abs_season + fade_c,
                    refreshes: 0,
                    hardened: false,
                };
            }
        }
    }
}
