/**
 * Places Atlas window (`T-117`): Development sort, precomputed search folding,
 * browse/scroll memory, WindowHost route + overlay hand-off.
 * Pure Node test runner (`node --test`).
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import moduleApi from "node:module";
import path from "node:path";
import { beforeEach, describe, it } from "node:test";
import { fileURLToPath, pathToFileURL } from "node:url";
import { createElement } from "react";
import { renderToStaticMarkup } from "react-dom/server";
import ts from "typescript";
import type { PlaceDetailView, ProvinceDetailView, ProvinceRow } from "@ttd/bridge-types";
import type { PlacesLedgerRow } from "../src/ui/overlays/places_ledger_model.js";
import type { PlacesViewState } from "../src/ui/overlays/places_view_state.js";

moduleApi.registerHooks({
  resolve(specifier, context, nextResolve) {
    if (specifier.startsWith(".") && specifier.endsWith(".js") && context.parentURL !== undefined) {
      const base = path.join(path.dirname(fileURLToPath(context.parentURL)), specifier.slice(0, -3));
      for (const ext of [".ts", ".tsx"]) {
        if (fs.existsSync(base + ext)) return nextResolve(pathToFileURL(base + ext).href, context);
      }
    }
    return nextResolve(specifier, context);
  },
  load(url, context, nextLoad) {
    // The registries discover routes through Vite's `import.meta.glob`, which Node lacks.
    if (url.startsWith("file:") && /\.tsx$|\/(?:window|overlay)_registry\.ts$/.test(url)) {
      const filePath = fileURLToPath(url);
      const source = fs.readFileSync(filePath, "utf8").replace(/import\.meta\.glob\s*(?:<[^>]*>)?\s*\([^)]*\)/gs, "{}");
      const out = ts.transpileModule(source, {
        fileName: filePath,
        compilerOptions: { module: ts.ModuleKind.ESNext, target: ts.ScriptTarget.ES2022, jsx: ts.JsxEmit.ReactJSX },
      });
      return { format: "module", source: out.outputText, shortCircuit: true };
    }
    return nextLoad(url, context);
  },
});

const { buildPlacesLedgerRows } = await import("../src/ui/overlays/world_static_atlas.js");
const { PlacesLedgerList, filterLedgerRows, sortLedgerRows } = await import("../src/ui/overlays/PlacesLedgerList.js");
const { clearPlacesViewState, initialPlacesViewState, normalizePlaceSubject, resolvePendingScroll, savePlacesViewState } =
  await import("../src/ui/overlays/places_view_state.js");
const { computePanelDrawerWidthPx } = await import("../src/ui/shell/ui_windows_config.js");
const { FLEX_FILL_KINDS } = await import("../src/ui/shell/shell_host_helpers.js");
const { canRouteNavWindow, resolvePlacesRoute } = await import("../src/ui/shell/shell_nav_effects.js");
const { createFullScreenHostState } = await import("../src/ui/shell/full_screen_host.js");
const { WindowIconRail } = await import("../src/ui/shell/WindowIconRail.js");
const { bindWindowNavigation, hasWindowNavigationHandler } = await import("../src/ui/components/window_runtime.js");

const SRC = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../src");

function place(id: number, prov: number, region: string, name: string) {
  return {
    id, placeKey: `l${id}`, provinceId: `v${prov}`, provinceNum: prov, provinceName: `Prov ${prov}`,
    regionId: prov, regionName: region, name, nameHan: "", kind: "village", tile: [id, id] as const, gloss: "",
  };
}

function province(num: number, tax: number, qi = 1): ProvinceRow {
  return {
    id: `v${num}`, name: `Prov ${num}`, region_id: `r${num}`, owner_sect_id: null, owner_sect_name: null,
    population: 10, tax_base: tax, qi, place_count: 1,
  };
}

/** Three provinces in regions whose alphabetical order is the reverse of their development. */
const ATLAS = {
  byProvinceNum: new Map(),
  byPlaceNum: new Map(),
  allPlaces: [
    place(1, 1, "A Region", "Low"),
    place(2, 2, "B Region", "Mid"),
    place(3, 3, "C Region", "High"),
    place(4, 1, "A Region", "Low Two"),
  ],
};
const PROVINCES = [province(1, 100), province(2, 500), province(3, 900)];

