/**
 * Reusable rich Rosewood tooltip trigger hook and pure prop factory (`W21-02-03`).
 *
 * Binds pointer hover, keyboard focus, and `Q`/`F2` immediate inspection to the
 * shared `WindowTooltipPortal` `TooltipChain` while unconditionally suppressing
 * unstyled native OS `title=` boxes (`title: undefined`). Also exports global
 * BG3 item hover card trigger helpers (`createItemCardTooltipTriggerProps` /
 * `useItemCardTooltipTrigger`) for Inventory, Market, Auction, Barter, and Character.
 */

import type { FocusEvent, KeyboardEvent, MouseEvent } from "react";
import type { ItemCardDto, TooltipView } from "@ttd/bridge-types";
import { isImeComposingEvent } from "../input/input_guards.js";
import { getCachedPersistedSettings } from "../settings/settings_helpers.js";
import type { UiLang } from "../components/panel_styles.js";
import {
  hoverWindowTooltip,
  leaveWindowTooltip,
  openWindowTooltipImmediate,
  useActiveWindowTooltipRootKey,
} from "../components/WindowTooltipPortal.js";
import { isTooltipFocusRestoring } from "./tooltip_chain.js";
import {
  buildItemCardTooltip,
  clearTooltipItemCardRegistry,
  registerTooltipItemCard,
  registerTooltipItemCards,
  resolveTooltipItemCard,
  syncTooltipItemCardEpoch,
  type ItemCardTooltipView,
  type TooltipItemCardPayload,
} from "./tooltip_item_card.js";

export {
  buildItemCardTooltip,
  clearTooltipItemCardRegistry,
  registerTooltipItemCard,
  registerTooltipItemCards,
  resolveTooltipItemCard,
  syncTooltipItemCardEpoch,
  type ItemCardTooltipView,
  type TooltipItemCardPayload,
};

export type TooltipTriggerPlacement = "bottom-left" | "top-left" | "right";

export interface UseTooltipTriggerOptions {
  /** Backend entity key (`"item:i1"`, `"v12"`, `"s1"`) or unique synthetic UI key (`"ui:turn:speed"`). */
  readonly entityKey: string;
  /** Optional immediate/inline `TooltipView` payload (shown right away without waiting on backend RPC). */
  readonly inlineFallback?: TooltipView | undefined;
  /** Disables hover, focus, and keyboard tooltip triggers when `true`. */
  readonly disabled?: boolean | undefined;
  /** Anchor corner relative to the trigger element bounding rect (default `"bottom-left"`). */
  readonly placement?: TooltipTriggerPlacement | undefined;
  /** Trigger hover preview on keyboard focus as well as pointer hover (default `true`). */
  readonly openOnFocus?: boolean | undefined;
  /** Enable immediate locked tooltip open via `Q` / `F2` while focused (default `true`). */
  readonly enableKeyboard?: boolean | undefined;
}

export interface UseItemCardTooltipOptions extends Omit<TooltipItemCardPayload, "item" | "lang"> {
  readonly item: ItemCardDto;
  readonly lang?: UiLang;
  readonly disabled?: boolean;
  readonly placement?: TooltipTriggerPlacement;
  readonly openOnFocus?: boolean;
  readonly enableKeyboard?: boolean;
}

export interface TooltipTriggerProps<T extends HTMLElement = HTMLElement> {
  readonly onMouseEnter: (ev: MouseEvent<T>) => void;
  readonly onMouseLeave: (ev: MouseEvent<T>) => void;
  readonly onFocus: (ev: FocusEvent<T>) => void;
  readonly onBlur: (ev: FocusEvent<T>) => void;
  readonly onKeyDown: (ev: KeyboardEvent<T>) => void;
  readonly "aria-describedby": string | undefined;
  readonly title: undefined;
}

/** Builds a compact inline `TooltipView` for synthetic HUD/button/refusal tooltips. */
export function buildInlineTooltip(
  key: string,
  title: string,
  bodyMarkup: string,
  subtitle: string | null = null,
  wikiSlug: string | null = null,
): TooltipView {
  return {
    key,
    title,
    subtitle,
    body_markup: bodyMarkup,
    breakdown: null,
    wiki_slug: wikiSlug,
  };
}

