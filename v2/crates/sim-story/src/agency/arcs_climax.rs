//! Stage-4 emergent arc resolution and close-bond protection extracted from `agency::arcs`
//! (`RC04-P1-36`, `RC04-P2-16`).

use serde_json::Value;
use sim_core::{OrdMap, PersonId};
use sim_data::DataVal;
use sim_rules::interaction_rules::{shares_kin_relation, shares_su_do_relation};
use sim_state::WorldDb;

use super::{ArcDuelOutcome, ArcDuelRequest, is_protected_sworn_sibling_pair, resolve_arc_duel};
use crate::data_cache::enqueue_story_tie_op;

/// Returns `true` when `(pid_a, pid_b)` share a protected close bond: sworn siblings (`ket_nghia`
/// without feud), `dao_lu`/spouse, `kin`, or `su_do` (`RC04-P1-36`).
#[must_use]
pub fn is_protected_close_bond_pair(db: &WorldDb, pid_a: PersonId, pid_b: PersonId) -> bool {
    if pid_a == pid_b {
        return false;
    }
    if is_protected_sworn_sibling_pair(db, pid_a, pid_b) {
        return true;
    }
    let (Some(a), Some(b)) = (db.people.get(pid_a), db.people.get(pid_b)) else {
        return false;
    };
    if a.spouse_id.as_deref() == Some(b.id.as_str())
        || b.spouse_id.as_deref() == Some(a.id.as_str())
    {
        return true;
    }
    let tie = db
        .tie_by_pair(pid_a, pid_b)
        .and_then(|tid| db.ties.get(tid));
    let pin_has = |k: &str| {
        tie.and_then(|t| t.pin.as_ref())
            .and_then(Value::as_object)
            .is_some_and(|p| {
                p.get(k)
                    .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
            })
    };
    if pin_has("dao_lu") || pin_has("kin") || pin_has("su_do") {
        return true;
    }
    if shares_kin_relation(&a.id, a, &b.id, b, false, &[], &[]) {
        return true;
    }
    let a_m = crate::cast_life::marriages::master_id_str(db, pid_a);
    let b_m = crate::cast_life::marriages::master_id_str(db, pid_b);
    shares_su_do_relation(&a.id, a, &b.id, b, false, a_m, b_m)
}

/// Resolved stage-4 climax specification for an emergent arc family + variant (`RC6-04-P1-40`).
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Stage4Spec {
    pub has_duel: bool,
    pub is_nonlethal_spar: bool,
    pub lethal_cause: String,
    pub tie_effect: String,
}

/// Resolved beat specification for any emergent arc stage `1..=4` (`RC4B-P2-25`).
#[derive(Debug, Clone, PartialEq)]
pub(super) struct StageBeatSpec {
    pub has_duel: bool,
    pub is_nonlethal_spar: bool,
    pub lethal_cause: String,
    pub tie_effect: String,
    pub cooldown_seasons: i64,
    pub ripple_family: String,
    pub ripple_chance: f64,
}

