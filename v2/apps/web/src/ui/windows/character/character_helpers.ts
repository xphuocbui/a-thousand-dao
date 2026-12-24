/**
 * Shared warm-parchment helpers, verified v1 painted icon maps, and quality formatters
 * for the Wave 6 Character Window (`02_character.png` parity).
 *
 * Strictly zero raw `#hex` literals — references CSS custom properties from `rosewood.css`.
 */

import type { CSSProperties } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import type { UiLang } from "../../components/panel_styles.js";

export type CharacterTabId = "interact" | "overview" | "biography" | "combat" | "equipment" | "fate";

export interface CharacterTabSpec {
  readonly id: CharacterTabId;
  readonly en: string;
  readonly vi: string;
  readonly icon: string;
}

/** Canonical v1 Character tab strip with verified painted icons (restores `Interact`). */
export const CHARACTER_TABS: readonly CharacterTabSpec[] = [
  { id: "interact", en: "Interact", vi: "Tương tác", icon: "/assets/icons/ui/bubble_people.png" },
  { id: "overview", en: "Overview", vi: "Tổng quan", icon: "/assets/icons/ui/win_character.png" },
  { id: "biography", en: "Biography", vi: "Tiểu sử", icon: "/assets/icons/ui/badge_biography_scroll.png" },
  { id: "combat", en: "Combat", vi: "Chiến đấu", icon: "/assets/icons/ui/badge_combat_jian.png" },
  { id: "equipment", en: "Equipment", vi: "Trang bị", icon: "/assets/icons/ui/win_inventory.png" },
  { id: "fate", en: "Fate & life", vi: "Mệnh & thọ", icon: "/assets/icons/ui/badge_star_dao.png" },
];

export interface TalentSpec {
  readonly key: string;
  readonly viLabel: string;
  readonly enLabel: string;
  readonly icon: string;
}

/** The 6 Thiên Phú tiles in v1's exact 2×3 column order. */
export const TALENT_SPECS: readonly TalentSpec[] = [
  { key: "ngo_tinh", viLabel: "Ngộ tính", enLabel: "Ngộ tính", icon: "/assets/icons/ui/tp_ngo_tinh.png" },
  { key: "can_cot", viLabel: "Căn cốt", enLabel: "Căn cốt", icon: "/assets/icons/ui/tp_can_cot.png" },
  { key: "than_hon", viLabel: "Thần hồn", enLabel: "Thần hồn", icon: "/assets/icons/ui/tp_than_hon.png" },
  { key: "khi_van", viLabel: "Khí vận", enLabel: "Khí vận", icon: "/assets/icons/ui/tp_khi_van.png" },
  { key: "dao_tam", viLabel: "Đạo tâm", enLabel: "Đạo tâm", icon: "/assets/icons/ui/tp_dao_tam.png" },
  { key: "mi_luc", viLabel: "Mị lực", enLabel: "Mị lực", icon: "/assets/icons/ui/tp_mi_luc.png" },
];

export interface ElementRootSpec {
  readonly key: string;
  readonly label: string;
  readonly enHint: string;
  readonly barColorVar: string;
  readonly icon: string;
}

/** Five classical Spirit Root (Linh Căn) bars in v1's exact vertical order. */
export const ELEMENT_ROOT_SPECS: readonly ElementRootSpec[] = [
  { key: "moc", label: "Mộc", enHint: "wood", barColorVar: "var(--ttd-el-wood)", icon: "/assets/icons/symbols/elem_moc.png" },
  { key: "hoa", label: "Hỏa", enHint: "fire", barColorVar: "var(--ttd-el-fire)", icon: "/assets/icons/symbols/elem_hoa.png" },
  { key: "tho", label: "Thổ", enHint: "earth", barColorVar: "var(--ttd-el-earth)", icon: "/assets/icons/symbols/elem_tho.png" },
  { key: "kim", label: "Kim", enHint: "metal", barColorVar: "var(--ttd-el-metal)", icon: "/assets/icons/symbols/elem_kim.png" },
  { key: "thuy", label: "Thủy", enHint: "water", barColorVar: "var(--ttd-el-water)", icon: "/assets/icons/symbols/elem_thuy.png" },
];

export const VITAL_ICON_URLS: Readonly<Record<string, string>> = {
  health: "/assets/icons/ui/tp_can_cot.png",
  linh_luc: "/assets/icons/hud/res_cultivation.png",
  than_thuc: "/assets/icons/ui/tp_than_hon.png",
  vitality: "/assets/icons/hud/res_lifespan.png",
  dan_doc: "/assets/icons/ui/badge_lock_brass.png",
  tam_ma: "/assets/icons/ui/tp_dao_tam.png",
};

const REALM_ICON_URLS: readonly string[] = [
  "/assets/icons/symbols/realm_luyen_khi.png",
  "/assets/icons/symbols/realm_truc_co.png",
  "/assets/icons/symbols/realm_ket_dan.png",
  "/assets/icons/symbols/realm_nguyen_anh.png",
  "/assets/icons/symbols/realm_hoa_than.png",
];

/** Returns the verified painted realm badge PNG for realm index `0..=4`. */
export function realmIconUrl(realmIndex: number): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return REALM_ICON_URLS[idx] ?? "/assets/icons/symbols/realm_luyen_khi.png";
}

