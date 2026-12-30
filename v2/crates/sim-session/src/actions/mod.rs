//! Live Wave 3 command dispatcher covering every `Command` family with zero `wave3c_pending` stubs.

pub mod abode_beasts;
pub(crate) mod combat_settle;
pub mod combat_settle_life;
pub mod dao;
pub mod economy;
pub(crate) mod guards;
pub(crate) mod land_density;
pub mod observer;
pub mod refining;
pub mod sects;
pub mod story;
pub(crate) mod story_ack_l10n;
pub mod turn_cult;
pub mod world_misc;

#[cfg(test)]
#[path = "host_obs_story_sects_tests.rs"]
mod host_obs_story_sects_tests;
#[cfg(test)]
#[path = "host_obs_story_sects_tests_b.rs"]
mod host_obs_story_sects_tests_b;

use guards::guard_wave3_command;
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
    pub known_replay_ids: Vec<String>,
    /// Live actor-claim table released by tournament settlement (`IC-W15-M2-06`).
    pub claims: Option<&'a mut sim_world::ActorClaims>,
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

/// Dispatches all Wave 3 domain commands (zero `wave3c_pending` stubs) behind v1's centralized
/// `_guard` allow-list (`S11-P0-3`, `R2-03 N2`, `R2-06 P1-1`).
pub fn handle_wave3_command(command: Command, ctx: &mut ActionCtx<'_>) -> Reply {
    if let Some(blocked) = guard_wave3_command(&command, ctx) {
        return blocked;
    }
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
        cmd @ Command::BirthIntoEvolvedEra { .. } => observer::birth_into_evolved_era_cmd(cmd, ctx),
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
        Command::DaoAllocatePlan {
            node_ids,
            mastery_picks,
        } => dao::allocate_plan_with_masteries(&node_ids, mastery_picks.as_deref(), ctx),
        Command::DaoRespecSubtree {
            root_node_id,
            pay_with_pill,
        } => dao::respec_subtree(root_node_id, pay_with_pill, ctx),
        Command::DaoApplyMastery {
            cluster_id,
            mastery_id,
        } => dao::apply_mastery(cluster_id, &mastery_id, ctx),
        Command::DaoUnallocateMastery {
            cluster_id,
            pay_with_pill,
        } => dao::unallocate_mastery(cluster_id, pay_with_pill, ctx),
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
        Command::EquipItem {
            item_id,
            slot,
            replace_item_id,
        } => turn_cult::equip_item(&item_id, slot.as_deref(), replace_item_id.as_deref(), ctx),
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
            burn_life,
            confirm_bare,
        } => turn_cult::attempt_breakthrough_ex(
            pill_item_id.as_deref(),
            use_talisman,
            burn_life.unwrap_or(false),
            confirm_bare,
            ctx,
        ),
        Command::AttemptAscension => turn_cult::attempt_ascension(ctx),
        Command::MeditateHeartDemon => turn_cult::meditate_heart_demon(ctx),
        Command::ChooseTribulationReward { reward_id } => {
            turn_cult::choose_tribulation_reward(&reward_id, ctx)
        }
        Command::SetRetreatWakePrefs {
            wake_on_event,
            wake_on_season_cap,
            max_seasons,
            wake_quest_deadline,
            wake_heart_demon,
            wake_watched_auction,
            wake_upkeep_shortfall,
            wake_open_secret_realm,
            wake_ripe_herb,
        } => turn_cult::set_retreat_wake_prefs_ex(
            wake_on_event,
            wake_on_season_cap,
            max_seasons,
            [
                ("quest_deadline", wake_quest_deadline),
                ("heart_demon", wake_heart_demon),
                ("watched_auction", wake_watched_auction),
                ("upkeep_shortfall", wake_upkeep_shortfall),
                ("open_secret_realm", wake_open_secret_realm),
                ("ripe_herb", wake_ripe_herb),
            ],
            ctx,
        ),

        // --- Sects / Politics / Disciples ---
        Command::JoinSect { sect_id } => sects::join_sect_cmd(&sect_id, ctx),
        Command::LeaveSect { desert } => sects::leave_sect_cmd(desert, ctx),
        Command::SectPromote { target_id } => sects::promote_cmd(target_id.as_deref(), ctx),
        Command::AtoneSectExpulsion { sect_id } => sects::atone_cmd(&sect_id, ctx),
        Command::SectDiplomacy {
            target_sect_id,
            action,
            use_treasury_copay,
        } => sects::diplomacy_cmd(&target_sect_id, &action, use_treasury_copay, ctx),
        Command::ChallengeSectHead { sect_id } => {
            sects::challenge_head_cmd(sect_id.as_deref(), ctx)
        }
        Command::ClaimSectSuccession { sect_id } => {
            sects::claim_succession_cmd(sect_id.as_deref(), ctx)
        }
        Command::SectBuyItem { item_id, qty } => sects::buy_item_cmd(&item_id, qty, ctx),
        Command::SectLearnManual { manual_id } => sects::learn_manual_cmd(&manual_id, ctx),
        Command::SectLever {
            lever_id,
            value,
            use_treasury_copay,
        } => sects::lever_cmd(&lever_id, value, use_treasury_copay, ctx),
        Command::AdoptDisciple { person_id } => sects::adopt_disciple_cmd(&person_id, ctx),
        Command::AdoptDiscipleAsChild { person_id } => {
            sects::adopt_disciple_as_child_cmd(&person_id, ctx)
        }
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
        Command::PawnJunkBulk {
            market_id,
            item_ids,
        } => economy::pawn_junk_bulk(&market_id, item_ids.as_deref(), ctx),
        Command::BarterCommit {
            partner_id,
            give_item_ids,
            take_item_ids,
            player_boot_lt,
            npc_boot_lt,
        } => economy::barter_commit_cmd(
            &partner_id,
            &give_item_ids,
            &take_item_ids,
            player_boot_lt,
            npc_boot_lt,
            ctx,
        ),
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
        Command::CollectClaimBox {
            auction_id,
            item_ids,
        } => economy::collect_claim_box_cmd(auction_id.as_deref(), item_ids.as_deref(), ctx),
        Command::CraftAction {
            action,
            recipe_id,
            qty,
            target_item_id,
            herb_picks,
        } => economy::craft_action_cmd(
            &action,
            &recipe_id,
            qty,
            target_item_id.as_deref(),
            herb_picks.as_deref(),
            ctx,
        ),

        // --- Story / Events / Quests / Interactions / Succession ---
        Command::ResolveEventChoice {
            event_id,
            choice_id,
            use_check_talisman,
            prep_preset,
        } => story::resolve_event_choice_cmd_ex(
            &event_id,
            &choice_id,
            use_check_talisman,
            prep_preset.as_deref(),
            ctx,
        ),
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
        Command::SucceedLife {
            heir_id,
            inherit_abode,
            reattune_abode,
            priority_item_ids,
            extra_perks,
            rebirth_name,
            rebirth_gender,
            rebirth_birth_mode,
            rebirth_origin_id,
            rebirth_custom_talents,
            rebirth_custom_purities,
            rebirth_custom_variants,
        } => story::succeed_life_cmd_full(
            &story::SucceedLifeOpts {
                heir_id: heir_id.as_deref(),
                inherit_abode,
                reattune_abode,
                priority_item_ids: priority_item_ids.as_deref(),
                extra_perks,
                rebirth_name: rebirth_name.as_deref(),
                rebirth_gender: rebirth_gender.as_deref(),
                rebirth_birth_mode: rebirth_birth_mode.as_deref(),
                rebirth_origin_id: rebirth_origin_id.as_deref(),
                rebirth_custom_talents: rebirth_custom_talents.as_deref(),
                rebirth_custom_purities: rebirth_custom_purities.as_deref(),
                rebirth_custom_variants: rebirth_custom_variants.as_deref(),
            },
            ctx,
        ),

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
        | Command::SaveDivineCheckpoint { .. }
        | Command::RollbackDivineCheckpointSlot { .. }
        | Command::DeleteDivineCheckpointSlot { .. }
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
            variant_elem,
            bound,
        } => refining::handle_refining_op(
            &refining::RefiningArgs {
                op: &op,
                item_id: item_id.as_deref(),
                recipe_id: recipe_id.as_deref(),
                tier,
                material_ids: &material_ids,
                extra_key: extra_key.as_deref(),
                variant_elem: variant_elem.as_deref(),
                bound,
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
        Command::RenameBeast { beast_id, nickname } => {
            abode_beasts::rename_beast_cmd(&beast_id, &nickname, ctx)
        }
        Command::AuctionExtraOp {
            op,
            auction_id,
            lot_id,
            bid_lt,
            watch,
        } => world_misc::handle_auction_extra_op(
            &op,
            &auction_id,
            lot_id.as_deref(),
            bid_lt,
            watch,
            ctx,
        ),
        Command::ChallengeForRank { target_id } => {
            world_misc::handle_challenge_for_rank(&target_id, ctx)
        }
        Command::WorldMiscOp {
            op,
            target_id,
            aux_id,
            flag,
            use_treasury_copay,
        } => world_misc::handle_world_misc_op(
            &op,
            target_id.as_deref(),
            aux_id.as_deref(),
            flag,
            use_treasury_copay,
            ctx,
        ),
    }
}

