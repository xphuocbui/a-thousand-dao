/**
 * Pure Combat Sustain & Cap telemetry for `CharacterCombatSustainSection`
 * (v1 `character_window.gd` `_build_sustain_telemetry`).
 *
 * Strictly zero JSX, zero raw `#hex`/`rgb`/`hsl`, zero `as any`.
 */

import type { CharacterView } from "@ttd/bridge-types";
import { findStatTotal } from "./character_helpers.js";
import {
  findCombatDamageLayer,
  readCombatSustain,
  type CharacterViewWithCombatWire,
  type WireCombatSustain,
} from "./combat_loadout_wire.js";

export interface SustainTelemetrySnapshot {
  readonly qiRegenPerS: number;
  readonly qiBurnPerS: number;
  readonly netQiPerS: number;
  readonly dryAtS: number | null;
  readonly sustainable: boolean;
  readonly artSpeedPct: number;
  readonly caps: readonly {
    readonly id: string;
    readonly en: string;
    readonly vi: string;
    readonly zh: string;
    readonly valuePct: number;
    readonly capPct: number;
    readonly capped: boolean;
    readonly signed?: boolean;
  }[];
  readonly layers: readonly {
    readonly layer: string;
    readonly value: number;
    readonly softCap: number | null;
    readonly cap: number;
    readonly pastSoft: boolean;
    readonly capped: boolean;
  }[];
}

const EPS = 1e-6;

type CapId = "cost_red" | "evade" | "crit" | "pierce" | "reserved";
type CapReading = readonly [valuePct: number, capPct: number];
type LayerReading = SustainTelemetrySnapshot["layers"][number];

/** v1 `combat_engine.json` `layer_caps` and `l1_soft`, for hosts that send no compiled layers. */
const FALLBACK_LAYERS = [["L1", 200, 400], ["L2", null, 300], ["L3", null, 250], ["L4", null, 150], ["L5", null, 100]] as const;

function buildCaps(readings: Readonly<Record<CapId, CapReading>>): SustainTelemetrySnapshot["caps"] {
  const mk = (id: CapId, en: string, vi: string, zh: string) => {
    const [valuePct, capPct] = readings[id];
    return { id, en, vi, zh, valuePct, capPct, capped: valuePct >= capPct - EPS };
  };
  return [
    { ...mk("cost_red", "Cost Red", "Giảm hao", "减耗"), signed: true },
    mk("evade", "Evade", "Né tránh", "闪避"),
    mk("crit", "Crit", "Bạo kích", "暴击"),
    mk("pierce", "Pierce", "Xuyên giáp", "穿透"),
    mk("reserved", "Reserved", "Dự trữ", "预留"),
  ];
}

/** `L1`..`L5` from the `damage_layer_l*` stat rows, else estimated from the raw damage stats. */
function fallbackLayers(data: CharacterView): readonly LayerReading[] {
  const first = (...keys: readonly string[]): number | null => {
    for (const key of keys) {
      const total = findStatTotal(data, key);
      if (total !== null) return total;
    }
    return null;
  };
  // Rust emits crit_mult_pct = 150.0 + crit_damage_bonus_pct; the L3 cap (250) tracks the bonus above base.
  const critMult = first("crit_mult_pct");
  const critBonus = critMult !== null ? critMult - 150 : first("crit_damage_pct", "crit_dmg_pct");
  const estimates: Readonly<Record<string, number | null>> = {
    L1: first("attack_pct", "damage_pct"),
    L2: first("element_damage_pct", "element_affinity_pct"),
    L3: Math.max(0, critBonus ?? 0),
    L4: first("final_damage_pct"),
    L5: first("true_damage_pct"),
  };
  return FALLBACK_LAYERS.map(([layer, softCap, cap]) => {
    const value = first(`damage_layer_${layer.toLowerCase()}`) ?? estimates[layer] ?? 0;
    const capped = value >= cap - EPS;
    return { layer, value, softCap, cap, pastSoft: softCap !== null && value > softCap + EPS && !capped, capped };
  });
}

