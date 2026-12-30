/**
 * Pre-extracted per-side monotonic timeline cursors for `LivingStageController` (`T-155`):
 * - per-side flying blade launch events (`O(1)` amortized forward play, clean reset on backward seek)
 * - per-side formation ring fire events (`O(1)` amortized forward play, cached per diagram nodes)
 */

import type { FightPlaybackView } from "@ttd/bridge-types";
import { lookupVfxRecipe, type VfxRecipesBundle } from "../vfx_recipes_loader.js";
import type { FormationDiagramNode, FormationFireEvent } from "./formation_ring_fx.js";
import { isBladeArchetype } from "./living_stage_helpers.js";

export interface BladeLaunchEvent {
  readonly tMs: number;
  readonly launchSec: number;
  readonly elem: string;
}

interface RawCastRow {
  readonly tMs: number;
  readonly key: string;
}

interface SideRingCache {
  nodesRef: readonly FormationDiagramNode[] | undefined;
  matched: FormationFireEvent[];
  matchedMs: number[];
  cursor: number;
  lastTMs: number;
  prefix: FormationFireEvent[];
  snapshot: readonly FormationFireEvent[];
}

interface SideBladeCache {
  events: BladeLaunchEvent[];
  cursor: number;
  lastCutoffMs: number;
}

function createRingCache(): SideRingCache {
  return { nodesRef: undefined, matched: [], matchedMs: [], cursor: 0, lastTMs: -1, prefix: [], snapshot: [] };
}

function createBladeCache(): SideBladeCache {
  return { events: [], cursor: -1, lastCutoffMs: -1 };
}

/** Pre-extracts per-side flying-blade and ring-fire timelines once per playback/recipes bind. */
export class LivingTimelineCursors {
  private readonly blades: Record<"A" | "B", SideBladeCache> = {
    A: createBladeCache(),
    B: createBladeCache(),
  };
  private readonly castRows: Record<"A" | "B", RawCastRow[]> = { A: [], B: [] };
  private readonly rings: Record<"A" | "B", SideRingCache> = {
    A: createRingCache(),
    B: createRingCache(),
  };

  /** Pre-extracts per-side blade launches and art/talisman cast rows for a playback. */
  bind(playback: FightPlaybackView | null, recipes: VfxRecipesBundle | null): void {
    this.blades.A = createBladeCache();
    this.blades.B = createBladeCache();
    this.castRows.A = [];
    this.castRows.B = [];
    this.rings.A = createRingCache();
    this.rings.B = createRingCache();

    if (playback === null) return;
    const fallbackA = playback.side_a.element ?? "hoa";
    const fallbackB = playback.side_b.element ?? "hoa";

    for (const row of playback.log_rows) {
      const side: "A" | "B" = row.side === "B" ? "B" : "A";
      if (row.kind === "art" || row.kind === "hit") {
        const rec = lookupVfxRecipe(recipes, row.vfx_recipe_key ?? row.name);
        if (rec !== null && isBladeArchetype(rec.archetype)) {
          this.blades[side].events.push({
            tMs: row.t_ms,
            launchSec: row.t_ms / 1000,
            elem: rec.element || (side === "A" ? fallbackA : fallbackB),
          });
        }
      }
      if (row.kind === "art" || row.kind === "talisman") {
        const key = row.name.trim().toLowerCase();
        if (key.length > 0) {
          this.castRows[side].push({ tMs: row.t_ms, key });
        }
      }
    }
  }

  /** Invalidates cached diagram-node mappings for one side (called when diagram changes). */
  invalidateRing(side: "A" | "B"): void {
    this.rings[side] = createRingCache();
  }

  /** Returns the latest blade-launch event for `side` at `tMs <= cutoffMs` in `O(1)` amortized. */
  queryBladeLaunch(side: "A" | "B", cutoffMs: number): BladeLaunchEvent | null {
    const cache = this.blades[side];
    const events = cache.events;
    if (events.length === 0) return null;
    if (cache.lastCutoffMs >= 0 && cutoffMs < cache.lastCutoffMs) {
      cache.cursor = -1;
    }
    while (cache.cursor + 1 < events.length && events[cache.cursor + 1]!.tMs <= cutoffMs) {
      cache.cursor += 1;
    }
    cache.lastCutoffMs = cutoffMs;
    return cache.cursor >= 0 ? events[cache.cursor]! : null;
  }

  /** Returns all matched `FormationFireEvent`s for `side` up to `tMs` using a monotonic prefix cursor. */
  queryRingFireEvents(
    side: "A" | "B",
    tMs: number,
    nodes: readonly FormationDiagramNode[] | undefined,
  ): readonly FormationFireEvent[] {
    const cache = this.rings[side];
    if (nodes === undefined || nodes.length === 0) {
      cache.nodesRef = nodes;
      cache.prefix = [];
      cache.snapshot = [];
      return cache.snapshot;
    }
    if (cache.nodesRef !== nodes) {
      this.compileRingMatches(side, nodes);
    }
    if (cache.matched.length === 0) return cache.snapshot;
    let changed = false;
    if (cache.lastTMs >= 0 && tMs < cache.lastTMs) {
      cache.cursor = 0;
      cache.prefix = [];
      changed = true;
    }
    while (cache.cursor < cache.matchedMs.length && cache.matchedMs[cache.cursor]! <= tMs) {
      cache.prefix.push(cache.matched[cache.cursor]!);
      cache.cursor += 1;
      changed = true;
    }
    cache.lastTMs = tMs;
    if (changed) cache.snapshot = cache.prefix.slice();
    return cache.snapshot;
  }

  private compileRingMatches(side: "A" | "B", nodes: readonly FormationDiagramNode[]): void {
    const cache = this.rings[side];
    cache.nodesRef = nodes;
    cache.matched = [];
    cache.matchedMs = [];
    cache.cursor = 0;
    cache.lastTMs = -1;
    cache.prefix = [];
    cache.snapshot = [];

    const artToNode = new Map<string, number>();
    for (let i = 0; i < nodes.length; i += 1) {
      const nd = nodes[i]!;
      const rawArt = nd.artId?.trim().toLowerCase() ?? "";
      if (rawArt.length === 0) continue;
      const nodeId = nd.n ?? (nd.slotIndex !== undefined ? nd.slotIndex + 1 : i + 1);
      if (!artToNode.has(rawArt)) artToNode.set(rawArt, nodeId);
    }
    if (artToNode.size === 0) return;

    for (const row of this.castRows[side]) {
      const matched = artToNode.get(row.key);
      if (matched !== undefined) {
        cache.matched.push({ time: row.tMs / 1000, node: matched });
        cache.matchedMs.push(row.tMs);
      }
    }
  }
}