/// Resolves stage `1..=4` beat parameters from `npc_emergent_arcs.json` (`RC4B-P2-25`).
#[must_use]
pub(super) fn stage_beat_spec(family: &str, variant_id: &str, stage_1based: u32) -> StageBeatSpec {
    let idx = stage_1based.saturating_sub(1).min(3) as usize;
    if let Some(cached) = crate::data_cache::get_cached_story_data()
        && let Some(fam) = cached.npc_emergent_arcs.families.get_by_key(family)
    {
        let chosen = if !variant_id.is_empty() {
            fam.variants.iter().find(|v| v.id == variant_id)
        } else {
            None
        }
        .or_else(|| fam.variants.first());
        if let Some(st) = chosen.and_then(|v| v.stages.get(idx)) {
            let has_duel = st
                .get("has_duel")
                .and_then(DataVal::as_bool)
                .unwrap_or(stage_1based >= 4 && family != "forbidden_bond");
            let is_nonlethal_spar = st
                .get("is_nonlethal_spar")
                .and_then(DataVal::as_bool)
                .unwrap_or(false);
            let lethal_cause = st
                .get("lethal_cause")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or(if has_duel {
                    fam.default_lethal_cause.as_str()
                } else {
                    ""
                })
                .to_owned();
            let tie_effect = st
                .get("tie_effect")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
            let cooldown_seasons = st
                .get("cooldown_seasons")
                .and_then(DataVal::as_i64)
                .unwrap_or(2)
                .max(1);
            let ripple_family = st
                .get("ripple_family")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
            let ripple_chance = st
                .get("ripple_chance")
                .and_then(DataVal::as_f64)
                .unwrap_or(0.0)
                .clamp(0.0, 1.0);
            return StageBeatSpec {
                has_duel,
                is_nonlethal_spar,
                lethal_cause,
                tie_effect,
                cooldown_seasons,
                ripple_family,
                ripple_chance,
            };
        }
    }
    if stage_1based >= 4 {
        let s4 = stage4_spec_for_family(family, variant_id);
        let (rf, rc) = match family {
            "blood_vendetta" => ("blood_vendetta", 0.25),
            "relic_scramble" => ("blood_vendetta", 0.15),
            _ => ("", 0.0),
        };
        return StageBeatSpec {
            has_duel: s4.has_duel,
            is_nonlethal_spar: s4.is_nonlethal_spar,
            lethal_cause: s4.lethal_cause,
            tie_effect: s4.tie_effect,
            cooldown_seasons: 2,
            ripple_family: rf.to_owned(),
            ripple_chance: rc,
        };
    }
    match (family, stage_1based) {
        ("blood_vendetta", 1) => StageBeatSpec {
            has_duel: false,
            is_nonlethal_spar: false,
            lethal_cause: String::new(),
            tie_effect: "enmity".to_owned(),
            cooldown_seasons: 2,
            ripple_family: String::new(),
            ripple_chance: 0.0,
        },
        ("blood_vendetta", 2) => StageBeatSpec {
            has_duel: false,
            is_nonlethal_spar: false,
            lethal_cause: String::new(),
            tie_effect: "feud".to_owned(),
            cooldown_seasons: 2,
            ripple_family: String::new(),
            ripple_chance: 0.0,
        },
        ("blood_vendetta", 3) => StageBeatSpec {
            has_duel: true,
            is_nonlethal_spar: false,
            lethal_cause: "duel".to_owned(),
            tie_effect: "feud".to_owned(),
            cooldown_seasons: 2,
            ripple_family: String::new(),
            ripple_chance: 0.0,
        },
        ("prodigy_rivalry", 2) => StageBeatSpec {
            has_duel: false,
            is_nonlethal_spar: false,
            lethal_cause: String::new(),
            tie_effect: "rival".to_owned(),
            cooldown_seasons: 2,
            ripple_family: String::new(),
            ripple_chance: 0.0,
        },
        ("prodigy_rivalry", 3) => StageBeatSpec {
            has_duel: true,
            is_nonlethal_spar: true,
            lethal_cause: String::new(),
            tie_effect: "rival".to_owned(),
            cooldown_seasons: 2,
            ripple_family: String::new(),
            ripple_chance: 0.0,
        },
        ("forbidden_bond", 1 | 2) => StageBeatSpec {
            has_duel: false,
            is_nonlethal_spar: false,
            lethal_cause: String::new(),
            tie_effect: "friend".to_owned(),
            cooldown_seasons: 2,
            ripple_family: String::new(),
            ripple_chance: 0.0,
        },
        ("mentor_betrayal", 2) => StageBeatSpec {
            has_duel: false,
            is_nonlethal_spar: false,
            lethal_cause: String::new(),
            tie_effect: "enmity".to_owned(),
            cooldown_seasons: 2,
            ripple_family: String::new(),
            ripple_chance: 0.0,
        },
        ("mentor_betrayal" | "relic_scramble" | "sect_schism", 3) => StageBeatSpec {
            has_duel: true,
            is_nonlethal_spar: false,
            lethal_cause: "duel".to_owned(),
            tie_effect: "enmity".to_owned(),
            cooldown_seasons: 2,
            ripple_family: String::new(),
            ripple_chance: 0.0,
        },
        _ => StageBeatSpec {
            has_duel: false,
            is_nonlethal_spar: false,
            lethal_cause: String::new(),
            tie_effect: String::new(),
            cooldown_seasons: 2,
            ripple_family: String::new(),
            ripple_chance: 0.0,
        },
    }
}

/// Picks a deterministic authored variant ID for `family` from `npc_emergent_arcs.json`
/// (`RC6-04-P1-40`).
#[must_use]
pub(super) fn pick_variant_id_for_family(family: &str, seed: u64, arc_id: &str) -> String {
    if let Some(cached) = crate::data_cache::get_cached_story_data()
        && let Some(fam) = cached.npc_emergent_arcs.families.get_by_key(family)
        && !fam.variants.is_empty()
    {
        let mut lrng = sim_core::GodotPcg32::keyed(seed, &format!("arc_var:{arc_id}:{family}"));
        let idx = lrng.rand_bounded(fam.variants.len() as u32) as usize;
        return fam.variants[idx].id.clone();
    }
    format!("{family}_v1")
}

