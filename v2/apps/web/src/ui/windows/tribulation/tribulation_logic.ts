/**
 * Pure zero-JSX Heavenly Tribulation prep, vitality, no-heal audit, odds, and wave-result logic
 * (`RC608-P1-32`, `RC8B-P3-04`, `IC-X05`, Wave 25c parity).
 */

import type {
  CharacterView,
  Command,
  ItemCardDto,
  TalismanItemDto,
  TribulationDetailView,
  TribulationWaveResultDto,
} from "@ttd/bridge-types";
import { formatNum, uiText, type UiLang } from "../../components/panel_styles.js";
import {
  formatLastRadianceLine,
  formatQuoteFailLine,
  formatQuoteOddsLine,
  multToCutPct,
  readBreakthroughQuote,
  type BreakthroughQuoteView,
} from "../character/breakthrough_quote.js";

/** Canonical breakthrough pill template IDs mapped to their target breakthrough realm index (`RC8B-P3-04`). */
export const BREAKTHROUGH_PILL_TARGET_REALM: Readonly<Record<string, number>> = {
  truc_co_dan: 1,
  ngung_nguyen_dan: 2,
  hoa_anh_dan: 3,
  hoa_than_dan: 4,
};

/** Canonical breakthrough pill template IDs from `assets/data/items_recipes.json`. */
export const BREAKTHROUGH_PILL_IDS: ReadonlySet<string> = new Set(
  Object.keys(BREAKTHROUGH_PILL_TARGET_REALM),
);

export interface SuppressedHealSource {
  readonly id: string;
  readonly label: string;
  readonly category: "art" | "pill" | "stat" | "trait" | "gear" | "abode";
  readonly detail: string;
}

/** One attempt as the result hall shows it. `waves` is empty when no tribulation was fought. */
export interface TribulationResultPayload {
  readonly survived: boolean;
  readonly fatal: boolean;
  readonly is_ascension: boolean;
  readonly wave_count: number;
  readonly waves_cleared: number;
  readonly waves: readonly TribulationWaveResultDto[];
}

export type ExtendedCharacterHpView = CharacterView & {
  readonly hp_cur?: number | null;
  readonly hp_max?: number | null;
  readonly vitality?: number | null;
};

function inferPillTargetRealmIndex(
  item: Pick<ItemCardDto, "template_id" | "name"> & { readonly target_realm_index?: number | null },
): number | null {
  if (typeof item.target_realm_index === "number" && Number.isFinite(item.target_realm_index)) {
    return Math.trunc(item.target_realm_index);
  }
  const tpl = (item.template_id ?? "").trim().toLowerCase();
  if (tpl in BREAKTHROUGH_PILL_TARGET_REALM) {
    return BREAKTHROUGH_PILL_TARGET_REALM[tpl] ?? null;
  }
  const nm = item.name.toLowerCase();
  if (nm.includes("trúc cơ đan")) return 1;
  if (nm.includes("ngưng nguyên đan")) return 2;
  if (nm.includes("hóa anh đan")) return 3;
  if (nm.includes("hóa thần đan")) return 4;
  return null;
}

/**
 * Filters an inventory pill list down to actual realm breakthrough pills (`RC8B-P3-04`, `RC15-8B-P1-07`).
 */
export function filterBreakthroughPills(
  items: readonly (ItemCardDto & { readonly target_realm_index?: number | null })[],
  targetRealmIndex?: number | null,
): readonly ItemCardDto[] {
  const wantRealm =
    typeof targetRealmIndex === "number" && Number.isFinite(targetRealmIndex)
      ? Math.trunc(targetRealmIndex)
      : null;
  return items.filter((it) => {
    if (
      Boolean(it.reserved) ||
      Boolean(it.consigned) ||
      Boolean(it.lost) ||
      (typeof it.qty === "number" && it.qty <= 0)
    ) {
      return false;
    }
    const pillRealm = inferPillTargetRealmIndex(it);
    if (pillRealm === null) return false;
    if (wantRealm !== null && pillRealm !== wantRealm) return false;
    return true;
  });
}

/** Builds the canonical `attempt_breakthrough` command with Cap #23 `burn_life` & `confirm_bare` (`IC-W16-M1-01`). */
export function buildAttemptBreakthroughCommand(
  pillItemId: string,
  useTalisman: boolean,
  burnLife: boolean,
  confirmBare = false,
): Extract<Command, { readonly kind: "attempt_breakthrough" }> {
  const cleanPill = pillItemId.trim();
  return {
    kind: "attempt_breakthrough",
    pill_item_id: cleanPill.length > 0 ? cleanPill : null,
    use_talisman: useTalisman,
    burn_life: burnLife ? true : null,
    confirm_bare: confirmBare ? true : null,
  };
}

