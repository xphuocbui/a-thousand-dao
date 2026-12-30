/**
 * Pure Arena Benchmark tier-mode helpers, per-tier Baseline store (previous / pinned),
 * and signed `Δ Win%` & `Δ Duration` diff computations for `T-039`.
 *
 * Strictly zero React, zero DOM, zero raw color literals, zero unsafe casts, LF only.
 */

import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { registerWorldModuleCacheClearer } from "../../hud/world_cache_registry.js";
import type {
  BenchmarkTierMode,
  DaoBenchmarkBucket,
  DaoBenchmarkLadderStep,
  DaoBenchmarkResult,
} from "./dao_logic.js";

export const BENCHMARK_LADDER_SAMPLE_COUNT = 12;

export interface DaoBenchmarkBaseline {
  readonly tierMode: BenchmarkTierMode;
  readonly pinned: boolean;
  readonly result: DaoBenchmarkResult;
  readonly buildHash: string;
  readonly recordedAtMs: number;
}

export interface DaoBenchmarkDelta {
  readonly winPctDelta: number;
  readonly durationSecDelta: number;
  readonly scorePctDelta: number;
}

export function defaultSamplesForTierMode(mode: BenchmarkTierMode): number {
  return mode === "ladder" ? BENCHMARK_LADDER_SAMPLE_COUNT : 24;
}

const baselineStore = new Map<string, DaoBenchmarkBaseline>();
const lastRunStore = new Map<string, DaoBenchmarkResult>();

function baselineKey(personId: string, tierMode: BenchmarkTierMode): string {
  return `${personId.trim() || "_player"}|${tierMode}`;
}

export function clearAllBenchmarkBaselines(): void {
  baselineStore.clear();
  lastRunStore.clear();
}
registerWorldModuleCacheClearer(clearAllBenchmarkBaselines);

export function getLastBenchmarkRun(
  personId: string,
  tierMode: BenchmarkTierMode,
): DaoBenchmarkResult | null {
  return lastRunStore.get(baselineKey(personId, tierMode)) ?? null;
}

export function getBenchmarkBaseline(
  personId: string,
  tierMode: BenchmarkTierMode,
): DaoBenchmarkBaseline | null {
  return baselineStore.get(baselineKey(personId, tierMode)) ?? null;
}

export function setBenchmarkBaseline(
  personId: string,
  tierMode: BenchmarkTierMode,
  baseline: DaoBenchmarkBaseline | null,
): void {
  const key = baselineKey(personId, tierMode);
  if (baseline === null) baselineStore.delete(key);
  else baselineStore.set(key, baseline);
}

/**
 * Promotes `prevResult` (or the per-`(personId, tierMode)` stored last run) into an automatic
 * "Previous Run" baseline unless a pinned baseline already occupies this slot.
 */
export function recordBenchmarkRunBaseline(
  personId: string,
  prevResult: DaoBenchmarkResult | null,
  nextResult: DaoBenchmarkResult,
  tierMode: BenchmarkTierMode,
): DaoBenchmarkBaseline | null {
  const key = baselineKey(personId, tierMode);
  const effectivePrev = prevResult ?? lastRunStore.get(key) ?? null;
  if (nextResult.ok && (nextResult.tierMode ?? "peer") === tierMode) {
    lastRunStore.set(key, nextResult);
  }
  const existing = getBenchmarkBaseline(personId, tierMode);
  if (existing?.pinned === true) return existing;
  if (
    effectivePrev !== null &&
    effectivePrev.ok &&
    (effectivePrev.tierMode ?? "peer") === tierMode &&
    nextResult.ok
  ) {
    const promoted: DaoBenchmarkBaseline = {
      tierMode,
      pinned: false,
      result: effectivePrev,
      buildHash: effectivePrev.buildHash ?? "",
      recordedAtMs: Date.now(),
    };
    setBenchmarkBaseline(personId, tierMode, promoted);
    return promoted;
  }
  return existing;
}

export function pinBenchmarkBaseline(
  personId: string,
  result: DaoBenchmarkResult,
  tierMode: BenchmarkTierMode,
): DaoBenchmarkBaseline {
  const entry: DaoBenchmarkBaseline = {
    tierMode,
    pinned: true,
    result,
    buildHash: result.buildHash ?? "",
    recordedAtMs: Date.now(),
  };
  setBenchmarkBaseline(personId, tierMode, entry);
  return entry;
}

