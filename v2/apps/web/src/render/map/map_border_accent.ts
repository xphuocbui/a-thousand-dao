/**
 * Pure per-province analytical border accent texture encoder (`1024x1` RGBA, sRGB bytes).
 *
 * Ports v1 `map_screen.gd` province accent outlines (`_build_economy_trade_lens` shortage crimson
 * and peak-hub gold; `_build_qi_danger_lens` high-danger crimson and warning-danger orange)
 * with zero extra geometry and zero raw hex or CSS color function literals.
 */

import type { MapProvinceCell } from "@ttd/bridge-types";
import { PALETTE_TEX_WIDTH, normalizeLensId, type MapLensId, type RgbNorm } from "./map_palettes.js";

export interface BorderAccentEntry {
  readonly rgb: RgbNorm;
  readonly alpha: number;
}

const SHORTAGE_CRIMSON: RgbNorm = [0.788, 0.227, 0.169];
const SHORTAGE_CRIMSON_CB: RgbNorm = [0.835, 0.369, 0.000];
const PEAK_GOLD: RgbNorm = [0.898, 0.729, 0.255];
const PEAK_GOLD_CB: RgbNorm = [0.941, 0.894, 0.259];

const DANGER_HIGH_CRIMSON: RgbNorm = [0.651, 0.149, 0.149];
const DANGER_HIGH_CRIMSON_CB: RgbNorm = [0.835, 0.369, 0.000];
const DANGER_WARN_ORANGE: RgbNorm = [0.831, 0.482, 0.165];
const DANGER_WARN_ORANGE_CB: RgbNorm = [0.902, 0.624, 0.000];

export const TRADE_SHORTAGE_NORM = 0.14;
export const TRADE_PEAK_NORM = 0.86;
/** Matches v1 `map_screen.gd:6370-6374` on fixed `/ 10.0` danger tiers: tier 3 = 0.30, tier 4+ = 0.40+. */
export const DANGER_HIGH_NORM = 0.395;
export const DANGER_WARN_NORM = 0.295;
/** Maximum fraction of continent provinces allowed to receive crimson or peak accent outlines (`LP-03` P2: `< 10%`). */
export const MAX_BORDER_ACCENT_FRAC = 0.08;
export const MIN_SPARSITY_PROVINCE_COUNT = 20;

interface BorderAccentSparsityBounds {
  readonly shortageStrictLt: number | null;
  readonly peakStrictGt: number | null;
  readonly dangerHighStrictGt: number | null;
  readonly dangerWarnStrictGt: number | null;
}

function computeSparsityBounds(
  provinces: readonly MapProvinceCell[],
  lens: MapLensId,
  majorTradeHubProvIds?: ReadonlySet<number>,
): BorderAccentSparsityBounds | null {
  const n = provinces.length;
  if (n < MIN_SPARSITY_PROVINCE_COUNT) return null;
  const maxAccent = Math.max(1, Math.floor(n * MAX_BORDER_ACCENT_FRAC));
  const maxWarnTotal = Math.max(1, Math.floor(n * 0.1));
  const vals: number[] = [];
  let shortageCount = 0;
  let peakCount = 0;
  let highCount = 0;
  let warnTotalCount = 0;
  for (let i = 0; i < n; i += 1) {
    const cell = provinces[i];
    if (cell === undefined) continue;
    const m = Math.min(1, Math.max(0, cell.metric_norm));
    vals.push(m);
    if (lens === "trade_routes") {
      if (m <= TRADE_SHORTAGE_NORM) shortageCount += 1;
      else if (m >= TRADE_PEAK_NORM && !(majorTradeHubProvIds?.has(cell.id) ?? false)) peakCount += 1;
    } else if (lens === "danger_beasts") {
      if (m >= DANGER_HIGH_NORM) highCount += 1;
      if (m >= DANGER_WARN_NORM) warnTotalCount += 1;
    }
  }
  if (
    shortageCount <= maxAccent &&
    peakCount <= maxAccent &&
    highCount <= maxAccent &&
    warnTotalCount <= maxWarnTotal
  ) {
    return null;
  }
  vals.sort((a, b) => a - b);
  const last = vals.length - 1;
  return {
    shortageStrictLt: shortageCount > maxAccent ? (vals[Math.min(last, maxAccent)] ?? TRADE_SHORTAGE_NORM) : null,
    peakStrictGt: peakCount > maxAccent ? (vals[Math.max(0, last - maxAccent)] ?? TRADE_PEAK_NORM) : null,
    dangerHighStrictGt: highCount > maxAccent ? (vals[Math.max(0, last - maxAccent)] ?? DANGER_HIGH_NORM) : null,
    dangerWarnStrictGt: warnTotalCount > maxWarnTotal ? (vals[Math.max(0, last - maxWarnTotal)] ?? DANGER_WARN_NORM) : null,
  };
}

