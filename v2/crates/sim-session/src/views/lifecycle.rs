//! Live read-only view builders for Title, SaveSlots, Succession, Tribulation, Codex, and PendingModal.

#[path = "lifecycle_codex.rs"]
mod lifecycle_codex;

pub use lifecycle_codex::build_codex_state;

use serde_json::Value;
use sim_api::{
    HeirCandidateDto, OriginOptionDto, PendingChoiceDto, PendingModalPayload, PendingModalView,
    PerkOfferDto, RootOptionDto, SaveSlotDto, SaveSlotsView, StorytellerPresetDto,
    SuccessionDetailView, TitleStateView, TribulationDetailView, TribulationRewardDto, U64Str,
};
use sim_combat::tribulation::{
    TribulationBossWave, TribulationRunParams, effective_pool_mult, run_tribulation,
};
use sim_combat::tribulation_rules::{
    bosses_for_step, compile_tribulation_boss, compute_tribulation_id, draw_waves_for_step,
    is_tribulation_enabled, reward_choices_from_bosses, step_by_id, step_for_realm,
};
use sim_core::PersonId;
use sim_data::{DataVal, GameData};
use sim_state::{Holder, SessionState, WorldDb};

use super::fight::{CompileGraphs, compile_person_profile_with_env, get_or_compile_combat_env};
use super::{json_str, len_u32, realm_display_name, resolve_person_id, sect_name};

/// Builds live [`TitleStateView`] from host state and loaded definitions.
#[must_use]
pub fn build_title_state(
    year: i32,
    season: u32,
    seed: u64,
    storyteller_preset: &str,
    session: &SessionState,
    db: &WorldDb,
) -> TitleStateView {
    build_title_state_with_data(year, season, seed, storyteller_preset, session, db, None)
}

