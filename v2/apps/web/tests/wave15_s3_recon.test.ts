/**
 * Wave 15 S3-Recon regression test:
 * `FormationBoard.tsx` strictly filters Fight Prep talismans to `"prep_offense"` / `"prep_defense"`
 * via `filterPrepTalismans`, rejecting empty `use_kind` and non-prep talismans so Rust
 * `set_fight_prep` never receives an invalid/empty `use_kind` item.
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
const FIGHT_DIR = path.resolve(HERE, "../src/ui/windows/fight");

const { filterPrepTalismans, resolveTalismanUseKind } = await import(
  "../src/ui/windows/fight/formation_board_helpers.js"
);
const { hydratePrepTalismanId } = await import(
  "../src/ui/windows/fight/formation_prep_logic.js"
);

describe("Wave 15 S3-Recon FormationBoard fight-prep use_kind contract", () => {
  const jsonPath = path.join(REPO_ROOT, "assets", "data", "crafting_talismans.json");
  const raw = JSON.parse(fs.readFileSync(jsonPath, "utf8")) as {
    talismans: Array<{ id: string; use?: string }>;
  };
  const shippedUseMap = new Map<string, string>(
    raw.talismans
      .filter((t) => typeof t.use === "string" && t.use.length > 0)
      .map((t) => [t.id.toLowerCase(), t.use as string]),
  );

  const makeTal = (
    item_id: string,
    template_id: string | null,
    use_kind: string,
    extra: Partial<{ charges: number; is_phu_bao: boolean; reserved: boolean; consigned: boolean }> = {},
  ) => ({
    item_id,
    name: item_id,
    template_id,
    use_kind,
    charges: extra.charges ?? 2,
    is_phu_bao: extra.is_phu_bao ?? false,
    reserved: extra.reserved ?? false,
    consigned: extra.consigned ?? false,
  });

  it("rejects empty, whitespace, and non-prep use_kind talismans while resolving shipped prep templates", () => {
    const owned = [
      makeTal("off_dto", "liet_hoa_phu", "prep_offense"),
      makeTal("off_map", "canh_kim_phu", ""),
      makeTal("def_dto", "thiet_cot_phu", "prep_defense"),
      makeTal("def_map", "huyen_thuan_phu", "   "),
      makeTal("unknown_empty", "mystery_scroll", ""),
      makeTal("combat_tal", "hoa_cau", "combat_art"),
      makeTal("breakthrough_tal", "pha_canh", "breakthrough"),
      makeTal("pb_tal", "liet_hoa_phu", "prep_offense", { is_phu_bao: true }),
      makeTal("zero_charges", "liet_hoa_phu", "prep_offense", { charges: 0 }),
      makeTal("reserved_def", "thiet_cot_phu", "prep_defense", { reserved: true }),
      makeTal("consigned_def", "thiet_cot_phu", "prep_defense", { consigned: true }),
    ];

    const off = filterPrepTalismans(owned, shippedUseMap, "prep_offense");
    const def = filterPrepTalismans(owned, shippedUseMap, "prep_defense");

    assert.deepEqual(
      off.map((t) => t.item_id),
      ["off_dto", "off_map"],
    );
    assert.deepEqual(
      def.map((t) => t.item_id),
      ["def_dto", "def_map"],
    );
    assert.equal(resolveTalismanUseKind(owned[4]!, shippedUseMap), "");
    assert.equal(hydratePrepTalismanId("unknown_empty", off), "");
    assert.equal(hydratePrepTalismanId("unknown_empty", def), "");
    assert.equal(hydratePrepTalismanId("off_map", off), "off_map");
  });

  it("wires FormationBoard.tsx strictly through filterPrepTalismans without empty use_kind fallback", () => {
    const boardSrc = fs.readFileSync(path.join(FIGHT_DIR, "FormationBoard.tsx"), "utf8");
    assert.ok(boardSrc.includes('filterPrepTalismans(ownedTalismans, talismanUseMap, "prep_offense", playerRealmIndex)'));
    assert.ok(boardSrc.includes('filterPrepTalismans(ownedTalismans, talismanUseMap, "prep_defense", playerRealmIndex)'));
    assert.equal(boardSrc.includes("kind.length === 0"), false);
  });
});
