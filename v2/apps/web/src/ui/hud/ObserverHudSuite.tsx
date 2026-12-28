/**
 * Barrel re-exporting all 4 Observer Mode HUD widgets (`V19` split under `<= 600` LOC):
 * - `ObserverClockBar`
 * - `ObserverSpotlightStrip`
 * - `ObserverWatchlistPopover`
 * - `ObserverWorldPulseDock`
 */

export {
  ObserverClockBar,
  type ObserverClockBarProps,
  type ObserverClockSpeed,
  type ObserverRunSpeed,
} from "./ObserverClockBar.js";

export {
  ObserverSpotlightStrip,
  type ObserverSpotlightStripProps,
  type SpotlightEntry,
} from "./ObserverSpotlightStrip.js";

export {
  ObserverWatchlistPopover,
  type ObserverWatchlistPopoverProps,
  type OneToWatchEntry,
  type WatchlistEntry,
  type WatchlistTabId,
} from "./ObserverWatchlistPopover.js";

export {
  ObserverWorldPulseDock,
  type ObserverWorldPulseDockProps,
  type PulseFeedRow,
} from "./ObserverWorldPulseDock.js";
