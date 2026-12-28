/**
 * Cached JSON loader for Sect Scripture Pavilion formation diagrams (with node/link
 * geometry for 64x64 thumbnails, idea & origin lore) and Cong Phap manuals.
 */

import { humanizeSlug } from "../../components/index.js";
import {
  DEFAULT_CONG_PHAP_TIER_VALUES,
  DEFAULT_PAVILION_CONTRIB_BY_TIER,
  DEFAULT_PAVILION_STANDING_BY_RANK,
  DEFAULT_PAVILION_VALUE_RATIO,
  computePavilionManualQuote,
} from "./sect_helpers.js";

export interface SectCongPhapManualLike {
  readonly manual_id: string;
  readonly name: string;
  readonly rank: string;
  readonly tier: number;
  readonly cost_contrib: number;
  readonly req_standing?: number;
  readonly roots?: readonly string[];
  readonly desc?: string;
  readonly signature?: boolean;
  readonly known?: boolean;
}

export interface DiagramThumbNode {
  readonly x: number;
  readonly y: number;
  readonly polarity: "+" | "-" | "?";
  readonly unlock: number;
}

export interface DiagramThumbLink {
  readonly from: number;
  readonly to: number;
}

export interface TeachingEntry {
  readonly id: string;
  readonly rank: string;
  readonly name: string;
  readonly grade: number;
  readonly costContrib: number;
  readonly reqStanding: number;
  readonly minRealm: number;
  readonly minSkill: number;
  readonly idea?: string;
  readonly origin?: string;
  readonly signature?: boolean;
  readonly nodes?: readonly DiagramThumbNode[];
  readonly links?: readonly DiagramThumbLink[];
}

export interface CatalogBundle {
  readonly diagramsBySect: Record<string, readonly TeachingEntry[]>;
  readonly congPhapBySect: Record<string, readonly SectCongPhapManualLike[]>;
}

let catalogPromise: Promise<CatalogBundle | null> | null = null;

function parseThumbNodes(raw: unknown): readonly DiagramThumbNode[] {
  if (!Array.isArray(raw)) return [];
  const out: DiagramThumbNode[] = [];
  for (const item of raw) {
    if (typeof item !== "object" || item === null) continue;
    const r = item as Record<string, unknown>;
    const pos = Array.isArray(r["pos"]) ? r["pos"] : [];
    const x = typeof pos[0] === "number" && Number.isFinite(pos[0]) ? pos[0] : out.length;
    const y = typeof pos[1] === "number" && Number.isFinite(pos[1]) ? pos[1] : 0;
    const polRaw = typeof r["polarity"] === "string" ? r["polarity"].trim() : "+";
    const polarity: "+" | "-" | "?" = polRaw === "-" ? "-" : polRaw === "?" ? "?" : "+";
    const unlock = typeof r["unlock"] === "number" && Number.isFinite(r["unlock"]) ? Math.max(1, Math.trunc(r["unlock"])) : 1;
    out.push({ x, y, polarity, unlock });
  }
  return out;
}

function parseThumbLinks(raw: unknown): readonly DiagramThumbLink[] {
  if (!Array.isArray(raw)) return [];
  const out: DiagramThumbLink[] = [];
  for (const item of raw) {
    if (typeof item !== "object" || item === null) continue;
    const r = item as Record<string, unknown>;
    const from = typeof r["from"] === "number" ? Math.trunc(r["from"]) : -1;
    const to = typeof r["to"] === "number" ? Math.trunc(r["to"]) : -1;
    if (from >= 0 && to >= 0) out.push({ from, to });
  }
  return out;
}

