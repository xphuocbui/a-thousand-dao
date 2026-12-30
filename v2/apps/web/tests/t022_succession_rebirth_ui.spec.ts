/**
 * T-022 browser proof at 720p and 1080p against the live wasm backend. The y200 player is an aged second
 * life with an estate and heirs: the plan made alive, the real death at the end of the season, choices that
 * never leak between paths, and what the next life actually receives.
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Locator, type Page } from "@playwright/test";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

test.setTimeout(240_000);
test.use({ actionTimeout: 30_000 });

const HERE = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE = path.resolve(HERE, "../../../../production/qa/evidence/v2");
const FIXTURE = path.resolve(HERE, "../../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
const SIZES = [{ width: 1280, height: 720 }, { width: 1920, height: 1080 }] as const;

const PLAYER = "p5267";
const CHILD = "p581"; // Foundation Establishment: 1 Karma, purse limit 1,200
const DISCIPLE = "p666"; // Qi Refining: 0 Karma, purse limit 200
const PURSE = 5_000;
const OLD_KARMA = 9;
const FRESH_KARMA = 3; // one major quest (+1) and one legendary quest (+2)
const RELIC = "i900001";
const TRINKET = "i900002"; // cheapest spare item: lost unless pinned
const BLOCKED = ["i900020", "i900021"] as const;

type Row = Record<string, unknown>;
interface Fixture extends Row {
  readonly db: { readonly next_id: Record<string, number>; readonly tables: Record<string, Record<string, Row>> };
}

/** The y200 save with the player turned into a dying second life; every rule still runs in the backend. */
function buildDyingLife(): string {
  const save = JSON.parse(fs.readFileSync(FIXTURE, "utf8")) as Fixture;
  const { people, items, places } = save.db.tables as Record<"people" | "items" | "places", Record<string, Row>>;
  Object.assign(save, {
    karma: OLD_KARMA, continue_generation: 2, fated_continue_generation: 2,
    past_ties: [{ id: "p1", name: "First Life", realm_index: 1 }],
  });
  const milestones = { ...(people[PLAYER]!["player_milestones"] as Row), major_quest_completed: true, legendary_quest_completed: true };
  Object.assign(people[PLAYER]!, { age: 240, abode_grade: 3, linh_thach: PURSE, player_milestones: milestones, name: "Bạch Vân Tử" });
  Object.assign(people[CHILD]!, { parent_id: PLAYER });
  Object.assign(people[DISCIPLE]!, { master_id: PLAYER });
  (places["l51"]!["qi"] as { residences: Record<string, Row> }).residences[PLAYER]!["grade"] = 3;

  const give = (id: string, from: Row, over: Row): void => { items[id] = { ...from, id, owner_id: PLAYER, ...over }; };
  const all = Object.values(items);
  give(RELIC, items["i232"]!, {});
  const plain = all.find((it) => it["kind"] === "artifact" && it["named"] === undefined)!;
  give("i900010", plain, { value: 90 });
  give(BLOCKED[0], plain, { bound: true });
  give(BLOCKED[1], all.find((it) => it["kind"] === "pill")!, { template: "truc_co_dan", name: "Trúc Cơ Đan" });
  const spares = [...new Map(all.filter((it) => ["material", "treasure", "talisman"].includes(String(it["kind"])))
    .map((it) => [it["template"], it])).values()].slice(0, 7);
  spares.forEach((it, n) => give(`i90000${n + 2}`, it, { value: 5 + n * 20, qty: 1, rarity: 1 }));
  save.db.next_id["items"] = 900_100;
  return JSON.stringify(save);
}
let dyingLife = "";
test.beforeAll(() => { dyingLife = buildDyingLife(); });

let problems: string[] = [];
test.beforeEach(({ page }) => {
  problems = [];
  page.on("console", (msg) => { if (msg.type() === "error") problems.push(msg.text()); });
  page.on("pageerror", (err) => problems.push(String(err)));
  page.on("response", (res) => { if (res.status() === 404) problems.push(`404 ${res.url()}`); });
});
test.afterEach(() => expect(problems, "console errors").toEqual([]));

const navigate = (page: Page, kind: string, subject = ""): Promise<void> =>
  page.evaluate(([k, s]) => { window.dispatchEvent(new CustomEvent("ttd:navigate-window", { detail: { kind: k, subject: s }, cancelable: true })); }, [kind, subject]);

