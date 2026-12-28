/**
 * 4-column summary KPI strip matching v1 (`beasts_window.gd:630-715`):
 * `Beast Slots`, `Colony Slots`, `Swarm Load` (with Overload warning), and `Vitality`
 * (with healthy/natal summary & Feed Core count preserved in tooltip/subtitle).
 */

import type { CSSProperties } from "react";
import { uiText, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { BeastsSummaryCounts } from "./beasts_logic.js";

export interface BeastsSummaryStripProps {
  readonly summary: BeastsSummaryCounts;
  readonly feedEntryCount: number;
  readonly beastCap?: number;
  readonly colonyCap?: number;
  readonly swarmLoad?: number;
  readonly swarmBudget?: number;
  readonly swarmOverloaded?: boolean;
  readonly lang: UiLang;
}

const SUMMARY_TILE_STYLE: CSSProperties = {
  display: "flex", flexDirection: "column", gap: 2, padding: "7px 9px", borderRadius: 2,
  border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-base)",
  color: "var(--ttd-ink-dark)", minWidth: 0, fontVariantNumeric: "tabular-nums",
};

const KPI_SOCKET_STYLE: CSSProperties = {
  width: 24, height: 24, flexShrink: 0, borderRadius: 2,
  border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-lacquer-deep)",
  display: "inline-flex", alignItems: "center", justifyContent: "center", overflow: "hidden",
};