/** Telemetry straight from the server's compiled profile, which already applies keystones and engine caps. */
function compiledTelemetry(cs: WireCombatSustain, data: CharacterView): SustainTelemetrySnapshot {
  return {
    qiRegenPerS: cs.qi_regen_per_s,
    qiBurnPerS: cs.qi_burn_per_s,
    netQiPerS: cs.net_qi_per_s,
    dryAtS: cs.dry_at_s ?? null,
    sustainable: cs.sustainable,
    artSpeedPct: cs.art_speed_eff_pct,
    caps: buildCaps({
      cost_red: [cs.cost_red_pct, cs.cost_red_cap_pct],
      evade: [cs.evade_pct, cs.evade_cap_pct],
      crit: [cs.crit_pct, cs.crit_cap_pct],
      pierce: [cs.pierce_pct, cs.pierce_cap_pct],
      reserved: [cs.reserved_pct, cs.reserve_cap_pct],
    }),
    layers: fallbackLayers(data).map((fallback) => {
      const ly = findCombatDamageLayer(cs, fallback.layer);
      if (ly === null) return fallback;
      return { layer: fallback.layer, value: ly.value, softCap: ly.soft_cap ?? null, cap: ly.cap, pastSoft: ly.past_soft_cap, capped: ly.capped };
    }),
  };
}

/** Sustain & cap telemetry: the compiled `combat_sustain` when the server sends it, else a `stats` estimate. */
export function computeSustainTelemetry(data: CharacterViewWithCombatWire): SustainTelemetrySnapshot {
  const compiled = readCombatSustain(data);
  if (compiled !== null) return compiledTelemetry(compiled, data);

  const qiMax = Math.max(20, findStatTotal(data, "linh_luc_max") ?? 60);
  const qiRegenPerS = Math.max(
    0,
    findStatTotal(data, "qi_regen_per_s") ?? findStatTotal(data, "linh_luc_regen") ?? Number((qiMax * 0.045).toFixed(2)),
  );
  const slotted = Math.max(1, data.formation.slotted_arts || data.plain_arts.length || 1);
  const costRedPct = findStatTotal(data, "qi_cost_reduction_pct") ?? findStatTotal(data, "cost_reduction_pct") ?? 0;
  const qiBurnPerS = Math.max(
    0,
    findStatTotal(data, "qi_burn_per_s") ?? Number(((slotted * 2.2) * Math.max(0.5, 1 - costRedPct / 100)).toFixed(2)),
  );
  const netQiPerS = qiRegenPerS - qiBurnPerS;
  const sustainable = netQiPerS >= -EPS;

  const reserveCapPct = 50;
  const reservedPct = findStatTotal(data, "qi_reserved_pct") ?? 0;
  const qiUsable = qiMax * (1 - Math.min(reserveCapPct, Math.max(0, reservedPct)) / 100);

  return {
    qiRegenPerS,
    qiBurnPerS,
    netQiPerS,
    dryAtS: sustainable ? null : qiUsable / -netQiPerS,
    sustainable,
    artSpeedPct: findStatTotal(data, "art_speed_pct") ?? findStatTotal(data, "cast_speed_pct") ?? 0,
    caps: buildCaps({
      cost_red: [costRedPct, 50],
      evade: [findStatTotal(data, "evade_pct") ?? findStatTotal(data, "dodge_pct") ?? 0, 60],
      crit: [findStatTotal(data, "crit_pct") ?? findStatTotal(data, "crit_chance_pct") ?? 0, 75],
      pierce: [findStatTotal(data, "pierce_pct") ?? findStatTotal(data, "penetration_pct") ?? 0, 65],
      reserved: [reservedPct, reserveCapPct],
    }),
    layers: fallbackLayers(data),
  };
}
