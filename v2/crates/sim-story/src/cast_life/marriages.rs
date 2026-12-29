//! Procedural annual marriages (`S8_marriages`) and canonical `can_pair_marry` exports.
//!
//! Strictly skips Year `1200` Season `0` worldgen ticks (`world_ticker.gd:1549`) so
//! initial worldgen marriages are never duplicated.

use serde_json::Value;
use sim_core::{EventId, GodotPcg32, PersonId};
use sim_data::{DataVal, EventRecord};
use sim_state::WorldDb;
use sim_world::tick_ctx::{ActorClaims, NewsEntry, TickCtx};

pub(crate) use crate::cast_life::marriages_rules::{are_sects_at_war, children_of, master_id_str};
pub use crate::cast_life::marriages_rules::{
    can_pair_marry, can_pair_marry_ex, has_living_dao_lu_tie, has_living_spouse_id,
    has_pending_dao_lu_or_ket_nghia, is_celibate_blocked, is_high_rank_or_celibate_blocked,
    master_id_of,
};
use crate::data_cache::enqueue_story_tie_op;
use crate::story_facts_cast::CANON_OLD_CAST;

const PROC_MARRIAGE_TARGET_SHARE: f64 = 0.30;
const PROC_MARRIAGE_MAX_PER_YEAR: usize = 6;
const STORY_DL_PROTECTED_KEYS: &[&str] = &[
    "to_cam_loan",
    "ve_tinh_han",
    "tan_tuyet_cam",
    "hua_thanh_dao",
    "tieu_lac_anh",
    "tham_tich_vu",
    "bach_ngung_lo",
    "tham_chieu_anh",
    "do_thanh_tieu",
    "trieu_xich_ha",
    "vuong_kim_tri",
    "ninh_da_dang",
    "to_ngan_tuyet",
    "chu_hoa_linh",
    "diep_hoang_ha",
    "nguyet_thanh_tra",
];

/// First calendar year eligible for procedural Spring marriages (`> 1200`).
pub const MARRIAGE_FIRST_YEAR: i32 = 1201;

/// Result summary for `S8_marriages`.
#[derive(Debug, Default, Clone, PartialEq, Eq)]
pub struct S8MarriagesResult {
    /// True when skipped because of `season != 0` or `year <= 1200` worldgen guard.
    pub skipped_worldgen_guard: bool,
    /// Newly paired `(a, b)` spouse tuples.
    pub pairs: Vec<(PersonId, PersonId)>,
    /// Logged marriage event IDs.
    pub event_ids: Vec<EventId>,
}

fn collect_active_actor_claims(db: &WorldDb, abs_season: i64) -> sim_core::OrdMap<PersonId, ()> {
    let mut out = sim_core::OrdMap::new();
    let Some(claims) = db
        .world
        .w_npc_arcs
        .as_ref()
        .and_then(|m| m.get("actor_claims"))
        .and_then(Value::as_object)
    else {
        return out;
    };
    for (k, entry) in claims {
        if crate::events::claims::is_persisted_claim_active(entry, abs_season)
            && let Ok(pid) = k.parse::<PersonId>()
        {
            out.insert(pid, ());
        }
    }
    out
}

fn normalized_surname(name: &str) -> String {
    name.split_whitespace()
        .next()
        .unwrap_or("")
        .trim()
        .to_lowercase()
}

fn normalized_clan(clan_id: Option<&str>) -> String {
    clan_id.unwrap_or("").trim().to_ascii_lowercase()
}

fn share_same_parent(a: &sim_data::PersonRecord, b: &sim_data::PersonRecord) -> bool {
    let a_pars = [a.parent_id.as_deref(), a.co_parent_id.as_deref()];
    let b_pars = [b.parent_id.as_deref(), b.co_parent_id.as_deref()];
    a_pars
        .iter()
        .flatten()
        .any(|ap| !ap.is_empty() && b_pars.iter().flatten().any(|bp| !bp.is_empty() && ap == bp))
}

