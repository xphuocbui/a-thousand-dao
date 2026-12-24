/**
 * Instanced marker layer group for the 705-province map:
 * 705 province medallions, place pins, living traveler clusters, and player/abode beacons.
 *
 * Every GPU buffer/material/mesh is strictly registered on `ResourceScope`.
 */

import * as THREE from "three";
import type {
  MapPlacePin,
  MapProvinceCell,
  MapTravelerCluster,
} from "@ttd/bridge-types";
import type { ResourceScope } from "../resource_scope.js";
import type { MapStaticData } from "./map_assets.js";
import { tileToWorld } from "./map_camera.js";
import { createMarkerQuadGeometry } from "./map_geometry.js";
import {
  MAX_PROVINCE_ID,
  regionFallbackColor,
  resolveProvinceColor,
  type MapLensId,
} from "./map_palettes.js";
import { MARKER_FRAG, MARKER_VERT } from "./map_shaders.js";

const MAX_PLACE_INSTANCES = 1600;
const MAX_TRAVELER_INSTANCES = 512;

interface MarkerLayer {
  readonly mesh: THREE.InstancedMesh;
  readonly material: THREE.ShaderMaterial;
  readonly colors: Float32Array;
  readonly scales: Float32Array;
}

function buildMarkerLayer(
  scope: ResourceScope,
  scene: THREE.Scene,
  halfSize: number,
  maxInstances: number,
  z: number,
  pulseAmp: number,
  opacity: number,
  ringOnly: boolean,
  reducedMotion: boolean,
): MarkerLayer {
  const built = createMarkerQuadGeometry(scope, halfSize, maxInstances);
  const material = scope.createShaderMaterial({
    vertexShader: MARKER_VERT,
    fragmentShader: MARKER_FRAG,
    transparent: true,
    depthWrite: false,
    uniforms: {
      uTime: { value: 0 },
      uReducedMotion: { value: reducedMotion ? 1 : 0 },
      uPulseAmp: { value: pulseAmp },
      uOpacity: { value: opacity },
      uRingOnly: { value: ringOnly ? 1 : 0 },
    },
  });
  const mesh = scope.own(new THREE.InstancedMesh(built.geometry, material, maxInstances));
  mesh.count = 0;
  mesh.position.z = z;
  scene.add(mesh);
  return { mesh, material, colors: built.colors, scales: built.scales };
}

function markLayerDirty(layer: MarkerLayer, count: number): void {
  layer.mesh.count = count;
  layer.mesh.instanceMatrix.needsUpdate = true;
  const cAttr = layer.mesh.geometry.getAttribute("aColor");
  const sAttr = layer.mesh.geometry.getAttribute("aScale");
  if (cAttr instanceof THREE.BufferAttribute) cAttr.needsUpdate = true;
  if (sAttr instanceof THREE.BufferAttribute) sAttr.needsUpdate = true;
}

/** Owns the 4 instanced marker layers inside a single `MapScene` mount. */
export class MapMarkerLayers {
  private readonly dummy = new THREE.Object3D();
  private readonly prov: MarkerLayer;
  private readonly place: MarkerLayer;
  private readonly traveler: MarkerLayer;
  private readonly beacon: MarkerLayer;

  constructor(scope: ResourceScope, scene: THREE.Scene, reducedMotion: boolean) {
    this.prov = buildMarkerLayer(scope, scene, 0.06, MAX_PROVINCE_ID, 0.04, 0.02, 0.14, false, reducedMotion);
    this.place = buildMarkerLayer(scope, scene, 0.05, MAX_PLACE_INSTANCES, 0.045, 0.0, 0.24, false, reducedMotion);
    this.traveler = buildMarkerLayer(scope, scene, 0.15, MAX_TRAVELER_INSTANCES, 0.08, 0.10, 0.90, true, reducedMotion);
    this.beacon = buildMarkerLayer(scope, scene, 0.30, 2, 0.10, 0.12, 0.92, false, reducedMotion);
  }

  /** Toggles traveler cluster ring visibility directly. */
  setTravelersVisible(visible: boolean): void {
    this.traveler.mesh.visible = visible;
  }

  /** Scales marker legibility by zoom so painted citadels & parchment breathe cleanly at continent zoom. */
  setZoomOpacity(pxPerTile: number): void {
    const provOpacity = Math.min(0.42, Math.max(0.06, (pxPerTile - 2.6) * 0.10 + 0.06));
    const placeOpacity = Math.min(0.58, Math.max(0.08, (pxPerTile - 3.2) * 0.14 + 0.08));
    const pOp = this.prov.material.uniforms["uOpacity"];
    const plOp = this.place.material.uniforms["uOpacity"];
    if (pOp !== undefined) pOp.value = provOpacity;
    if (plOp !== undefined) plOp.value = placeOpacity;
  }

