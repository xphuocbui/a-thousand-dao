/**
 * T-033 on the live WASM host: plan on the main map, a Side-Tree and a Way, keep all three through the `D`
 * hotkey, commit them, and retain 720p / 1080p screenshots in `production/qa/evidence/v2/t033_*.png`.
 *
 * Run: `npx playwright test tests/t033_daodo_plan_lifecycle.spec.ts --workers=1`
 */

import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";
import type { Command, DaoDoView, DaoWayGraphView, ViewReq } from "@ttd/bridge-types";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

const REPO_ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../..");
const EVIDENCE_DIR = path.join(REPO_ROOT, "production/qa/evidence/v2");
const SIDE_TREE_TECHNIQUE = "dia_kim";

interface MapNode { readonly id: number; readonly kind: string; readonly cluster: number; readonly gate?: string }

/** Posts straight to the shared host of the page, for test setup only; every plan step below goes through the UI. */
async function askHost<T>(page: Page, req: { readonly command: Command } | { readonly view: ViewReq }): Promise<T> {
  const wire = { kind: "command" in req ? "command" : "view", ...req, locale: "en" };
  const reply = await page.evaluate<unknown>(`(async () => {
    const { ensureSharedWorldLoaded, waitForSharedClient } = await import("/src/ui/shell/shared_session.ts");
    await ensureSharedWorldLoaded();
    const wire = ${JSON.stringify(wire)};
    const client = await waitForSharedClient();
    const res = await client.post({ kind: wire.kind, locale: "en", payloadJson: JSON.stringify(wire) }, { timeoutMs: 30000 });
    return res.ok ? JSON.parse(res.payloadJson) : { kind: "error", error: res.error };
  })()`);
  const kind = (reply as { readonly kind?: string }).kind;
  if (kind === "error" || kind === "sim_fault") throw new Error(`host refused ${JSON.stringify(req)}: ${JSON.stringify(reply)}`);
  return reply as T;
}
const daoState = (page: Page): Promise<DaoDoView> => askHost<DaoDoView>(page, { view: { kind: "dao_do_state", person_id: null } });

/** Shortest route from `startId` to the nearest notable of a cluster, on the shipped map. */
function nearestNotable(startId: number): { readonly route: readonly number[]; readonly cluster: number } {
  const map = JSON.parse(fs.readFileSync(path.join(REPO_ROOT, "assets/data/dao_do_map.json"), "utf8")) as {
    readonly nodes: readonly MapNode[]; readonly edges: ReadonlyArray<readonly [number, number]>;
  };
  const byId = new Map(map.nodes.map((n) => [n.id, n]));
  const near = new Map<number, number[]>();
  for (const [a, b] of map.edges) {
    near.set(a, [...(near.get(a) ?? []), b]);
    near.set(b, [...(near.get(b) ?? []), a]);
  }
  const queue: number[][] = [[startId]];
  const seen = new Set([startId]);
  for (const route of queue) {
    const node = byId.get(route.at(-1)!);
    if (node?.kind === "notable" && node.cluster > 0) return { route: route.slice(1), cluster: node.cluster };
    for (const id of near.get(route.at(-1)!) ?? []) {
      if (seen.has(id) || byId.get(id)?.gate !== undefined) continue;
      seen.add(id);
      queue.push([...route, id]);
    }
  }
  throw new Error("no notable reachable");
}

/** Way node two steps from the open ones, so the plan has a road in it. */
function secondStep(way: DaoWayGraphView): number {
  const open = new Set([way.start_id, ...way.open_nodes]);
  const next = (from: ReadonlySet<number>): number[] =>
    way.edges.flatMap((e) => (from.has(e.from) && !from.has(e.to) ? [e.to] : from.has(e.to) && !from.has(e.from) ? [e.from] : []));
  const first = next(open);
  const second = next(new Set([...open, ...first])).filter((id) => !first.includes(id));
  return second[0] ?? first[0]!;
}

/**
 * Nothing in the toolbar rows may leave the window, be cut off, or sit on its neighbour, and the node card stays
 * whole inside the canvas stage, clear of the minimap and the zoom buttons (`RC-W4BCL01-03`).
 */
