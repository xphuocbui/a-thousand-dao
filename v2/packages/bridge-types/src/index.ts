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

export type {
  AudioCue,
} from "./generated/AudioCue.js";
export type { AutoPauseConfig } from "./generated/AutoPauseConfig.js";
export type { Breakdown } from "./generated/Breakdown.js";
export type { BreakdownOp } from "./generated/BreakdownOp.js";
export type { BreakdownStep } from "./generated/BreakdownStep.js";
export type { Command } from "./generated/Command.js";
export type { FrontendBlock } from "./generated/FrontendBlock.js";
export type { MapPlacePin } from "./generated/MapPlacePin.js";
export type { MapProvinceCell } from "./generated/MapProvinceCell.js";
export type { MapSnapshotView } from "./generated/MapSnapshotView.js";
export type { MapTravelerCluster } from "./generated/MapTravelerCluster.js";
export type { OutlinerEntry } from "./generated/OutlinerEntry.js";
export type { ProvinceListView } from "./generated/ProvinceListView.js";
export type { ProvinceRow } from "./generated/ProvinceRow.js";
export type { Reply as WireReply } from "./generated/Reply.js";
export type { SettingsPatch } from "./generated/SettingsPatch.js";
export type { SettingsView } from "./generated/SettingsView.js";
export type { TooltipView } from "./generated/TooltipView.js";
export type { TravelerFilter } from "./generated/TravelerFilter.js";
export type { TravelerScope } from "./generated/TravelerScope.js";
export type { U64Str } from "./generated/U64Str.js";
export type { ViewReq } from "./generated/ViewReq.js";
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
