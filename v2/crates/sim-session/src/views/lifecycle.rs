//! Live read-only view builders for Title, SaveSlots, Succession, Tribulation, Codex, and PendingModal.

#[cfg(test)]
#[path = "life_dao_w13_tests.rs"]
mod life_dao_w13_tests;
#[path = "lifecycle_achievements.rs"]
pub(crate) mod lifecycle_achievements;
#[path = "lifecycle_codex.rs"]
mod lifecycle_codex;
#[path = "lifecycle_extra.rs"]
mod lifecycle_extra;
#[path = "lifecycle_karma.rs"]
mod lifecycle_karma;
#[path = "lifecycle_modals.rs"]
mod lifecycle_modals;
#[path = "lifecycle_title.rs"]
mod lifecycle_title;
#[path = "lifecycle_trib_waves.rs"]
mod lifecycle_trib_waves;

pub use lifecycle_achievements::evaluate_and_record_achievements;
pub use lifecycle_codex::{build_codex_state, build_codex_state_with_locale};
pub(crate) use lifecycle_karma::compute_fresh_karma_award;
pub use lifecycle_modals::{
    build_pending_modal, build_pending_modal_for, build_pending_modal_with_data,
    build_pending_modal_with_locale,
};
pub use lifecycle_title::{TitleStateParams, build_title_state_localized};

use serde_json::Value;
use sim_api::{
    HeirCandidateDto, SaveSlotsView, SuccessionDetailView, TitleStateView, TribulationDetailView,
    TribulationRewardDto, U64Str,
};
use sim_combat::tribulation_rules::{
    bosses_for_step, is_tribulation_enabled, reward_choices_from_bosses,
};
use sim_data::{DataVal, GameData};
use sim_state::{Holder, SessionState, WorldDb};

use super::{
    Lang, json_str, len_u32, realm_display_name, resolve_person_id,
    resolve_portrait_path_with_data, sect_name,
};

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
    build_title_state_localized(&TitleStateParams {
        year,
        season,
        seed,
        storyteller_preset,
        locale: "en",
        session,
        db,
        gd: None,
    })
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
    build_title_state_localized(&TitleStateParams {
        year,
        season,
        seed,
        storyteller_preset,
        locale: "en",
        session,
        db,
        gd,
    })
}

/// Builds live [`SaveSlotsView`] from slot metadata owned directly by `host` (`T-126`).
#[must_use]
pub fn build_save_slots_for_host(host: &crate::SimHost) -> SaveSlotsView {
    let slots = crate::lifecycle::list_memory_slots_for_host(host);
    SaveSlotsView {
        max_manual_slots: 12,
        autosave_slots: 3,
        active_seed: U64Str::from_u64(host.seed),
        slots,
    }
}

