/**
 * T-087 browser proof at 720p and 1080p against the live wasm backend: World History fills and marks what this
 * life added, eligibility and root tiers come from the host, `Ctrl+F` walks matches through virtualized scrolls,
 * and the scroll rail folds below 1500px while keeping its hover cards.
 */
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Locator, type Page } from "@playwright/test";

test.setTimeout(240_000);
test.use({ actionTimeout: 30_000 });

const HERE = path.dirname(fileURLToPath(import.meta.url));
const EVIDENCE = path.resolve(HERE, "../../../../production/qa/evidence/v2");
const FIXTURE = path.resolve(HERE, "../../../tests/sim-oracle-tests/fixtures/y200_prestate.json");
const HISTORY = path.resolve(HERE, "../../../../assets/data/world_history.json");
const SIZES = [
  { width: 1280, height: 720, compact: "true", railWidth: 104 },
  { width: 1920, height: 1080, compact: "false", railWidth: 270 },
] as const;

const PLAYER = "p5267";
const EVENT = "st_lang_dao_3"; // choice 0 uncovers a hidden chronicle
const UNCOVERED = "N-lang_dao-03";
const SCROLLS = ["codex-tab-entries", "codex-scroll-variants", "codex-scroll-secrets", "codex-scroll-cast", "codex-scroll-history", "codex-scroll-techniques", "codex-scroll-items", "codex-scroll-beasts", "codex-scroll-herbs", "codex-tab-lives", "codex-tab-origins"] as const;

interface HistoryEvent { readonly id: string; readonly text_en: string }
const events = (JSON.parse(fs.readFileSync(HISTORY, "utf8")) as { readonly events: readonly HistoryEvent[] }).events;
/** Every 25th chronicle is on the account record, so matches lie far apart in the 1,011 rows. */
const carried = events.filter((e, n) => n % 25 === 0 && e.id !== UNCOVERED);
const sectHits = [...carried, events.find((e) => e.id === UNCOVERED)!].filter((e) => /sect/i.test(e.text_en)).length;

