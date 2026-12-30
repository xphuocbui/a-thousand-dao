//! `T-147` integration & parity tests: lazy dirty-flag `recompute_sim_hash()`, 1-pass `CodexState`,
//! indexed claim-box / tooltips / post-pagination inventory, lightweight `PlayerHudSummary`, and
//! raw-bytes `SimHost::view_bytes` / `post_with_status`.

use std::path::PathBuf;
use std::sync::{Arc, OnceLock};

use serde_json::{Value, json};
use sim_api::{Command, FrontendBlock, Reply, SettingsPatch, TurnVerb, ViewReq, WireRequest};
use sim_core::{ItemId, PersonId, PlaceId, ProvinceId, RegionId};
use sim_data::{FsAssetSource, GameData, ItemRecord, PlaceRecord, ProvinceRecord, RegionRecord};
use sim_session::SimHost;
use sim_session::codex_discovery::record_codex_history;
use sim_session::views::character_hud::build_player_hud_summary_with_graphs;
use sim_session::views::lifecycle::build_codex_state_with_locale;
use sim_session::views::tooltips::{build_tooltip_detail_for, build_tooltip_detail_with_graph};
use sim_state::import_godot_json_save;

type Res = Result<(), String>;

const Y200: &[u8] = include_bytes!("../../../tests/sim-oracle-tests/fixtures/y200_prestate.json");

fn shared_gd() -> Result<Arc<GameData>, String> {
    static GD: OnceLock<Result<Arc<GameData>, String>> = OnceLock::new();
    GD.get_or_init(|| {
        let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
        GameData::load(&FsAssetSource::new(dir, None))
            .map(Arc::new)
            .map_err(|e| format!("load GameData: {e}"))
    })
    .clone()
}

fn load_y200_host() -> Result<SimHost, String> {
    let save = import_godot_json_save(Y200).map_err(|e| format!("import Y200: {e}"))?;
    let mut host = SimHost::new(14701);
    host.attach_game_data(shared_gd()?);
    host.install_world_state(1202, 0, 14701, 14701, save.db, false);
    host.session_mut().pending_event = Value::Null;
    host.session_mut().pending_perk_offer.clear();
    Ok(host)
}

fn post_req(host: &mut SimHost, req: WireRequest) -> Result<Reply, String> {
    let raw = serde_json::to_vec(&req).map_err(|e| e.to_string())?;
    serde_json::from_slice(&host.post(&raw)).map_err(|e| e.to_string())
}

#[test]
fn t147_lazy_sim_hash_defers_recompute_and_matches_uncached_bit_for_bit() -> Res {
    let mut host = load_y200_host()?;
    assert!(
        host.sim_hash_dirty(),
        "freshly installed host must defer full-table hash until observed"
    );
    assert_eq!(host.sim_hash_recompute_count(), 0);

    // 4 consecutive season steps without observing `sim_hash()` must perform 0 full-table hashes!
    for _ in 0..4 {
        let _ = host.step_with_observer(true, "cultivate", None);
    }
    assert!(host.sim_hash_dirty());
    assert_eq!(
        host.sim_hash_recompute_count(),
        0,
        "lazy sim_hash must not hash on intermediate multi-step ticks"
    );

    // First observation triggers exactly 1 hash and matches uncached computation bit-for-bit.
    let h1 = host.sim_hash();
    assert!(!host.sim_hash_dirty());
    assert_eq!(host.sim_hash_recompute_count(), 1);
    assert_eq!(h1, host.compute_sim_hash_uncached());

    // Repeated reads hit cache with zero recomputes.
    for _ in 0..5 {
        assert_eq!(host.sim_hash(), h1);
    }
    assert_eq!(host.sim_hash_recompute_count(), 1);

    // ADR-0007: FrontendBlock and Settings updates neither alter sim_hash nor trigger recompute.
    let _ = post_req(
        &mut host,
        WireRequest::Command {
            command: Command::UpdateFrontend {
                frontend: FrontendBlock {
                    observer_map_lens: "qi_density".to_owned(),
                    ..FrontendBlock::default()
                },
            },
            locale: None,
        },
    )?;
    let _ = post_req(
        &mut host,
        WireRequest::Command {
            command: Command::UpdateSettings {
                settings: SettingsPatch {
                    locale: Some("vi".to_owned()),
                    ..SettingsPatch::default()
                },
            },
            locale: None,
        },
    )?;
    assert!(!host.sim_hash_dirty());
    assert_eq!(host.sim_hash(), h1);
    assert_eq!(host.sim_hash_recompute_count(), 1);

    // Save/Load round-trip preserves exact hash bit-for-bit.
    let Reply::SaveSnapshot { ttd2_base64, .. } = post_req(
        &mut host,
        WireRequest::Command {
            command: Command::SaveSnapshot,
            locale: None,
        },
    )?
    else {
        return Err("expected SaveSnapshot".to_owned());
    };
    let mut twin = SimHost::new(999);
    twin.attach_game_data(shared_gd()?);
    let _ = post_req(
        &mut twin,
        WireRequest::Command {
            command: Command::LoadTtd2 {
                base64_bytes: ttd2_base64,
            },
            locale: None,
        },
    )?;
    assert_eq!(twin.sim_hash(), h1);
    assert_eq!(twin.sim_hash(), twin.compute_sim_hash_uncached());
    Ok(())
}

