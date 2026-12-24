/**
 * VRAM-smart loader & deterministic lookup index for v1's hand-painted Dao Do
 * medallion sprite sheets (`di-sheet-0..3.webp` + `icons.json`) and 60 additive
 * PoE halos (`daodo_halo_*.webp` + `dao_do_halos.json`).
 *
 * Guarantees:
 * - Fetches sheets 0..3 concurrently, prioritizing `di-sheet-3.webp` (79.1% of 8,066 nodes) first.
 * - Decodes sheets sequentially at `SHEET_SCALE_FACTOR` (`0.28x`) to bound RSS during upload.
 * - Decodes lazily loaded halos at `HALO_TARGET_SIZE` (`128x128`, true LRU cap `MAX_CACHED_HALOS = 32`).
 * - Closes every `ImageBitmap` immediately after `renderer.initTexture(tex)`.
 * - Registers every `THREE.Texture` strictly inside `ResourceScope` with abort guards.
 */

import * as THREE from "three";
import type { ResourceScope } from "../resource_scope.js";
import {
  AREA_ATTACK_FAMILY, ATTACK_STATS, CATEGORY_FALLBACKS, CATEGORY_POOLS,
  DEFAULT_HOLE, DEFAULT_TINT_SRGB, ELEMENT_POOLS, ELEMENT_START_KEYS,
  HALO_TARGET_SIZE, HARD_FALLBACK_KEY, ICON_DIAMETER_BY_FRAME,
  MAX_CACHED_HALOS, NOTABLE_STAT_FAMILY, SHEET_COUNT, SHEET_SCALE_FACTOR,
  type AtlasRectEntry, type DaoHaloCatalog, type DaoIconsCatalog,
  type MedallionSpriteEntry, type NodeIconRecord, type SheetMeta, type WayIconContext,
} from "./medallion_tables.js";
import {
  NODE_KIND_KEYSTONE, NODE_KIND_NOTABLE, NODE_KIND_ROAD, NODE_KIND_START, parseRuntimeRgbBytes,
} from "./types.js";

export {
  HALOS_JSON_URL, ICONS_JSON_URL, ICON_DIAMETER_BY_FRAME,
  type DaoHaloCatalog, type DaoIconsCatalog, type MedallionSpriteEntry, type WayIconContext,
} from "./medallion_tables.js";

function srgbToLinear(c: number): number {
  const cl = Math.min(1, Math.max(0, c));
  return cl <= 0.04045 ? cl / 12.92 : Math.pow((cl + 0.055) / 1.055, 2.4);
}

function fnv1a(text: string): number {
  let h = 2166136261;
  for (let i = 0; i < text.length; i += 1) {
    h ^= text.charCodeAt(i);
    h = Math.imul(h, 16777619) & 0x7fffffff;
  }
  return h;
}

function resPathToWebUrl(raw: string): string | null {
  const t = raw.trim();
  if (t.length === 0) return null;
  if (t.startsWith("res://")) return `/${t.slice("res://".length)}`;
  return t.startsWith("/") ? t : `/${t}`;
}

function frameKindFromCode(kc: number): string {
  if (kc === NODE_KIND_START) return "start";
  if (kc === NODE_KIND_KEYSTONE) return "keystone";
  if (kc === NODE_KIND_NOTABLE) return "notable";
  return kc === NODE_KIND_ROAD ? "road" : "small";
}

