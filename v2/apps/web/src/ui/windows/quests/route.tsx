/**
 * Auto-registered `quests` panel backed by live `ViewReq::QuestsState`.
 *
 * Displays active tracked quests, local quest board offers, and live
 * `QuestAction` (`accept`, `deliver`, `abandon`) dispatch buttons.
 */

import { useState } from "react";
import type { QuestsView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "quests",
  surface: "panel",
  hotkey: "j",
  titleKey: "ui.quests.title",
};

function QuestsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);

  const query = useWindowQuery<QuestsView & { readonly kind: "quests_state" }>(
    "quests_state",
    { kind: "quests_state" },
  );

  const runQuestAction = async (
    questId: string,
    action: "accept" | "deliver" | "abandon",
  ): Promise<void> => {
    setBusyId(questId);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({
      kind: "quest_action",
      quest_id: questId,
      action,
    });
    setBusyId(null);
    setCmdStatus(res);
    if (res.ok) {
      query.refetch();
    }
  };

  const data = query.data;

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-quests">
      <WindowTooltipPortal />

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="quests-command-status"
        >
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading quests & boards...", "Đang tải nhiệm vụ...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <>
          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Active Quests", "Nhiệm Vụ Đang Làm")}</span>
              <span style={SUBTLE_LABEL_STYLE} data-testid="quests-active-count">
                {data.active_quests.length}
              </span>
            </h3>
            {data.active_quests.length === 0 ? (
              <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                {uiText(lang, "No active quests.", "Chưa có nhiệm vụ đang nhận.")}
              </div>
            ) : (
              <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
                {data.active_quests.map((q) => (
                  <article
                    key={q.quest_id}
                    style={{
                      display: "flex",
                      flexDirection: "column",
                      gap: 4,
                      padding: "6px 8px",
                      border: "1px solid var(--ttd-tile-edge)",
                      borderRadius: 3,
                      backgroundColor: "var(--ttd-recess)",
                      fontSize: "var(--ttd-text-compact)",
                    }}
                  >
                    <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", gap: 6 }}>
                      <strong style={{ color: "var(--ttd-parchment)" }}>{q.title}</strong>
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(q.status)}</span>
                    </div>
                    {q.objective.length > 0 && (
                      <div style={{ color: "var(--ttd-bone-muted)", fontSize: "var(--ttd-text-xs)" }}>
                        {q.objective}
                      </div>
                    )}
                    <div style={{ display: "flex", gap: 6, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                      <span>
                        {uiText(lang, "Stage", "Giai đoạn")}: {q.stage}
                      </span>
                      {q.deadline_season !== null && (
                        <span>
                          · {uiText(lang, "Due", "Hạn")}: S{q.deadline_season}
                        </span>
                      )}
                    </div>
                    <div style={FILTER_ROW_STYLE}>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyId === q.quest_id}
                        data-testid={`btn-quest-deliver-${q.quest_id}`}
                        onClick={() => void runQuestAction(q.quest_id, "deliver")}
                      >
                        {uiText(lang, "Deliver", "Giao nộp")}
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact ttd-btn-commit"
                        disabled={busyId === q.quest_id}
                        data-testid={`btn-quest-abandon-${q.quest_id}`}
                        onClick={() => void runQuestAction(q.quest_id, "abandon")}
                      >
                        {uiText(lang, "Abandon", "Hủy")}
                      </button>
                    </div>
                  </article>
                ))}
              </div>
            )}
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Quest Boards", "Bảng Ủy Thác")}</span>
              <span style={SUBTLE_LABEL_STYLE} data-testid="quests-board-count">
                {data.board_offers.length}
              </span>
            </h3>
            {data.board_offers.length === 0 ? (
              <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                {uiText(lang, "No local board offers posted.", "Hiện không có ủy thác tại chỗ.")}
              </div>
            ) : (
              <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
                {data.board_offers.slice(0, 40).map((offer) => (
                  <article
                    key={offer.offer_id}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "space-between",
                      gap: 8,
                      padding: "6px 8px",
                      border: "1px solid var(--ttd-tile-edge)",
                      borderRadius: 3,
                      backgroundColor: "var(--ttd-recess)",
                      fontSize: "var(--ttd-text-compact)",
                    }}
                  >
                    <div style={{ minWidth: 0, flex: 1 }}>
                      <div style={{ color: "var(--ttd-parchment)" }}>{offer.title}</div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                        {humanizeSlug(offer.kind)} · {offer.board_id} ·{" "}
                        <span style={{ color: "var(--ttd-amber-wood)" }}>{formatLt(offer.reward_lt)}</span>
                      </div>
                    </div>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={busyId === offer.offer_id}
                      data-testid={`btn-quest-accept-${offer.offer_id}`}
                      onClick={() => void runQuestAction(offer.offer_id, "accept")}
                    >
                      {uiText(lang, "Accept", "Nhận")}
                    </button>
                  </article>
                ))}
              </div>
            )}
          </section>
        </>
      )}
    </div>
  );
}

export default QuestsPanel;
