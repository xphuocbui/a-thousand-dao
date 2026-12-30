/**
 * O(1) reactive store tracking `document.documentElement[data-colorblind]`.
 *
 * Uses a single shared module-level `MutationObserver` scoped strictly to
 * `document.documentElement` with `attributeFilter: ["data-colorblind"]` (no `subtree: true`,
 * no per-render `document.querySelector()` scan) and disconnects automatically when
 * subscriber count drops to zero.
 */

import { useSyncExternalStore } from "react";

type ColorblindListener = () => void;

const colorblindListeners = new Set<ColorblindListener>();
let colorblindObserver: MutationObserver | null = null;
let lastNotifiedValue = false;

function readRootColorblind(): boolean {
  if (typeof document === "undefined" || document.documentElement === null) {
    return false;
  }
  return document.documentElement.getAttribute("data-colorblind") === "true";
}

function handleColorblindMutations(records: readonly MutationRecord[]): void {
  let touched = records.length === 0;
  for (const record of records) {
    if (record.type === "attributes" && record.attributeName === "data-colorblind") {
      touched = true;
      break;
    }
  }
  if (!touched) return;
  const next = readRootColorblind();
  if (next === lastNotifiedValue) return;
  lastNotifiedValue = next;
  for (const listener of [...colorblindListeners]) {
    listener();
  }
}

function attachColorblindObserver(): void {
  if (
    colorblindObserver !== null ||
    typeof document === "undefined" ||
    document.documentElement === null ||
    typeof MutationObserver === "undefined"
  ) {
    return;
  }
  lastNotifiedValue = readRootColorblind();
  colorblindObserver = new MutationObserver(handleColorblindMutations);
  colorblindObserver.observe(document.documentElement, {
    attributes: true,
    attributeFilter: ["data-colorblind"],
  });
}

function detachColorblindObserver(): void {
  if (colorblindObserver !== null) {
    colorblindObserver.disconnect();
    colorblindObserver = null;
  }
}

/** Reads whether colourblind mode is currently active on `document.documentElement` in O(1). */
export function isDocumentColorblind(): boolean {
  return readRootColorblind();
}

/** Subscribes a listener to `document.documentElement[data-colorblind]` via the singleton observer. */
export function subscribeDocumentColorblind(listener: ColorblindListener): () => void {
  colorblindListeners.add(listener);
  if (colorblindListeners.size === 1) {
    attachColorblindObserver();
  }
  return () => {
    colorblindListeners.delete(listener);
    if (colorblindListeners.size === 0) {
      detachColorblindObserver();
    }
  };
}

/** Reactive O(1) hook tracking `data-colorblind` mutations live across overlays and item cards (`T-120`). */
export function useDocumentColorblind(): boolean {
  return useSyncExternalStore(
    subscribeDocumentColorblind,
    isDocumentColorblind,
    () => false,
  );
}
