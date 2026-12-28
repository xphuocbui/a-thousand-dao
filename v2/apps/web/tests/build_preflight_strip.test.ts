/**
 * Unit & SSR contract tests for `buildPreflightBadgeItems` and `<BuildPreflightStrip />`
 * wired into `CharacterCombatTab.tsx` (`Item #2`).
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
import type { BuildPreflightDto } from "@ttd/bridge-types";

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
    if (url.startsWith("file:") && (url.endsWith(".tsx") || url.endsWith(".ts"))) {
      const filePath = fileURLToPath(url);
      if (!filePath.includes(`${path.sep}node_modules${path.sep}`)) {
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
    }
    return nextLoad(url, context);
  },
});

const { buildPreflightBadgeItems, severityToTone } = await import(
  "../src/ui/windows/character/build_preflight_mapper.js"
);
const { BuildPreflightStrip } = await import(
  "../src/ui/components/BuildPreflightStrip.js"
);

function basePreflight(overrides: Partial<BuildPreflightDto> = {}): BuildPreflightDto {
  return {
    total_art_count: 3,
    active_art_count: 3,
    active_art_ratio: "3 / 3",
    active_art_ids: ["single_slash", "fire-palm", "water-veil"],
    stripped_arts: [],
    root_locked_arts: [],
    adapted_art_ids: [],
    has_zero_offense: false,
    scoped_matches: [],
    phantom_companion_sources: [],
    dead_healing: false,
    stance_clashes: [],
    coexisting_stance_labels: [],
    clock_conflict_summaries: [],
    stat_override_summaries: [],
    error_count: 0,
    warning_count: 0,
    positive_count: 0,
    is_clean: true,
    ...overrides,
  };
}

describe("buildPreflightBadgeItems", () => {
  it("maps severity tokens cleanly", () => {
    assert.equal(severityToTone("error"), "error");
    assert.equal(severityToTone("warn"), "warn");
    assert.equal(severityToTone("info"), "neutral");
    assert.equal(severityToTone("ok"), "ok");
  });

  it("emits All clear positive badge for a clean build with active arts in EN/VI/ZH", () => {
    const dto = basePreflight({
      coexisting_stance_labels: ["Rooted Form + Bark Closes"],
      positive_count: 1,
    });
    const en = buildPreflightBadgeItems(dto, "en");
    const vi = buildPreflightBadgeItems(dto, "vi");
    const zh = buildPreflightBadgeItems(dto, "zh_CN");

    const enOk = en.find((b) => b.id === "all-clear");
    assert.ok(enOk);
    assert.equal(enOk.tone, "ok");
    assert.match(enOk.label, /All clear/);
    assert.match(enOk.label, /3 \/ 3/);

    const viOk = vi.find((b) => b.id === "all-clear");
    assert.ok(viOk);
    assert.match(viOk.label, /Đều ổn/);

    const zhOk = zh.find((b) => b.id === "all-clear");
    assert.ok(zhOk);
    assert.match(zhOk.label, /全部就绪/);

    assert.ok(en.some((b) => b.id === "coexist-stance-0" && b.tone === "ok"));
  });

  it("covers zero-offense, stripped arts, root locks, stance clashes, phantom companions, and dead healing", () => {
    const dto = basePreflight({
      total_art_count: 5,
      active_art_count: 1,
      active_art_ratio: "1 / 5",
      has_zero_offense: true,
      stripped_arts: [
        {
          art_id: "fire-palm",
          art_name: "Fire Palm",
          only_tag: "sword",
          source_name: "Ten Thousand Swords Return",
        },
      ],
      root_locked_arts: [
        {
          art_id: "thunder-strike",
          art_name: "Thunder Strike",
          elem: "thunder",
          elem_key: "loi",
          gate: "root_has",
          required: 1,
          current: 0,
          adapted_copy: false,
        },
        {
          art_id: "void-seal",
          art_name: "Void Seal",
          elem: "fire",
          elem_key: "hoa",
          gate: "root_lacks",
          required: 0,
          current: 45,
          adapted_copy: false,
        },
      ],
      phantom_companion_sources: ["tree:42"],
      dead_healing: true,
      stance_clashes: [
        {
          art_a: "mountain-stance",
          art_b: "iron-hide-stance",
          name_a: "Mountain Stance",
          name_b: "Iron Hide Stance",
          group: "earth_stance",
          reason: "same_group",
        },
      ],
      scoped_matches: [
        {
          source_id: "tree:18",
          source_name: "Ice Vein Notable",
          stat: "attack_pct",
          scope: ["ice"],
          matched_art_ids: [],
          matched_art_count: 0,
          inactive: true,
        },
      ],
      clock_conflict_summaries: ["Read Aloud (7.5s > 6.0s)"],
      stat_override_summaries: ["Block Rating: 107 -> 0 (Keen Edge)"],
      error_count: 6,
      warning_count: 3,
      is_clean: false,
    });

    const items = buildPreflightBadgeItems(dto, "en");
    const byId = new Map(items.map((it) => [it.id, it]));

    const zero = byId.get("zero-offense");
    assert.ok(zero);
    assert.equal(zero.tone, "error");
    assert.equal(zero.targetKind, "fight");
    assert.equal(zero.targetSection, "formation");

    const stripped = byId.get("stripped-fire-palm");
    assert.ok(stripped);
    assert.equal(stripped.tone, "error");
    assert.equal(stripped.icon, "strike");
    assert.equal(stripped.targetKind, "dao_do");
    assert.match(stripped.label, /Fire Palm/);

    const rootHas = byId.get("root-lock-thunder-strike");
    assert.ok(rootHas);
    assert.equal(rootHas.tone, "error");
    assert.equal(rootHas.icon, "lock");
    assert.match(rootHas.label, /needs Thunder/);

    const rootLacks = byId.get("root-lock-void-seal");
    assert.ok(rootLacks);
    assert.equal(rootLacks.tone, "error");
    assert.match(rootLacks.label, /forbids Fire/);

    const phantom = byId.get("phantom-companions");
    assert.ok(phantom);
    assert.equal(phantom.tone, "error");
    assert.equal(phantom.targetKind, "beasts");

    const deadHeal = byId.get("dead-healing");
    assert.ok(deadHeal);
    assert.equal(deadHeal.tone, "error");
    assert.equal(deadHeal.targetKind, "inventory");

    const clash = byId.get("stance-clash-0");
    assert.ok(clash);
    assert.equal(clash.tone, "warn");
    assert.equal(clash.targetKind, "fight");

    const scoped = byId.get("scoped-inactive-0");
    assert.ok(scoped);
    assert.equal(scoped.tone, "warn");
    assert.equal(scoped.targetKind, "dao_do");

    assert.ok(byId.get("clock-conflict-0")?.tone === "warn");
    assert.ok(byId.get("stat-override-0")?.tone === "error");
    assert.ok(byId.get("active-arts-ratio")?.tone === "neutral");
    assert.equal(byId.get("all-clear"), undefined);

    // VI and ZH localization smoke checks
    const vi = buildPreflightBadgeItems(dto, "vi");
    assert.ok(vi.some((b) => b.id === "zero-offense" && b.label.includes("Không có pháp thuật")));
    assert.ok(vi.some((b) => b.id === "root-lock-thunder-strike" && b.label.includes("Lôi")));
    assert.ok(vi.some((b) => b.id === "dead-healing" && b.label.includes("hồi phục")));

    const zh = buildPreflightBadgeItems(dto, "zh_CN");
    assert.ok(zh.some((b) => b.id === "zero-offense" && b.label.includes("缺少攻伐术法")));
    assert.ok(zh.some((b) => b.id === "root-lock-thunder-strike" && b.label.includes("雷")));
    assert.ok(zh.some((b) => b.id === "phantom-companions" && b.label.includes("灵兽")));
  });

  it("renders <BuildPreflightStrip /> cleanly via SSR with painted icons and test IDs", () => {
    const items = buildPreflightBadgeItems(
      basePreflight({
        has_zero_offense: true,
        error_count: 1,
        is_clean: false,
      }),
      "en",
    );
    const html = renderToStaticMarkup(
      createElement(BuildPreflightStrip, {
        items,
        lang: "en",
        testId: "character-build-preflight",
      }),
    );
    assert.match(html, /data-testid="character-build-preflight"/);
    assert.match(html, /data-testid="preflight-badge-zero-offense"/);
    assert.match(html, /data-tone="error"/);
    assert.match(html, /badge_warn_brass\.png/);
    assert.match(html, /1 critical/);

    const cleanHtml = renderToStaticMarkup(
      createElement(BuildPreflightStrip, {
        items: buildPreflightBadgeItems(basePreflight(), "zh_CN"),
        lang: "zh_CN",
        testId: "character-build-preflight",
      }),
    );
    assert.match(cleanHtml, /data-testid="preflight-badge-all-clear"/);
    assert.match(cleanHtml, /全部就绪/);
    assert.match(cleanHtml, /badge_verdict_yes\.png/);
  });

  it("R2 P1-6: routes technique IDs starting with 'i' to fight/formation and item IDs (/^i\\d+$/i) to inventory", () => {
    const dto = basePreflight({
      is_clean: false,
      warning_count: 3,
      scoped_matches: [
        {
          source_id: "iron-hide-manual",
          source_name: "Iron Hide Manual",
          stat: "ward_pct",
          scope: ["earth"],
          matched_art_ids: [],
          matched_art_count: 0,
          inactive: true,
        },
        {
          source_id: "indigo-vat-canon",
          source_name: "Indigo Vat Canon",
          stat: "attack_pct",
          scope: ["water"],
          matched_art_ids: [],
          matched_art_count: 0,
          inactive: true,
        },
        {
          source_id: "i42",
          source_name: "Azure Jade Pendant",
          stat: "crit_pct",
          scope: ["sword"],
          matched_art_ids: [],
          matched_art_count: 0,
          inactive: true,
        },
      ],
    });
    const items = buildPreflightBadgeItems(dto, "en");
    const ironHide = items.find((b) => b.id === "scoped-inactive-0");
    const indigoVat = items.find((b) => b.id === "scoped-inactive-1");
    const itemI42 = items.find((b) => b.id === "scoped-inactive-2");
    assert.equal(ironHide?.targetKind, "fight");
    assert.equal(ironHide?.targetSection, "formation");
    assert.equal(indigoVat?.targetKind, "fight");
    assert.equal(indigoVat?.targetSection, "formation");
    assert.equal(itemI42?.targetKind, "inventory");
    assert.equal(itemI42?.targetSection, undefined);
  });
});
