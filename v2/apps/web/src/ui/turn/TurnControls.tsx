/**
 * Stacked bottom-right Song-Ming Rosewood End Turn Deck (`01_map.png`, `V02` F-19..F-22).
 *
 * Restores v1 Z5 parity:
 * - Focus comparison modal button (`btn-open-focus-comparison`) + staged travel readout
 * - Active Phù Bảo sealing / multi-season progress strip (`Stop (Esc)`, `Advance Season`,
 *   `Inspect`, `Cancel Sealing`)
 * - One-Life ended `"Keep Watching World"` CTA directly in Z5
 * - Mortal turns are strictly discrete seasons: no play/pause or speed controls here (`RC24-005`);
 *   auto-advance belongs to Observer Mode's `ObserverClockBar`.
 */

import type { CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform, type L10nStore } from "../../l10n/index.js";
import { seasonIconUrl, TURN_FOCUS_OPTIONS, turnFocusLabel } from "../hud/hud_format.js";
import { MapHoverTooltipCard } from "../hud/MapHoverTooltipCard.js";
import { buildInlineTooltip, useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";

export interface MultiSeasonJobProgress {
  readonly kind: "sealing" | "retreat" | "travel";
  readonly title: string;
  readonly done: number;
  readonly total: number;
  readonly inspectWindow?: string;
}

export interface TurnControlsProps {
  readonly focus: string;
  readonly stagedTargetName?: string | null;
  readonly stagedSeasons?: number;
  readonly season?: number;
  readonly reminderCount?: number;
  readonly busy: boolean;
  readonly hoverLabel: string;
  readonly locale: string;
  readonly l10n?: L10nStore;
  readonly activeJob?: MultiSeasonJobProgress | null;
  readonly oneLifeEnded?: boolean;
  readonly onChangeFocus: (focusId: string) => void;
  readonly onOpenFocusComparison?: () => void;
  readonly onNextSeason: () => void;
  readonly onClickReminder?: () => void;
  readonly onCancelActiveJob?: () => void;
  readonly onInspectActiveJob?: (windowKind: string) => void;
  readonly onKeepWatchingWorld?: () => void;
}

const TOP_ROW_STYLE: CSSProperties = { display: "flex", alignItems: "center", gap: 5, position: "relative", zIndex: 1 };
const FOCUS_WRAP_STYLE: CSSProperties = {
  flex: 1, minWidth: 0, position: "relative", display: "flex", alignItems: "center", gap: 5,
  height: 30, padding: "0 20px 0 8px", borderRadius: 3, backgroundColor: "var(--ttd-recess)",
  border: "1px solid var(--ttd-rail-full-border)", color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-compact)",
};
const FOCUS_SELECT_STYLE: CSSProperties = {
  flex: 1, minWidth: 0, appearance: "none", WebkitAppearance: "none", backgroundColor: "transparent",
  border: "none", color: "var(--ttd-gold-text)", fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)", fontWeight: 600, cursor: "pointer", outline: "none",
};
const CHEVRON_STYLE: CSSProperties = {
  position: "absolute", right: 6, top: "50%", transform: "translateY(-50%)",
  color: "var(--ttd-brass-bright)", fontSize: "var(--ttd-text-xs)", pointerEvents: "none",
};
const OPTION_STYLE: CSSProperties = { backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-gold-text)" };
const MICRO_BTN_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", justifyContent: "center", gap: 2,
  height: 24, padding: "0 5px", borderRadius: 3, backgroundColor: "var(--ttd-recess)",
  border: "1px solid var(--ttd-rail-full-border)", color: "var(--ttd-outliner-collapse-fg)",
  fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-xs)", fontWeight: 600,
  fontVariantNumeric: "tabular-nums", cursor: "pointer", whiteSpace: "nowrap", flexShrink: 0, opacity: 0.78,
};
const JOB_STRIP_STYLE: CSSProperties = {
  display: "flex", flexDirection: "column", gap: 4, padding: "5px 7px", borderRadius: 3,
  backgroundColor: "var(--ttd-lacquer-deep)", border: "1px solid var(--ttd-brass-bright)",
  fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-text)", position: "relative", zIndex: 1,
};

/**
 * Resolves the localized End-turn CTA label with single-pass `en_PSEUDO` wrapping (`HANDOFF-HUD-01`).
 * Never double- or triple-wraps `««...»»` when `l10n` is already in `en_PSEUDO`.
 */
