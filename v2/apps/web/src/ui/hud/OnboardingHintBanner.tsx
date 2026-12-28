/**
 * Contextual "teach where it is used" inline onboarding hint footer ported from
 * v1 `src/ui/hud/onboarding_hint_banner.gd` (`V02` F-15).
 *
 * Registers Rosewood `TooltipLayer` tooltips on message body, Wiki button (showing
 * `wikiTarget`), and Dismiss button, and maps full v1 context icons (`dao_do`,
 * `breakthrough`, `abode`, `focus`/`end turn`, `wiki`, `tooltip`, `market`, `sect`, `quest`, `beast`).
 */

import type { CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { useActiveFullScreenKind } from "../shell/WindowHostFooterContext.js";
import { buildInlineTooltip, useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";

/** Full-screen surfaces over which `OnboardingHintBanner` must stay hidden (`LP-02` P2-6). */
export const ONBOARDING_HINT_HIDDEN_FULLSCREEN_KINDS: ReadonlySet<string> = new Set([
  "fight", "dao_do", "abode", "refining", "talismans", "auction", "tribulation", "succession",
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

/** Full v1 context icon mapping (`onboarding_hint_banner.gd:371-395`). */
export function resolveOnboardingContextIcon(hint: OnboardingHintDescriptor): string {
  const key = `${hint.id} ${hint.wikiTarget ?? ""} ${hint.text}`.toLowerCase();
  if (/dao_do|dao|way|đạo đồ|道图/.test(key)) return "/assets/icons/ui/win_dao_do.png";
  if (/breakthrough|cult|realm|đột phá|tu luyện|突破|修炼/.test(key)) return "/assets/icons/hud/res_cultivation.png";
  if (/abode|cave|herb|động phủ|洞府/.test(key)) return "/assets/icons/ui/win_abode.png";
  if (/focus|end turn|season|trọng tâm|mùa|重心|回合/.test(key)) return "/assets/icons/symbols/sym_time.png";
  if (/tooltip|hover|lock|chú giải|提示/.test(key)) return "/assets/icons/ui/status_star.png";
  if (/market|trade|auction|phường thị|坊市/.test(key)) return "/assets/icons/ui/bubble_market.png";
  if (/sect|tông môn|宗门/.test(key)) return "/assets/icons/ui/win_sect.png";
  if (/quest|mission|nhiệm vụ|任务/.test(key)) return "/assets/icons/ui/win_quests.png";
  if (/beast|companion|linh thú|灵兽/.test(key)) return "/assets/icons/ui/win_beasts.png";
  return "/assets/icons/ui/win_wiki.png";
}

const CONTAINER_STYLE: CSSProperties = {
  display: "flex", alignItems: "center", gap: 8, maxWidth: "100%", padding: "5px 10px",
  borderRadius: 4, backgroundColor: "var(--ttd-lacquer-translucent)",
  border: "1px solid var(--ttd-brass-bright)", borderTopWidth: 2,
  boxShadow: "0 4px 12px var(--ttd-shadow)", color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-compact)", pointerEvents: "auto",
};
const BADGE_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", gap: 4, padding: "2px 7px", borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-elevated)", border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-amber-wood)", fontSize: "var(--ttd-text-caption)", fontWeight: 700,
  whiteSpace: "nowrap", flexShrink: 0,
};
const MSG_WRAP_STYLE: CSSProperties = { flex: 1, minWidth: 0, display: "flex", alignItems: "center", gap: 6 };
const MSG_STYLE: CSSProperties = {
  flex: 1, minWidth: 0, lineHeight: 1.35, overflow: "hidden",
  display: "-webkit-box", WebkitLineClamp: 3, WebkitBoxOrient: "vertical",
};
const ACTION_BTN_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", gap: 4, padding: "3px 8px", borderRadius: 3,
  border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-bg)",
  color: "var(--ttd-gold-text)", fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-caption)",
  fontWeight: 600, cursor: "pointer", whiteSpace: "nowrap", flexShrink: 0,
};
const DISMISS_BTN_STYLE: CSSProperties = {
  ...ACTION_BTN_STYLE, backgroundColor: "var(--ttd-hint-got-it)",
  borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)",
};

/** Dismissible contextual onboarding hint banner with Rosewood tooltips & full context icons. */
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
  const hidden =
    (effectiveFullKind !== null && ONBOARDING_HINT_HIDDEN_FULLSCREEN_KINDS.has(effectiveFullKind)) ||
    hint === null ||
    hint.id.trim().length === 0 ||
    hint.text.trim().length === 0;

  const isPseudo = locale === PSEUDO_LOCALE;
  const tx = (en: string, vi: string, zh: string): string =>
    isPseudo ? pseudoTransform(en) : locale === "vi" ? vi : locale === "zh_CN" ? zh : en;
  const badgeLabel = tx("Hint", "Gợi ý", "提示");
  const wikiLabel = tx("Wiki (F1)", "Bách khoa (F1)", "百科 (F1)");
  const gotItLabel = tx("Got it", "Đã hiểu", "知道了");

  const msgTip = useTooltipTrigger<HTMLDivElement>({
    entityKey: `ui:hint:body:${hint?.id ?? "none"}`,
    inlineFallback: hint !== null ? buildInlineTooltip(`ui:hint:body:${hint.id}`, badgeLabel, hint.text) : undefined,
    disabled: hidden,
    placement: "top-left",
  });
  const wikiTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: `ui:hint:wiki:${hint?.wikiTarget ?? "index"}`,
    inlineFallback: buildInlineTooltip(
      `ui:hint:wiki:${hint?.wikiTarget ?? "index"}`,
      wikiLabel,
      tx(
        `Open Wiki entry: ${hint?.wikiTarget ?? "overview"}`,
        `Mở mục Bách khoa: ${hint?.wikiTarget ?? "tổng quan"}`,
        `打开百科词条：${hint?.wikiTarget ?? "总览"}`,
      ),
    ),
    disabled: hidden || !hint?.wikiTarget,
    placement: "top-left",
  });
  const dismissTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:hint:dismiss",
    inlineFallback: buildInlineTooltip(
      "ui:hint:dismiss",
      gotItLabel,
      tx("Dismiss this onboarding hint (you can reset hints in Settings).", "Ẩn gợi ý này (có thể khôi phục trong Cài đặt).", "关闭此新手提示（可在设置中重置提示）。"),
    ),
    disabled: hidden,
    placement: "top-left",
  });

  if (hidden || hint === null) return null;

  const contextIcon = resolveOnboardingContextIcon(hint);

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

      <div style={MSG_WRAP_STYLE} {...msgTip}>
        <img src={contextIcon} alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} data-testid="onboarding-hint-icon" />
        <div style={MSG_STYLE} data-testid="onboarding-hint-text">
          {hint.text}
        </div>
      </div>

      {hint.wikiTarget !== undefined && hint.wikiTarget.trim().length > 0 && onOpenWiki !== undefined && (
        <button type="button" style={ACTION_BTN_STYLE} data-testid="onboarding-hint-wiki" onClick={() => onOpenWiki(hint.wikiTarget!)} {...wikiTip}>
          <img src={WIKI_ICON} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
          <span>{wikiLabel}</span>
        </button>
      )}

      <button type="button" style={DISMISS_BTN_STYLE} data-testid="onboarding-hint-dismiss" onClick={() => onDismiss(hint.id)} {...dismissTip}>
        {gotItLabel}
      </button>
    </aside>
  );
}
