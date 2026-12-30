/**
 * T-048 + T-066 browser proof at 720p and 1080p against the live wasm backend: quoted forge, draw and seal
 * screens, structured result cards whose "again" and "close" differ, the one-click seat join, and the
 * sect screens a rogue, an outsider and an Elder each see.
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
const SEAT = "l5"; // Thiên Xu Tông (s1)

type Row = Record<string, unknown>;
interface Fixture extends Row {
  readonly db: { readonly next_id: Record<string, number>; readonly tables: Record<string, Record<string, Row>> };
}

/** The y200 save with one Core Formation crafter; every rule still runs in the backend. */
function buildSave(player: Row, standing?: Row, withFire = true): string {
  const save = JSON.parse(fs.readFileSync(FIXTURE, "utf8")) as Fixture;
  const { people, items } = save.db.tables as Record<"people" | "items", Record<string, Row>>;
  Object.assign(people[PLAYER]!, {
    name: "Bạch Vân Tử", age: 60, realm_index: 2, level: 3, linh_thach: 40_000, location_id: SEAT, season_time_used: 0,
    linh_can: { elements: { tho: 60, kim: 55, hoa: 40, thuy: 40 }, variants: {}, road: {}, rolled: [], declined: [] },
    skills: { luyen_khi: { level: 5, xp: 0 }, phu_luc: { level: 6, xp: 0 } },
    known_talisman_patterns: ["hoa_cau", "kim_cuong", "phu_bao_t2"],
    ...player,
  });
  // Kept light: the bag holds 30 and drawn sheets need room.
  const give = (n: number, template: string, name: string, element: string, rarity: number, value: number, qty: number): void => {
    const id = `i90000${n}`;
    items[id] = { id, kind: "material", template, name, element, rarity, value, qty, owner_id: PLAYER };
  };
  give(1, "tinh_thiet", "Tinh Thiết", "kim", 1, 15, 2);
  give(2, "han_ngoc", "Hàn Ngọc", "thuy", 2, 35, 2);
  if (withFire) give(4, "xich_dong", "Xích Đồng", "hoa", 2, 30, 3);
  give(3, "huyen_hoang_thach", "Huyền Hoàng Thạch", "tho", 3, 320, 5);
  if (standing !== undefined) {
    save.db.tables["standing"]![`s1:${PLAYER}`] = { id: `s1:${PLAYER}`, sect: "s1", person: PLAYER, contribution: 0, ...standing };
  }
  // The player's own story arcs would open an event over the workbench when a draw ends the season.
  const stories = save.db.tables["event_stories"]!;
  for (const [id, story] of Object.entries(stories)) if (story["root_id"] === PLAYER) delete stories[id];
  save.db.next_id["items"] = 900_100;
  return JSON.stringify(save);
}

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

