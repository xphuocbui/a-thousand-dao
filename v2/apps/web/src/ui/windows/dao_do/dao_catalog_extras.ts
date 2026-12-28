/**
 * Rich catalog metadata parsers & formatters extracted from `dao_data_client.ts`
 * so `dao_data_client.ts` stays well below 550 LOC.
 *
 * Parses v1-faithful metadata straight from shipped JSON catalogs:
 * - `dao.json`: `gloss`, `dao_quote`, `req`, `theme_stats`, `facets`, `capstones` (via `nodes_pack`)
 * - `combat_effects.json`: `not_run` flags for capstone badges
 * - `dao_do_masteries.json`: `name`, `budget_by_realm`, `allow_reallocate`, `reallocate_cost_lt_by_realm`, `cluster_amp_pct`, `mods`
 * - `dao_do_side_trees.json`: `respec_cost_lt_by_realm`
 *
 * Strictly zero raw color literals, zero unsafe casts, LF only.
 */

import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { humanizeSlug } from "../../components/panel_styles.js";
import { formatElementName } from "./dao_card_format.js";

export interface WayFacetMeta {
  readonly id: string;
  readonly name: string;
  readonly gloss: string;
}

export interface WayReqMeta {
  readonly elements?: Readonly<Record<string, number>>;
  readonly variants?: Readonly<Record<string, number>>;
  readonly minBaseElements?: number;
  readonly techKinds?: readonly string[];
}

export interface WayCapstoneMeta {
  readonly name: string;
  readonly effect: string;
  readonly tier: string;
  readonly closes: string;
  readonly rivals: readonly string[];
  readonly notRun: boolean;
}

export interface WayExtraMeta {
  readonly gloss: string;
  readonly daoQuote: string;
  readonly accent: string;
  readonly themeStats: readonly string[];
  readonly facets: readonly WayFacetMeta[];
  readonly req: WayReqMeta;
  readonly capstones: readonly WayCapstoneMeta[];
  readonly hasNotRunCapstone: boolean;
}

export interface MasteryExtraMeta {
  readonly budgetByRealm: readonly number[];
  readonly allowReallocate: boolean;
  readonly reallocateCostLtByRealm: readonly number[];
  readonly groupNameById: ReadonlyMap<string, string>;
}

export interface SideTreeExtraMeta {
  readonly respecCostLtByRealm: readonly number[];
}

export interface DaoCatalogExtras {
  readonly wayExtrasById: ReadonlyMap<string, WayExtraMeta>;
  readonly masteryMeta: MasteryExtraMeta;
  readonly sideTreeMeta: SideTreeExtraMeta;
  readonly notRunEffects: ReadonlySet<string>;
}

const DEFAULT_MASTERY_BUDGET = [0, 1, 2, 4, 8] as const;
const DEFAULT_MASTERY_COST_LT = [0, 500, 2000, 10000, 40000] as const;
const DEFAULT_SIDE_RESPEC_LT = [20, 120, 800, 5000, 30000] as const;

export const EMPTY_DAO_CATALOG_EXTRAS: DaoCatalogExtras = {
  wayExtrasById: new Map(),
  masteryMeta: {
    budgetByRealm: DEFAULT_MASTERY_BUDGET,
    allowReallocate: true,
    reallocateCostLtByRealm: DEFAULT_MASTERY_COST_LT,
    groupNameById: new Map(),
  },
  sideTreeMeta: {
    respecCostLtByRealm: DEFAULT_SIDE_RESPEC_LT,
  },
  notRunEffects: new Set(),
};

function normEffectKey(raw: string): string {
  return raw.trim().toLowerCase();
}

/** Parses `combat_effects.json` and returns lowercased effect names marked `not_run: true`. */
export function parseNotRunEffects(rawText: string): Set<string> {
  const out = new Set<string>();
  try {
    const parsed: unknown = JSON.parse(rawText);
    if (typeof parsed !== "object" || parsed === null) return out;
    const effs = (parsed as { readonly effects?: unknown }).effects;
    if (typeof effs !== "object" || effs === null || Array.isArray(effs)) return out;
    for (const [key, val] of Object.entries(effs as Record<string, unknown>)) {
      if (typeof val === "object" && val !== null && (val as { readonly not_run?: unknown }).not_run === true) {
        out.add(normEffectKey(key));
      }
    }
  } catch {
    // Optional metadata file.
  }
  return out;
}

