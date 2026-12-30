/**
 * World Legends `World Ledger` tab (`world_legends_window.gd:3125-3694`):
 * - Active Era banner (`name_hv`/`name_han`, `years_active`, color-coded modifiers)
 * - 5-mode `HistoricalChartCanvas` (`pop_realms`, `high_realms`, `top_sects`, `economy_wars`, `flows`)
 * - 7-column Great Powers Hegemony table (`Rank`, `Sect`, `Power`, `Regions`, `Members`, `Treasury`, `Standing`)
 *   cross-referenced live against `EconomyDetailView.sect_treasuries`
 * - `World Annals Ledger`, `Permanent Ruins & Landmarks`, and `Top Dao Lineages` summary cards.
 */

import { useMemo, useState, type CSSProperties } from "react";
import type { EconomyDetailView, ObserverDashboardView } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  formatNum,
  humanizeSlug,
  navigateToWindow,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  HistoricalChartCanvas,
  type ChartEraBand,
  type ChartEventMarker,
  type ChartModeId,
  type LedgerChartInput,
} from "../../widgets/HistoricalChartCanvas.js";
import {
  LEGENDS_ERA_MEDALLION,
  formatHegemonyRankLabel,
  isValidHegemonyRank,
  resolveLegendLineageTarget,
  resolveRankMedalUrl,
  type ExtendedGreatPowerDto,
  type ExtendedWorldLegendsView,
} from "./world_legends_helpers.js";

const PAPER_SECTION: CSSProperties = {
  ...SECTION_STYLE,
  backgroundColor: "var(--ttd-parchment-card)",
  borderColor: "var(--ttd-sepia-line)",
};

const MEDALLION_SOCKET_STYLE: CSSProperties = {
  width: 36,
  height: 36,
  flexShrink: 0,
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  borderRadius: 3,
  border: "1px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-header)",
};

const LINK_ON_PAPER_STYLE: CSSProperties = { color: "var(--ttd-ink-link)" };

/** Builds `LedgerChartInput` using streamed `annual_series` only (never fabricates historical curves). */
export function buildLegendsChartInput(
  data: ExtendedWorldLegendsView,
  _economyData: EconomyDetailView | null,
  _observerData: ObserverDashboardView | null,
): LedgerChartInput {
  const eras: ChartEraBand[] = data.eras.map((e, i) => ({
    id: e.era_id,
    label: e.name_hv ?? e.name,
    startYear: e.start_year,
    endYear: e.end_year ?? data.year,
    colorVar: i % 2 === 0 ? "--ttd-brass-bright" : "--ttd-rarity-bar-2",
  }));
  const eventMarkers: ChartEventMarker[] = [
    ...data.eras.map((e) => ({ year: e.start_year, kind: "era" as const, label: e.name })),
    ...data.wars.map((w) => ({ year: w.start_year, kind: "gp_shift" as const, label: `${w.attacker_name} vs ${w.defender_name}` })),
    ...data.legends.filter((l) => l.death_year !== null).map((l) => ({ year: l.death_year ?? data.year, kind: "ruin" as const, label: l.name })),
  ];
  const sectNames: Record<string, string> = {};
  for (const gp of data.great_powers) sectNames[gp.sect_id] = gp.name;

  if (data.annual_series && data.annual_series.years.length > 0) {
    return { annualSeries: data.annual_series, eras, eventMarkers, sectNames };
  }

  return {
    eras,
    eventMarkers,
    sectNames,
    annualSeries: {
      years: [],
      livingPop: [],
      realmCounts: [],
      topSects: [],
      moneySupply: [],
      gdpTurnover: [],
      commonsMinCover: [],
      activeWars: [],
      births: [],
      deathsNat: [],
      deathsViol: [],
    },
  };
}

