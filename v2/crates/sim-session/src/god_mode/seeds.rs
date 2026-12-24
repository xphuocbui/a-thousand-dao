//! All 10 curated multi-step narrative Story Seeds for sandbox God Mode.

use sim_api::StorySeedDto;
use sim_core::{PersonId, PlaceId, SectId};

use crate::SimHost;

use super::{GodModeArgs, dispatch_god_op_unchecked, place_key};

/// Returns metadata descriptors for all 10 curated narrative story seeds.
#[must_use]
pub fn story_seed_catalog() -> Vec<StorySeedDto> {
    const SEEDS: &[(&str, &str, &str, bool)] = &[
        (
            "anoint_underdog",
            "Anoint Underdog",
            "Empower a struggling cultivator into a rising protagonist.",
            true,
        ),
        (
            "spark_great_war",
            "Spark Great War",
            "Ignite conflict between two major sects.",
            false,
        ),
        (
            "awaken_rival_prodigies",
            "Awaken Rival Prodigies",
            "Spawn competing geniuses across the continent.",
            false,
        ),
        (
            "ancient_relic_awakening",
            "Ancient Relic Awakening",
            "Reveal a legendary relic tempting local powers.",
            false,
        ),
        (
            "heavenly_tribulation_storm",
            "Tribulation Storm",
            "Accelerate breakthrough crises across top realms.",
            false,
        ),
        (
            "spark_coalition",
            "Spark Coalition",
            "Form a defensive pact among pressured sects.",
            false,
        ),
        (
            "rise_of_new_dynasty",
            "Rise of New Dynasty",
            "Catalyze a minor sect into an ascending power.",
            false,
        ),
        (
            "shatter_the_hegemon",
            "Shatter the Hegemon",
            "Fracture the leading sect with internal strife.",
            false,
        ),
        (
            "relic_bloodbath",
            "Relic Bloodbath",
            "Trigger high-stakes contention around a treasure site.",
            false,
        ),
        (
            "age_of_cataclysm",
            "Age of Cataclysm",
            "Shift the continent into a turbulent era.",
            false,
        ),
    ];
    SEEDS
        .iter()
        .map(|&(seed_id, title, summary, requires_target)| StorySeedDto {
            seed_id: seed_id.to_owned(),
            title: title.to_owned(),
            summary: summary.to_owned(),
            requires_target,
        })
        .collect()
}

