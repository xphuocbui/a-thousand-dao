/**
 * Contextual "teach where it is used" inline onboarding hint footer ported from
 * v1 `src/ui/hud/onboarding_hint_banner.gd` (`V02` F-15).
 *
 * Uses Song-Ming Rosewood CSS custom properties strictly (ZERO raw `#hex`),
 * warm `var(--ttd-hint-got-it)` dismiss button, leading contextual painted icon,
 * `role="status"` / `aria-live="polite"`, and decoupled localStorage persistence.
 */

import type { CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { useActiveFullScreenKind } from "../shell/WindowHostFooterContext.js";

/** Full-screen surfaces over which `OnboardingHintBanner` must stay hidden (`LP-02` P2-6). */
export const ONBOARDING_HINT_HIDDEN_FULLSCREEN_KINDS: ReadonlySet<string> = new Set([
  "fight",
  "dao_do",
  "abode",
  "refining",
  "talismans",
  "auction",
  "tribulation",
  "succession",
]);

export interface OnboardingHintDescriptor {
  readonly id: string;
  readonly text: string;
  readonly wikiTarget?: string;
}

export interface OnboardingHintBannerProps {
  readonly hint: OnboardingHintDescriptor | null;
  readonly compact?: boolean;
  readonly locale?: string;
  readonly activeFullScreenKind?: string | null;
  readonly onOpenWiki?: (wikiTarget: string) => void;
  readonly onDismiss: (hintId: string) => void;
}

const BADGE_ICON = "/assets/icons/ui/status_star.png";
const WIKI_ICON = "/assets/icons/ui/win_wiki.png";

function resolveContextIcon(hint: OnboardingHintDescriptor): string {
  const key = `${hint.id} ${hint.wikiTarget ?? ""}`.toLowerCase();
  if (key.includes("dao") || key.includes("way")) {
    return "/assets/icons/ui/win_dao_do.png";
  }
  if (key.includes("cult") || key.includes("realm") || key.includes("breakthrough")) {
    return "/assets/icons/hud/res_cultivation.png";
  }
  return "/assets/icons/ui/win_wiki.png";
}

const CONTAINER_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 8,
  maxWidth: "100%",
  padding: "5px 10px",
  borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-translucent)",
  border: "1px solid var(--ttd-brass-bright)",
  borderTopWidth: 2,
  boxShadow: "0 4px 12px var(--ttd-shadow)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  pointerEvents: "auto",
};

const BADGE_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 4,
  padding: "2px 7px",
  borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-elevated)",
  border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-amber-wood)",
  fontSize: "var(--ttd-text-caption)",
  fontWeight: 700,
  whiteSpace: "nowrap",
  flexShrink: 0,
};

const MSG_WRAP_STYLE: CSSProperties = {
  flex: 1,
  minWidth: 0,
  display: "flex",
  alignItems: "center",
  gap: 6,
};

const MSG_STYLE: CSSProperties = {
  flex: 1,
  minWidth: 0,
  lineHeight: 1.35,
  overflow: "hidden",
  display: "-webkit-box",
  WebkitLineClamp: 3,
  WebkitBoxOrient: "vertical",
};

const ACTION_BTN_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 4,
  padding: "3px 8px",
  borderRadius: 3,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-bg)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-caption)",
  fontWeight: 600,
  cursor: "pointer",
  whiteSpace: "nowrap",
  flexShrink: 0,
};

const DISMISS_BTN_STYLE: CSSProperties = {
  ...ACTION_BTN_STYLE,
  backgroundColor: "var(--ttd-hint-got-it)",
  borderColor: "var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)",
};

/** Dismissible contextual onboarding hint banner with contextual icon & Wiki shortcut. */
export function OnboardingHintBanner({
  hint,
  compact = false,
  locale = "en",
  activeFullScreenKind,
  onOpenWiki,
  onDismiss,
}: OnboardingHintBannerProps) {
  const hostFullKind = useActiveFullScreenKind();
  const effectiveFullKind = activeFullScreenKind !== undefined ? activeFullScreenKind : hostFullKind;
  if (
    (effectiveFullKind !== null && ONBOARDING_HINT_HIDDEN_FULLSCREEN_KINDS.has(effectiveFullKind)) ||
    hint === null ||
    hint.id.trim().length === 0 ||
    hint.text.trim().length === 0
  ) {
    return null;
  }

  const isPseudo = locale === PSEUDO_LOCALE;
  const badgeLabel = isPseudo ? pseudoTransform("Hint") : locale === "vi" ? "Gợi ý" : locale === "zh_CN" ? "提示" : "Hint";
  const wikiLabel = isPseudo ? pseudoTransform("Wiki (F1)") : locale === "vi" ? "Bách khoa (F1)" : locale === "zh_CN" ? "百科 (F1)" : "Wiki (F1)";
  const gotItLabel = isPseudo ? pseudoTransform("Got it") : locale === "vi" ? "Đã hiểu" : locale === "zh_CN" ? "知道了" : "Got it";
  const contextIcon = resolveContextIcon(hint);

  return (
    <aside
      role="status"
      aria-live="polite"
      aria-label={`${badgeLabel}: ${hint.text}`}
      data-testid="onboarding-hint-banner"
      data-hint-id={hint.id}
      data-wiki-target={hint.wikiTarget ?? ""}
      style={{
        ...CONTAINER_STYLE,
        padding: compact ? "3px 8px" : "5px 10px",
        gap: compact ? 6 : 8,
        fontSize: compact ? "var(--ttd-text-caption)" : "var(--ttd-text-compact)",
      }}
    >
      <span style={BADGE_STYLE}>
        <img src={BADGE_ICON} alt="" width={16} height={16} style={{ objectFit: "contain" }} />
        <span>{badgeLabel}</span>
      </span>

      <div style={MSG_WRAP_STYLE}>
        <img
          src={contextIcon}
          alt=""
          width={16}
          height={16}
          style={{ objectFit: "contain", flexShrink: 0 }}
        />
        <div style={MSG_STYLE} data-testid="onboarding-hint-text">
          {hint.text}
        </div>
      </div>

      {hint.wikiTarget !== undefined && hint.wikiTarget.trim().length > 0 && onOpenWiki !== undefined && (
        <button
          type="button"
          style={ACTION_BTN_STYLE}
          data-testid="onboarding-hint-wiki"
          onClick={() => onOpenWiki(hint.wikiTarget!)}
        >
          <img src={WIKI_ICON} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
          <span>{wikiLabel}</span>
        </button>
      )}

      <button
        type="button"
        style={DISMISS_BTN_STYLE}
        data-testid="onboarding-hint-dismiss"
        onClick={() => onDismiss(hint.id)}
      >
        {gotItLabel}
      </button>
    </aside>
  );
}