function isEffectNotRun(effectName: string, notRunEffects: ReadonlySet<string>): boolean {
  const clean = normEffectKey(effectName);
  if (clean.length === 0) return false;
  if (notRunEffects.has(clean)) return true;
  const paren = clean.indexOf("(");
  if (paren >= 0 && clean.endsWith(")")) {
    const inner = clean.slice(paren + 1, -1).trim();
    if (notRunEffects.has(inner)) return true;
  }
  return false;
}

function parseReqRecord(rawReq: unknown): WayReqMeta {
  if (typeof rawReq !== "object" || rawReq === null || Array.isArray(rawReq)) return {};
  const rec = rawReq as Record<string, unknown>;
  const parseNumMap = (v: unknown): Record<string, number> | undefined => {
    if (typeof v !== "object" || v === null || Array.isArray(v)) return undefined;
    const map: Record<string, number> = {};
    for (const [k, n] of Object.entries(v as Record<string, unknown>)) {
      if (typeof n === "number" && Number.isFinite(n)) map[k] = n;
    }
    return Object.keys(map).length > 0 ? map : undefined;
  };
  const elements = parseNumMap(rec["elements"]);
  const variants = parseNumMap(rec["variants"]);
  const minBaseElements =
    typeof rec["min_base_elements"] === "number" ? rec["min_base_elements"] : undefined;
  const techKinds = Array.isArray(rec["tech_kinds"])
    ? rec["tech_kinds"].filter((x): x is string => typeof x === "string" && x.length > 0)
    : undefined;
  return {
    ...(elements !== undefined ? { elements } : {}),
    ...(variants !== undefined ? { variants } : {}),
    ...(minBaseElements !== undefined ? { minBaseElements } : {}),
    ...(techKinds !== undefined && techKinds.length > 0 ? { techKinds } : {}),
  };
}

function parseCapstonesFromNodesPack(
  nodesPack: unknown,
  notRunEffects: ReadonlySet<string>,
): readonly WayCapstoneMeta[] {
  if (typeof nodesPack !== "string" || nodesPack.length === 0) return [];
  const out: WayCapstoneMeta[] = [];
  for (const line of nodesPack.split("\n")) {
    if (line.length === 0) continue;
    const cols = line.split("\t");
    const head = (cols[0] ?? "").split(",");
    const kindCode = (head[2] ?? "").trim();
    if (kindCode !== "K" && kindCode !== "C") continue;
    const name = (cols[1] ?? "").trim();
    const effect = (cols[2] ?? "").trim();
    const tier = (cols[3] ?? "").trim();
    const closes = (cols[5] ?? "").trim();
    const rawRivals = (cols[6] ?? "").trim();
    const rivals = rawRivals.length > 0
      ? rawRivals.split(",").map((r) => r.trim()).filter((r) => r.length > 0)
      : [];
    const notRun = isEffectNotRun(effect, notRunEffects) || isEffectNotRun(name, notRunEffects);
    if (name.length > 0 || effect.length > 0) {
      out.push({ name: name || effect, effect, tier, closes, rivals, notRun });
    }
  }
  return out;
}