/// Executes one curated multi-step Story Seed without capturing duplicate checkpoints
/// (caller `handle_run_story_seed_full` owns the single atomic rollback point).
pub(super) fn execute_story_seed(
    host: &mut SimHost,
    seed_id: &str,
    target_id: Option<&str>,
) -> Result<String, (&'static str, String)> {
    let npcs = pick_living_npcs(host, 4);
    let sects = pick_active_sects(host, 3);
    let places = pick_places(host, 3);
    let primary_npc = target_id
        .map(str::trim)
        .filter(|s| !s.is_empty())
        .map(str::to_owned)
        .or_else(|| npcs.first().map(ToString::to_string))
        .ok_or((
            "no_living_npc",
            "No living cultivator available.".to_owned(),
        ))?;
    let secondary_npc = npcs
        .iter()
        .find(|p| p.to_string() != primary_npc)
        .map(ToString::to_string)
        .unwrap_or_else(|| primary_npc.clone());
    let sect_a = sects
        .first()
        .map(ToString::to_string)
        .ok_or(("no_active_sect", "No active sect available.".to_owned()))?;
    let sect_b = sects
        .get(1)
        .map(ToString::to_string)
        .unwrap_or_else(|| sect_a.clone());
    let sect_c = sects
        .get(2)
        .map(ToString::to_string)
        .unwrap_or_else(|| sect_b.clone());
    let place_a = places
        .first()
        .map(|&l| place_key(l))
        .ok_or(("no_place", "No place available.".to_owned()))?;
    let place_b = places
        .get(1)
        .map(|&l| place_key(l))
        .unwrap_or_else(|| place_a.clone());

    let run = |h: &mut SimHost,
               op: &str,
               t: Option<&str>,
               s: Option<&str>,
               a: Option<f64>,
               txt: Option<&str>,
               fl: Option<bool>| {
        dispatch_god_op_unchecked(
            h,
            &GodModeArgs {
                op,
                target_id: t,
                secondary_id: s,
                amount: a,
                text: txt,
                flag: fl,
            },
            false,
        )
    };

    let steps = match seed_id {
        "anoint_underdog" => {
            run(
                host,
                "grant_stones",
                Some(&primary_npc),
                None,
                Some(2_000.0),
                None,
                None,
            )?;
            run(
                host,
                "advance_realm",
                Some(&primary_npc),
                None,
                None,
                None,
                None,
            )?;
            run(
                host,
                "restore_vitality",
                Some(&primary_npc),
                None,
                None,
                None,
                None,
            )?;
            run(
                host,
                "bless_bloodline",
                Some(&primary_npc),
                None,
                None,
                Some("Rising Star"),
                None,
            )?;
            4
        }
        "spark_great_war" => {
            if sect_a != sect_b {
                run(
                    host,
                    "edit_sect_politics",
                    Some(&sect_a),
                    Some(&sect_b),
                    None,
                    Some("set_relation:war"),
                    None,
                )?;
            }
            run(
                host,
                "edit_sect_treasury",
                Some(&sect_a),
                None,
                Some(1_500.0),
                None,
                None,
            )?;
            run(
                host,
                "edit_sect_treasury",
                Some(&sect_b),
                None,
                Some(1_500.0),
                None,
                None,
            )?;
            3
        }
        "awaken_rival_prodigies" => {
            run(
                host,
                "create_cultivator",
                Some(&place_a),
                None,
                Some(1.0),
                Some("Azure Prodigy"),
                None,
            )?;
            run(
                host,
                "create_cultivator",
                Some(&place_b),
                None,
                Some(1.0),
                Some("Crimson Prodigy"),
                None,
            )?;
            run(
                host,
                "trigger_world_cycle",
                None,
                None,
                None,
                Some("prodigy_wave"),
                None,
            )?;
            3
        }
        "ancient_relic_awakening" => {
            run(
                host,
                "drop_relic_lure",
                Some(&place_a),
                None,
                Some(4.0),
                Some("Primordial Seal"),
                None,
            )?;
            run(
                host,
                "shift_land_qi",
                Some(&place_a),
                None,
                Some(1.6),
                None,
                Some(false),
            )?;
            run(
                host,
                "trigger_world_cycle",
                None,
                None,
                None,
                Some("secret_realm"),
                None,
            )?;
            3
        }
        "heavenly_tribulation_storm" => {
            let mut trib_candidates: Vec<PersonId> = host
                .db
                .living()
                .iter()
                .copied()
                .filter(|&pid| {
                    host.db
                        .people
                        .get(pid)
                        .is_some_and(|p| !p.is_beast && p.realm_index >= 1)
                })
                .collect();
            trib_candidates.sort_by(|a, b| a.cmp_numeric(*b));
            let mut picked: Vec<String> = Vec::with_capacity(2);
            if let Ok(req_pid) = primary_npc.parse::<PersonId>()
                && host
                    .db
                    .people
                    .get(req_pid)
                    .is_some_and(|p| p.alive && !p.is_beast && p.realm_index >= 1)
            {
                picked.push(primary_npc.clone());
            }
            for pid in trib_candidates {
                if picked.len() >= 2 {
                    break;
                }
                let s = pid.to_string();
                if !picked.contains(&s) {
                    picked.push(s);
                }
            }
            if picked.is_empty() {
                return Err((
                    "no_tribulation_candidate",
                    "No living cultivator at realm >= 1 for tribulation storm.".to_owned(),
                ));
            }
            for target in &picked {
                run(
                    host,
                    "trigger_tribulation",
                    Some(target),
                    None,
                    None,
                    None,
                    None,
                )?;
            }
            run(
                host,
                "trigger_world_cycle",
                None,
                None,
                None,
                Some("demonic_incursion"),
                None,
            )?;
            picked.len() + 1
        }
        "spark_coalition" => {
            if sect_a != sect_b {
                run(
                    host,
                    "edit_sect_politics",
                    Some(&sect_a),
                    Some(&sect_b),
                    None,
                    Some("set_relation:pact"),
                    None,
                )?;
            }
            if sect_b != sect_c {
                run(
                    host,
                    "edit_sect_politics",
                    Some(&sect_b),
                    Some(&sect_c),
                    None,
                    Some("set_relation:pact"),
                    None,
                )?;
            }
            2
        }
        "rise_of_new_dynasty" => {
            run(
                host,
                "edit_sect_treasury",
                Some(&sect_a),
                None,
                Some(5_000.0),
                None,
                None,
            )?;
            run(
                host,
                "shift_land_qi",
                Some(&place_a),
                None,
                Some(1.5),
                None,
                Some(false),
            )?;
            run(
                host,
                "bless_bloodline",
                Some(&primary_npc),
                None,
                None,
                Some("Imperial Dynasty"),
                None,
            )?;
            3
        }
        "shatter_the_hegemon" => {
            run(host, "shatter_sect", Some(&sect_a), None, None, None, None)?;
            run(
                host,
                "drop_relic_lure",
                Some(&place_a),
                None,
                Some(4.0),
                Some("Fallen Banner Relic"),
                None,
            )?;
            2
        }
        "relic_bloodbath" => {
            run(
                host,
                "drop_relic_lure",
                Some(&place_a),
                None,
                Some(5.0),
                Some("Bloodjade Crown"),
                None,
            )?;
            run(
                host,
                "relocate_npc",
                Some(&primary_npc),
                Some(&place_a),
                None,
                None,
                None,
            )?;
            if secondary_npc != primary_npc {
                run(
                    host,
                    "relocate_npc",
                    Some(&secondary_npc),
                    Some(&place_a),
                    None,
                    None,
                    None,
                )?;
                run(
                    host,
                    "force_duel",
                    Some(&primary_npc),
                    Some(&secondary_npc),
                    None,
                    None,
                    None,
                )?;
            }
            4
        }
        "age_of_cataclysm" => {
            run(
                host,
                "set_storyteller_rules",
                None,
                None,
                None,
                Some("turbulent_jianghu"),
                None,
            )?;
            run(
                host,
                "trigger_world_cycle",
                None,
                None,
                None,
                Some("beast_tide"),
                None,
            )?;
            if sect_a != sect_b {
                run(
                    host,
                    "edit_sect_politics",
                    Some(&sect_a),
                    Some(&sect_b),
                    None,
                    Some("set_relation:war"),
                    None,
                )?;
            }
            3
        }
        other => {
            return Err((
                "unknown_story_seed",
                format!("Unknown story seed '{other}'."),
            ));
        }
    };
    Ok(format!("story seed '{seed_id}' executed ({steps} steps)"))
}

fn pick_living_npcs(host: &SimHost, limit: usize) -> Vec<PersonId> {
    host.db
        .living()
        .iter()
        .copied()
        .filter(|&pid| host.db.people.get(pid).is_some_and(|p| !p.is_beast))
        .take(limit)
        .collect()
}

fn pick_active_sects(host: &SimHost, limit: usize) -> Vec<SectId> {
    host.db
        .sects
        .iter()
        .filter(|(_, s)| s.status.as_deref().unwrap_or("active") == "active")
        .map(|(sid, _)| sid)
        .take(limit)
        .collect()
}

fn pick_places(host: &SimHost, limit: usize) -> Vec<PlaceId> {
    host.db
        .places
        .iter()
        .map(|(lid, _)| lid)
        .take(limit)
        .collect()
}
