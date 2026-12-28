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
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { loadPortraitManifest } from "../character/portrait_resolver.js";
import {
  ERROR_NOTICE_STYLE, InlineSymbol, NOTICE_STYLE, PILL_BADGE_STYLE, VirtualList,
  formatNum, formatRealm, formatUserCommandError, navigateToWindow, resolvePortraitUrl,
  uiText, useResolvedSubject, useWindowLocale, useWindowQuery, warmImageUrls,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  RANKINGS_APEX_GRID_COLUMNS, RANKINGS_GRID_COLUMNS, RankingsOffState,
  RankingsPodiumStrip, RankingsTableHeader, SectHegemonyTable, realmRingVar,
} from "./RankingsPodiumAndTable.js";
import {
  computeChampionCountsByPerson, computeSectHegemonyRows, formatRankingsSeasonBadge,
  formatRatingBreakdownTooltip, isRowProvisional, type ExtendedRankingRowDto,
} from "./rankings_helpers.js";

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

function RankingsPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedSubject = useResolvedSubject("rankings", subject);
  const [ladderTab, setLadderTab] = useState<LadderTabId>("power");
  const [realmFilter, setRealmFilter] = useState<number | null>(null);
  const [searchFold, setSearchFold] = useState("");
  const [searchResetKey, setSearchResetKey] = useState(0);
  const [pendingJumpId, setPendingJumpId] = useState<string | null>(null);
  const [offset, setOffset] = useState(0);
  const [listHeight, setListHeight] = useState(420);
  const [manifestReady, setManifestReady] = useState(0);
  const listContainerRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    void loadPortraitManifest().then(() => setManifestReady((v) => v + 1));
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

  const query = useWindowQuery<RankingsView & { readonly kind: "rankings" }>(`rankings:${realmFilter === null ? "all" : realmFilter}:${offset}`, { kind: "rankings", realm_filter: realmFilter, offset, limit: PAGE_LIMIT });
  const economyQuery = useWindowQuery<EconomyDetailView & { readonly kind: "economy_detail" }>("rankings_economy", { kind: "economy_detail" });
  const legendsQuery = useWindowQuery<WorldLegendsView & { readonly kind: "world_legends" }>("rankings_legends", { kind: "world_legends" });
  const observerQuery = useWindowQuery<ObserverDashboardView & { readonly kind: "observer_dashboard" }>("rankings_observer", { kind: "observer_dashboard" });
  const worldQuery = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>("rankings_world", { kind: "world_summary" });
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>("rankings_player", { kind: "character_detail", person_id: null });

  const data = query.data;
  const rows = useMemo(() => (data?.rows ?? []) as readonly ExtendedRankingRowDto[], [data?.rows]);
  const observerMode = Boolean(observerQuery.data?.observer_mode);
  const currentAbsSeason = worldQuery.data !== null ? worldQuery.data.year * 4 + worldQuery.data.season : null;
  const isBatchStale = data !== null && currentAbsSeason !== null && currentAbsSeason - data.ratings_season > 4;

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
  }, [displayRows, manifestReady]);

  const sectSummary = useMemo(
    () => computeSectHegemonyRows({ rows, economyData: economyQuery.data, legendsData: legendsQuery.data, championByPerson, playerSectId: playerQuery.data?.sect_id ?? null }),
    [championByPerson, economyQuery.data, legendsQuery.data, playerQuery.data?.sect_id, rows],
  );

  // Unified subject ID eliminates `p1` vs `resolvedSubject` highlight mismatch (`MINOR #23`).
  const effectiveSubjectId = resolvedSubject.length > 0 ? resolvedSubject : (playerQuery.data?.person_id ?? "");
  const subjectRow = useMemo(() => (effectiveSubjectId.length === 0 ? null : rows.find((r) => r.person_id === effectiveSubjectId) ?? null), [effectiveSubjectId, rows]);

  useEffect(() => {
    if (pendingJumpId === null || searchFold.length > 0) return;
    const scroller = listContainerRef.current?.querySelector<HTMLElement>('[data-testid="rankings-virtual-list"]');
    const targetIdx = displayRows.findIndex((r) => r.person_id === pendingJumpId);
    if (scroller !== null && scroller !== undefined && targetIdx >= 0) {
      scroller.scrollTop = Math.max(0, targetIdx * 48 - Math.floor(listHeight / 3));
      window.setTimeout(() => {
        const btn = listContainerRef.current?.querySelector<HTMLButtonElement>(`[data-testid="ranking-row-${pendingJumpId}"]`);
        btn?.focus();
      }, 30);
    }
    setPendingJumpId(null);
  }, [displayRows, listHeight, pendingJumpId, searchFold]);

  const handleJumpToMe = () => {
    if (subjectRow === null) return;
    playUiCue("button_click");
    if (searchFold.length > 0) {
      setSearchFold("");
      setSearchResetKey((k) => k + 1);
    }
    if (ladderTab !== "power") setLadderTab("power");
    setPendingJumpId(subjectRow.person_id);
  };

  const isOffState = data !== null && data.total === 0 && data.ratings_season === 0;
  const showPodium = ladderTab === "power" && searchFold.length === 0 && offset === 0 && displayRows.length > 0;
  const showApexRealmCol = ladderTab === "power" && realmFilter === null;
  const activeCols = showApexRealmCol ? RANKINGS_APEX_GRID_COLUMNS : RANKINGS_GRID_COLUMNS;

  return (
    <div data-testid="window-rankings" style={{ display: "flex", flexDirection: "column", gap: 8, flex: 1, minHeight: 0, height: "100%" }}>
      <div data-testid="rankings-standing-header" style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap", flexShrink: 0, paddingBottom: 2, borderBottom: "1px solid var(--ttd-parchment-border)" }}>
        <div style={{ display: "inline-flex", alignItems: "center", gap: 6, minWidth: 0 }}>
          <img src="/assets/icons/ui/win_rankings.png" alt="" aria-hidden="true" width={20} height={20} />
          {subjectRow !== null && (
            <span style={{ padding: "1px 7px", borderRadius: 2, backgroundColor: "var(--ttd-lacquer-header)", border: "1px solid var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}>
              #{subjectRow.rank}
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
            <button key={rt.realm} type="button" role="tab" aria-selected={active} className={`ttd-v1-tab ${active ? "ttd-v1-tab-active" : ""}`} data-testid={`rankings-realm-${rt.realm}`} onClick={() => { setLadderTab("power"); setRealmFilter(rt.realm); setOffset(0); playUiCue("tab_switch"); }}>
              <img src={rt.iconUrl} alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
              <span>{uiText(lang, rt.en, rt.vi, rt.zh)}</span>
            </button>
          );
        })}
        <button type="button" role="tab" aria-selected={ladderTab === "power" && realmFilter === null} className={`ttd-v1-tab ${ladderTab === "power" && realmFilter === null ? "ttd-v1-tab-active" : ""}`} data-testid="rankings-tab-power" onClick={() => { setLadderTab("power"); setRealmFilter(null); setOffset(0); playUiCue("tab_switch"); }}>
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
            onDebouncedChange={(_raw, folded) => setSearchFold(folded)}
          />
        </div>
        <button type="button" className="ttd-wood-btn" data-testid="btn-rankings-jump-to-me" disabled={subjectRow === null} onClick={handleJumpToMe} style={{ height: 32 }}>
          <img src="/assets/icons/ui/win_rankings.png" alt="" aria-hidden="true" width={15} height={15} />
          <span>{uiText(lang, "Jump to me", "Tới vị trí ta", "定位自己")}</span>
        </button>
        {data !== null && (offset > 0 || offset + PAGE_LIMIT < data.total) && (
          <div style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
            <button type="button" className="ttd-wood-btn" disabled={offset === 0} data-testid="btn-rankings-prev-page" onClick={() => setOffset((o) => Math.max(0, o - PAGE_LIMIT))}>‹</button>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>{offset + 1}–{Math.min(offset + data.rows.length, data.total)} / {data.total}</span>
            <button type="button" className="ttd-wood-btn" disabled={offset + PAGE_LIMIT >= data.total} data-testid="btn-rankings-next-page" onClick={() => setOffset((o) => o + PAGE_LIMIT)}>›</button>
          </div>
        )}
      </div>

      {data !== null && ladderTab === "sects" && data.total > PAGE_LIMIT && (
        <div style={NOTICE_STYLE} role="status" data-testid="rankings-sample-caveat">
          {uiText(lang, `Page sample (${data.rows.length} / ${data.total}): sect totals reflect the currently loaded page.`, `Mẫu trang (${data.rows.length} / ${data.total}): tổng tông môn tính trên trang hiện tại.`, `分页样本（${data.rows.length} / ${data.total}）：宗门汇总基于当前页。`)}
        </div>
      )}

      {query.loading && data === null && <div style={NOTICE_STYLE}>{uiText(lang, "Loading live rankings...", "Đang tải bảng xếp hạng...", "正在载入榜单...")}</div>}
      {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}</div>}

      {isOffState ? (
        <RankingsOffState lang={lang} />
      ) : data !== null && ladderTab === "sects" ? (
        <SectHegemonyTable sects={sectSummary} lang={lang} observerMode={observerMode} />
      ) : data !== null ? (
        <>
          {showPodium && <RankingsPodiumStrip rows={displayRows} lang={lang} championByPerson={championByPerson} />}
          <div className="ttd-v1-inset" style={{ flex: 1, minHeight: 0, display: "flex", flexDirection: "column", overflow: "hidden" }}>
            <RankingsTableHeader lang={lang} showRealmColumn={showApexRealmCol} observerMode={observerMode} />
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
                emptyState={<div style={{ padding: 14, textAlign: "center", color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-compact)" }}>{uiText(lang, "No ranked cultivators match filter.", "Không có tu sĩ phù hợp.", "无符合条件的修士。")}</div>}
                renderItem={(row, idx) => {
                  const { displayRank, showMedal } = computeRankingRowPresentation({ ladderTab, searchFold, offset, idx, rowRank: row.rank });
                  const medal = showMedal ? rankMedalUrl(displayRank) : null;
                  const prov = isRowProvisional(row);
                  const champs = typeof row.champion_count === "number" ? row.champion_count : (championByPerson.get(row.person_id) ?? 0);
                  const portrait = resolvePortraitUrl({ person_id: row.person_id, name: row.name, age: row.age ?? 30, realm_index: row.realm_index, sect_id: row.sect_id, sect_name: row.sect_name, sex: row.sex ?? null, portrait_path: row.portrait_path ?? null });
                  const delta = row.prev_rating !== null ? row.rating - row.prev_rating : null;
                  const isSubject = effectiveSubjectId.length > 0 && row.person_id === effectiveSubjectId;
                  const rankBg = displayRank === 1 ? "var(--ttd-rank-1-border)" : displayRank === 2 ? "var(--ttd-rank-2-border)" : displayRank === 3 ? "var(--ttd-rank-3-border)" : "transparent";
                  const rowTip = createTooltipTriggerProps<HTMLButtonElement>({
                    entityKey: row.person_id,
                    inlineFallback: buildInlineTooltip(row.person_id, `#${displayRank} ${row.name}`, `${formatRealm(row.realm_index, lang)} · L${row.level} · ${row.sect_name ?? uiText(lang, "Rogue", "Tán tu", "散修")}\n${formatRatingBreakdownTooltip(row, lang)}`),
                  });
                  return (
                    <button
                      type="button"
                      data-testid={`ranking-row-${row.person_id}`}
                      data-rank={displayRank}
                      data-highlighted={isSubject ? "true" : "false"}
                      data-provisional={prov ? "true" : "false"}
                      onClick={() => { playUiCue("button_click"); navigateToWindow("character", row.person_id); }}
                      {...rowTip}
                      style={{
                        width: "100%", height: 48, display: "grid", gridTemplateColumns: activeCols,
                        alignItems: "center", gap: 8, padding: "5px 8px", boxSizing: "border-box",
                        border: isSubject ? "2px solid var(--ttd-brass-bright)" : "none",
                        borderBottom: isSubject ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                        backgroundColor: isSubject ? "var(--ttd-row-paper-sel)" : idx % 2 === 1 ? "var(--ttd-parchment-base)" : "var(--ttd-parchment-card)",
                        color: "var(--ttd-ink-dark)", fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-compact)",
                        fontVariantNumeric: "tabular-nums", cursor: "pointer", textAlign: "left", opacity: prov ? 0.72 : 1,
                      }}
                    >
                      <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", gap: 3, fontWeight: 700 }}>
                        {medal !== null ? <img src={medal} alt={`#${displayRank}`} width={20} height={20} decoding="sync" style={{ objectFit: "contain" }} /> : <span style={{ padding: "1px 5px", borderRadius: 2, backgroundColor: rankBg, color: displayRank <= 3 ? "var(--ttd-gold-tab)" : "var(--ttd-ink-gilt)" }}>#{displayRank}</span>}
                      </span>
                      <span style={{ width: 36, height: 36, borderRadius: "50%", overflow: "hidden", border: `2px solid ${realmRingVar(row.realm_index)}`, backgroundColor: "var(--ttd-lacquer-deep)" }}>
                        <img src={portrait} alt={row.name} width={36} height={36} decoding="sync" style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }} />
                      </span>
                      <span style={{ display: "inline-flex", alignItems: "center", gap: 5, minWidth: 0 }}>
                        <span style={{ fontWeight: 700, color: "var(--ttd-ink-link)", textDecoration: "underline", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{row.name}</span>
                        {champs > 0 && (
                          <span data-testid={`ranking-champion-${row.person_id}`} style={{ ...PILL_BADGE_STYLE, display: "inline-flex", alignItems: "center", gap: 2, backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)", flexShrink: 0 }}>
                            <img src="/assets/icons/ui/status_star.png" alt="" aria-hidden="true" width={11} height={11} decoding="sync" />
                            ×{champs}
                          </span>
                        )}
                      </span>
                      <span style={{ color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{row.sect_name ?? uiText(lang, "Rogue", "Tán tu", "散修")}</span>
                      {showApexRealmCol && <span style={{ color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{formatRealm(row.realm_index, lang)}</span>}
                      <span style={{ color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{showApexRealmCol ? `L${row.level}` : `${formatRealm(row.realm_index, lang)} · L${row.level}`}</span>
                      <strong style={{ textAlign: "right", color: row.is_stale ? "var(--ttd-ink-muted)" : "var(--ttd-ink-gilt)" }}>{prov ? "~" : ""}{formatNum(row.rating, 0)}</strong>
                      <span style={{ display: "inline-flex", alignItems: "center", justifyContent: "flex-end", gap: 2, fontWeight: 600, color: delta === null ? "var(--ttd-ink-muted)" : delta > 0 ? "var(--ttd-delta-pos)" : delta < 0 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)" }}>
                        {delta === null ? uiText(lang, "new", "mới", "新") : delta > 0 ? <><InlineSymbol id="trend_up" size={14} />{formatNum(delta, 0)}</> : delta < 0 ? <><InlineSymbol id="trend_down" size={14} />{formatNum(Math.abs(delta), 0)}</> : "="}
                      </span>
                      <span style={{ textAlign: "right", color: "var(--ttd-ink-muted)" }}>{row.matches}</span>
                    </button>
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
