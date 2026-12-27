/**
 * Collapsible left Rosewood ledger displaying live paginated `ProvinceListView` rows.
 *
 * Preserves all `wave1_spine.spec.ts` `data-testid`s (`province-table`,
 * `province-page-info`, `btn-prev-provinces`, `btn-next-provinces`) while letting
 * players inspect tooltips, jump to provinces on the map, or pin them to the Outliner.
 */

import type { CSSProperties } from "react";
import type { ProvinceListView, ProvinceRow } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform, trUiText, type L10nStore } from "../../l10n/index.js";
import { InlineSymbol } from "../components/index.js";
import { numericProvId } from "../shell/shared_session.js";

export const PROVINCE_PAGE_SIZE = 8;

export interface ProvinceLedgerPanelProps {
  readonly open: boolean;
  readonly provinces: ProvinceListView | null;
  readonly provinceOffset: number;
  readonly busy: boolean;
  readonly selectedProvinceId: number;
  readonly pinnedIds: readonly string[];
  readonly l10n?: L10nStore;
  readonly onPage: (delta: number) => void;
  readonly onSelectProvince: (row: ProvinceRow, x: number, y: number) => void;
  readonly onTogglePin: (pinId: string) => void;
  readonly onClose: () => void;
}

const PANEL_STYLE: CSSProperties = {
  position: "absolute",
  top: 90,
  left: 10,
  width: 318,
  maxWidth: "calc(100vw - 20px)",
  padding: "8px 10px",
  fontSize: "var(--ttd-text-compact)",
  zIndex: 19,
};

const CELL_STYLE: CSSProperties = {
  padding: "3px 4px",
  borderBottom: "1px solid var(--ttd-tile-edge)",
  fontVariantNumeric: "tabular-nums",
  textAlign: "left",
  whiteSpace: "nowrap",
};

function formatCompact(n: number): string {
  if (!Number.isFinite(n)) {
    return "0";
  }
  return n >= 100 ? n.toFixed(0) : n.toFixed(1);
}

