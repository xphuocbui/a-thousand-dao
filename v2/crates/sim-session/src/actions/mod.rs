//! Live Wave 3 command dispatcher covering every `Command` family with zero `wave3c_pending` stubs.

pub mod abode_beasts;
pub mod dao;
pub mod economy;
pub mod observer;
pub mod refining;
pub mod sects;
pub mod story;
pub mod turn_cult;
pub mod world_misc;

use sim_api::{AudioCue, Command, Reply, U64Str, WireError};
use sim_core::{GodotPcg32, OrdMap, PersonId, PlaceId, SectId};
use sim_data::GameData;
use sim_rules::dao::mastery::MasteryIndex;
use sim_rules::dao::tree::DaoDoGraph;
use sim_rules::dao::way::DaoWayCatalog;
use sim_state::{Holder, SessionState, WorldDb, parse_prefixed_id};

/// Mutable context bundle shared across all Wave 3 action submodules.
pub struct ActionCtx<'a> {
    pub year: i32,
    pub season: u32,
    pub seed: u64,
    pub locale: &'a str,
    pub rng: &'a mut GodotPcg32,
    pub session: &'a mut SessionState,
    pub db: &'a mut WorldDb,
    pub game_data: Option<&'a GameData>,
    pub template_lib: Option<&'a sim_story::events::stories::TemplateLibrary>,
    pub dao_graph: Option<&'a DaoDoGraph>,
    pub mastery_idx: Option<&'a MasteryIndex>,
    pub way_catalog: Option<&'a DaoWayCatalog>,
    pub observer_mode: &'a mut bool,
    pub storyteller_preset: &'a mut String,
    pub storyteller_overrides: &'a mut std::collections::BTreeMap<String, String>,
    pub watched_targets: &'a mut OrdMap<String, String>,
    pub pinned_replays: &'a mut Vec<String>,
    pub active_diagram_preset: &'a mut String,
}

impl ActionCtx<'_> {
    /// Absolute season counter (`year * 4 + season`).
    #[must_use]
    pub const fn abs_season(&self) -> i64 {
        (self.year as i64) * 4 + (self.season as i64)
    }

    /// Returns the ledger [`Holder`] for `pid`.
    #[must_use]
    pub fn holder_of(&self, pid: PersonId) -> Holder {
        if self.db.ledger.player_id() == Some(pid) {
            Holder::Player
        } else {
            Holder::Npc(pid)
        }
    }
}

