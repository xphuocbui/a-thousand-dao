/**
 * v1-framed Quest Journal & Commission Board cards (`V16` Q-05).
 *
 * Renders `44x44` dark-wood brass emblem sockets, `0.06` Bagua watermark,
 * dark lacquer brass reward pills, `6px` progress gauges, recessed `CurrentStageWell`,
 * demoted cinnabar-outline `Abandon` controls, and framed offer/board dossiers.
 */

import { useState } from "react";
import type { QuestBoardSlotDto, QuestSummaryDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  RichMarkupText,
  SpiritStoneAmount,
  formatSeason,
  humanizeSlug,
  navigateToWindow,
  resolveItemIcon,
  resolvePlaceArt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";

/** Shared seasons-per-year constant for quest deadlines (RC508-P2-40). */
export const SEASONS_PER_YEAR = 4;

export type ExtendedQuestBoardSlotDto = QuestBoardSlotDto & {
  readonly board_name?: string;
  readonly is_local?: boolean;
};

function stageProgressPct(quest: QuestSummaryDto): number {
  if (typeof quest.progress_pct === "number" && Number.isFinite(quest.progress_pct)) {
    return Math.max(0, Math.min(100, quest.progress_pct));
  }
  const s = quest.status.toLowerCase();
  if (s === "completed" || s === "done" || s === "delivered" || s === "finished" || s === "ready" || s === "turn_in") {
    return 100;
  }
  const numMatch = /(\d+)\s*\/\s*(\d+)/.exec(quest.stage);
  if (numMatch !== null) {
    const cur = Number.parseInt(numMatch[1] ?? "0", 10);
    const max = Number.parseInt(numMatch[2] ?? "1", 10);
    if (max > 0) return Math.max(0, Math.min(100, (cur / max) * 100));
  }
  if (typeof quest.total_stages === "number" && quest.total_stages > 0) {
    const curStage = Number.parseInt(quest.stage, 10);
    if (Number.isFinite(curStage) && curStage >= 0) {
      return Math.max(0, Math.min(100, (curStage / quest.total_stages) * 100));
    }
  }
  return 0;
}

function formatBoardLabel(offer: ExtendedQuestBoardSlotDto, lang: UiLang): string {
  if (offer.board_name !== undefined && offer.board_name.trim().length > 0) {
    return offer.board_name.trim();
  }
  const raw = offer.board_id.trim();
  const base = (raw.split(":")[0] ?? raw).trim();
  if (/^s\d+$/i.test(base)) {
    return uiText(lang, `Sect Board (${base.toUpperCase()})`, `Bảng Tông (${base.toUpperCase()})`, `宗门榜（${base.toUpperCase()}）`);
  }
  if (/^l\d+$/i.test(base)) {
    return uiText(lang, `Local Board (${base.toUpperCase()})`, `Bảng Địa Phương (${base.toUpperCase()})`, `地方榜（${base.toUpperCase()}）`);
  }
  if (/^v\d+$/i.test(base)) {
    return uiText(lang, `Province Board (${base.toUpperCase()})`, `Bảng Châu (${base.toUpperCase()})`, `州府榜（${base.toUpperCase()}）`);
  }
  return humanizeSlug(raw);
}

function isFailedQuestStatus(status: string): boolean {
  const s = status.toLowerCase();
  return s === "failed" || s === "expired" || s === "abandoned";
}

function isCompletedQuestStatus(status: string): boolean {
  const s = status.toLowerCase();
  return s === "completed" || s === "done" || s === "delivered" || s === "finished";
}

function formatDeadline(absSeason: number, lang: UiLang): string {
  const year = Math.floor(absSeason / SEASONS_PER_YEAR);
  const season = ((absSeason % SEASONS_PER_YEAR) + SEASONS_PER_YEAR) % SEASONS_PER_YEAR;
  return `Y${year} ${formatSeason(season, lang)}`;
}

export interface ActiveQuestCardProps {
  readonly quest: QuestSummaryDto;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly currentAbsSeason?: number | null;
  readonly onAdvance?: (questId: string) => void;
  readonly onMission?: (questId: string) => void;
  readonly onDeliver: (questId: string) => void;
  readonly onAbandon: (questId: string) => void;
}

/** Resolves the step action for an active quest from `QuestSummaryDto.current_stage_kind` (`RC8C-P1-06`). */
export function resolveQuestStepAction(quest: Pick<QuestSummaryDto, "current_stage_kind">): "mission" | "stage" {
  return (quest.current_stage_kind ?? "").trim().toLowerCase() === "mission" ? "mission" : "stage";
}

export function ActiveQuestCard({
  quest,
  lang,
  busy,
  currentAbsSeason = null,
  onAdvance,
  onMission,
  onDeliver,
  onAbandon,
}: ActiveQuestCardProps) {
  const [confirmAbandon, setConfirmAbandon] = useState(false);
  const pct = stageProgressPct(quest);
  const failed = isFailedQuestStatus(quest.status);
  const completed = isCompletedQuestStatus(quest.status);
  const archived = completed || failed;
  const stageKind = (quest.current_stage_kind ?? "").trim().toLowerCase();
  const isMissionStage = resolveQuestStepAction(quest) === "mission";
  const isDeliverStage = stageKind === "deliver" || stageKind === "turn_in";
  const seasonsRemaining =
    quest.deadline_season !== null && currentAbsSeason !== null
      ? quest.deadline_season - currentAbsSeason
      : null;
  const urgent = !archived && seasonsRemaining !== null && seasonsRemaining <= 2;
  const placeFromObj = /\[\[(l\d+)(?:\||\]\])/i.exec(quest.objective)?.[1] ?? null;
  const provFromObj = /\[\[(v\d+)(?:\||\]\])/i.exec(quest.objective)?.[1] ?? null;
  const targetPlaceId = quest.target_place_id ?? placeFromObj;
  const targetProvinceId = quest.target_province_id ?? provFromObj;
  const hasLocateTarget = targetPlaceId !== null || targetProvinceId !== null;
  const hasPlaceVista = targetPlaceId !== null && targetPlaceId.length > 0;
  const statusPillClass =
    failed || urgent ? "ttd-quest-pill ttd-quest-pill-urgent" : completed ? "ttd-quest-pill ttd-quest-pill-done" : "ttd-quest-pill";
  const gaugeFillClass =
    failed || urgent
      ? "ttd-quest-gauge-fill ttd-quest-gauge-fill-urgent"
      : completed
        ? "ttd-quest-gauge-fill ttd-quest-gauge-fill-done"
        : "ttd-quest-gauge-fill";

  const questCardTip = createTooltipTriggerProps<HTMLElement>({
    entityKey: `ui:quest:${quest.quest_id}`,
    inlineFallback: buildInlineTooltip(
      `ui:quest:${quest.quest_id}`,
      quest.title,
      `${uiText(lang, "Stage", "Giai đoạn", "阶段")} ${quest.stage} · ${humanizeSlug(quest.status)} (${pct.toFixed(0)}%)`,
      quest.deadline_season !== null ? `${uiText(lang, "Due", "Hạn", "截止")}: ${formatDeadline(quest.deadline_season, lang)}` : null,
    ),
  });

  return (
    <article
      className={`ttd-quest-card${failed || urgent ? " ttd-quest-card-urgent" : ""}`}
      data-testid={`quest-card-${quest.quest_id}`}
      tabIndex={0}
      {...questCardTip}
    >
      <div className="ttd-quest-card-watermark" aria-hidden="true" />
      <div style={{ display: "flex", gap: 9, alignItems: "flex-start", position: "relative" }}>
        <div className="ttd-quest-socket">
          <img
            src={hasPlaceVista ? resolvePlaceArt(targetPlaceId, quest.title, null) : "/assets/icons/ui/win_quests.png"}
            alt={quest.title}
            style={
              hasPlaceVista
                ? { width: "100%", height: "100%", objectFit: "cover", display: "block" }
                : { width: 30, height: 30, objectFit: "contain", display: "block" }
            }
          />
        </div>
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start", gap: 6, flexWrap: "wrap" }}>
            <strong style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-small)" }}>
              {quest.title}
            </strong>
            <div style={{ display: "inline-flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
              <span className="ttd-quest-pill">
                <img src="/assets/icons/ui/badge_star_dao.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                {uiText(lang, "Stage", "Giai đoạn", "阶段")} {quest.stage}
                {typeof quest.total_stages === "number" && quest.total_stages > 0 && !quest.stage.includes("/")
                  ? `/${quest.total_stages}`
                  : ""}
              </span>
              <span className={statusPillClass}>{humanizeSlug(quest.status)}</span>
            </div>
          </div>

          <div className="ttd-quest-stage-well">
            {quest.objective.length > 0 && (
              <div style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-compact)", lineHeight: 1.4 }}>
                <RichMarkupText markup={quest.objective} />
              </div>
            )}
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
              <span>
                {uiText(lang, "Progress", "Tiến độ", "进度")}: <strong style={{ color: "var(--ttd-ink-dark)" }}>{pct.toFixed(0)}%</strong>
              </span>
              {quest.deadline_season !== null && (
                <span style={{ display: "inline-flex", alignItems: "center", gap: 3, color: urgent ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-gilt)", fontWeight: 700 }}>
                  <img src="/assets/icons/ui/badge_warn_brass.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                  {uiText(lang, "Due", "Hạn", "截止")}: {formatDeadline(quest.deadline_season, lang)}
                </span>
              )}
            </div>
            <div className="ttd-quest-gauge">
              <div className={gaugeFillClass} style={{ width: `${pct.toFixed(0)}%` }} />
            </div>
          </div>
        </div>
      </div>

      {!archived && (
        <div style={{ ...FILTER_ROW_STYLE, position: "relative" }}>
          {isMissionStage && onMission !== undefined ? (
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busy}
              title={uiText(
                lang,
                "Spend 1 season working this mission stage.",
                "Tốn 1 mùa để thực hiện giai đoạn nhiệm vụ này.",
                "消耗 1 季执行此任务阶段。",
              )}
              data-testid={`btn-quest-mission-${quest.quest_id}`}
              onClick={() => onMission(quest.quest_id)}
            >
              {uiText(lang, "Work Mission (1 season)", "Làm nhiệm vụ (1 mùa)", "执行任务 (1季)")}
            </button>
          ) : (
            onAdvance !== undefined && (
              <button
                type="button"
                className="ttd-wood-btn"
                disabled={busy || isDeliverStage}
                title={
                  isDeliverStage
                    ? uiText(
                        lang,
                        "Current stage is ready for delivery — use Deliver instead.",
                        "Giai đoạn hiện tại đã sẵn sàng giao nộp — hãy bấm Giao nộp.",
                        "当前阶段可直接交付——请点击交付。",
                      )
                    : uiText(
                        lang,
                        "Advance the active quest stage once its objective is met.",
                        "Cập nhật tiến độ giai đoạn khi đã đạt điều kiện.",
                        "满足当前阶段条件后推进任务进度。",
                      )
                }
                data-testid={`btn-quest-stage-${quest.quest_id}`}
                onClick={() => onAdvance(quest.quest_id)}
              >
                {uiText(lang, "Advance", "Tiến độ", "推进")}
              </button>
            )
          )}
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busy}
            data-testid={`btn-quest-deliver-${quest.quest_id}`}
            onClick={() => onDeliver(quest.quest_id)}
          >
            <img src="/assets/icons/ui/badge_verdict_yes.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain", marginRight: 3 }} />
            {uiText(lang, "Deliver", "Giao nộp", "交付")}
          </button>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={!hasLocateTarget}
            title={!hasLocateTarget ? uiText(lang, "No target place recorded for this quest.", "Nhiệm vụ này không gắn địa điểm cụ thể.", "此任务未指定目标地点。") : undefined}
            onClick={() => {
              if (targetPlaceId !== null) navigateToWindow("places", targetPlaceId);
              else if (targetProvinceId !== null) navigateToWindow("provinces", targetProvinceId);
            }}
          >
            <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
            {uiText(lang, "Locate", "Vị trí", "定位")}
          </button>
          {confirmAbandon ? (
            <>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busy}
                data-testid={`btn-quest-confirm-abandon-${quest.quest_id}`}
                onClick={() => {
                  setConfirmAbandon(false);
                  onAbandon(quest.quest_id);
                }}
                style={{ marginLeft: "auto" }}
              >
                {uiText(lang, "Confirm Abandon", "Xác nhận hủy", "确认放弃")}
              </button>
              <button type="button" className="ttd-wood-btn" disabled={busy} onClick={() => setConfirmAbandon(false)}>
                {uiText(lang, "Cancel", "Giữ lại", "取消")}
              </button>
            </>
          ) : (
            <button
              type="button"
              className="ttd-quest-abandon-btn"
              disabled={busy}
              data-testid={`btn-quest-abandon-${quest.quest_id}`}
              onClick={() => setConfirmAbandon(true)}
            >
              {uiText(lang, "Abandon", "Hủy", "放弃")}
            </button>
          )}
        </div>
      )}
    </article>
  );
}

