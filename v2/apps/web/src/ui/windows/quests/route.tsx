/**
 * Auto-registered `quests` panel implementing the V16 + Lane 5 v1 parity clone.
 */

import { useEffect, useMemo, useState } from "react";
import type { CharacterFinderView, CharacterView, PlaceDetailView, QuestsView, WorldSummaryView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter, useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import {
  ERROR_NOTICE_STYLE, NOTICE_STYLE, dispatchWindowCommand, formatUserCommandError,
  uiText, useWindowLocale, useWindowQuery, warmImageUrls, type UiLang, type WindowCommandResult,
} from "../../components/index.js";
import { ActiveQuestCard, QuestBoardCard, SEASONS_PER_YEAR, type ExtendedQuestBoardSlotDto } from "./QuestCards.js";
import { QuestSidebar } from "./QuestSidebar.js";
import { RegionalRumorLeadsPanel, StoryCard } from "./QuestStoriesPanel.js";
import { resolveActiveStories, resolveRumorLeads, type ExtendedQuestsView } from "./quest_types_helpers.js";

if (typeof document !== "undefined") {
  void import("./quests.css");
}

export const route: WindowRouteMeta = { kind: "quests", surface: "panel", hotkey: "j", titleKey: "ui.quests.title" };

type QuestSectionId = "journal" | "offers" | "board" | "stories";
type QuestSortMode = "expiry" | "reward" | "realm" | "stage";
const ACTIVE_CAP = 3;
const BOARD_PAGE_SIZE = 50;

const isFailedStatus = (s: string) => ["failed", "expired", "abandoned"].includes(s.toLowerCase());
const isCompletedStatus = (s: string) => ["completed", "done", "delivered", "finished"].includes(s.toLowerCase());
const isPersonalOffer = (o: ExtendedQuestBoardSlotDto) => o.board_id === "offered" || o.kind.trim().toLowerCase() === "personal";

export function isOfferLocal(offer: ExtendedQuestBoardSlotDto, playerLoc: string | null, playerSectId: string | null, atPlayerSectHall = false): boolean {
  if (typeof offer.is_local === "boolean") return offer.is_local;
  const bid = offer.board_id.trim();
  if (playerLoc === null || playerLoc.length === 0) return false;
  if (bid === playerLoc || bid.startsWith(`${playerLoc}:`) || bid.endsWith(`:${playerLoc}`)) return true;
  return atPlayerSectHall && playerSectId !== null && (bid === playerSectId || bid.startsWith(`${playerSectId}:`) || bid.endsWith(`:${playerSectId}`));
}

type ExtendedPlaceDetailView = PlaceDetailView & { readonly resident_ids?: readonly string[]; readonly hall_of?: string | null };

export function deduplicateQuestBoardOffers<T extends Pick<ExtendedQuestBoardSlotDto, "board_id" | "offer_id">>(offers: readonly T[]): T[] {
  const seen = new Set<string>();
  const out: T[] = [];
  for (const offer of offers) {
    const key = `${offer.board_id}:${offer.offer_id}`;
    if (!seen.has(key)) { seen.add(key); out.push(offer); }
  }
  return out;
}

export function formatQuestActionBanner(action: "accept" | "decline" | "stage" | "mission" | "deliver" | "abandon", title: string | undefined, rawMessage: string, lang: UiLang): string {
  const trimmed = rawMessage.trim();
  const looksRaw = trimmed.length === 0 || /\bq_[a-z0-9_]+\b/i.test(trimmed) || /->\s*\w+\s*\(stage\s+\d+\)/i.test(trimmed) || /\b(?:accept|decline|stage|mission|deliver|abandon)\s+[a-z0-9_:-]{6,}/i.test(trimmed);
  if (!looksRaw) return trimmed;
  const label = (title ?? "").trim() || uiText(lang, "Quest", "Nhiệm vụ", "任务");
  if (action === "accept") return uiText(lang, `Accepted: ${label}`, `Đã nhận: ${label}`, `已接取：${label}`);
  if (action === "decline") return uiText(lang, `Declined: ${label}`, `Đã từ chối: ${label}`, `已婉拒：${label}`);
  if (action === "stage") return uiText(lang, `Advanced: ${label}`, `Đã tiến triển: ${label}`, `已推进：${label}`);
  if (action === "mission") return uiText(lang, `Completed stage: ${label}`, `Đã hoàn thành bước: ${label}`, `已完成任务步骤：${label}`);
  if (action === "deliver") return uiText(lang, `Delivered: ${label}`, `Đã giao: ${label}`, `已交付：${label}`);
  return uiText(lang, `Abandoned: ${label}`, `Đã từ bỏ: ${label}`, `已放弃：${label}`);
}

function SectionHeading({ icon, title, topGap = false }: { readonly icon: string; readonly title: string; readonly topGap?: boolean }) {
  return (
    <h3 className="ttd-quests-sec-hdr" style={topGap ? { marginTop: 8 } : undefined}>
      <img src={icon} alt="" aria-hidden="true" width={18} height={18} style={{ objectFit: "contain" }} />
      <span className="ttd-quests-sec-title">{title}</span>
      <span className="ttd-quests-sec-filigree" aria-hidden="true" />
    </h3>
  );
}

function QuestsPanel({ locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const [activeTab, setActiveTab] = useState<QuestSectionId>("journal");
  const [sortBy, setSortBy] = useState<QuestSortMode>("expiry");
  const [boardPage, setBoardPage] = useState(0);
  const [selectedIssuerId, setSelectedIssuerId] = useState<string>("");
  const [declinedIds, setDeclinedIds] = useState<ReadonlySet<string>>(() => new Set());
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyKey, setBusyKey] = useState<string | null>(null);

  useEffect(() => {
    void warmImageUrls(["/assets/icons/ui/win_quests.png", "/assets/icons/ui/bubble_people.png", "/assets/icons/ui/bubble_sect.png", "/assets/icons/ui/bubble_work.png", "/assets/icons/ui/win_news.png", "/assets/icons/ui/achievement_earned.png", "/assets/ui/ornaments/seal_jade.png"]);
  }, []);

  const query = useWindowQuery<QuestsView & { readonly kind: "quests_state" }>("quests_state", { kind: "quests_state" });
  const worldQuery = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>("quests_world_time", { kind: "world_summary" });
  const currentAbsSeason = worldQuery.data !== null ? worldQuery.data.year * SEASONS_PER_YEAR + worldQuery.data.season : null;
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>("quests_player_loc", { kind: "character_detail", person_id: null });
  const playerLoc = playerQuery.data?.location_id ?? null;
  const placeQuery = useWindowQuery<ExtendedPlaceDetailView & { readonly kind: "place_detail" }>(`place_detail:quests_loc:${playerLoc ?? "none"}`, { kind: "place_detail", place_id: playerLoc ?? "" }, playerLoc !== null && playerLoc.length > 0);
  const hasStructuredPlaceResidents = Array.isArray(placeQuery.data?.residents) && placeQuery.data.residents.length > 0;
  const npcQuery = useWindowQuery<CharacterFinderView & { readonly kind: "character_finder" }>("quests_work_issuers", { kind: "character_finder", query: "", realm_filter: null, sect_filter: null, alive_only: true, offset: 0, limit: 500 }, !hasStructuredPlaceResidents);

  const playerSectId = playerQuery.data?.sect_id ?? null;
  const playerId = playerQuery.data?.person_id ?? null;
  const issuerCandidates = useMemo(() => {
    if (playerLoc === null || playerLoc.length === 0) return [];
    const fromPlace = placeQuery.data?.residents;
    if (Array.isArray(fromPlace) && fromPlace.length > 0) return fromPlace.filter((r) => r.person_id !== playerId && Reflect.get(r, "is_beast") !== true);
    return (npcQuery.data?.rows ?? []).filter((r) => r.person_id !== playerId && r.location_id === playerLoc && !r.is_beast).map((r) => ({ person_id: r.person_id, name: r.name }));
  }, [npcQuery.data?.rows, placeQuery.data?.residents, playerId, playerLoc]);
  const placeResidentCount = placeQuery.data?.resident_count ?? 0;
  const activeIssuerId = selectedIssuerId.length > 0 && issuerCandidates.some((c) => c.person_id === selectedIssuerId) ? selectedIssuerId : (issuerCandidates[0]?.person_id ?? "");

  const runQuestAction = async (questId: string, action: "accept" | "decline" | "stage" | "mission" | "deliver" | "abandon", title?: string): Promise<void> => {
    setBusyKey(`${action}:${questId}`);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({ kind: "quest_action", quest_id: questId, action });
    setBusyKey(null);
    if (action === "decline" && res.ok) setDeclinedIds((prev) => new Set(prev).add(questId));
    setCmdStatus(res.ok ? { ...res, message: formatQuestActionBanner(action, title, res.message, lang) } : res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) query.refetch();
  };

  const runTravelToPlace = async (placeId: string): Promise<void> => {
    setBusyKey(`travel:${placeId}`);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({ kind: "run_turn_verb", verb: { kind: "travel" }, count: 1, target_id: placeId });
    setBusyKey(null);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) { query.refetch(); playerQuery.refetch(); }
  };

  const askForWork = async (): Promise<void> => {
    if (activeIssuerId.length === 0) {
      setCmdStatus({ ok: false, message: uiText(lang, "No colocated cultivator available to ask for work.", "Không có tu sĩ cùng địa điểm để hỏi việc.", "附近暂无可询问差事的修士。"), errorCode: "person_not_found" });
      playUiCue("refusal");
      return;
    }
    setBusyKey("__ask_work__");
    setCmdStatus(null);
    const res = await dispatchWindowCommand({ kind: "world_misc_op", op: "quest_ask_work", target_id: activeIssuerId, aux_id: null, flag: null });
    setBusyKey(null);
    setCmdStatus(res.ok ? { ...res, message: formatQuestActionBanner("accept", undefined, res.message, lang) } : res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) query.refetch();
  };

  const data: ExtendedQuestsView | null = query.data;
  const stories = useMemo(() => resolveActiveStories(data, currentAbsSeason), [currentAbsSeason, data]);
  const rumorLeads = useMemo(() => resolveRumorLeads(data, playerLoc), [data, playerLoc]);

  const { activeQuests, archivedQuests } = useMemo(() => {
    if (data === null) return { activeQuests: [], archivedQuests: [] };
    const active = data.active_quests.filter((q) => !isCompletedStatus(q.status) && !isFailedStatus(q.status));
    const archived = data.active_quests.filter((q) => isCompletedStatus(q.status) || isFailedStatus(q.status));
    const sorted = [...active].sort((a, b) => {
      if (sortBy === "reward") {
        const ra = a.reward_lt ?? 0;
        const rb = b.reward_lt ?? 0;
        if (rb !== ra) return rb - ra;
        return (b.total_stages ?? 1) - (a.total_stages ?? 1) || (b.progress_pct ?? 0) - (a.progress_pct ?? 0);
      }
      if (sortBy === "realm") return (b.realm_index ?? 0) - (a.realm_index ?? 0) || a.title.localeCompare(b.title);
      if (sortBy === "stage") return a.stage.localeCompare(b.stage);
      return (a.deadline_season ?? Number.MAX_SAFE_INTEGER) - (b.deadline_season ?? Number.MAX_SAFE_INTEGER);
    });
    return { activeQuests: sorted, archivedQuests: archived };
  }, [data, sortBy]);

  const atPlayerSectHall = playerSectId !== null && placeQuery.data !== null && (placeQuery.data.owner_sect_id === playerSectId || placeQuery.data.hall_of === playerSectId);
  const dedupedOffers = useMemo(() => (data === null ? [] : deduplicateQuestBoardOffers(data.board_offers).filter((o) => !declinedIds.has(o.offer_id))), [data, declinedIds]);
  const { personalOffers, boardPostings } = useMemo(() => {
    const list = dedupedOffers.map((offer) => ({ offer, isLocal: isOfferLocal(offer, playerLoc, playerSectId, atPlayerSectHall) }));
    list.sort((a, b) => {
      if (sortBy === "reward" && b.offer.reward_lt !== a.offer.reward_lt) return b.offer.reward_lt - a.offer.reward_lt;
      if (sortBy === "realm" && (b.offer.realm_index ?? 0) !== (a.offer.realm_index ?? 0)) return (b.offer.realm_index ?? 0) - (a.offer.realm_index ?? 0);
      if (sortBy === "stage" && a.offer.kind !== b.offer.kind) return a.offer.kind.localeCompare(b.offer.kind);
      return Number(b.isLocal) - Number(a.isLocal);
    });
    return { personalOffers: list.filter((x) => isPersonalOffer(x.offer)), boardPostings: list.filter((x) => !isPersonalOffer(x.offer)) };
  }, [atPlayerSectHall, dedupedOffers, playerLoc, playerSectId, sortBy]);

  useWindowDynamicTitle(
    activeTab === "journal" ? uiText(lang, `Quests — Journal (${activeQuests.length}/${ACTIVE_CAP})`, `Nhiệm Vụ — Nhật Ký (${activeQuests.length}/${ACTIVE_CAP})`, `任务 — 日志 (${activeQuests.length}/${ACTIVE_CAP})`)
      : activeTab === "offers" ? uiText(lang, "Quests — Offers", "Nhiệm Vụ — Đề Nghị", "任务 — 委托邀请")
        : activeTab === "board" ? uiText(lang, "Quests — Board", "Nhiệm Vụ — Bảng Ủy Thác", "任务 — 委托榜")
          : uiText(lang, `Quests — Stories (${stories.length})`, `Nhiệm Vụ — Cốt Truyện (${stories.length})`, `任务 — 剧情线 (${stories.length})`),
  );

  const pageCount = Math.max(1, Math.ceil(boardPostings.length / BOARD_PAGE_SIZE));
  const clampedPage = Math.min(boardPage, pageCount - 1);
  const pagedBoard = boardPostings.slice(clampedPage * BOARD_PAGE_SIZE, (clampedPage + 1) * BOARD_PAGE_SIZE);
  const pinnedCandidate = activeTab === "offers" ? personalOffers.find((x) => x.isLocal)?.offer ?? null : activeTab === "board" ? boardPostings.find((x) => x.isLocal)?.offer ?? null : null;

  const renderAskWorkBar = () => (
    <div className="ttd-quests-ask-bar" data-testid="quests-ask-work-bar">
      <span className="ttd-quests-ask-label">
        <img src="/assets/icons/ui/bubble_work.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
        {uiText(lang, "Ask a local cultivator for work", "Hỏi tu sĩ địa phương nhận việc", "向当地修士询问差事")}
      </span>
      <div className="ttd-quests-ask-controls">
        {issuerCandidates.length > 0 && (
          <select className="ttd-quests-ask-select" value={activeIssuerId} aria-label={uiText(lang, "NPC to ask for work", "Người hỏi việc", "询问对象")} data-testid="quest-issuer-select" onChange={(ev) => setSelectedIssuerId(ev.target.value)}>
            {issuerCandidates.map((c) => <option key={c.person_id} value={c.person_id}>{c.name}</option>)}
          </select>
        )}
        <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={locked || busyKey !== null || activeIssuerId.length === 0} title={activeIssuerId.length === 0 && !hasStructuredPlaceResidents && placeResidentCount > 0 ? uiText(lang, `${placeResidentCount} resident(s) here — open Character to ask locals.`, `Có ${placeResidentCount} cư dân tại đây — mở Nhân Vật để hỏi.`, `本地有 ${placeResidentCount} 名居民——可打开人物面板询问。`) : undefined} data-testid="btn-quest-ask-work" onClick={() => void askForWork()}>
          <img src="/assets/icons/ui/bubble_work.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ marginRight: 3 }} />
          {uiText(lang, "Ask for Work", "Hỏi việc", "询问差事")}
        </button>
      </div>
    </div>
  );

  const tabButtons = (
    <>
      <button type="button" role="tab" aria-selected={activeTab === "journal"} className={`ttd-v1-tab ttd-quests-nav-btn${activeTab === "journal" ? " ttd-v1-tab-active" : ""}`} data-testid="quests-tab-active" onClick={() => { setActiveTab("journal"); playUiCue("tab_switch"); }}>
        <img src="/assets/icons/ui/win_quests.png" alt="" aria-hidden="true" width={16} height={16} />
        {uiText(lang, "Journal", "Nhật Ký", "日志")} [{activeQuests.length}/{ACTIVE_CAP}]
      </button>
      <button type="button" role="tab" aria-selected={activeTab === "offers"} className={`ttd-v1-tab ttd-quests-nav-btn${activeTab === "offers" ? " ttd-v1-tab-active" : ""}`} data-testid="quests-tab-available" onClick={() => { setActiveTab("offers"); playUiCue("tab_switch"); }}>
        <img src="/assets/icons/ui/bubble_people.png" alt="" aria-hidden="true" width={16} height={16} />
        {uiText(lang, "Offers", "Đề Nghị", "邀请")} [{personalOffers.length}]
      </button>
      <button type="button" role="tab" aria-selected={activeTab === "board"} className={`ttd-v1-tab ttd-quests-nav-btn${activeTab === "board" ? " ttd-v1-tab-active" : ""}`} data-testid="quests-tab-completed" onClick={() => { setActiveTab("board"); playUiCue("tab_switch"); }}>
        <img src="/assets/icons/ui/bubble_sect.png" alt="" aria-hidden="true" width={16} height={16} decoding="sync" />
        {uiText(lang, "Board", "Bảng Ủy Thác", "委托榜")} [{boardPostings.length}]
      </button>
      <button type="button" role="tab" aria-selected={activeTab === "stories"} className={`ttd-v1-tab ttd-quests-nav-btn${activeTab === "stories" ? " ttd-v1-tab-active" : ""}`} data-testid="quests-tab-failed" onClick={() => { setActiveTab("stories"); playUiCue("tab_switch"); }}>
        <img src="/assets/icons/ui/win_news.png" alt="" aria-hidden="true" width={16} height={16} />
        {uiText(lang, "Stories", "Cốt Truyện", "剧情")} [{stories.length}]
      </button>
    </>
  );

  return (
    <div className="ttd-quests-shell" data-testid="window-quests">
      <div className="ttd-quests-header-row">
        <div className="ttd-quests-summary">
          <span className="ttd-quests-summary-item"><img src="/assets/icons/ui/win_quests.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" /><span>{uiText(lang, "Active", "Đang làm", "进行中")}:</span><span><strong data-testid="quests-active-count">{activeQuests.length}</strong>/{ACTIVE_CAP}</span></span>
          <span className="ttd-quests-sep" aria-hidden="true">·</span>
          <span className="ttd-quests-summary-item"><img src="/assets/icons/ui/bubble_people.png" alt="" aria-hidden="true" width={14} height={14} />{uiText(lang, "Offers", "Đề nghị", "邀请")}: {personalOffers.length}</span>
          <span className="ttd-quests-sep" aria-hidden="true">·</span>
          <span className="ttd-quests-summary-item"><img src="/assets/icons/ui/bubble_sect.png" alt="" aria-hidden="true" width={14} height={14} />{uiText(lang, "Board", "Bảng", "委托榜")}: <span data-testid="quests-board-count">{boardPostings.length}</span></span>
          <span className="ttd-quests-sep" aria-hidden="true">·</span>
          <span className="ttd-quests-summary-item"><img src="/assets/icons/ui/win_news.png" alt="" aria-hidden="true" width={14} height={14} />{uiText(lang, "Story Chains", "Chuỗi truyện", "剧情线")}: <strong data-testid="quests-story-count">{stories.length}</strong></span>
        </div>
        <select className="ttd-quests-sort-select" value={sortBy} aria-label={uiText(lang, "Sort quests", "Sắp xếp nhiệm vụ", "任务排序")} data-testid="quests-sort-select" onChange={(ev) => setSortBy(ev.target.value as QuestSortMode)}>
          <option value="expiry">{uiText(lang, "Expiry", "Hạn chót", "按期限")}</option>
          <option value="reward">{uiText(lang, "Reward", "Phần thưởng", "按报酬")}</option>
          <option value="realm">{uiText(lang, "Realm", "Cảnh giới", "按境界")}</option>
          <option value="stage">{uiText(lang, "Stage", "Giai đoạn", "按阶段")}</option>
        </select>
      </div>

      {(cmdStatus !== null || (query.loading && data === null) || query.error !== null) && (
        <div className="ttd-quests-status-wrap">
          {cmdStatus !== null && <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="quests-command-status">{cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}</div>}
          {query.loading && data === null && <div style={NOTICE_STYLE}>{uiText(lang, "Loading quests & boards...", "Đang tải nhiệm vụ...", "正在载入任务...")}</div>}
          {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}</div>}
        </div>
      )}

      <div className="ttd-quests-body">
        <QuestSidebar
          lang={lang}
          tabButtons={tabButtons}
          storyCount={stories.length}
          stories={stories}
          activeCount={activeQuests.length}
          activeCap={ACTIVE_CAP}
          gainTotalW={data?.gain_total_w ?? 0}
          gainCapW={data?.gain_cap_w ?? 48}
          onOpenStories={() => { setActiveTab("stories"); playUiCue("tab_switch"); }}
        />
        <section className="ttd-v1-inset ttd-quests-inset ttd-quests-main">
          <div className="ttd-quests-scroll">
            {activeTab === "journal" && (
              <>
                <SectionHeading icon="/assets/icons/ui/win_quests.png" title={uiText(lang, `Active Quest Journal (${activeQuests.length}/${ACTIVE_CAP})`, `Nhật Ký Nhiệm Vụ (${activeQuests.length}/${ACTIVE_CAP})`, `进行中任务 (${activeQuests.length}/${ACTIVE_CAP})`)} />
                {activeQuests.length === 0 ? (
                  <div style={{ display: "flex", flexDirection: "column", alignItems: "flex-start", gap: 8 }}>
                    <p className="ttd-quests-empty">{uiText(lang, "No active quests yet. Check Offers or the local Quest Board at your current location.", "Chưa có nhiệm vụ đang nhận. Hãy xem Đề Nghị hoặc Bảng Ủy Thác tại địa điểm hiện tại.", "暂无进行中任务。请查看委托邀请或当前地点的委托榜。")}</p>
                    <button type="button" className="ttd-wood-btn" data-testid="btn-quests-empty-open-board" onClick={() => { setActiveTab("board"); playUiCue("tab_switch"); }}>
                      <img src="/assets/icons/ui/bubble_sect.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                      {uiText(lang, `Open Quest Board (${boardPostings.length}) ›`, `Mở Bảng Ủy Thác (${boardPostings.length}) ›`, `打开委托榜 (${boardPostings.length}) ›`)}
                    </button>
                  </div>
                ) : activeQuests.map((q) => (
                  <ActiveQuestCard
                    key={q.quest_id} quest={q} lang={lang} busy={locked || busyKey !== null} currentAbsSeason={currentAbsSeason} playerLoc={playerLoc}
                    onAdvance={(id) => void runQuestAction(id, "stage", q.title)}
                    onMission={(id) => void runQuestAction(id, "mission", q.title)}
                    onTravel={(pid) => void runTravelToPlace(pid)}
                    onDeliver={(id) => void runQuestAction(id, "deliver", q.title)}
                    onAbandon={(id) => void runQuestAction(id, "abandon", q.title)}
                  />
                ))}
                {archivedQuests.length > 0 && (
                  <>
                    <SectionHeading icon="/assets/icons/ui/badge_verdict_yes.png" topGap title={uiText(lang, `Completed & Past (${archivedQuests.length})`, `Đã Qua (${archivedQuests.length})`, `历史任务 (${archivedQuests.length})`)} />
                    {archivedQuests.map((q) => <ActiveQuestCard key={q.quest_id} quest={q} lang={lang} busy={false} onDeliver={() => undefined} onAbandon={() => undefined} />)}
                  </>
                )}
              </>
            )}

            {activeTab === "offers" && (
              <>
                <SectionHeading icon="/assets/icons/ui/bubble_people.png" title={uiText(lang, `Personal & Sect Offers (${personalOffers.length})`, `Đề Nghị Nhiệm Vụ (${personalOffers.length})`, `个人与宗门邀请 (${personalOffers.length})`)} />
                {renderAskWorkBar()}
                {personalOffers.length === 0 ? (
                  <p className="ttd-quests-empty">{uiText(lang, "No quest offers right now. Meet cultivators or ask for work to receive personal and sect commissions.", "Hiện chưa có lời mời nhiệm vụ. Hãy gặp tu sĩ hoặc hỏi việc để nhận ủy thác.", "目前暂无任务邀请。结识修士或询问差事以获取个人与宗门委托。")}</p>
                ) : personalOffers.map(({ offer, isLocal }) => (
                  <QuestBoardCard key={`${offer.board_id}:${offer.offer_id}`} offer={offer} isLocal={isLocal} lang={lang} busy={locked || busyKey !== null} currentAbsSeason={currentAbsSeason} onAccept={(id) => void runQuestAction(id, "accept", offer.title)} onDecline={(id) => void runQuestAction(id, "decline", offer.title)} />
                ))}
                <RegionalRumorLeadsPanel leads={rumorLeads} lang={lang} />
              </>
            )}

            {activeTab === "board" && (
              <>
                <SectionHeading icon="/assets/icons/ui/bubble_sect.png" title={uiText(lang, `Local & Regional Quest Board (${boardPostings.length})`, `Bảng Ủy Thác (${boardPostings.length})`, `委托榜 (${boardPostings.length})`)} />
                {renderAskWorkBar()}
                {boardPostings.length === 0 ? (
                  <p className="ttd-quests-empty">{uiText(lang, "There are no postings on the quest board here.", "Hiện không có ủy thác nào trên bảng tại đây.", "此处委托榜暂无张贴的任务。")}</p>
                ) : (
                  <>
                    {pagedBoard.map(({ offer, isLocal }) => (
                      <QuestBoardCard key={`${offer.board_id}:${offer.offer_id}`} offer={offer} isLocal={isLocal} lang={lang} busy={locked || busyKey !== null} currentAbsSeason={currentAbsSeason} onAccept={(id) => void runQuestAction(id, "accept", offer.title)} onDecline={(id) => void runQuestAction(id, "decline", offer.title)} />
                    ))}
                    {pageCount > 1 && (
                      <div className="ttd-quests-pager">
                        <button type="button" className="ttd-wood-btn" disabled={clampedPage === 0} onClick={() => setBoardPage((p) => Math.max(0, p - 1))}>{uiText(lang, "‹ Prev", "‹ Trước", "‹ 上一页")}</button>
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{clampedPage + 1} / {pageCount} ({boardPostings.length})</span>
                        <button type="button" className="ttd-wood-btn" disabled={clampedPage + 1 >= pageCount} onClick={() => setBoardPage((p) => Math.min(pageCount - 1, p + 1))}>{uiText(lang, "Next ›", "Tiếp ›", "下一页 ›")}</button>
                      </div>
                    )}
                  </>
                )}
                <RegionalRumorLeadsPanel leads={rumorLeads} lang={lang} />
              </>
            )}

            {activeTab === "stories" && (
              <>
                <SectionHeading icon="/assets/icons/ui/win_news.png" title={uiText(lang, `Story Chains (${stories.length})`, `Chuỗi Cốt Truyện (${stories.length})`, `剧情线 (${stories.length})`)} />
                {stories.length === 0 ? (
                  <p className="ttd-quests-empty">{uiText(lang, "No active story chains yet. Explore the world, converse with cultivators, or follow fortuitous encounters to begin new storylines.", "Chưa có chuỗi cốt truyện nào đang diễn ra. Hãy du lịch, trò chuyện với tu sĩ hoặc theo cơ duyên để mở tuyến truyện mới.", "暂无进行中的剧情线。游历天下、与修士交谈或追寻机缘以开启新剧情。")}</p>
                ) : stories.map((st) => <StoryCard key={st.story_id} story={st} lang={lang} />)}
              </>
            )}
          </div>
        </section>
      </div>

      <WindowHostFooter>
        <div className="ttd-quests-footer">
          <div className="ttd-quests-footer-info">
            <img src="/assets/icons/ui/win_quests.png" alt="" aria-hidden="true" width={14} height={14} />
            <span>{uiText(lang, "Quests (J) · Max 3 active", "Nhiệm vụ (J) · Tối đa 3 đang làm", "任务 (J) · 最多同时进行 3 项")}</span>
          </div>
          {pinnedCandidate !== null && (
            <div style={{ display: "inline-flex", gap: 6, alignItems: "center" }}>
              <button type="button" className="ttd-wood-btn" disabled={locked || busyKey !== null} data-testid="btn-quests-footer-decline" onClick={() => void runQuestAction(pinnedCandidate.offer_id, "decline", pinnedCandidate.title)}>
                {uiText(lang, "Decline", "Từ chối", "婉拒")}
              </button>
              <button type="button" className="ttd-btn-gold" disabled={locked || busyKey !== null} data-testid="btn-quests-footer-accept" onClick={() => void runQuestAction(pinnedCandidate.offer_id, "accept", pinnedCandidate.title)}>
                <img src="/assets/ui/ornaments/seal_jade.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                {uiText(lang, "Accept", "Nhận", "接取")}
              </button>
            </div>
          )}
        </div>
      </WindowHostFooter>
    </div>
  );
}

export default QuestsPanel;
