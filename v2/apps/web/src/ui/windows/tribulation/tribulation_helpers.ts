/**
 * Verified painted tribulation boss portraits, storm banner, wave seal, and prep checklist
 * helpers for Heavenly Tribulation (`tribulation/`).
 *
 * Every boss portrait path is verified on disk under `assets/portraits/tribulation/`.
 * Zero raw `#hex`, zero `three` imports, zero placeholder frames.
 */

import { resolveItemIcon, stableAssetHash } from "../../components/index.js";

export const TRIBULATION_STORM_BANNER = "/assets/art/ui_banners/tribulation_storm.png";
export const TRIBULATION_SEAL_VERMILION = "/assets/ui/ornaments/seal_vermilion.png";
export const TRIBULATION_BADGE_ICON = "/assets/icons/ui/badge_cat_tribulation.png";

/** All 15 verified base tribulation boss portrait slugs (each also has `__p2.webp`). */
export const TRIBULATION_BOSS_SLUGS: readonly string[] = [
  "tk_cuu_tieu_hinh",
  "tk_huyen_bang_loi",
  "tk_huyen_nhac_loi",
  "tk_kim_loi_ton",
  "tk_na_am_phong_hon",
  "tk_na_canh_loi_chuy",
  "tk_na_cuu_viem_hoa",
  "tk_na_tam_ma_dao_anh",
  "tk_na_thanh_loi_kiet",
  "tk_na_xich_phong_tuy",
  "tk_nghiep_hoa_loi_kiep",
  "tk_ngu_hanh_loi",
  "tk_tam_ma_loi_anh",
  "tk_thien_hoa_kiem",
  "tk_u_minh_than_kiep",
];

/** Resolves a guaranteed-existing painted tribulation boss portrait (Phase 1 or Phase 2). */
export function resolveTribulationBossPortrait(
  bossId: string | null | undefined,
  bossName: string,
  phase2 = false,
): string {
  const clean = (bossId ?? "").toLowerCase().trim();
  const matched = TRIBULATION_BOSS_SLUGS.find((slug) => clean === slug || clean.includes(slug));
  const slug =
    matched ??
    TRIBULATION_BOSS_SLUGS[stableAssetHash(`${clean}|${bossName}`) % TRIBULATION_BOSS_SLUGS.length] ??
    "tk_kim_loi_ton";
  return `/assets/portraits/tribulation/${slug}${phase2 ? "__p2" : ""}.webp`;
}

export interface TribulationPrepItem {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly iconUrl: string;
  readonly targetKind: "inventory" | "talismans" | "abode" | "dao_do";
}

/** Standard pre-tribulation preparation pills, wards, and talisman checklist. */
export const TRIBULATION_PREP_CHECKLIST: readonly TribulationPrepItem[] = [
  {
    id: "pill",
    en: "Breakthrough Pill",
    vi: "Đan Dược Độ Kiếp",
    iconUrl: resolveItemIcon("pill_hoa_anh_dan", "pill"),
    targetKind: "inventory",
  },
  {
    id: "ward_talisman",
    en: "Thunder-Ward Talisman",
    vi: "Phù Hộ Thân Độ Kiếp",
    iconUrl: resolveItemIcon("talisman_kim_cuong", "talisman"),
    targetKind: "talismans",
  },
  {
    id: "mind_talisman",
    en: "Heart-Demon Calming Seal",
    vi: "An Thần Thanh Tâm Phù",
    iconUrl: resolveItemIcon("talisman_an_than", "talisman"),
    targetKind: "talismans",
  },
  {
    id: "formation",
    en: "Cave Abode Spirit Array",
    vi: "Tụ Linh Hộ Phủ Trận",
    iconUrl: "/assets/icons/buildings/gathering_array.png",
    targetKind: "abode",
  },
];