/// Returns `true` when a pending modal value is genuinely active (ignores `null`, `{}`, `[]`, `""`).
#[must_use]
pub(crate) fn has_pending_value(val: &serde_json::Value) -> bool {
    if sim_story::events::pulse::is_empty_pending_event(val) {
        return false;
    }
    match val {
        serde_json::Value::Array(arr) => !arr.is_empty(),
        serde_json::Value::String(s) => !s.trim().is_empty(),
        _ => true,
    }
}

/// Read-only check of whether `pid` has at least `cost` season time left (returns next total).
pub(crate) fn check_season_budget(
    ctx: &ActionCtx<'_>,
    pid: PersonId,
    cost: f64,
) -> Result<f64, Box<Reply>> {
    let Some(person) = ctx.db.people.get(pid) else {
        return Err(Box::new(err("no_player", "character missing")));
    };
    let cur = person
        .season_time_used
        .unwrap_or(ctx.session.season_time_used);
    if cur + cost > 1.0 + 1e-9 {
        return Err(Box::new(err(
            "season_spent",
            "Not enough season time remaining for this action.",
        )));
    }
    Ok((cur + cost).min(1.0))
}

/// Commits an already-checked season budget total to both `person.season_time_used` and
/// `ctx.session.season_time_used` (`RC5A-P1-03`).
pub(crate) fn commit_season_budget(ctx: &mut ActionCtx<'_>, pid: PersonId, next: f64) {
    let clamped = next.clamp(0.0, 1.0);
    if let Some(person) = ctx.db.people.get_mut(pid) {
        person.season_time_used = Some(clamped);
    }
    ctx.session.season_time_used = clamped;
}