fn is_female(p: &sim_data::PersonRecord) -> bool {
    let g = p.gender.as_deref().unwrap_or("").trim();
    g.eq_ignore_ascii_case("female") || g.eq_ignore_ascii_case("f")
}

fn is_male(p: &sim_data::PersonRecord) -> bool {
    let g = p.gender.as_deref().unwrap_or("").trim();
    g.eq_ignore_ascii_case("male") || g.eq_ignore_ascii_case("m")
}

/// Runs `S8_marriages`, strictly skipping `year <= 1200` or non-Spring (`season != 0`) ticks.
/// Draws strictly from keyed `GodotPcg32::keyed(ctx.seed, "proc_marriage:{year}:{season}")`
/// (zero draws from caller `session.rng`).
pub fn tick_s8_marriages(
    db: &mut WorldDb,
    rng: &mut GodotPcg32,
    ctx: &mut TickCtx,
) -> S8MarriagesResult {
    tick_s8_marriages_with_claims(db, rng, None, ctx)
}

/// Variant of [`tick_s8_marriages`] honoring both persisted `w_npc_arcs["actor_claims"]` and
/// live in-memory [`ActorClaims`] (`RC15-4A-P1-09` / `IC-W15-M2-06`).
pub fn tick_s8_marriages_with_claims(
    db: &mut WorldDb,
    _rng: &mut GodotPcg32,
    claims: Option<&ActorClaims>,
    ctx: &mut TickCtx,
) -> S8MarriagesResult {
    let mut res = S8MarriagesResult::default();
    if ctx.season != 0 || ctx.year < MARRIAGE_FIRST_YEAR {
        res.skipped_worldgen_guard = true;
        return res;
    }

    let cached = crate::data_cache::story_data();
    let marriage_cfg = cached.facts.rules.world_generation.sections.get("marriage");
    let target_share = marriage_cfg
        .and_then(|m| m.get("proc_target_married_share"))
        .and_then(DataVal::as_f64)
        .filter(|v| *v > 0.0 && *v <= 1.0)
        .unwrap_or(PROC_MARRIAGE_TARGET_SHARE);
    let max_per_year = marriage_cfg
        .and_then(|m| m.get("proc_max_couples_per_year"))
        .and_then(DataVal::as_i64)
        .filter(|&v| v > 0)
        .map_or(PROC_MARRIAGE_MAX_PER_YEAR, |v| v as usize);
    let min_age = marriage_cfg
        .and_then(|m| m.get("proc_min_age"))
        .and_then(DataVal::as_f64)
        .filter(|v| *v >= 18.0)
        .unwrap_or(18.0);
    let max_realm_gap = marriage_cfg
        .and_then(|m| m.get("proc_max_realm_gap"))
        .and_then(DataVal::as_i64)
        .filter(|&v| v >= 0)
        .unwrap_or(1);
    let cfg_max_age_gap = marriage_cfg
        .and_then(|m| m.get("proc_max_age_gap"))
        .and_then(DataVal::as_f64)
        .filter(|v| *v > 0.0);

    let mut court_protected = sim_core::OrdMap::<String, ()>::new();
    for arc in &cached.courtship_arcs {
        court_protected.insert(arc.actor_a.clone(), ());
        court_protected.insert(arc.actor_b.clone(), ());
    }
    let active_claims = collect_active_actor_claims(db, ctx.abs_season);
    let mut adult_pool_total = 0usize;
    let mut adult_married_total = 0usize;
    let mut singles: Vec<PersonId> = Vec::new();
    let mut stale_widows: Vec<PersonId> = Vec::new();
    for &pid in db.living() {
        let Some(p) = db.people.get(pid) else {
            continue;
        };
        if !p.alive || p.is_beast || p.is_player || p.age < min_age {
            continue;
        }
        adult_pool_total += 1;
        let has_dl = has_living_spouse_id(db, p) || has_living_dao_lu_tie(db, pid);
        if has_dl {
            adult_married_total += 1;
            continue;
        }
        let mut ms = p
            .marital_status
            .as_deref()
            .unwrap_or("single")
            .trim()
            .to_ascii_lowercase();
        // Recover stale `"married"` status or dead `spouse_id` with no living spouse (`RC4A-P1-10`, `RC-004`).
        if ms == "married" || p.spouse_id.as_deref().is_some_and(|s| !s.is_empty()) {
            stale_widows.push(pid);
            if ms == "married" {
                ms = "widowed_open".to_owned();
            }
        }
        // Skip unknown/empty gender instead of treating as male (`RC4A-P1-10`).
        if !is_male(p) && !is_female(p) {
            continue;
        }
        let ck = p.cast_key.as_deref().unwrap_or("");
        if !ck.is_empty()
            && (STORY_DL_PROTECTED_KEYS.contains(&ck)
                || court_protected.contains_key(ck)
                || CANON_OLD_CAST.contains(&ck))
        {
            continue;
        }
        if !matches!(
            ms.as_str(),
            "married" | "vowed_widow" | "vowed" | "solitary"
        ) && !crate::story_facts::is_elderly_visage(&cached.facts, p)
            && !is_high_rank_or_celibate_blocked(db, p)
            && !active_claims.contains_key(&pid)
            && !claims.is_some_and(|c| c.is_claimed_at(pid, None, ctx.abs_season))
            && !crate::story_facts::is_in_mourning(p, ctx.abs_season)
        {
            singles.push(pid);
        }
    }
    for pid in stale_widows {
        if let Some(p) = db.people.get_mut(pid) {
            p.spouse_id = None;
            if p.marital_status
                .as_deref()
                .is_some_and(|s| s.trim().eq_ignore_ascii_case("married"))
            {
                p.marital_status = Some("widowed_open".to_owned());
            }
        }
    }
    singles.sort_by(|a, b| a.cmp_numeric(*b));
    if singles.len() < 2 {
        return res;
    }
    let cur_share = adult_married_total as f64 / (adult_pool_total.max(1) as f64);
    let cap_pairs = if cur_share < target_share {
        let deficit = ((target_share - cur_share) * adult_pool_total as f64 * 0.5)
            .ceil()
            .max(1.0) as usize;
        max_per_year.min(deficit)
    } else if adult_pool_total >= 40 {
        2.min(max_per_year)
    } else {
        1.min(max_per_year)
    };

    let mut lrng = GodotPcg32::keyed(
        ctx.seed,
        &format!("proc_marriage:{}:{}", ctx.year, ctx.season),
    );
    let mut used = sim_core::OrdMap::<PersonId, ()>::new();
    let max_tries = singles.len().min(cap_pairs * 8);
    for _ in 0..max_tries {
        if res.pairs.len() >= cap_pairs {
            break;
        }
        let i = lrng.rand_bounded(singles.len() as u32) as usize;
        let a = singles[i];
        if used.contains_key(&a) {
            continue;
        }
        let Some(pa_snap) = db.people.get(a) else {
            continue;
        };
        let a_fem = is_female(pa_snap);
        let a_loc = pa_snap.location_id.as_deref().filter(|s| !s.is_empty());
        let a_sect = pa_snap.sect_id.as_deref().filter(|s| !s.is_empty());
        let a_sect_s = a_sect.unwrap_or("");
        let a_realm = pa_snap.realm_index;
        let a_age = pa_snap.age;
        let a_clan = normalized_clan(pa_snap.clan_id.as_deref());
        let a_sur = normalized_surname(&pa_snap.name);
        let a_reg = a_loc
            .and_then(crate::data_cache::parse_place_id_any)
            .and_then(|pl| db.places.get(pl))
            .and_then(|pl| pl.region_id.as_deref())
            .filter(|s| !s.is_empty());

        // Prefer opposite-sex partner in the same place, sect, or region within age/realm band
        // and never pair warring-sect enemies, same-clan/surname, or shared-parent siblings (`RC16-4A-P2-02`).
        let mut bucket: Vec<PersonId> = singles
            .iter()
            .copied()
            .filter(|&b| {
                if b == a || used.contains_key(&b) {
                    return false;
                }
                let Some(pb) = db.people.get(b) else {
                    return false;
                };
                if is_female(pb) == a_fem {
                    return false;
                }
                if (!a_clan.is_empty() && a_clan == normalized_clan(pb.clan_id.as_deref()))
                    || (!a_sur.is_empty() && a_sur == normalized_surname(&pb.name))
                    || share_same_parent(pa_snap, pb)
                {
                    return false;
                }
                if (a_realm - pb.realm_index).abs() > max_realm_gap {
                    return false;
                }
                let base_gap = cfg_max_age_gap.unwrap_or(45.0);
                let min_rl = a_realm.min(pb.realm_index);
                let eff_max_age_gap = if min_rl <= 1 || a_age.min(pb.age) < 60.0 {
                    base_gap
                } else {
                    base_gap * (min_rl as f64)
                };
                if (a_age - pb.age).abs() > eff_max_age_gap {
                    return false;
                }
                let b_sect_s = pb.sect_id.as_deref().unwrap_or("");
                if are_sects_at_war(db, a_sect_s, b_sect_s) {
                    return false;
                }
                let b_loc = pb.location_id.as_deref().filter(|s| !s.is_empty());
                let b_sect = pb.sect_id.as_deref().filter(|s| !s.is_empty());
                let same_loc = a_loc.is_some() && b_loc == a_loc;
                let same_sect = a_sect.is_some() && b_sect == a_sect;
                if same_loc || same_sect {
                    return true;
                }
                let b_reg = b_loc
                    .and_then(crate::data_cache::parse_place_id_any)
                    .and_then(|pl| db.places.get(pl))
                    .and_then(|pl| pl.region_id.as_deref())
                    .filter(|s| !s.is_empty());
                a_reg.is_some() && b_reg == a_reg
            })
            .collect();
        if bucket.is_empty() {
            continue;
        }
        let j = lrng.rand_bounded(bucket.len() as u32) as usize;
        let b = bucket.remove(j);
        if !can_pair_marry(db, a, b, ctx.player_id) {
            continue;
        }
        let (Some(pa), Some(pb)) = (db.people.get(a), db.people.get(b)) else {
            continue;
        };
        let (a_name, b_name) = (pa.name.clone(), pb.name.clone());
        let a_str = a.to_string();
        let b_str = b.to_string();
        // Sync spouse fields and delegate `"dao_lu_bond"` memory creation solely to `S8b` `ties_pin.rs`.
        crate::story_facts::set_synchronous_dao_lu(db, a, b);
        enqueue_story_tie_op(db, "pinned", a, b, 0, ctx.abs_season, "marriage");
        used.insert(a, ());
        used.insert(b, ());
        res.pairs.push((a, b));

        let raw_eid = db.alloc_id("events");
        if let Some(eid) = EventId::from_u32(raw_eid) {
            let (text_vi, text) = sim_rules::text::ProseComposer::compose_marriage(
                &format!("{a_str}:{b_str}"),
                &a_name,
                &b_name,
                ctx.year,
            );
            let mut text_params = sim_core::OrdMap::new();
            text_params.insert("vi".to_owned(), Value::String(text_vi));
            text_params.insert("en".to_owned(), Value::String(text.clone()));
            db.upsert_event(
                eid,
                EventRecord {
                    id: eid.to_string(),
                    year: i64::from(ctx.year),
                    season: i64::from(ctx.season),
                    event_type: Some("marriage".to_owned()),
                    text: text.clone(),
                    text_params: Some(text_params),
                    news: Some(true),
                    people: vec![Value::String(a_str.clone()), Value::String(b_str.clone())],
                    ..EventRecord::default()
                },
            );
            res.event_ids.push(eid);
            ctx.news.push(NewsEntry {
                category: "marriage".to_owned(),
                text_markup: text,
                entity_ids: vec![a_str, b_str],
            });
        }
    }

    res
}
