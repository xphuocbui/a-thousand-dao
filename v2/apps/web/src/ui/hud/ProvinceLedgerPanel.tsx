/**
 * Collapsible left Rosewood ledger displaying live paginated `ProvinceListView` rows.
 *
 * Preserves all `wave1_spine.spec.ts` `data-testid`s (`province-table`,
 * `province-page-info`, `btn-prev-provinces`, `btn-next-provinces`) while letting
 * players inspect tooltips, jump to provinces on the map, or pin them to the Outliner.
 */

import { useState, type CSSProperties } from "react";
import type { ProvinceListView, ProvinceRow } from "@ttd/bridge-types";
import type { L10nStore } from "../../l10n/index.js";

export const PROVINCE_PAGE_SIZE = 8;

export interface ProvinceLedgerPanelProps {
  readonly provinces: ProvinceListView | null;
  readonly provinceOffset: number;
  readonly busy: boolean;
  readonly selectedProvinceId: number;
  readonly pinnedIds: readonly string[];
  readonly l10n?: L10nStore;
  readonly onPage: (delta: number) => void;
  readonly onSelectProvince: (row: ProvinceRow, x: number, y: number) => void;
  readonly onTogglePin: (pinId: string) => void;
}

const PANEL_STYLE: CSSProperties = {
  position: "absolute",
  top: 64,
  left: 10,
  width: 318,
  maxWidth: "calc(100vw - 20px)",
  padding: "8px 10px",
  fontSize: "var(--ttd-text-compact)",
  zIndex: 18,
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

function numericProvId(rawId: string): number {
  const m = /^v?(\d+)$/.exec(rawId.trim());
  return m !== null ? Number.parseInt(m[1] ?? "0", 10) : 0;
}

/** Compact collapsible province table wired straight to live `WorldDb::provinces`. */
export function ProvinceLedgerPanel({
  provinces,
  provinceOffset,
  busy,
  selectedProvinceId,
  pinnedIds,
  l10n: _l10n,
  onPage,
  onSelectProvince,
  onTogglePin,
}: ProvinceLedgerPanelProps) {
  const [collapsed, setCollapsed] = useState(false);
  const pageEnd =
    provinces !== null ? Math.min(provinces.offset + provinces.rows.length, provinces.total) : 0;

  return (
    <section
      className="ttd-panel"
      style={{ ...PANEL_STYLE, width: collapsed ? 196 : 318 }}
      aria-label="Live World Provinces"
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
            fontSize: 16,
            color: "var(--ttd-brass)",
            whiteSpace: "nowrap",
          }}
        >
          Provinces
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
            ? `${provinces.offset + 1}–${pageEnd} of ${provinces.total}`
            : "0 provinces"}
        </span>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ padding: "1px 6px" }}
          aria-expanded={!collapsed}
          onClick={() => setCollapsed((prev) => !prev)}
          data-testid="btn-toggle-ledger"
        >
          {collapsed ? "▸" : "▾"}
        </button>
      </div>

      {!collapsed && (
        <>
          <table
            style={{ width: "100%", borderCollapse: "collapse", marginTop: 6 }}
            data-testid="province-table"
          >
            <thead>
              <tr style={{ color: "var(--ttd-brass)", borderBottom: "1px solid var(--ttd-brass)" }}>
                <th style={CELL_STYLE}>ID</th>
                <th style={CELL_STYLE}>Name</th>
                <th style={{ ...CELL_STYLE, textAlign: "right" }}>Pop</th>
                <th style={{ ...CELL_STYLE, textAlign: "right" }}>Qi</th>
                <th style={{ ...CELL_STYLE, textAlign: "center", width: 24 }}>★</th>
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
                      style={{
                        cursor: "pointer",
                        backgroundColor: isSelected ? "var(--ttd-parchment-dim)" : "transparent",
                      }}
                      onClick={(ev) => onSelectProvince(row, ev.clientX, ev.clientY)}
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
                          style={{ borderBottom: "none", fontSize: 12 }}
                          aria-label={isPinned ? `Unpin ${row.name}` : `Pin ${row.name}`}
                          data-testid={`btn-pin-${row.id}`}
                          onClick={(ev) => {
                            ev.stopPropagation();
                            onTogglePin(row.id);
                          }}
                        >
                          {isPinned ? "★" : "☆"}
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
                    Import Y200 World to load 705 provinces.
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
              Prev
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
              Next
            </button>
          </div>
        </>
      )}
    </section>
  );
}
