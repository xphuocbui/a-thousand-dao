/**
 * v1 Rankings visual components (`V18` RL-R01, RL-R02, RL-R05, RL-R06):
 * - Top-3 Podium Strip (`#1` 84px gold paper, `#2/#3` 78px paper, `28x28` medals, `52x63` portraits)
 * - 8-Column Tabular Header + Brass Filigree Rule
 * - Sect Hegemony Table
 * - Power Rankings OFF State (`72px` medallion, `RATED PANELS` inset, Settings hint)
 */

import type { RankingRowDto } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  formatNum,
  formatRealm,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";

const PODIUM_MEDALS = [
  "/assets/icons/ui/medal_rank_1_gold.png",
  "/assets/icons/ui/medal_rank_2_silver.png",
  "/assets/icons/ui/medal_rank_3_bronze.png",
] as const;

export const RANKINGS_GRID_COLUMNS = "54px 40px minmax(0, 1.2fr) minmax(0, 0.9fr) minmax(195px, 1.1fr) 86px 70px 48px";

export function realmRingVar(realmIndex: number): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return `var(--ttd-realm-ring-${idx})`;
}

/** Top-3 Podium strip rendered above the tabular rankings ledger (`rankings_window.gd:946-1093`). */
export function RankingsPodiumStrip({
  rows,
  lang,
}: {
  readonly rows: readonly RankingRowDto[];
  readonly lang: UiLang;
}) {
  const topThree = rows.slice(0, 3);
  if (topThree.length === 0) return null;

  return (
    <div
      data-testid="rankings-podium-strip"
      style={{
        display: "grid",
        gridTemplateColumns: "repeat(3, minmax(0, 1fr))",
        gap: 8,
        alignItems: "end",
        flexShrink: 0,
      }}
    >
      {topThree.map((row, idx) => {
        const rank = idx + 1;
        const isFirst = rank === 1;
        const borderVar =
          rank === 1
            ? "var(--ttd-rank-1-border)"
            : rank === 2
              ? "var(--ttd-rank-2-border)"
              : "var(--ttd-rank-3-border)";
        const portrait = resolvePortraitUrl({
          person_id: row.person_id,
          name: row.name,
          age: row.age ?? 30,
          realm_index: row.realm_index,
          sect_id: row.sect_id,
          sect_name: row.sect_name,
          sex: row.sex ?? null,
          portrait_path: row.portrait_path ?? null,
        });
        const podiumTip = createTooltipTriggerProps<HTMLButtonElement>({
          entityKey: row.person_id,
          inlineFallback: buildInlineTooltip(
            row.person_id,
            `#${rank} ${row.name}`,
            `${formatRealm(row.realm_index, lang)} · L${row.level}${row.sect_name ? ` · ${row.sect_name}` : ""}\n${uiText(lang, "Power", "Chiến lực", "战力")}: ${formatNum(row.rating, 0)} · ${uiText(lang, "Fights", "Trận", "战次")}: ${row.matches}`,
          ),
        });
        return (
          <button
            key={row.person_id}
            type="button"
            data-testid={`rankings-podium-${rank}`}
            onClick={() => navigateToWindow("character", row.person_id)}
            {...podiumTip}
            style={{
              display: "flex",
              alignItems: "center",
              gap: 8,
              minHeight: isFirst ? 84 : 78,
              padding: "6px 8px",
              borderRadius: 2,
              border: `${isFirst ? 2 : 1}px solid ${borderVar}`,
              backgroundColor: isFirst ? "var(--ttd-rank-1-bg)" : "var(--ttd-parchment-card)",
              color: "var(--ttd-ink-dark)",
              cursor: "pointer",
              textAlign: "left",
            }}
          >
            <img
              src={PODIUM_MEDALS[idx] ?? PODIUM_MEDALS[2]}
              alt={`#${rank}`}
              width={28}
              height={28}
              decoding="sync"
              style={{ flexShrink: 0, objectFit: "contain" }}
            />
            <span
              style={{
                width: 52,
                height: 63,
                flexShrink: 0,
                borderRadius: 2,
                overflow: "hidden",
                border: `2px solid ${realmRingVar(row.realm_index)}`,
                backgroundColor: "var(--ttd-lacquer-deep)",
              }}
            >
              <img
                src={portrait}
                alt={row.name}
                width={52}
                height={63}
                decoding="sync"
                style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
              />
            </span>
            <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
              <span
                style={{
                  fontWeight: 700,
                  fontSize: "var(--ttd-text-small)",
                  color: "var(--ttd-ink-link)",
                  textDecoration: "underline",
                  overflow: "hidden",
                  textOverflow: "ellipsis",
                  whiteSpace: "nowrap",
                }}
              >
                {row.name}
              </span>
              <span
                style={{
                  fontSize: "var(--ttd-text-xs)",
                  color: "var(--ttd-ink-muted)",
                  overflow: "hidden",
                  textOverflow: "ellipsis",
                  whiteSpace: "nowrap",
                }}
              >
                {formatRealm(row.realm_index, lang)} · L{row.level}
                {row.sect_name ? ` · ${row.sect_name}` : ""}
              </span>
              <span
                style={{
                  display: "inline-flex",
                  alignItems: "center",
                  gap: 4,
                  fontSize: "var(--ttd-text-compact)",
                  fontWeight: 700,
                  color: "var(--ttd-ink-gilt)",
                  fontVariantNumeric: "tabular-nums",
                }}
              >
                <img src="/assets/icons/ui/medallion_realm_power.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                {formatNum(row.rating, 0)}
              </span>
            </div>
          </button>
        );
      })}
    </div>
  );
}

