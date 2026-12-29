/**
 * Pure relationship tie predicates, grouping, strength bands, sorting, met acquaintance
 * derivation, search dimming, and Giang Hồ metadata helpers (`RC608-P1-38`, `V17`).
 */

import type { CharacterFinderRowDto, TieRowDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import type { UiLang } from "../../components/panel_styles.js";

/** Extended tie row capturing optional v1 metadata fields without unsafe casts. */
export type ExtendedTieRowDto = Omit<TieRowDto, "has_conflicting_pin" | "colocated"> & {
  readonly has_conflicting_pin?: boolean;
  readonly colocated?: boolean;
  readonly role?: string;
  readonly direction?: string | null;
  readonly inherited?: boolean;
  readonly cause?: string | null;
  readonly favour?: string | null;
  readonly favour_call_seasons?: number | null;
  readonly favour_refuse_delta?: number | null;
  readonly favour_cost_lt?: number | null;
  readonly place_id?: string | null;
  readonly place_name?: string | null;
  readonly daolu_cult_pct?: number | null;
  readonly can_protect?: boolean;
  readonly protector_active?: boolean;
  readonly protector_bonus_pct?: number | null;
  readonly travel_guard_active?: boolean;
  readonly travel_guard_hazard_mult?: number | null;
  readonly in_player_region?: boolean;
  readonly ambush_chance?: number | null;
  readonly vendetta_cooldown_left?: number | null;
  readonly alarm_protected?: boolean;
  readonly errand_eligible?: boolean;
  readonly errand_cost_lt?: number | null;
  readonly errand_budget_lt?: number | null;
  readonly errand_reason?: string | null;
  readonly errand_cooldown_left?: number | null;
  readonly can_call_help?: boolean;
  readonly favour_owed?: boolean;
  readonly help_cooldown_left?: number | null;
  readonly p_help?: number | null;
  readonly can_adopt_child?: boolean;
};

/** Real `Met, no tie` acquaintance row from `view.met` or `character_finder` cross-reference. */
export interface MetAcquaintanceDto {
  readonly id: string;
  readonly name: string;
  readonly realm_index: number;
  readonly alive: boolean;
  readonly age?: number | null;
  readonly sect_id?: string | null;
  readonly sect_name?: string | null;
  readonly location_id?: string | null;
  readonly place_name?: string | null;
  readonly attitude?: number | null;
  readonly sex?: string | null;
  readonly portrait_path?: string | null;
}

/** Candidate row for v1 `Adoptable Candidates` strip (`adopt_disciple_as_child`). */
export interface AdoptableCandidateDto {
  readonly id: string;
  readonly name: string;
  readonly realm_index: number;
  readonly age?: number | null;
  readonly attitude?: number | null;
  readonly is_disciple: boolean;
}

/** Optional `next_evict` descriptor mirroring v1 `v.next_evict`. */
export interface NextEvictDto {
  readonly partner_id?: string;
  readonly partner: string;
  readonly kind: string;
  readonly band: string;
}

/** Optional extra fields that Rust `RelationshipsView` may supply in sync passes. */
export interface RelationshipsViewExtras {
  readonly outside_cap?: number;
  readonly next_evict?: NextEvictDto | null;
  readonly met?: readonly MetAcquaintanceDto[];
  readonly adoptable_candidates?: readonly AdoptableCandidateDto[];
  readonly adoptable_child_candidates?: readonly AdoptableCandidateDto[];
}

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

export type TieKind =
  | "dao_lu" | "sworn" | "master" | "disciple" | "kin" | "feud" | "enmity"
  | "rival" | "debt" | "companion" | "friend" | "other";

const TIE_KIND_TOKENS: ReadonlyArray<readonly [TieKind, readonly string[]]> = [
  ["dao_lu", ["dao_lu", "spouse"]],
  ["sworn", ["ket_nghia", "sworn"]],
  ["disciple", ["disciple", "do_nhi"]],
  ["master", ["master", "su_phu"]],
  ["feud", ["feud"]],
  ["enmity", ["enmity"]],
  ["rival", ["rival"]],
  ["debt", ["debt"]],
  ["kin", ["kin", "family", "parent", "child", "sibling", "blood"]],
  ["companion", ["companion"]],
  ["friend", ["friend", "ban_huu"]],
];

/** Resolves what a tie is from the view's own `is_disciple` and `category`, then its label. */
export function resolveTieKind(tie: Pick<ExtendedTieRowDto, "is_disciple" | "category" | "label"> & { readonly role?: string }): TieKind {
  if (tie.is_disciple || tie.role?.toLowerCase() === "disciple") return "disciple";
  for (const source of [tie.category.toLowerCase(), tie.label.toLowerCase()]) {
    // `soft` and `enmity` only say how the tie is stored; the label names it.
    if (source === "soft" || (source === "enmity" && tie.label.toLowerCase() !== "enmity")) continue;
    const hit = TIE_KIND_TOKENS.find(([, tokens]) => tokens.some((t) => source.includes(t)));
    if (hit !== undefined) return hit[0];
  }
  return tie.category.toLowerCase() === "enmity" ? "enmity" : "other";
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

/** Localizes tie direction metadata mirroring v1 `DIRECTIONS`. */
export function formatDirectionLabel(dir: string | null | undefined, lang: UiLang = "en"): string {
  const key = (dir ?? "").trim().toLowerCase();
  if (key.length === 0) return "";
  if (key === "mutual" || key === "both" || key === "bidirectional") {
    return lang === "vi" ? "Song phương" : lang === "zh_CN" ? "双向" : "Mutual";
  }
  if (key === "outbound" || key === "you_to_them" || key === "one_way_out") {
    return lang === "vi" ? "Từ bạn → họ" : lang === "zh_CN" ? "你 → 对方" : "From you";
  }
  if (key === "inbound" || key === "them_to_you" || key === "one_way_in") {
    return lang === "vi" ? "Từ họ → bạn" : lang === "zh_CN" ? "对方 → 你" : "Toward you";
  }
  return dir ?? "";
}

/** Computes opacity for in-place search dimming (`0.45` non-match opacity matching v1). */
export function computeSearchDimOpacity(matches: boolean, dimMode: boolean): number {
  return dimMode && !matches ? 0.45 : 1;
}

/** Tests whether a tie row matches the folded search text. */
export function matchesTieSearch(
  tie: ExtendedTieRowDto,
  foldedSearch: string,
  sectName: string = "",
): boolean {
  if (foldedSearch.length === 0) return true;
  return fold(`${tie.target_name} ${tie.label} ${tie.category} ${sectName} ${tie.place_name ?? ""}`).includes(foldedSearch);
}

/** Tests whether a `Met, no tie` row matches the folded search text. */
export function matchesMetSearch(
  met: MetAcquaintanceDto,
  foldedSearch: string,
  sectName: string = "",
): boolean {
  if (foldedSearch.length === 0) return true;
  return fold(`${met.name} ${sectName} ${met.place_name ?? ""}`).includes(foldedSearch);
}

/**
 * Derives real `Met, no tie` acquaintances by merging authoritative `view.met` (when Rust
 * provides it) with real cross-referenced cultivators from `character_finder`, excluding the
 * subject, player, and anyone already linked by an active tie.
 */
export function deriveMetAcquaintances(
  viewMet: readonly MetAcquaintanceDto[] | undefined,
  finderRows: readonly CharacterFinderRowDto[],
  subjectId: string,
  playerId: string | null,
  ties: readonly Pick<TieRowDto, "target_id">[],
  maxFallback: number = 24,
): MetAcquaintanceDto[] {
  const excluded = new Set<string>([subjectId]);
  if (playerId !== null && playerId.length > 0) excluded.add(playerId);
  for (const t of ties) excluded.add(t.target_id);

  const out: MetAcquaintanceDto[] = [];
  const seen = new Set<string>();
  if (Array.isArray(viewMet)) {
    for (const m of viewMet) {
      if (excluded.has(m.id) || seen.has(m.id)) continue;
      seen.add(m.id);
      out.push(m);
    }
    return out;
  }

  for (const row of finderRows) {
    if (row.is_beast || excluded.has(row.person_id) || seen.has(row.person_id)) continue;
    seen.add(row.person_id);
    out.push({
      id: row.person_id,
      name: row.name,
      realm_index: row.realm_index,
      alive: row.alive,
      age: row.age,
      sect_id: row.sect_id,
      sect_name: row.sect_name,
      location_id: row.location_id,
      place_name: null,
      attitude: 0,
      sex: row.sex ?? null,
      portrait_path: row.portrait_path ?? null,
    });
    if (out.length >= maxFallback) break;
  }
  return out;
}

/** Derives adoptable candidates from DTO extras or eligible living disciples in `ties`. */
export function deriveAdoptableCandidates(
  extras: RelationshipsViewExtras,
  ties: readonly ExtendedTieRowDto[],
  isSelfSubject: boolean,
): AdoptableCandidateDto[] {
  const raw = extras.adoptable_child_candidates ?? extras.adoptable_candidates;
  if (Array.isArray(raw) && raw.length > 0) return [...raw];
  if (!isSelfSubject) return [];
  const out: AdoptableCandidateDto[] = [];
  for (const t of ties) {
    if (canAdoptDiscipleAsChild(t, isSelfSubject) || t.can_adopt_child === true) {
      out.push({
        id: t.target_id,
        name: t.target_name,
        realm_index: t.target_realm_index,
        age: t.target_age ?? null,
        attitude: t.affinity,
        is_disciple: t.is_disciple,
      });
    }
  }
  return out;
}

/** Resolves `next_evict` from DTO extras or falls back to the weakest soft tie when at cap. */
export function resolveNextEvict(
  extras: RelationshipsViewExtras,
  ties: readonly ExtendedTieRowDto[],
  softCount: number,
  softCap: number,
): NextEvictDto | null {
  if (extras.next_evict && extras.next_evict.partner) return extras.next_evict;
  if (softCap <= 0 || softCount < softCap) return null;
  const softTies = ties.filter((t) => classifyTieGroup(t) === "soft");
  if (softTies.length === 0) return null;
  softTies.sort((a, b) => tieSortStrength(a) - tieSortStrength(b) || a.target_name.localeCompare(b.target_name));
  const first = softTies[0]!;
  const band = tieStrengthBand(first);
  return { partner_id: first.target_id, partner: first.target_name, kind: first.label || first.category, band: band.en };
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
