/**
 * Cultivation World Compendium — High-Resolution Cartography Engine (`window.WorldMapEngine`).
 *
 * Shared Canvas2D world map engine for `site/history/index.html` and `site/places/index.html`.
 * Pairs with `site/data/map_geo.data.js` (`window.MAP_GEO_DATA`) and `site/assets/shell.js`
 * (`window.SiteShell`).
 *
 * ============================================================================
 * API CONTRACT (for Phase B: History Chronicle & Places Atlas)
 * ============================================================================
 *
 * Script load order on any map page (`site/<section>/index.html`):
 *   <script src="../assets/config.js"></script>
 *   <script src="../assets/shell.js"></script>
 *   <script src="../data/map_geo.data.js"></script>
 *   <script src="../assets/world_map.js"></script>
 *
 * Instantiation:
 *   const map = new WorldMapEngine({
 *     canvas: HTMLCanvasElement,          // required
 *     container?: HTMLElement,            // optional (defaults to canvas.parentElement)
 *     geo?: window.MAP_GEO_DATA,          // optional (defaults to window.MAP_GEO_DATA)
 *     mode?: "paper" | "relief",          // default "paper" ("overview" aliases to "paper")
 *     enablePaperHi?: boolean,            // default true (streams 48px/tile chunks past 11 px/tile)
 *     paperHiThresholdPx?: number,        // default 11 (physical px/tile trigger for paper_hi)
 *     paperHiCacheSize?: number,          // default 44 (LRU tile cache size)
 *     minFitScale?: number,               // default 0.95 (1.0 = fit whole continent in viewport)
 *     maxFitScalePaper?: number,          // default 4.5 (crisp comfort zoom cap in paper+hi mode)
 *     maxFitScaleRelief?: number,         // default 3.0 (crisp comfort zoom cap in relief mode)
 *     maxNativeRatioPaper?: number,       // default 0.90 (never exceed 0.90x native 25,920px tiles)
 *     maxNativeRatioRelief?: number,      // default 1.05 (never exceed 1.05x native 6,480px relief)
 *     fitPadding?: number,                // default 0 (CSS px inset on fit)
 *     backdropDark?: string,              // default "#120e0b"
 *     backdropLight?: string,             // default "#dfd3bc"
 *     interactive?: boolean,              // default true (wheel, drag pan, pinch zoom, dblclick)
 *     onRender?: (ctx, view, engine) => void,  // overlay draw hook called after base map & paper_hi
 *     onViewChange?: (view, zoomInfo) => void, // fires whenever pan/zoom/mode/size changes
 *     onZoomLimit?: (zoomInfo) => void,        // fires when hitting min or max crisp zoom clamp
 *     onClick?: (info, event) => void,         // clean click: { sx, sy, nx, ny, regionId }
 *     onHover?: (info, event) => void,         // pointer move: { sx, sy, nx, ny, regionId }
 *     onHoverLeave?: () => void,
 *     onLoadChange?: (status) => void          // { loading, ready, failed, mode }
 *   });
 *   // Also available: WorldMapEngine.create(options)
 *
 * Instance Methods:
 *   map.setMode("paper" | "relief")       -> switches layer; smoothly clamps zoom if needed
 *   map.getMode()                         -> "paper" | "relief"
 *   map.setOnRender(fn)                   -> updates overlay render callback
 *   map.fit(animate?)                     -> resets camera to full continent fit (zoom = 1.0)
 *   map.flyTo(nx, ny, targetZoom?, durationMs?)
 *                                         -> cubic-eased pan/zoom to normalized [0..1] coords
 *   map.fitToBounds(x0, y0, x1, y1, paddingFrac?, durationMs?)
 *                                         -> frames a normalized bounding box (e.g. a region/sect)
 *   map.zoomBy(factor, cx?, cy?, animate?)-> zooms around (cx, cy) CSS px (defaults to canvas center)
 *   map.setZoom(zoom, cx?, cy?)           -> sets clamped fit-relative zoom
 *   map.getMaxZoom(mode?)                 -> anti-blur maximum fit-relative zoom for active/given mode
 *   map.getZoomInfo()                     -> { zoom, minZoom, maxZoom, fitPercent, atMin, atMax,
 *                                              pxPerTile, physPxPerTile, mode, hiActive,
 *                                              hiLoaded, hiPending }
 *   map.getView()                         -> current view snapshot:
 *                                            { width, height, dpr, fitW, fitH, drawW, drawH,
 *                                              tx, ty, zoom, minZoom, maxZoom, atMinZoom, atMaxZoom,
 *                                              pxPerTile, physPxPerTile, mode, hiActive,
 *                                              gridW, gridH,
 *                                              worldToScreen(nx, ny), screenToWorld(sx, sy),
 *                                              tileToScreen(tx, ty), screenToTile(sx, sy),
 *                                              isVisible(nx, ny, padPx?) }
 *   map.resize()                          -> syncs HiDPI canvas buffer to container dimensions
 *   map.requestRender()                   -> schedules a single rAF redraw
 *   map.renderNow()                       -> renders synchronously (useful in headless checks)
 *   map.hitTestRegion(nx, ny)             -> returns region ID 1..20 or 0 (water)
 *   map.drawTerritories(opts)             -> convenience wrapper calling WorldMapEngine.drawTerritories
 *   map.drawEventBeacon(nx, ny, color, progress01)
 *   map.getSymbolImage(key)               -> returns cached HTMLImageElement (or null while loading)
 *   map.drawSymbol(key, sx, sy, sizePx, opts?)
 *   map.destroy()                         -> removes listeners, ResizeObserver, and cancels rAF
 *
 * Static Helpers (usable directly on any Canvas2D context):
 *   WorldMapEngine.drawTerritories(ctx, view, {
 *     regionOwners,         // Object or Map: { [regionId]: sectId | "" | null }
 *     sectMeta,             // Object or Map: { [sectId]: { name?, name_en?, name_vi?, name_han?, color } }
 *     showWash?: true,      // soft translucent sect heraldry polygon fill
 *     showSectBorders?: true,   // CK3-style dual-sided colored ribbons + dark lacquer casing
 *     showRegionBorders?: true, // fine dashed internal borders between same-sect regions
 *     showSectLabels?: true,    // calligraphic territory names placed inside sect landmass
 *     flashRegions?: Set | Array | Object | Map, // regions pulsing after a border change
 *     highlightSectId?: string | null,           // emphasizes one sect's borders & wash
 *     highlightRegionId?: number | null,         // outlines one focused region in burnished gold
 *     washAlpha?: number,   // override default polygon wash opacity (0.20 paper / 0.14 relief)
 *     labelMinZoom?: number,
 *     labelMaxZoom?: number,
 *     geo?: window.MAP_GEO_DATA
 *   })
 *   WorldMapEngine.drawEventBeacon(ctx, view, nx, ny, color, progress01)
 *   WorldMapEngine.getSymbolImage(key, onLoad?) -> HTMLImageElement | null (when decoded & ready)
 *   WorldMapEngine.getSymbolRecord(key, onLoad?)-> { key, url, img, loaded, failed }
 *   WorldMapEngine.preloadSymbols(keys?, onEachLoad?)
 *   WorldMapEngine.drawSymbol(ctx, key, sx, sy, sizePx, opts?)
 *   WorldMapEngine.pointInRegion(nx, ny, regionId, geo?) -> boolean
 *   WorldMapEngine.hitTestRegion(nx, ny, geo?)           -> number (1..20 or 0)
 *   WorldMapEngine.getGeoData()                          -> window.MAP_GEO_DATA | null
 * ============================================================================
 */