/** Parses `assets/icons/dao_do/game/icons.json` strictly without throwing on missing fields. */
export function parseIconsCatalog(raw: unknown): DaoIconsCatalog {
  const sheets: SheetMeta[] = [];
  const holeByFrame: Record<string, number> = {};
  const atlas = new Map<string, AtlasRectEntry>();
  const nodes = new Map<number, NodeIconRecord>();
  const keystones: string[] = [];
  const effects: string[] = [];
  const caps: string[] = [];
  const notables: string[] = [];
  const statc: string[] = [];
  if (typeof raw !== "object" || raw === null) {
    return { sheets, holeByFrame, atlas, nodes, keystones, effects, caps, notables, statc };
  }
  const doc = raw as Record<string, unknown>;
  if (Array.isArray(doc["sheets"])) {
    for (const row of doc["sheets"]) {
      if (!Array.isArray(row) || row.length < 3 || typeof row[0] !== "string") continue;
      const w = Number(row[1]);
      const h = Number(row[2]);
      if (Number.isFinite(w) && Number.isFinite(h) && w > 0 && h > 0) {
        sheets.push({ file: row[0], url: `/assets/icons/dao_do/game/${row[0]}`, width: w, height: h });
      }
    }
  }
  if (typeof doc["hole"] === "object" && doc["hole"] !== null) {
    for (const [k, v] of Object.entries(doc["hole"])) {
      if (typeof v === "number" && Number.isFinite(v)) holeByFrame[k] = v;
    }
  }
  if (typeof doc["atlas"] === "object" && doc["atlas"] !== null) {
    for (const [key, val] of Object.entries(doc["atlas"])) {
      if (!Array.isArray(val) || val.length < 4) continue;
      const si = Number(val[0]), x = Number(val[1]), y = Number(val[2]), size = Number(val[3]);
      if (!Number.isFinite(si) || !Number.isFinite(x) || !Number.isFinite(y) || !Number.isFinite(size)) continue;
      atlas.set(key, { sheetIndex: si, x, y, size });
      if (key.startsWith("keystone_")) keystones.push(key);
      else if (key.startsWith("effect_")) effects.push(key);
      else if (key.startsWith("cap_")) caps.push(key);
      else if (key.startsWith("note_")) notables.push(key);
      else if (key.startsWith("statc_")) statc.push(key);
    }
  }
  keystones.sort(); effects.sort(); caps.sort(); notables.sort(); statc.sort();
  if (typeof doc["n"] === "object" && doc["n"] !== null) {
    for (const [rawId, val] of Object.entries(doc["n"])) {
      const id = Number.parseInt(rawId, 10);
      if (!Number.isFinite(id) || !Array.isArray(val) || val.length < 3) continue;
      if (typeof val[0] !== "string" || typeof val[1] !== "string" || typeof val[2] !== "string") continue;
      const rgb = parseRuntimeRgbBytes(val[2]);
      nodes.set(id, {
        iconKey: val[0],
        frameKind: val[1],
        tintSrgb: rgb !== null ? [rgb[0] / 255, rgb[1] / 255, rgb[2] / 255] : DEFAULT_TINT_SRGB,
      });
    }
  }
  return { sheets, holeByFrame, atlas, nodes, keystones, effects, caps, notables, statc };
}

/** Parses `assets/data/dao_do_halos.json` strictly into web `/assets/...` URLs. */
export function parseHaloCatalog(raw: unknown): DaoHaloCatalog {
  const byNodeId = new Map<number, string>();
  const byMasteryGroup = new Map<string, string>();
  const byBorderArea = new Map<string, string>();
  const notableByStatFamily = new Map<string, string>();
  const byAreaFallback = new Map<string, string>();
  let awakeningPulseUrl: string | null = null;
  if (typeof raw !== "object" || raw === null) {
    return { awakeningPulseUrl, byNodeId, byMasteryGroup, byBorderArea, notableByStatFamily, byAreaFallback };
  }
  const doc = raw as Record<string, unknown>;
  if (typeof doc["awakening_pulse"] === "string") awakeningPulseUrl = resPathToWebUrl(doc["awakening_pulse"]);
  if (typeof doc["by_node_id"] === "object" && doc["by_node_id"] !== null) {
    for (const [k, v] of Object.entries(doc["by_node_id"])) {
      const id = Number.parseInt(k, 10);
      const url = Number.isFinite(id) && typeof v === "string" ? resPathToWebUrl(v) : null;
      if (url !== null) byNodeId.set(id, url);
    }
  }
  const copyMap = (src: unknown, dst: Map<string, string>): void => {
    if (typeof src !== "object" || src === null) return;
    for (const [k, v] of Object.entries(src)) {
      const url = typeof v === "string" ? resPathToWebUrl(v) : null;
      if (url !== null) dst.set(k, url);
    }
  };
  copyMap(doc["by_mastery_group"], byMasteryGroup);
  copyMap(doc["by_border_area"], byBorderArea);
  copyMap(doc["notable_by_stat_family"], notableByStatFamily);
  copyMap(doc["by_area_fallback"], byAreaFallback);
  return { awakeningPulseUrl, byNodeId, byMasteryGroup, byBorderArea, notableByStatFamily, byAreaFallback };
}

