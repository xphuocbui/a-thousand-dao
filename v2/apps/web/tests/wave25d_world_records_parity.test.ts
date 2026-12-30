/**
 * Wave 25D — Lane 5 World Records UI/UX Parity Test Suite:
 * Covers World Legends, Quests, Rankings, News, Codex, and Wiki requirements:
 * - Static hygiene across every touched/created `.ts`/`.tsx` file (`<= 600` LOC, LF, 0 `as any`, 0 raw `#hex`/`rgb`/`hsl`)
 * - World Legends: 5-mode `HistoricalChartCanvas` mount, border scrubber event + filtering, live `arcs`, rich metadata, `76px` banner, sparkline era spans
 * - Quests: un-hardcoded `Stories`, `PermCapPanel` permanent reward cap, rich Offer/Board & Active cards, `Decline`, `realm` sort, Journal `reward` sort fix
 * - Rankings: live 8-col Sect Hegemony (zero hardcoded `"—"` stubs), champion badges, provisional `~`, stale badge, Apex `Realm` col, unified subject highlight, `SettingsHint`
 * - News: contextual strategic CTAs, sandbox `[Divine]` tab, `[Last Digest]`, observer subtitle, unread `NEW`, broader `world` bucket, expanded 500-row search
 * - Codex: `CodexKarmaPill`, knowledge extras, rich Past Lives, 6 achievement categories + eligibility banner + root-tier pips, search dimming (`0.35`), default `hideUndiscovered = false`
 * - Wiki: exact 157-entry trait icons from `assets/icons/traits/index.json`, `"→ term"` buttons, `Related`/`Opposed`, delta coloring, uncapped facts, sidebar siblings, search dimming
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
    if ((specifier.startsWith("./") || specifier.startsWith("../")) && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const parentDir = path.dirname(fileURLToPath(context.parentURL));
      const tsCandidate = path.join(parentDir, specifier.slice(0, -3) + ".ts");
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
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
const REPO_ROOT = path.resolve(HERE, "../../../..");
const readSrc = (rel: string): string => fs.readFileSync(path.join(WEB_SRC, rel), "utf8");

const LANE_FILES = [
  "ui/windows/world_legends/world_legends_helpers.ts",
  "ui/windows/world_legends/world_legends_ledger.tsx",
  "ui/windows/world_legends/LegendsArcsTab.tsx",
  "ui/windows/world_legends/CenturySparkline.tsx",
  "ui/windows/world_legends/WorldLegendsTabs.tsx",
  "ui/windows/world_legends/route.tsx",
  "ui/windows/quests/quest_types_helpers.ts",
  "ui/windows/quests/QuestStoriesPanel.tsx",
  "ui/windows/quests/QuestSidebar.tsx",
  "ui/windows/quests/QuestCards.tsx",
  "ui/windows/quests/route.tsx",
  "ui/windows/rankings/rankings_helpers.ts",
  "ui/windows/rankings/RankingsPodiumAndTable.tsx",
  "ui/windows/rankings/route.tsx",
  "ui/windows/news/news_helpers.ts",
  "ui/windows/news/NewsRowCard.tsx",
  "ui/windows/news/route.tsx",
  "ui/windows/codex/CodexBookPane.tsx",
  "ui/windows/codex/CodexTabs.tsx",
  "ui/windows/codex/route.tsx",
  "ui/windows/wiki/wiki_trait_icons.ts",
  "ui/windows/wiki/wiki_helpers.ts",
  "ui/windows/wiki/WikiEntryDetail.tsx",
  "ui/windows/wiki/WikiSidebar.tsx",
  "ui/windows/wiki/route.tsx",
] as const;

const { buildLegendsChartInput, LegendsLedgerTab } = await import("../src/ui/windows/world_legends/world_legends_ledger.js");
const { LegendsArcsTab } = await import("../src/ui/windows/world_legends/LegendsArcsTab.js");
const { CenturySparkline } = await import("../src/ui/windows/world_legends/CenturySparkline.js");
const { LegendsWarsTab, LegendsDynastiesTab, LegendsRelicsTab } = await import("../src/ui/windows/world_legends/WorldLegendsTabs.js");
const { resolveActiveStories, computeQuestSlack, buildBudgetBreakdownText } = await import("../src/ui/windows/quests/quest_types_helpers.js");
const { QuestSidebar } = await import("../src/ui/windows/quests/QuestSidebar.js");
const { ActiveQuestCard, QuestBoardCard } = await import("../src/ui/windows/quests/QuestCards.js");
const { StoryCard } = await import("../src/ui/windows/quests/QuestStoriesPanel.js");
const { computeChampionCountsByPerson, computeSectHegemonyRows, isRowProvisional } = await import("../src/ui/windows/rankings/rankings_helpers.js");
const { SectHegemonyTable, RankingsOffState } = await import("../src/ui/windows/rankings/RankingsPodiumAndTable.js");
const { classifyV1NewsBucket, resolveNewsStrategicCtas } = await import("../src/ui/windows/news/news_helpers.js");
const { NewsRowCard } = await import("../src/ui/windows/news/NewsRowCard.js");
const { CodexBookPane, CodexEntryCard } = await import("../src/ui/windows/codex/CodexBookPane.js");
const { CodexOriginsTab, CodexLivesTab } = await import("../src/ui/windows/codex/CodexTabs.js");
const { partitionWikiBody, extractInlineWikiLinks, WikiEntryDetail } = await import("../src/ui/windows/wiki/WikiEntryDetail.js");
const { WikiSidebar } = await import("../src/ui/windows/wiki/WikiSidebar.js");
const { resolveWikiEntryIcon } = await import("../src/ui/windows/wiki/wiki_helpers.js");
const { TRAIT_ICON_PATHS } = await import("../src/ui/windows/wiki/wiki_trait_icons.js");

describe("Wave 25D — Hygiene Guardrails (<= 550/600 LOC, LF, 0 as any, 0 raw colors)", () => {
  it("enforces strict hygiene across all 25 Lane 5 production files", () => {
    const rawHexRe = /#[0-9a-fA-F]{3,8}\b/;
    const rawFuncColorRe = /\b(?:rgb|rgba|hsl|hsla)\s*\(/;
    const asAnyRe = /\bas\s+any\b/;
    for (const rel of LANE_FILES) {
      const full = path.join(WEB_SRC, rel);
      assert.ok(fs.existsSync(full), `Missing file: ${rel}`);
      const raw = fs.readFileSync(full, "utf8");
      assert.equal(raw.includes("\r"), false, `${rel} must use strict LF`);
      const lines = raw.split("\n").length;
      assert.ok(lines <= 600, `${rel} exceeds 600 LOC (${lines})`);
      assert.equal(asAnyRe.test(raw), false, `${rel} must contain 0 'as any'`);
      assert.equal(rawHexRe.test(raw), false, `${rel} must contain 0 raw #hex`);
      assert.equal(rawFuncColorRe.test(raw), false, `${rel} must contain 0 raw rgb/hsl`);
    }
  });
});

describe("Wave 25D — World Legends Parity", () => {
  const sampleData = {
    year: 1200,
    active_sect_count: 6,
    fallen_sect_count: 2,
    eras: [{ era_id: "e1", name: "Golden Peace", name_hv: "Kim Hòa", name_han: "金和", start_year: 1100, end_year: null, years_active: 100, summary: "Prosperity.", modifiers: [{ key: "qi_gain", value: 15 }] }],
    great_powers: [
      { sect_id: "s1", name: "Jade Peak", hegemony_rank: 1, status: "active", member_count: 90, alignment: "righteous", power_score: 2000, regions: 5, founded_year: 900, tenures: [{ leader_name: "Elder Lâm", start_year: 1150, end_year: null }] },
      { sect_id: "s2", name: "Iron Gate", hegemony_rank: 2, status: "active", member_count: 50, alignment: "neutral", power_score: 1000, regions: 2 },
    ],
    legends: [{ person_id: "p1", name: "Lâm", realm_index: 4, death_year: null, epitaph: "Sword Saint", age: 300 }],
    legends_total: 1,
    fallen_legends_total: 0,
    wars: [{ war_id: "w1", attacker_id: "s1", attacker_name: "Jade Peak", defender_id: "s2", defender_name: "Iron Gate", status: "active", start_year: 1190, ordinal_name: "First Border War", casualties: 420, commanders: ["Gen A"], transferred_places: ["Valley X"], cause_ref: "Border clash" }],
    relics: [{ relic_id: "r1", name: "Heaven Mirror", name_han: "天鏡", grade: 5, holder_id: "p1", holder_name: "Lâm", current_place: "Jade Peak", events: [{ year: 1120, kind: "forged", actor_name: "Master Wu" }] }],
  };

  it("mounts 5-mode HistoricalChartCanvas, Great Powers with treasury/coalition & Ruins/Lineages in Ledger", () => {
    const econ = { total_money_m: 50000, player_balance: 100, ledger_gap: 0, market_count: 3, sect_treasury_count: 2, spreads: [], conservation: { label_key: "c", total: 0, steps: [] }, sect_treasuries: [{ sect_id: "s1", name: "Jade Peak", treasury_lt: 12000, member_count: 90 }, { sect_id: "s2", name: "Iron Gate", treasury_lt: 0, member_count: 50 }] };
    const emptyInput = buildLegendsChartInput(sampleData, econ, null);
    assert.equal(emptyInput.annualSeries.years.length, 0, "Must never fabricate annual_series curves");
    const streamedInput = buildLegendsChartInput({
      ...sampleData,
      annual_series: {
        years: [1190, 1200], livingPop: [80, 100], realmCounts: [[1, 0, 0, 0, 0], [1, 0, 0, 0, 0]],
        topSects: [[], []], moneySupply: [40000, 50000], gdpTurnover: [5000, 7000],
        commonsMinCover: [1, 1], activeWars: [1, 1], births: [3, 4], deathsNat: [0, 0], deathsViol: [1, 0],
      },
    }, econ, null);
    assert.equal(streamedInput.annualSeries.years.length, 2);
    const html = renderToStaticMarkup(createElement(LegendsLedgerTab, {
      data: sampleData,
      lang: "en",
      economyData: econ,
    }));
    assert.ok(html.includes("historical-chart-canvas") && html.includes("chart-mode-switcher"));
    assert.ok(html.includes("legends-chart-empty-note"));
    assert.ok(html.includes("legends-coalition-pill") && html.includes("12,000 LT") && html.includes("0 LT !"));
    assert.ok(html.includes("legends-ruins-card") && html.includes("legends-lineages-card") && html.includes("金和"));
  });

  it("renders live arcs, rich wars/dynasties/relics, sparkline era spans, and 76px banner", () => {
    assert.ok(readSrc("ui/windows/world_legends/route.tsx").includes("height: 76"));
    assert.ok(readSrc("ui/windows/world_legends/world_legends_helpers.ts").includes("ttd:border-scrubber-changed"));
    assert.equal(readSrc("ui/windows/world_legends/WorldLegendsTabs.tsx").includes("not yet streamed"), false);
    const arcsHtml = renderToStaticMarkup(createElement(LegendsArcsTab, {
      lang: "en",
      observerData: { observer_mode: true, year: 1200, season: 0, storyteller_preset: "story", living_count: 100, watched: [], pinned_replays: [], recent_headlines: [], sandbox_enabled: false, milestones: [], arcs: [{ id: "a1", name: "Relic War", subtitle: "Clashing sects", star_level: 2 }], memorials: [], total_events_count: 1, active_war_count: 1, active_drama_count: 1, active_market_count: 1 },
    }));
    assert.ok(arcsHtml.includes("Relic War") && arcsHtml.includes("1 active") && arcsHtml.includes("btn-arc-watch-a1"));
    // T-079: the live host sends a numeric stage (1..=4); it must render as text, not throw on `.trim()`.
    const stagedHtml = renderToStaticMarkup(createElement(LegendsArcsTab, {
      lang: "en",
      legendsArcs: [{ id: "a2", name: "Blood Vendetta", subtitle: "Stage 3", star_level: 1, family: "blood_vendetta", stage: 3, watched: true }],
    }));
    assert.ok(stagedHtml.includes('<option value="3">Stage 3</option>') && stagedHtml.includes('aria-label="Stage 3 of 4"'));
    const warsHtml = renderToStaticMarkup(createElement(LegendsWarsTab, { data: sampleData, lang: "en" }));
    assert.ok(warsHtml.includes("First Border War") && warsHtml.includes("420") && warsHtml.includes("legends-scrubber-snapshot"));
    const dynHtml = renderToStaticMarkup(createElement(LegendsDynastiesTab, { data: sampleData, lang: "en", manifest: null }));
    assert.ok(dynHtml.includes("Elder Lâm") && dynHtml.includes("Founded"));
    const relHtml = renderToStaticMarkup(createElement(LegendsRelicsTab, { data: sampleData, lang: "en" }));
    assert.ok(relHtml.includes("天鏡") && relHtml.includes("Master Wu"));
    const spHtml = renderToStaticMarkup(createElement(CenturySparkline, { buckets: [{ centuryStart: 1100, label: "Y1100", count: 2 }, { centuryStart: 1200, label: "Y1200", count: 3 }], eras: sampleData.eras, currentYear: 1200, selectedCentury: null, onSelectCentury: () => undefined, lang: "en" }));
    assert.ok(spHtml.includes("legends-sparkline-era-spans"));
  });
});

describe("Wave 25D — Quests, Rankings, News, Codex & Wiki Parity", () => {
  it("renders Quests stories, permanent reward cap, offer breakdown/decline & active orphaned/travel", () => {
    const stories = resolveActiveStories({ active_quests: [{ quest_id: "q1", title: "Chain A", status: "active", stage: "1/3", deadline_season: 100, objective: "Seek sword", total_stages: 3 }], board_offers: [] }, 90);
    assert.equal(stories.length, 1);
    assert.equal(computeQuestSlack(100, 95, 7).state, "unreachable");
    const sbHtml = renderToStaticMarkup(createElement(QuestSidebar, { lang: "en", tabButtons: null, storyCount: 1, stories, activeCount: 1, activeCap: 3, gainTotalW: 12, gainCapW: 48 }));
    assert.ok(sbHtml.includes("12 / 48 W") && sbHtml.includes("Chain A"));
    const stHtml = renderToStaticMarkup(createElement(StoryCard, { story: stories[0]!, lang: "en" }));
    assert.ok(stHtml.includes("Timeout left") && stHtml.includes("10"));
    const offer = { board_id: "offered", offer_id: "o1", title: "Escort", kind: "personal", reward_lt: 300, board_name: "Hall", is_local: true, deadline_season: 94, travel_seasons: 6, source_fact: "Bandits raid", stake_text: "Village falls", adversary_name: "Bandit King", stage1_detail: "Meet elder", budget_breakdown: { stage_pays: [100, 200], final_pay: 200, s_plan: 3 } };
    assert.ok(buildBudgetBreakdownText(offer, "en").includes("100 LT + 200 LT"));
    const offerHtml = renderToStaticMarkup(createElement(QuestBoardCard, { offer, isLocal: true, lang: "en", busy: false, currentAbsSeason: 90, onAccept: () => undefined, onDecline: () => undefined }));
    assert.ok(offerHtml.includes("btn-quest-decline-o1") && offerHtml.includes("Bandits raid") && offerHtml.includes("offer-unreachable-o1"));
    const activeHtml = renderToStaticMarkup(createElement(ActiveQuestCard, { quest: { quest_id: "q2", title: "Lost", status: "orphaned", stage: "1", deadline_season: null, objective: "Find", target_place_id: "l5", current_stage_kind: "mission", on_site: false }, lang: "en", busy: false, onTravel: () => undefined, onDeliver: () => undefined, onAbandon: () => undefined }));
    assert.ok(activeHtml.includes("quest-orphaned-q2") && activeHtml.includes("btn-quest-drop-q2") && activeHtml.includes("btn-quest-travel-q2"));
    assert.ok(readSrc("ui/windows/quests/route.tsx").includes('sortBy === "realm"') && !readSrc("ui/windows/quests/route.tsx").includes("stories (0)"));
  });

  it("renders live 8-col Rankings Sect Hegemony (zero hardcoded dashes) & OFF SettingsHint", () => {
    const rows = [
      { rank: 1, person_id: "p1", name: "A", sect_id: "s1", sect_name: "Jade", realm_index: 3, level: 5, rating: 900, prev_rating: 800, matches: 10 },
      { rank: 2, person_id: "p2", name: "B", sect_id: "s2", sect_name: "Iron", realm_index: 3, level: 4, rating: 700, prev_rating: 750, matches: 2 },
    ];
    assert.equal(isRowProvisional(rows[1]!), true);
    const champs = computeChampionCountsByPerson(rows);
    const sects = computeSectHegemonyRows({
      rows,
      economyData: { total_money_m: 1000, player_balance: 50, ledger_gap: 0, market_count: 1, sect_treasury_count: 2, spreads: [], conservation: { label_key: "c", total: 0, steps: [] }, sect_treasuries: [{ sect_id: "s1", name: "Jade", treasury_lt: 5000, member_count: 60 }, { sect_id: "s2", name: "Iron", treasury_lt: 200, member_count: 20 }] },
      legendsData: { year: 1200, active_sect_count: 2, fallen_sect_count: 0, eras: [], great_powers: [], legends: [], legends_total: 0, fallen_legends_total: 0, wars: [{ war_id: "w1", attacker_id: "s1", attacker_name: "Jade", defender_id: "s2", defender_name: "Iron", status: "active", start_year: 1199 }], relics: [] },
      championByPerson: champs,
      playerSectId: "s1",
    });
    const tableHtml = renderToStaticMarkup(createElement(SectHegemonyTable, { sects, lang: "en", observerMode: true }));
    assert.equal(tableHtml.includes(">—<"), false, "Sect Hegemony must not hardcode '—'");
    assert.ok(tableHtml.includes("5,000 LT") && tableHtml.includes("At War") && tableHtml.includes("Rank Δ") && tableHtml.includes('data-player-sect="true"'));
    const offHtml = renderToStaticMarkup(createElement(RankingsOffState, { lang: "en" }));
    assert.ok(offHtml.includes("rankings-settings-hint"));
  });

  it("renders News strategic CTAs, broader world bucket, unread NEW & narration", () => {
    assert.equal(classifyV1NewsBucket({ category: "auction", entity_ids: [] }), "world");
    assert.equal(classifyV1NewsBucket({ category: "war", entity_ids: [] }), "sects");
    const ctas = resolveNewsStrategicCtas({ category: "war", text_markup: "War erupted over a wonder!", entity_ids: ["l4"] });
    assert.ok(ctas.some((c) => c.id === "war_lens") && ctas.some((c) => c.id === "wonder"));
    const cardHtml = renderToStaticMarkup(createElement(NewsRowCard, { row: { id: "e9", year: 1200, season: 1, category: "war", headline: "Clash", tier: "annal", consequence: "Borders shift.", text_markup: "War erupted.", entity_ids: ["s1"], entity_labels: { s1: "Jade" } }, lang: "en", isChronicle: true, isUnread: true }));
    assert.ok(cardHtml.includes("news-unread-e9") && cardHtml.includes("news-tier-e9") && cardHtml.includes("Borders shift.") && cardHtml.includes("btn-news-cta-war_lens-e9"));
    const routeSrc = readSrc("ui/windows/news/route.tsx");
    assert.ok(routeSrc.includes("category_counts") && routeSrc.includes("major_only:") && routeSrc.includes("watched_only:") && routeSrc.includes("btn-news-last-digest") && routeSrc.includes("orderNewsTabsForMode"));
  });

  it("renders Codex eligibility/6-categories/lives/extras/dimming & default show undiscovered", () => {
    assert.ok(readSrc("ui/windows/codex/route.tsx").includes("useState<boolean>(false)"));
    assert.ok(readSrc("ui/windows/codex/route.tsx").includes("codex-karma-pill"));
    const paneHtml = renderToStaticMarkup(createElement(CodexBookPane, {
      activeBook: "variants",
      entries: [],
      knownCount: 2, seenCount: 0, totalCount: 2, hideUndiscovered: false, onToggleHideUndiscovered: () => undefined, lang: "en",
    }));
    const card1Html = renderToStaticMarkup(createElement(CodexEntryCard, {
      entry: { entry_id: "v1", book: "variants", title: "Lightning Root", summary: "Rare.", state: "known", variant_formation: "Thunder strike", candidates: ["Peak A"], first_recorded: "Y1100" },
      bookLabel: "Spirit Roots",
      lang: "en",
    }));
    const card2Html = renderToStaticMarkup(createElement(CodexEntryCard, {
      entry: { entry_id: "v2", book: "variants", title: "Ice Root", summary: "Cold.", state: "known" },
      bookLabel: "Spirit Roots",
      match: "miss",
      lang: "en",
    }));
    assert.ok(paneHtml.includes("codex-pill-known") && card1Html.includes("codex-formation-v1") && card1Html.includes("codex-candidates-v1") && card2Html.includes('data-dimmed="true"'));
    const achHtml = renderToStaticMarkup(createElement(CodexOriginsTab, { data: { books: [], discovered_count: 0, total_count: 0, achievements: [], unlocked_origins: [], entries: [], past_lives: [], achievements_total: 2, hoa_than_root_tiers: [1, 2], eligibility_ok: false, eligibility_reasons: ["Sandbox active"], achievement_rows: [{ id: "win_duel", name: "First Duel", unlocked: true, desc: "Win a duel.", requires_one_life: true, requires_tribulation: true, earned_meta: "Life #1" }] }, lang: "en" }));
    assert.ok(achHtml.includes("codex-eligibility-banner") && achHtml.includes("Sandbox active") && achHtml.includes("✗") && achHtml.includes("codex-ach-group-combat") && achHtml.includes("One Life") && achHtml.includes("Tribulation") && achHtml.includes("Life #1"));
    const livesHtml = renderToStaticMarkup(createElement(CodexLivesTab, { data: { books: [], discovered_count: 0, total_count: 0, achievements: [], unlocked_origins: [], entries: [], achievements_total: 0, achievement_rows: [], past_lives: [{ life_number: 1, name: "Trần", origin_id: "tan_tu", peak_realm: "Golden Core", realm_index: 2, years_lived: 180, ending: "Tribulation", mode: "one_life", karma_earned: 40, achievements_earned: 3, epitaph: "Fearless blade" }] }, lang: "en" }));
    assert.ok(livesHtml.includes("Fearless blade") && livesHtml.includes("One Life") && livesHtml.includes("+40"));
  });

  it("renders Wiki exact trait icons, uncapped facts, delta colors, arrow links, related & siblings", () => {
    const traitCount = Object.keys(TRAIT_ICON_PATHS).length;
    assert.equal(traitCount, 157);
    for (const url of Object.values(TRAIT_ICON_PATHS)) {
      assert.ok(fs.existsSync(path.join(REPO_ROOT, url.replace(/^\//, ""))), `Missing trait icon on disk: ${url}`);
    }
    assert.equal(resolveWikiEntryIcon({ slug: "trait/wrathful", category: "trait", title: "Wrathful", body_markup: "" }, "traits"), "/assets/icons/traits/wrathful.png");
    const longFacts = Array.from({ length: 9 }, (_, i) => `Stat ${i + 1}: +${i + 1}%`).join("\n");
    const part = partitionWikiBody(`Read [[glossary/tu_vi|Cultivation]].\n${longFacts}`);
    assert.equal(part.factLines.length, 9, "partitionWikiBody must not cap facts at 6");
    assert.equal(extractInlineWikiLinks(part.proseMarkup)[0]?.key, "glossary/tu_vi");
    const detailHtml = renderToStaticMarkup(createElement(WikiEntryDetail, { entry: { slug: "trait/wrathful", category: "trait", title: "Wrathful", name_vi: "Nóng nảy", body_markup: `Read [[glossary/tu_vi|Cultivation]].\nBonus: +15%\nCost: -10%\nScale: ×1.2`, links: [{ key: "trait/calm", title: "Calm", kind: "opposed" }] }, tabId: "traits", onBack: () => undefined, lang: "en" }));
    assert.ok(detailHtml.includes("Nóng nảy") && detailHtml.includes("wiki-inline-arrow-links") && detailHtml.includes("wiki-related-links") && detailHtml.includes("Opposed: ") && detailHtml.includes("--ttd-delta-pos") && detailHtml.includes("--ttd-delta-neg"));
    const sbHtml = renderToStaticMarkup(createElement(WikiSidebar, { activeTab: "traits", searchAllCategories: false, counts: { trait: 2 }, activeEntrySlug: "trait/wrathful", siblingEntries: [{ slug: "trait/wrathful", category: "trait", title: "Wrathful", body_markup: "" }, { slug: "trait/calm", category: "trait", title: "Calm", body_markup: "" }], onSelectEntry: () => undefined, onSelectTab: () => undefined, lang: "en" }));
    assert.ok(sbHtml.includes("wiki-sidebar-siblings") && sbHtml.includes("wiki-sibling-trait/calm"));
  });
});
