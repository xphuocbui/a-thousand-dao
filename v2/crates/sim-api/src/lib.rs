//! Layer 1-edge wire contract exported to TypeScript via `ts-rs` v12.
//!
//! All enums are tagged `#[serde(tag = "kind", rename_all = "snake_case")]` using struct or unit
//! variants only, except [`TravelerScope`] (plain `snake_case` string enum) and [`Reply`]'s 38
//! tuple variants wrapping `*View` structs with no top-level `kind` field. Optional values
//! serialize as `T | null`. Bare `u64`/`i64` fields are forbidden on the wire; use [`U64Str`]
//! instead.

#![forbid(unsafe_code)]

pub mod audio_cue;
pub mod breakdown_wire;
pub mod command;
pub mod frontend_block;
pub mod settings;
pub mod view;
pub mod view_character;
pub mod view_common;
pub mod view_craft_abode;
pub mod view_dao;
pub mod view_fight;
pub mod view_hud;
pub mod view_lifecycle;
pub mod view_observer_god;
pub mod view_story;
pub mod view_turn_leads;
pub mod view_world;

pub use audio_cue::AudioCue;
pub use command::{Command, DaoMasteryPick, TurnVerb};
pub use frontend_block::{
    AutoPauseConfig, FocusBaselineDto, FrontendBlock, OutlinerPinDto, TravelerFilter, TravelerScope,
};
pub use settings::{SettingsPatch, SettingsView, normalize_fighter_style};
pub use view::{
    MapPlacePin, MapProvinceCell, MapSnapshotView, MapTravelerCluster, OutlinerEntry,
    ProvinceListView, ProvinceRow, Reply, TooltipView, ViewReq, WireError, WireRequest,
    WorldSummaryView,
};
pub use view_character::{
    BreakthroughExtrasDto, BreakthroughQuoteDto, BuildPreflightDto, CharacterAmbitionDto,
    CharacterBiographyEventDto, CharacterFateDto, CharacterFateEdgeDto, CharacterFatePerkDto,
    CharacterInteractDto, CharacterScarDto, CharacterTieSummaryDto, CharacterTribulationPreviewDto,
    CharacterView, CombatDamageLayerDto, CombatSustainDto, CongPhapSlotDto, EquipSlotDto,
    FormationSummaryDto, InteractFlagDto, InteractOpenLoanDto, InteractVerbDto, InventoryView,
    ItemCardDto, PlainArtEntryDto, PreflightRootLockDto, PreflightScopedMatchDto,
    PreflightStanceClashDto, PreflightStrippedArtDto, SetBonusDto, StatSheetRowDto, TraitRowDto,
};
pub use view_common::AdvisorSummaryDto;
pub use view_craft_abode::{
    AbodeDetailView, AbodePlotDto, AbodeWorkDto, AuctionDetailView, AuctionLotDto,
    AuctionSessionDto, BarterAppraisalView, BarterAppraisedItemDto, BarterDetailView,
    BarterItemDto, BarterPeerDto, BeastDto, BeastsDetailView, CraftOutcomeDto,
    CrafterVenueQuoteDto, DiscoveryClueDto, EconomyArbitrageRouteDto, EconomyDetailView,
    EconomyGoodSummaryDto, EconomyMarketSummaryDto, EconomyRegionalGoodQuoteDto, EconomySpreadDto,
    InsectColonyDto, PhuBaoTierQuoteDto, PlaceDetailView, PlaceResidentSummaryDto,
    RefiningDetailView, RefiningItemDto, RefiningRecipeDto, RefiningTierQuoteDto, SealableArtDto,
    SeclusionDigestDto, SeclusionSeasonReceiptDto, SectTreasuryRowDto, TalismanDetailView,
    TalismanItemDto, TalismanPatternDto, TurnLoopReceiptDto,
};
pub use view_dao::{
    DaoBuildDeltaDto, DaoClusterMasteryOptionDto, DaoDoClusterMasteryView, DaoDoNodeDetailView,
    DaoDoTopologyView, DaoDoView, DaoMasterySlotDto, DaoNodeMasteryHintDto, DaoPointBudgetDto,
    DaoPurityGrantDto, DaoPurityPreviewDto, DaoScaledModDto, DaoSideTreeDto, DaoSideTreeNodeDto,
    DaoWayGraphEdgeDto, DaoWayGraphNodeDto, DaoWayGraphView, DaoWayOfferDto, DaoWaySummaryDto,
};
pub use view_fight::{
    BenchmarkBucketDto, BenchmarkLadderStepDto, CombatBenchmarkView, DiagramArtPoolDto,
    DiagramSlotDto, DiagramSummaryDto, FightPlaybackView, FighterLookDto, FormationBoardView,
    LogRowDto, MissedCastDto, PrepChoiceDto, RealmGapOmenDto,
};
pub use view_hud::PlayerHudSummaryView;
pub use view_lifecycle::{
    AchievementEligibilityDto, CodexAchievementDto, CodexEntryDto, CodexStateView,
    HeirCandidateDto, OneLifeMilestoneDto, OriginOptionDto, OriginStartingHerbDto, PastLifeDto,
    PendingChoiceDto, PendingModalPayload, PendingModalView, PerkOfferDto, RootOptionDto,
    SaveSlotDto, SaveSlotsView, StartingSectOptionDto, StorytellerPresetDto, SuccessionDetailView,
    SuppressedHealSourceDto, TitleStateView, TribulationDetailView, TribulationRewardDto,
    TribulationWaveResultDto,
};
pub use view_observer_god::{
    CharacterFinderRowDto, CharacterFinderSectDto, CharacterFinderView, DivineCheckpointMetaDto,
    DynastyTenureDto, EraModifierDto, EraTimelineEntryDto, GodModeCatalogDto, GodModeOptionDto,
    GodModeOwnedItemDto, GodModeStateView, GreatPowerLegendDto, LedgerAnnualSeriesDto,
    LegendLandmarkDto, LegendLineageDto, LegendPersonDto, LegendRelicDto, LegendWarDto,
    ObserverDashboardView, ObserverMilestoneDto, ObserverPauseEventDto, ObserverPausePacingMetaDto,
    ObserverPriorHostDto, ObserverPulseEntryDto, ObserverRefillCandidateDto,
    ObserverRippleLogEntryDto, ObserverRunUntilStateDto, ObserverSpeedPacingDto,
    ObserverWatchEntryDto, ObserverWatchlistItemDto, ObserverWatchlistRefillDto,
    OpeningFlashpointDto, RelicProvenanceEventDto, StorySeedDto, TopSectSampleDto,
    WorldLegendsView,
};
pub use view_story::{
    AdoptableCandidateDto, MetAcquaintanceDto, NewsRowMetaDto, NewsView, NextEvictDto,
    QuestBoardSlotDto, QuestBudgetBreakdownDto, QuestRumorLeadDto, QuestStagePreviewDto,
    QuestStoryDto, QuestSummaryDto, QuestWorldOutcomeDto, QuestsView, RelationshipsView, TieRowDto,
    WikiEntryDto, WikiLinkDto, WikiView,
};
pub use view_turn_leads::{EventDuelReplayMetaDto, ExploreLeadDto, MissionContractDto};
pub use view_world::{
    AuctionSummaryDto, GreatProjectSummaryDto, MarketClaimBoxItemDto, MarketPriceDto,
    MarketShadowLotDto, MarketShowcaseLotDto, MarketView, NewsRowDto, PendingBlockerDto,
    ProvinceBuildableDto, ProvinceBuildingDto, ProvinceDetailView, ProvinceGoodOutputDto,
    ProvinceIncomingTravelerDto, ProvincePlaceDto, RankingRowDto, RankingsView, SectHegemonyDto,
    SectJoinEligibilityDto, SectLeverDto, SectMemberRowDto, SectShopItemDto, SectView, SectWarDto,
    SectWorkDto,
};

