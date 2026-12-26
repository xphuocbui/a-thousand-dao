/**
 * Extracted TooltipChain + async wiki-tooltip resolution helper for `DaoDoScreen.tsx`.
 * Keeps `DaoDoScreen.tsx` comfortably under the 600 LOC ceiling.
 */

import type { MutableRefObject } from "react";
import type { TooltipView } from "@ttd/bridge-types";
import { fetchWindowTooltip, getCachedWindowTooltip } from "../../components/window_runtime.js";
import type { TooltipChain } from "../../tooltip/tooltip_chain.js";

/** Creates pointer/word/click handlers wired to a live `TooltipChain<TooltipView>`. */
export function createDaoTooltipHandlers(
  chainRef: MutableRefObject<TooltipChain<TooltipView>>,
  onVersion: (nextVersion: number) => void,
  onOpenWiki: (slug: string) => void,
): {
  readonly onPointerLevelChange: (level: number, word: string) => void;
  readonly onPressWord: (level: number, key: string, keyboard: boolean) => void;
  readonly onLevelClick: (level: number, button: number) => void;
} {
  const resolveOrFetch = (key: string): TooltipView | null => {
    const cached = getCachedWindowTooltip(key);
    if (cached !== null) return cached;
    void fetchWindowTooltip(key).then((loaded) => {
      if (loaded === null) return;
      if (chainRef.current.updateLevelContent(key, loaded)) {
        onVersion(chainRef.current.version);
      }
    });
    return {
      key,
      title: key,
      subtitle: "Loading...",
      body_markup: "",
      breakdown: null,
      wiki_slug: key,
    };
  };

  return {
    onPointerLevelChange: (level: number, word: string) => {
      const chain = chainRef.current;
      chain.resolve = resolveOrFetch;
      chain.advance(0, { level, word });
      onVersion(chain.version);
    },
    onPressWord: (level: number, key: string, keyboard: boolean) => {
      const chain = chainRef.current;
      chain.resolve = resolveOrFetch;
      const outcome = chain.pressWord(level, key, keyboard);
      if (outcome === "wiki") {
        onOpenWiki(key);
      }
      onVersion(chain.version);
    },
    onLevelClick: (level: number, button: number) => {
      const chain = chainRef.current;
      chain.click(button, { level }, false);
      onVersion(chain.version);
    },
  };
}
