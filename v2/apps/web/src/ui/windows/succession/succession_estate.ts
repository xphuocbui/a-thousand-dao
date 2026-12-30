/**
 * Read-only preview of the heir estate settlement (`T-022`), mirroring
 * `v2/crates/sim-story/src/succession/estate.rs`: Formula-H purse split, cave abode re-attunement,
 * and which items fill the heirloom and misc slots before the rest are lost.
 *
 * Pinned items rank first in the backend, so their place is certain. The other places are a forecast:
 * a few sort keys (ascension heirlooms, raw herb value) are not on the wire.
 */

import type { AbodeDetailView } from "@ttd/bridge-types";
import type { ExtendedItemCardDto } from "./SuccessionHeirGrid.js";
import type { ExtendedSuccessionView } from "./succession_logic.js";
import type { SuccessionSelection } from "./succession_selection.js";

/** `DEFAULT_HEIRLOOM_MAX`. */
export const HEIRLOOM_CAP = 3;
/** `DEFAULT_MISC_ITEM_CAP`. */
export const MISC_ITEM_CAP = 5;
/** `DEFAULT_ESTATE_TAX_RATE`. */
export const ESTATE_TAX_RATE = 0.5;

/** `abode_reattune_fee_lt`: `50 * 2^(grade - 1)`; only used when the view carries no fee. */
export function abodeReattuneFee(grade: number): number {
  return grade <= 0 ? 0 : 50 * 2 ** Math.min(4, Math.max(0, Math.trunc(grade) - 1));
}

export interface InheritableAbodeInfo {
  readonly hasAbode: boolean;
  readonly placeName: string | null;
  readonly prevGrade: number;
  /** Grade the heir gets for free. */
  readonly stepDownGrade: number;
  readonly reattuneFee: number;
  readonly canReattune: boolean;
  /** Either view has reported the abode; before that, `hasAbode: false` only means "not loaded". */
  readonly known: boolean;
}

const finiteOrNull = (n: unknown): number | null => (typeof n === "number" && Number.isFinite(n) ? n : null);
const gradeOrNull = (n: unknown): number | null => {
  const grade = Math.trunc(finiteOrNull(n) ?? 0);
  return grade > 0 ? grade : null;
};

/**
 * The Cave Abode an heir can inherit (`can_inherit_abode`). Only an owned abode of grade 1 or more passes on:
 * `abode_detail` also reports rented residences as `has_abode`, with the rented grade and name.
 */
export function resolveInheritableAbode(
  data: Pick<ExtendedSuccessionView, "abode_place_name" | "abode_grade" | "abode_reattune_fee_lt" | "abode_escrow">,
  abodeData: AbodeDetailView | null,
): InheritableAbodeInfo {
  const esc = data.abode_escrow;
  const flatPlaceName = data.abode_place_name?.trim() || null;
  const viewGrade = gradeOrNull(data.abode_grade) ?? gradeOrNull(esc?.grade);
  const inView = Boolean(flatPlaceName || viewGrade !== null || esc?.place_name || esc?.place_id);
  const deniedByView = data.abode_grade === null && data.abode_place_name === null && !esc;
  const ownedGrade = !deniedByView && abodeData?.has_abode && !abodeData.is_rented ? gradeOrNull(abodeData.abode_grade) : null;
  const known = data.abode_grade !== undefined || abodeData !== null;
  if (!inView && ownedGrade === null) {
    return { hasAbode: false, placeName: null, prevGrade: 0, stepDownGrade: 0, reattuneFee: 0, canReattune: false, known };
  }
  const prevGrade = viewGrade ?? ownedGrade ?? 1;
  return {
    hasAbode: true,
    placeName: flatPlaceName || esc?.place_name || (ownedGrade !== null && abodeData?.place_name) || null,
    prevGrade,
    stepDownGrade: Math.max(1, prevGrade - 1),
    reattuneFee: finiteOrNull(data.abode_reattune_fee_lt) ?? esc?.reattune_fee_lt ?? abodeReattuneFee(prevGrade),
    canReattune: prevGrade > 1,
    known,
  };
}

/**
 * Abode choices to submit for an heir. While the abode is unknown they stay as chosen, because
 * `inherit_abode: false` makes the backend release the predecessor's abode.
 */
export function effectiveHeirAbodeChoice(
  abode: InheritableAbodeInfo,
  inheritAbode: boolean,
  reattuneAbode: boolean,
): Pick<SuccessionSelection, "inheritAbode" | "reattuneAbode"> {
  if (!abode.known) return { inheritAbode, reattuneAbode };
  const inherits = abode.hasAbode && inheritAbode;
  return { inheritAbode: inherits, reattuneAbode: inherits && abode.canReattune && reattuneAbode };
}

export interface EstatePursePreview {
  /** Stones in the predecessor's purse. */
  readonly gross: number;
  /** Half of the purse, kept by the estate tax. */
  readonly tax: number;
  /** Stones above the heir's realm purse cap. */
  readonly overCap: number;
  /** Stones the heir receives. */
  readonly heirShare: number;
}

