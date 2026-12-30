/**
 * T-066 (`RC-W4BCL03-01`): nothing armed, opened, typed or reported on one sect may survive into the next one.
 *
 * `SectPanel` runs for real on a fake DOM. Each test first visits both sects, so the switch under test is served
 * from the view cache in one render, with no loading gap that would unmount the children and hide the leak.
 */

import assert from "node:assert/strict";
import { afterEach, beforeEach, describe, it } from "node:test";
import type { Command, CommandEnvelope, Reply, SectView, SectWarDto, ViewReq, WireReply, WireRequest } from "@ttd/bridge-types";
import "./helpers/tsx_hooks.mjs";
import type { PortGameClient } from "../src/client/port_protocol.js";
import type { MountedTree } from "./helpers/fake_dom.js";

const { installFakeDom, mountTree, page, settle, until } = await import("./helpers/fake_dom.js");
installFakeDom();
globalThis.fetch = async () => new Response(null, { status: 404 });
const { createElement } = await import("react");
const runtime = await import("../src/ui/components/window_runtime.js");
const { default: SectPanel } = await import("../src/ui/windows/sect/route.js");
const { SectDiplomacyTab } = await import("../src/ui/windows/sect/SectActionDialogs.js");

const NAMES: Readonly<Record<string, string>> = { s1: "Sect One", s2: "Sect Two", s3: "Sect Three", s4: "Sect Four" };
const relation = (n: number): SectWarDto =>
  ({ sect_id: `r${n}`, sect_name: `Rival ${n}`, status: "neutral", relation_score: 0, is_vassal: false, sect_key: `k${n}`, sect_kind: "minor" });

function sect(id: string, over: Partial<SectView> = {}): SectView {
  return {
    sect_id: id, key: `key_${id}`, name: NAMES[id] ?? id, sect_kind: "great", status: "active", alignment: "chinh_dao", leader_id: "p10",
    leader_name: "Chân Quân", hq_place_id: "l1", treasury_lt: 85_000, gross_income_lt: 4200, member_count: 1, capacity: 1000, hegemony_rank: 2,
    diplomacy: Array.from({ length: 50 }, (_, i) => relation(i)), members: [], works: [], levers: [], player_is_member: false, treasury_shop: [],
    player_expelled: false, player_standing: 50, pinnable_wonders: [], access_status: "open", leader_realm_index: 3, leader_rating: 900,
    join_eligibility: { can_join: true, at_seat_or_hall: true, sect_active: true, realm_ok: true, standing_ok: true, root_ok: true, recruit_line: -10, reasons: [] },
    ...over,
  };
}

/** Host double: one player at `l1`, any number of sects, every command recorded. */
class FakeHost implements PortGameClient {
  readonly transport = "electron" as const;
  readonly isDisposed = false;
  readonly commands: Command[] = [];
  readonly sects = new Map<string, SectView>();
  playerSect: string | null = null;
  /** What `sect_detail(null)` returns: the player's sect, else the first sect in the store. */
  defaultSect = "s1";
  onCommand: (command: Command) => WireReply = () => ({ kind: "action_ack", action: "x", message: "ok", state_hash: "1", audio_cues: [] });
  private revision = 0;

  async post(envelope: CommandEnvelope): Promise<Reply> {
    const req = JSON.parse(envelope.payloadJson ?? "null") as WireRequest;
    let payload: unknown;
    if (req.kind === "command") {
      this.commands.push(req.command);
      payload = this.onCommand(req.command);
    } else {
      payload = { kind: req.view.kind, ...this.view(req.view) };
    }
    return { revision: ++this.revision, ok: true, payloadJson: JSON.stringify(payload), simHash: "0", rngState: "0" };
  }
  step(): Promise<never> { return Promise.reject(new Error("unused")); }
  cancel(): Promise<never> { return Promise.reject(new Error("unused")); }
  async dispose(): Promise<void> {}

  private view(view: ViewReq): object {
    if (view.kind === "sect_detail") return this.sects.get(view.sect_id ?? this.defaultSect)!;
    if (view.kind === "character_detail") {
      return {
        person_id: "p1", name: "Tester", realm_index: 3, location_id: "l1", balance_lt: 9000, combat_rating: 900, stats: [], known_manuals: [],
        sect_id: this.playerSect, sect_name: this.playerSect === null ? null : NAMES[this.playerSect], sect_rank: null, sect_rank_id: "truong_lao",
      };
    }
    return { great_powers: [], eras: [], arcs: [] };
  }
}

let host: FakeHost;
let tree: MountedTree | null = null;
const consoleErrors: string[] = [];
const realConsoleError = console.error;

beforeEach(() => {
  consoleErrors.length = 0;
  console.error = (...args: unknown[]) => { consoleErrors.push(args.map(String).join(" ")); };
  host = new FakeHost();
  for (const id of Object.keys(NAMES)) host.sects.set(id, sect(id));
  runtime.bindSharedSession({ ensureClient: async () => host, bumpRevision: (scope) => runtime.notifyWindowRuntimeRevision(scope) });
});
afterEach(async () => {
  tree?.unmount();
  tree = null;
  await settle(10);
  runtime.resetWindowRuntimeState();
  console.error = realConsoleError;
  assert.deepEqual(consoleErrors.filter((e) => e.includes("same key")), [], "sibling keys must stay distinct");
});

const panel = (subject: string) => createElement(SectPanel, { subject, section: "", locked: false });
/** Shows a sect and waits until its own data, and the player's, are on screen. */
async function visit(subject: string): Promise<void> {
  if (tree === null) tree = await mountTree(panel(subject));
  else tree.render(panel(subject));
  await until(() => page.text("sect-name").includes(NAMES[subject]!), `${subject} on screen`);
  await settle(30);
}
/** Leaves both sects in the view cache and `first` on screen. */
async function warm(first: string, second: string): Promise<void> {
  await visit(first);
  await visit(second);
  await visit(first);
}
const shown = (testId: string): boolean => page.find(testId) !== null;

