/**
 * T-024 and T-058 browser proof at 720p and 1080p against the live wasm backend: the breakthrough panel
 * shows the server's quote, the tribulation hall shows the waves that were really fought and hands a dead
 * cultivator to Succession, and open cultivation reports why it stopped.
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
const HOME = "l51";
const PARTNER = "p581";

type Row = Record<string, unknown>;
interface Fixture extends Row {
  readonly db: { readonly next_id: Record<string, number>; readonly tables: Record<string, Record<string, Row>> };
}

/** The y200 save with the player at another point of their path; every rule still runs in the backend. */
function buildSave(player: Row, tweak?: (save: Fixture) => void): string {
  const save = JSON.parse(fs.readFileSync(FIXTURE, "utf8")) as Fixture;
  Object.assign(save.db.tables["people"]![PLAYER]!, player);
  tweak?.(save);
  return JSON.stringify(save);
}

function givePill(save: Fixture, template: string, name: string): void {
  save.db.tables["items"]!["i900001"] = { id: "i900001", kind: "pill", template, name, quality: 2, qty: 3, owner_id: PLAYER, origin_market: "", value: 400 };
  save.db.next_id["items"] = 900_100;
}

/** A finished Quiet Room at the player's home. */
function buildPavilion(save: Fixture): void {
  const projects = save.db.tables["great_projects"]!;
  const model = Object.values(projects).find((p) => p["kind"] === "tinh_that")!;
  projects[HOME] = { ...model, id: HOME, place_id: HOME, stage: 3, standing_state: "intact", refinement: 2, founder_sect_id: "s1", custom_name_en: "Cloud Calm Pavilion", custom_name_vi: "Vân Tĩnh Các" };
}

/** Overwhelming equipment and stats, so the last tribulation is won. */
const ALL = (v: number): Row => ({ ngo_tinh: v, can_cot: v, than_hon: v, khi_van: v, dao_tam: v, mi_luc: v, nghi_luc: v });
function masterKit(extra: readonly (readonly [string, number])[] = []): Row {
  const bonuses = [
    ["khi_huyet_pct", 4000], ["linh_luc_pct", 4000], ["defense_pct", 2000], ["body_shield_pct", 100], ["ward_efficiency_pct", 500],
    ["attack_pct", 400], ["damage_more", 300], ["crit_chance_pct", 90], ["crit_damage_pct", 300], ["art_speed_pct", 200], ["evade_pct", 40],
    ...extra,
  ].map(([stat, value]) => ({ stat, value }));
  const def = { tech_id: "gen_master", name: "Nine Heavens Canon", tier: 5, tech_kind: "main", layers: 9, bonuses, passives: null, seal_clusters: [], origin: "generated" };
  return {
    thien_phu: ALL(100), linh_can: { elements: { kim: 100, moc: 100, hoa: 100, thuy: 100, tho: 100 }, variants: {}, road: {} },
    main_tech: "gen_master", techniques: { gen_master: { def, layer: 9, mastery: 100, seal_seasons: 0 } },
  };
}

const PEAK: Row = { realm_index: 4, level: 110, level_peak: 110, stage: 3, age: 400, linh_thach: 500_000 };

/** Missing before this change: the talisman row of `EventDialogueModal` names an icon that was never made. */
const KNOWN_MISSING_ICON = "/assets/icons/ui/win_talismans.png";

let problems: string[] = [];
test.beforeEach(({ page }) => {
  problems = [];
  page.on("console", (msg) => { if (msg.type() === "error" && !msg.location().url.endsWith(KNOWN_MISSING_ICON)) problems.push(`${msg.text()} @ ${msg.location().url}`); });
  page.on("pageerror", (err) => problems.push(String(err)));
  page.on("response", (res) => { if (res.status() === 404 && !res.url().endsWith(KNOWN_MISSING_ICON)) problems.push(`404 ${res.url()}`); });
});
test.afterEach(() => expect(problems, "console errors").toEqual([]));

const navigate = (page: Page, kind: string): Promise<void> =>
  page.evaluate((k) => { window.dispatchEvent(new CustomEvent("ttd:navigate-window", { detail: { kind: k, subject: "" }, cancelable: true })); }, kind);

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

