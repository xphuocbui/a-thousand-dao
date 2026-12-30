/**
 * T-048 (`RC-W4BCL03-03`, `-06`, `-07`, `-09`, `-10`): the craft screens mounted for real on a fake DOM.
 * A refused repeat is worded for the player, the Named Forge checks the purse on every tier, and a talisman
 * pattern switch drops the old catalyst.
 */

import assert from "node:assert/strict";
import fs from "node:fs";
import { afterEach, describe, it } from "node:test";
import type { Command, CommandEnvelope, CraftOutcomeDto, ItemCardDto, RefiningDetailView, Reply, TalismanPatternDto, ViewReq, WireReply, WireRequest } from "@ttd/bridge-types";
import "./helpers/tsx_hooks.mjs";
import type { PortGameClient } from "../src/client/port_protocol.js";
import type { MountedTree } from "./helpers/fake_dom.js";

const { installFakeDom, mountTree, page, settle, until } = await import("./helpers/fake_dom.js");
installFakeDom();
const DATA_DIR = new URL("../../../../assets/data/", import.meta.url);
/** Serves the shipped data tables; everything else is a 404. */
globalThis.fetch = async (input) => {
  const file = /\/assets\/data\/(\w+\.json)$/.exec(String(input))?.[1];
  return file === undefined ? new Response(null, { status: 404 }) : new Response(fs.readFileSync(new URL(file, DATA_DIR), "utf8"));
};
document.documentElement.setAttribute("data-locale", "vi");
const { createElement } = await import("react");
const runtime = await import("../src/ui/components/window_runtime.js");
const { SimSessionContext } = await import("../src/ui/hud/world_session_types.js");
const { WindowHostFooterSlotProvider } = await import("../src/ui/shell/WindowHostFooterContext.js");
const { default: RefiningScreen } = await import("../src/ui/windows/refining/route.js");
const { default: TalismansScreen } = await import("../src/ui/windows/talismans/route.js");
const { RefiningKilnAndNamedTab } = await import("../src/ui/windows/refining/RefiningKilnAndNamedTab.js");
const { RefiningRecipesTab } = await import("../src/ui/windows/refining/RefiningRecipesTab.js");
const { TalismanDrawCanvas } = await import("../src/ui/windows/talismans/TalismanDrawCanvas.js");
const { deriveTalismanCrafterStats } = await import("../src/ui/windows/talismans/talisman_preview_logic.js");

const noop = (): void => undefined;
const noopAsync = async (): Promise<void> => undefined;

function item(id: string, over: Partial<ItemCardDto> = {}): ItemCardDto {
  return {
    id, name: id, kind: "material", template_id: id, element: "hoa", grade: 0, rarity: 2, qty: 9, value_lt: 110, equipped: false,
    equipped_slot: null, bound: false, controlled: false, overflow: false, set_id: null, stat_labels: [], reserved: false,
    consigned: false, is_natal: false, is_phu_bao: false, is_non_fungible: false, fence_eligible: false, consign_eligible: false,
    lost: false, planted: false, is_bt: false, is_combat_pill: false, ...over,
  };
}
const recipe = (id: string) => ({ recipe_id: id, name: id, category: "forge", tier: 1, kiln_fee_lt: 17, success_rate: 0.9, known: true });
const REFINING: RefiningDetailView = {
  player_id: "p1", player_balance: 50_000, active_multi_job: null, multi_step_index: 0, known_blueprint_count: 0, recipes: [recipe("phi_kiem"), recipe("an")], items: [],
  active_multi_job_paused: false, sealable_arts: [], qualified_variant_elems: [],
  forge_tier_quotes: [0, 1].map((tier) => ({
    tier, v_mat_req: [20, 110][tier]!, min_rarity: tier + 1, min_skill_level: tier, unbound_fuel_lt: [17, 96][tier]!, personal_fuel_lt: [11, 62][tier]!,
    personal_savings_lt: 6, base_odds_pct: 90, grade_cap: tier + 1, grade_probs: [0.6, 0.4], xp_success: 40, xp_fail: 20, realm_ok: true, skill_ok: true,
  })),
};
const pattern = (id: string, element: string): TalismanPatternDto => ({
  pattern_id: id, name: id, element, tier: 1, known: true, is_phu_bao: false, is_scaled: true, min_level: 1, max_tier: 4, is_combat_slottable: true, draw_odds_pct: 90,
  ink_cost_lt: 24, ink_fail_refund_lt: 12, v_mat_req: 1055, min_rarity: 2, yield_base: 1, expected_yield: 1.2, xp_success: 80, xp_fail: 40,
});
const OUTCOME: CraftOutcomeDto = {
  outcome: "success", succeeded: true, crit: false, safe_fail: false, op: "custom_forge", item_id: "i9", item_name: "X", tier: 1, grade: 1, qty: 1, odds_pct: 90,
  fuel_lt: 17, fee_lt: 0, refund_lt: 0, xp_gained: 40, old_skill_level: 3, new_skill_level: 3, leveled_up: false, rolled_stats: [], exhaustion_seasons: 0,
};

