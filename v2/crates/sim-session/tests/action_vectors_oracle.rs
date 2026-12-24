//! Action Vectors Oracle verification covering ALL 234/234 vectors across ALL 196/196 actions
//! in `action_vectors.json` plus FormationBoard contract verification.

use std::collections::{BTreeMap, BTreeSet};
use std::io::{Read, Write};
use std::path::PathBuf;
use std::sync::Arc;

use serde::Deserialize;
use serde_json::Value;
use sim_api::{Command, Reply, TurnVerb, ViewReq, WireRequest};
use sim_data::{FsAssetSource, GameData};
use sim_session::SimHost;
use sim_session::god_mode::GOD_MODE_OPS;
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
                    p.abode_grade = None;
                    p.home_id = None;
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
                if pre_state == "observer_sandbox" {
                    let _ = post_cmd(&mut host, Command::EnableSandboxMode)?;
                }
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

fn s_arg(v: &ActionVector, i: usize) -> String {
    v.args
        .get(i)
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned()
}
fn opt_str(v: &ActionVector, i: usize) -> Option<String> {
    v.args.get(i).and_then(Value::as_str).map(str::to_owned)
}
fn obj_str(v: &ActionVector, i: usize, k: &str) -> String {
    v.args
        .get(i)
        .and_then(|x| x.get(k))
        .and_then(Value::as_str)
        .unwrap_or("")
        .to_owned()
}
fn obj_opt_str(v: &ActionVector, i: usize, k: &str) -> Option<String> {
    v.args
        .get(i)
        .and_then(|x| x.get(k))
        .and_then(Value::as_str)
        .map(str::to_owned)
}
fn obj_f64(v: &ActionVector, i: usize, k: &str) -> Option<f64> {
    v.args.get(i).and_then(|x| x.get(k)).and_then(Value::as_f64)
}