async function boot(page: Page): Promise<void> {
  await page.setViewportSize(SIZES[0]);
  await page.route("**/fixtures/y200_prestate.json", (route) => route.fulfill({ contentType: "application/json", body: dyingLife }));
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("stat-transport")).toHaveText("wasm-worker", { timeout: 60_000 });
  await expect(page.getByTestId("btn-import-y200")).toBeEnabled({ timeout: 90_000 });
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 120_000 });
  for (const id of ["btn-title-close", "onboarding-hint-dismiss"]) {
    const btn = page.getByTestId(id);
    if (await btn.isVisible().catch(() => false)) await btn.click();
  }
}

/** Ends the season; the player is far past their lifespan, so the backend ends this life. */
async function dieOfOldAge(page: Page): Promise<Locator> {
  await page.getByTestId("btn-next-season").click();
  const life = page.getByTestId("window-succession");
  await page.getByTestId("event-payload-life-over").getByRole("button", { name: "Proceed to Succession" }).click({ timeout: 90_000 });
  await expect(life.locator('[data-post-death="true"]')).toBeVisible();
  return life;
}

async function shoot(page: Page, name: string, focus: Locator): Promise<void> {
  // No hover or focus card may cover the evidence.
  await page.mouse.move(2, 2);
  await page.evaluate(() => { (document.activeElement as HTMLElement | null)?.blur(); });
  for (const size of SIZES) {
    await page.setViewportSize(size);
    await focus.scrollIntoViewIfNeeded();
    await waitForRenderSettle(page);
    await expectNoSidewaysOverflow(page);
    await page.screenshot({ path: path.join(EVIDENCE, `${name}_${size.height}p.png`) });
  }
  await page.setViewportSize(SIZES[0]);
}

/** Nothing in the screen is wider than the column, and the footer commands stay on screen. */
async function expectNoSidewaysOverflow(page: Page): Promise<void> {
  const life = page.getByTestId("window-succession");
  const wide = await life.evaluate((root) => {
    const frame = root.getBoundingClientRect();
    return [...root.querySelectorAll("button, dd, section, header")].filter((el) => {
      const r = el.getBoundingClientRect();
      return r.width > 0 && (r.right > frame.right + 1 || r.left < frame.left - 1);
    }).map((el) => el.getAttribute("data-testid") ?? el.textContent?.slice(0, 40));
  });
  expect(wide).toEqual([]);
}

/** WCAG contrast of an element's text against the nearest painted background behind it. */
async function contrastOf(target: Locator): Promise<number> {
  return target.evaluate((el) => {
    const parse = (c: string): number[] => (c.match(/[\d.]+/g) ?? []).map(Number);
    const lum = (c: number[]): number => {
      const [r, g, b] = c.slice(0, 3).map((v) => (v / 255 <= 0.03928 ? v / 255 / 12.92 : ((v / 255 + 0.055) / 1.055) ** 2.4));
      return 0.2126 * r! + 0.7152 * g! + 0.0722 * b!;
    };
    let node: Element | null = el;
    let bg = [0, 0, 0, 0];
    while (node !== null) {
      bg = parse(getComputedStyle(node).backgroundColor);
      if (bg.length === 3 || (bg[3] ?? 0) > 0.95) break;
      node = node.parentElement;
    }
    const [hi, lo] = [lum(parse(getComputedStyle(el).color)), lum(bg)].sort((a, b) => b - a);
    return (hi! + 0.05) / (lo! + 0.05);
  });
}

