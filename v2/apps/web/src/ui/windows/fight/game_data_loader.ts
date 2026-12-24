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
import { createGameClient } from "../../../client/create_client.js";
import type { PortGameClient } from "../../../client/port_protocol.js";
import {
  loadSfxRecipes,
  loadVfxRecipes,
  type VfxRecipesBundle,
} from "../../../render/fight/vfx_recipes_loader.js";

const Y200_FIXTURE_URL = "/fixtures/y200_prestate.json";

/** Real combat/formation/VFX JSON files loaded into `SimHost` via `LoadGameDataFiles`. */
const FIGHT_GAME_DATA_FILES = [
  "combat_engine.json",
  "combat_effects.json",
  "combat_library.json",
  "crafting_diagrams.json",
  "crafting_formations.json",
  "crafting_talismans.json",
  "cultivation_realms.json",
  "character_attributes.json",
  "character_elements.json",
  "character_stat_labels.json",
  "items_sets.json",
  "tribulation_rules.json",
  "tribulation_bosses.json",
  "vfx_recipes.json",
] as const;

export interface FightSessionHandle {
  readonly client: PortGameClient;
  readonly vfxRecipes: VfxRecipesBundle;
  readonly sfxRecipes: SfxRecipes;
  dispose(): Promise<void>;
}

function makeEnvelope(req: WireRequest, locale: Locale = "en"): CommandEnvelope {
  return { kind: req.kind, locale, payloadJson: JSON.stringify(req) };
}

/** Posts a typed `WireRequest` and returns the parsed `WireReply`. */
export async function postFightWire(
  client: PortGameClient,
  req: WireRequest,
  timeoutMs = 30_000,
): Promise<WireReply> {
  const res = await client.post(makeEnvelope(req), { timeoutMs });
  if (!res.ok) {
    throw new Error(res.error.message);
  }
  return JSON.parse(res.payloadJson) as WireReply;
}

/** Fetches the Y200 fixture and real game JSONs into a live `SimHost` WASM worker. */
export async function bootstrapFightSession(
  onStatus?: (msg: string) => void,
): Promise<FightSessionHandle> {
  onStatus?.("Connecting live SimHost...");
  const client = await createGameClient();

  try {
    onStatus?.("Loading Y200 world & combat data...");
    const [y200Res, vfxRecipes, sfxRecipes, dataEntries] = await Promise.all([
      fetch(Y200_FIXTURE_URL),
      loadVfxRecipes(),
      loadSfxRecipes(),
      Promise.all(
        FIGHT_GAME_DATA_FILES.map(async (filename) => {
          const r = await fetch(`/assets/data/${filename}`);
          if (!r.ok) {
            throw new Error(`HTTP ${r.status} loading /assets/data/${filename}`);
          }
          return [filename, await r.text()] as const;
        }),
      ),
    ]);
    if (!y200Res.ok) {
      throw new Error(`HTTP ${y200Res.status} loading ${Y200_FIXTURE_URL}`);
    }
    const y200Text = await y200Res.text();

    onStatus?.("Importing Y200 state into SimHost...");
    const impReply = await postFightWire(
      client,
      { kind: "command", command: { kind: "import_godot_json", json: y200Text }, locale: "en" },
      60_000,
    );
    if (impReply.kind === "error") {
      throw new Error(impReply.error.message);
    }

    onStatus?.("Indexing combat & formation definitions...");
    const filesMap: Record<string, string> = {};
    for (const [name, content] of dataEntries) {
      filesMap[name] = content;
    }
    const dataReply = await postFightWire(
      client,
      {
        kind: "command",
        command: { kind: "load_game_data_files", files: filesMap },
        locale: "en",
      },
      60_000,
    );
    if (dataReply.kind === "error") {
      throw new Error(dataReply.error.message);
    }

    return {
      client,
      vfxRecipes,
      sfxRecipes,
      dispose: () => client.dispose(),
    };
  } catch (err) {
    await client.dispose();
    throw err;
  }
}

/** Runs a live deterministic `sim-combat` practice fight on `SimHost`. */
export async function runPracticeFightLive(
  client: PortGameClient,
  seed: string,
  opponentId: string | null = null,
): Promise<FightPlaybackView> {
  const reply = await postFightWire(client, {
    kind: "command",
    command: { kind: "run_practice_fight", opponent_id: opponentId, seed },
    locale: "en",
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
): Promise<FormationBoardView> {
  const reply = await postFightWire(client, {
    kind: "view",
    view: { kind: "formation_board", person_id: personId, preset_slot: presetSlot },
    locale: "en",
  });
  if (reply.kind !== "formation_board") {
    throw new Error(
      reply.kind === "error" ? reply.error.message : `Unexpected reply kind: ${reply.kind}`,
    );
  }
  return reply;
}
