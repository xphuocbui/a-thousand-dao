/**
 * Wave 13 Stage S2 Sub-Lane 7A regression tests for map input right-drag suppression,
 * modal blocker, and `MapContextMenu` repick / subject integrity / observer gating / actions
 * (`RC607-P1-04`, `RC607-P1-05`, `RC607-P1-06`, `HO601-12`, `RC607-P1-07`, `RC607-P2-01`,
 * `RC607-P2-04`, `RC607-P2-07`, `RC607-P2-08`, `RC607-P3-08`).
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
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) {
        return nextResolve(pathToFileURL(tsCandidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const { ResourceScope } = await import("../src/render/resource_scope.js");
const { MapCameraController } = await import("../src/render/map/map_camera.js");
const {
  MODAL_BLOCKER_SELECTOR,
  bindMapCanvasEvents,
} = await import("../src/render/map/map_input.js");
const { isClientPointOnCanvas } = await import("../src/render/map/map_scene_interact.js");
const {
  buildUpdatedOutlinerPins,
  computeMapContextActions,
  computeMapContextPosition,
  inferOutlinerPinKind,
  shouldAllowOutsideRepick,
} = await import("../src/ui/overlays/map_context_actions.js");

type Listener = (ev: unknown) => void;

function makeMockEventTarget() {
  const listeners = new Map<string, Set<Listener>>();
  return {
    addEventListener(type: string, fn: Listener) {
      let set = listeners.get(type);
      if (set === undefined) { set = new Set(); listeners.set(type, set); }
      set.add(fn);
    },
    removeEventListener(type: string, fn: Listener) {
      listeners.get(type)?.delete(fn);
    },
    emit(type: string, ev: Record<string, unknown>) {
      for (const fn of listeners.get(type) ?? []) fn(ev);
    },
  };
}

function makeMockCanvas(target = makeMockEventTarget()): HTMLCanvasElement {
  const mockObj = {
    tagName: "CANVAS",
    addEventListener: target.addEventListener,
    removeEventListener: target.removeEventListener,
    getBoundingClientRect: () => ({ left: 0, top: 0, right: 1280, bottom: 720, width: 1280, height: 720 }),
  };
  return Object.create(mockObj) as HTMLCanvasElement;
}

function makeMockElement(tagName: string): Element {
  return Object.create({ tagName }) as Element;
}

describe("Wave 13 7A map input & MapContextMenu invariants", () => {
  it("RC607-P1-04: suppresses Windows/Linux contextmenu after pointerup(button=2) right-drag, allows 3px right-click", () => {
    const winMock = makeMockEventTarget();
    const origWindow = globalThis.window;
    Object.defineProperty(globalThis, "window", { value: winMock, configurable: true, writable: true });

    try {
      const canvasTarget = makeMockEventTarget();
      const canvas = makeMockCanvas(canvasTarget);

      const scope = new ResourceScope();
      const cam = new MapCameraController();
      const pressedKeys = new Set<string>();
      const contextPicks: Array<readonly [number, number]> = [];

      bindMapCanvasEvents(canvas, scope, {
        cameraCtrl: cam,
        pressedKeys,
        onUserMove: () => {},
        onSyncCamera: () => {},
        onHoverAt: () => {},
        onClickAt: () => {},
        onContextMenu: (sx, sy) => contextPicks.push([sx, sy]),
        onLeave: () => {},
        onResetView: () => {},
        onZoomStep: () => {},
      });

      // 1. Windows/Linux right-drag order: pointerdown -> pointermove(40px) -> pointerup -> contextmenu.
      canvasTarget.emit("pointerdown", { button: 2, clientX: 100, clientY: 100, pointerId: 1 });
      canvasTarget.emit("pointermove", { button: 2, clientX: 140, clientY: 100, pointerId: 1 });
      canvasTarget.emit("pointerup", { button: 2, clientX: 140, clientY: 100, pointerId: 1 });
      let dragPrevented = false;
      canvasTarget.emit("contextmenu", {
        clientX: 140,
        clientY: 100,
        preventDefault: () => { dragPrevented = true; },
      });
      assert.equal(dragPrevented, true, "contextmenu.preventDefault() must still run on right-drag");
      assert.equal(contextPicks.length, 0, "40px right-drag must NOT open context menu");

      // 2. Short 3px right-click: pointerdown -> pointermove(3px) -> pointerup -> contextmenu.
      canvasTarget.emit("pointerdown", { button: 2, clientX: 100, clientY: 100, pointerId: 2 });
      canvasTarget.emit("pointermove", { button: 2, clientX: 103, clientY: 102, pointerId: 2 });
      canvasTarget.emit("pointerup", { button: 2, clientX: 103, clientY: 102, pointerId: 2 });
      let clickPrevented = false;
      canvasTarget.emit("contextmenu", {
        clientX: 103,
        clientY: 102,
        preventDefault: () => { clickPrevented = true; },
      });
      assert.equal(clickPrevented, true);
      assert.equal(contextPicks.length, 1, "short 3px right-click must invoke onContextMenu once");

      scope.dispose();
    } finally {
      Object.defineProperty(globalThis, "window", { value: origWindow, configurable: true, writable: true });
    }
  });

  it("RC607-P1-05: outside RMB repick blocks HUD/drawer targets and >10px right-drags, allows short canvas RMB", () => {
    const mockCanvas = makeMockCanvas();
    const mockHud = makeMockElement("DIV");

    // 1. Right-click over HUD panel -> blocked.
    assert.equal(
      shouldAllowOutsideRepick({
        rightDragged: false,
        downPos: { x: 200, y: 30 },
        clientX: 201,
        clientY: 31,
        hitElement: mockHud,
      }),
      false,
    );

    // 2. 25px RMB drag on canvas -> blocked.
    assert.equal(
      shouldAllowOutsideRepick({
        rightDragged: false,
        downPos: { x: 200, y: 200 },
        clientX: 225,
        clientY: 200,
        hitElement: mockCanvas,
      }),
      false,
    );
    assert.equal(
      shouldAllowOutsideRepick({
        rightDragged: true,
        downPos: null,
        clientX: 225,
        clientY: 200,
        hitElement: mockCanvas,
      }),
      false,
    );

    // 3. Short <=10px RMB click directly on canvas -> allowed.
    assert.equal(
      shouldAllowOutsideRepick({
        rightDragged: false,
        downPos: { x: 200, y: 200 },
        clientX: 204,
        clientY: 203,
        hitElement: mockCanvas,
      }),
      true,
    );

    // 4. Scene-side elementFromPoint guard rejects obscured canvas coordinates.
    const origDoc = globalThis.document;
    try {
      Object.defineProperty(globalThis, "document", {
        value: { elementFromPoint: (x: number) => (x < 300 ? mockHud : mockCanvas) },
        configurable: true,
        writable: true,
      });
      assert.equal(isClientPointOnCanvas(mockCanvas, 120, 40), false);
      assert.equal(isClientPointOnCanvas(mockCanvas, 500, 300), true);
    } finally {
      Object.defineProperty(globalThis, "document", { value: origDoc, configurable: true, writable: true });
    }
  });

  it("RC607-P1-06 + HO601-12: async provinceSeatId never hijacks wilderness pinId/Travel/Blink; structured pin omits label and maps p* -> person", () => {
    const baseInput = {
      subject: "v42",
      ctx: { provinceId: "v42", tile: [120, 88] as const },
      observerModeActive: false,
      playerLocationId: "l10",
      playerAbodePlaceId: null,
      playerHasBlinkMark: true,
    };

    const beforeResolve = computeMapContextActions({ ...baseInput, provinceSeatId: "" });
    const afterResolve = computeMapContextActions({ ...baseInput, provinceSeatId: "l999" });

    assert.equal(beforeResolve.pinId, "v42");
    assert.equal(afterResolve.pinId, "v42", "resolvedSeatId must NEVER overwrite wilderness pinId");
    assert.equal(afterResolve.clickedPlaceId, "");
    assert.equal(afterResolve.canTravel, false, "wilderness click must not redirect Travel to resolvedSeatId");
    assert.equal(afterResolve.canBlink, false, "wilderness click must not redirect Blink to resolvedSeatId");
    assert.equal(afterResolve.abodeTileArg, "120,88", "wilderness abode remains anchored to clicked tile [120, 88]");
    assert.equal(afterResolve.showTileDetails, true);

    // HO601-12: structured pin omits undeclared `label` and maps `p*` -> `"person"`.
    assert.equal(inferOutlinerPinKind("p5267"), "person");
    assert.equal(inferOutlinerPinKind("l12"), "place");
    assert.equal(inferOutlinerPinKind("s3"), "sect");
    assert.equal(inferOutlinerPinKind("v42"), "province");

    const addProv = buildUpdatedOutlinerPins({ outliner_pins: [], outliner_pins_structured: [] }, "v42", 12);
    assert.deepEqual(addProv.nextPins, ["v42"]);
    assert.deepEqual(addProv.nextStructured, [{ id: "v42", kind: "province" }]);
    assert.equal("label" in (addProv.nextStructured[0] as Record<string, unknown>), false);

    const addPerson = buildUpdatedOutlinerPins(
      { outliner_pins: [...addProv.nextPins], outliner_pins_structured: [...addProv.nextStructured] },
      "p5267",
      12,
    );
    assert.deepEqual(addPerson.nextStructured[1], { id: "p5267", kind: "person" });

    // Unpinning `"v42"` matches cleanly even after provinceSeatId resolved.
    const removed = buildUpdatedOutlinerPins(
      { outliner_pins: [...addPerson.nextPins], outliner_pins_structured: [...addPerson.nextStructured] },
      afterResolve.pinId,
      12,
    );
    assert.equal(removed.removing, true);
    assert.deepEqual(removed.nextPins, ["p5267"]);
  });

  it("RC607-P1-07: Observer Mode disables mortal actions while retaining read-only Inspect/Pin/Watch", () => {
    const settlementCtx = {
      subject: "l35",
      ctx: {
        provinceId: "v5",
        placeId: "l35",
        placeKind: "city",
        sectId: "s1",
        tile: [80, 90] as const,
        travelerId: "p100",
        travelerName: "Li Bai",
      },
      provinceSeatId: "l35",
      playerLocationId: "l30",
      playerAbodePlaceId: "l35",
      playerHasBlinkMark: true,
    };

    const obs = computeMapContextActions({ ...settlementCtx, observerModeActive: true });
    assert.equal(obs.canTravel, false);
    assert.equal(obs.canBlink, false);
    assert.equal(obs.canTeleport, false);
    assert.equal(obs.canActAbode, false);
    assert.equal(obs.pinId, "l35");
    assert.equal(obs.canWatchTarget, true);
    assert.equal(obs.travelerId, "p100");

    const mortal = computeMapContextActions({ ...settlementCtx, observerModeActive: false });
    assert.equal(mortal.canTravel, true);
    assert.equal(mortal.canBlink, true);
    assert.equal(mortal.canTeleport, true);
    assert.equal(mortal.canOpenAbode, true);
    assert.equal(mortal.canActAbode, true);
  });

  it("RC607-P2-01, RC607-P2-04, RC607-P2-07, RC607-P2-08 & RC607-P3-08: modal blocker, Teleport/self-tile/abode rules, cursor offset & .po wiring", () => {
    assert.ok(MODAL_BLOCKER_SELECTOR.includes('[data-testid="full-screen-host"]'));

    // Self-tile disables Travel, Blink, Teleport.
    const selfAct = computeMapContextActions({
      subject: "l30",
      ctx: { provinceId: "v1", placeId: "l30", placeKind: "great_seat", tile: [50, 50] as const, playerTile: [50, 50] as const },
      provinceSeatId: "l30",
      observerModeActive: false,
      playerLocationId: "l30",
      playerAbodePlaceId: null,
      playerHasBlinkMark: true,
    });
    assert.equal(selfAct.isSelfTile, true);
    assert.equal(selfAct.canTravel, false);
    assert.equal(selfAct.canBlink, false);
    assert.equal(selfAct.canTeleport, false);
    // Occupied non-player settlement disables Claim/Open Abode.
    assert.equal(selfAct.canActAbode, false);

    // Without Blink Mark, Blink stays disabled even on a distant place.
    const noBlink = computeMapContextActions({
      subject: "l35",
      ctx: { provinceId: "v5", placeId: "l35", placeKind: "city", tile: [80, 90] as const },
      provinceSeatId: "l35",
      observerModeActive: false,
      playerLocationId: "l10",
      playerAbodePlaceId: null,
      playerHasBlinkMark: false,
    });
    assert.equal(noBlink.canTravel, true);
    assert.equal(noBlink.canBlink, false);
    assert.equal(noBlink.canTeleport, false); // l10 has no teleport array

    // Oracle (12, 8) cursor offset before viewport clamp (`RC607-P3-08`).
    const pos = computeMapContextPosition(200, 150, 256, 300, 1280, 720);
    assert.deepEqual(pos, { left: 212, top: 158 });

    // Source checks for RC607-P2-07 state reset, RC607-P2-08 setStatus(null) + ctxText, and IC-M4-03 z-var.
    const menuSrc = fs.readFileSync(path.resolve(HERE, "../src/ui/overlays/MapContextMenu.tsx"), "utf8");
    assert.ok(menuSrc.includes("var(--ttd-z-map-context"), "MapContextMenu must use --ttd-z-map-context");
    assert.ok(menuSrc.includes("setStatus(null)"), "MapContextMenu must clear status on ctx change & traveler watch");
    assert.equal(menuSrc.includes("uiText("), false, "MapContextMenu must route strings via .po ctxText/tLabel");
  });
});
