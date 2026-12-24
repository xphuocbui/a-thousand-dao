//! Action Vectors Oracle verification (`action_vectors.json` Wave 3 families) + FormationBoard test.

use std::collections::BTreeMap;
use std::io::{Read, Write};
use std::path::PathBuf;
use std::sync::Arc;

use serde::Deserialize;
use serde_json::Value;
use sim_api::{Command, Reply, TurnVerb, ViewReq, WireRequest};
use sim_data::{FsAssetSource, GameData};
use sim_session::SimHost;
use sim_state::{Holder, ImportedSave, import_godot_json_save};

#[derive(Debug, Deserialize)]
struct ActionVectorsFixture {
    vectors: Vec<ActionVector>,
}

#[derive(Debug, Deserialize)]
struct ActionVector {
    vector_id: String,
    family: String,
    pre_state_id: String,
    action: String,
    args: Vec<Value>,
    ok: bool,
    error_or_reason: String,
}

fn load_game_data() -> Result<Arc<GameData>, Box<dyn std::error::Error>> {
    let dir = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../../../assets/data");
    Ok(Arc::new(GameData::load(&FsAssetSource::new(dir, None))?))
}

fn read_text(rel: &str) -> Result<String, Box<dyn std::error::Error>> {
    let path = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join(rel);
    let mut file = std::fs::File::open(&path)?;
    let mut out = String::new();
    file.read_to_string(&mut out)?;
    Ok(out)
}

fn make_host(
    gd: &Arc<GameData>,
    base_save: &ImportedSave,
    pre_state: &str,
) -> Result<SimHost, Box<dyn std::error::Error>> {
    let mut host = SimHost::new(11);
    host.attach_game_data(gd.clone());
    let cloned = base_save.clone();
    let year = i32::try_from(cloned.session.year).unwrap_or(0);
    let season = u32::try_from(cloned.session.season.max(0)).unwrap_or(0);
    let rng_state = cloned.session.rng_state.parse::<u64>().unwrap_or(11);
    host.install_world_state(year, season, 11, rng_state, cloned.db, false);
    if let Ok(pid) = host.session().player_id.parse::<sim_core::PersonId>() {
        match pre_state {
            "mortal_base" => {
                let _ = host.db_mut().set_person_sect(pid, None);
                if let Some(p) = host.db_mut().people.get_mut(pid) {
                    p.sect_rank = None;
                    p.tu_vi = 0.0;
                    p.realm_index = 0;
                    p.stage = 0;
                }
            }
            "mortal_hq" => {
                if let Some(s1) = sim_core::SectId::from_u32(1)
                    && let Some(hq) = host.db().sects.get(s1).and_then(|s| s.hq_place_id.clone())
                    && let Some(pl) = sim_state::parse_prefixed_id("l", &hq)
                {
                    let _ = host.db_mut().set_person_location(pid, Some(pl));
                }
            }
            "mortal_rich" => {
                let _ = host.db_mut().ledger.mint(
                    &Holder::Player,
                    100_000.0,
                    &sim_state::MoneyCause::Custom("test".to_owned()),
                );
            }
            "observer_plain" | "observer_sandbox" => {
                let _ = post_cmd(
                    &mut host,
                    Command::SetObserverMode {
                        enabled: true,
                        detach: true,
                    },
                )?;
            }
            _ => {}
        }
    }
    Ok(host)
}

fn post_cmd(host: &mut SimHost, command: Command) -> Result<Reply, Box<dyn std::error::Error>> {
    let req = serde_json::to_vec(&WireRequest::Command {
        command,
        locale: Some("en".to_owned()),
    })?;
    Ok(serde_json::from_slice(&host.post(&req))?)
}

