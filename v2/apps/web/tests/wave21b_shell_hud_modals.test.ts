/**
 * Wave 21b (`w21b-shell-hud-modals`) Regression & Contract Test Suite.
 *
 * Covers all 5 live-play verified P1 & P2 fixes:
 * 1. P1 `places_panel` auto-closes when opening any WindowHost drawer or FullScreenHost (`LP-03`).
 * 2. P2 Zero native `title=` leaks on WindowDrawerHeaderBar (`back`/`forward`/`close`) and GameMenu (`LP-01`).
 * 3. P2 Mercy Decision modal sequential `[1]`/`[2]`/`[3]` badges and `1`/`2`/`3` hotkeys (`LP-01`).
 * 4. P2 `MapContextMenu` ocean / unheld tile renders localized `"Ocean"` badge instead of `"Province"` (`LP-03`).
 * 5. P2 Observer `World Pulse` overlap deduplication, God Mode rosewood `<select>` + humanized enum labels,
 *    Save label reset after save, New Game draft-seed footer, and hiding `OnboardingHintBanner` over full screens (`LP-04`, `LP-02`).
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
const readSrc = (rel: string): string => fs.readFileSync(path.join(SRC, rel), "utf8");
const noop = () => undefined;

const {
  ActiveFullScreenKindProvider,
  WindowDrawerHeaderBar,
} = await import("../src/ui/shell/WindowHostFooterContext.js");
const { GameMenuMainPage } = await import("../src/ui/overlays/GameMenuMainPage.js");
const { GameMenuSaveList } = await import("../src/ui/overlays/GameMenuSaveList.js");
const { EventMercySection } = await import("../src/ui/overlays/EventMercySection.js");
const { resolveMercyOptionForKey } = await import("../src/ui/overlays/event_modal_helpers.js");
const {
  ObserverWorldPulseDock,
  arePulseRowsOverlapping,
  partitionPulseFeed,
} = await import("../src/ui/hud/ObserverWorldPulseDock.js");
const { GOD_TABS } = await import("../src/ui/overlays/god_mode_catalog.js");
const {
  GodModeTokenSelect,
  formatGodTokenLabel,
} = await import("../src/ui/overlays/god_mode_seeds_section.js");
const { formatTitleFooterSeedLabel } = await import("../src/ui/overlays/TitleLandingPage.js");
const { OnboardingHintBanner } = await import("../src/ui/hud/OnboardingHintBanner.js");

const TOUCHED_FILES = [
  "ui/shell/WindowHostFooterContext.tsx",
  "ui/shell/ShellWindowHosts.tsx",
  "ui/shell/shell_nav_effects.ts",
  "ui/hud/OnboardingHintBanner.tsx",
  "ui/hud/ObserverWorldPulseDock.tsx",
  "ui/overlays/HudOverlaysMount.tsx",
  "ui/overlays/hud_overlays_helpers.ts",
  "ui/overlays/GameMenuMainPage.tsx",
  "ui/overlays/GameMenuSaveList.tsx",
  "ui/overlays/GameMenuOverlay.tsx",
  "ui/overlays/event_modal_helpers.ts",
  "ui/overlays/EventDialogueModal.tsx",
  "ui/overlays/EventMercySection.tsx",
  "ui/overlays/MapContextMenu.tsx",
  "ui/overlays/god_mode_catalog.ts",
  "ui/overlays/god_mode_seeds_section.tsx",
  "ui/overlays/TitleLandingPage.tsx",
  "ui/overlays/TitleNewGameModal.tsx",
] as const;

describe("Wave 21b-1 (P1): places_panel closes whenever any WindowHost drawer or full-screen opens", () => {
  it("closes places_panel across ShellWindowHosts launcher and shell_nav_effects router + reactive effect", () => {
    const hostSrc = readSrc("ui/shell/ShellWindowHosts.tsx");
    const navSrc = readSrc("ui/shell/shell_nav_effects.ts");

    assert.ok(
      hostSrc.split('sessionContext.closeOverlay("places_panel")').length >= 5,
      "ShellWindowHosts must dismiss places_panel on full-screen, drawer, wiki, and active-panel reveal",
    );
    assert.ok(
      navSrc.split('sessionContext.closeOverlay("places_panel")').length >= 4,
      "shell_nav_effects must dismiss places_panel on full-screen, wiki, drawer routeNav, and hotkey-driven window changes",
    );
    assert.ok(
      navSrc.includes('if (lower === "p")') && navSrc.includes('currentWindowEntry(winRef.current)?.kind === "places"'),
      "P hotkey must toggle the places window by kind, whatever its subject",
    );
    assert.equal(navSrc.includes("openOverlay("), false, "no shell route may open the legacy places_panel dock");
  });
});

describe("Wave 21b-2 (P2): Zero native title= leaks on Window Chrome & Game Menu", () => {
  it("renders WindowDrawerHeaderBar, GameMenuMainPage, and GameMenuSaveList with zero HTML title= attributes", () => {
    const headerHtml = renderToStaticMarkup(
      createElement(WindowDrawerHeaderBar, {
        activeLocale: "en",
        title: "Character",
        iconUrl: "/assets/icons/ui/win_character.png",
        canBack: true,
        canForward: true,
        onBack: noop,
        onForward: noop,
        onClose: noop,
      }),
    );
    assert.ok(headerHtml.includes('data-testid="btn-window-back"'));
    assert.ok(headerHtml.includes('data-testid="btn-window-forward"'));
    assert.ok(headerHtml.includes('data-testid="btn-window-close"'));
    assert.equal(/\btitle="/.test(headerHtml), false, "WindowDrawerHeaderBar must emit zero native title= attributes");

    const mainHtml = renderToStaticMarkup(
      createElement(GameMenuMainPage, {
        lang: "en",
        busy: false,
        hasWorld: true,
        hasEmbodiedPlayer: true,
        canMutateWorld: true,
        obsActive: false,
        confirmRetire: false,
        confirmDetach: false,
        hasDesktopQuit: false,
        detachTestId: "btn-game-menu-detach-observer",
        onResume: noop,
        onOpenSave: noop,
        onOpenLoad: noop,
        onToggleObserver: noop,
        onDetachObserver: noop,
        onCancelDetach: noop,
        onOpenSettings: noop,
        onOpenWiki: noop,
        onOpenHelp: noop,
        onRetire: noop,
        onCancelRetire: noop,
        onNewGame: noop,
        onQuitDesktop: noop,
      }),
    );
    assert.ok(mainHtml.includes('data-testid="btn-game-menu-detach-observer"'));
    assert.equal(/\btitle="/.test(mainHtml), false, "GameMenuMainPage must emit zero native title= attributes");

    const saveHtml = renderToStaticMarkup(
      createElement(GameMenuSaveList, {
        mode: "save",
        slotList: [
          {
            slot_id: "autosave",
            label: "Autosave",
            year: 1200,
            season: 0,
            seed: "7",
            byte_len: 1024,
            schema_version: 1,
            is_autosave: true,
          },
        ],
        localIdSet: new Set(["autosave"]),
        memoryKeys: new Set<string>(),
        busy: false,
        canSave: true,
        lang: "en",
        confirmSlotAction: null,
        onSetConfirm: noop,
        onSave: noop,
        onLoad: noop,
        onExport: noop,
        onDelete: noop,
      }),
    );
    assert.equal(/\btitle="/.test(saveHtml), false, "GameMenuSaveList must emit zero native title= attributes");

    for (const rel of [
      "ui/shell/WindowHostFooterContext.tsx",
      "ui/overlays/GameMenuMainPage.tsx",
      "ui/overlays/GameMenuSaveList.tsx",
    ]) {
      const src = readSrc(rel);
      assert.ok(
        src.includes("useTooltipTrigger") || src.includes("createTooltipTriggerProps"),
        `${rel} must wire shared Rosewood tooltip triggers`,
      );
      assert.equal(/\s+title\s*=\s*["'{]/.test(src), false, `${rel} must contain 0 native HTML title= props`);
    }
  });
});

describe("Wave 21b-3 (P2): Mercy Decision modal sequential [1]/[2]/[3] badges & keyboard hotkeys", () => {
  it("maps keys 1/2/3 sequentially onto visible options and renders [1], [2], [3] keycaps cleanly", () => {
    const threeOpts = ["spare", "rob", "execute"] as const;
    assert.equal(resolveMercyOptionForKey(threeOpts, "1"), "spare");
    assert.equal(resolveMercyOptionForKey(threeOpts, "2"), "rob");
    assert.equal(resolveMercyOptionForKey(threeOpts, "3"), "execute");
    assert.equal(resolveMercyOptionForKey(threeOpts, "4"), null);
    assert.equal(resolveMercyOptionForKey(["spare", "execute"], "2"), "execute");
    assert.equal(resolveMercyOptionForKey(["spare", "execute"], "3"), null);

    const html3 = renderToStaticMarkup(
      createElement(EventMercySection, {
        payload: {
          kind: "mercy",
          fight_id: "f1",
          opponent_id: "p2",
          opponent_name: "Lý Hắc",
          options: ["spare", "rob", "execute"],
        },
        opponentPortraitUrl: "/assets/icons/ui/win_character.png",
        lang: "en",
        busy: false,
        onChoose: noop,
      }),
    );
    assert.ok(html3.includes('data-testid="mercy-keycap-spare">1<'));
    assert.ok(html3.includes('data-testid="mercy-keycap-rob">2<'));
    assert.ok(html3.includes('data-testid="mercy-keycap-execute">3<'));
    assert.ok(html3.includes("Spare [1]:"));
    assert.ok(html3.includes("Rob &amp; Refuse [2]:"));
    assert.ok(html3.includes("Execute [3]:"));

    const html2 = renderToStaticMarkup(
      createElement(EventMercySection, {
        payload: {
          kind: "mercy",
          fight_id: "f2",
          opponent_id: "p2",
          opponent_name: "Lý Hắc",
          options: ["spare", "execute"],
        },
        opponentPortraitUrl: "/assets/icons/ui/win_character.png",
        lang: "en",
        busy: false,
        onChoose: noop,
      }),
    );
    assert.ok(html2.includes('data-testid="mercy-keycap-spare">1<'));
    assert.ok(html2.includes('data-testid="mercy-keycap-execute">2<'));
    assert.ok(html2.includes("Execute [2]:"));
  });
});

describe("Wave 21b-4 (P2): MapContextMenu ocean / unheld tile badge", () => {
  it("renders localized Ocean tag and Open Sea fallback when provinceId and clickedPlaceId are empty", () => {
    const menuSrc = readSrc("ui/overlays/MapContextMenu.tsx");
    assert.ok(menuSrc.includes('subjectTagKind: "place" | "province" | "ocean"'));
    assert.ok(menuSrc.includes('trUiText(lang, "Ocean", "Biển khơi", "海域", getWindowL10n())'));
    assert.ok(menuSrc.includes('trUiText(lang, "Open Sea", "Biển Khơi", "茫茫海域", getWindowL10n())'));
    assert.ok(menuSrc.includes("data-subject-kind={subjectTagKind}"));
  });
});

describe("Wave 21b-5 (P2): Observer World Pulse dedupe, God Mode select/humanize, Save reset, New Game draft seed & OnboardingHintBanner", () => {
  it("deduplicates overlapping bereavement/entity stories across STORIES TO WATCH and LIVE WORLD FEED", () => {
    const bereavementA = {
      id: "pulse-0",
      category: "dramas" as const,
      headline: "Bereavement: Nguyễn Minh mourns the loss of Nguyễn Lan",
      dateLabel: "Y1202 · Spring",
      targetKind: "character" as const,
      targetId: "p12",
    };
    const bereavementB = {
      id: "pulse-1",
      category: "cast" as const,
      headline: "Nguyễn Minh grieves after Nguyễn Lan passed away",
      dateLabel: "Y1202 · Spring",
      targetKind: "world_legends" as const,
    };
    const distinctTrade = {
      id: "pulse-2",
      category: "economy" as const,
      headline: "Spirit stone trade flourishes at Jade Harbor",
      dateLabel: "Y1202 · Spring",
      targetKind: "economy" as const,
    };
    assert.equal(arePulseRowsOverlapping(bereavementA, bereavementB), true);
    assert.equal(arePulseRowsOverlapping(bereavementA, distinctTrade), false);

    const { stories, rows } = partitionPulseFeed([bereavementA, bereavementB, distinctTrade], "all");
    assert.equal(stories.length, 1);
    assert.equal(stories[0]?.id, "pulse-0");
    assert.equal(rows.length, 1);
    assert.equal(rows[0]?.id, "pulse-2");

    const html = renderToStaticMarkup(
      createElement(ObserverWorldPulseDock, {
        dateLabel: "Y1202 · Spring",
        livingCount: 120,
        warCount: 0,
        dramaCount: 1,
        marketCount: 1,
        feed: [bereavementA, bereavementB, distinctTrade],
        locale: "en",
      }),
    );
    assert.ok(html.includes("Nguyễn Minh mourns the loss of Nguyễn Lan"));
    assert.equal(html.includes("Nguyễn Minh grieves after Nguyễn Lan passed away"), false);
    assert.ok(html.includes("Spirit stone trade flourishes at Jade Harbor"));
  });

  it("styles GodModeTokenSelect with rosewood ttd-select and humanizes raw snake_case enum slugs", () => {
    assert.equal(formatGodTokenLabel("secret_realm", "en"), "Secret Realm");
    assert.equal(formatGodTokenLabel("beast_tide", "en"), "Beast Tide");
    assert.equal(formatGodTokenLabel("grand_auction", "en"), "Grand Auction");
    assert.equal(formatGodTokenLabel("force_succession", "en"), "Force Succession");
    assert.equal(formatGodTokenLabel("force_rebellion", "en"), "Force Rebellion");
    assert.equal(formatGodTokenLabel("set_vassal_loyalty", "en"), "Set Vassal Loyalty");
    assert.equal(formatGodTokenLabel("set_relation:war", "en"), "Set Relation: War");
    assert.equal(formatGodTokenLabel("peaceful_dao", "en"), "Peaceful Dao");
    assert.equal(formatGodTokenLabel("turbulent_jianghu", "en"), "Turbulent Jianghu");
    assert.equal(formatGodTokenLabel("cataclysmic_chaos", "en"), "Cataclysmic Chaos");

    const worldTab = GOD_TABS.find((t) => t.id === "world")!;
    const selectHtml = renderToStaticMarkup(
      createElement(GodModeTokenSelect, {
        lang: "en",
        activeTab: "world",
        currentTab: worldTab,
        value: "",
        onChange: noop,
      }),
    );
    assert.ok(selectHtml.includes('class="ttd-select ttd-wood-btn"'));
    assert.ok(selectHtml.includes("color-scheme:dark"));
    assert.ok(selectHtml.includes('value="secret_realm"') && selectHtml.includes(">Secret Realm<"));
    assert.ok(selectHtml.includes('value="force_succession"') && selectHtml.includes(">Force Succession<"));
    assert.ok(selectHtml.includes('value="set_relation:war"') && selectHtml.includes(">Set Relation: War<"));

    for (const tab of GOD_TABS) {
      for (const op of tab.ops) {
        const joinedHints = `${op.hintEn} ${op.hintVi} ${op.hintZh}`;
        for (const rawSlug of [
          "secret_realm",
          "beast_tide",
          "grand_auction",
          "force_succession",
          "force_rebellion",
          "set_vassal_loyalty",
          "peaceful_dao",
          "turbulent_jianghu",
          "cataclysmic_chaos",
          "dao_lu",
          "ket_nghia",
          "su_do",
        ]) {
          assert.equal(
            joinedHints.includes(rawSlug),
            false,
            `Op ${op.op} hints must not leak raw enum slug '${rawSlug}'`,
          );
        }
      }
    }
  });

  it("clears save label after save, formats New Game draft seed footer, and hides OnboardingHintBanner on full screens", () => {
    const menuSrc = readSrc("ui/overlays/GameMenuOverlay.tsx");
    assert.ok(
      menuSrc.includes('if (labelRef.current !== null) labelRef.current.value = "";'),
      "GameMenuOverlay must clear #game-menu-save-label after a successful save",
    );

    assert.equal(
      formatTitleFooterSeedLabel({
        view: "new_game",
        seedDraft: "9999",
        activeSeed: "9999",
        seasonLabel: "Spring",
        yearVal: 1202,
        lang: "en",
      }),
      "Draft seed 9999 · New World · v2.0.0",
    );
    assert.equal(
      formatTitleFooterSeedLabel({
        view: "title",
        seedDraft: "9999",
        activeSeed: "9999",
        seasonLabel: "Spring",
        yearVal: 1202,
        lang: "en",
      }),
      "World seed 9999 · Spring, year 1202 · v2.0.0",
    );

    const sampleHint = { id: "h1", text: "Open Dao Do to cultivate.", wikiTarget: "dao_do" };
    for (const fsKind of ["fight", "dao_do", "abode", "refining", "talismans"] as const) {
      const hiddenViaProp = renderToStaticMarkup(
        createElement(OnboardingHintBanner, {
          hint: sampleHint,
          activeFullScreenKind: fsKind,
          onDismiss: noop,
        }),
      );
      assert.equal(hiddenViaProp, "", `OnboardingHintBanner must hide on full-screen ${fsKind} (prop)`);

      const hiddenViaContext = renderToStaticMarkup(
        createElement(ActiveFullScreenKindProvider, {
          kind: fsKind,
          children: createElement(OnboardingHintBanner, { hint: sampleHint, onDismiss: noop }),
        }),
      );
      assert.equal(hiddenViaContext, "", `OnboardingHintBanner must hide on full-screen ${fsKind} (context)`);
    }

    const visibleOnMap = renderToStaticMarkup(
      createElement(ActiveFullScreenKindProvider, {
        kind: null,
        children: createElement(OnboardingHintBanner, { hint: sampleHint, onDismiss: noop }),
      }),
    );
    assert.ok(visibleOnMap.includes('data-testid="onboarding-hint-banner"'));
  });
});

describe("Wave 21b Hygiene: 0 CR bytes, <= 600 LOC, 0 as any, 0 raw hex/rgb/hsl", () => {
  it("enforces all hygiene guardrails across every touched file", () => {
    for (const rel of TOUCHED_FILES) {
      const full = path.join(SRC, rel);
      const bytes = fs.readFileSync(full);
      assert.equal(bytes.includes(13), false, `${rel} must have 0 CR bytes`);
      const text = bytes.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeded 600 LOC (${loc})`);
      assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must have 0 'as any'`);
      assert.equal(/from\s+["']three["']/.test(text), false, `${rel} must not import three`);
      const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
      assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} must have 0 raw hex`);
      assert.equal(/\b(?:rgba?|hsla?)\s*\(/i.test(codeOnly), false, `${rel} must have 0 raw rgb/hsl`);
    }
  });
});
