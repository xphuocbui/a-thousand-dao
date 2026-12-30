/* global process, console */
/**
 * T-151 (`RC-087`, `RC-151`) regression suite:
 *   1. Dead assets (all 9 groups) + WASM/worker/source-maps/`.d.ts` are excluded from desktop packaging,
 *      while live assets and the exact 32 Tier-2 `l10n/` overlays remain included.
 *   2. Retail `pack-dir.mjs` rejects missing, debug, and size-mismatched `stage-meta.json` (`napi-sim.node`),
 *      accepts `release-node`, and allows debug only in smoke/`--allow-debug-native` modes.
 *   3. macOS `Info.plist` branding helper updates and inserts required bundle keys cleanly.
 *   4. `app-protocol.ts` eliminates per-asset `realpathSync` while preserving lexical traversal,
 *      percent-encoded traversal, NUL-byte rejection, symlink-file escape, and symlink-dir escape checks,
 *      and routes `/assets/{data,portraits,map,audio,icons,art,ui}/` directly to `assetsRoot`.
 *   5. `settings-store.ts` caches `settings.json` reads across callers and invalidates on `writeSettingsFile`.
 *   6. `sim-broker.ts` posts `{ type: "preload", dataDir }` on initial spawn and `sim-control.js`
 *      handles `preload` idempotently before `init-port`.
 *   7. `package.json`, `apply-fuses.mjs`, and `electron-builder.yml` alignment checks.
 */
import assert from "node:assert/strict";
import fs from "node:fs";
import { createRequire } from "node:module";
import os from "node:os";
import path from "node:path";
import test from "node:test";
import {
  KEPT_TIER2_L10N_FILES,
  patchMacInfoPlistContent,
  shouldExcludeAsset,
  shouldExcludeWebDistEntry,
  validateNativeStageMeta,
} from "./pack-dir.mjs";
import { requiredNativeFilesForPlatform } from "./packed-paths.mjs";

const require = createRequire(import.meta.url);
const desktopRoot = path.resolve(import.meta.dirname, "..");
const repoRoot = path.resolve(desktopRoot, "../../..");
const distMain = (f) => path.join(desktopRoot, "dist", "main", f);

function withTempDir(prefix, fn) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), prefix));
  const cleanup = () => fs.rmSync(dir, { recursive: true, force: true });
  try {
    const res = fn(dir);
    if (res && typeof res.then === "function") {
      return res.finally(cleanup);
    }
    cleanup();
    return res;
  } catch (err) {
    cleanup();
    throw err;
  }
}

