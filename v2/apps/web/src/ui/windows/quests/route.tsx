/**
 * Auto-registered `quests` panel backed by live `ViewReq::QuestsState`.
 *
 * Fixes RC08-P1-38 (separate local vs remote board offers, paginated >50 offers,
 * strictly colocated `Ask for Work` issuers, composite `${board_id}:${offer_id}` keys),
 * RC08-P1-47 (`locked`), RC08-P2-04 (`zh_CN`), and RC08-P3-09 (ARIA `tablist`/`tab`
 * + removed redundant tooltip portal).
 */

import { useMemo, useState } from "react";
import type { CharacterFinderView, CharacterView, PlaceDetailView, QuestsView, WorldSummaryView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  formatUserCommandError,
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
import { ActiveQuestCard, QuestBoardCard, SEASONS_PER_YEAR, type ExtendedQuestBoardSlotDto } from "./QuestCards.js";

export const route: WindowRouteMeta = {
  kind: "quests",
  surface: "panel",
  hotkey: "j",
  titleKey: "ui.quests.title",
};

type QuestTabId = "active" | "available" | "completed" | "failed";
const BOARD_PAGE_SIZE = 50;

function isFailedStatus(status: string): boolean {
  const s = status.toLowerCase();
  return s === "failed" || s === "expired" || s === "abandoned";
}

function isCompletedStatus(status: string): boolean {
  const s = status.toLowerCase();
  return s === "completed" || s === "done" || s === "delivered" || s === "finished";
}

export function isOfferLocal(
  offer: ExtendedQuestBoardSlotDto,
  playerLoc: string | null,
  playerSectId: string | null,
  atPlayerSectHall = false,
): boolean {
  if (typeof offer.is_local === "boolean") return offer.is_local;
  const bid = offer.board_id.trim();
  if (playerLoc === null || playerLoc.length === 0) return false;
  if (bid === playerLoc || bid.startsWith(`${playerLoc}:`) || bid.endsWith(`:${playerLoc}`)) {
    return true;
  }
  if (
    atPlayerSectHall &&
    playerSectId !== null &&
    (bid === playerSectId || bid.startsWith(`${playerSectId}:`) || bid.endsWith(`:${playerSectId}`))
  ) {
    return true;
  }
  return false;
}

type ExtendedPlaceDetailView = PlaceDetailView & {
  readonly resident_ids?: readonly string[];
  readonly hall_of?: string | null;
};

/** Deduplicates board offers by composite `${board_id}:${offer_id}` key (`RC15-8C-P2-01`, `IC-W15-M4-06`). */
export function deduplicateQuestBoardOffers<T extends Pick<ExtendedQuestBoardSlotDto, "board_id" | "offer_id">>(
  offers: readonly T[],
): T[] {
  const seen = new Set<string>();
  const out: T[] = [];
  for (const offer of offers) {
    const key = `${offer.board_id}:${offer.offer_id}`;
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(offer);
  }
  return out;
}

function QuestsPanel({ locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const [activeTab, setActiveTab] = useState<QuestTabId>("active");
  const [boardPage, setBoardPage] = useState(0);
  const [selectedIssuerId, setSelectedIssuerId] = useState<string>("");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyKey, setBusyKey] = useState<string | null>(null);

  const query = useWindowQuery<QuestsView & { readonly kind: "quests_state" }>(
    "quests_state",
    { kind: "quests_state" },
  );
  const worldQuery = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>(
    "quests_world_time",
    { kind: "world_summary" },
  );
  const currentAbsSeason =
    worldQuery.data !== null ? worldQuery.data.year * SEASONS_PER_YEAR + worldQuery.data.season : null;
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "quests_player_loc",
    { kind: "character_detail", person_id: null },
  );
  const playerLoc = playerQuery.data?.location_id ?? null;
  const placeQuery = useWindowQuery<ExtendedPlaceDetailView & { readonly kind: "place_detail" }>(
    `place_detail:quests_loc:${playerLoc ?? "none"}`,
    { kind: "place_detail", place_id: playerLoc ?? "" },
    playerLoc !== null && playerLoc.length > 0,
  );
  const hasStructuredPlaceResidents =
    Array.isArray(placeQuery.data?.residents) && placeQuery.data.residents.length > 0;
  const npcQuery = useWindowQuery<CharacterFinderView & { readonly kind: "character_finder" }>(
    "quests_work_issuers",
    { kind: "character_finder", query: "", realm_filter: null, sect_filter: null, alive_only: true, offset: 0, limit: 500 },
    !hasStructuredPlaceResidents,
  );

  const playerSectId = playerQuery.data?.sect_id ?? null;
  const playerId = playerQuery.data?.person_id ?? null;
  // Prefer local `place_detail` residents (RC508-P1-44) over global top-500 finder sample; exclude spirit beasts (`RC15-8C-P2-01`).
  const issuerCandidates = useMemo(() => {
    if (playerLoc === null || playerLoc.length === 0) return [];
    const fromPlace = placeQuery.data?.residents;
    if (Array.isArray(fromPlace) && fromPlace.length > 0) {
      return fromPlace.filter((r) => r.person_id !== playerId && Reflect.get(r, "is_beast") !== true);
    }
    return (npcQuery.data?.rows ?? [])
      .filter((r) => r.person_id !== playerId && r.location_id === playerLoc && !r.is_beast)
      .map((r) => ({ person_id: r.person_id, name: r.name }));
  }, [npcQuery.data?.rows, placeQuery.data?.residents, playerId, playerLoc]);
  const placeResidentCount = placeQuery.data?.resident_count ?? 0;
  const activeIssuerId =
    selectedIssuerId.length > 0 && issuerCandidates.some((c) => c.person_id === selectedIssuerId)
      ? selectedIssuerId
      : (issuerCandidates[0]?.person_id ?? "");

  const runQuestAction = async (
    questId: string,
    action: "accept" | "stage" | "mission" | "deliver" | "abandon",
  ): Promise<void> => {
    setBusyKey(`${action}:${questId}`);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({ kind: "quest_action", quest_id: questId, action });
    setBusyKey(null);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) query.refetch();
  };

  const askForWork = async (): Promise<void> => {
    if (activeIssuerId.length === 0) {
      setCmdStatus({
        ok: false,
        message: uiText(lang, "No colocated cultivator available to ask for work.", "Không có tu sĩ cùng địa điểm để hỏi việc.", "附近暂无可询问差事的修士。"),
        errorCode: "person_not_found",
      });
      playUiCue("refusal");
      return;
    }
    setBusyKey("__ask_work__");
    setCmdStatus(null);
    const res = await dispatchWindowCommand({
      kind: "world_misc_op",
      op: "quest_ask_work",
      target_id: activeIssuerId,
      aux_id: null,
      flag: null,
    });
    setBusyKey(null);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) query.refetch();
  };

  const data = query.data;

  const { activeQuests, completedQuests, failedQuests } = useMemo(() => {
    if (data === null) return { activeQuests: [], completedQuests: [], failedQuests: [] };
    return {
      activeQuests: data.active_quests.filter((q) => !isCompletedStatus(q.status) && !isFailedStatus(q.status)),
      completedQuests: data.active_quests.filter((q) => isCompletedStatus(q.status)),
      failedQuests: data.active_quests.filter((q) => isFailedStatus(q.status)),
    };
  }, [data]);

  const atPlayerSectHall =
    playerSectId !== null &&
    placeQuery.data !== null &&
    (placeQuery.data.owner_sect_id === playerSectId || placeQuery.data.hall_of === playerSectId);

  const dedupedOffers = useMemo(
    () => (data === null ? [] : deduplicateQuestBoardOffers(data.board_offers as readonly ExtendedQuestBoardSlotDto[])),
    [data],
  );

  const sortedOffers = useMemo(() => {
    const list = dedupedOffers.map((offer) => ({
      offer,
      isLocal: isOfferLocal(offer, playerLoc, playerSectId, atPlayerSectHall),
    }));
    list.sort((a, b) => Number(b.isLocal) - Number(a.isLocal));
    return list;
  }, [atPlayerSectHall, dedupedOffers, playerLoc, playerSectId]);

  const pageCount = Math.max(1, Math.ceil(sortedOffers.length / BOARD_PAGE_SIZE));
  const clampedPage = Math.min(boardPage, pageCount - 1);
  const pagedOffers = sortedOffers.slice(clampedPage * BOARD_PAGE_SIZE, (clampedPage + 1) * BOARD_PAGE_SIZE);

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-quests">
      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 38, height: 38, flexShrink: 0 }}>
          <img src="/assets/icons/ui/win_quests.png" alt="" aria-hidden="true" width={24} height={24} style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 600, color: "var(--ttd-gold-text)" }}>
            {uiText(lang, "Quest Journal & Boards", "Sổ Nhiệm Vụ & Ủy Thác", "任务与委托榜")}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {uiText(lang, "Active oaths, local commission boards & chronicle deeds", "Lời hứa, bảng ủy thác và công trạng", "在身契约、当地委托与历练功绩")}
          </div>
        </div>
        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          {issuerCandidates.length > 0 && (
            <select
              className="ttd-input"
              style={{ flex: "none", maxWidth: 140 }}
              value={activeIssuerId}
              aria-label={uiText(lang, "NPC to ask for work", "Người hỏi việc", "询问对象")}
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
            disabled={locked || busyKey !== null || activeIssuerId.length === 0}
            title={
              activeIssuerId.length === 0
                ? !hasStructuredPlaceResidents && placeResidentCount > 0
                  ? uiText(lang, `${placeResidentCount} resident(s) here — open Character to ask locals outside the top-500 finder sample.`, `Có ${placeResidentCount} cư dân tại đây — mở Nhân Vật nếu chưa nằm trong top 500.`, `本地有 ${placeResidentCount} 名居民——不在前500名录内可打开人物面板询问。`)
                  : uiText(lang, "No colocated NPCs here to ask for work.", "Không có tu sĩ nào cùng chỗ để hỏi việc.", "此处暂无可询问的修士。")
                : undefined
            }
            data-testid="btn-quest-ask-work"
            onClick={() => void askForWork()}
          >
            <img src="/assets/icons/ui/bubble_work.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain", marginRight: 3 }} />
            {uiText(lang, "Ask for Work", "Hỏi việc", "询问差事")}
          </button>
        </div>
      </header>

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="quests-command-status"
        >
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading quests & boards...", "Đang tải nhiệm vụ...", "正在载入任务...")}</div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {data !== null && (
        <>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(4, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Active", "Đang làm", "进行中")}</span>
              <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }} data-testid="quests-active-count">
                {activeQuests.length}
              </strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Available", "Ủy thác", "可接取")}</span>
              <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }} data-testid="quests-board-count">
                {dedupedOffers.length}
              </strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Completed", "Hoàn tất", "已完成")}</span>
              <strong style={{ color: "var(--ttd-jade)", fontSize: "var(--ttd-text-small)" }}>
                {completedQuests.length}
              </strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Failed", "Thất bại", "已失败")}</span>
              <strong style={{ color: "var(--ttd-cinnabar-light)", fontSize: "var(--ttd-text-small)" }}>
                {failedQuests.length}
              </strong>
            </div>
          </div>

          <div role="tablist" aria-label={uiText(lang, "Quest tabs", "Mục nhiệm vụ", "任务分页")} style={FILTER_ROW_STYLE}>
            <button
              type="button"
              role="tab"
              aria-selected={activeTab === "active"}
              style={activeTab === "active" ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid="quests-tab-active"
              onClick={() => {
                setActiveTab("active");
                playUiCue("tab_switch");
              }}
            >
              <img src="/assets/icons/ui/badge_biography_scroll.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, "Active", "Đang làm", "进行中")} ({activeQuests.length})
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={activeTab === "available"}
              style={activeTab === "available" ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid="quests-tab-available"
              onClick={() => {
                setActiveTab("available");
                playUiCue("tab_switch");
              }}
            >
              <img src="/assets/icons/ui/bubble_work.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, "Available", "Ủy thác", "可接取")} ({dedupedOffers.length})
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={activeTab === "completed"}
              style={activeTab === "completed" ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid="quests-tab-completed"
              onClick={() => {
                setActiveTab("completed");
                playUiCue("tab_switch");
              }}
            >
              <img src="/assets/icons/ui/badge_verdict_yes.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, "Completed", "Đã xong", "已完成")} ({completedQuests.length})
            </button>
            <button
              type="button"
              role="tab"
              aria-selected={activeTab === "failed"}
              style={activeTab === "failed" ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid="quests-tab-failed"
              onClick={() => {
                setActiveTab("failed");
                playUiCue("tab_switch");
              }}
            >
              <img src="/assets/icons/ui/badge_warn_brass.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, "Failed", "Thất bại", "已失败")} ({failedQuests.length})
            </button>
          </div>

          {activeTab === "active" && (
            <section style={PANEL_SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Active Quests", "Nhiệm Vụ Đang Làm", "进行中任务")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{activeQuests.length}</span>
              </h3>
              {activeQuests.length === 0 ? (
                <div style={NOTICE_STYLE}>{uiText(lang, "No active quests. Visit the commission board or ask locals for work.", "Chưa có nhiệm vụ đang nhận. Hãy xem bảng ủy thác hoặc hỏi việc.", "暂无进行中任务。可查看委托榜或向当地修士询问。")}</div>
              ) : (
                <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
                  {activeQuests.map((q) => (
                    <ActiveQuestCard
                      key={q.quest_id}
                      quest={q}
                      lang={lang}
                      busy={locked || busyKey !== null}
                      currentAbsSeason={currentAbsSeason}
                      onAdvance={(id) => void runQuestAction(id, "stage")}
                      onMission={(id) => void runQuestAction(id, "mission")}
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
                <span>{uiText(lang, "Quest Boards", "Bảng Ủy Thác", "委托榜")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{dedupedOffers.length}</span>
              </h3>
              {sortedOffers.length === 0 ? (
                <div style={NOTICE_STYLE}>{uiText(lang, "No board offers posted.", "Hiện không có ủy thác nào.", "暂无张贴的委托。")}</div>
              ) : (
                <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
                  {pagedOffers.map(({ offer, isLocal }) => (
                    <QuestBoardCard
                      key={`${offer.board_id}:${offer.offer_id}`}
                      offer={offer}
                      isLocal={isLocal}
                      lang={lang}
                      busy={locked || busyKey !== null}
                      onAccept={(id) => void runQuestAction(id, "accept")}
                    />
                  ))}
                  {pageCount > 1 && (
                    <div style={{ display: "flex", justifyContent: "center", alignItems: "center", gap: 8, paddingTop: 4 }}>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={clampedPage === 0}
                        onClick={() => setBoardPage((p) => Math.max(0, p - 1))}
                      >
                        {uiText(lang, "‹ Prev", "‹ Trước", "‹ 上一页")}
                      </button>
                      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        {clampedPage + 1} / {pageCount} ({sortedOffers.length})
                      </span>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={clampedPage + 1 >= pageCount}
                        onClick={() => setBoardPage((p) => Math.min(pageCount - 1, p + 1))}
                      >
                        {uiText(lang, "Next ›", "Tiếp ›", "下一页 ›")}
                      </button>
                    </div>
                  )}
                </div>
              )}
            </section>
          )}

          {activeTab === "completed" && (
            <section style={PANEL_SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Completed", "Đã Hoàn Tất", "已完成")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{completedQuests.length}</span>
              </h3>
              {completedQuests.length === 0 ? (
                <div style={NOTICE_STYLE}>{uiText(lang, "No completed quests recorded yet.", "Chưa có nhiệm vụ hoàn tất.", "暂无已完成任务。")}</div>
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

          {activeTab === "failed" && (
            <section style={PANEL_SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Failed & Expired", "Thất Bại & Hết Hạn", "已失败与过期")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{failedQuests.length}</span>
              </h3>
              {failedQuests.length === 0 ? (
                <div style={NOTICE_STYLE}>{uiText(lang, "No failed or expired quests.", "Không có nhiệm vụ thất bại hoặc hết hạn.", "暂无失败或过期任务。")}</div>
              ) : (
                <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
                  {failedQuests.map((q) => (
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
