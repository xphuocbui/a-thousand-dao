//! Live read-only view builders for Title, SaveSlots, Succession, Tribulation, Codex, and PendingModal.

use serde_json::Value;
use sim_api::{
    CodexEntryDto, CodexStateView, HeirCandidateDto, OriginOptionDto, PastLifeDto,
    PendingChoiceDto, PendingModalPayload, PendingModalView, PerkOfferDto, RootOptionDto,
    SaveSlotDto, SaveSlotsView, StorytellerPresetDto, SuccessionDetailView, TitleStateView,
    TribulationDetailView, TribulationRewardDto, U64Str,
};
use sim_core::PersonId;
use sim_data::GameData;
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
    let has_active_world = !db.people.is_empty();
    let active_player_name = session
        .player_id
        .parse::<PersonId>()
        .ok()
        .and_then(|pid| db.people.get(pid))
        .map(|p| p.name.clone());

    let origins = vec![
        OriginOptionDto {
            origin_id: "wandering_scholar".to_owned(),
            name: "Wandering Scholar".to_owned(),
            summary: "A literate seeker arriving with modest stones and sharp insight.".to_owned(),
            unlocked: true,
            root_hint: Some("balanced".to_owned()),
        },
        OriginOptionDto {
            origin_id: "sect_orphan".to_owned(),
            name: "Sect Orphan".to_owned(),
            summary: "Raised near a mountain gate with early access to outer manuals.".to_owned(),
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
    ];

    let roots = vec![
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
    ];

    let storyteller_presets = vec![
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
            summary: "Frequent wars, rising hegemons, and sudden tribulation storms.".to_owned(),
        },
    ];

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

/// Builds live [`TribulationDetailView`] from player realm and `GameData`.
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

    let (boss_id, boss_name, strike_waves) = gd
        .and_then(|d| {
            d.tribulation_bosses
                .iter()
                .nth(target_realm.saturating_sub(1) as usize)
        })
        .map_or_else(
            || (None, format!("{target_name} Heavenly Tribulation"), 3_u32),
            |(_, key, b)| {
                (
                    Some(key.to_owned()),
                    b.name.clone(),
                    (target_realm as u32).saturating_add(2),
                )
            },
        );

    let vitality = person.map_or(1.0, |p| p.vitality.clamp(0.0, 1.0));
    let tam_ma_pen = person.map_or(0.0, |p| (p.tam_ma / 200.0).clamp(0.0, 0.35));
    let survival_estimate = (0.35 + vitality * 0.45 - tam_ma_pen).clamp(0.05, 0.98);

    let rewards = vec![
        TribulationRewardDto {
            reward_id: "dao_foundation".to_owned(),
            title: "Tempered Foundation".to_owned(),
            summary: "Stabilize meridian purity and boost future breakthrough odds.".to_owned(),
        },
        TribulationRewardDto {
            reward_id: "thunder_marrow".to_owned(),
            title: "Thunder Marrow".to_owned(),
            summary: "Increase vitality reserve and tribulation resistance.".to_owned(),
        },
        TribulationRewardDto {
            reward_id: "heavenly_insight".to_owned(),
            title: "Heavenly Insight".to_owned(),
            summary: "Gain extra Dao Do comprehension points.".to_owned(),
        },
    ];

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
        prep_notes: vec![
            "Equip defensive talismans before triggering breakthrough.".to_owned(),
            "Reduce heart demon (tam_ma) via meditation to raise survival odds.".to_owned(),
        ],
    }
}

/// Builds live [`CodexStateView`] backed by `GameData`, `WorldDb`, and `SessionState::past_lives`.
#[must_use]
pub fn build_codex_state(
    session: &SessionState,
    db: &WorldDb,
    gd: Option<&GameData>,
) -> CodexStateView {
    let books = vec![
        "realms",
        "traits",
        "glossary",
        "techniques",
        "artifacts",
        "formations",
        "talismans",
        "beasts",
        "sects",
        "legends",
    ]
    .into_iter()
    .map(str::to_owned)
    .collect();

    let mut entries = Vec::new();
    if let Some(data) = gd {
        for (_, key, r) in data.realms.iter() {
            entries.push(CodexEntryDto {
                entry_id: format!("realm:{key}"),
                book: "realms".to_owned(),
                title: r.name.clone(),
                summary: format!("Lifespan base {}", r.lifespan),
                state: "known".to_owned(),
            });
        }
        for (_, key, t) in data.traits.iter().take(40) {
            entries.push(CodexEntryDto {
                entry_id: format!("trait:{key}"),
                book: "traits".to_owned(),
                title: t.name.clone(),
                summary: format!("Category: {}", t.category),
                state: "seen".to_owned(),
            });
        }
        for (_, key, g) in data.glossary.iter().take(40) {
            entries.push(CodexEntryDto {
                entry_id: format!("glossary:{key}"),
                book: "glossary".to_owned(),
                title: g.en.clone(),
                summary: if g.context_notes.is_empty() {
                    g.en_rich_format.clone()
                } else {
                    g.context_notes.clone()
                },
                state: "known".to_owned(),
            });
        }
    }
    for (_, s) in db.sects.iter().take(20) {
        entries.push(CodexEntryDto {
            entry_id: format!("sect:{}", s.id),
            book: "sects".to_owned(),
            title: s.name.clone(),
            summary: s.alignment.clone().unwrap_or_else(|| "neutral".to_owned()),
            state: "known".to_owned(),
        });
    }

    let past_lives: Vec<PastLifeDto> = session
        .past_ties
        .iter()
        .enumerate()
        .map(|(idx, val)| PastLifeDto {
            life_number: (idx + 1) as u32,
            name: json_str(Some(val), "name").unwrap_or_else(|| format!("Life {}", idx + 1)),
            origin_id: json_str(Some(val), "origin").unwrap_or_else(|| "wanderer".to_owned()),
            peak_realm: json_str(Some(val), "realm").unwrap_or_else(|| "Qi Refining".to_owned()),
            years_lived: val.get("age").and_then(Value::as_f64).unwrap_or(0.0),
            ending: json_str(Some(val), "death_cause").unwrap_or_else(|| "Recorded".to_owned()),
        })
        .collect();

    let total_count = len_u32(entries.len());
    let discovered_count = len_u32(entries.iter().filter(|e| e.state != "unknown").count());

    CodexStateView {
        books,
        discovered_count,
        total_count,
        achievements: if db.living().len() >= 5_000 {
            vec!["Living Continent".to_owned()]
        } else {
            Vec::new()
        },
        unlocked_origins: vec![
            "wandering_scholar".to_owned(),
            "sect_orphan".to_owned(),
            "fallen_heir".to_owned(),
        ],
        entries,
        past_lives,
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