/** Parses rich per-Way metadata (`gloss`, `dao_quote`, `req`, `facets`, `theme_stats`, `capstones`) from `dao.json`. */
export function parseWayExtras(
  rawText: string,
  notRunEffects: ReadonlySet<string>,
): Map<string, WayExtraMeta> {
  const out = new Map<string, WayExtraMeta>();
  try {
    const parsed: unknown = JSON.parse(rawText);
    if (typeof parsed !== "object" || parsed === null) return out;
    const ways = (parsed as { readonly ways?: unknown }).ways;
    if (!Array.isArray(ways)) return out;
    for (const item of ways) {
      if (typeof item !== "object" || item === null) continue;
      const rec = item as Record<string, unknown>;
      const id = rec["id"];
      if (typeof id !== "string" || id.length === 0) continue;
      const rawFacets = Array.isArray(rec["facets"]) ? rec["facets"] : [];
      const facets: WayFacetMeta[] = [];
      for (const f of rawFacets) {
        if (typeof f !== "object" || f === null) continue;
        const fr = f as Record<string, unknown>;
        const fid = typeof fr["id"] === "string" ? fr["id"] : "";
        const fname = typeof fr["name"] === "string" ? fr["name"] : fid;
        const fgloss = typeof fr["gloss"] === "string" ? fr["gloss"] : "";
        if (fname.length > 0) facets.push({ id: fid || fname, name: fname, gloss: fgloss });
      }
      const themeStats = Array.isArray(rec["theme_stats"])
        ? rec["theme_stats"].filter((s): s is string => typeof s === "string" && s.length > 0)
        : [];
      const capstones = parseCapstonesFromNodesPack(rec["nodes_pack"], notRunEffects);
      out.set(id, {
        gloss: typeof rec["gloss"] === "string" ? rec["gloss"] : "",
        daoQuote: typeof rec["dao_quote"] === "string" ? rec["dao_quote"] : "",
        accent: typeof rec["accent"] === "string" ? rec["accent"] : "",
        themeStats,
        facets,
        req: parseReqRecord(rec["req"]),
        capstones,
        hasNotRunCapstone: capstones.some((c) => c.notRun),
      });
    }
  } catch {
    // Optional metadata file.
  }
  return out;
}

function readNumArray(raw: unknown, fallback: readonly number[]): readonly number[] {
  if (!Array.isArray(raw)) return fallback;
  const nums = raw.filter((x): x is number => typeof x === "number" && Number.isFinite(x));
  return nums.length > 0 ? nums : fallback;
}

/** Parses mastery realm budget curve, reallocate rules/costs, and display names from `dao_do_masteries.json`. */
export function parseMasteryExtras(rawText: string): MasteryExtraMeta {
  const groupNameById = new Map<string, string>();
  try {
    const parsed: unknown = JSON.parse(rawText);
    if (typeof parsed !== "object" || parsed === null) return EMPTY_DAO_CATALOG_EXTRAS.masteryMeta;
    const rec = parsed as Record<string, unknown>;
    const groupsObj = rec["groups"];
    if (typeof groupsObj === "object" && groupsObj !== null) {
      for (const [gid, gv] of Object.entries(groupsObj as Record<string, unknown>)) {
        if (typeof gv === "object" && gv !== null) {
          const nm = (gv as { readonly name?: unknown }).name;
          if (typeof nm === "string" && nm.trim().length > 0) {
            groupNameById.set(gid, nm.trim());
          }
        }
      }
    }
    return {
      budgetByRealm: readNumArray(rec["budget_by_realm"], DEFAULT_MASTERY_BUDGET),
      allowReallocate: typeof rec["allow_reallocate"] === "boolean" ? rec["allow_reallocate"] : true,
      reallocateCostLtByRealm: readNumArray(rec["reallocate_cost_lt_by_realm"], DEFAULT_MASTERY_COST_LT),
      groupNameById,
    };
  } catch {
    return EMPTY_DAO_CATALOG_EXTRAS.masteryMeta;
  }
}

/** Parses `respec_cost_lt_by_realm` from `dao_do_side_trees.json`. */
export function parseSideTreeRespecCosts(rawText: string): SideTreeExtraMeta {
  try {
    const parsed: unknown = JSON.parse(rawText);
    if (typeof parsed !== "object" || parsed === null) return EMPTY_DAO_CATALOG_EXTRAS.sideTreeMeta;
    const rec = parsed as Record<string, unknown>;
    return {
      respecCostLtByRealm: readNumArray(rec["respec_cost_lt_by_realm"], DEFAULT_SIDE_RESPEC_LT),
    };
  } catch {
    return EMPTY_DAO_CATALOG_EXTRAS.sideTreeMeta;
  }
}

