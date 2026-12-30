/**
 * Wave 15 Stage S2c (`U18`) — v1->v2 Frontend UI Contract Test Migration:
 * Codex 10 Books, Achievements, Succession Escrow/Lineage, Rankings, Wiki & Character Finder.
 *
 * Migrates behavioral contracts from v1 oracle suites:
 * - `unit/codex/codex_ui_test.gd`
 * - `unit/ui/ui_achievements_test.gd`
 * - `unit/ui/ui_rankings_window_test.gd`
 * - `unit/ui/ui_wiki_test.gd`
 * - `unit/ui/character_finder_window_test.gd`
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";

const TSX_STUBS: Readonly<Record<string, string>> = {
  "EntityLink.tsx": "export function EntityLink() { return null; } export function RichMarkupText() { return null; }",
  "InlineSymbol.tsx":
    "export function InlineSymbol() { return null; } export function SpiritStoneAmount() { return null; } export function getAllRegisteredSymbolIds() { return []; } export function resolveEntityInlineIcon() { return null; } export function resolveSymbolIcon() { return null; }",
  "ItemCardView.tsx": "export function ItemCardView() { return null; }",
  "PlaceLandPlate.tsx": "export function PlaceLandPlate() { return null; }",
  "FocusComparison.tsx": "export function FocusComparison() { return null; }",
  "IllustratedFrame.tsx": "export function IllustratedFrame() { return null; }",
  "TextPanel.tsx": "export function TextPanel() { return null; }",
  "BuildPreflightStrip.tsx": "export function BuildPreflightStrip() { return null; }",
  "PlaceholderArt.tsx": "export function PlaceholderArt() { return null; }",
  "VirtualList.tsx": "export function VirtualList() { return null; }",
  "WindowTooltipPortal.tsx":
    "export function WindowTooltipPortal() { return null; } export function closeAllWindowTooltips() {} export function closeWindowTooltipTop() { return false; } export function hoverWindowTooltip() {} export function isWindowTooltipLocked() { return false; } export function isWindowTooltipOpen() { return false; } export function leaveWindowTooltip() {} export function openWindowTooltipImmediate() {}",
};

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
    if (url.endsWith(".tsx")) {
      const base = path.basename(fileURLToPath(url));
      const stub = TSX_STUBS[base];
      if (stub !== undefined) {
        return { format: "module", source: stub, shortCircuit: true };
      }
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_ROOT = path.resolve(HERE, "..");
const REPO_ROOT = path.resolve(HERE, "../../../..");
const WIN_DIR = path.join(WEB_ROOT, "src/ui/windows");

const {
  CODEX_BANNER_PROJECT_URL,
  CODEX_EARNED_ICON,
  CODEX_ICON_URL,
  CODEX_MEMORIAL_ICON,
  resolveCodexBookIcon,
  resolveCodexEntryIcon,
  resolveOriginBanner,
} = await import("../src/ui/windows/codex/codex_helpers.js");
const { entrySearchDocs } = await import("../src/ui/windows/codex/codex_search.js");

const {
  SUCCESSION_MEMORIAL_ICON,
  SUCCESSION_SEAL_JADE,
  SUCCESSION_SEAL_VERMILION,
  buildSuccessionLineageGraph,
  resolveHeirloomIcon,
  resolveRealmRingFrame,
} = await import("../src/ui/windows/succession/succession_helpers.js");

const { doesModeBlockContinue } = await import("../src/ui/windows/succession/succession_logic.js");
const { isEstateTransferableHeirloom } = await import(
  "../src/ui/windows/succession/use_succession_inventory.js"
);

const {
  WIKI_BACKEND_CATEGORIES,
  WIKI_TABS,
  classifyWikiEntry,
  normalizeWikiSubject,
  resolveDeepLinkCategory,
  resolveWikiEntryIcon,
  wikiSlugLeaf,
} = await import("../src/ui/windows/wiki/wiki_helpers.js");

const {
  findFirstUnloadedPage,
  matchesFinderQuery,
  pruneFinderRows,
} = await import("../src/ui/windows/character_finder/finder_helpers.js");

function assetDiskPath(url: string): string {
  return path.join(REPO_ROOT, url.replace(/^\//, ""));
}

function makeItem(overrides: Record<string, unknown> = {}) {
  return {
    id: "it_1",
    name: "Thanh Liên Kiếm",
    kind: "artifact",
    template_id: null,
    element: null,
    grade: 2,
    rarity: 2,
    qty: 1,
    value_lt: 400,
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
    is_non_fungible: true,
    fence_eligible: false,
    consign_eligible: false,
    charges: null,
    max_charges: null,
    appraised_lt: null,
    lost: false,
    planted: false,
    is_bt: false,
    tier: 2,
    ...overrides,
  };
}

describe("U18 — Codex 10 books, Secrets masking & Achievements contracts", () => {
  it("resolves verified on-disk icons for all 10 canonical Codex books, synthetic 11th Achievements tab, entries & origins", () => {
    const books = [
      "recipes",
      "variants",
      "secrets",
      "cast",
      "history",
      "techniques",
      "items",
      "beasts",
      "herbs",
      "lives",
      "achievements",
    ];
    for (const b of books) {
      const url = resolveCodexBookIcon(b);
      assert.ok(fs.existsSync(assetDiskPath(url)), `Codex book '${b}' icon exists on disk: ${url}`);
    }
    for (const staticUrl of [
      CODEX_ICON_URL,
      CODEX_EARNED_ICON,
      CODEX_MEMORIAL_ICON,
      CODEX_BANNER_PROJECT_URL,
    ]) {
      assert.ok(fs.existsSync(assetDiskPath(staticUrl)), `Codex static asset exists on disk: ${staticUrl}`);
    }

    // Individual entry icons and canonical origin banners exist on disk.
    for (const entry of [
      { entry_id: "tu_khi_dan", book: "recipes", title: "Tụ Khí Đan" },
      { entry_id: "bach_ho_vuong", book: "beasts", title: "Bạch Hổ Vương" },
      { entry_id: "ngung_khi_thao", book: "herbs", title: "Ngưng Khí Thảo" },
      { entry_id: "h_1", book: "history", title: "Cổ Sử" },
    ]) {
      const eUrl = resolveCodexEntryIcon(entry);
      assert.ok(fs.existsSync(assetDiskPath(eUrl)), `Codex entry icon exists on disk: ${eUrl}`);
    }
    for (const [idx, orig] of ["tan_tu", "tong_mon", "gia_toc", "alchemist", "merchant", "unknown"].entries()) {
      const bUrl = resolveOriginBanner(orig, idx);
      assert.ok(fs.existsSync(assetDiskPath(bUrl)), `Origin banner '${orig}' exists on disk: ${bUrl}`);
    }
  });

  it("excludes fog-masked unknown entries from search across books and never marks suffix-less achievements unlocked", () => {
    const codexRoute = fs.readFileSync(path.join(WIN_DIR, "codex/route.tsx"), "utf8");
    const codexRail = fs.readFileSync(path.join(WIN_DIR, "codex/CodexScrollRail.tsx"), "utf8");
    const codexTabs = fs.readFileSync(path.join(WIN_DIR, "codex/CodexTabs.tsx"), "utf8");

    // A masked entry of any book is unsearchable, so no query can reveal or count it.
    const masked = ["secrets", "history"].map((book) => ({ entry_id: `${book}:x`, book, title: "Hidden Vault", summary: "Hidden Vault", state: "unknown" }));
    assert.deepEqual(entrySearchDocs(masked, "en"), []);
    assert.equal(entrySearchDocs([{ ...masked[0]!, state: "seen" }], "en").length, 1);
    assert.ok(codexRoute.includes('"codex-tab-entries"'));
    assert.ok(codexRoute.includes('"codex-tab-origins"'));
    assert.ok(codexRoute.includes('"codex-tab-lives"'));
    assert.ok(codexRail.includes("data-testid={item.testId ??"));

    // Achievements tab parser handles [unlocked]/[locked] markers and fails closed for suffix-less rows.
    assert.ok(codexTabs.includes('const UNLOCKED_SUFFIX = " [unlocked]";'));
    assert.ok(codexTabs.includes('const LOCKED_SUFFIX = " [locked]";'));
    assert.ok(codexTabs.includes("unlocked: false"));
    assert.ok(codexTabs.includes('data-testid="codex-achievements-count"'));
  });
});

describe("U18 — Succession mode gating, lineage tree & heirloom estate transfer contracts", () => {
  it("blocks continue mode strictly on non-'continue' playthrough modes and resolves realm ring frames", () => {
    assert.equal(doesModeBlockContinue("continue"), false);
    assert.equal(doesModeBlockContinue(null), false);
    assert.equal(doesModeBlockContinue(undefined), false);
    assert.equal(doesModeBlockContinue(""), false);
    assert.equal(doesModeBlockContinue("one_life"), true);
    assert.equal(doesModeBlockContinue("observer"), true);

    for (let r = -1; r <= 6; r += 1) {
      const url = resolveRealmRingFrame(r);
      assert.ok(fs.existsSync(assetDiskPath(url)), `Realm ring frame exists for r=${r}: ${url}`);
    }
    for (const sUrl of [SUCCESSION_SEAL_VERMILION, SUCCESSION_SEAL_JADE, SUCCESSION_MEMORIAL_ICON]) {
      assert.ok(fs.existsSync(assetDiskPath(sUrl)), `Succession seal/icon exists: ${sUrl}`);
    }
    assert.ok(fs.existsSync(assetDiskPath(resolveHeirloomIcon("phi_kiem", "artifact"))));
  });

  it("builds Succession lineage graph separating blood vs su_mon heirs and enforces estate heirloom exclusions", () => {
    const graph = buildSuccessionLineageGraph(
      {
        person_id: "p_anc",
        person_name: "Lâm Phong",
        age: 142,
        peak_realm_index: 2,
        post_death: true,
        sandbox_active: false,
        death_cause: "old_age",
        past_lives_count: 1,
        estate_lt: 1200,
        playthrough_mode: "continue",
        can_detach_observer: true,
        can_retire_peacefully: false,
        karma_total: 5,
        heirs: [
          { person_id: "h_child", name: "Lâm Tiểu Vũ", relation: "Child", realm_index: 0, age: 22, sect_name: "Băng Tâm Các", estate_lt: 500, karma_cost: 0 },
          { person_id: "h_disc", name: "Lý Thanh", relation: "Core Disciple", realm_index: 2, age: 68, sect_name: "Băng Tâm Các", estate_lt: 500, karma_cost: 3 },
        ],
      },
      null,
    );
    assert.equal(graph.nodes.length, 3);
    assert.equal(graph.nodes[0]?.isSubject, true);
    assert.equal(graph.nodes[0]?.roleLabel, "Ancestor");
    assert.equal(graph.nodes[0]?.alive, false);
    assert.equal(graph.nodes[1]?.branch, "blood");
    assert.equal(graph.nodes[2]?.branch, "su_mon");
    assert.deepEqual(graph.edges, [
      { fromId: "p_anc", toId: "h_child", branch: "blood" },
      { fromId: "p_anc", toId: "h_disc", branch: "su_mon" },
    ]);

    // Estate heirloom transfer exclusions matching Rust succession/estate.rs.
    assert.equal(isEstateTransferableHeirloom(makeItem({ reserved: true, is_natal: true }), 1), true);
    assert.equal(isEstateTransferableHeirloom(makeItem({ bound: true }), 1), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ consigned: true }), 1), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ lost: true }), 1), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ planted: true }), 1), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ is_bt: true }), 1), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ kind: "pill", template_id: "truc_co_dan" }), 2), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ kind: "pill", template_id: "hoa_than_dan" }), 4), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ kind: "talisman", template_id: "talisman_pha_canh" }), 2), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ kind: "cong_phap", tier: 3 }), 1), false);
    assert.equal(isEstateTransferableHeirloom(makeItem({ kind: "cong_phap", tier: 2 }), 1), true);
  });
});

describe("U18 — Wiki 13-category deep-links, icons & Rankings / Character Finder contracts", () => {
  it("maps all 13 canonical Wiki tabs, normalizes legacy dao_do deep-links, classifies entries, and resolves disk icons", () => {
    assert.equal(WIKI_TABS.length, 13);
    assert.equal(WIKI_BACKEND_CATEGORIES.length, 13);
    assert.deepEqual(
      new Set(WIKI_TABS.map((t) => t.backendCategory)),
      new Set(WIKI_BACKEND_CATEGORIES),
    );
    for (const tab of WIKI_TABS) {
      assert.ok(fs.existsSync(assetDiskPath(tab.icon)), `Wiki tab '${tab.id}' icon exists on disk: ${tab.icon}`);
    }

    // Legacy prefix normalization & deep-link category routing.
    assert.equal(normalizeWikiSubject("dao_do/node_42"), "dao_node/42");
    assert.equal(normalizeWikiSubject("  term/linh_thach  "), "term/linh_thach");
    assert.equal(wikiSlugLeaf("herb/ngung_khi_thao"), "ngung_khi_thao");
    assert.equal(wikiSlugLeaf("linh_thach"), "linh_thach");

    assert.equal(resolveDeepLinkCategory("herb/ngung_khi_thao"), "item");
    assert.equal(resolveDeepLinkCategory("material/tinh_thiet"), "item");
    assert.equal(resolveDeepLinkCategory("recipe/tu_khi_dan"), "item");
    assert.equal(resolveDeepLinkCategory("dao_do/node_7"), "dao_node");
    assert.equal(resolveDeepLinkCategory("dao_way/am"), "dao_way");
    assert.equal(resolveDeepLinkCategory("term/linh_thach"), "glossary");
    assert.equal(resolveDeepLinkCategory("guides/combat"), "guide");
    assert.equal(resolveDeepLinkCategory("bare_id_without_slash"), null);
    assert.equal(resolveDeepLinkCategory("unknown_prefix/xyz"), null);

    // Strict classification by backend category + exact glossary slug sets (zero body_markup sniffing).
    const mkEntry = (slug: string, category: string, title = "Title") => ({
      slug,
      category,
      title,
      body_markup: "Mentions sword and trait and sect in prose",
    });
    assert.equal(classifyWikiEntry(mkEntry("trait/calm", "trait")), "traits");
    assert.equal(classifyWikiEntry(mkEntry("glossary/hoa", "glossary")), "elements");
    assert.equal(classifyWikiEntry(mkEntry("glossary/dao_lu", "glossary")), "ties");
    assert.equal(classifyWikiEntry(mkEntry("glossary/truc_co", "glossary")), "realms");
    assert.equal(classifyWikiEntry(mkEntry("glossary/phap_bao", "glossary")), "artifacts");
    assert.equal(classifyWikiEntry(mkEntry("glossary/tran_phap", "glossary")), "formations");
    assert.equal(classifyWikiEntry(mkEntry("glossary/linh_thach", "glossary")), "terms");
    assert.equal(classifyWikiEntry(mkEntry("dao_way/am", "dao_way")), "dao_ways");
    assert.equal(classifyWikiEntry(mkEntry("sect/s1", "sect")), "sects");

    // Icon resolution across categories & colourblind element icons exist on disk.
    for (const [entry, cb] of [
      [mkEntry("glossary/linh_thach", "glossary"), false],
      [mkEntry("glossary/hoa", "glossary"), false],
      [mkEntry("glossary/hoa", "glossary"), true],
      [mkEntry("realm/truc_co", "realm"), false],
      [mkEntry("trait/quick_minded", "trait"), false],
      [mkEntry("glossary/su_phu", "glossary"), false],
      [mkEntry("dao_node/10", "dao_node"), false],
      [mkEntry("art/blade_rain", "art"), false],
      [mkEntry("formation/tam_tai", "formation"), false],
      [mkEntry("sect/s1", "sect"), false],
    ] as const) {
      const tabId = classifyWikiEntry(entry);
      const url = resolveWikiEntryIcon(entry, tabId, cb);
      assert.ok(fs.existsSync(assetDiskPath(url)), `Wiki entry icon exists on disk (${entry.slug}, cb=${String(cb)}): ${url}`);
    }
  });

  it("verifies Character Finder 5k pagination, row pruning, and Vietnamese diacritic-folded search", () => {
    // 5,120 cultivators at 500/page -> 11 pages (0..10).
    const loaded = new Set<number>([0, 1, 3]);
    assert.equal(findFirstUnloadedPage(loaded, 5120, 500), 2);
    assert.equal(findFirstUnloadedPage(new Set([0, 1]), 1000, 500), null);
    assert.equal(findFirstUnloadedPage(new Set(), 0, 500), null);
    assert.equal(findFirstUnloadedPage(new Set(), 100, 0), null);

    // Prunes stale rows past total AND empty tail slots inside shortened page.
    const cache = new Map<number, string>([
      [0, "p0"],
      [1, "p1"],
      [2, "stale_tail"],
      [3, "stale_past_total"],
    ]);
    pruneFinderRows(cache, 3, 2, 5);
    assert.deepEqual([...cache.keys()], [0, 1]);

    // Vietnamese diacritic-insensitive query matching on both name & ID.
    assert.equal(matchesFinderQuery("Đỗ Huyền Vũ", "npc_00001", "do huyen vu"), true);
    assert.equal(matchesFinderQuery("Nguyễn Minh Nguyệt", "npc_00002", "minh nguyet"), true);
    assert.equal(matchesFinderQuery("Lâm Thanh Phong", "npc_00099", "npc_00099"), true);
    assert.equal(matchesFinderQuery("Lâm Thanh Phong", "npc_00099", "bang tam"), false);
    assert.equal(matchesFinderQuery("Anyone", "p1", ""), true);
  });

  it("verifies Rankings medal/rank presentation, 6 ladder tabs, Finder world-epoch key, and zero raw #hex", () => {
    const rankingsSrc = fs.readFileSync(path.join(WIN_DIR, "rankings/route.tsx"), "utf8");
    const finderSrc = fs.readFileSync(path.join(WIN_DIR, "character_finder/route.tsx"), "utf8");
    const wikiSrc = fs.readFileSync(path.join(WIN_DIR, "wiki/route.tsx"), "utf8");

    // Rankings: real rank preserved under search, podium medals suppressed when filtered or on sects tab, pagination & zero leaked RankingsView (`RC16-8C-P2-01`).
    assert.ok(rankingsSrc.includes("export function computeRankingRowPresentation("));
    assert.ok(rankingsSrc.includes('const showMedal = !isFiltered && params.ladderTab !== "sects" && displayRank <= 3;'));
    assert.ok(!rankingsSrc.includes('data-testid="rankings-unbacked-notice"'));
    assert.ok(!rankingsSrc.includes("host RankingsView"));
    assert.ok(rankingsSrc.includes('data-testid="rankings-sample-caveat"'));
    assert.ok(rankingsSrc.includes("const PAGE_LIMIT = 500;"));
    for (const medal of [
      "/assets/icons/ui/medal_rank_1_gold.png",
      "/assets/icons/ui/medal_rank_2_silver.png",
      "/assets/icons/ui/medal_rank_3_bronze.png",
    ]) {
      assert.ok(fs.existsSync(assetDiskPath(medal)), `Ranking medal exists on disk: ${medal}`);
    }

    // Finder: monotonic worldResetEpoch key, Watched filter, Alive toggle, O(1) character_detail watched hydration.
    assert.ok(finderSrc.includes("export function buildFinderWorldKey(worldResetEpoch: number)"));
    assert.ok(finderSrc.includes('testId="finder-alive-toggle"') || finderSrc.includes('data-testid="finder-alive-toggle"'));
    assert.ok(finderSrc.includes('data-testid="finder-watched-toggle"'));
    assert.ok(finderSrc.includes('data-testid="btn-finder-load-more"'));
    assert.ok(wikiSrc.includes("resolveDeepLinkCategory("));

    const rawHexRe = /#[0-9a-fA-F]{6}\b/;
    for (const rel of [
      "codex/codex_helpers.ts",
      "codex/CodexTabs.tsx",
      "succession/succession_helpers.ts",
      "succession/succession_logic.ts",
      "wiki/wiki_helpers.ts",
      "character_finder/finder_helpers.ts",
      "rankings/route.tsx",
    ]) {
      const src = fs.readFileSync(path.join(WIN_DIR, rel), "utf8");
      assert.equal(rawHexRe.test(src), false, `${rel} must contain zero raw #hex literals`);
    }
  });
});
