/**
 * Wave 5B Lane 3a (`T-031` & `T-081` + `T-011` 90% ward cap label) live Playwright E2E spec:
 * - Verifies at 720p (`1280×720`) and 1080p (`1920×1080`) against the live WASM SimHost + Y200 world:
 *   1. Player Character Overview / Công Pháp / Equipment (no duplicate foldout) / Combat (Cap 90%) / Fate (typed DTOs),
 *      Dynamic `'Character — <Name>'` title, `Math.floor` HUD parity, and `>= 32px` hit targets.
 *   2. Mortal NPC Sheet: C5 quick-action bar (`Talk` / `Gift` / `Pin` / `Travel` / `Open Interact`),
 *      player-only footer links pruned, and Biography `[[id|Name]]` rich entity links + FoW-gated Ambition.
 *   3. Observer NPC Sheet: Interact tab excluded, C5 bar absent, player-only footer links pruned,
 *      `Possess Cultivator` available, and Observer omniscient Ambition readout.
 */

import path from "node:path";
import { fileURLToPath } from "node:url";
import { expect, test, type Page } from "@playwright/test";

const EVIDENCE = path.resolve(
  path.dirname(fileURLToPath(import.meta.url)),
  "../../../../production/qa/evidence/v2",
);

async function settleUiForScreenshot(page: Page): Promise<void> {
  await page.mouse.move(2, 2);
  await expect(page.locator('[role="tooltip"]')).toHaveCount(0, { timeout: 5_000 });
  await page.evaluate(
    () =>
      new Promise<void>((resolve) => {
        requestAnimationFrame(() => requestAnimationFrame(() => resolve()));
      }),
  );
}

async function bootY200AndOpenPlayerCharacter(page: Page): Promise<string> {
  await page.goto("/?e2e=1", { waitUntil: "domcontentloaded" });
  await expect(page.getByTestId("btn-import-y200")).toBeEnabled({ timeout: 60_000 });
  await page.getByTestId("btn-import-y200").click();
  await expect(page.getByTestId("stat-living")).toHaveText("5,112", { timeout: 60_000 });

  const charBtn = page.getByTestId("btn-open-window-character");
  if ((await charBtn.count()) === 0 || !(await charBtn.isVisible())) {
    await expect(page.getByTestId("btn-rail-more")).toBeVisible({ timeout: 40_000 });
    await page.getByTestId("btn-rail-more").click();
  }
  await charBtn.click();
  await expect(page.getByTestId("character-name")).toBeVisible({ timeout: 60_000 });
  const playerName = (await page.getByTestId("character-name").innerText()).trim();
  return playerName;
}

async function openTopRankedNpc(page: Page, playerPersonId: string): Promise<string> {
  const rankFooter = page.getByTestId("btn-character-footer-rankings");
  if ((await rankFooter.count()) > 0 && (await rankFooter.isVisible())) {
    await rankFooter.click();
  } else {
    const rankBtn = page.getByTestId("btn-open-window-rankings");
    if ((await rankBtn.count()) === 0 || !(await rankBtn.isVisible())) {
      await page.getByTestId("btn-rail-more").click();
    }
    await rankBtn.click();
  }
  await expect(page.getByTestId("window-rankings")).toBeVisible({ timeout: 30_000 });
  const podiumCard = page.getByTestId("rankings-podium-strip").locator("button").first();
  await expect(podiumCard).toBeVisible({ timeout: 30_000 });
  await podiumCard.click();
  await expect(page.getByTestId("window-character")).toBeVisible({ timeout: 30_000 });
  await expect(page.getByTestId("window-character")).toHaveAttribute("data-person-id", /^p\d+$/, {
    timeout: 30_000,
  });
  await expect(page.getByTestId("window-character")).not.toHaveAttribute(
    "data-person-id",
    playerPersonId,
    { timeout: 30_000 },
  );
  const npcId =
    (await page.getByTestId("window-character").getAttribute("data-person-id")) ?? "";
  return npcId;
}