async function expectCleanLayout(page: Page, where: string): Promise<void> {
  const problems = await page.evaluate(() => {
    const out: string[] = [];
    const boxes = [...document.querySelectorAll<HTMLElement>(
      ".dao-topbar button, .dao-topbar .dao-toolbar-group, .dao-confirm-row button, .dao-confirm-row > span, .dao-plan-delta-badge, .dao-chip-btn, .dao-toolbar-right > *, [data-testid=dao-mastery-popover], [data-testid=dao-toast-stack]",
    )].filter((el) => el.offsetParent !== null).map((el) => ({ el, r: el.getBoundingClientRect(), name: `${el.dataset["testid"] ?? el.className}` }));
    for (const { el, r, name } of boxes) {
      if (r.left < -0.5 || r.right > window.innerWidth + 0.5 || r.bottom > window.innerHeight + 0.5) out.push(`${name} leaves the window`);
      if (el.tagName === "BUTTON" && el.scrollWidth > el.clientWidth + 1) out.push(`${name} is cut off`);
    }
    for (const [i, a] of boxes.entries()) {
      for (const b of boxes.slice(i + 1)) {
        if (a.el.contains(b.el) || b.el.contains(a.el)) continue;
        const w = Math.min(a.r.right, b.r.right) - Math.max(a.r.left, b.r.left);
        const h = Math.min(a.r.bottom, b.r.bottom) - Math.max(a.r.top, b.r.top);
        if (w > 1 && h > 1) out.push(`${a.name} overlaps ${b.name}`);
      }
    }
    for (const card of document.querySelectorAll<HTMLElement>(".dao-sidebar > .dao-card")) {
      if (card.scrollHeight > card.clientHeight + 20) out.push(`sidebar card "${card.textContent?.slice(0, 20)}" is cut off`);
    }
    const popover = document.querySelector("[data-testid=dao-mastery-popover]")?.getBoundingClientRect();
    const groups = document.querySelector("[data-testid=dao-mastery-group-select]")?.getBoundingClientRect();
    if (popover !== undefined && groups !== undefined && groups.right > popover.right) out.push("mastery group list leaves its popover");
    const nodeCard = document.querySelector<HTMLElement>("[data-testid=dao-node-hover-card]");
    const stage = document.querySelector<HTMLElement>("[data-testid=dao-canvas-stage]");
    if (nodeCard !== null && nodeCard.offsetParent !== null && stage !== null) {
      const c = nodeCard.getBoundingClientRect(), s = stage.getBoundingClientRect();
      const isClipped = c.left < s.left - 0.5 || c.right > s.right + 0.5 || c.top < s.top - 0.5 || c.bottom > s.bottom + 0.5;
      if (isClipped || c.bottom > window.innerHeight + 0.5) {
        out.push(`node card (${Math.round(c.top)}..${Math.round(c.bottom)}) leaves the stage (${Math.round(s.top)}..${Math.round(s.bottom)})`);
      }
      if (nodeCard.scrollHeight > nodeCard.clientHeight + 1) out.push(`node card hides ${nodeCard.scrollHeight - nodeCard.clientHeight}px of its text`);
      for (const testId of ["dao-minimap", "dao-zoom-controls"]) {
        const el = document.querySelector<HTMLElement>(`[data-testid=${testId}]`);
        if (el === null || el.offsetParent === null) continue;
        const r = el.getBoundingClientRect();
        const w = Math.min(c.right, r.right) - Math.max(c.left, r.left), h = Math.min(c.bottom, r.bottom) - Math.max(c.top, r.top);
        if (w > 1 && h > 1) out.push(`node card overlaps ${testId}`);
      }
    }
    return out;
  });
  expect(problems, where).toEqual([]);
}