export interface QuestBoardCardProps {
  readonly offer: ExtendedQuestBoardSlotDto;
  readonly isLocal: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onAccept: (offerId: string) => void;
}

export function QuestBoardCard({
  offer,
  isLocal,
  lang,
  busy,
  onAccept,
}: QuestBoardCardProps) {
  const rewardIcon = resolveItemIcon(offer.kind, offer.kind, null, offer.reward_lt >= 300 ? 3 : 1);
  const boardLabel = formatBoardLabel(offer, lang);
  const boardTarget = offer.board_id.split(":")[0] ?? offer.board_id;
  const canLocateBoard = /^(?:s|l|v)\d+$/i.test(boardTarget);

  const offerTip = createTooltipTriggerProps<HTMLElement>({
    entityKey: `ui:quest-offer:${offer.board_id}:${offer.offer_id}`,
    inlineFallback: buildInlineTooltip(
      `ui:quest-offer:${offer.board_id}:${offer.offer_id}`,
      offer.title,
      `${humanizeSlug(offer.kind)} · ${boardLabel}\n${uiText(lang, "Reward", "Phần thưởng", "报酬")}: ${Math.round(offer.reward_lt)} LT`,
      isLocal ? uiText(lang, "Available here", "Có thể nhận tại đây", "可在本地接取") : uiText(lang, "Remote board", "Bảng ở xa", "异地榜单"),
    ),
  });

  return (
    <article className="ttd-quest-card" data-testid={`quest-offer-${offer.board_id}-${offer.offer_id}`} tabIndex={0} {...offerTip}>
      <div className="ttd-quest-card-watermark" aria-hidden="true" />
      <div style={{ display: "flex", alignItems: "flex-start", gap: 9, position: "relative" }}>
        <span className="ttd-quest-socket">
          <img
            src={rewardIcon}
            alt={offer.kind}
            width={34}
            height={34}
            decoding="sync"
            style={{ width: 34, height: 34, objectFit: "contain" }}
          />
        </span>

        <div style={{ minWidth: 0, flex: 1, display: "flex", flexDirection: "column", gap: 5 }}>
          <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
              {offer.title}
            </strong>
            <span className="ttd-quest-reward-pill">
              <SpiritStoneAmount amount={offer.reward_lt} size={14} />
            </span>
          </div>

          <div className="ttd-quest-stage-well">
            <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              <span className="ttd-quest-pill">{humanizeSlug(offer.kind)}</span>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: "var(--ttd-ink-dark)" }}>
                <img
                  src={offer.board_id.startsWith("s") ? "/assets/icons/ui/bubble_sect.png" : "/assets/icons/ui/win_places.png"}
                  alt=""
                  aria-hidden="true"
                  width={14}
                  height={14}
                  decoding="sync"
                  style={{ objectFit: "contain" }}
                />
                {boardLabel}
              </span>
              {!isLocal && (
                <span className="ttd-quest-pill">
                  {uiText(lang, "Remote", "Ở xa", "异地")}
                </span>
              )}
            </div>
          </div>

          <div style={FILTER_ROW_STYLE}>
            {isLocal ? (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busy}
                data-testid={`btn-quest-accept-${offer.offer_id}`}
                onClick={() => onAccept(offer.offer_id)}
              >
                <img src="/assets/ui/ornaments/seal_jade.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain", marginRight: 3 }} />
                {uiText(lang, "Accept", "Nhận", "接取")}
              </button>
            ) : canLocateBoard ? (
              <button
                type="button"
                className="ttd-wood-btn"
                data-testid={`btn-quest-locate-board-${offer.offer_id}`}
                onClick={() => {
                  if (/^s\d+$/i.test(boardTarget)) navigateToWindow("sect", boardTarget);
                  else if (/^l\d+$/i.test(boardTarget)) navigateToWindow("places", boardTarget);
                  else if (/^v\d+$/i.test(boardTarget)) navigateToWindow("provinces", boardTarget);
                }}
              >
                <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                {uiText(lang, "Visit Board", "Tới bảng", "前往榜单")}
              </button>
            ) : null}
          </div>
        </div>
      </div>
    </article>
  );
}
