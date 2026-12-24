/**
 * Compact Rosewood top HUD bar bound to live `WorldSummaryView` & `MapSnapshotView`.
 *
 * Preserves all `wave1_spine.spec.ts` `data-testid`s while keeping total height
 * cleanly below `HUD_TOP_BAR_EXCLUSION_Y = 78 px` at `1280x720`.
 */

import type { CSSProperties, ReactNode } from "react";
import type { ClientTransport, WorldSummaryView } from "@ttd/bridge-types";
import type { L10nStore } from "../../l10n/index.js";

export interface TopHudBarProps {
  readonly transport: ClientTransport;
  readonly summary: WorldSummaryView | null;
  readonly activeLens: string;
  readonly locale: string;
  readonly statusMessage: string;
  readonly busy: boolean;
  readonly canImport: boolean;
  readonly lensMenuOpen: boolean;
  readonly l10n?: L10nStore;
  readonly musicWidget?: ReactNode;
  readonly onToggleLensMenu: () => void;
  readonly onCycleLens: () => void;
  readonly onImportY200: () => void;
  readonly onOpenSettings: () => void;
}

const BAR_STYLE: CSSProperties = {
  position: "absolute",
  top: 8,
  left: 10,
  right: 10,
  height: 48,
  display: "flex",
  flexWrap: "nowrap",
  alignItems: "center",
  gap: 6,
  padding: "4px 10px",
  zIndex: 30,
  overflow: "hidden",
};

const CHIP_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  flex: "0 1 auto",
  minWidth: 0,
  padding: "0 8px",
  borderLeft: "1px solid var(--ttd-gilt)",
  fontVariantNumeric: "tabular-nums",
  overflow: "hidden",
};

const LABEL_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-bone-muted)",
  textTransform: "uppercase",
  letterSpacing: "0.04em",
  whiteSpace: "nowrap",
  lineHeight: 1.1,
};

const VALUE_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 600,
  color: "var(--ttd-amber-wood)",
  whiteSpace: "nowrap",
  lineHeight: 1.2,
};

function formatCount(value: number): string {
  return value.toLocaleString("en-US");
}

function seasonLabel(season: number): string {
  const names = ["Spr", "Sum", "Aut", "Win"];
  return `${names[((season % 4) + 4) % 4] ?? "Spr"}`;
}

/** Single-row Rosewood top telemetry & action bar. */
export function TopHudBar({
  transport,
  summary,
  activeLens,
  locale,
  statusMessage,
  busy,
  canImport,
  lensMenuOpen,
  l10n: _l10n,
  musicWidget,
  onToggleLensMenu,
  onCycleLens,
  onImportY200,
  onOpenSettings,
}: TopHudBarProps) {
  return (
    <header
      className="ttd-panel"
      style={BAR_STYLE}
      aria-label="Campaign World Telemetry"
      data-testid="top-hud-bar"
    >
      <div style={{ flex: "none", display: "flex", alignItems: "center", gap: 6, paddingRight: 4, minWidth: 138 }}>
        <img
          src="/assets/icons/hud/res_sect.png"
          alt=""
          width={22}
          height={22}
          style={{
            borderRadius: 3,
            border: "1px solid var(--ttd-gilt)",
            backgroundColor: "var(--ttd-recess)",
            objectFit: "cover",
            flexShrink: 0,
          }}
        />
        <div style={{ minWidth: 0 }}>
          <div
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: 15,
              fontWeight: 700,
              color: "var(--ttd-brass)",
              letterSpacing: "0.02em",
              lineHeight: 1.05,
              whiteSpace: "nowrap",
            }}
          >
            Ten Thousand Daos
          </div>
          <div
            style={{
              fontSize: "var(--ttd-text-xs)",
              color: "var(--ttd-bone-muted)",
              whiteSpace: "nowrap",
              overflow: "hidden",
              textOverflow: "ellipsis",
              maxWidth: 126,
            }}
            data-testid="hud-status"
            title={statusMessage}
          >
            {statusMessage}
          </div>
        </div>
      </div>

      <div style={CHIP_STYLE}>
        <span style={LABEL_STYLE}>Transport</span>
        <span style={VALUE_STYLE} data-testid="stat-transport">
          {transport}
        </span>
      </div>

      <div style={CHIP_STYLE}>
        <span style={LABEL_STYLE}>Year / Season</span>
        <span style={VALUE_STYLE} data-testid="stat-year-season">
          {summary !== null ? `Y${summary.year} · ${seasonLabel(summary.season)}` : "—"}
        </span>
      </div>

      <div style={CHIP_STYLE}>
        <span style={LABEL_STYLE}>Living</span>
        <span style={VALUE_STYLE} data-testid="stat-living">
          {summary !== null ? formatCount(summary.living_count) : "—"}
        </span>
      </div>

      <div style={CHIP_STYLE}>
        <span style={LABEL_STYLE}>Provinces</span>
        <span style={VALUE_STYLE} data-testid="stat-provinces">
          {summary !== null ? formatCount(summary.province_count) : "—"}
        </span>
      </div>

      <div style={CHIP_STYLE}>
        <span style={LABEL_STYLE}>Sects</span>
        <span style={VALUE_STYLE} data-testid="stat-sects">
          {summary !== null ? formatCount(summary.sect_count) : "—"}
        </span>
      </div>

      <div style={CHIP_STYLE}>
        <span style={LABEL_STYLE}>Ledger Gap</span>
        <span style={VALUE_STYLE} data-testid="stat-ledger-gap">
          {summary !== null ? summary.money_ledger_gap.toExponential(1) : "—"}
        </span>
      </div>

      <div style={{ ...CHIP_STYLE, maxWidth: 126 }}>
        <span style={LABEL_STYLE}>Sim Hash</span>
        <span
          style={{
            ...VALUE_STYLE,
            fontSize: "var(--ttd-text-xs)",
            overflow: "hidden",
            textOverflow: "ellipsis",
            maxWidth: 110,
          }}
          data-testid="stat-sim-hash"
          title={summary?.sim_hash ?? ""}
        >
          {summary !== null ? summary.sim_hash : "—"}
        </span>
      </div>

      <div style={CHIP_STYLE}>
        <span style={LABEL_STYLE}>Lens</span>
        <span style={VALUE_STYLE} data-testid="stat-map-lens">
          {activeLens}
        </span>
      </div>

      <div style={{ marginLeft: "auto", flex: "none", display: "flex", alignItems: "center", gap: 5 }}>
        {musicWidget}

        <button
          type="button"
          className={`ttd-btn ttd-btn-compact ${lensMenuOpen ? "ttd-btn-active" : ""}`}
          disabled={busy || summary === null}
          onClick={onToggleLensMenu}
          data-testid="btn-lens-menu"
        >
          Lenses ▾
        </button>

        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busy || summary === null}
          onClick={onCycleLens}
          data-testid="btn-cycle-lens"
        >
          Cycle Lens
        </button>

        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={onOpenSettings}
          data-testid="btn-open-settings"
          title={`Settings (${locale})`}
        >
          Settings
        </button>

        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={busy || !canImport}
          onClick={onImportY200}
          data-testid="btn-import-y200"
        >
          {busy ? "..." : "Import Y200 World"}
        </button>
      </div>
    </header>
  );
}
