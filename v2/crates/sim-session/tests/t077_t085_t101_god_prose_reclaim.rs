//! Wave 6A Lane 6 Integration Suite — `T-077`, `T-085`, `T-101`, `T-106`:
//! - `T-077`: God Mode typed catalog/pickers, `transfer_artifact` owned items per target person,
//!   and raw internal token (`p*`/`s*`/`l*`/`i*`, raw snake_case op/seed slugs) scrubbing across
//!   acks, ripples, and World Pulse headlines while preserving structured `sect_id` routing.
//! - `T-085`: Fact-First chronicles (`Who + Action + Result`, ~65-char core lead) with winning
//!   art / relic / memory hooks across EN / VI / ZH and zero broken `{placeholder}` tokens.
//! - `T-101`: Watch-Then-Rebirth deferred Continue estate (`"Watch First, Succeed Later"`),
//!   zero-decree clean reclaim of original living body without Sandbox taint (`sim_hash`-pure),
//!   tainted reclaim refusal codes, and temporary-incarnation `"Return to God View"`.
//! - `T-106`: Additive `WorldSummaryView.season_time_used` and `AdvisorSummaryDto` 1-click
//!   Harvest All (`ripe_herb_plot_indices`) & Quick Brew (`quick_brew_recipe_id/name`) metadata.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, Reply, ViewReq, WireRequest};
use sim_core::{EventId, ItemId, OrdMap, PersonId};
use sim_data::{EventRecord, FsAssetSource, GameData, ItemRecord};
use sim_session::SimHost;
use sim_state::parse_prefixed_id;
use sim_story::events::{
    extract_chronicle_hooks, format_fact_first_chronicle, sanitize_chronicle_placeholders,
};

type TestRes<T = ()> = Result<T, Box<dyn std::error::Error>>;

fn shared_gd() -> TestRes<Arc<GameData>> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    let res = GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| e.to_string())
    });
    res.as_ref().map(Arc::clone).map_err(|e| e.clone().into())
}

fn post_cmd(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    let bytes = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&bytes))?)
}

fn post_ok(host: &mut SimHost, command: Command) -> TestRes<Reply> {
    match post_cmd(host, command)? {
        Reply::Error { error } => Err(format!("{}: {}", error.code, error.message).into()),
        other => Ok(other),
    }
}

fn query_view(host: &mut SimHost, view: ViewReq, locale: &str) -> TestRes<Reply> {
    let bytes = serde_json::to_vec(&WireRequest::View {
        view,
        locale: Some(locale.to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&bytes))?)
}

fn new_game(seed: u64, observer_start: bool, playthrough_mode: Option<&str>) -> TestRes<SimHost> {
    let mut host = SimHost::new(seed);
    host.attach_game_data(shared_gd()?);
    let reply = post_cmd(
        &mut host,
        Command::NewGame {
            seed: sim_api::U64Str::from_u64(seed),
            name: "Lin Qingxuan".to_owned(),
            origin_id: "tan_tu".to_owned(),
            root_id: "balanced".to_owned(),
            observer_start,
            storyteller_preset: if observer_start {
                "sandbox".to_owned()
            } else {
                "standard".to_owned()
            },
            playthrough_mode: playthrough_mode.map(str::to_owned),
            birth_mode: None,
            tribulation_enabled: None,
            gender: Some("m".to_owned()),
            fighter_preset: None,
            portrait_key: None,
            custom_talents: None,
            custom_purities: None,
            custom_variants: None,
            starting_sect_id: None,
        },
    )?;
    assert!(
        matches!(reply, Reply::WorldSummary(_)),
        "new_game failed: {reply:?}"
    );
    host.session_mut().pending_perk_offer.clear();
    Ok(host)
}

fn is_observer_mode(host: &mut SimHost) -> TestRes<bool> {
    let Reply::WorldSummary(ws) = query_view(host, ViewReq::WorldSummary, "en")? else {
        return Err("expected WorldSummary".into());
    };
    Ok(ws.observer_mode)
}

fn god_op(
    host: &mut SimHost,
    op: &str,
    target_id: Option<String>,
    secondary_id: Option<String>,
    amount: Option<f64>,
    text: Option<&str>,
    flag: Option<bool>,
) -> TestRes<Reply> {
    post_cmd(
        host,
        Command::GodModeOp {
            op: op.to_owned(),
            target_id,
            secondary_id,
            amount,
            text: text.map(str::to_owned),
            flag,
            params: None,
        },
    )
}

fn strip_entity_markup(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut rest = text;
    while let Some(open) = rest.find("[[") {
        out.push_str(&rest[..open]);
        let after_open = &rest[open + 2..];
        if let Some(close) = after_open.find("]]") {
            let inner = &after_open[..close];
            if let Some(bar) = inner.find('|') {
                out.push_str(&inner[bar + 1..]);
            } else {
                out.push_str(inner);
            }
            rest = &after_open[close + 2..];
        } else {
            out.push_str("[[");
            rest = after_open;
        }
    }
    out.push_str(rest);
    out
}

fn find_raw_entity_token(text: &str) -> Option<String> {
    let visible = strip_entity_markup(text);
    for word in visible.split(|c: char| !c.is_ascii_alphanumeric() && c != '_') {
        let bytes = word.as_bytes();
        if bytes.len() >= 2
            && matches!(bytes[0], b'p' | b's' | b'l' | b'i')
            && bytes[1..].iter().all(u8::is_ascii_digit)
        {
            return Some(word.to_owned());
        }
    }
    None
}

const RAW_OP_AND_SEED_SLUGS: &[&str] = &[
    "grant_stones",
    "drain_stones",
    "spawn_item",
    "transfer_artifact",
    "advance_realm",
    "grant_technique",
    "edit_trait",
    "edit_tie",
    "relocate_npc",
    "force_duel",
    "trigger_world_cycle",
    "shift_land_qi",
    "edit_sect_politics",
    "edit_sect_treasury",
    "create_cultivator",
    "drop_relic_lure",
    "found_sect",
    "shatter_sect",
    "bless_bloodline",
    "anoint_underdog",
    "spark_great_war",
    "qi_tide",
    "spirit_drought",
    "blood_feud",
    "dao_partner",
    "declare_war",
    "force_peace",
];

fn assert_prose_scrubbed(text: &str, context: &str) {
    let leaked = find_raw_entity_token(text);
    assert!(
        leaked.is_none(),
        "raw entity token `{leaked:?}` leaked in {context}: {text:?}"
    );
    let visible = strip_entity_markup(text);
    for slug in RAW_OP_AND_SEED_SLUGS {
        assert!(
            !visible.contains(slug),
            "raw snake_case slug `{slug}` leaked in {context}: {text:?}"
        );
    }
}

#[test]
fn t077_god_mode_catalog_and_transfer_artifact_owned_items() -> TestRes {
    let mut host = new_game(9101, true, None)?;
    post_ok(&mut host, Command::EnableSandboxMode)?;

    let Reply::GodModeState(gm) = query_view(&mut host, ViewReq::GodModeState, "en")? else {
        panic!("expected GodModeState");
    };
    let cat = gm.catalog.expect("T-077 catalog must be present");
    assert!(!cat.sects.is_empty(), "catalog.sects must be populated");
    assert!(!cat.places.is_empty(), "catalog.places must be populated");
    assert!(!cat.regions.is_empty(), "catalog.regions must be populated");
    assert!(
        !cat.item_templates.is_empty(),
        "catalog.item_templates must be populated"
    );
    assert!(
        !cat.techniques.is_empty(),
        "catalog.techniques must be populated"
    );
    assert!(!cat.traits.is_empty(), "catalog.traits must be populated");
    assert!(
        !cat.arc_families.is_empty(),
        "catalog.arc_families must be populated"
    );
    assert!(
        !cat.tie_kinds.is_empty(),
        "catalog.tie_kinds must be populated"
    );
    assert!(
        !cat.world_cycles.is_empty(),
        "catalog.world_cycles must be populated"
    );
    assert!(
        !cat.sect_politics_actions.is_empty(),
        "catalog.sect_politics_actions must be populated"
    );
    assert!(
        !cat.sect_relations.is_empty(),
        "catalog.sect_relations must be populated"
    );
    assert!(
        !cat.event_templates.is_empty(),
        "catalog.event_templates must be populated"
    );

    let mut living_npcs: Vec<String> = host
        .db()
        .people
        .iter()
        .filter(|(_, p)| p.alive && !p.is_beast)
        .map(|(pid, _)| pid.to_string())
        .collect();
    assert!(living_npcs.len() >= 2, "need at least 2 living NPCs");
    let npc_a = living_npcs.remove(0);
    let npc_b = living_npcs.remove(0);
    let template_id = cat
        .item_templates
        .iter()
        .find(|t| {
            matches!(
                t.category.as_deref(),
                Some("named" | "artifact" | "cong_phap")
            )
        })
        .unwrap_or(&cat.item_templates[0])
        .id
        .clone();

    let spawn_reply = god_op(
        &mut host,
        "spawn_item",
        Some(npc_a.clone()),
        None,
        None,
        Some(template_id.as_str()),
        None,
    )?;
    let Reply::ActionAck {
        message: spawn_msg, ..
    } = spawn_reply
    else {
        panic!("expected ActionAck from spawn_item, got {spawn_reply:?}");
    };
    assert_prose_scrubbed(&spawn_msg, "spawn_item ack");

    let Reply::GodModeState(gm_after_spawn) = query_view(&mut host, ViewReq::GodModeState, "en")?
    else {
        panic!("expected GodModeState");
    };
    let cat_spawn = gm_after_spawn.catalog.expect("catalog after spawn");
    let owned_a = cat_spawn
        .owned_items_by_person
        .get(&npc_a)
        .expect("npc_a must appear in owned_items_by_person");
    let spawned = owned_a
        .iter()
        .find(|it| {
            host.db()
                .items
                .get(parse_prefixed_id::<ItemId>("i", &it.item_id).expect("item id"))
                .and_then(|rec| rec.template_id.as_deref())
                == Some(template_id.as_str())
        })
        .expect("spawned item must be listed under npc_a");
    let item_id = spawned.item_id.clone();
    assert!(
        cat_spawn
            .transferable_items
            .iter()
            .any(|it| it.item_id == item_id && it.owner_id.as_deref() == Some(npc_a.as_str())),
        "transferable_items must include spawned item owned by npc_a"
    );

    let transfer_reply = god_op(
        &mut host,
        "transfer_artifact",
        Some(npc_b.clone()),
        Some(item_id.clone()),
        None,
        None,
        None,
    )?;
    let Reply::ActionAck {
        message: transfer_msg,
        ..
    } = transfer_reply
    else {
        panic!("expected ActionAck from transfer_artifact, got {transfer_reply:?}");
    };
    assert_prose_scrubbed(&transfer_msg, "transfer_artifact ack");

    let Reply::GodModeState(gm_after_xfer) = query_view(&mut host, ViewReq::GodModeState, "en")?
    else {
        panic!("expected GodModeState");
    };
    let cat_xfer = gm_after_xfer.catalog.expect("catalog after transfer");
    assert!(
        !cat_xfer
            .owned_items_by_person
            .get(&npc_a)
            .is_some_and(|list| list.iter().any(|it| it.item_id == item_id)),
        "item must no longer be under npc_a after transfer"
    );
    assert!(
        cat_xfer
            .owned_items_by_person
            .get(&npc_b)
            .is_some_and(|list| list.iter().any(|it| it.item_id == item_id)),
        "item must now be under npc_b after transfer"
    );
    assert!(
        cat_xfer
            .transferable_items
            .iter()
            .any(|it| it.item_id == item_id && it.owner_id.as_deref() == Some(npc_b.as_str())),
        "transferable_items owner_id must update to npc_b"
    );
    assert!(host.db().audit().is_ok(), "db audit must stay clean");
    Ok(())
}

