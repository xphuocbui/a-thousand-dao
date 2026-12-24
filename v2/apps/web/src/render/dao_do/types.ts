/**
 * Pure data contracts and numeric palette tables for the Dao Do / 301-Way WebGL renderer.
 *
 * Strictly zero React imports, zero Three.js GPU allocations, and zero `#hex` literals.
 */

import type { RenderStats } from "../webgl_host.js";

/** Numeric node kinds encoded into GPU instance attributes and `DataTexture`. */
export const NODE_KIND_SMALL = 0;
export const NODE_KIND_ROAD = 1;
export const NODE_KIND_NOTABLE = 2;
export const NODE_KIND_KEYSTONE = 3;
export const NODE_KIND_START = 4;

/** Node flag bitfield matching `DaoDoTopologyView.node_flags`. */
export const NODE_FLAG_GATED = 1;
export const NODE_FLAG_HAS_CAP = 2;
export const NODE_FLAG_HAS_EFFECT = 4;

/** Node allocation states written to `stateTex.r` (0..255). */
export const NODE_STATE_UNALLOCATED = 0;
export const NODE_STATE_FRONTIER = 1;
export const NODE_STATE_PLANNED = 2;
export const NODE_STATE_OPEN = 3;
export const NODE_STATE_START_OPEN = 4;

/** Node highlight bitmask written to `stateTex.g` (0..255). */
export const NODE_HI_MATCH = 1;
export const NODE_HI_DIM = 2;
export const NODE_HI_HOVER = 4;
export const NODE_HI_SELECTED = 8;
export const NODE_HI_GATED = 16;
export const NODE_HI_CAP = 32;
export const NODE_HI_EFFECT = 64;
export const NODE_HI_MASTERY_CLUSTER = 128;

/** Visual spread matching frozen oracle `dao_do_canvas.gd` (`VISUAL_SPREAD = 1.30`). */
export const VISUAL_SPREAD = 1.30;

/** Compact axis-aligned bounding box in world space. */
export interface WorldBounds {
  readonly minX: number;
  readonly maxX: number;
  readonly minY: number;
  readonly maxY: number;
}

/** Cluster hull metadata for mastery halo instancing. */
export interface ClusterHull {
  readonly clusterId: number;
  readonly cx: number;
  readonly cy: number;
  readonly radius: number;
  readonly isKeystone: boolean;
  readonly groupIndex: number;
}

/** Normalized graph payload shared by the 8,066-node Dao Do map and all 301 Dao Ways. */
export interface GraphScenePayload {
  readonly mode: "main" | "way";
  readonly id: string;
  readonly nodeCount: number;
  readonly edgeCount: number;
  readonly rawIds: Int32Array;
  readonly denseByRaw: Map<number, number>;
  readonly posX: Float32Array;
  readonly posY: Float32Array;
  readonly kindCodes: Uint8Array;
  readonly areaCodes: Uint8Array;
  readonly clusterIds: Int32Array;
  readonly flags: Uint8Array;
  readonly names: readonly string[];
  readonly areas: readonly string[];
  readonly edgeFromDense: Int32Array;
  readonly edgeToDense: Int32Array;
  /** Optional RGB motif triplets `[r, g, b]` in `0..255` per edge (`edgeCount * 3`). */
  readonly edgeMotifRgb: Uint8Array | null;
  /** Bit flags per edge (`1` = Chaos gate crossing, `2` = has motif color). */
  readonly edgeFlags: Uint8Array;
  /** CSR adjacency offsets (`nodeCount + 1`). */
  readonly adjOff: Int32Array;
  /** CSR adjacency dense neighbor targets. */
  readonly adjDst: Int32Array;
  readonly clusters: readonly ClusterHull[];
  readonly clusterIndexById: Map<number, number>;
  readonly nonKeystoneClusterCount: number;
  readonly keystoneClusterCount: number;
  readonly bounds: WorldBounds;
  readonly startDenseIndex: number;
}

