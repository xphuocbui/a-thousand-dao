/**
 * Wave 13 Stage S2 Sub-Lane 7A static GLSL ES 3.00 / WebGL2 UB & shader parity tests
 * (`RC607-P1-03`, `RC607-P3-02`, `RC607-P3-03`, `RC607-P3-04`, `RC607-P3-06`).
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
const RENDER_DIR = path.resolve(HERE, "../src/render");
const UI_HUD_PATH = path.resolve(HERE, "../../../../assets/data/ui_hud.json");

const { DEFAULT_SMOKE_CONFIG } = await import("../src/render/map/map_alive_accents.js");
const { MARKER_FRAG, TERRAIN_FRAG } = await import("../src/render/map/map_shaders.js");

const SHADER_FILES_7A = [
  "spike_scene.ts",
  "map/map_alive_accents.ts",
  "map/map_essence_weave_shader.ts",
  "map/map_shaders.ts",
  "map/map_terrain_shader.ts",
  "map/map_marker_art.ts",
] as const;

function extractGlslBlocks(tsSource: string): string[] {
  const blocks: string[] = [];
  const re = /\/\*\s*glsl\s*\*\/\s*`([\s\S]*?)`/g;
  for (let m = re.exec(tsSource); m !== null; m = re.exec(tsSource)) {
    blocks.push(m[1] ?? "");
  }
  return blocks;
}

function splitTopLevelArgs(argsStr: string): string[] {
  const out: string[] = [];
  let depth = 0;
  let start = 0;
  for (let i = 0; i < argsStr.length; i += 1) {
    const ch = argsStr[i];
    if (ch === "(") depth += 1;
    else if (ch === ")") depth -= 1;
    else if (ch === "," && depth === 0) {
      out.push(argsStr.slice(start, i).trim());
      start = i + 1;
    }
  }
  out.push(argsStr.slice(start).trim());
  return out;
}

function findSmoothstepCalls(glsl: string): Array<readonly [string, string, string]> {
  const calls: Array<readonly [string, string, string]> = [];
  const re = /\bsmoothstep\s*\(/g;
  for (let m = re.exec(glsl); m !== null; m = re.exec(glsl)) {
    let i = m.index + m[0].length;
    let depth = 1;
    const start = i;
    while (i < glsl.length && depth > 0) {
      if (glsl[i] === "(") depth += 1;
      else if (glsl[i] === ")") depth -= 1;
      i += 1;
    }
    const args = splitTopLevelArgs(glsl.slice(start, i - 1));
    if (args.length === 3) {
      calls.push([args[0]!, args[1]!, args[2]!]);
    }
  }
  return calls;
}

function parseNumericLiteral(expr: string): number | null {
  const cleaned = expr.trim();
  if (/^-?\d+(\.\d+)?$/.test(cleaned)) return Number(cleaned);
  return null;
}

describe("Wave 13 7A GLSL ES 3.00 UB & shader invariants", () => {
  it("RC607-P1-03: zero reversed smoothstep(hi, lo) and zero derivative calls after conditional discard across all 7A shaders", () => {
    let totalBlocks = 0;
    let totalSmoothsteps = 0;

    for (const rel of SHADER_FILES_7A) {
      const src = fs.readFileSync(path.join(RENDER_DIR, rel), "utf8");
      const blocks = extractGlslBlocks(src);
      assert.ok(blocks.length > 0, `${rel} must contain GLSL shader blocks`);
      totalBlocks += blocks.length;

      for (const glsl of blocks) {
        // 1. Check all smoothstep(edge0, edge1, x) calls for reversed endpoints.
        for (const [e0, e1] of findSmoothstepCalls(glsl)) {
          totalSmoothsteps += 1;
          const n0 = parseNumericLiteral(e0);
          const n1 = parseNumericLiteral(e1);
          if (n0 !== null && n1 !== null) {
            assert.ok(n0 < n1, `${rel}: reversed smoothstep(${e0}, ${e1}, ...) violates GLSL ES 3.00 §8.3`);
          }
          // Also catch `smoothstep(expr, 0.0, ...)` where edge1 is 0.0 and edge0 is positive-looking.
          if (n1 === 0 && n0 === null && !e0.startsWith("-")) {
            assert.fail(`${rel}: reversed smoothstep(${e0}, 0.0, ...) violates GLSL ES 3.00 §8.3`);
          }
          // Also catch `smoothstep(1.0, mix(0.18, 0.08, ...), ...)` where edge0 is 1.0 and edge1 < 1.0.
          if (n0 === 1 && n1 === null && /mix\(\s*0\.\d+/.test(e1)) {
            assert.fail(`${rel}: reversed smoothstep(1.0, ${e1}, ...) violates GLSL ES 3.00 §8.3`);
          }
        }

        // 2. Check main() body for fwidth/dFdx/dFdy after conditional discard;.
        const mainIdx = glsl.indexOf("void main()");
        if (mainIdx >= 0) {
          const body = glsl.slice(mainIdx);
          const discardIdx = body.search(/if\s*\([^)]*\)[^{;]*discard\s*;/);
          if (discardIdx >= 0) {
            const afterDiscard = body.slice(discardIdx);
            assert.equal(
              /\b(fwidth|dFdx|dFdy)\s*\(/.test(afterDiscard),
              false,
              `${rel}: derivative call (fwidth/dFdx/dFdy) after conditional discard violates GLSL ES 3.00 §8.8`,
            );
          }
        }
      }
    }

    assert.ok(totalBlocks >= 12);
    assert.ok(totalSmoothsteps >= 30);
  });

  it("RC607-P3-02 & RC607-P3-03: chimney smoke defaults match assets/data/ui_hud.json and exclude market; docstring aligns with great_project", () => {
    const rawHud = JSON.parse(fs.readFileSync(UI_HUD_PATH, "utf8")) as {
      greybox: {
        alive: { smoke: { kinds: string[]; puffs: number; period_s: number; from_px: number; rise: number; size: number; drift: number; alpha: number } };
        place_symbols: { px: Record<string, number> };
      };
    };
    const smoke = rawHud.greybox.alive.smoke;
    assert.equal(DEFAULT_SMOKE_CONFIG.kinds.has("market"), false, "market must not emit chimney smoke");
    for (const k of smoke.kinds) {
      assert.equal(DEFAULT_SMOKE_CONFIG.kinds.has(k), true, `missing smoke kind ${k}`);
    }
    assert.equal(DEFAULT_SMOKE_CONFIG.puffs, smoke.puffs);
    assert.equal(DEFAULT_SMOKE_CONFIG.periodS, smoke.period_s);
    assert.equal(DEFAULT_SMOKE_CONFIG.fromPx, smoke.from_px);
    assert.equal(DEFAULT_SMOKE_CONFIG.rise, smoke.rise);
    assert.equal(DEFAULT_SMOKE_CONFIG.size, smoke.size);
    assert.equal(DEFAULT_SMOKE_CONFIG.drift, smoke.drift);
    assert.equal(DEFAULT_SMOKE_CONFIG.alpha, smoke.alpha);
    assert.equal(DEFAULT_SMOKE_CONFIG.symbolPx["great_seat"], rawHud.greybox.place_symbols.px["great_seat"]);
    assert.equal(DEFAULT_SMOKE_CONFIG.symbolPx["city"], rawHud.greybox.place_symbols.px["city"]);

    const accentsSrc = fs.readFileSync(path.join(RENDER_DIR, "map/map_alive_accents.ts"), "utf8");
    assert.equal(accentsSrc.includes("Wars, and Calamities"), false, "stale Wars/Calamities docstring removed");
  });

  it("RC607-P3-04 & RC607-P3-06: terrain outsideDistTiles scales by uGridSize vector and MARKER_FRAG uses exact piecewise srgbToLin", () => {
    assert.ok(TERRAIN_FRAG.includes("length(outsideUv * uGridSize)"), "outsideDistTiles must scale x/y independently by uGridSize");
    assert.equal(TERRAIN_FRAG.includes("* max(uGridSize.x, uGridSize.y)"), false);
    assert.ok(MARKER_FRAG.includes("step(vec3(0.04045), x)"), "MARKER_FRAG must use exact piecewise srgbToLin");
    assert.equal(MARKER_FRAG.includes("vec3(2.2)"), false);
  });
});