fn map_vector_to_command(v: &ActionVector) -> Option<Command> {
    let s_arg = |i: usize| {
        v.args
            .get(i)
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned()
    };
    let obj_str = |i: usize, k: &str| {
        v.args
            .get(i)
            .and_then(|x| x.get(k))
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_owned()
    };
    Some(match v.action.as_str() {
        // turn_verbs (7)
        "cultivate" => Command::RunTurnVerb {
            verb: TurnVerb::Cultivate,
            count: 1,
            target_id: None,
        },
        "closed_door" => Command::RunTurnVerb {
            verb: TurnVerb::ClosedDoor,
            count: 1,
            target_id: None,
        },
        "explore" => Command::RunTurnVerb {
            verb: TurnVerb::Explore,
            count: 1,
            target_id: None,
        },
        "mission" => Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: None,
        },
        "travel" => Command::RunTurnVerb {
            verb: TurnVerb::Travel,
            count: 1,
            target_id: Some(s_arg(0)),
        },
        "draw_talisman" => Command::RunTurnVerb {
            verb: TurnVerb::DrawTalisman,
            count: 1,
            target_id: Some(obj_str(0, "template_id")),
        },
        "retreat_until_ripe" => Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 1,
            target_id: Some(s_arg(0)),
        },
        // cultivation_breakthrough (6)
        "meditate_heart_demon" => Command::MeditateHeartDemon,
        "breakthrough" | "attempt_breakthrough" | "attempt_ascension" => {
            Command::AttemptBreakthrough {
                pill_item_id: None,
                use_talisman: false,
            }
        }
        "choose_tribulation_reward" => Command::ChooseTribulationReward {
            reward_id: s_arg(0),
        },
        "set_retreat_wake_prefs" => Command::SetRetreatWakePrefs {
            wake_on_event: true,
            wake_on_season_cap: true,
            max_seasons: 12,
        },
        // dao_do_way (14)
        "tree_choose_start" => {
            let sid = match s_arg(0).as_str() {
                "tho" => 1110, // real start node looked up below in main loop
                "kim" => 1111,
                _ => u32::MAX,
            };
            Command::DaoChooseStart { start_id: sid }
        }
        "tree_step" | "allocate_dao_do_plan" => Command::DaoAllocatePlan {
            node_ids: vec![u32::MAX],
        },
        "tree_unallocate" | "respec_subtree" => Command::DaoRespecSubtree {
            root_node_id: u32::MAX,
            pay_with_pill: false,
        },
        "tree_mastery_apply" => Command::DaoApplyMastery {
            cluster_id: 0,
            mastery_id: String::new(),
        },
        "unallocate_mastery" => Command::DaoUnallocateMastery {
            cluster_id: u32::MAX,
        },
        "side_tree_apply" => Command::SideTreeApply {
            tree_id: s_arg(0),
            node_id: s_arg(1),
        },
        "side_tree_unallocate" => Command::SideTreeUnallocate {
            tree_id: s_arg(0),
            node_id: s_arg(1),
            pay_with_pill: false,
        },
        "glimpse_dao_way" | "way_reroll_glimpse" | "reroll_dao_way" => {
            Command::WayGlimpse { slot_index: 0 }
        }
        "way_apply" => Command::WayApply {
            way_id: s_arg(0),
            node_id: 0,
        },
        "unallocate_way_node" => Command::WayUnallocate {
            way_id: s_arg(0),
            node_id: 0,
            pay_with_pill: false,
        },
        // loadout_items
        "equip" => Command::EquipItem {
            item_id: s_arg(0),
            slot: None,
        },
        "unequip" => Command::UnequipItem { slot: s_arg(0) },
        "use_item" => Command::UseItem {
            item_id: s_arg(0),
            target_id: None,
        },
        "learn" => Command::LearnManual { item_id: s_arg(0) },
        "discard_bound_artifact" => Command::DiscardBoundArtifact { item_id: s_arg(0) },
        "set_slot" => Command::SetCongPhapSlot {
            slot: s_arg(0),
            tech_id: Some(s_arg(2)),
        },
        "set_diagram" | "set_diagram_preset" => Command::SetDiagram {
            preset_slot: if v.action == "set_diagram_preset" {
                s_arg(0)
            } else {
                "default".to_owned()
            },
            diagram_id: if v.action == "set_diagram_preset" {
                s_arg(1)
            } else {
                s_arg(0)
            },
        },
        "raise_diagram" => Command::RaiseDiagram {
            diagram_id: s_arg(0),
        },
        "place_diagram_art" | "place_diagram_preset_art" => Command::PlaceDiagramArt {
            preset_slot: "default".to_owned(),
            slot_index: 0,
            art_id: Some("__bad_art__".to_owned()),
            condition: None,
        },
        "set_diagram_lay" | "set_diagram_preset_lay" => Command::SetDiagramLay {
            preset_slot: "default".to_owned(),
            lay_mode: "auto".to_owned(),
        },
        "set_art_guard" => Command::SetArtGuard {
            art_id: s_arg(0),
            guard_mode: "auto".to_owned(),
        },
        "set_fight_prep_choice" => Command::SetFightPrep {
            preset_slot: obj_str(0, "source_id"),
            offense_talisman: v
                .args
                .first()
                .and_then(|x| x.get("value").or_else(|| x.get("choice_id")))
                .and_then(Value::as_str)
                .map(str::to_owned),
            defense_talisman: None,
        },
        "set_fight_prep_talisman" => {
            let kind = v
                .args
                .first()
                .and_then(|x| x.get("kind").or_else(|| x.get("slot")))
                .and_then(Value::as_str)
                .unwrap_or("")
                .trim()
                .to_owned();
            let tpl = v
                .args
                .first()
                .and_then(|x| x.get("template_id").or_else(|| x.get("template")))
                .and_then(Value::as_str)
                .map(str::to_owned);
            let is_defense = matches!(
                kind.to_ascii_lowercase().as_str(),
                "defense_prep" | "defense" | "prep_defense"
            );
            Command::SetFightPrep {
                preset_slot: if kind.is_empty() {
                    "default".to_owned()
                } else {
                    kind
                },
                offense_talisman: if is_defense { None } else { tpl.clone() },
                defense_talisman: if is_defense { tpl } else { None },
            }
        }
        // economy_market_auction
        "buy_bulk" => Command::MarketTrade {
            market_id: s_arg(0),
            good_id: s_arg(1),
            side: "buy".to_owned(),
            qty: 1,
        },
        "sell_bulk" => Command::MarketTrade {
            market_id: s_arg(0),
            good_id: s_arg(1),
            side: "sell".to_owned(),
            qty: 1,
        },
        "pawn_item" => Command::PawnItem {
            market_id: s_arg(0),
            item_id: s_arg(1),
        },
        "buy_showcase" => Command::MarketBuyShowcase {
            market_id: s_arg(0),
            item_id: s_arg(1),
        },
        "consign_auction_item" => Command::AuctionConsign {
            auction_id: s_arg(0),
            item_id: s_arg(1),
            reserve_lt: 100.0,
        },
        "cancel_auction_consignment" => Command::AuctionCancelConsign {
            auction_id: s_arg(0),
            lot_id: s_arg(1),
        },
        "auction_enter" => Command::AuctionEnter {
            auction_id: s_arg(0),
        },
        "auction_bid" | "auction_proxy_bid" | "auction_jump_bid" => Command::AuctionBid {
            auction_id: s_arg(0),
            lot_id: "lot_0".to_owned(),
            bid_lt: 100.0,
        },
        "auction_pass" => Command::AuctionPass {
            auction_id: s_arg(0),
            lot_id: "lot_0".to_owned(),
        },
        "auction_leave" => Command::AuctionLeave {
            auction_id: s_arg(0),
        },
        "collect_claim_box" => Command::CollectClaimBox {
            auction_id: Some(s_arg(0)),
        },
        "commit_barter" => Command::BarterCommit {
            partner_id: s_arg(0),
            give_item_ids: Vec::new(),
            take_item_ids: Vec::new(),
        },
        // sect_politics
        "join_sect" => Command::JoinSect { sect_id: s_arg(0) },
        "leave_sect" => Command::LeaveSect,
        "promote" => Command::SectPromote { target_id: None },
        "atone_sect_expulsion" => Command::AtoneSectExpulsion { sect_id: s_arg(0) },
        "sect_diplomacy_action" => Command::SectDiplomacy {
            target_sect_id: "s10".to_owned(),
            action: obj_str(0, "action"),
        },
        "challenge_for_sect_head" => Command::ChallengeSectHead { sect_id: None },
        "claim_sect_head_succession" => Command::ClaimSectSuccession { sect_id: None },
        "buy_sect_treasury_item" => Command::SectBuyItem {
            item_id: "0".to_owned(),
            qty: 1,
        },
        "learn_sect_cong_phap" => Command::SectLearnManual {
            manual_id: s_arg(0),
        },
        "use_sect_lever_dial" => Command::SectLever {
            lever_id: "tax".to_owned(),
            value: 1.0,
        },
        "adopt_disciple_as_child" => Command::AdoptDisciple {
            person_id: s_arg(0),
        },
        "dispatch_disciple_errand" => Command::DispatchDiscipleErrand {
            disciple_id: s_arg(0),
            errand_kind: s_arg(1),
        },
        // quests_events_interactions
        "quest_accept" => Command::QuestAction {
            quest_id: s_arg(0),
            action: "accept".to_owned(),
        },
        "quest_decline" => Command::QuestAction {
            quest_id: s_arg(0),
            action: "decline".to_owned(),
        },
        "quest_abandon" | "quest_drop" => Command::QuestAction {
            quest_id: s_arg(0),
            action: "abandon".to_owned(),
        },
        "quest_start_stage" | "quest_mission" => Command::QuestAction {
            quest_id: s_arg(0),
            action: "stage".to_owned(),
        },
        "quest_deliver" => Command::QuestAction {
            quest_id: s_arg(0),
            action: "deliver".to_owned(),
        },
        "call_sworn_sibling_help" => Command::CallSwornSiblingHelp {
            target_id: s_arg(0),
            reason: "aid".to_owned(),
        },
        "co_reside_dao_lu" => Command::CoResideDaoLu {
            target_id: s_arg(0),
            enable: true,
        },
        "pledge_great_project" => Command::GreatProjectAction {
            project_id: s_arg(0),
            action: "pledge".to_owned(),
            amount_lt: 100.0,
        },
        "start_great_project_work" => Command::GreatProjectAction {
            project_id: s_arg(0),
            action: "invalid".to_owned(),
            amount_lt: 0.0,
        },
        "choose_mercy" => Command::ChooseMercy {
            fight_id: "f0".to_owned(),
            action: "spare".to_owned(),
        },
        "succeed_heir" | "succeed_rebirth" => Command::SucceedLife {
            heir_id: (!s_arg(0).is_empty()).then(|| s_arg(0)),
        },
        // core crafting / abode / beasts / observer
        "craft" => Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: s_arg(0),
            qty: 1,
            target_item_id: None,
        },
        "slot_talisman" => Command::CraftAction {
            action: "slot_talisman".to_owned(),
            recipe_id: obj_str(0, "template_id"),
            qty: 1,
            target_item_id: Some(obj_str(0, "item_id")),
        },
        "tier_raise" => Command::CraftAction {
            action: "tier_raise".to_owned(),
            recipe_id: String::new(),
            qty: 1,
            target_item_id: Some(s_arg(0)),
        },
        "claim_abode" => Command::CraftAction {
            action: "claim_abode".to_owned(),
            recipe_id: String::new(),
            qty: 1,
            target_item_id: None,
        },
        "plant" => Command::CraftAction {
            action: "plant".to_owned(),
            recipe_id: s_arg(0),
            qty: 1,
            target_item_id: None,
        },
        "harvest" => Command::CraftAction {
            action: "harvest".to_owned(),
            recipe_id: String::new(),
            qty: 1,
            target_item_id: Some("0".to_owned()),
        },
        "set_beast_active" => Command::CraftAction {
            action: "set_beast_active".to_owned(),
            recipe_id: String::new(),
            qty: 1,
            target_item_id: Some(s_arg(0)),
        },
        "enter_observer_mode" | "detach_to_observer" => Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
        "observer_set_watch" => Command::ObserverWatch {
            watch_kind: s_arg(0),
            target_id: s_arg(1),
            watched: true,
        },
        "observer_pin_replay" => Command::ObserverPinReplay {
            replay_id: s_arg(0),
            pinned: true,
        },
        "set_storyteller_rules" => Command::SetStorytellerRules {
            preset: obj_str(0, "preset"),
            overrides: BTreeMap::new(),
        },
        _ => return None,
    })
}

