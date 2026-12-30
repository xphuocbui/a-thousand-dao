//! Wave 16 Sub-Lane `1A` contract & regression tests for `sim-api`:
//! `RC16-1A-P1-03`, `RC16-1A-P1-05`, `RC16-1A-P2-01`, `RC16-1A-P2-02`, `RC16-1A-P2-08`,
//! `RC16-1A-P3-02..05`, and locked interface contracts `IC-W16-M1-01..05, 09, 10, 12, 13`.

use super::tests::{MiniVal, export_ts_string, from_mini, to_mini};
use super::*;
use crate::audio_cue::AudioCue;
use crate::command::Command;
use crate::frontend_block::AutoPauseConfig;
use crate::settings::{SettingsPatch, SettingsView};
use crate::view_character::{CharacterView, ItemCardDto, PlainArtEntryDto, StatSheetRowDto};
use crate::view_craft_abode::{
    AbodeDetailView, AbodeWorkDto, AuctionDetailView, BarterDetailView, DiscoveryClueDto,
    EconomyDetailView, PlaceDetailView, RefiningDetailView, RefiningItemDto, TalismanDetailView,
    TalismanItemDto, TalismanPatternDto,
};
use crate::view_dao::{DaoDoTopologyView, DaoDoView};
use crate::view_fight::{FormationBoardView, LogRowDto, PrepChoiceDto};
use crate::view_lifecycle::{
    CodexAchievementDto, CodexStateView, HeirCandidateDto, TribulationDetailView,
};
use crate::view_observer_god::{
    CharacterFinderRowDto, GodModeStateView, ObserverDashboardView, ObserverPauseEventDto,
    ObserverWatchEntryDto,
};
use crate::view_story::TieRowDto;
use crate::view_world::{
    GreatProjectSummaryDto, MarketView, ProvinceBuildableDto, ProvinceDetailView, RankingRowDto,
    SectView, SectWorkDto,
};

fn assert_all_floats_finite(val: &MiniVal) {
    match val {
        MiniVal::Float(f) => {
            assert!(f.is_finite(), "non-finite float emitted on wire: {f}");
            assert!(
                !(*f == 0.0 && f.is_sign_negative()),
                "negative zero emitted on wire"
            );
        }
        MiniVal::Seq(items) => {
            for item in items {
                assert_all_floats_finite(item);
            }
        }
        MiniVal::Map(entries) => {
            for (_, v) in entries {
                assert_all_floats_finite(v);
            }
        }
        _ => {}
    }
}

/// Extracts top-level keys of a named nested JSON object block in a well-formatted asset JSON file
/// without requiring `serde_json` in `sim-api`.
fn extract_object_keys_after(src: &str, marker: &str) -> Vec<String> {
    let start = src
        .find(marker)
        .unwrap_or_else(|| panic!("marker '{marker}' not found"));
    let brace_open = src[start..]
        .find('{')
        .map(|i| start + i)
        .expect("opening brace");
    let bytes = src.as_bytes();
    let mut depth = 0i32;
    let mut i = brace_open;
    let mut in_str = false;
    let mut escape = false;
    let mut keys = Vec::new();
    while i < bytes.len() {
        let b = bytes[i];
        if in_str {
            if escape {
                escape = false;
            } else if b == b'\\' {
                escape = true;
            } else if b == b'"' {
                in_str = false;
            }
            i += 1;
            continue;
        }
        match b {
            b'"' => {
                if depth == 1 {
                    let k_start = i + 1;
                    i += 1;
                    while i < bytes.len() && bytes[i] != b'"' {
                        if bytes[i] == b'\\' {
                            i += 1;
                        }
                        i += 1;
                    }
                    let key = &src[k_start..i];
                    let mut j = i + 1;
                    while j < bytes.len() && bytes[j].is_ascii_whitespace() {
                        j += 1;
                    }
                    if j < bytes.len() && bytes[j] == b':' {
                        keys.push(key.to_owned());
                    }
                    i += 1;
                    continue;
                }
                in_str = true;
            }
            b'{' => depth += 1,
            b'}' => {
                depth -= 1;
                if depth == 0 {
                    break;
                }
            }
            _ => {}
        }
        i += 1;
    }
    keys
}