/// Resolves the strictly embodied player ID without falling back to any NPC (`RC5A-P0-10`).
#[must_use]
pub(crate) fn strict_player_id(ctx: &ActionCtx<'_>) -> Option<PersonId> {
    if ctx.session.player_id.is_empty() {
        return None;
    }
    let pid = parse_person_id(&ctx.session.player_id)?;
    let p = ctx.db.people.get(pid)?;
    (p.is_player || ctx.db.ledger.player_id() == Some(pid)).then_some(pid)
}

/// Returns `true` when `count` fresh IDs can still be allocated in `table` (`RC15-5A-63`), so
/// handlers can refuse BEFORE committing any debit.
#[must_use]
pub(crate) fn can_alloc_table_ids(db: &WorldDb, table: &str, count: u32) -> bool {
    let table_floor = match table {
        "people" => db.people.next_id(),
        "items" => db.items.next_id(),
        "sects" => db.sects.next_id(),
        "places" => db.places.next_id(),
        "events" => db.events.next_id(),
        "auctions" => db.auctions.next_id(),
        _ => 1,
    };
    let floor = db.next_ids.get(table).copied().unwrap_or(1);
    let first = u64::from(table_floor.max(floor).max(1));
    first + u64::from(count.max(1)) - 1 <= u64::from(sim_core::MAX_TABLE_ID)
}

/// Parses a Godot JSON coordinate accepting both integer and finite float tokens (`RC14-5A-24`).
#[must_use]
pub(crate) fn value_to_tile_i32(v: &serde_json::Value) -> Option<i32> {
    v.as_i64().and_then(|n| i32::try_from(n).ok()).or_else(|| {
        v.as_f64()
            .filter(|f| f.is_finite())
            .map(|f| f.round() as i32)
    })
}

/// Returns the canonical template slug of an [`sim_data::ItemRecord`] with defensive v1 fallback.
#[must_use]
pub(crate) fn item_template_id(it: &sim_data::ItemRecord) -> &str {
    it.template_id
        .as_deref()
        .filter(|s| !s.is_empty())
        .or_else(|| it.template.as_ref().and_then(serde_json::Value::as_str))
        .unwrap_or("")
}