test("t151_dead_assets_and_wasm_maps_excluded_while_live_assets_kept", () => {
  const mustExcludeAssets = [
    "icons/dao_do/foo.png.import",
    "icons/dao_do/_src",
    "icons/dao_do/_src/raw.png",
    "map/places",
    "map/places/p001.webp",
    "map/terrain/biomes_array.png",
    "art/tiles",
    "art/tiles/grass_01.png",
    "data/l10n/en/economy.json",
    "data/l10n/vi/events_stories.json",
    "map/terrain/biome.bin",
    "map/terrain/elev.bin",
    "map/terrain/temp.bin",
    "fonts",
    "fonts/literata/Literata.ttf",
    "icons/dao_do/CATALOGUE.json",
    "icons/dao_do/INDEX.json",
    "icons/dao_do/FRAMES.json",
    "map/map_far_paper.jpg",
    "map/map_paper_16px.jpg",
    "map/map_near_relief.jpg",
    "portraits/cast/hero__p1.webp",
    "data/services_llm.json",
    "data/events_prompts.json",
    "data/combat_rating_workers.json",
  ];
  for (const rel of mustExcludeAssets) {
    assert.equal(shouldExcludeAsset(rel), true, `expected excluded asset: ${rel}`);
  }

  // Directory containers for Tier-2 l10n must stay traversable.
  assert.equal(shouldExcludeAsset("data/l10n", true), false);
  assert.equal(shouldExcludeAsset("data/l10n/en", true), false);
  assert.equal(shouldExcludeAsset("data/l10n/zh_CN", true), false);
  assert.equal(shouldExcludeAsset("data/l10n/vi", true), false);

  // Exact 71 kept Tier-2 overlays (32 Rust + 39 live browser UI) must stay included.
  assert.equal(KEPT_TIER2_L10N_FILES.size, 71);
  for (const kept of KEPT_TIER2_L10N_FILES) {
    assert.equal(shouldExcludeAsset(kept, false), false, `expected kept l10n overlay: ${kept}`);
  }

  // Live runtime assets must stay included.
  const mustKeepAssets = [
    "data/dao_do_map.json",
    "data/cultivation_realms.json",
    "map/continent_11_grid.bin",
    "map/map_paper_overview.jpg",
    "map/terrain/coast.bin",
    "map/terrain/relief.bin",
    "map/terrain/river.bin",
    "map/terrain/meta.json",
    "map/terrain/sea_ripple_18.webp",
    "art/places/inn.webp",
    "portraits/cast/hero__p2.webp",
    "audio/bgm/title.ogg",
    "icons/dao_do/node_01.png",
  ];
  for (const rel of mustKeepAssets) {
    assert.equal(shouldExcludeAsset(rel), false, `expected kept live asset: ${rel}`);
  }

  // WASM, worker, source maps, and `.d.ts` must never enter `app.asar`.
  for (const badWeb of [
    "assets/sim_wasm_bg-WdTWMIwH.wasm",
    "assets/sim_wasm_bg.wasm",
    "assets/wasm_worker-BEmoVvN-.js",
    "assets/wasm_worker.js",
    "assets/index-abc123.js.map",
    "assets/chunk.mjs.map",
    "assets/style.css.map",
    "assets/types.d.ts",
  ]) {
    assert.equal(shouldExcludeWebDistEntry(badWeb), true, `expected excluded web-dist: ${badWeb}`);
  }
  for (const goodWeb of [
    "index.html",
    "assets/index-BZuJIsqf.js",
    "assets/index-Cis0Ttcv.css",
    "fonts/literata_vf.ttf",
  ]) {
    assert.equal(shouldExcludeWebDistEntry(goodWeb), false, `expected kept web-dist: ${goodWeb}`);
  }

  // Confirm `electron-builder.yml` stays aligned on key exclusions and macOS branding.
  const yml = fs.readFileSync(path.join(desktopRoot, "electron-builder.yml"), "utf8");
  for (const needle of [
    "!assets/sim_wasm_bg-*.wasm",
    "!assets/wasm_worker-*.js",
    "!**/*.js.map",
    "!**/*.d.ts",
    "!map/places/**",
    "!map/terrain/biomes_array.png",
    "!art/tiles/**",
    "!data/l10n/**",
    "!map/terrain/biome.bin",
    "!fonts/**",
    "!icons/dao_do/CATALOGUE.json",
    "!map/map_far_paper.jpg",
    "!data/services_llm.json",
    "CFBundleDisplayName: Ten Thousand Daos",
  ]) {
    assert.ok(yml.includes(needle), `electron-builder.yml missing ${needle}`);
  }

  // Verify the 71 kept l10n overlays match real files under `assets/`.
  for (const kept of KEPT_TIER2_L10N_FILES) {
    assert.ok(fs.existsSync(path.join(repoRoot, "assets", kept)), `kept l10n missing on disk: ${kept}`);
  }
});

