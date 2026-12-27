/**
 * Pure zero-DOM Great Project rename authority helper extracted from
 * `ProvinceWorksTab.tsx` (`RC16-8C-P2-02`, keeps `ProvinceWorksTab.tsx` <= 600 LOC).
 */

import type { GreatProjectSummaryDto } from "@ttd/bridge-types";
import { normalizeSectRankId } from "../sect/sect_helpers.js";

/**
 * Evaluates whether the player may rename a Great Project matching `actions/story_life.rs:130-145` (`RC16-8C-P2-02`):
 * founder/home at project site, personal owner, or `tong_chu` / `truong_lao` of `founder_sect_id`.
 */
export function canRenameGreatProject(
  gp: Pick<GreatProjectSummaryDto, "place_id" | "owner_player_id" | "founder_sect_id">,
  ctx: {
    readonly playerId: string | null;
    readonly playerHomeId: string | null;
    readonly playerSectId: string | null;
    readonly playerRank: string | null;
    readonly playerRankId?: string | null;
  },
): boolean {
  const gpPlace = (gp.place_id ?? "").trim();
  if (gpPlace.length > 0 && ctx.playerHomeId !== null && ctx.playerHomeId === gpPlace) {
    return true;
  }
  if (ctx.playerId !== null && ctx.playerId.trim().length > 0 && (gp.owner_player_id ?? null) === ctx.playerId) {
    return true;
  }
  const rankSlug = normalizeSectRankId(ctx.playerRankId) || normalizeSectRankId(ctx.playerRank);
  return (
    ctx.playerSectId !== null &&
    ctx.playerSectId.trim().length > 0 &&
    (gp.founder_sect_id ?? null) === ctx.playerSectId &&
    (rankSlug === "tong_chu" || rankSlug === "truong_lao")
  );
}