/// Dispatches all Wave 3 domain commands (zero `wave3c_pending` stubs).
pub fn handle_wave3_command(command: Command, ctx: &mut ActionCtx<'_>) -> Reply {
    match command {
        // --- Observer & Formation Board ---
        Command::SetObserverMode { enabled, detach } => {
            observer::set_observer_mode(enabled, detach, ctx)
        }
        Command::ObserverWatch {
            watch_kind,
            target_id,
            watched,
        } => observer::observer_watch(&watch_kind, &target_id, watched, ctx),
        Command::ObserverPinReplay { replay_id, pinned } => {
            observer::observer_pin_replay(&replay_id, pinned, ctx)
        }
        Command::SetStorytellerRules { preset, overrides } => {
            observer::set_storyteller_rules(&preset, overrides, ctx)
        }
        Command::SetDiagram {
            preset_slot,
            diagram_id,
        } => observer::set_diagram(&preset_slot, &diagram_id, ctx),
        Command::SetDiagramLay {
            preset_slot,
            lay_mode,
        } => observer::set_diagram_lay(&preset_slot, &lay_mode, ctx),
        Command::PlaceDiagramArt {
            preset_slot,
            slot_index,
            art_id,
            condition,
        } => observer::place_diagram_art(
            &preset_slot,
            slot_index,
            art_id.as_deref(),
            condition.as_deref(),
            ctx,
        ),
        Command::RaiseDiagram { diagram_id } => observer::raise_diagram(&diagram_id, ctx),
        Command::SetArtGuard { art_id, guard_mode } => {
            observer::set_art_guard(&art_id, &guard_mode, ctx)
        }
        Command::SetFightPrep {
            preset_slot,
            offense_talisman,
            defense_talisman,
        } => observer::set_fight_prep(
            &preset_slot,
            offense_talisman.as_deref(),
            defense_talisman.as_deref(),
            ctx,
        ),

        // --- Dao Do / Masteries / Side-Trees / 301-Way ---
        Command::DaoChooseStart { start_id } => dao::choose_start(start_id, ctx),
        Command::DaoAllocatePlan { node_ids } => dao::allocate_plan(&node_ids, ctx),
        Command::DaoRespecSubtree {
            root_node_id,
            pay_with_pill,
        } => dao::respec_subtree(root_node_id, pay_with_pill, ctx),
        Command::DaoApplyMastery {
            cluster_id,
            mastery_id,
        } => dao::apply_mastery(cluster_id, &mastery_id, ctx),
        Command::DaoUnallocateMastery { cluster_id } => dao::unallocate_mastery(cluster_id, ctx),
        Command::SideTreeApply { tree_id, node_id } => {
            dao::side_tree_apply(&tree_id, &node_id, ctx)
        }
        Command::SideTreeUnallocate {
            tree_id,
            node_id,
            pay_with_pill,
        } => dao::side_tree_unallocate(&tree_id, &node_id, pay_with_pill, ctx),
        Command::WayGlimpse { slot_index } => dao::way_glimpse(slot_index, ctx),
        Command::WayApply { way_id, node_id } => dao::way_apply(&way_id, node_id, ctx),
        Command::WayUnallocate {
            way_id,
            node_id,
            pay_with_pill,
        } => dao::way_unallocate(&way_id, node_id, pay_with_pill, ctx),

        // --- Character / Loadout / Cultivation / Breakthrough ---
        Command::EquipItem { item_id, slot } => {
            turn_cult::equip_item(&item_id, slot.as_deref(), ctx)
        }
        Command::UnequipItem { slot } => turn_cult::unequip_item(&slot, ctx),
        Command::UseItem { item_id, target_id } => {
            turn_cult::use_item(&item_id, target_id.as_deref(), ctx)
        }
        Command::DiscardBoundArtifact { item_id } => {
            turn_cult::discard_bound_artifact(&item_id, ctx)
        }
        Command::LearnManual { item_id } => turn_cult::learn_manual(&item_id, ctx),
        Command::SetCongPhapSlot { slot, tech_id } => {
            turn_cult::set_cong_phap_slot(&slot, tech_id.as_deref(), ctx)
        }
        Command::AttemptBreakthrough {
            pill_item_id,
            use_talisman,
        } => turn_cult::attempt_breakthrough(pill_item_id.as_deref(), use_talisman, ctx),
        Command::MeditateHeartDemon => turn_cult::meditate_heart_demon(ctx),
        Command::ChooseTribulationReward { reward_id } => {
            turn_cult::choose_tribulation_reward(&reward_id, ctx)
        }
        Command::SetRetreatWakePrefs {
            wake_on_event,
            wake_on_season_cap,
            max_seasons,
        } => turn_cult::set_retreat_wake_prefs(wake_on_event, wake_on_season_cap, max_seasons, ctx),

        // --- Sects / Politics / Disciples ---
        Command::JoinSect { sect_id } => sects::join_sect_cmd(&sect_id, ctx),
        Command::LeaveSect => sects::leave_sect_cmd(ctx),
        Command::SectPromote { target_id } => sects::promote_cmd(target_id.as_deref(), ctx),
        Command::AtoneSectExpulsion { sect_id } => sects::atone_cmd(&sect_id, ctx),
        Command::SectDiplomacy {
            target_sect_id,
            action,
        } => sects::diplomacy_cmd(&target_sect_id, &action, ctx),
        Command::ChallengeSectHead { sect_id } => {
            sects::challenge_head_cmd(sect_id.as_deref(), ctx)
        }
        Command::ClaimSectSuccession { sect_id } => {
            sects::claim_succession_cmd(sect_id.as_deref(), ctx)
        }
        Command::SectBuyItem { item_id, qty } => sects::buy_item_cmd(&item_id, qty, ctx),
        Command::SectLearnManual { manual_id } => sects::learn_manual_cmd(&manual_id, ctx),
        Command::SectLever { lever_id, value } => sects::lever_cmd(&lever_id, value, ctx),
        Command::AdoptDisciple { person_id } => sects::adopt_disciple_cmd(&person_id, ctx),
        Command::DispatchDiscipleErrand {
            disciple_id,
            errand_kind,
        } => sects::dispatch_errand_cmd(&disciple_id, &errand_kind, ctx),

        // --- Economy / Market / Auctions / Craft / Abode / Beasts ---
        Command::MarketTrade {
            market_id,
            good_id,
            side,
            qty,
        } => economy::market_trade(&market_id, &good_id, &side, qty, ctx),
        Command::MarketBuyShowcase { market_id, item_id } => {
            economy::market_buy_showcase(&market_id, &item_id, ctx)
        }
        Command::PawnItem { market_id, item_id } => economy::pawn_item(&market_id, &item_id, ctx),
        Command::BarterCommit {
            partner_id,
            give_item_ids,
            take_item_ids,
        } => economy::barter_commit_cmd(&partner_id, &give_item_ids, &take_item_ids, ctx),
        Command::AuctionEnter { auction_id } => economy::auction_enter_cmd(&auction_id, ctx),
        Command::AuctionBid {
            auction_id,
            lot_id,
            bid_lt,
        } => economy::auction_bid_cmd(&auction_id, &lot_id, bid_lt, ctx),
        Command::AuctionPass { auction_id, lot_id } => {
            economy::auction_pass_cmd(&auction_id, &lot_id, ctx)
        }
        Command::AuctionLeave { auction_id } => economy::auction_leave_cmd(&auction_id, ctx),
        Command::AuctionConsign {
            auction_id,
            item_id,
            reserve_lt,
        } => economy::auction_consign_cmd(&auction_id, &item_id, reserve_lt, ctx),
        Command::AuctionCancelConsign { auction_id, lot_id } => {
            economy::auction_cancel_consign_cmd(&auction_id, &lot_id, ctx)
        }
        Command::CollectClaimBox { auction_id } => {
            economy::collect_claim_box_cmd(auction_id.as_deref(), ctx)
        }
        Command::CraftAction {
            action,
            recipe_id,
            qty,
            target_item_id,
        } => economy::craft_action_cmd(&action, &recipe_id, qty, target_item_id.as_deref(), ctx),

        // --- Story / Events / Quests / Interactions / Succession ---
        Command::ResolveEventChoice {
            event_id,
            choice_id,
        } => story::resolve_event_choice_cmd(&event_id, &choice_id, ctx),
        Command::ChooseMercy { fight_id, action } => {
            story::choose_mercy_cmd(&fight_id, &action, ctx)
        }
        Command::CommitPerk { perk_id } => story::commit_perk_cmd(&perk_id, ctx),
        Command::QuestAction { quest_id, action } => {
            story::quest_action_cmd(&quest_id, &action, ctx)
        }
        Command::InteractNpc {
            target_id,
            verb,
            note,
        } => story::interact_npc_cmd(&target_id, &verb, note.as_deref(), ctx),
        Command::CoResideDaoLu { target_id, enable } => {
            story::co_reside_dao_lu_cmd(&target_id, enable, ctx)
        }
        Command::CallSwornSiblingHelp { target_id, reason } => {
            story::call_sworn_sibling_help_cmd(&target_id, &reason, ctx)
        }
        Command::GreatProjectAction {
            project_id,
            action,
            amount_lt,
        } => story::great_project_action_cmd(&project_id, &action, amount_lt, ctx),
        Command::SucceedLife { heir_id } => story::succeed_life_cmd(heir_id.as_deref(), ctx),

        // Host-intercepted commands (unreachable through `handle_wave3_command`).
        Command::Ping { .. }
        | Command::PassSeason { .. }
        | Command::RunTurnVerb { .. }
        | Command::SetFrontendBlock { .. }
        | Command::UpdateFrontend { .. }
        | Command::SaveSnapshot
        | Command::ImportGodotJson { .. }
        | Command::LoadGameDataFiles { .. }
        | Command::LoadTtd2 { .. }
        | Command::UpdateSettings { .. }
        | Command::RunPracticeFight { .. }
        | Command::NewGame { .. }
        | Command::SaveToSlot { .. }
        | Command::LoadFromSlot { .. }
        | Command::DeleteSaveSlot { .. }
        | Command::EndPlaythrough { .. }
        | Command::PossessNpc { .. }
        | Command::EnableSandboxMode
        | Command::FinalizeSandboxDeath
        | Command::GodModeOp { .. }
        | Command::RunStorySeed { .. }
        | Command::RollbackDivineCheckpoint
        | Command::ReplaySpectatorFight { .. } => {
            err("host_command", "command handled at host level")
        }

        // Wave 4 domain op families (100% live, zero pending stubs).
        Command::RefiningOp {
            op,
            item_id,
            recipe_id,
            tier,
            material_ids,
            extra_key,
        } => refining::handle_refining_op(
            &refining::RefiningArgs {
                op: &op,
                item_id: item_id.as_deref(),
                recipe_id: recipe_id.as_deref(),
                tier,
                material_ids: &material_ids,
                extra_key: extra_key.as_deref(),
            },
            ctx,
        ),
        Command::TalismanOp {
            op,
            pattern_id,
            item_id,
            slot_index,
            flag,
        } => refining::handle_talisman_op(
            &op,
            pattern_id.as_deref(),
            item_id.as_deref(),
            slot_index,
            flag,
            ctx,
        ),
        Command::AbodeOp {
            op,
            place_id,
            work_id,
            herb_id,
            plot_index,
            seasons,
        } => abode_beasts::handle_abode_op(
            &op,
            place_id.as_deref(),
            work_id.as_deref(),
            herb_id.as_deref(),
            plot_index,
            seasons,
            ctx,
        ),
        Command::BeastColonyOp {
            op,
            entity_id,
            target_id,
            value_i32,
            value_bool,
            material_ids,
        } => abode_beasts::handle_beast_colony_op(
            &op,
            &entity_id,
            target_id.as_deref(),
            value_i32,
            value_bool,
            &material_ids,
            ctx,
        ),
        Command::AuctionExtraOp {
            op,
            auction_id,
            lot_id,
            bid_lt,
        } => world_misc::handle_auction_extra_op(&op, &auction_id, lot_id.as_deref(), bid_lt, ctx),
        Command::WorldMiscOp {
            op,
            target_id,
            aux_id,
            flag,
        } => world_misc::handle_world_misc_op(
            &op,
            target_id.as_deref(),
            aux_id.as_deref(),
            flag,
            ctx,
        ),
    }
}

