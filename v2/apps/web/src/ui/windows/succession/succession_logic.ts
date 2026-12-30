/**
 * Pure Succession mode, custom-birth qualification, extra-perk and Karma ledger logic
 * (`RC608-P1-40`, Wave 25c parity, `T-022`).
 */

import type { HeirCandidateDto, SuccessionDetailView } from "@ttd/bridge-types";
import { uiText, type UiLang } from "../../components/panel_styles.js";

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

export type RebirthBirthMode = "thien_dinh" | "tu_dinh";

export const EXTRA_PERK_KARMA_COST = 1;
export const MAX_EXTRA_PERKS = 3;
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

/** Birth mode that governs extra Destiny choices: an heir keeps the predecessor's, a rebirth picks its own. */
export function effectiveBirthMode(
  rebirthSelected: boolean,
  rebirthBirthMode: RebirthBirthMode,
  predecessorBirthMode: string | null | undefined,
): RebirthBirthMode {
  if (rebirthSelected) return rebirthBirthMode;
  return predecessorBirthMode === "tu_dinh" ? "tu_dinh" : "thien_dinh";
}

/** Most extra Destiny choices the remaining Karma can buy; a Self-Made life can buy none. */
export function maxExtraPerks(birthMode: RebirthBirthMode, karmaTotal: number | null, baseCost: number): number {
  if (birthMode !== "thien_dinh" || karmaTotal === null) return 0;
  const affordable = Math.floor((karmaTotal - baseCost) / EXTRA_PERK_KARMA_COST);
  return Math.max(0, Math.min(MAX_EXTRA_PERKS, affordable));
}

export interface KarmaBreakdownEntry {
  readonly key: string;
  readonly label: string;
  readonly points: number;
}

/** Fresh-deed buckets emitted by `sim-session/src/views/lifecycle_karma.rs`, worded as in v1. */
const KARMA_BUCKET_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  great_project_patronage: ["Great Project Patronage", "Bảo trợ Kỳ Quan", "奇观赞助"],
  major_quest_clear: ["Major Quest Clears", "Hoàn thành Đại Ủy Thác", "完成重大委托"],
  legendary_quest_clear: ["Legendary Quest Clears", "Hoàn thành Truyền Kỳ Ủy Thác", "完成传奇委托"],
  na_ht_stage_climb: ["High-Realm Stage Climb", "Đột phá Tiểu Cảnh Giới cao", "高境小境界突破"],
  ascension_clear: ["Ascension Clear", "Vượt Phi Thăng Kiếp", "渡过飞升劫"],
  dao_stele_karma_boon: ["Dao Stele Karma Boon", "Ngộ đạo tại Đạo Bi", "道碑悟道"],
};

/** Itemized fresh Karma exactly as the backend reports it; empty when the backend reports none. */
export function buildKarmaBreakdownEntries(
  data: Pick<ExtendedSuccessionView, "fresh_karma_breakdown">,
  lang: UiLang = "en",
): readonly KarmaBreakdownEntry[] {
  return Object.entries(data.fresh_karma_breakdown ?? {})
    .filter(([, pts]) => typeof pts === "number" && pts !== 0)
    .sort(([a], [b]) => a.localeCompare(b))
    .map(([key, points]) => {
      const names = KARMA_BUCKET_LABELS[key.toLowerCase()];
      return {
        key,
        label: names !== undefined ? uiText(lang, ...names) : key.replace(/_/g, " "),
        points: Math.round(points),
      };
    });
}

export type FreshKarmaStatus = "credited" | "projected" | "none" | "first_life" | "ineligible";

export interface KarmaLedgerSummary {
  readonly status: FreshKarmaStatus;
  readonly entries: readonly KarmaBreakdownEntry[];
  /** Fresh-deed Karma of this life. Already inside `karma_total` only once `status` is `credited`. */
  readonly freshBonus: number;
  /** Balance from every other source (realm, discoveries, ascension, past lives). */
  readonly otherKarma: number;
}

/** Splits the Karma balance into this life's fresh deeds and everything else, inventing nothing. */
export function summarizeKarmaLedger(data: ExtendedSuccessionView, lang: UiLang = "en"): KarmaLedgerSummary {
  const entries = buildKarmaBreakdownEntries(data, lang);
  const freshBonus = entries.reduce((sum, e) => sum + e.points, 0);
  const earnsKarma =
    data.birth_mode !== "tu_dinh" &&
    !data.sandbox_active &&
    (data.playthrough_mode === "continue" || data.playthrough_mode === "mortal");
  const status: FreshKarmaStatus =
    freshBonus > 0
      ? data.post_death ? "credited" : "projected"
      : !earnsKarma
        ? "ineligible"
        : data.past_lives_count === 0 ? "first_life" : "none";
  return {
    status,
    entries,
    freshBonus,
    otherKarma: Math.max(0, data.karma_total - (status === "credited" ? freshBonus : 0)),
  };
}
