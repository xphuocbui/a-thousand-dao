/**
 * Wave 4B Lane CL-05 Regression & Contract Suite:
 * - T-082: Character Finder server-side sort_by/sort_dir/known_only/location_filter, Clear Filters, People/Places routing
 * - T-082 & T-083: Rankings authoritative subject_rank Jump-to-Me > 500, server SectHegemonyDto, #1 no double-crown,
 *   2-1-3 podium order, Power Δ header, Day-1 empty state, WCAG AA contrast on provisional/subtle rows, Mortal Challenge CTA
 * - T-084: News single-RPC category_counts (0 redundant count RPCs), world/major/watched server params, Observer World-first,
 *   World Legends #99 removal, duplicate Ledger banner removal, lineage routing, localized STAGE_ACTIVE, typed ShellEventBus
 * - T-108: Outliner structured fields (quest pips, alive/attitude/urgent/portrait/status_tag/seasons_left, server route-graph ETAs)
 *   & App.tsx true abode_place_name / sect_seat_tile / ShellEventBus wiring (<= 595 LOC).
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
      for (const ext of [".ts", ".tsx"]) {
        const candidate = path.join(parentDir, specifier.slice(0, -3) + ext);
        if (fs.existsSync(candidate)) return nextResolve(pathToFileURL(candidate).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const raw = fs.readFileSync(filePath, "utf8");
      const out = ts.transpileModule(raw, {
        fileName: filePath,
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const WEB_SRC = path.resolve(HERE, "../src");
const readSrc = (rel: string): string => fs.readFileSync(path.join(WEB_SRC, rel), "utf8");
const noop = () => undefined;

const {
  defaultFinderSortDir,
  hasActiveFinderFilters,
  parseFinderSubject,
} = await import("../src/ui/windows/character_finder/finder_helpers.js");
const { FinderHeader } = await import("../src/ui/windows/character_finder/FinderHeader.js");
const { FinderTableHeader } = await import("../src/ui/windows/character_finder/FinderTableHeader.js");

const {
  computeSubjectPageOffset,
  filterSectHegemonyRows,
  formatChallengeReason,
  isRankingsDayOneEmpty,
  mapServerSectHegemony,
  orderPodiumSlots,
  resolveJumpToMeState,
  resolvePendingJumpStep,
  shouldShowChampionCrownBadge,
} = await import("../src/ui/windows/rankings/rankings_helpers.js");
const {
  RankingsDayOneEmptyState,
  RankingsPodiumStrip,
  RankingsTableHeader,
  SectHegemonyTable,
} = await import("../src/ui/windows/rankings/RankingsPodiumAndTable.js");

const { PRIMARY_NEWS_TABS, orderNewsTabsForMode, resolveNewsUnreadSet } = await import("../src/ui/windows/news/news_helpers.js");
const {
  filterLegendDynasties,
  formatHegemonyRankLabel,
  isValidHegemonyRank,
  resolveLegendLineageTarget,
} = await import("../src/ui/windows/world_legends/world_legends_helpers.js");
const { LegendsArcsTab, formatArcDisplayCopy } = await import("../src/ui/windows/world_legends/LegendsArcsTab.js");
const { LegendsLedgerTab } = await import("../src/ui/windows/world_legends/world_legends_ledger.js");
const { LegendsDynastiesTab } = await import("../src/ui/windows/world_legends/WorldLegendsTabs.js");

const {
  BORDER_SCRUBBER_CHANGED_EVENT,
  SET_MAP_LENS_EVENT,
  ShellEventBus,
} = await import("../src/ui/shell/shell_event_bus.js");

const { RightRailStack } = await import("../src/ui/hud/RightRailStack.js");
const {
  OutlinerPanel,
  formatOutlinerTravelPill,
  resolveOutlinerWindowTarget,
} = await import("../src/ui/outliner/OutlinerPanel.js");
const { resolveOutlinerEntryMeta } = await import("../src/ui/outliner/outliner_helpers.js");

describe("T-082 — Character Finder server-side controls, location_filter routing & Clear Filters", () => {
  it("routes People/Places place IDs into location_filter rather than free-text search", () => {
    assert.deepEqual(parseFinderSubject("l10"), { locationFilter: "l10", initialSearch: "" });
    assert.deepEqual(parseFinderSubject("place:L42"), { locationFilter: "l42", initialSearch: "" });
    assert.deepEqual(parseFinderSubject("location:l7"), { locationFilter: "l7", initialSearch: "" });
    assert.deepEqual(parseFinderSubject("Han Li"), { locationFilter: null, initialSearch: "Han Li" });
    assert.deepEqual(parseFinderSubject("   "), { locationFilter: null, initialSearch: "" });
  });

  it("computes default sort direction and detects active filters including location_filter & knownOnly", () => {
    assert.equal(defaultFinderSortDir("name"), "asc");
    assert.equal(defaultFinderSortDir("rating"), "desc");
    assert.equal(defaultFinderSortDir("realm"), "desc");
    const base = {
      foldedQuery: "", realmFilter: null, sectFilter: "all", traitFilter: "",
      dramaOnly: false, aliveOnly: true, watchedOnly: false, knownOnly: false,
      locationFilter: null, activePreset: null, sortMode: "rating" as const, sortDir: "desc" as const,
    };
    assert.equal(hasActiveFinderFilters(base), false);
    assert.equal(hasActiveFinderFilters({ ...base, locationFilter: "l10" }), true);
    assert.equal(hasActiveFinderFilters({ ...base, knownOnly: true }), true);
    assert.equal(hasActiveFinderFilters({ ...base, sortDir: "asc" }), true);
  });

  it("renders Known Only, Sort Direction, Location Filter chip, Clear Filters & server wire parameters", () => {
    const hdrHtml = renderToStaticMarkup(createElement(FinderHeader, {
      lang: "en",
      searchSlot: null,
      aliveToggleSlot: null,
      watchedToggleSlot: null,
      realmFilter: null,
      onRealmChange: noop,
      sectFilter: "all",
      onSectChange: noop,
      sectOptions: [],
      traitFilter: "",
      onTraitChange: noop,
      dramaOnly: false,
      onToggleDramaOnly: noop,
      knownOnly: true,
      showKnownOnly: true,
      onToggleKnownOnly: noop,
      locationFilter: "l10",
      locationLabel: "Jade Market",
      onClearLocationFilter: noop,
      hasActiveFilters: true,
      onClearFilters: noop,
      sortMode: "realm",
      sortDir: "asc",
      onSortChange: noop,
      onToggleSortDir: noop,
      activePreset: null,
      onSelectPreset: noop,
      rangeStart: 1,
      rangeEnd: 10,
      total: 10,
      loading: false,
      foldedQuery: "",
    }));
    assert.ok(hdrHtml.includes('data-testid="finder-sort-dir-toggle"'));
    assert.ok(hdrHtml.includes('data-testid="finder-known-only-toggle"'));
    assert.ok(hdrHtml.includes('data-testid="finder-location-filter-chip"') && hdrHtml.includes("Jade Market"));
    assert.ok(hdrHtml.includes('data-testid="btn-finder-clear-filters"'));
    assert.ok(hdrHtml.includes('<option value="realm"'));

    const thHtml = renderToStaticMarkup(createElement(FinderTableHeader, {
      lang: "en", compact: false, showIntervene: false, sortMode: "age", sortDir: "asc", onToggleSort: noop,
    }));
    assert.ok(thHtml.includes('data-testid="finder-col-sort-age"') && thHtml.includes("▲"));

    const routeSrc = readSrc("ui/windows/character_finder/route.tsx");
    for (const token of ["sort_by:", "sort_dir:", "known_only:", "location_filter:", "parseFinderSubject", "handleClearFilters"]) {
      assert.ok(routeSrc.includes(token), `character_finder/route.tsx missing ${token}`);
    }
    // RC-W4BCL05-05: extraWatchedRows detail hydration must skip when effectiveKnownOnly is active,
    // while keeping the wave28 regex guard line verbatim.
    assert.match(
      routeSrc,
      /setExtraWatchedRows\(\[\]\);\s+if \(!watchedOnly \|\| effectiveWatchedIds\.size === 0 \|\| dramaOnly\) return undefined;\s+if \(effectiveKnownOnly\) return undefined;/,
    );
    assert.match(
      routeSrc,
      /\[aliveOnly,\s*dramaOnly,\s*effectiveKnownOnly,\s*effectiveWatchedIds,/,
    );
    assert.match(routeSrc, /useEffect\(\(\) => \{\s+setLocationLabel\(null\);/);
    assert.ok(routeSrc.includes('onToggleSortDir={() => { setActivePreset(null); setSortDir'));
  });
});

describe("T-082 & T-083 — Rankings Jump-to-Me > 500, 2-1-3 podium, no #1 double-crown, WCAG AA & Challenge CTA", () => {
  it("computes cross-page offset past rank 500 and maps authoritative server SectHegemonyDto", () => {
    assert.equal(computeSubjectPageOffset(1, 500), 0);
    assert.equal(computeSubjectPageOffset(500, 500), 0);
    assert.equal(computeSubjectPageOffset(501, 500), 500);
    assert.equal(computeSubjectPageOffset(1240, 500), 1000);
    assert.equal(computeSubjectPageOffset(null, 500), null);

    const mapped = mapServerSectHegemony([{
      sect_id: "s1", name: "Thiên Xu", rank: 1, prev_rank: 3, rank_delta: 2,
      sect_kind: "great", tier: "Great", provinces: 14, places: 28, member_count: 140,
      ranked_count: 60, power_score: 4820, treasury_lt: 95000, champions: 2, active_wars: 1,
      leader_id: "p1", leader_name: "Tông Chủ", hq_place_id: "l1", is_player_sect: true,
    }]);
    assert.equal(mapped[0]?.provCount, 14);
    assert.equal(mapped[0]?.totalRating, 4820);
    assert.equal(mapped[0]?.treasuryLt, 95000);
    assert.equal(mapped[0]?.rankDelta, 2);
    assert.equal(mapped[0]?.isPlayerSect, true);
  });

  it("orders podium 2-1-3, suppresses #1 double-crown, labels Power Δ, handles Day-1 empty & WCAG AA", () => {
    const top3 = [
      { rank: 1, person_id: "p1", name: "Alpha", sect_id: "s1", sect_name: "Jade", realm_index: 4, level: 9, rating: 9500, prev_rating: 9400, matches: 12, champion_count: 1 },
      { rank: 2, person_id: "p2", name: "Beta", sect_id: "s2", sect_name: "Iron", realm_index: 4, level: 8, rating: 9100, prev_rating: 9000, matches: 3, provisional: true, champion_count: 0 },
      { rank: 3, person_id: "p3", name: "Gamma", sect_id: "s3", sect_name: "Mist", realm_index: 3, level: 9, rating: 8800, prev_rating: 8850, matches: 9, champion_count: 1 },
    ];
    const ordered = orderPodiumSlots(top3);
    assert.deepEqual(ordered.map((s) => s.rank), [2, 1, 3]);
    assert.equal(shouldShowChampionCrownBadge(1, 1, true), false);
    assert.equal(shouldShowChampionCrownBadge(1, 2, true), true);
    assert.equal(shouldShowChampionCrownBadge(3, 1, true), true);

    const podiumHtml = renderToStaticMarkup(createElement(RankingsPodiumStrip, { rows: top3, lang: "en" }));
    assert.ok(podiumHtml.includes('data-podium-order="2-1-3"'));
    assert.ok(podiumHtml.indexOf("rankings-podium-2") < podiumHtml.indexOf("rankings-podium-1"));
    assert.ok(podiumHtml.indexOf("rankings-podium-1") < podiumHtml.indexOf("rankings-podium-3"));
    assert.equal(podiumHtml.includes("podium-champion-p1"), false, "#1 must not render double-crown for 1 title");
    assert.ok(podiumHtml.includes("podium-champion-p3"), "Non-#1 realm champion keeps crown badge");
    assert.equal(podiumHtml.includes("opacity:0.8"), false, "Provisional podium card must keep full WCAG AA contrast");

    const mortalHdr = renderToStaticMarkup(createElement(RankingsTableHeader, { lang: "en", observerMode: false, showChallengeColumn: true }));
    const obsHdr = renderToStaticMarkup(createElement(RankingsTableHeader, { lang: "en", observerMode: true, showChallengeColumn: false }));
    assert.ok(mortalHdr.includes("Power Δ") && mortalHdr.includes("rankings-col-action-head"));
    assert.ok(obsHdr.includes("Power Δ") && !obsHdr.includes("rankings-col-action-head"));

    assert.equal(isRankingsDayOneEmpty({ total: 0, ratings_season: 0 }, "", null), true);
    assert.equal(isRankingsDayOneEmpty({ total: 0, ratings_season: 4 }, "", null), true);
    assert.equal(isRankingsDayOneEmpty({ total: 10, ratings_season: 4 }, "", null), false);
    const day1Html = renderToStaticMarkup(createElement(RankingsDayOneEmptyState, { lang: "en" }));
    assert.ok(day1Html.includes("rankings-day1-empty-state"));
  });

  it("localizes Challenge for Rank refusal codes and wires Command::ChallengeForRank in Mortal mode only", () => {
    assert.ok(formatChallengeReason("out_of_rank_band", "en").toLowerCase().includes("rank band"));
    assert.ok(formatChallengeReason("hostile_opponent", "vi").includes("quyết đấu"));
    assert.ok(formatChallengeReason("season_spent", "zh_CN").includes("本季"));
    const routeSrc = readSrc("ui/windows/rankings/route.tsx");
    assert.ok(routeSrc.includes('kind: "challenge_for_rank"'));
    assert.ok(routeSrc.includes("btn-ranking-challenge-"));
    assert.ok(routeSrc.includes("can_challenge_for_rank"));
    assert.ok(routeSrc.includes("challenge_reason"));
    assert.ok(routeSrc.includes("data?.subject_rank"));
    assert.ok(routeSrc.includes("data?.sect_hegemony"));
    assert.equal(routeSrc.includes("opacity: prov ?"), false, "Provisional rows must not drop opacity below WCAG AA");
    assert.ok(routeSrc.includes("useSimSession()"), "RC-W4BCL05-04: Rankings must sync observerModeActive via useSimSession()");
    assert.ok(routeSrc.includes("observerQuery.data?.observer_mode ?? observerModeActive"));
  });

  it("RC-W4BCL05-02 & 03: Jump-to-Me works during search, resets search offset, supports row Enter, and filters/hides pager on Sect Hegemony", () => {
    // Active search hiding player (#4998): button must stay enabled with cached unfiltered page offset 4500.
    assert.deepEqual(
      resolveJumpToMeState({
        effectiveSubjectId: "p5001",
        subjectRank: null,
        subjectRow: null,
        searchFold: "han",
        cachedUnfilteredRank: 4998,
        pageLimit: 500,
      }),
      { enabled: true, targetOffset: 4500 },
    );
    // Active search on uncached board: enabled with null targetOffset (deferred until unfiltered page resolves).
    assert.deepEqual(
      resolveJumpToMeState({
        effectiveSubjectId: "p5001",
        subjectRank: null,
        subjectRow: null,
        searchFold: "han",
        cachedUnfilteredRank: undefined,
        pageLimit: 500,
      }),
      { enabled: true, targetOffset: null },
    );
    // Unranked realm tab or Observer mode with no player: stays disabled even during search.
    assert.deepEqual(
      resolveJumpToMeState({
        effectiveSubjectId: "p5001",
        subjectRank: null,
        subjectRow: null,
        searchFold: "han",
        cachedUnfilteredRank: null,
        pageLimit: 500,
      }),
      { enabled: false, targetOffset: null },
    );
    assert.deepEqual(
      resolveJumpToMeState({
        effectiveSubjectId: "",
        subjectRank: null,
        subjectRow: null,
        searchFold: "han",
        cachedUnfilteredRank: undefined,
        pageLimit: 500,
      }),
      { enabled: false, targetOffset: null },
    );

    // Deferred uncached jump must advance offset from 0 -> 4500 instead of stranding on page 0.
    assert.deepEqual(
      resolvePendingJumpStep({
        pendingJumpId: "p5001",
        searchFold: "",
        offset: 0,
        subjectPageOffset: 4500,
        dataOffset: 0,
        loading: false,
        targetRowIndex: -1,
      }),
      { kind: "set_offset", offset: 4500 },
    );
    assert.deepEqual(
      resolvePendingJumpStep({
        pendingJumpId: "p5001",
        searchFold: "",
        offset: 4500,
        subjectPageOffset: 4500,
        dataOffset: 4500,
        loading: false,
        targetRowIndex: 497,
      }),
      { kind: "scroll", index: 497 },
    );
    assert.deepEqual(
      resolvePendingJumpStep({
        pendingJumpId: "p5001",
        searchFold: "han",
        offset: 0,
        subjectPageOffset: null,
        dataOffset: 0,
        loading: false,
        targetRowIndex: -1,
      }),
      { kind: "wait" },
    );

    // RC-W4BCL05-03: Sect Hegemony search filter + empty state row (zero hardcoded '—').
    const sampleSects = [
      { id: "s1", name: "Thiên Xu Tông", rank: 1, prevRank: 1, rankDelta: 0, tier: "Great", provCount: 10, rankedCount: 40, totalRating: 5000, treasuryLt: 10000, champions: 1, activeWars: 0, leaderName: "Lâm Hàn", isPlayerSect: true },
      { id: "s2", name: "Băng Tâm Các", rank: 2, prevRank: 2, rankDelta: 0, tier: "Major", provCount: 4, rankedCount: 20, totalRating: 3000, treasuryLt: 4000, champions: 0, activeWars: 0, leaderName: "Tô Băng", isPlayerSect: false },
    ];
    assert.deepEqual(filterSectHegemonyRows(sampleSects, "thien xu").map((s) => s.id), ["s1"]);
    assert.deepEqual(filterSectHegemonyRows(sampleSects, "to bang").map((s) => s.id), ["s2"]);
    assert.deepEqual(filterSectHegemonyRows(sampleSects, "zzz"), []);
    const emptySectHtml = renderToStaticMarkup(createElement(SectHegemonyTable, { sects: [], lang: "en", observerMode: false }));
    assert.ok(emptySectHtml.includes('data-testid="sect-hegemony-empty"'));
    assert.equal(emptySectHtml.includes(">—<"), false);

    const routeSrc = readSrc("ui/windows/rankings/route.tsx");
    assert.ok(routeSrc.includes("resolveJumpToMeState("));
    assert.ok(routeSrc.includes("resolvePendingJumpStep("));
    assert.ok(routeSrc.includes("filterSectHegemonyRows("));
    assert.ok(routeSrc.includes('ladderTab !== "sects" && data !== null'));
    assert.ok(routeSrc.includes('const wireQuery = ladderTab === "power" && searchFold.length > 0 ? searchFold : null;'));
    assert.ok(routeSrc.includes("setSearchFold(folded); setOffset(0); setPendingJumpId(null);"));
    assert.ok(routeSrc.includes('ev.target === ev.currentTarget && ev.key === "Enter"'));
  });
});

describe("T-084 — News single-RPC counts, World Legends fixes & typed ShellEventBus", () => {
  it("uses single-RPC category_counts, wires world/major/watched server params, and orders World first in Observer", () => {
    const worldTab = PRIMARY_NEWS_TABS.find((t) => t.id === "world");
    assert.equal(worldTab?.queryCategory, "world");
    const mortalOrder = orderNewsTabsForMode(PRIMARY_NEWS_TABS, false, false).map((t) => t.id);
    const observerOrder = orderNewsTabsForMode(PRIMARY_NEWS_TABS, true, false).map((t) => t.id);
    assert.equal(mortalOrder[0], "all");
    assert.equal(observerOrder[0], "world");

    const newsSrc = readSrc("ui/windows/news/route.tsx");
    assert.equal(newsSrc.includes("news_count:"), false, "4 redundant news count RPCs must be deleted");
    assert.ok(newsSrc.includes("category_counts"));
    assert.ok(newsSrc.includes("major_only:"));
    assert.ok(newsSrc.includes("watched_only:"));
    assert.ok(newsSrc.includes("news-filter-major") && newsSrc.includes("news-filter-watched"));
    // RC-W4BCL05-04: News syncs observerModeActive synchronously and respects authoritative empty unread_ids: [].
    assert.ok(newsSrc.includes("useSimSession()"));
    assert.ok(newsSrc.includes('observerModeActive ? "world" : "all"'));
    assert.ok(newsSrc.includes("observerQuery.data?.observer_mode ?? observerModeActive"));
    assert.equal(
      resolveNewsUnreadSet([], new Set(["e1"]), true, [{ id: "e1" }, { id: "e2" }]).size,
      0,
      "Authoritative empty server unread_ids: [] must yield 0 NEW badges",
    );
    assert.deepEqual(
      Array.from(resolveNewsUnreadSet(["e3"], new Set(["e1"]), true, [{ id: "e2" }, { id: "e3" }])),
      ["e3"],
    );
    assert.deepEqual(
      Array.from(resolveNewsUnreadSet(undefined, new Set(["e1"]), true, [{ id: "e1" }, { id: "e2" }])),
      ["e2"],
    );
  });

  it("removes #99 sentinel, duplicate Ledger banner, fixes lineage routing & localizes STAGE_ACTIVE", () => {
    assert.equal(isValidHegemonyRank(1), true);
    assert.equal(isValidHegemonyRank(0), false);
    assert.equal(isValidHegemonyRank(99), false);
    assert.equal(formatHegemonyRankLabel(99), "—");
    assert.equal(formatHegemonyRankLabel(0), "—");
    assert.equal(formatHegemonyRankLabel(2), "#2");

    const sorted = filterLegendDynasties([
      { sect_id: "s_fallen", name: "Ashen Hall", hegemony_rank: 0, status: "fallen", member_count: 0, alignment: "neutral" },
      { sect_id: "s_sent", name: "Legacy 99", hegemony_rank: 99, status: "fallen", member_count: 0, alignment: "neutral" },
      { sect_id: "s_top", name: "Jade Peak", hegemony_rank: 1, status: "active", member_count: 90, alignment: "righteous" },
    ], "all", "", "newest");
    assert.equal(sorted[0]?.sect_id, "s_top");

    const dynHtml = renderToStaticMarkup(createElement(LegendsDynastiesTab, {
      data: {
        year: 1200, active_sect_count: 1, fallen_sect_count: 1, eras: [], legends: [], legends_total: 0,
        fallen_legends_total: 0, wars: [], relics: [],
        great_powers: sorted,
      },
      lang: "en",
      manifest: null,
    }));
    assert.equal(dynHtml.includes("#99"), false);
    assert.equal(dynHtml.includes("#0"), false);

    assert.deepEqual(resolveLegendLineageTarget({ id: "p42", name: "Sword Ancestor" }), { kind: "character", targetId: "p42" });
    assert.deepEqual(resolveLegendLineageTarget({ id: "person:p7", name: "Old Sage" }), { kind: "character", targetId: "p7" });
    assert.deepEqual(
      resolveLegendLineageTarget(
        { id: "lin_01", name: "Lâm Thanh" },
        { legends: [{ person_id: "p88", name: "Lâm Thanh", realm_index: 4, death_year: 1120, epitaph: "Fallen Sage" }], great_powers: [] },
      ),
      { kind: "character", targetId: "p88" },
    );
    assert.deepEqual(
      resolveLegendLineageTarget({ id: "lin_unmatched", name: "Azure Sword Lineage" }, { legends: [], great_powers: [] }),
      { kind: "character_finder", targetId: "Azure Sword Lineage" },
    );

    const ledgerHtml = renderToStaticMarkup(createElement(LegendsLedgerTab, {
      data: {
        year: 1200, active_sect_count: 1, fallen_sect_count: 2,
        hegemon_id: "s0", hegemony_ratio: 2.0,
        eras: [{ era_id: "e1", name: "Golden Peace", start_year: 1100, end_year: null, summary: "Calm." }],
        great_powers: [
          { sect_id: "s0", name: "Cloud Gate", hegemony_rank: 1, status: "active", member_count: 100, alignment: "righteous", power_score: 2000 },
          { sect_id: "s1", name: "Jade", hegemony_rank: 0, status: "fallen", member_count: 0, alignment: "neutral", power_score: 0 },
          { sect_id: "s2", name: "Legacy 99", hegemony_rank: 99, status: "fallen", member_count: 0, alignment: "neutral", power_score: 0 },
        ],
        legends: [], legends_total: 0, fallen_legends_total: 0, wars: [], relics: [],
        top_lineages: [{ id: "lin_01", name: "Azure Sword Lineage", renown: 500 }],
      },
      lang: "en",
    }));
    assert.equal(ledgerHtml.includes("height:76px"), false, "Ledger tab must not render a duplicate 76px painted banner");
    assert.equal(ledgerHtml.includes(">99<"), false);
    assert.ok(ledgerHtml.includes("Fallen"), "RC-W4BCL05-06: Fallen Great Power must render Fallen standing");
    assert.equal(ledgerHtml.includes(">Rival<"), false, "RC-W4BCL05-06: Fallen Great Power (rank 0) must never be mislabeled Rival");
    assert.ok(ledgerHtml.includes('data-target-kind="character_finder"'));

    assert.equal(formatArcDisplayCopy("Lead · STAGE_ACTIVE", "en"), "Lead · Active");
    assert.equal(formatArcDisplayCopy("STAGE_ACTIVE", "vi"), "Đang diễn ra");
    assert.equal(formatArcDisplayCopy("STAGE_ACTIVE", "zh_CN"), "进行中");
    // RC-W4BCL05-06: case-sensitive token scrubber must preserve lowercase English prose words.
    assert.equal(
      formatArcDisplayCopy("Dispute resolved after elders seeded rumors · STAGE_ACTIVE", "en"),
      "Dispute resolved after elders seeded rumors · Active",
    );
    const arcsHtml = renderToStaticMarkup(createElement(LegendsArcsTab, {
      lang: "en",
      legendsArcs: [{ id: "a9", name: "Relic Hunt", subtitle: "Lâm · Stage 2 · STAGE_ACTIVE", star_level: 2, family: "relic", stage: 2 }],
    }));
    assert.equal(arcsHtml.includes("STAGE_ACTIVE"), false, "Raw STAGE_ACTIVE token must never leak to rendered UI");
    assert.ok(arcsHtml.includes("Active"));
  });

  it("wires ShellEventBus typed emit/subscribe with bidirectional CustomEvent window bridge and WeakSet zero-double-fire", () => {
    const bus = new ShellEventBus();
    const prevWindow = globalThis.window;
    const prevCustomEvent = globalThis.CustomEvent;
    const mockTarget = new EventTarget();
    class ShimCustomEvent<T = unknown> extends Event {
      readonly detail: T;
      constructor(type: string, init?: CustomEventInit<T>) {
        super(type);
        this.detail = init?.detail as T;
      }
    }
    try {
      Object.defineProperty(globalThis, "window", { value: mockTarget, configurable: true, writable: true });
      Object.defineProperty(globalThis, "CustomEvent", { value: ShimCustomEvent, configurable: true, writable: true });

      const busLens: string[] = [];
      const legacyWinLens: string[] = [];
      const busScrub: Array<readonly [number, number]> = [];
      const onLegacyWinLens: EventListener = (ev) => {
        legacyWinLens.push((ev as CustomEvent<{ lens: string }>).detail.lens);
      };
      mockTarget.addEventListener(SET_MAP_LENS_EVENT, onLegacyWinLens);

      const offLens = bus.on(SET_MAP_LENS_EVENT, (d) => busLens.push(d.lens));
      const offScrub = bus.on(BORDER_SCRUBBER_CHANGED_EVENT, (d) => busScrub.push([d.year, d.season]));

      // Bus emit -> bus listener receives ONCE (WeakSet blocks bridge echo) AND legacy window listener receives ONCE.
      bus.emit(SET_MAP_LENS_EVENT, { lens: "diplomatic_war" });
      assert.deepEqual(busLens, ["diplomatic_war"]);
      assert.deepEqual(legacyWinLens, ["diplomatic_war"]);

      // Legacy window dispatch -> bridges into bus listener ONCE; invalid payloads are ignored.
      mockTarget.dispatchEvent(new ShimCustomEvent(BORDER_SCRUBBER_CHANGED_EVENT, { detail: { year: 1150, season: 2 } }));
      mockTarget.dispatchEvent(new ShimCustomEvent(BORDER_SCRUBBER_CHANGED_EVENT, { detail: { year: "bad" } }));
      assert.deepEqual(busScrub, [[1150, 2]]);

      // Unsubscribing last listener tears down window bridge.
      offLens();
      offScrub();
      mockTarget.dispatchEvent(new ShimCustomEvent(SET_MAP_LENS_EVENT, { detail: { lens: "qi_density" } }));
      mockTarget.dispatchEvent(new ShimCustomEvent(BORDER_SCRUBBER_CHANGED_EVENT, { detail: { year: 1190, season: 1 } }));
      assert.deepEqual(busLens, ["diplomatic_war"]);
      assert.deepEqual(busScrub, [[1150, 2]]);
      mockTarget.removeEventListener(SET_MAP_LENS_EVENT, onLegacyWinLens);
    } finally {
      bus.clear();
      if (prevWindow === undefined) {
        delete (globalThis as { window?: unknown }).window;
      } else {
        Object.defineProperty(globalThis, "window", { value: prevWindow, configurable: true, writable: true });
      }
      if (prevCustomEvent === undefined) {
        delete (globalThis as { CustomEvent?: unknown }).CustomEvent;
      } else {
        Object.defineProperty(globalThis, "CustomEvent", { value: prevCustomEvent, configurable: true, writable: true });
      }
    }

    assert.ok(readSrc("ui/windows/news/NewsRowCard.tsx").includes("emitSetMapLens"));
    assert.ok(readSrc("ui/windows/world_legends/world_legends_helpers.ts").includes("shell_event_bus"));
    assert.ok(readSrc("App.tsx").includes("bindShellMapEvents"));
  });
});

describe("T-108 — Outliner structured fields, route-graph ETAs & App.tsx true abode/sect wiring", () => {
  it("prefers authoritative server route-graph eta_seasons over Euclidean fallback", () => {
    const serverHere = formatOutlinerTravelPill([0, 0], [99, 99], (e) => e, 0);
    assert.equal(serverHere.isHere, true);
    assert.equal(serverHere.label, "here");
    assert.equal(serverHere.fromServer, true);

    const serverRoute = formatOutlinerTravelPill([0, 0], [10, 10], (e) => e, 2.5);
    assert.equal(serverRoute.isHere, false);
    assert.equal(serverRoute.label, "2.5s");
    assert.equal(serverRoute.fromServer, true);

    assert.deepEqual(resolveOutlinerWindowTarget({ kind: "work", pin_id: "works:s1", place_id: null }), { kind: "sect", subject: "s1" });
    assert.deepEqual(resolveOutlinerWindowTarget({ kind: "work", pin_id: "gp:1", place_id: "l12" }), { kind: "places_panel", subject: "l12" });
    assert.deepEqual(resolveOutlinerWindowTarget({ kind: "beast", pin_id: "beast:p99", place_id: null }), { kind: "beasts", subject: "p99" });
  });

  it("renders real quest & beast pips, structured alive/attitude/urgent/portrait/status_tag, works & reactive RightRailStack server ETAs", () => {
    const items = [
      { pin_id: "q1", kind: "quest", title: "Escort Jade", subtitle: "active", tile: [20, 20] as [number, number], stage: 1, stage_count: 4, seasons_left: 2, urgent: true, eta_seasons: 1.5 },
      { pin_id: "p9", kind: "person", title: "Elder Wu", subtitle: "Lv. 8", tile: [12, 14] as [number, number], alive: false, attitude: -60, urgent: true, portrait_path: "assets/art/portraits/sample.png", eta_seasons: 3.0, status_tag: "dead" },
      { pin_id: "p10", kind: "person", title: "Daoist Lin", subtitle: "Lv. 6", tile: [10, 10] as [number, number], alive: true, attitude: 45, urgent: false, eta_seasons: 0 },
      { pin_id: "beast:p77", kind: "beast", title: "Azure Fox", subtitle: "fox · Loyalty 15", tile: [10, 10] as [number, number], stage: 0, stage_count: 4, alive: true, attitude: 15, urgent: true, status_tag: "injured", seasons_left: 2 },
      { pin_id: "gp:l5", kind: "work", title: "Grand Furnace", subtitle: "Stage 2/3", tile: [30, 40] as [number, number], stage: 2, stage_count: 3, seasons_left: 4, urgent: true, status_tag: "damaged", eta_seasons: 2.0, place_id: "l5" },
    ];
    const qMeta = resolveOutlinerEntryMeta(items[0]!, "quests", (e) => e);
    assert.deepEqual(qMeta.pips, { filled: 2, total: 4 });
    assert.equal(qMeta.isUrgent, true);
    // RC-W4BCL05-07: 0-based spirit beast stages (0..=3 over 4) map to 1/4..4/4 pips; Great Projects remain 0-based.
    assert.deepEqual(resolveOutlinerEntryMeta(items[3]!, "companions", (e) => e).pips, { filled: 1, total: 4 });
    assert.deepEqual(
      resolveOutlinerEntryMeta({ ...items[3]!, stage: 3, stage_count: 4 }, "companions", (e) => e).pips,
      { filled: 4, total: 4 },
    );
    assert.deepEqual(resolveOutlinerEntryMeta(items[4]!, "works", (e) => e).pips, { filled: 2, total: 3 });

    // RC-W4BCL05-01: Render through RightRailStack (not OutlinerPanel directly) so prop-drilling is verified end-to-end.
    const railHtml = renderToStaticMarkup(createElement(RightRailStack, {
      open: true,
      worldLoaded: true,
      observerMode: false,
      locale: "en",
      newPlayerHints: false,
      firstStepsDismissed: true,
      firstStepsDone: [],
      items,
      pinnedIds: items.map((i) => i.pin_id),
      abodeTile: [10, 10],
      playerTile: [52, 10],
      homePlaceName: "Cloud Cavern",
      abodeEtaSeasons: 2.4,
      sectId: "s1",
      sectSeatName: "Jade Peak HQ",
      sectSeatTile: [94, 10],
      sectSeatEtaSeasons: 5.7,
      selectedProvinceId: 0,
      selectedProvinceName: "",
      busy: false,
      onActivateFirstStep: noop,
      onDismissFirstSteps: noop,
      onAddPin: noop,
      onRemovePin: noop,
      onJumpTile: noop,
      onOpenWindow: noop,
      onHoverPin: noop,
      onLeavePin: noop,
      onCloseOutliner: noop,
    }));
    assert.ok(railHtml.includes('data-testid="outliner-quest-pips-q1"') && railHtml.includes('data-stage-filled="2"') && railHtml.includes('data-stage-total="4"'));
    assert.ok(railHtml.includes('data-testid="outliner-quest-urgent-q1"') && railHtml.includes('data-testid="outliner-seasons-left-q1"'));
    assert.ok(railHtml.includes("† Elder Wu") && railHtml.includes('data-attitude-tone="hostile"') && railHtml.includes("/assets/art/portraits/sample.png"));
    assert.ok(railHtml.includes('data-attitude-tone="friendly"'));
    assert.ok(railHtml.includes('data-testid="outliner-status-beast:p77"') && railHtml.includes("Injured"));
    assert.ok(railHtml.includes('data-testid="outliner-section-works"') && railHtml.includes('data-testid="outliner-status-gp:l5"') && railHtml.includes("Damaged"));
    assert.ok(
      railHtml.includes('data-testid="outliner-home-travel" data-eta-source="server">2.4s<'),
      "RightRailStack must forward abodeEtaSeasons as reactive server ETA (not Euclidean 1.0s fallback)",
    );
    assert.ok(
      railHtml.includes('data-testid="outliner-sect-travel" data-eta-source="server">5.7s<'),
      "RightRailStack must forward sectSeatEtaSeasons as reactive server ETA (not Euclidean 1.0s fallback)",
    );

    const hereHtml = renderToStaticMarkup(createElement(OutlinerPanel, {
      open: true,
      items: [],
      pinnedIds: [],
      abodeTile: [10, 10],
      playerTile: [10, 10],
      homePlaceName: "Cloud Cavern",
      abodeEtaSeasons: 0,
      selectedProvinceId: 0,
      selectedProvinceName: "",
      busy: false,
      onAddPin: noop,
      onRemovePin: noop,
      onJumpTile: noop,
      onOpenWindow: noop,
      onHoverPin: noop,
      onLeavePin: noop,
      onClose: noop,
    }));
    assert.ok(
      hereHtml.includes('data-testid="outliner-home-here" data-eta-source="server"'),
      "outliner-home-here must expose data-eta-source='server' when backed by server ETA",
    );

    const appSrc = readSrc("App.tsx");
    assert.ok(appSrc.includes("mapSnapshot?.abode_place_name"));
    assert.ok(appSrc.includes("mapSnapshot?.sect_seat_tile"));
    assert.ok(appSrc.includes("mapSnapshot?.abode_eta_seasons"));
    assert.ok(appSrc.includes("mapSnapshot?.sect_seat_eta_seasons"));
    assert.equal(appSrc.includes("syncOutlinerAnchorEtas"), false, "Non-reactive syncOutlinerAnchorEtas singleton must be removed");
    assert.ok(appSrc.split("\n").length <= 595, `App.tsx must stay <= 595 LOC (got ${appSrc.split("\n").length})`);
  });
});

describe("Wave 4B CL-05 — Static hygiene across all modified and new files", () => {
  it("enforces LOC caps, pure LF (0 CR), zero unsafe casts, and zero raw color literals", () => {
    const files: readonly { readonly rel: string; readonly cap: number }[] = [
      { rel: "ui/windows/character_finder/finder_helpers.ts", cap: 550 },
      { rel: "ui/windows/character_finder/FinderHeader.tsx", cap: 550 },
      { rel: "ui/windows/character_finder/FinderTableHeader.tsx", cap: 550 },
      { rel: "ui/windows/character_finder/route.tsx", cap: 550 },
      { rel: "ui/windows/rankings/rankings_helpers.ts", cap: 600 },
      { rel: "ui/windows/rankings/RankingsPodiumAndTable.tsx", cap: 600 },
      { rel: "ui/windows/rankings/route.tsx", cap: 600 },
      { rel: "ui/windows/news/news_helpers.ts", cap: 600 },
      { rel: "ui/windows/news/NewsRowCard.tsx", cap: 600 },
      { rel: "ui/windows/news/route.tsx", cap: 600 },
      { rel: "ui/windows/world_legends/world_legends_helpers.ts", cap: 600 },
      { rel: "ui/windows/world_legends/WorldLegendsTabs.tsx", cap: 600 },
      { rel: "ui/windows/world_legends/LegendsArcsTab.tsx", cap: 600 },
      { rel: "ui/windows/world_legends/world_legends_ledger.tsx", cap: 600 },
      { rel: "ui/outliner/outliner_helpers.ts", cap: 550 },
      { rel: "ui/outliner/OutlinerPanel.tsx", cap: 550 },
      { rel: "ui/hud/RightRailStack.tsx", cap: 550 },
      { rel: "ui/shell/shell_event_bus.ts", cap: 550 },
      { rel: "App.tsx", cap: 595 },
    ];
    const colorRe = /#[0-9a-fA-F]{3,8}\b|\brgba?\s*\(|\bhsla?\s*\(/;
    for (const { rel, cap } of files) {
      const raw = readSrc(rel);
      const loc = raw.split("\n").length;
      assert.ok(loc <= cap, `${rel} exceeds ${cap} LOC (${loc})`);
      assert.equal(raw.includes("\r"), false, `${rel} contains CR byte`);
      assert.equal(/\bas\s+any\b/.test(raw), false, `${rel} contains 'as any'`);
      assert.equal(/\bas\s+unknown\s+as\b/.test(raw), false, `${rel} contains 'as unknown as'`);
      assert.equal(/@ts-(?:ignore|expect-error|nocheck)/.test(raw), false, `${rel} contains @ts- directive`);
      assert.equal(colorRe.test(raw), false, `${rel} contains raw color literal`);
    }
  });
});