/** Dynamic state overlay uploaded to the GPU `DataTexture` in `< 0.5 ms`. */
export interface GraphStateOverlay {
  readonly openIds: ReadonlySet<number>;
  readonly startId: number | null;
  readonly plannedIds: ReadonlySet<number>;
  readonly routeIds: readonly number[];
  readonly matchIds: ReadonlySet<number> | null;
  readonly filterActive: boolean;
  readonly hoverRawId: number | null;
  readonly selectedRawId: number | null;
  readonly chaosGateOpen: boolean;
  readonly activeMasteryClusters: ReadonlySet<number>;
  readonly unlockedMasteryClusters: ReadonlySet<number>;
  readonly hoveredClusterId: number | null;
  readonly reducedMotion: boolean;
  readonly colorblind: boolean;
  readonly masteryMode: boolean;
}

/** Screen-space projected label emitted to React's fixed `<= 60` DOM pool. */
export interface ProjectedNodeLabel {
  readonly rawId: number;
  readonly text: string;
  readonly kindCode: number;
  readonly screenX: number;
  readonly screenY: number;
  readonly isOpen: boolean;
  readonly isMatch: boolean;
  readonly isSelected: boolean;
}

/** Camera snapshot exposed to minimap, labels, and tests. */
export interface DaoCameraState {
  readonly centerX: number;
  readonly centerY: number;
  readonly scale: number;
  readonly viewportWidth: number;
  readonly viewportHeight: number;
  readonly minScale: number;
  readonly maxScale: number;
}

/** World-space visible rectangle for minimap framing. */
export interface WorldRect {
  readonly minX: number;
  readonly maxX: number;
  readonly minY: number;
  readonly maxY: number;
}

/** Pick result returned by CPU O(1) spatial grid hash. */
export interface DaoPickResult {
  readonly nodeDense: number;
  readonly nodeRawId: number | null;
  readonly clusterId: number | null;
}

/** Renderer telemetry snapshot for E2E verification and leak checks. */
export interface DaoSceneStats {
  readonly mode: "main" | "way";
  readonly graphId: string;
  readonly nodeCount: number;
  readonly edgeCount: number;
  readonly clusterCount: number;
  readonly nonKeystoneClusterCount: number;
  readonly keystoneClusterCount: number;
  readonly lastStateUploadMs: number;
  readonly renderCount: number;
  readonly labelCount: number;
  readonly camera: DaoCameraState;
  readonly render: RenderStats;
}

/** Callbacks pushed from pure `DaoDoScene` to React UI layer. */
export interface DaoSceneCallbacks {
  readonly onHover?: (pick: DaoPickResult, screenX: number, screenY: number) => void;
  readonly onClick?: (pick: DaoPickResult, screenX: number, screenY: number) => void;
  readonly onViewUpdate?: (
    camera: DaoCameraState,
    viewportRect: WorldRect,
    labels: readonly ProjectedNodeLabel[],
  ) => void;
}

/** Canonical area slug -> palette index (`0..15`). */
export function areaCodeForSlug(area: string): number {
  switch (area) {
    case "el:hoa":
    case "border:moc:hoa":
      return 1;
    case "el:tho":
    case "border:hoa:tho":
      return 2;
    case "el:kim":
    case "border:tho:kim":
      return 3;
    case "el:thuy":
    case "border:kim:thuy":
      return 4;
    case "el:moc":
    case "border:thuy:moc":
      return 5;
    case "var:quang":
      return 6;
    case "var:am":
      return 7;
    case "var:loi":
      return 8;
    case "var:phong":
      return 9;
    case "chaos":
      return 10;
    default:
      return 0;
  }
}

/** Converts a node kind string (`"start"`, `"keystone"`, `"notable"`, `"road"`, `"small"`, or Way char codes). */
export function nodeKindCode(kind: string): number {
  switch (kind) {
    case "start":
    case "S":
      return NODE_KIND_START;
    case "keystone":
    case "K":
      return NODE_KIND_KEYSTONE;
    case "notable":
    case "N":
      return NODE_KIND_NOTABLE;
    case "road":
    case "R":
      return NODE_KIND_ROAD;
    default:
      return NODE_KIND_SMALL;
  }
}