/** Shoots both sizes and fails on text cut off or pushed outside `scope`. */
async function shoot(page: Page, name: string, scope: Locator, focus: Locator = scope): Promise<void> {
  await page.mouse.move(2, 2);
  await page.evaluate(() => { (document.activeElement as HTMLElement | null)?.blur(); });
  for (const size of SIZES) {
    await page.setViewportSize(size);
    await focus.scrollIntoViewIfNeeded();
    await waitForRenderSettle(page);
    const bad = await scope.evaluate((root) => {
      const frame = root.getBoundingClientRect();
      return [...root.querySelectorAll("button, strong, span, section, label")].filter((el) => {
        const r = el.getBoundingClientRect();
        const cut = el.matches("button, strong") && el.scrollWidth > el.clientWidth + 1 && getComputedStyle(el).overflow === "hidden";
        return r.width > 0 && (cut || r.right > frame.right + 1 || r.left < frame.left - 1);
      }).map((el) => el.getAttribute("data-testid") ?? el.textContent?.slice(0, 40));
    });
    expect(bad, `${name} at ${size.height}p`).toEqual([]);
    await page.screenshot({ path: path.join(EVIDENCE, `${name}_${size.height}p.png`) });
  }
  await page.setViewportSize(SIZES[0]);
}

const pct = async (loc: Locator): Promise<number> => Number(/([\d.]+)%/.exec(await loc.innerText())?.[1]);

test("the breakthrough panel shows the server quote for each choice", async ({ page }) => {
  await boot(page, buildSave(
    { realm_index: 0, level: 10, level_peak: 10, stage: 3, tu_vi: 9_999, tam_ma: 92, age: 60, linh_thach: 5_000, capabilities: [23], tree_nodes: [69, 7790] },
    (save) => {
      givePill(save, "truc_co_dan", "Trúc Cơ Đan");
      buildPavilion(save);
      Object.assign(save.db.tables["people"]![PARTNER]!, { location_id: HOME, home_id: HOME });
      save.db.tables["ties"]!["t900001"] = { id: "t900001", a: PLAYER, b: PARTNER, pin: { dao_lu: true } };
      save.db.next_id["ties"] = 900_100;
    },
  ));
  await navigate(page, "character");
  const panel = page.getByTestId("overview-bottleneck-panel");
  await expect(panel).toBeVisible();
  const odds = panel.getByTestId("bt-live-odds");
  await expect(odds).toContainText("This attempt:");
  await expect(panel).not.toContainText("unavailable");

  const bare = await pct(odds);
  const gain = Number(/\+([\d.]+)/.exec(await panel.getByTestId("bt-talisman-preview").innerText())?.[1]);
  await panel.getByTestId("bt-talisman-toggle").click();
  await expect.poll(() => pct(odds)).toBeCloseTo(bare + gain, 0);

  await expect(panel.getByTestId("bt-pavilion-row")).toContainText("LT");
  await expect(panel.getByTestId("bt-protector-row")).toContainText("−30%");
  await expect(panel.getByTestId("bt-lethal-warning")).toContainText("Chance of death");
  await panel.getByTestId("checkbox-bt-burn-life").check();
  await expect(panel.getByTestId("bt-burn-life-box")).toContainText("Age cost: −");
  await expect(odds).toContainText("burn-life retry");
  await shoot(page, "t024_breakthrough_quote", panel);
});

