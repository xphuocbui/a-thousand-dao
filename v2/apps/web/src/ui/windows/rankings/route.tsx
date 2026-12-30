/**
 * Auto-registered `rankings` v1-clone panel backed by live `ViewReq::Rankings`.
 * Cross-references `economy_detail`, `world_legends`, `observer_dashboard`, and
 * `character_detail` for live Sect Hegemony columns, stale detection, observer labels,
 * champion badges, provisional `~` rows, separate Apex `Realm` column, and unified
 * `effectiveSubjectId` highlighting + `Jump to me` search clear/focus.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { CharacterView, EconomyDetailView, ObserverDashboardView, RankingsView, WorldLegendsView, WorldSummaryView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import { useSimSession } from "../../hud/use_world_session.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { useManagedTimeout } from "../../components/use_transient_flag.js";
import { usePortraitManifest } from "../character/use_portrait_manifest.js";
import {
  ERROR_NOTICE_STYLE, InlineSymbol, NOTICE_STYLE, PILL_BADGE_STYLE, VirtualList,
  dispatchWindowCommand, formatNum, formatRealm, formatUserCommandError, navigateToWindow,
  resolvePortraitUrl, uiText, useResolvedSubject, useWindowLocale, useWindowQuery,
  useWindowRuntimeEpoch, warmImageUrls,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  RANKINGS_APEX_GRID_COLUMNS, RANKINGS_APEX_MORTAL_GRID_COLUMNS, RANKINGS_GRID_COLUMNS,
  RANKINGS_MORTAL_GRID_COLUMNS, RankingsDayOneEmptyState, RankingsPodiumStrip,
  RankingsTableHeader, SectHegemonyTable, realmRingVar,
} from "./RankingsPodiumAndTable.js";
import {
  computeChampionCountsByPerson, computeSectHegemonyRows, computeSubjectPageOffset,
  filterSectHegemonyRows, formatChallengeReason, formatRankingsSeasonBadge,
  formatRatingBreakdownTooltip, isRankingsDayOneEmpty, isRowProvisional, mapServerSectHegemony,
  resolveJumpToMeState, resolvePendingJumpStep, shouldShowChampionCrownBadge,
  type ExtendedRankingRowDto,
} from "./rankings_helpers.js";
import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";

export { formatRankingsSeasonBadge };

export const route: WindowRouteMeta = { kind: "rankings", surface: "panel", hotkey: "k", titleKey: "ui.rankings.title" };

const PAGE_LIMIT = 500;
type LadderTabId = "power" | "sects" | "talents";

const REALM_TABS: ReadonlyArray<{ readonly realm: number; readonly en: string; readonly vi: string; readonly zh: string; readonly iconUrl: string }> = [
  { realm: 0, en: "Qi Refining", vi: "Luyện Khí", zh: "炼气", iconUrl: "/assets/icons/symbols/realm_luyen_khi.png" },
  { realm: 1, en: "Foundation", vi: "Trúc Cơ", zh: "筑基", iconUrl: "/assets/icons/symbols/realm_truc_co.png" },
  { realm: 2, en: "Golden Core", vi: "Kết Đan", zh: "结丹", iconUrl: "/assets/icons/symbols/realm_ket_dan.png" },
  { realm: 3, en: "Nascent Soul", vi: "Nguyên Anh", zh: "元婴", iconUrl: "/assets/icons/symbols/realm_nguyen_anh.png" },
  { realm: 4, en: "Deity Transformation", vi: "Hóa Thần", zh: "化神", iconUrl: "/assets/icons/symbols/realm_hoa_than.png" },
];

function rankMedalUrl(rank: number): string | null {
  if (rank === 1) return "/assets/icons/ui/medal_rank_1_gold.png";
  if (rank === 2) return "/assets/icons/ui/medal_rank_2_silver.png";
  if (rank === 3) return "/assets/icons/ui/medal_rank_3_bronze.png";
  return null;
}

export function computeRankingRowPresentation(params: {
  readonly ladderTab: LadderTabId; readonly searchFold: string; readonly offset: number; readonly idx: number; readonly rowRank: number;
}): { readonly displayRank: number; readonly showMedal: boolean; readonly showOriginalRank: boolean } {
  const isFiltered = params.searchFold.length > 0;
  const isResorted = params.ladderTab !== "power";
  const displayRank = isResorted ? params.offset + params.idx + 1 : params.rowRank;
  const showMedal = !isFiltered && params.ladderTab !== "sects" && displayRank <= 3;
  const showOriginalRank = isResorted && displayRank !== params.rowRank;
  return { displayRank, showMedal, showOriginalRank };
}

function RankingsPanel({ subject, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const { observerModeActive } = useSimSession();
  const { worldResetEpoch } = useWindowRuntimeEpoch();
  const resolvedSubject = useResolvedSubject("rankings", subject);
  const [ladderTab, setLadderTab] = useState<LadderTabId>("power");
  const [realmFilter, setRealmFilter] = useState<number | null>(null);
  const [searchFold, setSearchFold] = useState("");
  const [searchResetKey, setSearchResetKey] = useState(0);
  const [pendingJumpId, setPendingJumpId] = useState<string | null>(null);
  const [challengingId, setChallengingId] = useState<string | null>(null);
  const [challengeFeedback, setChallengeFeedback] = useState<{ readonly ok: boolean; readonly text: string } | null>(null);
  const [offset, setOffset] = useState(0);
  const [listHeight, setListHeight] = useState(420);
  const portraitManifest = usePortraitManifest();
  const listContainerRef = useRef<HTMLDivElement | null>(null);
  const unfilteredBoardRankRef = useRef<Map<string, number | null>>(new Map());

  useEffect(() => {
    void warmImageUrls([...REALM_TABS.map((r) => r.iconUrl), "/assets/icons/ui/medal_rank_1_gold.png", "/assets/icons/ui/medal_rank_2_silver.png", "/assets/icons/ui/medal_rank_3_bronze.png", "/assets/icons/ui/win_rankings.png", "/assets/icons/ui/win_sect.png", "/assets/icons/ui/medallion_realm_power.png"]);
  }, []);

  useEffect(() => {
    const el = listContainerRef.current;
    if (el === null || typeof ResizeObserver === "undefined") return undefined;
    const obs = new ResizeObserver((entries) => {
      const h = entries[0]?.contentRect.height ?? 0;
      if (h >= 120) setListHeight(Math.floor(h));
    });
    obs.observe(el);
    return () => obs.disconnect();
  }, [ladderTab, offset, searchFold]);

  useEffect(() => {
    const onKey = (ev: KeyboardEvent) => {
      if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "f") {
        const el = document.getElementById("rankings-search-input");
        if (el instanceof HTMLInputElement) { ev.preventDefault(); el.focus(); }
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);

  const wireQuery = ladderTab === "power" && searchFold.length > 0 ? searchFold : null;
  const query = useWindowQuery<RankingsView & { readonly kind: "rankings" }>(
    `rankings:${realmFilter === null ? "all" : realmFilter}:${offset}:${wireQuery ?? ""}:${resolvedSubject}`,
    {
      kind: "rankings",
      realm_filter: realmFilter,
      offset,
      limit: PAGE_LIMIT,
      query: wireQuery,
      subject_id: resolvedSubject.length > 0 ? resolvedSubject : null,
    },
  );
  const data = query.data;
  const hasServerSectHegemony = Array.isArray(data?.sect_hegemony);
  const economyQuery = useWindowQuery<EconomyDetailView & { readonly kind: "economy_detail" }>("rankings_economy", { kind: "economy_detail" }, data !== null && !hasServerSectHegemony);
  const legendsQuery = useWindowQuery<WorldLegendsView & { readonly kind: "world_legends" }>("rankings_legends", { kind: "world_legends" }, data !== null && !hasServerSectHegemony);
  const observerQuery = useWindowQuery<ObserverDashboardView & { readonly kind: "observer_dashboard" }>("rankings_observer", { kind: "observer_dashboard" });
  const worldQuery = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>("rankings_world", { kind: "world_summary" });
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>("rankings_player", { kind: "character_detail", person_id: null });

  const rows = useMemo(() => (data?.rows ?? []) as readonly ExtendedRankingRowDto[], [data?.rows]);
  const observerMode = observerQuery.data?.observer_mode ?? observerModeActive;
  const currentAbsSeason = worldQuery.data !== null ? worldQuery.data.year * 4 + worldQuery.data.season : null;
  const isBatchStale = data !== null && data.ratings_season > 0 && currentAbsSeason !== null && currentAbsSeason - data.ratings_season > 4;

  useEffect(() => {
    if (data !== null && offset > 0 && offset >= data.total) {
      setOffset(data.total <= 0 ? 0 : Math.floor((data.total - 1) / PAGE_LIMIT) * PAGE_LIMIT);
    }
  }, [data, offset]);

  const championByPerson = useMemo(() => computeChampionCountsByPerson(rows), [rows]);

  const displayRows = useMemo(() => {
    if (searchFold.length === 0) return rows;
    return rows.filter((r) => fold(r.name).includes(searchFold) || fold(r.sect_name ?? "").includes(searchFold) || fold(r.person_id).includes(searchFold));
  }, [rows, searchFold]);

  useEffect(() => {
    const topUrls = displayRows.slice(0, 20).map((row) => resolvePortraitUrl({ person_id: row.person_id, name: row.name, age: row.age ?? 30, realm_index: row.realm_index, sect_id: row.sect_id, sect_name: row.sect_name, sex: row.sex ?? null, portrait_path: row.portrait_path ?? null }));
    if (topUrls.length > 0) void warmImageUrls(topUrls);
  }, [displayRows, portraitManifest]);

  const sectSummary = useMemo(() => {
    const base = Array.isArray(data?.sect_hegemony)
      ? mapServerSectHegemony(data.sect_hegemony)
      : computeSectHegemonyRows({ rows, economyData: economyQuery.data, legendsData: legendsQuery.data, championByPerson, playerSectId: playerQuery.data?.sect_id ?? null });
    return filterSectHegemonyRows(base, searchFold);
  }, [championByPerson, data?.sect_hegemony, economyQuery.data, legendsQuery.data, playerQuery.data?.sect_id, rows, searchFold]);

  // Unified subject ID + authoritative server `subject_rank` / `subject_row` (works past rank 500, `T-082`).
  const effectiveSubjectId = resolvedSubject.length > 0 ? resolvedSubject : (data?.subject_row?.person_id ?? playerQuery.data?.person_id ?? "");
  const subjectRow = useMemo(
    () => (data?.subject_row as ExtendedRankingRowDto | null | undefined) ?? (effectiveSubjectId.length === 0 ? null : rows.find((r) => r.person_id === effectiveSubjectId) ?? null),
    [data?.subject_row, effectiveSubjectId, rows],
  );
  const subjectRank = typeof data?.subject_rank === "number" && data.subject_rank >= 1 ? data.subject_rank : (subjectRow?.rank ?? null);
  const subjectPageOffset = computeSubjectPageOffset(subjectRank, PAGE_LIMIT);
  const boardKey = `${worldResetEpoch}:${realmFilter ?? "all"}:${resolvedSubject}`;
  if (wireQuery === null && data !== null) {
    unfilteredBoardRankRef.current.set(boardKey, subjectRank);
  }
  const jumpState = resolveJumpToMeState({
    effectiveSubjectId,
    subjectRank,
    subjectRow,
    searchFold,
    cachedUnfilteredRank: unfilteredBoardRankRef.current.get(boardKey),
    pageLimit: PAGE_LIMIT,
  });

  const focusLater = useManagedTimeout();
  useEffect(() => {
    if (ladderTab !== "power") return;
    const targetIdx = pendingJumpId === null ? -1 : displayRows.findIndex((r) => r.person_id === pendingJumpId);
    const step = resolvePendingJumpStep({
      pendingJumpId,
      searchFold,
      offset,
      subjectPageOffset,
      dataOffset: data?.offset ?? null,
      loading: query.loading,
      targetRowIndex: targetIdx,
    });
    if (step.kind === "wait") return;
    if (step.kind === "set_offset") {
      setOffset(step.offset);
      return;
    }
    if (step.kind === "clear") {
      setPendingJumpId(null);
      return;
    }
    const scroller = listContainerRef.current?.querySelector<HTMLElement>('[data-testid="rankings-virtual-list"]');
    if (scroller !== null && scroller !== undefined) {
      scroller.scrollTop = Math.max(0, step.index * 48 - Math.floor(listHeight / 3));
      focusLater(() => {
        const el = listContainerRef.current?.querySelector<HTMLElement>(`[data-testid="ranking-row-${pendingJumpId}"]`);
        el?.focus();
      }, 30);
      setPendingJumpId(null);
    }
  }, [data?.offset, displayRows, focusLater, ladderTab, listHeight, offset, pendingJumpId, query.loading, searchFold, subjectPageOffset]);

  const handleJumpToMe = () => {
    if (!jumpState.enabled) return;
    playUiCue("button_click");
    if (searchFold.length > 0) {
      setSearchFold("");
      setSearchResetKey((k) => k + 1);
    }
    if (ladderTab !== "power") setLadderTab("power");
    if (jumpState.targetOffset !== null && offset !== jumpState.targetOffset) {
      setOffset(jumpState.targetOffset);
    }
    setPendingJumpId(subjectRow?.person_id ?? effectiveSubjectId);
  };

  const handleChallengeForRank = async (target: ExtendedRankingRowDto): Promise<void> => {
    if (locked || observerMode || challengingId !== null || target.can_challenge_for_rank !== true) return;
    setChallengingId(target.person_id);
    setChallengeFeedback(null);
    const res = await dispatchWindowCommand({ kind: "challenge_for_rank", target_id: target.person_id });
    setChallengingId(null);
    if (res.ok) {
      playUiCue("button_click");
      setChallengeFeedback({ ok: true, text: res.message || uiText(lang, `Challenged ${target.name} for rank.`, `Đã khiêu chiến ${target.name}.`, `已向 ${target.name} 发起排位挑战。`) });
    } else {
      playUiCue("refusal");
      setChallengeFeedback({ ok: false, text: formatUserCommandError(res, lang) });
    }
  };

  const isDayOneEmpty = isRankingsDayOneEmpty(data, searchFold, realmFilter);
  const showPodium = ladderTab === "power" && searchFold.length === 0 && offset === 0 && displayRows.length > 0;
  const showApexRealmCol = ladderTab === "power" && realmFilter === null;
  const showChallengeCol = !observerMode && ladderTab === "power";
  const activeCols = showChallengeCol
    ? (showApexRealmCol ? RANKINGS_APEX_MORTAL_GRID_COLUMNS : RANKINGS_MORTAL_GRID_COLUMNS)
    : (showApexRealmCol ? RANKINGS_APEX_GRID_COLUMNS : RANKINGS_GRID_COLUMNS);

  return (
    <div data-testid="window-rankings" style={{ display: "flex", flexDirection: "column", gap: 8, flex: 1, minHeight: 0, height: "100%" }}>
      <div data-testid="rankings-standing-header" style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap", flexShrink: 0, paddingBottom: 2, borderBottom: "1px solid var(--ttd-parchment-border)" }}>
        <div style={{ display: "inline-flex", alignItems: "center", gap: 6, minWidth: 0 }}>
          <img src="/assets/icons/ui/win_rankings.png" alt="" aria-hidden="true" width={20} height={20} />
          {subjectRank !== null && (
            <span data-testid="rankings-subject-rank-badge" style={{ padding: "1px 7px", borderRadius: 2, backgroundColor: "var(--ttd-lacquer-header)", border: "1px solid var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}>
              #{subjectRank}
            </span>
          )}
          <span style={{ fontSize: "var(--ttd-text-small)", fontWeight: 600, color: "var(--ttd-ink-dark)" }}>
            {subjectRow !== null ? `${subjectRow.name} · ${formatNum(subjectRow.rating, 0)}` : uiText(lang, "Heavenly Rankings · Realm Combat Ratings", "Thiên Địa Bảng · Chiến Lực Toàn Cõi", "天地榜 · 天下修士战力榜")}
          </span>
        </div>
        {data !== null && (
          <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            <span data-testid="rankings-last-batch" style={{ fontSize: "var(--ttd-text-xs)", color: isBatchStale ? "var(--ttd-delta-warn)" : "var(--ttd-ink-gilt)", fontWeight: 600, fontVariantNumeric: "tabular-nums" }}>
              {uiText(lang, `Last batch: ${formatRankingsSeasonBadge(data.ratings_season, lang)} (${formatNum(data.total, 0)} rated)`, `Kỳ gần nhất: ${formatRankingsSeasonBadge(data.ratings_season, lang)} (${formatNum(data.total, 0)} tu sĩ)`, `最近批次：${formatRankingsSeasonBadge(data.ratings_season, lang)}（${formatNum(data.total, 0)} 人）`)}
            </span>
            {isBatchStale && (
              <span data-testid="rankings-stale-badge" style={{ ...PILL_BADGE_STYLE, color: "var(--ttd-delta-warn)", borderColor: "var(--ttd-delta-warn)" }}>
                <InlineSymbol id="time" size={12} /> {uiText(lang, "Stale", "Cũ", "待更新")}
              </span>
            )}
          </div>
        )}
      </div>

      <div role="tablist" aria-label={uiText(lang, "Ranking boards", "Các bảng xếp hạng", "榜单分页")} className="ttd-tab-bar" style={{ flexShrink: 0 }}>
        {REALM_TABS.map((rt) => {
          const active = ladderTab === "power" && realmFilter === rt.realm;
          return (
            <button key={rt.realm} type="button" role="tab" aria-selected={active} className={`ttd-v1-tab ${active ? "ttd-v1-tab-active" : ""}`} data-testid={`rankings-realm-${rt.realm}`} onClick={() => { setLadderTab("power"); setRealmFilter(rt.realm); setOffset(0); setPendingJumpId(null); playUiCue("tab_switch"); }}>
              <img src={rt.iconUrl} alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
              <span>{uiText(lang, rt.en, rt.vi, rt.zh)}</span>
            </button>
          );
        })}
        <button type="button" role="tab" aria-selected={ladderTab === "power" && realmFilter === null} className={`ttd-v1-tab ${ladderTab === "power" && realmFilter === null ? "ttd-v1-tab-active" : ""}`} data-testid="rankings-tab-power" onClick={() => { setLadderTab("power"); setRealmFilter(null); setOffset(0); setPendingJumpId(null); playUiCue("tab_switch"); }}>
          <img src="/assets/icons/ui/win_rankings.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
          <span>{uiText(lang, "Apex Board", "Vấn Đỉnh Bảng", "问鼎榜")}</span>
        </button>
        <button type="button" role="tab" aria-selected={ladderTab === "sects"} className={`ttd-v1-tab ${ladderTab === "sects" ? "ttd-v1-tab-active" : ""}`} data-testid="rankings-tab-sects" onClick={() => { setLadderTab("sects"); playUiCue("tab_switch"); }}>
          <img src="/assets/icons/ui/win_sect.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
          <span>{uiText(lang, "Sect Hegemony", "Cường Quyền Tông Môn", "宗门霸权")}</span>
        </button>
      </div>

      <div style={{ display: "flex", alignItems: "center", gap: 6, flexShrink: 0, flexWrap: "wrap" }}>
        <div style={{ flex: 1, minWidth: 180, display: "flex" }}>
          <UncontrolledTextInput
            key={searchResetKey}
            id="rankings-search-input"
            className="ttd-input"
            type="search"
            ariaLabel={uiText(lang, "Search rankings", "Tìm kiếm trên bảng", "搜索榜单")}
            placeholder={uiText(lang, "Search names... (Ctrl+F)", "Tìm danh tính... (Ctrl+F)", "搜索姓名... (Ctrl+F)")}
            debounceMs={80}
            onDebouncedChange={(_raw, folded) => { setSearchFold(folded); setOffset(0); setPendingJumpId(null); }}
          />
        </div>
        <button type="button" className="ttd-wood-btn" data-testid="btn-rankings-jump-to-me" disabled={!jumpState.enabled} onClick={handleJumpToMe} style={{ height: 32 }}>
          <img src="/assets/icons/ui/win_rankings.png" alt="" aria-hidden="true" width={15} height={15} />
          <span>{uiText(lang, "Jump to me", "Tới vị trí ta", "定位自己")}</span>
        </button>
        {ladderTab !== "sects" && data !== null && (offset > 0 || offset + PAGE_LIMIT < data.total) && (
          <div style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
            <button type="button" className="ttd-wood-btn" disabled={offset === 0} data-testid="btn-rankings-prev-page" onClick={() => setOffset((o) => Math.max(0, o - PAGE_LIMIT))}>‹</button>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>{offset + 1}–{Math.min(offset + data.rows.length, data.total)} / {data.total}</span>
            <button type="button" className="ttd-wood-btn" disabled={offset + PAGE_LIMIT >= data.total} data-testid="btn-rankings-next-page" onClick={() => setOffset((o) => o + PAGE_LIMIT)}>›</button>
          </div>
        )}
      </div>

      {data !== null && ladderTab === "sects" && !hasServerSectHegemony && data.total > PAGE_LIMIT && (
        <div style={NOTICE_STYLE} role="status" data-testid="rankings-sample-caveat">
          {uiText(lang, `Page sample (${data.rows.length} / ${data.total}): sect totals reflect the currently loaded page.`, `Mẫu trang (${data.rows.length} / ${data.total}): tổng tông môn tính trên trang hiện tại.`, `分页样本（${data.rows.length} / ${data.total}）：宗门汇总基于当前页。`)}
        </div>
      )}

      {challengeFeedback !== null && (
        <div style={challengeFeedback.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={challengeFeedback.ok ? "status" : "alert"} data-testid="rankings-challenge-feedback">
          {challengeFeedback.text}
        </div>
      )}

      {query.loading && data === null && <div style={NOTICE_STYLE}>{uiText(lang, "Loading live rankings...", "Đang tải bảng xếp hạng...", "正在载入榜单...")}</div>}
      <QueryErrorNotice query={query} lang={lang} />

      {data !== null && ladderTab === "sects" ? (
        <SectHegemonyTable sects={sectSummary} lang={lang} observerMode={observerMode} />
      ) : isDayOneEmpty ? (
        <RankingsDayOneEmptyState lang={lang} />
      ) : data !== null ? (
        <>
          {showPodium && <RankingsPodiumStrip rows={displayRows} lang={lang} championByPerson={championByPerson} />}
          <div className="ttd-v1-inset" style={{ flex: 1, minHeight: 0, display: "flex", flexDirection: "column", overflow: "hidden" }}>
            <RankingsTableHeader lang={lang} showRealmColumn={showApexRealmCol} observerMode={observerMode} showChallengeColumn={showChallengeCol} />
            <div ref={listContainerRef} style={{ flex: 1, minHeight: 0, overflow: "hidden" }}>
              <VirtualList
                items={displayRows}
                estimateSize={48}
                height={listHeight}
                overscan={10}
                testId="rankings-virtual-list"
                ariaLabel={uiText(lang, "Combat rankings ladder", "Bảng xếp hạng chiến lực", "战力排行榜")}
                getItemKey={(row) => row.person_id}
                style={{ border: "none", borderRadius: 0, backgroundColor: "transparent" }}
                emptyState={<div style={{ padding: 14, textAlign: "center", color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-compact)" }}>{uiText(lang, "No ranked cultivators match filter.", "Không có tu sĩ phù hợp.", "无符合条件的修士。")}</div>}
                renderItem={(row, idx) => {
                  const { displayRank, showMedal } = computeRankingRowPresentation({ ladderTab, searchFold, offset, idx, rowRank: row.rank });
                  const medal = showMedal ? rankMedalUrl(displayRank) : null;
                  const prov = isRowProvisional(row);
                  const champs = typeof row.champion_count === "number" ? row.champion_count : (championByPerson.get(row.person_id) ?? 0);
                  const showChampBadge = shouldShowChampionCrownBadge(displayRank, champs, medal !== null);
                  const portrait = resolvePortraitUrl({ person_id: row.person_id, name: row.name, age: row.age ?? 30, realm_index: row.realm_index, sect_id: row.sect_id, sect_name: row.sect_name, sex: row.sex ?? null, portrait_path: row.portrait_path ?? null });
                  const delta = row.prev_rating !== null ? row.rating - row.prev_rating : null;
                  const isSubject = effectiveSubjectId.length > 0 && row.person_id === effectiveSubjectId;
                  const isSelfRow = row.challenge_reason === "self" || (playerQuery.data?.person_id !== undefined && row.person_id === playerQuery.data.person_id);
                  const canChallenge = row.can_challenge_for_rank === true;
                  const challengeTipText = canChallenge
                    ? uiText(lang, `Issue a formal Challenge for Rank against ${row.name} (0.25 season).`, `Phát lời khiêu chiến xếp hạng tới ${row.name} (0,25 mùa).`, `向 ${row.name} 发起正式排位挑战（消耗 0.25 季）。`)
                    : formatChallengeReason(row.challenge_reason, lang);
                  const challengeTip = createTooltipTriggerProps<HTMLSpanElement>({
                    entityKey: `ui:rankings:challenge:${row.person_id}`,
                    inlineFallback: buildInlineTooltip(
                      `ui:rankings:challenge:${row.person_id}`,
                      uiText(lang, "Challenge for Rank", "Khiêu chiến xếp hạng", "排位挑战"),
                      challengeTipText,
                    ),
                  });
                  const rankBorder = displayRank === 1 ? "var(--ttd-rank-1-border)" : displayRank === 2 ? "var(--ttd-rank-2-border)" : displayRank === 3 ? "var(--ttd-rank-3-border)" : "transparent";
                  const rowTip = createTooltipTriggerProps<HTMLButtonElement>({
                    entityKey: row.person_id,
                    inlineFallback: buildInlineTooltip(row.person_id, `#${displayRank} ${row.name}`, `${formatRealm(row.realm_index, lang)} · L${row.level} · ${row.sect_name ?? uiText(lang, "Rogue", "Tán tu", "散修")}\n${formatRatingBreakdownTooltip(row, lang)}`),
                  });
                  return (
                    <div
                      role="row"
                      tabIndex={0}
                      data-testid={`ranking-row-${row.person_id}`}
                      data-rank={displayRank}
                      data-highlighted={isSubject ? "true" : "false"}
                      data-provisional={prov ? "true" : "false"}
                      onKeyDown={(ev) => {
                        if (ev.target === ev.currentTarget && ev.key === "Enter") {
                          ev.preventDefault();
                          playUiCue("button_click");
                          navigateToWindow("character", row.person_id);
                        }
                      }}
                      style={{
                        width: "100%", height: 48, display: "grid", gridTemplateColumns: activeCols,
                        alignItems: "center", gap: showChallengeCol ? 6 : 8, padding: "5px 8px", boxSizing: "border-box",
                        border: isSubject ? "2px solid var(--ttd-brass-bright)" : "none",
                        borderLeft: !isSubject && prov ? "3px dashed var(--ttd-sepia-line)" : undefined,
                        borderBottom: isSubject ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                        backgroundColor: isSubject ? "var(--ttd-row-paper-sel)" : idx % 2 === 1 ? "var(--ttd-parchment-base)" : "var(--ttd-parchment-card)",
                        color: "var(--ttd-ink-dark)", fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-compact)",
                        fontVariantNumeric: "tabular-nums", textAlign: "left",
                      }}
                    >
                      <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", gap: 3, fontWeight: 700 }}>
                        {medal !== null ? (
                          <img src={medal} alt={`#${displayRank}`} width={20} height={20} decoding="sync" style={{ objectFit: "contain" }} />
                        ) : (
                          <span style={{ padding: "1px 5px", borderRadius: 2, border: displayRank <= 3 ? `1px solid ${rankBorder}` : "none", backgroundColor: displayRank <= 3 ? "var(--ttd-lacquer-header)" : "transparent", color: displayRank <= 3 ? "var(--ttd-gold-tab)" : "var(--ttd-ink-gilt)" }}>#{displayRank}</span>
                        )}
                      </span>
                      <span style={{ width: 36, height: 36, borderRadius: "50%", overflow: "hidden", border: `2px solid ${realmRingVar(row.realm_index)}`, backgroundColor: "var(--ttd-lacquer-deep)" }}>
                        <img src={portrait} alt={row.name} width={36} height={36} decoding="sync" style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }} />
                      </span>
                      <button
                        type="button"
                        onClick={() => { playUiCue("button_click"); navigateToWindow("character", row.person_id); }}
                        {...rowTip}
                        style={{ display: "inline-flex", alignItems: "center", gap: 5, minWidth: 0, border: "none", background: "transparent", padding: 0, cursor: "pointer", textAlign: "left", fontFamily: "inherit", fontSize: "inherit" }}
                      >
                        <span style={{ fontWeight: 700, color: "var(--ttd-ink-link)", textDecoration: "underline", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{row.name}</span>
                        {showChampBadge && (
                          <span data-testid={`ranking-champion-${row.person_id}`} style={{ ...PILL_BADGE_STYLE, display: "inline-flex", alignItems: "center", gap: 2, backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)", flexShrink: 0 }}>
                            <img src="/assets/icons/ui/status_star.png" alt="" aria-hidden="true" width={11} height={11} decoding="sync" />
                            ×{champs}
                          </span>
                        )}
                      </button>
                      <span style={{ color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{row.sect_name ?? uiText(lang, "Rogue", "Tán tu", "散修")}</span>
                      {showApexRealmCol && <span style={{ color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{formatRealm(row.realm_index, lang)}</span>}
                      <span style={{ color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{showApexRealmCol ? `L${row.level}` : `${formatRealm(row.realm_index, lang)} · L${row.level}`}</span>
                      <strong style={{ textAlign: "right", fontStyle: prov ? "italic" : "normal", color: row.is_stale ? "var(--ttd-ink-muted)" : "var(--ttd-ink-gilt)" }}>{prov ? "~" : ""}{formatNum(row.rating, 0)}</strong>
                      <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "flex-end", gap: 2, fontWeight: 600, color: delta === null ? "var(--ttd-ink-dark)" : delta > 0 ? "var(--ttd-delta-pos)" : delta < 0 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)" }}>
                        {delta === null ? uiText(lang, "new", "mới", "新") : delta > 0 ? <><InlineSymbol id="trend_up" size={14} />{formatNum(delta, 0)}</> : delta < 0 ? <><InlineSymbol id="trend_down" size={14} />{formatNum(Math.abs(delta), 0)}</> : "="}
                      </span>
                      <span style={{ textAlign: "right", color: "var(--ttd-ink-dark)" }}>{row.matches}</span>
                      {showChallengeCol && (
                        <span style={{ display: "inline-flex", justifyContent: "flex-end" }} {...(isSelfRow ? {} : challengeTip)}>
                          {isSelfRow ? (
                            <span data-testid={`ranking-self-pill-${row.person_id}`} style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" }}>
                              {uiText(lang, "You", "Bạn", "本人")}
                            </span>
                          ) : (
                            <button
                              type="button"
                              className="ttd-wood-btn"
                              disabled={locked || !canChallenge || challengingId !== null}
                              data-testid={`btn-ranking-challenge-${row.person_id}`}
                              data-challenge-eligible={canChallenge ? "true" : "false"}
                              data-challenge-reason={row.challenge_reason ?? ""}
                              onClick={() => void handleChallengeForRank(row)}
                              style={{ height: 26, padding: "2px 8px", fontSize: "var(--ttd-text-xs)", whiteSpace: "nowrap" }}
                            >
                              {challengingId === row.person_id
                                ? uiText(lang, "Fighting…", "Đang đấu…", "交战中…")
                                : uiText(lang, "Challenge", "Khiêu chiến", "挑战")}
                            </button>
                          )}
                        </span>
                      )}
                    </div>
                  );
                }}
              />
            </div>
          </div>
        </>
      ) : null}

      <WindowHostFooter>
        <button type="button" className="ttd-v1-footer-btn" data-testid="btn-rankings-footer-character" onClick={() => navigateToWindow("character")}>
          <img src="/assets/icons/ui/win_character.png" alt="" aria-hidden="true" width={15} height={15} />
          <span>{uiText(lang, "Character ›", "Nhân vật ›", "人物 ›")}</span>
        </button>
      </WindowHostFooter>
    </div>
  );
}

export default RankingsPanel;