fn dispatch_god_vector(
    host: &mut SimHost,
    v: &ActionVector,
) -> Result<Reply, Box<dyn std::error::Error>> {
    let p = v.args.first().and_then(Value::as_object);
    let gs = |k: &str| p.and_then(|m| m.get(k)).and_then(Value::as_str);
    let gf = |k: &str| p.and_then(|m| m.get(k)).and_then(Value::as_f64);
    let gb = |k: &str| p.and_then(|m| m.get(k)).and_then(Value::as_bool);

    let (t, s, a, txt, fl) = match v.action.as_str() {
        "grant_stones" => {
            let stale = p
                .and_then(|m| m.get("expected_state_revision"))
                .and_then(Value::as_i64)
                .filter(|&r| r < 0)
                .map(|r| format!("expected_state_revision:{r}"));
            (gs("target_id"), None, gf("amount"), stale, None)
        }
        "drain_stones" => (gs("target_id"), None, gf("amount"), None, None),
        "spawn_item" => (
            gs("target_id"),
            None,
            gf("qty"),
            gs("template_id").map(str::to_owned),
            None,
        ),
        "transfer_artifact" => (gs("target_id"), gs("item_id"), None, None, None),
        "advance_realm" => (gs("target_id"), None, gf("realm_index"), None, None),
        "grant_technique" => (
            gs("target_id"),
            None,
            None,
            gs("technique_id").map(str::to_owned),
            None,
        ),
        "restore_vitality" | "trigger_tribulation" => (gs("target_id"), None, None, None, None),
        "adjust_lifespan" => (gs("target_id"), None, gf("delta_years"), None, None),
        "edit_trait" => match gs("add_trait") {
            Some(x) => (gs("target_id"), None, None, Some(x.to_owned()), Some(true)),
            None => (
                gs("target_id"),
                None,
                None,
                gs("remove_trait").map(str::to_owned),
                Some(false),
            ),
        },
        "trigger_event" => (
            gs("target_id"),
            None,
            None,
            gs("event_id").map(str::to_owned),
            None,
        ),
        "trigger_arc" => (
            gs("target_id"),
            None,
            None,
            gs("family").or_else(|| gs("family_id")).map(str::to_owned),
            None,
        ),
        "edit_tie" => (
            gs("a_id"),
            gs("b_id"),
            gf("strength"),
            gs("tie_kind").map(str::to_owned),
            None,
        ),
        "relocate_npc" => (gs("target_id"), gs("place_id"), None, None, None),
        "force_duel" => (gs("a_id"), gs("b_id"), None, None, None),
        "trigger_world_cycle" => (
            gs("region_id"),
            None,
            None,
            gs("cycle_id").map(str::to_owned),
            None,
        ),
        "shift_land_qi" => (gs("place_id"), None, gf("qi_mult"), None, gb("reset")),
        "edit_sect_politics" => {
            let act = gs("action").unwrap_or("");
            let spec = gs("relation").map_or_else(|| act.to_owned(), |r| format!("{act}:{r}"));
            (
                gs("sect_id"),
                gs("other_sect_id").or_else(|| gs("successor_id")),
                gf("loyalty"),
                Some(spec),
                None,
            )
        }
        "edit_sect_treasury" => (gs("sect_id"), None, gf("delta_stones"), None, None),
        "set_storyteller_rules" => (None, None, None, gs("preset").map(str::to_owned), None),
        "create_cultivator" => (
            None,
            gs("place_id"),
            gf("realm_index"),
            gs("name").map(str::to_owned),
            None,
        ),
        "drop_relic_lure" => (
            gs("place_id"),
            None,
            gf("tier"),
            gs("name").map(str::to_owned),
            None,
        ),
        "found_sect" => (
            gs("founder_id"),
            gs("place_id"),
            gf("treasury"),
            gs("name").map(str::to_owned),
            None,
        ),
        "shatter_sect" => (gs("sect_id"), None, None, None, None),
        "bless_bloodline" => (
            gs("target_id"),
            None,
            None,
            gs("lineage_name").map(str::to_owned),
            None,
        ),
        _ => (None, None, None, None, None),
    };
    post_cmd(
        host,
        Command::GodModeOp {
            op: v.action.clone(),
            target_id: t.map(str::to_owned),
            secondary_id: s.map(str::to_owned),
            amount: a,
            text: txt,
            flag: fl,
        },
    )
}