function makeSpriteEntry(
  catalog: DaoIconsCatalog,
  iconKey: string,
  frameKind: string,
  tintSrgb: readonly [number, number, number],
): MedallionSpriteEntry | null {
  const rect = catalog.atlas.get(iconKey);
  if (rect === undefined) return null;
  const sheet = catalog.sheets[rect.sheetIndex];
  if (sheet === undefined) return null;
  // Inset by ~0.5 downscaled texel (1.0 original px) to avoid neighbor bleeding under LinearFilter.
  const inset = 0.5 / SHEET_SCALE_FACTOR;
  return {
    sheetIndex: rect.sheetIndex,
    u0: (rect.x + inset) / sheet.width,
    v0: (rect.y + inset) / sheet.height,
    u1: (rect.x + rect.size - inset) / sheet.width,
    v1: (rect.y + rect.size - inset) / sheet.height,
    frameKind,
    holeRatio: (catalog.holeByFrame[frameKind] ?? DEFAULT_HOLE) + 0.007,
    diameter: ICON_DIAMETER_BY_FRAME[frameKind] ?? 0.68,
    tintLinear: [srgbToLinear(tintSrgb[0]), srgbToLinear(tintSrgb[1]), srgbToLinear(tintSrgb[2])],
    isCapability: frameKind === "capability",
  };
}

/** Looks up the exact v1 painted medallion rect, hole ratio, and tint for a main Dao Do node. */
export function resolveMainNodeSprite(
  catalog: DaoIconsCatalog | null,
  rawId: number,
  fallbackKind: number,
): MedallionSpriteEntry | null {
  if (catalog === null) return null;
  const rec = catalog.nodes.get(rawId);
  if (rec === undefined) return null;
  return makeSpriteEntry(catalog, rec.iconKey, rec.frameKind || frameKindFromCode(fallbackKind), rec.tintSrgb);
}

/** Deterministic `dao_way_icons.gd`-parity medallion lookup across `icons.json` for 301-Way nodes. */
export function resolveWayNodeSprite(
  catalog: DaoIconsCatalog | null,
  wayMeta: WayIconContext,
  rawId: number,
  kindCode: number,
  label: string,
  primaryStat: string | null,
  accentSrgb: readonly [number, number, number] = DEFAULT_TINT_SRGB,
): MedallionSpriteEntry | null {
  if (catalog === null || catalog.sheets.length === 0) return null;
  const wid = wayMeta.wayId.trim().toLowerCase();
  const cat = wayMeta.category.trim().toLowerCase();
  const elemKey =
    ELEMENT_START_KEYS[wid] !== undefined
      ? wid
      : (wayMeta.element !== null && ELEMENT_START_KEYS[wayMeta.element.toLowerCase()] !== undefined ? wayMeta.element.toLowerCase() : "");
  const frameKind = frameKindFromCode(kindCode);
  const catFb = CATEGORY_FALLBACKS[cat] ?? HARD_FALLBACK_KEY;

  if (kindCode === NODE_KIND_START) {
    const startKey = elemKey !== "" ? ELEMENT_START_KEYS[elemKey] : undefined;
    return (startKey !== undefined ? makeSpriteEntry(catalog, startKey, "start", accentSrgb) : null)
      ?? makeSpriteEntry(catalog, catFb, "start", accentSrgb)
      ?? makeSpriteEntry(catalog, HARD_FALLBACK_KEY, "start", accentSrgb);
  }
  if (kindCode === NODE_KIND_KEYSTONE) {
    const pool: string[] = [];
    for (const k of ELEMENT_POOLS[elemKey] ?? []) if (k.startsWith("keystone_")) pool.push(k);
    for (const k of CATEGORY_POOLS[cat] ?? []) if (k.startsWith("keystone_") && !pool.includes(k)) pool.push(k);
    const active = pool.length >= 4 ? pool : catalog.keystones;
    const pick = active.length > 0 ? active[fnv1a(`${wid}|cap|${rawId}|${label}`) % active.length] : undefined;
    return (pick !== undefined ? makeSpriteEntry(catalog, pick, "keystone", accentSrgb) : null)
      ?? makeSpriteEntry(catalog, catFb, "keystone", accentSrgb);
  }
  if (kindCode === NODE_KIND_ROAD || frameKind === "small") {
    if (primaryStat !== null && primaryStat.length > 0 && catalog.atlas.has(`statc_${primaryStat}_small`)) {
      const hit = makeSpriteEntry(catalog, `statc_${primaryStat}_small`, "small", accentSrgb);
      if (hit !== null) return hit;
    }
    if (kindCode === NODE_KIND_ROAD) {
      const rKey = `road_${elemKey !== "" ? elemKey : "hub"}_${fnv1a(`${wid}|${rawId}`) % 2}`;
      const hit = makeSpriteEntry(catalog, rKey, "road", accentSrgb) ?? makeSpriteEntry(catalog, "road_hub_0", "road", accentSrgb);
      if (hit !== null) return hit;
    }
    const pick = catalog.statc.length > 0 ? catalog.statc[fnv1a(`${wid}|small|${rawId}|${cat}`) % catalog.statc.length] : undefined;
    if (pick !== undefined) {
      const hit = makeSpriteEntry(catalog, pick, "small", accentSrgb);
      if (hit !== null) return hit;
    }
  }
  const poolN: string[] = [];
  for (const k of ELEMENT_POOLS[elemKey] ?? []) if (k.startsWith("note_") || k.startsWith("effect_")) poolN.push(k);
  for (const k of CATEGORY_POOLS[cat] ?? []) {
    if ((k.startsWith("note_") || k.startsWith("effect_") || k.startsWith("cap_")) && !poolN.includes(k)) poolN.push(k);
  }
  const activeN = poolN.length > 0 ? poolN : [...catalog.effects, ...catalog.notables.slice(0, 64)];
  const pickN = activeN.length > 0 ? activeN[fnv1a(`${wid}|notable|${rawId}|${label}`) % activeN.length] : undefined;
  return (pickN !== undefined ? makeSpriteEntry(catalog, pickN, "notable", accentSrgb) : null)
    ?? makeSpriteEntry(catalog, catFb, frameKind, accentSrgb)
    ?? makeSpriteEntry(catalog, HARD_FALLBACK_KEY, frameKind, accentSrgb);
}