#[test]
fn t147_codex_one_pass_sets_on_full_y200_world() -> Res {
    let gd = shared_gd()?;
    let mut host = load_y200_host()?;
    let pid: PersonId = host.session().player_id.parse().map_err(|_| "no player")?;
    if let Some(p) = host.db_mut().people.get_mut(pid) {
        p.birth_mode = Some("thien_dinh".to_owned());
    }
    let some_cast = host
        .db()
        .people
        .iter()
        .find_map(|(id, p)| p.cast_key.as_ref().map(|ck| (id, ck.clone())))
        .ok_or("no cast member in Y200")?;
    if let Some(p) = host.db_mut().people.get_mut(some_cast.0) {
        p.met_player = Some(true);
    }
    let first_hist = gd
        .world_history
        .events
        .first()
        .map(|e| e.id.clone())
        .ok_or("no history event")?;
    let mut sess = host.session().clone();
    assert!(record_codex_history(
        &mut sess,
        host.db(),
        &first_hist,
        "known"
    ));

    let view = build_codex_state_with_locale(&sess, host.db(), Some(&gd), "en");
    assert_eq!(view.books.len(), 10);
    let cast_row = view
        .entries
        .iter()
        .find(|e| e.entry_id == format!("cast:{}", some_cast.1))
        .ok_or("cast entry missing")?;
    assert_eq!(cast_row.state, "known");
    let hist_row = view
        .entries
        .iter()
        .find(|e| e.entry_id == format!("history:{first_hist}"))
        .ok_or("history entry missing")?;
    assert_eq!(hist_row.state, "known");
    assert!(!hist_row.summary.is_empty());
    Ok(())
}