/// Builds live [`TitleStateView`] reading real origins and storyteller presets from `GameData`.
#[must_use]
pub fn build_title_state_with_data(
    year: i32,
    season: u32,
    seed: u64,
    storyteller_preset: &str,
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> TitleStateView {
    let has_active_world = !db.people.is_empty();
    let active_player_name = session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .map(|p| p.name.clone());

    let origins = gd
        .and_then(|d| {
            d.character_attributes
                .sections
                .get(&"origins".to_owned())
                .and_then(DataVal::as_list)
        })
        .filter(|l| !l.is_empty())
        .map(|list| {
            list.iter()
                .filter_map(|o| {
                    let origin_id = o.get("id").and_then(DataVal::as_str)?.to_owned();
                    let name = o
                        .get("name")
                        .and_then(DataVal::as_str)
                        .unwrap_or(&origin_id)
                        .to_owned();
                    let summary = o
                        .get("desc")
                        .or_else(|| o.get("summary"))
                        .and_then(DataVal::as_str)
                        .unwrap_or("")
                        .to_owned();
                    Some(OriginOptionDto {
                        origin_id,
                        name,
                        summary,
                        unlocked: true,
                        root_hint: o
                            .get("root_hint")
                            .and_then(DataVal::as_str)
                            .map(str::to_owned),
                    })
                })
                .collect()
        })
        .unwrap_or_else(|| {
            vec![
                OriginOptionDto {
                    origin_id: "wandering_scholar".to_owned(),
                    name: "Wandering Scholar".to_owned(),
                    summary: "A literate seeker arriving with modest stones and sharp insight."
                        .to_owned(),
                    unlocked: true,
                    root_hint: Some("balanced".to_owned()),
                },
                OriginOptionDto {
                    origin_id: "sect_orphan".to_owned(),
                    name: "Sect Orphan".to_owned(),
                    summary: "Raised near a mountain gate with early access to outer manuals."
                        .to_owned(),
                    unlocked: true,
                    root_hint: Some("dual_earth_wood".to_owned()),
                },
                OriginOptionDto {
                    origin_id: "fallen_heir".to_owned(),
                    name: "Fallen Clan Heir".to_owned(),
                    summary: "Carries an heirloom relic and lingering family rivalries.".to_owned(),
                    unlocked: true,
                    root_hint: Some("single_metal".to_owned()),
                },
            ]
        });

    let roots = gd
        .and_then(|d| {
            d.character_attributes
                .sections
                .get(&"linh_can".to_owned())
                .and_then(|lc| lc.get("tiers").or_else(|| lc.get("presets")))
                .and_then(DataVal::as_list)
        })
        .filter(|l| !l.is_empty())
        .map(|list| {
            list.iter()
                .filter_map(|r| {
                    let root_id = r.get("id").and_then(DataVal::as_str)?.to_owned();
                    let name = r
                        .get("name")
                        .and_then(DataVal::as_str)
                        .unwrap_or(&root_id)
                        .to_owned();
                    let elements_label = r
                        .get("elements_label")
                        .or_else(|| r.get("desc"))
                        .and_then(DataVal::as_str)
                        .unwrap_or("")
                        .to_owned();
                    Some(RootOptionDto {
                        root_id,
                        name,
                        elements_label,
                    })
                })
                .collect()
        })
        .unwrap_or_else(|| {
            vec![
                RootOptionDto {
                    root_id: "balanced".to_owned(),
                    name: "Three-Element Root".to_owned(),
                    elements_label: "Wood / Fire / Earth".to_owned(),
                },
                RootOptionDto {
                    root_id: "dual_earth_wood".to_owned(),
                    name: "Dual Root (Earth & Wood)".to_owned(),
                    elements_label: "Earth / Wood".to_owned(),
                },
                RootOptionDto {
                    root_id: "single_metal".to_owned(),
                    name: "Heavenly Metal Root".to_owned(),
                    elements_label: "Metal".to_owned(),
                },
            ]
        });

    let storyteller_presets = gd
        .filter(|d| !d.observer_mode.presets.is_empty())
        .map(|d| {
            d.observer_mode
                .presets
                .iter()
                .map(|(pid, pval)| StorytellerPresetDto {
                    preset_id: pid.clone(),
                    name: pval
                        .get("name")
                        .and_then(DataVal::as_str)
                        .unwrap_or(pid)
                        .to_owned(),
                    summary: pval
                        .get("desc")
                        .or_else(|| pval.get("summary"))
                        .and_then(DataVal::as_str)
                        .unwrap_or("")
                        .to_owned(),
                })
                .collect()
        })
        .unwrap_or_else(|| {
            vec![
                StorytellerPresetDto {
                    preset_id: "story".to_owned(),
                    name: "Chronicle (Story)".to_owned(),
                    summary: "Steady pacing with readable turning points and gentle auto-pauses."
                        .to_owned(),
                },
                StorytellerPresetDto {
                    preset_id: "classic".to_owned(),
                    name: "Classic Jianghu".to_owned(),
                    summary: "Balanced sect competition, breakthroughs, and attrition.".to_owned(),
                },
                StorytellerPresetDto {
                    preset_id: "turbulent".to_owned(),
                    name: "Turbulent Era".to_owned(),
                    summary: "Frequent wars, rising hegemons, and sudden tribulation storms."
                        .to_owned(),
                },
            ]
        });

    TitleStateView {
        has_active_world,
        playthrough_mode: if has_active_world {
            session.playthrough_mode.clone()
        } else {
            "none".to_owned()
        },
        current_year: year,
        current_season: season,
        current_seed: U64Str::from_u64(seed),
        storyteller_preset: storyteller_preset.to_owned(),
        origins,
        roots,
        storyteller_presets,
        active_player_name,
    }
}

/// Builds live [`SaveSlotsView`] merging in-memory saved slots with current session metadata.
#[must_use]
pub fn build_save_slots(year: i32, season: u32, seed: u64) -> SaveSlotsView {
    let mut slots = crate::lifecycle::list_memory_slots(seed);
    if slots.is_empty() {
        slots.push(SaveSlotDto {
            slot_id: "slot_1".to_owned(),
            label: format!("Current Session (Y{year} S{season})"),
            year,
            season,
            seed: U64Str::from_u64(seed),
            byte_len: 0,
            schema_version: 1,
            is_autosave: false,
        });
    }
    SaveSlotsView {
        max_manual_slots: 12,
        autosave_slots: 3,
        active_seed: U64Str::from_u64(seed),
        slots,
    }
}

/// Builds live [`SuccessionDetailView`] over real `WorldDb::people` and `MoneyLedger`.
#[must_use]
pub fn build_succession_detail(session: &SessionState, db: &WorldDb) -> SuccessionDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let post_death = person.is_some_and(|p| !p.alive);
    let estate_lt = db.ledger.balance(&Holder::Player);
    let self_id_str = pid.map(|id| id.to_string()).unwrap_or_default();

    let mut heirs = Vec::new();
    for &hid in db.living() {
        let Some(cand) = db.people.get(hid) else {
            continue;
        };
        if hid.to_string() == self_id_str || cand.is_beast {
            continue;
        }
        let relation = if cand.parent_id.as_deref() == Some(self_id_str.as_str()) {
            "child"
        } else if cand.master_id.as_deref() == Some(self_id_str.as_str()) {
            "disciple"
        } else if person
            .and_then(|p| p.clan_id.as_deref())
            .is_some_and(|c| !c.is_empty() && cand.clan_id.as_deref() == Some(c))
        {
            "clan"
        } else {
            continue;
        };
        heirs.push(HeirCandidateDto {
            person_id: hid.to_string(),
            name: cand.name.clone(),
            relation: relation.to_owned(),
            realm_index: cand.realm_index as i32,
            age: cand.age,
            sect_name: sect_name(db, cand.sect_id.as_deref()),
            estate_lt,
        });
        if heirs.len() >= 12 {
            break;
        }
    }

    SuccessionDetailView {
        post_death,
        sandbox_active: session.playthrough_mode == "sandbox",
        person_id: pid.map(|id| id.to_string()),
        person_name: person.map_or_else(|| "Wanderer".to_owned(), |p| p.name.clone()),
        age: person.map_or(0.0, |p| p.age),
        peak_realm_index: person.map_or(0, |p| p.realm_index as i32),
        death_cause: person.and_then(|p| p.death_cause.clone()),
        past_lives_count: len_u32(session.past_ties.len()),
        estate_lt,
        heirs,
        can_detach_observer: true,
    }
}