function resolvePowerStanding(
  gp: ExtendedGreatPowerDto,
  hegemonId: string | null,
  hegRatio: number,
  activeWarSectIds: ReadonlySet<string>,
  lang: UiLang,
): { readonly label: string; readonly tone: "hegemon" | "rival" | "strained" | "active"; readonly tip: string } {
  if (gp.status.toLowerCase() === "fallen" || !isValidHegemonyRank(gp.hegemony_rank)) {
    return {
      label: humanizeSlug(gp.standing ?? gp.status),
      tone: "active",
      tip: uiText(lang, "Standing in the continental hegemony ledger.", "Vị thế trong sổ cường quyền đại lục.", "大陆霸权总录中的当前位势。"),
    };
  }
  const isHeg = hegemonId !== null && gp.sect_id === hegemonId && hegRatio >= 1.5;
  if (isHeg) {
    return {
      label: `${uiText(lang, "Hegemon", "Bá chủ", "霸主")} (${hegRatio.toFixed(1)}×)`,
      tone: "hegemon",
      tip: uiText(lang, "Dominates continental balance; risks Coalition Friction.", "Chi phối đại cục đại lục; dễ gây liên minh kháng cự.", "主导大陆格局，易引发合纵制衡。"),
    };
  }
  if (activeWarSectIds.has(gp.sect_id)) {
    return {
      label: uiText(lang, "Strained", "Căng thẳng", "吃紧"),
      tone: "strained",
      tip: uiText(lang, "Actively engaged in sect warfare.", "Đang cuốn vào chiến tranh tông môn.", "正卷入宗门战事。"),
    };
  }
  if (hegemonId !== null && isValidHegemonyRank(gp.hegemony_rank) && gp.hegemony_rank <= 3) {
    return {
      label: uiText(lang, "Rival", "Kình địch", "竞逐"),
      tone: "rival",
      tip: uiText(lang, "Top contender challenging the reigning hegemon.", "Thế lực hàng đầu đối trọng với bá chủ.", "足以抗衡霸主的前列势力。"),
    };
  }
  return {
    label: humanizeSlug(gp.standing ?? gp.status),
    tone: "active",
    tip: uiText(lang, "Standing in the continental hegemony ledger.", "Vị thế trong sổ cường quyền đại lục.", "大陆霸权总录中的当前位势。"),
  };
}