class FakeHost implements PortGameClient {
  readonly transport = "electron" as const;
  readonly isDisposed = false;
  async post(envelope: CommandEnvelope): Promise<Reply> {
    const req = JSON.parse(envelope.payloadJson ?? "null") as Extract<WireRequest, { kind: "view" }>;
    return { revision: 1, ok: true, payloadJson: JSON.stringify({ kind: req.view.kind, ...this.view(req.view) }), simHash: "0", rngState: "0" };
  }
  step(): Promise<never> { return Promise.reject(new Error("unused")); }
  cancel(): Promise<never> { return Promise.reject(new Error("unused")); }
  async dispose(): Promise<void> {}
  private view(view: ViewReq): object {
    switch (view.kind) {
      case "refining_detail": return REFINING;
      case "inventory": return { items: [item("xich_dong", { value_lt: 5000 })], total: 1, offset: 0, limit: 500, balance_lt: 50_000 };
      case "character_detail": return { person_id: "p1", realm_index: 1, balance_lt: 50_000, stats: [{ key: "phu_luc", total: 9 }], traits: [] };
      case "talisman_detail": return {
        player_id: "p1", sealing_exhaustion_seasons: 0, active_sealing_job: null, phu_bao_blind_auto_arm: false, phu_bao_safety_latch: false,
        patterns: [pattern("hoa_cau", "hoa")], talismans: [], active_sealing_job_paused: false, sealable_arts: [], player_realm_index: 1,
      };
      default: return { locale: "vi", reduced_motion: true };
    }
  }
}

const trees: MountedTree[] = [];
async function mount(node: Parameters<typeof mountTree>[0]): Promise<MountedTree> {
  const tree = await mountTree(node);
  trees.push(tree);
  await settle(60);
  return tree;
}
afterEach(async () => {
  for (const tree of trees.splice(0)) tree.unmount();
  await settle(10);
  runtime.resetWindowRuntimeState();
});
const isDisabled = (testId: string): boolean => page.find(testId)?.hasAttribute("disabled") === true;
/** Gives `WindowHostFooter` somewhere to portal to. */
const withFooter = (node: ReturnType<typeof createElement>) =>
  createElement(WindowHostFooterSlotProvider, { footerSlotEl: document.body, children: node });

describe("RC-W4BCL03-03 a refused repeat is worded for the player", () => {
  for (const [name, Screen, commit] of [["refining", RefiningScreen, "btn-refining-custom-forge"], ["talismans", TalismansScreen, "btn-talisman-inscribe"]] as const) {
    it(`${name}: the result card shows the Vietnamese reason, not the raw wire text`, async () => {
      const host = new FakeHost();
      runtime.bindSharedSession({ ensureClient: async () => host, bumpRevision: noop });
      const posted: Command[] = [];
      const postCommand = async (command: Command): Promise<WireReply> => {
        posted.push(command);
        return posted.length === 1
          ? { kind: "action_ack", action: "craft", message: "ok", state_hash: "1", audio_cues: [], craft_outcome: OUTCOME }
          : { kind: "error", error: { code: "cargo_full", message: "Your cargo capacity is full." } } as WireReply;
      };
      const session = { client: host, revision: 0, bumpRevision: noop, observerModeActive: false, setObserverModeActive: noop, postCommand, openOverlay: noop, closeOverlay: noop, activeOverlays: [] };
      await mount(createElement(SimSessionContext.Provider, { value: session }, withFooter(createElement(Screen, { subject: "", section: "", locked: false }))));
      await until(() => page.find(commit) !== null, "the commit button");
      if (name === "refining") {
        page.click("btn-refining-auto-fill");
        await until(() => !isDisabled(commit), "slotted materials");
        await settle(30);
      }
      page.click(commit);
      await settle(30);
      if (page.find("btn-refining-confirm-go") !== null) page.click("btn-refining-confirm-go");
      await until(() => page.find("btn-refining-r6-again") !== null, "the result card");
      page.click("btn-refining-r6-again");
      await until(() => page.find("refining-r6-refusal") !== null, "the refusal");
      assert.equal(page.text("refining-r6-refusal"), "Hành nang đã đầy sức chứa.");
      assert.equal(posted.length, 2);
    });
  }
});

