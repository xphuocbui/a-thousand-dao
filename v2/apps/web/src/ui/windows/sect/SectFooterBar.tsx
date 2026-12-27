/**
 * Pinned bottom quick-links bar for the Sect window (`V11`, `IC-W20-04`).
 *
 * Portals carved rosewood `Character ›` and `Places ›` buttons into the non-scrolling
 * `#ttd-window-footer-slot` via `<WindowHostFooter>` matching v1 `game_window.gd:153-155`.
 *
 * Strictly zero raw `#hex` literals — uses CSS classes from `panel_v1_clone.css`.
 */

import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import { navigateToWindow, type UiLang } from "../../components/index.js";
import { trSect } from "./sect_helpers.js";

export interface SectFooterBarProps {
  readonly placesTargetId: string;
  readonly lang: UiLang;
}

/** Pinned Sect footer portaled outside the scroll body via `<WindowHostFooter>`. */
export function SectFooterBar({ placesTargetId, lang }: SectFooterBarProps) {
  return (
    <WindowHostFooter>
      <div
        data-testid="sect-pinned-footer"
        style={{ display: "flex", alignItems: "center", gap: 8, width: "100%" }}
      >
        <button
          type="button"
          className="ttd-v1-footer-btn"
          data-testid="btn-sect-footer-character"
          onClick={() => navigateToWindow("character")}
        >
          <img src="/assets/icons/ui/win_character.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
          {trSect(lang, "Character  ›", "Nhân Vật  ›", "人物  ›")}
        </button>
        <button
          type="button"
          className="ttd-v1-footer-btn"
          data-testid="btn-sect-footer-places"
          onClick={() => navigateToWindow("places", placesTargetId)}
        >
          <img src="/assets/icons/ui/win_places.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
          {trSect(lang, "Places  ›", "Địa Danh  ›", "地点  ›")}
        </button>
      </div>
    </WindowHostFooter>
  );
}