/** Computes usable `Phá Cảnh Phù` stack count (`RC608-P1-32`, `IC-X05`). */
export function resolvePhaCanhCount(
  view: Pick<TribulationDetailView, "pha_canh_count"> | null,
  talismans: readonly TalismanItemDto[],
): number {
  if (view !== null && typeof view.pha_canh_count === "number" && Number.isFinite(view.pha_canh_count)) {
    return Math.max(0, Math.trunc(view.pha_canh_count));
  }
  return talismans
    .filter(
      (t) =>
        !t.is_phu_bao &&
        !t.reserved &&
        !t.consigned &&
        t.charges > 0 &&
        (t.template_id ?? "").trim().toLowerCase() === "pha_canh",
    )
    .reduce((sum, t) => sum + Math.max(1, Math.trunc(t.qty)), 0);
}

/** Pure check: Phá Cảnh Phù requires both an owned talisman AND at least one breakthrough pill (`RC608-P1-32`). */
export function canUseTribulationTalisman(phaCanhCount: number, breakthroughPillCount: number): boolean {
  return phaCanhCount > 0 && breakthroughPillCount > 0;
}

function clampPct(v: number): number {
  return Math.max(0, Math.min(100, Math.round(v)));
}

/**
 * Resolves actual pre-breakthrough Starting Vitality % (`[0, 100]`) from HP ratio / `vitality`.
 * CRITICAL v1 parity fix: NEVER derives vitality from `100 - charData.dan_doc` (pill toxicity).
 */
export function resolveStartingVitalityPct(
  data: TribulationDetailView | null,
  charData: ExtendedCharacterHpView | null,
): number {
  if (data !== null) {
    if (typeof data.vitality === "number" && Number.isFinite(data.vitality)) {
      return clampPct(data.vitality <= 1.0 ? data.vitality * 100 : data.vitality);
    }
    if (
      typeof data.hp_cur === "number" &&
      typeof data.hp_max === "number" &&
      Number.isFinite(data.hp_cur) &&
      Number.isFinite(data.hp_max) &&
      data.hp_max > 0
    ) {
      return clampPct((data.hp_cur / data.hp_max) * 100);
    }
  }
  if (charData !== null) {
    if (typeof charData.vitality === "number" && Number.isFinite(charData.vitality)) {
      return clampPct(charData.vitality <= 1.0 ? charData.vitality * 100 : charData.vitality);
    }
    if (
      typeof charData.hp_cur === "number" &&
      typeof charData.hp_max === "number" &&
      Number.isFinite(charData.hp_cur) &&
      Number.isFinite(charData.hp_max) &&
      charData.hp_max > 0
    ) {
      return clampPct((charData.hp_cur / charData.hp_max) * 100);
    }
    const statMap = new Map<string, number>();
    for (const s of charData.stats ?? []) {
      statMap.set(s.key.trim().toLowerCase(), s.total);
    }
    const vitStat = statMap.get("vitality") ?? statMap.get("hp_ratio");
    if (vitStat !== undefined && Number.isFinite(vitStat)) {
      return clampPct(vitStat <= 1.0 ? vitStat * 100 : vitStat);
    }
    const hpCurStat = statMap.get("hp_cur") ?? statMap.get("health_cur");
    const hpMaxStat = statMap.get("hp_max") ?? statMap.get("health_max") ?? statMap.get("hp");
    if (
      hpCurStat !== undefined &&
      hpMaxStat !== undefined &&
      Number.isFinite(hpCurStat) &&
      Number.isFinite(hpMaxStat) &&
      hpMaxStat > 0
    ) {
      return clampPct((hpCurStat / hpMaxStat) * 100);
    }
  }
  return 100;
}

const HEAL_HINT_RE = /(?:heal|regen|rejuvenat|recovery|mending|vital|hoi_phuc|hồi phục|dưỡng sinh|tái tạo|lifesteal|leech)/i;

function normalizeSuppressedCategory(raw: string | undefined): SuppressedHealSource["category"] {
  const k = (raw ?? "").trim().toLowerCase();
  if (k === "pill" || k === "consumable" || k === "combat_belt") return "pill";
  if (k === "trait") return "trait";
  if (k === "gear" || k === "item" || k === "artifact") return "gear";
  if (k === "abode" || k === "sanctuary") return "abode";
  if (k === "stat" || k === "modifier") return "stat";
  return "art";
}

