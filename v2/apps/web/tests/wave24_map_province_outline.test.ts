/**
 * Wave 24 Province Hover/Selection Vector Outline regression suite.
 *
 * Verifies:
 * - Per-tile `isSeam` hover/selection lighting block is completely removed from `TERRAIN_FRAG`
 * - Exact v1 Chaikin-smoothed closed-perimeter extraction (`midpoints -> chaikin -> chaikin`),
 *   including sea (`0`) neighbors, non-orthogonal smoothed diagonals, and lazy caching
 * - Screen-constant mitred ribbon geometry + hover/selected mesh uniforms, render order (`5.5`),
 *   hover-on-selected suppression, viewport resize sync, and clean disposal
 * - `map_scene.ts <= 600` LOC, LF line endings, zero `as any`, zero raw hex/rgb/hsl color literals
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import * as THREE from "three";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      for (const ext of [".ts", ".tsx"]) {
        const candidate = path.join(parentDir, specifier.slice(0, -3) + ext);
        if (fs.existsSync(candidate)) {
          return nextResolve(pathToFileURL(candidate).href, context);
        }
      }
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const MAP_DIR = path.resolve(HERE, "../src/render/map");

const { ResourceScope } = await import("../src/render/resource_scope.js");
const { MAP_RENDER_ORDER } = await import("../src/render/map/map_layers.js");
const { TERRAIN_FRAG } = await import("../src/render/map/map_terrain_shader.js");
const { MapScene } = await import("../src/render/map/map_scene.js");
const {
  MapProvinceOutlineLayer,
  PROVINCE_OUTLINE_FRAG,
  PROVINCE_OUTLINE_HOVER_HALF_W_PX,
  PROVINCE_OUTLINE_RENDER_ORDER,
  PROVINCE_OUTLINE_SELECTED_HALF_W_PX,
  PROVINCE_OUTLINE_VERT,
  buildOutlineRibbonBuffers,
  computeProvinceBounds,
  extractProvinceOutlinePolylines,
} = await import("../src/render/map/map_province_outline.js");

function makeLShapedGrid(): { readonly grid: Uint16Array; readonly width: number; readonly height: number } {
  const width = 10;
  const height = 10;
  const grid = new Uint16Array(width * height);
  // Province 7: L-shape bordering sea (0) on west/south/north and province 9 on east.
  const prov7Tiles: readonly (readonly [number, number])[] = [
    [2, 2],
    [3, 2],
    [4, 2],
    [2, 3],
    [2, 4],
  ];
  for (const [x, y] of prov7Tiles) {
    grid[y * width + x] = 7;
  }
  // Adjacent inland province 9 touching east side of province 7.
  grid[2 * width + 5] = 9;
  grid[3 * width + 5] = 9;
  return { grid, width, height };
}

describe("Wave 24 Campaign Map Province Vector Outline", () => {
  it("removes per-tile isSeam hover/selected wash from TERRAIN_FRAG while preserving uBorderAccentTex", () => {
    assert.equal(TERRAIN_FRAG.includes("isSeam"), false, "TERRAIN_FRAG must not contain per-tile isSeam");
    assert.equal(TERRAIN_FRAG.includes("uHoverProvId"), false, "TERRAIN_FRAG must not mix hover color per-tile");
    assert.equal(TERRAIN_FRAG.includes("uSelectedProvId"), false, "TERRAIN_FRAG must not mix selected color per-tile");
    assert.equal(TERRAIN_FRAG.includes("uBorderAccentTex"), true, "uBorderAccentTex must remain intact");
    assert.equal(/\brgb\s*\(/.test(TERRAIN_FRAG), false, "TERRAIN_FRAG must have zero rgb(...) strings");
  });

  it("extracts closed, Chaikin-smoothed outline with non-orthogonal diagonals and sea edges on an L-shaped province", () => {
    const { grid, width, height } = makeLShapedGrid();
    const bounds = computeProvinceBounds(grid, width, height);
    assert.deepEqual(bounds.get(7), { x0: 2, y0: 2, x1: 5, y1: 5 });
    assert.deepEqual(bounds.get(9), { x0: 5, y0: 2, x1: 6, y1: 4 });
    assert.equal(bounds.has(0), false, "sea (0) must never receive a bounding box");

    const polylines = extractProvinceOutlinePolylines(grid, 7, bounds, width, height);
    assert.equal(polylines.length, 1, "L-shaped province must chain into a single perimeter loop");
    const loop = polylines[0];
    assert.ok(loop !== undefined);
    assert.equal(loop.closed, true, "perimeter polyline must be a closed loop");

    const first = loop.points[0];
    const last = loop.points[loop.points.length - 1];
    assert.ok(first !== undefined && last !== undefined);
    assert.ok(Math.hypot(first[0] - last[0], first[1] - last[1]) < 1e-6, "closed loop must wrap cleanly without open seam");

    // 12 unit boundary edges -> 12 midpoints -> 24 Chaikin-1 -> 48 Chaikin-2 + 1 closing repeat = 49 points.
    assert.equal(loop.points.length, 49);

    // Verify smooth non-orthogonal diagonals exist (both dx and dy non-zero) and coastal edges bordering sea 0 are covered.
    let diagonalSegments = 0;
    let minX = Infinity;
    let maxX = -Infinity;
    let minY = Infinity;
    let maxY = -Infinity;
    for (let i = 0; i < loop.points.length - 1; i += 1) {
      const a = loop.points[i];
      const b = loop.points[i + 1];
      if (a === undefined || b === undefined) continue;
      minX = Math.min(minX, a[0]);
      maxX = Math.max(maxX, a[0]);
      minY = Math.min(minY, a[1]);
      maxY = Math.max(maxY, a[1]);
      const dx = Math.abs(b[0] - a[0]);
      const dy = Math.abs(b[1] - a[1]);
      if (dx > 1e-3 && dy > 1e-3) diagonalSegments += 1;
    }
    assert.ok(diagonalSegments >= 12, `expected smooth non-orthogonal diagonals across corners, got ${diagonalSegments}`);
    assert.ok(minX <= 2.15 && maxX >= 4.85 && minY <= 2.15 && maxY >= 4.85, "outline must wrap both sea-facing and inland borders");

    // Build mitred ribbon buffers and verify watertight closed-loop indexing & finite normals.
    const ribbon = buildOutlineRibbonBuffers(polylines);
    const uniqueVerts = loop.points.length - 1;
    assert.equal(ribbon.positions.length, uniqueVerts * 2 * 3);
    assert.equal(ribbon.normals.length, uniqueVerts * 2 * 2);
    assert.equal(ribbon.sides.length, uniqueVerts * 2);
    assert.equal(ribbon.indices.length, uniqueVerts * 6);

    for (let i = 0; i < ribbon.normals.length; i += 1) {
      assert.equal(Number.isFinite(ribbon.normals[i]), true, "every mitre normal component must be finite");
    }
    // Last segment must wrap directly back to vertex pair 0..1 with zero seam.
    const lastSegBase = (uniqueVerts - 1) * 6;
    assert.equal(ribbon.indices[lastSegBase + 2], 0);
    assert.equal(ribbon.indices[lastSegBase + 4], 1);
    assert.equal(ribbon.indices[lastSegBase + 5], 0);
  });

  it("mounts hover & selected meshes at renderOrder 5.5 with lazy caching, screen-constant uniforms, and clean disposal", () => {
    const { grid, width, height } = makeLShapedGrid();
    const scope = new ResourceScope();
    const scene = new THREE.Scene();
    const viewport = new THREE.Vector2(1280, 720);
    const layer = new MapProvinceOutlineLayer(scope, scene, viewport);

    assert.equal(PROVINCE_OUTLINE_RENDER_ORDER, 5.5);
    assert.ok(PROVINCE_OUTLINE_RENDER_ORDER > MAP_RENDER_ORDER.borders);
    assert.ok(PROVINCE_OUTLINE_RENDER_ORDER < MAP_RENDER_ORDER.diamonds);
    assert.equal(layer.hoverMesh.renderOrder, 5.5);
    assert.equal(layer.selectedMesh.renderOrder, 5.5);
    assert.equal(layer.hoverMesh.visible, false);
    assert.equal(layer.selectedMesh.visible, false);

    const hoverMat = layer.hoverMesh.material as THREE.ShaderMaterial;
    const selectedMat = layer.selectedMesh.material as THREE.ShaderMaterial;
    assert.equal(hoverMat.uniforms["uHalfWidthPx"]?.value, PROVINCE_OUTLINE_HOVER_HALF_W_PX);
    assert.equal(selectedMat.uniforms["uHalfWidthPx"]?.value, PROVINCE_OUTLINE_SELECTED_HALF_W_PX);
    assert.equal(hoverMat.uniforms["uSelected"]?.value, 0);
    assert.equal(selectedMat.uniforms["uSelected"]?.value, 1);
    assert.equal(hoverMat.depthTest, false);
    assert.equal(hoverMat.depthWrite, false);
    assert.equal(selectedMat.depthTest, false);
    assert.equal(selectedMat.depthWrite, false);

    // Exact v1 shader passes and screen-constant clip-space extrusion.
    assert.ok(PROVINCE_OUTLINE_VERT.includes("uViewport"));
    assert.ok(PROVINCE_OUTLINE_VERT.includes("uHalfWidthPx"));
    assert.ok(PROVINCE_OUTLINE_FRAG.includes("vec3(0.95, 0.88, 0.65)"));
    assert.ok(PROVINCE_OUTLINE_FRAG.includes("vec3(0.098, 0.059, 0.031)"));
    assert.ok(PROVINCE_OUTLINE_FRAG.includes("vec3(1.0, 0.847, 0.4)"));
    assert.ok(PROVINCE_OUTLINE_FRAG.includes("vec3(1.0, 0.969, 0.82)"));

    // Lazy caching: setIdGrid precomputes bounds only; polylines are built on first access.
    layer.setIdGrid(grid, width, height);
    assert.equal(layer.getCacheSize(), 0, "outlines must be extracted lazily");

    layer.setHoverProvince(7);
    assert.equal(layer.getCacheSize(), 1);
    assert.equal(layer.hoverMesh.visible, true);
    assert.equal(layer.selectedMesh.visible, false);

    // Selecting the hovered province suppresses hover mesh and shows selected mesh without duplicating cache work.
    layer.setSelectedProvince(7);
    assert.equal(layer.getCacheSize(), 1);
    assert.equal(layer.hoverMesh.visible, false, "hover outline must hide when hoverProvId === selectedProvId");
    assert.equal(layer.selectedMesh.visible, true);

    // Hovering a different province displays both hover (9) and selected (7).
    layer.setHoverProvince(9);
    assert.equal(layer.getCacheSize(), 2);
    assert.equal(layer.hoverMesh.visible, true);
    assert.equal(layer.selectedMesh.visible, true);

    // Viewport resize updates uViewport cleanly on both materials.
    layer.setViewport(1920, 1080);
    assert.equal((hoverMat.uniforms["uViewport"]?.value as THREE.Vector2).x, 1920);
    assert.equal((selectedMat.uniforms["uViewport"]?.value as THREE.Vector2).y, 1080);

    // Reset clears selection and hides meshes; dispose detaches meshes cleanly.
    layer.reset();
    assert.equal(layer.hoverMesh.visible, false);
    assert.equal(layer.selectedMesh.visible, false);
    layer.dispose();
    assert.equal(scene.children.includes(layer.hoverMesh), false);
    assert.equal(scene.children.includes(layer.selectedMesh), false);
    scope.dispose();
  });

  it("enforces map_scene.ts <= 600 LOC, LF endings, zero banned casts/colors, and MapScene selection compatibility", () => {
    const sceneSrc = fs.readFileSync(path.join(MAP_DIR, "map_scene.ts"), "utf8");
    const outlineSrc = fs.readFileSync(path.join(MAP_DIR, "map_province_outline.ts"), "utf8");
    const sceneLines = sceneSrc.split("\n");
    assert.ok(sceneLines.length <= 600, `map_scene.ts must be <= 600 LOC, got ${sceneLines.length}`);
    assert.equal(sceneSrc.includes("\r"), false, "map_scene.ts must use LF line endings");
    assert.equal(outlineSrc.includes("\r"), false, "map_province_outline.ts must use LF line endings");

    const bannedColorRe = /#[0-9a-fA-F]{3,8}\b|\brgba?\s*\(|\bhsla?\s*\(/;
    assert.equal(/\bas\s+any\b/.test(sceneSrc), false, "map_scene.ts must have zero `as any`");
    assert.equal(/\bas\s+any\b/.test(outlineSrc), false, "map_province_outline.ts must have zero `as any`");
    assert.equal(bannedColorRe.test(sceneSrc), false, "map_scene.ts must have zero raw hex/rgb/hsl literals");
    assert.equal(bannedColorRe.test(outlineSrc), false, "map_province_outline.ts must have zero raw hex/rgb/hsl literals");

    // Preserve MapScene public selection & reset contract.
    const mapScene = new MapScene();
    mapScene.setSelectedProvince(15);
    assert.equal(mapScene.info().selectedProvinceId, 15);
    mapScene.resetWorldEffects();
    assert.equal(mapScene.info().selectedProvinceId, 0);
    mapScene.dispose();
  });
});