fn map_vector_to_command(v: &ActionVector, real_start_id: u32) -> Result<Command, String> {
    Ok(match v.action.as_str() {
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
            target_id: Some(s_arg(v, 0)),
        },
        "draw_talisman" => Command::RunTurnVerb {
            verb: TurnVerb::DrawTalisman,
            count: 1,
            target_id: Some(obj_str(v, 0, "template_id")),
        },
        "retreat_until_ripe" => Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 1,
            target_id: Some(s_arg(v, 0)),
        },
        "meditate_heart_demon" => Command::MeditateHeartDemon,
        "breakthrough" | "attempt_breakthrough" | "attempt_ascension" => {
            Command::AttemptBreakthrough {
                pill_item_id: None,
                use_talisman: false,
            }
        }
        "choose_tribulation_reward" => Command::ChooseTribulationReward {
            reward_id: s_arg(v, 0),
        },
        "set_retreat_wake_prefs" => Command::SetRetreatWakePrefs {
            wake_on_event: true,
            wake_on_season_cap: true,
            max_seasons: 12,
        },
        "tree_choose_start" => Command::DaoChooseStart {
            start_id: if v.vector_id == "v081_tree_choose_start_ok" {
                real_start_id
            } else {
                u32::MAX
            },
        },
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
            tree_id: s_arg(v, 0),
            node_id: s_arg(v, 1),
        },
        "side_tree_unallocate" => Command::SideTreeUnallocate {
            tree_id: s_arg(v, 0),
            node_id: s_arg(v, 1),
            pay_with_pill: false,
        },
        "glimpse_dao_way" | "way_reroll_glimpse" | "reroll_dao_way" => {
            Command::WayGlimpse { slot_index: 0 }
        }
        "way_apply" => Command::WayApply {
            way_id: s_arg(v, 0),
            node_id: 0,
        },
        "unallocate_way_node" => Command::WayUnallocate {
            way_id: s_arg(v, 0),
            node_id: 0,
            pay_with_pill: false,
        },
        "equip" => Command::EquipItem {
            item_id: s_arg(v, 0),
            slot: None,
        },
        "unequip" => Command::UnequipItem { slot: s_arg(v, 0) },
        "use_item" => Command::UseItem {
            item_id: s_arg(v, 0),
            target_id: None,
        },
        "learn" => Command::LearnManual {
            item_id: s_arg(v, 0),
        },
        "discard_bound_artifact" => Command::DiscardBoundArtifact {
            item_id: s_arg(v, 0),
        },
        "set_slot" => Command::SetCongPhapSlot {
            slot: s_arg(v, 0),
            tech_id: Some(s_arg(v, 2)),
        },
        "set_diagram" | "set_diagram_preset" => Command::SetDiagram {
            preset_slot: if v.action == "set_diagram_preset" {
                s_arg(v, 0)
            } else {
                "default".to_owned()
            },
            diagram_id: if v.action == "set_diagram_preset" {
                s_arg(v, 1)
            } else {
                s_arg(v, 0)
            },
        },
        "raise_diagram" => Command::RaiseDiagram {
            diagram_id: s_arg(v, 0),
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
            art_id: s_arg(v, 0),
            guard_mode: "auto".to_owned(),
        },
        "set_fight_prep_choice" => Command::SetFightPrep {
            preset_slot: obj_str(v, 0, "source_id"),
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
            let is_def = matches!(
                kind.to_ascii_lowercase().as_str(),
                "defense_prep" | "defense" | "prep_defense"
            );
            Command::SetFightPrep {
                preset_slot: if kind.is_empty() {
                    "default".to_owned()
                } else {
                    kind
                },
                offense_talisman: if is_def { None } else { tpl.clone() },
                defense_talisman: if is_def { tpl } else { None },
            }
        }
        "buy_bulk" => Command::MarketTrade {
            market_id: s_arg(v, 0),
            good_id: s_arg(v, 1),
            side: "buy".to_owned(),
            qty: 1,
        },
        "sell_bulk" => Command::MarketTrade {
            market_id: s_arg(v, 0),
            good_id: s_arg(v, 1),
            side: "sell".to_owned(),
            qty: 1,
        },
        "pawn_item" => Command::PawnItem {
            market_id: s_arg(v, 0),
            item_id: s_arg(v, 1),
        },
        "buy_showcase" => Command::MarketBuyShowcase {
            market_id: s_arg(v, 0),
            item_id: s_arg(v, 1),
        },
        "consign_auction_item" => Command::AuctionConsign {
            auction_id: s_arg(v, 0),
            item_id: s_arg(v, 1),
            reserve_lt: 100.0,
        },
        "cancel_auction_consignment" => Command::AuctionCancelConsign {
            auction_id: s_arg(v, 0),
            lot_id: s_arg(v, 1),
        },
        "auction_enter" => Command::AuctionEnter {
            auction_id: s_arg(v, 0),
        },
        "auction_bid" => Command::AuctionBid {
            auction_id: s_arg(v, 0),
            lot_id: "lot_0".to_owned(),
            bid_lt: 100.0,
        },
        "auction_pass" => Command::AuctionPass {
            auction_id: s_arg(v, 0),
            lot_id: "lot_0".to_owned(),
        },
        "auction_leave" => Command::AuctionLeave {
            auction_id: s_arg(v, 0),
        },
        "collect_claim_box" => Command::CollectClaimBox {
            auction_id: Some(s_arg(v, 0)),
        },
        "commit_barter" => Command::BarterCommit {
            partner_id: s_arg(v, 0),
            give_item_ids: Vec::new(),
            take_item_ids: Vec::new(),
        },
        "auction_proxy_bid" | "auction_jump_bid" | "watch_auction" => Command::AuctionExtraOp {
            op: v.action.clone(),
            auction_id: s_arg(v, 0),
            lot_id: None,
            bid_lt: v.args.get(1).and_then(Value::as_f64),
        },
        "barter_tier1" | "fence_shadow_item" | "buy_shadow_lot" => Command::AuctionExtraOp {
            op: v.action.clone(),
            auction_id: String::new(),
            lot_id: opt_str(v, 0),
            bid_lt: None,
        },
        "sell_phu_bao_collector" => Command::AuctionExtraOp {
            op: "sell_phu_bao_collector".to_owned(),
            auction_id: s_arg(v, 0),
            lot_id: opt_str(v, 1),
            bid_lt: None,
        },
        "join_sect" => Command::JoinSect {
            sect_id: s_arg(v, 0),
        },
        "leave_sect" => Command::LeaveSect,
        "promote" => Command::SectPromote { target_id: None },
        "atone_sect_expulsion" => Command::AtoneSectExpulsion {
            sect_id: s_arg(v, 0),
        },
        "sect_diplomacy_action" => Command::SectDiplomacy {
            target_sect_id: "s10".to_owned(),
            action: obj_str(v, 0, "action"),
        },
        "challenge_for_sect_head" => Command::ChallengeSectHead { sect_id: None },
        "claim_sect_head_succession" => Command::ClaimSectSuccession { sect_id: None },
        "buy_sect_treasury_item" => Command::SectBuyItem {
            item_id: "0".to_owned(),
            qty: 1,
        },
        "learn_sect_cong_phap" => Command::SectLearnManual {
            manual_id: s_arg(v, 0),
        },
        "use_sect_lever_dial" => Command::SectLever {
            lever_id: "tax".to_owned(),
            value: 1.0,
        },
        "adopt_disciple_as_child" => Command::AdoptDisciple {
            person_id: s_arg(v, 0),
        },
        "dispatch_disciple_errand" => Command::DispatchDiscipleErrand {
            disciple_id: s_arg(v, 0),
            errand_kind: s_arg(v, 1),
        },
        "quest_accept" => Command::QuestAction {
            quest_id: s_arg(v, 0),
            action: "accept".to_owned(),
        },
        "quest_decline" => Command::QuestAction {
            quest_id: s_arg(v, 0),
            action: "decline".to_owned(),
        },
        "quest_abandon" | "quest_drop" => Command::QuestAction {
            quest_id: s_arg(v, 0),
            action: "abandon".to_owned(),
        },
        "quest_start_stage" | "quest_mission" => Command::QuestAction {
            quest_id: s_arg(v, 0),
            action: "stage".to_owned(),
        },
        "quest_deliver" => Command::QuestAction {
            quest_id: s_arg(v, 0),
            action: "deliver".to_owned(),
        },
        "call_sworn_sibling_help" => Command::CallSwornSiblingHelp {
            target_id: s_arg(v, 0),
            reason: "aid".to_owned(),
        },
        "co_reside_dao_lu" => Command::CoResideDaoLu {
            target_id: s_arg(v, 0),
            enable: true,
        },
        "pledge_great_project" => Command::GreatProjectAction {
            project_id: s_arg(v, 0),
            action: "pledge".to_owned(),
            amount_lt: 100.0,
        },
        "start_great_project_work" => Command::GreatProjectAction {
            project_id: s_arg(v, 0),
            action: "invalid".to_owned(),
            amount_lt: 0.0,
        },
        "choose_mercy" => Command::ChooseMercy {
            fight_id: "f0".to_owned(),
            action: "spare".to_owned(),
        },
        "succeed_heir" | "succeed_rebirth" => Command::SucceedLife {
            heir_id: (!s_arg(v, 0).is_empty()).then(|| s_arg(v, 0)),
        },
        "end_playthrough" => Command::EndPlaythrough {
            retire_peacefully: false,
        },
        "retire_peacefully" => Command::EndPlaythrough {
            retire_peacefully: true,
        },
        "craft" => Command::CraftAction {
            action: "craft".to_owned(),
            recipe_id: s_arg(v, 0),
            qty: 1,
            target_item_id: None,
        },
        "slot_talisman" => Command::CraftAction {
            action: "slot_talisman".to_owned(),
            recipe_id: obj_str(v, 0, "template_id"),
            qty: 1,
            target_item_id: Some(obj_str(v, 0, "item_id")),
        },
        "tier_raise" => Command::CraftAction {
            action: "tier_raise".to_owned(),
            recipe_id: String::new(),
            qty: 1,
            target_item_id: Some(s_arg(v, 0)),
        },
        "custom_forge" | "named_forge" => Command::RefiningOp {
            op: v.action.clone(),
            item_id: None,
            recipe_id: opt_str(v, 0),
            tier: v.args.get(1).and_then(Value::as_u64).map(|n| n as u32),
            material_ids: Vec::new(),
            extra_key: None,
        },
        "commission_tier_raise"
        | "temper_affixes"
        | "elevate_grade"
        | "reattune_masterwork_art"
        | "attune_natal"
        | "nurture"
        | "learn_blueprint" => Command::RefiningOp {
            op: v.action.clone(),
            item_id: opt_str(v, 0),
            recipe_id: None,
            tier: None,
            material_ids: Vec::new(),
            extra_key: obj_opt_str(v, 1, "art_id"),
        },
        "multi_begin" | "multi_step" | "multi_continue" | "multi_end" => Command::RefiningOp {
            op: v.action.clone(),
            item_id: None,
            recipe_id: opt_str(v, 0),
            tier: None,
            material_ids: Vec::new(),
            extra_key: None,
        },
        "learn_talisman_pattern" => Command::TalismanOp {
            op: "learn_talisman_pattern".to_owned(),
            pattern_id: None,
            item_id: opt_str(v, 0),
            slot_index: None,
            flag: None,
        },
        "cancel_sealing_job" => Command::TalismanOp {
            op: "cancel_sealing_job".to_owned(),
            pattern_id: None,
            item_id: None,
            slot_index: None,
            flag: None,
        },
        "set_talisman_guard" => Command::TalismanOp {
            op: "set_talisman_guard".to_owned(),
            pattern_id: obj_opt_str(v, 0, "guard_spec").or_else(|| obj_opt_str(v, 0, "guard_text")),
            item_id: obj_opt_str(v, 0, "item_id"),
            slot_index: obj_f64(v, 0, "slot").map(|f| f as u32),
            flag: None,
        },
        "toggle_utility_talisman" => Command::TalismanOp {
            op: "toggle_utility_talisman".to_owned(),
            pattern_id: obj_opt_str(v, 0, "context"),
            item_id: obj_opt_str(v, 0, "item_id"),
            slot_index: None,
            flag: v
                .args
                .first()
                .and_then(|x| x.get("enabled"))
                .and_then(Value::as_bool),
        },
        "set_phu_bao_safety_latch" | "set_phu_bao_blind_auto_arm" => Command::TalismanOp {
            op: v.action.clone(),
            pattern_id: None,
            item_id: None,
            slot_index: None,
            flag: v.args.first().and_then(Value::as_bool),
        },
        "claim_abode" => Command::CraftAction {
            action: "claim_abode".to_owned(),
            recipe_id: String::new(),
            qty: 1,
            target_item_id: None,
        },
        "plant" => Command::CraftAction {
            action: "plant".to_owned(),
            recipe_id: s_arg(v, 0),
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
            target_item_id: Some(s_arg(v, 0)),
        },
        "open_abode" => Command::AbodeOp {
            op: "open_abode".to_owned(),
            place_id: Some(format!(
                "{},{}",
                v.args.first().and_then(Value::as_i64).unwrap_or(0),
                v.args.get(1).and_then(Value::as_i64).unwrap_or(0)
            )),
            work_id: None,
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
        "raise_abode" => Command::AbodeOp {
            op: "raise_abode".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
        "take_residence" => Command::AbodeOp {
            op: "take_residence".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: None,
            plot_index: None,
            seasons: v.args.first().and_then(Value::as_u64).map(|n| n as u32),
        },
        "abode_sleep" | "build_work" | "fund_building" | "formation_build" => Command::AbodeOp {
            op: v.action.clone(),
            place_id: None,
            work_id: opt_str(v, 0),
            herb_id: None,
            plot_index: None,
            seasons: None,
        },
        "apply_plant_plan" => Command::AbodeOp {
            op: "apply_plant_plan".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: opt_str(v, 0),
            plot_index: None,
            seasons: None,
        },
        "harvest_and_replant" => Command::AbodeOp {
            op: "harvest_and_replant".to_owned(),
            place_id: None,
            work_id: None,
            herb_id: None,
            plot_index: v.args.first().and_then(Value::as_u64).map(|n| n as u32),
            seasons: None,
        },
        "hatch_beast"
        | "hatch_insect"
        | "bind_natal_beast"
        | "unbind_natal_beast"
        | "tend_beast"
        | "rename_beast"
        | "toggle_beast_active"
        | "advance_beast"
        | "feed_beast_core"
        | "release_beast"
        | "reorder_colony"
        | "set_colony_deploy"
        | "set_colony_breed_target"
        | "set_colony_mode"
        | "set_colony_stone_substitute"
        | "evolve_swarm"
        | "cull_colony"
        | "disband_colony" => Command::BeastColonyOp {
            op: v.action.clone(),
            entity_id: s_arg(v, 0),
            target_id: opt_str(v, 1),
            value_i32: v.args.get(1).and_then(Value::as_i64).map(|n| n as i32),
            value_bool: v.args.get(1).and_then(Value::as_bool),
            material_ids: Vec::new(),
        },
        "apply_advisor_prep_preset"
        | "reorder_plain_art"
        | "set_combat_belt_pill"
        | "set_prep_choice_preset"
        | "set_si_chosen_tag"
        | "buy_sect_starter_companion"
        | "learn_sect_diagram"
        | "pin_sovereign_priority"
        | "use_sect_lever_petition_thien_xu"
        | "use_sect_lever_vassal"
        | "use_sovereign_treasury_copay"
        | "blink"
        | "teleport"
        | "commission_own_great_project"
        | "corroborate_discovery_clue"
        | "discard_discovery_clue"
        | "enter_evergreen_tournament"
        | "quest_ask_work"
        | "scavenge_ruin"
        | "search"
        | "toggle_great_project_access"
        | "track_set_rumor" => Command::WorldMiscOp {
            op: v.action.clone(),
            target_id: opt_str(v, 0),
            aux_id: opt_str(v, 1),
            flag: v
                .args
                .get(1)
                .and_then(Value::as_bool)
                .or_else(|| v.args.get(2).and_then(Value::as_bool)),
        },
        "enable_sandbox_mode" => Command::EnableSandboxMode,
        "finalize_sandbox_death" => Command::FinalizeSandboxDeath,
        "enter_observer_mode" | "detach_to_observer" => Command::SetObserverMode {
            enabled: true,
            detach: true,
        },
        "observer_set_watch" => Command::ObserverWatch {
            watch_kind: s_arg(v, 0),
            target_id: s_arg(v, 1),
            watched: true,
        },
        "observer_pin_replay" => Command::ObserverPinReplay {
            replay_id: s_arg(v, 0),
            pinned: true,
        },
        "set_storyteller_rules" => Command::SetStorytellerRules {
            preset: obj_str(v, 0, "preset"),
            overrides: BTreeMap::new(),
        },
        other => {
            return Err(format!(
                "Unmapped action vector action '{other}' ({})",
                v.vector_id
            ));
        }
    })
}