/**
 * Collects every healing source suppressed under Heavenly Tribulation's `no_heal` rule.
 * The server's localized `suppressed_heal_sources` is the whole answer when sent; the local audit of
 * `charData` arts, stats, traits and gear only stands in for a payload without it.
 */
export function collectSuppressedHealSources(
  data: TribulationDetailView | null,
  charData: CharacterView | null,
): readonly SuppressedHealSource[] {
  const out: SuppressedHealSource[] = [];
  const seen = new Set<string>();
  const push = (src: SuppressedHealSource): void => {
    if (seen.has(src.id)) return;
    seen.add(src.id);
    out.push(src);
  };

  for (const raw of data?.suppressed_heal_sources ?? []) {
    const id = (raw.id ?? raw.label ?? "").trim();
    if (!id) continue;
    push({
      id,
      label: raw.label?.trim() || id,
      category: normalizeSuppressedCategory(raw.category),
      detail: raw.detail?.trim() || "Blocked during Heavenly Tribulation waves under the no-heal rule.",
    });
  }

  if (charData !== null && !Array.isArray(data?.suppressed_heal_sources)) {
    for (const art of charData.plain_arts ?? []) {
      if (HEAL_HINT_RE.test(`${art.art_id} ${art.name}`)) {
        push({
          id: `art:${art.art_id}`,
          label: art.name,
          category: "art",
          detail: "Active healing combat art — its HP restore is suppressed during Heavenly Tribulation waves.",
        });
      }
    }
    for (const stat of charData.stats ?? []) {
      const k = stat.key.trim().toLowerCase();
      if ((k === "healing_pct" || k === "regen_pct" || k === "lifesteal_pct" || k === "hp_regen") && stat.total > 0) {
        push({
          id: `stat:${k}`,
          label: `${stat.label} (+${Math.round(stat.total)}${stat.unit === "pct" ? "%" : ""})`,
          category: "stat",
          detail: "Passive healing / regeneration bonus has no effect while the tribulation no-heal rule is active.",
        });
      }
    }
    for (const tr of charData.traits ?? []) {
      if (HEAL_HINT_RE.test(`${tr.id} ${tr.name} ${tr.category}`)) {
        push({
          id: `trait:${tr.id}`,
          label: tr.name,
          category: "trait",
          detail: "Trait healing component is suppressed during Heavenly Tribulation.",
        });
      }
    }
    for (const eq of charData.gear ?? []) {
      if (eq.item_name && HEAL_HINT_RE.test(eq.item_name)) {
        push({
          id: `gear:${eq.item_id ?? eq.slot}`,
          label: eq.item_name,
          category: "gear",
          detail: "Equipped item healing effect is suppressed while fighting tribulation waves.",
        });
      }
    }
  }
  return out;
}

export interface TribulationPavilionRow {
  readonly label: string;
  readonly feeLt: number;
  readonly affordable: boolean;
  readonly backlashCutPct: number;
}

export interface TribulationProtectorRow {
  readonly name: string;
  readonly tuViCutPct: number;
  readonly tamMaCutPct: number;
}

export interface TribulationOddsDetails {
  /** Server breakthrough quote for the current choices; null at the peak realm and once the step is cleared. */
  readonly quote: BreakthroughQuoteView | null;
  /** Chance shown on the gauge: the quoted breakthrough, or the server's survival estimate at the peak realm. */
  readonly effectiveChancePct: number | null;
  /** Chance over both tries with burn life armed; null when it is off or not quoted. */
  readonly burnLifeCombinedPct: number | null;
  /** Server forecast of living through the roll and every wave; null when no tribulation follows. */
  readonly survivalPct: number | null;
  readonly pavilion: TribulationPavilionRow | null;
  readonly protector: TribulationProtectorRow | null;
  readonly breakdownLines: readonly string[];
}

/**
 * Reads the odds rows out of the server payloads (`T-024`). The Phá Cảnh talisman is already inside
 * `chance_with_talisman_pct` and `survival_estimate`, so nothing is added for it here.
 */
