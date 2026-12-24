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

export type { AudioCue } from "./generated/AudioCue.js";
export type { AuctionSummaryDto } from "./generated/AuctionSummaryDto.js";
export type { AutoPauseConfig } from "./generated/AutoPauseConfig.js";
export type { Breakdown } from "./generated/Breakdown.js";
export type { BreakdownOp } from "./generated/BreakdownOp.js";
export type { BreakdownStep } from "./generated/BreakdownStep.js";
export type { CharacterTieSummaryDto } from "./generated/CharacterTieSummaryDto.js";
export type { CharacterView } from "./generated/CharacterView.js";
export type { Command } from "./generated/Command.js";
export type { CongPhapSlotDto } from "./generated/CongPhapSlotDto.js";
export type { DaoBuildDeltaDto } from "./generated/DaoBuildDeltaDto.js";
export type { DaoDoTopologyView } from "./generated/DaoDoTopologyView.js";
export type { DaoDoView } from "./generated/DaoDoView.js";
export type { DaoMasterySlotDto } from "./generated/DaoMasterySlotDto.js";
export type { DaoPointBudgetDto } from "./generated/DaoPointBudgetDto.js";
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
export type { EquipSlotDto } from "./generated/EquipSlotDto.js";
export type { FightPlaybackView } from "./generated/FightPlaybackView.js";
export type { FighterLookDto } from "./generated/FighterLookDto.js";
export type { FormationBoardView } from "./generated/FormationBoardView.js";
export type { FormationSummaryDto } from "./generated/FormationSummaryDto.js";
export type { FrontendBlock } from "./generated/FrontendBlock.js";
export type { GreatProjectSummaryDto } from "./generated/GreatProjectSummaryDto.js";
export type { InventoryView } from "./generated/InventoryView.js";
export type { ItemCardDto } from "./generated/ItemCardDto.js";
export type { LogRowDto } from "./generated/LogRowDto.js";
export type { MapPlacePin } from "./generated/MapPlacePin.js";
export type { MapProvinceCell } from "./generated/MapProvinceCell.js";
export type { MapSnapshotView } from "./generated/MapSnapshotView.js";
export type { MapTravelerCluster } from "./generated/MapTravelerCluster.js";
export type { MarketPriceDto } from "./generated/MarketPriceDto.js";
export type { MarketShowcaseLotDto } from "./generated/MarketShowcaseLotDto.js";
export type { MarketView } from "./generated/MarketView.js";
export type { MissedCastDto } from "./generated/MissedCastDto.js";
export type { NewsRowDto } from "./generated/NewsRowDto.js";
export type { NewsView } from "./generated/NewsView.js";
export type { OutlinerEntry } from "./generated/OutlinerEntry.js";
export type { PendingBlockerDto } from "./generated/PendingBlockerDto.js";
export type { ProvinceBuildingDto } from "./generated/ProvinceBuildingDto.js";
export type { ProvinceDetailView } from "./generated/ProvinceDetailView.js";
export type { ProvinceListView } from "./generated/ProvinceListView.js";
export type { ProvincePlaceDto } from "./generated/ProvincePlaceDto.js";
export type { ProvinceRow } from "./generated/ProvinceRow.js";
export type { QuestBoardSlotDto } from "./generated/QuestBoardSlotDto.js";
export type { QuestSummaryDto } from "./generated/QuestSummaryDto.js";
export type { QuestsView } from "./generated/QuestsView.js";
export type { RankingRowDto } from "./generated/RankingRowDto.js";
export type { RankingsView } from "./generated/RankingsView.js";
export type { RelationshipsView } from "./generated/RelationshipsView.js";
export type { Reply as WireReply } from "./generated/Reply.js";
export type { SectLeverDto } from "./generated/SectLeverDto.js";
export type { SectMemberRowDto } from "./generated/SectMemberRowDto.js";
export type { SectView } from "./generated/SectView.js";
export type { SectWarDto } from "./generated/SectWarDto.js";
export type { SectWorkDto } from "./generated/SectWorkDto.js";
export type { SetBonusDto } from "./generated/SetBonusDto.js";
export type { SettingsPatch } from "./generated/SettingsPatch.js";
export type { SettingsView } from "./generated/SettingsView.js";
export type { StatSheetRowDto } from "./generated/StatSheetRowDto.js";
export type { TieRowDto } from "./generated/TieRowDto.js";
export type { TooltipView } from "./generated/TooltipView.js";
export type { TraitRowDto } from "./generated/TraitRowDto.js";
export type { TravelerFilter } from "./generated/TravelerFilter.js";
export type { TravelerScope } from "./generated/TravelerScope.js";
export type { TurnVerb } from "./generated/TurnVerb.js";
export type { U64Str } from "./generated/U64Str.js";
export type { ViewReq } from "./generated/ViewReq.js";
export type { WikiEntryDto } from "./generated/WikiEntryDto.js";
export type { WikiView } from "./generated/WikiView.js";
export type { WireError } from "./generated/WireError.js";
export type { WireRequest } from "./generated/WireRequest.js";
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
  SimPortRequest,
  SimPortResponse,
  SteamStatus,
  StepReply,
  StepReplyOk,
} from "./client.js";