#[test]
fn t077_scrubs_raw_tokens_across_god_ops_seeds_and_world_pulse() -> TestRes {
    let mut host = new_game(9102, true, None)?;
    post_ok(&mut host, Command::EnableSandboxMode)?;

    let Reply::GodModeState(gm0) = query_view(&mut host, ViewReq::GodModeState, "en")? else {
        panic!("expected GodModeState");
    };
    let cat = gm0.catalog.expect("catalog");
    let npcs: Vec<String> = host
        .db()
        .people
        .iter()
        .filter(|(_, p)| p.alive && !p.is_beast && p.realm_index <= 1 && p.sect_id.is_none())
        .take(3)
        .map(|(pid, _)| pid.to_string())
        .collect();
    assert!(npcs.len() >= 2);
    let sects: Vec<String> = cat.sects.iter().map(|s| s.id.clone()).collect();
    assert!(sects.len() >= 2);
    let place_id = cat.places[0].id.clone();
    let region_id = cat.regions[0].id.clone();
    let tech_id = cat.techniques[0].id.clone();
    let trait_id = cat.traits[0].id.clone();

    type GodOpCase<'a> = (
        &'a str,
        Option<String>,
        Option<String>,
        Option<f64>,
        Option<&'a str>,
        Option<bool>,
    );
    let ops: Vec<GodOpCase<'_>> = vec![
        (
            "grant_stones",
            Some(npcs[0].clone()),
            None,
            Some(250.0),
            None,
            None,
        ),
        (
            "drain_stones",
            Some(npcs[0].clone()),
            None,
            Some(50.0),
            None,
            None,
        ),
        (
            "advance_realm",
            Some(npcs[0].clone()),
            None,
            Some(2.0),
            None,
            Some(true),
        ),
        (
            "grant_technique",
            Some(npcs[0].clone()),
            None,
            None,
            Some(tech_id.as_str()),
            None,
        ),
        (
            "edit_trait",
            Some(npcs[0].clone()),
            None,
            None,
            Some(trait_id.as_str()),
            Some(true),
        ),
        (
            "edit_tie",
            Some(npcs[0].clone()),
            Some(npcs[1].clone()),
            Some(60.0),
            Some("feud"),
            None,
        ),
        (
            "relocate_npc",
            Some(npcs[0].clone()),
            Some(place_id.clone()),
            None,
            None,
            None,
        ),
        (
            "force_duel",
            Some(npcs[0].clone()),
            Some(npcs[1].clone()),
            None,
            None,
            Some(false),
        ),
        (
            "trigger_world_cycle",
            Some(region_id),
            None,
            Some(4.0),
            Some("beast_tide"),
            None,
        ),
        (
            "shift_land_qi",
            Some(place_id.clone()),
            None,
            Some(2.0),
            None,
            None,
        ),
        (
            "edit_sect_politics",
            Some(sects[0].clone()),
            Some(sects[1].clone()),
            None,
            Some("set_relation:war"),
            None,
        ),
        (
            "edit_sect_treasury",
            Some(sects[0].clone()),
            None,
            Some(300.0),
            None,
            None,
        ),
        (
            "create_cultivator",
            Some(place_id.clone()),
            None,
            Some(2.0),
            Some("Shen Tianming"),
            None,
        ),
        (
            "drop_relic_lure",
            Some(place_id.clone()),
            None,
            Some(3.0),
            Some("Azure Lotus Bell"),
            None,
        ),
        (
            "found_sect",
            Some(npcs[2].clone()),
            Some(place_id.clone()),
            None,
            Some("Jade Dawn Pavilion"),
            None,
        ),
        (
            "bless_bloodline",
            Some(npcs[0].clone()),
            None,
            Some(3.0),
            Some("Jade Spirit Lineage"),
            None,
        ),
    ];

    for (op, t, s, amt, txt, flag) in ops {
        let reply = god_op(&mut host, op, t, s, amt, txt, flag)?;
        match reply {
            Reply::ActionAck { message, .. } => {
                assert_prose_scrubbed(&message, &format!("god_op:{op} ack"));
            }
            Reply::Error { error } => {
                panic!(
                    "god_op:{op} unexpectedly errored: {}: {}",
                    error.code, error.message
                );
            }
            other => panic!("god_op:{op} unexpected reply: {other:?}"),
        }
    }

    // Shatter a sect and verify both prose scrubbing AND structured `sect_id` pulse routing.
    let shatter_target = sects[1].clone();
    let shatter_reply = god_op(
        &mut host,
        "shatter_sect",
        Some(shatter_target.clone()),
        None,
        None,
        None,
        None,
    )?;
    if let Reply::ActionAck { message, .. } = shatter_reply {
        assert_prose_scrubbed(&message, "god_op:shatter_sect ack");
    } else {
        panic!("expected ActionAck from shatter_sect, got {shatter_reply:?}");
    }

    for seed_id in ["anoint_underdog", "spark_great_war"] {
        let seed_reply = post_cmd(
            &mut host,
            Command::RunStorySeed {
                seed_id: seed_id.to_owned(),
                target_id: None,
            },
        )?;
        match seed_reply {
            Reply::ActionAck { message, .. } => {
                assert_prose_scrubbed(&message, &format!("story_seed:{seed_id} ack"));
            }
            Reply::Error { error } => {
                // Only tolerate domain preconditions if world lacks a second sect after shatter
                assert_prose_scrubbed(&error.message, &format!("story_seed:{seed_id} err"));
            }
            other => panic!("story_seed:{seed_id} unexpected reply: {other:?}"),
        }
    }

    let Reply::GodModeState(gm_after) = query_view(&mut host, ViewReq::GodModeState, "en")? else {
        panic!("expected GodModeState");
    };
    assert_prose_scrubbed(
        gm_after.last_op_summary.as_deref().unwrap_or(""),
        "GodModeState.last_op_summary",
    );

    let Reply::ObserverDashboard(dash) = query_view(&mut host, ViewReq::ObserverDashboard, "en")?
    else {
        panic!("expected ObserverDashboard");
    };
    for (idx, h) in dash.recent_headlines.iter().enumerate() {
        assert_prose_scrubbed(h, &format!("recent_headlines[{idx}]"));
    }
    for (idx, pe) in dash.recent_pulse_entries.iter().flatten().enumerate() {
        assert_prose_scrubbed(
            &pe.headline,
            &format!("recent_pulse_entries[{idx}].headline"),
        );
    }
    for (idx, r) in dash.ripple_log.iter().flatten().enumerate() {
        assert_prose_scrubbed(&r.summary, &format!("ripple_log[{idx}].summary"));
    }
    assert!(
        dash.recent_pulse_entries
            .iter()
            .flatten()
            .any(|pe| pe.sect_id.as_deref() == Some(shatter_target.as_str())),
        "divine_shatter_sect pulse entry must retain structured sect_id `{shatter_target}` after prose scrubbing"
    );
    Ok(())
}

#[test]
fn t085_fact_first_chronicles_with_hooks_and_clean_placeholders() -> TestRes {
    let make_ev = |id: &str, text_key: &str, params: Value| -> EventRecord {
        let mut tp = OrdMap::new();
        if let Some(obj) = params.as_object() {
            for (k, v) in obj {
                tp.insert(k.clone(), v.clone());
            }
        }
        EventRecord {
            id: id.to_owned(),
            year: 1205,
            season: 1,
            event_type: Some(text_key.trim_start_matches("history.").to_owned()),
            kind: Some(text_key.trim_start_matches("history.").to_owned()),
            text: "Rumour: Word from Cloudspire says {broken_token} fell.".to_owned(),
            text_key: Some(text_key.to_owned()),
            text_params: Some(tp),
            news: Some(true),
            data: Some(params),
            ..EventRecord::default()
        }
    };

    let duel_kill_ev = make_ev(
        "ev_t085_dk",
        "history.tick_duel_kill",
        json!({
            "winner_name": "Han Li",
            "loser_name": "Mo Juren",
            "place": "Cloudspire",
            "winning_art": "Azure Bamboo Cloudsword",
            "relic_name": "Heavenly Palm Vial",
            "memory_hook": "ended a 12-year blood feud",
        }),
    );
    let hooks = extract_chronicle_hooks(&duel_kill_ev, None, None, "en");
    assert_eq!(
        hooks.winning_art.as_deref(),
        Some("Azure Bamboo Cloudsword")
    );
    assert_eq!(hooks.relic_name.as_deref(), Some("Heavenly Palm Vial"));
    assert_eq!(
        hooks.memory_hook.as_deref(),
        Some("ended a 12-year blood feud")
    );

    let relic_only_ev = make_ev(
        "ev_t085_relic",
        "history.tick_duel_kill",
        json!({
            "winner_name": "Han Li",
            "loser_name": "Mo Juren",
            "place": "Cloudspire",
            "relic_name": "Heavenly Palm Vial",
        }),
    );
    for locale in ["en", "vi", "zh_CN"] {
        let relic_line = format_fact_first_chronicle(&relic_only_ev, None, None, locale)
            .expect("relic-hook duel kill must format");
        assert!(
            relic_line.contains("Heavenly Palm Vial"),
            "relic hook missing when winning_art absent ({locale}): {relic_line:?}"
        );
        for (label, ev) in [
            ("tick_duel_kill", duel_kill_ev.clone()),
            (
                "tick_breakthrough",
                make_ev(
                    "ev_bt",
                    "history.tick_breakthrough",
                    json!({
                        "actor_name": "Lin Qing",
                        "realm_index": 2,
                        "place": "Jade Peak",
                        "winning_art": "Nine Heavens Lotus Sutra",
                    }),
                ),
            ),
            (
                "artifact_looted",
                make_ev(
                    "ev_art",
                    "history.artifact_looted",
                    json!({
                        "actor_name": "Su Wan",
                        "item_name": "Starfall Cauldron",
                        "place": "Sunken Vault",
                    }),
                ),
            ),
            (
                "tick_death",
                make_ev(
                    "ev_death",
                    "history.tick_death",
                    json!({
                        "actor_name": "Elder Zhou",
                        "cause": "tribulation",
                        "place": "Thunder Ridge",
                    }),
                ),
            ),
        ] {
            let line = format_fact_first_chronicle(&ev, None, None, locale)
                .expect("fact-first formatter must handle canonical kinds");
            assert!(
                !line.contains('{') && !line.contains('}'),
                "broken placeholder in {label}/{locale}: {line:?}"
            );
            for filler in ["Rumour:", "Tin đồn:", "传闻：", "Word from "] {
                assert!(
                    !line.starts_with(filler),
                    "filler prefix `{filler}` leaked in {label}/{locale}: {line:?}"
                );
            }
            let lead = line
                .split(" — ")
                .next()
                .and_then(|s| s.split('（').next())
                .unwrap_or(&line);
            assert!(
                lead.chars().count() <= 68,
                "core lead too long ({} chars) in {label}/{locale}: {lead:?}",
                lead.chars().count()
            );
            if label == "tick_duel_kill" {
                assert!(
                    line.starts_with("Han Li"),
                    "Who-first order violated in {label}/{locale}: {line:?}"
                );
                assert!(
                    line.contains("Azure Bamboo Cloudsword"),
                    "winning art hook missing in {label}/{locale}: {line:?}"
                );
                assert!(
                    line.contains("ended a 12-year blood feud"),
                    "memory hook missing in {label}/{locale}: {line:?}"
                );
            }
        }
    }

    // Placeholder sanitizer strips unresolved `{foo}` without breaking valid punctuation.
    let dirty = "Han Li slew {missing_foe} at {place} using {winning_art}.";
    let clean = sanitize_chronicle_placeholders(dirty);
    assert!(
        !clean.contains('{') && !clean.contains('}'),
        "dirty={clean:?}"
    );

    // End-to-end NewsFeed check through SimHost across EN / VI / ZH.
    let mut host = new_game(9103, false, Some("one_life"))?;
    let eid = EventId::from_u32(host.db_mut().alloc_id("events")).expect("event id");
    let eid_s = eid.to_string();
    let mut news_ev = duel_kill_ev;
    news_ev.id = eid_s.clone();
    news_ev.year = i64::from(host.year());
    news_ev.season = i64::from(host.season());
    host.db_mut().events.insert(eid, news_ev);
    for locale in ["en", "vi", "zh_CN"] {
        let Reply::NewsFeed(feed) = query_view(
            &mut host,
            ViewReq::NewsFeed {
                category: None,
                offset: 0,
                limit: 20,
                query: None,
                major_only: Some(false),
                watched_only: Some(false),
            },
            locale,
        )?
        else {
            panic!("expected NewsFeed");
        };
        let ev = feed
            .rows
            .iter()
            .find(|e| e.id == eid_s)
            .expect("injected event must appear in NewsFeed");
        let plain = strip_entity_markup(&ev.text_markup);
        assert!(
            plain.starts_with("Han Li"),
            "NewsFeed({locale}) must render Fact-First Who lead: {:?}",
            ev.text_markup
        );
        assert!(
            !plain.contains('{') && !plain.contains('}'),
            "NewsFeed({locale}) leaked placeholder: {:?}",
            ev.text_markup
        );
        assert!(
            plain.contains("Azure Bamboo Cloudsword"),
            "NewsFeed({locale}) must include winning art hook: {:?}",
            ev.text_markup
        );
    }
    Ok(())
}

