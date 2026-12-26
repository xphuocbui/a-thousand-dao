/**
 * Wave 13 Sub-Lane `8B` P0 regression test (`RC608-P0-02`):
 * Dao Do NPC inspection stays fail-closed `readOnly`, resets state on subject switch,
 * and forwards `personId` to `fetchDaoSeedPurities` so inspecting an NPC never mutates
 * or leaks player Dao Do state.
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
const DAO_DIR = path.resolve(HERE, "../src/ui/windows/dao_do");

const { computeDaoReadOnly, fetchDaoSeedPurities } = await import(
  "../src/ui/windows/dao_do/dao_logic.js"
);

describe("Wave 13 8B RC608-P0-02 Dao Do NPC readOnly & isolation", () => {
  it("fails closed when inspecting an explicit subject before state loads", () => {
    assert.equal(computeDaoReadOnly(false, "p42", null, null), true);
    assert.equal(computeDaoReadOnly(false, "p42", null, "p1"), true);
    assert.equal(computeDaoReadOnly(false, "p42", { is_player: false }, "p1"), true);
  });

  it("unlocks mutations only for the confirmed player subject when not locked", () => {
    assert.equal(computeDaoReadOnly(false, null, null, null), false);
    assert.equal(computeDaoReadOnly(false, null, { is_player: true }, "p1"), false);
    assert.equal(computeDaoReadOnly(false, "p1", { is_player: true }, "p1"), false);
    assert.equal(computeDaoReadOnly(false, "p1", null, "p1"), false);
    assert.equal(computeDaoReadOnly(true, null, { is_player: true }, "p1"), true);
    assert.equal(computeDaoReadOnly(false, null, { is_player: false }, "p1"), true);
  });

  it("forwards subject personId in fetchDaoSeedPurities wire request", async () => {
    const sent: string[] = [];
    const fakeClient = {
      async post(env: { payloadJson: string }) {
        sent.push(env.payloadJson);
        return {
          ok: true as const,
          payloadJson: JSON.stringify({
            kind: "character_detail",
            stats: [{ key: "linh_can_hoa", total: 88 }],
          }),
        };
      },
    };
    const purities = await fetchDaoSeedPurities(fakeClient as never, "p42");
    assert.equal(sent.length, 1);
    const req = JSON.parse(sent[0] ?? "{}") as { view?: { person_id?: string | null } };
    assert.equal(req.view?.person_id, "p42");
    assert.equal(purities["hoa"], 88);
  });

  it("resets transient modal/selection state on subjectPersonId switch in useDaoSession", () => {
    const sessionSrc = fs.readFileSync(path.join(DAO_DIR, "use_dao_session.ts"), "utf8");
    const screenSrc = fs.readFileSync(path.join(DAO_DIR, "DaoDoScreen.tsx"), "utf8");
    assert.ok(sessionSrc.includes("setActiveWay(null)"));
    assert.ok(sessionSrc.includes("setPlannedRoute([])"));
    assert.ok(sessionSrc.includes("setGlimpseModalOpen(false)"));
    assert.ok(screenSrc.includes("fetchDaoSeedPurities(b.client, subjectPersonId)"));
  });
});
