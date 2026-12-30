/** Respec prices as the host computed them for this character's realm (`T-033`). Nothing here is estimated. */

import type { DaoDoView, DaoSideTreeDto } from "@ttd/bridge-types";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";

/** Spirit Stone price per refunded mark, rank, Way node or mastery; `null` when the host sent none. */
export interface DaoRespecCosts {
  readonly main: number | null;
  readonly side: number | null;
  readonly way: number | null;
  readonly mastery: number | null;
}

type RespecFields = Pick<
  DaoDoView,
  "respec_unit_cost_lt" | "side_tree_respec_cost_lt" | "way_respec_mult" | "way_respec_cost_lt" | "mastery_reallocate_cost_lt"
>;

function readLt(raw: number | null | undefined): number | null {
  return typeof raw === "number" && Number.isFinite(raw) ? Math.max(0, Math.round(raw)) : null;
}

/** Reads the per-tab prices of `state`. */
export function resolveDaoRespecCosts(state: RespecFields | null): DaoRespecCosts {
  const main = readLt(state?.respec_unit_cost_lt);
  const mult = readLt(state?.way_respec_mult);
  return {
    main,
    side: readLt(state?.side_tree_respec_cost_lt),
    way: readLt(state?.way_respec_cost_lt) ?? (main !== null && mult !== null ? main * mult : null),
    mastery: readLt(state?.mastery_reallocate_cost_lt),
  };
}

/** A tree's own price wins over the character-wide Side-Tree price. */
export function resolveTreeRespecCostLt(tree: Pick<DaoSideTreeDto, "respec_cost_lt"> | null, costs: DaoRespecCosts): number | null {
  return readLt(tree?.respec_cost_lt) ?? costs.side;
}

/** `Confirm (240 LT)`, or only `Confirm` when the price is unknown: a guessed number must never be shown. */
export function withRespecCost(label: string, costLt: number | null, locale: SupportedUiLocale): string {
  if (costLt === null) return label;
  return `${label} (${costLt} ${trUiText(locale, "LT", "LT", "灵石")})`;
}

/** Hover text of the toolbar Respec button: price per mark and the realm it follows. */
export function describeMainRespecCost(state: DaoDoView | null, locale: SupportedUiLocale): string {
  const { main } = resolveDaoRespecCosts(state);
  if (main === null) return "";
  const realm = (state?.realm_label ?? "").trim();
  const at = realm.length > 0 ? ` · ${realm}` : "";
  return trUiText(locale, `Respec: ${main} LT per mark${at}`, `Tẩy điểm: ${main} LT mỗi dấu ấn${at}`, `洗点：每个道纹 ${main} 灵石${at}`);
}