/// Builds live [`TribulationDetailView`] using real `sim_combat::tribulation` rules,
/// wave counts, boss pool matching, reward definitions, and deterministic survival simulation.
#[must_use]
pub fn build_tribulation_detail(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> TribulationDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let cur_realm = person.map_or(0, |p| p.realm_index);
    let target_realm = (cur_realm + 1).clamp(1, 5);
    let target_name = realm_display_name(gd, target_realm);

    let step_opt = gd.and_then(|d| {
        step_for_realm(d, cur_realm).or_else(|| {
            if cur_realm >= 4 {
                step_by_id(d, "hoa_than_to_ascension")
            } else {
                step_by_id(d, "ket_dan_to_nguyen_anh")
            }
        })
    });

    let (boss_id, boss_name, strike_waves, survival_estimate, rewards) =
        if let (Some(data), Some(step)) = (gd, step_opt.as_ref()) {
            let pool = bosses_for_step(data, &step.id);
            let tk_id = compute_tribulation_id(
                session.seed.parse::<i64>().unwrap_or(1),
                person.map_or("", |p| p.id.as_str()),
                &step.id,
                session.year * 4 + session.season,
            );
            let drawn = draw_waves_for_step(&pool, step.wave_count, tk_id);
            let lead = drawn.first().copied();
            let real_rewards: Vec<TribulationRewardDto> = reward_choices_from_bosses(&pool)
                .into_iter()
                .map(|r| TribulationRewardDto {
                    reward_id: r.reward_id,
                    title: r.label,
                    summary: r.summary,
                })
                .collect();
            let sim_est = if let Some(p) = person
                && is_tribulation_enabled(data)
                && session.tribulation_enabled
                && !drawn.is_empty()
                && let Ok((k, lib)) = get_or_compile_combat_env(data)
                && let Ok(player_prof) =
                    compile_person_profile_with_env(p, db, data, &k, &lib, CompileGraphs::default())
            {
                let mut wins = 0_u32;
                let samples = 3_u32;
                for s_off in 0..samples {
                    let s_tk = tk_id.wrapping_add(i64::from(s_off) * 7919);
                    let s_drawn = draw_waves_for_step(&pool, step.wave_count, s_tk);
                    let mut waves = Vec::with_capacity(s_drawn.len());
                    let mut ok_waves = true;
                    for (idx, bdef) in s_drawn.iter().enumerate() {
                        let (m_eff, _, _) = effective_pool_mult(
                            bdef.boss_pool_mult,
                            step.pool_ramp,
                            idx + 1,
                            step.m_cap,
                        );
                        let mut k_b = k.clone();
                        if let Ok(bp) = compile_tribulation_boss(
                            bdef,
                            step.to_realm_index.max(0) as usize,
                            m_eff,
                            &mut k_b,
                            &lib,
                        ) {
                            waves.push(TribulationBossWave {
                                boss_id: bdef.id.clone(),
                                profile: bp,
                            });
                        } else {
                            ok_waves = false;
                            break;
                        }
                    }
                    if ok_waves && !waves.is_empty() {
                        let out = run_tribulation(
                            &player_prof,
                            &waves,
                            &TribulationRunParams {
                                world_seed: session.seed.parse::<i64>().unwrap_or(1),
                                tribulation_id: s_tk,
                                start_vitality: p.vitality,
                                rest_pulses: step.rest_pulses,
                                ..TribulationRunParams::default()
                            },
                            &k,
                        );
                        if out.survived {
                            wins += 1;
                        }
                    }
                }
                f64::from(wins) / f64::from(samples)
            } else {
                0.0
            };
            (
                lead.map(|b| b.id.clone()),
                lead.map_or_else(|| step.name.clone(), |b| b.name.clone()),
                len_u32(step.wave_count),
                sim_est,
                real_rewards,
            )
        } else {
            (
                None,
                format!("{target_name} Heavenly Tribulation"),
                0,
                0.0,
                Vec::new(),
            )
        };

    let mut prep_notes = vec![
        "Equip defensive talismans before triggering breakthrough.".to_owned(),
        "Reduce heart demon (tam_ma) via meditation to raise survival odds.".to_owned(),
    ];
    if let Some(step) = step_opt.as_ref() {
        prep_notes.push(format!(
            "Step '{}': {} wave(s), {} rest pulse(s) between waves.",
            step.name, step.wave_count, step.rest_pulses
        ));
    }

    TribulationDetailView {
        person_id: pid.map(|id| id.to_string()),
        current_realm_index: cur_realm as i32,
        target_realm_index: target_realm as i32,
        target_realm_name: target_name,
        boss_id,
        boss_name,
        strike_waves,
        survival_estimate,
        pending: !session.pending_tribulation_reward.is_null(),
        replay_fight_id: None,
        rewards,
        prep_notes,
    }
}

