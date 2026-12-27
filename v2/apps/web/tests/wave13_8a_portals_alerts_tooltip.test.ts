/**
 * Wave 13 Sub-Lane `8A` P0 + P1 regression tests:
 * - `RC608-P0-01`: `SettingsModal`, `TooltipLayer`, `ToastStack` portal outside `bgContentRef.inert`;
 *   `ToastStack` z-index (`--ttd-z-toast: 62 > 45`) & grouped dismiss; monotonic `rosewood.css` z-index ladder
 * - `RC608-P0-03`: `buildHudAlerts` & `computePendingSig` cover `way_glimpse` (`dao_do` / `the_way`) &
 *   `tribulation_reward` (`tribulation`) as blocking alerts + fallback error alerts (`glimpse_waiting`/`tribulation_reward_waiting`)
 * - `RC608-P1-11`: `TooltipChain` outside-click consume & `progressVersion` decoupling, `computeCardPosition`
 *   avoidRects, required `onCloseAll` & pending `"Details unavailable"` retention without reopen flicker loop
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
const SRC = path.resolve(HERE, "../src");

const { buildHudAlerts, computePendingSig } = await import("../src/ui/overlays/hud_overlays_helpers.js");
const { MOUSE_BUTTON_LEFT, TooltipChain } = await import("../src/ui/tooltip/tooltip_chain.js");
const { computeCardPosition, isPendingLoadingView } = await import("../src/ui/tooltip/tooltip_layout.js");

describe("Wave 13 8A RC608-P0-01: portals outside inert & monotonic z-index ladder", () => {
  it("portals SettingsModal, TooltipLayer, and ToastStack to document.body outside bgContentRef.inert", () => {
    const settingsSrc = fs.readFileSync(path.join(SRC, "ui/settings/SettingsModal.tsx"), "utf8");
    const tooltipSrc = fs.readFileSync(path.join(SRC, "ui/tooltip/TooltipLayer.tsx"), "utf8");
    const toastSrc = fs.readFileSync(path.join(SRC, "ui/hud/ToastStack.tsx"), "utf8");

    assert.ok(settingsSrc.includes("createPortal(") && settingsSrc.includes("document.body"));
    assert.ok(tooltipSrc.includes("createPortal(") && tooltipSrc.includes("document.body"));
    assert.ok(toastSrc.includes("createPortal(") && toastSrc.includes("document.body"));
    assert.ok(toastSrc.includes("--ttd-z-toast"));
    assert.ok(settingsSrc.includes("--ttd-z-settings-modal"));
    assert.ok(tooltipSrc.includes("--ttd-z-tooltip-base"));
  });

  it("defines the complete monotonic CSS z-index ladder in rosewood.css", () => {
    const css = fs.readFileSync(path.join(SRC, "theme/rosewood.css"), "utf8");
    const expectedVars = [
      // HUD stack sits below the window drawer and map lens popover (`IC-W15-M4-INT-02`, `IC-W16-M4-INT-03`).
      ["--ttd-z-hud-stack", 34],
      ["--ttd-z-drawer", 40],
      ["--ttd-z-music-popover", 43],
      ["--ttd-z-map-lens", 44],
      ["--ttd-z-fullscreen", 45],
      ["--ttd-z-toast", 62],
      ["--ttd-z-places", 66],
      ["--ttd-z-observer-journal", 68],
      ["--ttd-z-god-mode", 70],
      ["--ttd-z-map-context", 71],
      ["--ttd-z-perk-picker", 75],
      ["--ttd-z-event-modal", 78],
      ["--ttd-z-picker", 82],
      ["--ttd-z-title-new-game", 84],
      ["--ttd-z-game-menu", 86],
      ["--ttd-z-settings-modal", 88],
      ["--ttd-z-tooltip-base", 90],
    ] as const;

    let prev = 0;
    for (const [name, expected] of expectedVars) {
      const m = new RegExp(`${name}:\\s*(\\d+)`).exec(css);
      assert.ok(m !== null, `missing ${name} in rosewood.css`);
      const val = Number.parseInt(m[1] ?? "0", 10);
      assert.equal(val, expected, `${name} mismatch`);
      assert.ok(val > prev, `${name}=${val} must be strictly greater than previous ${prev}`);
      prev = val;
    }
    assert.ok(css.includes("--ttd-z-companion-picker: var(--ttd-z-picker)"));
  });
});

describe("Wave 13 8A RC608-P0-03: blocking HUD alerts for WayGlimpse & TribulationReward", () => {
  it("emits non-snoozable blocking alerts and unique signatures for way_glimpse and tribulation_reward", () => {
    const glimpseModal = {
      kind: "pending_modal",
      payload: {
        kind: "way_glimpse",
        way_id: "sword_way",
        offers: [{ slot_index: 0, way_id: "sword_way", name: "Sword Dao", category: "martial", summary: "...", source: "pinned" }],
      },
    } as never;
    const glimpseSig = computePendingSig(glimpseModal);
    assert.ok(glimpseSig.startsWith("way_glimpse:sword_way"));

    const glimpseAlerts = buildHudAlerts("en", glimpseModal, null, null, new Set());
    const ga = glimpseAlerts.find((a) => a.id === "pending-way-glimpse");
    assert.ok(ga !== undefined);
    assert.equal(ga.severity, "blocking");
    assert.equal(ga.snoozable, false);
    assert.equal(ga.targetWindow, "dao_do");
    assert.equal(ga.targetSection, "the_way");

    const tribModal = {
      kind: "pending_modal",
      payload: {
        kind: "tribulation_reward",
        target_realm_index: 2,
        rewards: [{ reward_id: "rew_1", title: "Thunder Essence", summary: "+15% Qi" }],
      },
    } as never;
    const tribSig = computePendingSig(tribModal);
    assert.ok(tribSig.startsWith("tribulation_reward:2:"));

    const tribAlerts = buildHudAlerts("en", tribModal, null, null, new Set());
    const ta = tribAlerts.find((a) => a.id === "pending-tribulation-reward");
    assert.ok(ta !== undefined);
    assert.equal(ta.severity, "blocking");
    assert.equal(ta.snoozable, false);
    assert.equal(ta.targetWindow, "tribulation");
  });

  it("emits blocking recovery alerts on glimpse_waiting and tribulation_reward_waiting error strings", () => {
    const a1 = buildHudAlerts("en", null, null, "glimpse_waiting: pick a Dao Way", new Set());
    assert.equal(a1[0]?.severity, "blocking");
    assert.equal(a1[0]?.targetWindow, "dao_do");
    assert.equal(a1[0]?.targetSection, "the_way");

    const a2 = buildHudAlerts("en", null, null, "tribulation_reward_waiting: claim reward", new Set());
    assert.equal(a2[0]?.severity, "blocking");
    assert.equal(a2[0]?.targetWindow, "tribulation");
  });
});

describe("Wave 13 8A RC608-P1-11: tooltip outside-click swallow, progressVersion, & no-flicker fallback", () => {
  it("consumes outside click on locked chain and keeps chain.version stable across hover-rest progress ticks", () => {
    const chain = new TooltipChain<{ readonly key: string; readonly title: string; readonly body_markup: string }>();
    chain.advance(0.3, {
      level: -1,
      source: "v1",
      content: { key: "v1", title: "Province 1", body_markup: "Body" },
    });
    assert.equal(chain.isOpen(), true);
    const verBeforeRest = chain.version;
    const progBeforeRest = chain.progressVersion;

    // Hovering inside unlocked level 0 advances progressVersion without bumping chain.version until lock fires.
    chain.advance(0.25, { level: 0 });
    assert.equal(chain.version, verBeforeRest, "hover-rest tick must NOT churn chain.version");
    assert.ok(chain.progressVersion > progBeforeRest, "progressVersion must advance for TooltipLockRing");

    // Complete lock timer -> now locked.
    chain.advance(0.8, { level: 0 });
    assert.equal(chain.isLocked(), true);

    // Outside left-click closes locked tooltip AND returns true (consumed).
    const consumed = chain.click(MOUSE_BUTTON_LEFT, { level: -1, source: "" }, false);
    assert.equal(consumed, true);
    assert.equal(chain.isOpen(), false);
  });

  it("positions nested tooltip cards without overlapping avoidRects and detects pending loading placeholders", () => {
    assert.equal(
      isPendingLoadingView({
        key: "v1",
        title: "v1",
        subtitle: "Loading...",
        body_markup: "",
        breakdown: null,
        wiki_slug: null,
        loading: true,
      } as never),
      true,
    );
    const avoid = [{ left: 300, top: 100, right: 620, bottom: 260 }];
    const pos = computeCardPosition({ x: 320, y: 120 }, 0, 180, null, avoid);
    assert.ok(pos.left >= 12 && pos.top >= 12);
    assert.ok(pos.top >= 260 || pos.top + 180 <= 100 || pos.left >= 620 || pos.left + 312 <= 300, "card must avoid avoidRect");

    const layerSrc = fs.readFileSync(path.join(SRC, "ui/tooltip/TooltipLayer.tsx"), "utf8");
    assert.ok(layerSrc.includes("readonly onCloseAll: () => void;"), "onCloseAll must be required on TooltipLayerProps");
    assert.equal(
      layerSrc.includes("setTimeout(() => onCloseTop()"),
      false,
      "TooltipLayer must NOT run 2200ms auto-dismiss flicker loop",
    );

    const portalSrc = fs.readFileSync(path.join(SRC, "ui/components/WindowTooltipPortal.tsx"), "utf8");
    assert.ok(portalSrc.includes("swallowClick") || portalSrc.includes("capture: true"));
  });
});