/// Resolves stage-4 climax parameters for `(family, variant_id)` using the matching variant in
/// `npc_emergent_arcs.json` (falling back to `variants.first()` only when `variant_id` is empty
/// or unknown, `RC6-04-P1-40`).
#[must_use]
pub fn stage4_spec_for_family(family: &str, variant_id: &str) -> Stage4Spec {
    if let Some(cached) = crate::data_cache::get_cached_story_data()
        && let Some(fam) = cached.npc_emergent_arcs.families.get_by_key(family)
    {
        let chosen = if !variant_id.is_empty() {
            fam.variants.iter().find(|v| v.id == variant_id)
        } else {
            None
        }
        .or_else(|| fam.variants.first());
        if let Some(st4) = chosen.and_then(|v| v.stages.get(3)) {
            let has_duel = st4
                .get("has_duel")
                .and_then(DataVal::as_bool)
                .unwrap_or(family != "forbidden_bond");
            let is_nonlethal_spar = st4
                .get("is_nonlethal_spar")
                .and_then(DataVal::as_bool)
                .unwrap_or(false);
            let lethal_cause = st4
                .get("lethal_cause")
                .and_then(DataVal::as_str)
                .filter(|s| !s.is_empty())
                .unwrap_or(fam.default_lethal_cause.as_str())
                .to_owned();
            let tie_effect = st4
                .get("tie_effect")
                .and_then(DataVal::as_str)
                .unwrap_or("")
                .to_owned();
            return Stage4Spec {
                has_duel,
                is_nonlethal_spar,
                lethal_cause,
                tie_effect,
            };
        }
    }
    match (family, variant_id) {
        ("forbidden_bond", _) => Stage4Spec {
            has_duel: false,
            is_nonlethal_spar: false,
            lethal_cause: String::new(),
            tie_effect: "dao_lu".to_owned(),
        },
        ("blood_vendetta", "blood_vendetta_v2" | "blood_vendetta_v4") => Stage4Spec {
            has_duel: true,
            is_nonlethal_spar: false,
            lethal_cause: "extreme_execution".to_owned(),
            tie_effect: "feud".to_owned(),
        },
        ("blood_vendetta", _) => Stage4Spec {
            has_duel: true,
            is_nonlethal_spar: false,
            lethal_cause: "vendetta_ambush".to_owned(),
            tie_effect: "feud".to_owned(),
        },
        ("prodigy_rivalry", "prodigy_rivalry_v2" | "prodigy_rivalry_v3") => Stage4Spec {
            has_duel: true,
            is_nonlethal_spar: false,
            lethal_cause: "duel".to_owned(),
            tie_effect: "rival".to_owned(),
        },
        ("prodigy_rivalry", _) => Stage4Spec {
            has_duel: true,
            is_nonlethal_spar: true,
            lethal_cause: String::new(),
            tie_effect: "rival".to_owned(),
        },
        _ => Stage4Spec {
            has_duel: true,
            is_nonlethal_spar: false,
            lethal_cause: "duel".to_owned(),
            tie_effect: String::new(),
        },
    }
}

pub(super) struct ClimaxInput<'a> {
    pub pa: PersonId,
    pub pb: PersonId,
    pub family: &'a str,
    pub arc_id: &'a str,
    pub year: i32,
    pub season: u32,
    pub abs_season: i64,
    pub seed: u64,
    pub upset_threshold: f64,
    pub base_fatal_default: f64,
    pub base_fatal_by_kind: &'a OrdMap<String, f64>,
    pub realm_escape: [f64; 5],
    pub early_buf_max: f64,
    pub early_buf_end_year: i32,
    pub early_buf_span_years: f64,
}

