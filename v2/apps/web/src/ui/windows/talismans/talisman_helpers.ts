/**
 * Verified painted asset paths, 3-tab specs, and helpers for Talisman Hall (`talismans/`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, zero placeholder frames.
 */

import type { CSSProperties } from "react";
import { resolveBuildingIcon, resolveItemIcon } from "../../components/index.js";
import {
  GUARD_OPTIONS,
  VALID_UTILITY_CONTEXTS,
  buildTalismanGuardCommand,
  buildUnslotTalismanCommand,
  formatTalismanTierLabel,
} from "./talisman_logic.js";

export {
  GUARD_OPTIONS,
  VALID_UTILITY_CONTEXTS,
  buildTalismanGuardCommand,
  buildUnslotTalismanCommand,
  formatTalismanTierLabel,
};

export type TalismanTabId = "draw" | "arsenal" | "guards";

export const TALISMAN_HALL_ICON = resolveBuildingIcon("talisman_hall");
export const TALISMAN_SEAL_ICON = "/assets/ui/ornaments/seal_vermilion.png";
export const TALISMAN_MANUAL_ICON = "/assets/icons/items/diagram_manual.png";
export const TALISMAN_PHU_BAO_ICON = "/assets/icons/items/talisman_phu_bao.png";
export const TALISMAN_BANNER_ID = "event_spirit_vein";

export const TALISMAN_TABS: ReadonlyArray<{
  readonly id: TalismanTabId;
  readonly en: string;
  readonly vi: string;
  readonly icon: string;
  readonly testId: string;
}> = [
  {
    id: "draw",
    en: "Draw",
    vi: "Vẽ Phù",
    icon: "/assets/icons/items/talisman_hoa_cau.png",
    testId: "talismans-tab-draw",
  },
  {
    id: "arsenal",
    en: "Arsenal",
    vi: "Phù Khố",
    icon: "/assets/icons/items/talisman_pha_canh.png",
    testId: "talismans-tab-arsenal",
  },
  {
    id: "guards",
    en: "Wards & Guards",
    vi: "Hộ Thân",
    icon: "/assets/icons/items/talisman_kim_cuong.png",
    testId: "talismans-tab-guards",
  },
];

/** Resolves a verified painted icon URL for a talisman pattern or crafted talisman item. */
export function resolveTalismanIcon(
  id: string,
  isPhuBao: boolean,
  element?: string | null,
): string {
  if (isPhuBao) return TALISMAN_PHU_BAO_ICON;
  return resolveItemIcon(id, "talisman", element ?? null);
}

export const TALISMAN_SCREEN_STYLE: CSSProperties = {
  position: "relative",
  height: "100%",
  overflow: "hidden",
};

export const TALISMAN_SCROLL_STYLE: CSSProperties = {
  position: "relative",
  zIndex: 10,
  height: "100%",
  overflowY: "auto",
  overflowX: "hidden",
  padding: 14,
  display: "flex",
  flexDirection: "column",
  gap: 12,
};

export const TALISMAN_CARD_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 7,
  padding: "9px 10px",
  border: "1px solid var(--ttd-parchment-border)",
  borderRadius: 4,
  backgroundColor: "var(--ttd-parchment-light)",
  color: "var(--ttd-ink-dark)",
  fontSize: "var(--ttd-text-compact)",
};

export const TALISMAN_SOCKET_STYLE: CSSProperties = {
  width: 40,
  height: 40,
  flexShrink: 0,
  borderRadius: 4,
  border: "1.5px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  overflow: "hidden",
  boxShadow: "inset 0 1px 3px var(--ttd-shadow)",
};