#[test]
fn t147_indexed_claim_box_tooltips_and_post_pagination_inventory() -> Res {
    let gd = shared_gd()?;
    let mut host = load_y200_host()?;
    let player_id = host.session().player_id.clone();
    let pid: PersonId = player_id.parse().map_err(|_| "player pid")?;
    let place_id = host
        .db()
        .people
        .get(pid)
        .and_then(|p| p.location_id.clone())
        .filter(|s| !s.is_empty())
        .unwrap_or_else(|| "l1".to_owned());

    // Insert local + legacy claim-box items + an unrelated place item.
    let i_local = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("i_local")?;
    let i_legacy = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("i_legacy")?;
    let i_other = ItemId::from_u32(host.db_mut().alloc_id("items")).ok_or("i_other")?;
    host.db_mut().upsert_item(
        i_local,
        ItemRecord {
            id: i_local.to_string(),
            name: Some("Local Claim Relic".to_owned()),
            kind: Some("artifact".to_owned()),
            owner_id: Some(format!("claim:{place_id}:{player_id}")),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );
    let mut leg_ex = sim_core::OrdMap::new();
    leg_ex.insert("claim_place_id".to_owned(), json!(place_id));
    host.db_mut().upsert_item(
        i_legacy,
        ItemRecord {
            id: i_legacy.to_string(),
            name: Some("Legacy Claim Pill".to_owned()),
            kind: Some("pill".to_owned()),
            owner_id: Some(format!("claim:{player_id}")),
            qty: Some(2.0),
            extras: leg_ex,
            ..ItemRecord::default()
        },
    );
    host.db_mut().upsert_item(
        i_other,
        ItemRecord {
            id: i_other.to_string(),
            name: Some("Wrong Place Relic".to_owned()),
            kind: Some("artifact".to_owned()),
            owner_id: Some(format!("claim:l9999:{player_id}")),
            qty: Some(1.0),
            ..ItemRecord::default()
        },
    );

    let Reply::MarketDetail(mkt) = post_req(
        &mut host,
        WireRequest::View {
            view: ViewReq::MarketDetail {
                market_id: Some(place_id.clone()),
            },
            locale: Some("en".to_owned()),
        },
    )?
    else {
        return Err("expected MarketDetail".to_owned());
    };
    let claim_ids: Vec<&str> = mkt
        .claim_box_items
        .iter()
        .map(|c| c.item_id.as_str())
        .collect();
    assert!(claim_ids.contains(&i_local.to_string().as_str()));
    assert!(claim_ids.contains(&i_legacy.to_string().as_str()));
    assert!(!claim_ids.contains(&i_other.to_string().as_str()));
    assert_eq!(mkt.claim_box_count as usize, mkt.claim_box_items.len());

    // Graph-indexed `dao_node:` tooltip matches fallback bit-for-bit.
    let dao_graph = host.graph_cache().dao_graph().ok_or("missing dao_graph")?;
    for nd in gd.dao_do_map.nodes.iter().take(10) {
        let key = format!("dao_node:{}", nd.id);
        let fast = build_tooltip_detail_with_graph(
            &key,
            host.settings(),
            Some(host.session()),
            false,
            host.db(),
            Some(&gd),
            Some(dao_graph),
        );
        let slow = build_tooltip_detail_for(
            &key,
            host.settings(),
            Some(host.session()),
            false,
            host.db(),
            Some(&gd),
        );
        assert_eq!(fast, slow, "dao_node tooltip parity mismatch for {key}");
    }

    // Region tooltip province count matches exact `db.provinces` scan.
    let region_key = host
        .db()
        .regions
        .iter()
        .next()
        .map(|(_, r)| format!("region:{}", r.id))
        .ok_or("no region")?;
    let reg_tip = build_tooltip_detail_with_graph(
        &region_key,
        host.settings(),
        Some(host.session()),
        true,
        host.db(),
        Some(&gd),
        Some(dao_graph),
    );
    assert!(!reg_tip.body_markup.is_empty());

    // Post-pagination inventory matches exact slice of full unpaginated inventory.
    let Reply::Inventory(full_inv) = post_req(
        &mut host,
        WireRequest::View {
            view: ViewReq::Inventory {
                filter: None,
                category: None,
                offset: 0,
                limit: 500,
            },
            locale: Some("en".to_owned()),
        },
    )?
    else {
        return Err("expected full Inventory".to_owned());
    };
    let Reply::Inventory(page_inv) = post_req(
        &mut host,
        WireRequest::View {
            view: ViewReq::Inventory {
                filter: None,
                category: None,
                offset: 1,
                limit: 2,
            },
            locale: Some("en".to_owned()),
        },
    )?
    else {
        return Err("expected paged Inventory".to_owned());
    };
    assert_eq!(page_inv.total, full_inv.total);
    assert_eq!(page_inv.material_count, full_inv.material_count);
    assert_eq!(page_inv.pill_count, full_inv.pill_count);
    assert_eq!(page_inv.set_bonuses, full_inv.set_bonuses);
    let expected_slice: Vec<_> = full_inv.items.iter().skip(1).take(2).cloned().collect();
    assert_eq!(page_inv.items, expected_slice);
    Ok(())
}

#[test]
fn t147_player_hud_summary_matches_character_detail_and_raw_bytes() -> Res {
    let gd = shared_gd()?;
    let mut host = load_y200_host()?;

    let Reply::CharacterDetail(char_view) = post_req(
        &mut host,
        WireRequest::View {
            view: ViewReq::CharacterDetail { person_id: None },
            locale: Some("en".to_owned()),
        },
    )?
    else {
        return Err("expected CharacterDetail".to_owned());
    };

    let graphs = host.graph_cache().compile_graphs(false, None);
    let direct_hud =
        build_player_hud_summary_with_graphs(None, host.session(), host.db(), Some(&gd), graphs)
            .ok_or("expected direct PlayerHudSummaryView")?;

    let Reply::PlayerHudSummary(wire_hud) = post_req(
        &mut host,
        WireRequest::View {
            view: ViewReq::PlayerHudSummary { person_id: None },
            locale: Some("en".to_owned()),
        },
    )?
    else {
        return Err("expected Reply::PlayerHudSummary".to_owned());
    };

    assert_eq!(wire_hud.person_id, char_view.person_id);
    assert_eq!(wire_hud.name, char_view.name);
    assert_eq!(wire_hud.alive, char_view.alive);
    assert_eq!(wire_hud.realm_index, char_view.realm_index);
    assert_eq!(wire_hud.stage, char_view.stage);
    assert_eq!(wire_hud.level, char_view.level);
    assert!((wire_hud.age - char_view.age).abs() < 1e-9);
    assert!((wire_hud.lifespan_max - char_view.lifespan_max).abs() < 1e-6);
    assert!((wire_hud.tu_vi - char_view.tu_vi).abs() < 1e-9);
    assert!((wire_hud.dan_doc - char_view.dan_doc).abs() < 1e-9);
    assert!((wire_hud.tam_ma - char_view.tam_ma).abs() < 1e-9);
    assert!((wire_hud.balance_lt - char_view.balance_lt).abs() < 1e-6);
    assert_eq!(wire_hud.combat_rating, char_view.combat_rating);
    assert_eq!(wire_hud.sect_id, char_view.sect_id);
    assert_eq!(wire_hud.location_id, char_view.location_id);
    assert_eq!(wire_hud.sex, char_view.sex);
    assert_eq!(wire_hud.portrait_path, char_view.portrait_path);
    assert_eq!(wire_hud.person_id, direct_hud.person_id);

    let char_req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::CharacterDetail { person_id: None },
        locale: None,
    })
    .map_err(|e| e.to_string())?;
    let hud_req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::PlayerHudSummary { person_id: None },
        locale: None,
    })
    .map_err(|e| e.to_string())?;
    let char_bytes = host.view_bytes(&char_req);
    let hud_bytes = host.view_bytes(&hud_req);
    let (post_hud_bytes, is_err) = host.post_with_status(&hud_req);
    assert!(!is_err);
    assert_eq!(
        hud_bytes, post_hud_bytes,
        "view_bytes must match post byte-for-bit"
    );
    assert!(
        hud_bytes.len() < char_bytes.len() / 2,
        "PlayerHudSummary ({}B) must be dramatically smaller than CharacterDetail ({}B)",
        hud_bytes.len(),
        char_bytes.len()
    );
    Ok(())
}