/** Compact collapsible province table wired straight to live `WorldDb::provinces`. */
export function ProvinceLedgerPanel({
  open,
  provinces,
  provinceOffset,
  busy,
  selectedProvinceId,
  pinnedIds,
  l10n,
  onPage,
  onSelectProvince,
  onTogglePin,
  onClose,
}: ProvinceLedgerPanelProps) {
  if (!open) {
    return null;
  }
  const rawLoc = l10n?.activeLocale() ?? "en";
  const uiLoc = rawLoc === "vi" || rawLoc === "zh_CN" || rawLoc === PSEUDO_LOCALE ? rawLoc : "en";
  const tx = (en: string, vi: string, zh: string): string =>
    uiLoc === PSEUDO_LOCALE ? pseudoTransform(en) : trUiText(uiLoc, en, vi, zh, l10n);
  const pageEnd =
    provinces !== null ? Math.min(provinces.offset + provinces.rows.length, provinces.total) : 0;

  return (
    <section
      className="ttd-panel"
      style={PANEL_STYLE}
      aria-label={tx("Live World Provinces", "Danh sách châu quận", "世界州郡列表")}
      data-testid="province-ledger-panel"
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 6,
        }}
      >
        <h2
          style={{
            margin: 0,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-body)",
            color: "var(--ttd-brass)",
            whiteSpace: "nowrap",
          }}
        >
          {tx("Provinces", "Châu quận", "州郡")}
        </h2>
        <span
          style={{
            fontSize: "var(--ttd-text-xs)",
            color: "var(--ttd-bone-muted)",
            fontVariantNumeric: "tabular-nums",
            marginLeft: "auto",
          }}
          data-testid="province-page-info"
        >
          {provinces !== null && provinces.total > 0
            ? `${provinces.offset + 1}–${pageEnd} / ${provinces.total}`
            : tx("0 provinces", "0 châu quận", "0 州郡")}
        </span>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ padding: "1px 6px" }}
          aria-label={tx("Close", "Đóng", "关闭")}
          onClick={onClose}
          data-testid="btn-toggle-ledger"
        >
          ×
        </button>
      </div>

      <table
        style={{ width: "100%", borderCollapse: "collapse", marginTop: 6 }}
        data-testid="province-table"
      >
        <thead>
          <tr style={{ color: "var(--ttd-brass)", borderBottom: "1px solid var(--ttd-brass)" }}>
            <th style={CELL_STYLE}>ID</th>
            <th style={CELL_STYLE}>{tx("Name", "Tên", "名称")}</th>
            <th style={{ ...CELL_STYLE, textAlign: "right" }}>{tx("Pop", "Dân", "人口")}</th>
            <th style={{ ...CELL_STYLE, textAlign: "right" }}>{tx("Qi", "Linh", "灵气")}</th>
            <th style={{ ...CELL_STYLE, textAlign: "center", width: 24 }}>
              <InlineSymbol id="star_on" size={14} />
            </th>
          </tr>
        </thead>
        <tbody>
          {provinces !== null && provinces.rows.length > 0 ? (
            provinces.rows.map((row) => {
              const numId = numericProvId(row.id);
              const isSelected = numId > 0 && numId === selectedProvinceId;
              const isPinned = pinnedIds.includes(row.id);
              return (
                <tr
                  key={row.id}
                  tabIndex={0}
                  style={{
                    cursor: "pointer",
                    backgroundColor: isSelected ? "var(--ttd-parchment-dim)" : "transparent",
                  }}
                  onClick={(ev) => onSelectProvince(row, ev.clientX, ev.clientY)}
                  onKeyDown={(ev) => {
                    if (ev.key === "Enter" || ev.key === " ") {
                      ev.preventDefault();
                      ev.stopPropagation();
                      const rect = ev.currentTarget.getBoundingClientRect();
                      onSelectProvince(row, rect.right, rect.top);
                    }
                  }}
                >
                  <td style={{ ...CELL_STYLE, color: "var(--ttd-amber-wood)" }}>{row.id}</td>
                  <td
                    style={{
                      ...CELL_STYLE,
                      maxWidth: 132,
                      overflow: "hidden",
                      textOverflow: "ellipsis",
                    }}
                    title={row.owner_sect_name ?? row.name}
                  >
                    {row.name}
                  </td>
                  <td style={{ ...CELL_STYLE, textAlign: "right" }}>
                    {formatCompact(row.population)}
                  </td>
                  <td style={{ ...CELL_STYLE, textAlign: "right" }}>
                    {formatCompact(row.qi)}
                  </td>
                  <td style={{ ...CELL_STYLE, textAlign: "center" }}>
                    <button
                      type="button"
                      className="ttd-tooltip-link"
                      style={{ borderBottom: "none", fontSize: "var(--ttd-text-compact)" }}
                      aria-label={isPinned ? `${tx("Unpin", "Bỏ ghim", "取消固定")} ${row.name}` : `${tx("Pin", "Ghim", "固定")} ${row.name}`}
                      data-testid={`btn-pin-${row.id}`}
                      onClick={(ev) => {
                        ev.stopPropagation();
                        onTogglePin(row.id);
                      }}
                    >
                      <InlineSymbol id={isPinned ? "star_on" : "star_off"} size={14} />
                    </button>
                  </td>
                </tr>
              );
            })
          ) : (
            <tr>
              <td
                colSpan={5}
                style={{
                  ...CELL_STYLE,
                  textAlign: "center",
                  color: "var(--ttd-bone-muted)",
                  padding: "10px 4px",
                }}
              >
                {tx("Import Y200 World to load 705 provinces.", "Nhập thế giới Y200 để tải 705 châu quận.", "导入 Y200 世界以加载 705 个州郡。")}
              </td>
            </tr>
          )}
        </tbody>
      </table>

      <div style={{ display: "flex", gap: 6, marginTop: 6 }}>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ flex: 1 }}
          disabled={busy || provinces === null || provinceOffset <= 0}
          onClick={() => onPage(-PROVINCE_PAGE_SIZE)}
          data-testid="btn-prev-provinces"
        >
          {tx("Prev", "Trước", "上一页")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ flex: 1 }}
          disabled={
            busy ||
            provinces === null ||
            provinceOffset + PROVINCE_PAGE_SIZE >= provinces.total
          }
          onClick={() => onPage(PROVINCE_PAGE_SIZE)}
          data-testid="btn-next-provinces"
        >
          {tx("Next", "Sau", "下一页")}
        </button>
      </div>
    </section>
  );
}