/** Formats Way `req` thresholds in v1 style (`Met: Fire ≥ 30 · Min 2 elements`). */
export function formatWayReqMet(
  req: WayReqMeta | undefined,
  locale: SupportedUiLocale = "en",
): string {
  if (!req) {
    return trUiText(locale, "Open to all builds", "Mở cho mọi lối tu", "所有流派皆可感悟");
  }
  const parts: string[] = [];
  if (req.elements) {
    for (const [k, v] of Object.entries(req.elements)) {
      parts.push(`${formatElementName(k, locale)} ≥ ${v}`);
    }
  }
  if (req.variants) {
    for (const [k, v] of Object.entries(req.variants)) {
      parts.push(`${formatElementName(k, locale)} ≥ ${v}`);
    }
  }
  if (req.minBaseElements !== undefined) {
    parts.push(
      trUiText(
        locale,
        `${req.minBaseElements}+ base elements`,
        `Từ ${req.minBaseElements} linh căn cơ bản`,
        `至少 ${req.minBaseElements} 种基础灵根`,
      ),
    );
  }
  if (req.techKinds && req.techKinds.length > 0) {
    const kinds = req.techKinds.map((k) => humanizeSlug(k)).join(", ");
    parts.push(trUiText(locale, `Technique: ${kinds}`, `Công pháp: ${kinds}`, `功法：${kinds}`));
  }
  if (parts.length === 0) {
    return trUiText(locale, "Open to all builds", "Mở cho mọi lối tu", "所有流派皆可感悟");
  }
  return trUiText(
    locale,
    `Met: ${parts.join(" · ")}`,
    `Đạt yêu cầu: ${parts.join(" · ")}`,
    `已满足：${parts.join(" · ")}`,
  );
}

/** Formats the realm Mastery Point curve (`0 / 1 / 2 / 4 / 8`). */
export function formatMasteryCurve(curve: readonly number[] | undefined): string {
  const arr = curve && curve.length > 0 ? curve : DEFAULT_MASTERY_BUDGET;
  return arr.map((n) => String(Math.round(n))).join(" / ");
}

/** Estimates a realm index (0..4) from earned Dao Do points for LT respec cost fallback. */
export function estimateRealmIndexFromPoints(totalPoints: number): number {
  if (totalPoints >= 80) return 4;
  if (totalPoints >= 50) return 3;
  if (totalPoints >= 28) return 2;
  if (totalPoints >= 12) return 1;
  return 0;
}

/** Returns estimated Spirit Stone cost to unallocate one Side-Tree rank. */
export function resolveSideTreeRespecCostLt(
  costsByRealm: readonly number[] | undefined,
  totalPoints: number,
): number {
  const arr = costsByRealm && costsByRealm.length > 0 ? costsByRealm : DEFAULT_SIDE_RESPEC_LT;
  const idx = Math.min(arr.length - 1, estimateRealmIndexFromPoints(totalPoints));
  return Math.max(0, Math.round(arr[idx] ?? 20));
}

/** Returns estimated Spirit Stone cost to unallocate one Cluster Mastery. */
export function resolveMasteryReallocateCostLt(
  costsByRealm: readonly number[] | undefined,
  totalPoints: number,
): number {
  const arr = costsByRealm && costsByRealm.length > 0 ? costsByRealm : DEFAULT_MASTERY_COST_LT;
  const idx = Math.min(arr.length - 1, estimateRealmIndexFromPoints(totalPoints));
  return Math.max(0, Math.round(arr[idx] ?? 500));
}

/** Resolves a v1-style slot source badge descriptor from `offer.source`. */
export function resolveSlotSourceBadge(
  rawSource: string,
  locale: SupportedUiLocale = "en",
): { readonly id: string; readonly label: string } {
  const s = rawSource.trim().toLowerCase();
  if (s === "live_build" || s === "dynamic" || s === "build_signal" || s === "build" || s === "build_affinity") {
    return {
      id: "live_build",
      label: trUiText(locale, "Live Build Match", "Tương Hợp Lối Tu", "当前构筑契合"),
    };
  }
  if (s === "root_manual" || s === "root" || s === "manual" || s === "roots") {
    return {
      id: "root_manual",
      label: trUiText(locale, "Root & Manual Affinity", "Cộng Hưởng Linh Căn & Công Pháp", "灵根与功法亲和"),
    };
  }
  if (s === "sect_signature" || s === "sect") {
    return {
      id: "sect_signature",
      label: trUiText(locale, "Sect Signature", "Chân Truyền Tông Môn", "宗门真传"),
    };
  }
  if (s === "story_event") {
    return {
      id: "story_event",
      label: trUiText(locale, "Story Insight", "Cơ Duyên Cốt Truyện", "剧情机缘"),
    };
  }
  return {
    id: "wildcard",
    label: trUiText(locale, "Wildcard Discovery", "Cơ Duyên Ngẫu Nhiên", "奇遇发现"),
  };
}