/** Open province detail whose `infra` (a different scale) would misplace it if used as development. */
const ACTIVE_MID: ProvinceDetailView = {
  province_id: "v2", name: "Prov 2", region_id: "r2", region_name: "B Region", owner_sect_id: null, owner_sect_name: null,
  seat_place_id: null, seat_tile: null, population: 10, tax_base: 500, infra: 3,
  places: [{ id: "l2", name: "Mid", kind: "village", tile: [2, 2], density: 1, danger: 1, has_market: false, is_famous: false, resident_count: 0 }],
  buildings: [], great_projects: [], breakdowns: [], buildable_kinds: [], slots_used: 0, slots_cap: 0,
};

function build(over: Partial<Parameters<typeof buildPlacesLedgerRows>[0]> = {}): readonly PlacesLedgerRow[] {
  return buildPlacesLedgerRows({
    staticAtlas: ATLAS, allProvinces: PROVINCES, activeProv: null, activeProvId: "v1", detail: null, playerLocId: null, ...over,
  });
}

function renderIds(rows: readonly PlacesLedgerRow[], groupByRegion: boolean): { readonly ids: string[]; readonly html: string } {
  const html = renderToStaticMarkup(
    createElement(PlacesLedgerList, {
      rows, selectedPlaceId: "", lang: "en", groupByRegion, collapsedRegions: {},
      onToggleRegion: () => undefined, onSelect: () => undefined, onActivateDetails: () => undefined,
    }),
  );
  return { ids: [...html.matchAll(/data-testid="places-row-(l\d+)"/g)].map((m) => m[1] ?? ""), html };
}

describe("Places — Sort: Development", () => {
  it("ranks by province production, highest first", () => {
    assert.deepEqual(sortLedgerRows(build(), "development", null).map((r) => r.placeId), ["l3", "l2", "l1", "l4"]);
  });

  it("keeps the open province on the same metric as every other province", () => {
    const rows = build({ activeProv: ACTIVE_MID, activeProvId: "v2" });
    assert.equal(rows.find((r) => r.placeId === "l2")?.development, 500);
    assert.deepEqual(sortLedgerRows(rows, "development", null).map((r) => r.placeId), ["l3", "l2", "l1", "l4"]);
  });

  it("gives a detail-only place its province's development", () => {
    const detail: PlaceDetailView = {
      place_id: "l99", name: "Hidden", place_kind: "ruin", province_id: "v3", region_id: "r3", qi_density: 1, danger: 1,
      has_market: false, is_famous: false, tile: null, owner_sect_id: null, owner_sect_name: null, resident_count: 0,
      residents_sample: [], residents: [], great_project_id: null, clues: [],
    };
    assert.equal(build({ detail }).find((r) => r.placeId === "l99")?.development, 900);
  });

  it("breaks ties by richer qi, then name, and puts unknown development last", () => {
    const base = build()[0]!;
    const row = (placeId: string, name: string, development: number | null, qiDensity: number | null): PlacesLedgerRow =>
      ({ ...base, placeId, name, development, qiDensity });
    const rows = [row("l1", "Z", null, 9), row("l2", "B", 5, 1), row("l3", "A", 5, 1), row("l4", "C", 5, 2)];
    assert.deepEqual(sortLedgerRows(rows, "development", null).map((r) => r.placeId), ["l4", "l3", "l2", "l1"]);
  });

  it("renders the sorted order flat, and region bands only for the default sort", () => {
    // l1 and l4 share a region: regrouping would pull l4 up beside l1.
    const byId = new Map(build().map((r) => [r.placeId, r]));
    const order = ["l1", "l3", "l4", "l2"].map((id) => byId.get(id)!);
    const flat = renderIds(order, false);
    assert.deepEqual(flat.ids, ["l1", "l3", "l4", "l2"]);
    assert.equal(flat.html.includes("aria-expanded"), false);
    const grouped = renderIds(order, true);
    assert.deepEqual(grouped.ids, ["l1", "l4", "l3", "l2"]);
    assert.equal((grouped.html.match(/aria-expanded/g) ?? []).length, 3);
    const body = fs.readFileSync(path.join(SRC, "ui/overlays/PlacesPanelOverlay.tsx"), "utf8");
    assert.ok(body.includes('groupByRegion={sortMode === "default"}'));
  });
});

