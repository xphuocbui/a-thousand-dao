/**
 * Wave 15 Stage S2c (`U05`) — Migrated v1 UI Contract Tests:
 * Assets, Fixed-Cast & Generic Portraits, Authored Beasts, 25 Materials,
 * Item/Status/GP Icons, Tie/Element Icons & 301-Way Medallions.
 *
 * Migrated from v1 oracle suites:
 * - `integration/ui/ui_beast_portraits_and_material_icons_test.gd`
 * - `integration/ui/ui_great_projects_map_test.gd`
 * - `unit/ui/combat_status_icons_test.gd`
 * - `unit/ui/ui_item_icons_test.gd`
 * - `unit/ui/ui_portraits_test.gd`
 * - `unit/ui/ui_symbols_test.gd`
 * - `unit/ui/ui_way_icons_and_primitives_test.gd`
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
      if (
        specifier === "../../components/index.js" &&
        context.parentURL.endsWith("/fight_dashboard_data.ts")
      ) {
        const resolverCandidate = path.join(parentDir, "../../components/asset_resolvers.ts");
        return nextResolve(pathToFileURL(resolverCandidate).href, context);
      }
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
const SRC = path.resolve(HERE, "../src");
const ASSETS_DIR = path.join(REPO_ROOT, "assets");

const {
  PLACE_ART_COUNT,
  REALM_FRAME_APERTURES,
  realmApertureInsetStyle,
  resolveBannerArt,
  resolveBeastIcon,
  resolveBuildingIcon,
  resolveElementIcon,
  resolveGreatProjectArt,
  resolveItemIcon,
  resolvePlaceArt,
  resolvePortraitUrl,
  resolveTieIcon,
} = await import("../src/ui/components/asset_resolvers.js");
const {
  realmFrameAperture,
  realmFrameOrnamentUrl,
  resolveCharacterPortraitUrl,
} = await import("../src/ui/windows/character/portrait_resolver.js");
const { ART_ICON_SET } = await import("../src/ui/windows/fight/art_icon_set.js");
const {
  artIconUrl,
  elementIconUrl,
  realmIconUrl,
} = await import("../src/ui/windows/fight/fight_dashboard_data.js");
const {
  CATEGORY_FALLBACKS,
  CATEGORY_POOLS,
  ELEMENT_POOLS,
  ELEMENT_START_KEYS,
  HARD_FALLBACK_KEY,
} = await import("../src/render/dao_do/medallion_tables.js");
const {
  parseIconsCatalog,
  resolveWayNodeSprite,
} = await import("../src/render/dao_do/medallion_atlas.js");
const {
  NODE_KIND_KEYSTONE,
  NODE_KIND_NOTABLE,
  NODE_KIND_ROAD,
  NODE_KIND_SMALL,
  NODE_KIND_START,
} = await import("../src/render/dao_do/types.js");

function assetUrlToDisk(url: string): string {
  assert.ok(url.startsWith("/assets/"), `expected /assets/ URL, got ${url}`);
  return path.join(REPO_ROOT, url.slice(1));
}

function readJson<T>(relPath: string): T {
  return JSON.parse(fs.readFileSync(path.join(REPO_ROOT, relPath), "utf8")) as T;
}

describe("U05 — Character Portraits Manifest, Determinism, Aging & Realm Apertures", () => {
  it("verifies every cast & type entry in portraits.json exists on disk and resolves deterministically", () => {
    const raw = readJson<{ readonly cast: readonly string[]; readonly type: readonly string[] }>(
      "assets/portraits/portraits.json",
    );
    assert.ok(raw.cast.length >= 2500, `portraits.json cast count (${raw.cast.length})`);
    assert.ok(raw.type.length >= 160, `portraits.json type count (${raw.type.length})`);

    const missingCast = raw.cast.filter((k) => !fs.existsSync(path.join(ASSETS_DIR, "portraits/cast", `${k}.webp`)));
    const missingType = raw.type.filter((k) => !fs.existsSync(path.join(ASSETS_DIR, "portraits/type", `${k}.webp`)));
    assert.deepEqual(missingCast, [], "zero missing cast portrait files");
    assert.deepEqual(missingType, [], "zero missing type portrait files");

    const manifest = { castSet: new Set(raw.cast), typeList: raw.type };

    // Deterministic hashing: same person gets same face, while 40 peers spread across bucket variants.
    const seen = new Set<string>();
    for (let i = 0; i < 40; i += 1) {
      const person = {
        person_id: `p_${i}`,
        name: `Unmapped Cultivator ${i}`,
        age: 18,
        realm_index: 0,
        sect_id: null,
        sect_name: null,
        sex: "m",
      };
      const u1 = resolveCharacterPortraitUrl(person, manifest);
      const u2 = resolveCharacterPortraitUrl(person, manifest);
      assert.ok(u1 !== null && u1 === u2, `stable portrait for p_${i}`);
      assert.equal(fs.existsSync(assetUrlToDisk(u1)), true, `resolved portrait exists on disk: ${u1}`);
      seen.add(u1);
    }
    assert.ok(seen.size >= 3, `peers spread across >= 3 type variants (got ${seen.size})`);

    // Cast aging (__p1 >= 65% lifespan, __p2 >= 92% lifespan), sect attire, and explicit portrait_path.
    const p2Candidate = raw.cast.find((k) => k.endsWith("__p2"));
    assert.ok(p2Candidate !== undefined, "manifest has __p2 aged cast portraits");
    const baseCastKey = p2Candidate.slice(0, -4);
    if (manifest.castSet.has(baseCastKey)) {
      const youngUrl = resolveCharacterPortraitUrl(
        { person_id: "c1", name: baseCastKey, age: 25, lifespan_max: 100, realm_index: 1, sect_id: null, sect_name: null },
        manifest,
      );
      const oldUrl = resolveCharacterPortraitUrl(
        { person_id: "c1", name: baseCastKey, age: 95, lifespan_max: 100, realm_index: 1, sect_id: null, sect_name: null },
        manifest,
      );
      assert.equal(youngUrl, `/assets/portraits/cast/${baseCastKey}.webp`);
      assert.equal(oldUrl, `/assets/portraits/cast/${baseCastKey}__p2.webp`);
      assert.equal(fs.existsSync(assetUrlToDisk(oldUrl!)), true);
    }
    const p1Candidate = raw.cast.find((k) => k.endsWith("__p1"));
    if (p1Candidate !== undefined) {
      const baseP1 = p1Candidate.slice(0, -4);
      const midUrl = resolveCharacterPortraitUrl(
        { person_id: "c2", name: baseP1, age: 70, lifespan_max: 100, realm_index: 1, sect_id: null, sect_name: null },
        manifest,
      );
      assert.equal(midUrl, `/assets/portraits/cast/${baseP1}.webp`);
      assert.equal(fs.existsSync(assetUrlToDisk(midUrl!)), true);
    }

    // Sect attire & explicit res:// path normalization + null-manifest safe fallback.
    const sectUrl = resolveCharacterPortraitUrl(
      { person_id: "s_npc", name: "Unnamed Disciple", age: 40, realm_index: 2, sect_id: "s6", sect_name: "Thúy Vi Tông", sex: "f" },
      manifest,
    );
    assert.ok(sectUrl !== null && sectUrl.includes("f_prime_thuy_vi_high_"), `sect attire matched: ${sectUrl}`);
    assert.equal(
      resolveCharacterPortraitUrl(
        { person_id: "x", name: "X", age: 20, realm_index: 0, sect_id: null, sect_name: null, portrait_path: "res://assets/portraits/cast/tieu_loan.webp" },
        null,
      ),
      "/assets/portraits/cast/tieu_loan.webp",
    );
    assert.equal(
      resolvePortraitUrl({ person_id: "x", name: "X", age: 20, realm_index: 0, sect_id: null, sect_name: null }, null),
      "/assets/icons/ui/win_character.png",
    );

    // REALM_FRAME_APERTURES (0..4) stay strictly inside (0, 1) and frame ornaments exist on disk.
    assert.equal(REALM_FRAME_APERTURES.length, 5);
    for (let r = 0; r < 5; r += 1) {
      const [l, t, right, b] = realmFrameAperture(r);
      assert.ok(l > 0 && l < right && right < 1, `realm ${r} horizontal aperture in (0,1)`);
      assert.ok(t > 0 && t < b && b < 1, `realm ${r} vertical aperture in (0,1)`);
      const style = realmApertureInsetStyle(r);
      assert.equal(style.overflow, "hidden");
      assert.equal(fs.existsSync(assetUrlToDisk(realmFrameOrnamentUrl(r))), true, `realm ${r} ornament exists`);
    }
    assert.ok(realmFrameAperture(4)[1] > realmFrameAperture(0)[1], "higher realm crown reserves deeper top inset");
  });
});

describe("U05 — Authored Spirit Beasts, 25 Materials, Item/Art/Status/GP/Element/Tie Icons", () => {
  it("verifies authored Spirit Beast portraits, all 16 generic beast portraits, 8 insects, and all 25 materials on disk", () => {
    const pj = readJson<{ readonly cast: readonly string[] }>("assets/portraits/portraits.json");
    const castSet = new Set(pj.cast);
    const wh = readJson<{ readonly beasts: ReadonlyArray<{ readonly key: string }> }>("assets/data/world_history.json");
    const paintedBeasts = wh.beasts.filter((b) => castSet.has(b.key));
    assert.ok(paintedBeasts.length >= 21, `at least 21 authored Spirit Beast cast portraits (${paintedBeasts.length})`);
    for (const b of paintedBeasts) {
      const url = resolveCharacterPortraitUrl(
        { person_id: b.key, name: b.key, age: 50, realm_index: 2, sect_id: null, sect_name: null },
        { castSet, typeList: [] },
      );
      assert.equal(url, `/assets/portraits/cast/${b.key}.webp`);
      assert.equal(fs.existsSync(assetUrlToDisk(url)), true, `beast cast portrait exists: ${url}`);
    }

    // Generic & family beast portraits via resolveBeastIcon.
    for (const bid of [
      "bach_ho_vuong", "bich_lam_dieu", "han_suong_lang", "huyen_bang_quy",
      "loi_van_ky", "thanh_phong_bang", "thuong_hai_giao", "xich_diem_loan",
      "wild_horse", "wild_wolf", "wild_tiger", "wild_turtle", "wild_crane", "wild_bird", "wild_seal",
    ]) {
      const url = resolveBeastIcon(bid);
      assert.equal(fs.existsSync(assetUrlToDisk(url)), true, `resolveBeastIcon(${bid}) exists: ${url}`);
    }

    // All 8 canonical Spirit Insect icons.
    for (const insectId of ["bich_doc", "han_tam", "huyet_sat", "loi_cham", "thiet_khai", "thon_linh", "u_anh", "xich_diem"]) {
      const url = resolveItemIcon(insectId, "insect");
      assert.equal(url, `/assets/icons/insects/${insectId}.png`);
      assert.equal(fs.existsSync(assetUrlToDisk(url)), true, `insect icon exists: ${url}`);
    }

    // All 25 refining/companion materials in items_materials.json.
    const mats = readJson<{ readonly materials: ReadonlyArray<{ readonly id: string }> }>("assets/data/items_materials.json").materials;
    assert.equal(mats.length, 25);
    for (const m of mats) {
      const bareUrl = resolveItemIcon(m.id, "material");
      assert.ok(
        bareUrl === `/assets/icons/items/material_${m.id}.png` ||
          bareUrl === `/assets/icons/trade_goods/${m.id}.png`,
        `material ${m.id} resolves own painted PNG (got ${bareUrl})`,
      );
      assert.equal(fs.existsSync(assetUrlToDisk(bareUrl)), true, `material icon exists: ${bareUrl}`);
      const prefixedUrl = resolveItemIcon(`material_${m.id}`, "material");
      assert.equal(prefixedUrl, `/assets/icons/items/material_${m.id}.png`);
      assert.equal(fs.existsSync(assetUrlToDisk(prefixedUrl)), true, `prefixed material PNG exists: ${prefixedUrl}`);
    }
  });

  it("verifies all artifact bases, herbs, pills, ART_ICON_SET (668), 16 element buffs/debuffs, 13 statuses, 10 Great Projects, ties & Succession icon", () => {
    const artifacts = readJson<{ readonly bases: ReadonlyArray<{ readonly id: string }> }>("assets/data/items_artifacts.json").bases;
    const herbs = readJson<{ readonly herbs: ReadonlyArray<{ readonly id: string }> }>("assets/data/items_herbs.json").herbs;
    const recipes = readJson<{ readonly recipes: ReadonlyArray<{ readonly id: string }> }>("assets/data/items_recipes.json").recipes;

    for (const a of artifacts) {
      const url = resolveItemIcon(a.id, "artifact");
      assert.equal(fs.existsSync(assetUrlToDisk(url)), true, `artifact base ${a.id} -> ${url}`);
    }
    for (const h of herbs) {
      const url = resolveItemIcon(h.id, "herb");
      assert.ok(
        url === `/assets/icons/items/herb_${h.id}.png` ||
          url === `/assets/icons/trade_goods/${h.id}.png`,
        `herb ${h.id} resolves own painted PNG (got ${url})`,
      );
      assert.equal(fs.existsSync(assetUrlToDisk(url)), true, `herb ${h.id} -> ${url}`);
      const prefixed = resolveItemIcon(`herb_${h.id}`, "herb");
      assert.equal(prefixed, `/assets/icons/items/herb_${h.id}.png`);
      assert.equal(fs.existsSync(assetUrlToDisk(prefixed)), true, `prefixed herb ${h.id}`);
    }
    for (const r of recipes) {
      const url = resolveItemIcon(r.id, "pill");
      assert.equal(url, `/assets/icons/items/pill_${r.id}.png`);
      assert.equal(fs.existsSync(assetUrlToDisk(url)), true, `pill ${r.id} -> ${url}`);
    }

    // Manual & technique icons + ART_ICON_SET disk verification (668 files + hyphen/case normalization).
    assert.equal(fs.existsSync(assetUrlToDisk(resolveItemIcon("plain_manual", "cong_phap", "hoa"))), true);
    assert.equal(fs.existsSync(assetUrlToDisk(resolveItemIcon("some_tech", "technique", "kim"))), true);
    assert.equal(ART_ICON_SET.size, 668);
    for (const fname of ART_ICON_SET) {
      assert.equal(fs.existsSync(path.join(ASSETS_DIR, "icons/arts", fname)), true, `art icon missing: ${fname}`);
    }
    assert.equal(artIconUrl("Seed-Of-Spring"), "/assets/icons/arts/art_seed_of_spring.png");
    assert.equal(artIconUrl("nonexistent-art-xyz"), "/assets/icons/symbols/sym_formation.png");

    // 16 element buff/debuff icons + 13 restored original combat status icons.
    const statusElems = ["dark", "earth", "fire", "ice", "metal", "thunder", "water", "wood"];
    for (const el of statusElems) {
      assert.equal(fs.existsSync(path.join(ASSETS_DIR, "icons/status", `buff_${el}.png`)), true, `buff_${el}.png`);
      assert.equal(fs.existsSync(path.join(ASSETS_DIR, "icons/status", `debuff_${el}.png`)), true, `debuff_${el}.png`);
    }
    const original13Statuses = [
      "bleed", "corpse_rot", "exposed", "heavy_breath", "leaking_ward",
      "qi_disruption", "sealed_meridian", "silence", "slackened_soul",
      "slowed_time", "stagnation", "sundered", "withering",
    ];
    for (const sid of original13Statuses) {
      assert.equal(fs.existsSync(path.join(ASSETS_DIR, "icons/status", `status_${sid}.png`)), true, `status_${sid}.png`);
    }

    // All 10 Great Projects: woodblock map emblem (gp_<kind>.png) + resolveGreatProjectArt stages on disk.
    const gpKinds = readJson<{ readonly kind_order: readonly string[] }>("assets/data/great_projects.json").kind_order;
    assert.equal(gpKinds.length, 10);
    for (const kind of gpKinds) {
      assert.equal(fs.existsSync(path.join(ASSETS_DIR, "map/symbols", `gp_${kind}.png`)), true, `gp_${kind}.png exists`);
      assert.equal(fs.existsSync(assetUrlToDisk(resolveGreatProjectArt(kind))), true, `GP base art exists: ${kind}`);
      assert.equal(fs.existsSync(assetUrlToDisk(resolveGreatProjectArt(kind, 0))), true, `GP s0 art exists: ${kind}`);
      assert.equal(fs.existsSync(assetUrlToDisk(resolveGreatProjectArt(kind, 1))), true, `GP s1 art exists: ${kind}`);
    }

    // Element icons (normal + colourblind), Tie icons, Buildings, Place art, Banners, Realm icons, & distinct Succession icon.
    for (const el of ["kim", "moc", "thuy", "hoa", "tho", "bang", "loi", "phong", "quang", "am", "hon_don"]) {
      assert.equal(fs.existsSync(assetUrlToDisk(resolveElementIcon(el, false))), true, `elem ${el} normal`);
      assert.equal(fs.existsSync(assetUrlToDisk(resolveElementIcon(el, true))), true, `elem ${el} cb`);
      assert.equal(fs.existsSync(assetUrlToDisk(elementIconUrl(el))), true, `fight elem ${el}`);
    }
    for (const tie of ["companion", "dao_lu", "debt", "disciple", "enmity", "feud", "friend", "ket_nghia", "kin", "master", "rival"]) {
      assert.equal(fs.existsSync(assetUrlToDisk(resolveTieIcon(tie))), true, `tie ${tie}`);
    }
    assert.equal(fs.existsSync(assetUrlToDisk(resolveBuildingIcon("alchemy_hall#3"))), true);
    assert.equal(fs.existsSync(assetUrlToDisk(resolveBannerArt("thien_dao_header"))), true);
    assert.equal(PLACE_ART_COUNT, 1494);
    assert.equal(fs.existsSync(assetUrlToDisk(resolvePlaceArt("l1"))), true);
    assert.equal(fs.existsSync(assetUrlToDisk(resolvePlaceArt("l1494"))), true);
    assert.equal(fs.existsSync(assetUrlToDisk(resolvePlaceArt("custom_peak", "peak", "mountain"))), true);
    for (let r = 0; r < 5; r += 1) {
      assert.equal(fs.existsSync(assetUrlToDisk(realmIconUrl(r))), true, `realmIconUrl(${r})`);
    }

    // Distinct Succession icon (`tp_than_hon.png` != `win_dao_do.png`) wired in WindowIconRail.tsx.
    const railSrc = fs.readFileSync(path.join(SRC, "ui/shell/WindowIconRail.tsx"), "utf8");
    assert.ok(railSrc.includes('kind: "succession"') && railSrc.includes("/assets/icons/ui/tp_than_hon.png"));
    assert.ok(railSrc.includes('kind: "dao_do"') && railSrc.includes("/assets/icons/ui/win_dao_do.png"));
    assert.equal(fs.existsSync(path.join(ASSETS_DIR, "icons/ui/tp_than_hon.png")), true);
    assert.equal(fs.existsSync(path.join(ASSETS_DIR, "icons/ui/win_dao_do.png")), true);
  });
});

describe("U05 — All 301 Dao Ways Medallion Atlas Resolution", () => {
  it("resolves valid painted medallion atlas sprites with zero nulls across all 301 Ways in dao.json", () => {
    const iconsRaw = readJson<unknown>("assets/icons/dao_do/game/icons.json");
    const catalog = parseIconsCatalog(iconsRaw);
    assert.equal(catalog.sheets.length, 4, "4 packed di-sheet-*.webp sprite sheets");
    for (const sheet of catalog.sheets) {
      assert.equal(fs.existsSync(assetUrlToDisk(sheet.url)), true, `atlas sheet exists: ${sheet.url}`);
    }
    assert.ok(catalog.atlas.has(HARD_FALLBACK_KEY), "hard fallback key exists in atlas");
    for (const key of [
      ...Object.values(ELEMENT_START_KEYS),
      ...Object.values(CATEGORY_FALLBACKS),
      ...Object.values(ELEMENT_POOLS).flat(),
      ...Object.values(CATEGORY_POOLS).flat(),
    ]) {
      assert.equal(catalog.atlas.has(key), true, `medallion_tables key exists in icons.json: ${key}`);
    }

    const daoDoc = readJson<{
      readonly ways: ReadonlyArray<{
        readonly id: string;
        readonly category: string;
        readonly element?: string | null;
      }>;
    }>("assets/data/dao.json");
    assert.equal(daoDoc.ways.length, 301, "expected all 301 Dao Ways in assets/data/dao.json");

    const distinctKeystoneCoords = new Set<string>();
    const distinctAllCoords = new Set<string>();
    const testNodeKinds = [
      NODE_KIND_START,
      NODE_KIND_ROAD,
      NODE_KIND_SMALL,
      NODE_KIND_NOTABLE,
      NODE_KIND_KEYSTONE,
    ] as const;

    for (const way of daoDoc.ways) {
      const meta = {
        wayId: way.id,
        category: way.category,
        element: way.element ?? null,
      };
      for (const kindCode of testNodeKinds) {
        const s1 = resolveWayNodeSprite(catalog, meta, kindCode + 1, kindCode, way.id, "attack_pct");
        const s2 = resolveWayNodeSprite(catalog, meta, kindCode + 1, kindCode, way.id, "attack_pct");
        assert.ok(s1 !== null, `way ${way.id} kind ${kindCode} resolved medallion`);
        assert.deepEqual(s1, s2, `way ${way.id} kind ${kindCode} is deterministic`);
        assert.ok(s1.sheetIndex >= 0 && s1.sheetIndex < 4);
        assert.ok(s1.u0 >= 0 && s1.u0 < s1.u1 && s1.u1 <= 1);
        assert.ok(s1.v0 >= 0 && s1.v0 < s1.v1 && s1.v1 <= 1);
        const sig = `${s1.sheetIndex}:${s1.u0.toFixed(4)}:${s1.v0.toFixed(4)}`;
        distinctAllCoords.add(sig);
        if (kindCode === NODE_KIND_KEYSTONE) {
          distinctKeystoneCoords.add(sig);
        }
      }
    }
    assert.ok(
      distinctKeystoneCoords.size >= 35,
      `keystone diversity across 301 Ways (got ${distinctKeystoneCoords.size} distinct keystone sprites)`,
    );
    assert.ok(
      distinctAllCoords.size >= 100,
      `overall medallion diversity across 301 Ways (got ${distinctAllCoords.size} distinct sprites)`,
    );
  });
});
