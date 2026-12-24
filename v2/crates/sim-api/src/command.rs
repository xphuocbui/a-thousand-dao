//! Strictly typed simulation commands (struct/unit variants only, zero `Value`).

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::U64Str;
use crate::frontend_block::FrontendBlock;
use crate::settings::SettingsPatch;

/// Turn verbs supported by [`Command::RunTurnVerb`].
#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum TurnVerb {
    /// Standard seasonal cultivation.
    Cultivate,
    /// Closed-door retreat cultivation.
    ClosedDoor,
    /// Explore the current place or province.
    Explore,
    /// Undertake a sect or local mission.
    Mission,
    /// Travel to `target_id`.
    Travel,
    /// Draw talismans.
    DrawTalisman,
    /// Retreat continuously until ripe or woken.
    RetreatUntilRipe,
}

/// Player, observer, or lifecycle command accepted by `SimHost::post`.
#[derive(Debug, Clone, PartialEq, Serialize, Deserialize, TS)]
#[serde(tag = "kind", rename_all = "snake_case")]
#[ts(export)]
pub enum Command {
    /// Connectivity and version smoke command.
    Ping {
        /// Caller correlation token echoed back in the reply.
        nonce: Option<String>,
    },
    /// Advances the simulation by one season.
    PassSeason {
        /// Whether to execute in observer-only mode (`_pass_world_only_season`).
        observer_only: bool,
    },
    /// Updates the persisted ADR-0007 frontend preference block.
    SetFrontendBlock {
        /// Validated UI preference state stored alongside saves.
        frontend: FrontendBlock,
    },
    /// Requests a serialized `TTD2` save snapshot as base64 bytes.
    SaveSnapshot,
    /// Imports a full-precision Godot v3 JSON save payload into the live `SimHost`.
    ImportGodotJson {
        /// Complete UTF-8 JSON text of the exported Godot v3 save.
        json: String,
    },
    /// Loads static `assets/data/*.json` files into `SimHost` via `MemoryAssetSource`.
    LoadGameDataFiles {
        /// Map from logical path (e.g. `"dao_do_map.json"`) to UTF-8 JSON text.
        files: BTreeMap<String, String>,
    },
    /// Updates the persisted ADR-0007 frontend preference block without altering `sim_hash`.
    UpdateFrontend {
        /// Validated UI preference state stored alongside saves.
        frontend: FrontendBlock,
    },
    /// Decodes and loads a base64-encoded `TTD2` archive back into the live `SimHost`.
    LoadTtd2 {
        /// Standard base64 representation of a `TTD2` archive.
        base64_bytes: String,
    },
    /// Updates player audio, locale, tooltip, and accessibility settings without altering `sim_hash`.
    UpdateSettings {
        /// Partial settings patch; `null` fields preserve current values.
        settings: SettingsPatch,
    },

    // --- Turn / Season / Observer ---
    /// Runs a player turn verb for `count` seasons.
    RunTurnVerb {
        /// Selected seasonal verb.
        verb: TurnVerb,
        /// Number of repeats requested (`>= 1`).
        count: u32,
        /// Optional target entity ID (e.g. destination place for `Travel`).
        target_id: Option<String>,
    },
    /// Switches between mortal play and observer mode (or detaches player).
    SetObserverMode {
        /// Enable observer mode.
        enabled: bool,
        /// Permanently detach from active player character.
        detach: bool,
    },
    /// Adds or removes an observer watch target.
    ObserverWatch {
        /// Entity category (`"person"`, `"sect"`, `"place"`).
        watch_kind: String,
        /// Canonical target entity ID.
        target_id: String,
        /// Desired watched state.
        watched: bool,
    },
    /// Pins or unpins a spectator replay in observer history.
    ObserverPinReplay {
        /// Replay identifier.
        replay_id: String,
        /// Desired pinned state.
        pinned: bool,
    },
    /// Updates storyteller preset and string key-value overrides.
    SetStorytellerRules {
        /// Preset key (`"classic"`, `"story"`, `"turbulent"`, etc.).
        preset: String,
        /// Individual override entries encoded as strings.
        overrides: BTreeMap<String, String>,
    },