#[test]
fn rc16_1a_p1_03_codex_achievements_portraits_province_sect_and_observer_contracts() {
    // IC-W16-M1-09: CodexStateView.achievement_rows legacy default & round-trip.
    let legacy_codex = MiniVal::Map(vec![
        ("books".to_owned(), MiniVal::Seq(Vec::new())),
        ("discovered_count".to_owned(), MiniVal::Uint(10)),
        ("total_count".to_owned(), MiniVal::Uint(100)),
        ("achievements".to_owned(), MiniVal::Seq(Vec::new())),
        ("unlocked_origins".to_owned(), MiniVal::Seq(Vec::new())),
        ("entries".to_owned(), MiniVal::Seq(Vec::new())),
        ("past_lives".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let mut codex: CodexStateView = from_mini(legacy_codex);
    assert!(codex.achievement_rows.is_empty());
    codex.achievement_rows = vec![
        CodexAchievementDto {
            id: "first_breakthrough".to_owned(),
            name: "Đột Phá Đầu Tiên".to_owned(),
            unlocked: true,
            category: None,
            desc: None,
            earned_meta: None,
            requires_one_life: None,
            requires_tribulation: None,
        },
        CodexAchievementDto {
            id: "immortal_ascension".to_owned(),
            name: "Phi Thăng".to_owned(),
            unlocked: false,
            category: None,
            desc: None,
            earned_meta: None,
            requires_one_life: None,
            requires_tribulation: None,
        },
    ];
    let codex_rt: CodexStateView = from_mini(to_mini(&codex));
    assert_eq!(codex_rt, codex);
    assert_eq!(codex_rt.achievement_rows[0].id, "first_breakthrough");
    assert!(codex_rt.achievement_rows[0].unlocked);
    assert!(!codex_rt.achievement_rows[1].unlocked);

    // IC-W16-M1-10(a): sex + portrait_path on all 5 person DTOs.
    let legacy_char = MiniVal::Map(vec![
        ("person_id".to_owned(), MiniVal::Str("p1".to_owned())),
        ("name".to_owned(), MiniVal::Str("Han Li".to_owned())),
        ("nickname".to_owned(), MiniVal::Null),
        ("is_player".to_owned(), MiniVal::Bool(true)),
        ("alive".to_owned(), MiniVal::Bool(true)),
        ("age".to_owned(), MiniVal::Float(18.0)),
        ("lifespan_max".to_owned(), MiniVal::Float(120.0)),
        ("realm_index".to_owned(), MiniVal::Int(0)),
        ("realm_name".to_owned(), MiniVal::Str("Qi".to_owned())),
        ("stage".to_owned(), MiniVal::Int(0)),
        ("level".to_owned(), MiniVal::Int(1)),
        ("tu_vi".to_owned(), MiniVal::Float(0.0)),
        ("dan_doc".to_owned(), MiniVal::Float(0.0)),
        ("tam_ma".to_owned(), MiniVal::Float(0.0)),
        ("sect_id".to_owned(), MiniVal::Null),
        ("sect_name".to_owned(), MiniVal::Null),
        ("sect_rank".to_owned(), MiniVal::Null),
        ("location_id".to_owned(), MiniVal::Null),
        ("location_name".to_owned(), MiniVal::Null),
        ("balance_lt".to_owned(), MiniVal::Float(10.0)),
        ("combat_rating".to_owned(), MiniVal::Null),
        ("stats".to_owned(), MiniVal::Seq(Vec::new())),
        ("cong_phap".to_owned(), MiniVal::Seq(Vec::new())),
        ("gear".to_owned(), MiniVal::Seq(Vec::new())),
        ("traits".to_owned(), MiniVal::Seq(Vec::new())),
        ("ties".to_owned(), MiniVal::Seq(Vec::new())),
        (
            "formation".to_owned(),
            MiniVal::Map(vec![
                ("preset_slot".to_owned(), MiniVal::Str("default".to_owned())),
                ("diagram_id".to_owned(), MiniVal::Null),
                ("diagram_name".to_owned(), MiniVal::Str(String::new())),
                ("slotted_arts".to_owned(), MiniVal::Uint(0)),
            ]),
        ),
    ]);
    let mut ch: CharacterView = from_mini(legacy_char);
    assert_eq!(ch.sex, None);
    assert_eq!(ch.portrait_path, None);
    assert!(ch.plain_arts.is_empty());
    assert!(ch.qualified_variant_elems.is_empty());
    ch.sex = Some("male".to_owned());
    ch.portrait_path = Some("portraits/p1.webp".to_owned());
    ch.plain_arts = vec![PlainArtEntryDto {
        art_id: "sword_slash".to_owned(),
        name: "Sword Slash".to_owned(),
    }];
    ch.qualified_variant_elems = vec!["bang".to_owned()];
    assert_eq!(from_mini::<CharacterView>(to_mini(&ch)), ch);

    let legacy_finder = MiniVal::Map(vec![
        ("person_id".to_owned(), MiniVal::Str("p2".to_owned())),
        ("name".to_owned(), MiniVal::Str("Lin".to_owned())),
        ("realm_index".to_owned(), MiniVal::Int(1)),
        ("stage".to_owned(), MiniVal::Int(1)),
        ("age".to_owned(), MiniVal::Float(42.0)),
        ("alive".to_owned(), MiniVal::Bool(true)),
        ("sect_id".to_owned(), MiniVal::Null),
        ("sect_name".to_owned(), MiniVal::Null),
        ("location_id".to_owned(), MiniVal::Null),
        ("rating".to_owned(), MiniVal::Null),
    ]);
    let mut cf: CharacterFinderRowDto = from_mini(legacy_finder);
    assert_eq!((&cf.sex, &cf.portrait_path), (&None, &None));
    cf.sex = Some("female".to_owned());
    cf.portrait_path = Some("portraits/p2.webp".to_owned());
    assert_eq!(from_mini::<CharacterFinderRowDto>(to_mini(&cf)), cf);

    let legacy_tie = MiniVal::Map(vec![
        ("tie_id".to_owned(), MiniVal::Str("t1".to_owned())),
        ("target_id".to_owned(), MiniVal::Str("p3".to_owned())),
        (
            "target_name".to_owned(),
            MiniVal::Str("Disciple".to_owned()),
        ),
        ("target_realm_index".to_owned(), MiniVal::Int(0)),
        ("category".to_owned(), MiniVal::Str("master".to_owned())),
        ("pinned".to_owned(), MiniVal::Bool(true)),
        ("label".to_owned(), MiniVal::Str("Su Do".to_owned())),
        ("affinity".to_owned(), MiniVal::Float(60.0)),
        ("feud_score".to_owned(), MiniVal::Float(0.0)),
        ("debt_lt".to_owned(), MiniVal::Float(0.0)),
        ("alive".to_owned(), MiniVal::Bool(true)),
    ]);
    let mut tie: TieRowDto = from_mini(legacy_tie);
    assert!(!tie.colocated);
    assert_eq!((&tie.sex, &tie.portrait_path), (&None, &None));
    tie.colocated = true;
    tie.sex = Some("female".to_owned());
    tie.portrait_path = Some("portraits/p3.webp".to_owned());
    assert_eq!(from_mini::<TieRowDto>(to_mini(&tie)), tie);

    let legacy_rank = MiniVal::Map(vec![
        ("rank".to_owned(), MiniVal::Uint(1)),
        ("person_id".to_owned(), MiniVal::Str("p4".to_owned())),
        ("name".to_owned(), MiniVal::Str("Elder".to_owned())),
        ("sect_id".to_owned(), MiniVal::Null),
        ("sect_name".to_owned(), MiniVal::Null),
        ("realm_index".to_owned(), MiniVal::Int(4)),
        ("level".to_owned(), MiniVal::Int(105)),
        ("rating".to_owned(), MiniVal::Float(2500.0)),
        ("prev_rating".to_owned(), MiniVal::Null),
        ("matches".to_owned(), MiniVal::Uint(12)),
    ]);
    let mut rk: RankingRowDto = from_mini(legacy_rank);
    assert_eq!((&rk.sex, &rk.portrait_path), (&None, &None));
    rk.sex = Some("male".to_owned());
    rk.portrait_path = Some("portraits/p4.webp".to_owned());
    assert_eq!(from_mini::<RankingRowDto>(to_mini(&rk)), rk);

    let legacy_heir = MiniVal::Map(vec![
        ("person_id".to_owned(), MiniVal::Str("p5".to_owned())),
        ("name".to_owned(), MiniVal::Str("Heir".to_owned())),
        ("relation".to_owned(), MiniVal::Str("child".to_owned())),
        ("realm_index".to_owned(), MiniVal::Int(1)),
        ("age".to_owned(), MiniVal::Float(24.0)),
        ("sect_name".to_owned(), MiniVal::Null),
        ("estate_lt".to_owned(), MiniVal::Float(500.0)),
    ]);
    let mut heir: HeirCandidateDto = from_mini(legacy_heir);
    assert_eq!((&heir.sex, &heir.portrait_path), (&None, &None));
    heir.sex = Some("female".to_owned());
    heir.portrait_path = Some("portraits/p5.webp".to_owned());
    assert_eq!(from_mini::<HeirCandidateDto>(to_mini(&heir)), heir);

    // IC-W16-M1-10(b): ProvinceDetailView buildable_kinds + slots_used/slots_cap + finite cost_lt.
    let mut bld = ProvinceBuildableDto {
        id: "market_hall".to_owned(),
        name: "Market Hall".to_owned(),
        cost_lt: f64::INFINITY,
        prereq: Some("road_post".to_owned()),
        prereq_met: true,
        can_build: true,
    };
    let bld_wire = to_mini(&bld);
    assert_all_floats_finite(&bld_wire);
    assert_eq!(from_mini::<ProvinceBuildableDto>(bld_wire).cost_lt, 0.0);
    bld.cost_lt = 320.0;
    let legacy_prov = MiniVal::Map(vec![
        ("province_id".to_owned(), MiniVal::Str("v1".to_owned())),
        ("name".to_owned(), MiniVal::Str("Prov".to_owned())),
        ("region_id".to_owned(), MiniVal::Str("r1".to_owned())),
        ("owner_sect_id".to_owned(), MiniVal::Null),
        ("owner_sect_name".to_owned(), MiniVal::Null),
        ("seat_place_id".to_owned(), MiniVal::Null),
        ("seat_tile".to_owned(), MiniVal::Null),
        ("population".to_owned(), MiniVal::Float(1000.0)),
        ("tax_base".to_owned(), MiniVal::Float(200.0)),
        ("infra".to_owned(), MiniVal::Float(1.0)),
        ("places".to_owned(), MiniVal::Seq(Vec::new())),
        ("buildings".to_owned(), MiniVal::Seq(Vec::new())),
        ("great_projects".to_owned(), MiniVal::Seq(Vec::new())),
        ("breakdowns".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let mut prov: ProvinceDetailView = from_mini(legacy_prov);
    assert!(prov.buildable_kinds.is_empty());
    assert_eq!((prov.slots_used, prov.slots_cap), (0, 0));
    prov.buildable_kinds = vec![bld];
    prov.slots_used = 2;
    prov.slots_cap = 5;
    assert_eq!(from_mini::<ProvinceDetailView>(to_mini(&prov)), prov);

    // IC-W16-M1-10(c): SectView sovereign priority fields.
    let legacy_sect = MiniVal::Map(vec![
        ("sect_id".to_owned(), MiniVal::Str("s1".to_owned())),
        ("key".to_owned(), MiniVal::Str("thien_xu".to_owned())),
        ("name".to_owned(), MiniVal::Str("Thien Xu".to_owned())),
        ("sect_kind".to_owned(), MiniVal::Str("great".to_owned())),
        ("status".to_owned(), MiniVal::Str("active".to_owned())),
        ("alignment".to_owned(), MiniVal::Str("righteous".to_owned())),
        ("leader_id".to_owned(), MiniVal::Null),
        ("leader_name".to_owned(), MiniVal::Null),
        ("hq_place_id".to_owned(), MiniVal::Null),
        ("treasury_lt".to_owned(), MiniVal::Float(1000.0)),
        ("gross_income_lt".to_owned(), MiniVal::Float(100.0)),
        ("member_count".to_owned(), MiniVal::Uint(20)),
        ("capacity".to_owned(), MiniVal::Float(50.0)),
        ("hegemony_rank".to_owned(), MiniVal::Int(1)),
        ("diplomacy".to_owned(), MiniVal::Seq(Vec::new())),
        ("members".to_owned(), MiniVal::Seq(Vec::new())),
        ("works".to_owned(), MiniVal::Seq(Vec::new())),
        ("levers".to_owned(), MiniVal::Seq(Vec::new())),
        ("player_is_member".to_owned(), MiniVal::Bool(true)),
    ]);
    let mut sect: SectView = from_mini(legacy_sect);
    assert_eq!(sect.pinned_wonder_id, None);
    assert_eq!(sect.pinned_work_key, None);
    assert!(sect.pinnable_wonders.is_empty());
    sect.pinned_wonder_id = Some("l10".to_owned());
    sect.pinned_work_key = Some("dan_lo".to_owned());
    sect.pinnable_wonders = vec![SectWorkDto {
        id: "l10".to_owned(),
        label: "Grand Kiln".to_owned(),
        saved_lt: 100.0,
        due_lt: 500.0,
    }];
    assert_eq!(from_mini::<SectView>(to_mini(&sect)), sect);

    // IC-W16-M1-10(d): ObserverDashboardView + ObserverWatchEntryDto.
    let legacy_watch = MiniVal::Map(vec![
        ("target_id".to_owned(), MiniVal::Str("p1".to_owned())),
        ("target_kind".to_owned(), MiniVal::Str("person".to_owned())),
        ("label".to_owned(), MiniVal::Str("Hero".to_owned())),
        ("detail".to_owned(), MiniVal::Str("Alive".to_owned())),
    ]);
    let mut watch: ObserverWatchEntryDto = from_mini(legacy_watch);
    assert_eq!(
        (
            watch.alive,
            watch.star_level,
            &watch.portrait_path,
            &watch.place_id
        ),
        (None, None, &None, &None)
    );
    watch.alive = Some(true);
    watch.star_level = Some(2);
    watch.portrait_path = Some("portraits/p1.webp".to_owned());
    watch.place_id = Some("l5".to_owned());
    assert_eq!(from_mini::<ObserverWatchEntryDto>(to_mini(&watch)), watch);

    let legacy_obs = MiniVal::Map(vec![
        ("observer_mode".to_owned(), MiniVal::Bool(true)),
        ("year".to_owned(), MiniVal::Int(200)),
        ("season".to_owned(), MiniVal::Uint(1)),
        (
            "storyteller_preset".to_owned(),
            MiniVal::Str("story".to_owned()),
        ),
        ("living_count".to_owned(), MiniVal::Uint(100)),
        ("watched".to_owned(), MiniVal::Seq(Vec::new())),
        ("pinned_replays".to_owned(), MiniVal::Seq(Vec::new())),
        ("recent_headlines".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let mut obs: ObserverDashboardView = from_mini(legacy_obs);
    assert_eq!(
        (
            obs.active_war_count,
            obs.active_drama_count,
            obs.active_market_count
        ),
        (0, 0, 0)
    );
    obs.active_war_count = 3;
    obs.active_drama_count = 14;
    obs.active_market_count = 20;
    obs.watched = vec![watch];
    assert_eq!(from_mini::<ObserverDashboardView>(to_mini(&obs)), obs);
}

#[test]
fn rc16_1a_p1_05_audio_cue_roundtrip_and_live_audio_config_parity() {
    let ui = AudioCue::UiClick {
        cue_id: "button_click".to_owned(),
    };
    let sfx = AudioCue::Sfx {
        cue_id: "turn_settle".to_owned(),
    };
    let season = AudioCue::SeasonAdvance { season: 2 };
    assert_eq!(from_mini::<AudioCue>(to_mini(&ui)), ui);
    assert_eq!(from_mini::<AudioCue>(to_mini(&sfx)), sfx);
    assert_eq!(from_mini::<AudioCue>(to_mini(&season)), season);
    assert!(ui.is_known_cue() && sfx.is_known_cue() && season.is_known_cue());

    // Invalid legacy literals must return false from is_known_cue().
    for legacy_bad in ["ui_confirm", "year_chime", "life_end_bell", "blocker_alert"] {
        let bad_ui = AudioCue::UiClick {
            cue_id: legacy_bad.to_owned(),
        };
        let bad_sfx = AudioCue::Sfx {
            cue_id: legacy_bad.to_owned(),
        };
        assert!(!bad_ui.is_known_cue(), "legacy '{legacy_bad}' must fail UI");
        assert!(
            !bad_sfx.is_known_cue(),
            "legacy '{legacy_bad}' must fail SFX"
        );
    }

    // Verify 100% of VALID_UI_CUES and VALID_SFX_CUES exist verbatim in live audio_config.json.
    let raw = include_str!("../../../../assets/data/audio_config.json");
    let sfx_pos = raw.find("\"sfx\"").expect("sfx section");
    let ui_pos = raw.find("\"ui\"").expect("ui section");
    let live_sfx_keys = extract_object_keys_after(&raw[sfx_pos..ui_pos], "\"cues\"");
    let live_ui_keys = extract_object_keys_after(&raw[ui_pos..], "\"cues\"");

    for &cue in AudioCue::VALID_UI_CUES {
        assert!(
            live_ui_keys.iter().any(|k| k == cue),
            "VALID_UI_CUES entry '{cue}' missing in audio_config.json"
        );
    }
    for &cue in AudioCue::VALID_SFX_CUES {
        assert!(
            live_sfx_keys.iter().any(|k| k == cue),
            "VALID_SFX_CUES entry '{cue}' missing in audio_config.json"
        );
    }
    assert_eq!(AudioCue::VALID_UI_CUES.len(), live_ui_keys.len());
    assert_eq!(AudioCue::VALID_SFX_CUES.len(), live_sfx_keys.len());

    let ts = export_ts_string::<AudioCue>();
    assert!(ts.contains("\"sfx\""));
    assert!(ts.contains("\"ui_click\""));
    assert!(ts.contains("\"season_advance\""));
}

#[test]
fn rc16_1a_p2_02_and_ic_w16_m1_05_auto_pause_story_default_and_pause_events() {
    let def = AutoPauseConfig::default();
    assert_eq!(def.preset, "story");
    assert!(!def.world_catastrophe_or_cycle);

    // Cross-check all 17 trigger booleans against live assets/data/observer_mode.json["presets"]["story"].
    let raw = include_str!("../../../../assets/data/observer_mode.json");
    let presets_pos = raw.find("\"presets\"").expect("presets");
    let story_pos = raw[presets_pos..].find("\"story\"").expect("story") + presets_pos;
    let story_end = raw[story_pos..].find('}').expect("story end") + story_pos;
    let story_block = &raw[story_pos..=story_end];

    let expected_pairs = [
        ("watched_npc_death", def.watched_npc_death),
        ("watched_npc_duel", def.watched_npc_duel),
        (
            "world_realm_ascension_hoa_than_plus",
            def.world_realm_ascension_hoa_than_plus,
        ),
        ("watched_sect_war_or_treaty", def.watched_sect_war_or_treaty),
        (
            "watched_sect_succession_or_rebellion",
            def.watched_sect_succession_or_rebellion,
        ),
        ("world_catastrophe_or_cycle", def.world_catastrophe_or_cycle),
        ("watched_betrayal", def.watched_betrayal),
        ("watched_npc_arc_climax", def.watched_npc_arc_climax),
        ("watched_milestone", def.watched_milestone),
        (
            "watched_npc_realm_breakthrough",
            def.watched_npc_realm_breakthrough,
        ),
        ("watched_npc_major_bond", def.watched_npc_major_bond),
        ("watched_arc_stage_advance", def.watched_arc_stage_advance),
        (
            "world_artifact_forged_or_claimed",
            def.world_artifact_forged_or_claimed,
        ),
        ("world_era_change", def.world_era_change),
        ("run_until_target_reached", def.run_until_target_reached),
        ("era_shift", def.era_shift),
        ("great_power_shift", def.great_power_shift),
    ];
    for (k, val) in expected_pairs {
        let needle = format!("\"{k}\": {val}");
        assert!(
            story_block.contains(&needle),
            "AutoPauseConfig::default().{k}={val} disagrees with observer_mode.json presets.story"
        );
    }

    // Reply::SeasonReport backward compat without observer_pause_events + round-trip with event.
    let legacy_sr = MiniVal::Map(vec![
        ("kind".to_owned(), MiniVal::Str("season_report".to_owned())),
        ("year".to_owned(), MiniVal::Int(200)),
        ("season".to_owned(), MiniVal::Uint(1)),
        ("rng_state".to_owned(), MiniVal::Str("1".to_owned())),
        ("state_hash".to_owned(), MiniVal::Str("2".to_owned())),
        ("money_gap".to_owned(), MiniVal::Float(0.0)),
        ("blocker".to_owned(), MiniVal::Null),
        ("highlights".to_owned(), MiniVal::Seq(Vec::new())),
        ("audio_cues".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let decoded: Reply = from_mini(legacy_sr);
    assert!(matches!(
        decoded,
        Reply::SeasonReport {
            ref observer_pause_events,
            ..
        } if observer_pause_events.is_empty()
    ));

    let ev = ObserverPauseEventDto {
        id: "pe1".to_owned(),
        trigger_key: "watched_npc_duel".to_owned(),
        headline: "Duel erupted".to_owned(),
        is_duel: true,
        spoiler_text: Some("A beat B".to_owned()),
        replay_id: Some("f9".to_owned()),
        entity_id: Some("p1".to_owned()),
        entity_kind: Some("person".to_owned()),
        detail: None,
        category_label: None,
        linked_duel_id: None,
        actor_portrait_url: None,
        actor_dead: None,
        tile: None,
        run_until_reason: None,
        followup_bypass: None,
        vip_priority: None,
        min_realtime_gap_ms: None,
        arc_id: None,
    };
    let report = Reply::SeasonReport {
        year: 201,
        season: 2,
        rng_state: U64Str::from_u64(1),
        state_hash: U64Str::from_u64(2),
        money_gap: f64::NAN,
        blocker: None,
        highlights: Vec::new(),
        audio_cues: Vec::new(),
        observer_pause_events: vec![ev.clone()],
        turn_receipt: None,
        craft_outcome: None,
    };
    let wire = to_mini(&report);
    assert_all_floats_finite(&wire);
    let rt: Reply = from_mini(wire);
    assert!(matches!(
        rt,
        Reply::SeasonReport {
            money_gap,
            ref observer_pause_events,
            ..
        } if money_gap == 0.0 && observer_pause_events.as_slice() == [ev]
    ));
}

#[test]
fn rc16_1a_p2_08_and_p3_02_settings_v1_completeness_and_clamped_u8_deserializer() {
    // IC-W16-M1-13: 3 new v1 settings default to true, apply via patch, and export optional on SettingsView.
    let legacy: SettingsView = from_mini(MiniVal::Map(Vec::new()));
    assert!(legacy.borders && legacy.fight_formation_diagram && legacy.outliner_open);
    let mut s = SettingsView::default();
    s.apply_patch(SettingsPatch {
        borders: Some(false),
        fight_formation_diagram: Some(false),
        outliner_open: Some(false),
        ..SettingsPatch::default()
    });
    assert!(!s.borders && !s.fight_formation_diagram && !s.outliner_open);
    assert_eq!(from_mini::<SettingsView>(to_mini(&s)), s);

    let view_ts = export_ts_string::<SettingsView>();
    assert!(view_ts.contains("borders?: boolean"));
    assert!(view_ts.contains("fight_formation_diagram?: boolean"));
    assert!(view_ts.contains("outliner_open?: boolean"));

    // RC16-1A-P3-02: SettingsPatch accepts negative, fractional, and >255 numeric sliders and clamps cleanly.
    let patch_raw = MiniVal::Map(vec![
        ("audio_master".to_owned(), MiniVal::Int(-5)),
        ("audio_music".to_owned(), MiniVal::Float(80.5)),
        ("audio_sfx".to_owned(), MiniVal::Int(300)),
        ("tooltip_depth_max".to_owned(), MiniVal::Float(9.4)),
    ]);
    let patch: SettingsPatch = from_mini(patch_raw);
    assert_eq!(patch.audio_master, Some(0));
    assert_eq!(patch.audio_music, Some(81));
    assert_eq!(patch.audio_sfx, Some(255));
    assert_eq!(patch.tooltip_depth_max, Some(9));
    s.apply_patch(patch);
    assert_eq!(s.audio_master, 0);
    assert_eq!(s.audio_music, 81);
    assert_eq!(s.audio_sfx, 100);
    assert_eq!(s.tooltip_depth_max, 5);

    // Live ui_windows.json["settings"] catalog completeness check (100% covered across SettingsView + local desktop prefs).
    let raw = include_str!("../../../../assets/data/ui_windows.json");
    let settings_keys = extract_object_keys_after(raw, "\"settings\"");
    let view_wire = to_mini(&SettingsView::default());
    for key in settings_keys {
        if key.starts_with('_') {
            continue;
        }
        let covered = match key.as_str() {
            "ui_scale" | "window_mode" => true,
            "colourblind" => view_wire.get("colorblind").is_some(),
            "lock_timer" | "lock_middle" | "lock_click" => view_wire.get("tooltip_lock").is_some(),
            other => view_wire.get(other).is_some(),
        };
        assert!(
            covered,
            "ui_windows.json['settings']['{key}'] is not covered by SettingsView or local display prefs"
        );
    }
}

#[test]
fn ic_w16_m1_01_to_04_wire_contracts_and_non_finite_float_sanitization() {
    // IC-W16-M1-01: AttemptBreakthrough.confirm_bare + TribulationDetailView.burn_life_available.
    let bt = Command::AttemptBreakthrough {
        pill_item_id: None,
        use_talisman: false,
        burn_life: Some(true),
        confirm_bare: Some(true),
    };
    assert_eq!(from_mini::<Command>(to_mini(&bt)), bt);
    let legacy_trib = MiniVal::Map(vec![
        ("person_id".to_owned(), MiniVal::Null),
        ("current_realm_index".to_owned(), MiniVal::Int(1)),
        ("target_realm_index".to_owned(), MiniVal::Int(2)),
        (
            "target_realm_name".to_owned(),
            MiniVal::Str("KD".to_owned()),
        ),
        ("boss_id".to_owned(), MiniVal::Null),
        ("boss_name".to_owned(), MiniVal::Str("Boss".to_owned())),
        ("strike_waves".to_owned(), MiniVal::Uint(3)),
        ("survival_estimate".to_owned(), MiniVal::Float(0.75)),
        ("pending".to_owned(), MiniVal::Bool(false)),
        ("replay_fight_id".to_owned(), MiniVal::Null),
        ("rewards".to_owned(), MiniVal::Seq(Vec::new())),
        ("prep_notes".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let mut trib: TribulationDetailView = from_mini(legacy_trib);
    assert!(!trib.burn_life_available);
    trib.burn_life_available = true;
    assert_eq!(from_mini::<TribulationDetailView>(to_mini(&trib)), trib);

    // IC-W16-M1-02: AdoptDiscipleAsChild.
    let adopt = Command::AdoptDiscipleAsChild {
        person_id: "p7".to_owned(),
    };
    assert_eq!(from_mini::<Command>(to_mini(&adopt)), adopt);

    // IC-W16-M1-03: ItemCardDto.is_combat_pill + FormationBoardView belt/si/prep_choices.
    let legacy_fb = MiniVal::Map(vec![
        ("person_id".to_owned(), MiniVal::Str("p1".to_owned())),
        (
            "preset_slot".to_owned(),
            MiniVal::Str("foreseen".to_owned()),
        ),
        ("active_diagram_id".to_owned(), MiniVal::Null),
        ("lay_mode".to_owned(), MiniVal::Str("auto".to_owned())),
        ("stone_fuel_cost".to_owned(), MiniVal::Float(10.0)),
        ("qi_reserve_share".to_owned(), MiniVal::Float(0.2)),
        ("diagrams".to_owned(), MiniVal::Seq(Vec::new())),
        ("slots".to_owned(), MiniVal::Seq(Vec::new())),
        ("art_pool".to_owned(), MiniVal::Seq(Vec::new())),
    ]);
    let mut fb: FormationBoardView = from_mini(legacy_fb);
    assert!(fb.armed_belt_pills.is_empty() && fb.si_chosen_tag.is_none());
    assert_eq!(fb.active_diagram_level, None);
    fb.active_diagram_level = Some(3);
    fb.armed_belt_pills = vec!["i9".to_owned()];
    fb.si_chosen_tag = Some("sword".to_owned());
    fb.si_available_tags = vec!["sword".to_owned(), "fire".to_owned()];
    fb.prep_choices = vec![PrepChoiceDto {
        effect_id: "eff_1".to_owned(),
        label: "Stance".to_owned(),
        mode: "select".to_owned(),
        min: 0,
        max: 2,
        max_picks: 1,
        selected_choice: "offense".to_owned(),
        options: vec!["offense".to_owned(), "defense".to_owned()],
    }];
    assert_eq!(from_mini::<FormationBoardView>(to_mini(&fb)), fb);

    // IC-W16-M1-04: Command::NewGame optional parity args + BarterDetailView.partner_cash_max + PlaceDetailView.clues + GodModeStateView checkpoint + DaoDoView + Abode/Refining/Talisman/Market/GP/MapPlacePin.
    let ng = Command::NewGame {
        seed: U64Str::from_u64(42),
        name: "Protag".to_owned(),
        origin_id: "mortal".to_owned(),
        root_id: "kim".to_owned(),
        observer_start: false,
        storyteller_preset: "story".to_owned(),
        playthrough_mode: Some("continue".to_owned()),
        birth_mode: Some("custom".to_owned()),
        tribulation_enabled: Some(true),
        gender: Some("female".to_owned()),
        fighter_preset: Some("tong_mon_f".to_owned()),
        portrait_key: Some("f_youth_minor_chinh_low_0".to_owned()),
        custom_talents: None,
        custom_purities: None,
        custom_variants: None,
        starting_sect_id: None,
    };
    assert_eq!(from_mini::<Command>(to_mini(&ng)), ng);

    // Living Fighters R1: legacy NewGame payload omitting `fighter_preset` & `portrait_key`
    // and legacy FighterLookDto payload omitting all 11 optional fields deserialize cleanly.
    let legacy_ng = MiniVal::Map(vec![
        ("kind".to_owned(), MiniVal::Str("new_game".to_owned())),
        ("seed".to_owned(), MiniVal::Str("99".to_owned())),
        ("name".to_owned(), MiniVal::Str("Legacy".to_owned())),
        ("origin_id".to_owned(), MiniVal::Str("tan_tu".to_owned())),
        ("root_id".to_owned(), MiniVal::Str("balanced".to_owned())),
        ("observer_start".to_owned(), MiniVal::Bool(false)),
        (
            "storyteller_preset".to_owned(),
            MiniVal::Str("standard".to_owned()),
        ),
    ]);
    let decoded_ng: Command = from_mini(legacy_ng);
    match decoded_ng {
        Command::NewGame {
            fighter_preset,
            portrait_key,
            ..
        } => {
            assert_eq!(fighter_preset, None);
            assert_eq!(portrait_key, None);
        }
        other => panic!("expected Command::NewGame, got {other:?}"),
    }

    let legacy_look = MiniVal::Map(vec![
        ("side".to_owned(), MiniVal::Str("A".to_owned())),
        ("person_id".to_owned(), MiniVal::Null),
        ("name".to_owned(), MiniVal::Str("Legacy".to_owned())),
        ("realm_index".to_owned(), MiniVal::Int(1)),
        ("portrait_path".to_owned(), MiniVal::Null),
        ("element".to_owned(), MiniVal::Str("hoa".to_owned())),
        ("hp_max".to_owned(), MiniVal::Float(100.0)),
        ("qi_max".to_owned(), MiniVal::Float(80.0)),
        ("hp_end".to_owned(), MiniVal::Float(40.0)),
        ("qi_end".to_owned(), MiniVal::Float(20.0)),
        ("dealt".to_owned(), MiniVal::Float(60.0)),
        ("healed".to_owned(), MiniVal::Float(5.0)),
        ("ward_paid".to_owned(), MiniVal::Float(10.0)),
        ("down".to_owned(), MiniVal::Bool(false)),
        ("fled".to_owned(), MiniVal::Bool(false)),
    ]);
    let decoded_look: crate::FighterLookDto = from_mini(legacy_look);
    assert_eq!(decoded_look.cast_key, None);
    assert_eq!(decoded_look.gender, None);
    assert_eq!(decoded_look.is_beast, None);
    assert_eq!(decoded_look.species, None);
    assert_eq!(decoded_look.boss_id, None);
    assert_eq!(decoded_look.is_tribulation, None);
    assert_eq!(decoded_look.is_player, None);
    assert_eq!(decoded_look.fighter_preset, None);
    assert_eq!(decoded_look.weapon_type, None);
    assert_eq!(decoded_look.root_elements, None);
    assert_eq!(decoded_look.ward_style_hint, None);

    // Living Fighters R1: SettingsView deserialization normalizes `"painted"` -> `"style_c"` and invalid -> `"style_c"`.
    let painted_settings = MiniVal::Map(vec![(
        "fighter_style".to_owned(),
        MiniVal::Str("painted".to_owned()),
    )]);
    assert_eq!(
        from_mini::<crate::SettingsView>(painted_settings).fighter_style,
        "style_c"
    );
    let bad_settings = MiniVal::Map(vec![(
        "fighter_style".to_owned(),
        MiniVal::Str("voxel_3d".to_owned()),
    )]);
    assert_eq!(
        from_mini::<crate::SettingsView>(bad_settings).fighter_style,
        "style_c"
    );

    let legacy_barter = MiniVal::Map(vec![
        ("partner_id".to_owned(), MiniVal::Null),
        ("partner_name".to_owned(), MiniVal::Str(String::new())),
        ("partner_ids".to_owned(), MiniVal::Seq(Vec::new())),
        ("partner_attitude".to_owned(), MiniVal::Int(0)),
        ("player_items".to_owned(), MiniVal::Seq(Vec::new())),
        ("partner_items".to_owned(), MiniVal::Seq(Vec::new())),
        ("player_balance".to_owned(), MiniVal::Float(100.0)),
    ]);
    let mut barter: BarterDetailView = from_mini(legacy_barter);
    assert_eq!(barter.partner_cash_max, 0.0);
    barter.partner_cash_max = f64::NAN;
    let barter_wire = to_mini(&barter);
    assert_all_floats_finite(&barter_wire);
    assert_eq!(
        from_mini::<BarterDetailView>(barter_wire).partner_cash_max,
        0.0
    );

    let clue = DiscoveryClueDto {
        clue_id: "c1".to_owned(),
        text: "Ancient seal".to_owned(),
        resolved: false,
    };
    assert_eq!(from_mini::<DiscoveryClueDto>(to_mini(&clue)), clue);

    // Non-finite float guard spot-checks across direct f64/f32/Vec<f32>/Vec<f64> DTO fields.
    let dirty_abode = AbodeDetailView {
        has_abode: true,
        abode_grade: 1,
        abode_slot: None,
        place_id: None,
        place_name: String::new(),
        qi_density: f64::INFINITY,
        array_level: 0,
        unpaid_seasons: 0,
        player_balance: -0.0,
        plots: Vec::new(),
        works: vec![AbodeWorkDto {
            work_id: "w1".to_owned(),
            name: "Work".to_owned(),
            category: "building".to_owned(),
            built: false,
            cost_lt: f64::NAN,
            saved_lt: f64::NEG_INFINITY,
            level: 0,
            max_level: 3,
            dormant: true,
            base_cost_lt: f64::NAN,
            free_level: 3,
            surcharge_mult: f64::INFINITY,
            materials_needed: 0,
            material_min_rarity: 0,
            upkeep_lt: f64::NEG_INFINITY,
            seasons_needed: 1,
            uncapped: true,
        }],
        known_herbs: Vec::new(),
        price_mult: f64::NAN,
        is_rented: false,
        can_leave_abode: false,
        here: false,
        own_monument_id: None,
        own_monument_kind: None,
        own_monument_stage: 0,
        own_monument_pool_lt: 0.0,
        own_monument_target_lt: 0.0,
        nearby_ruins: Vec::new(),
        dual_furnace_unlocked: false,
        slot_cap: 0,
        upkeep_lt: 0.0,
        slots_used: 0,
        free_work_level: 3,
        grade_surcharge: 2.0,
        has_own_monument: false,
        can_commission_monument: false,
        active_plant_plan: None,
        auto_harvest_replant: false,
        last_auto_harvested: 0,
        last_auto_replanted: 0,
        dual_furnace_available: None,
        max_brews: None,
    };
    let abode_wire = to_mini(&dirty_abode);
    assert_all_floats_finite(&abode_wire);

    let dirty_log = LogRowDto {
        index: 0,
        t_ms: 100,
        kind: "hit".to_owned(),
        side: "A".to_owned(),
        other: Some("B".to_owned()),
        hit_kind: "phys".to_owned(),
        name: "Slash".to_owned(),
        values: vec![f64::NAN, -0.0, f64::INFINITY, 12.5],
        vfx_recipe_key: None,
        sfx_cue_key: None,
    };
    let log_wire = to_mini(&dirty_log);
    assert_all_floats_finite(&log_wire);
    assert_eq!(
        from_mini::<LogRowDto>(log_wire).values,
        vec![0.0, 0.0, 0.0, 12.5]
    );

    // Ensure every new IC-W16-M1-04 struct/field compiles and exports without bigint/any/unknown.
    for ts in [
        export_ts_string::<AbodeWorkDto>(),
        export_ts_string::<TalismanPatternDto>(),
        export_ts_string::<TalismanItemDto>(),
        export_ts_string::<TalismanDetailView>(),
        export_ts_string::<RefiningItemDto>(),
        export_ts_string::<RefiningDetailView>(),
        export_ts_string::<DaoDoView>(),
        export_ts_string::<MarketView>(),
        export_ts_string::<AuctionDetailView>(),
        export_ts_string::<GreatProjectSummaryDto>(),
        export_ts_string::<EconomyDetailView>(),
        export_ts_string::<PlaceDetailView>(),
        export_ts_string::<GodModeStateView>(),
        export_ts_string::<MapPlacePin>(),
        export_ts_string::<ItemCardDto>(),
        export_ts_string::<StatSheetRowDto>(),
    ] {
        assert!(!ts.contains("bigint"), "unexpected bigint in TS:\n{ts}");
        assert!(!ts.contains(": any"), "unexpected any in TS:\n{ts}");
        assert!(!ts.contains(": unknown"), "unexpected unknown in TS:\n{ts}");
    }
}

#[test]
fn rc16_1a_p2_01_and_p3_03_to_05_static_schema_and_doc_invariants() {
    // 1) RC16-1A-P3-03: Every `#[serde(default...)]` Option<T> field in sim-core/breakdown.rs and sim-api DTOs carries `#[ts(optional = nullable)]`.
    let opt_audit_sources: &[(&str, &str)] = &[
        (
            "sim-core/src/breakdown.rs",
            include_str!("../../sim-core/src/breakdown.rs"),
        ),
        ("sim-api/src/view.rs", include_str!("view.rs")),
        (
            "sim-api/src/view_character.rs",
            include_str!("view_character.rs"),
        ),
        (
            "sim-api/src/view_inventory.rs",
            include_str!("view_inventory.rs"),
        ),
        (
            "sim-api/src/view_craft_abode.rs",
            include_str!("view_craft_abode.rs"),
        ),
        (
            "sim-api/src/view_craft_abode_home.rs",
            include_str!("view_craft_abode_home.rs"),
        ),
        (
            "sim-api/src/view_craft_market.rs",
            include_str!("view_craft_market.rs"),
        ),
        ("sim-api/src/view_dao.rs", include_str!("view_dao.rs")),
        ("sim-api/src/view_fight.rs", include_str!("view_fight.rs")),
        (
            "sim-api/src/view_lifecycle.rs",
            include_str!("view_lifecycle.rs"),
        ),
        (
            "sim-api/src/view_lifecycle_birth.rs",
            include_str!("view_lifecycle_birth.rs"),
        ),
        (
            "sim-api/src/view_observer_god.rs",
            include_str!("view_observer_god.rs"),
        ),
        (
            "sim-api/src/view_observer_extra.rs",
            include_str!("view_observer_extra.rs"),
        ),
        (
            "sim-api/src/view_god_catalog.rs",
            include_str!("view_god_catalog.rs"),
        ),
        ("sim-api/src/view_story.rs", include_str!("view_story.rs")),
        ("sim-api/src/view_world.rs", include_str!("view_world.rs")),
        ("sim-api/src/command.rs", include_str!("command.rs")),
        ("sim-api/src/settings.rs", include_str!("settings.rs")),
    ];

    for &(label, text) in opt_audit_sources {
        let lines: Vec<&str> = text.lines().collect();
        for (idx, line) in lines.iter().enumerate() {
            let trimmed = line.trim();
            if trimmed.contains(": Option<") && !trimmed.starts_with("//") {
                let mut has_serde_default =
                    trimmed.contains("serde(") && trimmed.contains("default");
                let mut has_ts_opt_null =
                    trimmed.contains("ts(") && trimmed.contains("optional = nullable");
                let mut back = idx;
                while back > 0 {
                    back -= 1;
                    let prev = lines[back].trim();
                    if prev.starts_with("///")
                        || prev.is_empty()
                        || prev.starts_with("default")
                        || prev.starts_with("serialize_with")
                        || prev.starts_with("deserialize_with")
                        || prev == ")]"
                        || (prev.starts_with("#[") && !prev.contains("pub "))
                    {
                        if prev == "default,"
                            || (prev.contains("serde(") && prev.contains("default"))
                        {
                            has_serde_default = true;
                        }
                        if prev.contains("ts(") && prev.contains("optional = nullable") {
                            has_ts_opt_null = true;
                        }
                    } else {
                        break;
                    }
                }
                if has_serde_default {
                    assert!(
                        has_ts_opt_null,
                        "{label}:{} has #[serde(default)] Option<T> without #[ts(optional = nullable)]: {trimmed}",
                        idx + 1
                    );
                }
            }
        }
    }

    // 2) RC16-1A-P2-01: Every outgoing float field in view*.rs & settings.rs carries breakdown_wire::serialize_*finite*.
    let float_audit_sources: &[(&str, &str)] = &[
        ("sim-api/src/view.rs", include_str!("view.rs")),
        (
            "sim-api/src/view_character.rs",
            include_str!("view_character.rs"),
        ),
        (
            "sim-api/src/view_inventory.rs",
            include_str!("view_inventory.rs"),
        ),
        (
            "sim-api/src/view_craft_abode.rs",
            include_str!("view_craft_abode.rs"),
        ),
        (
            "sim-api/src/view_craft_abode_home.rs",
            include_str!("view_craft_abode_home.rs"),
        ),
        (
            "sim-api/src/view_craft_market.rs",
            include_str!("view_craft_market.rs"),
        ),
        ("sim-api/src/view_dao.rs", include_str!("view_dao.rs")),
        ("sim-api/src/view_fight.rs", include_str!("view_fight.rs")),
        (
            "sim-api/src/view_lifecycle.rs",
            include_str!("view_lifecycle.rs"),
        ),
        (
            "sim-api/src/view_lifecycle_birth.rs",
            include_str!("view_lifecycle_birth.rs"),
        ),
        (
            "sim-api/src/view_observer_god.rs",
            include_str!("view_observer_god.rs"),
        ),
        (
            "sim-api/src/view_observer_extra.rs",
            include_str!("view_observer_extra.rs"),
        ),
        (
            "sim-api/src/view_god_catalog.rs",
            include_str!("view_god_catalog.rs"),
        ),
        ("sim-api/src/view_story.rs", include_str!("view_story.rs")),
        ("sim-api/src/view_world.rs", include_str!("view_world.rs")),
        ("sim-api/src/settings.rs", include_str!("settings.rs")),
    ];
    for &(label, text) in float_audit_sources {
        let lines: Vec<&str> = text.lines().collect();
        for (idx, line) in lines.iter().enumerate() {
            let trimmed = line.trim();
            if trimmed.starts_with("//")
                || trimmed.starts_with("fn ")
                || trimmed.starts_with("pub fn ")
            {
                continue;
            }
            let is_float_field = trimmed.ends_with(": f64,")
                || trimmed.ends_with(": f32,")
                || trimmed.ends_with(": Option<f64>,")
                || trimmed.ends_with(": Vec<f64>,")
                || trimmed.ends_with(": Vec<f32>,")
                || trimmed.ends_with(": BTreeMap<String, f64>,");
            if is_float_field {
                let has_fin = |s: &str| {
                    (s.contains("breakdown_wire::serialize_") || s.contains("bw::serialize_"))
                        && s.contains("finite")
                };
                let mut has_guard = has_fin(trimmed);
                let mut back = idx;
                while back > 0 {
                    back -= 1;
                    let prev = lines[back].trim();
                    if prev.starts_with("///")
                        || prev.starts_with("default")
                        || prev.starts_with("serialize_with")
                        || prev == ")]"
                        || (prev.starts_with("#[") && !prev.contains("pub "))
                    {
                        if has_fin(prev) {
                            has_guard = true;
                        }
                    } else {
                        break;
                    }
                }
                assert!(
                    has_guard,
                    "{label}:{} float field missing breakdown_wire finite serializer: {trimmed}",
                    idx + 1
                );
            }
        }
    }

    // 3) RC16-1A-P3-04 & P3-05: Doc comment accuracy.
    let dao_ts = export_ts_string::<DaoDoTopologyView>();
    assert!(
        dao_ts.contains("862"),
        "expected 862 in DaoDoTopologyView doc"
    );
    assert!(
        !dao_ts.contains("863"),
        "stale 863 remained in DaoDoTopologyView doc"
    );
    let req_ts = export_ts_string::<WireRequest>();
    assert!(
        req_ts.contains("en_PSEUDO"),
        "expected en_PSEUDO in WireRequest doc"
    );
}

#[test]
fn wave27r_new_game_aliases_and_wire_extensions_deserialize_cleanly() {
    // 1) Command::NewGame accepts v1 aliases `thien_phu`, `purities`, `variants`.
    let v1_ng = MiniVal::Map(vec![
        ("kind".to_owned(), MiniVal::Str("new_game".to_owned())),
        ("seed".to_owned(), MiniVal::Str("12345".to_owned())),
        ("name".to_owned(), MiniVal::Str("Han Li".to_owned())),
        ("origin_id".to_owned(), MiniVal::Str("tan_tu".to_owned())),
        ("root_id".to_owned(), MiniVal::Str("four_root".to_owned())),
        ("observer_start".to_owned(), MiniVal::Bool(false)),
        (
            "storyteller_preset".to_owned(),
            MiniVal::Str("standard".to_owned()),
        ),
        (
            "thien_phu".to_owned(),
            MiniVal::Map(vec![("ngo_tinh".to_owned(), MiniVal::Float(88.0))]),
        ),
        (
            "purities".to_owned(),
            MiniVal::Map(vec![("moc".to_owned(), MiniVal::Float(72.0))]),
        ),
        (
            "variants".to_owned(),
            MiniVal::Seq(vec![MiniVal::Str("loi".to_owned())]),
        ),
    ]);
    let cmd: Command = from_mini(v1_ng);
    match cmd {
        Command::NewGame {
            custom_talents,
            custom_purities,
            custom_variants,
            ..
        } => {
            assert_eq!(
                custom_talents
                    .as_deref()
                    .and_then(|m| m.get("ngo_tinh"))
                    .copied(),
                Some(88.0)
            );
            assert_eq!(
                custom_purities
                    .as_deref()
                    .and_then(|m| m.get("moc"))
                    .copied(),
                Some(72.0)
            );
            assert_eq!(
                custom_variants.as_deref().map(Vec::as_slice),
                Some(&["loi".to_owned()][..])
            );
        }
        other => panic!("expected Command::NewGame, got {other:?}"),
    }

    // 2) Command::RunTurnVerb accepts manual_material_ids and catalyst_id.
    let tv: Command = from_mini(MiniVal::Map(vec![
        ("kind".to_owned(), MiniVal::Str("run_turn_verb".to_owned())),
        (
            "verb".to_owned(),
            MiniVal::Map(vec![(
                "kind".to_owned(),
                MiniVal::Str("draw_talisman".to_owned()),
            )]),
        ),
        ("count".to_owned(), MiniVal::Uint(1)),
        ("target_id".to_owned(), MiniVal::Str("hoa_cau".to_owned())),
        (
            "manual_material_ids".to_owned(),
            MiniVal::Seq(vec![MiniVal::Str("i10".to_owned())]),
        ),
        ("catalyst_id".to_owned(), MiniVal::Str("i11".to_owned())),
    ]));
    assert!(matches!(
        tv,
        Command::RunTurnVerb {
            manual_material_ids: Some(_),
            catalyst_id: Some(_),
            ..
        }
    ));

    // 3) Command::SucceedLife accepts rebirth fields + aliases.
    let sl: Command = from_mini(MiniVal::Map(vec![
        ("kind".to_owned(), MiniVal::Str("succeed_life".to_owned())),
        ("heir_id".to_owned(), MiniVal::Null),
        ("rebirth_name".to_owned(), MiniVal::Str("Reborn".to_owned())),
        (
            "rebirth_origin_id".to_owned(),
            MiniVal::Str("gia_toc".to_owned()),
        ),
        (
            "thien_phu".to_owned(),
            MiniVal::Map(vec![("can_cot".to_owned(), MiniVal::Float(75.0))]),
        ),
    ]));
    assert!(matches!(
        sl,
        Command::SucceedLife {
            heir_id: None,
            rebirth_name: Some(_),
            rebirth_origin_id: Some(_),
            rebirth_custom_talents: Some(_),
            ..
        }
    ));

    // 4) Command::WorldMiscOp accepts use_treasury_copay (default false on null/absent).
    let wm: Command = from_mini(MiniVal::Map(vec![
        ("kind".to_owned(), MiniVal::Str("world_misc_op".to_owned())),
        (
            "op".to_owned(),
            MiniVal::Str("use_sect_lever_vassal".to_owned()),
        ),
        ("target_id".to_owned(), MiniVal::Str("s2".to_owned())),
        ("aux_id".to_owned(), MiniVal::Str("reassure".to_owned())),
        ("flag".to_owned(), MiniVal::Null),
        ("use_treasury_copay".to_owned(), MiniVal::Bool(true)),
    ]));
    assert!(matches!(
        wm,
        Command::WorldMiscOp {
            use_treasury_copay: true,
            ..
        }
    ));

    // 5) Command::BirthIntoEvolvedEra + T-080 Observer pacing/run-until/refill DTO round-trip.
    let birth: Command = from_mini(MiniVal::Map(vec![
        (
            "kind".to_owned(),
            MiniVal::Str("birth_into_evolved_era".to_owned()),
        ),
        ("name".to_owned(), MiniVal::Str("Era Child".to_owned())),
        ("origin_id".to_owned(), MiniVal::Str("tong_mon".to_owned())),
        ("root_id".to_owned(), MiniVal::Null),
        (
            "playthrough_mode".to_owned(),
            MiniVal::Str("one_life".to_owned()),
        ),
    ]));
    assert!(matches!(
        birth,
        Command::BirthIntoEvolvedEra {
            ref origin_id,
            root_id: None,
            ..
        } if origin_id == "tong_mon"
    ));

    let pacing = crate::ObserverPausePacingMetaDto {
        active_speed: "4x".to_owned(),
        active_min_gap_ms: 8_000,
        speed_spacing: vec![crate::ObserverSpeedPacingDto {
            speed: "4x".to_owned(),
            min_pause_gap_ms: 8_000,
            base_interval_ms: 300,
        }],
        followup_bypass_window_seasons: 8,
        vip_star_threshold: 2,
        run_until_cap_options: vec![40, 120, 400],
        active_run_until_cap: 120,
        run_until_scope: "watched_and_top".to_owned(),
    };
    let pacing_rt: crate::ObserverPausePacingMetaDto = from_mini(to_mini(&pacing));
    assert_eq!(pacing_rt.active_min_gap_ms, 8_000);
    assert_eq!(pacing_rt.speed_spacing.len(), 1);
    assert_eq!(pacing_rt.run_until_cap_options, vec![40, 120, 400]);

    let ru = crate::ObserverRunUntilStateDto {
        active: true,
        predicate: Some("next_watched_event".to_owned()),
        cap_seasons: 120,
        scope: "watched_and_top".to_owned(),
        start_abs_season: 4800,
        elapsed_seasons: 4,
        remaining_seasons: 116,
    };
    let ru_rt: crate::ObserverRunUntilStateDto = from_mini(to_mini(&ru));
    assert_eq!(ru_rt.cap_seasons, 120);
    assert_eq!(ru_rt.start_abs_season, 4800);

    let refill = crate::ObserverWatchlistRefillDto {
        fallen_person_id: "p10".to_owned(),
        fallen_person_name: "Old Master".to_owned(),
        death_year: Some(1210),
        auto_applied: true,
        replacement_id: Some("p11".to_owned()),
        replacement_name: Some("Young Heir".to_owned()),
        replacement_kind: Some("heir".to_owned()),
        explanation: "Auto-refilled".to_owned(),
        suggestions: vec![crate::ObserverRefillCandidateDto {
            person_id: "p11".to_owned(),
            name: "Young Heir".to_owned(),
            relation_kind: "heir".to_owned(),
            realm_index: 1,
            reason: "Living heir of Old Master".to_owned(),
        }],
    };
    let refill_rt: crate::ObserverWatchlistRefillDto = from_mini(to_mini(&refill));
    assert_eq!(refill_rt.suggestions.len(), 1);
    assert_eq!(refill_rt.replacement_kind.as_deref(), Some("heir"));

    // 6) T-077 GodModeCatalogDto + T-101/T-106 additive DTO round-trip.
    let mut owned_by = std::collections::BTreeMap::new();
    owned_by.insert(
        "p5".to_owned(),
        vec![crate::GodModeOwnedItemDto {
            item_id: "i9".to_owned(),
            name: "Azure Lotus Blade".to_owned(),
            kind: "artifact".to_owned(),
            tier: 3,
            rarity: 4,
            owner_id: Some("p5".to_owned()),
            owner_name: Some("Lin Xiao".to_owned()),
            unique: true,
        }],
    );
    let cat = crate::GodModeCatalogDto {
        sects: vec![crate::GodModeOptionDto {
            id: "s1".to_owned(),
            label: "Azure Cloud Sect".to_owned(),
            category: Some("great".to_owned()),
            tier: None,
        }],
        transferable_items: owned_by["p5"].clone(),
        owned_items_by_person: owned_by,
        ..crate::GodModeCatalogDto::default()
    };
    let cat_rt: crate::GodModeCatalogDto = from_mini(to_mini(&cat));
    assert_eq!(cat_rt.sects.len(), 1);
    assert_eq!(cat_rt.owned_items_by_person["p5"][0].item_id, "i9");
}