/// Applies Stage-1 entry beat side effects (`tie_effect` and optional `ripple_family`)
/// when a new emergent arc is seeded (`RC16-4B-P2-02`, oracle `npc_arc_engine.gd:2607-2636`).
pub(super) fn apply_stage1_seed_beat(
    db: &mut WorldDb,
    pa: PersonId,
    pb: PersonId,
    family: &str,
    arc_id: &str,
    spec: &StageBeatSpec,
    ctx: &sim_world::tick_ctx::TickCtx,
) {
    let both_alive =
        db.people.get(pa).is_some_and(|p| p.alive) && db.people.get(pb).is_some_and(|p| p.alive);
    if both_alive && !spec.tie_effect.is_empty() {
        apply_stage_tie_effect(db, pa, pb, family, &spec.tie_effect, ctx.abs_season);
    }
    if !spec.ripple_family.is_empty() && spec.ripple_chance > 0.0 {
        let mut rrng = sim_core::GodotPcg32::keyed(
            ctx.seed,
            &format!("arc_ripple:{arc_id}:{}:1", ctx.abs_season),
        );
        if f64::from(rrng.randf()) < spec.ripple_chance
            && let Some(p) = db.people.get_mut(pa)
            && p.alive
            && !p.is_player
            && !p.extras.contains_key("forced_arc_family")
        {
            p.extras.insert(
                "forced_arc_family".to_owned(),
                Value::String(spec.ripple_family.clone()),
            );
        }
    }
}

/// Resolves any emergent arc stage beat (`stage 1..=4`): optional duel (including stage-3 duels),
/// intermediate/climax `tie_effect`, vendetta on kill, and causal ripple queuing (`RC4B-P2-25`).
pub(super) fn resolve_stage_beat(
    db: &mut WorldDb,
    input: &ClimaxInput<'_>,
    spec: &StageBeatSpec,
    stage_num: u32,
) -> Option<ArcDuelOutcome> {
    let outcome = if spec.has_duel {
        let realm_a = db.people.get(input.pa).map_or(0, |p| p.realm_index);
        let realm_b = db.people.get(input.pb).map_or(0, |p| p.realm_index);
        let diff = (realm_a - realm_b) as f64;
        let chance_a = sim_core::gmath::clamp_f64(0.5 + 0.15 * diff, 0.10, 0.90);
        let duel_arc_key = if stage_num >= 4 {
            input.arc_id.to_owned()
        } else {
            format!("{}:s{stage_num}", input.arc_id)
        };
        let mut preview_rng = sim_core::GodotPcg32::keyed(
            input.seed,
            &format!("arc_duel:{}:{}:{}", duel_arc_key, input.year, input.season),
        );
        let loser_pid = if f64::from(preview_rng.randf()) < chance_a {
            input.pb
        } else {
            input.pa
        };
        let eff_fatal = if spec.is_nonlethal_spar {
            0.0
        } else {
            compute_loser_fatal_prob(db, loser_pid, &spec.lethal_cause, input)
        };
        Some(resolve_arc_duel(
            db,
            &ArcDuelRequest {
                lead_a: input.pa,
                lead_b: input.pb,
                is_nonlethal_spar: spec.is_nonlethal_spar,
                base_fatal_prob: eff_fatal,
                year: input.year,
                season: input.season,
                abs_season: input.abs_season,
                seed: input.seed,
                arc_id: duel_arc_key,
                upset_threshold: input.upset_threshold,
            },
        ))
    } else {
        None
    };

    if let Some(ref duel) = outcome
        && duel.lethal
    {
        spawn_vendetta_for_slain(db, duel.winner, duel.loser, input.abs_season);
    }

    let both_alive = db.people.get(input.pa).is_some_and(|p| p.alive)
        && db.people.get(input.pb).is_some_and(|p| p.alive);
    if both_alive && !spec.tie_effect.is_empty() {
        apply_stage_tie_effect(
            db,
            input.pa,
            input.pb,
            input.family,
            &spec.tie_effect,
            input.abs_season,
        );
    }

    if !spec.ripple_family.is_empty() && spec.ripple_chance > 0.0 {
        let mut rrng = sim_core::GodotPcg32::keyed(
            input.seed,
            &format!(
                "arc_ripple:{}:{}:{stage_num}",
                input.arc_id, input.abs_season
            ),
        );
        if f64::from(rrng.randf()) < spec.ripple_chance {
            let survivor = outcome
                .as_ref()
                .map(|d| d.winner)
                .filter(|&w| db.people.get(w).is_some_and(|p| p.alive && !p.is_player))
                .or_else(|| {
                    db.people
                        .get(input.pa)
                        .is_some_and(|p| p.alive && !p.is_player)
                        .then_some(input.pa)
                });
            if let Some(sv) = survivor
                && let Some(p) = db.people.get_mut(sv)
                && !p.extras.contains_key("forced_arc_family")
            {
                p.extras.insert(
                    "forced_arc_family".to_owned(),
                    Value::String(spec.ripple_family.clone()),
                );
            }
        }
    }
    outcome
}

