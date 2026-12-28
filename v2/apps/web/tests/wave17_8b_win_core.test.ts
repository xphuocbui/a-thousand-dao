/**
 * Wave 17 Sub-Lane `8B-win-core` mandatory regression suite (`RC17-8B-01..07`).
 *
 * Covers every P0, P1, and P2 fix across `abode`, `beasts`, `character`,
 * `dao_do`, `fight`, `inventory`, `refining`, `talismans`, and `tribulation`.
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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WIN = path.resolve(HERE, "../src/ui/windows");
const readWin = (...segs: string[]): string => fs.readFileSync(path.join(WIN, ...segs), "utf8");
const readJson = <T = unknown>(...segs: string[]): T =>
  JSON.parse(fs.readFileSync(path.join(REPO_ROOT, ...segs), "utf8")) as T;

const { countPillsAndHerbs, stackFungibleInventoryItems } = await import(
  "../src/ui/windows/inventory/inventory_logic.js"
);
const { formatFightLogEntryText, isFightInitialLoading } = await import(
  "../src/ui/windows/fight/fight_screen_helpers.js"
);
const { formatAccentedSlug, partitionCombatStats } = await import(
  "../src/ui/windows/character/character_helpers.js"
);

function makeItem(overrides: Record<string, unknown> = {}) {
  return {
    id: "i1",
    name: "Ngưng Khí Thảo",
    kind: "herb",
    template_id: "ngung_khi_thao",
    element: "moc",
    grade: 0,
    rarity: 1,
    qty: 1,
    value_lt: 10,
    equipped: false,
    equipped_slot: null,
    bound: false,
    controlled: true,
    overflow: false,
    set_id: null,
    stat_labels: [],
    reserved: false,
    consigned: false,
    is_natal: false,
    is_phu_bao: false,
    attuned_way_id: null,
    is_non_fungible: false,
    fence_eligible: false,
    consign_eligible: false,
    charges: null,
    max_charges: null,
    appraised_lt: null,
    lost: false,
    planted: false,
    is_bt: false,
    tier: null,
    is_combat_pill: false,
    ...overrides,
  };
}

function prettySlugLocal(raw: string): string {
  const cleaned = raw.trim();
  if (!cleaned) return "Unknown";
  return cleaned
    .replace(/[_-]+/g, " ")
    .replace(/\s+/g, " ")
    .split(" ")
    .map((w) => (w.length > 0 ? w.slice(0, 1).toLocaleUpperCase() + w.slice(1) : w))
    .join(" ");
}

describe("Wave 17 8B-win-core regression tests (RC17-8B-01..07)", () => {
  it("RC17-8B-01 (P0): CharacterInteractParamBar emits bare numeric loan amount (never 'loan:10')", () => {
    const src = readWin("character", "CharacterInteractParamBar.tsx");
    assert.match(src, /export function buildInteractParamNote\(/);
    assert.match(src, /if \(helpKind === "loan"\)\s*\{\s*const amt = Math\.floor\(Number\(ltAmount\) \|\| 0\);\s*return amt > 0 \? String\(amt\) : "loan";\s*\}/);
    assert.doesNotMatch(src, /loan:\$\{/);
  });

  it("RC17-8B-02 (P1): Dao Do reroll checks pending_glimpse_way_id and wires directional keyboard nav", () => {
    const wayPanelSrc = readWin("dao_do", "WayPanel.tsx");
    assert.match(wayPanelSrc, /btn-way-reroll-glimpse/);
    assert.match(wayPanelSrc, /pending_glimpse_rerolls_used.*< 1/);
    assert.match(wayPanelSrc, /pending_glimpse_way_id/);

    const wayModalSrc = readWin("dao_do", "WayGlimpseModal.tsx");
    assert.match(wayModalSrc, /btn-modal-reroll-glimpse/);
    assert.match(wayModalSrc, /rerollsUsed < 1/);
    assert.match(wayModalSrc, /pinnedWayId === null \|\| pinnedWayId === undefined \|\| pinnedWayId\.trim\(\)\.length === 0/);

    const helpersSrc = readWin("dao_do", "dao_screen_helpers.ts");
    assert.match(helpersSrc, /export function findDirectionalNeighborNode\(/);
    assert.match(helpersSrc, /DaoCanvasBindOptions/);

    const useSceneSrc = readWin("dao_do", "use_dao_scene.ts");
    assert.match(useSceneSrc, /onCenterOpen/);
    assert.match(useSceneSrc, /onActivateSelected/);
    assert.match(useSceneSrc, /onStepSelection/);

    const screenSrc = readWin("dao_do", "DaoDoScreen.tsx");
    assert.match(screenSrc, /findDirectionalNeighborNode/);
    assert.match(screenSrc, /onCenterOpen:/);
    assert.match(screenSrc, /onActivateSelected:/);
    assert.match(screenSrc, /onStepSelection:/);
  });

  it("RC17-8B-03 (P1): Dao Do start filter maps all 11 exact starts uniquely, hides sealed Chaos, styles checkbox & corner loader, removes run_practice_fight leak", () => {
    const mapJson = readJson<{
      nodes: Array<{ id: number; name: string; area: string; kind: string }>;
    }>("assets", "data", "dao_do_map.json");
    const starts = mapJson.nodes.filter((n) => n.kind === "start");
    assert.equal(starts.length, 11);

    const toolbarSrc = readWin("dao_do", "DaoDoToolbar.tsx");
    assert.match(toolbarSrc, /export function resolveStartOptions\(/);
    assert.match(toolbarSrc, /export function filterVisibleStartOptions\(/);
    assert.match(toolbarSrc, /opt\.key !== "hon_don" \|\| chaosGateOpen/);
    for (const s of starts) {
      assert.match(toolbarSrc, new RegExp(`\\b${s.id}:\\s*"[a-z_]+"`), `missing canonical start mapping for node ${s.id} (${s.name})`);
    }
    assert.match(toolbarSrc, /cleanArea !== "exact"/);

    const benchSrc = readWin("dao_do", "DaoDoSeedsBenchmarkPanel.tsx");
    assert.doesNotMatch(benchSrc, /run_practice_fight/);

    const screenSrc = readWin("dao_do", "DaoDoScreen.tsx");
    assert.match(screenSrc, /setStatusMsg\(""\)/);
    assert.match(screenSrc, /searchInputRef\.current\.value = ""/);

    const cssSrc = readWin("dao_do", "dao_do.css");
    assert.match(cssSrc, /\.dao-pill-toggle input\[type="checkbox"\]/);
    assert.match(cssSrc, /\.dao-loading-overlay[\s\S]*?bottom:\s*58px/);
  });

  it("RC17-8B-04 (P1): Inventory maps equipped manual/talisman slots, counts herbs in KPI, stacks identical fungible herbs", () => {
    const invHelpers = readWin("inventory", "inventory_helpers.ts");
    assert.match(invHelpers, /if \(eq\.includes\("talisman"\) \|\| eq\.includes\("phu"\)\) return "talisman";/);
    assert.match(invHelpers, /if \(eq\.includes\("manual"\) \|\| eq\.includes\("cong"\)\) return "manual";/);

    const h1 = makeItem({ id: "i15805", qty: 1 });
    const h2 = makeItem({ id: "i15806", qty: 1 });
    const stacked = stackFungibleInventoryItems([h1, h2] as never);
    assert.equal(stacked.length, 1);
    assert.equal(stacked[0]!.stackCount, 2);
    assert.equal(stacked[0]!.totalQty, 2);
    assert.equal(countPillsAndHerbs([h1, h2] as never, 0), 2);
    assert.equal(
      countPillsAndHerbs([h1, makeItem({ id: "p1", kind: "pill", qty: 3 })] as never, 1),
      4,
    );

    const invRoute = readWin("inventory", "route.tsx");
    const invHeader = readWin("inventory", "InventoryHeaderBar.tsx");
    assert.match(invHeader, /pills &amp; herbs|pills & herbs|Pills & Herbs|pillsAndHerbsCount/i);
    assert.match(invRoute, /stackFungibleInventoryItems/);
    assert.match(invHeader, /inventory-pills-herbs-count/);
  });

  it("RC17-8B-05 (P1): Tribulation labels Qi Refining -> Truc Co as Major Realm Breakthrough with Phá Cảnh Phù pill hint", () => {
    const routeSrc = readWin("tribulation", "route.tsx");
    const heroSrc = readWin("tribulation", "TribulationHeroBanner.tsx");
    assert.doesNotMatch(routeSrc, /Minor Breakthrough/i);
    assert.doesNotMatch(heroSrc, /Minor Breakthrough/i);
    assert.match(heroSrc, /Major Realm Breakthrough/);

    const prepSrc = readWin("tribulation", "TribulationPrepControls.tsx");
    assert.doesNotMatch(prepSrc, /Minor Breakthrough/i);
    assert.match(prepSrc, /Confirm Major Realm Breakthrough/);
    assert.match(prepSrc, /disabled=\{disabled \|\| !canUseTalisman\}/);
    assert.match(prepSrc, /Phá Cảnh Phù only applies when using a breakthrough pill/);
  });

  it("RC17-8B-06 (P1): Fight hides dev Flash badge by default, suppresses initial 100/100 loading flash, cleans Fight Log tokens", () => {
    assert.equal(isFightInitialLoading(null, "Loading..."), true);
    assert.equal(isFightInitialLoading({ duration_ms: 1000 }, "Loading..."), false);

    assert.equal(
      formatFightLogEntryText("effect", "Eff:Half Balance Of The Pivot Open", null, prettySlugLocal),
      "Effect · Half Balance Of The Pivot Open",
    );
    assert.equal(
      formatFightLogEntryText("down", "Down", null, prettySlugLocal),
      "Down",
    );

    const barSrc = readWin("fight", "PlaybackBar.tsx");
    assert.match(barSrc, /isDevMode && \(/);
    assert.match(barSrc, /showDevFlashBadge/);

    const screenSrc = readWin("fight", "FightScreen.tsx");
    assert.match(screenSrc, /!isFightInitialLoading\(playback, loadingMsg\)/);

    const traysSrc = readWin("fight", "FightBottomTrays.tsx");
    assert.match(traysSrc, /minHeight:\s*168/);
  });

  it("RC17-8B-07 (P2): Character Combat collapses zero modifiers, Overview singularizes 1 season & pins footer, Refining/Abode/Talismans/Beasts polish", () => {
    const part = partitionCombatStats([
      { key: "khi_huyet_max", total: 100 },
      { key: "atk_flat", total: 12 },
      { key: "burn_bonus", total: 0 },
      { key: "bleed_bonus", total: 0 },
    ]);
    assert.deepEqual(part.active.map((r) => r.key), ["khi_huyet_max", "atk_flat"]);
    assert.deepEqual(part.zero.map((r) => r.key), ["burn_bonus", "bleed_bonus"]);

    assert.equal(formatAccentedSlug("tho"), "Thổ");
    assert.equal(formatAccentedSlug("moc"), "Mộc");
    assert.equal(formatAccentedSlug("hoa"), "Hỏa");
    assert.equal(formatAccentedSlug("phi_kiem"), "Phi Kiếm");
    assert.equal(formatAccentedSlug("ngung_khi_thao"), "Ngưng Khí Thảo");
    assert.equal(formatAccentedSlug("truc_co_dan"), "Trúc Cơ Đan");

    assert.match(readWin("character", "CharacterCombatTab.tsx"), /Zero Modifiers/);
    assert.match(readWin("character", "CharacterOverviewTab.tsx"), /next level in 1 season/);
    assert.match(readWin("character", "route.tsx"), /<WindowHostFooter>/);
    assert.match(readWin("refining", "RefiningHeaderBar.tsx"), /Named Blueprints/);
    assert.match(readWin("refining", "RefiningRecipesTab.tsx"), /refining-forge-split/);
    assert.match(readWin("abode", "AbodePlotsSection.tsx"), /formatAccentedSlug/);
    assert.match(readWin("abode", "AbodeWorksSection.tsx"), /formatAccentedSlug/);
    assert.match(readWin("talismans", "TalismanArsenalTab.tsx"), /formatTalismanElementLabel/);
    assert.match(readWin("talismans", "talisman_helpers.ts"), /formatAccentedSlug/);
    assert.match(readWin("talismans", "TalismanDrawCanvas.tsx"), /formatTalismanElementLabel/);
    assert.match(readWin("beasts", "BeastsEmptyState.tsx"), /Open Inventory/);
    assert.match(readWin("beasts", "BeastsTab.tsx"), /BeastsEmptyState/);
    assert.match(readWin("beasts", "InsectsTab.tsx"), /BeastsEmptyState/);
  });
});
