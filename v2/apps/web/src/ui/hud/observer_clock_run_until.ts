/**
 * Server command helpers for `T-080` Observer Run Until caps (`40 / 120 / 400`),
 * scopes (`watched_and_top` / `watched_only` / `world`), and pacing tooltips
 * extracted from `ObserverClockBar.tsx` (keeps `ObserverClockBar.tsx` <= 550 LOC).
 */

import type { CSSProperties } from "react";
import type { Command, ObserverPausePacingMetaDto } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import type { UiLang } from "../components/panel_styles.js";
import { dispatchWindowCommand, formatUserCommandError } from "../components/window_runtime.js";
import {
  formatRunUntilScopeLabel,
  projectObserverPausePacing,
  type RunUntilCapSeasons,
  type RunUntilScope,
} from "../overlays/observer_hud_projections.js";

/** Shared toolbar button styles for `ObserverClockBar` (keeps `ObserverClockBar.tsx` <= 550 LOC). */
export const CLOCK_BTN_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 5,
  height: 28,
  padding: "0 8px",
  borderRadius: 2,
  backgroundColor: "var(--ttd-lacquer-elevated)",
  border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-caption)",
  fontWeight: 600,
  cursor: "pointer",
  whiteSpace: "nowrap",
};

export const CLOCK_BTN_ACTIVE_STYLE: CSSProperties = {
  ...CLOCK_BTN_STYLE,
  backgroundColor: "var(--ttd-tab-active-bg)",
  border: "1px solid var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)",
};

export const CLOCK_BTN_DISABLED_STYLE: CSSProperties = {
  ...CLOCK_BTN_STYLE,
  opacity: 0.55,
  cursor: "not-allowed",
};

export const CLOCK_BUSY_BANNER_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  padding: "0 7px",
  height: 24,
  borderRadius: 2,
  backgroundColor: "var(--ttd-lacquer-header)",
  border: "1px solid var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  whiteSpace: "nowrap",
};

/** Computes the toolbar wrapper style for docked vs free-floating `ObserverClockBar`. */
export function buildClockToolbarStyle(isPortaled: boolean): CSSProperties {
  return {
    position: "relative",
    display: "inline-flex",
    alignItems: "center",
    gap: 5,
    flexWrap: "nowrap",
    flexShrink: 0,
    ...(isPortaled ? {} : { maxWidth: "100%" }),
    padding: isPortaled ? "2px 4px" : "4px 8px",
    borderRadius: isPortaled ? 2 : 4,
    backgroundColor: isPortaled ? "transparent" : "var(--ttd-lacquer-bg)",
    border: isPortaled ? "none" : "1px solid var(--ttd-brass-bright)",
    boxShadow: isPortaled ? "none" : "0 4px 12px var(--ttd-shadow)",
    color: "var(--ttd-gold-text)",
    fontFamily: "var(--ttd-font-body)",
    fontSize: "var(--ttd-text-caption)",
    pointerEvents: "auto",
  };
}

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

function toLang(locale: string): UiLang {
  return locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
}

/** Builds `Command::WorldMiscOp` (`set_run_until_cap`) for persisting selectable `40 / 120 / 400` cap & scope. */
export function buildSetRunUntilCapCommand(cap: RunUntilCapSeasons, scope: RunUntilScope): Command {
  return {
    kind: "world_misc_op",
    op: "set_run_until_cap",
    target_id: scope,
    aux_id: String(cap),
    flag: null,
  };
}

/** Builds `Command::WorldMiscOp` (`set_run_until`) arming predicate + cap + scope on the server. */
export function buildSetRunUntilCommand(predicate: string, cap: RunUntilCapSeasons, scope: RunUntilScope): Command {
  return {
    kind: "world_misc_op",
    op: "set_run_until",
    target_id: predicate,
    aux_id: `${cap}:${scope}`,
    flag: true,
  };
}

/** Builds `Command::WorldMiscOp` (`clear_run_until`) disarming an active Run Until job. */
export function buildClearRunUntilCommand(): Command {
  return {
    kind: "world_misc_op",
    op: "clear_run_until",
    target_id: null,
    aux_id: null,
    flag: null,
  };
}

/** Builds `Command::WorldMiscOp` (`dismiss_watchlist_refill`) dismissing a fallen cultivator's refill notice. */
export function buildDismissWatchlistRefillCommand(fallenPersonId: string): Command {
  return {
    kind: "world_misc_op",
    op: "dismiss_watchlist_refill",
    target_id: fallenPersonId,
    aux_id: null,
    flag: null,
  };
}

/** Dispatches a `T-080` pacing/refill misc command and emits a warning toast + optional rollback on host refusal. */
export function dispatchObserverMiscOp(command: Command, locale: string, onError?: () => void): void {
  const lang = toLang(locale);
  void dispatchWindowCommand(command)
    .then((res) => {
      if (!res.ok) {
        onError?.();
        if (typeof window !== "undefined") {
          window.dispatchEvent(
            new CustomEvent("ttd:toast", {
              detail: { kind: "warning", title: formatUserCommandError(res, lang) },
            }),
          );
        }
      }
    })
    .catch(() => {
      onError?.();
    });
}

/** Formats the Run Until tooltip copy with live cap (`40 / 120 / 400`), scope, and real-time pause spacing. */
export function formatRunUntilTooltipBody(
  cap: RunUntilCapSeasons,
  scope: RunUntilScope,
  pacing: ObserverPausePacingMetaDto | null | undefined,
  speed: string,
  locale: string,
): string {
  const lang = toLang(locale);
  const scopeLabel = formatRunUntilScopeLabel(scope, lang);
  const projected = projectObserverPausePacing(pacing, speed, lang);
  return obsText(
    locale,
    `Fast-forward until the selected milestone, target year, or cultivator event (${cap}-season cap · ${scopeLabel} · ${projected.minGapSeconds}s min pause gap at ${projected.activeSpeed}).`,
    `Tua nhanh tới cột mốc, năm mục tiêu hoặc biến cố đã chọn (giới hạn ${cap} mùa · ${scopeLabel} · giãn cách dừng ${projected.minGapSeconds}s ở ${projected.activeSpeed}).`,
    `快进至所选节点、目标年份或修士大事（上限 ${cap} 季 · ${scopeLabel} · ${projected.activeSpeed} 最小暂停间隔 ${projected.minGapSeconds}s）。`,
  );
}
