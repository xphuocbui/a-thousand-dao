/**
 * Auto-registered WindowRegistry route for Fight P4a & Formation Board.
 *
 * No colliding global single-letter hotkey; Fight playback uses scoped shortcuts
 * (`Space`, `1/2/3/4`) only while mounted and not typing into an input field.
 */

import type { WindowRouteMeta } from "../../shell/window_registry.js";
import { FightScreen } from "./FightScreen.js";

export const route: WindowRouteMeta = {
  kind: "fight",
  surface: "full_screen",
  titleKey: "ui.window.fight",
  defaultWidthShare: 1.0,
};

export default FightScreen;