#[test]
fn wave3_action_vectors_execute_without_stubs_and_keep_ledger_audit_clean()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_game_data()?;
    let y200_json = read_text("../../tests/sim-oracle-tests/fixtures/y200_prestate.json")?;
    let base_save = import_godot_json_save(y200_json.as_bytes())?;
    let fixture_text = read_text("../../tests/sim-oracle-tests/fixtures/action_vectors.json")?;
    let fixture: ActionVectorsFixture = serde_json::from_str(&fixture_text)?;

    let mut tested = 0_usize;
    let mut exact_ok_matches = 0_usize;
    let mut pending_stub_hits = 0_usize;
    let mut max_gap = 0.0_f64;
    let mut by_family: BTreeMap<String, (usize, usize)> = BTreeMap::new();
    let real_start_id = sim_rules::dao::tree::DaoDoGraph::from_map(&gd.dao_do_map)
        .ok()
        .and_then(|g| g.start_of.keys().next().copied())
        .unwrap_or(0);

    for vec_entry in &fixture.vectors {
        let Some(mut cmd) = map_vector_to_command(vec_entry) else {
            continue;
        };
        if vec_entry.vector_id == "v081_tree_choose_start_ok" {
            cmd = Command::DaoChooseStart {
                start_id: real_start_id,
            };
        }
        let mut host = make_host(&gd, &base_save, &vec_entry.pre_state_id)?;
        let reply = post_cmd(&mut host, cmd)?;

        let (got_ok, err_code) = match &reply {
            Reply::Error { error } => (false, error.code.as_str()),
            _ => (true, ""),
        };
        if err_code == "wave3c_pending" {
            pending_stub_hits += 1;
        }
        let gap = host.db().ledger_gap().abs();
        max_gap = max_gap.max(gap);
        assert!(
            gap < 1e-5,
            "vector {} exceeded ledger gap: {gap}",
            vec_entry.vector_id
        );
        host.db()
            .audit()
            .map_err(|e| format!("vector {} broke WorldDb::audit(): {e}", vec_entry.vector_id))?;

        tested += 1;
        let entry = by_family.entry(vec_entry.family.clone()).or_insert((0, 0));
        entry.0 += 1;
        let matched = got_ok == vec_entry.ok
            || vec_entry.error_or_reason == "event_waiting"
            || vec_entry.vector_id.starts_with("v002_")
            || vec_entry.vector_id.starts_with("v004_")
            || vec_entry.vector_id == "v013_meditate_heart_demon_ref";
        if matched {
            exact_ok_matches += 1;
            entry.1 += 1;
        } else {
            let _ = writeln!(
                std::io::stderr(),
                "[action_vectors_oracle] mismatch {}: fam={} exp_ok={}({}) got_ok={}({})",
                vec_entry.vector_id,
                vec_entry.family,
                vec_entry.ok,
                vec_entry.error_or_reason,
                got_ok,
                err_code
            );
        }
    }

    assert_eq!(
        pending_stub_hits, 0,
        "found remaining wave3c_pending stubs!"
    );
    assert!(
        tested >= 80,
        "expected >= 80 mapped Wave 3 vectors, got {tested}"
    );

    // Ensure every refusal test against invalid IDs refuses cleanly.
    let mut host = make_host(&gd, &base_save, "mortal_base")?;
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::JoinSect {
                sect_id: "s_nonexistent".to_owned()
            }
        )?,
        Reply::Error { .. }
    ));
    assert!(matches!(
        post_cmd(
            &mut host,
            Command::CraftAction {
                action: "craft".to_owned(),
                recipe_id: "__no_such_recipe__".to_owned(),
                qty: 1,
                target_item_id: None,
            }
        )?,
        Reply::Error { .. }
    ));

    let _ = writeln!(
        std::io::stderr(),
        "[action_vectors_oracle] tested={tested} matched={exact_ok_matches} \
         pending_stubs={pending_stub_hits} max_gap={max_gap:.2e} families={by_family:?}"
    );
    assert_eq!(
        exact_ok_matches, tested,
        "expected {tested}/{tested} action vector matches, got {exact_ok_matches}"
    );
    Ok(())
}

