/**
 * Lightweight visual sub-components for `TooltipLayer.tsx`:
 * - `TooltipLockRing`: circular brass-gold hover-lock countdown ring
 * - `TooltipWikiArrow`: crisp vector external-wiki indicator replacing raw Unicode `"↗"`
 */

import { useEffect, useState, type CSSProperties } from "react";
import type { TooltipView } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, trUiText, type L10nStore, type SupportedUiLocale } from "../../l10n/index.js";
import type { TooltipChain } from "./tooltip_chain.js";
import { tooltipLabel } from "./tooltip_layout.js";

export const TOOLTIP_HEADER_BAR_STYLE: CSSProperties = {
  display: "flex", alignItems: "flex-start", justifyContent: "space-between", gap: 8,
  padding: "5px 7px", borderRadius: 3, backgroundColor: "var(--ttd-lacquer-header)", border: "1px solid var(--ttd-brass-bright)",
};

export const TOOLTIP_ICON_PLAQUE_STYLE: CSSProperties = {
  width: 24, height: 24, flexShrink: 0, display: "inline-flex", alignItems: "center", justifyContent: "center",
  borderRadius: 3, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-deep)",
};

export const TOOLTIP_TITLE_STYLE: CSSProperties = {
  margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)",
  fontWeight: 700, color: "var(--ttd-gold-text)", lineHeight: 1.15,
};

export const TOOLTIP_SUBTITLE_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)", color: "var(--ttd-parchment-base)", opacity: 0.88, marginTop: 2,
};

export const TOOLTIP_BADGE_STYLE: CSSProperties = {
  padding: "1px 5px", borderRadius: 3, border: "1px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-deep)", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)", whiteSpace: "nowrap",
};

export const TOOLTIP_HINT_FOOTER_STYLE: CSSProperties = {
  marginTop: 6, paddingTop: 4, borderTop: "1px solid var(--ttd-parchment-border)",
  fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)",
};

/** Resolves a tooltip UI label strictly in the active locale. */
export function localizedTipLabel(
  l10n: L10nStore | undefined,
  key: string,
  en: string,
  vi: string,
  zh: string,
): string {
  const raw = l10n?.activeLocale() ?? "en";
  const lang: SupportedUiLocale = raw === "vi" || raw === "zh_CN" || raw === PSEUDO_LOCALE ? raw : "en";
  return tooltipLabel(l10n, key, trUiText(lang, en, vi, zh, l10n));
}

/** Splits the leading word from a label so a `14px` inline icon never orphans across a line wrap. */
export function splitLeadingWord(text: string): readonly [string, string] {
  const match = /^(\S+)([\s\S]*)$/.exec(text);
  return match === null ? [text, ""] : [match[1] ?? text, match[2] ?? ""];
}

/** Circular brass-gold hover-lock countdown ring displayed on unlocked tooltip cards. */
export function TooltipLockRing({
  chain,
  levelIdx,
  reducedMotion,
}: {
  readonly chain: TooltipChain<TooltipView>;
  readonly levelIdx: number;
  readonly reducedMotion: boolean;
}) {
  const [progress, setProgress] = useState<number>(() => {
    const lvl = chain.levels[levelIdx];
    if (lvl === undefined || lvl.locked || !chain.lockTimer || chain.lockDelay <= 0) return 0;
    return Math.min(1, Math.max(0, lvl.rest / chain.lockDelay));
  });

  useEffect(() => {
    if (!chain.lockTimer || chain.lockDelay <= 0) return undefined;
    let lastPv = -1;
    const timer = window.setInterval(() => {
      if (chain.progressVersion === lastPv) return;
      lastPv = chain.progressVersion;
      const lvl = chain.levels[levelIdx];
      if (lvl === undefined || lvl.locked) {
        setProgress(0);
        return;
      }
      setProgress(Math.min(1, Math.max(0, lvl.rest / chain.lockDelay)));
    }, 60);
    return () => window.clearInterval(timer);
  }, [chain, levelIdx]);

  if (progress <= 0) return null;
  return (
    <svg width={14} height={14} viewBox="0 0 16 16" aria-hidden="true" data-testid={`tooltip-lock-ring-${levelIdx}`}>
      <circle cx={8} cy={8} r={6} fill="none" stroke="var(--ttd-parchment-border)" strokeWidth={2} />
      <circle
        cx={8}
        cy={8}
        r={6}
        fill="none"
        stroke="var(--ttd-gold-tab)"
        strokeWidth={2}
        strokeDasharray={37.7}
        strokeDashoffset={reducedMotion ? 0 : 37.7 * (1 - progress)}
        transform="rotate(-90 8 8)"
      />
    </svg>
  );
}

/** Crisp inline SVG arrow indicating depth-5 Wiki handoff (zero raw Unicode `"↗"`). */
export function TooltipWikiArrow() {
  return (
    <svg
      width={11}
      height={11}
      viewBox="0 0 12 12"
      aria-hidden="true"
      style={{ display: "inline-block", verticalAlign: "-0.12em", marginLeft: 3 }}
    >
      <path
        d="M3.2 8.8L8.8 3.2M4.5 3.2H8.8V7.5"
        fill="none"
        stroke="currentColor"
        strokeWidth={1.45}
        strokeLinecap="round"
        strokeLinejoin="round"
      />
    </svg>
  );
}