/// Builds an empty [`SaveSlotsView`] skeleton for standalone view queries without a live `SimHost`.
#[must_use]
pub fn build_save_slots(_year: i32, _season: u32, seed: u64) -> SaveSlotsView {
    SaveSlotsView {
        max_manual_slots: 12,
        autosave_slots: 3,
        active_seed: U64Str::from_u64(seed),
        slots: Vec::new(),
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
    let deferred_pid = crate::actions::observer::deferred_continue_succession_pid(session, db);
    let pid = resolve_person_id(None, session, db).or(deferred_pid);
    let person = pid.and_then(|id| db.people.get(id));
    let post_death =
        session.life_over || deferred_pid.is_some() || person.is_some_and(|p| !p.alive);
    let gross_balance = db.ledger.balance(&Holder::Player).max(0.0);
    let self_id_str = pid.map(|id| id.to_string()).unwrap_or_default();
    let known_killer = crate::ticker::helpers_state::resolve_known_killer(session, person);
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
                let (roots_label, traits, perks, dao_way) =
                    lifecycle_extra::resolve_heir_dossier(cand, gd);
                Some(HeirCandidateDto {
                    person_id: hid.to_string(),
                    name: cand.name.clone(),
                    relation: relation.to_owned(),
                    realm_index: cand.realm_index as i32,
                    age: cand.age,
                    sect_name: sect_name(db, cand.sect_id.as_deref()),
                    estate_lt: heir_estate,
                    karma_cost: sim_story::succession::heir_karma_cost(cand.realm_index) as i32,
                    sex: cand.gender.clone(),
                    portrait_path: resolve_portrait_path_with_data(cand, db, gd),
                    roots_label,
                    traits: (!traits.is_empty()).then_some(traits),
                    perks: (!perks.is_empty()).then_some(perks),
                    dao_way,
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
    let death_cause = person.and_then(|p| p.death_cause.clone());
    let ascended = death_cause
        .as_deref()
        .is_some_and(|c| c.to_ascii_lowercase().contains("ascend") || c.contains("phi_thang"))
        || session.last_death.get("ascended").and_then(Value::as_bool) == Some(true);
    let fresh_karma_breakdown = lifecycle_karma::compute_fresh_karma_breakdown(
        person,
        peak_realm_index,
        ascended,
        session,
        db,
        gd,
    );
    let (abode_place_name, abode_grade, abode_reattune_fee_lt) =
        lifecycle_extra::resolve_succession_abode_escrow(person, db);
    let person_name = person.map_or_else(|| "Wanderer".to_owned(), |p| p.name.clone());
    let age = person.map_or(0.0, |p| p.age);
    let peak_label = realm_display_name(gd, i64::from(peak_realm_index));
    let epitaph = person.map(|_| match death_cause.as_deref() {
        Some(c) if !c.trim().is_empty() => {
            format!("{person_name} · {peak_label} · {age:.0}y · {c}")
        }
        _ => format!("{person_name} · {peak_label} · {age:.0}y"),
    });
    let birth_mode = person.and_then(|p| p.birth_mode.clone());

    SuccessionDetailView {
        post_death,
        sandbox_active: crate::ticker::helpers_state::is_sandbox_authorized(session, db),
        person_id: pid.map(|id| id.to_string()),
        person_name,
        age,
        peak_realm_index,
        death_cause,
        past_lives_count: len_u32(session.past_ties.len()),
        estate_lt: (gross_balance * 0.5).floor(),
        heirs,
        can_detach_observer: !session.player_id.is_empty(),
        karma_total: session
            .karma
            .clamp(i64::from(i32::MIN), i64::from(i32::MAX)) as i32,
        can_retire_peacefully,
        playthrough_mode: session.playthrough_mode.clone(),
        fresh_karma_breakdown: (!fresh_karma_breakdown.is_empty()).then_some(fresh_karma_breakdown),
        abode_place_name,
        abode_grade,
        abode_reattune_fee_lt,
        epitaph,
        ascended: Some(ascended),
        birth_mode,
        deferred_succession_open: Some(deferred_pid.is_some()),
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
                        .max(0)
                })
                .max()
        })
        .unwrap_or(-1)
}

fn localized_realm_name(gd: Option<&GameData>, realm_index: i64, locale: &str) -> String {
    let lang = Lang::of(locale);
    if let Some(data) = gd
        && let Ok(idx) = usize::try_from(realm_index.max(0))
        && let Some((_, key, r)) = data.realms.iter().nth(idx)
    {
        if let Some(tr) = data.l10n_str(locale, "cultivation_realms", key, "name") {
            return tr.to_owned();
        }
        let static_tr = match (key, lang) {
            ("luyen_khi", Lang::En) => Some("Qi Refining"),
            ("truc_co", Lang::En) => Some("Foundation Establishment"),
            ("ket_dan", Lang::En) => Some("Core Formation"),
            ("nguyen_anh", Lang::En) => Some("Nascent Soul"),
            ("hoa_than", Lang::En) => Some("Deity Transformation"),
            ("luyen_khi", Lang::Zh) => Some("炼气"),
            ("truc_co", Lang::Zh) => Some("筑基"),
            ("ket_dan", Lang::Zh) => Some("结丹"),
            ("nguyen_anh", Lang::Zh) => Some("元婴"),
            ("hoa_than", Lang::Zh) => Some("化神"),
            _ => None,
        };
        return static_tr.map_or_else(|| r.name.clone(), str::to_owned);
    }
    realm_display_name(gd, realm_index)
}

