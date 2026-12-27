/**
 * Wave 21 Stage S1 (`w21-03-icons-artwork`) unit tests:
 * - `W21-03-01`: `/assets/*` HTTP Cache-Control/ETag/304 middleware + `asset_preloader.ts` (`warmImageUrls`, `CORE_UI_PRELOAD_URLS`)
 * - `W21-03-02`: `ui_live_probe.mjs` `img.decode()` wait, Dao Do 4-sheet wait, Wiki ready wait, combat exit via `btn-fight-back-map`
 * - `W21-03-03`: All 731 disk-verified `named_*.png` artifact icons unlocked in `asset_resolvers.ts`
 * - `W21-03-04`: `{sym:id}`, `{sym_id}`, `[img]...[/img]` AST parsing, `stripMarkup`, and all 80 `assets/icons/symbols/*.png`
 * - `W21-03-05`: `InlineSymbol` micro-glyph presets & `SpiritStoneAmount` exports
 * - `W21-03-06`: `hu_khong`/`huyet` colorblind fallback, `REALM_FRAME_APERTURES[0]` alignment & `sable`/`marten` beast portrait fallback
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import http, { type IncomingMessage, type ServerResponse } from "node:http";
import moduleApi from "node:module";
import { Socket } from "node:net";
import path from "node:path";
import { describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import ts from "typescript";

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
    if (url.startsWith("file://") && url.endsWith(".tsx")) {
      const source = fs.readFileSync(fileURLToPath(url), "utf8");
      const transpiled = ts.transpileModule(source, {
        fileName: fileURLToPath(url),
        compilerOptions: {
          module: ts.ModuleKind.ESNext,
          target: ts.ScriptTarget.ES2022,
          jsx: ts.JsxEmit.ReactJSX,
        },
      });
      return { format: "module", source: transpiled.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const HERE = path.dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = path.resolve(HERE, "../../../..");
const ASSETS_DIR = path.join(REPO_ROOT, "assets");
const WEB_ROOT = path.resolve(HERE, "..");

const {
  extractMarkupLinks,
  flattenMarkup,
  parseMarkup,
  stripMarkup,
} = await import("../src/l10n/markup.js");
const {
  NAMED_ITEM_ICON_SET,
  REALM_FRAME_APERTURES,
  isElementColorblindFallback,
  realmApertureInsetStyle,
  resolveBeastIcon,
  resolveElementIcon,
  resolveItemIcon,
} = await import("../src/ui/components/asset_resolvers.js");
const {
  CORE_UI_PRELOAD_URLS,
  getWarmedImageCount,
  isImageWarmed,
  resetAssetPreloaderForTest,
  warmImageUrls,
} = await import("../src/ui/components/asset_preloader.js");
const {
  getAllRegisteredSymbolIds,
  resolveEntityInlineIcon,
  resolveSymbolIcon,
} = await import("../src/ui/components/InlineSymbol.js");
const {
  resolveAssetCacheControl,
  serveRepoAssetsPlugin,
} = await import("../vite.config.js");

function assetUrlToDisk(url: string): string {
  assert.ok(url.startsWith("/assets/"), `expected /assets/ URL, got ${url}`);
  return path.join(REPO_ROOT, url.slice(1));
}

describe("W21-03-03 & W21-03-06 — 731 Named Artifact Icons, Beast Fallbacks & Colorblind Safety", () => {
  it("unlocks all 731 disk-verified named_*.png artifact icons with zero 404s", () => {
    const diskNamed = fs
      .readdirSync(path.join(ASSETS_DIR, "icons/items"))
      .filter((f) => f.startsWith("named_") && f.endsWith(".png"))
      .sort();
    assert.equal(diskNamed.length, 731);
    assert.equal(NAMED_ITEM_ICON_SET.size, 731);

    for (const stem of NAMED_ITEM_ICON_SET) {
      const diskPath = path.join(ASSETS_DIR, "icons/items", `named_${stem}.png`);
      assert.equal(fs.existsSync(diskPath), true, `named icon missing on disk: ${diskPath}`);
      const resolved = resolveItemIcon(stem, "artifact");
      assert.equal(resolved, `/assets/icons/items/named_${stem}.png`);
    }

    // Hyphenated, prefixed, underscored-input, and the 2 underscored disk icons all resolve cleanly.
    assert.equal(
      resolveItemIcon("blade-edge-hiding-robe", "artifact"),
      "/assets/icons/items/named_blade-edge-hiding-robe.png",
    );
    assert.equal(
      resolveItemIcon("named_blade-edge-hiding-robe", "artifact"),
      "/assets/icons/items/named_blade-edge-hiding-robe.png",
    );
    assert.equal(
      resolveItemIcon("blade_edge_hiding_robe", "artifact"),
      "/assets/icons/items/named_blade-edge-hiding-robe.png",
    );
    assert.equal(
      resolveItemIcon("nhat_nguyet_thuc_kinh", "artifact"),
      "/assets/icons/items/named_nhat_nguyet_thuc_kinh.png",
    );
    assert.equal(
      resolveItemIcon("nhat-thuc-thien-quang-kiem", "artifact"),
      "/assets/icons/items/named_nhat_thuc_thien_quang_kiem.png",
    );

    // Cross-check against assets/data/items_named.json (at least 731 of 754 resolve bespoke art).
    const namedJson = JSON.parse(
      fs.readFileSync(path.join(ASSETS_DIR, "data/items_named.json"), "utf8"),
    ) as { readonly named: ReadonlyArray<{ readonly id: string }> };
    let bespokeHits = 0;
    for (const item of namedJson.named) {
      const url = resolveItemIcon(item.id, "artifact");
      assert.equal(fs.existsSync(assetUrlToDisk(url)), true, `named item ${item.id} resolved to missing file ${url}`);
      if (url.startsWith("/assets/icons/items/named_")) {
        bespokeHits += 1;
      }
    }
    assert.equal(bespokeHits, 731, `expected 731 bespoke named icon hits, got ${bespokeHits}`);
  });

  it("resolves sable/marten beast fallbacks, hu_khong/huyet colorblind fallback, and aligned aperture[0]", () => {
    for (const bid of ["sable", "wild_marten", "frost_sable_spirit", "snow_marten"]) {
      const url = resolveBeastIcon(bid);
      assert.equal(url, "/assets/portraits/beasts/family_sable_marten.webp");
      assert.equal(fs.existsSync(assetUrlToDisk(url)), true);
    }

    // hu_khong and huyet safely return base icons in colorblind mode (zero 404s) and flag fallback=true.
    for (const el of ["hu_khong", "huyet", "void", "blood"]) {
      const cbUrl = resolveElementIcon(el, true);
      assert.equal(fs.existsSync(assetUrlToDisk(cbUrl)), true, `colorblind fallback exists: ${cbUrl}`);
      assert.equal(cbUrl.endsWith("_cb.png"), false);
      assert.equal(isElementColorblindFallback(el, true), true);
      assert.equal(isElementColorblindFallback(el, false), false);
    }
    assert.equal(isElementColorblindFallback("kim", true), false);
    assert.equal(resolveElementIcon("kim", true), "/assets/icons/symbols/elem_kim_cb.png");

    // Aperture fallback aligns with REALM_FRAME_APERTURES[0].
    const ap0 = REALM_FRAME_APERTURES[0]!;
    const style0 = realmApertureInsetStyle(0);
    assert.equal(style0.left, `${(ap0[0] * 100).toFixed(2)}%`);
    assert.equal(style0.top, `${(ap0[1] * 100).toFixed(2)}%`);
  });
});

describe("W21-03-04 & W21-03-05 — Inline Symbol Parser, stripMarkup & All 80 Symbol PNGs", () => {
  it("parses {sym:id}, {sym_id}, and safe [img]...[/img] alongside links/italics with zero XSS", () => {
    assert.equal(stripMarkup("[[a|b]]"), "b");
    assert.equal(stripMarkup("[[sect:s1|Thiên Xu Tông]]"), "Thiên Xu Tông");
    assert.equal(
      stripMarkup("Gain {sym:linh_thach} 10 from [[sect:s1|Thiên Xu Tông]] [i]({sym_qi} +5)[/i]"),
      "Gain 10 from Thiên Xu Tông ( +5)",
    );

    const parsed = parseMarkup(
      "Cost {sym:linh_thach} 12 {sym_hp} [img width=18 height=18 valign=center]res://assets/icons/symbols/sym_qi.png[/img] [i]{sym:elem:hoa} [[prov:v1|Hồng Châu]][/i]",
    );
    const symIds = parsed
      .filter((n) => n.kind === "symbol")
      .map((n) => n.id);
    assert.deepEqual(symIds, [
      "linh_thach",
      "sym_hp",
      "/assets/icons/symbols/sym_qi.png",
    ]);

    const italic = parsed.find((n) => n.kind === "italic");
    assert.ok(italic !== undefined && italic.kind === "italic");
    assert.equal(italic.children[0]?.kind, "symbol");
    assert.equal(italic.children[0]?.kind === "symbol" ? italic.children[0].id : "", "elem:hoa");

    const links = extractMarkupLinks(parsed);
    assert.equal(links.length, 1);
    assert.equal(links[0]?.key, "prov:v1");
    assert.equal(links[0]?.shown, "Hồng Châu");
    assert.equal(flattenMarkup(parsed).includes("Hồng Châu"), true);

    // Unsafe [img] / malformed tokens stay literal plain text.
    const unsafe = parseMarkup(
      "[img]javascript:alert(1)[/img] [img]../../secret.png[/img] <script>x</script> {sym:bad id}",
    );
    assert.equal(unsafe.every((n) => n.kind === "text"), true);
    assert.equal(flattenMarkup(unsafe).includes("<script>x</script>"), true);
  });

  it("verifies every registered symbol ID, all 80 symbols/*.png, micro-glyph presets & entity icons on disk", () => {
    const allIds = getAllRegisteredSymbolIds();
    assert.ok(allIds.length >= 160);
    for (const id of allIds) {
      const normal = resolveSymbolIcon(id, false);
      assert.ok(normal !== null, `symbol ${id} returned null`);
      assert.equal(fs.existsSync(assetUrlToDisk(normal)), true, `symbol ${id} missing: ${normal}`);
      const cb = resolveSymbolIcon(id, true);
      assert.ok(cb !== null, `symbol ${id} (cb) returned null`);
      assert.equal(fs.existsSync(assetUrlToDisk(cb)), true, `symbol ${id} (cb) missing: ${cb}`);
    }

    // All 80 PNGs in assets/icons/symbols/ are reachable via resolveSymbolIcon.
    const diskSyms = fs
      .readdirSync(path.join(ASSETS_DIR, "icons/symbols"))
      .filter((f) => f.endsWith(".png"))
      .sort();
    assert.equal(diskSyms.length, 80);
    const reachable = new Set<string>();
    for (const id of allIds) {
      const n = resolveSymbolIcon(id, false);
      const c = resolveSymbolIcon(id, true);
      if (n !== null) reachable.add(n);
      if (c !== null) reachable.add(c);
    }
    for (const fname of diskSyms) {
      assert.equal(
        reachable.has(`/assets/icons/symbols/${fname}`),
        true,
        `symbols PNG not reachable through InlineSymbol: ${fname}`,
      );
    }

    // All micro-glyph presets & entity link prefixes resolve on disk.
    for (const preset of [
      "star_on", "star_off", "check_done", "check_pending", "cross_no",
      "trend_up", "trend_down", "bullet_seal", "spark_gem", "warning", "lock",
    ]) {
      const url = resolveSymbolIcon(preset, false);
      assert.ok(url !== null && fs.existsSync(assetUrlToDisk(url)), `preset ${preset} missing`);
    }
    for (const entityKey of [
      "sect:s1", "person:p2", "prov:v3", "place:l4", "item:i5",
      "item:blade-edge-hiding-robe", "art:blade_sword_rain", "effect:bleed",
      "realm:2", "elem:hoa", "term:linh_thach", "p9", "s4", "v7", "l23",
    ]) {
      const url = resolveEntityInlineIcon(entityKey, false);
      assert.ok(url !== null && fs.existsSync(assetUrlToDisk(url)), `entityKey ${entityKey} -> ${url}`);
    }
  });
});

describe("W21-03-01 & W21-03-02 — Asset Preloader, Vite HTTP Cache Headers & Live Probe Contract", () => {
  it("verifies CORE_UI_PRELOAD_URLS exist on disk and warmImageUrls deduplicates & decodes", async () => {
    assert.ok(CORE_UI_PRELOAD_URLS.length >= 100);
    for (const url of CORE_UI_PRELOAD_URLS) {
      assert.equal(fs.existsSync(assetUrlToDisk(url)), true, `preload URL missing on disk: ${url}`);
    }

    resetAssetPreloaderForTest();
    const decoded: string[] = [];
    const origImage = globalThis.Image;
    class MockImage {
      decoding = "";
      complete = false;
      naturalWidth = 64;
      onload: (() => void) | null = null;
      onerror: (() => void) | null = null;
      private _src = "";
      get src(): string {
        return this._src;
      }
      set src(val: string) {
        this._src = val;
        this.complete = true;
        queueMicrotask(() => this.onload?.());
      }
      async decode(): Promise<void> {
        decoded.push(this._src);
      }
    }
    Object.defineProperty(globalThis, "Image", { value: MockImage, configurable: true, writable: true });
    try {
      await warmImageUrls(
        [
          "/assets/icons/symbols/sym_hp.png",
          "/assets/icons/symbols/sym_qi.png",
          "/assets/icons/symbols/sym_hp.png",
          null,
          "",
        ],
        { batchSize: 1 },
      );
      assert.equal(decoded.length, 2);
      assert.equal(isImageWarmed("/assets/icons/symbols/sym_hp.png"), true);
      assert.equal(getWarmedImageCount(), 2);

      // Second call skips already-warmed URLs.
      await warmImageUrls(["/assets/icons/symbols/sym_hp.png"]);
      assert.equal(decoded.length, 2);
    } finally {
      Object.defineProperty(globalThis, "Image", { value: origImage, configurable: true, writable: true });
      resetAssetPreloaderForTest();
    }
  });

  it("emits Cache-Control, Last-Modified, ETag and 304 Not Modified in vite.config.ts middleware", () => {
    assert.equal(resolveAssetCacheControl(false), "public, max-age=3600");
    assert.equal(resolveAssetCacheControl(true), "public, max-age=31536000, immutable");

    const plugin = serveRepoAssetsPlugin();
    type MiddlewareFn = (req: IncomingMessage, res: ServerResponse, next: () => void) => void;
    const captured: MiddlewareFn[] = [];
    const fakeServer = {
      middlewares: {
        use(fn: MiddlewareFn) {
          captured.push(fn);
        },
      },
    };
    const hook = plugin.configurePreviewServer;
    assert.equal(typeof hook, "function");
    if (typeof hook === "function") {
      hook.call({} as never, fakeServer as never);
    }
    const middleware = captured[0];
    assert.ok(middleware !== undefined, "preview middleware registered");

    const makeMockReqRes = (url: string, method: string, headers: Record<string, string>) => {
      const sock = new Socket();
      const req = new http.IncomingMessage(sock);
      req.url = url;
      req.method = method;
      req.headers = headers;
      const res = new http.ServerResponse(req);
      res.end = (() => res) as ServerResponse["end"];
      return { req, res };
    };

    const call1 = makeMockReqRes("/assets/icons/symbols/sym_hp.png", "HEAD", {});
    middleware(call1.req, call1.res, () => assert.fail("should serve repo asset directly"));
    assert.equal(call1.res.statusCode, 200);
    assert.equal(call1.res.getHeader("cache-control"), "public, max-age=31536000, immutable");
    const etag = String(call1.res.getHeader("etag") ?? "");
    assert.ok(etag.startsWith('W/"'));
    assert.ok(String(call1.res.getHeader("last-modified") ?? "").length > 0);

    // Conditional 304 on matching ETag.
    const call304 = makeMockReqRes("/assets/icons/symbols/sym_hp.png", "GET", {
      "if-none-match": etag,
    });
    middleware(call304.req, call304.res, () => assert.fail("should respond 304"));
    assert.equal(call304.res.statusCode, 304);
  });

  it("verifies ui_live_probe.mjs awaits img.decode(), Dao Do 4 sheets, Wiki ready, and exits Combat cleanly", () => {
    const probeSrc = fs.readFileSync(path.join(REPO_ROOT, "v2/tools/qa/ui_live_probe.mjs"), "utf8");
    assert.equal(probeSrc.includes("waitForVisibleImagesDecoded"), true);
    assert.equal(probeSrc.includes("img.decode()"), true);
    assert.equal(probeSrc.includes("!img.complete || natW === 0 || natH === 0"), true);
    assert.equal(probeSrc.includes("waitForDaoDoSheets"), true);
    assert.equal(probeSrc.includes("sheetsLoaded ?? 0) >= 4"), true);
    assert.equal(probeSrc.includes("waitForWikiReady"), true);
    assert.equal(probeSrc.includes("btn-fight-back-map"), true);
    assert.equal(probeSrc.includes('data-fullscreen-kind="fight"'), true);
    assert.equal(probeSrc.includes("\r"), false, "ui_live_probe.mjs must be strict LF");
  });

  it("enforces strict LF (0 CR) and <= 600 LOC across all w21-03 owned TS/TSX files", () => {
    const files = [
      path.join(WEB_ROOT, "vite.config.ts"),
      path.join(WEB_ROOT, "src/main.tsx"),
      path.join(WEB_ROOT, "src/l10n/markup.ts"),
      path.join(WEB_ROOT, "src/l10n/index.ts"),
      path.join(WEB_ROOT, "src/ui/components/asset_resolvers.ts"),
      path.join(WEB_ROOT, "src/ui/components/asset_preloader.ts"),
      path.join(WEB_ROOT, "src/ui/components/InlineSymbol.tsx"),
      path.join(WEB_ROOT, "src/ui/components/EntityLink.tsx"),
      path.join(WEB_ROOT, "src/ui/components/index.ts"),
    ];
    for (const filePath of files) {
      const content = fs.readFileSync(filePath, "utf8");
      assert.equal(content.includes("\r"), false, `CR byte found in ${filePath}`);
      const loc = content.split("\n").length;
      assert.ok(loc <= 600, `${filePath} exceeds 600 LOC (${loc})`);
    }
  });
});