async function boot(page: Page, save: string): Promise<void> {
  await page.setViewportSize(SIZES[0]);
  await page.route("**/fixtures/y200_prestate.json", (route) => route.fulfill({ contentType: "application/json", body: save }));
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

/** Saves `<name>_720p.png` and `<name>_1080p.png`, checking that nothing sticks out of `frame` or is cut inside it. */
async function shoot(page: Page, name: string, frame: Locator, focus: Locator = frame): Promise<void> {
  await page.mouse.move(2, 2);
  await page.evaluate(() => { (document.activeElement as HTMLElement | null)?.blur(); });
  for (const size of SIZES) {
    await page.setViewportSize(size);
    await focus.scrollIntoViewIfNeeded();
    await waitForRenderSettle(page);
    const bad = await frame.evaluate((root) => {
      const box = root.getBoundingClientRect();
      return [...root.querySelectorAll("button, li, section, strong, [data-testid]")].filter((el) => {
        const r = el.getBoundingClientRect();
        if (r.width === 0) return false;
        const outside = r.right > box.right + 1 || r.left < box.left - 1;
        const cut = el.tagName === "BUTTON" && el.scrollWidth > el.clientWidth + 2;
        return outside || cut;
      }).map((el) => el.getAttribute("data-testid") ?? el.textContent?.slice(0, 40));
    });
    expect(bad, `${name} at ${size.height}p`).toEqual([]);
    await page.screenshot({ path: path.join(EVIDENCE, `${name}_${size.height}p.png`) });
  }
  await page.setViewportSize(SIZES[0]);
}

/** `RC-W4BCL03-02`: the seat join button hugs its label, so the card's text keeps the width it needs. */
async function expectCompactJoin(card: Locator): Promise<void> {
  const cardBox = (await card.boundingBox())!;
  const button = (await card.getByTestId("btn-sect-seat-join").boundingBox())!;
  expect(button.width / cardBox.width, "join button share of the card").toBeLessThan(0.3);
}

test("T-048 forge: valid materials enable the commit, and the result card comes from the server", async ({ page }) => {
  await boot(page, buildSave({}));
  await navigate(page, "refining");
  const win = page.getByTestId("window-refining");
  const commit = win.getByTestId("btn-refining-custom-forge");
  await win.getByTestId("refining-recipe-phi_kiem").click();
  await win.getByTestId("refining-tier-pill-2").click();
  await expect(commit).toBeDisabled();
  await win.getByTestId("btn-refining-auto-fill").click();
  await expect(commit).toBeEnabled();
  const odds = Number.parseFloat(await win.getByTestId("refining-preview-rate").innerText());
  expect(odds).toBeGreaterThan(5);
  // Two 320 LT stones exceed the 450 LT asked for, so the fuel is shown as a minimum the charge respects.
  const lt = (text: string): number => Number(/[\d,]+/.exec(text)![0].replaceAll(",", ""));
  const fee = await win.getByTestId("refining-preview-fee").innerText();
  expect(fee).toContain("≥");
  await shoot(page, "t048_refining_forge", win, win.getByTestId("refining-itemized-fuel-section"));

  await commit.click();
  const go = win.getByTestId("btn-refining-confirm-go");
  if (await go.isVisible().catch(() => false)) await go.click();
  const card = page.getByTestId("refining-r6-overlay");
  await expect(card).toBeVisible({ timeout: 60_000 });
  // The forge used the whole season, so repeating is refused in words while closing still works.
  await expect(card.getByTestId("btn-refining-r6-again")).toBeDisabled();
  await expect(card.getByTestId("refining-r6-again-reason")).toHaveText("No season time left.");
  await expect(card.getByTestId("refining-r6-item-name")).toHaveText("Phi Kiếm");
  expect(lt(await card.getByTestId("refining-r6-fuel").innerText())).toBeGreaterThanOrEqual(lt(fee));
  await shoot(page, "t048_refining_outcome", card);
  await card.getByTestId("btn-refining-r6-back").click();
  await expect(card).toHaveCount(0);
});

test("T-048 talismans: draw again repeats the draw, close only closes, and sealing is quoted", async ({ page }) => {
  await boot(page, buildSave({}));
  await navigate(page, "talismans");
  const win = page.getByTestId("window-talismans");
  const inscribe = page.getByTestId("btn-talisman-inscribe");
  await expect(inscribe).toBeEnabled();
  await expect(page.getByTestId("talisman-catalyst-warning")).toHaveCount(0);
  await shoot(page, "t048_talisman_draw", win, win.getByTestId("talisman-draw-preview-card"));

  const seal = win.getByTestId("btn-talisman-seal-phu-bao");
  await shoot(page, "t048_talisman_seal_bench", win, win.getByTestId("talisman-seal-bench"));
  if (await seal.isEnabled()) {
    await seal.click();
    const confirm = page.getByTestId("talisman-confirm-seal-modal");
    await expect(confirm.getByTestId("talisman-seal-outcome-cpb")).toContainText("4.5");
    await expect(confirm.getByTestId("talisman-seal-outcome-charges")).toContainText("3");
    await shoot(page, "t048_talisman_seal_confirm", confirm);
    await page.getByTestId("btn-talisman-confirm-seal-cancel").click();
  }

  const owned = async (): Promise<number> => Number(await page.getByTestId("talismans-owned-count").innerText());
  await inscribe.click();
  const card = page.getByTestId("refining-r6-overlay");
  await expect(card).toBeVisible({ timeout: 60_000 });
  await expect(page.getByRole("dialog")).toHaveCount(1);
  await shoot(page, "t048_talisman_outcome", card);
  const first = await owned();
  const again = card.getByTestId("btn-refining-r6-again");
  await expect(again).toBeEnabled();
  await again.click();
  await expect(card).toBeVisible({ timeout: 90_000 });
  await expect.poll(owned, { timeout: 60_000 }).not.toBe(first);
  const second = await owned();
  await card.getByTestId("btn-refining-r6-back").click();
  await expect(card).toHaveCount(0);
  expect(await owned()).toBe(second);
});

test("T-048 talismans: a missing catalyst is named before the draw, and a refusal is a notice, not a failed card", async ({ page }) => {
  await boot(page, buildSave({}, undefined, false));
  await navigate(page, "talismans");
  const win = page.getByTestId("window-talismans");
  await expect(page.getByTestId("talisman-catalyst-warning")).toContainText("Fire");
  await shoot(page, "t048_talisman_no_catalyst", win, win.getByTestId("talisman-draw-preview-card"));
  await page.getByTestId("btn-talisman-inscribe").click();
  await expect(win.getByRole("alert")).toContainText("catalyst");
  await expect(page.getByTestId("refining-r6-overlay")).toHaveCount(0);
});

test("T-066 rogue: a sect that refuses says why, and an outsider sees a summary instead of dead buttons", async ({ page }) => {
  await boot(page, buildSave({}, { standing: -40 }));
  await navigate(page, "sect");
  const win = page.getByTestId("window-sect");
  const card = win.getByTestId("sect-seat-join-card");
  await expect(card).toHaveAttribute("data-can-join", "false");
  await expect(card.locator('[data-reason="hostile"]')).toContainText("-40");
  await expect(card.getByTestId("btn-sect-seat-join")).toBeDisabled();
  await expectCompactJoin(card);
  await shoot(page, "t066_rogue_refused", win, win.getByTestId("sect-rogue-banner"));

  await win.getByTestId("btn-sect-inspect-s1").click();
  await expect(win.getByTestId("sect-w4-pill-hegemony")).toHaveText("Hegemony #1");
  await expect(win.getByTestId("sect-w4-pill-access")).toHaveText("Hostile to you");
  await expect(win.getByTestId("sect-w4-pill-leader")).toContainText("Head Elo");
  await shoot(page, "t066_outsider_banner", win, win.getByTestId("sect-detail-hero"));
  await win.getByTestId("sect-tab-diplomacy").click();
  await expect(win.getByTestId("sect-diplomacy-summary")).toBeVisible();
  await expect(win.locator('[data-testid^="btn-sect-dip-"]')).toHaveCount(0);
  await shoot(page, "t066_outsider_diplomacy", win, win.getByTestId("sect-diplomacy-summary"));
  await win.getByTestId("btn-sect-diplomacy-toggle").click();
  await expect(win.locator('[data-testid^="sect-relation-"]').nth(20)).toBeAttached();
});

test("T-066 rogue: one click at the seat joins the sect", async ({ page }) => {
  await boot(page, buildSave({}, { standing: 25 }));
  await navigate(page, "sect");
  const win = page.getByTestId("window-sect");
  const join = win.getByTestId("btn-sect-seat-join");
  await expect(join).toBeEnabled();
  await expectCompactJoin(win.getByTestId("sect-seat-join-card"));
  const verdictLines = await win.getByTestId("sect-seat-join-ok").evaluate((el) => {
    const range = document.createRange();
    range.selectNodeContents(el);
    return new Set([...range.getClientRects()].map((r) => Math.round(r.top))).size;
  });
  expect(verdictLines, "the verdict fits on one line at 720p").toBe(1);
  await shoot(page, "t066_rogue_join", win, win.getByTestId("sect-rogue-banner"));
  await join.click();
  await expect(win.getByTestId("sect-your-place-section")).toBeVisible({ timeout: 60_000 });
  await expect(win.getByTestId("sect-yearly-stipend-row")).toBeVisible();
  await expect(win.getByTestId("sect-w4-pill-stipend")).toContainText("Stipend");
  await shoot(page, "t066_member_place", win, win.getByTestId("sect-your-place-section"));
});

test("T-066 elder: diplomacy keeps its controls and works show the server's co-pay and lever costs", async ({ page }) => {
  await boot(page, buildSave({ sect_id: "s1", sect_rank: "truong_lao" }, { standing: 70, contribution: 4000 }));
  await navigate(page, "sect");
  const win = page.getByTestId("window-sect");
  await win.getByTestId("sect-tab-diplomacy").click();
  await expect(win.locator('[data-testid^="btn-sect-dip-ally-"]').first()).toBeVisible();
  await expect(win.getByTestId("sect-rival-strength-preview")).toBeVisible();
  await shoot(page, "t066_elder_diplomacy", win, win.getByTestId("sect-authority-actions"));
  await win.getByTestId("sect-tab-works").click();
  await expect(win.getByTestId("sect-treasury-copay-toggle")).toBeEnabled();
  await shoot(page, "t066_elder_copay", win, win.getByTestId("sect-treasury-copay-box"));
});