    // --- Character / Inventory / Cultivation ---
    /// Equips an item into an explicit or default slot.
    EquipItem {
        /// Item instance ID (`"i123"`).
        item_id: String,
        /// Optional explicit target slot ID.
        slot: Option<String>,
    },
    /// Unequips whatever item currently occupies `slot`.
    UnequipItem {
        /// Equipment slot identifier.
        slot: String,
    },
    /// Consumes or uses an inventory item.
    UseItem {
        /// Item instance ID.
        item_id: String,
        /// Optional target entity ID.
        target_id: Option<String>,
    },
    /// Permanently discards a bound artifact.
    DiscardBoundArtifact {
        /// Bound item instance ID.
        item_id: String,
    },
    /// Learns a technique/diagram/pattern manual from inventory.
    LearnManual {
        /// Manual item instance ID.
        item_id: String,
    },
    /// Assigns or clears a Cong Phap technique slot.
    SetCongPhapSlot {
        /// Slot key (`"main"`, `"second"`, `"aux:0"`, ...).
        slot: String,
        /// Technique ID to slot, or `null` to clear.
        tech_id: Option<String>,
    },
    /// Attempts a realm or stage breakthrough.
    AttemptBreakthrough {
        /// Optional breakthrough pill item ID.
        pill_item_id: Option<String>,
        /// Whether to expend a breakthrough talisman.
        use_talisman: bool,
    },
    /// Meditates to reduce heart demon (`tam_ma`).
    MeditateHeartDemon,
    /// Selects a reward following a heavenly tribulation.
    ChooseTribulationReward {
        /// Reward choice identifier.
        reward_id: String,
    },
    /// Updates closed-door retreat auto-wake preferences.
    SetRetreatWakePrefs {
        /// Wake when a blocking event triggers.
        wake_on_event: bool,
        /// Wake when reaching the seasonal cap.
        wake_on_season_cap: bool,
        /// Maximum retreat seasons.
        max_seasons: u32,
    },

    // --- Dao Do / Masteries / Side-Trees / 301-Way ---
    /// Picks a starting Dao Source node on the Dao Do v5 map.
    DaoChooseStart {
        /// Raw Dao Do node ID.
        start_id: u32,
    },
    /// Allocates an ordered plan of Dao Do node IDs.
    DaoAllocatePlan {
        /// Raw Dao Do node IDs in purchase order.
        node_ids: Vec<u32>,
    },
    /// Respecs a subtree rooted at `root_node_id`.
    DaoRespecSubtree {
        /// Raw root node ID to prune.
        root_node_id: u32,
        /// Pay with `tay_mach_dan` pill instead of Linh Thach.
        pay_with_pill: bool,
    },
    /// Selects a Cluster Mastery option on `cluster_id`.
    DaoApplyMastery {
        /// Cluster ID.
        cluster_id: u32,
        /// Mastery option ID.
        mastery_id: String,
    },
    /// Clears the active Cluster Mastery on `cluster_id`.
    DaoUnallocateMastery {
        /// Cluster ID.
        cluster_id: u32,
    },
    /// Invests one rank into a Side-Tree node.
    SideTreeApply {
        /// Side-tree key (`"tech:..."` or `"item:..."`).
        tree_id: String,
        /// Local node ID within the side-tree template.
        node_id: String,
    },
    /// Refunds one rank from a Side-Tree node.
    SideTreeUnallocate {
        /// Side-tree key.
        tree_id: String,
        /// Local node ID within the side-tree template.
        node_id: String,
        /// Pay with `tay_mach_dan` pill instead of Linh Thach.
        pay_with_pill: bool,
    },
    /// Glimpses a new 301-Way offer slot.
    WayGlimpse {
        /// Offer slot index (`0..=2`).
        slot_index: u32,
    },
    /// Allocates a node inside an unlocked Dao Way.
    WayApply {
        /// Canonical Dao Way ID.
        way_id: String,
        /// Local node ID inside the Way graph.
        node_id: u32,
    },
    /// Refunds a node inside an unlocked Dao Way.
    WayUnallocate {
        /// Canonical Dao Way ID.
        way_id: String,
        /// Local node ID inside the Way graph.
        node_id: u32,
        /// Pay with `tay_mach_dan` pill instead of Linh Thach.
        pay_with_pill: bool,
    },

