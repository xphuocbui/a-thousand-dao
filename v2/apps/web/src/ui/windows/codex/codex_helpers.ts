/**
 * Verified painted chapter/entry icon resolvers for Heavenly Codex (`codex/`).
 *
 * Maps all 10+ codex books to real verified art on disk (`achievement_earned.png`,
 * `ho_thanh_dai_tran.png`, `bubble_abode.png`, `resolveItemIcon`, `resolveBeastIcon`,
 * `resolveBannerArt`). Zero raw `#hex`, zero placeholder frames.
 */

import type { CodexEntryDto } from "@ttd/bridge-types";
import {
  resolveBannerArt,
  resolveBeastIcon,
  resolveBuildingIcon,
  resolveItemIcon,
} from "../../components/index.js";

export const CODEX_ICON_URL = "/assets/icons/ui/win_codex.png";
export const CODEX_EARNED_ICON = "/assets/icons/ui/achievement_earned.png";
export const CODEX_MEMORIAL_ICON = "/assets/icons/ui/badge_memorial_tablet.png";
export const CODEX_BANNER_PROJECT_URL = "/assets/illustrations/great_projects/ho_thanh_dai_tran.png";

/** Resolves a verified painted chapter icon for any of the 10 codex books. */
export function resolveCodexBookIcon(book: string): string {
  const b = book.toLowerCase();
  if (b.includes("realm") || b.includes("cultiv")) return "/assets/icons/hud/res_cultivation.png";
  if (b.includes("pill") || b.includes("alch") || b.includes("dan")) return "/assets/icons/items/pill_tu_khi_dan.png";
  if (b.includes("herb") || b.includes("flora") || b.includes("plant")) return "/assets/icons/items/herb_ngung_khi_thao.png";
  if (b.includes("artifact") || b.includes("relic") || b.includes("item")) return "/assets/icons/items/artifact_phi_kiem.png";
  if (b.includes("talisman") || b.includes("seal")) return "/assets/icons/items/talisman_phu_bao.png";
  if (b.includes("beast") || b.includes("creature")) return resolveBeastIcon("spirit_bird");
  if (b.includes("insect")) return "/assets/icons/insects/bich_doc.png";
  if (b.includes("tech") || b.includes("manual") || b.includes("art")) return "/assets/icons/items/cong_phap_kim.png";
  if (b.includes("formation") || b.includes("abode") || b.includes("place")) return "/assets/icons/ui/bubble_abode.png";
  if (b.includes("building") || b.includes("project") || b.includes("wonder")) return resolveBuildingIcon("artifact_forge");
  if (b.includes("legend") || b.includes("history") || b.includes("era")) return "/assets/icons/ui/badge_world_legends.png";
  if (b.includes("treasure") || b.includes("dao")) return "/assets/icons/items/treasure_dao_an.png";
  return "/assets/icons/ui/win_wiki.png";
}

/** Resolves a verified painted thumbnail for an individual codex entry row. */
export function resolveCodexEntryIcon(entry: Pick<CodexEntryDto, "entry_id" | "book" | "title">): string {
  const b = entry.book.toLowerCase();
  if (b.includes("beast")) return resolveBeastIcon(entry.entry_id);
  if (b.includes("place") || b.includes("formation") || b.includes("project")) {
    return resolveCodexBookIcon(entry.book);
  }
  if (b.includes("legend") || b.includes("era")) {
    return resolveCodexBookIcon(entry.book);
  }
  return resolveItemIcon(entry.entry_id, entry.book);
}

/** Resolves a verified origin banner illustration URL for the origin unlock gallery. */
export function resolveOriginBanner(originId: string, idx: number): string {
  const o = originId.toLowerCase();
  if (o.includes("sect")) return resolveBannerArt("event_sect");
  if (o.includes("hermit") || o.includes("ruin")) return resolveBannerArt("event_hermitage");
  if (o.includes("alch") || o.includes("pill")) return resolveBannerArt("event_alchemy");
  if (o.includes("market") || o.includes("merchant")) return resolveBannerArt("event_market");
  const pool = ["arc_hermit_inheritance", "arc_prodigy_rivalry", "arc_relic_scramble", "event_spirit_vein"] as const;
  return resolveBannerArt(pool[idx % pool.length]);
}
