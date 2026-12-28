/**
 * Unit & SSR tests for World Feed Fall-Cascade Coalescing (Item #4).
 *
 * Covers:
 * - EN & VI fall-cascade detection (`sect_fallen`, `ruin_formed`, `great_power_shift`,
 *   `divine_intervention` + `shatter_sect`, `history.sect_fallen`, folded phrases).
 * - Coalescing 3 same-date same-sect cascade headlines into 1 row with `rippleCount === 2`,
 *   preserving ordering, accumulating pre-existing `rippleCount`, keeping distinct sects
 *   and distinct dates separate, and leaving non-cascade rows verbatim.
 * - SSR render of `<ObserverWorldPulseDock />` showing `[data-testid="pulse-ripple-badge"]`
 *   with localized EN/VI/ZH tooltips when coalesced rows are present (and absent otherwise).
 * - Static hygiene: 0 CR bytes, `<= 600` LOC, 0 unsafe type casts, 0 raw hex/rgb/hsl.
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
    if (url.startsWith("file:") && url.endsWith(".css")) {
      return { format: "module", source: "export {};", shortCircuit: true };
    }
    if (url.startsWith("file:") && url.endsWith(".tsx")) {
      const filePath = fileURLToPath(url);
      const raw = fs.readFileSync(filePath, "utf8");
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
const WEB_ROOT = path.resolve(HERE, "..");

const {
  isFallCascadeRow,
  fallCascadeGroupKey,
  coalesceFallCascadeRows,
  formatPulseEntryDateLabel,
} = await import("../src/ui/hud/world_feed_coalescer.js");
const { ObserverWorldPulseDock } = await import("../src/ui/hud/ObserverWorldPulseDock.js");
const { buildPulseFeedRows } = await import("../src/ui/overlays/hud_overlays_helpers.js");

describe("isFallCascadeRow", () => {
  it("detects canonical event types, shatter_sect decrees, and history.sect_fallen", () => {
    assert.equal(isFallCascadeRow({ eventType: "sect_fallen" }), true);
    assert.equal(isFallCascadeRow({ eventType: "ruin_formed" }), true);
    assert.equal(isFallCascadeRow({ eventType: "great_power_shift" }), true);
    assert.equal(isFallCascadeRow({ eventType: "divine_intervention", op: "shatter_sect" }), true);
    assert.equal(isFallCascadeRow({ eventType: "divine_intervention", op: "bless_harvest" }), false);
    assert.equal(isFallCascadeRow({ textKey: "history.sect_fallen" }), true);
  });

  it("detects folded English and Vietnamese fall-cascade phrases", () => {
    assert.equal(isFallCascadeRow({ summary: "Azure Cloud Sect shattered into permanent ruin." }), true);
    assert.equal(isFallCascadeRow({ headline: "Jade Peak collapsed and fell into ruin." }), true);
    assert.equal(isFallCascadeRow({ summary: "Iron Valley vanished from active politics." }), true);
    assert.equal(isFallCascadeRow({ summary: "Crimson Lotus fell into ruin overnight." }), true);
    assert.equal(isFallCascadeRow({ summary: "Thanh Vân Tông đã chấm dứt tồn tại." }), true);
    assert.equal(isFallCascadeRow({ headline: "Hắc Phong Phái trở thành di tích thê lương." }), true);
    assert.equal(isFallCascadeRow({ summary: "Xích Liên Môn diệt vong sau đại chiến." }), true);
    assert.equal(isFallCascadeRow({ headline: "Bích Hải Tông tan vỡ thành di tích." }), true);
  });

  it("detects real wars_log.rs, ops_world_shatter.rs & chronicle_prose.rs EN/VI/ZH templates and skips promotions", () => {
    const realFallHeadlines = [
      // EN real templates
      "Azure Cloud Sect has fallen.",
      "Divine wrath shattered Azure Cloud Sect (s7).",
      "By decree of Thiên Đạo, Azure Cloud Sect shattered into permanent ruin.",
      "Azure Cloud Sect fell from the ranks of the Great Sects in 1205.",
      "A Deity Transformation master fell at Jade Peak in 1205, leaving a permanent ruin.",
      "A great calamity scarred Jade Peak in 1205, carving an enduring ruin.",
      "An ancient battlefield settled into lasting ruins at Jade Peak in 1205.",
      // VI real templates
      "Thanh Vân Tông diệt vong.",
      "Theo sắc lệnh Thiên Đạo, Thanh Vân Tông bị phá diệt thành phế tích vĩnh viễn.",
      "Thanh Vân Tông suy yếu, rời khỏi hàng Đại Tông Môn năm 1205.",
      "Hóa Thần ngã xuống tại Bích Ngọc Phong năm 1205, để lại di tích vĩnh cửu.",
      "Đại kiếp quét qua Bích Ngọc Phong năm 1205, hóa thành tàn tích cổ.",
      "Chiến trường cổ để lại phế tích tại Bích Ngọc Phong năm 1205.",
      // ZH templates
      "青云宗已覆灭。",
      "天道降旨：青云宗化为永久废墟。",
      "青云宗衰落，跌出大宗门之列。",
      "化神修士陨落于碧玉峰，留下永久遗迹。",
      "大劫席卷碧玉峰，化为古老遗迹。",
      "古战场于碧玉峰化为永恒废墟。",
    ];
    for (const headline of realFallHeadlines) {
      assert.equal(isFallCascadeRow({ headline }), true, `expected fall match: ${headline}`);
      assert.notEqual(
        fallCascadeGroupKey({ headline, year: 1205, season: 0 }),
        "",
        `expected non-empty entity key: ${headline}`,
      );
    }

    // Great Sect promotion must NOT be treated as a fall cascade even with great_power_shift.
    assert.equal(
      isFallCascadeRow({
        eventType: "great_power_shift",
        headline: "Azure Cloud Sect rose to the rank of Great Sect in 1205.",
      }),
      false,
    );
    assert.equal(
      isFallCascadeRow({
        eventType: "great_power_shift",
        headline: "Thanh Vân Tông hưng thịnh, bước lên hàng Đại Tông Môn năm 1205.",
      }),
      false,
    );
  });

  it("coalesces real EN, VI, and ZH prose fall-cascade triples on the same date", () => {
    const enTriples = coalesceFallCascadeRows([
      { id: "e1", headline: "Azure Cloud Sect has fallen.", year: 1205, season: 0 },
      { id: "e2", headline: "By decree of Thiên Đạo, Azure Cloud Sect shattered into permanent ruin.", year: 1205, season: 0 },
      { id: "e3", headline: "Azure Cloud Sect fell from the ranks of the Great Sects in 1205.", year: 1205, season: 0 },
    ]);
    assert.equal(enTriples.length, 1);
    assert.equal(enTriples[0]?.rippleCount, 2);

    const viTriples = coalesceFallCascadeRows([
      { id: "v1", headline: "Thanh Vân Tông diệt vong.", year: 1205, season: 0 },
      { id: "v2", headline: "Theo sắc lệnh Thiên Đạo, Thanh Vân Tông bị phá diệt thành phế tích vĩnh viễn.", year: 1205, season: 0 },
      { id: "v3", headline: "Thanh Vân Tông suy yếu, rời khỏi hàng Đại Tông Môn năm 1205.", year: 1205, season: 0 },
    ]);
    assert.equal(viTriples.length, 1);
    assert.equal(viTriples[0]?.rippleCount, 2);

    const zhTriples = coalesceFallCascadeRows([
      { id: "z1", headline: "青云宗已覆灭。", year: 1205, season: 0 },
      { id: "z2", headline: "天道降旨：青云宗化为永久废墟。", year: 1205, season: 0 },
      { id: "z3", headline: "青云宗衰落，跌出大宗门之列。", year: 1205, season: 0 },
    ]);
    assert.equal(zhTriples.length, 1);
    assert.equal(zhTriples[0]?.rippleCount, 2);

    const ruinPair = coalesceFallCascadeRows([
      { id: "r1", headline: "A Deity Transformation master fell at Jade Peak in 1205, leaving a permanent ruin.", year: 1205, season: 1 },
      { id: "r2", headline: "An ancient battlefield settled into lasting ruins at Jade Peak in 1205.", year: 1205, season: 1 },
    ]);
    assert.equal(ruinPair.length, 1);
    assert.equal(ruinPair[0]?.rippleCount, 1);
  });

  it("does not flag ordinary world feed entries", () => {
    assert.equal(isFallCascadeRow({ headline: "Spirit stone trade flourishes at Jade Harbor" }), false);
    assert.equal(isFallCascadeRow({ headline: "Elder Lin broke through to Golden Core" }), false);
    assert.equal(isFallCascadeRow({ summary: "Thanh Vân Tông mở đại hội tỷ võ." }), false);
  });
});

describe("coalesceFallCascadeRows", () => {
  it("coalesces 3 same-date same-sect cascade rows into 1 row with rippleCount === 2 and preserves order", () => {
    const trade = {
      id: "r0",
      category: "economy" as const,
      headline: "Jade Harbor market surge",
      dateLabel: "Y1205 · Spring",
    };
    const shatter = {
      id: "r1",
      category: "divine" as const,
      eventType: "divine_intervention",
      op: "shatter_sect",
      sectId: "s7",
      headline: "Divine decree: s7 shattered into permanent ruin",
      dateLabel: "Y1205 · Spring",
    };
    const ruin = {
      id: "r2",
      category: "cast" as const,
      eventType: "ruin_formed",
      sectIds: ["s7"],
      headline: "Ruin formed at s7",
      dateLabel: "Y1205 · Spring",
    };
    const shift = {
      id: "r3",
      category: "dramas" as const,
      eventType: "great_power_shift",
      targetKind: "sect" as const,
      targetId: "s7",
      headline: "Great power shift: s7 vanished from active politics",
      dateLabel: "Y1205 · Spring",
    };
    const later = {
      id: "r4",
      category: "cast" as const,
      headline: "Elder Zhou reaches Nascent Soul",
      dateLabel: "Y1205 · Spring",
    };

    const result = coalesceFallCascadeRows([trade, shatter, ruin, shift, later]);
    assert.equal(result.length, 3);
    assert.equal(result[0], trade);
    assert.equal("rippleCount" in result[0]!, false);
    assert.equal(result[1]?.id, "r1");
    assert.equal(result[1]?.rippleCount, 2);
    assert.equal(result[2], later);
    assert.equal("rippleCount" in result[2]!, false);
  });

  it("accumulates pre-existing rippleCount additively", () => {
    const a = { id: "a", eventType: "sect_fallen", sectId: "s2", year: 100, season: 1, rippleCount: 1 };
    const b = { id: "b", eventType: "ruin_formed", sectId: "s2", year: 100, season: 1, rippleCount: 2 };
    const out = coalesceFallCascadeRows([a, b]);
    assert.equal(out.length, 1);
    assert.equal(out[0]?.rippleCount, 4);
    assert.equal(a.rippleCount, 1, "must not mutate source row");
  });

  it("keeps distinct sects and distinct seasons/dates separate", () => {
    const s1Spring = {
      id: "1",
      eventType: "sect_fallen",
      sectId: "s1",
      year: 1200,
      season: 0,
      summary: "s1 fell into ruin",
    };
    const s2Spring = {
      id: "2",
      eventType: "sect_fallen",
      sectId: "s2",
      year: 1200,
      season: 0,
      summary: "s2 fell into ruin",
    };
    const s1Summer = {
      id: "3",
      eventType: "ruin_formed",
      sectId: "s1",
      year: 1200,
      season: 1,
      summary: "Ruin formed at s1",
    };
    const out = coalesceFallCascadeRows([s1Spring, s2Spring, s1Summer]);
    assert.equal(out.length, 3);
    assert.notEqual(fallCascadeGroupKey(s1Spring), fallCascadeGroupKey(s2Spring));
    assert.notEqual(fallCascadeGroupKey(s1Spring), fallCascadeGroupKey(s1Summer));
  });

  it("extracts entity tokens from EN/VI prose headlines and refuses to merge unkeyed rows", () => {
    const en1 = {
      id: "e1",
      headline: "Azure Cloud Sect shattered into permanent ruin",
      dateLabel: "Y1210 · Autumn",
    };
    const en2 = {
      id: "e2",
      headline: "Great power shift: Azure Cloud Sect vanished from active politics",
      dateLabel: "Y1210 · Autumn",
    };
    const vi1 = {
      id: "v1",
      headline: "Thanh Vân Tông đã chấm dứt tồn tại",
      dateLabel: "Y1210 · Autumn",
    };
    const vi2 = {
      id: "v2",
      headline: "Thanh Vân Tông tan vỡ thành di tích",
      dateLabel: "Y1210 · Autumn",
    };
    const unkeyed1 = { id: "u1", eventType: "sect_fallen", dateLabel: "Y1210 · Autumn" };
    const unkeyed2 = { id: "u2", eventType: "ruin_formed", dateLabel: "Y1210 · Autumn" };

    assert.equal(fallCascadeGroupKey(en1), fallCascadeGroupKey(en2));
    assert.equal(fallCascadeGroupKey(vi1), fallCascadeGroupKey(vi2));
    assert.equal(fallCascadeGroupKey(unkeyed1), "");

    const out = coalesceFallCascadeRows([en1, en2, vi1, vi2, unkeyed1, unkeyed2]);
    assert.equal(out.length, 4);
    assert.equal(out[0]?.rippleCount, 1);
    assert.equal(out[1]?.rippleCount, 1);
    assert.equal(out[2]?.id, "u1");
    assert.equal(out[3]?.id, "u2");
  });
});

describe("ObserverWorldPulseDock ripple badge SSR", () => {
  const cascadeFeed = [
    {
      id: "c1",
      category: "cast" as const,
      headline: "s9 shattered into permanent ruin",
      dateLabel: "Y1208 · Winter",
      targetKind: "sect" as const,
      targetId: "s9",
    },
    {
      id: "c2",
      category: "cast" as const,
      headline: "Ruin formed at s9 — collapsed and fell into ruin",
      dateLabel: "Y1208 · Winter",
      targetKind: "sect" as const,
      targetId: "s9",
    },
    {
      id: "c3",
      category: "cast" as const,
      headline: "s9 vanished from active politics",
      dateLabel: "Y1208 · Winter",
      targetKind: "sect" as const,
      targetId: "s9",
    },
  ];

  it("renders [data-testid=\"pulse-ripple-badge\"] with +2 and localized tooltip in EN, VI, ZH", () => {
    for (const [locale, expectedTitle] of [
      ["en", "+2 related fall ripples"],
      ["vi", "+2 dư chấn diệt vong liên quan"],
      ["zh_CN", "+2 条相关覆灭余波"],
    ] as const) {
      const html = renderToStaticMarkup(
        createElement(ObserverWorldPulseDock, {
          dateLabel: "Y1208 · Winter",
          livingCount: 150,
          warCount: 0,
          dramaCount: 1,
          marketCount: 0,
          feed: cascadeFeed,
          locale,
        }),
      );
      assert.ok(html.includes('data-testid="pulse-ripple-badge"'), `${locale}: missing ripple badge`);
      assert.ok(html.includes(">+2<"), `${locale}: missing +2 badge count`);
      assert.ok(html.includes(`title="${expectedTitle}"`), `${locale}: missing localized tooltip`);
    }
  });

  it("renders ripple badge in Stories to Watch when coalesced row is promoted to dramas", () => {
    const storyCascade = cascadeFeed.map((r) => ({ ...r, category: "dramas" as const }));
    const html = renderToStaticMarkup(
      createElement(ObserverWorldPulseDock, {
        dateLabel: "Y1208 · Winter",
        livingCount: 150,
        warCount: 0,
        dramaCount: 1,
        marketCount: 0,
        feed: storyCascade,
        locale: "en",
      }),
    );
    assert.ok(html.includes('data-testid="pulse-ripple-badge"'));
    assert.ok(html.includes(">+2<"));
  });

  it("omits ripple badge when no fall-cascade rows are coalesced", () => {
    const html = renderToStaticMarkup(
      createElement(ObserverWorldPulseDock, {
        dateLabel: "Y1208 · Winter",
        livingCount: 150,
        warCount: 0,
        dramaCount: 0,
        marketCount: 1,
        feed: [
          {
            id: "n1",
            category: "economy" as const,
            headline: "Jade Harbor market surge",
            dateLabel: "Y1208 · Winter",
            targetKind: "economy" as const,
          },
        ],
        locale: "en",
      }),
    );
    assert.equal(html.includes('data-testid="pulse-ripple-badge"'), false);
  });
});

describe("Structured ObserverPulseEntryDto wiring", () => {
  const baseDashboard = {
    observer_mode: true,
    sandbox_enabled: false,
    year: 1205,
    season: 2,
    living_count: 180,
    active_war_count: 1,
    active_drama_count: 1,
    active_market_count: 1,
    storyteller_preset: "standard",
    watched: [],
    arcs: [],
    memorials: [],
    pinned_replays: [],
    milestones: [],
    total_events_count: 4,
    recent_headlines: [],
  };

  it("derives true per-entry dates, separates cross-season falls, and coalesces same-season same-sect echoes", () => {
    const dashboard = {
      ...baseDashboard,
      recent_headlines: [
        "Azure Cloud Sect fell from the ranks of the Great Sects in 1205.",
        "An ancient battlefield settled into lasting ruins at Azure Cloud Peak in 1205.",
        "Azure Cloud Sect has fallen.",
        "Azure Cloud Sect has fallen.",
      ],
      recent_pulse_entries: [
        {
          headline: "Azure Cloud Sect fell from the ranks of the Great Sects in 1205.",
          event_type: "great_power_shift",
          sect_id: "s7",
          place_id: null,
          year: 1205,
          season: 0,
        },
        {
          headline: "An ancient battlefield settled into lasting ruins at Azure Cloud Peak in 1205.",
          event_type: "ruin_formed",
          sect_id: "s7",
          place_id: "l12",
          year: 1205,
          season: 0,
        },
        {
          headline: "Azure Cloud Sect has fallen.",
          event_type: "sect_fallen",
          sect_id: "s7",
          place_id: "l12",
          year: 1205,
          season: 0,
        },
        {
          headline: "Azure Cloud Sect has fallen.",
          event_type: "sect_fallen",
          sect_id: "s7",
          place_id: "l12",
          year: 1204,
          season: 3,
        },
      ],
    };

    const projected = buildPulseFeedRows(
      dashboard as Parameters<typeof buildPulseFeedRows>[0],
      "Y1205 · Autumn",
    );
    assert.equal(projected.length, 4);
    assert.equal(projected[0]?.dateLabel, "Y1205 · Spring");
    assert.equal(projected[0]?.year, 1205);
    assert.equal(projected[0]?.season, 0);
    assert.equal(projected[0]?.eventType, "great_power_shift");
    assert.equal(projected[0]?.sectId, "s7");
    assert.equal(projected[3]?.dateLabel, "Y1204 · Winter");
    assert.equal(projected[3]?.year, 1204);
    assert.equal(projected[3]?.season, 3);

    // Same-season (Y1205 S0) 3 echoes coalesce to 1 row (+2), while Y1204 S3 stays separate!
    const coalesced = coalesceFallCascadeRows(projected);
    assert.equal(coalesced.length, 2);
    assert.equal(coalesced[0]?.dateLabel, "Y1205 · Spring");
    assert.equal(coalesced[0]?.rippleCount, 2);
    assert.equal(coalesced[1]?.dateLabel, "Y1204 · Winter");
    assert.equal(coalesced[1]?.rippleCount, undefined);

    // Localized date labels infer VI & ZH from fallback dateLabel or explicit locale.
    assert.equal(formatPulseEntryDateLabel(1204, 3, "Y1205 · Thu"), "Y1204 · Đông");
    assert.equal(formatPulseEntryDateLabel(1204, 3, "Y1205 · 秋"), "Y1204 · 冬");

    // SSR render displays true entry date (not today's clock "Y1205 · Autumn") + ripple badge.
    const html = renderToStaticMarkup(
      createElement(ObserverWorldPulseDock, {
        dateLabel: "Y1205 · Autumn",
        livingCount: 180,
        warCount: 1,
        dramaCount: 1,
        marketCount: 1,
        feed: projected,
        locale: "en",
      }),
    );
    assert.ok(html.includes("Y1205 · Spring"));
    assert.ok(html.includes('data-testid="pulse-ripple-badge"'));
    assert.ok(html.includes(">+2<"));
  });

  it("falls back gracefully to recent_headlines when recent_pulse_entries is absent or null", () => {
    const legacy = {
      ...baseDashboard,
      recent_pulse_entries: null,
      recent_headlines: ["Azure Cloud Sect has fallen."],
    };
    const rows = buildPulseFeedRows(
      legacy as Parameters<typeof buildPulseFeedRows>[0],
      "Y1205 · Autumn",
    );
    assert.equal(rows.length, 1);
    assert.equal(rows[0]?.headline, "Azure Cloud Sect has fallen.");
    assert.equal(rows[0]?.dateLabel, "Y1205 · Autumn");
    assert.equal(rows[0]?.year, undefined);
  });
});

describe("Item #4 hygiene", () => {
  it("enforces LF line endings, <= 600 LOC, zero unsafe casts, and zero raw colors", () => {
    for (const rel of [
      "src/ui/hud/world_feed_coalescer.ts",
      "src/ui/hud/ObserverWorldPulseDock.tsx",
      "src/ui/overlays/hud_overlays_observer.tsx",
      "src/ui/overlays/hud_overlays_helpers.ts",
      "tests/world_feed_coalescer.test.ts",
    ]) {
      const full = path.join(WEB_ROOT, rel);
      const bytes = fs.readFileSync(full);
      assert.equal(bytes.includes(13), false, `${rel} must use LF (0 CR bytes)`);
      const text = bytes.toString("utf8");
      const loc = text.split("\n").length;
      assert.ok(loc <= 600, `${rel} exceeded 600 LOC (${loc})`);
      if (rel.startsWith("src/")) {
        assert.equal(/\bas\s+any\b/.test(text), false, `${rel} must not contain unsafe cast`);
        const codeOnly = text.replace(/\/\*[\s\S]*?\*\//g, "").replace(/\/\/.*$/gm, "");
        assert.equal(/#[0-9a-fA-F]{3,8}\b/.test(codeOnly), false, `${rel} must have 0 raw #hex`);
        assert.equal(/\b(?:rgba?|hsla?)\s*\(/i.test(codeOnly), false, `${rel} must have 0 raw rgb/hsl`);
      }
    }
  });
});
