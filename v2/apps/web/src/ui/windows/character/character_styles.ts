/**
 * Shared v1-calibrated warm parchment style objects and token helpers for the Character Window
 * (`V07_CHARACTER.md`, `IC-W20-01`).
 *
 * Strictly zero raw `#hex` literals — every color resolves via CSS custom properties declared in
 * `rosewood.css` and `panel_v1_clone.css`.
 */

import type { CSSProperties } from "react";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";

/** Outer recessed parchment ground (`Illustrated.GROUND = #D9C9A3`) surrounding `#E3D4AE` inset cards. */
export const CHAR_GROUND_STYLE: CSSProperties = {
  backgroundColor: "var(--ttd-parchment-base)",
  color: "var(--ttd-ink-dark)",
  borderRadius: 2,
  padding: "4px 6px",
  display: "flex",
  flexDirection: "column",
  gap: 6,
};

/** Raised aged-paper section inset (`Illustrated.PAPER = #E3D4AE`) with warm sepia rim. */
export const CHAR_INSET_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 6,
  padding: "7px 9px",
  borderRadius: 2,
  border: "1px solid var(--ttd-sepia-line)",
  borderBottomWidth: 2,
  backgroundColor: "var(--ttd-parchment-card)",
  color: "var(--ttd-ink-dark)",
  boxShadow: "0 1px 2px rgba(26, 15, 8, 0.14)",
  minWidth: 0,
};

/** Recessed antique-ledger tile (`Illustrated.PAPER_TILE = #D9C9A3`) with 2px sepia bottom bevel. */
export const CHAR_TILE_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "flex-start",
  gap: 6,
  padding: "5px 6px",
  borderRadius: 2,
  border: "1px solid rgba(122, 92, 56, 0.78)",
  borderBottom: "2px solid rgba(122, 92, 56, 0.78)",
  backgroundColor: "var(--ttd-parchment-base)",
  color: "var(--ttd-ink-dark)",
  minWidth: 0,
  boxShadow: "0 1px 2px rgba(26, 15, 8, 0.14)",
};

/** Carved mahogany full-width name plaque under the realm portrait (`36px`, `2px` brass rim). */
export const CHAR_NAME_PLAQUE_STYLE: CSSProperties = {
  minHeight: 36,
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  padding: "4px 10px",
  borderRadius: 2,
  backgroundColor: "var(--ttd-lacquer-bg)",
  border: "2px solid var(--ttd-brass-bright)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-heading)",
  fontSize: "var(--ttd-text-large)",
  fontWeight: 600,
  letterSpacing: "0.02em",
  textAlign: "center",
  overflow: "hidden",
  textOverflow: "ellipsis",
  whiteSpace: "nowrap",
  boxShadow: "0 2px 4px rgba(26, 15, 8, 0.25)",
};

/** Section header title row paired with `CHAR_FILIGREE_STYLE` divider below. */
export const CHAR_SUBHEAD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 6,
  fontFamily: "var(--ttd-font-heading)",
  fontSize: "var(--ttd-text-small)",
  fontWeight: 700,
  letterSpacing: "0.05em",
  textTransform: "uppercase",
  color: "var(--ttd-ink-dark)",
  lineHeight: 1.15,
};

/** `10px` brass filigree horizontal divider matching v1 `FiligreeRule` on every section header. */
export const CHAR_FILIGREE_STYLE: CSSProperties = {
  ...FILIGREE_RULE_STYLE,
  height: 10,
  opacity: 0.9,
};

/** Dark recessed gauge trough (`#3A2A1C` look via `--ttd-lacquer-elevated` + brass-dim rim). */
export function charGaugeTroughStyle(height: number): CSSProperties {
  return {
    width: "100%",
    height,
    borderRadius: 2,
    border: "1px solid var(--ttd-brass-dim)",
    backgroundColor: "var(--ttd-lacquer-elevated)",
    overflow: "hidden",
    boxShadow: "inset 0 1px 2px rgba(0, 0, 0, 0.45)",
  };
}

/** Dark mahogany tab button surface style matching `.ttd-v1-tab` / `.ttd-v1-tab-active` chrome. */
export const CHAR_TAB_BASE_STYLE: CSSProperties = {
  minHeight: 32,
  padding: "4px 10px",
  fontSize: "var(--ttd-text-small)",
  gap: 5,
};

/** Circular painted brass realm crest socket (`crest_socket_realm.png`, default `54px`). */
export function charRealmCrestSocketStyle(size: number): CSSProperties {
  return {
    position: "relative",
    width: size,
    height: size,
    flexShrink: 0,
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    backgroundImage: 'url("/assets/ui/ornaments/crest_socket_realm.png")',
    backgroundRepeat: "no-repeat",
    backgroundPosition: "center",
    backgroundSize: "contain",
  };
}

/** Xuan-paper 4-col stat tile surface for the Combat tab. */
export const CHAR_COMBAT_STAT_TILE_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 6,
  minHeight: 46,
  padding: "5px 7px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  borderBottom: "2px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-row-paper-sel)",
  color: "var(--ttd-ink-dark)",
  textAlign: "left",
  cursor: "pointer",
  fontFamily: "var(--ttd-font-body)",
  minWidth: 0,
};

/** Tall vertical `Illustrated.card` container for `CÔNG PHÁP` slots. */
export function charCongPhapCardStyle(active: boolean): CSSProperties {
  return {
    display: "flex",
    flexDirection: "column",
    alignItems: "center",
    justifyContent: "space-between",
    gap: 2,
    padding: "4px 6px 3px",
    borderRadius: 2,
    border: active ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-sepia-line)",
    borderBottomWidth: active ? 2 : 2,
    backgroundColor: active ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
    color: "var(--ttd-ink-dark)",
    textAlign: "center",
    minHeight: 112,
    flex: "1 0 auto",
    minWidth: 0,
    boxShadow: "0 1px 2px rgba(26, 15, 8, 0.14)",
  };
}

/** Square `64×64` icon frame inside a `CÔNG PHÁP` slot card (`#1B120C` slotted, `#C4B38B` empty). */
export function charCongPhapIconFrameStyle(filled: boolean): CSSProperties {
  return {
    width: 64,
    height: 64,
    flexShrink: 0,
    borderRadius: 2,
    border: "1px solid var(--ttd-brass-dim)",
    backgroundColor: filled ? "var(--ttd-meter-trough)" : "var(--ttd-parchment-hover)",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
    boxShadow: filled
      ? "inset 0 1px 3px rgba(0, 0, 0, 0.55)"
      : "inset 0 1px 2px rgba(94, 67, 22, 0.25)",
  };
}

/** Hook-free responsive viewport class helper for 1080p full vs mid-height vs compact layout. */
export type CharLayoutMode = "full" | "mid" | "compact";

/** Resolves v1 Character layout density matching `PORTRAIT_H_FULL / MID / COMPACT`. */
export function resolveCharLayoutMode(viewportWidth: number, viewportHeight: number): CharLayoutMode {
  if (viewportWidth < 1500) return "compact";
  if (viewportHeight < 920) return "mid";
  return "full";
}

/** Exact portrait height for `CharLayoutMode` (`234` full, `212` mid, `118` compact). */
export function resolveCharPortraitHeight(mode: CharLayoutMode): number {
  if (mode === "compact") return 118;
  if (mode === "mid") return 212;
  return 234;
}
