/**
 * Reusable Quest card components for the Song-Ming Quest Journal.
 *
 * Fixes RC08-P1-38 (remote offers show Travel/Locate instead of failing Accept,
 * `Locate` passes target ID, formatted `Y{year} {season}` deadline, `board_name`),
 * RC08-P2-04 (`zh_CN`), and RC08-P3-10 (honest progress calc instead of fake 42%).
 */

import { useState } from "react";
import type { QuestBoardSlotDto, QuestSummaryDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  RichMarkupText,
  formatLt,
  formatSeason,
  humanizeSlug,
  navigateToWindow,
  resolveItemIcon,
  resolvePlaceArt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";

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

  return (
    <article
      style={{
        ...PANEL_CARD_STYLE,
        borderColor: failed || urgent ? "var(--ttd-cinnabar-light)" : "var(--ttd-parchment-border)",
      }}
      data-testid={`quest-card-${quest.quest_id}`}
    >
      <div style={{ display: "flex", gap: 8, alignItems: "flex-start" }}>
        <div
          style={{
            width: 52,
            height: 44,
            borderRadius: 3,
            overflow: "hidden",
            flexShrink: 0,
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-lacquer-deep)",
          }}
        >
          <img
            src={resolvePlaceArt(targetPlaceId ?? quest.quest_id, quest.title, null)}
            alt={quest.title}
            style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
          />
        </div>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "flex-start", gap: 6 }}>
            <strong style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-small)" }}>
              {quest.title}
            </strong>
            <span
              style={{
                ...PILL_BADGE_STYLE,
                borderColor: failed || urgent ? "var(--ttd-cinnabar-light)" : completed ? "var(--ttd-jade)" : "var(--ttd-brass)",
                color: failed || urgent ? "var(--ttd-cinnabar-light)" : completed ? "var(--ttd-jade)" : "var(--ttd-ink-gilt)",
              }}
            >
              {humanizeSlug(quest.status)}
            </span>
          </div>
          {quest.objective.length > 0 && (
            <div style={{ color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-caption)", marginTop: 2 }}>
              <RichMarkupText markup={quest.objective} />
            </div>
          )}
        </div>
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
          <span>
            {uiText(lang, "Stage", "Giai đoạn", "阶段")}: <strong style={{ color: "var(--ttd-ink-dark)" }}>{quest.stage}</strong>
          </span>
          {quest.deadline_season !== null && (
            <span style={{ color: urgent ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-gilt)", fontWeight: 600 }}>
              <img
                src="/assets/icons/ui/badge_warn_brass.png"
                alt=""
                aria-hidden="true"
                width={11}
                height={11}
                style={{ objectFit: "contain", marginRight: 3, verticalAlign: "middle" }}
              />
              {uiText(lang, "Due", "Hạn", "截止")}: {formatDeadline(quest.deadline_season, lang)}
            </span>
          )}
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 8 }}>
          <div
            style={{
              width: `${pct.toFixed(0)}%`,
              height: "100%",
              backgroundColor: failed || urgent ? "var(--ttd-cinnabar-light)" : completed ? "var(--ttd-jade)" : "var(--ttd-brass)",
            }}
          />
        </div>
      </div>

      {!archived && (
        <div style={FILTER_ROW_STYLE}>
          {isMissionStage && onMission !== undefined ? (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-active"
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
              {uiText(lang, "Work Mission (1s)", "Làm nhiệm vụ (1m)", "执行任务 (1季)")}
            </button>
          ) : (
            onAdvance !== undefined && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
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
            <img src="/assets/icons/ui/badge_verdict_yes.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain", marginRight: 3 }} />
            {uiText(lang, "Deliver", "Giao nộp", "交付")}
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={!hasLocateTarget}
            title={!hasLocateTarget ? uiText(lang, "No target place recorded for this quest.", "Nhiệm vụ này không gắn địa điểm cụ thể.", "此任务未指定目标地点。") : undefined}
            onClick={() => {
              if (targetPlaceId !== null) navigateToWindow("places", targetPlaceId);
              else if (targetProvinceId !== null) navigateToWindow("provinces", targetProvinceId);
            }}
          >
            <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain", marginRight: 3 }} />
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
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setConfirmAbandon(false)}>
                {uiText(lang, "Cancel", "Giữ lại", "取消")}
              </button>
            </>
          ) : (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={busy}
              data-testid={`btn-quest-abandon-${quest.quest_id}`}
              onClick={() => setConfirmAbandon(true)}
              style={{ marginLeft: "auto" }}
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

  return (
    <article style={PANEL_CARD_STYLE} data-testid={`quest-offer-${offer.board_id}-${offer.offer_id}`}>
      <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
        <span
          style={{
            width: 38,
            height: 38,
            borderRadius: 4,
            flexShrink: 0,
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-lacquer-deep)",
            display: "inline-flex",
            alignItems: "center",
            justifyContent: "center",
            overflow: "hidden",
          }}
        >
          <img
            src={rewardIcon}
            alt={offer.kind}
            width={30}
            height={30}
            style={{ width: 30, height: 30, objectFit: "contain" }}
          />
        </span>

        <div style={{ minWidth: 0, flex: 1 }}>
          <div style={{ fontWeight: 600, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
            {offer.title}
          </div>
          <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", marginTop: 2 }}>
            <span style={PILL_BADGE_STYLE}>{humanizeSlug(offer.kind)}</span>
            <span>{boardLabel}</span>
            {!isLocal && (
              <span style={{ color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
                {uiText(lang, "Remote", "Ở xa", "异地")}
              </span>
            )}
            <span style={{ display: "inline-flex", alignItems: "center", gap: 3, color: "var(--ttd-ink-gilt)", fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>
              <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
              {formatLt(offer.reward_lt)}
            </span>
          </div>
        </div>

        {isLocal ? (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busy}
            data-testid={`btn-quest-accept-${offer.offer_id}`}
            onClick={() => onAccept(offer.offer_id)}
          >
            {uiText(lang, "Accept", "Nhận", "接取")}
          </button>
        ) : /^(?:s|l|v)\d+$/i.test(offer.board_id.split(":")[0] ?? offer.board_id) ? (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            data-testid={`btn-quest-locate-board-${offer.offer_id}`}
            onClick={() => {
              const target = offer.board_id.split(":")[0] ?? offer.board_id;
              if (/^s\d+$/i.test(target)) navigateToWindow("sect", target);
              else if (/^l\d+$/i.test(target)) navigateToWindow("places", target);
              else if (/^v\d+$/i.test(target)) navigateToWindow("provinces", target);
            }}
          >
            {uiText(lang, "Visit Board", "Tới bảng", "前往榜单")}
          </button>
        ) : null}
      </div>
    </article>
  );
}
