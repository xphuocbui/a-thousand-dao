/**
 * @ttd/bridge-types entry point.
 *
 * Re-exports both the transport contract (`./client.js`) and all `ts-rs` v12
 * wire DTOs generated from Rust into `./generated/`.
 * Do NOT hand-edit anything inside `src/generated/`.
 *
 * Note: the Rust wire `Reply` discriminated union is re-exported as `WireReply`
 * to avoid colliding with the transport wrapper `Reply` (`ReplyOk | ReplyErr`).
 */

export type { AbodeDetailView } from "./generated/AbodeDetailView.js";
export type { AbodePlotDto } from "./generated/AbodePlotDto.js";
export type { AbodeWorkDto } from "./generated/AbodeWorkDto.js";
export type { AchievementEligibilityDto } from "./generated/AchievementEligibilityDto.js";
export type { AdoptableCandidateDto } from "./generated/AdoptableCandidateDto.js";
export type { AdvisorSummaryDto } from "./generated/AdvisorSummaryDto.js";
export type { AuctionDetailView } from "./generated/AuctionDetailView.js";
export type { AuctionLotDto } from "./generated/AuctionLotDto.js";
export type { AuctionSessionDto } from "./generated/AuctionSessionDto.js";
export type { AuctionSummaryDto } from "./generated/AuctionSummaryDto.js";
export type { AudioCue } from "./generated/AudioCue.js";
export type { AutoPauseConfig } from "./generated/AutoPauseConfig.js";
export type { BarterAppraisalView } from "./generated/BarterAppraisalView.js";
export type { BarterAppraisedItemDto } from "./generated/BarterAppraisedItemDto.js";
export type { BarterDetailView } from "./generated/BarterDetailView.js";
export type { BarterItemDto } from "./generated/BarterItemDto.js";
export type { BarterPeerDto } from "./generated/BarterPeerDto.js";
export type { BeastDto } from "./generated/BeastDto.js";
export type { BeastsDetailView } from "./generated/BeastsDetailView.js";
export type { BenchmarkBucketDto } from "./generated/BenchmarkBucketDto.js";
export type { BenchmarkLadderStepDto } from "./generated/BenchmarkLadderStepDto.js";
export type { Breakdown } from "./generated/Breakdown.js";
export type { BreakdownOp } from "./generated/BreakdownOp.js";
export type { BreakdownStep } from "./generated/BreakdownStep.js";
export type { BreakthroughExtrasDto } from "./generated/BreakthroughExtrasDto.js";
export type { BreakthroughQuoteDto } from "./generated/BreakthroughQuoteDto.js";
export type { BuildPreflightDto } from "./generated/BuildPreflightDto.js";
export type { CharacterAmbitionDto } from "./generated/CharacterAmbitionDto.js";
export type { CharacterBiographyEventDto } from "./generated/CharacterBiographyEventDto.js";
export type { CharacterFateDto } from "./generated/CharacterFateDto.js";
export type { CharacterFateEdgeDto } from "./generated/CharacterFateEdgeDto.js";
export type { CharacterFatePerkDto } from "./generated/CharacterFatePerkDto.js";
export type { CharacterFinderRowDto } from "./generated/CharacterFinderRowDto.js";
export type { CharacterFinderSectDto } from "./generated/CharacterFinderSectDto.js";
export type { CharacterFinderView } from "./generated/CharacterFinderView.js";
export type { CharacterInteractDto } from "./generated/CharacterInteractDto.js";
export type { CharacterTieSummaryDto } from "./generated/CharacterTieSummaryDto.js";
export type { CharacterTribulationPreviewDto } from "./generated/CharacterTribulationPreviewDto.js";
export type { CharacterView } from "./generated/CharacterView.js";
export type { CodexAchievementDto } from "./generated/CodexAchievementDto.js";
export type { CodexEntryDto } from "./generated/CodexEntryDto.js";
export type { CodexStateView } from "./generated/CodexStateView.js";
export type { CombatBenchmarkView } from "./generated/CombatBenchmarkView.js";
export type { CombatDamageLayerDto } from "./generated/CombatDamageLayerDto.js";
export type { CombatSustainDto } from "./generated/CombatSustainDto.js";
export type { Command } from "./generated/Command.js";
export type { CongPhapSlotDto } from "./generated/CongPhapSlotDto.js";
export type { CraftOutcomeDto } from "./generated/CraftOutcomeDto.js";
export type { CrafterVenueQuoteDto } from "./generated/CrafterVenueQuoteDto.js";
export type { DaoBuildDeltaDto } from "./generated/DaoBuildDeltaDto.js";
export type { DaoClusterMasteryOptionDto } from "./generated/DaoClusterMasteryOptionDto.js";
export type { DaoDoClusterMasteryView } from "./generated/DaoDoClusterMasteryView.js";
export type { DaoDoNodeDetailView } from "./generated/DaoDoNodeDetailView.js";
export type { DaoDoTopologyView } from "./generated/DaoDoTopologyView.js";
export type { DaoDoView } from "./generated/DaoDoView.js";
export type { DaoMasteryPick } from "./generated/DaoMasteryPick.js";
export type { DaoMasterySlotDto } from "./generated/DaoMasterySlotDto.js";
export type { DaoNodeMasteryHintDto } from "./generated/DaoNodeMasteryHintDto.js";
export type { DaoPointBudgetDto } from "./generated/DaoPointBudgetDto.js";
export type { DaoPurityGrantDto } from "./generated/DaoPurityGrantDto.js";
export type { DaoPurityPreviewDto } from "./generated/DaoPurityPreviewDto.js";
export type { DaoScaledModDto } from "./generated/DaoScaledModDto.js";
export type { DaoSideTreeDto } from "./generated/DaoSideTreeDto.js";
export type { DaoSideTreeNodeDto } from "./generated/DaoSideTreeNodeDto.js";
export type { DaoWayGraphEdgeDto } from "./generated/DaoWayGraphEdgeDto.js";
export type { DaoWayGraphNodeDto } from "./generated/DaoWayGraphNodeDto.js";
export type { DaoWayGraphView } from "./generated/DaoWayGraphView.js";
export type { DaoWayOfferDto } from "./generated/DaoWayOfferDto.js";
export type { DaoWaySummaryDto } from "./generated/DaoWaySummaryDto.js";
export type { DiagramArtPoolDto } from "./generated/DiagramArtPoolDto.js";
export type { DiagramSlotDto } from "./generated/DiagramSlotDto.js";
export type { DiagramSummaryDto } from "./generated/DiagramSummaryDto.js";
export type { DiscoveryClueDto } from "./generated/DiscoveryClueDto.js";
export type { DivineCheckpointMetaDto } from "./generated/DivineCheckpointMetaDto.js";
export type { DynastyTenureDto } from "./generated/DynastyTenureDto.js";
export type { EconomyArbitrageRouteDto } from "./generated/EconomyArbitrageRouteDto.js";
export type { EconomyDetailView } from "./generated/EconomyDetailView.js";
export type { EconomyGoodSummaryDto } from "./generated/EconomyGoodSummaryDto.js";
export type { EconomyMarketSummaryDto } from "./generated/EconomyMarketSummaryDto.js";
export type { EconomyRegionalGoodQuoteDto } from "./generated/EconomyRegionalGoodQuoteDto.js";
export type { EconomySpreadDto } from "./generated/EconomySpreadDto.js";
export type { EquipSlotDto } from "./generated/EquipSlotDto.js";
export type { EraModifierDto } from "./generated/EraModifierDto.js";
export type { EraTimelineEntryDto } from "./generated/EraTimelineEntryDto.js";
export type { FightPlaybackView } from "./generated/FightPlaybackView.js";
export type { FighterLookDto } from "./generated/FighterLookDto.js";
export type { FocusBaselineDto } from "./generated/FocusBaselineDto.js";
export type { FormationBoardView } from "./generated/FormationBoardView.js";
export type { FormationSummaryDto } from "./generated/FormationSummaryDto.js";
export type { FrontendBlock } from "./generated/FrontendBlock.js";
export type { GodModeStateView } from "./generated/GodModeStateView.js";
export type { GreatPowerLegendDto } from "./generated/GreatPowerLegendDto.js";
export type { GreatProjectSummaryDto } from "./generated/GreatProjectSummaryDto.js";
export type { HeirCandidateDto } from "./generated/HeirCandidateDto.js";
export type { InsectColonyDto } from "./generated/InsectColonyDto.js";
export type { InteractFlagDto } from "./generated/InteractFlagDto.js";
export type { InteractOpenLoanDto } from "./generated/InteractOpenLoanDto.js";
export type { InteractVerbDto } from "./generated/InteractVerbDto.js";
export type { InventoryView } from "./generated/InventoryView.js";
export type { ItemCardDto } from "./generated/ItemCardDto.js";
export type { LedgerAnnualSeriesDto } from "./generated/LedgerAnnualSeriesDto.js";
export type { LegendLandmarkDto } from "./generated/LegendLandmarkDto.js";
export type { LegendLineageDto } from "./generated/LegendLineageDto.js";
export type { LegendPersonDto } from "./generated/LegendPersonDto.js";
export type { LegendRelicDto } from "./generated/LegendRelicDto.js";
export type { LegendWarDto } from "./generated/LegendWarDto.js";
export type { LogRowDto } from "./generated/LogRowDto.js";
export type { MapPlacePin } from "./generated/MapPlacePin.js";
export type { MapProvinceCell } from "./generated/MapProvinceCell.js";
export type { MapSnapshotView } from "./generated/MapSnapshotView.js";
export type { MapTravelerCluster } from "./generated/MapTravelerCluster.js";
export type { MarketClaimBoxItemDto } from "./generated/MarketClaimBoxItemDto.js";
export type { MarketPriceDto } from "./generated/MarketPriceDto.js";
export type { MarketShadowLotDto } from "./generated/MarketShadowLotDto.js";
export type { MarketShowcaseLotDto } from "./generated/MarketShowcaseLotDto.js";
export type { MarketView } from "./generated/MarketView.js";
export type { MetAcquaintanceDto } from "./generated/MetAcquaintanceDto.js";
export type { MissedCastDto } from "./generated/MissedCastDto.js";
export type { NewsRowDto } from "./generated/NewsRowDto.js";
export type { NewsRowMetaDto } from "./generated/NewsRowMetaDto.js";
export type { NewsView } from "./generated/NewsView.js";
export type { NextEvictDto } from "./generated/NextEvictDto.js";
export type { ObserverDashboardView } from "./generated/ObserverDashboardView.js";
export type { ObserverMilestoneDto } from "./generated/ObserverMilestoneDto.js";
export type { ObserverPauseEventDto } from "./generated/ObserverPauseEventDto.js";
export type { ObserverPausePacingMetaDto } from "./generated/ObserverPausePacingMetaDto.js";
export type { ObserverPriorHostDto } from "./generated/ObserverPriorHostDto.js";
export type { ObserverPulseEntryDto } from "./generated/ObserverPulseEntryDto.js";
export type { ObserverRefillCandidateDto } from "./generated/ObserverRefillCandidateDto.js";
export type { ObserverRippleLogEntryDto } from "./generated/ObserverRippleLogEntryDto.js";
export type { ObserverRunUntilStateDto } from "./generated/ObserverRunUntilStateDto.js";
export type { ObserverSpeedPacingDto } from "./generated/ObserverSpeedPacingDto.js";
export type { ObserverWatchEntryDto } from "./generated/ObserverWatchEntryDto.js";
export type { ObserverWatchlistItemDto } from "./generated/ObserverWatchlistItemDto.js";
export type { ObserverWatchlistRefillDto } from "./generated/ObserverWatchlistRefillDto.js";
export type { OpeningFlashpointDto } from "./generated/OpeningFlashpointDto.js";
export type { OriginOptionDto } from "./generated/OriginOptionDto.js";
export type { OutlinerEntry } from "./generated/OutlinerEntry.js";
export type { OutlinerPinDto } from "./generated/OutlinerPinDto.js";
export type { PastLifeDto } from "./generated/PastLifeDto.js";
export type { PendingBlockerDto } from "./generated/PendingBlockerDto.js";
export type { PendingChoiceDto } from "./generated/PendingChoiceDto.js";
export type { PendingModalPayload } from "./generated/PendingModalPayload.js";
export type { PendingModalView } from "./generated/PendingModalView.js";
export type { PerkOfferDto } from "./generated/PerkOfferDto.js";
export type { PhuBaoTierQuoteDto } from "./generated/PhuBaoTierQuoteDto.js";
export type { PlaceDetailView } from "./generated/PlaceDetailView.js";
export type { PlaceResidentSummaryDto } from "./generated/PlaceResidentSummaryDto.js";
export type { PlainArtEntryDto } from "./generated/PlainArtEntryDto.js";
export type { PlayerHudSummaryView } from "./generated/PlayerHudSummaryView.js";
export type { PreflightRootLockDto } from "./generated/PreflightRootLockDto.js";
export type { PreflightScopedMatchDto } from "./generated/PreflightScopedMatchDto.js";
export type { PreflightStanceClashDto } from "./generated/PreflightStanceClashDto.js";
export type { PreflightStrippedArtDto } from "./generated/PreflightStrippedArtDto.js";
export type { PrepChoiceDto } from "./generated/PrepChoiceDto.js";
export type { ProvinceBuildableDto } from "./generated/ProvinceBuildableDto.js";
export type { ProvinceBuildingDto } from "./generated/ProvinceBuildingDto.js";
export type { ProvinceDetailView } from "./generated/ProvinceDetailView.js";
export type { ProvinceGoodOutputDto } from "./generated/ProvinceGoodOutputDto.js";
export type { ProvinceIncomingTravelerDto } from "./generated/ProvinceIncomingTravelerDto.js";
export type { ProvinceListView } from "./generated/ProvinceListView.js";
export type { ProvincePlaceDto } from "./generated/ProvincePlaceDto.js";
export type { ProvinceRow } from "./generated/ProvinceRow.js";
export type { QuestBoardSlotDto } from "./generated/QuestBoardSlotDto.js";
export type { QuestBudgetBreakdownDto } from "./generated/QuestBudgetBreakdownDto.js";
export type { QuestRumorLeadDto } from "./generated/QuestRumorLeadDto.js";
export type { QuestStagePreviewDto } from "./generated/QuestStagePreviewDto.js";
export type { QuestStoryDto } from "./generated/QuestStoryDto.js";
export type { QuestSummaryDto } from "./generated/QuestSummaryDto.js";
export type { QuestWorldOutcomeDto } from "./generated/QuestWorldOutcomeDto.js";
export type { QuestsView } from "./generated/QuestsView.js";
export type { RankingRowDto } from "./generated/RankingRowDto.js";
export type { RankingsView } from "./generated/RankingsView.js";
export type { RefiningDetailView } from "./generated/RefiningDetailView.js";
export type { RefiningItemDto } from "./generated/RefiningItemDto.js";
export type { RefiningRecipeDto } from "./generated/RefiningRecipeDto.js";
export type { RefiningTierQuoteDto } from "./generated/RefiningTierQuoteDto.js";
export type { RelationshipsView } from "./generated/RelationshipsView.js";
export type { RelicProvenanceEventDto } from "./generated/RelicProvenanceEventDto.js";
export type { Reply as WireReply } from "./generated/Reply.js";
export type { RootOptionDto } from "./generated/RootOptionDto.js";
export type { SaveSlotDto } from "./generated/SaveSlotDto.js";
export type { SaveSlotsView } from "./generated/SaveSlotsView.js";
export type { SealableArtDto } from "./generated/SealableArtDto.js";
export type { SeclusionDigestDto } from "./generated/SeclusionDigestDto.js";
export type { SeclusionSeasonReceiptDto } from "./generated/SeclusionSeasonReceiptDto.js";
export type { SectHegemonyDto } from "./generated/SectHegemonyDto.js";
export type { SectJoinEligibilityDto } from "./generated/SectJoinEligibilityDto.js";
export type { SectLeverDto } from "./generated/SectLeverDto.js";
export type { SectMemberRowDto } from "./generated/SectMemberRowDto.js";
export type { SectShopItemDto } from "./generated/SectShopItemDto.js";
export type { SectTreasuryRowDto } from "./generated/SectTreasuryRowDto.js";
export type { SectView } from "./generated/SectView.js";
export type { SectWarDto } from "./generated/SectWarDto.js";
export type { SectWorkDto } from "./generated/SectWorkDto.js";
export type { SetBonusDto } from "./generated/SetBonusDto.js";
export type { SettingsPatch } from "./generated/SettingsPatch.js";
export type { SettingsView } from "./generated/SettingsView.js";
export type { StatSheetRowDto } from "./generated/StatSheetRowDto.js";
export type { StorySeedDto } from "./generated/StorySeedDto.js";
export type { StorytellerPresetDto } from "./generated/StorytellerPresetDto.js";
export type { SuccessionDetailView } from "./generated/SuccessionDetailView.js";
export type { SuppressedHealSourceDto } from "./generated/SuppressedHealSourceDto.js";
export type { TalismanDetailView } from "./generated/TalismanDetailView.js";
export type { TalismanItemDto } from "./generated/TalismanItemDto.js";
export type { TalismanPatternDto } from "./generated/TalismanPatternDto.js";
export type { TieRowDto } from "./generated/TieRowDto.js";
export type { TitleStateView } from "./generated/TitleStateView.js";
export type { TooltipView } from "./generated/TooltipView.js";
export type { TopSectSampleDto } from "./generated/TopSectSampleDto.js";
export type { TraitRowDto } from "./generated/TraitRowDto.js";
export type { TravelerFilter } from "./generated/TravelerFilter.js";
export type { TravelerScope } from "./generated/TravelerScope.js";
export type { TribulationDetailView } from "./generated/TribulationDetailView.js";
export type { TribulationRewardDto } from "./generated/TribulationRewardDto.js";
export type { TribulationWaveResultDto } from "./generated/TribulationWaveResultDto.js";
export type { TurnLoopReceiptDto } from "./generated/TurnLoopReceiptDto.js";
export type { TurnVerb } from "./generated/TurnVerb.js";
export type { U64Str } from "./generated/U64Str.js";
export type { ViewReq } from "./generated/ViewReq.js";
export type { WikiEntryDto } from "./generated/WikiEntryDto.js";
export type { WikiLinkDto } from "./generated/WikiLinkDto.js";
export type { WikiView } from "./generated/WikiView.js";
export type { WireError } from "./generated/WireError.js";
export type { WireRequest } from "./generated/WireRequest.js";
export type { WorldLegendsView } from "./generated/WorldLegendsView.js";
export type { WorldSummaryView } from "./generated/WorldSummaryView.js";

export type {
  AppInfo,
  ClientTransport,
  CommandEnvelope,
  GameClient,
  Locale,
  Reply,
  ReplyErr,
  ReplyOk,
  SimError,
  SteamStatus,
  StepReply,
  StepReplyOk,
} from "./client.js";
