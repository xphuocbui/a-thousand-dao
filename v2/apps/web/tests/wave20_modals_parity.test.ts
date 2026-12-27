/**
 * Wave 20 Lane `vc-05-modals` Visual Clone & Hygiene Contract Tests (`V20` + `V01-03` + `V03-07`).
 * Pure Node test runner (`node --experimental-strip-types --test`), strict typing, strict LF.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath } from "node:url";

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");

const VC05_PROD_FILES = [
  "ui/overlays/GameMenuOverlay.tsx",
  "ui/overlays/GameMenuMainPage.tsx",
  "ui/overlays/GameMenuCreditsPage.tsx",
  "ui/overlays/GameMenuSaveList.tsx",
  "ui/settings/SettingsModal.tsx",
  "ui/settings/SettingsControls.tsx",
  "ui/settings/SettingsGameplaySection.tsx",
  "ui/settings/SettingsRetreatSection.tsx",
  "ui/overlays/TitleNewGameModal.tsx",
  "ui/overlays/TitleLandingPage.tsx",
  "ui/overlays/EventDialogueModal.tsx",
  "ui/overlays/EventModalSections.tsx",
  "ui/overlays/EventMercySection.tsx",
  "ui/overlays/PerkPickerOverlay.tsx",
  "ui/overlays/CompanionMaterialPicker.tsx",
  "ui/windows/dao_do/WayGlimpseModal.tsx",
  "ui/windows/dao_do/WayGlimpseCard.tsx",
] as const;

const RAW_HEX_RE = /#[0-9a-fA-F]{3,8}\b/;
const RAW_CHECKBOX_RE = /type\s*=\s*["']checkbox["']/;

function readSrc(relPath: string): string {
  return fs.readFileSync(path.join(SRC, relPath), "utf8");
}

describe("Wave 20 vc-05-modals: Global Guardrails (<=600 LOC, LF, zero #hex, zero checkbox, zero three/as any)", () => {
  it("enforces <= 600 LOC, 0 CR, 0 raw #hex, 0 raw checkboxes, 0 as any, and 0 three imports across all 17 modal files", () => {
    for (const rel of VC05_PROD_FILES) {
      const fullPath = path.join(SRC, rel);
      assert.ok(fs.existsSync(fullPath), `Missing expected file: ${rel}`);
      const bytes = fs.readFileSync(fullPath);
      assert.equal(bytes.includes(13), false, `${rel} must use strict LF (0 CR bytes)`);
      const src = bytes.toString("utf8");
      const lines = src.split("\n").length;
      assert.ok(lines <= 600, `${rel} exceeded 600 LOC cap: ${lines} lines`);
      assert.equal(src.includes("as any"), false, `${rel} must not use 'as any'`);
      assert.equal(/from\s+["']three["']/.test(src), false, `${rel} must not import three`);
      const codeOnly = src.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
      assert.equal(RAW_CHECKBOX_RE.test(codeOnly), false, `${rel} must not render raw <input type="checkbox"> (use <CapsuleSwitch>)`);
      const hexMatch = RAW_HEX_RE.exec(codeOnly);
      assert.equal(hexMatch, null, `${rel} contains raw hex literal ${hexMatch?.[0] ?? ""} — use CSS custom properties`);
    }
  });

  it("ensures helper files under ui/overlays/ have no default export or overlay metadata so overlay_registry skips them", () => {
    const helperFiles = [
      "ui/overlays/GameMenuMainPage.tsx",
      "ui/overlays/GameMenuCreditsPage.tsx",
      "ui/overlays/GameMenuSaveList.tsx",
      "ui/overlays/TitleLandingPage.tsx",
      "ui/overlays/EventModalSections.tsx",
      "ui/overlays/EventMercySection.tsx",
    ];
    for (const rel of helperFiles) {
      const src = readSrc(rel);
      assert.equal(src.includes("export default"), false, `${rel} must use named exports only`);
      assert.equal(src.includes("export const overlay"), false, `${rel} must not export overlay meta`);
    }
  });
});

describe("Wave 20 vc-05-modals: 1:1 v1 Visual Clone Contracts", () => {
  it("wraps all 7 modal roots in <RosewoodModalFrame> with exact v1 target widths", () => {
    const expectedFrames: ReadonlyArray<readonly [string, string]> = [
      ["ui/overlays/GameMenuOverlay.tsx", 'width={page === "credits" ? 656 : 544}'],
      ["ui/settings/SettingsModal.tsx", "width={938}"],
      ["ui/overlays/TitleNewGameModal.tsx", 'width={view === "title" ? 544 : 590}'],
      ["ui/overlays/EventDialogueModal.tsx", "width={720}"],
      ["ui/overlays/PerkPickerOverlay.tsx", "offers.length >= 4 ? 1180 : 1080"],
      ["ui/overlays/CompanionMaterialPicker.tsx", "width={620}"],
      ["ui/windows/dao_do/WayGlimpseModal.tsx", "width={1120}"],
    ];
    for (const [rel, widthSnippet] of expectedFrames) {
      const src = readSrc(rel);
      assert.ok(src.includes("<RosewoodModalFrame"), `${rel} must wrap root dialog in <RosewoodModalFrame>`);
      assert.ok(src.includes(widthSnippet), `${rel} missing expected width contract: ${widthSnippet}`);
    }
  });

  it("verifies GameMenuOverlay restores 150px 5.webp sceneSlot, vertical hotkeys, Copy Seed, Credits & Observer Peek parity", () => {
    const menuSrc = readSrc("ui/overlays/GameMenuOverlay.tsx");
    const mainSrc = readSrc("ui/overlays/GameMenuMainPage.tsx");
    assert.ok(menuSrc.includes("/assets/art/places/5.webp"), "GameMenuOverlay must render places/5.webp hero banner");
    assert.ok(menuSrc.includes("height: 150"), "GameMenuOverlay hero banner must be 150px tall");
    assert.ok(menuSrc.includes("sceneSlot !== undefined ? { sceneSlot }") || menuSrc.includes("sceneSlot={sceneSlot}"), "GameMenuOverlay must pass sceneSlot to RosewoodModalFrame");
    assert.ok(menuSrc.includes("btn-game-menu-detach-observer") && menuSrc.includes("detach: true"));
    assert.ok(menuSrc.includes("btn-game-menu-copy-seed") && menuSrc.includes("game-menu-tab-credits"));
    assert.ok(mainSrc.includes("Esc") && mainSrc.includes("Ctrl+S") && mainSrc.includes("Ctrl+L") && mainSrc.includes("F1"));
    assert.ok(mainSrc.includes("Observer: ON") && mainSrc.includes("Observer: OFF"));
  });

  it("verifies SettingsModal uses 2-column warm parchment layout, CapsuleSwitch, WoodSelect & V03-07 first_steps_done reset", () => {
    const settingsSrc = readSrc("ui/settings/SettingsModal.tsx");
    const controlsSrc = readSrc("ui/settings/SettingsControls.tsx");
    const gameplaySrc = readSrc("ui/settings/SettingsGameplaySection.tsx");
    assert.ok(settingsSrc.includes('variant="parchment"'), "SettingsModal must use warm parchment variant");
    assert.ok(settingsSrc.includes('gridTemplateColumns: "minmax(0, 1fr) 1px minmax(0, 1fr)"'), "SettingsModal must render 2-column grid with center rule");
    assert.ok(controlsSrc.includes("<CapsuleSwitch"), "SettingsControls must back switches with <CapsuleSwitch>");
    assert.ok(gameplaySrc.includes("first_steps_done: []"), "Reset Seen Hints must clear first_steps_done: [] (V03-07)");
    assert.ok(settingsSrc.includes("btn-locale-") && settingsSrc.includes("btn-settings-reset-defaults"));
  });

  it("verifies TitleNewGameModal uses single plaque controls, gates Roots/Storyteller, defaults to tong_mon & omits Mortal Sandbox", () => {
    const titleSrc = readSrc("ui/overlays/TitleNewGameModal.tsx");
    assert.ok(titleSrc.includes("titlePlaqueStyle("), "TitleNewGameModal must use carved plaque controls");
    assert.equal(titleSrc.includes("<CapsuleSwitch"), false, "W21-07 removed duplicate <CapsuleSwitch> controls from TitleNewGameModal");
    assert.ok(titleSrc.includes('o.origin_id === "tong_mon"'), "Default origin must prefer tong_mon (M-TG-05)");
    assert.equal(titleSrc.includes("title-mode-sandbox"), false, "Sandbox mode must not be exposed in Mortal Play");
    assert.ok(titleSrc.includes('birthMode === "custom" && data.roots.length > 0'), "Spiritual Root cards must be gated to Self-made birth mode");
    assert.ok(titleSrc.includes("{observerStart && ("), "Storyteller Preset 2x2 cards must be gated to Observer mode");
  });

  it("verifies EventDialogueModal unobstructed 120px sceneSlot, Mercy 1/2 hotkeys, PerkPicker & WayGlimpse single footer CTAs", () => {
    const evSrc = readSrc("ui/overlays/EventDialogueModal.tsx");
    const evSecSrc = readSrc("ui/overlays/EventModalSections.tsx");
    const mercySrc = readSrc("ui/overlays/EventMercySection.tsx");
    const perkSrc = readSrc("ui/overlays/PerkPickerOverlay.tsx");
    const waySrc = readSrc("ui/windows/dao_do/WayGlimpseModal.tsx");
    const wayCardSrc = readSrc("ui/windows/dao_do/WayGlimpseCard.tsx");

    assert.ok(evSrc.includes("height: 120") && evSrc.includes("sceneSlot={sceneSlot}"), "Event modal must use unobstructed 120px sceneSlot");
    assert.ok(evSrc.includes("resolveMercyOptionForKey(activePayload.options, ev.key)"), "Mercy mode must bind sequential 1/2/3 hotkeys");
    assert.ok(evSecSrc.includes("--ttd-odds-high-bg") && evSecSrc.includes("--ttd-odds-mid-bg") && evSecSrc.includes("--ttd-odds-low-bg"));
    assert.ok(mercySrc.includes("--ttd-mercy-spare-bg") && mercySrc.includes("--ttd-mercy-kill-bg"));
    assert.ok(perkSrc.includes("btn-perk-claim-") && perkSrc.includes("perk-ceremony-banner"));
    assert.ok(waySrc.includes("createPortal(") && waySrc.includes("btn-modal-glimpse-") && waySrc.includes("way-glimpse-context-bar"));
    assert.ok(wayCardSrc.includes("width: 64, height: 64"), "WayGlimpseCard must enlarge Way crest socket to 64x64");
  });
});