test("t151_live_client_l10n_overlays_included_in_pack_dir_and_electron_builder", () => {
  const locales = ["en", "vi", "zh_CN"];
  const itemCatalogSrc = fs.readFileSync(
    path.join(repoRoot, "v2", "apps", "web", "src", "ui", "components", "item_card_catalog.ts"),
    "utf8",
  );
  const domainsBlock = itemCatalogSrc.match(/const domains = \[([\s\S]*?)\];/);
  assert.ok(domainsBlock, "could not locate domains array in item_card_catalog.ts");
  const itemDomains = [...domainsBlock[1].matchAll(/"([a-z0-9_]+)"/g)].map((m) => m[1]);
  assert.equal(itemDomains.length, 7, `expected 7 item catalog l10n domains, got ${itemDomains.join(",")}`);

  const atlasSrc = fs.readFileSync(
    path.join(repoRoot, "v2", "apps", "web", "src", "ui", "overlays", "world_static_atlas.ts"),
    "utf8",
  );
  assert.ok(atlasSrc.includes("/assets/data/l10n/${code}/world_provinces.json"));

  const daoOverlaySrc = fs.readFileSync(
    path.join(repoRoot, "v2", "apps", "web", "src", "ui", "windows", "dao_do", "dao_locale_overlay.ts"),
    "utf8",
  );
  assert.ok(daoOverlaySrc.includes("/assets/data/l10n/${folder}/${file}"));
  const daoFilesBlock = daoOverlaySrc.match(/const OVERLAY_FILES[^=]*= \{([\s\S]*?)\};/);
  assert.ok(daoFilesBlock, "could not locate OVERLAY_FILES in dao_locale_overlay.ts");
  const daoDomains = [...daoFilesBlock[1].matchAll(/"([a-z0-9_]+)\.json"/g)].map((m) => m[1]);
  assert.equal(daoDomains.length, 5, `expected 5 Dao Do overlay files, got ${daoDomains.join(",")}`);

  const liveClientDomains = [...itemDomains, "world_provinces", ...daoDomains];
  const liveClientPaths = locales.flatMap((loc) =>
    liveClientDomains.map((dom) => `data/l10n/${loc}/${dom}.json`),
  );
  assert.equal(liveClientPaths.length, 39);
  assert.equal(KEPT_TIER2_L10N_FILES.size, 71);

  const yml = fs.readFileSync(path.join(desktopRoot, "electron-builder.yml"), "utf8");
  for (const rel of liveClientPaths) {
    assert.equal(shouldExcludeAsset(rel, false), false, `pack-dir must keep live client overlay: ${rel}`);
    assert.ok(fs.existsSync(path.join(repoRoot, "assets", rel)), `live client overlay missing on disk: ${rel}`);
    assert.ok(yml.includes(`- "${rel}"`), `electron-builder.yml missing live client overlay: ${rel}`);
  }
  for (const kept of KEPT_TIER2_L10N_FILES) {
    assert.equal(shouldExcludeAsset(kept, false), false, `pack-dir must keep overlay: ${kept}`);
    assert.ok(yml.includes(`- "${kept}"`), `electron-builder.yml missing overlay: ${kept}`);
  }

  // Depth-3 stray file must be excluded while directory containers remain traversable.
  assert.equal(shouldExcludeAsset("data/l10n/stray.json", false), true);
  assert.equal(shouldExcludeAsset("data/l10n/en/economy.json", false), true);
  assert.equal(shouldExcludeAsset("data/l10n/vi/events_stories.json", false), true);
  for (const dir of ["data/l10n", "data/l10n/en", "data/l10n/vi", "data/l10n/zh_CN"]) {
    assert.equal(shouldExcludeAsset(dir, true), false, `directory must stay traversable: ${dir}`);
  }
});

