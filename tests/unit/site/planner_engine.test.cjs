"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const path = require("node:path");

const PE = require(path.resolve(__dirname, "../../../site/planner/engine.js"));

function makeSyntheticCatalog() {
  const plannerData = {
    engine: {
      lib_constants: {
        slots_by_realm: [3, 4, 5, 6, 7],
        cooldown: 6.0
      }
    },
    rules: {
      elements: { variants_requires: {} },
      combat_belt: {
        quality_step: 0.15,
        pill_effect_pct_floor: 0.5,
        triggers: {
          hp_below: { read: "own.hp_share", op: "<=" },
          qi_below: { read: "own.qi_share", op: "<=" },
          debuffs_gte: { read: "own.cleansable", op: ">=" }
        }
      }
    },
    combat_belt_pills: [
      {
        id: "hoi_xuan_dan",
        name: { en: "Spring Revival Pill", vi: "Hồi Xuân Đan" },
        combat_belt: {
          trigger: "hp_below",
          threshold: 0.5,
          effect: "heal_hp_pct",
          belt_pill_mode: 1,
          value: 0.25,
          dan_doc: 1
        }
      },
      {
        id: "tinh_than_dan",
        name: { en: "Spirit Calming Pill", vi: "Tĩnh Thần Đan" },
        combat_belt: {
          trigger: "debuffs_gte",
          threshold: 2,
          effect: "cleanse_debuffs",
          belt_pill_mode: 3,
          value: 2,
          dan_doc: 1
        }
      }
    ],
    art_extras: {
      "escape-step": { escape: 1, cooldown: 10 },
      "talisman-ward": { is_talisman: true, cooldown: 8 }
    },
    side_trees: {
      templates: [
        { id: "tech_kim", nodes: [{ id: "n1", max_rank: 3 }] }
      ]
    }
  };

  const codexData = {
    tabs: {
      arts: [
        { id: "flying-sword", name: "Flying Sword", c_art: 2.0, cooldown: 3, element: "kim", tags: ["sword"] },
        { id: "phantom-sword", name: "Phantom Sword", c_art: 1.5, cooldown: 4, element: "kim", tags: ["sword"] },
        { id: "escape-step", name: "Cloud Escape", c_art: 0, cooldown: 10, element: "phong", tags: ["escape"] },
        { id: "talisman-ward", name: "Ward Talisman", c_art: 0, cooldown: 8, element: "tho", tags: ["talisman"] }
      ]
    }
  };

  const daoDoData = {
    starts: [{ key: "kim", idx: 0 }],
    nodes: [{ idx: 0, x: 0, y: 0 }],
    edges: [],
    masteries: {
      groups: [
        {
          id: "grp_sword",
          options: [
            { id: "opt_a", label: "A" },
            { id: "opt_b", label: "B" }
          ]
        },
        {
          id: "grp_ward",
          options: [
            { id: "opt_c", label: "C" },
            { id: "opt_d", label: "D" }
          ]
        }
      ],
      clusters: [
        { id: 10, groupIdx: 0, notableIds: [], nodeIds: [] },
        { id: 25, groupIdx: 1, notableIds: [], nodeIds: [] }
      ]
    }
  };

  return PE.createCatalog(plannerData, codexData, { ways: [] }, daoDoData);
}

function makeRichBuild(catalog) {
  return PE.normalizeBuild(
    {
      name: "Kiếm Tu 劍修 · Lôi Đạo 🔥",
      castId: "thoi_khinh_hong",
      realm: 3,
      stage: 2,
      root: {
        elements: { kim: 90, tho: 60 },
        variants: { loi: 75 }
      },
      thienPhu: {
        ngo_tinh: 88,
        can_cot: 72,
        than_hon: 81,
        khi_van: 64,
        dao_tam: 79,
        mi_luc: 53
      },
      perk: "sword_heart",
      traits: ["keen_eye", { id: "calm_mind", tier: 2 }],
      mainTech: { id: "dia_kim", layer: 9 },
      secondTech: { id: "huyen_tho", layer: 6 },
      auxTechs: [{ id: "afterimage-sword-canon", layer: 8 }],
      gear: [
        { kind: "named", id: "blade-thousand-cut-sword", slot: "weapon" },
        { kind: "custom", id: "custom_bell", base: "chuong", tier: 3, grade: 2, element: "kim", affixes: [] }
      ],
      arts: [
        { id: "flying-sword", enabled: true },
        { id: "phantom-sword", enabled: false },
        { id: "escape-step", enabled: true, free_slot_kind: "escape" },
        { id: "talisman-ward", enabled: false, free_slot_kind: "talisman" }
      ],
      primaryArtId: "flying-sword",
      diagram: { id: "truong_xa", level: 3, skill: 4, slotArts: ["flying-sword"] },
      talismans: ["hoa_cau", "kim_cuong"],
      companions: { beast: { id: "bach_ho" }, insect: null },
      daoDo: { startKey: "kim", allocated: [0, 3, 7] },
      daoDoMasteries: { "10": 1, "25": 0 },
      daoWays: [{ id: "kiem", nodes: [0, 1, 2], facet: "fast" }],
      sideTrees: {
        main: { templateId: "tech_kim", ranks: { n1: 3, n2: 1 } }
      },
      combatBelt: [
        { id: "hoi_xuan_dan", quality: 3 },
        { id: "tinh_than_dan", quality: 1 }
      ],
      config: {
        targetKind: "top_end",
        targetRealm: 3,
        wardActive: false,
        targetBurning: true,
        stance: "fierce",
        customTarget: { ward_pts: 900, body_pts: 250 }
      }
    },
    catalog
  );
}

