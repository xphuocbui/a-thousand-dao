/**
 * Pure zero-DOM Escape key router ported verbatim from `src/ui/hud/esc_router.gd`.
 *
 * Verified against all 40,960 rows (2^13 booleans x 5 focus values) in
 * `v2/tests/sim-oracle-tests/fixtures/esc_router_truth.json`.
 */

/** Ordered boolean flag names matching `esc_router_truth.json` bit positions. */
export const ESC_BOOL_KEYS = [
  "in_fight",
  "modal_open",
  "tooltip_first",
  "text_input_active",
  "tooltip_open",
  "confirm_armed",
  "result_card_open",
  "card_blocking",
  "banner",
  "running",
  "z7_open",
  "panel_open",
  "places_open",
] as const;

/** Focus locations evaluated by `routeEsc`. */
export const ESC_FOCUS_VALUES = ["", "tooltip", "panel", "places", "z7"] as const;

/** All 14 possible Escape resolution outcomes. */
export const ESC_OUTCOMES = [
  "banner",
  "card",
  "confirm",
  "exit",
  "menu",
  "modal",
  "panel",
  "places",
  "result_card",
  "settings",
  "stop",
  "text_blur",
  "tooltip",
  "z7",
] as const;

export type EscBoolKey = (typeof ESC_BOOL_KEYS)[number];
export type EscFocus = (typeof ESC_FOCUS_VALUES)[number];
export type EscOutcome = (typeof ESC_OUTCOMES)[number];

/** Complete UI state snapshot inspected when resolving one Escape press. */
export interface EscRouterInput {
  readonly in_fight?: boolean;
  readonly modal_open?: boolean;
  readonly tooltip_first?: boolean;
  readonly text_input_active?: boolean;
  readonly tooltip_open?: boolean;
  readonly confirm_armed?: boolean;
  readonly result_card_open?: boolean;
  readonly card_blocking?: boolean;
  readonly banner?: boolean;
  readonly running?: boolean;
  readonly z7_open?: boolean;
  readonly panel_open?: boolean;
  readonly places_open?: boolean;
  readonly focus?: EscFocus | (string & {});
}

/**
 * Resolves the single highest-priority Escape outcome for the given UI state.
 *
 * When `tooltip_first` is true (RefiningWindow workbench unwind):
 * covering modal -> focused locked tooltip -> text/IME blur -> remaining open tooltip
 * -> armed confirm -> open R6 result card -> exit.
 */
export function routeEsc(input: EscRouterInput): EscOutcome {
  if (input.in_fight) {
    return "settings";
  }
  if (input.modal_open) {
    return "modal";
  }
  const focus = input.focus ?? "";
  if (input.tooltip_first) {
    if (focus === "tooltip") {
      return "tooltip";
    }
    if (input.text_input_active) {
      return "text_blur";
    }
    if (input.tooltip_open) {
      return "tooltip";
    }
    if (input.confirm_armed) {
      return "confirm";
    }
    if (input.result_card_open) {
      return "result_card";
    }
    return "exit";
  }

  if (focus === "tooltip") {
    return "tooltip";
  }
  if (input.text_input_active) {
    return "text_blur";
  }
  if (focus === "panel") {
    return "panel";
  }
  if (focus === "places") {
    return "places";
  }
  if (focus === "z7") {
    return input.card_blocking ? "card" : "z7";
  }

  // Ranked list when focus sits on the map (Z1-Z5 or nothing).
  if (input.banner) {
    return "banner";
  }
  if (input.confirm_armed) {
    return "confirm";
  }
  if (input.tooltip_open) {
    return "tooltip";
  }
  if (input.running) {
    return "stop";
  }
  if (input.z7_open) {
    return input.card_blocking ? "card" : "z7";
  }
  if (input.panel_open) {
    return "panel";
  }
  if (input.places_open) {
    return "places";
  }
  if (input.text_input_active) {
    return "text_blur";
  }
  return "menu";
}