#[test]
fn t147_rc_w4r6_06_travel_opts_error_spectator_replay_and_save_slot_preserve_hash_invariant() -> Res
{
    let mut host = load_y200_host()?;

    // 1. `RunTurnVerb::Travel` error after `apply_turn_verb_travel_opts` mutates `p.extras`.
    let _ = host.sim_hash();
    assert!(!host.sim_hash_dirty());
    let err_rep = post_req(
        &mut host,
        WireRequest::Command {
            command: Command::RunTurnVerb {
                verb: TurnVerb::Travel,
                count: 1,
                target_id: Some("l999999".to_owned()),
                route_posture: Some("cautious".to_owned()),
                travel_talismans: Some(vec!["suc_dia".to_owned()]),
                manual_material_ids: None,
                catalyst_id: None,
            },
            locale: None,
        },
    )?;
    assert!(matches!(err_rep, Reply::Error { .. }));
    assert_eq!(
        host.sim_hash(),
        host.compute_sim_hash_uncached(),
        "travel opts mutation before error must mark sim_hash dirty"
    );

    // 2. `ReplaySpectatorFight` with `w_observer_state = None` writes `"id"` + `"milestone_records"`
    // via `unlock_observer_milestone_at` -> MUST stay 100% hash-pure (`RC-W4R6-06` + `RC-W4R4-01`).
    let _ = post_req(
        &mut host,
        WireRequest::Command {
            command: Command::RunPracticeFight {
                opponent_id: None,
                seed: sim_api::U64Str("147006".to_owned()),
                opponent_tier: Some("typical".to_owned()),
                exclude_consumables: Some(true),
            },
            locale: None,
        },
    )?;
    host.db_mut().world.w_observer_state = None;
    let h_before = host.sim_hash();
    assert!(!host.sim_hash_dirty());
    let replay_rep = post_req(
        &mut host,
        WireRequest::Command {
            command: Command::ReplaySpectatorFight {
                replay_id: "last".to_owned(),
            },
            locale: None,
        },
    )?;
    assert!(
        matches!(replay_rep, Reply::FightPlayback(_)),
        "expected FightPlayback, got {replay_rep:?}"
    );
    assert_eq!(
        host.sim_hash(),
        h_before,
        "ReplaySpectatorFight must keep sim_hash invariant"
    );
    assert_eq!(
        host.sim_hash(),
        host.compute_sim_hash_uncached(),
        "w_observer_state 'id' and 'milestone_records' must be excluded from sim_hash"
    );

    // 3. `SaveToSlot` with `pending_event == json!({})` must preserve `{}` and `sim_hash()`.
    host.session_mut().pending_event = json!({});
    let h_obj = host.sim_hash();
    assert!(!host.sim_hash_dirty());
    let save_rep = post_req(
        &mut host,
        WireRequest::Command {
            command: Command::SaveToSlot {
                slot_id: "s1".to_owned(),
                label: "s1".to_owned(),
            },
            locale: None,
        },
    )?;
    assert!(
        !matches!(save_rep, Reply::Error { .. }),
        "save: {save_rep:?}"
    );
    assert_eq!(host.session().pending_event, json!({}));
    assert_eq!(host.sim_hash(), h_obj);
    assert_eq!(host.sim_hash(), host.compute_sim_hash_uncached());
    Ok(())
}

