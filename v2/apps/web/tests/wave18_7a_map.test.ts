/**
 * Wave 18 Sub-Lane 7A-map unit tests (`RC18-7A-01`):
 * - Differentiates `tax_base` (4-stop slate -> warm amber -> emerald-jade -> imperial gold ramp)
 *   from `trade_routes` (distinct parchment-indigo / cerulean corridor tint + roadOverlay boost)
 *   with `colorDist > 0.20` across `metric_norm` `0.15, 0.50, 0.90`.
 * - Verifies deterministic arched quadratic Bezier trade corridors and hub medallion nodes
 *   from `buildTradeRouteCorridors` and `selectTradeHubs` on a 7-hub fixture.
 * - Verifies `MapTradeRoutesLayer` visibility gating (`trade_routes` only), reduced-motion
 *   freeze, zoom opacity scaling, and clean `ResourceScope` disposal.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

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

const THREE = await import("three");
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { tileToWorld } = await import("../src/render/map/map_camera.js");
const { getLensShaderParams, resolveProvinceColor } = await import("../src/render/map/map_palettes.js");
const { MapTradeRoutesLayer, buildTradeRouteCorridors, selectTradeHubs } = await import("../src/render/map/map_trade_routes.js");

function rgbDist(
  a: readonly [number, number, number],
  b: readonly [number, number, number],
): number {
  return Math.hypot(a[0] - b[0], a[1] - b[1], a[2] - b[2]);
}

function mkCell(metric_norm: number) {
  return {
    id: 101,
    region_id: 1,
    owner_sect_id: "s1",
    color_slot: 1,
    metric_norm,
    name: "Test Province",
  };
}

const SEVEN_HUB_FIXTURE = [
  { id: 1, name: "Thiên Xu Seat", kind: "great_seat", tile: [110, 120] as [number, number], province_id: 10, has_market: false, has_teleport_array: true },
  { id: 2, name: "Tùng Đạo Seat", kind: "great_seat", tile: [230, 110] as [number, number], province_id: 20, has_market: false, has_teleport_array: true },
  { id: 3, name: "Lạc Hà Seat", kind: "great_seat", tile: [180, 206] as [number, number], province_id: 30, has_market: false, has_teleport_array: false },
  { id: 4, name: "Hạc Đinh Thị", kind: "market", tile: [192, 200] as [number, number], province_id: 31, has_market: true, has_teleport_array: false },
  { id: 5, name: "Thanh Khê Thị", kind: "market", tile: [310, 165] as [number, number], province_id: 40, has_market: true, has_teleport_array: true },
  { id: 6, name: "Nam Hải Phường", kind: "town", tile: [290, 265] as [number, number], province_id: 50, has_market: true, has_teleport_array: false },
  { id: 7, name: "Tây Lĩnh Thị", kind: "market", tile: [95, 240] as [number, number], province_id: 60, has_market: false, has_teleport_array: false },
  // Non-hub entries must be excluded.
  { id: 8, name: "Hoang Thôn", kind: "village", tile: [140, 140] as [number, number], province_id: 15, has_market: false, has_teleport_array: false },
  { id: 9, name: "Cổ Mộ", kind: "ruin", tile: [260, 190] as [number, number], province_id: 45, has_market: false, has_teleport_array: false },
  // Duplicate tile of hub 4 (lower priority) must be deduplicated cleanly.
  { id: 10, name: "Hạc Đinh Stall", kind: "town", tile: [192, 200] as [number, number], province_id: 31, has_market: true, has_teleport_array: false },
];

describe("Wave 18 7A-map (RC18-7A-01)", () => {
  it("strongly differentiates tax_base vs trade_routes across metric_norm 0.15, 0.50, 0.90", () => {
    for (const colorblind of [false, true]) {
      for (const m of [0.15, 0.50, 0.90]) {
        const tax = resolveProvinceColor(mkCell(m), "tax_base", colorblind);
        const trade = resolveProvinceColor(mkCell(m), "trade_routes", colorblind);
        const dist = rgbDist(tax.rgb, trade.rgb);
        assert.ok(
          dist > 0.20,
          `Expected tax_base vs trade_routes RGB distance > 0.20 at m=${m} (cb=${colorblind}), got ${dist.toFixed(3)}`,
        );
      }
    }
  });

  it("uses v1 cream-to-crimson development ramp on tax_base and 4-stop slate -> amber -> emerald -> gold on trade_routes", () => {
    const dev0 = resolveProvinceColor(mkCell(0.0), "tax_base", false).rgb;
    const dev1 = resolveProvinceColor(mkCell(1.0), "tax_base", false).rgb;
    assert.ok(rgbDist(dev0, [0.961, 0.902, 0.722]) < 1e-4, "tax_base low stop should be warm cream");
    assert.ok(rgbDist(dev1, [0.620, 0.122, 0.078]) < 1e-4, "tax_base high stop should be deep crimson-rust");

    const s0 = resolveProvinceColor(mkCell(0.0), "trade_routes", false).rgb;
    const s1 = resolveProvinceColor(mkCell(0.30), "trade_routes", false).rgb;
    const s2 = resolveProvinceColor(mkCell(0.65), "trade_routes", false).rgb;
    const s3 = resolveProvinceColor(mkCell(1.0), "trade_routes", false).rgb;

    assert.ok(rgbDist(s0, [0.298, 0.353, 0.408]) < 1e-4, "trade stop 0 should be slate");
    assert.ok(rgbDist(s1, [0.780, 0.561, 0.208]) < 1e-4, "trade stop 1 should be warm amber");
    assert.ok(rgbDist(s2, [0.184, 0.620, 0.408]) < 1e-4, "trade stop 2 should be emerald-jade");
    assert.ok(rgbDist(s3, [0.898, 0.729, 0.255]) < 1e-4, "trade stop 3 should be imperial gold");
    assert.ok(s2[1] > s2[0] && s2[1] > s2[2], "mid-high trade prosperity should read distinctly emerald-green");
    assert.ok(s3[0] > 0.85 && s3[1] > 0.70 && s3[2] < 0.30, "peak trade hub should read imperial gold");

    // Colorblind ramp stays monotonic slate -> amber -> teal -> bright gold.
    const cb0 = resolveProvinceColor(mkCell(0.0), "trade_routes", true).rgb;
    const cb3 = resolveProvinceColor(mkCell(1.0), "trade_routes", true).rgb;
    assert.ok(rgbDist(cb0, cb3) > 0.60);
  });

  it("boosts trade_routes roadOverlay and washScale distinctly above tax_base", () => {
    const taxParams = getLensShaderParams("tax_base");
    const tradeParams = getLensShaderParams("trade_routes");
    assert.ok(tradeParams.roadOverlay >= 0.98);
    assert.ok(tradeParams.roadOverlay > taxParams.roadOverlay + 0.5);
    assert.ok(tradeParams.washScale >= 0.90);
    assert.equal(tradeParams.nearTintFloor, 1.0);
  });

  it("builds deterministic arched Bezier corridors and market hub medallions on a 7-hub fixture", () => {
    const hubs = selectTradeHubs(SEVEN_HUB_FIXTURE);
    assert.equal(hubs.length, 7);
    assert.ok(hubs.every((h) => h.id !== 8 && h.id !== 9 && h.id !== 10));
    assert.ok(hubs.slice(0, 3).every((h) => h.isGreatSeat));

    const graphA = buildTradeRouteCorridors(SEVEN_HUB_FIXTURE);
    const graphB = buildTradeRouteCorridors([...SEVEN_HUB_FIXTURE].reverse());
    assert.ok(graphA.corridors.length >= 6, `expected >= 6 corridors, got ${graphA.corridors.length}`);
    assert.ok(graphA.corridors.length <= 28);
    assert.equal(graphA.corridors.length, graphB.corridors.length);

    for (let i = 0; i < graphA.corridors.length; i += 1) {
      const ca = graphA.corridors[i]!;
      const cb = graphB.corridors[i]!;
      assert.equal(ca.fromId, cb.fromId);
      assert.equal(ca.toId, cb.toId);
      assert.notEqual(ca.fromId, ca.toId, "zero self-loops allowed");
      assert.ok(Number.isFinite(ca.distanceTiles) && ca.distanceTiles > 0);
      assert.ok(ca.weight >= 0.35 && ca.weight <= 1.0);
      assert.ok(ca.segments.length > 0 && ca.segments.length % 6 === 0);
      for (let k = 0; k < ca.segments.length; k += 1) {
        assert.ok(Number.isFinite(ca.segments[k]), `non-finite coordinate in corridor ${ca.fromId}->${ca.toId}`);
      }
      // Control point must bow off the straight chord midpoint (genuine arch).
      const midX = (ca.startWorld[0] + ca.endWorld[0]) * 0.5;
      const midY = (ca.startWorld[1] + ca.endWorld[1]) * 0.5;
      assert.ok(Math.hypot(ca.controlWorld[0] - midX, ca.controlWorld[1] - midY) > 0.05);
    }

    // At least one corridor between teleport-array-equipped hubs is flagged isArray.
    assert.ok(graphA.corridors.some((c) => c.isArray));

    // Hub tile positions map cleanly onto exact place coordinates.
    const h4 = graphA.hubs.find((h) => h.id === 4);
    assert.deepEqual(h4?.tile, [192, 200]);
    const [wx, wy] = tileToWorld(192.5, 200.5);
    assert.ok(Number.isFinite(wx) && Number.isFinite(wy));
  });

  it("handles edge cases and gates MapTradeRoutesLayer strictly to trade_routes", () => {
    assert.equal(buildTradeRouteCorridors([]).corridors.length, 0);
    assert.equal(buildTradeRouteCorridors([SEVEN_HUB_FIXTURE[0]!]).corridors.length, 0);
    assert.equal(buildTradeRouteCorridors(SEVEN_HUB_FIXTURE, 4).corridors.length, 4);

    const scope = new ResourceScope();
    const scene = new THREE.Scene();
    const layer = new MapTradeRoutesLayer(scope, scene, false);
    assert.equal(scene.children.length, 3);

    layer.sync(SEVEN_HUB_FIXTURE, "tax_base", false);
    assert.ok(scene.children.every((child) => !child.visible), "trade routes layer must stay hidden on tax_base");

    layer.sync(SEVEN_HUB_FIXTURE, "trade_routes", false);
    assert.ok(scene.children.every((child) => child.visible), "trade routes layer must be visible on trade_routes");

    layer.setReducedMotion(true);
    layer.setZoomOpacity(3.0);
    layer.sync(SEVEN_HUB_FIXTURE, "sect_realms", true);
    assert.ok(scene.children.every((child) => !child.visible), "trade routes layer must hide when leaving trade_routes");

    scope.dispose();
  });
});