test("an heir receives the pinned items and the previewed purse, and nothing leaks between choices", async ({ page }) => {
  await boot(page);
  await navigate(page, "succession");
  const life = page.getByTestId("window-succession");
  const extras = (n: number): Locator => life.getByTestId(`btn-extra-perks-${n}`);
  const pin = (id: string): Locator => life.getByTestId(`btn-pin-heirloom-${id}`);
  const pinCount = life.getByTestId("succession-priority-pin-count");
  const spend = life.getByTestId("succession-karma-spend");

  // Alive: deed Karma is a projection and not yet in the balance.
  await expect(life.getByTestId("succession-karma-total")).toHaveText(String(OLD_KARMA));
  await expect(life.getByTestId("succession-karma-breakdown-chips")).toHaveAttribute("data-status", "projected");
  await expect(life.getByTestId("succession-karma-fresh")).toContainText(`+${FRESH_KARMA}`);
  await expect(life.getByTestId("succession-carryover-codex")).toHaveText(/^[\d,]+ \/ [\d,]+$/);
  await shoot(page, "t022_planning", life.getByTestId("succession-epitaph-plaque"));

  await life.getByTestId("btn-succession-close-alive").click();
  await dieOfOldAge(page);

  // Dead: the same deeds are now inside the balance.
  const total = Number(await life.getByTestId("succession-karma-total").innerText());
  expect(total).toBeGreaterThanOrEqual(OLD_KARMA + FRESH_KARMA);
  await expect(life.getByTestId("succession-karma-breakdown-chips")).toHaveAttribute("data-status", "credited");
  await expect(life.getByTestId("karma-chip-major_quest_clear")).toContainText("+1");
  await expect(life.getByTestId("karma-chip-legendary_quest_clear")).toContainText("+2");
  await expect(life.getByTestId("succession-epitaph-plaque")).toContainText("died of old age");
  await expect(life.getByTestId("succession-carryover-past-lives")).toHaveText("1");

  // The child is the default heir; the purse is cut by tax and by the heir's realm limit.
  const purse = async (key: string): Promise<number> =>
    Number((await life.getByTestId(`succession-purse-${key}`).innerText()).replace(/[^\d]/g, ""));
  const gross = await purse("gross");
  expect(await purse("tax") + await purse("overcap") + await purse("heir")).toBe(gross);
  expect(await purse("heir")).toBe(1_200);

  // Unpinned, the cheapest trinket is lost; pinning protects it and shows on the row.
  const trinket = life.getByTestId(`heirloom-item-${TRINKET}`);
  await expect(trinket).toHaveAttribute("data-fate", "lost");
  await expect(life.getByTestId(`heirloom-item-${RELIC}`)).toHaveAttribute("data-fate", "heirloom");
  await pin(TRINKET).click();
  await expect(trinket).toHaveAttribute("data-fate", "pinned");
  await expect(pinCount).toContainText("1/3");
  for (const id of BLOCKED) {
    await expect(pin(id)).toHaveCount(0);
    await expect(life.getByTestId(`heirloom-blocked-${id}`)).toHaveCount(1);
  }

  // Extra choices, pins and the abode choice belong to one path only.
  await extras(2).click();
  await expect(spend).toContainText("3");
  await life.getByTestId(`heir-select-${DISCIPLE}`).click();
  await expect(spend).toContainText("0");
  await expect(pinCount).toContainText("0/3");
  expect(await purse("heir")).toBe(200);
  await extras(3).click();
  await expect(spend).toContainText("3");
  await life.getByTestId("btn-rebirth-origin-tan_tu").click();
  await expect(spend).toContainText("0");
  await expect(life.getByTestId("succession-estate-forfeit")).toBeVisible();
  await expect(pin(TRINKET)).toBeDisabled();
  await life.getByTestId(`heir-select-${CHILD}`).click();
  await expect(life.getByTestId("btn-rebirth-origin-tan_tu")).toHaveAttribute("aria-pressed", "false");
  await expect(spend).toContainText("1");

  // Commit choices for the child: two pins, a re-attuned abode and one extra choice.
  await pin(TRINKET).click();
  await pin(RELIC).click();
  await life.getByTestId("btn-abode-escrow-reattune").click();
  expect(await purse("fee")).toBe(200);
  await extras(1).click();
  await expect(spend).toContainText("2");
  for (const id of ["succession-karma-fresh", "karma-chip-major_quest_clear", "succession-karma-remaining", "succession-purse-heir", "succession-carryover-codex"]) {
    expect(await contrastOf(life.getByTestId(id)), id).toBeGreaterThanOrEqual(4.5);
  }
  await shoot(page, "t022_death", life.getByTestId("succession-epitaph-plaque"));
  await shoot(page, "t022_heirlooms", life.getByTestId("succession-extra-perks-panel"));

  // Escape stands down the armed confirmation and keeps the choices; the locked screen stays.
  await life.getByTestId("btn-succession-succeed").click();
  const confirm = life.getByTestId("btn-succession-confirm-succeed");
  await expect(confirm).toBeVisible();
  await shoot(page, "t022_armed", confirm);
  await page.keyboard.press("Escape");
  await expect(confirm).toHaveCount(0);
  await expect(life).toBeVisible();
  await expect(pinCount).toContainText("2/3");
  await expect(spend).toContainText("2");

  const fates = await life.locator('[data-testid^="heirloom-item-"]').evaluateAll((rows) =>
    rows.map((row) => [row.getAttribute("data-testid")!, row.getAttribute("data-fate")!] as const));
  expect(fates.filter(([, fate]) => fate === "lost").length).toBeGreaterThan(0);
  await life.getByTestId("btn-succession-succeed").click();
  await confirm.click();
  await expect(life).toHaveCount(0, { timeout: 60_000 });

  // The new life: Karma paid, purse settled, pinned items arrived, and every choice is back to its default.
  await expect(async () => {
    await navigate(page, "succession");
    await expect(life.locator('[data-post-death="false"]')).toBeVisible({ timeout: 2_000 });
  }).toPass({ timeout: 60_000 });
  await expect(life.getByTestId("succession-karma-total")).toHaveText(String(total - 2));
  await expect(life.getByTestId("succession-karma-breakdown-chips")).toHaveAttribute("data-status", "none");
  await expect(life.getByTestId("succession-carryover-past-lives")).toHaveText("2");
  await expect(pinCount).toContainText("0/3");
  await expect(spend).toContainText("0");
  await expect(trinket).toHaveCount(1);
  for (const [row, fate] of fates) await expect(life.getByTestId(row), `${row} forecast ${fate}`).toHaveCount(fate === "lost" ? 0 : 1);
  await expect(life.getByTestId("succession-abode-escrow-panel")).toContainText("G3");
  expect(await purse("gross")).toBeGreaterThan(1_200 - 200); // the share less the fee, plus the child's own stones
  for (const id of BLOCKED) await expect(life.getByTestId(`heirloom-blocked-${id}`)).toHaveCount(0);
});