/** Base world diameter per node kind (scaled inversely by `VISUAL_SPREAD` matching oracle). */
export function nodeWorldRadius(kindCode: number): number {
  switch (kindCode) {
    case NODE_KIND_START:
      return 0.90;
    case NODE_KIND_KEYSTONE:
      return 0.80;
    case NODE_KIND_NOTABLE:
      return 0.52;
    case NODE_KIND_ROAD:
      return 0.28;
    default:
      return 0.34;
  }
}

/**
 * Area color table encoded as flat normalized RGB floats (`11 * 3` floats, zero `#hex`).
 * Slots: 0=exact/brass, 1=fire, 2=earth, 3=metal, 4=water, 5=wood, 6=light, 7=dark, 8=thunder, 9=wind, 10=chaos.
 */
export const AREA_PALETTE_RGB: readonly [number, number, number][] = [
  [0.79, 0.64, 0.35],
  [0.91, 0.42, 0.24],
  [0.78, 0.61, 0.35],
  [0.87, 0.76, 0.40],
  [0.33, 0.60, 0.89],
  [0.36, 0.75, 0.45],
  [0.94, 0.85, 0.48],
  [0.56, 0.58, 0.77],
  [0.68, 0.50, 0.94],
  [0.48, 0.80, 0.72],
  [0.78, 0.77, 0.82],
];

/** Okabe-Ito colorblind replacements for fire (1) and wood (5). */
export const CB_FIRE_RGB: readonly [number, number, number] = [0.90, 0.62, 0.0];
export const CB_WOOD_RGB: readonly [number, number, number] = [0.34, 0.71, 0.91];

/** Canonical 19 mastery group accent colors encoded as normalized RGB triplets. */
export const MASTERY_GROUP_RGB: readonly [number, number, number][] = [
  [0.91, 0.42, 0.23],
  [0.24, 0.65, 0.84],
  [0.29, 0.72, 0.42],
  [0.78, 0.61, 0.33],
  [0.78, 0.82, 0.86],
  [0.66, 0.45, 0.91],
  [0.95, 0.72, 0.29],
  [0.36, 0.78, 0.72],
  [0.88, 0.33, 0.33],
  [0.62, 0.36, 0.82],
  [0.85, 0.31, 0.40],
  [0.24, 0.49, 0.92],
  [0.83, 0.64, 0.29],
  [0.42, 0.50, 0.66],
  [0.56, 0.42, 0.90],
  [0.30, 0.69, 0.53],
  [0.84, 0.54, 0.27],
  [0.88, 0.76, 0.40],
  [0.48, 0.72, 0.91],
];

/** Deterministic power-of-two texture dimensions covering `count` entries. */
export function chooseTextureDims(count: number, minWidth = 64): {
  readonly width: number;
  readonly height: number;
} {
  const safe = Math.max(count, 1);
  let width = minWidth;
  while (width * width < safe && width < 256) {
    width *= 2;
  }
  const height = Math.max(1, Math.ceil(safe / width));
  let powH = 1;
  while (powH < height) {
    powH *= 2;
  }
  return { width, height: powH };
}

/** Parses a 6-digit hex color string coming from runtime JSON into `[r, g, b]` bytes (`0..255`). */
export function parseRuntimeRgbBytes(raw: string): readonly [number, number, number] | null {
  const trimmed = raw.trim();
  const offset = trimmed.charCodeAt(0) === 35 ? 1 : 0;
  if (trimmed.length - offset !== 6) {
    return null;
  }
  const value = Number.parseInt(trimmed.slice(offset), 16);
  if (!Number.isFinite(value)) {
    return null;
  }
  return [(value >> 16) & 255, (value >> 8) & 255, value & 255];
}