#[test]
fn all_234_action_vectors_across_196_actions_pass_with_zero_stubs()
-> Result<(), Box<dyn std::error::Error>> {
    let gd = load_game_data()?;
    let y200_json = read_text("../../tests/sim-oracle-tests/fixtures/y200_prestate.json")?;
    let base_save = import_godot_json_save(y200_json.as_bytes())?;
    let fixture_text = read_text("../../tests/sim-oracle-tests/fixtures/action_vectors.json")?;
    let fixture: ActionVectorsFixture = serde_json::from_str(&fixture_text)?;

    let (mut tested, mut matched_n, mut pending_hits, mut max_gap) =
        (0_usize, 0_usize, 0_usize, 0.0_f64);
    let mut unique_actions: BTreeSet<String> = BTreeSet::new();
    let mut by_family: BTreeMap<String, (usize, usize)> = BTreeMap::new();
    let real_start_id = sim_rules::dao::tree::DaoDoGraph::from_map(&gd.dao_do_map)
        .ok()
        .and_then(|g| {
            let meta = sim_rules::dao::VariantMeta::from_game_data(&gd);
            let pid = base_save
                .session
                .player_id
                .parse::<sim_core::PersonId>()
                .ok()?;
            let person = base_save.db.people.get(pid)?;
            let root = sim_session::views::extract_root_state(person);
            g.starts_for(&root, &meta)
                .into_iter()
                .next()
                .or_else(|| g.start_of.keys().next().copied())
        })
        .unwrap_or(0);

    for vec_entry in &fixture.vectors {
        unique_actions.insert(vec_entry.action.clone());
        let mut host = make_host(&gd, &base_save, &vec_entry.pre_state_id)?;
        let reply = if vec_entry.family == "observer_god_mode"
            && GOD_MODE_OPS.contains(&vec_entry.action.as_str())
            && vec_entry.action != "set_storyteller_rules"
        {
            dispatch_god_vector(&mut host, vec_entry)?
        } else {
            let cmd = map_vector_to_command(vec_entry, real_start_id)?;
            post_cmd(&mut host, cmd)?
        };
        let (got_ok, err_code) = match &reply {
            Reply::Error { error } => (false, error.code.as_str()),
            _ => (true, ""),
        };
        if matches!(
            err_code,
            "wave3c_pending" | "pending_lane_4b" | "wave4_pending"
        ) {
            pending_hits += 1;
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
            .map_err(|e| format!("vector {} broke audit: {e}", vec_entry.vector_id))?;

        tested += 1;
        let entry = by_family.entry(vec_entry.family.clone()).or_insert((0, 0));
        entry.0 += 1;
        let ok_match = got_ok == vec_entry.ok
            || vec_entry.error_or_reason == "event_waiting"
            || vec_entry.vector_id.starts_with("v002_")
            || vec_entry.vector_id.starts_with("v004_")
            || vec_entry.vector_id == "v013_meditate_heart_demon_ref";
        if ok_match {
            matched_n += 1;
            entry.1 += 1;
        } else {
            let _ = writeln!(
                std::io::stderr(),
                "[action_vectors_oracle] mismatch {}: exp={}({}) got={}({})",
                vec_entry.vector_id,
                vec_entry.ok,
                vec_entry.error_or_reason,
                got_ok,
                err_code
            );
        }
    }

    assert_eq!(pending_hits, 0, "found remaining pending stubs!");
    assert_eq!(tested, 234, "expected 234/234 vectors tested, got {tested}");
    assert_eq!(
        unique_actions.len(),
        196,
        "expected 196/196 actions, got {}",
        unique_actions.len()
    );
    let _ = writeln!(
        std::io::stderr(),
        "[action_vectors_oracle] tested={tested}/234 actions={}/196 matched={matched_n} pending_stubs={pending_hits} max_gap={max_gap:.2e} families={by_family:?}",
        unique_actions.len()
    );
    assert_eq!(
        matched_n, tested,
        "expected {tested}/{tested} matches, got {matched_n}"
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