test("encodeBuild -> decodeBuild preserves free_slot_kind on enabled and disabled arts", () => {
  const catalog = makeSyntheticCatalog();
  const build = makeRichBuild(catalog);

  const code = PE.encodeBuild(build);
  assert.ok(code.startsWith("b1."), "share code must use b1. prefix");

  const decoded = PE.decodeBuild(code, catalog);
  assert.ok(decoded, "decodeBuild must succeed");
  assert.deepStrictEqual(decoded.arts, [
    { id: "flying-sword", enabled: true },
    { id: "phantom-sword", enabled: false },
    { id: "escape-step", enabled: true, free_slot_kind: "escape" },
    { id: "talisman-ward", enabled: false, free_slot_kind: "talisman" }
  ]);
});

test("encodeBuild -> decodeBuild semantic round-trip preserves masteries, side trees, belt quality, and Unicode names", () => {
  const catalog = makeSyntheticCatalog();
  const build = makeRichBuild(catalog);

  const code = PE.encodeBuild(build);
  const decoded = PE.decodeBuild(code, catalog);
  assert.ok(decoded);

  assert.strictEqual(decoded.name, "Kiếm Tu 劍修 · Lôi Đạo 🔥");
  assert.strictEqual(decoded.castId, build.castId);
  assert.strictEqual(decoded.realm, 3);
  assert.strictEqual(decoded.stage, 2);
  assert.deepStrictEqual(decoded.root, build.root);
  assert.deepStrictEqual(decoded.thienPhu, build.thienPhu);
  assert.strictEqual(decoded.perk, "sword_heart");
  assert.deepStrictEqual(decoded.traits, build.traits);
  assert.deepStrictEqual(decoded.mainTech, build.mainTech);
  assert.deepStrictEqual(decoded.secondTech, build.secondTech);
  assert.deepStrictEqual(decoded.auxTechs, build.auxTechs);
  assert.deepStrictEqual(decoded.gear, build.gear);
  assert.strictEqual(decoded.primaryArtId, "flying-sword");
  assert.deepStrictEqual(decoded.diagram, build.diagram);
  assert.deepStrictEqual(decoded.talismans, build.talismans);
  assert.deepStrictEqual(decoded.companions, build.companions);
  assert.deepStrictEqual(decoded.daoDo, build.daoDo);
  assert.deepStrictEqual(decoded.daoDoMasteries, { "10": 1, "25": 0 });
  assert.deepStrictEqual(decoded.daoWays, build.daoWays);
  assert.deepStrictEqual(decoded.sideTrees, {
    main: { templateId: "tech_kim", ranks: { n1: 3, n2: 1 } }
  });
  assert.deepStrictEqual(decoded.combatBelt, [
    { id: "hoi_xuan_dan", quality: 3 },
    { id: "tinh_than_dan", quality: 1 }
  ]);
  assert.strictEqual(decoded.config.targetKind, "top_end");
  assert.strictEqual(decoded.config.wardActive, false);
  assert.strictEqual(decoded.config.targetBurning, true);
  assert.strictEqual(decoded.config.customTarget.ward_pts, 900);
  assert.strictEqual(decoded.config.customTarget.body_pts, 250);

  // Re-encoding decoded build is idempotent
  assert.strictEqual(PE.encodeBuild(decoded), code);
});

