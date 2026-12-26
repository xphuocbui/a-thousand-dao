/**
 * Wave 15 Stage S2c (`U04`) — Migrated v1 UI Contract Tests:
 * Locale Formatting, Spirit Stone Decomposition, PO Gloss/Hygiene & Zero-Banned-Emoji Gate.
 *
 * Migrated from v1 oracle suites:
 * - `unit/l10n/locale_format_test.gd`
 * - `unit/ui/spirit_stone_format_test.gd`
 * - `unit/l10n/font_stack_and_symbols_test.gd`
 * - `integration/l10n/live_locale_switch_test.gd`
 * - `unit/ui/zh_cn_locale_switch_test.gd`
 *
 * Pure Node test runner (`node --test`), strict typing, pure LF, `<= 600` LOC.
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
      if (fs.existsSync(tsCandidate)) return nextResolve(pathToFileURL(tsCandidate).href, context);
      const tsxCandidate = path.join(parentDir, specifier.slice(0, -3) + ".tsx");
      if (fs.existsSync(tsxCandidate)) return nextResolve(pathToFileURL(tsxCandidate).href, context);
    }
    return nextResolve(specifier, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const SRC_UI = path.resolve(HERE, "../src/ui");
const PO_DIR = path.join(REPO_ROOT, "assets/l10n/ui");
const FONTS_DIR = path.join(REPO_ROOT, "assets/fonts");

const {
  diplomacyColorVar,
  formatLt,
  formatNum,
  formatRealm,
  formatSeason,
  humanizeSlug,
  rarityColorVar,
  rarityLabel,
  uiText,
} = await import("../src/ui/components/panel_styles.js");
const {
  chartText,
  fmtChartCompact,
  formatChartYear,
} = await import("../src/ui/widgets/historical_chart_helpers.js");
const {
  L10nStore,
  PSEUDO_LOCALE,
  pseudoTransform,
  substituteTokens,
} = await import("../src/l10n/l10n.js");
const { parsePo, validateCatalogAgainstBase } = await import("../src/l10n/po_parser.js");
const { trUiText } = await import("../src/l10n/ui_text.js");
const { detectOsLocale } = await import("../src/ui/settings/settings_helpers.js");

const MAX_CJK_FONT_BYTES = 4 * 1024 * 1024;
const MAX_SYM_FONT_BYTES = 50 * 1024;
const TOKEN_RE = /\{[A-Za-z0-9_]+\}/g;

/**
 * Banned OS color emojis & pictograms from v1 `font_stack_and_symbols_test.gd`
 * (including `U+2605` black star enforced at 0 across all `v2/apps/web/src/ui/**`).
 */
const BANNED_OS_EMOJI_CODEPOINTS: ReadonlySet<number> = new Set([
  0x1f512, // lock
  0x1f513, // unlocked
  0x1f6ab, // prohibited
  0x1f4b0, // money bag
  0x1f4cd, // round pushpin
  0x2757,  // heavy exclamation
  0x26a0,  // warning sign
  0x2694,  // crossed swords
  0x29d6,  // white hourglass
  0x262f,  // yin yang
  0x2605,  // black star
  0xfe0f,  // variation selector-16
  0x1f525, // fire
  0x1f480, // skull
  0x2b50,  // white medium star
  0x1f6e1, // shield
  0x1f376, // sake bottle
  0x1f6b6, // pedestrian
  0x1f5e1, // dagger
]);

function walkTsFiles(dir: string, out: string[] = []): string[] {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      walkTsFiles(full, out);
    } else if (entry.name.endsWith(".ts") || entry.name.endsWith(".tsx")) {
      out.push(full);
    }
  }
  return out;
}

function extractTokens(text: string): string[] {
  const matches = text.match(TOKEN_RE) ?? [];
  return Array.from(new Set(matches)).sort();
}

