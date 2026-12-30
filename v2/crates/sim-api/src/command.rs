//! Strictly typed simulation commands (struct/unit variants only, zero `Value`).

use std::collections::BTreeMap;

use serde::{Deserialize, Serialize};
use ts_rs::TS;

use crate::U64Str;
use crate::frontend_block::FrontendBlock;
use crate::settings::SettingsPatch;

#[path = "command_types.rs"]
mod command_types;
pub use command_types::{DaoMasteryPick, TurnVerb};
use command_types::{deserialize_bool_or_null, deserialize_f64_or_null};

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
    /// Deprecated legacy alias for [`Command::UpdateFrontend`]; updates the persisted ADR-0007
    /// frontend preference block without altering `sim_hash`. Prefer `Command::UpdateFrontend`.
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
        verb: TurnVerb,
        count: u32,
        target_id: Option<String>,
        #[serde(default)]
        #[ts(optional = nullable)]
        route_posture: Option<String>,
        #[serde(default)]
        #[ts(optional = nullable)]
        travel_talismans: Option<Vec<String>>,
        #[serde(default)]
        #[ts(optional = nullable)]
        manual_material_ids: Option<Vec<String>>,
        #[serde(default)]
        #[ts(optional = nullable)]
        catalyst_id: Option<String>,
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
    /// Equips an item into an explicit or default slot, optionally atomically swapping out an
    /// occupied piece (`replace_item_id` or indexed slot like `"ring:0"` / `"ring:1"`, `T-051`).
    EquipItem {
        /// Item instance ID (`"i123"`).
        item_id: String,
        /// Optional explicit target slot ID.
        slot: Option<String>,
        /// Optional equipped item ID to atomically displace (`T-051`).
        #[serde(default)]
        #[ts(optional = nullable)]
        replace_item_id: Option<String>,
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
        /// Optional Cap #23 Burn Life opt-in (`IC-W15-M1-C02A`).
        #[serde(default)]
        #[ts(optional = nullable)]
        burn_life: Option<bool>,
        /// Optional confirmation to attempt a bare breakthrough without pill/talisman (`IC-W16-M1-01`).
        #[serde(default)]
        #[ts(optional = nullable)]
        confirm_bare: Option<bool>,
    },
    /// Attempts the final ascension beyond the highest realm.
    AttemptAscension,
    /// Meditates to reduce heart demon (`tam_ma`).
    MeditateHeartDemon,
    /// Selects a reward following a heavenly tribulation.
    ChooseTribulationReward {
        /// Reward choice identifier.
        reward_id: String,
    },
    /// Updates closed-door retreat auto-wake preferences.
    SetRetreatWakePrefs {
        wake_on_event: bool,
        wake_on_season_cap: bool,
        max_seasons: u32,
        #[serde(default)]
        #[ts(optional = nullable)]
        wake_quest_deadline: Option<bool>,
        #[serde(default)]
        #[ts(optional = nullable)]
        wake_heart_demon: Option<bool>,
        #[serde(default)]
        #[ts(optional = nullable)]
        wake_watched_auction: Option<bool>,
        #[serde(default)]
        #[ts(optional = nullable)]
        wake_upkeep_shortfall: Option<bool>,
        #[serde(default)]
        #[ts(optional = nullable)]
        wake_open_secret_realm: Option<bool>,
        #[serde(default)]
        #[ts(optional = nullable)]
        wake_ripe_herb: Option<bool>,
    },

    // --- Dao Do / Masteries / Side-Trees / 301-Way ---
    /// Picks a starting Dao Source node on the Dao Do v5 map.
    DaoChooseStart { start_id: u32 },
    /// Allocates an ordered plan of Dao Do node IDs (and optional atomic mastery picks).
    DaoAllocatePlan {
        node_ids: Vec<u32>,
        #[serde(default)]
        #[ts(optional = nullable)]
        mastery_picks: Option<Vec<DaoMasteryPick>>,
    },
    /// Respecs a subtree rooted at `root_node_id`.
    DaoRespecSubtree {
        root_node_id: u32,
        pay_with_pill: bool,
    },
    /// Selects a Cluster Mastery option on `cluster_id`.
    DaoApplyMastery { cluster_id: u32, mastery_id: String },
    /// Clears the active Cluster Mastery on `cluster_id`.
    DaoUnallocateMastery {
        cluster_id: u32,
        #[serde(default, deserialize_with = "deserialize_bool_or_null")]
        #[ts(as = "Option<bool>", optional = nullable)]
        pay_with_pill: bool,
    },
    /// Invests one rank into a Side-Tree node.
    SideTreeApply { tree_id: String, node_id: String },
    /// Refunds one rank from a Side-Tree node.
    SideTreeUnallocate {
        tree_id: String,
        node_id: String,
        pay_with_pill: bool,
    },
    /// Glimpses a new 301-Way offer slot.
    WayGlimpse { slot_index: u32 },
    /// Allocates a node inside an unlocked Dao Way.
    WayApply { way_id: String, node_id: u32 },
    /// Refunds a node inside an unlocked Dao Way.
    WayUnallocate {
        way_id: String,
        node_id: u32,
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
        /// Optional reference opponent tier (`"typical"` or `"top_end"`) for Sample Spar (`T-011`).
        #[serde(default)]
        #[ts(optional = nullable)]
        opponent_tier: Option<String>,
        /// Optional consumable exclusion override (`true` = pure arena, `false` = zero-consume prep sandbox; `T-011`).
        #[serde(default)]
        #[ts(optional = nullable)]
        exclude_consumables: Option<bool>,
    },

    // --- Sects / Provinces / Rankings ---
    /// Joins the specified sect.
    JoinSect { sect_id: String },
    /// Leaves the player's current sect (amicable when `!desert`, desertion when `desert`).
    LeaveSect {
        #[serde(default, deserialize_with = "deserialize_bool_or_null")]
        #[ts(as = "Option<bool>", optional = nullable)]
        desert: bool,
    },
    /// Requests promotion for self or a sect member.
    SectPromote { target_id: Option<String> },
    /// Pays penance or completes atonement after expulsion.
    AtoneSectExpulsion { sect_id: String },
    /// Executes a sect diplomatic action.
    SectDiplomacy {
        target_sect_id: String,
        action: String,
        #[serde(default, deserialize_with = "deserialize_bool_or_null")]
        #[ts(as = "Option<bool>", optional = nullable)]
        use_treasury_copay: bool,
    },
    /// Challenges the current sect head.
    ChallengeSectHead { sect_id: Option<String> },
    /// Claims sect leadership succession when eligible.
    ClaimSectSuccession { sect_id: Option<String> },
    /// Buys an item from the sect treasury/shop.
    SectBuyItem { item_id: String, qty: u32 },
    /// Learns a manual from the sect pavilion.
    SectLearnManual { manual_id: String },
    /// Adjusts an internal sect policy lever.
    SectLever {
        lever_id: String,
        value: f64,
        #[serde(default, deserialize_with = "deserialize_bool_or_null")]
        #[ts(as = "Option<bool>", optional = nullable)]
        use_treasury_copay: bool,
    },
    /// Adopts an eligible disciple.
    AdoptDisciple { person_id: String },
    /// Promotes an existing colocated disciple to a legal adopted child-heir (`IC-W16-M1-02`).
    AdoptDiscipleAsChild { person_id: String },
    /// Dispatches a disciple on an errand.
    DispatchDiscipleErrand {
        disciple_id: String,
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
    /// Pawns all eligible T2 low-grade junk items (or an explicit ID subset) at a local market (`T-051`).
    PawnJunkBulk {
        /// Market or place ID.
        market_id: String,
        /// Optional explicit item ID subset; defaults to all eligible T2 junk.
        #[serde(default)]
        #[ts(optional = nullable)]
        item_ids: Option<Vec<String>>,
    },
    /// Commits a peer-to-peer barter exchange.
    BarterCommit {
        /// Counterparty person ID.
        partner_id: String,
        /// Offered item IDs.
        give_item_ids: Vec<String>,
        /// Requested item IDs.
        take_item_ids: Vec<String>,
        /// Spirit stone boot offered by the player in Linh Thach (wire-safe `f64`).
        #[serde(default, deserialize_with = "deserialize_f64_or_null")]
        #[ts(as = "Option<f64>", optional = nullable)]
        player_boot_lt: f64,
        /// Spirit stone boot requested from the counterparty in Linh Thach (wire-safe `f64`).
        #[serde(default, deserialize_with = "deserialize_f64_or_null")]
        #[ts(as = "Option<f64>", optional = nullable)]
        npc_boot_lt: f64,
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
        auction_id: Option<String>,
        #[serde(default)]
        #[ts(optional = nullable)]
        item_ids: Option<Vec<String>>,
    },
    /// Performs a crafting, refining, alchemy, or talisman action.
    CraftAction {
        action: String,
        recipe_id: String,
        qty: u32,
        target_item_id: Option<String>,
        /// Optional explicit herb item IDs for Alchemy quality targeting (`rho > 1.0`, `T-049`).
        #[serde(default)]
        #[ts(optional = nullable)]
        herb_picks: Option<Vec<String>>,
    },

    // --- Events / Quests / Ties / Chronicle / Wiki ---
    /// Resolves a choice on a pending narrative event.
    ResolveEventChoice {
        event_id: String,
        choice_id: String,
        #[serde(default)]
        #[ts(optional = nullable)]
        use_check_talisman: Option<bool>,
        #[serde(default)]
        #[ts(optional = nullable)]
        prep_preset: Option<String>,
    },
    /// Resolves post-fight mercy/execute choice.
    ChooseMercy { fight_id: String, action: String },
    /// Commits a destiny perk choice.
    CommitPerk { perk_id: String },
    /// Accepts, delivers, advances, declines, or abandons a quest.
    QuestAction { quest_id: String, action: String },
    /// Executes a social interaction verb with an NPC.
    InteractNpc {
        target_id: String,
        verb: String,
        note: Option<String>,
    },
    /// Starts or ends co-residing with a Dao Lu partner.
    CoResideDaoLu { target_id: String, enable: bool },
    /// Calls a sworn sibling for assistance.
    CallSwornSiblingHelp { target_id: String, reason: String },
    /// Contributes to or manages a provincial Great Project.
    GreatProjectAction {
        project_id: String,
        action: String,
        amount_lt: f64,
    },
    /// Transitions life to an heir or reincarnates after death.
    SucceedLife {
        heir_id: Option<String>,
        #[serde(default)]
        #[ts(optional = nullable)]
        inherit_abode: Option<bool>,
        #[serde(default)]
        #[ts(optional = nullable)]
        reattune_abode: Option<bool>,
        #[serde(default)]
        #[ts(optional = nullable)]
        priority_item_ids: Option<Vec<String>>,
        #[serde(default)]
        #[ts(optional = nullable)]
        extra_perks: Option<u32>,
        #[serde(default)]
        #[ts(optional = nullable)]
        rebirth_name: Option<String>,
        #[serde(default)]
        #[ts(optional = nullable)]
        rebirth_gender: Option<String>,
        #[serde(default)]
        #[ts(optional = nullable)]
        rebirth_birth_mode: Option<String>,
        #[serde(default)]
        #[ts(optional = nullable)]
        rebirth_origin_id: Option<String>,
        #[serde(default, alias = "thien_phu")]
        #[ts(optional = nullable)]
        rebirth_custom_talents: Option<Box<BTreeMap<String, f64>>>,
        #[serde(default, alias = "purities")]
        #[ts(optional = nullable)]
        rebirth_custom_purities: Option<Box<BTreeMap<String, f64>>>,
        #[serde(default, alias = "variants")]
        #[ts(optional = nullable)]
        rebirth_custom_variants: Option<Box<Vec<String>>>,
    },

    // --- Wave 4 Title / New Game / Save Slots / Life End ---
    /// Initializes a brand new playthrough with the given seed, origin, root, and preset.
    NewGame {
        /// World seed encoded as decimal string (`U64Str`).
        seed: U64Str,
        /// Protagonist display name.
        name: String,
        /// Selected origin ID.
        origin_id: String,
        /// Selected spiritual root preset ID.
        root_id: String,
        /// Start directly in observer mode when true.
        observer_start: bool,
        /// Storyteller preset slug.
        storyteller_preset: String,
        /// Optional playthrough mode slug (`"mortal"`, `"continue"`, `"observer"`, ...; `IC-W16-M1-04`).
        #[serde(default)]
        #[ts(optional = nullable)]
        playthrough_mode: Option<String>,
        /// Optional protagonist birth mode slug (`IC-W16-M1-04`).
        #[serde(default)]
        #[ts(optional = nullable)]
        birth_mode: Option<String>,
        /// Optional heavenly tribulation toggle override (`IC-W16-M1-04`).
        #[serde(default)]
        #[ts(optional = nullable)]
        tribulation_enabled: Option<bool>,
        /// Optional protagonist gender/sex token (`IC-W16-M1-04`).
        #[serde(default)]
        #[ts(optional = nullable)]
        gender: Option<String>,
        /// Optional D7 player combat appearance preset (`"tan_tu_m"`..`"gia_toc_f"`).
        #[serde(default)]
        #[ts(optional = nullable)]
        fighter_preset: Option<String>,
        /// Optional verified youth type portrait key matching the chosen preset (e.g. `"m_youth_minor_chinh_low_0"`).
        #[serde(default)]
        #[ts(optional = nullable)]
        portrait_key: Option<String>,
        #[serde(default, alias = "thien_phu")]
        #[ts(optional = nullable)]
        custom_talents: Option<Box<BTreeMap<String, f64>>>,
        #[serde(default, alias = "purities")]
        #[ts(optional = nullable)]
        custom_purities: Option<Box<BTreeMap<String, f64>>>,
        #[serde(default, alias = "variants")]
        #[ts(optional = nullable)]
        custom_variants: Option<Box<Vec<String>>>,
        #[serde(default)]
        #[ts(optional = nullable)]
        starting_sect_id: Option<String>,
    },
    /// Requests emitting a `TTD2` snapshot for persistence into `slot_id`.
    SaveToSlot {
        /// Canonical slot identifier (`"slot_1"`, `"autosave_1"`, ...).
        slot_id: String,
        /// Display label written into save metadata.
        label: String,
    },
    /// Requests loading the `TTD2` archive stored under `slot_id`.
    LoadFromSlot {
        /// Canonical slot identifier.
        slot_id: String,
    },
    /// Requests deleting the save slot identified by `slot_id`.
    DeleteSaveSlot {
        /// Canonical slot identifier.
        slot_id: String,
    },
    /// Ends the current playthrough (retiring peacefully or concluding mortality).
    EndPlaythrough {
        /// True for peaceful retirement, false for standard conclusion.
        retire_peacefully: bool,
    },
    /// Transfers player control to an existing living NPC.
    PossessNpc {
        /// Target NPC person ID.
        person_id: String,
    },
    /// Enables sandbox mode with creative God Mode overrides.
    EnableSandboxMode,
    /// Finalizes death handling while sandbox mode is active.
    FinalizeSandboxDeath,

    // --- Wave 4 Refining / Talismans / Abode / Beasts / Auction Extra / World Misc ---
    /// Executes one of the refining, alchemy, forge, or natal-attunement operations.
    RefiningOp {
        op: String,
        item_id: Option<String>,
        recipe_id: Option<String>,
        tier: Option<u32>,
        material_ids: Vec<String>,
        extra_key: Option<String>,
        #[serde(default)]
        #[ts(optional = nullable)]
        variant_elem: Option<String>,
        #[serde(default)]
        #[ts(optional = nullable)]
        bound: Option<bool>,
    },
    /// Executes a talisman or Phu Bao workshop operation.
    TalismanOp {
        op: String,
        pattern_id: Option<String>,
        item_id: Option<String>,
        slot_index: Option<u32>,
        flag: Option<bool>,
    },
    /// Executes a Cave Abode, formation, herb garden, or retreat operation.
    AbodeOp {
        op: String,
        place_id: Option<String>,
        work_id: Option<String>,
        herb_id: Option<String>,
        plot_index: Option<u32>,
        seasons: Option<u32>,
    },
    /// Executes one of the spirit beast or insect colony operations.
    BeastColonyOp {
        op: String,
        entity_id: String,
        target_id: Option<String>,
        value_i32: Option<i32>,
        value_bool: Option<bool>,
        material_ids: Vec<String>,
    },
    /// Persists or clears a non-authored spirit beast's nickname (`T-052`).
    RenameBeast { beast_id: String, nickname: String },
    /// Executes extended auction, shadow market, or collector operations.
    AuctionExtraOp {
        op: String,
        auction_id: String,
        lot_id: Option<String>,
        bid_lt: Option<f64>,
        #[serde(default)]
        #[ts(optional = nullable)]
        watch: Option<bool>,
    },
    /// Issues a formal Mortal Challenge for Rank against a nearby same-realm cultivator (`T-083`).
    ChallengeForRank {
        /// Target cultivator person ID (`"p123"`).
        target_id: String,
    },
    /// Executes miscellaneous loadout, sect-lever, travel, clue, or Great Project actions.
    WorldMiscOp {
        op: String,
        target_id: Option<String>,
        aux_id: Option<String>,
        flag: Option<bool>,
        #[serde(default, deserialize_with = "deserialize_bool_or_null")]
        #[ts(as = "Option<bool>", optional = nullable)]
        use_treasury_copay: bool,
    },

    // --- Wave 4 God Mode / Story Seeds / Divine Checkpoint / Spectator Replay ---
    /// Executes one of the `god_mode_op` sandbox operations.
    GodModeOp {
        op: String,
        target_id: Option<String>,
        secondary_id: Option<String>,
        amount: Option<f64>,
        text: Option<String>,
        flag: Option<bool>,
        #[serde(default)]
        #[ts(optional = nullable)]
        params: Option<BTreeMap<String, String>>,
    },
    /// Triggers one of the 10 curated narrative story seeds.
    RunStorySeed {
        /// Story seed ID (`"anoint_underdog"`, `"spark_great_war"`, ...).
        seed_id: String,
        /// Optional target entity ID.
        target_id: Option<String>,
    },
    /// Restores the last divine checkpoint snapshot and purges derived caches.
    RollbackDivineCheckpoint,
    /// Saves a divine checkpoint snapshot into an available or rotating slot (`1..=3`).
    SaveDivineCheckpoint {
        /// Optional decree/display label attached to the saved slot.
        #[serde(default)]
        #[ts(optional = nullable)]
        label: Option<String>,
    },
    /// Restores the divine checkpoint stored in `slot` (`1..=3`) and purges derived caches.
    RollbackDivineCheckpointSlot {
        /// Checkpoint slot index (`1..=3`).
        slot: u8,
    },
    /// Deletes the divine checkpoint stored in `slot` (`1..=3`).
    DeleteDivineCheckpointSlot {
        /// Checkpoint slot index (`1..=3`).
        slot: u8,
    },
    /// Replays a recorded spectator fight by replay ID.
    ReplaySpectatorFight {
        /// Replay identifier.
        replay_id: String,
    },
    /// Spawns a fresh Fated QR1 mortal into a clean read-only Observer world ("Birth Into This
    /// Evolved Era", `T-100`), preserving full Achievements, Codex, and Karma eligibility.
    BirthIntoEvolvedEra {
        /// Protagonist display name.
        name: String,
        /// Selected origin ID (`"tan_tu"`, `"tong_mon"`, `"gia_toc"`, ...).
        origin_id: String,
        /// Optional spiritual root preset ID (ignored for Fated `thien_dinh` random root rolls).
        #[serde(default)]
        #[ts(optional = nullable)]
        root_id: Option<String>,
        /// Playthrough mode (`"one_life"` default or `"continue"`; `"sandbox"`/`"observer"` refused).
        #[serde(default)]
        #[ts(optional = nullable)]
        playthrough_mode: Option<String>,
        /// Optional protagonist gender/sex token (`"m"` / `"f"`).
        #[serde(default)]
        #[ts(optional = nullable)]
        gender: Option<String>,
        /// Optional D7 player combat appearance preset (`"tan_tu_m"`..`"gia_toc_f"`).
        #[serde(default)]
        #[ts(optional = nullable)]
        fighter_preset: Option<String>,
        /// Optional verified youth type portrait key.
        #[serde(default)]
        #[ts(optional = nullable)]
        portrait_key: Option<String>,
        /// Optional heavenly tribulation toggle (`true` default).
        #[serde(default)]
        #[ts(optional = nullable)]
        tribulation_enabled: Option<bool>,
    },
}