fn apply_stage_tie_effect(
    db: &mut WorldDb,
    pa: PersonId,
    pb: PersonId,
    family: &str,
    tie_effect: &str,
    abs_season: i64,
) {
    match tie_effect {
        "dao_lu" => {
            if crate::cast_life::marriages::can_pair_marry_ex(
                db,
                pa,
                pb,
                db.ledger.player_id(),
                false,
            ) {
                let (a_s, b_s) = (pa.to_string(), pb.to_string());
                if let Some(p) = db.people.get_mut(pa) {
                    p.spouse_id = Some(b_s);
                    p.marital_status = Some("married".to_owned());
                }
                if let Some(p) = db.people.get_mut(pb) {
                    p.spouse_id = Some(a_s);
                    p.marital_status = Some("married".to_owned());
                }
                db.mark_hook_dirty(pa);
                db.mark_hook_dirty(pb);
                enqueue_story_tie_op(
                    db,
                    "pin_dao_lu",
                    pa,
                    pb,
                    0,
                    abs_season,
                    "arc_forbidden_bond",
                );
            }
        }
        "ket_nghia" => {
            if !is_protected_close_bond_pair(db, pa, pb) {
                enqueue_story_tie_op(db, "pin_ket_nghia", pa, pb, 0, abs_season, family);
            }
        }
        "rival" => {
            enqueue_story_tie_op(db, "soft_rival", pa, pb, 18, abs_season, family);
            enqueue_story_tie_op(db, "soft_rival", pb, pa, 18, abs_season, family);
        }
        "friend" => {
            enqueue_story_tie_op(db, "soft_friend", pa, pb, 15, abs_season, family);
        }
        "feud" => {
            let cause = serde_json::json!({ "kind": family, "season": abs_season });
            sim_world::ties::set_feud_at(db, pa, pb, false, 0, cause.clone(), abs_season);
            sim_world::ties::set_feud_at(db, pb, pa, false, 0, cause, abs_season);
        }
        "enmity" | "betrayal" => {
            enqueue_story_tie_op(db, "soft_enmity", pa, pb, 30, abs_season, family);
            enqueue_story_tie_op(db, "soft_enmity", pb, pa, 30, abs_season, family);
        }
        _ => {}
    }
}

const ESCAPE_TALISMAN_IDS: [&str; 4] = ["than_hanh", "kim_cuong", "an_than", "huyen_thuan_phu"];

/// Computes loser-side emergent arc fatality probability matching oracle `npc_arc_engine.gd`
/// (`RC6-04-P1-29`: canonical escape talismans excluding `is_phu_bao`/`reserved`, typed injury
/// fields + severe extras, and reckless traits `bloodthirsty`/`wrathful`/`warlike`).
#[must_use]
pub fn preview_arc_loser_fatal_prob(
    db: &WorldDb,
    loser_pid: PersonId,
    lethal_cause: &str,
    year: i32,
    base_fatal_default: f64,
    base_fatal_by_kind: &OrdMap<String, f64>,
    realm_escape: [f64; 5],
) -> f64 {
    let input = ClimaxInput {
        pa: loser_pid,
        pb: loser_pid,
        family: "",
        arc_id: "",
        year,
        season: 0,
        abs_season: i64::from(year) * 4,
        seed: 0,
        upset_threshold: 0.35,
        base_fatal_default,
        base_fatal_by_kind,
        realm_escape,
        early_buf_max: 0.30,
        early_buf_end_year: 1230,
        early_buf_span_years: 30.0,
    };
    compute_loser_fatal_prob(db, loser_pid, lethal_cause, &input)
}