fn setup_dead_continue_player(host: &mut SimHost) -> TestRes<(String, String)> {
    let dead_pid_s = host.session().player_id.clone();
    let dead_pid: PersonId = parse_prefixed_id("p", &dead_pid_s).ok_or("valid player pid")?;
    let heir_pid_s = host
        .db()
        .people
        .iter()
        .find(|(pid, p)| {
            *pid != dead_pid && p.alive && !p.is_beast && p.realm_index == 0 && p.age < 45.0
        })
        .map(|(pid, _)| pid.to_string())
        .ok_or("need a young living QR heir candidate")?;
    let heir_pid: PersonId = parse_prefixed_id("p", &heir_pid_s).ok_or("valid heir pid")?;

    // Link heir as disciple and mark player dead in Continue succession state.
    if let Some(p) = host.db_mut().people.get_mut(dead_pid) {
        p.alive = false;
        p.vitality = 0.0;
    }
    if let Some(h) = host.db_mut().people.get_mut(heir_pid) {
        h.master_id = Some(dead_pid_s.clone());
        h.realm_index = 0;
        h.age = 20.0;
        h.vitality = 1.0;
    }
    host.db_mut().rebuild_indices();
    host.session_mut().playthrough_mode = "continue".to_owned();
    host.session_mut().playthrough_status = "succession".to_owned();
    host.session_mut().life_over = true;
    host.session_mut().epitaph = "Fell defending the Dao.".to_owned();
    Ok((dead_pid_s, heir_pid_s))
}