describe("U04 — Locale Formatting (panel_styles.ts & historical_chart_helpers.ts)", () => {
  it("formats Linh Thach & compact chart figures across en, vi, zh_CN, and en_PSEUDO magnitude vectors", () => {
    // formatLt across 0, NaN, negatives, exact 10k, 1M, and locales.
    assert.equal(formatLt(0, "en"), "0 LT");
    assert.equal(formatLt(0, "zh_CN"), "0 灵石");
    assert.equal(formatLt(Number.NaN, "vi"), "0 LT");
    assert.equal(formatLt(-125, "en"), "-125 LT");
    assert.equal(formatLt(1240, "en"), "1,240 LT");
    assert.equal(formatLt(1240, "vi"), "1.240 LT");
    assert.equal(formatLt(10_000, "en"), "10.0K LT");
    assert.equal(formatLt(10_000, "vi"), "10.0N LT");
    assert.equal(formatLt(10_000, "zh_CN"), "1.0万 灵石");
    assert.equal(formatLt(1_234_567, "en"), "1.23M LT");
    assert.equal(formatLt(1_234_567, "vi"), "1.23Tr LT");
    assert.equal(formatLt(1_234_567, "zh_CN"), "1.23百万 灵石");
    assert.equal(formatLt(-1_000_000, "en"), "-1.00M LT");

    // fmtChartCompact across 0, negatives, exact 10k / 1M / 1B in EN, VI, ZH.
    assert.equal(fmtChartCompact(0, "en"), "0");
    assert.equal(fmtChartCompact(-125, "en"), "-125");
    assert.equal(fmtChartCompact(10_000, "en"), "10.0k");
    assert.equal(fmtChartCompact(1_000_000, "en"), "1.0M");
    assert.equal(fmtChartCompact(1_000_000_000, "en"), "1.0B");
    assert.equal(fmtChartCompact(10_000, "vi"), "10.0 N");
    assert.equal(fmtChartCompact(1_000_000, "vi"), "1.0 Tr");
    assert.equal(fmtChartCompact(1_000_000_000, "vi"), "1.0 Tỷ");
    assert.equal(fmtChartCompact(10_000, "zh_CN"), "1.0万");
    assert.equal(fmtChartCompact(100_000_000, "zh_CN"), "1.0亿");
    assert.equal(fmtChartCompact(0.456, "en", true), "0.46");

    assert.equal(formatChartYear(1204, "en"), "Y1204");
    assert.equal(formatChartYear(1204, "vi"), "Năm 1204");
    assert.equal(formatChartYear(1204, "zh_CN"), "1204年");
    assert.ok(formatChartYear(1204, PSEUDO_LOCALE).startsWith("««"));
    assert.equal(chartText("vi", "Year", "Năm", "年"), "Năm");
  });

  it("formats realms, seasons, rarities, slugs, and diplomacy vars without mangling Unicode", () => {
    assert.equal(formatNum(1240.56, 1, "en"), "1,240.6");
    assert.equal(formatNum(Number.POSITIVE_INFINITY, 1, "en"), "0");

    assert.equal(formatRealm(0, "en"), "Qi Refining");
    assert.equal(formatRealm(4, "vi"), "Hóa Thần");
    assert.equal(formatRealm(2, "zh_CN"), "结丹");
    assert.equal(formatRealm(-5, "en"), "Qi Refining");
    assert.equal(formatRealm(99, "en"), "Deity Transformation");
    assert.ok(formatRealm(1, PSEUDO_LOCALE).startsWith("««"));

    assert.equal(formatSeason(-1, "en"), "Winter");
    assert.equal(formatSeason(0, "vi"), "Xuân");
    assert.equal(formatSeason(1, "vi"), "Hạ");
    assert.equal(formatSeason(2, "zh_CN"), "秋");
    assert.equal(formatSeason(4, "en"), "Spring");

    assert.equal(humanizeSlug("great_seat"), "Great Seat");
    assert.equal(humanizeSlug("Luyện Khí"), "Luyện Khí", "preserves Vietnamese diacritics");
    assert.equal(humanizeSlug("化神"), "化神", "preserves CJK");
    assert.equal(humanizeSlug(""), "");

    assert.equal(rarityLabel(0, "en"), "Mortal");
    assert.equal(rarityLabel(5, "vi"), "Tiên");
    assert.equal(rarityLabel(3, "zh_CN"), "地");
    assert.equal(rarityColorVar(2), "var(--ttd-rarity-2)");
    assert.equal(rarityColorVar(99), "var(--ttd-rarity-5)");
    assert.equal(diplomacyColorVar("war"), "var(--ttd-cinnabar-light)");
    assert.equal(diplomacyColorVar("ally"), "var(--ttd-jade)");
  });
});