test("t151_retail_rejects_debug_missing_or_stale_native_stage_meta", () => {
  const requiredFiles = requiredNativeFilesForPlatform();
  withTempDir("ttd-t151-native-", (dir) => {
    const validFiles = {};
    for (let i = 0; i < requiredFiles.length; i += 1) {
      const f = requiredFiles[i];
      const size = 128 + i * 32;
      fs.writeFileSync(path.join(dir, f), Buffer.alloc(size, 1));
      validFiles[f] = size;
    }
    const baseMeta = {
      profile: "release-node",
      release: true,
      platform: process.platform,
      arch: process.arch,
      files: validFiles,
    };

    // Missing stage-meta.json fails closed in retail mode, warns in smoke/debug mode.
    assert.equal(validateNativeStageMeta(dir).ok, false);
    assert.equal(validateNativeStageMeta(dir, { withSmokeFixtures: true }).ok, true);
    assert.equal(validateNativeStageMeta(dir, { allowDebugNative: true }).ok, true);

    // Debug profile rejected in retail mode.
    fs.writeFileSync(
      path.join(dir, "stage-meta.json"),
      JSON.stringify({ ...baseMeta, profile: "debug", release: false }),
    );
    const dbg = validateNativeStageMeta(dir);
    assert.equal(dbg.ok, false);
    assert.equal(dbg.profile, "debug");
    assert.equal(validateNativeStageMeta(dir, { allowDebugNative: true }).ok, true);

    // Missing `files` map rejected in retail mode.
    fs.writeFileSync(
      path.join(dir, "stage-meta.json"),
      JSON.stringify({ profile: "release-node", release: true, platform: process.platform, arch: process.arch }),
    );
    assert.equal(validateNativeStageMeta(dir).ok, false);

    // Wrong platform or arch rejected in retail mode.
    const wrongPlatform = process.platform === "win32" ? "darwin" : "win32";
    const wrongArch = process.arch === "x64" ? "arm64" : "x64";
    fs.writeFileSync(path.join(dir, "stage-meta.json"), JSON.stringify({ ...baseMeta, platform: wrongPlatform }));
    assert.equal(validateNativeStageMeta(dir).ok, false);
    fs.writeFileSync(path.join(dir, "stage-meta.json"), JSON.stringify({ ...baseMeta, arch: wrongArch }));
    assert.equal(validateNativeStageMeta(dir).ok, false);

    // Missing or mismatched byte size for any required native file rejected in retail mode.
    for (const f of requiredFiles) {
      const missingEntry = { ...validFiles };
      delete missingEntry[f];
      fs.writeFileSync(path.join(dir, "stage-meta.json"), JSON.stringify({ ...baseMeta, files: missingEntry }));
      assert.equal(validateNativeStageMeta(dir).ok, false, `missing meta entry for ${f} must fail`);

      fs.writeFileSync(
        path.join(dir, "stage-meta.json"),
        JSON.stringify({ ...baseMeta, files: { ...validFiles, [f]: validFiles[f] + 1 } }),
      );
      assert.equal(validateNativeStageMeta(dir).ok, false, `size mismatch for ${f} must fail`);
    }

    // Exact release-node metadata passes retail mode.
    fs.writeFileSync(path.join(dir, "stage-meta.json"), JSON.stringify(baseMeta));
    const ok = validateNativeStageMeta(dir);
    assert.equal(ok.ok, true);
    assert.equal(ok.profile, "release-node");
  });
});

test("t151_macos_info_plist_branding_updates_and_inserts_keys", () => {
  const sample = `<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0">
<dict>
\t<key>CFBundleName</key>
\t<string>Electron</string>
\t<key>CFBundleIdentifier</key>
\t<string>com.github.Electron</string>
</dict>
</plist>`;
  const branded = patchMacInfoPlistContent(sample, {
    CFBundleName: "Ten Thousand Daos",
    CFBundleDisplayName: "Ten Thousand Daos",
    CFBundleIdentifier: "com.tenthousanddaos.game",
  });
  assert.ok(branded.includes("<string>Ten Thousand Daos</string>"));
  assert.ok(branded.includes("<key>CFBundleDisplayName</key>"));
  assert.ok(branded.includes("<string>com.tenthousanddaos.game</string>"));
  assert.ok(!branded.includes("com.github.Electron"));
});