/// Shared craft-material eligibility predicate excluding `linh_thach_khoang` & unavailable stacks (`RC14-5A-52`).
#[must_use]
pub(crate) fn is_usable_craft_material(it: &sim_data::ItemRecord) -> bool {
    if it.reserved.unwrap_or(false)
        || it.consigned.unwrap_or(false)
        || it.lost == Some(true)
        || it
            .extras
            .get("destroyed_year")
            .is_some_and(|v| !v.is_null())
        || it.qty.unwrap_or(1.0) <= 0.0
    {
        return false;
    }
    let tpl = item_template_id(it);
    tpl != "linh_thach_khoang" && it.base.as_deref() != Some("linh_thach_khoang")
}

/// Raw stack `person` may freely consume as a build material (`RC15-5A-04`): usable, unbound, not
/// unique, not worn, not the natal treasure, and not standing in a field plot.
#[must_use]
pub(crate) fn is_spendable_raw_material(
    person: &sim_data::PersonRecord,
    it: &sim_data::ItemRecord,
) -> bool {
    let worn = match person.equipped.as_ref() {
        Some(serde_json::Value::Array(a)) => a.iter().any(|v| v.as_str() == Some(it.id.as_str())),
        Some(serde_json::Value::Object(m)) => {
            m.values().any(|v| v.as_str() == Some(it.id.as_str()))
        }
        _ => false,
    };
    let planted = it
        .plot
        .as_ref()
        .and_then(serde_json::Value::as_f64)
        .is_some_and(|p| p >= 0.0);
    is_usable_craft_material(it)
        && it.bound != Some(true)
        && it.unique != Some(true)
        && !worn
        && !planted
        && person.natal_item_id.as_deref() != Some(it.id.as_str())
}

/// Shared talisman / Phù Bảo pattern validator used by both `learn_manual` and `op_learn_scroll` (`RC14-5A-57`).
#[must_use]
pub(crate) fn is_known_talisman_or_phu_bao_pattern(gd: &GameData, pat_id: &str) -> bool {
    pat_id == "phu_bao"
        || pat_id.starts_with("phu_bao_t")
        || pat_id.starts_with("pb_t")
        || gd.crafting_talismans.talismans.get_by_key(pat_id).is_some()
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
            cue_id: "button_click".to_owned(),
        }],
        craft_outcome: None,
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

/// Spec for [`push_story_event_with_meta`].
pub(crate) struct StoryEventMeta<'a> {
    pub event_type: &'a str,
    pub kind: Option<&'a str>,
    pub text: String,
    pub text_params: Option<OrdMap<String, serde_json::Value>>,
    pub data: Option<serde_json::Value>,
    pub news: bool,
    pub people: Vec<serde_json::Value>,
    pub places: Vec<serde_json::Value>,
}

/// Inserts a timestamped chronicle [`sim_data::EventRecord`] into `ctx.db`.
pub(crate) fn push_story_event(
    ctx: &mut ActionCtx<'_>,
    event_type: &str,
    kind: Option<&str>,
    text: String,
    news: bool,
    people: Vec<serde_json::Value>,
    places: Vec<serde_json::Value>,
) {
    push_story_event_with_meta(
        ctx,
        StoryEventMeta {
            event_type,
            kind,
            text,
            text_params: None,
            data: None,
            news,
            people,
            places,
        },
    );
}

/// Inserts a timestamped chronicle [`sim_data::EventRecord`] with optional `text_params` & `data`.
pub(crate) fn push_story_event_with_meta(ctx: &mut ActionCtx<'_>, spec: StoryEventMeta<'_>) {
    if let Some(eid) = sim_core::EventId::from_u32(ctx.db.alloc_id("events")) {
        ctx.db.upsert_event(
            eid,
            sim_data::EventRecord {
                id: eid.to_string(),
                year: i64::from(ctx.year),
                season: i64::from(ctx.season),
                event_type: Some(spec.event_type.to_owned()),
                kind: spec.kind.map(str::to_owned),
                text: spec.text,
                text_params: spec.text_params,
                data: spec.data,
                news: spec.news.then_some(true),
                people: spec.people,
                places: spec.places,
                ..sim_data::EventRecord::default()
            },
        );
    }
}

pub(crate) use story_ack_l10n::build_localized_story_outcome;