export function resolveEndTurnLabel(
  l10n: L10nStore | undefined,
  focusText: string,
  fallbackPrefix: string,
  isPseudo: boolean,
): string {
  if (isPseudo) {
    const rawTemplate =
      l10n?.getCatalog(l10n.backingLocale())?.entries.get("ui.hud.end_turn_focus")?.msgstr ??
      (l10n !== undefined && l10n.activeLocale() !== PSEUDO_LOCALE
        ? l10n.tExact("ui.hud.end_turn_focus")
        : null);
    const rendered =
      rawTemplate !== null && rawTemplate !== undefined && rawTemplate.includes("{focus}")
        ? rawTemplate.replace("{focus}", focusText)
        : `${fallbackPrefix}: ${focusText}`;
    return pseudoTransform(rendered);
  }
  if (l10n !== undefined) {
    const template = l10n.tExact("ui.hud.end_turn_focus");
    if (template !== null && template.includes("{focus}")) {
      return template.replace("{focus}", focusText);
    }
  }
  return `${fallbackPrefix}: ${focusText}`;
}

/** Stacked Rosewood Focus selector, multi-season/sealing progress strip & End-turn CTA deck. */
export function TurnControls({
  focus,
  stagedTargetName = null,
  stagedSeasons = 1,
  season = 0,
  reminderCount = 0,
  busy,
  hoverLabel,
  locale,
  l10n,
  activeJob = null,
  oneLifeEnded = false,
  onChangeFocus,
  onOpenFocusComparison,
  onNextSeason,
  onClickReminder,
  onCancelActiveJob,
  onInspectActiveJob,
  onKeepWatchingWorld,
}: TurnControlsProps) {
  const isPseudo = locale === PSEUDO_LOCALE;
  const uiLang = locale === "vi" ? "vi" : locale === "zh_CN" ? "zh_CN" : "en";
  const txTurn = (en: string, vi: string, zh: string): string =>
    isPseudo ? pseudoTransform(en) : uiLang === "vi" ? vi : uiLang === "zh_CN" ? zh : en;
  const focusLocale = isPseudo ? "en" : locale;
  const focusText =
    focus === "travel" && stagedTargetName
      ? `${isPseudo ? "Travel" : txTurn("Travel", "Di chuyển", "前往")} → ${stagedTargetName}`
      : focus === "closed_door" && stagedSeasons > 1
        ? `${turnFocusLabel(focus, focusLocale)} (${stagedSeasons}s)`
        : turnFocusLabel(focus, focusLocale);
  const endTurnText = resolveEndTurnLabel(
    l10n,
    focusText,
    isPseudo ? "End turn" : txTurn("End turn", "Kết thúc mùa", "结束本季"),
    isPseudo,
  );
  const seasonSrc = seasonIconUrl(season);

  const compareTipProps = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:turn:focus_compare",
    inlineFallback: buildInlineTooltip(
      "ui:turn:focus_compare",
      txTurn("Compare Seasonal Focus", "So sánh Trọng tâm Mùa", "对比本季重心"),
      txTurn("Open full Season Focus & Travel Comparison modal with risk & retreat options.", "Mở bảng so sánh chi tiết các trọng tâm tu luyện, hành trình và bế quan.", "打开本季重心与行程对比弹窗，查看收益、风险与闭关设置。"),
    ),
    placement: "top-left",
  });
  const reminderTipProps = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:turn:reminders",
    inlineFallback: buildInlineTooltip(
      "ui:turn:reminders",
      txTurn("First Steps", "Khởi Đầu", "初入仙途"),
      txTurn(`${reminderCount} First Steps remaining. Click to focus the checklist.`, `Còn ${reminderCount} mục Khởi Đầu. Nhấp để mở danh sách.`, `尚有 ${reminderCount} 项初入仙途指引。点击定位指引清单。`),
    ),
    disabled: reminderCount <= 0,
    placement: "top-left",
  });

  return (
    <div
      className="ttd-turn-dock"
      role="region"
      aria-label={txTurn("Turn and Focus Controls", "Điều khiển lượt và trọng tâm", "回合与修行重心控制")}
      data-testid="turn-controls"
    >
      <span className="ttd-turn-corner ttd-turn-corner-tl" aria-hidden="true" />
      <span className="ttd-turn-corner ttd-turn-corner-tr" aria-hidden="true" />
      <span className="ttd-turn-corner ttd-turn-corner-bl" aria-hidden="true" />
      <span className="ttd-turn-corner ttd-turn-corner-br" aria-hidden="true" />

      <MapHoverTooltipCard hoverLabel={hoverLabel} locale={locale} />

      {activeJob !== null && (
        <div style={JOB_STRIP_STYLE} data-testid="turn-active-job-strip" data-job-kind={activeJob.kind}>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
            <strong style={{ color: "var(--ttd-gold-tab)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
              {activeJob.title}
            </strong>
            <span style={{ fontVariantNumeric: "tabular-nums", color: "var(--ttd-brass-bright)" }}>
              {activeJob.done}/{activeJob.total}
            </span>
          </div>
          <div className="ttd-kit-bar-trough" style={{ height: 6 }}>
            <div style={{ height: "100%", width: `${Math.min(100, Math.round((activeJob.done / Math.max(1, activeJob.total)) * 100))}%`, backgroundColor: "var(--ttd-cult-gold)", borderRadius: 2 }} />
          </div>
          <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid="btn-job-advance" onClick={onNextSeason}>
              {txTurn("Advance Season", "Qua 1 Mùa", "推进一季")}
            </button>
            {activeJob.inspectWindow !== undefined && onInspectActiveJob !== undefined && (
              <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-job-inspect" onClick={() => onInspectActiveJob(activeJob.inspectWindow!)}>
                {txTurn("Inspect", "Xem", "查看")}
              </button>
            )}
            {onCancelActiveJob !== undefined && (
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid="btn-job-cancel" onClick={onCancelActiveJob}>
                {activeJob.kind === "sealing" ? txTurn("Cancel Sealing", "Hủy Phong Ấn", "取消封符") : txTurn("Stop (Esc)", "Dừng (Esc)", "停止 (Esc)")}
              </button>
            )}
          </div>
        </div>
      )}

      {oneLifeEnded && onKeepWatchingWorld !== undefined ? (
        <button
          type="button"
          className="ttd-end-turn-btn"
          style={{ position: "relative", zIndex: 1 }}
          disabled={busy}
          data-testid="btn-keep-watching-world"
          onClick={onKeepWatchingWorld}
        >
          <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={18} height={18} style={{ objectFit: "contain", flexShrink: 0 }} />
          <span>{txTurn("Keep Watching World", "Tiếp Tục Quan Sát Thế Giới", "继续观想世界")}</span>
        </button>
      ) : (
        <>
          <div style={TOP_ROW_STYLE}>
            <label style={FOCUS_WRAP_STYLE}>
              <span style={{ color: "var(--ttd-bone-muted)", whiteSpace: "nowrap" }}>
                {txTurn("Focus:", "Trọng tâm:", "重心：")}
              </span>
              <select
                value={TURN_FOCUS_OPTIONS.some((o) => o.id === focus) ? focus : "cultivate"}
                onChange={(ev) => onChangeFocus(ev.target.value)}
                style={FOCUS_SELECT_STYLE}
                aria-label={txTurn("Turn focus", "Trọng tâm tu luyện", "修行重心")}
                data-testid="select-turn-focus"
              >
                {TURN_FOCUS_OPTIONS.map((opt) => (
                  <option key={opt.id} value={opt.id} style={OPTION_STYLE}>
                    {txTurn(opt.labelEn, opt.labelVi, opt.labelZh)}
                  </option>
                ))}
              </select>
              <span style={CHEVRON_STYLE} aria-hidden="true">▾</span>
            </label>

            {onOpenFocusComparison !== undefined && (
              <button
                type="button"
                style={{ ...MICRO_BTN_STYLE, opacity: 1, color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-line)" }}
                aria-label={txTurn("Compare Seasonal Focus", "So sánh Trọng tâm Mùa", "对比本季重心")}
                data-testid="btn-open-focus-comparison"
                onClick={onOpenFocusComparison}
                {...compareTipProps}
              >
                <img src="/assets/icons/symbols/sym_time.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              </button>
            )}

            {reminderCount > 0 && (
              <button
                type="button"
                className="ttd-turn-reminder-pip"
                style={{ cursor: "pointer" }}
                data-testid="turn-reminder-pip"
                aria-label={txTurn(`${reminderCount} First Steps remaining`, `Còn ${reminderCount} mục Khởi Đầu`, `尚有 ${reminderCount} 项指引`)}
                onClick={onClickReminder}
                {...reminderTipProps}
              >
                <img src="/assets/icons/ui/status_star.png" alt="" width={15} height={15} style={{ objectFit: "contain", flexShrink: 0 }} />
                <span>{reminderCount}</span>
              </button>
            )}
          </div>

          <button
            type="button"
            className="ttd-end-turn-btn"
            style={{ position: "relative", zIndex: 1 }}
            disabled={busy}
            onClick={onNextSeason}
            data-testid="btn-next-season"
          >
            <img src={seasonSrc} alt="" width={20} height={20} style={{ objectFit: "contain", flexShrink: 0 }} />
            <span>{busy ? "..." : endTurnText}</span>
          </button>
        </>
      )}
    </div>
  );
}