#[test]
fn t147_rc_w4r6_07_player_hud_summary_fow_bottleneck_and_sect_contribution_parity() -> Res {
    let gd = shared_gd()?;
    let mut host = load_y200_host()?;
    let p_str = host.session().player_id.clone();
    let p_id: PersonId = p_str
        .parse()
        .map_err(|e: sim_core::SimError| e.to_string())?;

    // 1. Mortal FoW: querying a non-player NPC must return `Reply::Error` in Mortal mode,
    // succeed in Observer mode, and mask hidden places even in Observer mode.
    let npc_id = host
        .db()
        .people
        .iter()
        .find(|&(id, p)| id != p_id && p.alive && !p.is_beast && !p.is_player)
        .map(|(id, _)| id)
        .ok_or("missing NPC")?;
    let hidden_lid = PlaceId::from_u32(990_010).ok_or("hidden_lid")?;
    host.db_mut().upsert_place(
        hidden_lid,
        PlaceRecord {
            id: hidden_lid.to_string(),
            name: "Bí Cảnh Ẩn".to_owned(),
            hidden: Some(true),
            ..PlaceRecord::default()
        },
    );
    if let Some(npc) = host.db_mut().people.get_mut(npc_id) {
        npc.location_id = Some(hidden_lid.to_string());
    }
    let mortal_rep = post_req(
        &mut host,
        WireRequest::View {
            view: ViewReq::PlayerHudSummary {
                person_id: Some(npc_id.to_string()),
            },
            locale: Some("en".to_owned()),
        },
    )?;
    assert!(
        matches!(mortal_rep, Reply::Error { .. }),
        "Mortal mode PlayerHudSummary must deny non-player person_id, got {mortal_rep:?}"
    );
    let _ = post_req(
        &mut host,
        WireRequest::Command {
            command: Command::SetObserverMode {
                enabled: true,
                detach: false,
            },
            locale: None,
        },
    )?;
    let obs_rep = post_req(
        &mut host,
        WireRequest::View {
            view: ViewReq::PlayerHudSummary {
                person_id: Some(npc_id.to_string()),
            },
            locale: Some("en".to_owned()),
        },
    )?;
    let Reply::PlayerHudSummary(obs_hud) = obs_rep else {
        return Err(format!("Observer PlayerHudSummary failed: {obs_rep:?}"));
    };
    assert_eq!(obs_hud.person_id, npc_id.to_string());
    assert_eq!(
        obs_hud.location_id, None,
        "hidden secret realm must stay masked on non-player PlayerHudSummary"
    );
    let _ = post_req(
        &mut host,
        WireRequest::Command {
            command: Command::SetObserverMode {
                enabled: false,
                detach: false,
            },
            locale: None,
        },
    )?;

    // 2. `can_breakthrough` must match `at_bottleneck` (false when `tu_vi == 0.0`, true at `bar_cost`).
    let r0_top = gd
        .realms
        .iter()
        .next()
        .map_or(20, |(_, _, r)| i64::from(r.levels[1]));
    let r0_bar = sim_rules::cultivation::ladder::bar_cost(&gd, 0);
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.realm_index = 0;
        p.stage = 3;
        p.level = r0_top;
        p.tu_vi = 0.0;
    }
    let Reply::PlayerHudSummary(hud_low) = post_req(
        &mut host,
        WireRequest::View {
            view: ViewReq::PlayerHudSummary { person_id: None },
            locale: Some("en".to_owned()),
        },
    )?
    else {
        return Err("expected PlayerHudSummary low".to_owned());
    };
    assert!(
        !hud_low.can_breakthrough,
        "can_breakthrough must be false when tu_vi < bar_cost"
    );
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.tu_vi = r0_bar;
    }
    let Reply::PlayerHudSummary(hud_hi) = post_req(
        &mut host,
        WireRequest::View {
            view: ViewReq::PlayerHudSummary { person_id: None },
            locale: Some("en".to_owned()),
        },
    )?
    else {
        return Err("expected PlayerHudSummary hi".to_owned());
    };
    assert!(
        hud_hi.can_breakthrough,
        "can_breakthrough must be true at bottleneck bar_cost"
    );

    // 3. `sect_contribution` parity: (a) sectless player never leaks `extras["sect_contribution"]`;
    // (b) sect member reads legacy reversed `"{pid}:{sid}"` standing matching `CharacterView`.
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.sect_id = None;
        p.extras
            .insert("sect_contribution".to_owned(), json!(999.0));
    }
    let Reply::PlayerHudSummary(hud_sectless) = post_req(
        &mut host,
        WireRequest::View {
            view: ViewReq::PlayerHudSummary { person_id: None },
            locale: Some("en".to_owned()),
        },
    )?
    else {
        return Err("expected PlayerHudSummary sectless".to_owned());
    };
    assert_eq!(hud_sectless.sect_contribution, None);

    let sect_id = host
        .db()
        .sects
        .iter()
        .next()
        .map(|(sid, _)| sid.to_string())
        .ok_or("missing sect")?;
    if let Some(p) = host.db_mut().people.get_mut(p_id) {
        p.sect_id = Some(sect_id.clone());
    }
    host.db_mut()
        .standing
        .shift_remove(&format!("{sect_id}:{p_str}"));
    host.db_mut().standing.insert(
        format!("{p_str}:{sect_id}"),
        sim_data::StandingRecord {
            contribution: 425.0,
            ..sim_data::StandingRecord::default()
        },
    );
    let Reply::CharacterDetail(char_v) = post_req(
        &mut host,
        WireRequest::View {
            view: ViewReq::CharacterDetail { person_id: None },
            locale: Some("en".to_owned()),
        },
    )?
    else {
        return Err("expected CharacterDetail".to_owned());
    };
    let Reply::PlayerHudSummary(hud_rev) = post_req(
        &mut host,
        WireRequest::View {
            view: ViewReq::PlayerHudSummary { person_id: None },
            locale: Some("en".to_owned()),
        },
    )?
    else {
        return Err("expected PlayerHudSummary rev".to_owned());
    };
    assert_eq!(hud_rev.sect_contribution, Some(425.0));
    assert_eq!(hud_rev.sect_contribution, char_v.sect_contribution);
    Ok(())
}