(function (global) {
  "use strict";

  const DEFAULT_GRID_W = 540;
  const DEFAULT_GRID_H = 360;
  const MAX_DPR = 2.5;
  const MAX_CONCURRENT_TILES = 6;
  const TILE_FADE_MS = 220;
  const DRAG_THRESHOLD_PX = 5;

  /* ========================================================================
   * Shared Environment & Color Utilities
   * ======================================================================== */

  function shell() {
    return global.SiteShell || null;
  }

  function resolveMediaUrl(relFromAssets) {
    if (!relFromAssets) return "";
    const s = shell();
    if (s && typeof s.mediaUrl === "function") {
      return s.mediaUrl(relFromAssets);
    }
    const clean = String(relFromAssets).replace(/^\/+/, "").replace(/^assets\//, "");
    const cfg = global.SITE_CONFIG || { mediaBaseFromPage: "../../assets" };
    const base = (cfg.mediaBaseFromPage || "../../assets").replace(/\/+$/, "");
    return base + "/" + clean;
  }

  function currentTheme() {
    const s = shell();
    if (s && typeof s.theme === "function") return s.theme();
    return document.documentElement.getAttribute("data-theme") === "light" ? "light" : "dark";
  }

  function currentLang() {
    const s = shell();
    if (s && typeof s.lang === "function") return s.lang();
    return document.documentElement.lang === "vi" ? "vi" : "en";
  }

  function tr(en, vi) {
    const s = shell();
    if (s && typeof s.t === "function") return s.t(en, vi);
    return currentLang() === "vi" && vi ? vi : en;
  }

  function prefersReducedMotion() {
    try {
      return Boolean(global.matchMedia && global.matchMedia("(prefers-reduced-motion: reduce)").matches);
    } catch (_) {
      return false;
    }
  }

  function clamp(v, lo, hi) {
    return v < lo ? lo : (v > hi ? hi : v);
  }

  function easeInOutCubic(t) {
    return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
  }

  function easeOutCubic(t) {
    return 1 - Math.pow(1 - t, 3);
  }

  const _colorParseCache = Object.create(null);

  function parseHexRgb(color) {
    if (!color || typeof color !== "string") return [213, 163, 86];
    if (_colorParseCache[color]) return _colorParseCache[color];
    let r = 213, g = 163, b = 86;
    const c = color.trim();
    if (c[0] === "#") {
      const hex = c.slice(1);
      if (hex.length === 3) {
        r = parseInt(hex[0] + hex[0], 16);
        g = parseInt(hex[1] + hex[1], 16);
        b = parseInt(hex[2] + hex[2], 16);
      } else if (hex.length >= 6) {
        r = parseInt(hex.slice(0, 2), 16);
        g = parseInt(hex.slice(2, 4), 16);
        b = parseInt(hex.slice(4, 6), 16);
      }
    } else {
      const m = c.match(/rgba?\(\s*([\d.]+)\s*,\s*([\d.]+)\s*,\s*([\d.]+)/i);
      if (m) {
        r = Number(m[1]);
        g = Number(m[2]);
        b = Number(m[3]);
      }
    }
    if (Number.isNaN(r) || Number.isNaN(g) || Number.isNaN(b)) {
      r = 213; g = 163; b = 86;
    }
    const rgb = [r, g, b];
    _colorParseCache[color] = rgb;
    return rgb;
  }

  function rgbaStr(color, alpha) {
    const rgb = parseHexRgb(color);
    return `rgba(${rgb[0]},${rgb[1]},${rgb[2]},${clamp(alpha, 0, 1).toFixed(3)})`;
  }

  function mixWithLight(color, ratio) {
    const rgb = parseHexRgb(color);
    const r = Math.round(rgb[0] + (255 - rgb[0]) * ratio);
    const g = Math.round(rgb[1] + (255 - rgb[1]) * ratio);
    const b = Math.round(rgb[2] + (255 - rgb[2]) * ratio);
    return `rgb(${r},${g},${b})`;
  }

  function lookupMapOrObj(store, key) {
    if (!store) return undefined;
    if (store instanceof Map) {
      if (store.has(key)) return store.get(key);
      const sKey = String(key);
      if (store.has(sKey)) return store.get(sKey);
      const nKey = Number(key);
      if (!Number.isNaN(nKey) && store.has(nKey)) return store.get(nKey);
      return undefined;
    }
    if (key in store) return store[key];
    const sKey = String(key);
    return sKey in store ? store[sKey] : undefined;
  }

  function resolveSectName(meta, fallbackId) {
    if (!meta) return String(fallbackId || "");
    const lang = currentLang();
    if (lang === "vi") {
      if (meta.name_vi) return String(meta.name_vi);
      if (meta.vi) return String(meta.vi);
      if (meta.name && typeof meta.name === "object" && meta.name.vi) return String(meta.name.vi);
    } else {
      if (meta.name_en) return String(meta.name_en);
      if (meta.en) return String(meta.en);
      if (meta.name && typeof meta.name === "object" && meta.name.en) return String(meta.name.en);
    }
    if (typeof meta.name === "string" && meta.name) return meta.name;
    if (meta.name && typeof meta.name === "object") {
      return String(meta.name.en || meta.name.vi || fallbackId || "");
    }
    return String(meta.name_vi || meta.name_en || fallbackId || "");
  }

  function flashIntensityFor(flashRegions, regionId) {
    if (!flashRegions) return 0;
    if (flashRegions instanceof Set) {
      return (flashRegions.has(regionId) || flashRegions.has(String(regionId))) ? 1 : 0;
    }
    if (Array.isArray(flashRegions)) {
      for (let i = 0; i < flashRegions.length; i++) {
        if (Number(flashRegions[i]) === regionId) return 1;
      }
      return 0;
    }
    if (flashRegions instanceof Map) {
      const v = flashRegions.get(regionId) ?? flashRegions.get(String(regionId));
      return v ? clamp(Number(v), 0, 1) : 0;
    }
    const v = flashRegions[regionId] ?? flashRegions[String(regionId)];
    if (v === true) return 1;
    return v ? clamp(Number(v), 0, 1) : 0;
  }

  /* ========================================================================
   * Geometry Cache (Prebuilt Path2D + Miter Normals + Adjacency per MAP_GEO_DATA)
   * ======================================================================== */

  const _geoCache = new WeakMap();

  function getGeoData(explicitGeo) {
    return explicitGeo || global.MAP_GEO_DATA || null;
  }

  function computePolylineNormals(tilePts, isClosed) {
    // tilePts: Float32Array [x0, y0, x1, y1, ...] in tile coords (+X right, +Y down).
    // Returns Float32Array of unit/miter-clamped LEFT normals (pointing strictly into rA).
    const count = tilePts.length >>> 1;
    const norms = new Float32Array(count * 2);
    if (count < 2) return norms;

    const segCount = count - 1;
    const snx = new Float32Array(segCount);
    const sny = new Float32Array(segCount);

    for (let i = 0; i < segCount; i++) {
      const dx = tilePts[(i + 1) * 2] - tilePts[i * 2];
      const dy = tilePts[(i + 1) * 2 + 1] - tilePts[i * 2 + 1];
      const len = Math.hypot(dx, dy);
      if (len > 1e-6) {
        // Screen coords (+X right, +Y down): left normal = (dy/L, -dx/L)
        snx[i] = dy / len;
        sny[i] = -dx / len;
      }
    }

    for (let i = 0; i < count; i++) {
      let ax = 0, ay = 0, bx = 0, by = 0;
      let hasA = false, hasB = false;

      if (i > 0) {
        ax = snx[i - 1]; ay = sny[i - 1];
        hasA = (ax !== 0 || ay !== 0);
      } else if (isClosed && segCount > 0) {
        ax = snx[segCount - 1]; ay = sny[segCount - 1];
        hasA = (ax !== 0 || ay !== 0);
      }

      if (i < segCount) {
        bx = snx[i]; by = sny[i];
        hasB = (bx !== 0 || by !== 0);
      } else if (isClosed && segCount > 0) {
        bx = snx[0]; by = sny[0];
        hasB = (bx !== 0 || by !== 0);
      }

      if (hasA && hasB) {
        let mx = ax + bx;
        let my = ay + by;
        const mLen = Math.hypot(mx, my);
        if (mLen > 1e-4) {
          mx /= mLen;
          my /= mLen;
          // Miter scale clamped to 1.55 so acute peninsulas stay smooth with zero spikes
          const dot = mx * bx + my * by;
          const scale = dot > 0.35 ? Math.min(1.55, 1.0 / dot) : 1.55;
          norms[i * 2] = mx * scale;
          norms[i * 2 + 1] = my * scale;
        } else {
          norms[i * 2] = bx;
          norms[i * 2 + 1] = by;
        }
      } else if (hasB) {
        norms[i * 2] = bx;
        norms[i * 2 + 1] = by;
      } else if (hasA) {
        norms[i * 2] = ax;
        norms[i * 2 + 1] = ay;
      }
    }
    return norms;
  }

  function getCompiledGeo(geo) {
    if (!geo) return null;
    const cached = _geoCache.get(geo);
    if (cached) return cached;

    const gridW = (geo.grid && geo.grid[0]) || DEFAULT_GRID_W;
    const gridH = (geo.grid && geo.grid[1]) || DEFAULT_GRID_H;
    const hasPath2D = typeof global.Path2D === "function";

    // 1. Compile region polygon Path2Ds (in uniform tile space [0..gridW] x [0..gridH])
    const regionPaths = Object.create(null);
    const regionRings = Object.create(null);
    const regionBBoxes = Object.create(null);
    const regionIds = [];

    const rawPolys = geo.regionPolygons || {};
    for (const key of Object.keys(rawPolys)) {
      const rid = Number(key);
      if (!Number.isFinite(rid) || rid <= 0) continue;
      regionIds.push(rid);
      const rings = rawPolys[key] || [];
      regionRings[rid] = rings;

      let minX = 1, minY = 1, maxX = 0, maxY = 0;
      const p2d = hasPath2D ? new global.Path2D() : null;
      for (let r = 0; r < rings.length; r++) {
        const flat = rings[r];
        if (!flat || flat.length < 6) continue;
        for (let i = 0; i < flat.length; i += 2) {
          const nx = flat[i];
          const ny = flat[i + 1];
          if (nx < minX) minX = nx;
          if (nx > maxX) maxX = nx;
          if (ny < minY) minY = ny;
          if (ny > maxY) maxY = ny;
          if (p2d) {
            const tx = nx * gridW;
            const ty = ny * gridH;
            if (i === 0) p2d.moveTo(tx, ty);
            else p2d.lineTo(tx, ty);
          }
        }
        if (p2d) p2d.closePath();
      }
      regionPaths[rid] = p2d;
      regionBBoxes[rid] = [minX, minY, maxX, maxY];
    }
    regionIds.sort((a, b) => a - b);

    // 2. Compile border polylines (tile coords + Path2D + unit left normals + adjacency graph)
    const borders = [];
    const adjacency = Object.create(null);
    for (const rid of regionIds) adjacency[rid] = new Set();

    const rawBorders = geo.regionBorders || [];
    for (let i = 0; i < rawBorders.length; i++) {
      const entry = rawBorders[i];
      if (!entry || entry.length < 3) continue;
      const rA = Number(entry[0]);
      const rB = Number(entry[1]);
      const flat = entry[2];
      if (!flat || flat.length < 4) continue;

      if (rA > 0 && rB > 0) {
        if (!adjacency[rA]) adjacency[rA] = new Set();
        if (!adjacency[rB]) adjacency[rB] = new Set();
        adjacency[rA].add(rB);
        adjacency[rB].add(rA);
      }

      const nPts = flat.length >>> 1;
      const tilePts = new Float32Array(flat.length);
      let minX = gridW, minY = gridH, maxX = 0, maxY = 0;
      const p2d = hasPath2D ? new global.Path2D() : null;

      for (let k = 0; k < nPts; k++) {
        const tx = flat[k * 2] * gridW;
        const ty = flat[k * 2 + 1] * gridH;
        tilePts[k * 2] = tx;
        tilePts[k * 2 + 1] = ty;
        if (tx < minX) minX = tx;
        if (tx > maxX) maxX = tx;
        if (ty < minY) minY = ty;
        if (ty > maxY) maxY = ty;
        if (p2d) {
          if (k === 0) p2d.moveTo(tx, ty);
          else p2d.lineTo(tx, ty);
        }
      }

      const isClosed =
        nPts >= 4 &&
        Math.abs(tilePts[0] - tilePts[(nPts - 1) * 2]) < 0.05 &&
        Math.abs(tilePts[1] - tilePts[(nPts - 1) * 2 + 1]) < 0.05;

      const norms = computePolylineNormals(tilePts, isClosed);
      borders.push({
        rA,
        rB,
        isCoast: rA === 0,
        isClosed,
        tilePts,
        norms,
        path: p2d,
        bbox: [minX, minY, maxX, maxY]
      });
    }

    // 3. Index verified paper_hi tiles
    const hiMeta = geo.layers && geo.layers.paper_hi ? geo.layers.paper_hi : null;
    const hiTileSet = hiMeta && Array.isArray(hiMeta.tiles) ? new Set(hiMeta.tiles) : null;

    const compiled = {
      gridW,
      gridH,
      regionIds,
      regionPaths,
      regionRings,
      regionBBoxes,
      centroids: geo.regionCentroids || {},
      borders,
      adjacency,
      hiMeta,
      hiTileSet
    };
    _geoCache.set(geo, compiled);
    return compiled;
  }

  /* ========================================================================
   * Point-in-Region Hit Testing (Exact Even-Odd Polygon Ray-Casting)
   * ======================================================================== */

  function pointInRing(nx, ny, flat) {
    let inside = false;
    const n = flat.length >>> 1;
    for (let i = 0, j = n - 1; i < n; j = i++) {
      const xi = flat[i * 2];
      const yi = flat[i * 2 + 1];
      const xj = flat[j * 2];
      const yj = flat[j * 2 + 1];
      if ((yi > ny) !== (yj > ny) && nx < ((xj - xi) * (ny - yi)) / (yj - yi) + xi) {
        inside = !inside;
      }
    }
    return inside;
  }

  function pointInRegion(nx, ny, regionId, explicitGeo) {
    const compiled = getCompiledGeo(getGeoData(explicitGeo));
    if (!compiled) return false;
    const rid = Number(regionId);
    const bbox = compiled.regionBBoxes[rid];
    if (!bbox) return false;
    if (nx < bbox[0] || nx > bbox[2] || ny < bbox[1] || ny > bbox[3]) return false;
    const rings = compiled.regionRings[rid];
    if (!rings) return false;
    let inside = false;
    for (let i = 0; i < rings.length; i++) {
      if (pointInRing(nx, ny, rings[i])) inside = !inside;
    }
    return inside;
  }

  function hitTestRegion(nx, ny, explicitGeo) {
    if (nx < 0 || nx > 1 || ny < 0 || ny > 1) return 0;
    const compiled = getCompiledGeo(getGeoData(explicitGeo));
    if (!compiled) return 0;
    const ids = compiled.regionIds;
    for (let i = 0; i < ids.length; i++) {
      const rid = ids[i];
      if (pointInRegion(nx, ny, rid, explicitGeo || global.MAP_GEO_DATA)) {
        return rid;
      }
    }
    return 0;
  }

  /* ========================================================================
   * Painted Map Symbols Cache (all 18 assets/map/symbols/*.png)
   * ======================================================================== */

  const _symbolCache = Object.create(null);
  const _symbolWaiters = Object.create(null);

  function getSymbolRecord(key, onLoad, explicitGeo) {
    if (!key) return null;
    const k = String(key);
    let rec = _symbolCache[k];
    if (!rec) {
      const geo = getGeoData(explicitGeo);
      const rel = geo && geo.symbols ? geo.symbols[k] : `map/symbols/${k}.png`;
      if (!rel) return null;
      const url = resolveMediaUrl(rel);
      const img = new Image();
      img.decoding = "async";
      rec = { key: k, rel, url, img, loaded: false, failed: false };
      _symbolCache[k] = rec;
      _symbolWaiters[k] = [];

      img.onload = () => {
        rec.loaded = true;
        const cbs = _symbolWaiters[k];
        _symbolWaiters[k] = null;
        if (cbs) {
          for (let i = 0; i < cbs.length; i++) {
            try { cbs[i](img, rec); } catch (_) {}
          }
        }
      };
      img.onerror = () => {
        rec.failed = true;
        _symbolWaiters[k] = null;
      };
      img.src = url;
    }

    if (typeof onLoad === "function") {
      if (rec.loaded) {
        onLoad(rec.img, rec);
      } else if (!rec.failed) {
        if (!_symbolWaiters[k]) _symbolWaiters[k] = [];
        if (_symbolWaiters[k].indexOf(onLoad) === -1) {
          _symbolWaiters[k].push(onLoad);
        }
      }
    }
    return rec;
  }

  function getSymbolImage(key, onLoad, explicitGeo) {
    const rec = getSymbolRecord(key, onLoad, explicitGeo);
    return rec && rec.loaded ? rec.img : null;
  }

  function preloadSymbols(keys, onEachLoad, explicitGeo) {
    const geo = getGeoData(explicitGeo);
    const list = Array.isArray(keys)
      ? keys
      : (geo && geo.symbols ? Object.keys(geo.symbols) : []);
    for (let i = 0; i < list.length; i++) {
      getSymbolRecord(list[i], onEachLoad, geo);
    }
  }

  function drawSymbol(ctx, key, sx, sy, sizePx, opts) {
    const o = opts || {};
    const img = getSymbolImage(key, o.onLoad, o.geo);
    if (!img) {
      if (o.fallbackColor) {
        const r = Math.max(3, sizePx * 0.24);
        ctx.save();
        ctx.translate(sx, sy);
        ctx.rotate(Math.PI / 4);
        ctx.fillStyle = o.fallbackColor;
        ctx.strokeStyle = "rgba(18,12,8,0.85)";
        ctx.lineWidth = 1.4;
        ctx.fillRect(-r, -r, r * 2, r * 2);
        ctx.strokeRect(-r, -r, r * 2, r * 2);
        ctx.restore();
      }
      return false;
    }

    const nw = img.naturalWidth || sizePx;
    const nh = img.naturalHeight || sizePx;
    const scale = sizePx / Math.max(nw, nh);
    const dw = nw * scale;
    const dh = nh * scale;
    const anchorY = o.anchorY != null ? o.anchorY : 0.5;

    ctx.save();
    if (o.alpha != null) ctx.globalAlpha = o.alpha;
    if (o.shadow !== false) {
      ctx.shadowColor = o.shadowColor || "rgba(10, 7, 4, 0.55)";
      ctx.shadowBlur = o.shadowBlur != null ? o.shadowBlur : Math.max(3, sizePx * 0.16);
      ctx.shadowOffsetY = o.shadowOffsetY != null ? o.shadowOffsetY : 1.5;
    }
    ctx.drawImage(img, sx - dw * 0.5, sy - dh * anchorY, dw, dh);
    ctx.restore();
    return true;
  }

  /* ========================================================================
   * Shared Base Layer Image Cache (6480x4320 paper_overview / near_relief)
   * ======================================================================== */

  const _baseImageCache = Object.create(null);

  function loadBaseLayerImage(relPath, onReady, onError) {
    if (!relPath) return null;
    const url = resolveMediaUrl(relPath);
    let rec = _baseImageCache[url];
    if (!rec) {
      const img = new Image();
      img.decoding = "async";
      rec = { url, img, loaded: false, failed: false, listeners: [] };
      _baseImageCache[url] = rec;

      const notify = () => {
        const list = rec.listeners.splice(0);
        for (let i = 0; i < list.length; i++) {
          const cb = rec.loaded ? list[i].ok : list[i].err;
          if (cb) {
            try { cb(rec); } catch (_) {}
          }
        }
      };

      img.onload = () => {
        const finish = () => {
          rec.loaded = true;
          notify();
        };
        if (typeof img.decode === "function") {
          img.decode().then(finish, finish);
        } else {
          finish();
        }
      };
      img.onerror = () => {
        rec.failed = true;
        notify();
      };
      img.src = url;
    }

    if (rec.loaded) {
      if (onReady) onReady(rec);
    } else if (rec.failed) {
      if (onError) onError(rec);
    } else if (onReady || onError) {
      rec.listeners.push({ ok: onReady, err: onError });
    }
    return rec;
  }

  /* ========================================================================
   * CK3-Style Vector Sect Territory Borders, Wash & Calligraphic Labels
   * ======================================================================== */

  function traceRegionRingsFallback(ctx, rings, gridW, gridH) {
    ctx.beginPath();
    for (let r = 0; r < rings.length; r++) {
      const flat = rings[r];
      if (!flat || flat.length < 6) continue;
      ctx.moveTo(flat[0] * gridW, flat[1] * gridH);
      for (let i = 2; i < flat.length; i += 2) {
        ctx.lineTo(flat[i] * gridW, flat[i + 1] * gridH);
      }
      ctx.closePath();
    }
  }

  function strokePolylinePath(ctx, border) {
    if (border.path) {
      ctx.stroke(border.path);
      return;
    }
    const pts = border.tilePts;
    ctx.beginPath();
    ctx.moveTo(pts[0], pts[1]);
    for (let i = 2; i < pts.length; i += 2) {
      ctx.lineTo(pts[i], pts[i + 1]);
    }
    ctx.stroke();
  }

  function strokeOffsetRibbon(ctx, border, offsetTiles) {
    const pts = border.tilePts;
    const norms = border.norms;
    const n = pts.length;
    if (n < 4) return;
    ctx.beginPath();
    ctx.moveTo(pts[0] + norms[0] * offsetTiles, pts[1] + norms[1] * offsetTiles);
    for (let i = 2; i < n; i += 2) {
      ctx.lineTo(pts[i] + norms[i] * offsetTiles, pts[i + 1] + norms[i + 1] * offsetTiles);
    }
    ctx.stroke();
  }

  function borderIntersectsTileRect(bbox, tMinX, tMinY, tMaxX, tMaxY) {
    return bbox[2] >= tMinX && bbox[0] <= tMaxX && bbox[3] >= tMinY && bbox[1] <= tMaxY;
  }

  function drawTerritories(ctx, view, opts) {
    if (!ctx || !view) return;
    const o = opts || {};
    const geo = getGeoData(o.geo);
    const compiled = getCompiledGeo(geo);
    if (!compiled) return;

    const regionOwners = o.regionOwners || {};
    const sectMeta = o.sectMeta || {};
    const showWash = o.showWash !== false;
    const showSectBorders = o.showSectBorders !== false;
    const showRegionBorders = o.showRegionBorders !== false;
    const showSectLabels = o.showSectLabels !== false;
    const flashRegions = o.flashRegions || null;
    const highlightSectId = o.highlightSectId || null;
    const highlightRegionId = o.highlightRegionId != null ? Number(o.highlightRegionId) : null;
    const baseWashAlpha = o.washAlpha != null
      ? Number(o.washAlpha)
      : (view.mode === "relief" ? 0.14 : 0.21);

    const gridW = compiled.gridW;
    const gridH = compiled.gridH;
    const pxPerTile = Math.max(0.0001, view.pxPerTile || (view.drawW / gridW));
    const zoom = view.zoom || 1;
    const zFactor = clamp(Math.pow(zoom, 0.34), 0.88, 1.85);

    // Visible tile bounds (with comfortable margin for stroke width)
    const padTiles = 16 / pxPerTile;
    const tMinX = (-view.tx) / pxPerTile - padTiles;
    const tMinY = (-view.ty) / pxPerTile - padTiles;
    const tMaxX = (view.width - view.tx) / pxPerTile + padTiles;
    const tMaxY = (view.height - view.ty) / pxPerTile + padTiles;

    // Resolve owner & color per region 1..20 once
    const ownerByReg = Object.create(null);
    const colorBySect = Object.create(null);
    const metaBySect = Object.create(null);

    for (let i = 0; i < compiled.regionIds.length; i++) {
      const rid = compiled.regionIds[i];
      const rawOwner = lookupMapOrObj(regionOwners, rid);
      const owner = rawOwner ? String(rawOwner) : "";
      ownerByReg[rid] = owner;
      if (owner && !(owner in colorBySect)) {
        const sm = lookupMapOrObj(sectMeta, owner);
        metaBySect[owner] = sm || null;
        colorBySect[owner] = (sm && sm.color) ? String(sm.color) : "#d5a356";
      }
    }

    ctx.save();
    ctx.translate(view.tx, view.ty);
    ctx.scale(pxPerTile, pxPerTile);
    ctx.lineCap = "round";
    ctx.lineJoin = "round";

    // ----------------------------------------------------------------------
    // PASS 1: Soft Translucent Heraldry Territory Wash (Region Polygons)
    // ----------------------------------------------------------------------
    if (showWash) {
      for (let i = 0; i < compiled.regionIds.length; i++) {
        const rid = compiled.regionIds[i];
        const owner = ownerByReg[rid];
        const flash = flashIntensityFor(flashRegions, rid);
        const isFocusReg = highlightRegionId === rid;
        if (!owner && !flash && !isFocusReg) continue;

        const p2d = compiled.regionPaths[rid];
        const rings = compiled.regionRings[rid];
        if (!p2d && !rings) continue;

        if (owner) {
          let alpha = baseWashAlpha;
          if (highlightSectId) {
            alpha = owner === highlightSectId ? Math.min(0.42, baseWashAlpha * 1.55) : baseWashAlpha * 0.52;
          }
          ctx.fillStyle = rgbaStr(colorBySect[owner], alpha);
          if (p2d) {
            ctx.fill(p2d, "evenodd");
          } else {
            traceRegionRingsFallback(ctx, rings, gridW, gridH);
            ctx.fill("evenodd");
          }
        }

        if (flash > 0.01) {
          const flashCol = owner ? mixWithLight(colorBySect[owner], 0.35) : "#f0ca82";
          ctx.fillStyle = rgbaStr(flashCol, 0.28 * flash);
          if (p2d) {
            ctx.fill(p2d, "evenodd");
          } else {
            traceRegionRingsFallback(ctx, rings, gridW, gridH);
            ctx.fill("evenodd");
          }
        }

        if (isFocusReg) {
          ctx.fillStyle = "rgba(240, 202, 130, 0.16)";
          if (p2d) {
            ctx.fill(p2d, "evenodd");
          } else {
            traceRegionRingsFallback(ctx, rings, gridW, gridH);
            ctx.fill("evenodd");
          }
        }
      }
    }

    // ----------------------------------------------------------------------
    // PASS 2: Fine Dashed Internal Region Borders (Same-Sect Divisions)
    // ----------------------------------------------------------------------
    if (showRegionBorders) {
      const dashLen = (6.0 * Math.min(1.25, zFactor)) / pxPerTile;
      const gapLen = (4.2 * Math.min(1.25, zFactor)) / pxPerTile;
      ctx.setLineDash([dashLen, gapLen]);

      const innerColorOwned = view.mode === "relief"
        ? "rgba(248, 236, 210, 0.36)"
        : "rgba(38, 25, 14, 0.42)";
      const innerColorWild = view.mode === "relief"
        ? "rgba(220, 210, 192, 0.22)"
        : "rgba(56, 42, 28, 0.26)";

      for (let i = 0; i < compiled.borders.length; i++) {
        const b = compiled.borders[i];
        if (b.isCoast) continue;
        if (!borderIntersectsTileRect(b.bbox, tMinX, tMinY, tMaxX, tMaxY)) continue;
        const oA = ownerByReg[b.rA] || "";
        const oB = ownerByReg[b.rB] || "";
        if (oA !== oB) continue;

        ctx.strokeStyle = oA ? innerColorOwned : innerColorWild;
        ctx.lineWidth = (oA ? 1.25 : 1.0) * Math.min(1.3, zFactor) / pxPerTile;
        strokePolylinePath(ctx, b);
      }
      ctx.setLineDash([]);
    }

    // ----------------------------------------------------------------------
    // PASS 3: Bold Dual-Tone CK3-Style Sect Borders (Inland + Coast)
    // ----------------------------------------------------------------------
    if (showSectBorders) {
      const sectBorders = [];
      for (let i = 0; i < compiled.borders.length; i++) {
        const b = compiled.borders[i];
        if (!borderIntersectsTileRect(b.bbox, tMinX, tMinY, tMaxX, tMaxY)) continue;
        const oA = b.rA > 0 ? (ownerByReg[b.rA] || "") : "";
        const oB = b.rB > 0 ? (ownerByReg[b.rB] || "") : "";
        if (oA === oB) continue;
        sectBorders.push({ b, oA, oB });
      }

      // 3a. Inward colored heraldry ribbons hugging each sect's own side of the border
      const inlandRibbonW = (3.4 * zFactor) / pxPerTile;
      const coastRibbonW = (2.8 * zFactor) / pxPerTile;
      const inlandOffset = (2.15 * zFactor) / pxPerTile;
      const coastOffset = (1.65 * zFactor) / pxPerTile;

      for (let i = 0; i < sectBorders.length; i++) {
        const { b, oA, oB } = sectBorders[i];
        const flashA = b.rA > 0 ? flashIntensityFor(flashRegions, b.rA) : 0;
        const flashB = b.rB > 0 ? flashIntensityFor(flashRegions, b.rB) : 0;

        // Left side (rA) ribbon shifted +normal into rA
        if (oA) {
          const isHl = highlightSectId && oA === highlightSectId;
          const isDim = highlightSectId && oA !== highlightSectId;
          const boost = flashA > 0 ? 1 + 0.35 * flashA : (isHl ? 1.28 : 1.0);
          const alpha = isDim ? 0.36 : Math.min(0.95, (b.isCoast ? 0.64 : 0.78) + 0.2 * flashA + (isHl ? 0.14 : 0));
          ctx.strokeStyle = rgbaStr(colorBySect[oA], alpha);
          ctx.lineWidth = (b.isCoast ? coastRibbonW : inlandRibbonW) * boost;
          strokeOffsetRibbon(ctx, b, (b.isCoast ? coastOffset : inlandOffset) * (isHl ? 1.12 : 1.0));
        }

        // Right side (rB) ribbon shifted -normal into rB
        if (oB) {
          const isHl = highlightSectId && oB === highlightSectId;
          const isDim = highlightSectId && oB !== highlightSectId;
          const boost = flashB > 0 ? 1 + 0.35 * flashB : (isHl ? 1.28 : 1.0);
          const alpha = isDim ? 0.36 : Math.min(0.95, (b.isCoast ? 0.64 : 0.78) + 0.2 * flashB + (isHl ? 0.14 : 0));
          ctx.strokeStyle = rgbaStr(colorBySect[oB], alpha);
          ctx.lineWidth = (b.isCoast ? coastRibbonW : inlandRibbonW) * boost;
          strokeOffsetRibbon(ctx, b, -(b.isCoast ? coastOffset : inlandOffset) * (isHl ? 1.12 : 1.0));
        }
      }

      // 3b. Dark lacquer outer casing along the shared border centerline
      const inlandCasingW = (2.55 * zFactor) / pxPerTile;
      const coastCasingW = (1.65 * zFactor) / pxPerTile;

      for (let i = 0; i < sectBorders.length; i++) {
        const { b, oA, oB } = sectBorders[i];
        const isHl = highlightSectId && (oA === highlightSectId || oB === highlightSectId);
        const isDim = highlightSectId && !isHl;
        const flash = Math.max(
          b.rA > 0 ? flashIntensityFor(flashRegions, b.rA) : 0,
          b.rB > 0 ? flashIntensityFor(flashRegions, b.rB) : 0
        );

        ctx.strokeStyle = b.isCoast
          ? `rgba(18, 12, 8, ${isDim ? 0.35 : 0.72})`
          : `rgba(16, 11, 7, ${isDim ? 0.45 : 0.90})`;
        ctx.lineWidth = (b.isCoast ? coastCasingW : inlandCasingW) * (isHl ? 1.18 : 1.0) * (1 + 0.25 * flash);
        strokePolylinePath(ctx, b);
      }

      // 3c. Crisp burnished parchment/gold inner hairline on inland & flashed sect borders
      const highlightLineW = (0.85 * zFactor) / pxPerTile;
      for (let i = 0; i < sectBorders.length; i++) {
        const { b, oA, oB } = sectBorders[i];
        const isHl = highlightSectId && (oA === highlightSectId || oB === highlightSectId);
        const flash = Math.max(
          b.rA > 0 ? flashIntensityFor(flashRegions, b.rA) : 0,
          b.rB > 0 ? flashIntensityFor(flashRegions, b.rB) : 0
        );
        if (b.isCoast && !isHl && flash <= 0.01) continue;

        ctx.strokeStyle = flash > 0.01
          ? `rgba(255, 232, 165, ${(0.55 + 0.42 * flash).toFixed(3)})`
          : (isHl ? "rgba(248, 224, 162, 0.88)" : "rgba(248, 234, 204, 0.50)");
        ctx.lineWidth = highlightLineW * (isHl || flash > 0.01 ? 1.35 : 1.0);
        strokePolylinePath(ctx, b);
      }
    }

    // Optional single-region golden focus outline
    if (highlightRegionId && compiled.regionPaths[highlightRegionId]) {
      ctx.strokeStyle = "rgba(18, 12, 8, 0.85)";
      ctx.lineWidth = (4.2 * Math.min(1.4, zFactor)) / pxPerTile;
      ctx.stroke(compiled.regionPaths[highlightRegionId]);
      ctx.strokeStyle = "rgba(244, 208, 132, 0.96)";
      ctx.lineWidth = (2.1 * Math.min(1.4, zFactor)) / pxPerTile;
      ctx.stroke(compiled.regionPaths[highlightRegionId]);
    }

    ctx.restore();

    // ----------------------------------------------------------------------
    // PASS 4: Calligraphic Sect Territory Labels (Screen Space)
    // ----------------------------------------------------------------------
    const labelMinZ = o.labelMinZoom != null ? o.labelMinZoom : 0;
    const labelMaxZ = o.labelMaxZoom != null ? o.labelMaxZoom : 99;
    if (showSectLabels && zoom >= labelMinZ && zoom <= labelMaxZ) {
      drawSectTerritoryLabels(ctx, view, compiled, ownerByReg, metaBySect, colorBySect, highlightSectId, geo);
    }
  }

  function drawSectTerritoryLabels(ctx, view, compiled, ownerByReg, metaBySect, colorBySect, highlightSectId, geo) {
    // Group owned regions by sect
    const regsBySect = Object.create(null);
    for (let i = 0; i < compiled.regionIds.length; i++) {
      const rid = compiled.regionIds[i];
      const owner = ownerByReg[rid];
      if (!owner) continue;
      if (!regsBySect[owner]) regsBySect[owner] = [];
      regsBySect[owner].push(rid);
    }

    const zoom = view.zoom || 1;
    // Soften territory text gently when zoomed very deep so town/place markers remain primary
    const deepFade = zoom > 3.2 ? clamp(1 - (zoom - 3.2) * 0.22, 0.45, 0.94) : 0.94;

    ctx.save();
    ctx.textAlign = "center";
    ctx.textBaseline = "middle";
    ctx.lineJoin = "round";

    const sectIds = Object.keys(regsBySect);
    for (let s = 0; s < sectIds.length; s++) {
      const sid = sectIds[s];
      const ownedList = regsBySect[sid];
      const ownedSet = new Set(ownedList);

      // Partition owned regions into connected components via inter-region adjacency
      const visited = new Set();
      const components = [];
      for (let i = 0; i < ownedList.length; i++) {
        const start = ownedList[i];
        if (visited.has(start)) continue;
        const comp = [];
        const queue = [start];
        visited.add(start);
        while (queue.length) {
          const cur = queue.shift();
          comp.push(cur);
          const nbrs = compiled.adjacency[cur];
          if (nbrs) {
            nbrs.forEach((nb) => {
              if (ownedSet.has(nb) && !visited.has(nb)) {
                visited.add(nb);
                queue.push(nb);
              }
            });
          }
        }
        let area = 0;
        for (let k = 0; k < comp.length; k++) {
          const c = compiled.centroids[String(comp[k])];
          area += c ? c.area : 1000;
        }
        components.push({ regions: comp, area });
      }

      components.sort((a, b) => b.area - a.area);
      const totalArea = components.reduce((acc, c) => acc + c.area, 0);

      const meta = metaBySect[sid];
      const label = resolveSectName(meta, sid);
      const han = meta && meta.name_han ? String(meta.name_han) : "";
      const accent = colorBySect[sid] || "#d5a356";

      const isHl = highlightSectId && sid === highlightSectId;
      const isDim = highlightSectId && sid !== highlightSectId;
      const baseAlpha = isDim ? deepFade * 0.45 : (isHl ? 1.0 : deepFade);

      for (let ci = 0; ci < components.length; ci++) {
        const comp = components[ci];
        // Label primary component always; label disconnected major islands only if substantial (>= 2800 tiles)
        if (ci > 0 && (comp.area < 2800 || comp.area < totalArea * 0.22)) continue;

        // Area-weighted centroid across component regions
        let sx = 0, sy = 0, sw = 0;
        let minX = 1, minY = 1, maxX = 0, maxY = 0;
        let anchorReg = comp.regions[0];
        let bestRegScore = -1;

        for (let k = 0; k < comp.regions.length; k++) {
          const rid = comp.regions[k];
          const c = compiled.centroids[String(rid)];
          if (!c) continue;
          const w = c.area || 1;
          sx += c.x * w;
          sy += c.y * w;
          sw += w;
          const bb = c.bbox || compiled.regionBBoxes[rid];
          if (bb) {
            if (bb[0] < minX) minX = bb[0];
            if (bb[1] < minY) minY = bb[1];
            if (bb[2] > maxX) maxX = bb[2];
            if (bb[3] > maxY) maxY = bb[3];
          }
          const score = (c.r || 0.02) * Math.sqrt(w);
          if (score > bestRegScore) {
            bestRegScore = score;
            anchorReg = rid;
          }
        }

        let cx = sw > 0 ? sx / sw : 0.5;
        let cy = sw > 0 ? sy / sw : 0.5;

        // Verify centroid lies strictly inside one of this component's regions (prevents curved/bay water placement)
        let insideComp = false;
        for (let k = 0; k < comp.regions.length; k++) {
          if (pointInRegion(cx, cy, comp.regions[k], geo)) {
            insideComp = true;
            break;
          }
        }
        if (!insideComp) {
          const fallback = compiled.centroids[String(anchorReg)];
          if (fallback) {
            // Try blending halfway toward anchor pole first; if still outside, snap directly to pole
            const midX = 0.5 * (cx + fallback.x);
            const midY = 0.5 * (cy + fallback.y);
            let midInside = false;
            for (let k = 0; k < comp.regions.length; k++) {
              if (pointInRegion(midX, midY, comp.regions[k], geo)) {
                midInside = true;
                break;
              }
            }
            cx = midInside ? midX : fallback.x;
            cy = midInside ? midY : fallback.y;
          }
        }

        const pt = view.worldToScreen(cx, cy);
        const screenX = pt[0];
        const screenY = pt[1];
        if (screenX < -160 || screenX > view.width + 160 || screenY < -60 || screenY > view.height + 60) {
          continue;
        }

        // Size gracefully by territory area & screen span
        const spanPx = Math.max(60, (maxX - minX) * view.drawW);
        const areaScale = clamp(Math.sqrt(comp.area / 8500), 0.78, 1.38);
        let fontSize = clamp(12.5 * areaScale * Math.pow(zoom, 0.28), 11, 24);
        if (ci > 0) fontSize = Math.max(10.5, fontSize * 0.84);
        if (isHl) fontSize = Math.min(26, fontSize * 1.08);

        ctx.font = `700 ${fontSize.toFixed(1)}px 'SiteLiterata', 'Noto Serif', 'Times New Roman', serif`;
        const measured = ctx.measureText(label).width;
        if (measured > spanPx * 0.92 && measured > 1) {
          fontSize = Math.max(10, fontSize * ((spanPx * 0.92) / measured));
          ctx.font = `700 ${fontSize.toFixed(1)}px 'SiteLiterata', 'Noto Serif', 'Times New Roman', serif`;
        }

        ctx.globalAlpha = baseAlpha;

        // Deep sumi-ink halo for contrast over both parchment & dark mountain terrain
        ctx.lineWidth = Math.max(3.6, fontSize * 0.27);
        ctx.strokeStyle = "rgba(15, 10, 7, 0.88)";
        ctx.strokeText(label, screenX, screenY);

        // Warm heraldry-tinted ivory fill
        ctx.fillStyle = mixWithLight(accent, 0.72);
        ctx.fillText(label, screenX, screenY);

        // Optional subtle calligraphic Han subtitle underneath when territory has room
        if (han && fontSize >= 13.5 && zoom >= 0.95) {
          const hanSize = clamp(fontSize * 0.68, 9.5, 14.5);
          const hanY = screenY + fontSize * 0.86;
          ctx.font = `600 ${hanSize.toFixed(1)}px 'SiteNotoCJK', 'KaiTi', 'STKaiti', 'Noto Serif SC', 'SiteLiterata', serif`;
          ctx.globalAlpha = baseAlpha * 0.85;
          ctx.lineWidth = Math.max(2.6, hanSize * 0.25);
          ctx.strokeStyle = "rgba(15, 10, 7, 0.84)";
          ctx.strokeText(han, screenX, hanY);
          ctx.fillStyle = mixWithLight(accent, 0.45);
          ctx.fillText(han, screenX, hanY);
        }
      }
    }

    ctx.restore();
  }

  /* ========================================================================
   * Animated Event Beacon Helper (Multi-Ring Ink/Gold/Crimson Ripples)
   * ======================================================================== */

  function drawEventBeacon(ctx, view, nx, ny, color, progress01) {
    if (!ctx || !view) return;
    const pt = view.worldToScreen(nx, ny);
    const sx = pt[0];
    const sy = pt[1];
    if (sx < -80 || sx > view.width + 80 || sy < -80 || sy > view.height + 80) return;

    const p = clamp(Number(progress01) || 0, 0, 1);
    const col = color || "#e8b954";
    const reduced = prefersReducedMotion();
    const scale = clamp(Math.pow(view.zoom || 1, 0.22), 0.9, 1.45);

    ctx.save();

    // Soft radial aura glow
    const auraR = 26 * scale;
    const grad = ctx.createRadialGradient(sx, sy, 1, sx, sy, auraR);
    grad.addColorStop(0, rgbaStr(col, 0.48));
    grad.addColorStop(0.55, rgbaStr(col, 0.16));
    grad.addColorStop(1, rgbaStr(col, 0));
    ctx.fillStyle = grad;
    ctx.beginPath();
    ctx.arc(sx, sy, auraR, 0, Math.PI * 2);
    ctx.fill();

    if (reduced) {
      // Static crisp double concentric ring under reduced motion
      ctx.strokeStyle = rgbaStr(col, 0.85);
      ctx.lineWidth = 2.0 * scale;
      ctx.beginPath();
      ctx.arc(sx, sy, 13 * scale, 0, Math.PI * 2);
      ctx.stroke();

      ctx.strokeStyle = rgbaStr(mixWithLight(col, 0.45), 0.55);
      ctx.lineWidth = 1.2 * scale;
      ctx.beginPath();
      ctx.arc(sx, sy, 20 * scale, 0, Math.PI * 2);
      ctx.stroke();
    } else {
      // 3 staggered expanding ripple waves with smooth fade-out
      const rings = 3;
      const maxR = 40 * scale;
      for (let i = 0; i < rings; i++) {
        const phase = (p + i / rings) % 1;
        const eased = easeOutCubic(phase);
        const radius = (6 + eased * maxR) * scale;
        const alpha = (1 - phase) * (1 - phase) * 0.88;
        if (alpha <= 0.02) continue;

        // Subtle dark outer ink rim for legibility on light paper
        ctx.strokeStyle = `rgba(18, 12, 8, ${(alpha * 0.55).toFixed(3)})`;
        ctx.lineWidth = (3.4 - 1.4 * eased) * scale;
        ctx.beginPath();
        ctx.arc(sx, sy, radius, 0, Math.PI * 2);
        ctx.stroke();

        // Luminous heraldry wave
        ctx.strokeStyle = rgbaStr(mixWithLight(col, 0.25), alpha);
        ctx.lineWidth = (2.0 - 0.8 * eased) * scale;
        ctx.beginPath();
        ctx.arc(sx, sy, radius, 0, Math.PI * 2);
        ctx.stroke();
      }
    }

    // Crisp 4-point cartographic compass reticle ticks
    const tickIn = 9 * scale;
    const tickOut = 15 * scale;
    ctx.strokeStyle = rgbaStr(mixWithLight(col, 0.5), 0.92);
    ctx.lineWidth = 1.6 * scale;
    ctx.lineCap = "round";
    for (let a = 0; a < 4; a++) {
      const ang = a * (Math.PI / 2);
      const ca = Math.cos(ang);
      const sa = Math.sin(ang);
      ctx.beginPath();
      ctx.moveTo(sx + ca * tickIn, sy + sa * tickIn);
      ctx.lineTo(sx + ca * tickOut, sy + sa * tickOut);
      ctx.stroke();
    }

    // Glowing inner core diamond/dot
    const coreR = 5.2 * scale;
    ctx.fillStyle = "rgba(18, 12, 8, 0.88)";
    ctx.beginPath();
    ctx.arc(sx, sy, coreR + 1.8 * scale, 0, Math.PI * 2);
    ctx.fill();

    ctx.fillStyle = mixWithLight(col, 0.55);
    ctx.beginPath();
    ctx.arc(sx, sy, coreR, 0, Math.PI * 2);
    ctx.fill();

    ctx.restore();
  }

  /* ========================================================================
   * WorldMapEngine Instance Class
   * ======================================================================== */

  class WorldMapEngine {
    constructor(canvasOrOptions, maybeOptions) {
      let opts;
      if (canvasOrOptions && typeof canvasOrOptions.getContext === "function") {
        opts = Object.assign({ canvas: canvasOrOptions }, maybeOptions || {});
      } else {
        opts = Object.assign({}, canvasOrOptions || {});
      }

      if (!opts.canvas || typeof opts.canvas.getContext !== "function") {
        throw new Error("WorldMapEngine requires a valid HTMLCanvasElement in opts.canvas");
      }

      this.canvas = opts.canvas;
      this.ctx = this.canvas.getContext("2d");
      this.container = opts.container || this.canvas.parentElement || this.canvas;
      this.geo = getGeoData(opts.geo);
      this._compiled = getCompiledGeo(this.geo);

      this.gridW = this._compiled ? this._compiled.gridW : DEFAULT_GRID_W;
      this.gridH = this._compiled ? this._compiled.gridH : DEFAULT_GRID_H;
      this.aspect = this.gridW / this.gridH;

      // Configuration
      this.mode = this._normalizeMode(opts.mode || "paper");
      this.enablePaperHi = opts.enablePaperHi !== false;
      this.paperHiThresholdPx = opts.paperHiThresholdPx != null ? Number(opts.paperHiThresholdPx) : 11;
      this.paperHiCacheSize = opts.paperHiCacheSize != null ? Number(opts.paperHiCacheSize) : 44;
      this.minFitScale = opts.minFitScale != null ? Number(opts.minFitScale) : 0.95;
      this.maxFitScalePaper = opts.maxFitScalePaper != null ? Number(opts.maxFitScalePaper) : 4.5;
      this.maxFitScaleRelief = opts.maxFitScaleRelief != null ? Number(opts.maxFitScaleRelief) : 3.0;
      this.maxNativeRatioPaper = opts.maxNativeRatioPaper != null ? Number(opts.maxNativeRatioPaper) : 0.90;
      this.maxNativeRatioRelief = opts.maxNativeRatioRelief != null ? Number(opts.maxNativeRatioRelief) : 1.05;
      this.fitPadding = opts.fitPadding != null ? Number(opts.fitPadding) : 0;
      this.backdropDark = opts.backdropDark || "#120e0b";
      this.backdropLight = opts.backdropLight || "#dfd3bc";
      this.interactive = opts.interactive !== false;

      // Callbacks
      this.onRender = typeof opts.onRender === "function" ? opts.onRender : null;
      this.onViewChange = typeof opts.onViewChange === "function" ? opts.onViewChange : null;
      this.onZoomLimit = typeof opts.onZoomLimit === "function" ? opts.onZoomLimit : null;
      this.onClick = typeof opts.onClick === "function" ? opts.onClick : null;
      this.onHover = typeof opts.onHover === "function" ? opts.onHover : null;
      this.onHoverLeave = typeof opts.onHoverLeave === "function" ? opts.onHoverLeave : null;
      this.onLoadChange = typeof opts.onLoadChange === "function" ? opts.onLoadChange : null;

      // Viewport & Camera State
      this.width = 900;
      this.height = 600;
      this.dpr = clamp(global.devicePixelRatio || 1, 1, MAX_DPR);
      this.fitW = 900;
      this.fitH = 600;
      this.zoom = 1.0;
      this.tx = 0;
      this.ty = 0;
      this._hasFittedOnce = false;

      // Base image & paper_hi LRU tile streaming state
      this._baseRecs = Object.create(null);
      this._hiCache = new Map();       // "cx_cy" -> { key, img, loaded, failed, loadedAt, lastUsed, alpha }
      this._hiInFlight = new Set();    // active loading keys
      this._lastHiActive = false;

      // Animation state (flyTo / zoom ease / spinner / tile fade)
      this._anim = null;
      this._rafId = 0;
      this._destroyed = false;

      // Pointer interaction state
      this._pointers = new Map();
      this._dragging = false;
      this._dragMoved = false;
      this._dragStartX = 0;
      this._dragStartY = 0;
      this._dragOrigTx = 0;
      this._dragOrigTy = 0;
      this._pinchPrevDist = 0;
      this._pinchPrevMidX = 0;
      this._pinchPrevMidY = 0;

      // Bind handlers
      this._boundHandlers = [];
      this._bindEvents();
      this._ensureBaseLayer(this.mode);
      this.resize();
      if (typeof document !== "undefined" && document.fonts && document.fonts.ready) {
        document.fonts.ready.then(() => {
          if (!this._destroyed) this.requestRender();
        });
      }
    }

    _normalizeMode(mode) {
      const m = String(mode || "paper").toLowerCase();
      if (m === "relief" || m === "near_relief") return "relief";
      return "paper";
    }

    _hasPaperHi() {
      return Boolean(
        this.enablePaperHi &&
        this._compiled &&
        this._compiled.hiMeta &&
        this._compiled.hiMeta.dir &&
        this._compiled.hiMeta.cols > 0 &&
        this._compiled.hiMeta.rows > 0
      );
    }

    _layerRelForMode(mode) {
      const layers = this.geo && this.geo.layers ? this.geo.layers : null;
      if (mode === "relief") {
        return (layers && layers.near_relief) || "map/map_near_relief.jpg";
      }
      return (layers && layers.paper_overview) || "map/map_paper_overview.jpg";
    }

    _nativeWidthForMode(mode) {
      const m = this._normalizeMode(mode);
      const dims = this.geo && this.geo.layers && this.geo.layers.dimensions ? this.geo.layers.dimensions : null;
      if (m === "paper" && this._hasPaperHi()) {
        const hi = this._compiled.hiMeta;
        return this.gridW * (hi.px_per_tile || 48); // 25,920 px
      }
      if (m === "relief") {
        return (dims && dims.near_relief && dims.near_relief[0]) || 6480;
      }
      return (dims && dims.paper_overview && dims.paper_overview[0]) || 6480;
    }

    /* ---- Smart Anti-Blur Zoom Clamp ---- */

    getMinZoom() {
      return this.minFitScale;
    }

    getMaxZoom(modeOverride) {
      const m = this._normalizeMode(modeOverride || this.mode);
      const useHi = m === "paper" && this._hasPaperHi();
      const nativeW = this._nativeWidthForMode(m);
      const nativeRatio = useHi ? this.maxNativeRatioPaper : this.maxNativeRatioRelief;
      const fitPhysW = Math.max(1, this.fitW * this.dpr);
      const nativeCap = (nativeW * nativeRatio) / fitPhysW;
      const modeCap = useHi ? this.maxFitScalePaper : this.maxFitScaleRelief;
      const floorMax = Math.max(1.25, this.minFitScale);
      return Math.max(floorMax, Math.min(nativeCap, modeCap));
    }

    getZoomInfo() {
      const minZ = this.getMinZoom();
      const maxZ = this.getMaxZoom();
      const drawW = this.fitW * this.zoom;
      const pxPerTile = drawW / this.gridW;
      const physPxPerTile = pxPerTile * this.dpr;
      const hiActive = this._isPaperHiActive(physPxPerTile);
      let hiLoaded = 0;
      this._hiCache.forEach((entry) => { if (entry.loaded) hiLoaded++; });
      return {
        zoom: this.zoom,
        minZoom: minZ,
        maxZoom: maxZ,
        fitPercent: Math.round(this.zoom * 100),
        atMin: this.zoom <= minZ + 0.005,
        atMax: this.zoom >= maxZ - 0.005,
        pxPerTile,
        physPxPerTile,
        mode: this.mode,
        hiActive,
        hiLoaded,
        hiPending: this._hiInFlight.size
      };
    }

    _isPaperHiActive(physPxPerTile) {
      return this.mode === "paper" && this._hasPaperHi() && physPxPerTile >= this.paperHiThresholdPx;
    }

    /* ---- Coordinate Conversion & View Snapshot ---- */

    worldToScreen(nx, ny) {
      return [
        this.tx + nx * this.fitW * this.zoom,
        this.ty + ny * this.fitH * this.zoom
      ];
    }

    screenToWorld(sx, sy) {
      const dw = Math.max(1, this.fitW * this.zoom);
      const dh = Math.max(1, this.fitH * this.zoom);
      return [(sx - this.tx) / dw, (sy - this.ty) / dh];
    }

    tileToScreen(tx, ty) {
      return this.worldToScreen(tx / this.gridW, ty / this.gridH);
    }

    screenToTile(sx, sy) {
      const w = this.screenToWorld(sx, sy);
      return [w[0] * this.gridW, w[1] * this.gridH];
    }

    getView() {
      const drawW = this.fitW * this.zoom;
      const drawH = this.fitH * this.zoom;
      const pxPerTile = drawW / this.gridW;
      const physPxPerTile = pxPerTile * this.dpr;
      const minZoom = this.getMinZoom();
      const maxZoom = this.getMaxZoom();
      const tx = this.tx;
      const ty = this.ty;
      const width = this.width;
      const height = this.height;
      const gridW = this.gridW;
      const gridH = this.gridH;

      return {
        width,
        height,
        dpr: this.dpr,
        fitW: this.fitW,
        fitH: this.fitH,
        drawW,
        drawH,
        tx,
        ty,
        zoom: this.zoom,
        minZoom,
        maxZoom,
        atMinZoom: this.zoom <= minZoom + 0.005,
        atMaxZoom: this.zoom >= maxZoom - 0.005,
        pxPerTile,
        physPxPerTile,
        mode: this.mode,
        hiActive: this._isPaperHiActive(physPxPerTile),
        gridW,
        gridH,
        worldToScreen: (nx, ny) => [tx + nx * drawW, ty + ny * drawH],
        screenToWorld: (sx, sy) => [(sx - tx) / drawW, (sy - ty) / drawH],
        tileToScreen: (gx, gy) => [tx + (gx / gridW) * drawW, ty + (gy / gridH) * drawH],
        screenToTile: (sx, sy) => [((sx - tx) / drawW) * gridW, ((sy - ty) / drawH) * gridH],
        isVisible: (nx, ny, padPx) => {
          const pad = padPx != null ? padPx : 32;
          const sx = tx + nx * drawW;
          const sy = ty + ny * drawH;
          return sx >= -pad && sx <= width + pad && sy >= -pad && sy <= height + pad;
        }
      };
    }

    /* ---- Camera Operations & Pan Clamping ---- */

    _computeFitBox() {
      const pad = Math.max(0, this.fitPadding);
      const availW = Math.max(64, this.width - pad * 2);
      const availH = Math.max(64, this.height - pad * 2);
      if (availW / availH > this.aspect) {
        this.fitH = availH;
        this.fitW = availH * this.aspect;
      } else {
        this.fitW = availW;
        this.fitH = availW / this.aspect;
      }
    }

    _clampPan() {
      const scaledW = this.fitW * this.zoom;
      const scaledH = this.fitH * this.zoom;
      const marginX = Math.min(80, this.width * 0.12);
      const marginY = Math.min(80, this.height * 0.12);

      if (scaledW <= this.width) {
        this.tx = (this.width - scaledW) * 0.5;
      } else {
        this.tx = clamp(this.tx, this.width - scaledW - marginX, marginX);
      }

      if (scaledH <= this.height) {
        this.ty = (this.height - scaledH) * 0.5;
      } else {
        this.ty = clamp(this.ty, this.height - scaledH - marginY, marginY);
      }
    }

    _emitViewChange() {
      if (this.onViewChange) {
        this.onViewChange(this.getView(), this.getZoomInfo());
      }
    }

    resize() {
      if (this._destroyed) return;
      const rect = this.container.getBoundingClientRect();
      const nextW = Math.round(rect.width);
      const nextH = Math.round(rect.height);
      if (nextW < 10 || nextH < 10) return;

      const prevW = this.width;
      const prevH = this.height;
      const centerWorld = this._hasFittedOnce
        ? this.screenToWorld(prevW * 0.5, prevH * 0.5)
        : [0.5, 0.5];

      this.dpr = clamp(global.devicePixelRatio || 1, 1, MAX_DPR);
      this.width = nextW;
      this.height = nextH;
      this.canvas.width = Math.round(nextW * this.dpr);
      this.canvas.height = Math.round(nextH * this.dpr);
      this.canvas.style.width = nextW + "px";
      this.canvas.style.height = nextH + "px";

      this._computeFitBox();

      if (!this._hasFittedOnce) {
        this.zoom = 1.0;
        this.tx = (this.width - this.fitW) * 0.5;
        this.ty = (this.height - this.fitH) * 0.5;
        this._hasFittedOnce = true;
      } else {
        this.zoom = clamp(this.zoom, this.getMinZoom(), this.getMaxZoom());
        this.tx = this.width * 0.5 - centerWorld[0] * this.fitW * this.zoom;
        this.ty = this.height * 0.5 - centerWorld[1] * this.fitH * this.zoom;
        this._clampPan();
      }

      this._emitViewChange();
      this.requestRender();
    }

    fit(animate) {
      if (animate && !prefersReducedMotion()) {
        this.flyTo(0.5, 0.5, 1.0, 380);
        return;
      }
      this._anim = null;
      this._computeFitBox();
      this.zoom = 1.0;
      this.tx = (this.width - this.fitW) * 0.5;
      this.ty = (this.height - this.fitH) * 0.5;
      this._hasFittedOnce = true;
      this._emitViewChange();
      this.requestRender();
    }

    setMode(nextMode) {
      const m = this._normalizeMode(nextMode);
      if (m === this.mode && this._baseRecs[m]) return;
      this.mode = m;
      this._ensureBaseLayer(m);

      const maxZ = this.getMaxZoom(m);
      if (this.zoom > maxZ) {
        const center = this.screenToWorld(this.width * 0.5, this.height * 0.5);
        this.zoom = maxZ;
        this.tx = this.width * 0.5 - center[0] * this.fitW * this.zoom;
        this.ty = this.height * 0.5 - center[1] * this.fitH * this.zoom;
        this._clampPan();
        if (this.onZoomLimit) this.onZoomLimit(this.getZoomInfo());
      }
      this._emitViewChange();
      this.requestRender();
    }

    getMode() {
      return this.mode;
    }

    setOnRender(fn) {
      this.onRender = typeof fn === "function" ? fn : null;
      this.requestRender();
    }

    setZoom(targetZoom, cx, cy) {
      this._anim = null;
      const sx = cx != null ? cx : this.width * 0.5;
      const sy = cy != null ? cy : this.height * 0.5;
      const world = this.screenToWorld(sx, sy);

      const minZ = this.getMinZoom();
      const maxZ = this.getMaxZoom();
      const raw = Number(targetZoom);
      const clamped = clamp(raw, minZ, maxZ);
      const hitLimit = (raw > maxZ + 0.001 && this.zoom >= maxZ - 0.005) ||
                       (raw < minZ - 0.001 && this.zoom <= minZ + 0.005) ||
                       Math.abs(raw - clamped) > 0.001;

      this.zoom = clamped;
      this.tx = sx - world[0] * this.fitW * this.zoom;
      this.ty = sy - world[1] * this.fitH * this.zoom;
      this._clampPan();
      this._emitViewChange();
      if (hitLimit && this.onZoomLimit) {
        this.onZoomLimit(this.getZoomInfo());
      }
      this.requestRender();
    }

    zoomBy(factor, cx, cy, animate) {
      const sx = cx != null ? cx : this.width * 0.5;
      const sy = cy != null ? cy : this.height * 0.5;
      const rawTarget = this.zoom * factor;
      const minZ = this.getMinZoom();
      const maxZ = this.getMaxZoom();
      const clamped = clamp(rawTarget, minZ, maxZ);

      if (Math.abs(clamped - this.zoom) < 0.001) {
        if (this.onZoomLimit) this.onZoomLimit(this.getZoomInfo());
        return;
      }

      if (animate && !prefersReducedMotion()) {
        const w = this.screenToWorld(sx, sy);
        const endTx = sx - w[0] * this.fitW * clamped;
        const endTy = sy - w[1] * this.fitH * clamped;
        this._startCameraAnim(clamped, endTx, endTy, 200, Math.abs(rawTarget - clamped) > 0.001);
      } else {
        this.setZoom(rawTarget, sx, sy);
      }
    }

    flyTo(nx, ny, targetZoom, durationMs) {
      const minZ = this.getMinZoom();
      const maxZ = this.getMaxZoom();
      const desiredZ = targetZoom != null ? clamp(Number(targetZoom), minZ, maxZ) : this.zoom;
      const endTx = this.width * 0.5 - clamp(nx, 0, 1) * this.fitW * desiredZ;
      const endTy = this.height * 0.5 - clamp(ny, 0, 1) * this.fitH * desiredZ;
      const dur = durationMs != null ? Number(durationMs) : 520;

      if (dur <= 0 || prefersReducedMotion()) {
        this._anim = null;
        this.zoom = desiredZ;
        this.tx = endTx;
        this.ty = endTy;
        this._clampPan();
        this._emitViewChange();
        this.requestRender();
        return;
      }

      this._startCameraAnim(desiredZ, endTx, endTy, dur, false);
    }

    fitToBounds(x0, y0, x1, y1, paddingFrac, durationMs) {
      const pad = paddingFrac != null ? clamp(paddingFrac, 0.02, 0.4) : 0.14;
      const bw = Math.max(0.05, Math.abs(x1 - x0));
      const bh = Math.max(0.05, Math.abs(y1 - y0));
      const zx = (this.width * (1 - pad * 2)) / (bw * this.fitW);
      const zy = (this.height * (1 - pad * 2)) / (bh * this.fitH);
      const targetZ = clamp(Math.min(zx, zy), this.getMinZoom(), this.getMaxZoom());
      this.flyTo((x0 + x1) * 0.5, (y0 + y1) * 0.5, targetZ, durationMs != null ? durationMs : 460);
    }

    _startCameraAnim(toZoom, toTx, toTy, durationMs, notifyLimitAtEnd) {
      // Pre-clamp target pan so the animation lands cleanly with zero post-snap jump
      const savedZ = this.zoom, savedTx = this.tx, savedTy = this.ty;
      this.zoom = toZoom;
      this.tx = toTx;
      this.ty = toTy;
      this._clampPan();
      const clampedTx = this.tx;
      const clampedTy = this.ty;
      this.zoom = savedZ;
      this.tx = savedTx;
      this.ty = savedTy;

      this._anim = {
        startTime: performance.now(),
        duration: Math.max(60, durationMs),
        fromZoom: savedZ,
        toZoom,
        fromTx: savedTx,
        toTx: clampedTx,
        fromTy: savedTy,
        toTy: clampedTy,
        notifyLimit: Boolean(notifyLimitAtEnd)
      };
      this.requestRender();
    }

    /* ---- Base Layer & Progressive paper_hi Tile Streaming ---- */

    _ensureBaseLayer(mode) {
      const rel = this._layerRelForMode(mode);
      const existing = this._baseRecs[mode];
      if (existing && existing.url === resolveMediaUrl(rel)) return existing;

      if (this.onLoadChange) {
        this.onLoadChange({ loading: true, ready: false, failed: false, mode });
      }
      const rec = loadBaseLayerImage(
        rel,
        () => {
          if (this._destroyed) return;
          if (this.mode === mode && this.onLoadChange) {
            this.onLoadChange({ loading: false, ready: true, failed: false, mode });
          }
          this.requestRender();
        },
        () => {
          if (this._destroyed) return;
          if (this.mode === mode && this.onLoadChange) {
            this.onLoadChange({ loading: false, ready: false, failed: true, mode });
          }
          this.requestRender();
        }
      );
      this._baseRecs[mode] = rec;
      if (rec && rec.loaded && this.mode === mode && this.onLoadChange) {
        this.onLoadChange({ loading: false, ready: true, failed: false, mode });
      }
      return rec;
    }

    _streamAndDrawPaperHi(ctx, view, now) {
      const hi = this._compiled && this._compiled.hiMeta;
      if (!hi || !view.hiActive) return false;

      const chunk = hi.chunk_tiles || 40;
      const tilePx = hi.px_per_tile || 48;
      const pad = hi.pad != null ? hi.pad : 24;
      const cols = hi.cols || 14;
      const rows = hi.rows || 9;
      const tileSet = this._compiled.hiTileSet;
      const reduced = prefersReducedMotion();

      // Visible tile bounds
      const topLeft = view.screenToTile(0, 0);
      const botRight = view.screenToTile(view.width, view.height);
      const cx0 = clamp(Math.floor(topLeft[0] / chunk), 0, cols - 1);
      const cy0 = clamp(Math.floor(topLeft[1] / chunk), 0, rows - 1);
      const cx1 = clamp(Math.floor(botRight[0] / chunk), 0, cols - 1);
      const cy1 = clamp(Math.floor(botRight[1] / chunk), 0, rows - 1);

      const centerTileX = (topLeft[0] + botRight[0]) * 0.5;
      const centerTileY = (topLeft[1] + botRight[1]) * 0.5;

      const toRequest = [];
      let anyFading = false;

      for (let cy = cy0; cy <= cy1; cy++) {
        for (let cx = cx0; cx <= cx1; cx++) {
          const key = cx + "_" + cy;
          if (tileSet && !tileSet.has(key)) continue;

          const entry = this._hiCache.get(key);
          if (entry && entry.loaded && entry.img) {
            entry.lastUsed = now;
            if (entry.alpha < 1) {
              entry.alpha = reduced ? 1 : clamp((now - entry.loadedAt) / TILE_FADE_MS, 0, 1);
              if (entry.alpha < 1) anyFading = true;
            }

            const t0x = cx * chunk;
            const t0y = cy * chunk;
            const tw = Math.min(chunk, this.gridW - t0x);
            const th = Math.min(chunk, this.gridH - t0y);

            let dx = view.tx + (t0x / this.gridW) * view.drawW;
            let dy = view.ty + (t0y / this.gridH) * view.drawH;
            let dw = (tw / this.gridW) * view.drawW;
            let dh = (th / this.gridH) * view.drawH;

            let sx = pad;
            let sy = pad;
            let sw = tw * tilePx;
            let sh = th * tilePx;

            // Subpixel inner-edge bleed (0.5 CSS px well inside 24px overlap pad) prevents tile seam hairlines
            const bleedCss = 0.5;
            const bleedSrcX = Math.min(pad * 0.5, bleedCss * (sw / Math.max(1, dw)));
            const bleedSrcY = Math.min(pad * 0.5, bleedCss * (sh / Math.max(1, dh)));
            if (cx > 0) {
              dx -= bleedCss; dw += bleedCss;
              sx -= bleedSrcX; sw += bleedSrcX;
            }
            if (cx < cols - 1) {
              dw += bleedCss;
              sw += bleedSrcX;
            }
            if (cy > 0) {
              dy -= bleedCss; dh += bleedCss;
              sy -= bleedSrcY; sh += bleedSrcY;
            }
            if (cy < rows - 1) {
              dh += bleedCss;
              sh += bleedSrcY;
            }

            if (entry.alpha < 1) {
              ctx.save();
              ctx.globalAlpha = entry.alpha;
              ctx.drawImage(entry.img, sx, sy, sw, sh, dx, dy, dw, dh);
              ctx.restore();
            } else {
              ctx.drawImage(entry.img, sx, sy, sw, sh, dx, dy, dw, dh);
            }
          } else if (!entry && !this._hiInFlight.has(key)) {
            const tileCenterX = (cx + 0.5) * chunk;
            const tileCenterY = (cy + 0.5) * chunk;
            const d2 = (tileCenterX - centerTileX) ** 2 + (tileCenterY - centerTileY) ** 2;
            toRequest.push({ cx, cy, key, d2 });
          }
        }
      }

      // Queue visible missing chunks closest to viewport center first
      if (toRequest.length && this._hiInFlight.size < MAX_CONCURRENT_TILES) {
        toRequest.sort((a, b) => a.d2 - b.d2);
        const budget = MAX_CONCURRENT_TILES - this._hiInFlight.size;
        for (let i = 0; i < Math.min(budget, toRequest.length); i++) {
          this._requestHiTile(toRequest[i].cx, toRequest[i].cy, toRequest[i].key);
        }
      }

      // LRU eviction above cache budget
      if (this._hiCache.size > this.paperHiCacheSize) {
        const entries = Array.from(this._hiCache.values());
        entries.sort((a, b) => a.lastUsed - b.lastUsed);
        const dropCount = this._hiCache.size - this.paperHiCacheSize;
        for (let i = 0; i < dropCount; i++) {
          this._hiCache.delete(entries[i].key);
        }
      }

      return anyFading;
    }

    _requestHiTile(cx, cy, key) {
      const hi = this._compiled && this._compiled.hiMeta;
      if (!hi) return;
      this._hiInFlight.add(key);

      const rel = `${hi.dir}/near_${cx}_${cy}.jpg`;
      const img = new Image();
      img.decoding = "async";

      const finishLoaded = () => {
        this._hiInFlight.delete(key);
        if (this._destroyed) return;
        const now = performance.now();
        this._hiCache.set(key, {
          key,
          img,
          loaded: true,
          failed: false,
          loadedAt: now,
          lastUsed: now,
          alpha: prefersReducedMotion() ? 1 : 0.01
        });
        this.requestRender();
      };

      img.onload = () => {
        if (typeof img.decode === "function") {
          img.decode().then(finishLoaded, finishLoaded);
        } else {
          finishLoaded();
        }
      };
      img.onerror = () => {
        this._hiInFlight.delete(key);
        this._hiCache.set(key, {
          key,
          img: null,
          loaded: false,
          failed: true,
          loadedAt: performance.now(),
          lastUsed: performance.now(),
          alpha: 0
        });
      };
      img.src = resolveMediaUrl(rel);
    }

    /* ---- Refined Loading Indicator ---- */

    _drawLoadingOverlay(ctx, view, now, failed) {
      const isLight = currentTheme() === "light";
      // Archival map frame placeholder
      ctx.save();
      ctx.fillStyle = isLight ? "#ece1cb" : "#1d1712";
      ctx.fillRect(view.tx, view.ty, view.drawW, view.drawH);

      // Subtle latitude/longitude cartographic grid lines inside placeholder
      ctx.strokeStyle = isLight ? "rgba(120, 92, 54, 0.14)" : "rgba(217, 168, 90, 0.10)";
      ctx.lineWidth = 1;
      const cols = 6, rows = 4;
      for (let i = 1; i < cols; i++) {
        const x = view.tx + (view.drawW * i) / cols;
        ctx.beginPath();
        ctx.moveTo(x, view.ty);
        ctx.lineTo(x, view.ty + view.drawH);
        ctx.stroke();
      }
      for (let j = 1; j < rows; j++) {
        const y = view.ty + (view.drawH * j) / rows;
        ctx.beginPath();
        ctx.moveTo(view.tx, y);
        ctx.lineTo(view.tx + view.drawW, y);
        ctx.stroke();
      }

      // Centered brass & ink loading plaque
      const cx = view.width * 0.5;
      const cy = view.height * 0.5;
      const label = failed
        ? tr("Unable to load the Cultivation Continent map", "Không thể tải bản đồ Đại Lục Tu Tiên")
        : tr("Unfurling the Cultivation Continent...", "Đang mở họa đồ Đại Lục Tu Tiên...");

      ctx.font = "600 13px 'SiteLiterata', 'Noto Serif', 'Times New Roman', serif";
      const textW = ctx.measureText(label).width;
      const boxW = Math.max(210, textW + 58);
      const boxH = 42;
      const bx = cx - boxW * 0.5;
      const by = cy - boxH * 0.5;

      ctx.fillStyle = isLight ? "rgba(251, 247, 239, 0.94)" : "rgba(24, 18, 14, 0.92)";
      ctx.strokeStyle = isLight ? "rgba(140, 91, 20, 0.45)" : "rgba(217, 168, 90, 0.48)";
      ctx.lineWidth = 1.25;
      ctx.beginPath();
      if (typeof ctx.roundRect === "function") {
        ctx.roundRect(bx, by, boxW, boxH, 8);
      } else {
        ctx.rect(bx, by, boxW, boxH);
      }
      ctx.fill();
      ctx.stroke();

      // Spinner arc or warning dot
      const iconX = bx + 22;
      if (failed) {
        ctx.fillStyle = "#c75d4d";
        ctx.beginPath();
        ctx.arc(iconX, cy, 5, 0, Math.PI * 2);
        ctx.fill();
      } else {
        const ang = prefersReducedMotion() ? 0 : (now * 0.0045) % (Math.PI * 2);
        ctx.strokeStyle = isLight ? "rgba(140, 91, 20, 0.25)" : "rgba(217, 168, 90, 0.22)";
        ctx.lineWidth = 2.2;
        ctx.beginPath();
        ctx.arc(iconX, cy, 7.5, 0, Math.PI * 2);
        ctx.stroke();

        ctx.strokeStyle = isLight ? "#8c5b14" : "#d9a85a";
        ctx.lineCap = "round";
        ctx.beginPath();
        ctx.arc(iconX, cy, 7.5, ang, ang + Math.PI * 1.15);
        ctx.stroke();
      }

      ctx.fillStyle = isLight ? "#2a1f15" : "#efe5d6";
      ctx.textAlign = "left";
      ctx.textBaseline = "middle";
      ctx.fillText(label, bx + 38, cy + 0.5);
      ctx.restore();
    }

    /* ---- Main Frame Render Loop ---- */

    requestRender() {
      if (this._destroyed || this._rafId) return;
      this._rafId = global.requestAnimationFrame((now) => {
        this._rafId = 0;
        this._tick(now);
      });
    }

    renderNow() {
      if (this._destroyed) return;
      this._tick(performance.now());
    }

    _tick(now) {
      if (this._destroyed) return;
      let keepAnimating = false;

      // Advance active camera flyTo / zoom animation
      if (this._anim) {
        const a = this._anim;
        const t = clamp((now - a.startTime) / a.duration, 0, 1);
        const e = easeInOutCubic(t);
        this.zoom = a.fromZoom + (a.toZoom - a.fromZoom) * e;
        this.tx = a.fromTx + (a.toTx - a.fromTx) * e;
        this.ty = a.fromTy + (a.toTy - a.fromTy) * e;
        this._clampPan();
        this._emitViewChange();
        if (t >= 1) {
          this._anim = null;
          if (a.notifyLimit && this.onZoomLimit) {
            this.onZoomLimit(this.getZoomInfo());
          }
        } else {
          keepAnimating = true;
        }
      }

      const ctx = this.ctx;
      const view = this.getView();

      if (view.hiActive !== this._lastHiActive) {
        this._lastHiActive = view.hiActive;
        this._emitViewChange();
      }

      // HiDPI transform + crisp bicubic sampling
      ctx.setTransform(this.dpr, 0, 0, this.dpr, 0, 0);
      ctx.imageSmoothingEnabled = true;
      ctx.imageSmoothingQuality = "high";

      // Backdrop fill
      ctx.fillStyle = currentTheme() === "light" ? this.backdropLight : this.backdropDark;
      ctx.fillRect(0, 0, view.width, view.height);

      // Base map layer (6480x4320 paper_overview or near_relief)
      const baseRec = this._ensureBaseLayer(this.mode);
      if (baseRec && baseRec.loaded) {
        ctx.drawImage(baseRec.img, view.tx, view.ty, view.drawW, view.drawH);

        // Streamed 48px/tile paper_hi chunks over overview when zoomed in close
        if (view.hiActive) {
          const fading = this._streamAndDrawPaperHi(ctx, view, now);
          if (fading) keepAnimating = true;
        }
      } else {
        this._drawLoadingOverlay(ctx, view, now, Boolean(baseRec && baseRec.failed));
        if (!baseRec || !baseRec.failed) {
          if (!prefersReducedMotion()) keepAnimating = true;
        }
      }

      // Page-specific overlay hook (territories, borders, places, routes, beacons, etc.)
      if (this.onRender) {
        this.onRender(ctx, view, this);
      }

      if (keepAnimating) {
        this.requestRender();
      }
    }

    /* ---- Convenience Delegated Helpers ---- */

    hitTestRegion(nx, ny) {
      return hitTestRegion(nx, ny, this.geo);
    }

    drawTerritories(opts) {
      const merged = Object.assign({ geo: this.geo }, opts || {});
      drawTerritories(this.ctx, this.getView(), merged);
    }

    drawEventBeacon(nx, ny, color, progress01) {
      drawEventBeacon(this.ctx, this.getView(), nx, ny, color, progress01);
    }

    getSymbolImage(key) {
      return getSymbolImage(key, () => this.requestRender(), this.geo);
    }

    drawSymbol(key, sx, sy, sizePx, opts) {
      const merged = Object.assign({ geo: this.geo, onLoad: () => this.requestRender() }, opts || {});
      return drawSymbol(this.ctx, key, sx, sy, sizePx, merged);
    }

    /* ---- Pointer, Wheel, Pinch & Resize Events ---- */

    _addListener(target, type, fn, options) {
      target.addEventListener(type, fn, options);
      this._boundHandlers.push({ target, type, fn, options });
    }

    _canvasPoint(ev) {
      const rect = this.canvas.getBoundingClientRect();
      return [ev.clientX - rect.left, ev.clientY - rect.top];
    }

    _bindEvents() {
      // ResizeObserver for crisp HiDPI updates on layout / sidebar toggles
      if (typeof global.ResizeObserver === "function") {
        this._resizeObserver = new global.ResizeObserver(() => this.resize());
        this._resizeObserver.observe(this.container);
      } else {
        this._addListener(global, "resize", () => this.resize());
      }

      // Repaint cleanly on site theme or language changes
      const s = shell();
      if (s && typeof s.onThemeChange === "function") {
        this._unsubTheme = s.onThemeChange(() => this.requestRender());
      }
      if (s && typeof s.onLangChange === "function") {
        this._unsubLang = s.onLangChange(() => this.requestRender());
      }

      if (!this.interactive) return;

      this.canvas.style.touchAction = "none";

      // Wheel zoom anchored to cursor
      this._addListener(this.canvas, "wheel", (ev) => {
        ev.preventDefault();
        const pt = this._canvasPoint(ev);
        let dy = ev.deltaY;
        if (ev.deltaMode === 1) dy *= 28;
        else if (ev.deltaMode === 2) dy *= 240;
        const clampedDy = clamp(dy, -160, 160);
        const factor = Math.exp(-clampedDy * 0.0022);
        this.setZoom(this.zoom * factor, pt[0], pt[1]);
      }, { passive: false });

      // Double-click smooth zoom in
      this._addListener(this.canvas, "dblclick", (ev) => {
        ev.preventDefault();
        const pt = this._canvasPoint(ev);
        this.zoomBy(1.75, pt[0], pt[1], true);
      });

      // Pointer drag pan + 2-finger pinch zoom
      this._addListener(this.canvas, "pointerdown", (ev) => {
        if (ev.button !== 0 && ev.button !== 1 && ev.pointerType === "mouse") return;
        this._anim = null;
        try { this.canvas.setPointerCapture(ev.pointerId); } catch (_) {}
        const pt = this._canvasPoint(ev);
        this._pointers.set(ev.pointerId, { x: pt[0], y: pt[1] });

        if (this._pointers.size === 1) {
          this._dragging = true;
          this._dragMoved = false;
          this._dragStartX = pt[0];
          this._dragStartY = pt[1];
          this._dragOrigTx = this.tx;
          this._dragOrigTy = this.ty;
        } else if (this._pointers.size === 2) {
          this._dragging = false;
          this._dragMoved = true;
          const pts = Array.from(this._pointers.values());
          this._pinchPrevDist = Math.hypot(pts[1].x - pts[0].x, pts[1].y - pts[0].y);
          this._pinchPrevMidX = (pts[0].x + pts[1].x) * 0.5;
          this._pinchPrevMidY = (pts[0].y + pts[1].y) * 0.5;
        }
      });

      this._addListener(this.canvas, "pointermove", (ev) => {
        const pt = this._canvasPoint(ev);
        if (this._pointers.has(ev.pointerId)) {
          this._pointers.set(ev.pointerId, { x: pt[0], y: pt[1] });
        }

        if (this._pointers.size === 2) {
          const pts = Array.from(this._pointers.values());
          const dist = Math.hypot(pts[1].x - pts[0].x, pts[1].y - pts[0].y);
          const midX = (pts[0].x + pts[1].x) * 0.5;
          const midY = (pts[0].y + pts[1].y) * 0.5;

          if (this._pinchPrevDist > 8 && dist > 8) {
            const world = this.screenToWorld(this._pinchPrevMidX, this._pinchPrevMidY);
            const nextZ = clamp(this.zoom * (dist / this._pinchPrevDist), this.getMinZoom(), this.getMaxZoom());
            this.zoom = nextZ;
            this.tx = midX - world[0] * this.fitW * this.zoom;
            this.ty = midY - world[1] * this.fitH * this.zoom;
            this._clampPan();
            this._emitViewChange();
            this.requestRender();
          }
          this._pinchPrevDist = dist;
          this._pinchPrevMidX = midX;
          this._pinchPrevMidY = midY;
          return;
        }

        if (this._dragging) {
          const dx = pt[0] - this._dragStartX;
          const dy = pt[1] - this._dragStartY;
          if (!this._dragMoved && Math.hypot(dx, dy) >= DRAG_THRESHOLD_PX) {
            this._dragMoved = true;
            this.canvas.style.cursor = "grabbing";
          }
          if (this._dragMoved) {
            this.tx = this._dragOrigTx + dx;
            this.ty = this._dragOrigTy + dy;
            this._clampPan();
            this._emitViewChange();
            this.requestRender();
          }
          return;
        }

        if (this.onHover) {
          const w = this.screenToWorld(pt[0], pt[1]);
          this.onHover({
            sx: pt[0],
            sy: pt[1],
            nx: w[0],
            ny: w[1],
            regionId: this.hitTestRegion(w[0], w[1])
          }, ev);
        }
      });

      const endPointer = (ev, cancelled) => {
        const wasDragging = this._dragging;
        const wasMoved = this._dragMoved;
        this._pointers.delete(ev.pointerId);
        if (this._pointers.size < 2) {
          this._pinchPrevDist = 0;
        }
        if (this._pointers.size === 0) {
          this._dragging = false;
          this._dragMoved = false;
          this.canvas.style.cursor = "";
        }
        try { this.canvas.releasePointerCapture(ev.pointerId); } catch (_) {}

        if (!cancelled && wasDragging && !wasMoved && this.onClick) {
          const pt = this._canvasPoint(ev);
          const w = this.screenToWorld(pt[0], pt[1]);
          this.onClick({
            sx: pt[0],
            sy: pt[1],
            nx: w[0],
            ny: w[1],
            regionId: this.hitTestRegion(w[0], w[1])
          }, ev);
        }
      };

      this._addListener(this.canvas, "pointerup", (ev) => endPointer(ev, false));
      this._addListener(this.canvas, "pointercancel", (ev) => endPointer(ev, true));
      this._addListener(this.canvas, "pointerleave", () => {
        if (!this._dragging && this.onHoverLeave) this.onHoverLeave();
      });
    }

    destroy() {
      if (this._destroyed) return;
      this._destroyed = true;
      if (this._rafId) {
        global.cancelAnimationFrame(this._rafId);
        this._rafId = 0;
      }
      if (this._resizeObserver) {
        this._resizeObserver.disconnect();
        this._resizeObserver = null;
      }
      if (this._unsubTheme) { this._unsubTheme(); this._unsubTheme = null; }
      if (this._unsubLang) { this._unsubLang(); this._unsubLang = null; }
      for (let i = 0; i < this._boundHandlers.length; i++) {
        const h = this._boundHandlers[i];
        h.target.removeEventListener(h.type, h.fn, h.options);
      }
      this._boundHandlers = [];
      this._hiCache.clear();
      this._hiInFlight.clear();
      this._pointers.clear();
    }
  }

  /* ========================================================================
   * Static Exports on window.WorldMapEngine
   * ======================================================================== */

  WorldMapEngine.create = function (opts) {
    return new WorldMapEngine(opts);
  };
  WorldMapEngine.drawTerritories = drawTerritories;
  WorldMapEngine.drawEventBeacon = drawEventBeacon;
  WorldMapEngine.getSymbolImage = getSymbolImage;
  WorldMapEngine.getSymbolRecord = getSymbolRecord;
  WorldMapEngine.preloadSymbols = preloadSymbols;
  WorldMapEngine.drawSymbol = drawSymbol;
  WorldMapEngine.pointInRegion = pointInRegion;
  WorldMapEngine.hitTestRegion = hitTestRegion;
  WorldMapEngine.getGeoData = getGeoData;

  global.WorldMapEngine = WorldMapEngine;
})(typeof window !== "undefined" ? window : globalThis);