    // --- Fight Playback / Formation Board ---
    /// Sets the active formation diagram for a preset slot.
    SetDiagram {
        /// Preset slot (`"foreseen"`, `"ambush"`, `"default"`).
        preset_slot: String,
        /// Diagram ID from `crafting_diagrams.json`.
        diagram_id: String,
    },
    /// Configures lay mode / condition strategy on a diagram preset.
    SetDiagramLay {
        /// Preset slot key.
        preset_slot: String,
        /// Lay mode token (`"auto"`, `"always"`, `"save"`).
        lay_mode: String,
    },
    /// Places or clears an art in a diagram slot with an optional condition tag.
    PlaceDiagramArt {
        /// Preset slot key.
        preset_slot: String,
        /// Zero-based slot index.
        slot_index: u32,
        /// Combat art ID, or `null` to clear.
        art_id: Option<String>,
        /// Optional slot trigger condition token.
        condition: Option<String>,
    },
    /// Upgrades a known formation diagram by one grade.
    RaiseDiagram {
        /// Diagram ID.
        diagram_id: String,
    },
    /// Configures guard usage rule for a combat art.
    SetArtGuard {
        /// Combat art ID.
        art_id: String,
        /// Guard mode token.
        guard_mode: String,
    },
    /// Configures pre-fight talisman prep slots.
    SetFightPrep {
        /// Preset slot key.
        preset_slot: String,
        /// Offensive prep talisman template ID.
        offense_talisman: Option<String>,
        /// Defensive prep talisman template ID.
        defense_talisman: Option<String>,
    },
    /// Runs a live deterministic `sim-combat` practice duel and stores its playback.
    RunPracticeFight {
        /// Optional opponent person ID (defaults to nearest ranked living NPC).
        opponent_id: Option<String>,
        /// Deterministic fight seed encoded as decimal `U64Str`.
        seed: U64Str,
    },

    // --- Sects / Provinces / Rankings ---
    /// Joins the specified sect.
    JoinSect {
        /// Target sect ID.
        sect_id: String,
    },
    /// Leaves the player's current sect.
    LeaveSect,
    /// Requests promotion for self or a sect member.
    SectPromote {
        /// Optional target member person ID.
        target_id: Option<String>,
    },
    /// Pays penance or completes atonement after expulsion.
    AtoneSectExpulsion {
        /// Target sect ID.
        sect_id: String,
    },
    /// Executes a sect diplomatic action.
    SectDiplomacy {
        /// Target sect ID.
        target_sect_id: String,
        /// Diplomatic action verb (`"ally"`, `"truce"`, `"war"`, `"denounce"`).
        action: String,
    },
    /// Challenges the current sect head.
    ChallengeSectHead {
        /// Optional sect ID (defaults to player's sect).
        sect_id: Option<String>,
    },
    /// Claims sect leadership succession when eligible.
    ClaimSectSuccession {
        /// Optional sect ID.
        sect_id: Option<String>,
    },
    /// Buys an item from the sect treasury/shop.
    SectBuyItem {
        /// Shop item or template ID.
        item_id: String,
        /// Quantity to purchase.
        qty: u32,
    },
    /// Learns a manual from the sect pavilion.
    SectLearnManual {
        /// Manual ID.
        manual_id: String,
    },
    /// Adjusts an internal sect policy lever.
    SectLever {
        /// Lever identifier.
        lever_id: String,
        /// Requested numeric value.
        value: f64,
    },
    /// Adopts an eligible disciple.
    AdoptDisciple {
        /// Target person ID.
        person_id: String,
    },
    /// Dispatches a disciple on an errand.
    DispatchDiscipleErrand {
        /// Disciple person ID.
        disciple_id: String,
        /// Errand category token.
        errand_kind: String,
    },

