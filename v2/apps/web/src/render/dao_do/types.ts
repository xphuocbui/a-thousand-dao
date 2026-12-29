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

/** Inner SDF glyph emblem IDs encoded per node instance (`aNodeGlyph`). */
export const GLYPH_STAR = 0;
export const GLYPH_SWORD = 1;
export const GLYPH_FLAME = 2;
export const GLYPH_DROP = 3;
export const GLYPH_MOUNTAIN = 4;
export const GLYPH_LOTUS = 5;
export const GLYPH_BAGUA = 6;
export const GLYPH_LIGHTNING = 7;
export const GLYPH_EYE_SUN = 8;
export const GLYPH_CRESCENT = 9;
export const GLYPH_SHIELD = 10;

/** Node flag bitfield matching `DaoDoTopologyView.node_flags`. */
export const NODE_FLAG_GATED = 1;
export const NODE_FLAG_HAS_CAP = 2;
export const NODE_FLAG_HAS_EFFECT = 4;

/** Edge flag bitfield encoded into `edgeTex.a`. */
export const EDGE_FLAG_GATE = 1;
export const EDGE_FLAG_MOTIF = 2;
export const EDGE_FLAG_ROUTE = 4;
export const EDGE_FLAG_CURVED = 8;
export const EDGE_FLAG_TRUNK = 16;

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

/** Default zoomed-in opening scale matching v1 `open_scale = 54` (`54 / VISUAL_SPREAD`). */
export const DEFAULT_OPEN_SCALE = 41.54;

/** Primary start selector options shown before first allocated mark (matching v1 StartRow). */
export interface DaoStartOption {
  readonly id: number;
  readonly key: string;
  readonly label: string;
  readonly element: string;
}

export const PRIMARY_START_OPTIONS: readonly DaoStartOption[] = [
  { id: 69, key: "tho", label: "Earth start", element: "el:tho" },
  { id: 104, key: "kim", label: "Metal start", element: "el:kim" },
  { id: 133, key: "thuy", label: "Water start", element: "el:thuy" },
];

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
  /** Farthest member mark from the centre (spread world units); see `clusterVisualRadiusWorld` for the drawn size. */
  readonly radius: number;
  readonly isKeystone: boolean;
  /** `MASTERY_GROUP_RGB` index derived from the member marks (`NEUTRAL_GROUP_INDEX` when unknown). */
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
  readonly glyphCodes: Uint8Array;
  readonly clusterIds: Int32Array;
  readonly flags: Uint8Array;
  readonly names: readonly string[];
  readonly areas: readonly string[];
  readonly edgeFromDense: Int32Array;
  readonly edgeToDense: Int32Array;
  /** Optional RGB motif triplets `[r, g, b]` in `0..255` per edge (`edgeCount * 3`). */
  readonly edgeMotifRgb: Uint8Array | null;
  /** Optional circular arc centers `[cx, cy]` in spread world units (`edgeCount * 2`). */
  readonly edgeArcCenters: Float32Array | null;
  /** Bit flags per edge (`EDGE_FLAG_*`). */
  readonly edgeFlags: Uint8Array;
  /** CSR adjacency offsets (`nodeCount + 1`). */
  readonly adjOff: Int32Array;
  /** CSR adjacency dense neighbor targets. */
  readonly adjDst: Int32Array;
  readonly clusters: readonly ClusterHull[];
  readonly clusterIndexById: Map<number, number>;
  readonly nonKeystoneClusterCount: number;
  readonly keystoneClusterCount: number;
  /** Optional primary mod stat hint per dense node for halo classification & 301-Way icon lookup. */
  readonly primaryStats?: readonly string[];
  /** Optional 301-Way metadata used for deterministic painted medallion & halo lookup. */
  readonly wayMeta?: {
    readonly wayId: string;
    readonly category: string;
    readonly element: string | null;
    readonly accentSrgb: readonly [number, number, number];
  };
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
  readonly masteryGroupsByCluster?: ReadonlyMap<number, string>;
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
  /** True for subtle zoomed-in ambient Keystone/Start landmark orientation labels. */
  readonly isAmbient?: boolean;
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
  readonly atlasReady: boolean;
  readonly sheetsLoaded: number;
  readonly halosLoaded: number;
  readonly haloUrlsLoaded: readonly string[];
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

/** Canonical area slug -> palette index (`0..10`). */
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

