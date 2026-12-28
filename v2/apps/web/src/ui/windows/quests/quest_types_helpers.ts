/**
 * Extended DTO contracts and pure calculation helpers for Quests (`quests/`).
 * Strictly zero raw color literals, zero untyped casts.
 */

import type { QuestBoardSlotDto, QuestSummaryDto, QuestsView } from "@ttd/bridge-types";
import { uiText, type UiLang } from "../../components/index.js";

/** Shared seasons-per-year constant for quest deadlines (RC508-P2-40). */
export const SEASONS_PER_YEAR = 4;

export interface QuestStagePreviewDto {
  readonly index?: number;
  readonly title?: string;
  readonly objective?: string;
  readonly kind?: string;
  readonly pay_lt?: number | null;
}

export interface QuestWorldOutcomeDto {
  readonly label: string;
  readonly value: string;
  readonly tone?: string | null;
}

export interface QuestBudgetBreakdownDto {
  readonly stage_pays?: readonly number[] | null;
  readonly final_pay?: number | null;
  readonly cash_max?: number | null;
  readonly deliver_max?: number | null;
  readonly s_plan?: number | null;
}

export interface ExtendedQuestSummaryDto extends QuestSummaryDto {
  readonly reward_lt?: number | null;
  readonly renown_bonus?: number | null;
  readonly sect_contrib_bonus?: number | null;
  readonly realm_index?: number | null;
  readonly on_site?: boolean | null;
  readonly travel_seasons?: number | null;
  readonly chain_id?: string | null;
  readonly last_event?: string | null;
  readonly budget_left?: number | null;
  readonly items_left?: number | null;
  readonly timeout_left?: number | null;
}

export interface ExtendedQuestBoardSlotDto extends Omit<QuestBoardSlotDto, "board_name" | "is_local" | "world_outcomes" | "budget_breakdown"> {
  readonly board_name?: string;
  readonly is_local?: boolean;
  readonly deadline_season?: number | null;
  readonly travel_seasons?: number | null;
  readonly realm_index?: number | null;
  readonly source_fact?: string | null;
  readonly stake_text?: string | null;
  readonly offer_text?: string | null;
  readonly adversary_name?: string | null;
  readonly world_outcomes?: readonly QuestWorldOutcomeDto[] | null;
  readonly stage1_detail?: string | null;
  readonly lasting_gain_notice?: string | null;
  readonly budget_breakdown?: QuestBudgetBreakdownDto | null;
  readonly renown_bonus?: number | null;
  readonly sect_contrib_bonus?: number | null;
}

export interface QuestStoryDto {
  readonly story_id: string;
  readonly title: string;
  readonly status?: string | null;
  readonly stage?: string | null;
  readonly last_event?: string | null;
  readonly budget_left?: number | null;
  readonly items_left?: number | null;
  readonly timeout_left?: number | null;
  readonly target_place_id?: string | null;
}

export interface QuestRumorLeadDto {
  readonly id: string;
  readonly title: string;
  readonly region_name?: string | null;
  readonly place_id?: string | null;
  readonly source?: string | null;
  readonly summary?: string | null;
}

export type ExtendedQuestsView = Omit<QuestsView, "active_quests" | "board_offers" | "stories" | "rumor_leads"> & {
  readonly active_quests: readonly ExtendedQuestSummaryDto[];
  readonly board_offers: readonly ExtendedQuestBoardSlotDto[];
  readonly stories?: readonly QuestStoryDto[] | null;
  readonly rumor_leads?: readonly QuestRumorLeadDto[] | null;
  readonly gain_total_w?: number | null;
  readonly gain_cap_w?: number | null;
};

