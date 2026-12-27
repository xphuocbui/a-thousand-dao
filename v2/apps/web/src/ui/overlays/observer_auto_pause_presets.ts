/**
 * Canonical 17-trigger Observer Auto-Pause presets and trigger catalog matching
 * `assets/data/observer_mode.json` (`IC-W16-M1-05`, `RC16-8A-P1-03`).
 *
 * Named exports only so `overlay_registry.ts` skips this module.
 */

import type { AutoPauseConfig } from "@ttd/bridge-types";

export type AutoPausePresetId = "quiet" | "story" | "everything" | "custom";
export type NamedAutoPausePresetId = "quiet" | "story" | "everything";

export type AutoPauseTriggerKey = Exclude<keyof AutoPauseConfig, "preset" | "spoiler_safe_duels">;

export interface AutoPauseTriggerDef {
  readonly key: AutoPauseTriggerKey;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

/** All 17 canonical `observer_auto_pause` boolean triggers in priority order. */
export const OBSERVER_AUTO_PAUSE_TRIGGERS: readonly AutoPauseTriggerDef[] = [
  { key: "watched_npc_death", en: "Watched cultivator death", vi: "Tu sĩ theo dõi tử vong", zh: "关注修士陨落" },
  { key: "watched_npc_duel", en: "Watched cultivator duel", vi: "Tu sĩ theo dõi đấu pháp", zh: "关注修士斗法" },
  { key: "world_realm_ascension_hoa_than_plus", en: "Deity Transformation+ ascension", vi: "Đột phá Hóa Thần trở lên", zh: "化神及以上飞升破境" },
  { key: "watched_sect_war_or_treaty", en: "Watched sect war or treaty", vi: "Chiến sự hoặc hòa ước tông môn", zh: "关注宗门战事或盟约" },
  { key: "watched_sect_succession_or_rebellion", en: "Watched sect succession / rebellion", vi: "Kế vị hoặc phản loạn tông môn", zh: "关注宗门更迭或叛乱" },
  { key: "world_catastrophe_or_cycle", en: "World catastrophe or cycle", vi: "Đại kiếp hoặc chu kỳ thế giới", zh: "天地大劫或世界周期" },
  { key: "watched_betrayal", en: "Watched betrayal", vi: "Phản bội của mục tiêu theo dõi", zh: "关注目标背叛" },
  { key: "watched_npc_arc_climax", en: "Watched arc climax", vi: "Cao trào tuyến truyện theo dõi", zh: "关注剧情线高潮" },
  { key: "watched_milestone", en: "Watched cultivator milestone", vi: "Cột mốc nhân vật theo dõi", zh: "关注修士里程碑" },
  { key: "watched_npc_realm_breakthrough", en: "Watched realm breakthrough", vi: "Tu sĩ theo dõi đột phá cảnh giới", zh: "关注修士境界突破" },
  { key: "watched_npc_major_bond", en: "Watched major bond", vi: "Nhân duyên lớn của mục tiêu", zh: "关注目标重大羁绊" },
  { key: "watched_arc_stage_advance", en: "Watched arc stage advance", vi: "Tiến triển giai đoạn biến cố", zh: "关注剧情线阶段推进" },
  { key: "world_artifact_forged_or_claimed", en: "World artifact forged / claimed", vi: "Chí bảo xuất thế hoặc đổi chủ", zh: "古宝锻成或易主" },
  { key: "world_era_change", en: "World era omen / change", vi: "Biến chuyển kỷ nguyên thế giới", zh: "世界纪元异象更迭" },
  { key: "run_until_target_reached", en: "Run-Until target reached", vi: "Đạt mục tiêu Chạy tới khi...", zh: "触发运行至目标" },
  { key: "era_shift", en: "Dynamic era shift", vi: "Chuyển dịch kỷ nguyên động", zh: "动态纪元转换" },
  { key: "great_power_shift", en: "Great power hegemony shift", vi: "Chuyển giao bá quyền đại tông", zh: "顶尖势力霸权更替" },
];

type TriggerFlags = Readonly<Record<AutoPauseTriggerKey, boolean>>;

/** Exact 17-flag presets synchronized 1:1 with `assets/data/observer_mode.json:presets`. */
export const OBSERVER_AUTO_PAUSE_PRESETS: Readonly<Record<NamedAutoPausePresetId, TriggerFlags>> = {
  story: {
    watched_npc_death: true,
    watched_npc_duel: true,
    world_realm_ascension_hoa_than_plus: true,
    watched_sect_war_or_treaty: true,
    watched_sect_succession_or_rebellion: true,
    world_catastrophe_or_cycle: false,
    watched_betrayal: true,
    watched_npc_arc_climax: true,
    watched_milestone: true,
    watched_npc_realm_breakthrough: true,
    watched_npc_major_bond: false,
    watched_arc_stage_advance: false,
    world_artifact_forged_or_claimed: false,
    world_era_change: true,
    run_until_target_reached: true,
    era_shift: true,
    great_power_shift: true,
  },
  quiet: {
    watched_npc_death: true,
    watched_npc_duel: false,
    world_realm_ascension_hoa_than_plus: true,
    watched_sect_war_or_treaty: false,
    watched_sect_succession_or_rebellion: false,
    world_catastrophe_or_cycle: true,
    watched_betrayal: false,
    watched_npc_arc_climax: false,
    watched_milestone: false,
    watched_npc_realm_breakthrough: false,
    watched_npc_major_bond: false,
    watched_arc_stage_advance: false,
    world_artifact_forged_or_claimed: false,
    world_era_change: false,
    run_until_target_reached: true,
    era_shift: true,
    great_power_shift: false,
  },
  everything: {
    watched_npc_death: true,
    watched_npc_duel: true,
    world_realm_ascension_hoa_than_plus: true,
    watched_sect_war_or_treaty: true,
    watched_sect_succession_or_rebellion: true,
    world_catastrophe_or_cycle: true,
    watched_betrayal: true,
    watched_npc_arc_climax: true,
    watched_milestone: true,
    watched_npc_realm_breakthrough: true,
    watched_npc_major_bond: true,
    watched_arc_stage_advance: true,
    world_artifact_forged_or_claimed: true,
    world_era_change: true,
    run_until_target_reached: true,
    era_shift: true,
    great_power_shift: true,
  },
};

/** Applies a named 17-flag preset onto an `AutoPauseConfig`, preserving `spoiler_safe_duels`. */
export function applyAutoPausePreset(
  prev: AutoPauseConfig,
  preset: NamedAutoPausePresetId,
): AutoPauseConfig {
  return {
    ...prev,
    ...OBSERVER_AUTO_PAUSE_PRESETS[preset],
    preset,
  };
}

/** Toggles a single auto-pause trigger boolean and switches `preset` to `"custom"`. */
export function toggleAutoPauseTrigger(
  prev: AutoPauseConfig,
  key: AutoPauseTriggerKey,
  enabled: boolean,
): AutoPauseConfig {
  return {
    ...prev,
    [key]: enabled,
    preset: "custom",
  };
}