/** 8-column tabular header bar with brass filigree rule (`rankings_window.gd:1165-1220`). */
export function RankingsTableHeader({ lang }: { readonly lang: UiLang }) {
  return (
    <div style={{ flexShrink: 0, backgroundColor: "var(--ttd-parchment-card)" }} data-testid="rankings-table-header">
      <div
        style={{
          display: "grid",
          gridTemplateColumns: RANKINGS_GRID_COLUMNS,
          alignItems: "center",
          gap: 8,
          padding: "5px 8px 3px",
          fontSize: "var(--ttd-text-xs)",
          fontWeight: 700,
          color: "var(--ttd-ink-gilt)",
          textTransform: "uppercase",
          letterSpacing: "0.04em",
        }}
      >
        <span style={{ textAlign: "center" }}>#</span>
        <span />
        <span>{uiText(lang, "Name", "Danh tính", "姓名")}</span>
        <span>{uiText(lang, "Sect", "Tông môn", "宗门")}</span>
        <span>{uiText(lang, "Stage", "Cảnh giới", "境界")}</span>
        <span style={{ textAlign: "right" }}>{uiText(lang, "Power", "Chiến lực", "战力")}</span>
        <span style={{ textAlign: "right" }}>{uiText(lang, "Change", "Biến động", "变化")}</span>
        <span style={{ textAlign: "right" }}>{uiText(lang, "Fights", "Trận", "战次")}</span>
      </div>
      <hr style={FILIGREE_RULE_STYLE} />
    </div>
  );
}

export interface SectHegemonyRow {
  readonly id: string;
  readonly name: string;
  readonly count: number;
  readonly totalRating: number;
}

/** Tabular Sect Hegemony board (`rankings_window.gd:1577-1776`), honest `"—"` for unexposed columns. */
export function SectHegemonyTable({
  sects,
  lang,
}: {
  readonly sects: readonly SectHegemonyRow[];
  readonly lang: UiLang;
}) {
  return (
    <section style={{ ...PANEL_SECTION_STYLE, flex: 1, minHeight: 0, overflowY: "auto" }} data-testid="rankings-sect-hegemony-table">
      <table style={TABLE_STYLE}>
        <thead>
          <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
            <th style={TABLE_CELL_STYLE}>#</th>
            <th style={TABLE_CELL_STYLE}>Δ</th>
            <th style={TABLE_CELL_STYLE}>{uiText(lang, "Sect", "Tông môn", "宗门")}</th>
            <th style={TABLE_CELL_STYLE}>{uiText(lang, "Ranked", "Đệ tử bảng", "上榜人数")}</th>
            <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Power", "Tổng chiến lực", "总战力")}</th>
            <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Treasury", "Ngân khố", "库银")}</th>
            <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Champs", "Quán quân", "魁首")}</th>
          </tr>
        </thead>
        <tbody>
          {sects.map((s, idx) => {
            const rank = idx + 1;
            const medal = rank <= 3 ? PODIUM_MEDALS[idx] : null;
            return (
              <tr key={s.id}>
                <td style={TABLE_CELL_STYLE}>
                  {medal !== null ? <img src={medal} alt={`#${rank}`} width={18} height={18} /> : `#${rank}`}
                </td>
                <td style={{ ...TABLE_CELL_STYLE, color: "var(--ttd-ink-muted)" }}>—</td>
                <td style={TABLE_CELL_STYLE}>
                  <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("sect", s.id)}>
                    {s.name}
                  </button>
                </td>
                <td style={TABLE_CELL_STYLE}>
                  <span style={PILL_BADGE_STYLE}>{s.count}</span>
                </td>
                <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
                  {formatNum(s.totalRating, 0)}
                </td>
                <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-muted)" }}>—</td>
                <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-muted)" }}>—</td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </section>
  );
}

/** v1 Power Rankings OFF centered screen (`rankings_window.gd:403-482`). */
export function RankingsOffState({ lang }: { readonly lang: UiLang }) {
  return (
    <div
      data-testid="rankings-off-state"
      style={{
        flex: 1,
        display: "flex",
        flexDirection: "column",
        alignItems: "center",
        justifyContent: "center",
        gap: 12,
        padding: "24px 16px",
        textAlign: "center",
      }}
    >
      <img src="/assets/icons/ui/win_rankings.png" alt="" aria-hidden="true" width={72} height={72} />
      <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-ink-dark)" }}>
        {uiText(lang, "Power Rankings is off in this run.", "Bảng Xếp Hạng đang tắt trong lượt chơi này.", "本局已关闭战力排行榜。")}
      </h3>
      <hr style={{ ...FILIGREE_RULE_STYLE, maxWidth: 420 }} />
      <section style={{ ...PANEL_SECTION_STYLE, maxWidth: 480, width: "100%", textAlign: "left" }}>
        <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", letterSpacing: "0.06em" }}>
          {uiText(lang, "RATED PANELS", "CÁC BẢNG XẾP HẠNG", "榜单范围")}
        </strong>
        <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
          {uiText(
            lang,
            "Enable Power Rankings in Settings to calculate seasonal combat ratings across all five cultivation realms and sect hegemony boards.",
            "Bật Bảng Xếp Hạng trong Cài đặt để tính điểm chiến lực theo mùa cho ngũ đại cảnh giới và bảng cường quyền tông môn.",
            "在设置中开启战力排行榜后，将按季统计五大境界修士战力与宗门霸权榜。",
          )}
        </p>
      </section>
    </div>
  );
}