/** Resolves the exact v1 painted additive halo Web URL for a Dao Do node (`null` for small/road). */
export function resolveNodeHaloUrl(
  catalog: DaoHaloCatalog | null,
  rawId: number,
  kindCode: number,
  area: string,
  primaryStat: string | null,
): string | null {
  if (catalog === null) return null;
  const direct = catalog.byNodeId.get(rawId);
  if (direct !== undefined) return direct;
  if (kindCode !== NODE_KIND_NOTABLE && kindCode !== NODE_KIND_KEYSTONE && kindCode !== NODE_KIND_START) return null;
  if (area.startsWith("border:")) {
    const bHit = catalog.byBorderArea.get(area);
    if (bHit !== undefined) return bHit;
    const parts = area.split(":");
    if (parts.length === 3) {
      const revHit = catalog.byBorderArea.get(`border:${parts[2]}:${parts[1]}`);
      if (revHit !== undefined) return revHit;
    }
  }
  if (primaryStat !== null && primaryStat.length > 0) {
    const fam = ATTACK_STATS.has(primaryStat) ? (AREA_ATTACK_FAMILY[area] ?? "attack_metal") : (NOTABLE_STAT_FAMILY[primaryStat] ?? "");
    const fHit = fam.length > 0 ? catalog.notableByStatFamily.get(fam) : undefined;
    if (fHit !== undefined) return fHit;
  }
  return catalog.byAreaFallback.get(area) ?? catalog.byAreaFallback.get("exact") ?? null;
}

/** Resolves the additive halo URL for a committed cluster mastery group. */
export function resolveClusterHaloUrl(catalog: DaoHaloCatalog | null, groupId: string): string | null {
  if (catalog === null || groupId.length === 0) return null;
  return catalog.byMasteryGroup.get(groupId) ?? null;
}

/** Resolves the additive halo URL for a 301-Way Start or Capstone node. */
export function resolveWayNodeHaloUrl(
  catalog: DaoHaloCatalog | null,
  wayMeta: WayIconContext,
  kindCode: number,
): string | null {
  if (catalog === null || (kindCode !== NODE_KIND_START && kindCode !== NODE_KIND_KEYSTONE)) return null;
  const elem = wayMeta.element ?? (ELEMENT_START_KEYS[wayMeta.wayId] !== undefined ? wayMeta.wayId : null);
  const key = elem === "hoa" || elem === "kim" || elem === "moc" || elem === "thuy" || elem === "tho"
    ? `el:${elem}`
    : elem === "loi" || elem === "quang" || elem === "am" || elem === "phong"
      ? `var:${elem}`
      : wayMeta.category === "heaven"
        ? "var:quang"
        : wayMeta.category === "soul" || wayMeta.category === "rules"
          ? "var:am"
          : wayMeta.category === "element"
            ? "el:thuy"
            : "exact";
  return catalog.byAreaFallback.get(key) ?? catalog.byAreaFallback.get("exact") ?? null;
}