test("below the peak realm the hall shows two forecasts and no Sanctuary", async ({ page }) => {
  await boot(page, buildSave(
    { realm_index: 2, level: 80, level_peak: 80, stage: 3, tu_vi: 99_999, tam_ma: 12, age: 200, linh_thach: 50_000 },
    (save) => { givePill(save, "hoa_anh_dan", "Hóa Anh Đan"); buildPavilion(save); },
  ));
  await navigate(page, "tribulation");
  const hall = page.getByTestId("window-tribulation");
  await expect(hall.getByTestId("tribulation-survival-row")).toContainText("~");
  await expect(hall.getByTestId("tribulation-ascension-sanctuary-card")).toHaveCount(0);
  await expect(hall.getByTestId("tribulation-rest-pulse-note")).not.toContainText("Sanctuary");

  // The badge already holds the talisman once it is armed; turning it on adds only the quoted gain.
  const badge = hall.getByTestId("tribulation-odds-badge");
  const before = await pct(badge);
  await hall.getByTestId("checkbox-tribulation-talisman").click();
  await expect.poll(() => pct(badge)).toBeGreaterThan(before);
  expect(await pct(badge) - before).toBeLessThan(5.2);
  await shoot(page, "t024_tribulation_prep", hall, hall.getByTestId("tribulation-confirm-grid"));
});

/** The end-of-life dialogue stays away while the hall, a wave replay or Succession is open (`RC-W4BCL02-01`). */
async function expectNoLifeOver(page: Page): Promise<void> {
  await expect(page.getByTestId("overlay-event_modal")).toHaveCount(0);
  await expect(page.getByTestId("full-screen-host")).toHaveJSProperty("inert", false);
}

/** The replay must fill the screen: a mounted but collapsed screen shows the player nothing. */
async function expectReplayOnScreen(page: Page): Promise<void> {
  await expect(page.getByTestId("fight-screen")).toBeInViewport({ ratio: 0.9 });
}

const waveCards = (result: Locator): Locator => result.locator('[data-testid^="tribulation-wave-card-"]');

test("a fatal ascension shows the waves really fought and leads to Succession", async ({ page }) => {
  await boot(page, buildSave({ ...PEAK, vitality: 0.25, tam_ma: 40, thien_phu: ALL(10) }, buildPavilion));
  await navigate(page, "tribulation");
  const hall = page.getByTestId("window-tribulation");
  const sanctuary = hall.getByTestId("tribulation-ascension-sanctuary-card");
  await expect(sanctuary).toContainText("×1.");
  await shoot(page, "t024_ascension_sanctuary", hall, sanctuary);

  await hall.getByTestId("btn-tribulation-ascension").click();
  await expect(hall.getByTestId("tribulation-confirm-banner")).toContainText("Losing any wave is death");
  await hall.getByTestId("btn-tribulation-confirm-commit").click();
  const result = hall.getByTestId("tribulation-result-view");
  await expect(result).toBeVisible({ timeout: 60_000 });
  await expect(result).toBeInViewport();
  await expect(hall.getByTestId("tribulation-header-frame")).toContainText("Deity Transformation → Ascension");
  // One wave was fought and lost: the three never reached are not invented.
  await expect(waveCards(result)).toHaveCount(1);
  await expect(result.getByTestId("tribulation-result-hero")).toHaveAttribute("data-outcome", "fatal");
  await expect(result.getByTestId("btn-tribulation-proceed-succession")).toBeEnabled();
  await expect(result).toContainText("Phá Cảnh Phù ×2");
  await expect(hall.getByTestId("btn-tribulation-prepare-combat")).toBeDisabled();
  await expect(hall.getByTestId("btn-tribulation-footer-confirm")).toBeDisabled();
  await shoot(page, "t024_fatal_result", hall, result);
  await expectNoLifeOver(page);

  // The names of the talismans were read before death emptied the bag; a replay must not lose them.
  await result.getByTestId("btn-tribulation-watch-wave-1").click();
  await expectReplayOnScreen(page);
  await expectNoLifeOver(page);
  await page.getByTestId("btn-fight-back-map").click();
  await expect(result).toContainText("Phá Cảnh Phù ×2");
  await expect(result.getByTestId("tribulation-result-hero")).toHaveAttribute("data-outcome", "fatal");

  // Leaving for the map must never strand a dead cultivator there.
  await hall.getByTestId("btn-tribulation-back-out").click();
  const dialog = page.getByTestId("event-payload-life-over");
  await expect(dialog).toBeVisible();
  await shoot(page, "t024_fatal_life_over", dialog);
  await page.getByTestId("overlay-event_modal").getByRole("button", { name: "Proceed to Succession" }).click();
  await expect(page.getByTestId("window-succession")).toBeVisible();
  await expect(page.getByTestId("overlay-event_modal")).toHaveCount(0);
  await shoot(page, "t024_fatal_succession", page.getByTestId("window-succession"));
});