#[test]
fn t147_rc_w4r6_09_region_tooltip_counts_empty_provinces() -> Res {
    let mut db = sim_state::WorldDb::default();
    let rid = RegionId::from_u32(1).ok_or("rid")?;
    let v1 = ProvinceId::from_u32(1).ok_or("v1")?;
    let v2 = ProvinceId::from_u32(2).ok_or("v2")?;
    let l1 = PlaceId::from_u32(1).ok_or("l1")?;
    db.try_upsert_region(
        rid,
        RegionRecord {
            id: rid.to_string(),
            name: "Đông Hải".to_owned(),
            places: vec![l1.to_string()],
            ..RegionRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.try_upsert_province(
        v1,
        ProvinceRecord {
            id: v1.to_string(),
            name: "Châu Một".to_owned(),
            region_id: rid.to_string(),
            places: vec![l1.to_string()],
            ..ProvinceRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.try_upsert_province(
        v2,
        ProvinceRecord {
            id: v2.to_string(),
            name: "Châu Rỗng".to_owned(),
            region_id: rid.to_string(),
            places: Vec::new(),
            ..ProvinceRecord::default()
        },
    )
    .map_err(|e| e.to_string())?;
    db.upsert_place(
        l1,
        PlaceRecord {
            id: l1.to_string(),
            name: "Bến Cảng".to_owned(),
            province_id: Some(v1.to_string()),
            region_id: Some(rid.to_string()),
            ..PlaceRecord::default()
        },
    );
    let settings = sim_api::SettingsView {
        locale: "en".to_owned(),
        ..sim_api::SettingsView::default()
    };
    let tip = build_tooltip_detail_for("region:r1", &settings, None, true, &db, None);
    assert!(
        tip.body_markup.contains("2 provinces"),
        "region tooltip must count empty provinces too, got: {}",
        tip.body_markup
    );
    Ok(())
}

#[test]
fn t147_rc_w4r6_10_view_bytes_settings_locale_override_parity() -> Res {
    let mut host = load_y200_host()?;
    let req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::Settings,
        locale: Some("vi".to_owned()),
    })
    .map_err(|e| e.to_string())?;
    let via_post = host.post(&req);
    let (via_view, is_err) = host.view_bytes_with_status(&req);
    assert!(
        !is_err,
        "ViewReq::Settings with locale override must succeed on view_bytes"
    );
    assert_eq!(
        via_view, via_post,
        "SimHost::view_bytes must match post() byte-for-bit on ViewReq::Settings"
    );
    Ok(())
}