async function decodeDownscaledBitmap(blob: Blob, targetW: number, targetH: number): Promise<ImageBitmap> {
  try {
    return await createImageBitmap(blob, {
      resizeWidth: targetW,
      resizeHeight: targetH,
      resizeQuality: "high",
      premultiplyAlpha: "none",
    });
  } catch {
    const full = await createImageBitmap(blob, { premultiplyAlpha: "none" });
    try {
      if (typeof OffscreenCanvas !== "undefined") {
        const oc = new OffscreenCanvas(targetW, targetH);
        const ctx = oc.getContext("2d");
        if (ctx !== null) {
          ctx.imageSmoothingEnabled = true;
          ctx.imageSmoothingQuality = "high";
          ctx.drawImage(full, 0, 0, targetW, targetH);
          return oc.transferToImageBitmap();
        }
      }
      return full;
    } finally {
      if (typeof OffscreenCanvas !== "undefined") full.close();
    }
  }
}

function uploadAndReleaseBitmap(
  scope: ResourceScope,
  renderer: THREE.WebGLRenderer | null,
  bitmap: ImageBitmap,
): THREE.Texture {
  const tex = scope.createTexture();
  tex.flipY = false;
  tex.premultiplyAlpha = false;
  tex.generateMipmaps = false;
  tex.minFilter = THREE.LinearFilter;
  tex.magFilter = THREE.LinearFilter;
  tex.wrapS = THREE.ClampToEdgeWrapping;
  tex.wrapT = THREE.ClampToEdgeWrapping;
  tex.colorSpace = THREE.SRGBColorSpace;
  tex.image = bitmap;
  tex.needsUpdate = true;
  if (renderer !== null) {
    renderer.initTexture(tex);
    // Drop decoded CPU bitmap immediately so Electron renderer RSS does not double-buffer VRAM.
    bitmap.close();
    tex.image = null;
  } else {
    scope.onDispose(() => { bitmap.close(); });
  }
  return tex;
}

/** Sheet load priority order: sheet 3 holds 6,381 / 8,066 (79.1%) of all Dao Do nodes. */
const SHEET_LOAD_ORDER: readonly number[] = [3, 0, 1, 2];

/** Concurrent-fetch, priority-decoded medallion sheet loader owned strictly by a `ResourceScope`. */
export class MedallionAtlasLoader {
  private readonly textures: Array<THREE.Texture | null> = [null, null, null, null];
  private readonly abortCtrl = new AbortController();
  private readonly scope: ResourceScope;
  private disposed = false;
  private loading = false;
  private finished = false;
  private loadedCount = 0;

  constructor(scope: ResourceScope) {
    this.scope = scope;
    scope.onDispose(() => {
      this.disposed = true;
      this.abortCtrl.abort();
      for (let i = 0; i < this.textures.length; i += 1) this.textures[i] = null;
      this.loadedCount = 0;
    });
  }

  getTexture(sheetIndex: number): THREE.Texture | null { return this.textures[sheetIndex] ?? null; }
  getLoadedCount(): number { return this.loadedCount; }
  isReady(): boolean { return this.loadedCount >= SHEET_COUNT || this.finished; }

  /** Fetches sheets 0..3 concurrently and decodes/uploads sequentially starting with sheet 3. */
  async loadSheets(
    catalog: DaoIconsCatalog,
    renderer: THREE.WebGLRenderer | null,
    onSheetReady: (sheetIndex: number, texture: THREE.Texture) => void,
  ): Promise<void> {
    if (this.loading || this.disposed || this.finished) return;
    this.loading = true;
    try {
      const order: number[] = [];
      for (const idx of SHEET_LOAD_ORDER) {
        if (idx < catalog.sheets.length && idx < SHEET_COUNT && this.textures[idx] === null) {
          order.push(idx);
        }
      }
      for (let i = 0; i < catalog.sheets.length && i < SHEET_COUNT; i += 1) {
        if (!order.includes(i) && this.textures[i] === null) order.push(i);
      }
      const blobPromises = new Map<number, Promise<Blob | null>>();
      for (const idx of order) {
        const meta = catalog.sheets[idx];
        if (meta === undefined) continue;
        blobPromises.set(
          idx,
          fetch(meta.url, { signal: this.abortCtrl.signal })
            .then((res) => (res.ok ? res.blob() : null))
            .catch(() => null),
        );
      }
      for (const idx of order) {
        if (this.disposed || this.textures[idx] !== null) continue;
        const meta = catalog.sheets[idx];
        const blobPromise = blobPromises.get(idx);
        if (meta === undefined || blobPromise === undefined) continue;
        const blob = await blobPromise;
        if (this.disposed || blob === null) continue;
        const tw = Math.max(1, Math.round(meta.width * SHEET_SCALE_FACTOR));
        const th = Math.max(1, Math.round(meta.height * SHEET_SCALE_FACTOR));
        const bitmap = await decodeDownscaledBitmap(blob, tw, th);
        if (this.disposed) { bitmap.close(); return; }
        const tex = uploadAndReleaseBitmap(this.scope, renderer, bitmap);
        this.textures[idx] = tex;
        this.loadedCount += 1;
        onSheetReady(idx, tex);
      }
    } catch (err: unknown) {
      if (this.disposed || (err instanceof DOMException && err.name === "AbortError")) return;
    } finally {
      this.loading = false;
      if (!this.disposed) this.finished = true;
    }
  }
}