use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Decimal-encoded unsigned 64-bit integer safe for JS JSON transport.
///
/// Seeds, hashes, and PCG32 `rng_state` values must never cross the wire as
/// bare `u64` numbers because IEEE-754 doubles lose precision above `2^53 - 1`.
#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize, TS)]
#[serde(transparent)]
#[ts(export, type = "string")]
pub struct U64Str(pub String);

impl U64Str {
    /// Formats a `u64` into its canonical decimal string wrapper.
    #[must_use]
    pub fn from_u64(value: u64) -> Self {
        Self(value.to_string())
    }

    /// Parses the wrapped decimal string back into a `u64`.
    pub fn to_u64(&self) -> Result<u64, std::num::ParseIntError> {
        self.0.parse()
    }
}

/// Exports all root `sim-api` and `sim-core` wire types via `ts-rs` using `cfg`.
pub fn export_all_bindings_with(cfg: &ts_rs::Config) -> Result<(), ts_rs::ExportError> {
    U64Str::export_all(cfg)?;
    AudioCue::export_all(cfg)?;
    TravelerScope::export_all(cfg)?;
    TravelerFilter::export_all(cfg)?;
    AutoPauseConfig::export_all(cfg)?;
    OutlinerPinDto::export_all(cfg)?;
    FocusBaselineDto::export_all(cfg)?;
    FrontendBlock::export_all(cfg)?;
    SettingsPatch::export_all(cfg)?;
    SettingsView::export_all(cfg)?;
    DaoMasteryPick::export_all(cfg)?;
    TurnVerb::export_all(cfg)?;
    Command::export_all(cfg)?;
    WorldSummaryView::export_all(cfg)?;
    ProvinceRow::export_all(cfg)?;
    ProvinceListView::export_all(cfg)?;
    MapProvinceCell::export_all(cfg)?;
    MapPlacePin::export_all(cfg)?;
    MapTravelerCluster::export_all(cfg)?;
    OutlinerEntry::export_all(cfg)?;
    MapSnapshotView::export_all(cfg)?;
    TooltipView::export_all(cfg)?;
    StatSheetRowDto::export_all(cfg)?;
    CongPhapSlotDto::export_all(cfg)?;
    EquipSlotDto::export_all(cfg)?;
    TraitRowDto::export_all(cfg)?;
    CharacterTieSummaryDto::export_all(cfg)?;
    FormationSummaryDto::export_all(cfg)?;
    PlainArtEntryDto::export_all(cfg)?;
    PreflightStrippedArtDto::export_all(cfg)?;
    PreflightRootLockDto::export_all(cfg)?;
    PreflightScopedMatchDto::export_all(cfg)?;
    PreflightStanceClashDto::export_all(cfg)?;
    BreakthroughExtrasDto::export_all(cfg)?;
    BreakthroughQuoteDto::export_all(cfg)?;
    CombatDamageLayerDto::export_all(cfg)?;
    CombatSustainDto::export_all(cfg)?;
    BuildPreflightDto::export_all(cfg)?;
    CharacterFatePerkDto::export_all(cfg)?;
    CharacterFateEdgeDto::export_all(cfg)?;
    CharacterTribulationPreviewDto::export_all(cfg)?;
    CharacterFateDto::export_all(cfg)?;
    InteractFlagDto::export_all(cfg)?;
    InteractOpenLoanDto::export_all(cfg)?;
    InteractVerbDto::export_all(cfg)?;
    CharacterScarDto::export_all(cfg)?;
    CharacterInteractDto::export_all(cfg)?;
    CharacterBiographyEventDto::export_all(cfg)?;
    CharacterAmbitionDto::export_all(cfg)?;
    CharacterView::export_all(cfg)?;
    ItemCardDto::export_all(cfg)?;
    SetBonusDto::export_all(cfg)?;
    InventoryView::export_all(cfg)?;
    DaoPointBudgetDto::export_all(cfg)?;
    DaoMasterySlotDto::export_all(cfg)?;
    DaoSideTreeNodeDto::export_all(cfg)?;
    DaoSideTreeDto::export_all(cfg)?;
    DaoWaySummaryDto::export_all(cfg)?;
    DaoWayOfferDto::export_all(cfg)?;
    DaoBuildDeltaDto::export_all(cfg)?;
    DaoScaledModDto::export_all(cfg)?;
    DaoPurityGrantDto::export_all(cfg)?;
    DaoPurityPreviewDto::export_all(cfg)?;
    DaoNodeMasteryHintDto::export_all(cfg)?;
    DaoDoNodeDetailView::export_all(cfg)?;
    DaoClusterMasteryOptionDto::export_all(cfg)?;
    DaoDoClusterMasteryView::export_all(cfg)?;
    DaoDoView::export_all(cfg)?;
    DaoDoTopologyView::export_all(cfg)?;
    DaoWayGraphNodeDto::export_all(cfg)?;
    DaoWayGraphEdgeDto::export_all(cfg)?;
    DaoWayGraphView::export_all(cfg)?;
    DiagramSummaryDto::export_all(cfg)?;
    DiagramSlotDto::export_all(cfg)?;
    DiagramArtPoolDto::export_all(cfg)?;
    PrepChoiceDto::export_all(cfg)?;
    FormationBoardView::export_all(cfg)?;
    FighterLookDto::export_all(cfg)?;
    LogRowDto::export_all(cfg)?;
    MissedCastDto::export_all(cfg)?;
    RealmGapOmenDto::export_all(cfg)?;
    FightPlaybackView::export_all(cfg)?;
    BenchmarkBucketDto::export_all(cfg)?;
    BenchmarkLadderStepDto::export_all(cfg)?;
    CombatBenchmarkView::export_all(cfg)?;
    PendingBlockerDto::export_all(cfg)?;
    NewsRowDto::export_all(cfg)?;
    SectWarDto::export_all(cfg)?;
    SectMemberRowDto::export_all(cfg)?;
    SectWorkDto::export_all(cfg)?;
    SectLeverDto::export_all(cfg)?;
    SectShopItemDto::export_all(cfg)?;
    SectJoinEligibilityDto::export_all(cfg)?;
    SectView::export_all(cfg)?;
    ProvincePlaceDto::export_all(cfg)?;
    ProvinceBuildingDto::export_all(cfg)?;
    ProvinceGoodOutputDto::export_all(cfg)?;
    ProvinceIncomingTravelerDto::export_all(cfg)?;
    ProvinceBuildableDto::export_all(cfg)?;
    GreatProjectSummaryDto::export_all(cfg)?;
    ProvinceDetailView::export_all(cfg)?;
    RankingRowDto::export_all(cfg)?;
    SectHegemonyDto::export_all(cfg)?;
    RankingsView::export_all(cfg)?;
    MarketPriceDto::export_all(cfg)?;
    MarketShowcaseLotDto::export_all(cfg)?;
    MarketClaimBoxItemDto::export_all(cfg)?;
    MarketShadowLotDto::export_all(cfg)?;
    AuctionSummaryDto::export_all(cfg)?;
    MarketView::export_all(cfg)?;
    QuestStagePreviewDto::export_all(cfg)?;
    QuestWorldOutcomeDto::export_all(cfg)?;
    QuestBudgetBreakdownDto::export_all(cfg)?;
    QuestStoryDto::export_all(cfg)?;
    QuestRumorLeadDto::export_all(cfg)?;
    QuestSummaryDto::export_all(cfg)?;
    QuestBoardSlotDto::export_all(cfg)?;
    QuestsView::export_all(cfg)?;
    NewsRowMetaDto::export_all(cfg)?;
    NewsView::export_all(cfg)?;
    MetAcquaintanceDto::export_all(cfg)?;
    AdoptableCandidateDto::export_all(cfg)?;
    NextEvictDto::export_all(cfg)?;
    TieRowDto::export_all(cfg)?;
    RelationshipsView::export_all(cfg)?;
    WikiLinkDto::export_all(cfg)?;
    WikiEntryDto::export_all(cfg)?;
    WikiView::export_all(cfg)?;
    OriginStartingHerbDto::export_all(cfg)?;
    OriginOptionDto::export_all(cfg)?;
    RootOptionDto::export_all(cfg)?;
    StartingSectOptionDto::export_all(cfg)?;
    StorytellerPresetDto::export_all(cfg)?;
    TitleStateView::export_all(cfg)?;
    SaveSlotDto::export_all(cfg)?;
    SaveSlotsView::export_all(cfg)?;
    HeirCandidateDto::export_all(cfg)?;
    SuccessionDetailView::export_all(cfg)?;
    SuppressedHealSourceDto::export_all(cfg)?;
    TribulationRewardDto::export_all(cfg)?;
    TribulationWaveResultDto::export_all(cfg)?;
    TribulationDetailView::export_all(cfg)?;
    CodexEntryDto::export_all(cfg)?;
    CodexAchievementDto::export_all(cfg)?;
    AchievementEligibilityDto::export_all(cfg)?;
    OneLifeMilestoneDto::export_all(cfg)?;
    PastLifeDto::export_all(cfg)?;
    CodexStateView::export_all(cfg)?;
    PlayerHudSummaryView::export_all(cfg)?;
    PendingChoiceDto::export_all(cfg)?;
    PerkOfferDto::export_all(cfg)?;
    PendingModalPayload::export_all(cfg)?;
    PendingModalView::export_all(cfg)?;
    AbodePlotDto::export_all(cfg)?;
    AbodeWorkDto::export_all(cfg)?;
    AbodeDetailView::export_all(cfg)?;
    AuctionLotDto::export_all(cfg)?;
    AuctionSessionDto::export_all(cfg)?;
    AuctionDetailView::export_all(cfg)?;
    CraftOutcomeDto::export_all(cfg)?;
    CrafterVenueQuoteDto::export_all(cfg)?;
    RefiningTierQuoteDto::export_all(cfg)?;
    PhuBaoTierQuoteDto::export_all(cfg)?;
    AdvisorSummaryDto::export_all(cfg)?;
    SeclusionSeasonReceiptDto::export_all(cfg)?;
    SeclusionDigestDto::export_all(cfg)?;
    TurnLoopReceiptDto::export_all(cfg)?;
    MissionContractDto::export_all(cfg)?;
    ExploreLeadDto::export_all(cfg)?;
    EventDuelReplayMetaDto::export_all(cfg)?;
    RefiningRecipeDto::export_all(cfg)?;
    SealableArtDto::export_all(cfg)?;
    RefiningItemDto::export_all(cfg)?;
    RefiningDetailView::export_all(cfg)?;
    TalismanPatternDto::export_all(cfg)?;
    TalismanItemDto::export_all(cfg)?;
    TalismanDetailView::export_all(cfg)?;
    BeastDto::export_all(cfg)?;
    InsectColonyDto::export_all(cfg)?;
    BeastsDetailView::export_all(cfg)?;
    BarterItemDto::export_all(cfg)?;
    BarterPeerDto::export_all(cfg)?;
    BarterDetailView::export_all(cfg)?;
    BarterAppraisedItemDto::export_all(cfg)?;
    BarterAppraisalView::export_all(cfg)?;
    EconomySpreadDto::export_all(cfg)?;
    EconomyRegionalGoodQuoteDto::export_all(cfg)?;
    EconomyGoodSummaryDto::export_all(cfg)?;
    EconomyMarketSummaryDto::export_all(cfg)?;
    EconomyArbitrageRouteDto::export_all(cfg)?;
    SectTreasuryRowDto::export_all(cfg)?;
    EconomyDetailView::export_all(cfg)?;
    PlaceResidentSummaryDto::export_all(cfg)?;
    DiscoveryClueDto::export_all(cfg)?;
    PlaceDetailView::export_all(cfg)?;
    CharacterFinderRowDto::export_all(cfg)?;
    CharacterFinderSectDto::export_all(cfg)?;
    CharacterFinderView::export_all(cfg)?;
    EraModifierDto::export_all(cfg)?;
    DynastyTenureDto::export_all(cfg)?;
    GreatPowerLegendDto::export_all(cfg)?;
    EraTimelineEntryDto::export_all(cfg)?;
    LegendPersonDto::export_all(cfg)?;
    LegendWarDto::export_all(cfg)?;
    RelicProvenanceEventDto::export_all(cfg)?;
    LegendRelicDto::export_all(cfg)?;
    LegendLandmarkDto::export_all(cfg)?;
    LegendLineageDto::export_all(cfg)?;
    TopSectSampleDto::export_all(cfg)?;
    LedgerAnnualSeriesDto::export_all(cfg)?;
    WorldLegendsView::export_all(cfg)?;
    ObserverWatchEntryDto::export_all(cfg)?;
    ObserverWatchlistItemDto::export_all(cfg)?;
    ObserverPauseEventDto::export_all(cfg)?;
    ObserverSpeedPacingDto::export_all(cfg)?;
    ObserverPausePacingMetaDto::export_all(cfg)?;
    ObserverRunUntilStateDto::export_all(cfg)?;
    ObserverRefillCandidateDto::export_all(cfg)?;
    ObserverWatchlistRefillDto::export_all(cfg)?;
    ObserverPulseEntryDto::export_all(cfg)?;
    ObserverPriorHostDto::export_all(cfg)?;
    ObserverRippleLogEntryDto::export_all(cfg)?;
    ObserverMilestoneDto::export_all(cfg)?;
    OpeningFlashpointDto::export_all(cfg)?;
    ObserverDashboardView::export_all(cfg)?;
    StorySeedDto::export_all(cfg)?;
    DivineCheckpointMetaDto::export_all(cfg)?;
    GodModeOptionDto::export_all(cfg)?;
    GodModeOwnedItemDto::export_all(cfg)?;
    GodModeCatalogDto::export_all(cfg)?;
    GodModeStateView::export_all(cfg)?;
    ViewReq::export_all(cfg)?;
    WireRequest::export_all(cfg)?;
    WireError::export_all(cfg)?;
    Reply::export_all(cfg)?;
    sim_core::BreakdownOp::export_all(cfg)?;
    sim_core::BreakdownStep::export_all(cfg)?;
    sim_core::Breakdown::export_all(cfg)?;
    Ok(())
}

