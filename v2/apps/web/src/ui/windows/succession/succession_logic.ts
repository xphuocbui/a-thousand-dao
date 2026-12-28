/**
 * Pure Succession mode, rebirth custom-birth qualification, karma breakdown,
 * and estate escrow logic (`RC608-P1-40`, Wave 25c parity).
 */

import type { HeirCandidateDto, SuccessionDetailView } from "@ttd/bridge-types";

export const CUSTOM_THIEN_PHU_IDS = [
  "ngo_tinh",
  "can_cot",
  "than_hon",
  "khi_van",
  "dao_tam",
  "mi_luc",
] as const;

export type CustomThienPhuId = (typeof CUSTOM_THIEN_PHU_IDS)[number];

export const CUSTOM_ELEMENT_IDS = ["kim", "moc", "thuy", "hoa", "tho"] as const;
export type CustomElementId = (typeof CUSTOM_ELEMENT_IDS)[number];

export interface CustomVariantDef {
  readonly id: string;
  readonly requires: readonly CustomElementId[];
  readonly maxElements?: number;
}

export const CUSTOM_VARIANTS: readonly CustomVariantDef[] = [
  { id: "phong", requires: [] },
  { id: "huyet", requires: [] },
  { id: "hu_khong", requires: [], maxElements: 2 },
  { id: "loi", requires: ["hoa", "kim"] },
  { id: "am", requires: ["tho", "thuy"] },
  { id: "hon_don", requires: ["kim", "moc", "thuy", "hoa", "tho"] },
  { id: "quang", requires: ["hoa"] },
  { id: "bang", requires: ["thuy"] },
];

export const REBIRTH_ORIGINS = [
  { id: "tan_tu", en: "Rogue Cultivator", vi: "Tán Tu", zh: "散修出身" },
  { id: "tong_mon", en: "Sect Disciple", vi: "Đệ Tử Tông Môn", zh: "宗门弟子" },
  { id: "gia_toc", en: "Clan Heir", vi: "Hậu Duệ Thế Gia", zh: "世家传人" },
] as const;

export const EXTRA_PERK_KARMA_COST = 1;
export const MAX_EXTRA_PERKS = 3;
export const DEFAULT_HEIRLOOM_CAP = 3;
export const DEFAULT_LINEAGE_KARMA_COST = 3;

export type ExtendedHeirCandidate = HeirCandidateDto & {
  readonly karma_cost?: number;
  readonly roots_label?: string | null;
  readonly root_elements?: readonly string[] | null;
  readonly traits?: readonly string[] | null;
  readonly perks?: readonly string[] | null;
  readonly dao_way?: string | null;
  readonly notable_ties?: readonly string[] | null;
};

export type ExtendedSuccessionView = Omit<SuccessionDetailView, "heirs"> & {
  readonly heirs: ExtendedHeirCandidate[];
  readonly fresh_karma_breakdown?: Readonly<Record<string, number>> | null;
  readonly abode_escrow?: {
    readonly place_id?: string;
    readonly place_name?: string;
    readonly grade?: number;
    readonly reattune_fee_lt?: number;
    readonly reattune_affordable?: boolean;
  } | null;
  readonly lineage?: {
    readonly cost?: number;
    readonly sect_id?: string;
    readonly sect_name?: string;
    readonly sect_alive?: boolean;
    readonly clan_available?: boolean;
    readonly clan_surname?: string;
  } | null;
  readonly starter_watch_candidates?: readonly {
    readonly person_id: string;
    readonly name: string;
    readonly realm_index: number;
    readonly relation?: string;
  }[];
};

/** Returns true when `playthroughMode` blocks continuing via `succeed_life` (`RC608-P1-40`). */
export function doesModeBlockContinue(playthroughMode: string | null | undefined): boolean {
  return (
    playthroughMode !== undefined &&
    playthroughMode !== null &&
    playthroughMode.length > 0 &&
    playthroughMode !== "continue"
  );
}

/**
 * Resolves post-retire navigation flags (`IC-W16-M4-01`, `RC16-8C-P1-05`).
 */
export function resolveRetireNavigationFlags(
  playthroughMode: string | null | undefined,
): { readonly exitOnSuccess: boolean; readonly openTitleOnSuccess: boolean } {
  if (playthroughMode === "continue") {
    return { exitOnSuccess: false, openTitleOnSuccess: false };
  }
  return { exitOnSuccess: true, openTitleOnSuccess: true };
}

/** Checks whether a custom Self-Made (`tu_dinh`) variant root qualifies for the selected base elements. */
export function qualifiesCustomVariant(
  variant: CustomVariantDef,
  activeElements: ReadonlySet<CustomElementId>,
): boolean {
  if (variant.maxElements !== undefined && activeElements.size > variant.maxElements) {
    return false;
  }
  return variant.requires.every((req) => activeElements.has(req));
}

/** Clamps a Thiên Phú custom stat to `[1, 100]`. */
export function clampCustomStat(val: number): number {
  return Math.max(1, Math.min(100, Math.round(val)));
}

/** Clamps a custom element purity to `[10, 100]`. */
export function clampCustomPurity(val: number): number {
  return Math.max(10, Math.min(100, Math.round(val)));
}

export interface KarmaBreakdownEntry {
  readonly key: string;
  readonly label: string;
  readonly points: number;
}

const KARMA_BUCKET_LABELS: Readonly<Record<string, string>> = {
  great_project_patronage: "Great Project Patronage",
  major_quest_clear: "Major Quest Clears",
  legendary_quest_clear: "Legendary Quest Clears",
  na_ht_stage_climb: "High-Realm Stage Climb",
  ascension_clear: "Ascension Clear",
  dao_stele_karma_boon: "Dao Stele Karma Boon",
  realm_legacy: "Peak Realm Legacy",
  past_lives_carry: "Past-Lives Carryover",
};

/** Returns itemized Karma earned breakdown rows from backend dict or derived summary. */
export function buildKarmaBreakdownEntries(
  data: ExtendedSuccessionView,
): readonly KarmaBreakdownEntry[] {
  const raw = data.fresh_karma_breakdown;
  if (raw !== undefined && raw !== null && Object.keys(raw).length > 0) {
    return Object.entries(raw)
      .filter(([, pts]) => typeof pts === "number" && pts !== 0)
      .sort(([a], [b]) => a.localeCompare(b))
      .map(([key, points]) => ({
        key,
        label: KARMA_BUCKET_LABELS[key.toLowerCase()] ?? key.replace(/_/g, " "),
        points: Math.round(points),
      }));
  }
  if (data.karma_total <= 0) return [];
  const realmPts = Math.min(data.karma_total, Math.max(0, data.peak_realm_index * 2));
  const carryPts = Math.max(0, data.karma_total - realmPts);
  const rows: KarmaBreakdownEntry[] = [];
  if (realmPts > 0) rows.push({ key: "realm_legacy", label: KARMA_BUCKET_LABELS["realm_legacy"]!, points: realmPts });
  if (carryPts > 0) rows.push({ key: "past_lives_carry", label: KARMA_BUCKET_LABELS["past_lives_carry"]!, points: carryPts });
  return rows;
}