for (const [label, width, height] of [
  ["720p", 1280, 720],
  ["1080p", 1920, 1080],
] as const) {
  test(`T-031 & T-081 Character Overview, Fate, Mortal NPC & Observer NPC at ${label}`, async ({
    page,
  }) => {
    test.setTimeout(180_000);
    const errors: string[] = [];
    page.on("console", (msg) => {
      if (msg.type() === "error") errors.push(msg.text());
    });
    page.on("pageerror", (err) => errors.push(err.message));

    await page.setViewportSize({ width, height });
    const playerName = await bootY200AndOpenPlayerCharacter(page);
    const playerId =
      (await page.getByTestId("window-character").getAttribute("data-person-id")) ?? "";
    expect(playerName.length).toBeGreaterThan(0);

    // 1. Dynamic window title `'Character — <Name>'`
    await expect(page.getByTestId("window-host-title")).toHaveText(`Character — ${playerName}`, {
      timeout: 15_000,
    });

    // 2. Math.floor parity between TopHudBar and Character sheet
    const hudLifeText = (await page.getByTestId("hud-lifespan").innerText()).trim();
    const hudLifeNum = hudLifeText.match(/\d+/)?.[0] ?? "";
    await expect(page.getByTestId("char-header-lifespan")).toContainText(`${hudLifeNum}y left`);

    const hudCultText = (await page.getByTestId("hud-cultivation").innerText()).trim();
    const hudCultPct = hudCultText.match(/(\d+)%/)?.[1] ?? "";
    if (hudCultPct.length > 0) {
      await expect(page.getByTestId("overview-cultivation-readout")).toContainText(
        `(${hudCultPct}%)`,
      );
    }

    // 3. Công Pháp card present + >= 32px Change hit target + capture Overview evidence
    await expect(page.getByTestId("character-overview-cong-phap-card")).toBeVisible();
    const changeBtn = page.getByTestId("btn-change-cong-phap-main");
    await expect(changeBtn).toBeVisible();
    const changeBox = await changeBtn.boundingBox();
    expect(changeBox?.height ?? 0).toBeGreaterThanOrEqual(31.5);

    await settleUiForScreenshot(page);
    await page.screenshot({ path: path.join(EVIDENCE, `t031_character_overview_${label}.png`) });

    // 4. Equipment tab: duplicate Công Pháp foldout strictly absent
    await page.getByTestId("character-tab-equipment").click();
    await expect(page.getByTestId("character-equipment-tab")).toBeVisible();
    await expect(page.getByTestId("character-cong-phap-quick-editor-summary")).toHaveCount(0);

    // 5. Combat tab: 1-line T-011 label polish ("Cap 90% with wards")
    await page.getByTestId("character-tab-combat").click();
    await expect(page.getByTestId("price-tile-qi-reserved")).toContainText("Cap 90% with wards");

    // 6. Fate tab: typed CharacterFateDto + responsive Longevity Ladder overflow check + capture Fate evidence
    await page.getByTestId("character-tab-fate").click();
    await expect(page.getByTestId("character-fate-tab")).toBeVisible();
    await expect(page.getByTestId("fate-origin-row")).toBeVisible();
    await expect(page.getByTestId("fate-birth-mode-row")).toBeVisible();
    await expect(page.getByTestId("fate-tribulation-preview")).toBeVisible();
    const ladder = page.getByTestId("fate-longevity-ladder");
    await expect(ladder).toBeVisible();
    if (label === "720p") {
      await expect(ladder).toHaveAttribute("data-cols", "3");
    }
    const ladderOverflows = await ladder
      .locator('[data-testid^="fate-ladder-tile-"]')
      .evaluateAll((tiles) =>
        tiles.filter((el) => el.scrollWidth > el.clientWidth + 1).map((el) => el.textContent ?? ""),
      );
    expect(ladderOverflows, "Fate longevity ladder tiles must not overflow horizontally").toEqual([]);
    await settleUiForScreenshot(page);
    await page.screenshot({ path: path.join(EVIDENCE, `t031_character_fate_${label}.png`) });

    // 7. Open a Mortal NPC Sheet via Rankings -> verify C5 bar, pruned footer, and Biography [[id|Name]] links
    const npcId = await openTopRankedNpc(page, playerId);
    expect(npcId.length).toBeGreaterThan(0);
    expect(npcId).not.toEqual(playerId);

    const npcTitle = (await page.getByTestId("window-host-title").innerText()).trim();
    expect(npcTitle.startsWith("Character — ")).toBe(true);

    // Mortal C5 action bar visible with all 5 quick buttons >= 32px tall
    await expect(page.getByTestId("npc-c5-action-bar")).toBeVisible();
    for (const tid of [
      "btn-npc-c5-talk",
      "btn-npc-c5-gift",
      "btn-npc-c5-pin",
      "btn-npc-c5-travel",
      "btn-npc-c5-open-interact",
    ]) {
      const btn = page.getByTestId(tid);
      await expect(btn).toBeVisible();
      const box = await btn.boundingBox();
      expect(box?.height ?? 0, `${tid} height >= 32px`).toBeGreaterThanOrEqual(31.5);
    }

    // Interact tab present on Mortal NPC sheet; player-only footer links pruned
    await expect(page.getByTestId("character-tab-interact")).toBeVisible();
    await expect(page.getByTestId("btn-character-footer-inventory")).toHaveCount(0);
    await expect(page.getByTestId("btn-character-dao-do")).toHaveCount(0);
    await expect(page.getByTestId("btn-character-footer-companions")).toHaveCount(0);
    await expect(page.getByTestId("btn-character-observer-mode")).toHaveCount(0);
    await expect(page.getByTestId("btn-character-footer-rankings")).toBeVisible();

    // Switch to Biography tab -> verify FoW ambition readout & capture Mortal NPC top (C5 bar + FoW Ambition)
    await page.getByTestId("character-tab-biography").click();
    await expect(page.getByTestId("character-biography-tab")).toBeVisible();
    await expect(page.getByTestId("bio-ambition-visibility")).toBeVisible();
    await settleUiForScreenshot(page);
    await page.screenshot({ path: path.join(EVIDENCE, `t081_mortal_npc_${label}.png`) });

    // Scroll to Life Biography chronicle -> verify clickable [[id|Name]] rich links rendered via RichMarkupText
    const bioSec = page.getByTestId("character-bio-chronicle-section");
    await bioSec.scrollIntoViewIfNeeded();
    await expect(bioSec).toBeInViewport();
    const bioText = await bioSec.innerText();
    expect(bioText).not.toContain("[[");
    const bioRowCount = await bioSec.locator('[data-testid^="bio-event-row-"]').count();
    if (bioRowCount > 0) {
      const linkCount = await bioSec.locator("button[data-entity-key]").count();
      expect(linkCount, "RichMarkupText must render clickable [[id|Name]] links").toBeGreaterThan(0);
    }
    await settleUiForScreenshot(page);
    await page.screenshot({ path: path.join(EVIDENCE, `t081_mortal_npc_bio_${label}.png`) });

    // 8. Enter Observer Mode from Player sheet -> re-inspect NPC -> verify strict Observer separation
    const charBtn = page.getByTestId("btn-open-window-character");
    if ((await charBtn.count()) === 0 || !(await charBtn.isVisible())) {
      await page.getByTestId("btn-rail-more").click();
    }
    await charBtn.click();
    await expect(page.getByTestId("window-character")).toHaveAttribute("data-person-id", playerId, {
      timeout: 30_000,
    });
    const obsBtn = page.getByTestId("btn-character-observer-mode");
    await expect(obsBtn).toBeVisible();
    await obsBtn.click();
    await expect(obsBtn).toContainText("Peek Observer");
    await obsBtn.click();

    // Deterministically wait for Observer Journal modal lifecycle and dismiss via close button
    const obsJournal = page.getByTestId("overlay-observer_journal");
    await expect(obsJournal).toBeVisible({ timeout: 15_000 });
    await page.getByTestId("btn-close-observer_journal").click();
    await expect(obsJournal).toBeHidden({ timeout: 15_000 });

    // Re-open top-ranked NPC sheet in Observer mode
    const obsNpcId = await openTopRankedNpc(page, playerId);
    expect(obsNpcId).toEqual(npcId);

    // Observer NPC invariants: NO Interact tab, NO C5 action bar, NO player-only footer links
    await expect(page.getByTestId("character-tab-interact")).toHaveCount(0);
    await expect(page.getByTestId("npc-c5-action-bar")).toHaveCount(0);
    await expect(page.getByTestId("btn-character-footer-inventory")).toHaveCount(0);
    await expect(page.getByTestId("btn-character-dao-do")).toHaveCount(0);
    await expect(page.getByTestId("btn-character-footer-companions")).toHaveCount(0);
    await expect(page.getByTestId("btn-character-observer-mode")).toHaveCount(0);
    await expect(page.getByTestId("btn-character-possess-npc")).toBeVisible();

    // Observer Biography shows omniscient ambition (`data-reason="observer"`) with no raw ALL-CAPS tokens
    await page.getByTestId("character-tab-biography").click();
    await expect(page.getByTestId("bio-ambition-visibility")).toHaveAttribute(
      "data-reason",
      "observer",
    );
    await expect(page.getByTestId("bio-ambition-fow-hidden")).toHaveCount(0);
    const obsAmbitionGoal = page.getByTestId("bio-ambition-goal");
    await expect(obsAmbitionGoal).toBeVisible();
    expect(await obsAmbitionGoal.innerText()).not.toMatch(/\bIDLE[_ ]CULTIVATING\b/);

    await settleUiForScreenshot(page);
    await page.screenshot({ path: path.join(EVIDENCE, `t081_observer_npc_${label}.png`) });

    expect(errors).toEqual([]);
  });
}
