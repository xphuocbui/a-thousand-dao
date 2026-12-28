/**
 * Auxiliary live Fight data hook loading `beasts_detail` & `talisman_detail` for
 * `CompanionsStrip` and pre-populated `PhuBaoFightSlot`/`TalismanSlot` bays
 * without inflating `FightScreen.tsx` past 550 LOC.
 */

import { useEffect, useState } from "react";
import type { BeastsDetailView, TalismanDetailView } from "@ttd/bridge-types";
import type { PortGameClient } from "../../../client/port_protocol.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { postFightWire } from "./game_data_loader.js";

export interface FightAuxData {
  readonly beasts: BeastsDetailView | null;
  readonly talismans: TalismanDetailView | null;
}

/** Fetches player beasts & talismans once the fight session is ready. */
export function useFightAuxData(
  client: PortGameClient | null,
  sessionReady: boolean,
  lang: SupportedUiLocale,
  refreshKey: number,
): FightAuxData {
  const [aux, setAux] = useState<FightAuxData>({ beasts: null, talismans: null });

  useEffect(() => {
    if (!sessionReady || client === null) return undefined;
    let cancelled = false;
    void Promise.all([
      postFightWire(client, { kind: "view", view: { kind: "beasts_detail" }, locale: lang }).catch(() => null),
      postFightWire(client, { kind: "view", view: { kind: "talisman_detail" }, locale: lang }).catch(() => null),
    ]).then(([bRep, tRep]) => {
      if (cancelled) return;
      setAux({
        beasts: bRep !== null && bRep.kind === "beasts_detail" ? bRep : null,
        talismans: tRep !== null && tRep.kind === "talisman_detail" ? tRep : null,
      });
    });
    return () => {
      cancelled = true;
    };
  }, [client, lang, refreshKey, sessionReady]);

  return aux;
}
