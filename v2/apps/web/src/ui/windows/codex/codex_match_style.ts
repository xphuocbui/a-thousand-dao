/** Shared look of search results in every scroll: misses dim, hits get a brass edge, the current hit a frame. */

import type { CSSProperties } from "react";
import type { CodexMatch } from "./codex_search.js";
import type { CodexScrollTarget } from "./CodexVirtualList.js";

export type MatchState = "none" | "miss" | "match" | "active";

/** The running search as one scroll sees it. */
export interface CodexSearchView {
  /** Ids of the matching documents; `null` when nothing is being searched. */
  readonly matchedIds: ReadonlySet<string> | null;
  readonly active: CodexMatch | null;
  readonly scrollTarget: CodexScrollTarget | null;
}

export const NO_SEARCH: CodexSearchView = { matchedIds: null, active: null, scrollTarget: null };

export function matchStateOf(search: CodexSearchView, id: string): MatchState {
  if (search.matchedIds === null) return "none";
  if (search.active?.id === id) return "active";
  return search.matchedIds.has(id) ? "match" : "miss";
}

const HIT_BACKGROUND = "color-mix(in srgb, var(--ttd-brass-bright) 26%, var(--ttd-parchment-card))";

/** Style overrides to spread last on a result card. */
export function matchStyle(state: MatchState): CSSProperties {
  switch (state) {
    case "active":
      return { opacity: 1, backgroundColor: HIT_BACKGROUND, outline: "2px solid var(--ttd-crimson-lacquer)", outlineOffset: -1, boxShadow: "inset 5px 0 0 var(--ttd-crimson-lacquer)" };
    case "match":
      return { opacity: 1, backgroundColor: HIT_BACKGROUND, boxShadow: "inset 5px 0 0 var(--ttd-brass-bright)" };
    case "miss":
      return { opacity: 0.35 };
    case "none":
      return {};
  }
}