describe("Places — Sort: Danger", () => {
  it("ranks safest first, breaks ties by richer qi, then name, then id, and puts unknown danger last", () => {
    const base = build()[0]!;
    const row = (placeId: string, name: string, danger: number | null, qiDensity: number | null): PlacesLedgerRow =>
      ({ ...base, placeId, name, danger, qiDensity });
    const rows = [
      row("l1", "A", null, 9), row("l2", "A", 3, 9), row("l4", "C", 0, 1), row("l3", "C", 0, 1),
      row("l5", "B", 0, 1), row("l6", "Z", 0, 2), row("l7", "Z", 0, null),
    ];
    assert.deepEqual(sortLedgerRows(rows, "danger", null).map((r) => r.placeId), ["l6", "l5", "l3", "l4", "l7", "l2", "l1"]);
  });
});

describe("Places — precomputed search folding", () => {
  it("folds name, kind, region, province and id into every row at build time", () => {
    const rows = build({ staticAtlas: { ...ATLAS, allPlaces: [place(7, 1, "Đan Huyệt Châu", "Hồng Lô Cốc")] } });
    assert.equal(rows[0]?.foldedHaystack, "hong lo coc village dan huyet chau prov 1  l7");
  });

  it("filters on the haystack alone, never touching row text", () => {
    const guarded = build().map(
      (row) =>
        new Proxy(row, {
          get(target, key, recv): unknown {
            assert.ok(["foldedHaystack", "kind", "hasMarket"].includes(String(key)), `search read row.${String(key)}`);
            return Reflect.get(target, key, recv);
          },
        }),
    );
    assert.equal(filterLedgerRows(guarded, "all", "low").length, 2);
    assert.equal(filterLedgerRows(guarded, "all", "").length, 4);
    assert.equal(filterLedgerRows(guarded, "seats", "low").length, 0);
  });

  it("refreshes a haystack when the row's text changes", () => {
    assert.equal(filterLedgerRows(build(), "all", "thien xu").length, 0);
    const owned = PROVINCES.map((p) => (p.id === "v3" ? { ...p, owner_sect_name: "Thiên Xu Tông" } : p));
    assert.deepEqual(filterLedgerRows(build({ allProvinces: owned }), "all", "thien xu").map((r) => r.placeId), ["l3"]);
    assert.equal(filterLedgerRows(build(), "all", "thien xu").length, 0);
  });
});

