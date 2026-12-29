/**
 * Auto-registered `economy` warm-parchment 8-tab panel (`880px` desktop width via
 * `ui_windows_config.ts`, `V13` E1–E9 + v1 full parity):
 * - Defaults directly to `Trade Goods` dual-pane ledger + dossier (zero stretched banner)
 * - Supports `good:<id>` deep links from Provinces / Market
 * - Mounts `HistoricalChartCanvas` in Overview & Trends, `Wonders & Cycles`, realized
 *   Executable/Hypothetical Arbitrage, and rich 3-pillar Auctions cards
 */

import { useEffect, useMemo, useState } from "react";
import type {
  CharacterView,
  MarketPriceDto,
  MarketView,
  RefiningDetailView,
  TalismanDetailView,
  WorldLegendsView,
} from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import { HistoricalChartCanvas } from "../../widgets/HistoricalChartCanvas.js";
import {
  ERROR_NOTICE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  dispatchWindowCommand,
  fetchWindowView,
  formatLt,
  formatNum,
  formatUserCommandError,
  getWindowL10n,
  navigateToWindow,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  warmImageUrls,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  ECONOMY_ACCESS_ICON,
  ECONOMY_CLASS_ICON_BY_CAT,
  ECONOMY_LT_URL,
  ECONOMY_MARKET_ICON,
  ECONOMY_SPECIALTY_ICON,
  ECONOMY_TABS,
  TRADE_GOODS_CATALOG,
  computeConservationBuckets,
  formatEconomyDynamicTitle,
  type AggregatedGoodQuote,
  type EconomyRegionalGoodQuote,
  type EconomyTabId,
  type GoodCategory,
} from "./economy_helpers.js";
import {
  WORLD_START_YEAR,
  buildEconomyChartLedgerInput,
  resolveUnlockedCraftGoodIds,
  useEconomyMetadata,
} from "./economy_catalog_meta.js";
import { EconomyKpiStrip } from "./EconomyKpiStrip.js";
import {
  EconomyArbitrageTab,
  EconomyAuctionsTab,
  EconomyGoodsTab,
  EconomyMarketsTab,
  EconomySectsTab,
  EconomyTrendsTab,
  EconomyWondersTab,
  type ExtendedEconomyDetailView,
} from "./EconomySubTabs.js";

export const route: WindowRouteMeta = {
  kind: "economy",
  surface: "panel",
  hotkey: "e",
  titleKey: "ui.economy.title",
};

interface CachedMarketSnapshot {
  readonly firstMarketName: string | null;
  readonly marketViews: readonly (MarketView & { readonly kind: "market_detail" })[];
}

const multiMarketCache = new Map<string, CachedMarketSnapshot>();

/** Formats Formula H ledger gap, clamping sub-`1e-5` IEEE-754 floating-point noise (`RC17-8C-07`). */
export function formatFormulaHGap(ledgerGap: number, lang: UiLang): string {
  if (!Number.isFinite(ledgerGap) || Math.abs(ledgerGap) < 1e-5) {
    return uiText(lang, "0.00 LT (Balanced)", "0.00 LT (Cân bằng)", "0.00 灵石（平衡）");
  }
  return ledgerGap.toExponential(2);
}

