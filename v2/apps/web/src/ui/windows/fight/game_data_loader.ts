/**
 * Live Y200 `SimHost` session loader for Fight P4a and Formation Board.
 *
 * Strictly zero mocks: spawns a real `WasmWorkerGameClient` (or Electron port),
 * imports `/fixtures/y200_prestate.json`, loads the real combat/formation/VFX JSON files
 * via `Command::LoadGameDataFiles`, and loads `vfx_recipes.json` + `sfx_recipes.json`.
 */

import type {
  CommandEnvelope,
  FightPlaybackView,
  FormationBoardView,
  Locale,
  WireReply,
  WireRequest,
} from "@ttd/bridge-types";
import type { SfxRecipes } from "../../../audio/audio_types.js";
import type { PortGameClient, SimErrorWithDomain } from "../../../client/port_protocol.js";
import { commandRevisionScope } from "../../../client/use_view_revisions.js";
import {
  loadSfxRecipes,
  loadVfxRecipes,
  type VfxRecipesBundle,
} from "../../../render/fight/vfx_recipes_loader.js";
import {
  borrowSharedClient,
  ensureSharedGameDataLoaded,
  ensureSharedWorldLoaded,
  notifySharedRevision,
  waitForSharedClient,
} from "../../hud/use_world_session.js";
import { activeFightLocale } from "./fight_playback_helpers.js";
import { PRACTICE_PRESET_ORDER, buildPracticeFightCommand, type FightPrepLaunch } from "./fight_prep_launch.js";

export interface FightSessionHandle {
  readonly client: PortGameClient;
  readonly vfxRecipes: VfxRecipesBundle;
  readonly sfxRecipes: SfxRecipes;
  dispose(): Promise<void>;
}

function makeEnvelope(req: WireRequest, locale: Locale = activeFightLocale()): CommandEnvelope {
  return { kind: req.kind, locale, payloadJson: JSON.stringify(req) };
}

/** Posts a typed `WireRequest` and returns the parsed `WireReply`; a transport failure throws with its `errorCode`. */
export async function postFightWire(
  client: PortGameClient,
  req: WireRequest,
  timeoutMs = 30_000,
): Promise<WireReply> {
  const loc = req.locale === "vi" || req.locale === "zh_CN" || req.locale === "en_PSEUDO" || req.locale === "en"
    ? req.locale
    : activeFightLocale();
  const res = await client.post(makeEnvelope(req, loc), { timeoutMs });
  if (!res.ok) {
    const error: SimErrorWithDomain = res.error;
    throw Object.assign(new Error(error.message), { errorCode: error.domainCode ?? error.code });
  }
  const reply = JSON.parse(res.payloadJson) as WireReply;
  if (req.kind === "command" && reply.kind !== "error" && reply.kind !== "sim_fault") {
    notifySharedRevision(commandRevisionScope(req.command.kind));
  }
  return reply;
}

/** Connects Fight P4a to the single shared `SimHost` session (zero duplicate Worker spawns). */
export async function bootstrapFightSession(
  onStatus?: (msg: string) => void,
): Promise<FightSessionHandle> {
  onStatus?.("Connecting shared SimHost session...");
  const rawClient = await waitForSharedClient();
  const client = borrowSharedClient(rawClient);

  onStatus?.("Loading combat & VFX definitions...");
  const [vfxRecipes, sfxRecipes] = await Promise.all([
    loadVfxRecipes(),
    loadSfxRecipes(),
    ensureSharedGameDataLoaded(onStatus),
  ]);

  onStatus?.("Ensuring live Y200 world state...");
  await ensureSharedWorldLoaded(onStatus);

  return {
    client,
    vfxRecipes,
    sfxRecipes,
    dispose: () => Promise.resolve(),
  };
}

/** Queries an existing stored fight playback (or latest duel/replay when `fightId` is `null`). */
export async function fetchFightPlaybackLive(
  client: PortGameClient,
  fightId: string | null = null,
  locale: Locale = activeFightLocale(),
): Promise<FightPlaybackView> {
  const reply = await postFightWire(client, {
    kind: "view",
    view: { kind: "fight_playback", fight_id: fightId },
    locale,
  });
  if (reply.kind !== "fight_playback") {
    throw new Error(
      reply.kind === "error" ? reply.error.message : `Unexpected reply kind: ${reply.kind}`,
    );
  }
  return reply;
}

/** Runs a live deterministic `sim-combat` practice fight on `SimHost`, under the prep overlay's rules when given. */
export async function runPracticeFightLive(
  client: PortGameClient,
  seed: string,
  opponentId: string | null = null,
  launch: FightPrepLaunch | null = null,
  locale: Locale = activeFightLocale(),
): Promise<FightPlaybackView> {
  const reply = await postFightWire(client, {
    kind: "command",
    command: buildPracticeFightCommand(seed, opponentId, launch),
    locale,
  });
  if (reply.kind !== "fight_playback") {
    throw new Error(
      reply.kind === "error" ? reply.error.message : `Unexpected reply kind: ${reply.kind}`,
    );
  }
  return reply;
}

/** Queries the live `FormationBoardView` for a preset slot (`default`, `foreseen`, `ambush`). */
export async function fetchFormationBoardLive(
  client: PortGameClient,
  presetSlot: string,
  personId: string | null = null,
  locale: Locale = activeFightLocale(),
): Promise<FormationBoardView> {
  const reply = await postFightWire(client, {
    kind: "view",
    view: { kind: "formation_board", person_id: personId, preset_slot: presetSlot },
    locale,
  });
  if (reply.kind !== "formation_board") {
    throw new Error(
      reply.kind === "error" ? reply.error.message : `Unexpected reply kind: ${reply.kind}`,
    );
  }
  return reply;
}

/** Fetches the formation a practice duel really laid: the first preset in host order that lays a diagram. */
export async function fetchPracticeFormationLive(client: PortGameClient): Promise<FormationBoardView> {
  let board: FormationBoardView | null = null;
  for (const slot of PRACTICE_PRESET_ORDER) {
    board = await fetchFormationBoardLive(client, slot);
    if (board.is_plain_row !== true && board.active_diagram_id) break;
  }
  return board ?? fetchFormationBoardLive(client, "default");
}
