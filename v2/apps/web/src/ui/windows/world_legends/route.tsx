/**
 * Auto-registered `world_legends` dark-rosewood `WorldLegendsFrame` (`V18` RL-L01..L15).
 *
 * Mounted inside `CUSTOM_FRAME_KINDS` (`1190px` wide at 1920px): dark lacquer wood frame,
 * `2px` brass rim, `Back | icon | World Legends — Thiên Hạ Sử Ký | Snapshot | Close` header,
 * 6 icon tabs, `76px` painted banner w/ bottom scrim & count pill, Century Density sparkline,
 * dark-wood search/sort/era-jump toolbar, sub-filter chips, medallion chronicle cards on
 * recessed ground, and pinned dark-wood pagination footer.
 */

import { useEffect, useMemo, useState } from "react";
import type { WorldLegendsView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  closeActiveWindowPanel,
  formatUserCommandError,
  navigateToWindow,
  uiText,
  useWindowLocale,
  useWindowQuery,
  warmImageUrls,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  type PortraitManifest,
} from "../character/portrait_resolver.js";
import { CenturySparkline } from "./CenturySparkline.js";
import {
  LEGENDS_ICON_URL,
  LEGENDS_SEARCH_ICON,
  WORLD_LEGENDS_V1_TABS,
  buildCenturyBuckets,
  buildWorldChronicleEntries,
  filterLegendDynasties,
  filterLegendRelics,
  filterLegendWars,
  type WorldLegendsV1TabId,
} from "./world_legends_helpers.js";
import {
  LegendsArcsTab,
  LegendsDynastiesTab,
  LegendsLedgerTab,
  LegendsRelicsTab,
  LegendsWarsTab,
} from "./WorldLegendsTabs.js";

export const route: WindowRouteMeta = {
  kind: "world_legends",
  surface: "panel",
  hotkey: "l",
  titleKey: "ui.world_legends.title",
};

const DEFAULT_PAGE_SIZE = 20;