/** The y200 save with a long account Codex, 40 past lives and a story one choice away from a hidden chronicle. */
function buildSave(over: Record<string, unknown>): string {
  const save = JSON.parse(fs.readFileSync(FIXTURE, "utf8")) as { knowledge: Record<string, unknown> } & Record<string, unknown>;
  Object.assign(save, {
    past_ties: Array.from({ length: 40 }, (_, n) => ({
      id: `past${n}`, name: n % 13 === 6 ? `Bạch Vân ${n}` : `Lục Trần ${n}`, realm: "Foundation Establishment", realm_index: 1 + (n % 4), age: 90 + n, death_cause: "old age", mode: "continue", karma_earned: n % 5,
    })),
    ...over,
  });
  Object.assign(save.knowledge, { history: Object.fromEntries(carried.map((e) => [e.id, "known"])), hoa_than_root_tiers: [2, 5] });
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

async function boot(page: Page, save: string, storyWaiting = false): Promise<Locator> {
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
  const card = page.getByTestId("overlay-event_modal");
  if (storyWaiting) {
    await expect(card).toBeVisible({ timeout: 60_000 });
    await card.getByRole("button", { name: "Close" }).click();
    await expect(card).toHaveCount(0);
  }
  await openCodex(page);
  const win = page.getByTestId("window-codex");
  await expect(win.getByTestId("codex-progress")).toBeVisible({ timeout: 60_000 });
  return win;
}

async function waitForFrames(page: Page, frames = 2): Promise<void> {
  await page.evaluate(
    (count) =>
      new Promise<void>((resolve) => {
        let left = count;
        const step = () => {
          left -= 1;
          if (left <= 0) {
            resolve();
            return;
          }
          requestAnimationFrame(step);
        };
        requestAnimationFrame(step);
      }),
    frames,
  );
}

async function shoot(page: Page, name: string, size: (typeof SIZES)[number]): Promise<void> {
  await waitForFrames(page, 2);
  await page.screenshot({ path: path.join(EVIDENCE, `t087_${name}_${size.height}p.png`) });
}

/** Moves the pointer off every hover card. */
async function rest(page: Page): Promise<void> {
  await page.mouse.move(2, 2);
  await expect(page.getByTestId("tooltip-card-0")).toHaveCount(0);
}

/** Opens the Codex the way every in-game link does. */
async function openCodex(page: Page): Promise<void> {
  await page.evaluate(() => { window.dispatchEvent(new CustomEvent("ttd:navigate-window", { detail: { kind: "codex", subject: "" }, cancelable: true })); });
  await expect(page.getByTestId("window-codex")).toBeVisible();
}

/** The current match is mounted and entirely inside the visible part of its list. */
async function expectActiveInView(win: Locator, listId: string): Promise<string> {
  const active = win.locator('[data-match="active"]');
  await expect(active).toHaveCount(1);
  await expect.poll(async () => {
    const [row, box] = [await active.boundingBox(), await win.getByTestId(listId).boundingBox()];
    return row !== null && box !== null && row.y >= box.y - 1 && row.y + row.height <= box.y + box.height + 1;
  }, { message: "active match in view" }).toBe(true);
  return (await active.getAttribute("data-testid")) ?? "";
}

/** No element of the window is cut off sideways, and nothing scrolls sideways. */
async function expectNoSidewaysOverflow(win: Locator): Promise<void> {
  const wide = await win.evaluate((root) => {
    const frame = root.getBoundingClientRect();
    return [root, ...root.querySelectorAll("*")].filter((el) => {
      const r = el.getBoundingClientRect();
      const scrolls = el.scrollWidth > el.clientWidth + 1 && ["auto", "scroll"].includes(getComputedStyle(el).overflowX);
      return r.width > 0 && (r.right > frame.right + 1 || r.left < frame.left - 1 || scrolls);
    }).map((el) => el.getAttribute("data-testid") ?? el.textContent?.slice(0, 40));
  });
  expect(wide).toEqual([]);
}

test("World History shows the account record and marks the chronicle this life uncovers", async ({ page }) => {
  const win = await boot(page, buildSave({ pending_event: { id: EVENT, template_id: EVENT, root_id: PLAYER } }), true);
  await win.getByTestId("codex-scroll-history").evaluate((el: HTMLElement) => el.click());
  await expect(win.getByTestId("codex-pill-total")).toHaveText(`Discovered: ${carried.length} / 1,011`);
  await expect(win.getByTestId("codex-pill-new")).toHaveCount(0); // carried over, so not new

  // The open story card would cover the Codex, so its first choice goes straight through the shell's dispatcher.
  const accepted = await page.evaluate(async (eventId) => {
    const url = "/src/ui/components/index.ts";
    const { dispatchWindowCommand } = (await import(url)) as { dispatchWindowCommand: (cmd: object) => Promise<unknown> };
    return JSON.stringify(await dispatchWindowCommand({ kind: "resolve_event_choice", event_id: eventId, choice_id: "0" }));
  }, EVENT);
  expect(accepted).not.toContain('"ok":false');
  await expect(win.getByTestId("codex-pill-total")).toHaveText(`Discovered: ${carried.length + 1} / 1,011`, { timeout: 20_000 });
  await expect(win.getByTestId("codex-pill-new")).toHaveText("New this life: 1");

  await page.keyboard.press("Control+f");
  await page.keyboard.type("Ngu Ca");
  await expect(win.getByTestId(`codex-new-history:${UNCOVERED}`)).toHaveText("New This Life");
  expect(await expectActiveInView(win, "codex-virtual-list")).toBe(`codex-entry-history:${UNCOVERED}`);
  for (const size of SIZES) {
    await page.setViewportSize(size);
    await rest(page);
    await expectActiveInView(win, "codex-virtual-list");
    await shoot(page, "world_history_new_this_life", size);
  }
});

test("Ctrl+F walks matches through World History, Past Lives and Achievements", async ({ page }) => {
  const win = await boot(page, buildSave({}));
  const counter = win.getByTestId("codex-search-matches");
  const field = page.locator("#codex-search-input");

  for (const size of SIZES) {
    await page.setViewportSize(size);
    await win.getByTestId("codex-scroll-history").click();
    await page.keyboard.press("Control+f");
    await expect(field).toBeFocused();
    await page.keyboard.type("sect");
    await expect(counter).toHaveText(new RegExp(`^1 of \\d+$`));
    const total = Number((await counter.textContent())!.split(" of ")[1]);
    expect(total).toBeGreaterThanOrEqual(sectHits - 1);
    expect(total).toBeLessThanOrEqual(carried.length);
    const seen = [await expectActiveInView(win, "codex-virtual-list")];
    for (let n = 2; n <= total; n += 1) {
      await page.keyboard.press("Enter");
      await expect(counter).toHaveText(`${n} of ${total}`);
      seen.push(await expectActiveInView(win, "codex-virtual-list"));
    }
    expect(new Set(seen).size, "every match is a different row").toBe(total);
    await rest(page);
    await shoot(page, "history_ctrl_f_match", size);
    await page.keyboard.press("Enter");
    await expect(counter).toHaveText(`1 of ${total}`);
    await page.keyboard.press("Shift+Enter");
    await expect(counter).toHaveText(`${total} of ${total}`);
    expect(await expectActiveInView(win, "codex-virtual-list")).toBe(seen.at(-1));

    // Scroll 10: the query is typed without diacritics.
    await win.getByTestId("codex-tab-lives").click();
    await page.keyboard.press("Control+f");
    await page.keyboard.type("bach van");
    await expect(counter).toHaveText("1 of 3");
    await page.keyboard.press("Shift+Enter");
    await expect(counter).toHaveText("3 of 3");
    expect(await expectActiveInView(win, "codex-lives-list")).toBe("codex-life-card-33");
    await rest(page);
    await shoot(page, "scroll10_past_lives_match", size);

    // Scroll 11.
    await win.getByTestId("codex-tab-origins").click();
    await expect(counter).toContainText("found in");
    await page.keyboard.press("Control+f");
    await page.keyboard.type("one life");
    await expect(counter).toHaveText(/^1 of \d+$/);
    await page.keyboard.press("Shift+Enter");
    await expectActiveInView(win, "codex-achievements-list");
    await rest(page);
    await expectNoSidewaysOverflow(win);
    await shoot(page, "scroll11_achievements_match", size);

    // Escape leaves the field, then clears the search, and only then may close the window.
    await page.keyboard.press("Escape");
    await expect(field).not.toBeFocused();
    await expect(counter).toBeVisible();
    await page.keyboard.press("Escape");
    await expect(counter).toHaveCount(0);
    await expect(field).toHaveValue("");
    await expect(win).toBeVisible();
  }
  await page.keyboard.press("Escape");
  await expect(win).toHaveCount(0);
});

test("eligibility and root tiers come from the host; the rail folds and keeps all 11 hover cards", async ({ page }) => {
  const win = await boot(page, buildSave({}));
  for (const size of SIZES) {
    await page.setViewportSize(size);
    const rail = win.getByTestId("codex-eleven-scrolls-rail");
    await expect(rail).toHaveAttribute("data-compact", size.compact);
    expect((await rail.boundingBox())!.width).toBeCloseTo(size.railWidth, 1);

    await win.getByTestId("codex-tab-origins").click();
    await rest(page);
    await expect(win.getByTestId("codex-elig-fact-mode")).toHaveText("Mode: Continue");
    for (const [track, status] of [["normal", "eligible"], ["one_life", "blocked"], ["tribulation", "eligible"]] as const) {
      await expect(win.getByTestId(`codex-elig-track-${track}`)).toHaveAttribute("data-status", status);
    }
    await expect(win.getByTestId("codex-elig-track-one_life")).toContainText("Continue mode playthrough");
    await expect(win.getByTestId("codex-root-tier-pips").locator('[data-lit="true"]')).toHaveText(["2", "5"]);
    await expectNoSidewaysOverflow(win);
    await shoot(page, "eligibility", size);

    for (const id of SCROLLS) {
      const button = win.getByTestId(id);
      await button.hover();
      const card = page.getByTestId("tooltip-card-0");
      const name = ((await button.getAttribute("aria-label")) ?? "").replace(/ \[.*$/, "");
      await expect(card).toContainText(name);
      if (id === "codex-scroll-history") await shoot(page, "rail_tooltip", size);
      await rest(page);
    }
    expect(await rail.evaluate((el) => el.scrollHeight - el.clientHeight), "all 11 buttons fit without scrolling").toBeLessThanOrEqual(0);
  }
});

test("a cheated run is reported as blocked on every track", async ({ page }) => {
  const win = await boot(page, buildSave({ cheated: true }));
  await win.getByTestId("codex-tab-origins").click();
  await expect(win.getByTestId("codex-elig-fact-god_mode")).toHaveText("Debug tools used");
  for (const track of ["normal", "one_life", "tribulation"]) {
    await expect(win.getByTestId(`codex-elig-track-${track}`)).toHaveAttribute("data-status", "blocked");
  }
  for (const size of SIZES) {
    await page.setViewportSize(size);
    await rest(page);
    await shoot(page, "eligibility_blocked", size);
  }
});