describe("U04 — Shipped PO Catalog Parity, msgctxt, Plurals, Gloss Purity & ZH Switch", () => {
  it("verifies 100% en.po <-> vi.po key & {token} parity, zero [MISSING:], and VI term purity", () => {
    const enCat = parsePo(fs.readFileSync(path.join(PO_DIR, "en.po"), "utf8"));
    const viCat = parsePo(fs.readFileSync(path.join(PO_DIR, "vi.po"), "utf8"));
    const zhCat = parsePo(fs.readFileSync(path.join(PO_DIR, "zh_CN.po"), "utf8"));

    assert.ok(enCat.count > 8000, `en.po populated (${enCat.count})`);
    assert.equal(enCat.missingCount, 0, "en.po has 0 empty entries");
    assert.equal(viCat.missingCount, 0, "vi.po has 0 empty entries");

    const diff = validateCatalogAgainstBase(viCat, enCat);
    assert.deepEqual(diff.missingVsBase, [], "vi.po missing 0 keys vs en.po");
    assert.deepEqual(diff.extraVsBase, [], "vi.po has 0 extra orphan keys vs en.po");
    assert.deepEqual(diff.emptyInTarget, [], "vi.po has 0 empty translations");

    const tokenMismatches: string[] = [];
    const missingMarkers: string[] = [];
    for (const [key, enEntry] of enCat.entries) {
      const viEntry = viCat.entries.get(key);
      assert.ok(viEntry !== undefined);
      const enText = enEntry.msgidPlural !== null ? enEntry.msgstrPlural.join(" ") : enEntry.msgstr;
      const viText = viEntry.msgidPlural !== null ? viEntry.msgstrPlural.join(" ") : viEntry.msgstr;
      if (viText.includes("[MISSING:") || enText.includes("[MISSING:")) {
        missingMarkers.push(key);
      }
      const enToks = extractTokens(enText);
      const viToks = extractTokens(viText);
      if (JSON.stringify(enToks) !== JSON.stringify(viToks)) {
        tokenMismatches.push(`${key}: en=${enToks.join(",")} vi=${viToks.join(",")}`);
      }
    }
    assert.deepEqual(missingMarkers, [], "zero [MISSING:] markers in shipped en/vi catalogs");
    assert.deepEqual(tokenMismatches, [], "100% {token} placeholder parity between en.po and vi.po");

    // Verify VI pure terms (zero parenthetical English glosses) vs EN tight_hud / rich_header & msgctxt disambiguation.
    const store = new L10nStore({ enabledLocales: ["vi", "en", "zh_CN"], defaultFallbackLocale: "en" });
    store.registerCatalog("en", enCat);
    store.registerCatalog("vi", viCat);
    store.registerCatalog("zh_CN", zhCat);

    store.setLocale("vi");
    assert.equal(store.t("ui.hud.box.stones"), "Linh thạch");
    assert.equal(store.t("term.linh_thach", undefined, "tight_hud"), "Linh thạch");
    assert.equal(store.t("term.linh_thach", undefined, "rich_header"), "Linh thạch");
    assert.equal(store.t("layer.label", { n: 3 }, "realm_layer"), "Luyện Khí tầng 3");
    assert.equal(store.t("layer.label", { n: 3 }, "tech_layer"), "Tầng công pháp 3");
    assert.equal(store.t("term.ha", undefined, "grade_lower"), "Hạ");
    assert.equal(store.t("term.ha", undefined, "season_summer"), "Hạ");
    for (const [key, entry] of viCat.entries) {
      if (key.includes("term.")) {
        assert.equal(/\([A-Za-z ]+\)/.test(entry.msgstr), false, `VI term ${key} must not leak parenthetical English`);
      }
    }

    store.setLocale("en");
    assert.equal(store.t("term.linh_thach", undefined, "tight_hud"), "Spirit Stones");
    assert.equal(store.t("term.linh_thach", undefined, "rich_header"), "Spirit Stones (Linh Thạch)");
    assert.equal(store.t("ui.sect.chan_truyen", undefined, "sect_rank"), "True Disciple");
    assert.equal(store.t("ui.sect.chan_truyen", undefined, "item_provenance"), "Legacy Manual");
    assert.equal(store.tn("ui.dao_do.point", 1, { n: 1 }), "1 point");
    assert.equal(store.tn("ui.dao_do.point", 1.4, { n: 1.4 }), "1.4 points", "float 1.4 uses plural form");
    assert.equal(store.tn("ui.dao_do.point", 3, { n: 3 }), "3 points");

    // zh_CN msgctxt, plural (nplurals=1), detectOsLocale, and en_PSEUDO token preservation.
    store.setLocale("zh_CN");
    assert.equal(store.t("ui.hud.box.stones"), "灵石");
    assert.equal(store.t("ui.menu.settings"), "设置");
    assert.equal(store.t("ui.hud.end_turn"), "结束本季");
    assert.equal(store.t("layer.label", { n: 3 }, "realm_layer"), "炼气第3层");
    assert.equal(store.t("ui.sect.chan_truyen", undefined, "sect_rank"), "真传弟子");
    assert.equal(store.pluralIndex("zh_CN", 0), 0);
    assert.equal(store.pluralIndex("zh_CN", 5), 0);
    assert.equal(store.tn("ui.dao_do.point", 5, { n: 5 }), "5点");

    assert.equal(detectOsLocale("zh-CN"), "zh_CN");
    assert.equal(detectOsLocale("zh-Hans"), "zh_CN");
    assert.equal(detectOsLocale("vi-VN"), "vi");
    assert.equal(detectOsLocale("en-US"), "en");
    assert.equal(detectOsLocale("ja-JP"), "en");

    // Non-recursive token substitution & Formula F3 en_PSEUDO protection.
    assert.equal(substituteTokens("Hi {a} {b}", { a: "{b}", b: "World" }), "Hi {b} World");
    const pseudo = pseudoTransform("Spend {n} [[linh_thach|Spirit Stones]]");
    assert.ok(pseudo.startsWith("««") && pseudo.endsWith("»»"));
    assert.ok(pseudo.includes("{n}") && pseudo.includes("[[linh_thach|") && pseudo.includes("]]"));

    // EN vs VI vs ZH localization symmetry across core domain UI labels (zero raw snake_case leaks).
    const domainKeys = [
      "ui.economy.title_world", "ui.talisman.screen_title", "ui.item_card.unique_effects",
      "ui.refining.window_title", "ui.codex.book.achievements", "ui.market.world_economy_summary",
    ];
    for (const k of domainKeys) {
      store.setLocale("en");
      const enVal = store.t(k);
      store.setLocale("vi");
      const viVal = store.t(k);
      assert.equal(enVal.includes("[MISSING:"), false, `en ${k}`);
      assert.equal(viVal.includes("[MISSING:"), false, `vi ${k}`);
      assert.notEqual(viVal, enVal, `vi differs from en for ${k}`);
    }

    // trUiText never leaks Vietnamese when zh_CN is selected (prefers PO reverse lookup, then ZH glossary).
    const zhCult = trUiText("zh_CN", "Cultivation", "Tu luyện", undefined, store);
    assert.notEqual(zhCult, "Tu luyện");
    assert.match(zhCult, /[\u4e00-\u9fff]/, `zh_CN translates Cultivation cleanly (got ${zhCult})`);
    assert.equal(uiText("vi", "Inventory", "Hành trang", "行囊"), "Hành trang");
  });
});