async function openDaoDo(page: Page): Promise<void> {
  await page.getByTestId("btn-open-window-dao_do").click();
  await expect(page.getByTestId("dao-do-screen")).toBeVisible({ timeout: 15_000 });
  await page.waitForFunction(() => {
    if (typeof window.__ttdDaoDoStats !== "function") return false;
    try { return window.__ttdDaoDoStats().nodeCount === 8066; } catch { return false; }
  }, undefined, { timeout: 60_000 });
  await expect(page.getByTestId("dao-loading")).toHaveCount(0, { timeout: 15_000 });
}
const selectNode = (page: Page, id: number): Promise<void> => page.evaluate((rawId) => window.__ttdDaoDoControls?.selectNodeById(rawId), id);

for (const size of [{ name: "720p", width: 1280, height: 720 }, { name: "1080p", width: 1920, height: 1080 }]) {
  test(`T-033 plan lifecycle across all three tabs at ${size.name}`, async ({ page }) => {
    test.setTimeout(150_000);
    const problems: string[] = [];
    page.on("console", (msg) => { if (msg.type() === "error") problems.push(msg.text()); });
    page.on("pageerror", (err) => problems.push(err.message));
    await page.setViewportSize({ width: size.width, height: size.height });
    fs.mkdirSync(EVIDENCE_DIR, { recursive: true });
    const shoot = async (name: string): Promise<void> => {
      await page.mouse.move(size.width - 4, size.height - 4);
      await waitForRenderSettle(page);
      await expectCleanLayout(page, name);
      await page.screenshot({ path: path.join(EVIDENCE_DIR, `t033_${name}_${size.name}.png`), timeout: 25_000 });
    };

    await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
    await page.waitForFunction(() => typeof window.__ttdMapStats === "function", undefined, { timeout: 30_000 });

    // A fresh character has 3 points, no technique tree and is a realm short of a Way glimpse: give it enough to plan on every tab.
    const fresh = await daoState(page);
    const god = (op: string, amount: number | null, text: string | null): Promise<unknown> => askHost(page, {
      command: { kind: "god_mode_op", op, target_id: fresh.person_id, secondary_id: null, amount, text, flag: null },
    });
    await askHost(page, { command: { kind: "enable_sandbox_mode" } });
    await god("advance_realm", 1, null);
    await god("grant_dao_points", 20, null);
    await god("grant_mastery_points", 1, null);
    await god("grant_technique", null, SIDE_TREE_TECHNIQUE);
    await askHost(page, { command: { kind: "way_glimpse", slot_index: 0 } });
    const wayId = (await daoState(page)).glimpse_offers[0]!.way_id;
    const wayGraph = (): Promise<DaoWayGraphView> => askHost(page, { view: { kind: "dao_way_graph", way_id: wayId, person_id: null } });
    await askHost(page, { command: { kind: "way_apply", way_id: wayId, node_id: (await wayGraph()).start_id } });

    const before = await daoState(page);
    expect(before.way_respec_cost_lt).toBe((before.respec_unit_cost_lt ?? 0) * (before.way_respec_mult ?? 0));
    const target = nearestNotable(before.start_id!);
    const tree = before.side_trees.find((t) => t.active === true) ?? before.side_trees[0];
    expect(tree, "granted technique has a Side-Tree").toBeDefined();

    await openDaoDo(page);
    const unspent = page.getByTestId("dao-unspent"), allocate = page.getByTestId("btn-dao-allocate");
    await expect(unspent).toHaveText(String(before.budget.unspent));

    // Main map: the planned notable unlocks its cluster, so a mastery can be staged with it.
    const goal = target.route.at(-1)!;
    await page.evaluate((id) => window.__ttdDaoDoControls?.focusNode(id, 20), goal);
    await selectNode(page, goal);
    await expect(allocate).toContainText(`(${target.route.length})`);
    await page.evaluate((id) => window.__ttdDaoDoControls?.openMastery(id), target.cluster);
    await page.locator('[data-testid^="btn-apply-mastery-"]:not([disabled])').first().click();
    await expect(page.getByTestId("mastery-staged-bar")).toBeVisible();
    await expect(page.getByTestId("btn-confirm-staged-mastery")).toBeDisabled();
    await expect(page.getByTestId("btn-inspector-allocate")).toContainText(`(${target.route.length + 1})`);
    await shoot("mastery_staged");
    await page.getByTestId("btn-close-mastery-popover").click();
    await expect(allocate).toContainText(`(${target.route.length + 1})`);
    await allocate.click();
    await expect(page.getByTestId("dao-apply-confirm-row")).toBeVisible();
    await expect(page.getByTestId("dao-node-hover-card"), "the pinned card is part of this shot").toBeVisible();
    await shoot("main_plan");
    await page.getByTestId("btn-dao-allocate-cancel").click();

    // Side-Tree: keep the main plan, queue a rank.
    await page.getByTestId("tab-side-trees").click();
    await expect(page.getByTestId("dao-tab-confirm-row")).toHaveAttribute("data-confirm-kind", "tab");
    await page.getByTestId("btn-confirm-keep-plan").click();
    await page.getByTestId(`btn-sidetree-select-${tree!.tree_id}`).click();
    await page.getByTestId(`sidetree-node-${tree!.tree_id}-${tree!.nodes.find((n) => n.kind === "root")!.id}`).click();
    await page.getByTestId("btn-sidetree-plan-add").click();
    await expect(allocate).toContainText("(1)");
    await shoot("side_tree_plan");

    // Way: plan a route by clicking a node; it is highlighted on the canvas like a main-map route.
    await page.getByTestId("tab-the-way").click();
    await page.getByTestId("btn-confirm-keep-plan").click();
    await page.waitForFunction(() => window.__ttdDaoDoStats?.().mode === "way", undefined, { timeout: 20_000 });
    const wayTarget = secondStep(await wayGraph());
    await page.evaluate((id) => window.__ttdDaoDoControls?.focusNode(id, 24), wayTarget);
    await selectNode(page, wayTarget);
    await expect(page.getByTestId("way-plan-delta-preview")).toBeVisible();
    await page.keyboard.press("Escape"); // unpins the node card, which would cover the planned route
    await expect(page.getByTestId("dao-node-hover-card")).toHaveCount(0);
    await shoot("way_plan");

    // `D` asks first and names every plan; Keep closes, and the next open still has all three.
    await page.keyboard.press("d");
    await expect(page.getByTestId("dao-tab-confirm-row")).toHaveAttribute("data-confirm-kind", "leave");
    await shoot("leave_guard");
    await page.getByTestId("btn-confirm-keep-plan").click();
    await expect(page.getByTestId("dao-do-screen")).toHaveCount(0);
    expect((await daoState(page)).budget.unspent, "nothing was spent").toBe(before.budget.unspent);
    await openDaoDo(page);
    for (const tab of ["dao_do", "side_trees", "the_way"]) await expect(page.getByTestId(`dao-tab-plan-${tab}`)).toBeVisible();

    // Commit all three.
    const apply = async (): Promise<void> => {
      await allocate.click();
      await page.getByTestId("btn-dao-allocate-confirm").click();
      await expect(allocate).toContainText("(0)", { timeout: 15_000 });
    };
    await apply();
    await page.getByTestId("tab-side-trees").click();
    await apply();
    await page.getByTestId("tab-the-way").click();
    await expect(page.getByTestId("way-plan-delta-preview")).toBeVisible({ timeout: 15_000 });
    await apply();
    await page.keyboard.press("d");
    await expect(page.getByTestId("dao-do-screen"), "no plan left, so D closes at once").toHaveCount(0);

    const after = await daoState(page);
    expect(target.route.every((id) => after.open_nodes.includes(id))).toBe(true);
    const slot = after.masteries.find((m) => m.cluster_id === target.cluster);
    expect([slot?.unlocked, slot?.active_mastery_id !== null]).toEqual([true, true]);
    expect(after.unlocked_ways.find((w) => w.way_id === wayId)?.open_nodes).toContain(wayTarget);
    expect(after.side_trees.find((t) => t.tree_id === tree!.tree_id)?.points_spent).toBe(tree!.points_spent + 1);
    expect(problems).toEqual([]);
  });
}
