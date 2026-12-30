/** T-011: live Combat tab at 720p and 1080p, with the commands the page posts to the SimHost worker. */
import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";
import type { CharacterView, CombatSustainDto } from "@ttd/bridge-types";
import { waitForRenderSettle } from "./helpers/wait_helpers.js";

const EVIDENCE = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "../../../../production/qa/evidence/v2");

/** Records the lay and practice-fight commands, and the player's compiled `combat_sustain` from the worker's replies. */
async function recordWorkerPosts(page: Page): Promise<void> {
  await page.addInitScript(() => {
    const posts: string[] = [];
    const sustains: string[] = [];
    const heard = new WeakSet<Worker>();
    Object.assign(window, { t011Posts: posts, t011Sustains: sustains });
    const original = Worker.prototype.postMessage;
    Worker.prototype.postMessage = function (this: Worker, ...args: unknown[]) {
      if (!heard.has(this)) {
        heard.add(this);
        this.addEventListener("message", (ev: MessageEvent<{ readonly reply?: { readonly payloadJson?: unknown } } | null>) => {
          const text = ev.data?.reply?.payloadJson;
          if (typeof text !== "string" || !text.includes('"combat_sustain"')) return;
          const view = JSON.parse(text) as Partial<CharacterView>;
          if (view.is_player === true && view.combat_sustain != null) sustains.push(JSON.stringify(view.combat_sustain));
        });
      }
      const { bytes } = (args[0] ?? {}) as { readonly bytes?: unknown };
      if (bytes instanceof Uint8Array) {
        const text = new TextDecoder().decode(bytes);
        if (/set_diagram_lay|run_practice_fight/.test(text)) posts.push(text);
      }
      return Reflect.apply(original, this, args);
    } as typeof original;
  });
}

async function postsOf(page: Page, kind: string): Promise<string[]> {
  const all = await page.evaluate(() => (window as Window & { t011Posts?: string[] }).t011Posts ?? []);
  return all.filter((p) => p.includes(kind));
}

/** The card must show the compiled reply from the WASM host, not the client-side `stats` estimate. */
async function expectCompiledSustain(page: Page): Promise<void> {
  const raw = await page.evaluate(() => (window as Window & { t011Sustains?: string[] }).t011Sustains?.at(-1));
  expect(raw, "the live host sends combat_sustain for the player").toBeDefined();
  const cs = JSON.parse(raw!) as CombatSustainDto;
  const numbersIn = async (testId: string): Promise<number[]> =>
    ((await page.getByTestId(testId).innerText()).replace(/,/g, "").match(/[+-]?\d+(?:\.\d+)?/g) ?? []).map(Number);

  const [regen, burn, net] = await numbersIn("sustain-qi-rates");
  expect(regen).toBeCloseTo(cs.qi_regen_per_s, 1);
  expect(burn).toBeCloseTo(cs.qi_burn_per_s, 1);
  expect(net).toBeCloseTo(cs.net_qi_per_s, 1);
  await expect(page.getByTestId("sustain-status-badge")).toContainText(cs.sustainable ? "Sustainable Qi" : "Dry at");

  // `combat_engine.json` ceilings; the estimate would show 50 / 60 / 75 / 65 / 50.
  const caps = [
    ["cost_red", cs.cost_red_pct, cs.cost_red_cap_pct, 95],
    ["evade", cs.evade_pct, cs.evade_cap_pct, 40],
    ["crit", cs.crit_pct, cs.crit_cap_pct, 100],
    ["pierce", cs.pierce_pct, cs.pierce_cap_pct, 75],
    ["reserved", cs.reserved_pct, cs.reserve_cap_pct, 90],
  ] as const;
  for (const [id, value, cap, engineCap] of caps) {
    expect(cap, `${id} cap on the wire`).toBe(engineCap);
    const [shownValue, shownCap] = await numbersIn(`sustain-cap-${id}`);
    expect(shownValue, id).toBeCloseTo(value, 0);
    expect(shownCap, id).toBe(cap);
  }
  expect(cs.layers.map((l) => l.layer)).toEqual(["L1", "L2", "L3", "L4", "L5"]);
  for (const ly of cs.layers) {
    const [, shownValue, shownCap] = await numbersIn(`sustain-layer-${ly.layer}`);
    expect(shownValue, ly.layer).toBeCloseTo(ly.value, 0);
    expect(shownCap, ly.layer).toBe(ly.cap);
  }
}