/** 4-column v1 summary KPI strip (`Beast Slots`, `Colony Slots`, `Swarm Load`, `Vitality`). */
export function BeastsSummaryStrip({
  summary, feedEntryCount, beastCap, colonyCap, swarmLoad = 0, swarmBudget = 250, swarmOverloaded = false, lang,
}: BeastsSummaryStripProps) {
  const safeBudget = Math.max(1, swarmBudget);
  const overCapBeasts = typeof beastCap === "number" && summary.beastCount > beastCap;
  const overCapColonies = typeof colonyCap === "number" && summary.colonyCount > colonyCap;

  return (
    <div style={{ display: "grid", gridTemplateColumns: "repeat(4, minmax(0, 1fr))", gap: 6, flexShrink: 0 }}>
      <div
        style={SUMMARY_TILE_STYLE}
        tabIndex={0}
        {...createTooltipTriggerProps({
          entityKey: "ui:beasts:kpi:slots",
          inlineFallback: buildInlineTooltip(
            "ui:beasts:kpi:slots",
            uiText(lang, "Beast Slots", "Ô Linh Thú", "灵兽栏"),
            uiText(lang, `${summary.beastCount} tamed (${summary.activeBeastCount} active in combat).`, `${summary.beastCount} linh thú (${summary.activeBeastCount} xuất chiến).`, `已驯服 ${summary.beastCount} 只（${summary.activeBeastCount} 只出战）。`),
          ),
        })}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <span style={KPI_SOCKET_STYLE}><img src="/assets/icons/ui/win_beasts.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} /></span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Beast Slots", "Ô Linh Thú", "灵兽栏")}</span>
        </div>
        <strong style={{ fontSize: "var(--ttd-text-large)", color: overCapBeasts ? "var(--ttd-cinnabar)" : "var(--ttd-ink-dark)" }} data-testid="beasts-count">
          {summary.beastCount}{typeof beastCap === "number" ? ` / ${beastCap}` : ""}
        </strong>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: overCapBeasts ? "var(--ttd-cinnabar)" : "var(--ttd-ink-muted)" }}>
          {overCapBeasts ? uiText(lang, "OVER CAP", "VƯỢT GIỚI HẠN", "超出上限") : `${summary.activeBeastCount} ${uiText(lang, "active", "xuất chiến", "出战")}`}
        </span>
      </div>

      <div
        style={SUMMARY_TILE_STYLE}
        tabIndex={0}
        {...createTooltipTriggerProps({
          entityKey: "ui:beasts:kpi:colonies",
          inlineFallback: buildInlineTooltip(
            "ui:beasts:kpi:colonies",
            uiText(lang, "Colony Slots", "Ô Trùng Bầy", "虫群栏"),
            uiText(lang, `${summary.colonyCount} colonies (${summary.deployedColonyCount} deployed).`, `${summary.colonyCount} trùng bầy (${summary.deployedColonyCount} xuất trận).`, `拥有 ${summary.colonyCount} 群（${summary.deployedColonyCount} 群出战）。`),
          ),
        })}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <span style={KPI_SOCKET_STYLE}><img src="/assets/icons/insects/thiet_khai.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} /></span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Colony Slots", "Ô Trùng Bầy", "虫群栏")}</span>
        </div>
        <strong style={{ fontSize: "var(--ttd-text-large)", color: overCapColonies ? "var(--ttd-cinnabar)" : "var(--ttd-ink-dark)" }} data-testid="colonies-count">
          {summary.colonyCount}{typeof colonyCap === "number" ? ` / ${colonyCap}` : ""}
        </strong>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: overCapColonies ? "var(--ttd-cinnabar)" : "var(--ttd-ink-muted)" }}>
          {overCapColonies ? uiText(lang, "OVER CAP", "VƯỢT GIỚI HẠN", "超出上限") : `${summary.deployedColonyCount} ${uiText(lang, "deployed", "xuất trận", "出战")}`}
        </span>
      </div>

      <div
        style={{ ...SUMMARY_TILE_STYLE, borderColor: swarmOverloaded ? "var(--ttd-cinnabar)" : "var(--ttd-sepia-line)" }}
        tabIndex={0}
        {...createTooltipTriggerProps({
          entityKey: "ui:beasts:kpi:swarm_load",
          inlineFallback: buildInlineTooltip(
            "ui:beasts:kpi:swarm_load",
            uiText(lang, "Swarm Load", "Tải Trùng Bầy", "虫群负荷"),
            uiText(lang, `Control load ${swarmLoad} / ${safeBudget}. Feed cores in satchel: ${summary.feedCoreCount} (${feedEntryCount} entries).`, `Tải điều khiển ${swarmLoad} / ${safeBudget}. Yêu đan trong túi: ${summary.feedCoreCount} (${feedEntryCount} nhóm).`, `控制负荷 ${swarmLoad} / ${safeBudget}。行囊妖丹：${summary.feedCoreCount}（${feedEntryCount} 组）。`),
          ),
        })}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <span style={KPI_SOCKET_STYLE}><img src="/assets/icons/items/material_yeu_dan.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} /></span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Swarm Load", "Tải Trùng Bầy", "虫群负荷")}</span>
        </div>
        <strong style={{ fontSize: "var(--ttd-text-large)", color: swarmOverloaded ? "var(--ttd-cinnabar)" : "var(--ttd-ink-dark)" }} data-testid="beasts-swarm-load">
          {swarmLoad} / {safeBudget}
        </strong>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: swarmOverloaded ? "var(--ttd-cinnabar)" : "var(--ttd-ink-muted)" }} data-testid="beasts-feed-count">
          {swarmOverloaded ? uiText(lang, "OVERLOAD", "QUÁ TẢI", "超载") : `${summary.feedCoreCount} ${uiText(lang, "cores", "yêu đan", "妖丹")}`}
        </span>
      </div>

      <div
        style={SUMMARY_TILE_STYLE}
        tabIndex={0}
        {...createTooltipTriggerProps({
          entityKey: "ui:beasts:kpi:vitality",
          inlineFallback: buildInlineTooltip(
            "ui:beasts:kpi:vitality",
            uiText(lang, "Vitality", "Sinh Lực & Bản Mệnh", "生机与本命"),
            summary.natalBeastName !== null
              ? uiText(lang, `Healthy companions: ${summary.healthyBeastCount}/${summary.beastCount}. Natal bond: ${summary.natalBeastName}.`, `Linh thú khỏe mạnh: ${summary.healthyBeastCount}/${summary.beastCount}. Bản mệnh: ${summary.natalBeastName}.`, `健康灵兽：${summary.healthyBeastCount}/${summary.beastCount}。本命：${summary.natalBeastName}。`)
              : uiText(lang, `Healthy companions: ${summary.healthyBeastCount}/${summary.beastCount}. Eggs: ${summary.eggCount} · Broods: ${summary.broodCount}.`, `Linh thú khỏe mạnh: ${summary.healthyBeastCount}/${summary.beastCount}. Trứng: ${summary.eggCount} · Ổ: ${summary.broodCount}.`, `健康灵兽：${summary.healthyBeastCount}/${summary.beastCount}。蛋：${summary.eggCount} · 卵：${summary.broodCount}。`),
          ),
        })}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <span style={KPI_SOCKET_STYLE}><img src="/assets/icons/ui/badge_star_dao.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} /></span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Vitality", "Sinh Lực", "生机")}</span>
        </div>
        <strong style={{ fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-dark)" }} data-testid="beasts-vitality">
          {summary.healthyBeastCount} / {summary.beastCount}
        </strong>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
          {summary.natalBeastName ?? `${summary.eggCount} ${uiText(lang, "eggs", "trứng", "蛋")} · ${summary.broodCount} ${uiText(lang, "broods", "ổ", "卵")}`}
        </span>
      </div>
    </div>
  );
}