/// Builds live [`PendingModalView`] surfacing pending event, mercy prompt, perks, or life-over.
#[must_use]
pub fn build_pending_modal(session: &SessionState, db: &WorldDb) -> PendingModalView {
    if let Some(pid) = session.player_id.parse::<PersonId>().ok()
        && let Some(p) = db.people.get(pid)
        && !p.alive
    {
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::LifeOver {
                person_name: p.name.clone(),
                death_cause: p
                    .death_cause
                    .clone()
                    .unwrap_or_else(|| "Lifespan exhausted".to_owned()),
                sandbox_active: session.playthrough_mode == "sandbox",
            },
        };
    }

    if let Some(ev_obj) = session.pending_event.as_object() {
        let event_id = ev_obj
            .get("id")
            .and_then(Value::as_str)
            .unwrap_or("pending")
            .to_owned();
        let title = ev_obj
            .get("title")
            .and_then(Value::as_str)
            .unwrap_or("Pending Event")
            .to_owned();
        let body_markup = ev_obj
            .get("text")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned();
        let choices = ev_obj
            .get("choices")
            .and_then(Value::as_array)
            .map(|arr| {
                arr.iter()
                    .enumerate()
                    .map(|(i, c)| PendingChoiceDto {
                        choice_id: json_str(Some(c), "id").unwrap_or_else(|| format!("c{i}")),
                        label: json_str(Some(c), "label")
                            .unwrap_or_else(|| format!("Choice {}", i + 1)),
                        hint: json_str(Some(c), "hint"),
                        disabled: c.get("disabled").and_then(Value::as_bool).unwrap_or(false),
                    })
                    .collect()
            })
            .unwrap_or_default();
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::Event {
                event_id,
                title,
                body_markup,
                choices,
            },
        };
    }

    if let Some(mercy_obj) = session.pending_mercy.as_object() {
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::Mercy {
                fight_id: json_str(Some(&session.pending_mercy), "fight_id")
                    .unwrap_or_else(|| "fight_0".to_owned()),
                opponent_id: json_str(Some(&session.pending_mercy), "opponent_id")
                    .unwrap_or_default(),
                opponent_name: mercy_obj
                    .get("opponent_name")
                    .and_then(Value::as_str)
                    .unwrap_or("Defeated Foe")
                    .to_owned(),
                options: vec!["spare".to_owned(), "rob".to_owned(), "execute".to_owned()],
            },
        };
    }

    if !session.pending_perk_offer.is_empty() {
        let offers = session
            .pending_perk_offer
            .iter()
            .enumerate()
            .map(|(i, pk)| PerkOfferDto {
                perk_id: json_str(Some(pk), "id").unwrap_or_else(|| format!("perk_{i}")),
                title: json_str(Some(pk), "title")
                    .unwrap_or_else(|| format!("Destiny Perk {}", i + 1)),
                rarity: json_str(Some(pk), "rarity").unwrap_or_else(|| "common".to_owned()),
                summary: json_str(Some(pk), "summary").unwrap_or_default(),
            })
            .collect();
        return PendingModalView {
            has_pending: true,
            payload: PendingModalPayload::PerkPicker {
                prompt: if session.pending_perk_context.is_empty() {
                    "Choose a destiny perk.".to_owned()
                } else {
                    session.pending_perk_context.clone()
                },
                offers,
            },
        };
    }

    PendingModalView {
        has_pending: false,
        payload: PendingModalPayload::None,
    }
}
