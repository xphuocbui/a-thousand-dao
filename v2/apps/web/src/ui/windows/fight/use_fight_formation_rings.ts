/**
 * Lays each fighter's formation on the arena floor: the player's own board, the opponent's live board, or the
 * arts seen in the fight when no board is known (debug showcases, old replays). Storms and beasts lay none.
 */

import { useEffect, type RefObject } from "react";
import type { FightPlaybackView, FormationBoardView } from "@ttd/bridge-types";
import type { PortGameClient } from "../../../client/port_protocol.js";
import type { FightScene } from "../../../render/fight/fight_scene.js";
import type { FormationDiagramData } from "../../../render/fight/living/formation_ring_fx.js";
import {
  buildFormationDiagramData,
  buildObservedFormationDiagramData,
  isBossOrTribulationSide,
} from "./fight_screen_helpers.js";
import { loadFormationDiagramCatalog, type DiagramVisualCatalogEntry } from "./formation_figures.js";
import { fetchFormationBoardLive } from "./game_data_loader.js";

type Side = "A" | "B";
type DiagramCatalog = ReadonlyMap<string, DiagramVisualCatalogEntry>;

/** The floor diagram of `side`; `board` is `null` when the fighter's board is unknown. */
export function resolveSideFormationDiagram(
  side: Side,
  playback: FightPlaybackView,
  board: FormationBoardView | null,
  catalog: DiagramCatalog,
): FormationDiagramData {
  if (isBossOrTribulationSide(playback, side)) return {};
  if (board === null) return buildObservedFormationDiagramData(playback, side);
  return buildFormationDiagramData(board, catalog.get(board.active_diagram_id ?? ""));
}

export interface FormationRingSources {
  readonly fetchBoard: (personId: string) => Promise<FormationBoardView>;
  readonly loadCatalog: () => Promise<DiagramCatalog>;
}

/**
 * Clears `side`'s ring, then lays its diagram once the board and catalog arrive. The returned function cancels
 * it, so a slow reply for one duel never lands on the next. `ownBoard` skips the request.
 */
export function laySideFormationRing(
  side: Side,
  playback: FightPlaybackView | null,
  ownBoard: FormationBoardView | null,
  sources: FormationRingSources,
  setDiagram: (diagram: FormationDiagramData) => void,
): () => void {
  let cancelled = false;
  setDiagram({});
  if (playback !== null && !isBossOrTribulationSide(playback, side)) {
    const personId = (side === "A" ? playback.side_a : playback.side_b).person_id?.trim() ?? "";
    const loadBoard = async (): Promise<FormationBoardView | null> => {
      if (ownBoard !== null || personId.length === 0) return ownBoard;
      const board = await sources.fetchBoard(personId).catch(() => null);
      // `SimHost` answers an unknown id with the player's own board.
      return board?.person_id === personId ? board : null;
    };
    void Promise.all([loadBoard(), sources.loadCatalog()]).then(([board, catalog]) => {
      if (!cancelled) setDiagram(resolveSideFormationDiagram(side, playback, board, catalog));
    });
  }
  return () => { cancelled = true; };
}

/** Keeps both floor rings in step with `playback`. `playerBoard` is Side A's board when Side A is the player. */
export function useFightFormationRings(
  sceneRef: RefObject<FightScene | null>,
  client: PortGameClient | null,
  sessionReady: boolean,
  playback: FightPlaybackView | null,
  playerBoard: FormationBoardView | null,
): void {
  const liveClient = sessionReady ? client : null;
  useEffect(
    () => laySideFormationRing("A", playback, playerBoard, liveSources(liveClient), (d) => sceneRef.current?.setFormationDiagram("A", d)),
    [liveClient, playback, playerBoard, sceneRef],
  );
  useEffect(
    () => laySideFormationRing("B", playback, null, liveSources(liveClient), (d) => sceneRef.current?.setFormationDiagram("B", d)),
    [liveClient, playback, sceneRef],
  );
}

function liveSources(client: PortGameClient | null): FormationRingSources {
  return {
    fetchBoard: (personId) => client === null
      ? Promise.reject(new Error("Fight session is not ready."))
      : fetchFormationBoardLive(client, "default", personId),
    loadCatalog: loadFormationDiagramCatalog,
  };
}
