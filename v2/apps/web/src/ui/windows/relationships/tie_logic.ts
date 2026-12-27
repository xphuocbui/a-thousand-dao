/**
 * Pure relationship tie predicates, grouping, strength bands, sorting, and favour helpers
 * extracted from `TieCard.tsx` for zero-DOM unit verification (`RC608-P1-38`, `V17`).
 */

import type { TieRowDto } from "@ttd/bridge-types";
import type { UiLang } from "../../components/panel_styles.js";

export type ExtendedTieRowDto = Omit<TieRowDto, "has_conflicting_pin" | "colocated"> & {
  readonly has_conflicting_pin?: boolean;
  readonly colocated?: boolean;
  readonly role?: string;
};

export type TieGroup = "pinned" | "feud" | "soft";
export type TieSortKey = "kind" | "strength" | "name" | "realm";
export type TieFilterTabId = "all" | "pinned" | "feud" | "soft" | "met";

export interface TieStrengthInfo {
  readonly band: "faint" | "firm" | "deep";
  readonly strokes: 1 | 2 | 3;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

export interface DiscipleErrandKindSpec {
  readonly id:
    | "patrol" | "gather" | "herb" | "alchemy" | "mine"
    | "hunt" | "escort" | "diplomacy" | "trade" | "train";
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

/** All 10 valid disciple errand kinds matching Rust `actions/sects.rs:524-537` (`RC16-8C-P3-01`). */
export const DISCIPLE_ERRAND_KINDS: readonly DiscipleErrandKindSpec[] = [
  { id: "gather", en: "Gather", vi: "Thu thập", zh: "采集" },
  { id: "patrol", en: "Patrol", vi: "Tuần tra", zh: "巡逻" },
  { id: "herb", en: "Forage Herbs", vi: "Hái linh thảo", zh: "采药" },
  { id: "alchemy", en: "Alchemy Aid", vi: "Trợ luyện đan", zh: "炼丹" },
  { id: "mine", en: "Mine Ore", vi: "Khai khoáng", zh: "采矿" },
  { id: "hunt", en: "Hunt Beasts", vi: "Săn yêu thú", zh: "猎妖" },
  { id: "escort", en: "Escort", vi: "Hộ tống", zh: "护送" },
  { id: "diplomacy", en: "Diplomacy", vi: "Du thuyết", zh: "交际" },
  { id: "trade", en: "Trade Run", vi: "Hành thương", zh: "行商" },
  { id: "train", en: "Spar & Train", vi: "Rèn luyện", zh: "历练" },
];

const REALM_CREST_URLS: readonly string[] = [
  "/assets/icons/symbols/realm_luyen_khi.png",
  "/assets/icons/symbols/realm_truc_co.png",
  "/assets/icons/symbols/realm_ket_dan.png",
  "/assets/icons/symbols/realm_nguyen_anh.png",
  "/assets/icons/symbols/realm_hoa_than.png",
];

/** Resolves the verified on-disk realm crest icon URL for realm index `0..=4`. */
export function resolveRealmCrestUrl(realmIndex: number): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return REALM_CREST_URLS[idx] ?? REALM_CREST_URLS[0]!;
}

/** Classifies a tie row into v1's 3 primary ledger groups: `pinned`, `feud`, or `soft`. */
export function classifyTieGroup(tie: ExtendedTieRowDto): TieGroup {
  const cat = tie.category.toLowerCase();
  const lbl = tie.label.toLowerCase();
  if (tie.feud_score > 0 || cat === "enmity" || lbl.includes("feud")) return "feud";
  if (tie.pinned) return "pinned";
  return "soft";
}

/** Computes v1's 3-stroke tie strength band (`faint` = 1, `firm` = 2, `deep` = 3). */
export function tieStrengthBand(tie: ExtendedTieRowDto): TieStrengthInfo {
  const score = Math.max(
    Math.abs(tie.affinity),
    tie.feud_score,
    clampTieFavour(tie.debt_strength),
    tie.debt_lt > 0 ? 35 : 0,
  );
  if (score >= 67) return { band: "deep", strokes: 3, en: "deep", vi: "sâu nặng", zh: "深厚" };
  if (score >= 34) return { band: "firm", strokes: 2, en: "firm", vi: "vững chắc", zh: "稳固" };
  return { band: "faint", strokes: 1, en: "faint", vi: "nhạt nhòa", zh: "浅淡" };
}

/** Maps signed attitude (`-100..=100`) to a localized v1 attitude band word. */
export function attitudeWord(att: number, lang: UiLang = "en"): string {
  if (att >= 60) return lang === "vi" ? "Thân thiết" : lang === "zh_CN" ? "挚切" : "Devoted";
  if (att >= 30) return lang === "vi" ? "Hảo cảm" : lang === "zh_CN" ? "友善" : "Warm";
  if (att > -30) return lang === "vi" ? "Bình thường" : lang === "zh_CN" ? "中立" : "Neutral";
  if (att > -60) return lang === "vi" ? "Lạnh nhạt" : lang === "zh_CN" ? "冷淡" : "Cold";
  return lang === "vi" ? "Thù địch" : lang === "zh_CN" ? "敌视" : "Hostile";
}

const HERO_TIE_TOKENS = ["dao_lu", "spouse", "companion", "ket_nghia", "sworn", "master", "disciple", "su_do", "kin", "family"] as const;

/** Returns true when a tie row uses v1's ornate `52x67` realm-framed hero portrait socket. */
export function isHeroPortraitTie(tie: ExtendedTieRowDto, group: TieGroup = classifyTieGroup(tie)): boolean {
  if (group === "pinned" || group === "feud") return true;
  const hay = `${tie.category} ${tie.label}`.toLowerCase();
  return HERO_TIE_TOKENS.some((tok) => hay.includes(tok));
}

const GROUP_SORT_RANK: Readonly<Record<TieGroup, number>> = { pinned: 0, feud: 1, soft: 2 };

function tieSortStrength(tie: ExtendedTieRowDto): number {
  return Math.max(Math.abs(tie.affinity), tie.feud_score, clampTieFavour(tie.debt_strength));
}

/** Sorts tie rows according to v1's 4 sort modes (`kind`, `strength`, `name`, `realm`). */
export function sortTieRows(rows: readonly ExtendedTieRowDto[], sortKey: TieSortKey): ExtendedTieRowDto[] {
  return [...rows].sort((a, b) => {
    if (sortKey === "name") return a.target_name.localeCompare(b.target_name);
    if (sortKey === "realm") {
      return b.target_realm_index - a.target_realm_index || tieSortStrength(b) - tieSortStrength(a) || a.target_name.localeCompare(b.target_name);
    }
    if (sortKey === "strength") return tieSortStrength(b) - tieSortStrength(a) || a.target_name.localeCompare(b.target_name);
    return (
      GROUP_SORT_RANK[classifyTieGroup(a)] - GROUP_SORT_RANK[classifyTieGroup(b)] ||
      a.label.localeCompare(b.label) ||
      tieSortStrength(b) - tieSortStrength(a) ||
      a.target_name.localeCompare(b.target_name)
    );
  });
}

const ADOPT_BLOCK_CATS = ["disciple", "sworn", "ket_nghia", "dao_lu", "family"] as const;
const ADOPT_BLOCK_LBLS = ["su_do", "master", "disciple", "do_nhi", "sworn", "ket_nghia", "dao_lu", "spouse", "parent", "kin"] as const;

/** Evaluates whether a tie row permits `adopt_disciple` (`RC16-8C-P0-01`, `IC-W16-M1-02`). */
export function canAdoptTieDisciple(
  tie: ExtendedTieRowDto,
  isSelfSubject: boolean,
  _subjectRealmIndex: number | null = null,
  subjectAge: number | null = null,
  subjectSectId: string | null = null,
): boolean {
  if (!isSelfSubject || !tie.alive || tie.feud_score > 0 || tie.is_disciple) return false;
  if (tie.colocated !== true || tie.has_conflicting_pin === true) return false;
  if (tie.target_age === null || tie.target_age === undefined || subjectAge === null || !(tie.target_age < subjectAge)) {
    return false;
  }
  const targetSect = (tie.target_sect_id ?? "").trim();
  const subjSect = (subjectSectId ?? "").trim();
  if (targetSect.length > 0 && targetSect !== subjSect) return false;
  const catLow = tie.category.toLowerCase();
  const lblLow = tie.label.toLowerCase();
  if ((tie.role ?? "").toLowerCase() === "disciple" || catLow === "master") return false;
  if (ADOPT_BLOCK_CATS.some((t) => catLow.includes(t)) || ADOPT_BLOCK_LBLS.some((t) => lblLow.includes(t))) {
    return false;
  }
  return true;
}

/** Evaluates whether a living disciple tie permits `adopt_disciple_as_child` (`RC16-8C-P0-01`). */
export function canAdoptDiscipleAsChild(tie: ExtendedTieRowDto, isSelfSubject: boolean): boolean {
  return isSelfSubject && tie.alive && tie.is_disciple && tie.colocated === true && tie.feud_score <= 0;
}

/** Clamps dimensionless favour (`debt_strength`, 0..=100) cleanly without currency units. */
export function clampTieFavour(debtStrength: number): number {
  return Number.isFinite(debtStrength) ? Math.max(0, Math.min(100, debtStrength)) : 0;
}

/** Returns true when player-mutating tie verbs (`Co-Reside`, `Call Help`, `Errand`, `Adopt`) are allowed. */
export function canMutateTieVerbs(isSelfSubject: boolean): boolean {
  return isSelfSubject;
}

/** Returns true when `Talk`/`Gift`/`Spar` may be dispatched on a tie row (`RC16-8C-P0-01`). */
export function canInteractWithTieTarget(
  tie: Pick<TieRowDto, "target_id" | "alive"> & { readonly colocated?: boolean },
  isSelfSubject: boolean,
  playerId: string | null,
): boolean {
  if (!isSelfSubject || !tie.alive || tie.colocated !== true) return false;
  return playerId === null || tie.target_id !== playerId;
}
