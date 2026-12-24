/**
 * Reusable Quest card components for the Song-Ming Quest Journal:
 * Active quest cards (with `bar_trough` progress, urgency deadline, painted place art,
 * reward icon, Deliver/Abandon/Location Jump) and Board offer cards.
 */

import type { QuestBoardSlotDto, QuestSummaryDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  formatLt,
  humanizeSlug,
  navigateToWindow,
  resolveItemIcon,
  resolvePlaceArt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";

function stageProgressPct(stage: string, status: string): number {
  const s = status.toLowerCase();
  if (s === "completed" || s === "done" || s === "delivered" || s === "finished") return 100;
  const numMatch = /(\d+)\s*\/\s*(\d+)/.exec(stage);
  if (numMatch !== null) {
    const cur = Number.parseInt(numMatch[1] ?? "0", 10);
    const max = Number.parseInt(numMatch[2] ?? "1", 10);
    if (max > 0) return Math.max(8, Math.min(100, (cur / max) * 100));
  }
  const single = /(\d+)/.exec(stage);
  if (single !== null) {
    const val = Number.parseInt(single[1] ?? "1", 10);
    return Math.max(18, Math.min(92, val * 28));
  }
  if (s === "ready" || s === "turn_in") return 100;
  return 42;
}

export interface ActiveQuestCardProps {
  readonly quest: QuestSummaryDto;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onDeliver: (questId: string) => void;
  readonly onAbandon: (questId: string) => void;
}

export function ActiveQuestCard({
  quest,
  lang,
  busy,
  onDeliver,
  onAbandon,
}: ActiveQuestCardProps) {
  const pct = stageProgressPct(quest.stage, quest.status);
  const completed = pct >= 100 && quest.status.toLowerCase().includes("complete");
  const urgent = quest.deadline_season !== null && quest.deadline_season <= 2;

  return (
    <article
      style={{
        ...PANEL_CARD_STYLE,
        borderColor: urgent ? "var(--ttd-cinnabar-light)" : "var(--ttd-parchment-border)",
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
            src={resolvePlaceArt(quest.quest_id, quest.title, null)}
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
                borderColor: completed ? "var(--ttd-jade)" : urgent ? "var(--ttd-cinnabar-light)" : "var(--ttd-brass)",
                color: completed ? "var(--ttd-jade)" : urgent ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-gilt)",
              }}
            >
              {humanizeSlug(quest.status)}
            </span>
          </div>
          {quest.objective.length > 0 && (
            <div style={{ color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-caption)", marginTop: 2 }}>
              {quest.objective}
            </div>
          )}
        </div>
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
          <span>
            {uiText(lang, "Stage", "Giai đoạn")}: <strong style={{ color: "var(--ttd-ink-dark)" }}>{quest.stage}</strong>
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
              {uiText(lang, "Due", "Hạn")}: S{quest.deadline_season}
            </span>
          )}
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 8 }}>
          <div
            style={{
              width: `${pct.toFixed(0)}%`,
              height: "100%",
              backgroundColor: completed ? "var(--ttd-jade)" : urgent ? "var(--ttd-cinnabar-light)" : "var(--ttd-brass)",
            }}
          />
        </div>
      </div>

      {!completed && (
        <div style={FILTER_ROW_STYLE}>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busy}
            data-testid={`btn-quest-deliver-${quest.quest_id}`}
            onClick={() => onDeliver(quest.quest_id)}
          >
            <img src="/assets/icons/ui/badge_verdict_yes.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain", marginRight: 3 }} />
            {uiText(lang, "Deliver", "Giao nộp")}
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            onClick={() => navigateToWindow("provinces")}
          >
            <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain", marginRight: 3 }} />
            {uiText(lang, "Locate", "Vị trí")}
          </button>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={busy}
            data-testid={`btn-quest-abandon-${quest.quest_id}`}
            onClick={() => onAbandon(quest.quest_id)}
            style={{ marginLeft: "auto" }}
          >
            {uiText(lang, "Abandon", "Hủy")}
          </button>
        </div>
      )}
    </article>
  );
}

export interface QuestBoardCardProps {
  readonly offer: QuestBoardSlotDto;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onAccept: (offerId: string) => void;
}

export function QuestBoardCard({
  offer,
  lang,
  busy,
  onAccept,
}: QuestBoardCardProps) {
  const rewardIcon = resolveItemIcon(offer.kind, offer.kind, null, offer.reward_lt >= 300 ? 3 : 1);

  return (
    <article style={PANEL_CARD_STYLE} data-testid={`quest-offer-${offer.offer_id}`}>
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
            <span>{offer.board_id}</span>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 3, color: "var(--ttd-ink-gilt)", fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>
              <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
              {formatLt(offer.reward_lt)}
            </span>
          </div>
        </div>

        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={busy}
          data-testid={`btn-quest-accept-${offer.offer_id}`}
          onClick={() => onAccept(offer.offer_id)}
        >
          {uiText(lang, "Accept", "Nhận")}
        </button>
      </div>
    </article>
  );
}
