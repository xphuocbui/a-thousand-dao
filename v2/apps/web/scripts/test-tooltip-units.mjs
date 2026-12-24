#!/usr/bin/env node
/* global process, console */
/**
 * Unit test suite for Lane 2E `TooltipChain` (`ADR-0005`) state machine parity
 * vs `src/ui/tooltip/tooltip_chain.gd`:
 * - hover `delay = 0.3`
 * - `warm_window = 0.5` skipping root delay after self-close
 * - explicit `closeAll()` resets warm window cold
 * - nested word tooltips ALWAYS keep `delay`
 * - `lock_delay = 1.0` timer locking `0..=i`
 * - middle-click & left-click locking + outside click consumption
 * - `depth_max = 5` returning `"wiki"`
 * - keyboard `openKeyboard()` locked + pointer-immune until `Esc` (`closeTop` / `closeAll`)
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { fileURLToPath } from "node:url";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const candidate = path.resolve(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(candidate)) {
        return nextResolve(specifier.slice(0, -3) + ".ts", context);
      }
    }
    return nextResolve(specifier, context);
  },
});

const {
  DEFAULT_TOOLTIP_CONFIG,
  MOUSE_BUTTON_LEFT,
  MOUSE_BUTTON_MIDDLE,
  TooltipChain,
} = await import("../src/ui/tooltip/tooltip_chain.ts");

function tip(key) {
  return { key, title: `Title ${key}`, body_markup: `Body [[child_${key}|Child]]` };
}

function testDefaultsAndHoverDelay() {
  const chain = new TooltipChain();
  assert.equal(chain.delay, DEFAULT_TOOLTIP_CONFIG.tooltip_delay);
  assert.equal(chain.delay, 0.3);
  assert.equal(chain.lockDelay, 1.0);
  assert.equal(chain.grace, 0.3);
  assert.equal(chain.warmWindow, 0.5);
  assert.equal(chain.depthMax, 5);
  assert.equal(chain.isOpen(), false);
  assert.equal(chain.isWarm(), false);

  chain.advance(0.2, { level: -1, source: "v1", content: tip("v1") });
  assert.equal(chain.isOpen(), false, "must wait for full 0.3s delay");
  chain.advance(0.1, { level: -1, source: "v1", content: tip("v1") });
  assert.equal(chain.isOpen(), true, "must open at exact 0.3s");
  assert.equal(chain.levels.length, 1);
  assert.equal(chain.levels[0].key, "v1");
  assert.equal(chain.isLocked(), false);
  assert.equal(chain.isWarm(), true);
  console.log("[PASS] TooltipChain defaults & root hover delay (0.3s)");
}

function testWarmWindowAndColdReset() {
  const chain = new TooltipChain();
  chain.resolve = (k) => tip(k);

  // Open root on v1.
  chain.advance(0.3, { level: -1, source: "v1", content: tip("v1") });
  assert.equal(chain.levels[0].key, "v1");

  // Move pointer off -> self-closes after grace (0.3s) and becomes warm.
  chain.advance(0.29, { level: -1, source: "" });
  assert.equal(chain.isOpen(), true);
  chain.advance(0.02, { level: -1, source: "" });
  assert.equal(chain.isOpen(), false);
  assert.equal(chain.isWarm(), true, "self-close enters 0.5s warm window");

  // Hover v2 within warm window -> opens immediately (0s delay).
  chain.advance(0.01, { level: -1, source: "v2", content: tip("v2") });
  assert.equal(chain.isOpen(), true);
  assert.equal(chain.levels[0].key, "v2");

  // Explicit closeAll() resets warm window cold!
  chain.closeAll();
  assert.equal(chain.isOpen(), false);
  assert.equal(chain.isWarm(), false, "closeAll() must reset warm window cold");
  chain.advance(0.1, { level: -1, source: "v3", content: tip("v3") });
  assert.equal(chain.isOpen(), false, "cold chain must enforce full 0.3s delay");
  chain.advance(0.2, { level: -1, source: "v3", content: tip("v3") });
  assert.equal(chain.isOpen(), true);

  // Self-close then exceed warm_window (0.5s) -> cold again.
  chain.advance(0.31, { level: -1, source: "" });
  assert.equal(chain.isOpen(), false);
  chain.advance(0.55, { level: -1, source: "" });
  assert.equal(chain.isWarm(), false);
  console.log("[PASS] TooltipChain warm window (0.5s) & explicit closeAll() cold reset");
}

function testNestedDelayAndCascadingLock() {
  const chain = new TooltipChain();
  chain.resolve = (k) => tip(k);

  chain.advance(0.3, { level: -1, source: "root", content: tip("root") });
  // Hover word inside level 0: even though chain is warm, nested words KEEP delay=0.3s!
  chain.advance(0.15, { level: 0, word: "r1" });
  assert.equal(chain.levels.length, 1, "nested word must not skip hover delay");
  chain.advance(0.15, { level: 0, word: "r1" });
  assert.equal(chain.levels.length, 2, "nested word opens after 0.3s");
  assert.equal(chain.levels[1].key, "r1");

  // Open level 2 via pressWord(false) -> click-locking locks 0..=1!
  assert.equal(chain.pressWord(1, "r2", false), "opened");
  assert.equal(chain.levels.length, 3);
  assert.equal(chain.levels[0].locked, true);
  assert.equal(chain.levels[1].locked, true);
  assert.equal(chain.levels[2].locked, false, "newly hovered child starts unlocked on click");

  // Resting inside unlocked level 2 for 1.0s locks level 2 too.
  chain.advance(0.95, { level: 2 });
  assert.equal(chain.levels[2].locked, false);
  chain.advance(0.05, { level: 2 });
  assert.equal(chain.levels[2].locked, true);

  // Locking level 2 via timer keeps all 3 pointer-immune.
  chain.advance(10.0, { level: -1, source: "" });
  assert.equal(chain.levels.length, 3);

  // Clicking outside a locked chain consumes the click (`return true`) and closes all!
  const consumed = chain.click(MOUSE_BUTTON_LEFT, { level: -1, source: "" }, false);
  assert.equal(consumed, true, "click outside locked chain must consume click");
  assert.equal(chain.isOpen(), false);
  console.log("[PASS] TooltipChain nested delay, cascading lock 0..=i, timer lock & outside click consume");
}

function testDepthMaxWikiAndMiddleClick() {
  const chain = new TooltipChain();
  chain.resolve = (k) => tip(k);

  chain.advance(0.3, { level: -1, source: "l0", content: tip("l0") });
  assert.equal(chain.pressWord(0, "l1", false), "opened");
  assert.equal(chain.pressWord(1, "l2", false), "opened");
  assert.equal(chain.pressWord(2, "l3", false), "opened");
  assert.equal(chain.pressWord(3, "l4", false), "opened");
  assert.equal(chain.levels.length, 5);
  assert.equal(chain.isWikiLevel(4), true);
  assert.equal(chain.pressWord(4, "l5", false), "wiki", "depth_max=5 must return 'wiki'");
  assert.equal(chain.levels.length, 5, "must not open level index 5");

  // Middle-click locks and consumes.
  const chain2 = new TooltipChain();
  chain2.advance(0.3, { level: -1, source: "m0", content: tip("m0") });
  assert.equal(chain2.click(MOUSE_BUTTON_MIDDLE, { level: 0 }, false), true);
  assert.equal(chain2.isLocked(), true);
  console.log("[PASS] TooltipChain depth_max=5 -> 'wiki' & middle-click lock");
}

function testKeyboardOpenAndEscUnwind() {
  const chain = new TooltipChain();
  chain.resolve = (k) => tip(k);

  chain.openKeyboard("v1", tip("v1"));
  assert.equal(chain.isOpen(), true);
  assert.equal(chain.isLocked(), true);
  assert.equal(chain.levels[0].keyboard, true);

  // Pointer rules never close keyboard-held chain.
  chain.advance(5.0, { level: -1, source: "" });
  assert.equal(chain.levels.length, 1);

  assert.equal(chain.pressWord(0, "r8", true), "opened");
  assert.equal(chain.levels.length, 2);
  assert.equal(chain.levels[1].keyboard, true);
  assert.equal(chain.levels[1].locked, true);

  // Esc closes top level one at a time.
  const closed1 = chain.closeTop();
  assert.equal(closed1?.key, "r8");
  assert.equal(chain.levels.length, 1);
  const closed0 = chain.closeTop();
  assert.equal(closed0?.key, "v1");
  assert.equal(chain.isOpen(), false);
  assert.equal(chain.closeTop(), null);
  console.log("[PASS] TooltipChain keyboard openKeyboard() locked & Esc unwind");
}

function testSourceGoneAndConfigure() {
  const chain = new TooltipChain();
  chain.configure({
    tooltip_delay: 0.1,
    tooltip_lock_delay: 2.0,
    tooltip_close_grace: 0.5,
    tooltip_warm_window: 0,
    tooltip_depth_max: 3,
    tooltip_lock: ["click"],
  });
  assert.equal(chain.lockTimer, false);
  assert.equal(chain.lockMiddle, false);
  assert.equal(chain.lockClick, true);
  assert.equal(chain.isWikiLevel(2), true);

  chain.advance(0.1, { level: -1, source: "p1", content: tip("p1") });
  assert.equal(chain.isOpen(), true);
  chain.sourceGone("other");
  assert.equal(chain.isOpen(), true);
  chain.sourceGone("p1");
  assert.equal(chain.isOpen(), false);
  console.log("[PASS] TooltipChain configure() & sourceGone()");
}

try {
  testDefaultsAndHoverDelay();
  testWarmWindowAndColdReset();
  testNestedDelayAndCascadingLock();
  testDepthMaxWikiAndMiddleClick();
  testKeyboardOpenAndEscUnwind();
  testSourceGoneAndConfigure();
  console.log("[PASS] All Lane 2E TooltipChain unit tests passed.");
} catch (err) {
  console.error("[FAIL]", err);
  process.exit(1);
}
