/** Window-panel locale: the shared `L10nStore`, its DOM sync, and label resolution (`locale` channel). */

import { useEffect, useSyncExternalStore } from "react";
import { L10nStore, PSEUDO_LOCALE, setDefaultUiL10nStore, trUiText } from "../../l10n/index.js";
import type { UiLang } from "./panel_styles.js";
import { localeChannel } from "./window_channels.js";
import { isUsableCatalogLabel, readDomLocaleRaw, readDomUiLang } from "./window_runtime_helpers.js";

const l10nStore = new L10nStore({
  enabledLocales: ["vi", "en", "zh_CN"],
  defaultFallbackLocale: "en",
  catalogBaseUrl: "/assets/l10n/ui",
});
setDefaultUiL10nStore(l10nStore);

let activeLocaleCode: UiLang = "en";
let activeRawLocale: string = "en";
/** Advances when the locale changes or a catalog finishes loading (labels change with the same locale). */
let localeVersion = 0;
let catalogsRequested = false;
let observer: MutationObserver | null = null;
let observedShell: Element | null = null;

function emitLocale(): void {
  localeVersion += 1;
  localeChannel.emit();
}

function loadCatalog(locale: string): Promise<void> {
  return l10nStore.loadLocale(locale).then(
    () => undefined,
    (err: unknown) => { console.warn(`[l10n] window catalog ${locale} failed to load`, err); },
  );
}

/** Raw active locale tag (keeps `en_PSEUDO`). */
export function getActiveRawLocale(): string {
  return activeRawLocale;
}

export function getActiveWindowLang(): UiLang {
  return activeLocaleCode;
}

export function getWindowLocaleVersion(): number {
  return localeVersion;
}

/** Reads `data-locale` and switches panels to it. The shell calls this after committing a new locale. */
export function syncWindowLocaleFromDom(): void {
  const raw = readDomLocaleRaw();
  const next = readDomUiLang();
  const storeLocale = raw === PSEUDO_LOCALE ? PSEUDO_LOCALE : next;
  if (raw === activeRawLocale && next === activeLocaleCode && l10nStore.activeLocale() === storeLocale) return;
  activeRawLocale = raw;
  activeLocaleCode = next;
  void loadCatalog(storeLocale).then(() => {
    l10nStore.setLocale(activeRawLocale === PSEUDO_LOCALE ? PSEUDO_LOCALE : activeLocaleCode);
    emitLocale();
  });
}

/**
 * Loads catalogs once and watches the two elements that can carry `data-locale` (the document root and
 * the shell). It never observes the subtree: that woke this callback for every attribute write in the app.
 */
export function installLocaleObserver(): void {
  if (typeof document === "undefined" || typeof MutationObserver === "undefined") return;
  if (!catalogsRequested) {
    catalogsRequested = true;
    activeRawLocale = readDomLocaleRaw();
    activeLocaleCode = readDomUiLang();
    const target = activeRawLocale === PSEUDO_LOCALE ? PSEUDO_LOCALE : activeLocaleCode;
    void loadCatalog("en").then(emitLocale);
    if (target !== "en") void loadCatalog(target).then(emitLocale);
    l10nStore.setLocale(target);
  }
  const shell = document.querySelector("[data-locale]");
  if (observer !== null && shell === observedShell) return;
  observer ??= new MutationObserver(syncWindowLocaleFromDom);
  observer.disconnect();
  observedShell = shell;
  const options: MutationObserverInit = { attributes: true, attributeFilter: ["data-locale"] };
  observer.observe(document.documentElement, options);
  if (shell !== null && shell !== document.documentElement) observer.observe(shell, options);
}

/** Resolves a Tier-1 catalog label checking the active locale strictly before inline fallbacks. */
export function tLabel(key: string, enFallback: string, viFallback: string, zhFallback?: string): string {
  const exact = l10nStore.tExact(key);
  if (isUsableCatalogLabel(exact)) {
    return exact;
  }
  if (activeLocaleCode === "en" || activeLocaleCode === PSEUDO_LOCALE) {
    const out = l10nStore.t(key);
    if (isUsableCatalogLabel(out)) {
      return out;
    }
  }
  return trUiText(activeLocaleCode, enFallback, viFallback, zhFallback, l10nStore);
}

/** Hook returning the live synced UI language (`en`, `vi`, `zh_CN`, or `en_PSEUDO`). */
export function useWindowLocale(): UiLang {
  useSyncExternalStore(localeChannel.subscribe, getWindowLocaleVersion, getWindowLocaleVersion);
  useEffect(() => {
    installLocaleObserver();
    syncWindowLocaleFromDom();
  }, []);
  return activeLocaleCode;
}

/** Returns the live `L10nStore` shared by window panels. */
export function getWindowL10n(): L10nStore {
  return l10nStore;
}
