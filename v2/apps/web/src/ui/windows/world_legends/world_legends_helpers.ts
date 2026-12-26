/**
 * Verified banner, medal, portrait, and tab definitions for Chronicle of Ages & Legends (`world_legends/`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, zero hardcoded fictional relics or synthetic curves.
 */

import type { EraTimelineEntryDto } from "@ttd/bridge-types";
import { resolveBannerArt } from "../../components/index.js";

export type LegendsTabId = "eras" | "wars" | "relics" | "immortals" | "ledger";

export const LEGENDS_HEADER_BANNER = "/assets/art/ui_banners/observer_chronicle_header.png";
export const LEGENDS_WAR_BANNER = "/assets/art/ui_banners/observer_war_header.png";
export const LEGENDS_RELIC_BANNER = "/assets/art/ui_banners/arc_relic_scramble.png";
export const LEGENDS_ICON_URL = "/assets/icons/ui/badge_world_legends.png";
export const LEGENDS_CLASH_ICON = "/assets/icons/ui/medallion_battle_clash.png";
export const LEGENDS_RELIC_ICON = "/assets/icons/ui/medallion_relic_spark.png";
export const LEGENDS_DEATH_ICON = "/assets/icons/ui/medallion_legend_death.png";
export const LEGENDS_MEMORIAL_ICON = "/assets/icons/ui/badge_memorial_tablet.png";

export const LEGENDS_TABS: ReadonlyArray<{
  readonly id: LegendsTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly testId: string;
}> = [
  { id: "eras", en: "Eras", vi: "Kỷ nguyên", zh: "纪元", testId: "legends-tab-eras" },
  { id: "wars", en: "Great Wars", vi: "Đại chiến", zh: "大战", testId: "legends-tab-wars" },
  { id: "relics", en: "Relics", vi: "Thần bảo", zh: "神宝", testId: "legends-tab-relics" },
  { id: "immortals", en: "Immortals", vi: "Tiên bảng", zh: "仙榜", testId: "legends-tab-immortals" },
  { id: "ledger", en: "Ledger", vi: "Sử liệu", zh: "史料", testId: "legends-tab-ledger" },
];

/** Returns a verified rank medal icon for hegemony ranks 1..3. */
export function resolveRankMedalUrl(rank: number): string | null {
  if (rank === 1) return "/assets/icons/ui/medal_rank_1_gold.png";
  if (rank === 2) return "/assets/icons/ui/medal_rank_2_silver.png";
  if (rank === 3) return "/assets/icons/ui/medal_rank_3_bronze.png";
  return null;
}

/** Resolves a verified painted era banner via `resolveBannerArt`. */
export function resolveEraBannerUrl(era: Pick<EraTimelineEntryDto, "era_id" | "name">, idx: number): string {
  const hay = `${era.era_id} ${era.name}`.toLowerCase();
  if (hay.includes("war") || hay.includes("blood") || hay.includes("strife")) {
    return resolveBannerArt("observer_war_header");
  }
  if (hay.includes("relic") || hay.includes("treasure")) {
    return resolveBannerArt("arc_relic_scramble");
  }
  if (hay.includes("schism") || hay.includes("fall")) {
    return resolveBannerArt("arc_sect_schism");
  }
  const pool = ["observer_chronicle_header", "arc_fallen_sect_revival", "arc_prodigy_rivalry", "thien_dao_header"] as const;
  return resolveBannerArt(pool[idx % pool.length]);
}
