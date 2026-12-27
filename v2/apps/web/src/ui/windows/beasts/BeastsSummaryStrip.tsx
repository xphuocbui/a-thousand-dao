/**
 * 4-column summary KPI strip for the Spirit Beasts & Insect Colonies panel (`W21-08-12`, `W21-08-13`, `W21-08-18`).
 *
 * Uses dark brass icon sockets (`material_yeu_dan.png`, `badge_star_dao.png`, `win_beasts.png`,
 * `thiet_khai.png`), `decoding="sync"`, and rich `createTooltipTriggerProps` hover/focus explanations.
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
  readonly lang: UiLang;
}

const SUMMARY_TILE_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 2,
  padding: "7px 9px",
  borderRadius: 2,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-base)",
  color: "var(--ttd-ink-dark)",
  minWidth: 0,
  fontVariantNumeric: "tabular-nums",
};

const KPI_SOCKET_STYLE: CSSProperties = {
  width: 24,
  height: 24,
  flexShrink: 0,
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-dim)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  overflow: "hidden",
};

/** 4-column summary KPI strip rendered at the top of the Beasts & Colonies panel. */
export function BeastsSummaryStrip({
  summary,
  feedEntryCount,
  beastCap,
  colonyCap,
  lang,
}: BeastsSummaryStripProps) {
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
            uiText(lang, `${summary.beastCount} tamed (${summary.activeBeastCount} deployed in combat).`, `${summary.beastCount} linh thú (${summary.activeBeastCount} xuất chiến).`, `已驯服 ${summary.beastCount} 只（${summary.activeBeastCount} 只出战）。`),
          ),
        })}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <span style={KPI_SOCKET_STYLE}>
            <img src="/assets/icons/ui/win_beasts.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
          </span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Beast Slots", "Ô Linh Thú", "灵兽栏")}
          </span>
        </div>
        <strong style={{ fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-dark)" }} data-testid="beasts-count">
          {summary.beastCount}
          {typeof beastCap === "number" ? ` / ${beastCap}` : ""}
        </strong>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {summary.activeBeastCount} {uiText(lang, "active", "xuất chiến", "出战")}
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
          <span style={KPI_SOCKET_STYLE}>
            <img src="/assets/icons/insects/thiet_khai.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
          </span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Colony Slots", "Ô Trùng Bầy", "虫群栏")}
          </span>
        </div>
        <strong style={{ fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-dark)" }} data-testid="colonies-count">
          {summary.colonyCount}
          {typeof colonyCap === "number" ? ` / ${colonyCap}` : ""}
        </strong>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {summary.deployedColonyCount} {uiText(lang, "deployed", "xuất trận", "出战")}
        </span>
      </div>

      <div
        style={SUMMARY_TILE_STYLE}
        tabIndex={0}
        {...createTooltipTriggerProps({
          entityKey: "ui:beasts:kpi:feed",
          inlineFallback: buildInlineTooltip(
            "ui:beasts:kpi:feed",
            uiText(lang, "Feed Cores", "Yêu Đan", "妖丹"),
            uiText(lang, `Total stack quantity across ${feedEntryCount} eligible feed entries.`, `Tổng số lượng từ ${feedEntryCount} chồng nguyên liệu cho ăn.`, `共 ${feedEntryCount} 组可用投喂材料总数量。`),
          ),
        })}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <span style={KPI_SOCKET_STYLE}>
            <img src="/assets/icons/items/material_yeu_dan.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
          </span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Feed Cores", "Yêu Đan", "妖丹")}
          </span>
        </div>
        <strong style={{ fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-dark)" }} data-testid="beasts-feed-count">
          {summary.feedCoreCount}
        </strong>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "in satchel", "trong hành trang", "行囊库存")}
        </span>
      </div>

      <div
        style={SUMMARY_TILE_STYLE}
        tabIndex={0}
        {...createTooltipTriggerProps({
          entityKey: "ui:beasts:kpi:natal",
          inlineFallback: buildInlineTooltip(
            "ui:beasts:kpi:natal",
            uiText(lang, "Natal Bond", "Bản Mệnh", "本命契约"),
            summary.natalBeastName !== null
              ? uiText(lang, `Soul-bound with ${summary.natalBeastName}.`, `Khế ước bản mệnh với ${summary.natalBeastName}.`, `已与 ${summary.natalBeastName} 缔结本命契约。`)
              : uiText(lang, "Requires a hatched beast with loyalty >= 70.", "Cần linh thú đã nở đạt trung thành >= 70.", "需已孵化且忠诚 >= 70 的灵兽。"),
          ),
        })}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <span style={KPI_SOCKET_STYLE}>
            <img src="/assets/icons/ui/badge_star_dao.png" alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
          </span>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Natal Bond", "Bản Mệnh", "本命契约")}
          </span>
        </div>
        <strong
          style={{
            fontSize: "var(--ttd-text-small)",
            color: "var(--ttd-ink-dark)",
            overflow: "hidden",
            textOverflow: "ellipsis",
            whiteSpace: "nowrap",
          }}
        >
          {summary.natalBeastName ?? uiText(lang, "None", "Chưa có", "无")}
        </strong>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {summary.eggCount} {uiText(lang, "eggs", "trứng", "蛋")} · {summary.broodCount} {uiText(lang, "broods", "ổ", "卵")}
        </span>
      </div>
    </div>
  );
}
