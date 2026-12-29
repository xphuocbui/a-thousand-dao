/**
 * Lightweight visual sub-components for `TooltipLayer.tsx`:
 * - `TooltipLockRing`: circular brass-gold hover-lock countdown ring
 * - `TooltipWikiArrow`: crisp vector external-wiki indicator replacing raw Unicode `"↗"`
 */

import type { CSSProperties, ReactNode } from "react";
import { PSEUDO_LOCALE, trUiText, type L10nStore, type MarkupNode, type SupportedUiLocale } from "../../l10n/index.js";
import { InlineSymbol, resolveEntityInlineIcon } from "../components/InlineSymbol.js";
import { isImeComposingEvent } from "../input/input_guards.js";
import { getCachedPersistedSettings } from "../settings/settings_helpers.js";
import type { TooltipPoint } from "./tooltip_chain.js";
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
  fontWeight: 700, color: "var(--ttd-gold-text)", lineHeight: 1.15, overflowWrap: "break-word",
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

/** Card footer hint naming the live shortcuts: `Q` only while letter hotkeys are on, else `F2`. */
export function tooltipShortcutHint(l10n: L10nStore | undefined): string {
  return getCachedPersistedSettings().letter_hotkeys !== false
    ? localizedTipLabel(l10n, "ui.tooltip.shortcuts_q", "Esc close · Q inspect", "Esc đóng · Q xem", "Esc 关闭 · Q 查看")
    : localizedTipLabel(l10n, "ui.tooltip.shortcuts_f2", "Esc close · F2 inspect", "Esc đóng · F2 xem", "Esc 关闭 · F2 查看");
}

/** Splits the leading word from a label so a `14px` inline icon never orphans across a line wrap. */
export function splitLeadingWord(text: string): readonly [string, string] {
  const match = /^(\S+)([\s\S]*)$/.exec(text);
  return match === null ? [text, ""] : [match[1] ?? text, match[2] ?? ""];
}

/** Circular brass-gold hover-lock countdown ring, animated by `tooltip_chrome.css` while the card is hovered. */
export function TooltipLockRing({ levelIdx, lockDelay }: { readonly levelIdx: number; readonly lockDelay: number }) {
  const style: CSSProperties & { readonly "--ttd-tooltip-lock-duration": string } = {
    "--ttd-tooltip-lock-duration": `${lockDelay}s`,
  };
  return (
    <svg
      className="ttd-tooltip-lock-ring"
      style={style}
      width={14}
      height={14}
      viewBox="0 0 16 16"
      aria-hidden="true"
      data-testid={`tooltip-lock-ring-${levelIdx}`}
    >
      <circle cx={8} cy={8} r={6} fill="none" stroke="var(--ttd-parchment-border)" strokeWidth={2} />
      <circle
        className="ttd-tooltip-lock-ring-arc"
        cx={8}
        cy={8}
        r={6}
        fill="none"
        stroke="var(--ttd-gold-tab)"
        strokeWidth={2}
        strokeDasharray={37.7}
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

/** Reports the hovered word (`""` on leave, with the pointer's exit point for the child-card corridor). */
export type TooltipWordHover = (level: number, word: string, exit?: TooltipPoint) => void;

/** Renders parsed tooltip `MarkupNode` trees with `<InlineSymbol>` and interactive cross-links. */
export function renderTooltipMarkupNodes(
  nodes: readonly MarkupNode[],
  levelIdx: number,
  currentKey: string,
  isWikiLevel: boolean,
  colorblind: boolean,
  onWordHover: TooltipWordHover,
  onPressWord: (level: number, key: string, keyboard: boolean) => void,
  pathPrefix: string,
  l10n?: L10nStore,
): ReactNode[] {
  const curNorm = currentKey.trim().toLowerCase();
  return nodes.map((node, i) => {
    const reactKey = `${pathPrefix}-${i}`;
    if (node.kind === "text") return <span key={reactKey}>{node.text}</span>;
    if (node.kind === "symbol") {
      return <InlineSymbol key={reactKey} id={node.src ?? node.id} size={14} gapRight={2} colorblind={colorblind} />;
    }
    if (node.kind === "italic") {
      return (
        <em key={reactKey}>
          {renderTooltipMarkupNodes(node.children, levelIdx, currentKey, isWikiLevel, colorblind, onWordHover, onPressWord, reactKey, l10n)}
        </em>
      );
    }
    if (curNorm.length > 0 && node.key.trim().toLowerCase() === curNorm) {
      return <span key={reactKey}>{node.shown}</span>;
    }
    const linkIcon = resolveEntityInlineIcon(node.key, colorblind);
    const [firstWord, restLabel] = linkIcon !== null ? splitLeadingWord(node.shown) : [node.shown, ""];
    return (
      <button
        key={reactKey}
        type="button"
        className="ttd-tooltip-link"
        data-tooltip-word={node.key}
        data-testid={`tooltip-link-${levelIdx}-${node.key}`}
        aria-label={`${node.shown} — ${isWikiLevel ? localizedTipLabel(l10n, "ui.tooltip.opens_in_wiki", "Opens in Wiki", "Mở trong Bách khoa", "在百科中打开") : localizedTipLabel(l10n, "ui.tooltip.inspect_details", "Inspect details", "Xem chi tiết", "查看详情")}`}
        onMouseEnter={() => onWordHover(levelIdx, node.key)}
        onMouseLeave={(ev) => onWordHover(levelIdx, "", { x: ev.clientX, y: ev.clientY })}
        onClick={(ev) => {
          ev.stopPropagation();
          onPressWord(levelIdx, node.key, false);
        }}
        onKeyDown={(ev) => {
          if (isImeComposingEvent(ev.nativeEvent)) return;
          const letterQ = (ev.key === "q" || ev.key === "Q") && getCachedPersistedSettings().letter_hotkeys !== false;
          if (ev.key === "Enter" || ev.key === "F2" || letterQ) {
            ev.preventDefault();
            ev.stopPropagation();
            onPressWord(levelIdx, node.key, true);
          }
        }}
      >
        {linkIcon !== null ? (
          <>
            <span style={{ whiteSpace: "nowrap" }}>
              <img
                src={linkIcon}
                alt=""
                aria-hidden="true"
                width={14}
                height={14}
                decoding="sync"
                style={{ display: "inline-block", width: 14, height: 14, verticalAlign: "-0.15em", marginRight: 3, objectFit: "contain" }}
              />
              {firstWord}
            </span>
            {restLabel}
          </>
        ) : (
          node.shown
        )}
        {isWikiLevel && <TooltipWikiArrow />}
      </button>
    );
  });
}
