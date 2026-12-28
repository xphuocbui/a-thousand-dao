/**
 * Wave 13 Sub-Lane `8B` P1 regression test (`RC608-P1-29`, `RC608-P2-23`, `RC608-P2-32`):
 * - Bubble-phase Escape guard respects IME (`isComposing` & `keyCode === 229`), text inputs,
 *   already-handled events, and higher-z shell overlays/tooltips.
 * - Zero capture-phase `keydown` Escape listeners remain across all 8B windows.
 * - Fight/DaoDo l10n helpers localize `vi` and `zh_CN`; `AutopsyPanel` passes `l10n` to
 *   both `<BreakdownTable>` calls and gates `Rematch` on `locked`.
 * - `fight/art_icon_set.ts` is strict LF (`0` CR).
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
const WINDOWS_DIR = path.resolve(HERE, "../src/ui/windows");

const { shouldIgnoreWindowEscape } = await import("../src/ui/windows/fight/escape_guard.js");
const { formatVerdictCopy, localizedEndingVerb, localizedRealmLabel, trFight } = await import(
  "../src/ui/windows/fight/fight_l10n.js"
);

describe("Wave 13 8B RC608-P1-29 Escape guard, Fight/DaoDo l10n & LF hygiene", () => {
  it("stands down on IME composition, keyCode 229, text inputs, defaultPrevented, and higher-z overlays", () => {
    const noOverlay = { querySelector: () => null };
    const withModal = { querySelector: () => ({}) };

    assert.equal(shouldIgnoreWindowEscape({ key: "Escape", isComposing: true }, null, noOverlay), true);
    assert.equal(shouldIgnoreWindowEscape({ key: "Escape", keyCode: 229 }, null, noOverlay), true);
    assert.equal(shouldIgnoreWindowEscape({ key: "Escape", defaultPrevented: true }, null, noOverlay), true);
    assert.equal(shouldIgnoreWindowEscape({ key: "Escape" }, { tagName: "INPUT" }, noOverlay), true);
    assert.equal(shouldIgnoreWindowEscape({ key: "Escape" }, null, withModal), true);
    assert.equal(shouldIgnoreWindowEscape({ key: "Escape" }, null, noOverlay), false);
  });

  it("localizes Fight realm/verdict copy across en, vi, and zh_CN", () => {
    assert.equal(trFight("vi", "Replay", "Phát lại", "回放"), "Phát lại");
    assert.equal(trFight("zh_CN", "Replay", "Phát lại", "回放"), "回放");
    assert.equal(localizedRealmLabel(2, "vi"), "Kết Đan");
    assert.equal(localizedRealmLabel(2, "zh_CN"), "结丹");
    assert.equal(localizedEndingVerb(2, "zh_CN"), "遁走");
    const copy = formatVerdictCopy({
      lang: "vi",
      ending: 0,
      durSec: 12.5,
      won: true,
      draw: false,
      playerName: "Lâm",
      foeName: "Trần",
      kindShare: 60,
      topKindLabel: "Hỏa",
      topArtLabel: "Hỏa Cầu",
      artShare: 45,
      dealtFinal: 400,
      takenFinal: 150,
      firstQiDryMs: null,
      qiEnd: 80,
      qiMax: 120,
      firstHeavyMs: 3200,
    });
    assert.ok(copy.headline.includes("Hạ gục") && copy.headline.includes("bạn thắng"));
  });

  it("removes all capture-phase Escape listeners in 8B, passes l10n to BreakdownTable, and enforces LF on art_icon_set.ts", () => {
    const dirs = ["abode", "beasts", "character", "dao_do", "fight", "inventory", "refining", "talismans", "tribulation"];
    for (const dir of dirs) {
      const fullDir = path.join(WINDOWS_DIR, dir);
      for (const name of fs.readdirSync(fullDir)) {
        if (!name.endsWith(".ts") && !name.endsWith(".tsx")) continue;
        const src = fs.readFileSync(path.join(fullDir, name), "utf8");
        if (dir === "inventory" && name === "InventoryDetailVerbs.tsx") {
          assert.ok(src.includes("if (armed === null && chooser === \"none\") return undefined;"), "InventoryDetailVerbs capture Escape must only arm while confirm/chooser is open");
          continue;
        }
        assert.ok(
          !/addEventListener\(\s*["']keydown["'][^)]*,\s*true\s*\)/.test(src),
          `capture-phase keydown found in ${dir}/${name}`,
        );
      }
    }

    const autopsySrc = fs.readFileSync(path.join(WINDOWS_DIR, "fight", "AutopsyPanel.tsx"), "utf8");
    const allBreakdowns = autopsySrc.match(/<BreakdownTable\b[^>]*>/g) ?? [];
    const l10nMatches = autopsySrc.match(/<BreakdownTable\b[^>]*\bl10n=\{(?:l10n|autopsyL10n)\}/g) ?? [];
    assert.ok(allBreakdowns.length >= 1, "AutopsyPanel must render BreakdownTable on Tab 2");
    assert.equal(l10nMatches.length, allBreakdowns.length, "every BreakdownTable instance must pass l10n");
    assert.ok(autopsySrc.includes("disabled={locked || busy}"));

    const artIconRaw = fs.readFileSync(path.join(WINDOWS_DIR, "fight", "art_icon_set.ts"), "utf8");
    assert.equal(artIconRaw.includes("\r"), false, "fight/art_icon_set.ts must be strict LF (0 CR)");
  });
});