test("t151_app_protocol_caches_realpath_preserves_security_and_direct_routes", () => {
  const Module = require("node:module");
  const origLoad = Module._load;
  Module._load = function (request, parent, isMain) {
    if (request === "electron") {
      return { app: { isPackaged: false, getAppPath: () => "" }, protocol: { handle() {} } };
    }
    return origLoad.call(this, request, parent, isMain);
  };
  delete require.cache[distMain("app-protocol.js")];
  let appProtocol;
  try {
    appProtocol = require(distMain("app-protocol.js"));
  } finally {
    Module._load = origLoad;
  }

  withTempDir("ttd-t151-proto-", (root) => {
    const assetsRoot = path.join(root, "assets");
    const webDistRoot = path.join(root, "web-dist");
    const portraitsDir = path.join(assetsRoot, "portraits", "cast");
    const outsideDir = path.join(root, "outside");
    fs.mkdirSync(portraitsDir, { recursive: true });
    fs.mkdirSync(webDistRoot, { recursive: true });
    fs.mkdirSync(outsideDir, { recursive: true });
    const secretFile = path.join(outsideDir, "secret.txt");
    fs.writeFileSync(secretFile, "top-secret");

    for (let i = 0; i < 12; i += 1) {
      fs.writeFileSync(path.join(portraitsDir, `p_${i}.webp`), `img-${i}`);
    }

    // Security checks: traversal, encoded traversal, NUL byte.
    appProtocol.clearProtocolPathCache();
    assert.deepEqual(appProtocol.resolveSafeFile(assetsRoot, "../outside/secret.txt"), { ok: false, status: 403 });
    assert.deepEqual(appProtocol.resolveSafeFile(assetsRoot, "%2e%2e/outside/secret.txt"), { ok: false, status: 403 });
    assert.deepEqual(appProtocol.resolveSafeFile(assetsRoot, "portraits/cast/p_0.webp%00.png"), { ok: false, status: 400 });

    // Symlink file escape (skip cleanly if OS blocks symlink creation without privilege).
    const fileLink = path.join(portraitsDir, "escape.webp");
    let createdFileLink = false;
    try {
      fs.symlinkSync(secretFile, fileLink, "file");
      createdFileLink = true;
    } catch {
      // Unprivileged Windows environments may forbid file symlinks.
    }
    if (createdFileLink) {
      assert.deepEqual(appProtocol.resolveSafeFile(assetsRoot, "portraits/cast/escape.webp"), { ok: false, status: 403 });
    }

    // Directory junction/symlink escape works without admin on Windows (`junction`).
    const dirLink = path.join(assetsRoot, "escape_dir");
    let createdDirLink = false;
    try {
      fs.symlinkSync(outsideDir, dirLink, process.platform === "win32" ? "junction" : "dir");
      createdDirLink = true;
    } catch {
      // Skip if disallowed by host policy.
    }
    if (createdDirLink) {
      assert.deepEqual(appProtocol.resolveSafeFile(assetsRoot, "escape_dir/secret.txt"), { ok: false, status: 403 });
    }

    // Performance check: 12 normal files in same dir must NOT call `realpathSync` per file.
    appProtocol.clearProtocolPathCache();
    const origRealpath = fs.realpathSync;
    let realpathCalls = 0;
    fs.realpathSync = (...args) => {
      realpathCalls += 1;
      return origRealpath.apply(fs, args);
    };
    const origStat = fs.statSync;
    let webDistStatCalls = 0;
    fs.statSync = (p, ...rest) => {
      if (String(p).startsWith(webDistRoot)) {
        webDistStatCalls += 1;
      }
      return origStat.call(fs, p, ...rest);
    };
    try {
      for (let i = 0; i < 12; i += 1) {
        const res = appProtocol.resolveAssetRequestTarget(
          `/assets/portraits/cast/p_${i}.webp`,
          webDistRoot,
          assetsRoot,
        );
        assert.equal(res.ok, true);
      }
      for (const extra of [
        "/assets/fighters/a.json",
        "/assets/vfx/b.webp",
        "/assets/illustrations/c.webp",
        "/assets/l10n/ui/en.po",
      ]) {
        const res = appProtocol.resolveAssetRequestTarget(extra, webDistRoot, assetsRoot);
        assert.equal(res.ok, true);
      }
      assert.ok(realpathCalls <= 2, `expected <= 2 realpathSync calls (base + dir), got ${realpathCalls}`);
      assert.equal(webDistStatCalls, 0, "direct /assets/* routes must skip webDistRoot probe");
    } finally {
      fs.realpathSync = origRealpath;
      fs.statSync = origStat;
    }
    const origLstat = fs.lstatSync;
    let webDistLstatCalls = 0;
    fs.lstatSync = (p, ...rest) => {
      if (String(p).startsWith(webDistRoot)) {
        webDistLstatCalls += 1;
      }
      return origLstat.call(fs, p, ...rest);
    };
    try {
      for (const extra of [
        "/assets/fighters/a.json",
        "/assets/vfx/b.webp",
        "/assets/illustrations/c.webp",
        "/assets/l10n/ui/en.po",
      ]) {
        assert.equal(appProtocol.resolveAssetRequestTarget(extra, webDistRoot, assetsRoot).ok, true);
      }
      assert.equal(webDistLstatCalls, 0, "all 11 live /assets/* subtrees must skip webDistRoot lstatSync probe");
    } finally {
      fs.lstatSync = origLstat;
    }
  });
});

