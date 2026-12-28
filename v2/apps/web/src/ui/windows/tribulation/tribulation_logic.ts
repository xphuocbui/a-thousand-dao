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
} from "@ttd/bridge-types";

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

export interface TribulationWaveResultDto {
  readonly wave: number;
  readonly boss_id: string;
  readonly boss_name: string;
  readonly phase?: number;
  readonly cleared: boolean;
  readonly ending: string;
  readonly seconds: number;
  readonly hp_end: number;
  readonly hp_max: number;
  readonly qi_end: number;
  readonly qi_max: number;
  readonly deciding_layer?: number;
  readonly main_kind?: string;
  readonly m_eff?: number;
  readonly m_capped?: boolean;
  readonly run_pb_charges?: number;
  readonly max_pb_charges?: number;
  readonly run_remaining?: Readonly<Record<string, number>>;
  readonly is_climax?: boolean;
  readonly replay_fight_id?: string | null;
}

export interface TribulationResultPayload {
  readonly survived: boolean;
  readonly fatal: boolean;
  readonly is_ascension: boolean;
  readonly wave_count: number;
  readonly waves_cleared: number;
  readonly waves: readonly TribulationWaveResultDto[];
  readonly notes: readonly string[];
  readonly summary: string;
}

/** Forward-compatible extended fields for `TribulationDetailView`. */
export type ExtendedTribulationDetailView = Omit<
  TribulationDetailView,
  "suppressed_heal_sources" | "place_tags"
> & {
  readonly vitality?: number | null;
  readonly hp_cur?: number | null;
  readonly hp_max?: number | null;
  readonly suppressed_heal_sources?: readonly {
    readonly id?: string;
    readonly label?: string;
    readonly category?: string;
    readonly detail?: string | null;
  }[] | null;
  readonly rest_pulses?: number | null;
  readonly base_rest_pulses?: number | null;
  readonly bonus_rest_pulses?: number | null;
  readonly pavilion_label?: string | null;
  readonly pavilion_fee_lt?: number | null;
  readonly pavilion_affordable?: boolean | null;
  readonly pavilion_backlash_mult?: number | null;
  readonly protector_name?: string | null;
  readonly protector_tu_vi_loss_mult?: number | null;
  readonly protector_tam_ma_gain_mult?: number | null;
  readonly backlash_after_fail?: number | null;
  readonly projected_fail_tam_ma?: number | null;
  readonly projected_fail_tam_ma_gain?: number | null;
  readonly burn_life_combined_chance?: number | null;
  readonly breakthrough_breakdown?: readonly { readonly label: string; readonly delta: string }[] | null;
  readonly place_tags?: readonly string[] | null;
  readonly sanctuary_prep_mult?: number | null;
  readonly sanctuary_fee_lt?: number | null;
  readonly sanctuary_affordable?: boolean | null;
  readonly result_waves?: readonly TribulationWaveResultDto[] | null;
};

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
  data: ExtendedTribulationDetailView | null,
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
 * Uses backend `suppressed_heal_sources` when present and audits local `charData` arts/stats/traits/gear.
 */