/// Builds live [`TribulationDetailView`] using real `sim_combat::tribulation` rules,
/// wave counts, boss pool matching, reward definitions, and deterministic breakthrough odds.
#[must_use]
pub fn build_tribulation_detail(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> TribulationDetailView {
    build_tribulation_detail_localized(session, db, gd, "en")
}

/// Builds live localized [`TribulationDetailView`] across EN/VI/ZH (`RC18-5C-11`, `IC-W18-M3-07`).
#[must_use]
pub fn build_tribulation_detail_localized(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
) -> TribulationDetailView {
    build_tribulation_detail_with_graphs(
        session,
        db,
        gd,
        locale,
        super::fight::fight_compile::CompileGraphs::default(),
    )
}

/// Builds live localized [`TribulationDetailView`] reusing cached `CompileGraphs` and evaluating
/// `StatSheet` at most once (`T-125`, `RC-W3R3-04`).
#[must_use]
pub fn build_tribulation_detail_with_graphs(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
    graphs: super::fight::fight_compile::CompileGraphs<'_>,
) -> TribulationDetailView {
    build_tribulation_detail_for_host(session, db, gd, locale, graphs, None)
}

/// Host entrypoint for [`TribulationDetailView`] validating persisted `replay_fight_id` entries
/// against `SimHost::practice_fights` (`T-024`, zero 404 replay links).
#[must_use]
pub(crate) fn build_tribulation_detail_for_host(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
    graphs: super::fight::fight_compile::CompileGraphs<'_>,
    stored_replays: Option<&sim_core::OrdMap<String, sim_api::FightPlaybackView>>,
) -> TribulationDetailView {
    let lang = Lang::of(locale);
    let pid = resolve_person_id(None, session, db);
    let person = pid.and_then(|id| db.people.get(id));
    let empty_gd = GameData::empty();
    let sheet_opt = person.map(|p| {
        super::fight::fight_compile::build_full_sheet(p, db, gd.unwrap_or(&empty_gd), graphs)
    });
    let ctx = lifecycle_trib_waves::resolve_trib_step_context(session, person, gd);
    let step_opt = ctx.step_opt;
    let effective_from_realm = ctx.effective_from_realm;
    let target_realm = ctx.target_realm;
    let is_peak_realm = ctx.is_peak_realm;
    let pending = ctx.pending;
    let last_result = ctx.last_result;
    let resolved_trib = ctx.resolved_trib;
    let target_name = localized_realm_name(gd, target_realm, locale);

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

    let accept_replay_id = |fid: &str| -> bool {
        if let Some(map) = stored_replays {
            map.contains_key(fid)
        } else {
            !fid.starts_with("trib_")
        }
    };
    let sanitize_replay_id = |raw: Option<String>| -> Option<String> {
        let fid = raw?;
        // Never emit unstored synthetic `trib_*` IDs that 404 in `FightPlayback` (`RC5C-P1-05`, `T-024`).
        accept_replay_id(&fid).then_some(fid)
    };

    let (boss_id, boss_name, strike_waves, survival_estimate, rewards, replay_fight_id) =
        if let (Some(data), Some(step)) = (gd, step_opt.as_ref()) {
            let pool = bosses_for_step(data, &step.id);
            let pending_rewards = lifecycle_modals::extract_tribulation_rewards(
                &session.pending_tribulation_reward,
                Some(data),
                locale,
            );
            let real_rewards: Vec<TribulationRewardDto> = if !pending_rewards.is_empty() {
                pending_rewards
            } else {
                reward_choices_from_bosses(&pool)
                    .into_iter()
                    .map(|r| lifecycle_modals::localize_tribulation_reward_choice(&r, data, locale))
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
                .and_then(|bid| lifecycle_modals::localized_boss_name(data, bid, locale))
                .unwrap_or_else(|| lifecycle_modals::localized_step_name(data, step, locale));
            let est = if is_tribulation_enabled(data) && session.tribulation_enabled {
                match (person, sheet_opt.as_ref()) {
                    (Some(p), Some(sheet)) => {
                        let tal_used = p.talisman_used.unwrap_or(false)
                            || p.extras
                                .get(&format!("breakthrough_talisman_used:{}", p.realm_index))
                                .and_then(Value::as_bool)
                                == Some(true);
                        let best_pill_rank = best_breakthrough_pill_rank(p, db, data);
                        let use_pha_canh = best_pill_rank >= 0 && pha_canh_count > 0 && !tal_used;
                        let bt_odds = sim_rules::cultivation::rules::breakthrough_chance(
                            p,
                            data,
                            sheet,
                            best_pill_rank,
                            use_pha_canh,
                            0.0,
                        )
                        .total;
                        let vit_factor = p.vitality.clamp(0.1, 1.0);
                        let wave_factor =
                            1.0 / (1.0 + 0.06 * (step.wave_count.saturating_sub(1) as f64));
                        let est_raw = if is_peak_realm {
                            (0.35 + 0.55 * vit_factor * wave_factor)
                                * (1.0 - (p.tam_ma.clamp(0.0, 100.0) / 250.0))
                        } else {
                            (bt_odds * (0.65 + 0.35 * vit_factor) * wave_factor).max(bt_odds * 0.5)
                        };
                        est_raw.clamp(0.01, 0.99)
                    }
                    _ => 0.5,
                }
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
            let est = match (gd, person, sheet_opt.as_ref()) {
                (Some(data), Some(p), Some(sheet)) if !is_peak_realm => {
                    let best_pill_rank = best_breakthrough_pill_rank(p, db, data);
                    sim_rules::cultivation::rules::breakthrough_chance(
                        p,
                        data,
                        sheet,
                        best_pill_rank,
                        best_pill_rank >= 0
                            && pha_canh_count > 0
                            && !p.talisman_used.unwrap_or(false),
                        0.0,
                    )
                    .total
                    .clamp(0.01, 0.99)
                }
                _ => 1.0,
            };
            let default_boss_name = match lang {
                Lang::Vi => format!("Đột Phá {target_name}"),
                Lang::Zh => format!("{target_name} 突破"),
                Lang::En => format!("{target_name} Breakthrough"),
            };
            (
                revealed_boss_id,
                default_boss_name,
                0,
                est,
                Vec::new(),
                revealed_replay_id,
            )
        };

    let mut prep_notes = match lang {
        Lang::Vi => vec![
            "Trang bị phù lục hộ thân trước khi kích hoạt đột phá.".to_owned(),
            "Hạ thấp Tâm Ma bằng cách tĩnh tọa để tăng tỉ lệ sống sót.".to_owned(),
        ],
        Lang::Zh => vec![
            "突破前请先装备护身符箓。".to_owned(),
            "通过打坐静心降低心魔，以提高渡劫生还率。".to_owned(),
        ],
        Lang::En => vec![
            "Equip defensive talismans before triggering breakthrough.".to_owned(),
            "Reduce heart demon (Tâm Ma) via meditation to raise survival odds.".to_owned(),
        ],
    };
    if let Some(step) = step_opt.as_ref() {
        let step_label = gd.map_or_else(
            || step.name.clone(),
            |data| lifecycle_modals::localized_step_name(data, step, locale),
        );
        prep_notes.push(match lang {
            Lang::Vi => format!(
                "Độ kiếp '{}': {} đợt lôi kiếp, {} nhịp hồi phục giữa các đợt.",
                step_label, step.wave_count, step.rest_pulses
            ),
            Lang::Zh => format!(
                "渡劫「{}」：共 {} 波天劫，波间休整 {} 息。",
                step_label, step.wave_count, step.rest_pulses
            ),
            Lang::En => format!(
                "Step '{}': {} wave(s), {} rest pulse(s) between waves.",
                step_label, step.wave_count, step.rest_pulses
            ),
        });
    }

    let mut trib_ex =
        lifecycle_extra::resolve_tribulation_extras(lifecycle_extra::TribulationExtrasArgs {
            person,
            step_opt: step_opt.as_ref(),
            is_peak_realm,
            db,
            gd,
            lang,
            precomputed_sheet: sheet_opt.as_ref(),
            graphs,
        });
    lifecycle_trib_waves::apply_resolved_trib_sanctuary_overrides(
        &mut trib_ex,
        resolved_trib,
        is_peak_realm,
        last_result,
    );
    let burn_life_available = !pending && trib_ex.burn_life_available;
    let burn_life_combined_chance = (!pending)
        .then_some(trib_ex.burn_life_combined_chance)
        .flatten();
    let result_waves = if resolved_trib {
        lifecycle_trib_waves::parse_tribulation_result_waves(
            last_result,
            gd,
            locale,
            &accept_replay_id,
        )
    } else {
        None
    };
    let last_survived = resolved_trib
        .then(|| last_result.and_then(|r| r.get("survived").and_then(Value::as_bool)))
        .flatten();
    let fatal_wave = resolved_trib
        .then(|| {
            last_result
                .and_then(|r| r.get("fatal_wave").and_then(Value::as_u64))
                .filter(|&w| w > 0)
                .map(|w| w as u32)
        })
        .flatten();
    let fatal_boss_id = resolved_trib
        .then(|| {
            last_result
                .and_then(|r| json_str(Some(r), "fatal_boss_id"))
                .filter(|s| !s.is_empty())
        })
        .flatten();
    let ascended = person.is_some_and(|p| {
        p.extras.get("ascended").and_then(Value::as_bool) == Some(true)
            || p.extras.get("ending_kind").and_then(Value::as_str) == Some("ascension")
    });
    let last_fatal = resolved_trib.then(|| {
        last_survived == Some(false)
            || fatal_wave.is_some()
            || (last_survived.is_none()
                && !ascended
                && session.life_over
                && person.is_some_and(|p| !p.alive))
    });

    TribulationDetailView {
        person_id: pid.map(|id| id.to_string()),
        current_realm_index: effective_from_realm as i32,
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
        burn_life_available,
        vitality: trib_ex.vitality,
        hp_cur: trib_ex.hp_cur,
        hp_max: trib_ex.hp_max,
        suppressed_heal_sources: Some(trib_ex.suppressed_heal_sources),
        rest_pulses: Some(trib_ex.rest_pulses),
        base_rest_pulses: Some(trib_ex.base_rest_pulses),
        bonus_rest_pulses: Some(trib_ex.bonus_rest_pulses),
        pavilion_label: trib_ex.pavilion_label,
        pavilion_fee_lt: trib_ex.pavilion_fee_lt,
        protector_name: trib_ex.protector_name,
        projected_fail_tam_ma: trib_ex.projected_fail_tam_ma,
        place_tags: (!trib_ex.place_tags.is_empty()).then_some(trib_ex.place_tags),
        sanctuary_prep_mult: Some(trib_ex.sanctuary_prep_mult),
        sanctuary_fee_lt: Some(trib_ex.sanctuary_fee_lt),
        is_peak_realm: Some(is_peak_realm),
        sanctuary_affordable: Some(trib_ex.sanctuary_affordable),
        pavilion_affordable: trib_ex.pavilion_affordable,
        pavilion_backlash_mult: trib_ex.pavilion_backlash_mult,
        protector_tu_vi_loss_mult: trib_ex.protector_tu_vi_loss_mult,
        protector_tam_ma_gain_mult: trib_ex.protector_tam_ma_gain_mult,
        backlash_after_fail: trib_ex.backlash_after_fail,
        projected_fail_tam_ma_gain: trib_ex.projected_fail_tam_ma_gain,
        burn_life_combined_chance,
        result_waves,
        last_survived,
        last_fatal,
        fatal_wave,
        fatal_boss_id,
    }
}

/// Host wrapper around [`build_pending_modal_for`] that surfaces transient reload `resumed`
/// state on [`sim_api::PendingModalPayload::PerkPicker`] without mutating hashed `SessionState`
/// (`RC-W1E-07`).
#[must_use]
pub(crate) fn build_pending_modal_for_host(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
    locale: &str,
    observer_mode: bool,
    perk_resumed_from_load: bool,
    stored_replays: Option<lifecycle_modals::StoredReplays<'_>>,
) -> sim_api::PendingModalView {
    let mut view = lifecycle_modals::build_pending_modal_with_replays(
        session,
        db,
        gd,
        locale,
        observer_mode,
        stored_replays,
    );
    if perk_resumed_from_load
        && let sim_api::PendingModalPayload::PerkPicker { resumed, .. } = &mut view.payload
    {
        *resumed = Some(true);
    }
    view
}