  setTime(animTime: number): void {
    for (const layer of [this.prov, this.place, this.traveler, this.beacon]) {
      const ut = layer.material.uniforms["uTime"];
      if (ut !== undefined) {
        ut.value = animTime;
      }
    }
  }

  setReducedMotion(flag: boolean): void {
    const val = flag ? 1 : 0;
    for (const layer of [this.prov, this.place, this.traveler, this.beacon]) {
      const rm = layer.material.uniforms["uReducedMotion"];
      if (rm !== undefined) {
        rm.value = val;
      }
      if (flag) {
        const ut = layer.material.uniforms["uTime"];
        if (ut !== undefined) ut.value = 0;
      }
    }
  }

  updateProvinces(
    data: MapStaticData,
    liveProvs: readonly MapProvinceCell[],
    lens: MapLensId,
    colorblind: boolean,
  ): void {
    const byId = new Map<number, MapProvinceCell>();
    for (const c of liveProvs) {
      byId.set(c.id, c);
    }
    const count = Math.min(data.provinces.length, MAX_PROVINCE_ID);
    for (let i = 0; i < count; i += 1) {
      const meta = data.provinces[i];
      if (meta === undefined) {
        continue;
      }
      this.placeInstance(this.prov, i, meta.centre[0], meta.centre[1]);
      const cell = byId.get(meta.id);
      const col = cell !== undefined
        ? resolveProvinceColor(cell, lens, colorblind).rgb
        : regionFallbackColor(meta.region, colorblind);
      this.prov.colors[i * 3] = col[0];
      this.prov.colors[i * 3 + 1] = col[1];
      this.prov.colors[i * 3 + 2] = col[2];
      this.prov.scales[i] = meta.kind === "great_seat" ? 1.15 : 0.72 + (cell?.metric_norm ?? 0.3) * 0.45;
    }
    markLayerDirty(this.prov, count);
  }

  updatePlaces(places: readonly MapPlacePin[]): void {
    const count = Math.min(places.length, MAX_PLACE_INSTANCES);
    for (let i = 0; i < count; i += 1) {
      const p = places[i];
      if (p === undefined) {
        continue;
      }
      this.placeInstance(this.place, i, p.tile[0], p.tile[1]);
      if (p.is_seat) {
        this.setColorScale(this.place, i, 0.91, 0.85, 0.71, 1.0);
      } else if (p.has_market || p.is_famous) {
        this.setColorScale(this.place, i, 0.88, 0.63, 0.25, 0.78);
      } else {
        this.setColorScale(this.place, i, 0.79, 0.64, 0.35, 0.56);
      }
    }
    markLayerDirty(this.place, count);
  }

  updateTravelers(travelers: readonly MapTravelerCluster[]): void {
    const count = Math.min(travelers.length, MAX_TRAVELER_INSTANCES);
    for (let i = 0; i < count; i += 1) {
      const tr = travelers[i];
      if (tr === undefined) {
        continue;
      }
      this.placeInstance(this.traveler, i, tr.tile[0], tr.tile[1]);
      if (tr.has_watched) {
        this.setColorScale(this.traveler, i, 0.91, 0.54, 0.47, 1.45);
      } else {
        this.setColorScale(
          this.traveler,
          i,
          0.66,
          0.82,
          1.0,
          0.9 + Math.min(0.6, Math.log2(tr.count + 1) * 0.2),
        );
      }
    }
    markLayerDirty(this.traveler, count);
  }

  updateBeacons(
    playerTile: readonly [number, number] | null,
    abodeTile: readonly [number, number] | null,
  ): void {
    let idx = 0;
    if (playerTile !== null) {
      this.placeInstance(this.beacon, idx, playerTile[0], playerTile[1]);
      this.setColorScale(this.beacon, idx, 0.13, 0.69, 0.48, 1.2);
      idx += 1;
    }
    if (abodeTile !== null) {
      this.placeInstance(this.beacon, idx, abodeTile[0], abodeTile[1]);
      this.setColorScale(this.beacon, idx, 0.88, 0.63, 0.25, 1.0);
      idx += 1;
    }
    markLayerDirty(this.beacon, idx);
  }

  private placeInstance(layer: MarkerLayer, i: number, tileX: number, tileY: number): void {
    const [wx, wy] = tileToWorld(tileX, tileY);
    this.dummy.position.set(wx, wy, 0);
    this.dummy.scale.setScalar(1);
    this.dummy.updateMatrix();
    layer.mesh.setMatrixAt(i, this.dummy.matrix);
  }

  private setColorScale(
    layer: MarkerLayer,
    i: number,
    r: number,
    g: number,
    b: number,
    scale: number,
  ): void {
    layer.colors[i * 3] = r;
    layer.colors[i * 3 + 1] = g;
    layer.colors[i * 3 + 2] = b;
    layer.scales[i] = scale;
  }
}
