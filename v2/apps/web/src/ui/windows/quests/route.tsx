/**
 * Auto-registered `quests` panel backed by live `ViewReq::QuestsState`.
 *
 * Song-Ming Quest Journal featuring Active / Available / Completed tabs, objective
 * progress bars (`bar_trough`), painted place vistas & reward item icons, deadline
 * urgency badges, `Ask for Work` (`world_misc_op` `quest_ask_work`), and location jumps.
 */

import { useMemo, useState } from "react";
import type { CharacterFinderView, CharacterView, QuestsView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  PANEL_KPI_STYLE,
  PANEL_SECTION_STYLE,
  PANEL_TAB_ACTIVE_STYLE,
  PANEL_TAB_STYLE,
} from "../../components/panel_styles.js";
import { ActiveQuestCard, QuestBoardCard } from "./QuestCards.js";

export const route: WindowRouteMeta = {
  kind: "quests",
  surface: "panel",
  hotkey: "j",
  titleKey: "ui.quests.title",
};

type QuestTabId = "active" | "available" | "completed";

function isCompletedStatus(status: string): boolean {
  const s = status.toLowerCase();
  return s === "completed" || s === "done" || s === "delivered" || s === "finished" || s === "failed";
}

function QuestsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [activeTab, setActiveTab] = useState<QuestTabId>("active");
  const [selectedIssuerId, setSelectedIssuerId] = useState<string>("");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyId, setBusyId] = useState<string | null>(null);

  const query = useWindowQuery<QuestsView & { readonly kind: "quests_state" }>(
    "quests_state",
    { kind: "quests_state" },
  );
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "quests_player_loc",
    { kind: "character_detail", person_id: null },
  );
  const npcQuery = useWindowQuery<CharacterFinderView & { readonly kind: "character_finder" }>(
    "quests_work_issuers",
    { kind: "character_finder", query: "", realm_filter: null, sect_filter: null, alive_only: true, offset: 0, limit: 60 },
  );

  const playerLoc = playerQuery.data?.location_id ?? null;
  const playerId = playerQuery.data?.person_id ?? null;
  const issuerCandidates = useMemo(() => {
    const rows = (npcQuery.data?.rows ?? []).filter((r) => r.person_id !== playerId);
    if (playerLoc === null) return rows;
    const local = rows.filter((r) => r.location_id === playerLoc);
    return local.length > 0 ? local : rows;
  }, [npcQuery.data?.rows, playerId, playerLoc]);
  const activeIssuerId =
    selectedIssuerId.length > 0 && issuerCandidates.some((c) => c.person_id === selectedIssuerId)
      ? selectedIssuerId
      : (issuerCandidates[0]?.person_id ?? "");

  const runQuestAction = async (
    questId: string,
    action: "accept" | "deliver" | "abandon",
  ): Promise<void> => {
    setBusyId(questId);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({ kind: "quest_action", quest_id: questId, action });
    setBusyId(null);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) query.refetch();
  };

  const askForWork = async (): Promise<void> => {
    if (activeIssuerId.length === 0) {
      setCmdStatus({
        ok: false,
        message: uiText(lang, "No living cultivator available to ask for work.", "Chưa có tu sĩ nào để hỏi việc."),
        errorCode: "person_not_found",
      });
      playUiCue("refusal");
      return;
    }
    setBusyId("__ask_work__");
    setCmdStatus(null);
    const res = await dispatchWindowCommand({
      kind: "world_misc_op",
      op: "quest_ask_work",
      target_id: activeIssuerId,
      aux_id: null,
      flag: null,
    });
    setBusyId(null);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) query.refetch();
  };

  const data = query.data;

  const { activeQuests, completedQuests } = useMemo(() => {
    if (data === null) return { activeQuests: [], completedQuests: [] };
    return {
      activeQuests: data.active_quests.filter((q) => !isCompletedStatus(q.status)),
      completedQuests: data.active_quests.filter((q) => isCompletedStatus(q.status)),
    };
  }, [data]);

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-quests">
      <WindowTooltipPortal />

      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 38, height: 38, flexShrink: 0 }}>
          <img src="/assets/icons/ui/win_quests.png" alt="" aria-hidden="true" width={24} height={24} style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 600, color: "var(--ttd-gold-text)" }}>
            {uiText(lang, "Quest Journal & Boards", "Sổ Nhiệm Vụ & Ủy Thác")}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {uiText(lang, "Active oaths, local commission boards & chronicle deeds", "Lời hứa, bảng ủy thác và công trạng")}
          </div>
        </div>
        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          {issuerCandidates.length > 0 && (
            <select
              className="ttd-input"
              style={{ flex: "none", maxWidth: 140 }}
              value={activeIssuerId}
              aria-label={uiText(lang, "NPC to ask for work", "Người hỏi việc")}
              data-testid="quest-issuer-select"
              onChange={(ev) => setSelectedIssuerId(ev.target.value)}
            >
              {issuerCandidates.map((c) => (
                <option key={c.person_id} value={c.person_id}>
                  {c.name}
                </option>
              ))}
            </select>
          )}
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busyId === "__ask_work__" || activeIssuerId.length === 0}
            data-testid="btn-quest-ask-work"
            onClick={() => void askForWork()}
          >
            <img src="/assets/icons/ui/bubble_work.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain", marginRight: 3 }} />
            {uiText(lang, "Ask for Work", "Hỏi việc")}
          </button>
        </div>
      </header>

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
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading quests & boards...", "Đang tải nhiệm vụ...")}</div>
      )}

      {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

      {data !== null && (
        <>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Active", "Đang làm")}</span>
              <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }} data-testid="quests-active-count">
                {activeQuests.length}
              </strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Available", "Ủy thác")}</span>
              <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }} data-testid="quests-board-count">
                {data.board_offers.length}
              </strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Completed", "Hoàn tất")}</span>
              <strong style={{ color: "var(--ttd-jade)", fontSize: "var(--ttd-text-small)" }}>
                {completedQuests.length}
              </strong>
            </div>
          </div>

          <div style={FILTER_ROW_STYLE}>
            <button
              type="button"
              style={activeTab === "active" ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid="quests-tab-active"
              onClick={() => {
                setActiveTab("active");
                playUiCue("tab_switch");
              }}
            >
              <img src="/assets/icons/ui/badge_biography_scroll.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, "Active", "Đang làm")} ({activeQuests.length})
            </button>
            <button
              type="button"
              style={activeTab === "available" ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid="quests-tab-available"
              onClick={() => {
                setActiveTab("available");
                playUiCue("tab_switch");
              }}
            >
              <img src="/assets/icons/ui/bubble_work.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, "Available", "Ủy thác")} ({data.board_offers.length})
            </button>
            <button
              type="button"
              style={activeTab === "completed" ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid="quests-tab-completed"
              onClick={() => {
                setActiveTab("completed");
                playUiCue("tab_switch");
              }}
            >
              <img src="/assets/icons/ui/badge_verdict_yes.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, "Completed", "Đã xong")} ({completedQuests.length})
            </button>
          </div>

          {activeTab === "active" && (
            <section style={PANEL_SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Active Quests", "Nhiệm Vụ Đang Làm")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{activeQuests.length}</span>
              </h3>
              {activeQuests.length === 0 ? (
                <div style={NOTICE_STYLE}>{uiText(lang, "No active quests. Visit the commission board or ask locals for work.", "Chưa có nhiệm vụ đang nhận. Hãy xem bảng ủy thác hoặc hỏi việc.")}</div>
              ) : (
                <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
                  {activeQuests.map((q) => (
                    <ActiveQuestCard
                      key={q.quest_id}
                      quest={q}
                      lang={lang}
                      busy={busyId === q.quest_id}
                      onDeliver={(id) => void runQuestAction(id, "deliver")}
                      onAbandon={(id) => void runQuestAction(id, "abandon")}
                    />
                  ))}
                </div>
              )}
            </section>
          )}

          {activeTab === "available" && (
            <section style={PANEL_SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Quest Boards", "Bảng Ủy Thác")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.board_offers.length}</span>
              </h3>
              {data.board_offers.length === 0 ? (
                <div style={NOTICE_STYLE}>{uiText(lang, "No local board offers posted.", "Hiện không có ủy thác tại chỗ.")}</div>
              ) : (
                <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
                  {data.board_offers.slice(0, 50).map((offer) => (
                    <QuestBoardCard
                      key={offer.offer_id}
                      offer={offer}
                      lang={lang}
                      busy={busyId === offer.offer_id}
                      onAccept={(id) => void runQuestAction(id, "accept")}
                    />
                  ))}
                </div>
              )}
            </section>
          )}

          {activeTab === "completed" && (
            <section style={PANEL_SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Completed & Archived", "Đã Hoàn Tất")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{completedQuests.length}</span>
              </h3>
              {completedQuests.length === 0 ? (
                <div style={NOTICE_STYLE}>{uiText(lang, "No completed quests recorded yet.", "Chưa có nhiệm vụ hoàn tất.")}</div>
              ) : (
                <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
                  {completedQuests.map((q) => (
                    <ActiveQuestCard
                      key={q.quest_id}
                      quest={q}
                      lang={lang}
                      busy={false}
                      onDeliver={() => undefined}
                      onAbandon={() => undefined}
                    />
                  ))}
                </div>
              )}
            </section>
          )}
        </>
      )}
    </div>
  );
}

export default QuestsPanel;
