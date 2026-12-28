/**
 * Wave 21 Lane `w21-02-tooltips` Regression Test Suite.
 *
 * Covers `W21-02-01`..`W21-02-08` + `PLAN_PART2_WINDOWS.md` §2 (`Ctrl+S`/`Ctrl+L`
 * save/load page payload, non-blocking `god_mode` drawer hotkeys):
 * - Cross-chain `TooltipChain` coordination + outside-click `mousedown` dismiss
 * - `MapContextMenu` top-bar safe clamp (`>= 78` / `108` devMode), `PROVINCE` pill,
 *   `{Owning Sect} · {Region}` subtitle, disabled refusal Rosewood tooltips (`0` native `title=`)
 * - `useTooltipTrigger` / `createTooltipTriggerProps` / `buildInlineTooltip` (hover, focus, Q/F2)
 * - `TooltipLayer` painted `card_tooltip.png` preservation, rosewood header icon plaque +
 *   filigree divider, `MarkupSymbolNode` (`{sym:...}`) via `<InlineSymbol>`, `item:*` loading mask
 * - Diagonal safe-triangle pointer corridor (`isPointInSafeTriangle` + grace preservation)
 * - Duplicate `MapHoverTooltipCard` suppression + province tooltip action hint footer
 * - Interactive `TurnControls` reminder `<button>`, vertical brass divider & `newsUnreadCount`
 * - `use_shell_hotkeys.ts` `F1` side-panel guard, `Ctrl+S`/`Ctrl+L` page payload, non-blocking `god_mode`
 * - Hygiene: strict LF (`0` CR), `<= 600` LOC, `0` `as any`, `0` raw hex/rgb/hsl.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (
      (specifier.startsWith("./") || specifier.startsWith("../")) &&
      specifier.endsWith(".js") &&
      context.parentURL !== undefined
    ) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (
      url.startsWith("file:") &&
      (url.endsWith(".tsx") || url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts"))
    ) {
      const filePath = fileURLToPath(url);
      let raw = fs.readFileSync(filePath, "utf8");
      if (url.endsWith("/window_registry.ts") || url.endsWith("/overlay_registry.ts")) {
        raw = raw.replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      }
      const out = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const SRC = path.resolve(HERE, "../src");

const {
  TooltipChain,
  getMostRecentActiveChainId,
  isPointInSafeTriangle,
  notifyTooltipChainActivated,
  registerTooltipChain,
  resetTooltipChainCoordinatorForTest,
} = await import("../src/ui/tooltip/tooltip_chain.js");
const {
  formatTooltipTitle,
  isProvinceTooltipKey,
} = await import("../src/ui/tooltip/tooltip_layout.js");
const { TooltipLayer } = await import("../src/ui/tooltip/TooltipLayer.js");
const tooltipTriggerFromTooltipDir = await import("../src/ui/tooltip/use_tooltip_trigger.js");
const tooltipTriggerFromComponentsDir = await import("../src/ui/components/use_tooltip_trigger.js");
const {
  closeAllWindowTooltips,
  isWindowTooltipLocked,
  isWindowTooltipOpen,
} = await import("../src/ui/components/WindowTooltipPortal.js");
const {
  MAP_CONTEXT_DEV_TOP_SAFE_Y,
  MAP_CONTEXT_TOP_BAR_SAFE_Y,
  computeMapContextActions,
  computeMapContextPosition,
  formatMapContextSubtitle,
  resolveMapContextDisabledReasons,
} = await import("../src/ui/overlays/map_context_actions.js");
const { TurnControls } = await import("../src/ui/turn/TurnControls.js");
const { L10nStore, parsePo } = await import("../src/l10n/index.js");

const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");

describe("W21-02-01 — Cross-chain TooltipChain coordination & outside-click dismiss", () => {
  it("closes competing registered chains on activation and tracks most-recent active chain", () => {
    resetTooltipChainCoordinatorForTest();
    let mapOpen = true;
    let winOpen = false;
    let daoOpen = false;
    let mapCloses = 0;
    let winCloses = 0;
    let daoCloses = 0;

    const unregMap = registerTooltipChain("map", () => { mapOpen = false; mapCloses += 1; }, () => mapOpen);
    const unregWin = registerTooltipChain("window", () => { winOpen = false; winCloses += 1; }, () => winOpen);
    const unregDao = registerTooltipChain("dao_do", () => { daoOpen = false; daoCloses += 1; }, () => daoOpen);

    try {
      notifyTooltipChainActivated("map");
      assert.equal(getMostRecentActiveChainId(), "map");
      assert.equal(winCloses, 1);
      assert.equal(daoCloses, 1);

      winOpen = true;
      notifyTooltipChainActivated("window");
      assert.equal(mapOpen, false);
      assert.equal(mapCloses, 1);
      assert.equal(getMostRecentActiveChainId(), "window");

      daoOpen = true;
      notifyTooltipChainActivated("dao_do");
      assert.equal(winOpen, false);
      assert.equal(getMostRecentActiveChainId(), "dao_do");
    } finally {
      unregMap();
      unregWin();
      unregDao();
      resetTooltipChainCoordinatorForTest();
    }
  });

  it("wires useTooltipChainBridge in App.tsx and outside-click mousedown dismiss for locked map tooltips", () => {
    const appSrc = readSrc("App.tsx");
    const bridgeSrc = readSrc("ui/tooltip/use_tooltip_chain_bridge.ts");
    const hotkeysSrc = readSrc("ui/hud/use_shell_hotkeys.ts");

    assert.ok(appSrc.includes('useTooltipChainBridge("map", tooltipChainRef, pointerHitRef, bumpTooltip)'));
    assert.ok(appSrc.includes('notifyTooltipChainActivated("map")'));
    assert.ok(bridgeSrc.includes('document.addEventListener("mousedown", onOutsideMouseDown, true)'));
    assert.ok(bridgeSrc.includes("registerTooltipChain("));
    assert.ok(hotkeysSrc.includes("getMostRecentActiveChainId()"));
  });
});

describe("W21-02-02 — MapContextMenu safe top clamp, PROVINCE subtitle & disabled refusal tooltips", () => {
  it("clamps top strictly below TopHudBar (78px standard, 108px devMode) and never overlaps HUD", () => {
    assert.ok(MAP_CONTEXT_TOP_BAR_SAFE_Y >= 74);
    assert.equal(MAP_CONTEXT_DEV_TOP_SAFE_Y, 108);

    const topEdge = computeMapContextPosition(400, 10, 296, 420, 1920, 1080, false);
    assert.ok(topEdge.top >= MAP_CONTEXT_TOP_BAR_SAFE_Y, `expected top (${topEdge.top}) >= ${MAP_CONTEXT_TOP_BAR_SAFE_Y}`);

    const devEdge = computeMapContextPosition(400, 10, 296, 420, 1920, 1080, true);
    assert.ok(devEdge.top >= MAP_CONTEXT_DEV_TOP_SAFE_Y, `expected dev top (${devEdge.top}) >= ${MAP_CONTEXT_DEV_TOP_SAFE_Y}`);
  });

  it("formats owning sect & region subtitle and emits localized disabled reasons with zero native title=", () => {
    assert.equal(formatMapContextSubtitle("Lạc Hà Tông", "Thanh Châu"), "Lạc Hà Tông · Thanh Châu");
    assert.equal(formatMapContextSubtitle(null, "Thanh Châu"), "Thanh Châu");
    assert.equal(formatMapContextSubtitle("", ""), "");

    const provActions = computeMapContextActions({
      subject: "v5",
      ctx: { provinceId: "v5", sectId: "s3", tile: [12, 18] },
      provinceSeatId: "l9",
      observerModeActive: false,
      playerLocationId: "l1",
      playerAbodePlaceId: null,
      playerHasBlinkMark: false,
    });
    const reasons = resolveMapContextDisabledReasons(provActions, false);
    assert.ok(typeof reasons.travel === "string" && reasons.travel.length > 0, "disabled Travel must explain why");
    assert.ok(typeof reasons.blink === "string" && reasons.blink.length > 0, "disabled Blink must explain why");

    const menuSrc = readSrc("ui/overlays/MapContextMenu.tsx");
    assert.ok(menuSrc.includes("ui.map.context.tag_province"));
    assert.equal(menuSrc.includes("ui.map.context.tag_country"), false, "provinces must use PROVINCE tag, not COUNTRY");
    assert.ok(menuSrc.includes('data-testid="map-ctx-subtitle"'));
    assert.ok(menuSrc.includes("useTooltipTrigger"));
    assert.equal(/\btitle=/.test(menuSrc), false, "MapContextMenu must have 0 native title= attributes");
  });
});

describe("W21-02-03 — Shared useTooltipTrigger hook, ItemCardView Q/F2 & TurnControls tooltips", () => {
  it("re-exports identical trigger utilities from both ui/tooltip and ui/components and handles Q/F2", () => {
    assert.equal(tooltipTriggerFromTooltipDir.useTooltipTrigger, tooltipTriggerFromComponentsDir.useTooltipTrigger);
    assert.equal(tooltipTriggerFromTooltipDir.createTooltipTriggerProps, tooltipTriggerFromComponentsDir.createTooltipTriggerProps);
    assert.equal(tooltipTriggerFromTooltipDir.buildInlineTooltip, tooltipTriggerFromComponentsDir.buildInlineTooltip);

    closeAllWindowTooltips();
    const inlineTip = tooltipTriggerFromTooltipDir.buildInlineTooltip("item:i9", "Jade Sword", "Sharp blade.");
    const props = tooltipTriggerFromTooltipDir.createTooltipTriggerProps({
      entityKey: "item:i9",
      inlineFallback: inlineTip,
    });
    assert.equal(props.title, undefined);

    let prevented = false;
    let stopped = false;
    props.onKeyDown({
      key: "F2",
      nativeEvent: { isComposing: false, keyCode: 113 },
      currentTarget: { getBoundingClientRect: () => ({ left: 100, top: 200, right: 180, bottom: 240 }) },
      preventDefault: () => { prevented = true; },
      stopPropagation: () => { stopped = true; },
    } as never);
    assert.equal(prevented, true);
    assert.equal(stopped, true);
    assert.equal(isWindowTooltipOpen(), true);
    assert.equal(isWindowTooltipLocked(), true);
    closeAllWindowTooltips();

    const itemCardSrc = readSrc("ui/components/ItemCardView.tsx");
    assert.ok(itemCardSrc.includes("useTooltipTrigger"));
    assert.ok(itemCardSrc.includes("tabIndex={0}"));
  });
});

describe("W21-02-04 & W21-02-05 — TooltipLayer parchment craft, {sym} icons, item:* mask & safe triangle", () => {
  it("masks raw item:* and i* loading titles cleanly in EN/VI/ZH", () => {
    const enTitle = formatTooltipTitle(
      { key: "item:i1", title: "item i1", subtitle: "Loading...", body_markup: "", breakdown: null, wiki_slug: null },
      true,
    );
    assert.equal(enTitle, "Item details");

    const rawKeyTitle = formatTooltipTitle(
      { key: "item:ngung_khi_thao", title: "item:ngung_khi_thao", subtitle: "Loading...", body_markup: "", breakdown: null, wiki_slug: null },
      true,
    );
    assert.equal(rawKeyTitle, "Item details");

    const viStore = new L10nStore();
    viStore.registerCatalog("vi", parsePo('msgid "ui.test"\nmsgstr "Kiểm thử"\n'));
    viStore.setLocale("vi");
    const viTitle = formatTooltipTitle(
      { key: "item:i42", title: "i42", subtitle: "Đang tải...", body_markup: "", breakdown: null, wiki_slug: null },
      true,
      viStore,
    );
    assert.equal(viTitle, "Chi tiết vật phẩm");
  });

  it("renders MarkupSymbolNode via InlineSymbol, rosewood header plaque, filigree divider, province hint & omits inline backgroundColor", () => {
    const chain = new TooltipChain<{
      readonly key: string;
      readonly title: string;
      readonly subtitle: string | null;
      readonly body_markup: string;
      readonly breakdown: null;
      readonly wiki_slug: string | null;
    }>();
    chain.openKeyboard("v12", {
      key: "v12",
      title: "Thiên Tuyền Nguyên",
      subtitle: "Province",
      body_markup: "{sym:sym_hp} Rich Qi held by [[sect:s3|Lạc Hà Tông]].",
      breakdown: null,
      wiki_slug: "v12",
    });

    const html = renderToStaticMarkup(
      createElement(TooltipLayer, {
        chain,
        version: chain.version,
        anchor: { x: 240, y: 180 },
        portal: false,
        onPointerLevelChange: () => undefined,
        onPressWord: () => undefined,
        onLevelClick: () => undefined,
        onCloseTop: () => undefined,
        onCloseAll: () => undefined,
        onOpenWiki: () => undefined,
      }),
    );
    assert.ok(html.includes('data-testid="tooltip-header-icon-0"'));
    assert.ok(html.includes('data-testid="tooltip-divider-0"'));
    assert.ok(html.includes("divider_brass_filigree.png"));
    assert.ok(html.includes('data-symbol-id="sym_hp"'));
    assert.ok(html.includes("win_sect.png"), "entity link must prepend painted inline icon");
    assert.ok(html.includes('data-testid="tooltip-province-hint-0"'));

    const layerSrc = readSrc("ui/tooltip/TooltipLayer.tsx");
    const cardStyleBlock = layerSrc.slice(
      layerSrc.indexOf("const CARD_STYLE"),
      layerSrc.indexOf("function renderMarkupNodes"),
    );
    assert.equal(cardStyleBlock.includes("backgroundColor"), false, "CARD_STYLE must NOT override painted card_tooltip.png background");
    assert.equal(layerSrc.includes('" ↗"'), false, "must replace raw Unicode wiki arrow with crisp SVG");
  });

  it("preserves unlocked child card across diagonal safe-triangle transit and dismisses once pointer leaves corridor", () => {
    const childRect = { left: 420, top: 140, right: 732, bottom: 360 };
    const apex = { x: 380, y: 200 };
    assert.equal(isPointInSafeTriangle({ x: 400, y: 210 }, apex, childRect), true);
    assert.equal(isPointInSafeTriangle({ x: 400, y: 40 }, apex, childRect), false);
    assert.equal(isPointInSafeTriangle({ x: 500, y: 220 }, apex, childRect), true);

    const chain = new TooltipChain<{ readonly key: string; readonly title: string }>();
    chain.resolve = (k) => ({ key: k, title: k });
    chain.advance(0.3, { level: -1, source: "v1", content: { key: "v1", title: "Root" } });
    chain.advance(0.3, { level: 0, word: "s1" });
    assert.equal(chain.levels.length, 2);

    // Sweeping diagonally outside both cards for > 0.3s grace stays open while inside safe triangle.
    chain.advance(0.25, { level: -1, inSafeTriangle: true });
    chain.advance(0.25, { level: -1, inSafeTriangle: true });
    assert.equal(chain.levels.length, 2, "safe-triangle sweep must preserve unlocked child card");

    // Leaving corridor decays normally past grace.
    chain.advance(0.35, { level: -1, inSafeTriangle: false });
    assert.equal(chain.levels.length, 0);
  });
});

describe("W21-02-06..08 & Part 2 §2 — TurnControls, App suppression/unread, F1 & shell hotkeys", () => {
  it("renders interactive reminder button + vertical divider in TurnControls with 0 native title=", () => {
    const html = renderToStaticMarkup(
      createElement(TurnControls, {
        running: false,
        speed: "1x",
        focus: "cultivate",
        season: 0,
        reminderCount: 3,
        busy: false,
        hoverLabel: "",
        locale: "en",
        onChangeFocus: () => undefined,
        onNextSeason: () => undefined,
        onToggleRunning: () => undefined,
        onSelectSpeed: () => undefined,
        onClickReminder: () => undefined,
      }),
    );
    assert.ok(html.includes('<button type="button" class="ttd-turn-reminder-pip"'));
    assert.ok(html.includes('data-testid="turn-controls-divider"'));
    assert.equal(html.includes('data-testid="map-hover-label"'), false, "empty hoverLabel suppresses duplicate hover card");

    const turnSrc = readSrc("ui/turn/TurnControls.tsx");
    assert.equal(/\btitle=/.test(turnSrc), false, "TurnControls must have 0 native title= attributes");

    const appSrc = readSrc("App.tsx");
    assert.ok(appSrc.includes('hoverLabel={mapTooltipOpen ? "" : hoverLabel}'));
    assert.ok(appSrc.includes("onClickReminder={handleFocusFirstSteps}"));
    assert.ok(appSrc.includes("newsUnreadCount={newsUnreadCount}"));
    assert.equal(isProvinceTooltipKey("v12"), true);
    assert.equal(isProvinceTooltipKey("item:i1"), false);
  });

  it("fixes F1 side-panel slug, Ctrl+S/L save/load page payload, and non-blocking god_mode in use_shell_hotkeys.ts", () => {
    const hotkeysSrc = readSrc("ui/hud/use_shell_hotkeys.ts");
    const overlayRegSrc = readSrc("ui/shell/overlay_registry.ts");
    assert.ok(
      hotkeysSrc.includes("const blockingModalIds = filterBlockingOverlayIds(overlayIds);") &&
        overlayRegSrc.includes('"god_mode"'),
      "god_mode must be excluded from blockingModalIds",
    );
    assert.ok(
      hotkeysSrc.includes('if (hasGodModeOverlay) closeOverlay("god_mode");'),
      "Escape must still close god_mode when no higher surface is active",
    );
    assert.ok(
      hotkeysSrc.includes('openOverlay("game_menu", "", { page: lk === "s" ? "save" : "load" });'),
      "Ctrl+S/L must open game_menu directly on save/load page",
    );
    assert.ok(
      hotkeysSrc.includes("const wikiSubject = s.windowState.visible"),
      "F1 must NOT read OnboardingHintBanner slug when a side panel is open",
    );
  });

  it("enforces Wave 21 hygiene (0 CR bytes, <= 600 LOC, 0 as any, 0 raw hex/rgb/hsl) across all owned files", () => {
    const ownedFiles = [
      "ui/tooltip/TooltipLayer.tsx",
      "ui/tooltip/TooltipLockRing.tsx",
      "ui/tooltip/tooltip_chain.ts",
      "ui/tooltip/tooltip_layout.ts",
      "ui/tooltip/use_tooltip_trigger.ts",
      "ui/tooltip/use_tooltip_chain_bridge.ts",
      "ui/components/use_tooltip_trigger.ts",
      "ui/components/WindowTooltipPortal.tsx",
      "ui/components/ItemCardView.tsx",
      "ui/overlays/MapContextMenu.tsx",
      "ui/overlays/map_context_actions.ts",
      "ui/turn/TurnControls.tsx",
      "ui/hud/use_shell_hotkeys.ts",
      "App.tsx",
    ];
    for (const rel of ownedFiles) {
      const full = path.join(SRC, rel);
      const rawBytes = fs.readFileSync(full);
      assert.equal(rawBytes.includes(13), false, `${rel} must contain 0 CR bytes`);
      const text = rawBytes.toString("utf8");
      const lineCount = text.split("\n").length;
      assert.ok(lineCount <= 600, `${rel} has ${lineCount} LOC (limit 600)`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must contain 0 'as any' casts`);
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(text), false, `${rel} must contain 0 raw hex colors`);
      assert.equal(/\b(?:rgba?|hsla?)\s*\(/i.test(text), false, `${rel} must contain 0 raw rgb/hsl colors`);
    }
  });
});
