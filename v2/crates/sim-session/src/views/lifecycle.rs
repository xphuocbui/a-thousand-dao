//! Live read-only view builders for Title, SaveSlots, Succession, Tribulation, Codex, and PendingModal.

#[cfg(test)]
#[path = "life_dao_w13_tests.rs"]
mod life_dao_w13_tests;
#[path = "lifecycle_achievements.rs"]
mod lifecycle_achievements;
#[path = "lifecycle_codex.rs"]
mod lifecycle_codex;
#[path = "lifecycle_modals.rs"]
mod lifecycle_modals;

pub use lifecycle_codex::{build_codex_state, build_codex_state_with_locale};
pub use lifecycle_modals::{
    build_pending_modal, build_pending_modal_with_data, build_pending_modal_with_locale,
};

use serde_json::Value;
use sim_api::{
    HeirCandidateDto, OriginOptionDto, RootOptionDto, SaveSlotsView, StorytellerPresetDto,
    SuccessionDetailView, TitleStateView, TribulationDetailView, TribulationRewardDto, U64Str,
};
use sim_combat::tribulation_rules::{
    bosses_for_step, is_tribulation_enabled, reward_choices_from_bosses, step_by_id, step_for_realm,
};
use sim_core::PersonId;
use sim_data::{DataVal, GameData};
use sim_state::{Holder, SessionState, WorldDb};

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
    let active_player = session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid));
    let active_player_name = active_player.map(|p| p.name.clone());
    let unlocked_ach =
        gd.map(|d| lifecycle_achievements::unlocked_achievement_ids(active_player, session, db, d));

    let origins = gd
        .and_then(|d| {
            d.character_attributes
                .sections
                .get("origins")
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
                    let unlocked = unlocked_ach.as_ref().is_none_or(|ids| {
                        lifecycle_achievements::origin_is_unlocked(o, ids, session)
                    });
                    Some(OriginOptionDto {
                        origin_id,
                        name,
                        summary,
                        unlocked,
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
                    origin_id: "tan_tu".to_owned(),
                    name: "Wandering Cultivator (Tán Tu)".to_owned(),
                    summary: "A solitary seeker arriving with modest stones and sharp insight."
                        .to_owned(),
                    unlocked: true,
                    root_hint: Some("balanced".to_owned()),
                },
                OriginOptionDto {
                    origin_id: "tong_mon".to_owned(),
                    name: "Sect Disciple (Tông Môn)".to_owned(),
                    summary: "Raised near a mountain gate with early access to outer manuals."
                        .to_owned(),
                    unlocked: true,
                    root_hint: Some("dual_earth_wood".to_owned()),
                },
                OriginOptionDto {
                    origin_id: "gia_toc".to_owned(),
                    name: "Clan Scion (Gia Tộc)".to_owned(),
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
                .get("linh_can")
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
        .and_then(|d| {
            d.observer_mode
                .storyteller_rules
                .get("presets")
                .and_then(DataVal::as_map)
        })
        .filter(|m| !m.is_empty())
        .map(|presets| {
            presets
                .iter()
                .map(|(pid, pval)| {
                    let (def_name, def_summary) = match pid.as_str() {
                        "standard" => (
                            "Standard Jianghu",
                            "Balanced sect competition, breakthroughs, and attrition.",
                        ),
                        "peaceful_dao" => (
                            "Peaceful Dao",
                            "Gentler mortality, faster breakthroughs, richer qi, fewer wars.",
                        ),
                        "turbulent_jianghu" => (
                            "Turbulent Jianghu",
                            "Frequent wars, sharper arcs, and restless calamity cycles.",
                        ),
                        "cataclysmic_chaos" => (
                            "Cataclysmic Chaos",
                            "Relentless sect warfare, crises, and high mortality across the realm.",
                        ),
                        _ => (pid.as_str(), ""),
                    };
                    StorytellerPresetDto {
                        preset_id: pid.clone(),
                        name: pval
                            .get("name")
                            .and_then(DataVal::as_str)
                            .filter(|s| !s.is_empty())
                            .unwrap_or(def_name)
                            .to_owned(),
                        summary: pval
                            .get("desc")
                            .or_else(|| pval.get("summary"))
                            .and_then(DataVal::as_str)
                            .filter(|s| !s.is_empty())
                            .unwrap_or(def_summary)
                            .to_owned(),
                    }
                })
                .collect()
        })
        .unwrap_or_else(|| {
            vec![
                StorytellerPresetDto {
                    preset_id: "standard".to_owned(),
                    name: "Standard Jianghu".to_owned(),
                    summary: "Balanced sect competition, breakthroughs, and attrition.".to_owned(),
                },
                StorytellerPresetDto {
                    preset_id: "peaceful_dao".to_owned(),
                    name: "Peaceful Dao".to_owned(),
                    summary: "Gentler mortality, faster breakthroughs, richer qi, fewer wars."
                        .to_owned(),
                },
                StorytellerPresetDto {
                    preset_id: "turbulent_jianghu".to_owned(),
                    name: "Turbulent Jianghu".to_owned(),
                    summary: "Frequent wars, sharper arcs, and restless calamity cycles."
                        .to_owned(),
                },
                StorytellerPresetDto {
                    preset_id: "cataclysmic_chaos".to_owned(),
                    name: "Cataclysmic Chaos".to_owned(),
                    summary:
                        "Relentless sect warfare, crises, and high mortality across the realm."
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

/// Builds live [`SaveSlotsView`] scoped strictly to `host_uid` (`RC505-P1-32`).
#[must_use]
pub fn build_save_slots_for_host(
    host_uid: u64,
    _year: i32,
    _season: u32,
    seed: u64,
) -> SaveSlotsView {
    let slots = crate::lifecycle::list_memory_slots_for_host(host_uid);
    SaveSlotsView {
        max_manual_slots: 12,
        autosave_slots: 3,
        active_seed: U64Str::from_u64(seed),
        slots,
    }
}

/// Builds live [`SaveSlotsView`] listing only real in-memory saved slots for `seed`.
#[must_use]
pub fn build_save_slots(_year: i32, _season: u32, seed: u64) -> SaveSlotsView {
    let slots = crate::lifecycle::list_memory_slots(seed);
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
    build_succession_detail_with_data(session, db, None)
}

/// Builds live [`SuccessionDetailView`] delegating heir eligibility/ordering to
/// `sim_story::succession::list_eligible_heirs`, computing `peak_realm_index` from `level_peak`,
/// and computing per-heir net `estate_lt` (`floor(0.5 * gross).min(heir_purse_cap)`).
#[must_use]
pub fn build_succession_detail_with_data(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> SuccessionDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let post_death = session.life_over || person.is_some_and(|p| !p.alive);
    let gross_balance = db.ledger.balance(&Holder::Player).max(0.0);
    let self_id_str = pid.map(|id| id.to_string()).unwrap_or_default();
    let known_killer = person
        .and_then(|p| p.extras.get("last_death_killer"))
        .and_then(Value::as_str)
        .and_then(|s| s.parse::<PersonId>().ok());
    let peak_realm_index = person.map_or(0, |p| {
        gd.map_or(p.realm_index, |d| {
            sim_rules::cultivation::ladder::realm_of_level(d, p.level_peak.max(p.level))
        }) as i32
    });

    let heirs = if let Some(dead_id) = pid {
        sim_story::succession::list_eligible_heirs(db, dead_id, known_killer)
            .into_iter()
            .take(12)
            .filter_map(|hid| {
                let cand = db.people.get(hid)?;
                let is_child = cand.parent_id.as_deref() == Some(self_id_str.as_str())
                    || cand.co_parent_id.as_deref() == Some(self_id_str.as_str());
                let relation = if is_child { "child" } else { "disciple" };
                let heir_estate = (gross_balance * 0.5)
                    .floor()
                    .min(sim_story::succession::heir_purse_cap(cand.realm_index));
                Some(HeirCandidateDto {
                    person_id: hid.to_string(),
                    name: cand.name.clone(),
                    relation: relation.to_owned(),
                    realm_index: cand.realm_index as i32,
                    age: cand.age,
                    sect_name: sect_name(db, cand.sect_id.as_deref()),
                    estate_lt: heir_estate,
                    karma_cost: sim_story::succession::heir_karma_cost(cand.realm_index) as i32,
                })
            })
            .collect()
    } else {
        Vec::new()
    };
    let max_realm = gd.map_or(4, |d| d.realms.len().saturating_sub(1) as i64);
    let lvl_cap = gd.map_or(110_i64, sim_rules::cultivation::ladder::level_cap);
    let blocker_pid = db.ledger.player_id().or(pid);
    let no_active_blocker =
        crate::ticker::helpers::detect_blocker(session, db, blocker_pid).is_none();
    let can_retire_peacefully = !post_death
        && person.is_some_and(|p| p.alive && p.realm_index >= max_realm && p.level >= lvl_cap)
        && no_active_blocker;

    SuccessionDetailView {
        post_death,
        sandbox_active: session.playthrough_mode == "sandbox",
        person_id: pid.map(|id| id.to_string()),
        person_name: person.map_or_else(|| "Wanderer".to_owned(), |p| p.name.clone()),
        age: person.map_or(0.0, |p| p.age),
        peak_realm_index,
        death_cause: person.and_then(|p| p.death_cause.clone()),
        past_lives_count: len_u32(session.past_ties.len()),
        estate_lt: (gross_balance * 0.5).floor(),
        heirs,
        can_detach_observer: true,
        karma_total: session
            .karma
            .clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32,
        can_retire_peacefully,
        playthrough_mode: session.playthrough_mode.clone(),
    }
}

fn best_breakthrough_pill_rank(p: &sim_data::PersonRecord, db: &WorldDb, data: &GameData) -> i64 {
    let req_pill_tag = data
        .realms
        .iter()
        .nth((p.realm_index + 1).max(0) as usize)
        .and_then(|(_, _, r)| r.entry_requirement.as_ref())
        .and_then(|er| er.get("item_tag"))
        .and_then(DataVal::as_str);
    req_pill_tag
        .and_then(|req_tag| {
            db.items_by_owner(&p.id)
                .iter()
                .filter_map(|&iid| db.items.get(iid))
                .filter(|it| {
                    it.kind.as_deref() == Some("pill")
                        && !it.reserved.unwrap_or(false)
                        && !it.consigned.unwrap_or(false)
                        && crate::views::is_item_not_lost_or_destroyed(it)
                        && it.qty.unwrap_or(1.0) > 0.0
                        && super::item_template_id(it) == Some(req_tag)
                })
                .map(|it| {
                    it.quality
                        .as_ref()
                        .and_then(|v| v.as_i64().or_else(|| v.as_f64().map(|f| f as i64)))
                        .unwrap_or(0)
                        .clamp(0, 3)
                })
                .max()
        })
        .unwrap_or(-1)
}

/// Builds live [`TribulationDetailView`] using real `sim_combat::tribulation` rules,
/// wave counts, boss pool matching, reward definitions, and deterministic breakthrough odds.
#[must_use]
pub fn build_tribulation_detail(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> TribulationDetailView {
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let max_realm = gd.map_or(4, |d| d.realms.len().saturating_sub(1) as i64);
    let cur_realm = person.map_or(0, |p| p.realm_index);
    let target_realm = if cur_realm >= max_realm {
        max_realm
    } else {
        (cur_realm + 1).clamp(1, max_realm)
    };
    let target_name = realm_display_name(gd, target_realm);

    // Only map realms with an authored tribulation step (do NOT fake Golden Core waves on realms 0-1, `RC505-P1-36`).
    let step_opt = gd.and_then(|d| {
        step_for_realm(d, cur_realm).or_else(|| {
            (cur_realm >= max_realm)
                .then(|| step_by_id(d, "hoa_than_to_ascension"))
                .flatten()
        })
    });
    let pending =
        !sim_story::events::pulse::is_empty_pending_event(&session.pending_tribulation_reward);
    let pending_step_id = pending
        .then(|| json_str(Some(&session.pending_tribulation_reward), "step_id"))
        .flatten();

    let raw_last_result = person
        .and_then(|p| p.extras.get("last_tribulation_result"))
        .filter(|v| v.as_object().is_some_and(|m| !m.is_empty()));
    let last_result = raw_last_result.filter(|r| {
        let r_step = r
            .get("step_id")
            .and_then(Value::as_str)
            .filter(|s| !s.is_empty());
        if pending
            && let (Some(ps), Some(rs)) = (pending_step_id.as_deref(), r_step)
            && ps == rs
        {
            return true;
        }
        if let Some(from_r) = r
            .get("from_realm")
            .or_else(|| r.get("realm_index"))
            .and_then(Value::as_i64)
            && from_r != cur_realm
        {
            return false;
        }
        match (step_opt.as_ref(), r_step) {
            (Some(step), Some(sid)) => sid == step.id,
            (None, Some(_)) => false,
            (None, None) => pending,
            (Some(_), None) => true,
        }
    });
    let resolved_trib = pending || last_result.is_some();

    let pha_canh_count = person.map_or(0_u32, |p| {
        db.items_by_owner(&p.id)
            .iter()
            .filter_map(|&iid| db.items.get(iid))
            .filter(|it| {
                it.kind.as_deref() == Some("talisman")
                    && super::item_template_id(it) == Some("pha_canh")
                    && it.is_phu_bao != Some(true)
                    && !it.reserved.unwrap_or(false)
                    && !it.consigned.unwrap_or(false)
                    && crate::views::is_item_not_lost_or_destroyed(it)
            })
            .fold(0_u32, |acc, it| {
                let q = it.qty.unwrap_or(1.0).max(0.0).floor() as u32;
                acc.saturating_add(q)
            })
    });

    let sanitize_replay_id = |raw: Option<String>| -> Option<String> {
        let fid = raw?;
        // Never emit synthetic unstored `trib_*` IDs that 404 in `FightPlayback` (`RC5C-P1-05`).
        if fid.starts_with("trib_") {
            None
        } else {
            Some(fid)
        }
    };

    let (boss_id, boss_name, strike_waves, survival_estimate, rewards, replay_fight_id) =
        if let (Some(data), Some(step)) = (gd, step_opt.as_ref()) {
            let pool = bosses_for_step(data, &step.id);
            let pending_rewards = lifecycle_modals::extract_tribulation_rewards(
                &session.pending_tribulation_reward,
                crate::views::Lang::En,
            );
            let real_rewards: Vec<TribulationRewardDto> = if !pending_rewards.is_empty() {
                pending_rewards
            } else {
                reward_choices_from_bosses(&pool)
                    .into_iter()
                    .map(|r| TribulationRewardDto {
                        reward_id: r.reward_id,
                        title: r.label,
                        summary: r.summary,
                    })
                    .collect()
            };
            let revealed_boss_id = if resolved_trib {
                last_result.and_then(|r| {
                    json_str(Some(r), "boss_id")
                        .filter(|s| !s.is_empty())
                        .or_else(|| json_str(Some(r), "fatal_boss_id").filter(|s| !s.is_empty()))
                })
            } else {
                None
            };
            let revealed_replay_id =
                if resolved_trib {
                    sanitize_replay_id(last_result.and_then(|r| {
                        json_str(Some(r), "replay_fight_id").filter(|s| !s.is_empty())
                    }))
                } else {
                    None
                };
            let revealed_boss_name = revealed_boss_id
                .as_deref()
                .and_then(|bid| data.tribulation_bosses.get_by_key(bid))
                .map(|b| b.name.clone())
                .unwrap_or_else(|| step.name.clone());
            let est = if is_tribulation_enabled(data) && session.tribulation_enabled {
                person.map_or(0.5, |p| {
                    let sheet = super::fight::fight_compile::build_full_sheet(
                        p,
                        db,
                        data,
                        super::fight::fight_compile::CompileGraphs::default(),
                    );
                    let tal_used = p.talisman_used.unwrap_or(false)
                        || p.extras
                            .get(&format!("breakthrough_talisman_used:{}", p.realm_index))
                            .and_then(Value::as_bool)
                            == Some(true);
                    let use_pha_canh = pha_canh_count > 0 && !tal_used;
                    let best_pill_rank = best_breakthrough_pill_rank(p, db, data);
                    let bt_odds = sim_rules::cultivation::rules::breakthrough_chance(
                        p,
                        data,
                        &sheet,
                        best_pill_rank,
                        use_pha_canh,
                        0.0,
                    )
                    .total;
                    let vit_factor = p.vitality.clamp(0.1, 1.0);
                    let wave_factor =
                        1.0 / (1.0 + 0.06 * (step.wave_count.saturating_sub(1) as f64));
                    let est_raw = if cur_realm >= max_realm {
                        (0.35 + 0.55 * vit_factor * wave_factor)
                            * (1.0 - (p.tam_ma.clamp(0.0, 100.0) / 250.0))
                    } else {
                        (bt_odds * (0.65 + 0.35 * vit_factor) * wave_factor).max(bt_odds * 0.5)
                    };
                    est_raw.clamp(0.01, 0.99)
                })
            } else {
                1.0
            };
            (
                revealed_boss_id,
                revealed_boss_name,
                len_u32(step.wave_count),
                est,
                real_rewards,
                revealed_replay_id,
            )
        } else {
            let revealed_boss_id = if resolved_trib {
                last_result.and_then(|r| {
                    json_str(Some(r), "boss_id")
                        .filter(|s| !s.is_empty())
                        .or_else(|| json_str(Some(r), "fatal_boss_id").filter(|s| !s.is_empty()))
                })
            } else {
                None
            };
            let revealed_replay_id =
                if resolved_trib {
                    sanitize_replay_id(last_result.and_then(|r| {
                        json_str(Some(r), "replay_fight_id").filter(|s| !s.is_empty())
                    }))
                } else {
                    None
                };
            let est = match (gd, person) {
                (Some(data), Some(p)) if cur_realm < max_realm => {
                    let sheet = super::fight::fight_compile::build_full_sheet(
                        p,
                        db,
                        data,
                        super::fight::fight_compile::CompileGraphs::default(),
                    );
                    let best_pill_rank = best_breakthrough_pill_rank(p, db, data);
                    sim_rules::cultivation::rules::breakthrough_chance(
                        p,
                        data,
                        &sheet,
                        best_pill_rank,
                        pha_canh_count > 0 && !p.talisman_used.unwrap_or(false),
                        0.0,
                    )
                    .total
                    .clamp(0.01, 0.99)
                }
                _ => 1.0,
            };
            (
                revealed_boss_id,
                format!("{target_name} Breakthrough"),
                0,
                est,
                Vec::new(),
                revealed_replay_id,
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
        pending,
        replay_fight_id,
        rewards,
        prep_notes,
        pha_canh_count,
    }
}