const SUB_FILTERS: Readonly<Record<string, readonly { readonly id: string; readonly en: string; readonly vi: string; readonly zh: string }[]>> = {
  eras: [
    { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
    { id: "era", en: "Eras", vi: "Kỷ nguyên", zh: "纪元" },
    { id: "living_era", en: "Living Eras", vi: "Kỷ hiện hành", zh: "当前纪元" },
    { id: "history", en: "History", vi: "Sử liệu", zh: "史事" },
  ],
  wars: [
    { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
    { id: "active", en: "Active", vi: "Đang chiến", zh: "进行中" },
    { id: "ended", en: "Ended", vi: "Đã kết", zh: "已结束" },
    { id: "treaties", en: "Treaties", vi: "Minh ước", zh: "盟约" },
  ],
  dynasties: [
    { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
    { id: "active", en: "Active Sects", vi: "Còn tồn tại", zh: "存续宗门" },
    { id: "fallen", en: "Fallen Sects", vi: "Đã sụp đổ", zh: "覆灭宗门" },
  ],
  artifacts: [
    { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
    { id: "held", en: "Held", vi: "Có chủ", zh: "有主" },
    { id: "lost", en: "Lost", vi: "Thất lạc", zh: "失落" },
  ],
};

function WorldLegendsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [tab, setTab] = useState<WorldLegendsV1TabId>("eras");
  const [tabHistory, setTabHistory] = useState<readonly WorldLegendsV1TabId[]>([]);
  const [subFilter, setSubFilter] = useState<string>("all");
  const [sortOrder, setSortOrder] = useState<"newest" | "oldest">("newest");
  const [eraFilter, setEraFilter] = useState<string>("all");
  const [selectedCentury, setSelectedCentury] = useState<number | null>(null);
  const [searchFold, setSearchFold] = useState<string>("");
  const [page, setPage] = useState<number>(1);
  const [manifest, setManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());

  useEffect(() => {
    void warmImageUrls([
      ...WORLD_LEGENDS_V1_TABS.map((t) => t.iconUrl),
      ...WORLD_LEGENDS_V1_TABS.map((t) => t.bannerUrl),
      "/assets/icons/ui/medal_rank_1_gold.png",
      "/assets/icons/ui/medal_rank_2_silver.png",
      "/assets/icons/ui/medal_rank_3_bronze.png",
    ]);
  }, []);

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => {
      if (!cancelled && loaded !== null) setManifest(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

  const query = useWindowQuery<WorldLegendsView & { readonly kind: "world_legends" }>(
    "world_legends",
    { kind: "world_legends" },
  );

  const data = query.data;
  const activeTabMeta = WORLD_LEGENDS_V1_TABS.find((t) => t.id === tab) ?? WORLD_LEGENDS_V1_TABS[0]!;

  const chronicleAll = useMemo(
    () => (data !== null ? buildWorldChronicleEntries(data, lang) : []),
    [data, lang],
  );

  const centuryBuckets = useMemo(
    () => buildCenturyBuckets(chronicleAll, data?.year ?? 1200),
    [chronicleAll, data?.year],
  );

  const filteredChronicles = useMemo(() => {
    const out = chronicleAll.filter((item) => {
      if (subFilter !== "all" && item.category !== subFilter) return false;
      if (eraFilter !== "all" && item.eraId !== eraFilter) return false;
      if (selectedCentury !== null) {
        const c = Math.floor(item.year / 100) * 100;
        if (c !== selectedCentury) return false;
      }
      if (searchFold.length > 0) {
        const hay = fold(`${item.headline} ${item.body} ${item.dateLabel}`);
        if (!hay.includes(searchFold)) return false;
      }
      return true;
    });
    return [...out].sort((a, b) => (sortOrder === "newest" ? b.year - a.year : a.year - b.year));
  }, [chronicleAll, eraFilter, searchFold, selectedCentury, sortOrder, subFilter]);

  const totalCount = useMemo(() => {
    if (data === null) return 0;
    if (tab === "eras") return filteredChronicles.length;
    if (tab === "wars") return filterLegendWars(data.wars ?? [], data.eras, data.year, subFilter, searchFold, eraFilter, sortOrder).length;
    if (tab === "dynasties") return filterLegendDynasties(data.great_powers, subFilter, searchFold, sortOrder).length;
    if (tab === "artifacts") return filterLegendRelics(data.relics ?? [], subFilter, searchFold, sortOrder).length;
    if (tab === "arcs") return 0;
    return data.great_powers.length;
  }, [data, eraFilter, filteredChronicles.length, searchFold, sortOrder, subFilter, tab]);

  const totalPages = Math.max(1, Math.ceil(totalCount / DEFAULT_PAGE_SIZE));
  const safePage = Math.min(page, totalPages);
  const pageStart = (safePage - 1) * DEFAULT_PAGE_SIZE;
  const pagedChronicles = filteredChronicles.slice(pageStart, pageStart + DEFAULT_PAGE_SIZE);
  const subFilterList = SUB_FILTERS[tab] ?? [];

  const switchTab = (next: WorldLegendsV1TabId) => {
    if (next === tab) return;
    playUiCue("tab_switch");
    setTabHistory((prev) => [...prev.slice(-9), tab]);
    setTab(next);
    setSubFilter("all");
    setPage(1);
  };

  const handleBack = () => {
    if (tabHistory.length === 0) return;
    playUiCue("tab_switch");
    const prev = tabHistory[tabHistory.length - 1]!;
    setTabHistory((stack) => stack.slice(0, -1));
    setTab(prev);
    setSubFilter("all");
    setPage(1);
  };

  return (
    <div
      data-testid="window-world_legends"
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 6,
        height: "100%",
        minHeight: 0,
        padding: 10,
        boxSizing: "border-box",
        backgroundColor: "var(--ttd-lacquer-bg)",
        border: "2px solid var(--ttd-brass-bright)",
        borderRadius: 4,
        color: "var(--ttd-gold-text)",
      }}
    >
      {/* v1 WorldLegendsFrame Header Strip */}
      <header style={{ display: "flex", alignItems: "center", gap: 8, flexShrink: 0, minHeight: 34 }}>
        <button
          type="button"
          className="ttd-wood-btn"
          disabled={tabHistory.length === 0}
          data-testid="btn-legends-back"
          onClick={handleBack}
          style={{ minWidth: 66, height: 30 }}
        >
          {uiText(lang, "Back", "Quay lại", "返回")}
        </button>
        <img src={LEGENDS_ICON_URL} alt="" aria-hidden="true" width={20} height={20} style={{ flexShrink: 0 }} />
        <h2
          data-testid="window-host-title"
          style={{
            margin: 0,
            flex: 1,
            minWidth: 0,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-body)",
            fontWeight: 700,
            color: "var(--ttd-gold-text)",
            overflow: "hidden",
            textOverflow: "ellipsis",
            whiteSpace: "nowrap",
          }}
        >
          {uiText(lang, "World Legends — Thiên Hạ Sử Ký", "Thiên Hạ Sử Ký", "天下史记")}
        </h2>
        {data !== null && (
          <span
            data-testid="legends-snapshot-pill"
            style={{
              padding: "3px 10px",
              borderRadius: 3,
              border: "1px solid var(--ttd-brass-line)",
              backgroundColor: "var(--ttd-finder-fallen-bg)",
              color: "var(--ttd-brass-bright)",
              fontSize: "var(--ttd-text-xs)",
              fontWeight: 600,
              whiteSpace: "nowrap",
            }}
          >
            {uiText(lang, `Snapshot: Spring, Y${data.year}`, `Ký lục: Xuân, Y${data.year}`, `纪年：春，Y${data.year}`)}
          </span>
        )}
        <button
          type="button"
          className="ttd-wood-btn"
          data-testid="btn-legends-close"
          onClick={() => {
            playUiCue("button_click");
            closeActiveWindowPanel();
          }}
          style={{ minWidth: 64, height: 30 }}
        >
          {uiText(lang, "Close", "Đóng", "关闭")}
        </button>
      </header>

      {/* v1 6-Tab Rosewood Strip */}
      <div
        role="tablist"
        aria-label={uiText(lang, "World legends tabs", "Mục huyền thoại", "传奇分页")}
        className="ttd-tab-bar"
        style={{ flexShrink: 0 }}
      >
        {WORLD_LEGENDS_V1_TABS.map((t) => (
          <button
            key={t.id}
            type="button"
            role="tab"
            aria-selected={tab === t.id}
            className={`ttd-v1-tab ${tab === t.id ? "ttd-v1-tab-active" : ""}`}
            data-testid={t.testId}
            onClick={() => switchTab(t.id)}
          >
            <img src={t.iconUrl} alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
            <span>{uiText(lang, t.en, t.vi, t.zh)}</span>
          </button>
        ))}
      </div>

      {/* Painted Tab Banner (`height: 156`, `maxWidth: 1040`, focal `objectPosition`, `<= 2.0x` aspect) */}
      <div
        data-testid="legends-tab-banner"
        style={{
          position: "relative",
          height: 156,
          width: "100%",
          maxWidth: 1040,
          margin: "0 auto",
          flexShrink: 0,
          borderRadius: 2,
          overflow: "hidden",
          border: "2px solid var(--ttd-brass-bright)",
          backgroundColor: "var(--ttd-lacquer-deep)",
        }}
      >
        <img
          src={activeTabMeta.bannerUrl}
          alt={uiText(lang, activeTabMeta.en, activeTabMeta.vi, activeTabMeta.zh)}
          style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 35%", display: "block" }}
        />
        <div
          style={{
            position: "absolute",
            inset: 0,
            display: "flex",
            alignItems: "flex-end",
            justifyContent: "space-between",
            padding: "6px 12px",
            background: "linear-gradient(180deg, transparent 22%, var(--ttd-lacquer-translucent) 100%)",
          }}
        >
          <strong
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-large)",
              color: "var(--ttd-gold-tab)",
              textShadow: "0 1px 3px var(--ttd-tile-edge)",
            }}
          >
            {uiText(lang, activeTabMeta.en, activeTabMeta.vi, activeTabMeta.zh)}
          </strong>
          <span
            data-testid="legends-banner-count"
            style={{
              padding: "2px 9px",
              borderRadius: 2,
              border: "1px solid var(--ttd-brass-bright)",
              backgroundColor: "var(--ttd-lacquer-bg)",
              color: "var(--ttd-gold-tab)",
              fontSize: "var(--ttd-text-xs)",
              fontWeight: 700,
              fontVariantNumeric: "tabular-nums",
            }}
          >
            {totalCount}
          </span>
        </div>
      </div>

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Reading continental annals...", "Đang đọc sử ký đại lục...", "正在查阅大陆史志...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {data !== null && (
        <>
          {tab === "eras" && (
            <CenturySparkline
              buckets={centuryBuckets}
              selectedCentury={selectedCentury}
              onSelectCentury={(c) => {
                setSelectedCentury(c);
                setPage(1);
              }}
              lang={lang}
            />
          )}

          {/* Dark-Wood Search / Sort / Era-Jump Toolbar (hidden on ledger) */}
          {tab !== "ledger" && (
            <div style={{ display: "flex", alignItems: "center", gap: 6, flexShrink: 0, flexWrap: "wrap" }}>
              <img src={LEGENDS_SEARCH_ICON} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ flexShrink: 0 }} />
              <div style={{ flex: 1, minWidth: 200, display: "flex" }}>
                <UncontrolledTextInput
                  id="legends-search-input"
                  type="search"
                  className="ttd-input"
                  ariaLabel={uiText(lang, "Search legends", "Tìm kiếm sử liệu", "搜索史料")}
                  placeholder={uiText(
                    lang,
                    "Search names, places, wars, or relics...",
                    "Tìm tên, địa danh, chiến sự, hoặc thần bảo...",
                    "搜索人名、地名、战事或神宝...",
                  )}
                  debounceMs={80}
                  onDebouncedChange={(_raw, folded) => {
                    setSearchFold(folded);
                    setPage(1);
                  }}
                />
              </div>
              <button
                type="button"
                className={`ttd-v1-tab ${sortOrder === "newest" ? "ttd-v1-tab-active" : ""}`}
                onClick={() => setSortOrder("newest")}
              >
                {uiText(lang, "Newest First", "Mới nhất", "最新优先")}
              </button>
              <button
                type="button"
                className={`ttd-v1-tab ${sortOrder === "oldest" ? "ttd-v1-tab-active" : ""}`}
                onClick={() => setSortOrder("oldest")}
              >
                {uiText(lang, "Oldest First", "Cũ nhất", "最早优先")}
              </button>
              <select
                value={eraFilter}
                aria-label={uiText(lang, "Filter by era", "Lọc theo kỷ nguyên", "按纪元筛选")}
                onChange={(ev) => {
                  setEraFilter(ev.target.value);
                  setPage(1);
                }}
                style={{
                  minWidth: 165,
                  height: 30,
                  padding: "2px 8px",
                  borderRadius: 2,
                  border: "1px solid var(--ttd-brass-line)",
                  backgroundColor: "var(--ttd-lacquer-header)",
                  color: "var(--ttd-gold-text)",
                  fontSize: "var(--ttd-text-compact)",
                }}
              >
                <option value="all">{uiText(lang, "All Eras", "Mọi kỷ nguyên", "全部纪元")}</option>
                {data.eras.map((e) => (
                  <option key={e.era_id} value={e.era_id}>{e.name}</option>
                ))}
              </select>
            </div>
          )}

          {/* Dark-Wood Sub-Filter Chip Row */}
          {subFilterList.length > 0 && (
            <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap", flexShrink: 0 }}>
              {subFilterList.map((chip) => (
                <button
                  key={chip.id}
                  type="button"
                  className={`ttd-v1-tab ${subFilter === chip.id ? "ttd-v1-tab-active" : ""}`}
                  style={{ minHeight: 26, padding: "2px 9px", fontSize: "var(--ttd-text-xs)" }}
                  onClick={() => {
                    setSubFilter(chip.id);
                    setPage(1);
                  }}
                >
                  {uiText(lang, chip.en, chip.vi, chip.zh)}
                </button>
              ))}
            </div>
          )}

          {/* Scrollable Recessed Parchment Ground (`.ttd-parchment-window` restores 6.69:1 ink-link contrast) */}
          <div
            className="ttd-parchment-window ttd-v1-ground"
            style={{
              flex: 1,
              minHeight: 0,
              overflowY: "auto",
              padding: 8,
              borderRadius: 2,
              border: "1px solid var(--ttd-sepia-line)",
              display: "flex",
              flexDirection: "column",
              gap: 6,
            }}
          >
            {tab === "eras" && (
              pagedChronicles.length === 0 ? (
                <div style={NOTICE_STYLE}>
                  {uiText(lang, "No chronicle entries match this filter.", "Không có sử liệu khớp bộ lọc.", "无符合筛选条件的编年记录。")}
                </div>
              ) : (
                pagedChronicles.map((entry) => (
                  <article
                    key={entry.id}
                    data-testid={`legends-chronicle-card-${entry.id}`}
                    style={{
                      display: "flex",
                      alignItems: "flex-start",
                      gap: 10,
                      padding: 8,
                      border: "1px solid var(--ttd-sepia-line)",
                      borderRadius: 2,
                      backgroundColor: "var(--ttd-parchment-card)",
                      color: "var(--ttd-ink-dark)",
                    }}
                  >
                    <span style={{ width: 36, height: 36, flexShrink: 0, display: "inline-flex", alignItems: "center", justifyContent: "center", borderRadius: 3, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-header)" }}>
                      <img src={entry.iconUrl} alt="" aria-hidden="true" width={22} height={22} decoding="sync" />
                    </span>
                    <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
                      <div style={{ display: "flex", alignItems: "baseline", gap: 8, flexWrap: "wrap" }}>
                        <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>{entry.dateLabel}</span>
                        <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>{entry.headline}</strong>
                      </div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{entry.body}</div>
                      {entry.entityLinks.length > 0 && (
                        <div style={{ display: "flex", gap: 8, flexWrap: "wrap", marginTop: 2 }}>
                          {entry.entityLinks.map((lnk) => {
                            const lnkTip = createTooltipTriggerProps<HTMLButtonElement>({
                              entityKey: lnk.targetId,
                              inlineFallback: buildInlineTooltip(lnk.targetId, lnk.label, entry.body),
                            });
                            return (
                              <button
                                key={`${lnk.kind}:${lnk.targetId}`}
                                type="button"
                                className="ttd-tooltip-link"
                                style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-link)" }}
                                onClick={() => navigateToWindow(lnk.kind, lnk.targetId)}
                                {...lnkTip}
                              >
                                {lnk.label}
                              </button>
                            );
                          })}
                        </div>
                      )}
                    </div>
                  </article>
                ))
              )
            )}

            {tab === "wars" && <LegendsWarsTab data={data} lang={lang} subFilter={subFilter} searchFold={searchFold} sortOrder={sortOrder} eraFilter={eraFilter} pageStart={pageStart} pageSize={DEFAULT_PAGE_SIZE} />}
            {tab === "dynasties" && <LegendsDynastiesTab data={data} lang={lang} subFilter={subFilter} searchFold={searchFold} sortOrder={sortOrder} pageStart={pageStart} pageSize={DEFAULT_PAGE_SIZE} manifest={manifest} />}
            {tab === "artifacts" && <LegendsRelicsTab data={data} lang={lang} subFilter={subFilter} searchFold={searchFold} sortOrder={sortOrder} pageStart={pageStart} pageSize={DEFAULT_PAGE_SIZE} />}
            {tab === "arcs" && <LegendsArcsTab lang={lang} />}
            {tab === "ledger" && <LegendsLedgerTab data={data} lang={lang} />}
          </div>

          {/* Pinned Dark-Wood Pagination Footer (hidden on ledger) */}
          {tab !== "ledger" && (
            <footer
              data-testid="legends-pagination-footer"
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 8,
                paddingTop: 4,
                flexShrink: 0,
              }}
            >
              <button
                type="button"
                className="ttd-wood-btn"
                disabled={safePage <= 1}
                onClick={() => setPage((p) => Math.max(1, p - 1))}
                style={{ minWidth: 84, height: 30 }}
              >
                {uiText(lang, "Prev", "Trước", "上一页")}
              </button>
              <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)", fontVariantNumeric: "tabular-nums" }}>
                {totalCount === 0
                  ? uiText(lang, "Page 1 of 1 (0 entries)", "Trang 1 / 1 (0 mục)", "第 1 / 1 页（0 条）")
                  : uiText(
                      lang,
                      `Page ${safePage} of ${totalPages} (${pageStart + 1}–${Math.min(pageStart + DEFAULT_PAGE_SIZE, totalCount)} of ${totalCount})`,
                      `Trang ${safePage} / ${totalPages} (${pageStart + 1}–${Math.min(pageStart + DEFAULT_PAGE_SIZE, totalCount)} / ${totalCount})`,
                      `第 ${safePage} / ${totalPages} 页（${pageStart + 1}–${Math.min(pageStart + DEFAULT_PAGE_SIZE, totalCount)} / ${totalCount}）`,
                    )}
              </span>
              <button
                type="button"
                className="ttd-wood-btn"
                disabled={safePage >= totalPages}
                onClick={() => setPage((p) => Math.min(totalPages, p + 1))}
                style={{ minWidth: 84, height: 30 }}
              >
                {uiText(lang, "Next", "Sau", "下一页")}
              </button>
            </footer>
          )}
        </>
      )}
    </div>
  );
}

export default WorldLegendsPanel;