test("decodeBuild remains 100% backward compatible with legacy share codes (with and without b1. prefix)", () => {
  const catalog = makeSyntheticCatalog();
  const legacyPayload = {
    n: "Legacy Sword",
    r: 2,
    s: 1,
    rt: { elements: { kim: 80 }, variants: {} },
    tp: [70, 60, 65, 50, 60, 45],
    mt: ["dia_kim", 7],
    gr: [{ kind: "named", id: "blade-thousand-cut-sword" }],
    ar: ["flying-sword", ["phantom-sword", 0], ["escape-step", 1]],
    dd: { startKey: "kim", allocated: [0] },
    dw: [{ id: "kiem", nodes: [0] }],
    cf: { targetKind: "typical", targetRealm: 2 }
  };
  const b64u = Buffer.from(JSON.stringify(legacyPayload), "utf8")
    .toString("base64")
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");

  for (const code of ["b1." + b64u, b64u]) {
    const decoded = PE.decodeBuild(code, catalog);
    assert.ok(decoded, `expected legacy code to decode (${code.slice(0, 6)})`);
    assert.strictEqual(decoded.name, "Legacy Sword");
    assert.strictEqual(decoded.realm, 2);
    assert.deepStrictEqual(decoded.arts, [
      { id: "flying-sword", enabled: true },
      { id: "phantom-sword", enabled: false },
      { id: "escape-step", enabled: true }
    ]);
    assert.strictEqual(decoded.primaryArtId, "flying-sword");
    assert.deepStrictEqual(decoded.daoDoMasteries, {});
    assert.deepStrictEqual(decoded.sideTrees, {});
    assert.deepStrictEqual(decoded.combatBelt, []);
  }
});

test("encodeBuild uses compact legacy representation for arts without free_slot_kind", () => {
  const catalog = makeSyntheticCatalog();
  const build = PE.normalizeBuild(
    {
      name: "Compact Check",
      arts: [
        { id: "flying-sword", enabled: true },
        { id: "phantom-sword", enabled: false },
        { id: "escape-step", enabled: true, free_slot_kind: "escape" },
        { id: "talisman-ward", enabled: true, free_slot_kind: "   " }
      ]
    },
    catalog
  );
  const code = PE.encodeBuild(build);
  const rawJson = Buffer.from(
    code.slice(3).replace(/-/g, "+").replace(/_/g, "/"),
    "base64"
  ).toString("utf8");
  const parsed = JSON.parse(rawJson);
  assert.deepStrictEqual(parsed.ar, [
    "flying-sword",
    ["phantom-sword", 0],
    ["escape-step", 1, "escape"],
    "talisman-ward"
  ]);
});

test("decodeBuild gracefully rejects malformed encodings and sanitizes edge-case fields", () => {
  const catalog = makeSyntheticCatalog();
  const b64u = (str) =>
    Buffer.from(str, "utf8")
      .toString("base64")
      .replace(/\+/g, "-")
      .replace(/\//g, "_")
      .replace(/=+$/, "");

  // Non-strings / empty / garbage / non-object JSON
  for (const bad of [
    null,
    undefined,
    "",
    12345,
    {},
    "b1.!!!not-valid-json!!!",
    "b1." + b64u("{broken json"),
    "b1." + b64u("null"),
    "b1." + b64u("42"),
    "b1." + b64u('"hello"'),
    "b1." + b64u("[1,2,3]")
  ]) {
    assert.strictEqual(PE.decodeBuild(bad, catalog), null, `expected null for ${String(bad)}`);
  }

  // Partially malformed fields inside valid JSON object sanitize cleanly
  const edgeCode =
    "b1." +
    b64u(
      JSON.stringify({
        r: 99,
        s: -5,
        ar: [null, "", [null, 1], ["flying-sword", 1, "  "], ["escape-step", 1, " escape "]],
        cb: [{ id: "hoi_xuan_dan", quality: 99 }, { id: "tinh_than_dan", quality: -4 }]
      })
    );
  const dec = PE.decodeBuild(edgeCode, catalog);
  assert.ok(dec);
  assert.strictEqual(dec.name, "Imported Build");
  assert.strictEqual(dec.realm, 4);
  assert.strictEqual(dec.stage, 0);
  assert.deepStrictEqual(dec.arts, [
    { id: "flying-sword", enabled: true },
    { id: "escape-step", enabled: true, free_slot_kind: "escape" }
  ]);
  assert.deepStrictEqual(dec.combatBelt, [
    { id: "hoi_xuan_dan", quality: 3 },
    { id: "tinh_than_dan", quality: 0 }
  ]);
});