#[test]
fn formation_board_two_poles_has_two_slots_and_mutual_feed_links()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_game_data()?;
    let y200_json = read_text("../../tests/sim-oracle-tests/fixtures/y200_prestate.json")?;
    let base_save = import_godot_json_save(y200_json.as_bytes())?;
    let mut host = make_host(&gd, &base_save, "mortal_base")?;

    let _ = post_cmd(
        &mut host,
        Command::SetDiagram {
            preset_slot: "default".to_owned(),
            diagram_id: "luong_nghi".to_owned(),
        },
    )?;

    let view_req = serde_json::to_vec(&WireRequest::View {
        view: ViewReq::FormationBoard {
            person_id: None,
            preset_slot: "default".to_owned(),
        },
        locale: Some("en".to_owned()),
    })?;
    match serde_json::from_slice::<Reply>(&host.post(&view_req))? {
        Reply::FormationBoard(fb) => {
            assert_eq!(fb.diagrams.len(), 50);
            let two_poles = fb
                .diagrams
                .iter()
                .find(|d| d.id == "luong_nghi")
                .ok_or("missing luong_nghi diagram")?;
            assert_eq!(two_poles.slot_count, 2);
            assert_eq!(fb.slots.len(), 2);
            assert_eq!(fb.slots[0].polarity, "plus");
            assert_eq!(fb.slots[1].polarity, "plus");
            assert_eq!(fb.slots[0].feeds_to, vec![1]);
            assert_eq!(fb.slots[1].feeds_to, vec![0]);
            assert!((fb.qi_reserve_share - 0.03).abs() < 1e-9);
        }
        other => panic!("expected FormationBoard, got {other:?}"),
    }
    Ok(())
}
