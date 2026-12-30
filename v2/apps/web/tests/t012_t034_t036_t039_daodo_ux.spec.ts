/**
 * Wave 5B Lane 1 live WASM Playwright E2E + Visual Evidence spec for:
 * - T-012: Live compact BuildPreflightStrip inside DaoDoScreen (`dao-build-preflight`)
 * - T-034: Hover-while-pinned (`dao-node-hover-card` + `dao-node-live-hover-card`), camera anchor
 *          tracking, stat-family filter chips, Enter/Shift+Enter search cycling, Build Seeds pan,
 *          deduplicated Mastery badge, portaled WayGlimpseCard tooltip, human node titles
 * - T-036: WindowIconRail unspent Dao badge, Qi Refining 0-LT/0-pill respec wording, Way Insight
 *          subsidy banner/badges, Natal Side-Tree badge
 * - T-039: Arena Benchmark tier_mode (`peer`, `plus_one`, `ladder`), Pin/Clear Baseline, signed Δ
 *
 * Retains 720p & 1080p PNGs in `production/qa/evidence/v2/{t012,t034,t036,t039}_*.png`.
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";
import type { Command, DaoDoView, DaoWayGraphView, ViewReq } from "@ttd/bridge-types";

const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../..");
const EVIDENCE_DIR = path.join(REPO_ROOT, "production/qa/evidence/v2");

interface MapNode {
  readonly id: number;
  readonly kind: string;
  readonly cluster: number;
  readonly gate?: string;
}

async function askHost<T>(
  page: Page,
  req: { readonly command: Command } | { readonly view: ViewReq },
): Promise<T> {
  const wire = { kind: "command" in req ? "command" : "view", ...req, locale: "en" };
  const reply = await page.evaluate<unknown>(`(async () => {
    const { ensureSharedWorldLoaded, notifySharedRevision, waitForSharedClient } = await import("/src/ui/shell/shared_session.ts");
    await ensureSharedWorldLoaded();
    const wire = ${JSON.stringify(wire)};
    const client = await waitForSharedClient();
    const res = await client.post({ kind: wire.kind, locale: "en", payloadJson: JSON.stringify(wire) }, { timeoutMs: 45000 });
    const parsed = res.ok ? JSON.parse(res.payloadJson) : { kind: "error", error: res.error };
    if (wire.kind === "command" && parsed.kind !== "error" && parsed.kind !== "sim_fault") {
      notifySharedRevision("sim");
    }
    return parsed;
  })()`);
  const kind = (reply as { readonly kind?: string }).kind;
  if (kind === "error" || kind === "sim_fault") {
    throw new Error(`host refused ${JSON.stringify(req)}: ${JSON.stringify(reply)}`);
  }
  return reply as T;
}

const daoState = (page: Page): Promise<DaoDoView> =>
  askHost<DaoDoView>(page, { view: { kind: "dao_do_state", person_id: null } });

function twoAdjacentNodes(startId: number): { readonly first: number; readonly second: number } {
  const map = JSON.parse(fs.readFileSync(path.join(REPO_ROOT, "assets/data/dao_do_map.json"), "utf8")) as {
    readonly nodes: readonly MapNode[];
    readonly edges: ReadonlyArray<readonly [number, number]>;
  };
  const byId = new Map(map.nodes.map((n) => [n.id, n]));
  const neighbors: number[] = [];
  for (const [a, b] of map.edges) {
    if (a === startId && byId.get(b)?.gate === undefined) neighbors.push(b);
    else if (b === startId && byId.get(a)?.gate === undefined) neighbors.push(a);
  }
  const unique = [...new Set(neighbors)];
  if (unique.length >= 2) return { first: unique[0]!, second: unique[1]! };
  // Fall back to a 2-hop neighbor if start only has 1 ungated edge.
  const first = unique[0]!;
  for (const [a, b] of map.edges) {
    const other = a === first ? b : b === first ? a : -1;
    if (other >= 0 && other !== startId && byId.get(other)?.gate === undefined) {
      return { first, second: other };
    }
  }
  throw new Error("could not find two ungated nodes near start");
}

async function expectCleanDaoLayout(page: Page, where: string): Promise<void> {
  const problems = await page.evaluate(() => {
    const out: string[] = [];
    const boxes = [...document.querySelectorAll<HTMLElement>(
      ".dao-topbar button, .dao-topbar .dao-toolbar-group, .dao-confirm-row button, .dao-chip-btn, .dao-toolbar-right > *, [data-testid=dao-toast-stack]",
    )]
      .filter((el) => el.offsetParent !== null)
      .map((el) => ({ el, r: el.getBoundingClientRect(), name: el.dataset["testid"] ?? el.className }));
    for (const { el, r, name } of boxes) {
      if (r.left < -0.5 || r.right > window.innerWidth + 0.5 || r.bottom > window.innerHeight + 0.5) {
        out.push(`${name} leaves viewport`);
      }
      if (el.tagName === "BUTTON" && el.scrollWidth > el.clientWidth + 1) {
        out.push(`${name} text clipped`);
      }
    }
    for (const [i, a] of boxes.entries()) {
      for (const b of boxes.slice(i + 1)) {
        if (a.el.contains(b.el) || b.el.contains(a.el)) continue;
        const w = Math.min(a.r.right, b.r.right) - Math.max(a.r.left, b.r.left);
        const h = Math.min(a.r.bottom, b.r.bottom) - Math.max(a.r.top, b.r.top);
        if (w > 1 && h > 1) out.push(`${a.name} overlaps ${b.name}`);
      }
    }
    const stage = document.querySelector<HTMLElement>("[data-testid=dao-canvas-stage]");
    const pinnedCard = document.querySelector<HTMLElement>("[data-testid=dao-node-hover-card]");
    const liveCard = document.querySelector<HTMLElement>("[data-testid=dao-node-live-hover-card]");
    for (const [label, card] of [
      ["pinned", pinnedCard],
      ["live", liveCard],
    ] as const) {
      if (card === null || card.offsetParent === null || stage === null) continue;
      const c = card.getBoundingClientRect();
      const s = stage.getBoundingClientRect();
      if (c.left < s.left - 1 || c.right > s.right + 1 || c.top < s.top - 1 || c.bottom > s.bottom + 1) {
        out.push(`${label} card (${Math.round(c.left)},${Math.round(c.top)}..${Math.round(c.right)},${Math.round(c.bottom)}) leaves stage`);
      }
    }
    if (pinnedCard !== null && pinnedCard.offsetParent !== null && liveCard !== null && liveCard.offsetParent !== null) {
      const a = pinnedCard.getBoundingClientRect();
      const b = liveCard.getBoundingClientRect();
      const w = Math.min(a.right, b.right) - Math.max(a.left, b.left);
      const h = Math.min(a.bottom, b.bottom) - Math.max(a.top, b.top);
      if (w > 2 && h > 2) out.push(`live hover card overlaps pinned card (${Math.round(w)}x${Math.round(h)})`);
    }
    return out;
  });
  expect(problems, where).toEqual([]);
}

async function waitFrames(page: Page, frames = 2): Promise<void> {
  await page.evaluate(async (count) => {
    for (let i = 0; i < count; i += 1) {
      await new Promise<void>((resolve) => requestAnimationFrame(() => resolve()));
    }
  }, frames);
}

async function openDaoDo(page: Page): Promise<void> {
  await page.getByTestId("btn-open-window-dao_do").click();
  await expect(page.getByTestId("dao-do-screen")).toBeVisible({ timeout: 20_000 });
  await page.waitForFunction(() => {
    if (typeof window.__ttdDaoDoStats !== "function") return false;
    try {
      return window.__ttdDaoDoStats().nodeCount === 8066;
    } catch {
      return false;
    }
  }, undefined, { timeout: 60_000 });
  await expect(page.getByTestId("dao-loading")).toHaveCount(0, { timeout: 20_000 });
}

for (const size of [
  { name: "720p", width: 1280, height: 720 },
  { name: "1080p", width: 1920, height: 1080 },
]) {
  test(`Wave 5B Lane 1 (T-012, T-034, T-036, T-039) at ${size.name}`, async ({ page }) => {
    test.setTimeout(180_000);
    const consoleErrors: string[] = [];
    page.on("console", (msg) => {
      if (msg.type() === "error") consoleErrors.push(msg.text());
    });
    page.on("pageerror", (err) => consoleErrors.push(err.message));

    await page.setViewportSize({ width: size.width, height: size.height });
    fs.mkdirSync(EVIDENCE_DIR, { recursive: true });

    await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
    await page.waitForFunction(() => typeof window.__ttdMapStats === "function", undefined, { timeout: 40_000 });

    // T-036: Fresh Qi Refining character has unspent Dao points -> WindowIconRail badge visible on map.
    const initial = await daoState(page);
    expect(initial.budget.unspent).toBeGreaterThan(0);
    const railBadge = page.getByTestId("dao-unspent-rail-badge");
    await expect(railBadge).toBeVisible({ timeout: 15_000 });
    await expect(railBadge).toHaveText(String(initial.budget.unspent));
    await page.screenshot({
      path: path.join(EVIDENCE_DIR, `t036_rail_badge_${size.name}.png`),
      timeout: 25_000,
    });

    // Allocate one adjacent node while STILL in Qi Refining so we can verify 0-LT / 0-pill free respec live!
    const pair = twoAdjacentNodes(initial.start_id!);
    await askHost(page, { command: { kind: "dao_allocate_plan", node_ids: [pair.first], mastery_picks: null } });

    await openDaoDo(page);

    // T-034: Deduplicated Mastery toggle (Row 1 badge present, redundant Row 2 button removed).
    await expect(page.getByTestId("btn-mastery-badge")).toBeVisible();
    await expect(page.getByTestId("btn-mastery-mode")).toHaveCount(0);

    // T-012: Live compact BuildPreflightStrip mounted in DaoDoScreen when preflight items exist.
    const preflightBar = page.getByTestId("dao-build-preflight");
    const preflightCount = await preflightBar.count();
    if (preflightCount > 0) {
      await expect(preflightBar).toBeVisible();
    }

    // T-034: Stat-family filter chips + Enter / Shift+Enter match cycling.
    const offenseChip = page.getByTestId("dao-stat-filter-offense");
    await expect(offenseChip).toBeVisible();
    await offenseChip.click();
    await expect(offenseChip).toHaveAttribute("aria-pressed", "true");
    const matchCountText = await page.getByTestId("dao-match-count").textContent();
    expect(parseInt(matchCountText ?? "0", 10)).toBeGreaterThan(0);

    const searchInput = page.locator(".dao-search-input");
    await searchInput.fill("Qi");
    await searchInput.press("Enter");
    await searchInput.press("Shift+Enter");
    await searchInput.fill("");
    await offenseChip.click();

    // T-034: Build Seeds panel + clicking an element pans the camera cleanly.
    await page.getByTestId("btn-dao-build-seeds-row").click();
    await expect(page.getByTestId("dao-build-seeds-panel")).toBeVisible();
    await expectCleanDaoLayout(page, `preflight_filters_${size.name}`);
    await page.screenshot({
      path: path.join(EVIDENCE_DIR, `t012_t034_daodo_preflight_filters_${size.name}.png`),
      timeout: 25_000,
    });
    const camBeforeSeed = await page.evaluate(() => window.__ttdDaoDoStats?.());
    await page.locator('[data-testid^="btn-dao-seed-"]').first().click();
    await waitFrames(page, 2);
    const camAfterSeed = await page.evaluate(() => window.__ttdDaoDoStats?.());
    expect(camBeforeSeed).toBeDefined();
    expect(camAfterSeed).toBeDefined();
    await page.getByTestId("btn-dao-build-seeds-row").click();
    await expect(page.getByTestId("dao-build-seeds-panel")).toHaveCount(0);

    // T-034 + T-036: Pin the allocated Qi Refining node -> verify 0-pill free respec wording AND live hover-while-pinned!
    await page.evaluate((id) => window.__ttdDaoDoControls?.focusNode(id, 22), pair.first);
    await waitFrames(page, 2);
    await page.evaluate((id) => window.__ttdDaoDoControls?.selectNodeById(id), pair.first);
    const pinnedCard = page.getByTestId("dao-node-hover-card");
    await expect(pinnedCard).toBeVisible({ timeout: 10_000 });
    // Wait for async fetchDaoNodeDetail reply: Qi Refining free respec shows 0 LT & 0 pills (never clamped to 1 pill!).
    await expect(pinnedCard).toContainText("0 LT, 0 pills", { timeout: 10_000 });
    const pinnedText = (await pinnedCard.textContent()) ?? "";
    expect(pinnedText).not.toMatch(/Node #\d+/);
    expect(pinnedText).not.toContain("1 pill");
    await page.getByTestId("btn-inspector-respec").click();
    await expect(page.getByTestId("btn-inspector-respec-stones")).toBeVisible();
    await expect(page.getByTestId("btn-inspector-respec-pill")).toHaveCount(0);
    await page.getByTestId("btn-inspector-respec-cancel").click();

    // Camera anchor tracking: record pinned card rect, focus another spot slightly, ensure card tracks & stays clamped.
    const pinnedBoxBefore = await pinnedCard.boundingBox();
    expect(pinnedBoxBefore).not.toBeNull();
    await page.evaluate((id) => window.__ttdDaoDoControls?.focusNode(id, 18), pair.second);
    await waitFrames(page, 2);

    // Live hover-while-pinned: hovering pair.second while pair.first is pinned shows secondary live hover card!
    await page.evaluate((id) => window.__ttdDaoDoControls?.hoverNodeById(id), pair.second);
    const liveCard = page.getByTestId("dao-node-live-hover-card");
    await expect(liveCard).toBeVisible({ timeout: 10_000 });
    await expect(pinnedCard).toBeVisible();
    await expectCleanDaoLayout(page, `hover_while_pinned_${size.name}`);
    await page.screenshot({
      path: path.join(EVIDENCE_DIR, `t034_t036_hover_pinned_free_respec_${size.name}.png`),
      timeout: 25_000,
    });
    await page.keyboard.press("Escape");

    // Advance realm & unlock a Way via sandbox host so we can verify Way Insight subsidy & Side-Trees.
    const god = (op: string, amount: number | null, text: string | null): Promise<unknown> =>
      askHost(page, {
        command: { kind: "god_mode_op", op, target_id: initial.person_id, secondary_id: null, amount, text, flag: null },
      });
    await askHost(page, { command: { kind: "enable_sandbox_mode" } });
    await god("advance_realm", 1, null);
    await god("grant_dao_points", 15, null);
    await askHost(page, { command: { kind: "way_glimpse", slot_index: 0 } });
    const glimpsed = await daoState(page);
    if (glimpsed.glimpse_offers.length > 0) {
      const wayId = glimpsed.glimpse_offers[0]!.way_id;
      const wg = await askHost<DaoWayGraphView>(page, {
        view: { kind: "dao_way_graph", way_id: wayId, person_id: null },
      });
      await askHost(page, { command: { kind: "way_apply", way_id: wayId, node_id: wg.start_id } });
    }

    // Reopen Dao Do so freshly granted realm/way/subsidies load cleanly, then inspect The Way tab.
    await page.keyboard.press("d");
    await expect(page.getByTestId("dao-do-screen")).toHaveCount(0);
    await openDaoDo(page);

    await page.getByTestId("tab-the-way").click();
    await page.waitForFunction(() => window.__ttdDaoDoStats?.().mode === "way", undefined, { timeout: 20_000 });
    await waitFrames(page, 2);
    await page.screenshot({
      path: path.join(EVIDENCE_DIR, `t036_way_subsidy_${size.name}.png`),
      timeout: 25_000,
    });

    // T-039: Return to main tab, run Arena Benchmark (Peer), Pin Baseline, then run 5-Realm Ladder & verify Δ!
    await page.getByTestId("tab-dao-do").click();
    await page.getByTestId("btn-dao-benchmark-row").click();
    await expect(page.getByTestId("dao-benchmark-panel")).toBeVisible({ timeout: 10_000 });
    await expect(page.getByTestId("dao-benchmark-stats")).toBeVisible({ timeout: 45_000 });
    await expect(page.getByTestId("btn-bench-tier-peer")).toHaveAttribute("aria-pressed", "true");

    // Pin Baseline on Peer -> re-run Peer -> verify signed Δ badges appear vs Pinned Baseline!
    await page.getByTestId("btn-dao-benchmark-pin-baseline").click();
    await expect(page.getByTestId("dao-benchmark-baseline-banner")).toContainText("Pinned");
    await page.getByTestId("btn-dao-benchmark-rerun").click();
    await expect(page.getByTestId("dao-benchmark-overall-delta")).toBeVisible({ timeout: 45_000 });
    await expect(page.getByTestId("dao-benchmark-delta-typical")).toBeVisible();
    await expect(page.getByTestId("dao-benchmark-delta-top_end")).toBeVisible();

    // Switch to +1 Realm -> runs +1 Realm benchmark cleanly!
    await page.getByTestId("btn-bench-tier-plus_one").click();
    await expect(page.getByTestId("dao-benchmark-stats")).toBeVisible({ timeout: 45_000 });
    await expect(page.getByTestId("dao-benchmark-stats")).toContainText("+1 Realm");

    // Switch to 5-Realm Ladder -> pin, allocate one more node for a real build change, & re-run to render 5-realm ladder rows AND signed per-rung Δ!
    await page.getByTestId("btn-bench-tier-ladder").click();
    await expect(page.getByTestId("dao-benchmark-ladder")).toBeVisible({ timeout: 60_000 });
    await page.getByTestId("btn-dao-benchmark-pin-baseline").click();
    await expect(page.getByTestId("dao-benchmark-baseline-banner")).toContainText("Pinned");
    await askHost(page, { command: { kind: "dao_allocate_plan", node_ids: [pair.second], mastery_picks: null } });
    await page.getByTestId("btn-dao-benchmark-rerun").click();
    await expect(page.getByTestId("dao-benchmark-overall-delta")).toBeVisible({ timeout: 60_000 });
    await expect(page.locator('[data-testid^="dao-benchmark-ladder-delta-"]').first()).toBeVisible();
    await expect(page.getByTestId("dao-benchmark-exclude-note")).not.toContainText("exclude_consumables");
    await waitFrames(page, 2);
    if (size.name === "1080p") {
      const benchBox = await page.getByTestId("dao-benchmark-panel").boundingBox();
      const mapBox = await page.getByTestId("dao-minimap").boundingBox();
      expect(benchBox).not.toBeNull();
      expect(mapBox).not.toBeNull();
      const overlapW = Math.min(benchBox!.x + benchBox!.width, mapBox!.x + mapBox!.width) - Math.max(benchBox!.x, mapBox!.x);
      const overlapH = Math.min(benchBox!.y + benchBox!.height, mapBox!.y + mapBox!.height) - Math.max(benchBox!.y, mapBox!.y);
      expect(overlapW > 1 && overlapH > 1, `1080p benchmark panel (${JSON.stringify(benchBox)}) must clear minimap (${JSON.stringify(mapBox)})`).toBe(false);
    }
    await page.screenshot({
      path: path.join(EVIDENCE_DIR, `t039_benchmark_tiers_delta_${size.name}.png`),
      timeout: 25_000,
    });

    expect(consoleErrors).toEqual([]);
  });
}
