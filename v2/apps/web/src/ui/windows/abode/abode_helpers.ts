/**
 * Verified painted asset resolvers and warm-parchment styles for Cave Abode (`abode/`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, zero placeholder frames.
 */

import type { CSSProperties } from "react";
import { resolveBuildingIcon, resolveItemIcon, resolvePlaceArt } from "../../components/index.js";

export const ABODE_EMBLEM_URL = "/assets/icons/ui/bubble_abode.png";
export const ABODE_MONUMENT_URL = "/assets/illustrations/great_projects/ho_thanh_dai_tran.png";
export const ABODE_HUD_QI_URL = "/assets/icons/hud/res_cultivation.png";
export const ABODE_HUD_LT_URL = "/assets/icons/hud/res_linh_thach.png";
export const ABODE_HUD_SECT_URL = "/assets/icons/hud/res_sect.png";
export const ABODE_DIVIDER_URL = "/assets/ui/ornaments/divider_brass_filigree.png";
export const ABODE_SEAL_JADE_URL = "/assets/ui/ornaments/seal_jade.png";

/** Resolves a verified herb icon URL (`assets/icons/items/herb_*.png` or trade-good fallback). */
export function resolveAbodeHerbIcon(herbId: string | null | undefined): string {
  return resolveItemIcon(herbId ?? "ngung_khi_thao", "herb");
}

/** Resolves a verified building/formation icon URL for an abode work row. */
export function resolveAbodeWorkIcon(workId: string, category: string): string {
  if (category === "formation" || workId.includes("array") || workId.includes("tran")) {
    return resolveBuildingIcon("gathering_array");
  }
  if (workId.includes("alchemy") || workId.includes("dan")) {
    return resolveBuildingIcon("alchemy_hall");
  }
  if (workId.includes("forge") || workId.includes("refine")) {
    return resolveBuildingIcon("artifact_forge");
  }
  if (workId.includes("field") || workId.includes("herb")) {
    return resolveBuildingIcon("spirit_fields");
  }
  if (workId.includes("wall") || workId.includes("ward")) {
    return resolveBuildingIcon("warding_wall");
  }
  return resolveBuildingIcon("meditation_chamber");
}

/** Resolves a verified landscape plate for the hosting Cave Abode place. */
export function resolveAbodePlacePlate(placeId: string | null | undefined): string {
  return resolvePlaceArt(placeId, "abode", "mountain");
}

export const ABODE_SCREEN_STYLE: CSSProperties = {
  position: "relative",
  height: "100%",
  overflow: "hidden",
};

export const ABODE_SCROLL_STYLE: CSSProperties = {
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

export const ABODE_TWO_COL_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(auto-fit, minmax(360px, 1fr))",
  gap: 12,
  alignItems: "start",
};

export const ABODE_PLOT_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(auto-fill, minmax(215px, 1fr))",
  gap: 8,
};

export const ABODE_CARD_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 7,
  padding: "9px 10px",
  border: "1px solid var(--ttd-parchment-border)",
  borderRadius: 4,
  backgroundColor: "var(--ttd-parchment-light)",
  color: "var(--ttd-ink-dark)",
  fontSize: "var(--ttd-text-compact)",
  boxShadow: "inset 0 1px 0 var(--ttd-parchment-base)",
};

export const ABODE_ICON_SOCKET_STYLE: CSSProperties = {
  width: 42,
  height: 42,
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