test("a rebirth passes on no estate, resets extra choices with the birth mode, and starts clean", async ({ page }) => {
  await boot(page);
  const life = await dieOfOldAge(page);
  const spend = life.getByTestId("succession-karma-spend");
  const total = Number(await life.getByTestId("succession-karma-total").innerText());

  await life.getByTestId("btn-rebirth-origin-tan_tu").click();
  await life.getByTestId("btn-extra-perks-2").click();
  await expect(spend).toContainText("2");
  await life.getByTestId("btn-rebirth-mode-tu_dinh").click();
  await expect(spend).toContainText("0");
  await expect(life.getByTestId("btn-extra-perks-2")).toHaveCount(0);
  await shoot(page, "t022_rebirth_self_made", life.getByTestId("succession-custom-birth-panel"));
  // Each stat row stays inside its own column, clear of the next column's label.
  for (const size of SIZES) {
    await page.setViewportSize(size);
    const spill = await life.locator('[data-testid^="val-stat-"]').evaluateAll((vals) => vals.map((val) => {
      const row = val.parentElement!.parentElement!;
      return row.scrollWidth - row.clientWidth;
    }));
    expect(spill, `stat rows at ${size.height}p`).toEqual([0, 0, 0, 0, 0, 0]);
  }
  await page.setViewportSize(SIZES[0]);
  await life.getByTestId("btn-rebirth-mode-thien_dinh").click();
  await expect(spend).toContainText("0");
  await expect(life.getByTestId("btn-extra-perks-2")).toBeEnabled();
  await life.getByTestId("input-rebirth-name").fill("Linh Vân");
  await life.getByTestId("btn-extra-perks-1").click();
  await shoot(page, "t022_rebirth", life.getByTestId("succession-rebirth-panel"));

  await life.getByTestId("btn-succession-succeed").click();
  await life.getByTestId("btn-succession-confirm-succeed").click();
  await expect(life).toHaveCount(0, { timeout: 60_000 });
  await expect(async () => {
    await navigate(page, "succession");
    await expect(life.locator('[data-post-death="false"]')).toBeVisible({ timeout: 2_000 });
  }).toPass({ timeout: 60_000 });
  await expect(life.getByTestId("succession-epitaph-plaque")).toContainText("Linh Vân");
  await expect(life.getByTestId("succession-karma-total")).toHaveText(String(total - 1));
  await expect(spend).toContainText("0");
  for (const id of [TRINKET, RELIC]) await expect(life.getByTestId(`heirloom-item-${id}`)).toHaveCount(0);
  await expect(life.getByTestId("input-rebirth-name")).toHaveValue("");
});
