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

/**
 * Resolves a verified painted tribulation portrait.
 * Respects backend boss secrecy: returns the neutral storm emblem when `bossId` is hidden.
 */
export function resolveTribulationBossPortrait(
  bossId: string | null | undefined,
  bossName: string,
  phase2 = false,
): string {
  const clean = (bossId ?? "").toLowerCase().trim();
  if (clean.length === 0) {
    return TRIBULATION_BADGE_ICON;
  }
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
  readonly zh: string;
  readonly iconUrl: string;
  readonly targetKind: "inventory" | "talismans" | "abode" | "dao_do";
}

let tribTalismanUsePromise: Promise<ReadonlyMap<string, string>> | null = null;

/** Loads `template_id -> use` from `/assets/data/crafting_talismans.json` with failure retry. */
export function loadTribulationTalismanUseMap(): Promise<ReadonlyMap<string, string>> {
  if (tribTalismanUsePromise !== null) return tribTalismanUsePromise;
  tribTalismanUsePromise = fetch("/assets/data/crafting_talismans.json")
    .then(async (res) => {
      if (!res.ok) {
        tribTalismanUsePromise = null;
        return new Map<string, string>();
      }
      const json = (await res.json()) as { talismans?: unknown };
      const map = new Map<string, string>();
      if (Array.isArray(json.talismans)) {
        for (const row of json.talismans) {
          if (typeof row !== "object" || row === null) continue;
          const rec = row as { id?: unknown; name?: unknown; name_en?: unknown; use?: unknown; use_kind?: unknown };
          if (typeof rec.id !== "string") continue;
          const useVal = typeof rec.use === "string" ? rec.use : typeof rec.use_kind === "string" ? rec.use_kind : "";
          if (useVal.length === 0) continue;
          map.set(rec.id.toLowerCase(), useVal);
          if (typeof rec.name === "string" && rec.name.trim().length > 0) map.set(rec.name.trim().toLowerCase(), useVal);
          if (typeof rec.name_en === "string" && rec.name_en.trim().length > 0) map.set(rec.name_en.trim().toLowerCase(), useVal);
        }
      }
      return map;
    })
    .catch(() => {
      tribTalismanUsePromise = null;
      return new Map<string, string>();
    });
  return tribTalismanUsePromise;
}

/** Standard pre-tribulation preparation pills, wards, and talisman checklist. */
export const TRIBULATION_PREP_CHECKLIST: readonly TribulationPrepItem[] = [
  {
    id: "pill",
    en: "Breakthrough Pill",
    vi: "Đan Dược Độ Kiếp",
    zh: "破境丹药",
    iconUrl: resolveItemIcon("pill_hoa_anh_dan", "pill"),
    targetKind: "inventory",
  },
  {
    id: "ward_talisman",
    en: "Thunder-Ward Talisman",
    vi: "Phù Hộ Thân Độ Kiếp",
    zh: "渡劫护身符",
    iconUrl: resolveItemIcon("talisman_kim_cuong", "talisman"),
    targetKind: "talismans",
  },
  {
    id: "mind_talisman",
    en: "Heart-Demon Calming Seal",
    vi: "An Thần Thanh Tâm Phù",
    zh: "安神清心符",
    iconUrl: resolveItemIcon("talisman_an_than", "talisman"),
    targetKind: "talismans",
  },
  {
    id: "formation",
    en: "Cave Abode Spirit Array",
    vi: "Tụ Linh Hộ Phủ Trận",
    zh: "洞府聚灵阵",
    iconUrl: "/assets/icons/buildings/gathering_array.png",
    targetKind: "abode",
  },
];

let rememberedStock: { readonly key: string; readonly names: ReadonlyMap<string, string> } | null = null;

/** Keeps the carry-over names read before an attempt: death empties the bag, and a wave replay unmounts the hall. */
export function rememberTribulationStockNames(worldResetEpoch: number, personId: string, names: ReadonlyMap<string, string>): void {
  rememberedStock = { key: `${worldResetEpoch}:${personId}`, names };
}

/** Names kept for this person in this world, or null when their last attempt was not made since the world loaded. */
export function recallTribulationStockNames(worldResetEpoch: number, personId: string): ReadonlyMap<string, string> | null {
  return rememberedStock?.key === `${worldResetEpoch}:${personId}` ? rememberedStock.names : null;
}