/** Aggregates live `market_detail` quotes across all active markets into per-good summary & regional tables. */
export function aggregateMarketQuotes(
  markets: readonly Pick<MarketView, "market_id" | "name" | "prices">[],
): {
  readonly priceByGoodId: ReadonlyMap<string, MarketPriceDto>;
  readonly aggregatedByGoodId: ReadonlyMap<string, AggregatedGoodQuote>;
} {
  const grouped = new Map<string, { name: string; baseValueLt: number; rows: EconomyRegionalGoodQuote[]; maxBuyQty: number }>();
  for (const mk of markets) {
    for (const p of mk.prices) {
      let bucket = grouped.get(p.good_id);
      if (bucket === undefined) {
        bucket = { name: p.name, baseValueLt: p.base_value_lt, rows: [], maxBuyQty: 0 };
        grouped.set(p.good_id, bucket);
      }
      if (bucket.baseValueLt <= 0 && p.base_value_lt > 0) bucket.baseValueLt = p.base_value_lt;
      bucket.maxBuyQty += Math.max(0, p.max_buy_qty);
      bucket.rows.push({
        marketId: mk.market_id,
        marketLabel: mk.name || mk.market_id,
        priceLt: p.price_lt,
        priceIndex: p.price_index,
        stock: p.stock,
        baseValueLt: p.base_value_lt,
      });
    }
  }
  const priceByGoodId = new Map<string, MarketPriceDto>();
  const aggregatedByGoodId = new Map<string, AggregatedGoodQuote>();
  for (const [goodId, bucket] of grouped.entries()) {
    const count = bucket.rows.length;
    if (count === 0) continue;
    let sumPrice = 0, sumIdx = 0, sumStock = 0;
    let minPrice = Number.POSITIVE_INFINITY, maxPrice = Number.NEGATIVE_INFINITY;
    let minIdx = Number.POSITIVE_INFINITY, maxIdx = Number.NEGATIVE_INFINITY;
    for (const r of bucket.rows) {
      sumPrice += r.priceLt; sumIdx += r.priceIndex; sumStock += r.stock;
      if (r.priceLt < minPrice) minPrice = r.priceLt;
      if (r.priceLt > maxPrice) maxPrice = r.priceLt;
      if (r.priceIndex < minIdx) minIdx = r.priceIndex;
      if (r.priceIndex > maxIdx) maxIdx = r.priceIndex;
    }
    const sortedRows = [...bucket.rows].sort((a, b) => a.priceLt - b.priceLt);
    const avgPriceLt = sumPrice / count;
    const avgPriceIndex = sumIdx / count;
    aggregatedByGoodId.set(goodId, {
      goodId, name: bucket.name, baseValueLt: bucket.baseValueLt, avgPriceLt, minPriceLt: minPrice, maxPriceLt: maxPrice,
      avgPriceIndex, minPriceIndex: minIdx, maxPriceIndex: maxIdx, totalStock: sumStock, maxBuyQty: bucket.maxBuyQty,
      marketCount: count, regionalQuotes: sortedRows,
    });
    priceByGoodId.set(goodId, {
      good_id: goodId, name: bucket.name, price_lt: avgPriceLt, price_index: avgPriceIndex,
      stock: sumStock, max_buy_qty: bucket.maxBuyQty, base_value_lt: bucket.baseValueLt,
    });
  }
  return { priceByGoodId, aggregatedByGoodId };
}