/** Resolves the optional analytical province border outline color and alpha for a single province. */
export function resolveProvinceBorderAccent(
  cell: MapProvinceCell,
  lens: MapLensId,
  colorblind: boolean,
  majorTradeHubProvIds?: ReadonlySet<number>,
  sparsity?: BorderAccentSparsityBounds | null,
): BorderAccentEntry | null {
  const m = Math.min(1, Math.max(0, cell.metric_norm));
  if (lens === "trade_routes") {
    const isShortage =
      sparsity?.shortageStrictLt !== undefined && sparsity.shortageStrictLt !== null
        ? m <= TRADE_SHORTAGE_NORM && m < sparsity.shortageStrictLt
        : m <= TRADE_SHORTAGE_NORM;
    if (isShortage) {
      return { rgb: colorblind ? SHORTAGE_CRIMSON_CB : SHORTAGE_CRIMSON, alpha: 0.94 };
    }
    const isMajorHub = majorTradeHubProvIds?.has(cell.id) ?? false;
    const isPeak =
      sparsity?.peakStrictGt !== undefined && sparsity.peakStrictGt !== null
        ? m >= TRADE_PEAK_NORM && m > sparsity.peakStrictGt
        : m >= TRADE_PEAK_NORM;
    if (isMajorHub || isPeak) {
      return { rgb: colorblind ? PEAK_GOLD_CB : PEAK_GOLD, alpha: 0.92 };
    }
    return null;
  }
  if (lens === "danger_beasts") {
    const isHigh =
      sparsity?.dangerHighStrictGt !== undefined && sparsity.dangerHighStrictGt !== null
        ? m >= DANGER_HIGH_NORM && m > sparsity.dangerHighStrictGt
        : m >= DANGER_HIGH_NORM;
    if (isHigh) {
      return { rgb: colorblind ? DANGER_HIGH_CRIMSON_CB : DANGER_HIGH_CRIMSON, alpha: 0.94 };
    }
    const isWarn =
      sparsity?.dangerWarnStrictGt !== undefined && sparsity.dangerWarnStrictGt !== null
        ? m >= DANGER_WARN_NORM && m > sparsity.dangerWarnStrictGt
        : m >= DANGER_WARN_NORM;
    if (isWarn) {
      return { rgb: colorblind ? DANGER_WARN_ORANGE_CB : DANGER_WARN_ORANGE, alpha: 0.86 };
    }
    return null;
  }
  return null;
}

/**
 * Packs per-province border accent outlines into `buffer` (`1024 * 4` RGBA bytes).
 * Enforces `< 10%` outlier sparsity on full-continent snapshots so skewed metrics never flood
 * the map with crimson borders. Returns `true` if at least one province carries an active outline.
 */
export function fillBorderAccentBuffer(
  buffer: Uint8Array,
  provinces: readonly MapProvinceCell[],
  lens: string,
  colorblind: boolean,
  majorTradeHubProvIds?: ReadonlySet<number>,
): boolean {
  buffer.fill(0);
  const normLens = normalizeLensId(lens);
  if (normLens !== "trade_routes" && normLens !== "danger_beasts") {
    return false;
  }
  const sparsity = computeSparsityBounds(provinces, normLens, majorTradeHubProvIds);
  let anyActive = false;
  for (let i = 0; i < provinces.length; i += 1) {
    const cell = provinces[i];
    if (cell === undefined || cell.id < 1 || cell.id >= PALETTE_TEX_WIDTH) continue;
    const accent = resolveProvinceBorderAccent(cell, normLens, colorblind, majorTradeHubProvIds, sparsity);
    if (accent === null) continue;
    const off = cell.id * 4;
    buffer[off] = Math.round(accent.rgb[0] * 255);
    buffer[off + 1] = Math.round(accent.rgb[1] * 255);
    buffer[off + 2] = Math.round(accent.rgb[2] * 255);
    buffer[off + 3] = Math.round(Math.min(1, Math.max(0, accent.alpha)) * 255);
    anyActive = true;
  }
  return anyActive;
}
