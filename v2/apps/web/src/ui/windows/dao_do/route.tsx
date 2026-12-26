/**
 * Auto-discovered `WindowRouteModule` registering the full-screen Dao Do window (`hotkey: "d"`).
 */

import type { WindowRouteMeta } from "../../shell/window_registry.js";
import { DaoDoScreen } from "./DaoDoScreen.js";

export const route: WindowRouteMeta = {
  kind: "dao_do",
  surface: "full_screen",
  hotkey: "d",
  titleKey: "ui.dao_do.title",
};

export default DaoDoScreen;