/// Exports all root `sim-api` and `sim-core` wire types via `ts-rs` into `out_dir`.
///
/// Constructs an isolated [`ts_rs::Config::new`] (ignoring ambient `TS_RS_*` env vars)
/// with `large_int = "number"` so drift checks and unit tests remain hermetic.
pub fn export_all_bindings_to(out_dir: &std::path::Path) -> Result<(), ts_rs::ExportError> {
    let cfg = ts_rs::Config::new()
        .with_out_dir(out_dir)
        .with_large_int("number");
    export_all_bindings_with(&cfg)
}

/// Exports all root `sim-api` and `sim-core` wire types via `ts-rs`.
///
/// Uses `TS_RS_EXPORT_DIR` (which `v2/.cargo/config.toml` defaults to
/// `.targets/ts-rs-export`; override to `packages/bridge-types/src/generated`
/// explicitly to regenerate tracked bindings) when invoking `export_all`.
pub fn export_all_bindings() -> Result<(), ts_rs::ExportError> {
    let cfg = ts_rs::Config::from_env();
    export_all_bindings_with(&cfg)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn export_bindings_all() {
        // RC1A-P2-02: Never mutate `packages/bridge-types/src/generated` during normal unit tests
        // (which strips NodeNext `.js` extensions). Export into an isolated temp directory to verify
        // all `ts-rs` bindings generate cleanly without touching the working tree.
        let tmp_dir =
            std::env::temp_dir().join(format!("sim_api_bindings_check_{}", std::process::id()));
        let _ = std::fs::remove_dir_all(&tmp_dir);
        let res = export_all_bindings_to(&tmp_dir);
        let has_reply = tmp_dir.join("Reply.ts").is_file();
        let has_world = tmp_dir.join("WorldSummaryView.ts").is_file();
        let _ = std::fs::remove_dir_all(&tmp_dir);
        res.expect("export all ts-rs bindings to temp dir");
        assert!(has_reply && has_world);
    }
}