/** Loads and caches sect teaching diagrams & cultivation manuals from `/assets/data/*.json`. */
export function loadTeachingBundle(): Promise<CatalogBundle | null> {
  if (catalogPromise !== null) return catalogPromise;
  const req = Promise.all([
    fetch("/assets/data/sects_teaching.json").then(async (res) => (res.ok ? res.json() : null)),
    fetch("/assets/data/crafting_diagrams.json").then(async (res) => (res.ok ? res.json() : null)),
    fetch("/assets/data/items_cong_phap.json").then(async (res) => (res.ok ? res.json() : null)),
    fetch("/assets/data/sects_members.json").then(async (res) => (res.ok ? res.json() : null)),
  ])
    .then(([teachingRaw, diagramsRaw, congPhapRaw, membersRaw]) => {
      const teaching = teachingRaw as {
        sects?: unknown;
        cong_phap?: unknown;
        cost_contribution?: unknown;
      } | null;
      if (teaching === null || typeof teaching.sects !== "object" || teaching.sects === null) {
        catalogPromise = null;
        return null;
      }
      const contribCosts = Array.isArray(teaching.cost_contribution)
        ? teaching.cost_contribution.map((n) => (typeof n === "number" ? n : 60))
        : [60, 200, 600, 1500, 4000];
      const pavilionRaw = (membersRaw as { pavilion?: Record<string, unknown> } | null)?.pavilion ?? null;
      const pavilionContribByTier = Array.isArray(pavilionRaw?.["contrib_by_tier"])
        ? (pavilionRaw["contrib_by_tier"] as unknown[]).map((n) => (typeof n === "number" ? n : 80))
        : [...DEFAULT_PAVILION_CONTRIB_BY_TIER];
      const pavilionRatio =
        typeof pavilionRaw?.["value_to_contrib_ratio"] === "number"
          ? pavilionRaw["value_to_contrib_ratio"]
          : DEFAULT_PAVILION_VALUE_RATIO;
      const standingByRank: Record<string, number> = { ...DEFAULT_PAVILION_STANDING_BY_RANK };
      const rawStMap = pavilionRaw?.["standing_by_rank"];
      if (rawStMap !== null && typeof rawStMap === "object") {
        for (const [rk, rv] of Object.entries(rawStMap as Record<string, unknown>)) {
          if (typeof rv === "number" && Number.isFinite(rv)) standingByRank[rk] = rv;
        }
      }
      const cpTiersRaw = (congPhapRaw as { tiers?: unknown } | null)?.tiers;
      const cpTierValues = Array.isArray(cpTiersRaw)
        ? cpTiersRaw.map((t, i) => {
            const v = typeof t === "object" && t !== null ? (t as Record<string, unknown>)["value"] : undefined;
            return typeof v === "number" && Number.isFinite(v)
              ? v
              : (DEFAULT_CONG_PHAP_TIER_VALUES[Math.min(DEFAULT_CONG_PHAP_TIER_VALUES.length - 1, i)] ?? 30);
          })
        : [...DEFAULT_CONG_PHAP_TIER_VALUES];

      const diagMap = new Map<string, {
        name: string;
        grade: number;
        minRealm: number;
        minSkill: number;
        idea: string;
        origin: string;
        nodes: readonly DiagramThumbNode[];
        links: readonly DiagramThumbLink[];
      }>();
      const dObj = (diagramsRaw as { diagrams?: unknown } | null)?.diagrams;
      const dEntries: unknown[] = Array.isArray(dObj)
        ? dObj
        : dObj !== null && typeof dObj === "object"
          ? Object.entries(dObj as Record<string, unknown>).map(([k, v]) => ({ id: k, ...(v as object) }))
          : [];
      for (const raw of dEntries) {
        if (typeof raw !== "object" || raw === null) continue;
        const r = raw as Record<string, unknown>;
        const id = typeof r["id"] === "string" ? r["id"] : "";
        if (!id) continue;
        diagMap.set(id, {
          name: typeof r["name"] === "string" && r["name"].trim().length > 0 ? r["name"] : humanizeSlug(id),
          grade: typeof r["grade"] === "number" ? Math.max(0, Math.trunc(r["grade"])) : 0,
          minRealm: typeof r["realm_min"] === "number" ? Math.max(0, Math.trunc(r["realm_min"])) : 0,
          minSkill: typeof r["skill_min"] === "number" ? Math.max(0, Math.trunc(r["skill_min"])) : 0,
          idea: typeof r["idea"] === "string" ? r["idea"].trim() : "",
          origin: typeof r["origin"] === "string" ? r["origin"].trim() : "",
          nodes: parseThumbNodes(r["nodes"]),
          links: parseThumbLinks(r["links"]),
        });
      }

      const cpMap = new Map<string, { name: string; tier: number; roots: readonly string[]; desc: string }>();
      const cpTemplates = (congPhapRaw as { templates?: unknown } | null)?.templates;
      if (Array.isArray(cpTemplates)) {
        for (const raw of cpTemplates) {
          if (typeof raw !== "object" || raw === null) continue;
          const r = raw as Record<string, unknown>;
          const id = typeof r["id"] === "string" ? r["id"] : "";
          if (!id) continue;
          const roots = Array.isArray(r["names"])
            ? r["names"].filter((n): n is string => typeof n === "string" && n.length > 0)
            : [];
          cpMap.set(id, {
            name: typeof r["name"] === "string" && r["name"].trim().length > 0 ? r["name"] : humanizeSlug(id),
            tier: typeof r["tier"] === "number" ? Math.max(0, Math.trunc(r["tier"])) : 0,
            roots,
            desc: typeof r["desc"] === "string" ? r["desc"].trim() : (typeof r["lore"] === "string" ? r["lore"].trim() : ""),
          });
        }
      }

      const diagramsBySect: Record<string, readonly TeachingEntry[]> = {};
      for (const [k, v] of Object.entries(teaching.sects as Record<string, unknown>)) {
        if (!Array.isArray(v)) continue;
        diagramsBySect[k.toLowerCase()] = v
          .filter((row): row is Record<string, unknown> => typeof row === "object" && row !== null && typeof (row as Record<string, unknown>)["id"] === "string")
          .map((row, idx) => {
            const id = String(row["id"]);
            const meta = diagMap.get(id);
            const grade = meta?.grade ?? 0;
            const reqRank = typeof row["rank"] === "string" ? row["rank"] : "ngoai_mon";
            const standingOverride = typeof row["standing"] === "number" ? row["standing"] : null;
            const reqStanding =
              standingOverride !== null
                ? standingOverride
                : (standingByRank[reqRank] ?? DEFAULT_PAVILION_STANDING_BY_RANK[reqRank] ?? 0);
            const isSig = row["signature"] === true || grade >= 3 || idx === v.length - 1;
            return {
              id,
              rank: reqRank,
              name: meta?.name ?? humanizeSlug(id),
              grade,
              costContrib: contribCosts[Math.min(contribCosts.length - 1, Math.max(0, grade))] ?? 60,
              reqStanding,
              minRealm: meta?.minRealm ?? 0,
              minSkill: meta?.minSkill ?? 0,
              ...(meta?.idea ? { idea: meta.idea } : {}),
              ...(meta?.origin ? { origin: meta.origin } : {}),
              signature: isSig,
              ...(meta && meta.nodes.length > 0 ? { nodes: meta.nodes } : {}),
              ...(meta && meta.links.length > 0 ? { links: meta.links } : {}),
            };
          });
      }

      const congPhapBySect: Record<string, readonly SectCongPhapManualLike[]> = {};
      if (typeof teaching.cong_phap === "object" && teaching.cong_phap !== null) {
        for (const [k, v] of Object.entries(teaching.cong_phap as Record<string, unknown>)) {
          if (!Array.isArray(v)) continue;
          congPhapBySect[k.toLowerCase()] = v
            .filter((row): row is Record<string, unknown> => typeof row === "object" && row !== null && typeof (row as Record<string, unknown>)["id"] === "string")
            .map((row, idx) => {
              const id = String(row["id"]);
              const meta = cpMap.get(id);
              const tier = meta?.tier ?? (typeof row["tier"] === "number" ? Math.max(0, Math.trunc(row["tier"])) : 0);
              const reqRank = typeof row["rank"] === "string" ? row["rank"] : "ngoai_mon";
              const contribOverride = typeof row["contribution"] === "number" ? row["contribution"] : null;
              const standingOverride = typeof row["standing"] === "number" ? row["standing"] : null;
              const quote = computePavilionManualQuote({
                tier,
                reqRank,
                contribOverride,
                standingOverride,
                contribByTier: pavilionContribByTier,
                tierValues: cpTierValues,
                valueToContribRatio: pavilionRatio,
                standingByRank,
              });
              return {
                manual_id: id,
                rank: reqRank,
                name: meta?.name ?? humanizeSlug(id),
                tier,
                cost_contrib: quote.contribCost,
                req_standing: quote.reqStanding,
                signature: row["signature"] === true || tier >= 3 || idx === v.length - 1,
                ...(meta !== undefined && meta.roots.length > 0 ? { roots: meta.roots } : {}),
                ...(meta !== undefined && meta.desc.length > 0 ? { desc: meta.desc } : {}),
              };
            });
        }
      }
      return { diagramsBySect, congPhapBySect };
    })
    .catch(() => {
      catalogPromise = null;
      return null;
    });
  catalogPromise = req;
  return req;
}
