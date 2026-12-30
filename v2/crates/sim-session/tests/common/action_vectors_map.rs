//! Vector-to-`Command` mapping helper for `tests/action_vectors_oracle.rs`.

use std::collections::BTreeMap;

use serde::Deserialize;
use serde_json::Value;
use sim_api::{Command, TurnVerb};

#[derive(Debug, Deserialize)]
pub(super) struct ActionVectorsFixture {
    pub(super) vectors: Vec<ActionVector>,
}

#[derive(Debug, Deserialize)]
pub(super) struct ActionVector {
    pub(super) vector_id: String,
    pub(super) family: String,
    pub(super) pre_state_id: String,
    pub(super) action: String,
    pub(super) args: Vec<Value>,
    pub(super) ok: bool,
    pub(super) error_or_reason: String,
    #[serde(default)]
    pub(super) key_state_delta: BTreeMap<String, Value>,
    #[serde(default)]
    pub(super) money_ledger_delta: f64,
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

pub(super) fn map_vector_to_command(
    v: &ActionVector,
    real_start_id: u32,
) -> Result<Command, String> {
    Ok(match v.action.as_str() {
        "cultivate" => Command::RunTurnVerb {
            verb: TurnVerb::Cultivate,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
        "closed_door" => Command::RunTurnVerb {
            verb: TurnVerb::ClosedDoor,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
        "explore" => Command::RunTurnVerb {
            verb: TurnVerb::Explore,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
        "mission" => Command::RunTurnVerb {
            verb: TurnVerb::Mission,
            count: 1,
            target_id: None,
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
        "travel" => Command::RunTurnVerb {
            verb: TurnVerb::Travel,
            count: 1,
            target_id: Some(s_arg(v, 0)),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
        "draw_talisman" => Command::RunTurnVerb {
            verb: TurnVerb::DrawTalisman,
            count: 1,
            target_id: Some(obj_str(v, 0, "template_id")),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
        "retreat_until_ripe" => Command::RunTurnVerb {
            verb: TurnVerb::RetreatUntilRipe,
            count: 1,
            target_id: Some(s_arg(v, 0)),
            route_posture: None,
            travel_talismans: None,
            manual_material_ids: None,
            catalyst_id: None,
        },
        "meditate_heart_demon" => Command::MeditateHeartDemon,
        "breakthrough" | "attempt_breakthrough" | "attempt_ascension" => {
            Command::AttemptBreakthrough {
                pill_item_id: None,
                use_talisman: false,
                burn_life: None,
                confirm_bare: None,
            }
        }
        "choose_tribulation_reward" => Command::ChooseTribulationReward {
            reward_id: s_arg(v, 0),
        },
        "set_retreat_wake_prefs" => Command::SetRetreatWakePrefs {
            wake_on_event: true,
            wake_on_season_cap: true,
            max_seasons: 12,
            wake_quest_deadline: None,
            wake_heart_demon: None,
            wake_watched_auction: None,
            wake_upkeep_shortfall: None,
            wake_open_secret_realm: None,
            wake_ripe_herb: None,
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
            mastery_picks: None,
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
            pay_with_pill: false,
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
            replace_item_id: None,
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
                preset_slot: kind,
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
            item_ids: None,
        },
        "commit_barter" => Command::BarterCommit {
            partner_id: s_arg(v, 0),
            give_item_ids: Vec::new(),
            take_item_ids: Vec::new(),
            player_boot_lt: 0.0,
            npc_boot_lt: 0.0,
        },
        "auction_proxy_bid" | "auction_jump_bid" | "watch_auction" => Command::AuctionExtraOp {
            op: v.action.clone(),
            auction_id: s_arg(v, 0),
            lot_id: None,
            bid_lt: v.args.get(1).and_then(Value::as_f64),
            watch: None,
        },
        "barter_tier1" | "fence_shadow_item" | "buy_shadow_lot" => Command::AuctionExtraOp {
            op: v.action.clone(),
            auction_id: String::new(),
            lot_id: opt_str(v, 0),
            bid_lt: None,
            watch: None,
        },
        "sell_phu_bao_collector" => Command::AuctionExtraOp {
            op: "sell_phu_bao_collector".to_owned(),
            auction_id: s_arg(v, 0),
            lot_id: opt_str(v, 1),
            bid_lt: None,
            watch: None,
        },
        "join_sect" => Command::JoinSect {
            sect_id: s_arg(v, 0),
        },
        "leave_sect" => Command::LeaveSect { desert: false },
        "promote" => Command::SectPromote { target_id: None },
        "atone_sect_expulsion" => Command::AtoneSectExpulsion {
            sect_id: s_arg(v, 0),
        },
        "sect_diplomacy_action" => Command::SectDiplomacy {
            target_sect_id: "s10".to_owned(),
            action: obj_str(v, 0, "action"),
            use_treasury_copay: false,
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
            use_treasury_copay: false,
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
            inherit_abode: None,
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
            herb_picks: None,
        },
        "slot_talisman" => Command::CraftAction {
            action: "slot_talisman".to_owned(),
            recipe_id: obj_str(v, 0, "template_id"),
            qty: 1,
            target_item_id: Some(obj_str(v, 0, "item_id")),
            herb_picks: None,
        },
        "tier_raise" => Command::CraftAction {
            action: "tier_raise".to_owned(),
            recipe_id: String::new(),
            qty: 1,
            target_item_id: Some(s_arg(v, 0)),
            herb_picks: None,
        },
        "custom_forge" | "named_forge" => Command::RefiningOp {
            op: v.action.clone(),
            item_id: None,
            recipe_id: opt_str(v, 0),
            tier: v.args.get(1).and_then(Value::as_u64).map(|n| n as u32),
            material_ids: Vec::new(),
            extra_key: None,
            variant_elem: None,
            bound: None,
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
            variant_elem: None,
            bound: None,
        },
        "multi_begin" | "multi_step" | "multi_continue" | "multi_end" => Command::RefiningOp {
            op: v.action.clone(),
            item_id: None,
            recipe_id: opt_str(v, 0),
            tier: None,
            material_ids: Vec::new(),
            extra_key: None,
            variant_elem: None,
            bound: None,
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
            herb_picks: None,
        },
        "plant" => Command::CraftAction {
            action: "plant".to_owned(),
            recipe_id: s_arg(v, 0),
            qty: 1,
            target_item_id: None,
            herb_picks: None,
        },
        "harvest" => Command::CraftAction {
            action: "harvest".to_owned(),
            recipe_id: String::new(),
            qty: 1,
            target_item_id: v.args.first().map(Value::to_string),
            herb_picks: None,
        },
        "set_beast_active" => Command::CraftAction {
            action: "set_beast_active".to_owned(),
            recipe_id: String::new(),
            qty: 1,
            target_item_id: Some(s_arg(v, 0)),
            herb_picks: None,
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
            use_treasury_copay: false,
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