export function LegendsLedgerTab({
  data,
  lang,
  economyData = null,
  observerData = null,
}: {
  readonly data: ExtendedWorldLegendsView;
  readonly lang: UiLang;
  readonly economyData?: EconomyDetailView | null;
  readonly observerData?: ObserverDashboardView | null;
}) {
  const [chartMode, setChartMode] = useState<ChartModeId>("economy_wars");
  const fallenTotal = Math.max(0, data.fallen_legends_total);
  const livingTotal = Math.max(0, data.legends_total - fallenTotal);
  const totalPowerMembers = data.great_powers.reduce((acc, g) => acc + g.member_count, 0);
  const activeEra = data.eras.find((e) => e.end_year === null) ?? data.eras[0] ?? null;
  const hasStreamedAnnual = Boolean(data.annual_series && data.annual_series.years.length > 0);

  const chartInput = useMemo(
    () => buildLegendsChartInput(data, economyData, observerData),
    [data, economyData, observerData],
  );

  const treasuryBySect = useMemo(() => {
    const map = new Map<string, number>();
    for (const row of economyData?.sect_treasuries ?? []) map.set(row.sect_id, row.treasury_lt);
    return map;
  }, [economyData?.sect_treasuries]);

  const activeWarSectIds = useMemo(() => {
    const set = new Set<string>();
    for (const w of data.wars) {
      if (["active", "ongoing"].includes(w.status.toLowerCase())) {
        set.add(w.attacker_id);
        set.add(w.defender_id);
      }
    }
    return set;
  }, [data.wars]);

  const topPowers = data.great_powers.slice(0, 6);
  const hegemonId = data.hegemon_id ?? topPowers[0]?.sect_id ?? null;
  const p0 = topPowers[0] ? (topPowers[0].power_score ?? topPowers[0].member_count * 10) : 0;
  const p1 = topPowers[1] ? (topPowers[1].power_score ?? topPowers[1].member_count * 10) : 0;
  const hegRatio = typeof data.hegemony_ratio === "number" ? data.hegemony_ratio : (p1 > 0 ? p0 / p1 : 1);
  const coalitionRisk = hegemonId !== null && hegRatio >= 1.5;

  const landmarks = data.landmarks ?? [];
  const lineages = data.top_lineages ?? [];

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="legends-ledger-tab">
      {activeEra !== null && (
        <section style={{ ...PAPER_SECTION, padding: "8px 10px" }} data-testid="legends-active-era-banner">
          <div style={{ display: "flex", alignItems: "flex-start", gap: 10, flexWrap: "wrap" }}>
            <span style={MEDALLION_SOCKET_STYLE}><img src={LEGENDS_ERA_MEDALLION} alt="" aria-hidden="true" width={22} height={22} /></span>
            <div style={{ flex: 1, minWidth: 200, display: "flex", flexDirection: "column", gap: 3 }}>
              <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
                <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>
                  {activeEra.name_hv ?? activeEra.name}
                  {activeEra.name_han ? ` · ${activeEra.name_han}` : ""}
                </strong>
                <span style={{ ...PILL_BADGE_STYLE, fontVariantNumeric: "tabular-nums" }}>
                  Y{activeEra.start_year}–{activeEra.end_year ?? uiText(lang, "Now", "Nay", "今")}
                  {` (${activeEra.years_active ?? Math.max(0, (activeEra.end_year ?? data.year) - activeEra.start_year)}y)`}
                </span>
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{activeEra.summary}</div>
              {(activeEra.modifiers?.length ?? 0) > 0 && (
                <div style={{ display: "flex", gap: 5, flexWrap: "wrap", marginTop: 2 }}>
                  {(activeEra.modifiers ?? []).map((mod) => {
                    const pos = mod.value > 0;
                    const neg = mod.value < 0;
                    return (
                      <span
                        key={mod.key}
                        style={{
                          ...PILL_BADGE_STYLE,
                          color: pos ? "var(--ttd-delta-pos)" : neg ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)",
                          borderColor: pos ? "var(--ttd-delta-pos)" : neg ? "var(--ttd-delta-neg)" : "var(--ttd-sepia-line)",
                        }}
                      >
                        {mod.label ?? humanizeSlug(mod.key)} {pos ? "+" : ""}{mod.value}{mod.unit ?? "%"}
                      </span>
                    );
                  })}
                </div>
              )}
            </div>
          </div>
        </section>
      )}

      {/* 5-mode HistoricalChartCanvas (`world_legends_window.gd:3249-3322`) */}
      <section style={PAPER_SECTION} data-testid="legends-chart-card">
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
          <h3 style={SECTION_TITLE_STYLE}>
            <span>{uiText(lang, "Continental Historical Charts", "Biểu Đồ Lịch Sử Đại Lục", "大陆历史走势")}</span>
          </h3>
          {!hasStreamedAnnual && (
            <span data-testid="legends-chart-empty-note" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {uiText(lang, "Annual historical series not yet recorded for this run.", "Chưa có chuỗi mẫu lịch sử thường niên cho lượt chơi này.", "本局尚无年度历史采样数据。")}
            </span>
          )}
        </div>
        <HistoricalChartCanvas
          mode={chartMode}
          onModeChange={setChartMode}
          showModeSwitcher
          ledger={chartInput}
          locale={lang}
          height={296}
        />
      </section>

      <section style={PAPER_SECTION} data-testid="legends-great-powers-card">
        <h3 style={SECTION_TITLE_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
            {uiText(lang, "Continental Great Powers", "Bảng Cường Quyền Đại Lục", "大陆霸权榜单")}
            {coalitionRisk && (
              <span
                data-testid="legends-coalition-pill"
                style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-crimson-lacquer)", borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)" }}
              >
                {uiText(lang, "Coalition Friction", "Liên Minh Kháng Cự", "合纵制衡")}
              </span>
            )}
          </span>
          <span style={SUBTLE_LABEL_STYLE}>Y{data.year}</span>
        </h3>
        <hr style={FILIGREE_RULE_STYLE} />
        <div style={{ overflowX: "auto" }}>
          <table style={TABLE_STYLE}>
            <thead>
              <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                <th style={TABLE_CELL_STYLE}>#</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Sect", "Tông môn", "宗门")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Power", "Thực lực", "战力")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Regions", "Vùng", "州域")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Members", "Đệ tử", "弟子")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Treasury", "Ngân khố", "库银")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Standing", "Vị thế", "格局")}</th>
              </tr>
            </thead>
            <tbody>
              {topPowers.map((gp) => {
                const validRank = isValidHegemonyRank(gp.hegemony_rank);
                const medal = validRank ? resolveRankMedalUrl(gp.hegemony_rank) : null;
                const treasury = typeof gp.treasury === "number" ? gp.treasury : (treasuryBySect.get(gp.sect_id) ?? null);
                const depleted = treasury !== null && treasury <= 0;
                const standing = resolvePowerStanding(gp, hegemonId, hegRatio, activeWarSectIds, lang);
                const tipProps = createTooltipTriggerProps<HTMLSpanElement>({
                  entityKey: `ui:legends:gp:${gp.sect_id}`,
                  inlineFallback: buildInlineTooltip(`ui:legends:gp:${gp.sect_id}`, gp.name, standing.tip),
                });
                return (
                  <tr key={gp.sect_id}>
                    <td style={TABLE_CELL_STYLE}>{medal !== null ? <img src={medal} alt={`#${gp.hegemony_rank}`} width={16} height={16} decoding="sync" /> : formatHegemonyRankLabel(gp.hegemony_rank)}</td>
                    <td style={TABLE_CELL_STYLE}><button type="button" className="ttd-tooltip-link" style={LINK_ON_PAPER_STYLE} onClick={() => navigateToWindow("sect", gp.sect_id)}>{gp.name}</button></td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{formatNum(gp.power_score ?? gp.member_count * 10, 0)}</td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{gp.regions !== undefined && gp.regions !== null ? gp.regions : "—"}</td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{gp.member_count}</td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: depleted ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)", fontWeight: depleted ? 700 : 500 }}>
                      {treasury !== null ? `${formatNum(treasury, 0)} LT${depleted ? " !" : ""}` : "—"}
                    </td>
                    <td style={TABLE_CELL_STYLE}>
                      <span
                        tabIndex={0}
                        {...tipProps}
                        style={{
                          ...PILL_BADGE_STYLE,
                          backgroundColor: standing.tone === "hegemon" ? "var(--ttd-lacquer-header)" : standing.tone === "strained" ? "var(--ttd-crimson-lacquer)" : "var(--ttd-parchment-base)",
                          color: standing.tone === "hegemon" || standing.tone === "strained" ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)",
                          borderColor: standing.tone === "rival" ? "var(--ttd-ink-gilt)" : "var(--ttd-sepia-line)",
                        }}
                      >
                        {standing.label}
                      </span>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </section>

      <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8 }}>
        <section style={PAPER_SECTION} data-testid="legends-ruins-card">
          <h3 style={SECTION_TITLE_STYLE}>
            <span>{uiText(lang, "Permanent Ruins & Landmarks", "Di Tích & Kỳ Quan Vĩnh Cửu", "永久遗迹与名胜")}</span>
            <span style={SUBTLE_LABEL_STYLE}>{landmarks.length}</span>
          </h3>
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {landmarks.length === 0 ? (
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "No permanent landmarks recorded yet.", "Chưa ghi nhận di tích nào.", "暂无永久遗迹记载。")}</span>
            ) : landmarks.map((lm) => (
              <div key={lm.id} style={{ display: "flex", justifyContent: "space-between", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
                {lm.place_id ? (
                  <button type="button" className="ttd-tooltip-link" style={LINK_ON_PAPER_STYLE} onClick={() => navigateToWindow("places", lm.place_id!)}>{lm.name}</button>
                ) : <strong>{lm.name}</strong>}
                <span style={{ color: "var(--ttd-ink-muted)" }}>{[lm.kind, lm.summary].filter(Boolean).join(" · ") || "—"}</span>
              </div>
            ))}
          </div>
        </section>

        <section style={PAPER_SECTION} data-testid="legends-lineages-card">
          <h3 style={SECTION_TITLE_STYLE}>
            <span>{uiText(lang, "Top Dao Lineages", "Đạo Thống Lừng Lẫy", "顶级道统")}</span>
            <span style={SUBTLE_LABEL_STYLE}>{lineages.length}</span>
          </h3>
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {lineages.length === 0 ? (
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "No lineages recorded yet.", "Chưa ghi nhận đạo thống nào.", "暂无道统记载。")}</span>
            ) : lineages.map((lin) => {
              const target = resolveLegendLineageTarget(lin, data);
              return (
                <div key={lin.id} style={{ display: "flex", justifyContent: "space-between", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
                  {target !== null ? (
                    <button
                      type="button"
                      className="ttd-tooltip-link"
                      data-testid={`legends-lineage-link-${lin.id}`}
                      data-target-kind={target.kind}
                      data-target-id={target.targetId}
                      style={LINK_ON_PAPER_STYLE}
                      onClick={() => navigateToWindow(target.kind, target.targetId)}
                    >
                      {lin.name}
                    </button>
                  ) : (
                    <strong>{lin.name}</strong>
                  )}
                  <span style={{ color: "var(--ttd-ink-muted)" }}>
                    {lin.renown !== null && lin.renown !== undefined ? `${formatNum(lin.renown, 0)} renown` : lin.sect_name ?? "—"}
                  </span>
                </div>
              );
            })}
          </div>
        </section>
      </div>

      <section style={PAPER_SECTION}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "World Annals Ledger", "Sổ Tổng Hợp Sử Liệu", "史志总览")}</span>
          <span style={SUBTLE_LABEL_STYLE}>{data.eras.length}</span>
        </h3>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8 }}>
          <table style={TABLE_STYLE}>
            <tbody>
              <tr><td style={TABLE_CELL_STYLE}>{uiText(lang, "Recorded Eras", "Số kỷ nguyên", "已记录纪元")}</td><td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{data.eras.length}</td></tr>
              <tr><td style={TABLE_CELL_STYLE}>{uiText(lang, "Active Sects", "Tông môn tồn tại", "存续宗门")}</td><td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{data.active_sect_count}</td></tr>
              <tr><td style={TABLE_CELL_STYLE}>{uiText(lang, "Fallen Sects", "Tông môn diệt vong", "覆灭宗门")}</td><td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{data.fallen_sect_count}</td></tr>
            </tbody>
          </table>
          <table style={TABLE_STYLE}>
            <tbody>
              <tr><td style={TABLE_CELL_STYLE}>{uiText(lang, "Great Power Members", "Tổng đệ tử cường quyền", "大势力弟子总数")}</td><td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{totalPowerMembers}</td></tr>
              <tr><td style={TABLE_CELL_STYLE}>{uiText(lang, "Living / Fallen Legends", "Cao thủ sống / đã mất", "在世 / 陨落传奇")}</td><td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{livingTotal} / {fallenTotal}</td></tr>
            </tbody>
          </table>
        </div>
      </section>
    </div>
  );
}