/** Returns concise Early/Mid/Late/Peak stage text matching v1 character header. */
export function formatStageLabel(stage: number, lang: UiLang): string {
  const idx = Math.max(0, Math.min(3, Math.trunc(stage)));
  if (lang === "vi") {
    return (["Sơ kỳ", "Trung kỳ", "Hậu kỳ", "Viên mãn"] as const)[idx] ?? "Sơ kỳ";
  }
  return (["Early", "Mid", "Late", "Peak"] as const)[idx] ?? "Early";
}

/** Computes a v1-style quality grade label and color token for a 0-100 talent or root score. */
export function qualityGrade(value: number): { readonly label: string; readonly colorVar: string } {
  if (value >= 85) return { label: "Cực", colorVar: "var(--ttd-rarity-4)" };
  if (value >= 60) return { label: "Thượng", colorVar: "var(--ttd-delta-pos)" };
  if (value >= 30) return { label: "Trung", colorVar: "var(--ttd-ink-muted)" };
  return { label: "Hạ", colorVar: "var(--ttd-ink-muted)" };
}

/** Looks up a live stat total from `CharacterView.stats` by key. */
export function findStatTotal(data: CharacterView, key: string): number | null {
  const row = data.stats.find((s) => s.key === key);
  return row !== undefined && Number.isFinite(row.total) ? row.total : null;
}

/** Resolves a verified painted gear/equipment icon URL from slot and item name. */
export function resolveGearIconUrl(slot: string, itemName: string | null): string {
  const hay = `${slot} ${itemName ?? ""}`.toLowerCase();
  if (hay.includes("kiem") || hay.includes("sword") || hay.includes("blade")) {
    return "/assets/icons/items/artifact_phi_kiem.png";
  }
  if (hay.includes("robe") || hay.includes("bao") || hay.includes("giap") || hay.includes("armor")) {
    return "/assets/icons/items/artifact_dao_bao.png";
  }
  if (hay.includes("ring") || hay.includes("nhan")) {
    return "/assets/icons/items/artifact_nhan.png";
  }
  if (hay.includes("jade") || hay.includes("ngoc") || hay.includes("pendant")) {
    return "/assets/icons/items/artifact_ngoc_boi.png";
  }
  if (hay.includes("bell") || hay.includes("chuong")) {
    return "/assets/icons/items/artifact_chuong.png";
  }
  if (hay.includes("diagram") || hay.includes("formation")) {
    return "/assets/icons/items/diagram_manual.png";
  }
  return "/assets/icons/items/artifact_phi_kiem.png";
}

/** Resolves a verified painted Cong Phap manual icon from element tokens. */
export function resolveCongPhapIconUrl(elements: readonly string[]): string {
  const joined = elements.join(" ").toLowerCase();
  if (joined.includes("hoa") || joined.includes("fire") || joined.includes("hỏa")) {
    return "/assets/icons/items/cong_phap_hoa.png";
  }
  if (joined.includes("moc") || joined.includes("wood") || joined.includes("mộc")) {
    return "/assets/icons/items/cong_phap_moc.png";
  }
  if (joined.includes("thuy") || joined.includes("water") || joined.includes("thủy")) {
    return "/assets/icons/items/cong_phap_thuy.png";
  }
  if (joined.includes("tho") || joined.includes("earth") || joined.includes("thổ")) {
    return "/assets/icons/items/cong_phap_tho.png";
  }
  return "/assets/icons/items/cong_phap_kim.png";
}

/** Resolves a verified painted relationship tie icon URL. */
export function resolveTieIconUrl(relation: string): string {
  const rel = relation.trim().toLowerCase();
  if (rel.includes("feud")) return "/assets/icons/ties/feud.png";
  if (rel.includes("rival") || rel.includes("enmity")) return "/assets/icons/ties/rival.png";
  if (rel.includes("master")) return "/assets/icons/ties/master.png";
  if (rel.includes("dao_lu") || rel.includes("partner")) return "/assets/icons/ties/dao_lu.png";
  return "/assets/icons/ties/friend.png";
}

/** Shared dark-wood brass-rimmed icon socket matching v1 parchment panels. */
export function iconSocketStyle(size: number): CSSProperties {
  return {
    width: size,
    height: size,
    flexShrink: 0,
    borderRadius: 3,
    border: "1px solid var(--ttd-brass-line)",
    backgroundColor: "var(--ttd-lacquer-deep)",
    display: "inline-flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
    boxShadow: "inset 0 1px 2px var(--ttd-shadow)",
  };
}

/** Compact warm parchment tile styling for 2-column Thiên Phú / Vitals grids. */
export const PARCHMENT_TILE_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "flex-start",
  gap: 5,
  padding: "4px 5px",
  borderRadius: 3,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-recess)",
  color: "var(--ttd-ink-dark)",
  minWidth: 0,
  boxShadow: "inset 0 1px 0 var(--ttd-parchment-light)",
};

/** Compact section header row with dark-ink gilt title. */
export const PARCHMENT_SUBHEAD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 6,
  paddingBottom: 3,
  borderBottom: "1px solid var(--ttd-parchment-border)",
  fontFamily: "var(--ttd-font-heading)",
  fontSize: 13,
  fontWeight: 700,
  letterSpacing: "0.04em",
  textTransform: "uppercase",
  color: "var(--ttd-ink-dark)",
};