test("a won ascension replays every wave and comes back to the result each time", async ({ page }) => {
  await boot(page, buildSave({ ...PEAK, vitality: 1, tam_ma: 0, ...masterKit() }, buildPavilion));
  await navigate(page, "tribulation");
  const hall = page.getByTestId("window-tribulation");
  await hall.getByTestId("btn-tribulation-ascension").click();
  await hall.getByTestId("btn-tribulation-confirm-commit").click();
  const result = hall.getByTestId("tribulation-result-view");
  const hero = result.getByTestId("tribulation-result-hero");
  await expect(result).toBeVisible({ timeout: 60_000 });
  await expect(result).toBeInViewport();
  await expect(waveCards(result)).toHaveCount(1);
  await expect(hero).toHaveAttribute("data-outcome", "unfolding");
  await result.getByTestId("btn-tribulation-next-wave").click();
  await expect(waveCards(result)).toHaveCount(2);
  await expectNoLifeOver(page);
  await result.getByTestId("btn-tribulation-reveal-all").click();
  await expect(waveCards(result)).toHaveCount(4);
  await expect(result.getByTestId("tribulation-heavenly-gate-banner-4")).toBeVisible();
  await expect(hero).toHaveAttribute("data-outcome", "survived");
  await shoot(page, "t024_ascension_won", hall, result);

  const fight = page.getByTestId("fight-screen");
  const replays: readonly [number, () => Promise<void>][] = [
    [1, () => page.getByTestId("btn-fight-back-map").click()],
    // Escape leaves a replay once it has ended.
    [3, async () => { await page.getByTestId("btn-fight-skip-result").click(); await page.keyboard.press("Escape"); }],
  ];
  for (const [wave, leave] of replays) {
    await result.getByTestId(`btn-tribulation-watch-wave-${wave}`).click();
    await expectReplayOnScreen(page);
    if (wave === 3) await expect(fight).toContainText("Vạn Đạo Tâm Ma");
    await expectNoLifeOver(page);
    await leave();
    await expect(fight).toHaveCount(0);
    await expect(waveCards(result)).toHaveCount(4);
    await expect(hero).toHaveAttribute("data-outcome", "survived");
    await expectNoLifeOver(page);
  }

  await result.getByTestId("btn-tribulation-proceed-succession").click();
  await expect(page.getByTestId("window-succession")).toBeVisible();
  await expect(page.getByTestId("overlay-event_modal")).toHaveCount(0);
});

test("a tribulation right after a failed breakthrough still reveals its waves one by one", async ({ page }) => {
  await boot(page, buildSave(
    // `safe_failure` keeps the cultivation bar full after a failure, so the next try can follow at once.
    { realm_index: 2, level: 80, level_peak: 80, stage: 3, tu_vi: 99_999, age: 200, linh_thach: 50_000, vitality: 1, tam_ma: 0, ...masterKit([["safe_failure", 1]]) },
    (save) => {
      givePill(save, "hoa_anh_dan", "Hóa Anh Đan");
      // Dice for which the first try fails and the second brings the tribulation.
      Object.assign(save, { rng_state: "4038489236203061385" });
    },
  ));
  await navigate(page, "tribulation");
  const hall = page.getByTestId("window-tribulation");
  const result = hall.getByTestId("tribulation-result-view");
  const hero = result.getByTestId("tribulation-result-hero");
  const attempt = async (): Promise<void> => {
    await hall.getByTestId("btn-tribulation-attempt").click();
    await hall.getByTestId("btn-tribulation-confirm-commit").click();
  };
  await attempt();
  await expect(hero).toHaveAttribute("data-outcome", "failed", { timeout: 60_000 });
  await expect(waveCards(result)).toHaveCount(0);
  // Time passed, and events came of it: they are answered one after the other.
  const event = page.getByTestId("event-payload-event");
  await expect(event).toBeVisible();
  for (let answered = 0; answered < 4 && (await event.count()) > 0; answered += 1) {
    const text = (await event.innerText()).slice(0, 200);
    await event.locator('[data-testid^="btn-event-choice-"]').last().click();
    await expect(async () => {
      expect((await event.count()) === 0 || (await event.innerText()).slice(0, 200) !== text).toBe(true);
    }).toPass({ timeout: 15_000 });
  }
  await expect(event).toHaveCount(0);

  // Continue is not pressed: the failed result is still on screen when the next try starts.
  await expect(hero).toHaveAttribute("data-outcome", "failed");
  await attempt();
  await expect(hero).toHaveAttribute("data-outcome", "unfolding", { timeout: 60_000 });
  await expect(waveCards(result)).toHaveCount(1);
  await expect(result).toBeInViewport();
  await result.getByTestId("btn-tribulation-next-wave").click();
  await expect(waveCards(result)).toHaveCount(2);
  await expect(result.getByTestId("btn-tribulation-watch-wave-2")).toBeEnabled();
  await result.getByTestId("btn-tribulation-show-result").click();
  await expect(hero).toHaveAttribute("data-outcome", "survived");

  // The waves can be put away to choose the reward, then brought back.
  await result.getByTestId("btn-tribulation-result-continue").click();
  await expect(result).toHaveCount(0);
  await hall.getByTestId("btn-tribulation-reopen-waves").click();
  await expect(waveCards(result)).toHaveCount(2);
});