/** Splits `gross` into tax, over-cap excess and the backend-computed `heirShare`; the three sum to `gross`. */
export function previewEstatePurse(gross: number, heirShare: number): EstatePursePreview {
  const purse = Math.max(0, gross);
  const share = Math.min(purse, Math.max(0, heirShare));
  const afterTax = Math.max(share, Math.floor(purse * (1 - ESTATE_TAX_RATE)));
  return { gross: purse, tax: purse - afterTax, overCap: afterTax - share, heirShare: share };
}

export type HeirloomBlock = "bound" | "consigned" | "lost" | "breakthrough" | "planted" | "tier";

const BREAKTHROUGH_TOKENS = [
  "breakthrough",
  "truc_co",
  "ket_dan",
  "ngung_nguyen",
  "hoa_anh",
  "hoa_than",
  "pha_canh",
] as const;

/** Why the settlement refuses `it` for an heir of `heirRealmIndex`, or `null` when it can pass on. */
export function heirloomBlock(it: ExtendedItemCardDto, heirRealmIndex: number | null): HeirloomBlock | null {
  if (it.bound) return "bound";
  if (it.lost === true) return "lost";
  if (it.consigned) return "consigned";
  const kind = it.kind.trim().toLowerCase();
  const tpl = (it.template_id ?? "").toLowerCase();
  const isRitualKind = kind === "pill" || kind === "talisman";
  if (it.is_bt === true || (isRitualKind && BREAKTHROUGH_TOKENS.some((tok) => tpl.includes(tok)))) {
    return "breakthrough";
  }
  if (it.planted === true) return "planted";
  if (
    (kind === "cong_phap" || kind === "manual") &&
    heirRealmIndex !== null &&
    typeof it.tier === "number" &&
    it.tier > heirRealmIndex + 1
  ) {
    return "tier";
  }
  return null;
}

export type HeirloomFate = "pinned" | "heirloom" | "misc" | "lost";

export interface HeirloomPlan {
  readonly fates: ReadonlyMap<string, HeirloomFate>;
  readonly heirloomCount: number;
  readonly miscCount: number;
  readonly lostCount: number;
}

/**
 * The inventory also marks practised manuals and slotted talismans `equipped`; the settlement ranks
 * worn gear only, so those two compete for the misc slots.
 */
function isWornGear(it: ExtendedItemCardDto): boolean {
  return it.equipped && it.equipped_slot !== "manual" && it.equipped_slot !== "talisman";
}

/** Natural heirloom rank (`3` named, `2` Phù Bảo, `1` equipped); `named_id` artifacts always carry `unique`. */
function naturalRank(it: ExtendedItemCardDto): number {
  const kind = it.kind.trim().toLowerCase();
  if (kind === "artifact" && it.unique !== undefined && it.unique !== null) return 3;
  if (kind === "phu_bao" || it.is_phu_bao === true) return 2;
  return isWornGear(it) ? 1 : 0;
}

const rarityOf = (it: ExtendedItemCardDto): number => (it.rarity > 0 ? it.rarity : 1);
const byId = (a: ExtendedItemCardDto, b: ExtendedItemCardDto): number => (a.id < b.id ? -1 : a.id > b.id ? 1 : 0);

/** Assigns every transferable item to a pinned, heirloom, misc or lost place, in the backend's order. */
export function planHeirlooms(
  items: readonly ExtendedItemCardDto[],
  priorityItemIds: readonly string[],
): HeirloomPlan {
  const pinned = priorityItemIds
    .map((id) => items.find((it) => it.id === id))
    .filter((it): it is ExtendedItemCardDto => it !== undefined);
  const rest = items.filter((it) => !priorityItemIds.includes(it.id));
  const natural = rest
    .filter((it) => naturalRank(it) > 0)
    .sort((a, b) =>
      naturalRank(b) - naturalRank(a) || (b.tier ?? 0) - (a.tier ?? 0) || rarityOf(b) - rarityOf(a) || byId(a, b));
  const misc = rest
    .filter((it) => naturalRank(it) === 0)
    .sort((a, b) => rarityOf(b) - rarityOf(a) || b.value_lt - a.value_lt || byId(a, b));

  const fates = new Map<string, HeirloomFate>(items.map((it) => [it.id, "lost"]));
  const heirlooms = [...pinned, ...natural].slice(0, HEIRLOOM_CAP);
  for (const it of heirlooms) fates.set(it.id, priorityItemIds.includes(it.id) ? "pinned" : "heirloom");
  // Pins past the heirloom cap fall through to the front of the misc queue.
  const miscTaken = [...pinned.slice(HEIRLOOM_CAP), ...misc].slice(0, MISC_ITEM_CAP);
  for (const it of miscTaken) fates.set(it.id, "misc");
  return {
    fates,
    heirloomCount: heirlooms.length,
    miscCount: miscTaken.length,
    lostCount: items.length - heirlooms.length - miscTaken.length,
  };
}