test("t151_settings_json_cached_and_invalidated_on_write", async () => {
  const settingsStore = require(distMain("settings-store.js"));
  await withTempDir("ttd-t151-settings-", async (dir) => {
    const settingsPath = path.join(dir, "settings.json");
    fs.writeFileSync(settingsPath, JSON.stringify({ locale: "vi", audio_master: 65, vsync: false }));
    settingsStore.invalidateSettingsCache(settingsPath);

    const origReadFileSync = fs.readFileSync;
    let diskReads = 0;
    fs.readFileSync = (p, ...rest) => {
      if (path.resolve(String(p)) === path.resolve(settingsPath)) {
        diskReads += 1;
      }
      return origReadFileSync.call(fs, p, ...rest);
    };
    try {
      const r1 = settingsStore.readSettingsFile(settingsPath, "en");
      const r2 = settingsStore.readSettingsFile(settingsPath, "en");
      const r3 = settingsStore.readSettingsFile(settingsPath, "vi");
      assert.equal(r1.settings.locale, "vi");
      assert.equal(r2.settings.audio_master, 65);
      assert.equal(r3.settings.vsync, false);
      assert.equal(diskReads, 1, `expected 1 disk read across 3 cached calls, got ${diskReads}`);

      // Caller mutation must not poison the cached entry.
      r1.settings.audio_master = 0;
      assert.equal(settingsStore.readSettingsFile(settingsPath, "en").settings.audio_master, 65);

      // Write invalidates the cache so the next read observes persisted updates.
      const ok = await settingsStore.writeSettingsFile(settingsPath, { audio_master: 42 }, "en");
      assert.equal(ok, true);
      const r4 = settingsStore.readSettingsFile(settingsPath, "en");
      assert.equal(r4.settings.audio_master, 42);
      assert.equal(r4.settings.locale, "vi");
    } finally {
      fs.readFileSync = origReadFileSync;
    }
  });
});

