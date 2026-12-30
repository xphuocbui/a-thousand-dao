/**
 * Pure rules for the Fighter Dossier card (`T-015`): how each live server stat is scaled for display, and
 * where the card goes so it never leaves the viewport.
 */

import type { FighterLookDto } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { trFight } from "./fight_l10n.js";
import { prettyChannelSlug } from "./fight_verdict_data.js";

export interface DossierStats {
  readonly block: string;
  readonly evade: string;
  readonly crit: string;
  readonly divineSense: string;
  readonly atk: string;
  readonly speed: string;
  readonly soulRes: string;
  readonly resistances: readonly { readonly key: string; readonly label: string; readonly value: string }[];
}

const UNKNOWN = "—";

/** Shows up to one decimal, dropping it when whole. */
function points(n: number): string {
  return n.toLocaleString(undefined, { maximumFractionDigits: Math.abs(n) < 100 ? 1 : 0 });
}

function resistLabel(key: string, lang: SupportedUiLocale): string {
  switch (key.trim().toLowerCase()) {
    case "phys": return trFight(lang, "Physical", "Vật lý", "物理");
    case "elem": return trFight(lang, "Elemental", "Ngũ hành", "五行");
    case "soul": return trFight(lang, "Soul", "Thần hồn", "神魂");
    default: return prettyChannelSlug(key);
  }
}

/**
 * Formats the dossier stats from the host's `FighterLookDto`.
 *
 * `atk_rating` is the attack multiplier (`Profile.m`, `1 + attack%`), so rounding it to a whole number hid
 * every bonus. `resistances` and `soul_res` are resistance points, not percentages, as v1's card shows them.
 * A stat the host did not send reads `—` instead of borrowing a running damage counter.
 */
export function formatDossierStats(look: FighterLookDto | null, lang: SupportedUiLocale = "en"): DossierStats {
  const pct = (rate: number | null | undefined): string => (rate != null ? `${Math.round(rate * 100)}%` : UNKNOWN);
  const speed = look?.speed_rating;
  return {
    block: look?.block_val != null ? points(look.block_val) : UNKNOWN,
    evade: pct(look?.evade_rate),
    crit: pct(look?.crit_rate),
    divineSense: look?.divine_sense != null ? look.divine_sense.toFixed(2) : UNKNOWN,
    atk: look?.atk_rating != null ? `×${look.atk_rating.toFixed(2)}` : UNKNOWN,
    speed: speed != null ? `${speed >= 0 ? "+" : ""}${Math.round(speed)}%` : UNKNOWN,
    soulRes: look?.soul_res != null ? points(look.soul_res) : UNKNOWN,
    resistances: Object.entries(look?.resistances ?? {}).map(([key, value]) => ({
      key,
      label: resistLabel(key, lang),
      value: points(value),
    })),
  };
}

export interface DossierRect {
  readonly left: number;
  readonly top: number;
  readonly right: number;
  readonly bottom: number;
}

const GAP_PX = 6;
const EDGE_PX = 8;

/**
 * Places the card under its fighter header (left-aligned for A, right-aligned for B), above it when there is
 * no room below, and always inside the viewport.
 */
export function placeDossierCard(
  anchor: DossierRect,
  card: { readonly width: number; readonly height: number },
  viewport: { readonly width: number; readonly height: number },
  side: "A" | "B",
): { readonly left: number; readonly top: number } {
  const clamp = (v: number, size: number, max: number): number => Math.max(EDGE_PX, Math.min(v, max - size - EDGE_PX));
  const below = anchor.bottom + GAP_PX;
  const above = anchor.top - GAP_PX - card.height;
  const fitsBelow = below + card.height + EDGE_PX <= viewport.height;
  return {
    left: clamp(side === "A" ? anchor.left : anchor.right - card.width, card.width, viewport.width),
    top: clamp(fitsBelow || above < EDGE_PX ? below : above, card.height, viewport.height),
  };
}