export function computeTribulationOddsDetails(
  data: TribulationDetailView,
  charData: CharacterView | null,
  opts: { readonly useTalisman: boolean; readonly burnLife: boolean; readonly lang: UiLang },
): TribulationOddsDetails {
  const { lang } = opts;
  const wireQuote = data.pending || data.is_peak_realm === true ? null : (charData?.breakthrough_quote ?? null);
  const quote = wireQuote === null ? null : readBreakthroughQuote(wireQuote, opts);
  const estimatePct = Math.max(0, Math.min(100, data.survival_estimate * 100));
  const survivalPct = !data.pending && data.strike_waves > 0 ? estimatePct : null;
  const effectiveChancePct = data.pending ? null : (quote?.chancePct ?? estimatePct);
  const burnLifeCombinedPct = quote !== null && quote.burnLifeArmed ? quote.combinedPct : null;

  const pavilion = typeof data.pavilion_label === "string"
    ? {
        label: data.pavilion_label,
        feeLt: Math.max(0, data.pavilion_fee_lt ?? 0),
        affordable: data.pavilion_affordable === true,
        backlashCutPct: multToCutPct(data.pavilion_backlash_mult ?? 1),
      }
    : null;
  const protector = typeof data.protector_name === "string"
    ? {
        name: data.protector_name,
        tuViCutPct: multToCutPct(data.protector_tu_vi_loss_mult ?? 1),
        tamMaCutPct: multToCutPct(data.protector_tam_ma_gain_mult ?? 1),
      }
    : null;

  const breakdownLines: string[] = [];
  if (wireQuote !== null && quote !== null) {
    breakdownLines.push(formatQuoteOddsLine(quote, lang));
    const extras = formatNum(wireQuote.effective_extras_pp, 1, lang);
    breakdownLines.push(uiText(lang, `Bonuses counted: +${extras} pp`, `Trợ lực được tính: +${extras} điểm %`, `计入加成：+${extras} 个百分点`));
    if (quote.talismanApplied) {
      const pp = formatNum(quote.talismanPp, 1, lang);
      breakdownLines.push(uiText(lang, `Phá Cảnh Phù: +${pp} pp (included)`, `Phá Cảnh Phù: +${pp} điểm % (đã tính)`, `破境符：+${pp} 个百分点（已计入）`));
    }
    if (wireQuote.cap22_active) breakdownLines.push(formatLastRadianceLine(wireQuote, lang));
    breakdownLines.push(formatQuoteFailLine(quote, lang));
  }
  if (survivalPct !== null) {
    const pct = formatNum(survivalPct, 1, lang);
    breakdownLines.push(uiText(lang, `Survival forecast over ${data.strike_waves} waves: ~${pct}%`, `Dự báo sống sót qua ${data.strike_waves} đợt: ~${pct}%`, `${data.strike_waves} 波生还预估：约 ${pct}%`));
  }
  return { quote, effectiveChancePct, burnLifeCombinedPct, survivalPct, pavilion, protector, breakdownLines };
}

export type TribulationOutcome = "success" | "fatal" | "failed";

/**
 * Builds the result hall from the `tribulation_detail` read AFTER the attempt. Waves come only from
 * the server's `result_waves`; when the attempt ended before the tribulation there are none.
 */
export function buildTribulationResultPayload(
  data: TribulationDetailView | null,
  outcome: TribulationOutcome,
  isAscension: boolean,
): TribulationResultPayload {
  const fought = data !== null && (outcome === "success" ? data.last_survived === true : outcome === "fatal" && data.last_fatal === true);
  const waves = fought ? (data.result_waves ?? []) : [];
  return {
    survived: outcome === "success",
    fatal: outcome === "fatal",
    is_ascension: isAscension,
    wave_count: waves.length === 0 ? 0 : Math.max(data?.strike_waves ?? 0, waves.length),
    waves_cleared: waves.filter((w) => w.cleared).length,
    waves,
  };
}

/**
 * Rebuilds the result hall from the last tribulation the server still holds, for a screen that opens
 * after the attempt (`RC-W4BCL02-03`). Null when no fought tribulation belongs to the current step; the
 * server drops the waves itself once the reward is claimed and the next realm begins.
 */
export function hydrateTribulationResultPayload(data: TribulationDetailView | null): TribulationResultPayload | null {
  if (data === null || !Array.isArray(data.result_waves) || data.result_waves.length === 0) return null;
  if (data.last_fatal !== true && data.last_survived !== true) return null;
  const isAscension = data.is_peak_realm === true || data.result_waves.some((w) => w.is_climax === true);
  return buildTribulationResultPayload(data, data.last_fatal === true ? "fatal" : "success", isAscension);
}

/** Death and ascension both end this life. */
export function endsThisLife(result: TribulationResultPayload | null): boolean {
  return result !== null && (result.fatal || (result.survived && result.is_ascension));
}