/** Assigns a crisp thematic SDF glyph emblem ID based on stat hint, area, and node kind. */
export function glyphCodeForNode(
  area: string,
  kindCode: number,
  primaryStat?: string,
): number {
  if (kindCode === NODE_KIND_START) return GLYPH_BAGUA;
  if (primaryStat !== undefined && primaryStat.length > 0) {
    if (
      primaryStat.includes("attack") ||
      primaryStat.includes("pierce") ||
      primaryStat.includes("pen") ||
      primaryStat.includes("sword")
    ) {
      return GLYPH_SWORD;
    }
    if (primaryStat.includes("crit") || primaryStat.includes("accuracy")) {
      return GLYPH_EYE_SUN;
    }
    if (
      primaryStat.includes("block") ||
      primaryStat.includes("defense") ||
      primaryStat.includes("shield") ||
      primaryStat.includes("ward") ||
      primaryStat.includes("resist")
    ) {
      return GLYPH_SHIELD;
    }
    if (primaryStat.includes("speed") || primaryStat.includes("tempo")) {
      return GLYPH_LIGHTNING;
    }
    if (primaryStat.includes("evade") || primaryStat.includes("escape")) {
      return GLYPH_CRESCENT;
    }
    if (
      primaryStat.includes("health") ||
      primaryStat.includes("regen") ||
      primaryStat.includes("healing") ||
      primaryStat.includes("lifespan")
    ) {
      return GLYPH_LOTUS;
    }
    if (primaryStat.includes("linh_luc") || primaryStat.includes("cold")) {
      return GLYPH_DROP;
    }
    if (
      primaryStat.includes("breakthrough") ||
      primaryStat.includes("cultivation") ||
      primaryStat.includes("ngo_tinh") ||
      primaryStat.includes("dao_tam")
    ) {
      return GLYPH_BAGUA;
    }
  }
  switch (area) {
    case "el:hoa":
    case "border:moc:hoa":
      return GLYPH_FLAME;
    case "el:tho":
    case "border:hoa:tho":
      return GLYPH_MOUNTAIN;
    case "el:kim":
    case "border:tho:kim":
      return GLYPH_SWORD;
    case "el:thuy":
    case "border:kim:thuy":
      return GLYPH_DROP;
    case "el:moc":
    case "border:thuy:moc":
      return GLYPH_LOTUS;
    case "var:quang":
      return GLYPH_EYE_SUN;
    case "var:am":
      return GLYPH_CRESCENT;
    case "var:loi":
      return GLYPH_LIGHTNING;
    case "chaos":
      return GLYPH_BAGUA;
    default:
      return GLYPH_STAR;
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

/** Base world radius per node kind sized to match v1 `dao_do_canvas.gd` (`icon_d * 0.5`). */
export function nodeWorldRadius(kindCode: number): number {
  switch (kindCode) {
    case NODE_KIND_START:
      return 0.895;
    case NODE_KIND_KEYSTONE:
      return 0.81;
    case NODE_KIND_NOTABLE:
      return 0.51;
    case NODE_KIND_ROAD:
      return 0.265;
    default:
      return 0.34;
  }
}

/**
 * Area color table encoded as flat normalized RGB floats (`11 * 3` floats, zero `#hex`).
 * Slots: 0=exact/brass, 1=fire, 2=earth, 3=metal, 4=water, 5=wood, 6=light, 7=dark, 8=thunder, 9=wind, 10=chaos.
 */
export const AREA_PALETTE_RGB: readonly [number, number, number][] = [
  [0.84, 0.67, 0.36],
  [0.92, 0.32, 0.22],
  [0.82, 0.56, 0.26],
  [0.86, 0.78, 0.48],
  [0.24, 0.62, 0.94],
  [0.26, 0.76, 0.50],
  [0.96, 0.86, 0.48],
  [0.62, 0.44, 0.84],
  [0.68, 0.46, 0.96],
  [0.42, 0.84, 0.74],
  [0.80, 0.32, 0.72],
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

/** Okabe-Ito replacements for the mastery accents red-green colorblind players confuse, by `MASTERY_GROUP_RGB` index. */
export const CB_MASTERY_ACCENTS: ReadonlyMap<number, readonly [number, number, number]> = new Map([
  [0, [0.90, 0.62, 0.0]], // fire_offense
  [2, [0.34, 0.71, 0.91]], // wood_wind
  [8, [0.84, 0.37, 0.0]], // penetration
  [10, [0.80, 0.47, 0.65]], // vitality_regen
  [15, [0.0, 0.45, 0.70]], // companion
] as const);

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