/// Parses a prefixed `"i123"` item ID cleanly.
pub(crate) fn parse_item_id(raw: &str) -> Option<sim_core::ItemId> {
    parse_prefixed_id("i", raw.trim())
}

/// Parses a `"s12"` sect ID cleanly.
pub(crate) fn parse_sect_id(raw: &str) -> Option<SectId> {
    raw.trim().parse::<SectId>().ok()
}

/// Parses a prefixed `"l12"` place ID cleanly.
pub(crate) fn parse_place_id(raw: &str) -> Option<PlaceId> {
    parse_prefixed_id("l", raw.trim())
}

/// Parses a `"p12"` person ID cleanly.
pub(crate) fn parse_person_id(raw: &str) -> Option<PersonId> {
    raw.trim().parse::<PersonId>().ok()
}

/// Builds a successful `Reply::ActionAck` (host fills final `state_hash`).
pub(crate) fn ack(action: &str, message: String) -> Reply {
    Reply::ActionAck {
        action: action.to_owned(),
        message,
        state_hash: U64Str::from_u64(0),
        audio_cues: vec![AudioCue::UiClick {
            cue_id: "ui_confirm".to_owned(),
        }],
    }
}

/// Builds a structured `Reply::Error`.
pub(crate) fn err(code: &str, message: impl Into<String>) -> Reply {
    Reply::Error {
        error: WireError {
            code: code.to_owned(),
            message: message.into(),
        },
    }
}