/** Lazy on-demand true-LRU cache of `HALO_TARGET_SIZE` (`128x128`) additive halo textures. */
interface HaloWaiter {
  readonly onReady: (url: string, texture: THREE.Texture) => void;
  readonly onSettled?: () => void;
}

export class HaloTextureCache {
  private readonly loaded = new Map<string, THREE.Texture>();
  private readonly inFlight = new Map<string, HaloWaiter[]>();
  private readonly abortCtrl = new AbortController();
  private readonly scope: ResourceScope;
  private readonly maxEntries: number;
  private disposed = false;

  constructor(scope: ResourceScope, maxEntries: number = MAX_CACHED_HALOS) {
    this.scope = scope;
    this.maxEntries = Math.max(1, Math.floor(maxEntries));
    scope.onDispose(() => {
      this.disposed = true;
      this.abortCtrl.abort();
      this.loaded.clear();
      this.inFlight.clear();
    });
  }

  get(url: string): THREE.Texture | null {
    const tex = this.loaded.get(url);
    if (tex === undefined) return null;
    // Refresh recency at the Map tail for true LRU eviction.
    this.loaded.delete(url);
    this.loaded.set(url, tex);
    return tex;
  }

  loadedCount(): number { return this.loaded.size; }
  pendingCount(): number { return this.inFlight.size; }
  loadedUrls(): string[] { return Array.from(this.loaded.keys()); }

  /** Requests `url` lazily; evicts & disposes least-recently-used textures when over cap. */
  request(
    url: string,
    renderer: THREE.WebGLRenderer | null,
    onReady: (url: string, texture: THREE.Texture) => void,
    onSettled?: () => void,
  ): void {
    if (this.disposed || url.length === 0) return;
    const existing = this.get(url);
    if (existing !== null) { onReady(url, existing); return; }
    const waiter: HaloWaiter = onSettled !== undefined ? { onReady, onSettled } : { onReady };
    const queued = this.inFlight.get(url);
    if (queued !== undefined) {
      if (!queued.some((w) => w.onReady === onReady && w.onSettled === onSettled)) {
        queued.push(waiter);
      }
      return;
    }
    this.evictIfNeeded(this.maxEntries - 1 - this.inFlight.size);
    this.inFlight.set(url, [waiter]);
    void (async () => {
      let uploaded: THREE.Texture | null = null;
      try {
        const res = await fetch(url, { signal: this.abortCtrl.signal });
        if (!res.ok) return;
        const blob = await res.blob();
        if (this.disposed) return;
        const bitmap = await decodeDownscaledBitmap(blob, HALO_TARGET_SIZE, HALO_TARGET_SIZE);
        if (this.disposed) { bitmap.close(); return; }
        uploaded = uploadAndReleaseBitmap(this.scope, renderer, bitmap);
        this.loaded.set(url, uploaded);
        this.evictIfNeeded(this.maxEntries);
      } catch (err: unknown) {
        if (this.disposed || (err instanceof DOMException && err.name === "AbortError")) return;
      } finally {
        const waiters = this.inFlight.get(url) ?? [];
        this.inFlight.delete(url);
        if (!this.disposed) {
          for (const w of waiters) {
            if (uploaded !== null) w.onReady(url, uploaded);
            w.onSettled?.();
          }
        }
      }
    })();
  }

  private evictIfNeeded(maxLoaded: number): void {
    const target = Math.max(0, maxLoaded);
    while (this.loaded.size > target) {
      const oldestKey = this.loaded.keys().next().value;
      if (oldestKey === undefined) break;
      const tex = this.loaded.get(oldestKey);
      this.loaded.delete(oldestKey);
      tex?.dispose();
    }
  }
}