describe("U04 — Bundled OFL Fonts Within Budgets & Zero-Banned-Emoji Static UI Hygiene", () => {
  it("ships OFL CJK (<= 4 MiB), Symbol (< 50 KiB), Literata & Cormorant fonts with SIL OFL licenses", () => {
    const cjkFont = path.join(FONTS_DIR, "cjk/noto_serif_cjk_subset.otf");
    const symFont = path.join(FONTS_DIR, "symbols/noto_symbols2_subset.ttf");
    const litReg = path.join(FONTS_DIR, "literata/literata_vf.ttf");
    const litIt = path.join(FONTS_DIR, "literata/literata_italic_vf.ttf");
    const corm = path.join(FONTS_DIR, "cormorant_garamond/cormorant_garamond_vf.ttf");

    for (const fp of [cjkFont, symFont, litReg, litIt, corm]) {
      assert.equal(fs.existsSync(fp), true, `font shipped: ${path.relative(REPO_ROOT, fp)}`);
      assert.ok(fs.statSync(fp).size > 0);
    }
    assert.ok(fs.statSync(cjkFont).size <= MAX_CJK_FONT_BYTES, "CJK subset <= 4.0 MiB");
    assert.ok(fs.statSync(symFont).size < MAX_SYM_FONT_BYTES, "Symbol subset < 50 KiB");

    for (const dir of ["cjk", "symbols", "literata", "cormorant_garamond"]) {
      const oflPath = path.join(FONTS_DIR, dir, "OFL.txt");
      assert.equal(fs.existsSync(oflPath), true, `OFL.txt shipped in assets/fonts/${dir}`);
      const oflText = fs.readFileSync(oflPath, "utf8").toUpperCase();
      assert.ok(oflText.includes("SIL OPEN FONT LICENSE"), `valid SIL OFL header in ${dir}`);
    }
  });

  it("scans all v2/apps/web/src/ui/**/*.{ts,tsx} files for zero banned OS emojis/pictograms", () => {
    const uiFiles = walkTsFiles(SRC_UI);
    assert.ok(uiFiles.length >= 100, `scanned ${uiFiles.length} UI source files`);

    const violations: string[] = [];
    for (const filePath of uiFiles) {
      const lines = fs.readFileSync(filePath, "utf8").split("\n");
      for (let i = 0; i < lines.length; i += 1) {
        const line = lines[i] ?? "";
        for (const ch of line) {
          const cp = ch.codePointAt(0) ?? 0;
          if (BANNED_OS_EMOJI_CODEPOINTS.has(cp)) {
            violations.push(
              `${path.relative(REPO_ROOT, filePath)}:${i + 1}: U+${cp.toString(16).toUpperCase().padStart(4, "0")}`,
            );
          }
        }
      }
    }
    assert.deepEqual(violations, [], `zero banned OS emojis/pictograms in src/ui/: ${violations.join(", ")}`);
  });
});