export function clearBenchmarkBaseline(personId: string, tierMode: BenchmarkTierMode): void {
  setBenchmarkBaseline(personId, tierMode, null);
}

/** Computes signed `Δ Win%`, `Δ Duration (s)`, and `Δ Score%` (`current - baseline`). */
export function computeBucketDelta(
  current: DaoBenchmarkBucket,
  baseline: DaoBenchmarkBucket,
): DaoBenchmarkDelta {
  const round1 = (v: number): number => {
    const r = Math.round(v * 10) / 10;
    return Object.is(r, -0) ? 0 : r;
  };
  return {
    winPctDelta: round1(current.winPct - baseline.winPct),
    durationSecDelta: round1(current.medianSec - baseline.medianSec),
    scorePctDelta: round1(current.scorePct - baseline.scorePct),
  };
}

/** Resolves signed bucket delta when both `current` and `baseline` share the same tier mode. */
export function resolveResultBucketDelta(
  current: DaoBenchmarkResult | null,
  baseline: DaoBenchmarkBaseline | null,
  key: "typical" | "topEnd" | "overall",
): DaoBenchmarkDelta | null {
  if (current === null || !current.ok || baseline === null || !baseline.result.ok) return null;
  if ((current.tierMode ?? "peer") !== baseline.tierMode) return null;
  const curBucket = current[key] ?? null;
  const baseBucket = baseline.result[key] ?? null;
  if (curBucket === null || baseBucket === null) return null;
  return computeBucketDelta(curBucket, baseBucket);
}

/** Resolves signed per-rung Typical & Top-End deltas for a 5-realm ladder step. */
export function resolveLadderStepDelta(
  currentStep: DaoBenchmarkLadderStep,
  baseline: DaoBenchmarkBaseline | null,
): { readonly typical: DaoBenchmarkDelta; readonly topEnd: DaoBenchmarkDelta } | null {
  if (baseline === null || !baseline.result.ok || baseline.tierMode !== "ladder") return null;
  const baseStep = baseline.result.ladderSteps?.find((s) => s.realmIndex === currentStep.realmIndex);
  if (baseStep === undefined) return null;
  return {
    typical: computeBucketDelta(currentStep.typical, baseStep.typical),
    topEnd: computeBucketDelta(currentStep.topEnd, baseStep.topEnd),
  };
}

/** Formats signed percentage-point delta (`+6.2%`, `-3.5%`, `0.0%`). */
export function formatSignedPctDelta(delta: number): string {
  const safe = Number.isFinite(delta) ? delta : 0;
  const prefix = safe > 0.05 ? "+" : "";
  return `${prefix}${safe.toFixed(1)}%`;
}

/** Formats signed duration delta in seconds (`-1.4s`, `+2.1s`, `0.0s`). */
export function formatSignedSecDelta(delta: number): string {
  const safe = Number.isFinite(delta) ? delta : 0;
  const prefix = safe > 0.05 ? "+" : "";
  return `${prefix}${safe.toFixed(1)}s`;
}

/** Localizes server benchmark refusal codes cleanly for EN/VI/ZH. */
export function formatBenchmarkErrorMessage(
  reason: string | null | undefined,
  locale: SupportedUiLocale,
): string {
  const clean = (reason ?? "").trim();
  if (clean === "max_realm_no_plus_one") {
    return trUiText(
      locale,
      "Already at maximum realm — +1 Realm benchmark is unavailable.",
      "Đã ở cảnh giới tối đa — không có bậc đánh giá +1 Cảnh Giới.",
      "已达最高境界——无法运行 +1 境界评测。",
    );
  }
  if (clean === "missing_reference_fighters") {
    return trUiText(
      locale,
      "Reference opponents for this tier are unavailable.",
      "Thiếu đối thủ mẫu cho bậc đánh giá này.",
      "当前档位缺少参照对手数据。",
    );
  }
  return clean.length > 0
    ? clean
    : trUiText(
        locale,
        "Benchmark unavailable for the current build.",
        "Không thể chạy đánh giá cho hiện trạng.",
        "当前构筑无法运行评测。",
      );
}