function resolveTriggerAnchor(
  el: HTMLElement,
  placement: TooltipTriggerPlacement,
): { readonly x: number; readonly y: number } {
  const rect = el.getBoundingClientRect();
  if (placement === "top-left") return { x: rect.left, y: rect.top };
  if (placement === "right") return { x: rect.right, y: rect.top };
  return { x: rect.left, y: rect.bottom };
}

/**
 * Pure non-hook prop factory for `.map()` lists or helper elements that cannot call
 * a React hook per item. Always sets `title: undefined` to prevent OS tooltips.
 */
export function createTooltipTriggerProps<T extends HTMLElement = HTMLElement>(
  options: UseTooltipTriggerOptions,
  activeRootKey: string | null = null,
): TooltipTriggerProps<T> {
  const cleanKey = options.entityKey.trim();
  const isDisabled = options.disabled === true || cleanKey.length === 0;
  const placement: TooltipTriggerPlacement = options.placement ?? "bottom-left";
  const openOnFocus = options.openOnFocus !== false;
  const enableKeyboard = options.enableKeyboard !== false;

  return {
    onMouseEnter: (ev) => {
      if (isDisabled) return;
      const { x, y } = resolveTriggerAnchor(ev.currentTarget, placement);
      hoverWindowTooltip(cleanKey, x, y, options.inlineFallback, ev.currentTarget);
    },
    onMouseLeave: (ev) => {
      if (isDisabled) return;
      leaveWindowTooltip(ev);
    },
    onFocus: (ev) => {
      if (isDisabled || !openOnFocus || isTooltipFocusRestoring()) return;
      const { x, y } = resolveTriggerAnchor(ev.currentTarget, placement);
      hoverWindowTooltip(cleanKey, x, y, options.inlineFallback, ev.currentTarget);
    },
    onBlur: () => {
      if (isDisabled) return;
      leaveWindowTooltip();
    },
    onKeyDown: (ev) => {
      if (isDisabled || !enableKeyboard || isImeComposingEvent(ev.nativeEvent)) return;
      const allowQ = getCachedPersistedSettings().letter_hotkeys !== false;
      const wantsTip = ev.key === "F2" || ((ev.key === "q" || ev.key === "Q") && allowQ);
      if (!wantsTip) return;
      ev.preventDefault();
      ev.stopPropagation();
      const { x, y } = resolveTriggerAnchor(ev.currentTarget, placement);
      openWindowTooltipImmediate(cleanKey, x, y, options.inlineFallback, ev.currentTarget);
    },
    "aria-describedby":
      !isDisabled && activeRootKey === cleanKey ? "ttd-win-tooltip-card-0" : undefined,
    title: undefined,
  };
}

/** Pure non-hook prop factory attaching a full BG3 `ItemCardView` hover card (+ equipped comparison). */
export function createItemCardTooltipTriggerProps<T extends HTMLElement = HTMLElement>(
  options: UseItemCardTooltipOptions,
  activeRootKey: string | null = null,
): TooltipTriggerProps<T> {
  const { item, lang = "en", disabled, placement = "right", openOnFocus, enableKeyboard, ...cardOpts } = options;
  const tipView = buildItemCardTooltip(item, lang, cardOpts);
  return createTooltipTriggerProps<T>(
    {
      entityKey: tipView.key,
      inlineFallback: tipView,
      disabled,
      placement,
      openOnFocus,
      enableKeyboard,
    },
    activeRootKey,
  );
}

/**
 * React hook returning spreadable hover, focus, `Q`/`F2`, and `aria-describedby` props
 * backed by the shared `WindowTooltipPortal` `TooltipChain`.
 */
export function useTooltipTrigger<T extends HTMLElement = HTMLElement>(
  options: UseTooltipTriggerOptions,
): TooltipTriggerProps<T> {
  const activeRootKey = useActiveWindowTooltipRootKey();
  return createTooltipTriggerProps<T>(options, activeRootKey);
}

/** React hook attaching a global BG3 `ItemCardView` hover card (+ equipped comparison) to any item row/tile. */
export function useItemCardTooltipTrigger<T extends HTMLElement = HTMLElement>(
  options: UseItemCardTooltipOptions,
): TooltipTriggerProps<T> {
  const activeRootKey = useActiveWindowTooltipRootKey();
  return createItemCardTooltipTriggerProps<T>(options, activeRootKey);
}