describe("RC-W4BCL03-06 the Named Forge tab", () => {
  const kiln = (over: Partial<RefiningDetailView>) => createElement(RefiningKilnAndNamedTab, {
    data: { ...REFINING, ...over }, selectedMaterials: ["m1"], itemById: new Map([["m1", item("m1")]]), onRemoveMaterial: noop, onPickMaterial: noop,
    customName: "", onCustomNameCommit: noop, busyCmd: false, lang: "en", onRunAction: noopAsync,
  });
  const block = (): string => page.text("refining-kiln-forge-block");

  it("checks the purse above T0 and names tiers as the rest of the workbench does", async () => {
    await mount(kiln({ player_balance: 50 }));
    page.change("refining-kiln-tier-select", "2");
    await settle(30);
    assert.match(block(), /Insufficient Spirit Stones.*need 96 LT/);
    assert.equal(isDisabled("btn-refining-inscribe-forge"), true);
    const options = page.find("refining-kiln-tier-select")!.options;
    assert.deepEqual(options.map((o) => o.textContent), ["T0", "T1", "T2", "T3", "T4"]);
    assert.deepEqual(options.map((o) => o.getAttribute("value")), ["1", "2", "3", "4", "5"], "the wire tier stays 1-based");
    const tree = trees[0]!;
    tree.render(kiln({ player_balance: 96 }));
    await settle(30);
    assert.equal(isDisabled("btn-refining-inscribe-forge"), false, "exactly enough is enough");
    tree.render(kiln({ player_balance: 96, forge_tier_quotes: REFINING.forge_tier_quotes!.map((q) => ({ ...q, realm_ok: false })) }));
    await settle(30);
    assert.match(block(), /forge T1\./);
  });

  it("prices the chosen base by its own value, and keeps the Great Kiln fee flat", async () => {
    const bases = (JSON.parse(fs.readFileSync(new URL("items_artifacts.json", DATA_DIR), "utf8")) as { bases: { id: string; base_value: number }[] }).bases;
    const valueOf = (id: string): number => bases.find((b) => b.id === id)!.base_value;
    const ratio = valueOf("an") / valueOf("phi_kiem");
    const venue = { kiln_active: true, kiln_fee_lt: 20 } as NonNullable<RefiningDetailView["venue_quote"]>;
    const need = Math.round((96 - 20) * ratio) + 20;
    assert.ok(need > 96 && need !== Math.round(96 * ratio), "this base must cost more, and scaling the fee must show");
    await mount(kiln({ player_balance: 96, venue_quote: venue }));
    page.change("refining-kiln-base-select", "an");
    page.change("refining-kiln-tier-select", "2");
    await settle(30);
    assert.match(block(), new RegExp(`need ${need} LT`));
  });
});

describe("RC-W4BCL03-07 / -10 forge preview", () => {
  it("counts template rarity as better material, and groups the digits of the balance", async () => {
    const units = new Map([["m1", item("m1", { rarity: 0, template_id: "rare" })]]);
    await mount(createElement(RefiningRecipesTab, {
      mode: "forge", recipes: REFINING.recipes, tierQuotes: [{ ...REFINING.forge_tier_quotes![0]!, v_mat_req: 110 }], playerBalance: 39_127, blueprintScrolls: [], selectedMaterials: ["m1"],
      itemById: units, materialRarityById: new Map([["rare", 3]]), onRemoveMaterial: noop, onFilterChange: noop, customName: "", onCustomNameCommit: noop, busyCmd: false, lang: "en", onRunAction: noopAsync,
    }));
    assert.match(page.text("refining-preview-fee"), /^≥/);
    assert.match(page.text("refining-post-balance"), /^≤ 39[.,]110 LT$/);
  });
});

describe("RC-W4BCL03-09 / -10 talisman draw", () => {
  it("drops the hand-picked catalyst when the pattern changes, and marks an inexact footer price", async () => {
    const sent: Command[] = [];
    const canvas = (selectedPatternId: string) => withFooter(createElement(TalismanDrawCanvas, {
      patterns: [pattern("hoa_cau", "hoa"), pattern("thuy_phu", "thuy")], inventoryItems: [item("fire", { value_lt: 200 })], playerRealmIndex: 1,
      crafter: { ...deriveTalismanCrafterStats(null), skillLevel: 9, stonesLt: 9000 }, selectedPatternId, onSelectPattern: noop, busyCmd: false, lang: "en",
      onRunAction: async (req) => { sent.push(...req.commands); },
    }));
    const tree = await mount(canvas("hoa_cau"));
    page.click("talisman-tier-pill-1");
    page.click("btn-talisman-manual-picker-toggle");
    await until(() => page.find("btn-talisman-catalyst-fire") !== null, "the catalyst picker");
    page.click("btn-talisman-catalyst-fire");
    await settle(30);
    page.click("btn-talisman-inscribe");
    tree.render(canvas("thuy_phu"));
    await settle(30);
    page.click("btn-talisman-inscribe");
    const catalysts = sent.map((c) => (c.kind === "run_turn_verb" ? c.catalyst_id ?? null : "?"));
    assert.deepEqual(catalysts, ["fire", null], "a Fire catalyst would be refused for a Water pattern");

    assert.match(page.text("talisman-preview-mat-floor"), /1[.,]800 \/ 1[.,]055 LT/);
    assert.doesNotMatch(page.text("talisman-t5-footer"), /≈/);
    page.click("talisman-tier-pill-0");
    await settle(30);
    assert.match(page.text("talisman-t5-footer"), /≈/);
  });
});