    // --- Market / Auctions / Crafting ---
    /// Executes a bulk commodity trade in a regional market.
    MarketTrade {
        /// Market ID (`"mk:s1"`).
        market_id: String,
        /// Commodity ID.
        good_id: String,
        /// Trade side (`"buy"` or `"sell"`).
        side: String,
        /// Units to trade.
        qty: u32,
    },
    /// Purchases a showcase lot item from a market.
    MarketBuyShowcase {
        /// Market ID.
        market_id: String,
        /// Showcase item ID.
        item_id: String,
    },
    /// Pawns an owned item at a regional market.
    PawnItem {
        /// Market ID.
        market_id: String,
        /// Owned item ID.
        item_id: String,
    },
    /// Commits a peer-to-peer barter exchange.
    BarterCommit {
        /// Counterparty person ID.
        partner_id: String,
        /// Offered item IDs.
        give_item_ids: Vec<String>,
        /// Requested item IDs.
        take_item_ids: Vec<String>,
    },
    /// Enters an active auction venue.
    AuctionEnter {
        /// Auction ID.
        auction_id: String,
    },
    /// Places a bid on an auction lot.
    AuctionBid {
        /// Auction ID.
        auction_id: String,
        /// Lot ID.
        lot_id: String,
        /// Bid amount in Linh Thach.
        bid_lt: f64,
    },
    /// Passes on the current auction lot.
    AuctionPass {
        /// Auction ID.
        auction_id: String,
        /// Lot ID.
        lot_id: String,
    },
    /// Leaves an active auction venue.
    AuctionLeave {
        /// Auction ID.
        auction_id: String,
    },
    /// Consigns an owned item into an upcoming auction.
    AuctionConsign {
        /// Auction ID.
        auction_id: String,
        /// Owned item ID.
        item_id: String,
        /// Reserve floor in Linh Thach.
        reserve_lt: f64,
    },
    /// Cancels a pending consignment lot.
    AuctionCancelConsign {
        /// Auction ID.
        auction_id: String,
        /// Lot ID.
        lot_id: String,
    },
    /// Collects settled items and refunds from the auction claim box.
    CollectClaimBox {
        /// Optional specific auction ID (all when `null`).
        auction_id: Option<String>,
    },
    /// Performs a crafting, refining, alchemy, or talisman action.
    CraftAction {
        /// Action verb (`"craft"`, `"slot_talisman"`, `"tier_raise"`, ...).
        action: String,
        /// Recipe or pattern ID.
        recipe_id: String,
        /// Quantity to produce.
        qty: u32,
        /// Optional target item ID.
        target_item_id: Option<String>,
    },

    // --- Events / Quests / Ties / Chronicle / Wiki ---
    /// Resolves a choice on a pending narrative event.
    ResolveEventChoice {
        /// Event instance ID.
        event_id: String,
        /// Selected choice ID.
        choice_id: String,
    },
    /// Resolves post-fight mercy/execute choice.
    ChooseMercy {
        /// Fight record ID.
        fight_id: String,
        /// Action verb (`"spare"`, `"rob"`, `"execute"`).
        action: String,
    },
    /// Commits a destiny perk choice.
    CommitPerk {
        /// Perk ID.
        perk_id: String,
    },
    /// Accepts, delivers, advances, or abandons a quest.
    QuestAction {
        /// Quest or offer ID.
        quest_id: String,
        /// Action verb (`"accept"`, `"deliver"`, `"abandon"`, `"stage"`).
        action: String,
    },
    /// Executes a social interaction verb with an NPC.
    InteractNpc {
        /// Target NPC person ID.
        target_id: String,
        /// Interaction verb (`"talk"`, `"gift"`, `"spar"`, `"betray"`, ...).
        verb: String,
        /// Optional note/item ID context.
        note: Option<String>,
    },
    /// Starts or ends co-residing with a Dao Lu partner.
    CoResideDaoLu {
        /// Partner person ID.
        target_id: String,
        /// Desired co-residence state.
        enable: bool,
    },
    /// Calls a sworn sibling for assistance.
    CallSwornSiblingHelp {
        /// Sworn sibling person ID.
        target_id: String,
        /// Reason token.
        reason: String,
    },
    /// Contributes to or manages a provincial Great Project.
    GreatProjectAction {
        /// Project (place) ID.
        project_id: String,
        /// Action verb (`"pledge"`, `"fund"`, `"repair"`, `"name"`).
        action: String,
        /// Optional Linh Thach contribution.
        amount_lt: f64,
    },
    /// Transitions life to an heir or reincarnates after death.
    SucceedLife {
        /// Chosen heir person ID, or `null` for default succession.
        heir_id: Option<String>,
    },
}