test("open cultivation runs until something matters and reports why it stopped", async ({ page }) => {
  await boot(page, buildSave({}));
  await page.getByTestId("btn-open-focus-comparison").click();
  const modal = page.getByTestId("overlay-focus_comparison");
  await modal.getByTestId("focus-cultivate-preset-until_wake").click();
  await expect(modal.getByTestId("focus-cultivate-always-stops")).toContainText("Bottleneck");
  await expect(modal.getByTestId("focus-chip-seasons-cultivate")).toHaveText("Up to 40 seasons");
  await modal.getByTestId("focus-cultivate-wake-watched_auction").click();
  await expect(modal.getByTestId("focus-cultivate-wake-watched_auction")).toHaveAttribute("aria-pressed", "false");
  await shoot(page, "t058_presets", modal);
  await modal.getByTestId("btn-focus-confirm").click();
  const receipt = page.getByTestId("cultivate-receipt");
  await expect(receipt).toHaveAttribute("data-stop-reason", "modal_blocker", { timeout: 60_000 });
  // Random events stay on: the run stops for this one, and the receipt waits under it.
  await page.getByTestId("event-payload-event").getByRole("button").last().click();
  await expect(receipt).toHaveAttribute("data-seasons", "1");
  await expect(receipt).toContainText("Stopped for your decision: an event.");
  await shoot(page, "t058_receipt_event", modal);
});

test("open cultivation stops at the bottleneck and leads to the breakthrough", async ({ page }) => {
  await boot(page, buildSave({ level: 10, level_peak: 10, stage: 3, tu_vi: 240 }));
  await page.getByTestId("btn-open-focus-comparison").click();
  const modal = page.getByTestId("overlay-focus_comparison");
  await modal.getByTestId("focus-cultivate-preset-until_wake").click();
  await modal.getByTestId("btn-focus-confirm").click();
  const receipt = page.getByTestId("cultivate-receipt");
  const event = page.getByTestId("event-payload-event");
  for (let run = 1; run < 12; run += 1) {
    await expect(receipt).toBeVisible({ timeout: 60_000 });
    if ((await receipt.getAttribute("data-stop-reason")) !== "modal_blocker") break;
    await event.getByRole("button").last().click();
    await expect(event).toHaveCount(0);
    await modal.getByTestId("btn-focus-confirm").click();
  }
  await expect(receipt).toHaveAttribute("data-stop-reason", "breakthrough_bottleneck");
  await shoot(page, "t058_receipt_bottleneck", modal);
  await receipt.getByTestId("btn-cultivate-receipt-action").click();
  await expect(page.getByTestId("overview-bottleneck-panel")).toBeVisible();
});
