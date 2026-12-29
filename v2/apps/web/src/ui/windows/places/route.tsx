/**
 * Auto-registered `places` side panel: the Places Atlas inside the standard WindowHost
 * drawer (carved frame, Back/Forward history, Esc unwind). The host owns the header and
 * close button; the body remembers its own browse state across navigation.
 */

import { useState } from "react";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import { uiText, useResolvedSubject, useWindowLocale } from "../../components/index.js";
import { PlacesAtlasBody } from "../../overlays/PlacesPanelOverlay.js";
import { normalizePlaceSubject } from "../../overlays/places_view_state.js";

export const route: WindowRouteMeta = {
  kind: "places",
  surface: "panel",
  hotkey: "p",
};

/** WindowHost pushes the next window itself, so the atlas has nothing to dismiss first. */
function keepHosted(): void {}

export default function PlacesWindow({ subject }: WindowRouteProps) {
  const resolved = normalizePlaceSubject(useResolvedSubject("places", subject));
  const lang = useWindowLocale();
  const [count, setCount] = useState<number | null>(null);
  useWindowDynamicTitle("places", count !== null ? `${uiText(lang, "Places", "Địa Điểm", "地点")} (${count})` : null);
  return <PlacesAtlasBody subject={resolved} onClose={keepHosted} onCountChange={setCount} />;
}
