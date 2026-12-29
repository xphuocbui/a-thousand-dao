/** Failure reporting for fire-and-forget work: a structured console warning, plus a toast for player actions. */

import { PSEUDO_LOCALE, getDefaultUiL10nStore } from "../../l10n/index.js";
import { uiText, type UiLang } from "./panel_styles.js";
import { formatUserCommandError } from "./window_runtime_helpers.js";

interface FailureInfo {
  readonly action: string;
  readonly code: string;
  readonly message: string;
}

function describeFailure(action: string, err: unknown): FailureInfo {
  const rec = typeof err === "object" && err !== null ? (err as { readonly errorCode?: unknown; readonly domainCode?: unknown; readonly code?: unknown }) : {};
  const code = [rec.errorCode, rec.domainCode, rec.code].find((c): c is string => typeof c === "string" && c.length > 0) ?? "";
  return { action, code, message: err instanceof Error ? err.message : String(err) };
}

function activeLang(): UiLang {
  const raw = getDefaultUiL10nStore()?.activeLocale() ?? "en";
  return raw === "vi" || raw === "zh_CN" || raw === PSEUDO_LOCALE ? raw : "en";
}

/** Logs a failed background read or best-effort cleanup that the player neither asked for nor can act on. */
export function warnBackgroundFailure(action: string, err: unknown): void {
  console.warn("[background] request failed", describeFailure(action, err));
}

/** Logs a failed mutation and tells the player, so a refused change is never silently lost. */
export function reportMutationFailure(action: string, err: unknown, lang: UiLang = activeLang()): void {
  const info = describeFailure(action, err);
  console.warn("[mutation] request failed", info);
  if (typeof window === "undefined" || typeof window.dispatchEvent !== "function") return;
  window.dispatchEvent(new CustomEvent("ttd:toast", {
    detail: {
      kind: "warning",
      title: uiText(lang, "Change was not saved.", "Thay đổi chưa được lưu.", "更改未能保存。"),
      detail: formatUserCommandError({ ok: false, message: info.message, errorCode: info.code || null }, lang),
    },
  }));
}