test("t151_sim_broker_preloads_during_boot_and_package_deps_explicit", async () => {
  const pkg = JSON.parse(fs.readFileSync(path.join(desktopRoot, "package.json"), "utf8"));
  assert.ok(pkg.devDependencies?.["@electron/asar"], "missing explicit @electron/asar devDependency");
  assert.ok(pkg.devDependencies?.["@electron/fuses"], "missing explicit @electron/fuses devDependency");
  assert.ok(pkg.scripts?.build?.includes("rmSync('dist/main'"), "build script must clean dist/main");
  assert.ok(pkg.scripts?.["stage:native:release"]?.includes("--release"));
  assert.ok(
    pkg.scripts?.["test:persistence"]?.includes("test-desktop-packaging-t151.mjs"),
    "test:persistence must run test-desktop-packaging-t151.mjs",
  );

  const fusesSrc = fs.readFileSync(path.join(desktopRoot, "scripts", "apply-fuses.mjs"), "utf8");
  assert.ok(!fusesSrc.includes("app-builder-lib"), "apply-fuses.mjs must not traverse private electron-builder internals");

  // Verify `sim-broker.ts` sends `preload` immediately on `spawnInitial()`.
  const Module = require("node:module");
  const origLoad = Module._load;
  const posted = [];
  Module._load = function (request, parent, isMain) {
    if (request === "electron") {
      return {
        app: { isPackaged: false },
        MessageChannelMain: class {
          constructor() {
            this.port1 = { close() {} };
            this.port2 = { close() {} };
          }
        },
        utilityProcess: {
          fork: () => ({
            on() {},
            postMessage: (m) => posted.push(m),
            kill() {},
          }),
        },
      };
    }
    if (request === "./app-protocol.js") {
      return { resolveAssetsRoot: () => "/fake/assets", resolveY200FixturePath: () => null };
    }
    return origLoad.call(this, request, parent, isMain);
  };
  delete require.cache[distMain("sim-broker.js")];
  try {
    const broker = require(distMain("sim-broker.js")).createSimBroker({
      isSpikeMode: false,
      getMainWindow: () => null,
      isQuitting: () => false,
      resolveSavesDir: () => "saves",
      resolveCrashRecoveryPath: () => "crash-recovery.ttd2",
    });
    broker.spawnInitial();
  } finally {
    Module._load = origLoad;
    delete require.cache[distMain("sim-broker.js")];
  }
  assert.equal(posted.length, 1);
  assert.equal(posted[0].type, "preload");
  assert.equal(posted[0].dataDir, path.join("/fake/assets", "data"));

  // Verify `sim-control.js` handles `preload` idempotently before `init-port`.
  const simControl = require(distMain("sim-control.js"));
  let loadCalls = 0;
  let loaded = false;
  const fakeSim = {
    loadGameDataDir: () => {
      loadCalls += 1;
      return Buffer.from(JSON.stringify({ ok: true }));
    },
    post: () => Buffer.from(JSON.stringify({ kind: "pong" })),
  };
  const origParentPort = process.parentPort;
  const msgs = [];
  process.parentPort = { postMessage: (m) => msgs.push(m) };
  try {
    const handler = simControl.createParentMessageHandler({
      allowTestCrash: false,
      cancelActiveRun() {},
      maybeRestartIfPoisoned() {},
      syncCalendar() {},
      ensureSimLoaded: () => fakeSim,
      isDataPreloaded: () => loaded,
      getDataLoadError: () => null,
      setDataLoadState: (ok) => { loaded = ok; },
      getAddonPath: () => "napi-sim.node",
      getY200FixturePath: () => null,
      setY200FixturePath() {},
      getRecoveryTtd2Path: () => null,
      setRecoveryTtd2Path() {},
      setSavesDir() {},
      setIsPackaged() {},
      attachPort() {},
      closePort() {},
    });
    await handler({ data: { type: "preload", isPackaged: false, dataDir: "/fake/assets/data" } });
    assert.equal(loadCalls, 1);
    assert.equal(loaded, true);
    await handler({ data: { type: "init-port", isPackaged: false, dataDir: "/fake/assets/data" }, ports: [{ close() {} }] });
    assert.equal(loadCalls, 1, "init-port must reuse preloaded GameData");
    assert.equal(msgs.find((m) => m.type === "sim-ready")?.dataLoaded, true);
  } finally {
    process.parentPort = origParentPort;
  }
});
