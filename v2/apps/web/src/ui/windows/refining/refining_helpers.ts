/**
 * Verified painted asset paths, 4-tab specs, and helpers for Refining & Alchemy (`refining/`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, zero placeholder frames.
 */

import type { CSSProperties } from "react";
import type { RefiningRecipeDto } from "@ttd/bridge-types";
import { resolveBuildingIcon, resolveItemIcon } from "../../components/index.js";

export type RefiningTabId = "recipes" | "alchemy" | "items" | "kiln";

export const VALID_ARTIFACT_BASES: readonly string[] = [
  "phi_kiem",
  "an",
  "chuong",
  "ho_lo",
  "thuan",
  "giap",
  "phien",
  "cham",
  "ky",
  "phu",
  "tien_tieu",
  "cam",
  "mao",
  "co",
  "kinh",
  "huong_lo",
  "dang",
  "lac_thiet",
  "loi_truong",
  "nhan",
  "ngoc_boi",
  "dao_bao",
  "cung",
  "thuong",
  "con",
  "ban_tinh",
  "but_long",
  "quat_so",
  "chuong_rong",
  "bua_ren",
  "keo_cat",
  "sao_do",
];

export const MULTI_JOB_KINDS: readonly string[] = [
  "seal_phu_bao",
];

export const REFINING_FORGE_ICON = resolveBuildingIcon("artifact_forge");
export const REFINING_ALCHEMY_ICON = resolveBuildingIcon("alchemy_hall");
export const REFINING_DIAGRAM_ICON = "/assets/icons/items/diagram_manual.png";
export const REFINING_LT_ICON = "/assets/icons/hud/res_linh_thach.png";
export const REFINING_BANNER_ID = "event_alchemy";

export const REFINING_TABS: ReadonlyArray<{
  readonly id: RefiningTabId;
  readonly en: string;
  readonly vi: string;
  readonly icon: string;
  readonly testId: string;
}> = [
  {
    id: "recipes",
    en: "Forge",
    vi: "Luyện Bảo",
    icon: "/assets/icons/items/artifact_phi_kiem.png",
    testId: "refining-tab-recipes",
  },
  {
    id: "alchemy",
    en: "Alchemy",
    vi: "Luyện Đan",
    icon: "/assets/icons/items/pill_tu_khi_dan.png",
    testId: "refining-tab-alchemy",
  },
  {
    id: "items",
    en: "Temper & Nurture",
    vi: "Ôn Dưỡng",
    icon: "/assets/icons/items/artifact_chuong.png",
    testId: "refining-tab-items",
  },
  {
    id: "kiln",
    en: "Named Forge",
    vi: "Danh Bảo",
    icon: "/assets/icons/items/diagram_manual.png",
    testId: "refining-tab-kiln",
  },
];

/** Returns true only for exact Alchemy category recipes (avoids `"dan"`/`"pill"` collisions on 24 artifacts). */
export function isAlchemyRecipe(rec: Pick<RefiningRecipeDto, "category" | "recipe_id" | "name">): boolean {
  return rec.category.trim().toLowerCase() === "alchemy";
}

/** Resolves a verified painted icon for a refining recipe row. */
export function resolveRecipeIcon(rec: Pick<RefiningRecipeDto, "recipe_id" | "category" | "tier" | "name">): string {
  return resolveItemIcon(rec.recipe_id, isAlchemyRecipe(rec) ? "pill" : "artifact", null, rec.tier);
}

export const REFINING_SCREEN_STYLE: CSSProperties = {
  position: "relative",
  height: "100%",
  overflow: "hidden",
};

export const REFINING_SCROLL_STYLE: CSSProperties = {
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

export const REFINING_SOCKET_STYLE: CSSProperties = {
  width: 38,
  height: 38,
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