/** Derives real active Story Chain rows from streamed `stories` or multi-stage quest chains. */
export function resolveActiveStories(
  data: ExtendedQuestsView | null,
  currentAbsSeason: number | null,
): readonly QuestStoryDto[] {
  if (data === null) return [];
  if (Array.isArray(data.stories) && data.stories.length > 0) return data.stories;
  return data.active_quests
    .filter((q) => {
      const hasChain = Boolean(q.chain_id && q.chain_id.trim().length > 0);
      const isMulti = (q.total_stages ?? 0) >= 2;
      const isStoryKind = (q.current_stage_kind ?? "").toLowerCase().includes("story");
      return hasChain || isMulti || isStoryKind;
    })
    .map((q) => ({
      story_id: q.chain_id ?? q.quest_id,
      title: q.title,
      status: q.status,
      stage: q.stage,
      last_event: q.last_event ?? q.objective,
      budget_left: q.budget_left ?? q.reward_lt ?? null,
      items_left: q.items_left ?? null,
      timeout_left:
        q.timeout_left ??
        (q.deadline_season !== null && currentAbsSeason !== null ? Math.max(0, q.deadline_season - currentAbsSeason) : null),
      target_place_id: q.target_place_id ?? null,
    }));
}

/** Derives regional rumor leads from streamed `rumor_leads` or remote postings. */
export function resolveRumorLeads(
  data: ExtendedQuestsView | null,
  playerLoc: string | null,
): readonly QuestRumorLeadDto[] {
  if (data === null) return [];
  if (Array.isArray(data.rumor_leads) && data.rumor_leads.length > 0) return data.rumor_leads;
  return data.board_offers
    .filter((o) => o.is_local === false || (playerLoc !== null && o.board_id !== playerLoc && o.board_id !== "offered"))
    .slice(0, 6)
    .map((o) => ({
      id: `${o.board_id}:${o.offer_id}`,
      title: o.title,
      region_name: o.board_name ?? o.board_id,
      place_id: /^(?:l)\d+$/i.test((o.board_id.split(":")[0] ?? "")) ? (o.board_id.split(":")[0] ?? null) : null,
      source: o.kind,
      summary: o.source_fact ?? o.offer_text ?? null,
    }));
}

/** Travel-aware deadline slack evaluation matching `quests_window.gd`. */
export function computeQuestSlack(
  deadlineSeason: number | null | undefined,
  currentAbsSeason: number | null,
  travelSeasons: number | null | undefined,
): { readonly state: "ok" | "tight" | "unreachable" | "none"; readonly slack: number | null } {
  if (deadlineSeason === null || deadlineSeason === undefined || currentAbsSeason === null) {
    return { state: "none", slack: null };
  }
  const left = deadlineSeason - currentAbsSeason;
  const travel = typeof travelSeasons === "number" && Number.isFinite(travelSeasons) ? Math.max(0, travelSeasons) : 0;
  const slack = left - travel;
  if (slack < 0) return { state: "unreachable", slack };
  if (slack <= 1) return { state: "tight", slack };
  return { state: "ok", slack };
}

/** Formats `BudgetBreakdown` tooltip copy for offer/board cards. */
export function buildBudgetBreakdownText(offer: ExtendedQuestBoardSlotDto, lang: UiLang): string {
  const b = offer.budget_breakdown;
  const lines: string[] = [];
  if (b?.stage_pays && b.stage_pays.length > 0) {
    lines.push(`${uiText(lang, "Stage pays", "Thù lao từng bước", "分阶段报酬")}: ${b.stage_pays.map((p) => `${Math.round(p)} LT`).join(" + ")}`);
  }
  if (typeof b?.final_pay === "number") {
    lines.push(`${uiText(lang, "Final pay", "Thưởng hoàn tất", "结案报酬")}: ${Math.round(b.final_pay)} LT`);
  }
  if (typeof b?.cash_max === "number") {
    lines.push(`${uiText(lang, "Cash cap", "Trần linh thạch", "灵石上限")}: ${Math.round(b.cash_max)} LT`);
  }
  if (typeof b?.deliver_max === "number") {
    lines.push(`${uiText(lang, "Deliver cap", "Trần giao nộp", "交付上限")}: ${Math.round(b.deliver_max)} LT`);
  }
  if (typeof b?.s_plan === "number") {
    lines.push(`${uiText(lang, "Planned seasons (S_plan)", "Số mùa dự tính", "预计季数")}: ${b.s_plan}`);
  }
  if (lines.length === 0) {
    lines.push(`${uiText(lang, "Listed reward", "Thù lao niêm yết", "悬赏报酬")}: ${Math.round(offer.reward_lt)} LT`);
  }
  return lines.join("\n");
}
