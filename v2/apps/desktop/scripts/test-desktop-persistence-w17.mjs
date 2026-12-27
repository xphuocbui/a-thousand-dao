/* global Buffer */
/**
 * Wave 17 Sub-Lane 6 regression suite (`RC17-6-01`, `RC17-6-02`).
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import test from "node:test";
import { desktopRoot, makeTtd2, withTempDir } from "./persistence-test-fixtures.mjs";
import { RSS_BUDGET_MIB } from "./release-rss-check.mjs";
import { validateBuildFlavorPreflight } from "./smoke-packaged.mjs";
import { resolveVerificationPlan } from "./verify_packaged_release.mjs";

const require = createRequire(import.meta.url);
const slots = require(path.join(desktopRoot, "dist", "main", "save-slots.js"));

const makeValid = (label, year = 1200, season = 1) =>
  makeTtd2({ schema_version: 1, year, season, seed: "11", label });

test("rc17_6_01_verify_packaged_release_retail_vs_smoke_modes_satisfiable", () => {
  assert.equal(RSS_BUDGET_MIB, 1400.0, "standing desktop RSS budget must remain 1,400 MiB");

  const defaultPlan = resolveVerificationPlan();
  const retailPlan = resolveVerificationPlan({ allowSmokeBuild: false });
  assert.deepEqual(defaultPlan, retailPlan);
  assert.equal(retailPlan.mode, "retail");
  assert.equal(retailPlan.requireSmokeBuild, false);
  assert.equal(retailPlan.runSmoke, false);
  assert.equal(retailPlan.runRss, false);
  assert.equal(retailPlan.smokeSkipReason, "retail_build_no_smoke_hook");
  assert.equal(retailPlan.rssSkipReason, "retail_build_no_staged_fixtures");
  assert.equal(
    validateBuildFlavorPreflight({ smokeBuild: false }, { requireSmokeBuild: retailPlan.requireSmokeBuild }).ok,
    true,
  );
  assert.equal(
    validateBuildFlavorPreflight({ smokeBuild: true }, { requireSmokeBuild: retailPlan.requireSmokeBuild }).ok,
    false,
  );
  assert.equal(
    validateBuildFlavorPreflight(null, { requireSmokeBuild: retailPlan.requireSmokeBuild, asarSmokeBuild: true }).ok,
    false,
  );

  const smokePlan = resolveVerificationPlan({ allowSmokeBuild: true });
  assert.equal(smokePlan.mode, "smoke");
  assert.equal(smokePlan.requireSmokeBuild, true);
  assert.equal(smokePlan.runSmoke, true);
  assert.equal(smokePlan.runRss, true);
  assert.equal(smokePlan.smokeSkipReason, null);
  assert.equal(smokePlan.rssSkipReason, null);
  assert.equal(
    validateBuildFlavorPreflight({ smokeBuild: true }, { requireSmokeBuild: smokePlan.requireSmokeBuild }).ok,
    true,
  );
  assert.equal(
    validateBuildFlavorPreflight({ smokeBuild: false }, { requireSmokeBuild: smokePlan.requireSmokeBuild }).ok,
    false,
  );
});

test("rc17_6_02_list_save_slots_recovers_bak_only_slot_after_quarantine", () => {
  withTempDir("ttd-w17-6-02-", (dir) => {
    const slot1Bak = makeValid("S1-BAK", 1200, 1);
    const slot2Primary = makeValid("S2-PRIMARY", 1205, 2);
    const slot2Bak = makeValid("S2-BAK", 1201, 1);
    const slot3Variant = makeValid("S3-VARIANT", 1209, 3);
    const slot3Bak = makeValid("S3-BAK", 1202, 1);
    const slot4ExactBak = makeValid("S4-EXACT-BAK", 1210, 4);
    const slot4VariantBak = makeValid("S4-VARIANT-BAK", 1203, 1);
    const slot6Bak = makeValid("S6-BAK", 1215, 2);

    fs.writeFileSync(path.join(dir, "slot_1.ttd2.bak"), slot1Bak);
    fs.writeFileSync(path.join(dir, "slot_2.ttd2"), slot2Primary);
    fs.writeFileSync(path.join(dir, "slot_2.ttd2.bak"), slot2Bak);
    // Give backup a newer mtime than primary to ensure rank strictly dominates mtime.
    fs.utimesSync(path.join(dir, "slot_2.ttd2"), 1_700_000_000, 1_700_000_000);
    fs.utimesSync(path.join(dir, "slot_2.ttd2.bak"), 1_700_000_900, 1_700_000_900);

    fs.writeFileSync(path.join(dir, "slot_3.TTD2"), slot3Variant);
    fs.writeFileSync(path.join(dir, "slot_3.ttd2.bak"), slot3Bak);
    fs.writeFileSync(path.join(dir, "slot_5.ttd2.bak"), Buffer.from("CORRUPT-BAK"));
    fs.writeFileSync(path.join(dir, "slot_6.ttd2"), Buffer.from("CORRUPT-PRIMARY"));
    fs.writeFileSync(path.join(dir, "slot_6.ttd2.bak"), slot6Bak);

    const beforeQuarantine = slots.listSaveSlots(dir);
    assert.deepEqual(
      beforeQuarantine.map((s) => s.slot_id),
      ["slot_1", "slot_2", "slot_3", "slot_6"],
    );
    assert.equal(beforeQuarantine.find((s) => s.slot_id === "slot_1")?.year, 1200);
    assert.equal(beforeQuarantine.find((s) => s.slot_id === "slot_2")?.year, 1205);
    assert.equal(beforeQuarantine.find((s) => s.slot_id === "slot_3")?.year, 1209);
    assert.equal(beforeQuarantine.find((s) => s.slot_id === "slot_6")?.year, 1215);
    assert.equal(slots.readSaveSlot(dir, "slot_1"), slot1Bak.toString("base64"));

    // Simulate `quarantineRejectedSaves` moving corrupt primary `slot_6.ttd2` out of `saves/`.
    fs.rmSync(path.join(dir, "slot_6.ttd2"));
    const afterQuarantine = slots.listSaveSlots(dir);
    assert.deepEqual(
      afterQuarantine.map((s) => s.slot_id),
      ["slot_1", "slot_2", "slot_3", "slot_6"],
    );
    assert.equal(afterQuarantine.find((s) => s.slot_id === "slot_6")?.year, 1215);
    assert.equal(slots.readSaveSlot(dir, "slot_6"), slot6Bak.toString("base64"));

    // Verify exact `.ttd2.bak` (rank 1) beats case-variant `.TTD2.BAK` (rank 0) on case-sensitive dirs.
    const exactFile = path.join(dir, "s4_exact.bin");
    const variantFile = path.join(dir, "s4_variant.bin");
    fs.writeFileSync(exactFile, slot4ExactBak);
    fs.writeFileSync(variantFile, slot4VariantBak);
    fs.utimesSync(exactFile, 1_700_000_000, 1_700_000_000);
    fs.utimesSync(variantFile, 1_700_000_900, 1_700_000_900);
    const remap = (p) => {
      const base = path.basename(String(p));
      if (base === "slot_4.ttd2.bak") return exactFile;
      if (base === "slot_4.TTD2.BAK") return variantFile;
      return p;
    };
    const origReaddir = fs.readdirSync;
    const origLstat = fs.lstatSync;
    const origStat = fs.statSync;
    const origOpen = fs.openSync;
    fs.readdirSync = () => [
      { name: "slot_4.TTD2.BAK", isFile: () => true },
      { name: "slot_4.ttd2.bak", isFile: () => true },
    ];
    fs.lstatSync = (p, ...rest) => origLstat.call(fs, remap(p), ...rest);
    fs.statSync = (p, ...rest) => origStat.call(fs, remap(p), ...rest);
    fs.openSync = (p, ...rest) => origOpen.call(fs, remap(p), ...rest);
    try {
      const ranked = slots.listSaveSlots(dir);
      assert.equal(ranked.length, 1);
      assert.equal(ranked[0].slot_id, "slot_4");
      assert.equal(ranked[0].year, 1210, "exact .ttd2.bak must outrank newer case-variant .TTD2.BAK");
    } finally {
      fs.readdirSync = origReaddir;
      fs.lstatSync = origLstat;
      fs.statSync = origStat;
      fs.openSync = origOpen;
    }
  });
});