describe("RC-W4BCL03-01 switching sects resets every per-sect state", () => {
  it("a1: closes the join confirm", async () => {
    await warm("s1", "s2");
    page.click("btn-sect-join");
    await until(() => shown("sect-join-confirm-row"), "the join confirm");
    await visit("s2");
    assert.equal(shown("sect-join-confirm-row"), false, "a confirm opened on s1 must not ask to join s2");
  });

  it("a2: drops the old sect's command notice", async () => {
    await warm("s2", "s1");
    host.onCommand = () => ({ kind: "error", error: { code: "invalid_input", message: "Sect Two says no." } }) as WireReply;
    page.click("btn-sect-join");
    await until(() => shown("btn-sect-join-confirm"), "the join confirm");
    page.click("btn-sect-join-confirm");
    await until(() => shown("sect-command-status"), "the refusal");
    assert.deepEqual(host.commands, [{ kind: "join_sect", sect_id: "s2" }]);
    await visit("s1");
    assert.equal(shown("sect-command-status"), false, "s2's refusal must not hang over s1");
  });

  it("b: does not reopen the leave dialog after a round trip", async () => {
    host.playerSect = "s1";
    host.sects.set("s1", sect("s1", { player_is_member: true }));
    await warm("s1", "s2");
    page.click("btn-sect-leave");
    await until(() => shown("sect-leave-confirm-dialog"), "the leave dialog");
    await visit("s2");
    await visit("s1");
    assert.equal(shown("sect-leave-confirm-dialog"), false);
  });

  it("c: keeps the notice of a one-click seat join, although it changes which sect is shown", async () => {
    for (const id of ["s1", "s2"]) host.sects.set(id, sect(id, { seated_at_player_loc_sect_id: "s2", seated_at_player_loc_sect_name: "Sect Two" }));
    host.onCommand = () => {
      host.playerSect = "s2";
      host.defaultSect = "s2";
      host.sects.set("s2", sect("s2", { player_is_member: true }));
      return { kind: "action_ack", action: "join_sect", message: "Joined Sect Two", state_hash: "2", audio_cues: [] };
    };
    tree = await mountTree(panel(""));
    await until(() => shown("btn-sect-seat-join"), "the seat join button");
    page.click("btn-sect-seat-join");
    await until(() => shown("sect-your-place-section"), "the member view");
    await settle(40);
    assert.match(page.text("sect-command-status"), /Joined Sect Two/);
  });

  it("d1: disarms a political action", async () => {
    const elder = sect("s1", { player_is_member: true });
    const expelled = sect("s2", { player_expelled: true });
    const runs: unknown[] = [];
    const tab = (data: SectView) => createElement(SectDiplomacyTab, {
      data, playerPersonId: "p1", playerRealmIndex: 3, playerCombatRating: 900, playerRankId: "truong_lao", playerStanding: 80, playerContrib: 2000, atHeadOrHq: true,
      canDiplomacy: true, canLeadSect: true, busy: false, locked: false, lang: "en", onRunAction: async (fn) => { runs.push(fn); },
    });
    tree = await mountTree(tab(elder));
    await until(() => shown("btn-sect-challenge-head"), "the challenge button");
    await settle(30);
    page.click("btn-sect-challenge-head");
    await until(() => shown("sect-politic-confirm-bar"), "the armed challenge");
    tree.render(tab(expelled));
    await settle(30);
    assert.equal(shown("btn-sect-atone-expulsion"), true, "the expelled sect is on screen");
    assert.equal(shown("sect-politic-confirm-bar"), false, "the challenge would be sent for s2");
    assert.equal(runs.length, 0);
  });

  it("d2: folds the neutral relations again", async () => {
    await visit("s2");
    page.click("sect-tab-diplomacy");
    await until(() => shown("btn-sect-diplomacy-toggle"), "the neutral toggle");
    await warm("s2", "s3");
    page.click("btn-sect-diplomacy-toggle");
    const expanded = (): string | null | undefined => page.find("btn-sect-diplomacy-toggle")?.getAttribute("aria-expanded");
    await until(() => expanded() === "true", "the full list");
    await visit("s3");
    assert.equal(expanded(), "false");
  });

  it("e1: disarms the atonement payment", async () => {
    for (const id of ["s3", "s4"]) host.sects.set(id, sect(id, { player_expelled: true }));
    await warm("s3", "s4");
    page.click("btn-sect-enforcement-atone");
    await until(() => shown("sect-atone-confirm-row"), "the atonement confirm");
    await visit("s4");
    assert.equal(shown("btn-sect-enforcement-atone"), true, "s4 offers atonement of its own");
    assert.equal(shown("sect-atone-confirm-row"), false, "the payment would go to s4");
    assert.deepEqual(host.commands, []);
  });

  it("e2: disarms the starter companion claim", async () => {
    for (const id of ["s1", "s2"]) host.sects.set(id, sect(id, { player_is_member: true }));
    await visit("s1");
    page.click("sect-tab-works");
    await warm("s1", "s2");
    page.click("btn-sect-buy-starter-companion");
    await until(() => shown("sect-beast-claim-confirm"), "the claim confirm");
    await visit("s2");
    assert.equal(shown("btn-sect-buy-starter-companion"), true);
    assert.equal(shown("sect-beast-claim-confirm"), false, "the claim would be bought from s2");
    assert.deepEqual(host.commands, []);
  });
});