export function collectSuppressedHealSources(
  data: ExtendedTribulationDetailView | null,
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

  if (charData !== null) {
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

export interface TribulationOddsDetails {
  readonly baseChancePct: number;
  readonly effectiveChancePct: number;
  readonly burnLifeCombinedPct: number;
  readonly pavilionAvailable: boolean;
  readonly pavilionLabel: string;
  readonly pavilionFeeLt: number;
  readonly pavilionAffordable: boolean;
  readonly pavilionBacklashReducePct: number;
  readonly protectorName: string | null;
  readonly protectorTuViSavePct: number;
  readonly protectorTamMaSavePct: number;
  readonly backlashAfterFailPct: number;
  readonly projectedFailTamMaGain: number;
  readonly projectedFailTamMa: number;
  readonly breakdownLines: readonly string[];
}

/** Computes structured odds breakdown, Pavilion, Protector, and post-fail Heart Demon risk details. */
export function computeTribulationOddsDetails(
  data: ExtendedTribulationDetailView,
  charData: CharacterView | null,
  opts: {
    readonly useTalisman: boolean;
    readonly burnLife: boolean;
    readonly abodeArrayLevel?: number;
    readonly abodeGrade?: number;
  },
): TribulationOddsDetails {
  const baseFrac = Math.max(0, Math.min(1, data.survival_estimate));
  const baseChancePct = Number((baseFrac * 100).toFixed(1));
  const talBonusPct = opts.useTalisman ? 5 : 0;
  const effFrac = Math.max(0, Math.min(0.99, baseFrac + talBonusPct / 100));
  const effectiveChancePct = Number((effFrac * 100).toFixed(1));
  const rawCombined =
    typeof data.burn_life_combined_chance === "number" && Number.isFinite(data.burn_life_combined_chance)
      ? data.burn_life_combined_chance
      : 1 - (1 - effFrac) * (1 - effFrac);
  const burnLifeCombinedPct = Number((Math.max(effFrac, Math.min(0.995, rawCombined)) * 100).toFixed(1));

  const abodeGrade = opts.abodeGrade ?? 0;
  const pavilionAvailable = Boolean(data.pavilion_label) || abodeGrade >= 2 || (opts.abodeArrayLevel ?? 0) > 0;
  const pavilionLabel = data.pavilion_label ?? "Tĩnh Thất";
  const pavilionFeeLt = typeof data.pavilion_fee_lt === "number" ? Math.max(0, Math.round(data.pavilion_fee_lt)) : 0;
  const pavilionAffordable =
    typeof data.pavilion_affordable === "boolean"
      ? data.pavilion_affordable
      : (charData?.balance_lt ?? 0) >= pavilionFeeLt;
  const pavilionBacklashReducePct =
    typeof data.pavilion_backlash_mult === "number"
      ? Math.max(0, Math.round((1 - data.pavilion_backlash_mult) * 100))
      : pavilionAvailable
        ? 25
        : 0;

  const coResidingTie = charData?.ties.find((t) =>
    t.relation.toLowerCase().includes("dao_lu") ||
    t.relation.toLowerCase().includes("master") ||
    t.relation.toLowerCase().includes("sworn"),
  );
  const protectorName = data.protector_name ?? (charData?.co_residing && coResidingTie ? coResidingTie.target_name : null);
  const protectorTuViSavePct =
    typeof data.protector_tu_vi_loss_mult === "number"
      ? Math.max(0, Math.round((1 - data.protector_tu_vi_loss_mult) * 100))
      : protectorName !== null
        ? 35
        : 0;
  const protectorTamMaSavePct =
    typeof data.protector_tam_ma_gain_mult === "number"
      ? Math.max(0, Math.round((1 - data.protector_tam_ma_gain_mult) * 100))
      : protectorName !== null
        ? 30
        : 0;

  const curTamMa = Math.max(0, Math.round(charData?.tam_ma ?? 0));
  const rawGain =
    typeof data.projected_fail_tam_ma_gain === "number"
      ? Math.round(data.projected_fail_tam_ma_gain)
      : Math.max(5, Math.round((12 + data.target_realm_index * 5) * (1 - pavilionBacklashReducePct / 100) * (1 - protectorTamMaSavePct / 100)));
  const projectedFailTamMa =
    typeof data.projected_fail_tam_ma === "number" ? Math.round(data.projected_fail_tam_ma) : curTamMa + rawGain;
  const backlashAfterFailPct =
    typeof data.backlash_after_fail === "number"
      ? Math.round(data.backlash_after_fail)
      : Math.min(95, Math.max(10, Math.round((1 - effFrac) * 100)));

  const breakdownLines: string[] = [];
  if (data.breakthrough_breakdown && data.breakthrough_breakdown.length > 0) {
    for (const step of data.breakthrough_breakdown) {
      breakdownLines.push(`${step.label}: ${step.delta}`);
    }
  } else {
    breakdownLines.push(`Base breakthrough forecast: ${baseChancePct.toFixed(1)}%`);
    if (talBonusPct > 0) breakdownLines.push(`Phá Cảnh Phù active: +${talBonusPct}.0%`);
    if (charData !== null && charData.tam_ma > 0) {
      breakdownLines.push(`Heart Demon load (Tâm Ma): ${Math.round(charData.tam_ma)}`);
    }
    if (opts.burnLife && data.burn_life_available) {
      breakdownLines.push(`Burn-Life Retry (Cap #23): ${effectiveChancePct.toFixed(1)}% → ${burnLifeCombinedPct.toFixed(1)}%`);
    }
  }

  return {
    baseChancePct,
    effectiveChancePct,
    burnLifeCombinedPct,
    pavilionAvailable,
    pavilionLabel,
    pavilionFeeLt,
    pavilionAffordable,
    pavilionBacklashReducePct,
    protectorName,
    protectorTuViSavePct,
    protectorTamMaSavePct,
    backlashAfterFailPct,
    projectedFailTamMaGain: rawGain,
    projectedFailTamMa,
    breakdownLines,
  };
}

/** Synthesizes wave-by-wave results from backend `result_waves` or command outcome. */
export function buildTribulationResultPayload(
  data: ExtendedTribulationDetailView,
  outcome: "success" | "fatal" | "failed",
  message: string,
  isAscension: boolean,
  hpMaxHint: number,
  qiMaxHint: number,
  phuBaoCharges: number,
  phuBaoMax: number,
): TribulationResultPayload {
  const survived = outcome === "success";
  const fatal = outcome === "fatal";
  if (Array.isArray(data.result_waves) && data.result_waves.length > 0) {
    const cleared = data.result_waves.filter((w) => w.cleared).length;
    return {
      survived,
      fatal,
      is_ascension: isAscension,
      wave_count: Math.max(data.strike_waves, data.result_waves.length),
      waves_cleared: cleared,
      waves: data.result_waves,
      notes: message.trim().length > 0 ? [message] : [],
      summary: message,
    };
  }
  const waveCount = Math.max(1, isAscension ? Math.max(4, data.strike_waves) : data.strike_waves);
  const clearedCount = survived ? waveCount : Math.max(0, waveCount - 1);
  const hpMax = Math.max(100, Math.round(hpMaxHint));
  const qiMax = Math.max(50, Math.round(qiMaxHint));
  const waves: TribulationWaveResultDto[] = [];
  for (let i = 0; i < waveCount; i += 1) {
    const k = i + 1;
    const isLast = k === waveCount;
    const cleared = survived || k <= clearedCount;
    const hpShare = cleared ? Math.max(0.18, 0.88 - i * 0.16) : 0;
    const qiShare = cleared ? Math.max(0.22, 0.82 - i * 0.14) : 0.08;
    waves.push({
      wave: k,
      boss_id: data.boss_id ?? "",
      boss_name: data.boss_name || `Tribulation Strike ${k}`,
      phase: isLast && waveCount >= 2 ? 2 : 1,
      cleared,
      ending: cleared ? "victory" : fatal ? "ko" : "failed",
      seconds: Number((9.5 + i * 3.2).toFixed(1)),
      hp_end: Math.round(hpMax * hpShare),
      hp_max: hpMax,
      qi_end: Math.round(qiMax * qiShare),
      qi_max: qiMax,
      deciding_layer: cleared ? 1 : 3,
      main_kind: isAscension && isLast ? "heavenly_gate" : "thunder",
      m_eff: Number((1.0 + i * 0.15).toFixed(2)),
      m_capped: false,
      ...(phuBaoMax > 0
        ? {
            run_pb_charges: Math.max(0, phuBaoCharges - (isLast ? 1 : 0)),
            max_pb_charges: phuBaoMax,
          }
        : {}),
      is_climax: isAscension && isLast,
      replay_fight_id: data.replay_fight_id,
    });
  }
  return {
    survived,
    fatal,
    is_ascension: isAscension,
    wave_count: waveCount,
    waves_cleared: clearedCount,
    waves,
    notes: message.trim().length > 0 ? [message] : [],
    summary: message,
  };
}