function EconomyPanel({ subject, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const { revision, worldResetEpoch } = useWindowRuntimeEpoch();
  const resolvedSubject = useResolvedSubject("economy", subject);
  const deepGoodId = resolvedSubject.startsWith("good:") ? resolvedSubject.slice(5) : null;
  const [tab, setTab] = useState<EconomyTabId>("goods");
  const [goodsCategory, setGoodsCategory] = useState<GoodCategory>("all");
  const [goodsRawSearch, setGoodsRawSearch] = useState("");
  const [goodsSearch, setGoodsSearch] = useState("");
  const [busyCmd, setBusyCmd] = useState(false);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [marketSnap, setMarketSnap] = useState<CachedMarketSnapshot | null>(null);
  const metaBundle = useEconomyMetadata();

  useEffect(() => {
    if (deepGoodId !== null && deepGoodId.length > 0) setTab("goods");
  }, [deepGoodId]);

  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (ev.ctrlKey && ev.key === "Tab") {
        ev.preventDefault();
        setTab((prev) => {
          const idx = ECONOMY_TABS.findIndex((t) => t.id === prev);
          const step = ev.shiftKey ? -1 : 1;
          const next = ECONOMY_TABS[(idx + step + ECONOMY_TABS.length) % ECONOMY_TABS.length];
          return next ? next.id : prev;
        });
        playUiCue("tab_switch");
      } else if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "f") {
        setTab("goods");
        const input = document.querySelector<HTMLInputElement>('input[type="search"]');
        if (input !== null) {
          ev.preventDefault();
          input.focus();
          input.select();
        }
      } else if (ev.key === "Escape" && (goodsRawSearch.length > 0 || goodsSearch.length > 0)) {
        ev.preventDefault();
        ev.stopPropagation();
        setGoodsRawSearch("");
        setGoodsSearch("");
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, [goodsRawSearch, goodsSearch]);

  useWindowDynamicTitle(formatEconomyDynamicTitle(tab, lang));

  useEffect(() => {
    void warmImageUrls([
      ECONOMY_LT_URL,
      ECONOMY_MARKET_ICON,
      ECONOMY_SPECIALTY_ICON,
      ECONOMY_ACCESS_ICON,
      ...Object.values(ECONOMY_CLASS_ICON_BY_CAT),
      ...ECONOMY_TABS.map((t) => t.icon),
      ...TRADE_GOODS_CATALOG.map((g) => `/assets/icons/trade_goods/${g.id}.png`),
    ]);
  }, []);

  const query = useWindowQuery<ExtendedEconomyDetailView & { readonly kind: "economy_detail" }>("economy_detail", { kind: "economy_detail" });
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>("economy_player_ctx", { kind: "character_detail", person_id: null });
  const refiningQuery = useWindowQuery<RefiningDetailView & { readonly kind: "refining_detail" }>("economy_refining_ctx", { kind: "refining_detail" });
  const talismanQuery = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>("economy_talisman_ctx", { kind: "talisman_detail" });
  const legendsQuery = useWindowQuery<WorldLegendsView & { readonly kind: "world_legends" }>("economy_legends_ctx", { kind: "world_legends" });

  const unlockedCraftGoodIds = useMemo(
    () =>
      resolveUnlockedCraftGoodIds({
        recipes: refiningQuery.data?.recipes ?? [],
        patterns: talismanQuery.data?.patterns ?? [],
        meta: metaBundle,
      }),
    [metaBundle, refiningQuery.data?.recipes, talismanQuery.data?.patterns],
  );

  const spreadMarketIdsKey = useMemo(() => (query.data?.spreads ?? []).map((s) => s.market_id).join(","), [query.data?.spreads]);
  const snapshotCacheKey = `${worldResetEpoch}:${revision}:${lang}:${spreadMarketIdsKey}`;

  useEffect(() => {
    const ids = spreadMarketIdsKey.length > 0 ? spreadMarketIdsKey.split(",") : [];
    if (ids.length === 0) { setMarketSnap(null); return undefined; }
    const cached = multiMarketCache.get(snapshotCacheKey);
    if (cached !== undefined) { setMarketSnap(cached); return undefined; }
    let cancelled = false;
    void Promise.all(
      ids.map((marketId) => fetchWindowView<MarketView & { readonly kind: "market_detail" }>({ kind: "market_detail", market_id: marketId }).catch(() => null)),
    ).then((results) => {
      if (cancelled) return;
      const valid = results.filter((r): r is MarketView & { readonly kind: "market_detail" } => r !== null);
      const snap: CachedMarketSnapshot = { firstMarketName: valid[0]?.name ?? null, marketViews: valid };
      if (multiMarketCache.size > 16) multiMarketCache.clear();
      multiMarketCache.set(snapshotCacheKey, snap);
      setMarketSnap(snap);
    });
    return () => { cancelled = true; };
  }, [snapshotCacheKey, spreadMarketIdsKey]);

  const { priceByGoodId, aggregatedByGoodId } = useMemo(() => aggregateMarketQuotes(marketSnap?.marketViews ?? []), [marketSnap]);

  const handleEnterEvergreen = async (): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({ kind: "world_misc_op", op: "enter_evergreen_tournament", target_id: null, aux_id: null, flag: null });
    setBusyCmd(false);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) query.refetch();
  };

  const data = query.data;
  const hasOpenTournament = typeof data?.open_tournament_id === "string" && data.open_tournament_id.trim().length > 0;
  const buckets = useMemo(
    () => (data !== null ? computeConservationBuckets(data.total_money_m, data.player_balance, data.sect_treasuries ?? [], data.spreads) : null),
    [data],
  );
  const gapHealthy = data !== null && Math.abs(data.ledger_gap) < 1e-5;
  const topSpreads = data !== null ? data.spreads.slice(0, 10) : [];
  const maxPriceIdx = Math.max(1.2, ...topSpreads.map((s) => s.price_index));
  const spreadsSvgH = Math.max(68, topSpreads.length * 20 + 20);
  const chartLedger = useMemo(() => (data !== null ? buildEconomyChartLedgerInput(data, legendsQuery.data) : null), [data, legendsQuery.data]);
  const playerRealmIndex = playerQuery.data?.realm_index ?? 0;
  const playerLocationId = playerQuery.data?.location_id ?? null;
  const playerMarketView =
    data?.player_market_id
      ? (marketSnap?.marketViews.find((m) => m.market_id === data.player_market_id) ?? marketSnap?.marketViews[0] ?? null)
      : (marketSnap?.marketViews[0] ?? null);
  const cargoFreeWt =
    playerMarketView !== null && typeof playerMarketView.cargo_capacity === "number" && typeof playerMarketView.cargo_weight === "number"
      ? Math.max(0, playerMarketView.cargo_capacity - playerMarketView.cargo_weight)
      : 30;

  const tabCount = (id: EconomyTabId): number | null => {
    if (id === "goods") return TRADE_GOODS_CATALOG.length;
    if (data === null) return null;
    if (id === "sects") return data.sect_treasury_count;
    if (id === "markets") return data.market_count;
    if (id === "arbitrage") return data.spreads.length;
    return null;
  };

  return (
    <div className="ttd-v1-ground" style={{ ...LIST_STACK_STYLE, gap: 7 }} data-testid="window-economy">
      {cmdStatus !== null && (
        <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="economy-command-status">
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}
      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Auditing MoneyLedger flows...", "Đang kiểm toán lưu thông linh thạch...", "正在审计灵石账本流向...")}</div>
      )}
      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">{formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}</div>
      )}

      {data !== null && (
        <>
          <EconomyKpiStrip
            data={data}
            formulaHGapText={formatFormulaHGap(data.ledger_gap, lang)}
            localMarketName={marketSnap?.firstMarketName ?? null}
            ledgerStatusNode={
              <span data-testid="economy-ledger-status" style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: gapHealthy ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)", flexShrink: 0 }}>
                {gapHealthy ? uiText(lang, "Sealed", "Cân bằng", "守恒") : uiText(lang, "Drift", "Lệch", "偏移")}
              </span>
            }
            lang={lang}
          />

          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
            <div role="tablist" aria-label={uiText(lang, "Economy tabs", "Mục kinh tế", "经济分页")} className="ttd-tab-bar" style={{ flex: 1, minWidth: 0 }}>
              {ECONOMY_TABS.map((t) => {
                const active = tab === t.id;
                const count = tabCount(t.id);
                return (
                  <button
                    key={t.id}
                    type="button"
                    role="tab"
                    aria-selected={active}
                    className={`ttd-v1-tab ${active ? "ttd-v1-tab-active" : ""}`}
                    style={{ minHeight: 28, padding: "3px 8px", fontSize: "var(--ttd-text-xs)" }}
                    data-testid={t.testId}
                    onClick={() => { playUiCue("tab_switch"); setTab(t.id); }}
                  >
                    <img src={t.icon} alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                    <span>{uiText(lang, t.en, t.vi, t.zh)}{count !== null ? ` (${count})` : ""}</span>
                  </button>
                );
              })}
            </div>
            {hasOpenTournament && tab !== "overview" && tab !== "wonders" && (
              <button type="button" className="ttd-btn-gold" disabled={busyCmd || locked} data-testid="btn-economy-enter-evergreen" onClick={() => void handleEnterEvergreen()}>
                {uiText(lang, "Enter Tournament", "Dự Đại Hội", "参加宗门大会")}
              </button>
            )}
          </div>

          {tab === "goods" && (
            <EconomyGoodsTab
              category={goodsCategory}
              onChangeCategory={setGoodsCategory}
              rawSearch={goodsRawSearch}
              searchFolded={goodsSearch}
              onSearchChange={(raw, folded) => { setGoodsRawSearch(raw); setGoodsSearch(folded); }}
              priceByGoodId={priceByGoodId}
              aggregatedByGoodId={aggregatedByGoodId}
              initialSelectedGoodId={deepGoodId}
              unlockedCraftGoodIds={unlockedCraftGoodIds}
              localMarketId={playerMarketView?.market_id ?? null}
              marketName={playerMarketView?.name ?? marketSnap?.firstMarketName ?? null}
              spreads={data.spreads}
              lang={lang}
            />
          )}

          {tab === "overview" && buckets !== null && (
            <>
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "MoneyLedger Conservation", "Biểu Đồ Bảo Toàn", "账本守恒图")}</span>
                </h3>
                <svg viewBox="0 0 780 80" width="100%" height={80} role="img" aria-label={uiText(lang, "MoneyLedger supply share chart", "Biểu đồ tỷ trọng tiền tệ", "灵石供给占比图")} data-testid="economy-conservation-svg" style={{ display: "block", border: "1px solid var(--ttd-parchment-border)", borderRadius: 2, backgroundColor: "var(--ttd-parchment-base)" }}>
                  {(() => {
                    const totalW = 748, x0 = 16;
                    const wSect = (totalW * buckets.sectSharePct) / 100;
                    const wMkt = (totalW * buckets.marketSharePct) / 100;
                    const wPriv = (totalW * buckets.privateSharePct) / 100;
                    const wPly = (totalW * buckets.playerSharePct) / 100;
                    const segs = [
                      { key: "sect", x: x0, w: wSect, fill: "var(--ttd-brass-bright)", label: uiText(lang, "Sect Treasuries", "Quốc khố Tông", "宗门国库"), val: buckets.sectTreasuryLt, pct: buckets.sectSharePct },
                      { key: "mkt", x: x0 + wSect, w: wMkt, fill: "var(--ttd-ink-link)", label: uiText(lang, "Market Pools", "Quỹ Phường thị", "坊市公池"), val: buckets.marketPoolLt, pct: buckets.marketSharePct },
                      { key: "priv", x: x0 + wSect + wMkt, w: wPriv, fill: "var(--ttd-ink-sepia)", label: uiText(lang, "Private / NPC Purses", "Túi Tư nhân / NPC", "散修/NPC私库"), val: buckets.privateNpcLt, pct: buckets.privateSharePct },
                      { key: "ply", x: x0 + wSect + wMkt + wPriv, w: wPly, fill: "var(--ttd-jade)", label: uiText(lang, "Player Purse", "Túi Người chơi", "玩家私库"), val: buckets.playerLt, pct: buckets.playerSharePct },
                    ];
                    return (
                      <>
                        {segs.map((s) => s.w > 0 ? (<rect key={s.key} x={s.x} y={16} width={Math.max(1.5, s.w)} height={22} fill={s.fill}><title>{`${s.label}: ${formatLt(s.val, lang)} (${formatNum(s.pct, 1)}%)`}</title></rect>) : null)}
                        {segs.map((s, idx) => (
                          <g key={`leg-${s.key}`}>
                            <rect x={16 + idx * 187} y={53} width={10} height={10} rx={2} fill={s.fill} />
                            <text x={30 + idx * 187} y={62} fontSize={11} fill="var(--ttd-ink-dark)">{`${s.label}: ${formatNum(s.pct, 1)}%`}</text>
                          </g>
                        ))}
                      </>
                    );
                  })()}
                </svg>
                <BreakdownTable breakdown={data.conservation} l10n={getWindowL10n()} />
              </section>

              {chartLedger !== null && (
                <HistoricalChartCanvas
                  title={uiText(lang, "Economic & Historical Pulse", "Nhịp Đập Kinh Tế & Lịch Sử", "经济与历史脉动")}
                  mode="economy_wars"
                  showModeSwitcher
                  ledger={chartLedger}
                  height={236}
                  locale={lang}
                />
              )}

              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Regional Price Spreads", "Chênh Lệch Giá Khu Vực", "区域价差")}</span>
                  <span style={SUBTLE_LABEL_STYLE} data-testid="economy-spreads-count">
                    {data.spreads.length < data.market_count ? `${data.spreads.length} / ${data.market_count}` : data.spreads.length}
                  </span>
                </h3>
                {topSpreads.length > 0 && (
                  <svg viewBox={`0 0 780 ${spreadsSvgH}`} width="100%" height={spreadsSvgH} role="img" aria-label={uiText(lang, "Regional price index bars", "Chỉ số giá theo vùng", "区域物价指数")} data-testid="economy-spreads-svg" style={{ display: "block", border: "1px solid var(--ttd-parchment-border)", borderRadius: 2, backgroundColor: "var(--ttd-parchment-base)" }}>
                    <defs><clipPath id="eco-spreads-label-clip"><rect x={8} y={0} width={212} height={spreadsSvgH} /></clipPath></defs>
                    {topSpreads.map((sp, idx) => {
                      const y = 10 + idx * 20;
                      const barW = Math.max(10, (sp.price_index / maxPriceIdx) * 456);
                      const tone = sp.price_index > 1.15 ? "var(--ttd-cinnabar)" : sp.price_index < 0.9 ? "var(--ttd-jade)" : "var(--ttd-brass-bright)";
                      return (
                        <g key={sp.market_id}>
                          <title>{`${sp.label}: ${formatNum(sp.price_index, 2)}x (${formatLt(sp.pool_balance_lt, lang)})`}</title>
                          <text x={12} y={y + 11} fontSize={11} fill="var(--ttd-ink-dark)" clipPath="url(#eco-spreads-label-clip)">{sp.label}</text>
                          <rect x={232} y={y + 2} width={barW} height={12} rx={2} fill={tone} />
                          <text x={764} y={y + 11} fontSize={11} textAnchor="end" fill="var(--ttd-ink-gilt)">{formatNum(sp.price_index, 2)}x</text>
                        </g>
                      );
                    })}
                  </svg>
                )}
                <div style={{ overflowX: "auto" }}>
                  <table style={TABLE_STYLE}>
                    <thead>
                      <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                        <th style={TABLE_CELL_STYLE}>{uiText(lang, "Market", "Phường thị", "坊市")}</th>
                        <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Index", "Chỉ số", "指数")}</th>
                        <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Pool", "Quỹ", "公池")}</th>
                      </tr>
                    </thead>
                    <tbody>
                      {data.spreads.slice(0, 8).map((sp) => (
                        <tr key={sp.market_id}>
                          <td style={TABLE_CELL_STYLE}><button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("market", sp.market_id)}>{sp.label}</button></td>
                          <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)" }}>{formatNum(sp.price_index, 2)}x</td>
                          <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-muted)" }}>{formatLt(sp.pool_balance_lt, lang)}</td>
                        </tr>
                      ))}
                    </tbody>
                  </table>
                </div>
              </section>

              <section className="ttd-v1-inset" data-testid="economy-tournament-strip" style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 10, flexWrap: "wrap", padding: "8px 10px" }}>
                <div style={{ display: "flex", flexDirection: "column", gap: 2, minWidth: 0, flex: 1 }}>
                  <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", letterSpacing: "0.03em" }}>
                    {uiText(lang, "Great Sect Tournament", "Đại Hội Tông Môn", "宗门大会")}
                  </strong>
                  <span style={{ fontSize: "var(--ttd-text-xs)", color: hasOpenTournament ? "var(--ttd-delta-pos)" : "var(--ttd-ink-muted)" }} data-testid="economy-tournament-status">
                    {hasOpenTournament
                      ? uiText(lang, "Open for registration — challenge Great Sect disciples for prestige and treasury rewards.", "Đang mở đăng ký — tỷ thí cùng đệ tử đại tông môn để tranh danh vọng và thưởng linh thạch.", "现已开放报名——与大宗弟子切磋论道，赢取声望与灵石嘉奖。")
                      : uiText(lang, "No tournament is currently open. Watch News or World Calendar for the next proclamation.", "Hiện chưa có Đại Hội nào mở. Theo dõi Tin Tức hoặc Lịch Thế Giới để đón kỳ khai hội kế tiếp.", "当前暂无宗门大会开启。请留意江湖传闻与纪年公告。")}
                  </span>
                </div>
                <button type="button" className={hasOpenTournament ? "ttd-btn-gold" : "ttd-wood-btn"} disabled={busyCmd || locked || !hasOpenTournament} data-testid="btn-economy-enter-evergreen" style={!hasOpenTournament ? { opacity: 0.52, cursor: "not-allowed" } : undefined} onClick={() => void handleEnterEvergreen()}>
                  {uiText(lang, "Enter Great Sect Tournament", "Dự Đại Hội Tông Môn", "参加宗门大会")}
                </button>
              </section>
            </>
          )}

          {tab === "sects" && <EconomySectsTab data={data} lang={lang} />}
          {tab === "markets" && <EconomyMarketsTab data={data} lang={lang} />}
          {tab === "arbitrage" && <EconomyArbitrageTab data={data} aggregatedByGoodId={aggregatedByGoodId} cargoFreeWt={cargoFreeWt} lang={lang} />}
          {tab === "auctions" && <EconomyAuctionsTab playerLocationId={playerLocationId} playerRealmIndex={playerRealmIndex} currentYear={legendsQuery.data?.year ?? WORLD_START_YEAR} lang={lang} />}
          {tab === "wonders" && (
            <EconomyWondersTab
              data={data}
              hasOpenTournament={hasOpenTournament}
              playerRealmIndex={playerRealmIndex}
              busy={busyCmd}
              locked={locked}
              lang={lang}
              onEnterEvergreen={() => void handleEnterEvergreen()}
            />
          )}
          {tab === "trends" && <EconomyTrendsTab data={data} legends={legendsQuery.data} lang={lang} />}
        </>
      )}
    </div>
  );
}

export default EconomyPanel;