#[test]
fn t101_watch_first_succeed_later_continue_heir_rebirth_and_finalize() -> TestRes {
    // Case A: Continue mode -> Watch First (detach post-death) -> pass seasons -> SucceedLife to Heir.
    let mut host = new_game(9104, false, Some("continue"))?;
    let (dead_pid, heir_pid) = setup_dead_continue_player(&mut host)?;

    post_ok(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    assert!(
        !host.session().life_over,
        "life_over cleared while watching"
    );
    assert!(
        host.session().player_id.is_empty(),
        "detached into observer"
    );
    assert!(is_observer_mode(&mut host)?, "observer mode active");

    let Reply::ObserverDashboard(dash) = query_view(&mut host, ViewReq::ObserverDashboard, "en")?
    else {
        panic!("expected ObserverDashboard");
    };
    assert_eq!(dash.deferred_succession_open, Some(true));
    assert_eq!(
        dash.deferred_succession_pid.as_deref(),
        Some(dead_pid.as_str())
    );

    let Reply::WorldSummary(ws) = query_view(&mut host, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(ws.deferred_succession_open, Some(true));

    let Reply::SuccessionDetail(sd) = query_view(&mut host, ViewReq::SuccessionDetail, "en")?
    else {
        panic!("expected SuccessionDetail");
    };
    assert_eq!(sd.deferred_succession_open, Some(true));
    assert!(
        sd.heirs.iter().any(|c| c.person_id == heir_pid),
        "heir {heir_pid} must be selectable while watching post-death"
    );

    // Watch 2 seasons in Observer Mode; ledger audit must stay 100% clean.
    for _ in 0..2 {
        post_ok(
            &mut host,
            Command::PassSeason {
                observer_only: true,
            },
        )?;
        assert!(
            host.db().audit().is_ok(),
            "audit failed while watching with deferred Continue estate: {:?}",
            host.db().audit()
        );
    }

    // Now succeed into the heir!
    post_ok(
        &mut host,
        Command::SucceedLife {
            heir_id: Some(heir_pid.clone()),
            inherit_abode: Some(true),
            reattune_abode: None,
            priority_item_ids: None,
            extra_perks: None,
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    )?;
    assert_eq!(host.session().player_id, heir_pid);
    assert!(!is_observer_mode(&mut host)?);
    let Reply::WorldSummary(ws_after) = query_view(&mut host, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(ws_after.deferred_succession_open, Some(false));
    assert!(
        host.db().audit().is_ok(),
        "audit after deferred heir succession: {:?}",
        host.db().audit()
    );

    // Case B: Watch First -> Rebirth after watching.
    let mut host_b = new_game(9105, false, Some("continue"))?;
    let (_dead_b, _heir_b) = setup_dead_continue_player(&mut host_b)?;
    post_ok(
        &mut host_b,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    post_ok(
        &mut host_b,
        Command::PassSeason {
            observer_only: true,
        },
    )?;
    post_ok(
        &mut host_b,
        Command::SucceedLife {
            heir_id: None,
            inherit_abode: None,
            reattune_abode: None,
            priority_item_ids: None,
            extra_perks: None,
            rebirth_name: Some("Reborn Wanderer".to_owned()),
            rebirth_gender: Some("f".to_owned()),
            rebirth_birth_mode: None,
            rebirth_origin_id: Some("tan_tu".to_owned()),
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    )?;
    assert!(!host_b.session().player_id.is_empty());
    assert!(!is_observer_mode(&mut host_b)?);
    let Reply::WorldSummary(ws_b) = query_view(&mut host_b, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(ws_b.deferred_succession_open, Some(false));
    assert!(
        host_b.db().audit().is_ok(),
        "audit after deferred rebirth: {:?}",
        host_b.db().audit()
    );

    // Case C: Watch First -> explicitly finalize deferred estate without succeeding.
    let mut host_c = new_game(9106, false, Some("continue"))?;
    let (_dead_c, _heir_c) = setup_dead_continue_player(&mut host_c)?;
    post_ok(
        &mut host_c,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    post_ok(
        &mut host_c,
        Command::WorldMiscOp {
            op: "finalize_deferred_succession".to_owned(),
            target_id: None,
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
        },
    )?;
    let Reply::ObserverDashboard(dash_c) =
        query_view(&mut host_c, ViewReq::ObserverDashboard, "en")?
    else {
        panic!("expected ObserverDashboard");
    };
    assert_eq!(dash_c.deferred_succession_open, Some(false));
    assert!(host_c.db().audit().is_ok());
    Ok(())
}

#[test]
fn t101_zero_decree_clean_reclaim_sim_hash_purity_and_taint_refusals() -> TestRes {
    let mut host = new_game(9107, false, Some("one_life"))?;
    let orig_pid = host.session().player_id.clone();
    assert!(!orig_pid.is_empty());

    // Detach living player cleanly.
    post_ok(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    assert!(is_observer_mode(&mut host)?);
    assert!(host.session().player_id.is_empty());

    let Reply::ObserverDashboard(dash) = query_view(&mut host, ViewReq::ObserverDashboard, "en")?
    else {
        panic!("expected ObserverDashboard");
    };
    assert_eq!(dash.can_clean_reclaim, Some(true));
    assert_eq!(dash.reclaim_person_id.as_deref(), Some(orig_pid.as_str()));
    assert_eq!(dash.clean_reclaim_reason, None);
    assert_eq!(dash.temporary_incarnation, Some(false));
    assert_eq!(dash.can_return_to_god_view, Some(false));

    // Verify ADR-0017 sim_hash invariance while watching read-only across twin detached saves.
    let save_b64 = match post_ok(&mut host, Command::SaveSnapshot)? {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => panic!("expected SaveSnapshot, got {other:?}"),
    };
    let mut twin = SimHost::new(1);
    twin.attach_game_data(shared_gd()?);
    post_ok(
        &mut twin,
        Command::LoadTtd2 {
            base64_bytes: save_b64,
        },
    )?;

    // Query all observer views on `host` only (zero side effects on sim_hash).
    let _ = query_view(&mut host, ViewReq::ObserverDashboard, "en")?;
    let _ = query_view(&mut host, ViewReq::GodModeState, "en")?;
    let _ = query_view(&mut host, ViewReq::WorldSummary, "en")?;
    let _ = query_view(
        &mut host,
        ViewReq::NewsFeed {
            category: None,
            offset: 0,
            limit: 15,
            query: None,
            major_only: Some(false),
            watched_only: Some(false),
        },
        "en",
    )?;
    for _ in 0..2 {
        post_ok(
            &mut host,
            Command::PassSeason {
                observer_only: true,
            },
        )?;
        post_ok(
            &mut twin,
            Command::PassSeason {
                observer_only: true,
            },
        )?;
    }
    assert_eq!(
        host.sim_hash(),
        twin.sim_hash(),
        "read-only Observer views must keep sim_hash 100% invariant"
    );

    // Clean zero-decree reclaim via SetObserverMode { enabled: false, detach: false }.
    post_ok(
        &mut host,
        Command::SetObserverMode {
            enabled: false,
            detach: false,
        },
    )?;
    assert_eq!(host.session().player_id, orig_pid);
    assert!(!is_observer_mode(&mut host)?);
    assert!(
        !host.session().cheated,
        "clean reclaim must NOT set cheated"
    );
    assert_eq!(host.session().playthrough_mode, "one_life");
    assert!(host.db().audit().is_ok());

    // Detach again and reclaim via WorldMiscOp { op: "reclaim_original_body" }.
    post_ok(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    post_ok(
        &mut host,
        Command::WorldMiscOp {
            op: "reclaim_original_body".to_owned(),
            target_id: None,
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
        },
    )?;
    assert_eq!(host.session().player_id, orig_pid);
    assert!(!is_observer_mode(&mut host)?);
    assert!(!host.session().cheated);
    assert_eq!(host.session().playthrough_mode, "one_life");
    assert!(host.db().audit().is_ok());

    // Taint 1: Storyteller rules altered -> clean reclaim refused with `storyteller_tainted`.
    let mut host_st = new_game(9108, false, Some("one_life"))?;
    post_ok(
        &mut host_st,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    post_ok(
        &mut host_st,
        Command::SetStorytellerRules {
            preset: "custom".to_owned(),
            overrides: std::collections::BTreeMap::from([(
                "war_mult".to_owned(),
                "2.0".to_owned(),
            )]),
        },
    )?;
    let Reply::ObserverDashboard(dash_st) =
        query_view(&mut host_st, ViewReq::ObserverDashboard, "en")?
    else {
        panic!("expected ObserverDashboard");
    };
    assert_eq!(dash_st.can_clean_reclaim, Some(false));
    assert_eq!(
        dash_st.clean_reclaim_reason.as_deref(),
        Some("storyteller_tainted")
    );
    let err_st = post_cmd(
        &mut host_st,
        Command::SetObserverMode {
            enabled: false,
            detach: false,
        },
    )?;
    assert!(
        matches!(err_st, Reply::Error { ref error } if error.code == "storyteller_tainted"),
        "expected storyteller_tainted refusal, got {err_st:?}"
    );

    // Taint 2: Sandbox enabled -> clean reclaim refused with `sandbox_tainted`.
    let mut host_sb = new_game(9109, false, Some("one_life"))?;
    post_ok(
        &mut host_sb,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    post_ok(&mut host_sb, Command::EnableSandboxMode)?;
    let Reply::ObserverDashboard(dash_sb) =
        query_view(&mut host_sb, ViewReq::ObserverDashboard, "en")?
    else {
        panic!("expected ObserverDashboard");
    };
    assert_eq!(dash_sb.can_clean_reclaim, Some(false));
    assert_eq!(
        dash_sb.clean_reclaim_reason.as_deref(),
        Some("sandbox_tainted")
    );
    let err_sb = post_cmd(
        &mut host_sb,
        Command::WorldMiscOp {
            op: "reclaim_original_body".to_owned(),
            target_id: None,
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
        },
    )?;
    assert!(
        matches!(err_sb, Reply::Error { ref error } if error.code == "sandbox_tainted"),
        "expected sandbox_tainted refusal, got {err_sb:?}"
    );

    // Taint 3: Original body died while watching -> refused with `original_body_dead`.
    let mut host_dead = new_game(9110, false, Some("one_life"))?;
    let dead_orig = host_dead.session().player_id.clone();
    post_ok(
        &mut host_dead,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    let dead_pid: PersonId = parse_prefixed_id("p", &dead_orig).expect("pid");
    if let Some(p) = host_dead.db_mut().people.get_mut(dead_pid) {
        p.alive = false;
    }
    host_dead.db_mut().rebuild_indices();
    let err_dead = post_cmd(
        &mut host_dead,
        Command::SetObserverMode {
            enabled: false,
            detach: false,
        },
    )?;
    assert!(
        matches!(err_dead, Reply::Error { ref error } if error.code == "original_body_dead"),
        "expected original_body_dead refusal, got {err_dead:?}"
    );
    Ok(())
}

#[test]
fn t101_temporary_incarnation_and_return_to_god_view() -> TestRes {
    // Living non-sandbox mortal cannot use return_to_god_view.
    let mut mortal = new_game(9111, false, Some("one_life"))?;
    let err_mortal = post_cmd(
        &mut mortal,
        Command::WorldMiscOp {
            op: "return_to_god_view".to_owned(),
            target_id: None,
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
        },
    )?;
    assert!(
        matches!(err_mortal, Reply::Error { ref error } if error.code == "not_temporary_incarnation"),
        "expected not_temporary_incarnation, got {err_mortal:?}"
    );

    // Sandbox Observer possesses an NPC -> temporary_incarnation & can_return_to_god_view = true.
    let mut host = new_game(9112, true, None)?;
    post_ok(&mut host, Command::EnableSandboxMode)?;
    let npc_id = host
        .db()
        .people
        .iter()
        .find(|(_, p)| p.alive && !p.is_beast)
        .map(|(pid, _)| pid.to_string())
        .expect("living NPC");
    post_ok(
        &mut host,
        Command::PossessNpc {
            person_id: npc_id.clone(),
        },
    )?;
    assert_eq!(host.session().player_id, npc_id);
    assert!(!is_observer_mode(&mut host)?);

    let Reply::WorldSummary(ws) = query_view(&mut host, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(ws.temporary_incarnation, Some(true));
    assert_eq!(ws.can_return_to_god_view, Some(true));

    let Reply::ObserverDashboard(dash) = query_view(&mut host, ViewReq::ObserverDashboard, "en")?
    else {
        panic!("expected ObserverDashboard");
    };
    assert_eq!(dash.temporary_incarnation, Some(true));
    assert_eq!(dash.can_return_to_god_view, Some(true));

    // Return cleanly to God View.
    post_ok(
        &mut host,
        Command::WorldMiscOp {
            op: "return_to_god_view".to_owned(),
            target_id: None,
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
        },
    )?;
    assert!(is_observer_mode(&mut host)?);
    assert!(host.session().player_id.is_empty());
    let Reply::WorldSummary(ws_back) = query_view(&mut host, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(ws_back.temporary_incarnation, Some(false));
    assert_eq!(ws_back.can_return_to_god_view, Some(false));
    assert!(host.db().audit().is_ok());
    Ok(())
}

#[test]
fn t106_advisor_summary_and_world_summary_turn_metadata() -> TestRes {
    let mut host = new_game(9113, false, Some("one_life"))?;
    let pid_s = host.session().player_id.clone();
    let pid: PersonId = parse_prefixed_id("p", &pid_s).expect("player pid");
    let gd = shared_gd()?;

    // Give the player a Cave Abode with an active alchemy furnace & a ripe planted herb on plot 0.
    let first_herb_id = gd
        .items_herbs
        .herbs
        .iter()
        .next()
        .map(|(_, k, _)| k.to_owned())
        .expect("at least one herb definition");
    let planted_iid = ItemId::from_u32(host.db_mut().alloc_id("items")).expect("item id");
    host.db_mut().upsert_item(
        planted_iid,
        ItemRecord {
            id: planted_iid.to_string(),
            template_id: Some(first_herb_id),
            owner_id: Some(pid_s.clone()),
            kind: Some("herb".to_owned()),
            plot: Some(json!(0)),
            age: Some(25.0),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );

    // Grant herb ingredients satisfying the first alchemy recipe + unlock alchemy furnace.
    let recipes = sim_rules::crafting::alchemy::all_recipes_from_gd(&gd);
    let target_rec = recipes
        .iter()
        .find(|r| !r.ingredients.is_empty())
        .expect("at least one alchemy recipe with ingredients");
    for ing in &target_rec.ingredients {
        match ing {
            sim_rules::crafting::alchemy::RecipeIngredient::MainHerb {
                herb_id,
                min_age,
                qty,
            } => {
                let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).expect("item id");
                host.db_mut().upsert_item(
                    iid,
                    ItemRecord {
                        id: iid.to_string(),
                        template_id: Some(herb_id.clone()),
                        owner_id: Some(pid_s.clone()),
                        kind: Some("herb".to_owned()),
                        age: Some((*min_age).max(10.0) + 5.0),
                        qty: Some(f64::from(*qty) + 2.0),
                        ..ItemRecord::default()
                    },
                );
            }
            sim_rules::crafting::alchemy::RecipeIngredient::ElementValue { element, value } => {
                if let Some((_, hk, _)) = gd.items_herbs.herbs.iter().find(|(_, _, h)| {
                    h.element == *element || h.elements.iter().any(|e| e == element)
                }) {
                    let iid = ItemId::from_u32(host.db_mut().alloc_id("items")).expect("item id");
                    host.db_mut().upsert_item(
                        iid,
                        ItemRecord {
                            id: iid.to_string(),
                            template_id: Some(hk.to_owned()),
                            owner_id: Some(pid_s.clone()),
                            kind: Some("herb".to_owned()),
                            age: Some(50.0),
                            qty: Some((*value).max(5.0) + 5.0),
                            ..ItemRecord::default()
                        },
                    );
                }
            }
        }
    }
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.abode_grade = Some(1);
        p.extras
            .insert("abode_works".to_owned(), json!(["alchemy_furnace"]));
        p.extras
            .insert("known_recipes".to_owned(), json!([target_rec.id.clone()]));
    }
    host.db_mut().rebuild_indices();

    let Reply::WorldSummary(ws) = query_view(&mut host, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(ws.season_time_used, Some(0.0));
    let adv = ws.advisor.expect("living mortal must have advisor summary");
    assert_eq!(
        adv.ripe_herb_plot_indices.as_deref(),
        Some(&[0_u32][..]),
        "plot 0 must be reported ripe for 1-click Harvest All"
    );
    assert!(adv.alchemy_ready, "alchemy_ready must be true");
    assert!(
        adv.quick_brew_recipe_id.is_some(),
        "quick_brew_recipe_id must populate when recipe ingredients are ready"
    );
    assert!(
        adv.quick_brew_recipe_name
            .as_deref()
            .is_some_and(|s| !s.is_empty()),
        "quick_brew_recipe_name must be non-empty"
    );
    Ok(())
}

// ============================================================================
// Wave 6A Step-3 Interrogation Regression Contracts (`RC-W6AR6-01` .. `RC-W6AR6-08`)
// ============================================================================

fn open_test_abode_and_beast(
    host: &mut SimHost,
    owner_pid: PersonId,
) -> TestRes<(sim_core::PlaceId, PersonId)> {
    let owner_s = owner_pid.to_string();
    let home = host
        .db()
        .people
        .get(owner_pid)
        .and_then(|p| p.home_id.clone().or_else(|| p.location_id.clone()))
        .ok_or("missing owner home/location")?;
    let lid: sim_core::PlaceId = parse_prefixed_id("l", &home).ok_or("bad home place id")?;
    if let Some(p) = host.db_mut().people.get_mut(owner_pid) {
        p.home_id = Some(home.clone());
        p.abode_grade = Some(2);
    }
    if let Some(pl) = host.db_mut().places.get_mut(lid) {
        pl.qi = Some(json!({
            "abode": {
                "owner": owner_s,
                "grade": 2,
                "state": "claimed",
                "dormant": []
            }
        }));
    }
    let beast_pid = PersonId::from_u32(host.db_mut().alloc_id("people")).ok_or("beast id")?;
    let beast_s = beast_pid.to_string();
    host.db_mut().people.insert(
        beast_pid,
        sim_data::PersonRecord {
            id: beast_s.clone(),
            name: "Azure Spirit Fox".to_owned(),
            alive: true,
            is_beast: true,
            owner_id: Some(owner_pid.to_string()),
            location_id: Some(home),
            realm_index: 0,
            age: 8.0,
            vitality: 1.0,
            ..sim_data::PersonRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(owner_pid) {
        p.beasts.push(serde_json::Value::String(beast_s));
    }
    host.db_mut().rebuild_indices();
    Ok((lid, beast_pid))
}

#[test]
fn t101_watch_then_rebirth_ttd2_save_load_roundtrip_and_redetach_idempotence() -> TestRes {
    let mut host = new_game(9201, false, Some("continue"))?;
    let dead_pid_s = host.session().player_id.clone();
    let dead_pid: PersonId = parse_prefixed_id("p", &dead_pid_s).ok_or("player pid")?;
    host.db_mut().ledger.mint(
        &sim_state::Holder::Player,
        600.0,
        &sim_state::MoneyCause::Mine,
    )?;
    let (abode_lid, beast_pid) = open_test_abode_and_beast(&mut host, dead_pid)?;
    let (_dead_s, heir_pid) = setup_dead_continue_player(&mut host)?;

    // Enter Watch-Then-Rebirth.
    post_ok(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    // Idempotent second detach MUST NOT destroy deferred Continue estate, abode, or beast!
    post_ok(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    assert!(
        host.db().ledger.balance(&sim_state::Holder::Player) >= 500.0,
        "re-detach must preserve Holder::Player estate stones"
    );
    assert_eq!(
        host.db()
            .places
            .get(abode_lid)
            .and_then(|pl| pl.qi.as_ref())
            .and_then(|q| q.get("abode"))
            .and_then(|a| a.get("state"))
            .and_then(Value::as_str),
        Some("claimed"),
        "re-detach must keep Cave Abode intact"
    );
    assert_eq!(
        host.db()
            .people
            .get(beast_pid)
            .and_then(|b| b.owner_id.as_deref()),
        Some(dead_pid_s.as_str()),
        "re-detach must keep Spirit Beast held for heir"
    );

    // SaveToSlot + SaveSnapshot -> LoadTtd2 into fresh SimHost must round-trip cleanly!
    post_ok(
        &mut host,
        Command::SaveToSlot {
            slot_id: "slot_1".to_owned(),
            label: "Watch-Then-Rebirth".to_owned(),
        },
    )?;
    let hash_before = host.sim_hash();
    let b64 = match post_ok(&mut host, Command::SaveSnapshot)? {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => panic!("expected SaveSnapshot, got {other:?}"),
    };
    let mut loaded = SimHost::new(1);
    loaded.attach_game_data(shared_gd()?);
    post_ok(&mut loaded, Command::LoadTtd2 { base64_bytes: b64 })?;
    assert_eq!(
        loaded.sim_hash(),
        hash_before,
        "TTD2 roundtrip in Watch-Then-Rebirth must preserve bit-identical sim_hash"
    );
    assert!(is_observer_mode(&mut loaded)?);
    let Reply::WorldSummary(ws_loaded) = query_view(&mut loaded, ViewReq::WorldSummary, "en")?
    else {
        panic!("expected WorldSummary");
    };
    assert_eq!(ws_loaded.deferred_succession_open, Some(true));

    // Pass 1 season, then SucceedLife into heir verifying inherited estate & zero corpse LT.
    post_ok(
        &mut loaded,
        Command::PassSeason {
            observer_only: true,
        },
    )?;
    post_ok(
        &mut loaded,
        Command::SucceedLife {
            heir_id: Some(heir_pid.clone()),
            inherit_abode: Some(true),
            reattune_abode: None,
            priority_item_ids: None,
            extra_perks: None,
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    )?;
    assert_eq!(loaded.session().player_id, heir_pid);
    assert!(
        loaded.db().ledger.balance(&sim_state::Holder::Player) > 0.0,
        "heir must inherit preserved stones"
    );
    assert_eq!(
        loaded
            .db()
            .ledger
            .balance(&sim_state::Holder::Npc(dead_pid)),
        0.0,
        "dead predecessor corpse must hold 0 LT"
    );
    assert!(loaded.db().audit().is_ok());

    // Anti-forgery check: empty session.player_id with a LIVING ledger.player_id MUST still fail!
    let mut forged = new_game(9202, false, Some("continue"))?;
    forged.session_mut().player_id.clear();
    forged.session_mut().playthrough_status = "observer".to_owned();
    let forge_res = post_cmd(&mut forged, Command::SaveSnapshot)?;
    assert!(
        matches!(forge_res, Reply::Error { .. }),
        "forged living empty player_id save must fail closed, got {forge_res:?}"
    );
    Ok(())
}

#[test]
fn t101_watch_then_rebirth_enable_sandbox_and_possess_settles_estate_cleanly() -> TestRes {
    let mut host = new_game(9203, false, Some("continue"))?;
    let dead_pid_s = host.session().player_id.clone();
    let dead_pid: PersonId = parse_prefixed_id("p", &dead_pid_s).ok_or("player pid")?;
    host.db_mut().ledger.mint(
        &sim_state::Holder::Player,
        500.0,
        &sim_state::MoneyCause::Mine,
    )?;
    let (abode_lid, beast_pid) = open_test_abode_and_beast(&mut host, dead_pid)?;
    let (_dead_s, _heir_pid) = setup_dead_continue_player(&mut host)?;

    post_ok(
        &mut host,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;

    // Enabling Sandbox settles the deferred estate immediately so saves stay valid & 0 LT strands.
    post_ok(&mut host, Command::EnableSandboxMode)?;
    assert!(
        host.db().ledger.player_id().is_none(),
        "ledger.player_id must be cleared after EnableSandboxMode settles deferred estate"
    );
    assert_eq!(
        host.db().ledger.balance(&sim_state::Holder::Npc(dead_pid)),
        0.0,
        "dead predecessor Holder::Npc must have 0 LT"
    );
    let dead_non_player_lt_nz = host
        .db()
        .people
        .iter()
        .filter(|(pid, p)| !p.alive && host.db().ledger.player_id() != Some(*pid))
        .filter(|(pid, _)| host.db().ledger.balance(&sim_state::Holder::Npc(*pid)) > 1e-6)
        .count();
    assert_eq!(
        dead_non_player_lt_nz, 0,
        "zero dead non-players may hold positive LT"
    );
    assert_eq!(
        host.db()
            .places
            .get(abode_lid)
            .and_then(|pl| pl.qi.as_ref())
            .and_then(|q| q.get("abode"))
            .and_then(|a| a.get("state"))
            .and_then(Value::as_str),
        Some("ruin"),
        "deferred Cave Abode must be ruined once Sandbox settles estate"
    );
    assert!(
        host.db()
            .people
            .get(beast_pid)
            .and_then(|b| b.owner_id.as_deref())
            .is_none_or(str::is_empty),
        "deferred Spirit Beast must be released on estate settlement"
    );
    let Reply::WorldSummary(ws_sb) = query_view(&mut host, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(ws_sb.deferred_succession_open, Some(false));

    // SaveSnapshot -> LoadTtd2 MUST succeed immediately after EnableSandboxMode!
    let b64 = match post_ok(&mut host, Command::SaveSnapshot)? {
        Reply::SaveSnapshot { ttd2_base64, .. } => ttd2_base64,
        other => panic!("expected SaveSnapshot after EnableSandboxMode, got {other:?}"),
    };
    let mut loaded = SimHost::new(1);
    loaded.attach_game_data(shared_gd()?);
    post_ok(&mut loaded, Command::LoadTtd2 { base64_bytes: b64 })?;

    // PossessNpc succeeds with zero corpse LT and Formula H conservation intact.
    let target_npc = loaded
        .db()
        .people
        .iter()
        .find(|(pid, p)| *pid != dead_pid && p.alive && !p.is_beast)
        .map(|(pid, _)| pid.to_string())
        .ok_or("need living npc")?;
    post_ok(
        &mut loaded,
        Command::PossessNpc {
            person_id: target_npc.clone(),
        },
    )?;
    assert_eq!(loaded.session().player_id, target_npc);
    assert_eq!(
        loaded
            .db()
            .ledger
            .balance(&sim_state::Holder::Npc(dead_pid)),
        0.0
    );
    let people_ord: Vec<_> = loaded.db().people.keys().collect();
    let sect_ord: Vec<_> = loaded.db().sects.keys().collect();
    assert!(
        loaded.db().ledger.ledger_gap(&people_ord, &sect_ord).abs() < 1e-5,
        "Formula H conservation gap must remain 0"
    );
    assert!(loaded.db().audit().is_ok());

    // Living-detach sub-case (P2-3a): PossessNpc clears stale reclaim_person_id.
    let mut host_live = new_game(9204, false, Some("one_life"))?;
    let orig_pid_s = host_live.session().player_id.clone();
    post_ok(
        &mut host_live,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    post_ok(&mut host_live, Command::EnableSandboxMode)?;
    let other_npc = host_live
        .db()
        .people
        .iter()
        .find(|(pid, p)| pid.to_string() != orig_pid_s && p.alive && !p.is_beast)
        .map(|(pid, _)| pid.to_string())
        .ok_or("other npc")?;
    post_ok(
        &mut host_live,
        Command::PossessNpc {
            person_id: other_npc,
        },
    )?;
    let Reply::WorldSummary(ws_pos) = query_view(&mut host_live, ViewReq::WorldSummary, "en")?
    else {
        panic!("expected WorldSummary");
    };
    assert_eq!(
        ws_pos.reclaim_person_id, None,
        "PossessNpc must clear stale detached_original_pid"
    );
    Ok(())
}

#[test]
fn t085_live_bilingual_events_fact_first_memory_hook_and_utf8_safety() -> TestRes {
    let mut host = new_game(9205, false, Some("one_life"))?;
    let pids: Vec<PersonId> = host
        .db()
        .people
        .iter()
        .filter(|(_, p)| p.alive && !p.is_beast)
        .take(2)
        .map(|(pid, _)| pid)
        .collect();
    assert!(pids.len() >= 2);
    let (p1, p2) = (pids[0], pids[1]);
    let (p1_s, p2_s) = (p1.to_string(), p2.to_string());
    let first_tech = shared_gd()?
        .items_cong_phap
        .templates
        .iter()
        .next()
        .map(|(_, k, d)| (k.to_owned(), d.name.clone()))
        .ok_or("tech")?;
    if let Some(rec) = host.db_mut().people.get_mut(p1) {
        rec.name = "Lâm Thanh Huyền".to_owned();
        rec.main_tech = Some(first_tech.0.clone());
        rec.memories = vec![
            json!({ "kind": "feud", "other_id": p2_s }),
            json!({ "kind": "chat", "other_id": p2_s }),
        ];
    }
    if let Some(rec) = host.db_mut().people.get_mut(p2) {
        rec.name = "韩立".to_owned();
    }

    let yr = i64::from(host.year());
    let sn = i64::from(host.season());
    let mut dk_data = serde_json::Map::new();
    dk_data.insert("text_key".to_owned(), json!("history.tick_duel_kill"));
    dk_data.insert("winner_id".to_owned(), json!(p1_s));
    dk_data.insert("loser_id".to_owned(), json!(p2_s));
    dk_data.insert("winner_name".to_owned(), json!("Lâm Thanh Huyền"));
    dk_data.insert("loser_name".to_owned(), json!("韩立"));
    dk_data.insert("place".to_owned(), json!("Cloudspire"));
    let dk_eid = sim_world::bilingual::log_bilingual(
        host.db_mut(),
        sim_world::bilingual::BilingualEvent {
            year: yr,
            season: sn,
            event_type: "tick_duel_kill".to_owned(),
            vi: "Tin đồn: Word from Cloudspire về trận huyết chiến.".to_owned(),
            en: "Word from Cloudspire: A bitter duel ended in blood.".to_owned(),
            news: true,
            people: vec![p1_s.clone(), p2_s.clone()],
            places: Vec::new(),
            data: dk_data,
        },
    )
    .ok_or("log_bilingual dk")?;

    let mut old_age_data = serde_json::Map::new();
    old_age_data.insert("text_key".to_owned(), json!("history.tick_death"));
    old_age_data.insert("actor_id".to_owned(), json!(p1_s));
    old_age_data.insert("actor_name".to_owned(), json!("Lâm Thanh Huyền"));
    old_age_data.insert("realm_index".to_owned(), json!(2));
    old_age_data.insert("cause".to_owned(), json!("old_age"));
    let oa_eid = sim_world::bilingual::log_bilingual(
        host.db_mut(),
        sim_world::bilingual::BilingualEvent {
            year: yr,
            season: sn,
            event_type: "tick_death".to_owned(),
            vi: "Tin đồn: Lâm Thanh Huyền tọa hóa.".to_owned(),
            en: "Word from afar: Lâm Thanh Huyền passed away.".to_owned(),
            news: true,
            people: vec![p1_s.clone()],
            places: Vec::new(),
            data: old_age_data,
        },
    )
    .ok_or("log_bilingual old_age")?;

    let mut bt_data = serde_json::Map::new();
    bt_data.insert("text_key".to_owned(), json!("history.tick_breakthrough"));
    bt_data.insert("actor_id".to_owned(), json!(p2_s));
    bt_data.insert("actor_name".to_owned(), json!("韩立"));
    bt_data.insert("realm_index".to_owned(), json!(2));
    let bt_eid = sim_world::bilingual::log_bilingual(
        host.db_mut(),
        sim_world::bilingual::BilingualEvent {
            year: yr,
            season: sn,
            event_type: "tick_breakthrough".to_owned(),
            vi: "Khí tức xao động khi đột phá.".to_owned(),
            en: "Qi stirred across the mountain as breakthrough occurred.".to_owned(),
            news: true,
            people: vec![p2_s.clone()],
            places: Vec::new(),
            data: bt_data,
        },
    )
    .ok_or("log_bilingual bt")?;

    // Bespoke non-chronicle event with dirty `{raw_tok}` in text_params["en"].
    let custom_eid = EventId::from_u32(host.db_mut().alloc_id("events")).ok_or("custom eid")?;
    let mut custom_tp = OrdMap::new();
    custom_tp.insert("en".to_owned(), json!("Custom {raw_tok} prose"));
    host.db_mut().events.insert(
        custom_eid,
        EventRecord {
            id: custom_eid.to_string(),
            year: yr,
            season: sn,
            event_type: Some("custom_story".to_owned()),
            kind: Some("custom_story".to_owned()),
            text: "Custom {raw_tok} prose".to_owned(),
            text_params: Some(custom_tp),
            news: Some(true),
            ..EventRecord::default()
        },
    );

    let (dk_id_s, oa_id_s, bt_id_s, cu_id_s) = (
        dk_eid.to_string(),
        oa_eid.to_string(),
        bt_eid.to_string(),
        custom_eid.to_string(),
    );
    for locale in ["en", "vi", "zh_CN"] {
        let Reply::NewsFeed(feed) = query_view(
            &mut host,
            ViewReq::NewsFeed {
                category: None,
                offset: 0,
                limit: 30,
                query: None,
                major_only: Some(false),
                watched_only: Some(false),
            },
            locale,
        )?
        else {
            panic!("expected NewsFeed");
        };
        let find_txt = |id: &str| {
            feed.rows
                .iter()
                .find(|r| r.id == id)
                .map(|r| strip_entity_markup(&r.text_markup))
                .unwrap_or_else(|| panic!("missing event {id} in NewsFeed({locale})"))
        };
        let dk_txt = find_txt(&dk_id_s);
        assert!(
            dk_txt.starts_with("Lâm Thanh Huyền"),
            "live log_bilingual duel_kill({locale}) must be Who-first: {dk_txt:?}"
        );
        for banned in ["Word from ", "A bitter duel", "Tin đồn:"] {
            assert!(
                !dk_txt.contains(banned),
                "legacy copy `{banned}` leaked into {locale}: {dk_txt:?}"
            );
        }
        assert!(
            dk_txt.contains(&first_tech.1),
            "winning art hook missing in {locale}: {dk_txt:?}"
        );
        let feud_marker = match locale {
            "vi" => "giải quyết cựu thù",
            "zh_CN" => "了结旧怨",
            _ => "settling an old feud",
        };
        assert!(
            dk_txt.contains(feud_marker),
            "older feud memory must survive newer chat memory ({locale}): {dk_txt:?}"
        );

        let oa_txt = find_txt(&oa_id_s);
        assert!(
            oa_txt.starts_with("Lâm Thanh Huyền"),
            "old_age death({locale}) must be Who-first: {oa_txt:?}"
        );
        if locale == "vi" {
            assert!(
                oa_txt.contains("đã tọa hóa"),
                "VI old_age death must use authentic `đã tọa hóa`: {oa_txt:?}"
            );
            assert!(
                !oa_txt.contains("bằng "),
                "VI old_age death must NOT append `bằng <tech>`: {oa_txt:?}"
            );
        } else if locale == "en" {
            assert!(
                !oa_txt.contains("using "),
                "EN old_age death must NOT append `using <tech>`: {oa_txt:?}"
            );
        }

        let bt_txt = find_txt(&bt_id_s);
        assert!(
            bt_txt.starts_with("韩立") && !bt_txt.contains("Qi stirred"),
            "live log_bilingual breakthrough({locale}) must be Fact-First: {bt_txt:?}"
        );

        if locale == "en" {
            let cu_txt = find_txt(&cu_id_s);
            assert!(
                !cu_txt.contains('{') && !cu_txt.contains('}') && cu_txt.contains("Custom"),
                "bespoke text_params[en] must scrub placeholders: {cu_txt:?}"
            );
        }
    }

    // RECHECK-W6AR6-P1-01: raw-ID-only death_events.rs record resolved with db = None
    // (as in materialize.rs & verb_lore.rs) must NEVER leak raw p*/l*/s* IDs.
    let raw_death_ev = sim_data::EventRecord {
        id: "e99999".to_owned(),
        event_type: Some("tick_duel_kill".to_owned()),
        text_key: Some("history.tick_duel_kill".to_owned()),
        text: "Hàn Lập chém Lão Quỷ tại Vân Đỉnh.".to_owned(),
        people: vec![json!("p42"), json!("p17")],
        places: vec![json!("l7")],
        data: Some(json!({
            "winner": "p42",
            "loser": "p17",
            "place": "l7",
            "cause": "duel",
        })),
        text_params: Some(sim_core::OrdMap::from_iter([
            (
                "en".to_owned(),
                json!("Han Li slew Old Ghost at Cloud Peak."),
            ),
            ("vi".to_owned(), json!("Hàn Lập chém Lão Quỷ tại Vân Đỉnh.")),
        ])),
        ..sim_data::EventRecord::default()
    };
    let empty_store = sim_data::Tier2L10nStore::default();
    for (locale, expected) in [
        ("en", "Han Li slew Old Ghost at Cloud Peak."),
        ("vi", "Hàn Lập chém Lão Quỷ tại Vân Đỉnh."),
    ] {
        let resolved = sim_story::events::l10n_chronicle::resolve_event_l10n_text_with_context(
            &raw_death_ev,
            &empty_store,
            None,
            None,
            locale,
        )
        .expect("raw-ID event with db=None must fall back to pre-named text_params");
        assert_eq!(resolved, expected);
        for leaked in ["p42", "p17", "l7"] {
            assert!(
                !resolved.contains(leaked),
                "db=None resolution leaked raw token `{leaked}` in {locale}: {resolved:?}"
            );
        }
    }
    Ok(())
}

#[test]
fn t077_catalog_owned_items_bounded_and_excludes_locked_or_planted() -> TestRes {
    let dir =
        PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../tests/sim-oracle-tests/fixtures");
    let raw = String::from_utf8(sim_data::AssetSource::read_bytes(
        &FsAssetSource::new(dir, None),
        "y200_prestate.json",
    )?)?;
    let mut host = SimHost::new(2026);
    host.attach_game_data(shared_gd()?);
    let imp = post_cmd(&mut host, Command::ImportGodotJson { json: raw })?;
    assert!(matches!(imp, Reply::WorldSummary(_)), "import: {imp:?}");

    // Pick a living NPC, watch them, and give them a sealing_job-locked item + a planted herb.
    let target_pid = host
        .db()
        .people
        .iter()
        .find(|(_, p)| p.alive && !p.is_beast)
        .map(|(pid, _)| pid)
        .ok_or("living npc")?;
    let target_s = target_pid.to_string();
    let locked_iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("locked iid")?;
    let planted_iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("planted iid")?;
    let normal_iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("normal iid")?;
    host.db_mut().upsert_item(
        locked_iid,
        ItemRecord {
            id: locked_iid.to_string(),
            owner_id: Some(target_s.clone()),
            kind: Some("artifact".to_owned()),
            name: Some("Sealed Talisman Core".to_owned()),
            tier: Some(3),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    host.db_mut().upsert_item(
        planted_iid,
        ItemRecord {
            id: planted_iid.to_string(),
            owner_id: Some(target_s.clone()),
            kind: Some("herb".to_owned()),
            name: Some("Planted Lotus".to_owned()),
            plot: Some(json!(0)),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    host.db_mut().upsert_item(
        normal_iid,
        ItemRecord {
            id: normal_iid.to_string(),
            owner_id: Some(target_s.clone()),
            kind: Some("artifact".to_owned()),
            name: Some("Free Spirit Blade".to_owned()),
            tier: Some(3),
            unique: Some(true),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = host.db_mut().people.get_mut(target_pid) {
        p.observer_watched = Some(true);
        p.extras.insert(
            "sealing_job".to_owned(),
            json!({ "item_id": locked_iid.to_string() }),
        );
    }

    let Reply::GodModeState(gm) = query_view(&mut host, ViewReq::GodModeState, "en")? else {
        panic!("expected GodModeState");
    };
    let cat = gm.catalog.expect("catalog must be populated");
    assert!(
        cat.owned_items_by_person.len() <= 64,
        "owned_items_by_person must be bounded to <= 64 owners on Y200, got {}",
        cat.owned_items_by_person.len()
    );
    let payload_bytes = serde_json::to_vec(&cat.owned_items_by_person)?.len();
    assert!(
        payload_bytes < 60_000,
        "owned_items_by_person JSON payload must be < 60 KiB, got {payload_bytes} bytes"
    );
    let owner_list = cat
        .owned_items_by_person
        .get(&target_s)
        .expect("watched priority owner must be included in top 64");
    assert!(
        owner_list
            .iter()
            .any(|it| it.item_id == normal_iid.to_string()),
        "normal artifact must be listed"
    );
    assert!(
        !owner_list
            .iter()
            .any(|it| it.item_id == locked_iid.to_string())
            && !cat
                .transferable_items
                .iter()
                .any(|it| it.item_id == locked_iid.to_string()),
        "sealing_job-locked item must be excluded from catalog"
    );
    assert!(
        !owner_list
            .iter()
            .any(|it| it.item_id == planted_iid.to_string())
            && !cat
                .transferable_items
                .iter()
                .any(|it| it.item_id == planted_iid.to_string()),
        "planted herb must be excluded from catalog"
    );
    Ok(())
}

#[test]
fn t101_clean_reclaim_preserves_paused_and_cap3_natal_and_gates_return_and_decree_taint() -> TestRes
{
    // Sub-case A: Paused Natal Treasure preserved + self-watch cleared on clean reclaim.
    let mut host_a = new_game(9206, false, Some("one_life"))?;
    let pid_a_s = host_a.session().player_id.clone();
    let pid_a: PersonId = parse_prefixed_id("p", &pid_a_s).ok_or("pid_a")?;
    let natal_a = ItemId::from_u32(host_a.db_mut().alloc_id("items")).ok_or("natal_a")?;
    host_a.db_mut().upsert_item(
        natal_a,
        ItemRecord {
            id: natal_a.to_string(),
            owner_id: Some(pid_a_s.clone()),
            kind: Some("artifact".to_owned()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = host_a.db_mut().people.get_mut(pid_a) {
        p.natal_item_id = Some(natal_a.to_string());
        p.natal_seasons = Some(14.0);
        p.natal_paused = Some(true);
    }
    post_ok(
        &mut host_a,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    for _ in 0..2 {
        post_ok(
            &mut host_a,
            Command::PassSeason {
                observer_only: true,
            },
        )?;
    }
    post_ok(
        &mut host_a,
        Command::SetObserverMode {
            enabled: false,
            detach: false,
        },
    )?;
    let pa = host_a.db().people.get(pid_a).ok_or("pa")?;
    assert_eq!(
        pa.natal_seasons,
        Some(14.0),
        "paused natal_seasons must NOT be wiped to 0.0 on clean reclaim"
    );
    assert_eq!(pa.natal_base_seasons, None);
    assert_eq!(pa.natal_anchor_season, None);
    assert_eq!(
        pa.observer_watched, None,
        "self-watch flag must clear on clean reclaim"
    );
    let Reply::ObserverDashboard(dash_a) =
        query_view(&mut host_a, ViewReq::ObserverDashboard, "en")?
    else {
        panic!("expected ObserverDashboard");
    };
    assert!(
        !dash_a.watched.iter().any(|w| w.target_id == pid_a_s),
        "reclaimed player must be pruned from watchlist"
    );

    // Sub-case B: Capability #3 2x natal nourishment accrual during clean detach.
    let mut host_b = new_game(9207, false, Some("one_life"))?;
    let pid_b_s = host_b.session().player_id.clone();
    let pid_b: PersonId = parse_prefixed_id("p", &pid_b_s).ok_or("pid_b")?;
    let natal_b = ItemId::from_u32(host_b.db_mut().alloc_id("items")).ok_or("natal_b")?;
    host_b.db_mut().upsert_item(
        natal_b,
        ItemRecord {
            id: natal_b.to_string(),
            owner_id: Some(pid_b_s.clone()),
            kind: Some("artifact".to_owned()),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    if let Some(p) = host_b.db_mut().people.get_mut(pid_b) {
        p.natal_item_id = Some(natal_b.to_string());
        p.natal_seasons = Some(10.0);
        p.natal_paused = Some(false);
        p.capabilities = Some(json!([3]));
    }
    post_ok(
        &mut host_b,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    for _ in 0..3 {
        post_ok(
            &mut host_b,
            Command::PassSeason {
                observer_only: true,
            },
        )?;
    }
    post_ok(
        &mut host_b,
        Command::SetObserverMode {
            enabled: false,
            detach: false,
        },
    )?;
    let pb = host_b.db().people.get(pid_b).ok_or("pb")?;
    assert_eq!(
        pb.natal_seasons,
        Some(16.0),
        "Capability #3 must accrue 2x natal seasons (10 + 3*2 = 16)"
    );

    // Sub-case C: decree_tainted refusal + watch/pin sim_hash purity + multi_job return gate.
    let mut host_c = new_game(9208, false, Some("one_life"))?;
    post_ok(
        &mut host_c,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    let hash_before = host_c.sim_hash();
    let some_npc = host_c
        .db()
        .people
        .iter()
        .find(|(_, p)| p.alive && !p.is_beast)
        .map(|(pid, _)| pid.to_string())
        .ok_or("some npc")?;
    post_ok(
        &mut host_c,
        Command::ObserverWatch {
            watch_kind: "person".to_owned(),
            target_id: some_npc.clone(),
            watched: true,
        },
    )?;
    assert_eq!(
        host_c.sim_hash(),
        hash_before,
        "ObserverWatch must keep sim_hash strictly invariant"
    );

    // Stamp a divine decree on w_observer_state without sandbox flag -> decree_tainted refusal.
    host_c
        .db_mut()
        .world
        .w_observer_state
        .get_or_insert_with(Default::default)
        .insert("decree_count".to_owned(), json!(1));
    let err_dec = post_cmd(
        &mut host_c,
        Command::SetObserverMode {
            enabled: false,
            detach: false,
        },
    )?;
    assert!(
        matches!(err_dec, Reply::Error { ref error } if error.code == "decree_tainted"),
        "expected decree_tainted refusal, got {err_dec:?}"
    );

    // Non-sealing multi_job blocks can_return_to_god_view on Sandbox incarnation.
    post_ok(&mut host_c, Command::EnableSandboxMode)?;
    post_ok(
        &mut host_c,
        Command::PossessNpc {
            person_id: some_npc.clone(),
        },
    )?;
    let inc_pid: PersonId = parse_prefixed_id("p", &some_npc).ok_or("inc_pid")?;
    if let Some(p) = host_c.db_mut().people.get_mut(inc_pid) {
        p.extras.insert(
            "multi_job".to_owned(),
            json!({ "kind": "retreat", "remaining": 2 }),
        );
    }
    let Reply::WorldSummary(ws_mj) = query_view(&mut host_c, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(
        ws_mj.can_return_to_god_view,
        Some(false),
        "non-sealing multi_job must flip can_return_to_god_view to false"
    );
    Ok(())
}

#[test]
fn t106_quick_brew_and_harvest_negative_gates_and_season_time_parity() -> TestRes {
    let mut host = new_game(9209, false, Some("one_life"))?;
    let pid_s = host.session().player_id.clone();
    let pid: PersonId = parse_prefixed_id("p", &pid_s).ok_or("pid")?;
    let gd = shared_gd()?;

    let recipes = sim_rules::crafting::alchemy::all_recipes_from_gd(&gd);
    let high_rec = recipes
        .iter()
        .find(|r| r.min_level >= 3 && !r.ingredients.is_empty())
        .ok_or("high min_level recipe")?;
    let low_rec = recipes
        .iter()
        .find(|r| r.min_level <= 1 && !r.ingredients.is_empty())
        .ok_or("low min_level recipe")?;

    let grant_recipe_herbs = |h: &mut SimHost,
                              rec: &sim_rules::crafting::alchemy::AlchemyRecipe|
     -> Vec<ItemId> {
        let mut added = Vec::new();
        for ing in &rec.ingredients {
            match ing {
                sim_rules::crafting::alchemy::RecipeIngredient::MainHerb {
                    herb_id,
                    min_age,
                    qty,
                } => {
                    let iid = ItemId::from_u32(h.db_mut().alloc_id("items")).expect("iid");
                    h.db_mut().upsert_item(
                        iid,
                        ItemRecord {
                            id: iid.to_string(),
                            template_id: Some(herb_id.clone()),
                            owner_id: Some(pid_s.clone()),
                            kind: Some("herb".to_owned()),
                            age: Some((*min_age).max(10.0) + 10.0),
                            qty: Some(f64::from(*qty)),
                            ..ItemRecord::default()
                        },
                    );
                    added.push(iid);
                }
                sim_rules::crafting::alchemy::RecipeIngredient::ElementValue { element, value } => {
                    if let Some((_, hk, _)) = gd.items_herbs.herbs.iter().find(|(_, _, hd)| {
                        hd.element == *element || hd.elements.iter().any(|e| e == element)
                    }) {
                        let iid = ItemId::from_u32(h.db_mut().alloc_id("items")).expect("iid");
                        h.db_mut().upsert_item(
                            iid,
                            ItemRecord {
                                id: iid.to_string(),
                                template_id: Some(hk.to_owned()),
                                owner_id: Some(pid_s.clone()),
                                kind: Some("herb".to_owned()),
                                age: Some(250.0),
                                qty: Some((*value / 50.0).ceil().clamp(2.0, 5.0)),
                                ..ItemRecord::default()
                            },
                        );
                        added.push(iid);
                    }
                }
            }
        }
        added
    };

    host.db_mut().ledger.mint(
        &sim_state::Holder::Player,
        200.0,
        &sim_state::MoneyCause::Mine,
    )?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.abode_grade = Some(1);
        p.extras
            .insert("abode_works".to_owned(), json!(["alchemy_furnace"]));
        p.extras
            .insert("known_recipes".to_owned(), json!([high_rec.id.clone()]));
    }
    // Negative 1: high min_level recipe in known_recipes with dan_lv == 0 -> quick_brew None.
    let hi_herbs = grant_recipe_herbs(&mut host, high_rec);
    // Remove any low_rec-satisfying herbs by clearing skills and testing when ONLY high_rec herbs exist;
    // ensure no min_level <= 1 recipe accidentally passes if it shares element herbs by checking rid != high_rec.id.
    let Reply::WorldSummary(ws_hi) = query_view(&mut host, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    let adv_hi = ws_hi.advisor.expect("advisor");
    assert_ne!(
        adv_hi.quick_brew_recipe_id.as_deref(),
        Some(high_rec.id.as_str()),
        "high min_level recipe must never be suggested when dan_lv == 0"
    );
    for iid in hi_herbs {
        host.db_mut().remove_item(iid);
    }

    // Grant low_rec herbs & verify positive execution parity first.
    let _low_herbs = grant_recipe_herbs(&mut host, low_rec);
    let Reply::WorldSummary(ws_ok) = query_view(&mut host, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    let ok_rid = ws_ok
        .advisor
        .expect("advisor")
        .quick_brew_recipe_id
        .expect("low_rec should be quick-brewable");

    // Negative 2: Drain player LT to 0 -> fuel-requiring pill blocked.
    let cur_lt = host.db().ledger.balance(&sim_state::Holder::Player);
    if cur_lt > 0.0 {
        host.db_mut().ledger.burn(
            &sim_state::Holder::Player,
            cur_lt,
            &sim_state::MoneyCause::Stones,
        )?;
    }
    let Reply::WorldSummary(ws_broke) = query_view(&mut host, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(
        ws_broke.advisor.expect("advisor").quick_brew_recipe_id,
        None,
        "0 LT purse must suppress quick_brew_recipe_id"
    );
    host.db_mut().ledger.mint(
        &sim_state::Holder::Player,
        200.0,
        &sim_state::MoneyCause::Mine,
    )?;

    // Negative 3: person.season_time_used = Some(0.6) while session.season_time_used = 0.0.
    host.session_mut().season_time_used = 0.0;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.6);
    }
    let Reply::WorldSummary(ws_spent) = query_view(&mut host, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(
        ws_spent.season_time_used,
        Some(0.6),
        "WorldSummaryView.season_time_used must read canonical person.season_time_used"
    );
    assert_eq!(
        ws_spent.advisor.expect("advisor").quick_brew_recipe_id,
        None,
        "season_time_used = 0.6 without Cap #10 must suppress quick_brew_recipe_id"
    );
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.season_time_used = Some(0.0);
    }

    // Negative 4: Cargo full suppresses quick_brew_recipe_id.
    let cap_wt = sim_world::economy::market_eval::cargo_capacity(host.db(), pid).max(20);
    let bulk_iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("bulk_iid")?;
    host.db_mut().upsert_item(
        bulk_iid,
        ItemRecord {
            id: bulk_iid.to_string(),
            owner_id: Some(pid_s.clone()),
            kind: Some("material".to_owned()),
            qty: Some((cap_wt + 50) as f64),
            ..ItemRecord::default()
        },
    );
    let Reply::WorldSummary(ws_full) = query_view(&mut host, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    assert_eq!(
        ws_full.advisor.expect("advisor").quick_brew_recipe_id,
        None,
        "full cargo must suppress quick_brew_recipe_id"
    );
    host.db_mut().remove_item(bulk_iid);

    // Negative 5: Away from abode & plant_plan min_age gating on ripe_herb_plot_indices.
    let plan_rec_and_herb = recipes.iter().find_map(|r| {
        r.ingredients.iter().find_map(|ing| {
            if let sim_rules::crafting::alchemy::RecipeIngredient::MainHerb {
                herb_id,
                min_age,
                ..
            } = ing
            {
                let mature = gd
                    .items_herbs
                    .herbs
                    .get_by_key(herb_id)
                    .map_or(1.0, |h| h.mature_years);
                (*min_age > mature + 1.0).then(|| (r.id.clone(), herb_id.clone(), mature, *min_age))
            } else {
                None
            }
        })
    });
    let (plan_rid, plan_hid, mature_y, plan_min_age) = plan_rec_and_herb.unwrap_or_else(|| {
        let first_h = gd
            .items_herbs
            .herbs
            .iter()
            .next()
            .map(|(_, k, h)| (k.to_owned(), h.mature_years))
            .expect("herb");
        (low_rec.id.clone(), first_h.0, first_h.1, first_h.1)
    });
    let planted_iid = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("planted")?;
    host.db_mut().upsert_item(
        planted_iid,
        ItemRecord {
            id: planted_iid.to_string(),
            template_id: Some(plan_hid),
            owner_id: Some(pid_s.clone()),
            kind: Some("herb".to_owned()),
            plot: Some(json!(0)),
            age: Some(mature_y + 0.5),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let home_id = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.home_id.clone().or_else(|| p.location_id.clone()))
        .ok_or("home")?;
    let away_id = host
        .db()
        .places
        .iter()
        .find(|(lid, _)| lid.to_string() != home_id)
        .map(|(lid, _)| lid.to_string())
        .ok_or("away place")?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.home_id = Some(home_id.clone());
        p.location_id = Some(away_id);
    }
    let Reply::WorldSummary(ws_away) = query_view(&mut host, ViewReq::WorldSummary, "en")? else {
        panic!("expected WorldSummary");
    };
    let adv_away = ws_away.advisor.expect("advisor");
    assert_eq!(
        adv_away.ripe_herb_count, 1,
        "ripe_herb_count stays informational while away"
    );
    assert_eq!(
        adv_away.ripe_herb_plot_indices, None,
        "ripe_herb_plot_indices must be None while away without Cap #14"
    );

    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.location_id = Some(home_id);
        if plan_min_age > mature_y + 1.0 {
            p.extras.insert("plant_plan".to_owned(), json!(plan_rid));
        }
    }
    if plan_min_age > mature_y + 1.0 {
        let Reply::WorldSummary(ws_plan) = query_view(&mut host, ViewReq::WorldSummary, "en")?
        else {
            panic!("expected WorldSummary");
        };
        assert_eq!(
            ws_plan.advisor.expect("advisor").ripe_herb_plot_indices,
            None,
            "plant_plan min_age > herb.age must withhold plot 0 from Harvest All"
        );
    }

    // Positive execution proof (RECHECK-W6AR6-P1-02): actual CraftAction("craft") for suggested
    // quick_brew_recipe_id genuinely executes handle_craft end-to-end and returns ActionAck.
    let craft_reply = post_cmd(
        &mut host,
        Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: ok_rid,
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
    )?;
    assert!(
        matches!(craft_reply, Reply::ActionAck { .. }),
        "suggested quick_brew_recipe_id must succeed via CraftAction(\"craft\"), got: {craft_reply:?}"
    );
    Ok(())
}

#[test]
fn t077_ripple_log_localized_and_deleted_paren_id_and_utf8_scrub() -> TestRes {
    let mut host = new_game(9210, true, None)?;
    host.db_mut()
        .world
        .w_observer_state
        .get_or_insert_with(Default::default)
        .insert(
            "ripple_log".to_owned(),
            json!([{
                "id": "rip_utf8_1",
                "year": 1205,
                "season": 1,
                "op": "trigger_world_cycle",
                "summary": "[[p1|Lâm Thanh]] triggered qi_tide on deleted foe (p999999) via blood_feud",
            }]),
        );
    for (locale, qi_expected, feud_expected) in [
        ("vi", "Linh Khí Triều", "Huyết Thù"),
        ("zh_CN", "灵气潮", "血仇"),
    ] {
        let Reply::ObserverDashboard(dash) =
            query_view(&mut host, ViewReq::ObserverDashboard, locale)?
        else {
            panic!("expected ObserverDashboard");
        };
        let sum = &dash
            .ripple_log
            .as_ref()
            .and_then(|v| v.first())
            .expect("ripple entry")
            .summary;
        assert!(
            sum.contains("[[p1|Lâm Thanh]]"),
            "rich UTF-8 markup must be preserved ({locale}): {sum:?}"
        );
        assert!(
            !sum.contains("p999999"),
            "deleted parenthesized (p999999) must be stripped ({locale}): {sum:?}"
        );
        assert!(
            sum.contains(qi_expected) && sum.contains(feud_expected),
            "slugs must localize in {locale}: {sum:?}"
        );
    }
    Ok(())
}

#[test]
fn t101_watch_then_rebirth_flushes_predecessor_codex_secrets() -> TestRes {
    // Heir succession after Watch-Then-Rebirth flushes Fated predecessor secrets into Codex.
    let mut host_h = new_game(9211, false, Some("continue"))?;
    let dead_h_s = host_h.session().player_id.clone();
    let dead_h: PersonId = parse_prefixed_id("p", &dead_h_s).ok_or("dead_h")?;
    if let Some(p) = host_h.db_mut().people.get_mut(dead_h) {
        p.birth_mode = Some("thien_dinh".to_owned());
    }
    host_h
        .session_mut()
        .knowledge
        .insert("clues".to_owned(), json!([{ "slot": "secret_cave_alpha" }]));
    host_h
        .session_mut()
        .knowledge
        .insert("found".to_owned(), json!({ "secret_relic_beta": true }));
    let (_dead_s, heir_h) = setup_dead_continue_player(&mut host_h)?;
    post_ok(
        &mut host_h,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    post_ok(
        &mut host_h,
        Command::PassSeason {
            observer_only: true,
        },
    )?;
    post_ok(
        &mut host_h,
        Command::SucceedLife {
            heir_id: Some(heir_h),
            inherit_abode: Some(true),
            reattune_abode: None,
            priority_item_ids: None,
            extra_perks: None,
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    )?;
    let secrets_h = host_h
        .session()
        .knowledge
        .get("secrets")
        .and_then(Value::as_object)
        .expect("secrets Codex bucket must be populated on heir succession");
    assert_eq!(
        secrets_h.get("secret_cave_alpha").and_then(Value::as_str),
        Some("seen")
    );
    assert_eq!(
        secrets_h.get("secret_relic_beta").and_then(Value::as_str),
        Some("known")
    );

    // Rebirth after Watch-Then-Rebirth ALSO flushes Fated predecessor secrets into Codex.
    let mut host_r = new_game(9212, false, Some("continue"))?;
    let dead_r_s = host_r.session().player_id.clone();
    let dead_r: PersonId = parse_prefixed_id("p", &dead_r_s).ok_or("dead_r")?;
    if let Some(p) = host_r.db_mut().people.get_mut(dead_r) {
        p.birth_mode = Some("thien_dinh".to_owned());
    }
    host_r.session_mut().knowledge.insert(
        "clues".to_owned(),
        json!([{ "slot": "secret_rebirth_clue" }]),
    );
    host_r
        .session_mut()
        .knowledge
        .insert("found".to_owned(), json!({ "secret_rebirth_found": true }));
    let (_dead_rs, _heir_r) = setup_dead_continue_player(&mut host_r)?;
    post_ok(
        &mut host_r,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    post_ok(
        &mut host_r,
        Command::PassSeason {
            observer_only: true,
        },
    )?;
    post_ok(
        &mut host_r,
        Command::SucceedLife {
            heir_id: None,
            inherit_abode: None,
            reattune_abode: None,
            priority_item_ids: None,
            extra_perks: None,
            rebirth_name: Some("Reborn Seeker".to_owned()),
            rebirth_gender: Some("f".to_owned()),
            rebirth_birth_mode: None,
            rebirth_origin_id: Some("tan_tu".to_owned()),
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    )?;
    let secrets_r = host_r
        .session()
        .knowledge
        .get("secrets")
        .and_then(Value::as_object)
        .expect("secrets Codex bucket must be populated on rebirth");
    assert_eq!(
        secrets_r.get("secret_rebirth_clue").and_then(Value::as_str),
        Some("seen")
    );
    assert_eq!(
        secrets_r
            .get("secret_rebirth_found")
            .and_then(Value::as_str),
        Some("known")
    );

    // Sandbox-tainted predecessor must NOT write to Codex secrets.
    let mut host_s = new_game(9213, false, Some("continue"))?;
    let dead_s_id = host_s.session().player_id.clone();
    let dead_s_pid: PersonId = parse_prefixed_id("p", &dead_s_id).ok_or("dead_s")?;
    if let Some(p) = host_s.db_mut().people.get_mut(dead_s_pid) {
        p.birth_mode = Some("thien_dinh".to_owned());
    }
    host_s.session_mut().cheated = true;
    host_s.session_mut().knowledge.insert(
        "found".to_owned(),
        json!({ "sandbox_secret_blocked": true }),
    );
    let (_ds, heir_s) = setup_dead_continue_player(&mut host_s)?;
    post_ok(
        &mut host_s,
        Command::SucceedLife {
            heir_id: Some(heir_s),
            inherit_abode: Some(false),
            reattune_abode: None,
            priority_item_ids: None,
            extra_perks: None,
            rebirth_name: None,
            rebirth_gender: None,
            rebirth_birth_mode: None,
            rebirth_origin_id: None,
            rebirth_custom_talents: None,
            rebirth_custom_purities: None,
            rebirth_custom_variants: None,
        },
    )?;
    let blocked = host_s
        .session()
        .knowledge
        .get("secrets")
        .and_then(|v| v.get("sandbox_secret_blocked"));
    assert!(
        blocked.is_none(),
        "tainted/cheated predecessor must NOT promote secrets into Codex"
    );

    // RECHECK-W6AR6-P2-01: FinalizeDeferredSuccession flushes Fated Watch-Then-Rebirth secrets,
    // and blocks flush when tainted/cheated.
    let mut host_f = new_game(9214, false, Some("continue"))?;
    let dead_f_s = host_f.session().player_id.clone();
    let dead_f: PersonId = parse_prefixed_id("p", &dead_f_s).ok_or("dead_f")?;
    if let Some(p) = host_f.db_mut().people.get_mut(dead_f) {
        p.birth_mode = Some("thien_dinh".to_owned());
    }
    host_f.session_mut().knowledge.insert(
        "clues".to_owned(),
        json!([{ "slot": "secret_finalize_clue" }]),
    );
    host_f
        .session_mut()
        .knowledge
        .insert("found".to_owned(), json!({ "secret_finalize_found": true }));
    let _ = setup_dead_continue_player(&mut host_f)?;
    post_ok(
        &mut host_f,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    post_ok(
        &mut host_f,
        Command::WorldMiscOp {
            op: "finalize_deferred_succession".to_owned(),
            target_id: None,
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
        },
    )?;
    let secrets_f = host_f
        .session()
        .knowledge
        .get("secrets")
        .and_then(Value::as_object)
        .expect("secrets Codex bucket must be populated on FinalizeDeferredSuccession");
    assert_eq!(
        secrets_f
            .get("secret_finalize_clue")
            .and_then(Value::as_str),
        Some("seen")
    );
    assert_eq!(
        secrets_f
            .get("secret_finalize_found")
            .and_then(Value::as_str),
        Some("known")
    );

    let mut host_ft = new_game(9215, false, Some("continue"))?;
    let dead_ft_s = host_ft.session().player_id.clone();
    let dead_ft: PersonId = parse_prefixed_id("p", &dead_ft_s).ok_or("dead_ft")?;
    if let Some(p) = host_ft.db_mut().people.get_mut(dead_ft) {
        p.birth_mode = Some("thien_dinh".to_owned());
    }
    host_ft.session_mut().cheated = true;
    host_ft.session_mut().knowledge.insert(
        "found".to_owned(),
        json!({ "secret_finalize_blocked": true }),
    );
    let _ = setup_dead_continue_player(&mut host_ft)?;
    post_ok(
        &mut host_ft,
        Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
    )?;
    post_ok(
        &mut host_ft,
        Command::WorldMiscOp {
            op: "finalize_deferred_succession".to_owned(),
            target_id: None,
            aux_id: None,
            flag: None,
            use_treasury_copay: false,
        },
    )?;
    let blocked_f = host_ft
        .session()
        .knowledge
        .get("secrets")
        .and_then(|v| v.get("secret_finalize_blocked"));
    assert!(
        blocked_f.is_none(),
        "tainted FinalizeDeferredSuccession must NOT promote secrets into Codex"
    );
    Ok(())
}