fn compute_loser_fatal_prob(
    db: &WorldDb,
    loser_pid: PersonId,
    lethal_cause: &str,
    input: &ClimaxInput<'_>,
) -> f64 {
    let base_f = input
        .base_fatal_by_kind
        .get(lethal_cause)
        .copied()
        .unwrap_or(input.base_fatal_default);
    let Some(loser) = db.people.get(loser_pid) else {
        return base_f.clamp(0.02, 0.65);
    };
    let realm_esc = input.realm_escape[loser.realm_index.clamp(0, 4) as usize];
    let has_escape_talisman = db.items_by_owner(&loser.id).iter().any(|&iid| {
        db.items.get(iid).is_some_and(|it| {
            let is_reserved = it.reserved == Some(true)
                || it.extras.get("reserved").and_then(Value::as_bool) == Some(true);
            if it.lost.unwrap_or(false)
                || it.is_phu_bao == Some(true)
                || is_reserved
                || it.kind.as_deref() != Some("talisman")
                || it.qty.unwrap_or(1.0) < 1.0 - 1e-6
            {
                return false;
            }
            let tid = it
                .template_id
                .as_deref()
                .filter(|s| !s.is_empty())
                .or_else(|| it.template.as_ref().and_then(Value::as_str))
                .unwrap_or("");
            ESCAPE_TALISMAN_IDS.contains(&tid)
        })
    });
    let talisman_bonus = if has_escape_talisman { 0.25 } else { 0.0 };
    let mut trait_adj = 0.0_f64;
    let mut has_cautious = false;
    let mut has_reckless = false;
    crate::story_facts::for_each_trait_id(loser, |tid| {
        if tid.eq_ignore_ascii_case("cautious")
            || tid.eq_ignore_ascii_case("prudent")
            || tid.eq_ignore_ascii_case("careful")
            || tid.eq_ignore_ascii_case("than_trong")
            || tid.eq_ignore_ascii_case("de_phong")
        {
            has_cautious = true;
        } else if tid.eq_ignore_ascii_case("bloodthirsty")
            || tid.eq_ignore_ascii_case("wrathful")
            || tid.eq_ignore_ascii_case("warlike")
            || tid.eq_ignore_ascii_case("reckless")
            || tid.eq_ignore_ascii_case("bold")
            || tid.eq_ignore_ascii_case("hot_headed")
            || tid.eq_ignore_ascii_case("lieu_linh")
            || tid.eq_ignore_ascii_case("hung_hang")
        {
            has_reckless = true;
        }
    });
    if has_cautious {
        trait_adj += 0.15;
    }
    if has_reckless {
        trait_adj -= 0.15;
    }
    let injured = loser.injured_seasons.unwrap_or(0) > 0
        || loser.injured_this_season.unwrap_or(false)
        || loser
            .extras
            .get("injured_seasons")
            .and_then(Value::as_i64)
            .unwrap_or(0)
            > 0
        || loser
            .extras
            .get("severe_injury")
            .and_then(Value::as_bool)
            .unwrap_or(false)
        || loser
            .extras
            .get("severely_injured")
            .and_then(Value::as_bool)
            .unwrap_or(false)
        || loser
            .extras
            .get("injured_this_season")
            .and_then(Value::as_bool)
            .unwrap_or(false);
    if injured {
        trait_adj -= 0.15;
    }
    let cautious_bonus = trait_adj.clamp(-0.30, 0.15);
    let is_named_cast = loser.cast_key.as_deref().is_some_and(|s| !s.is_empty());
    let early_buf = if is_named_cast && input.year < input.early_buf_end_year {
        let rem = f64::from(input.early_buf_end_year - input.year);
        (input.early_buf_max * rem / input.early_buf_span_years.max(1.0))
            .clamp(0.0, input.early_buf_max.max(0.0))
    } else {
        0.0
    };
    let escape_mit = (realm_esc + talisman_bonus + cautious_bonus + early_buf).clamp(-0.30, 0.85);
    (base_f * (1.0 - escape_mit)).clamp(0.02, 0.65)
}

fn spawn_vendetta_for_slain(db: &mut WorldDb, killer: PersonId, victim: PersonId, abs_season: i64) {
    let mut avengers: Vec<PersonId> = Vec::new();
    for &tid in db.ties_by_person(victim) {
        let Some(tie) = db.ties.get(tid) else {
            continue;
        };
        let Some(other) = sim_world::ties::ties_ops::other_endpoint(tie, victim) else {
            continue;
        };
        if other == killer
            || other == victim
            || !db.people.get(other).is_some_and(|p| p.alive && !p.is_beast)
        {
            continue;
        }
        let close = tie
            .pin
            .as_ref()
            .and_then(Value::as_object)
            .is_some_and(|pin| {
                ["dao_lu", "ket_nghia", "su_do", "kin"].iter().any(|k| {
                    pin.get(*k)
                        .is_some_and(|v| !matches!(v, Value::Bool(false) | Value::Null))
                })
            });
        if close && !avengers.contains(&other) {
            avengers.push(other);
        }
    }
    let cause = serde_json::json!({
        "kind": "blood_vendetta",
        "victim_id": victim.to_string(),
        "season": abs_season,
    });
    for av in avengers {
        sim_world::ties::set_feud_at(db, av, killer, false, 0, cause.clone(), abs_season);
    }
}