describe("Places — scroll and mount state", () => {
  const browsed: PlacesViewState = {
    subject: "v5", selectedProvId: "v3", selectedPlaceId: "l3", detailsExpanded: true, searchText: "bang tam",
    catFilter: "towns", sortMode: "development", pageIdx: 2, collapsedRegions: { "A Region": true }, scrollTop: 700,
  };
  beforeEach(() => clearPlacesViewState());

  it("opens fresh with the subject selected", () => {
    const st = initialPlacesViewState(0, "l12");
    assert.deepEqual(
      [st.selectedPlaceId, st.selectedProvId, st.detailsExpanded, st.sortMode, st.pageIdx, st.scrollTop],
      ["l12", "", true, "default", 0, 0],
    );
    assert.equal(initialPlacesViewState(0, "v5").selectedProvId, "v5");
    assert.equal(normalizePlaceSubject(" place:L12 "), "l12");
  });

  it("restores everything when returning to the same subject", () => {
    savePlacesViewState(0, browsed);
    assert.deepEqual(initialPlacesViewState(0, "v5"), browsed);
  });

  it("keeps browse state but follows a new subject's selection", () => {
    savePlacesViewState(0, browsed);
    const st = initialPlacesViewState(0, "l20");
    assert.deepEqual([st.selectedPlaceId, st.selectedProvId, st.detailsExpanded], ["l20", "", true]);
    assert.deepEqual([st.searchText, st.sortMode, st.pageIdx, st.scrollTop], ["bang tam", "development", 2, 700]);
  });

  it("forgets browse state after a world reset", () => {
    savePlacesViewState(0, browsed);
    assert.equal(initialPlacesViewState(1, "v5").scrollTop, 0);
    assert.equal(initialPlacesViewState(1, "v5").searchText, "");
  });

  it("holds a remembered offset until the list is tall enough", () => {
    assert.deepEqual(resolvePendingScroll(700, 120), { top: 120, pending: 700 });
    assert.deepEqual(resolvePendingScroll(700, -5), { top: 0, pending: 700 });
    assert.deepEqual(resolvePendingScroll(700, 2000), { top: 700, pending: null });
  });
});

describe("Places — WindowHost hosting", () => {
  it("routes every Places alias into the `places` window with a bare subject", () => {
    assert.deepEqual(resolvePlacesRoute("places", "v5"), { kind: "places", subject: "v5" });
    assert.deepEqual(resolvePlacesRoute("places_panel", "l12"), { kind: "places", subject: "l12" });
    assert.deepEqual(resolvePlacesRoute("place:l12", ""), { kind: "places", subject: "l12" });
    assert.deepEqual(resolvePlacesRoute("L12", ""), { kind: "places", subject: "L12" });
    for (const other of ["provinces", "world_legends", "l12x", "news"]) assert.equal(resolvePlacesRoute(other, "l1"), null);
  });

  it("refuses to open behind settings, event modals and the game menu", () => {
    const fs0 = createFullScreenHostState();
    const over = (id: string) => [{ id, subject: "", payload: null }];
    assert.equal(canRouteNavWindow("places", fs0, false, false, []), true);
    assert.equal(canRouteNavWindow("places", fs0, false, false, over("places_panel")), true);
    assert.equal(canRouteNavWindow("places", fs0, true, false, []), false);
    assert.equal(canRouteNavWindow("places", fs0, false, false, over("game_menu")), false);
  });

  it("lights the rail button while the window is open", () => {
    const pressed = (activePanelKind: string | null): string | undefined =>
      /aria-pressed="(\w+)" data-testid="btn-open-window-places"/.exec(
        renderToStaticMarkup(createElement(WindowIconRail, { activePanelKind, activeFullKind: null, onOpen: () => undefined })),
      )?.[1];
    assert.equal(pressed("places"), "true");
    assert.equal(pressed("provinces"), "false");
    assert.equal(pressed(null), "false");
  });

  it("knows whether a shell router is bound", () => {
    assert.equal(hasWindowNavigationHandler(), false);
    bindWindowNavigation(() => undefined);
    assert.equal(hasWindowNavigationHandler(), true);
    bindWindowNavigation(null);
    assert.equal(hasWindowNavigationHandler(), false);
  });

  it("registers a `places` panel route at the v1 drawer width", () => {
    const route = fs.readFileSync(path.join(SRC, "ui/windows/places/route.tsx"), "utf8");
    assert.ok(route.includes('kind: "places"') && route.includes('surface: "panel"') && route.includes("<PlacesAtlasBody"));
    assert.ok(route.includes('useWindowDynamicTitle("places"'));
    assert.equal(FLEX_FILL_KINDS.has("places"), true, "the ledger scrolls itself; the host must not");
    assert.equal(computePanelDrawerWidthPx(1920, "places"), 616);
    assert.equal(computePanelDrawerWidthPx(1280, "places"), 406);
  });
});