async function openCombatTab(page: Page): Promise<void> {
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("btn-import-y200")).toBeEnabled({ timeout: 60_000 });
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 60_000 });
  const btn = page.getByTestId("btn-open-window-character");
  if ((await btn.count()) === 0 || !(await btn.isVisible())) {
    await expect(page.getByTestId("btn-rail-more")).toBeVisible({ timeout: 40_000 });
    await page.getByTestId("btn-rail-more").click();
  }
  await btn.click();
  await expect(page.getByTestId("character-name")).toBeVisible({ timeout: 60_000 });
  await page.getByTestId("character-tab-combat").click();
  await expect(page.getByTestId("character-combat-tab")).toBeVisible();
  await expect(page.getByTestId("select-char-inline-diagram").locator("option").first()).toBeAttached({ timeout: 20_000 });
}

for (const [name, width, height] of [["720p", 1280, 720], ["1080p", 1920, 1080]] as const) {
  test(`T-011 Combat tab groups, lay toggle, cap and spar at ${name}`, async ({ page }) => {
    test.setTimeout(150_000);
    const errors: string[] = [];
    page.on("console", (msg) => { if (msg.type() === "error") errors.push(msg.text()); });
    page.on("pageerror", (err) => errors.push(err.message));
    await page.setViewportSize({ width, height });
    await recordWorkerPosts(page);
    await openCombatTab(page);

    // The pouch shows a resolved cap, never the old fixed 2.
    await expect(page.getByTestId("char-talisman-cap")).toHaveText(/^Combat \d+\/([3-9]|\d\d) · Phù Bảo [01]\/1$/);

    // Lay toggle: off is accepted by the live host, and on restores it.
    const lay = page.getByTestId("btn-lay-when-foreseen");
    const section = page.getByTestId("char-combat-formation-section");
    if ((await lay.innerText()).includes("OFF")) await lay.click();
    await expect(lay).toContainText("ON (100% Laid)");
    await lay.click();
    await expect(lay).toContainText("OFF (70% Carried)", { timeout: 15_000 });
    await expect(page.getByTestId("price-tile-strength")).toContainText("70% Carried");
    await expect(section.getByRole("alert")).toHaveCount(0);
    expect((await postsOf(page, "set_diagram_lay")).at(-1)).toContain('"lay_mode":"unlaid"');
    await section.scrollIntoViewIfNeeded();
    await page.mouse.move(2, 2);
    await waitForRenderSettle(page);
    await page.screenshot({ path: path.join(EVIDENCE, `t011_formation_carried_${name}.png`) });
    await lay.click();
    await expect(lay).toContainText("ON (100% Laid)", { timeout: 15_000 });
    await expect(section.getByRole("alert")).toHaveCount(0);

    // Stat groups: no cultivation, talent or root row under Sustain; those sit in their own drawer.
    const sustainKeys = await page.getByTestId("combat-group-sustain").locator('[data-testid^="stat-row-"]')
      .evaluateAll((els) => els.map((el) => el.getAttribute("data-testid") ?? ""));
    expect(sustainKeys.length).toBeGreaterThan(0);
    expect(sustainKeys.filter((k) => /cultivation|tu_vi|linh_can|ngo_tinh|can_cot|attack|pierce|shield|evade/.test(k))).toEqual([]);
    await expect(page.getByTestId("character-other-stats").getByTestId("stat-row-ngo_tinh")).toBeAttached();
    await page.getByTestId("character-other-stats").scrollIntoViewIfNeeded();
    await page.mouse.move(2, 2);
    await waitForRenderSettle(page);
    await page.screenshot({ path: path.join(EVIDENCE, `t011_combat_stats_${name}.png`) });

    // Sample Spar: tier and consumables reach the command, and the fight opens.
    const prep = page.getByTestId("checkbox-practice-prep-mode");
    const sustainSection = page.getByTestId("char-combat-sustain-section");
    // check() scrolls by itself, so it comes before the framing scroll.
    await prep.check();
    await sustainSection.evaluate((el) => el.scrollIntoView({ block: "start", behavior: "instant" }));
    await page.mouse.move(2, 2);
    await waitForRenderSettle(page);
    // Top to bottom, the card is inside the scroll area: heading, status badge and the last control.
    await expect(sustainSection.getByText("COMBAT SUSTAIN & CAP TELEMETRY")).toBeInViewport({ ratio: 1 });
    await expect(page.getByTestId("sustain-status-badge")).toBeInViewport({ ratio: 1 });
    await expect(prep).toBeInViewport({ ratio: 1 });
    await expect(sustainSection).toBeInViewport({ ratio: 0.99 });
    await expectCompiledSustain(page);
    await page.screenshot({ path: path.join(EVIDENCE, `t011_sustain_spar_${name}.png`) });
    await page.getByTestId("btn-watch-spar-top").click();
    await expect(page.getByTestId("fight-screen")).toBeVisible({ timeout: 45_000 });
    const spar = (await postsOf(page, "run_practice_fight")).at(-1) ?? "";
    expect(spar).toContain('"opponent_tier":"top_end"');
    expect(spar).toContain('"exclude_consumables":false');
    expect(errors).toEqual([]);
  });
}
