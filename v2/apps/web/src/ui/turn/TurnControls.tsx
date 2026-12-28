/**
 * Stacked bottom-right Song-Ming Rosewood End Turn Deck (`01_map.png`, `V02` F-19..F-22).
 *
 * Restores v1 Z5 parity:
 * - Focus comparison modal button (`btn-open-focus-comparison`) + staged travel readout
 * - Active Phù Bảo sealing / multi-season progress strip (`Stop (Esc)`, `Advance Season`,
 *   `Inspect`, `Cancel Sealing`)
 * - One-Life ended `"Keep Watching World"` CTA directly in Z5
 * - Preserves `select-turn-focus`, `btn-next-season`, `btn-observer-play`, `btn-speed-*`, `turn-reminder-pip`.
 */

import type { CSSProperties } from "react";
import { PSEUDO_LOCALE, pseudoTransform, type L10nStore } from "../../l10n/index.js";
import { seasonIconUrl, TURN_FOCUS_OPTIONS, turnFocusLabel } from "../hud/hud_format.js";
import { MapHoverTooltipCard } from "../hud/MapHoverTooltipCard.js";
import { buildInlineTooltip, useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";

export type ObserverSpeed = "1x" | "4x" | "10x";
export const OBSERVER_SPEEDS: readonly ObserverSpeed[] = ["1x", "4x", "10x"];

export interface MultiSeasonJobProgress {
  readonly kind: "sealing" | "retreat" | "travel";
  readonly title: string;
  readonly done: number;
  readonly total: number;
  readonly inspectWindow?: string;
}

export interface TurnControlsProps {
  readonly running: boolean;
  readonly speed: ObserverSpeed;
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
  readonly onToggleRunning: () => void;
  readonly onSelectSpeed: (speed: ObserverSpeed) => void;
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
const DIVIDER_STYLE: CSSProperties = { width: 1, height: 18, backgroundColor: "var(--ttd-rail-divider)", flexShrink: 0, margin: "0 1px" };
const MICRO_SPEED_BTN_STYLE: CSSProperties = {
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

function resolveEndTurnLabel(
  l10n: L10nStore | undefined,
  focusText: string,
  fallbackPrefix: string,
  isPseudo: boolean,
): string {
  if (l10n !== undefined) {
    const template = l10n.tExact("ui.hud.end_turn_focus");
    if (template !== null && template.includes("{focus}")) {
      const rendered = template.replace("{focus}", focusText);
      return isPseudo ? pseudoTransform(rendered) : rendered;
    }
  }
  return `${fallbackPrefix}: ${focusText}`;
}

/** Stacked Rosewood Focus selector, multi-season/sealing progress strip & End-turn CTA deck. */
export function TurnControls({
  running,
  speed,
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
  onToggleRunning,
  onSelectSpeed,
  onClickReminder,
  onCancelActiveJob,
  onInspectActiveJob,
  onKeepWatchingWorld,
}: TurnControlsProps) {
  const isPseudo = locale === PSEUDO_LOCALE;
  const uiLang = locale === "vi" ? "vi" : locale === "zh_CN" ? "zh_CN" : "en";
  const txTurn = (en: string, vi: string, zh: string): string =>
    isPseudo ? pseudoTransform(en) : uiLang === "vi" ? vi : uiLang === "zh_CN" ? zh : en;
  const focusText =
    focus === "travel" && stagedTargetName
      ? `${txTurn("Travel", "Di chuyển", "前往")} → ${stagedTargetName}`
      : focus === "closed_door" && stagedSeasons > 1
        ? `${turnFocusLabel(focus, locale)} (${stagedSeasons}s)`
        : turnFocusLabel(focus, locale);
  const endTurnText = resolveEndTurnLabel(
    l10n,
    focusText,
    txTurn("End turn", "Kết thúc mùa", "结束本季"),
    isPseudo,
  );
  const seasonSrc = seasonIconUrl(season);
  const speedGlyph = speed.replace("x", "×");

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
  const speedTipProps = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:turn:speed",
    inlineFallback: buildInlineTooltip(
      "ui:turn:speed",
      txTurn(`Auto-Turn Speed: ${speedGlyph}`, `Tốc độ tự động: ${speedGlyph}`, `自动推进速度：${speedGlyph}`),
      txTurn("Click to cycle speed; right-click to toggle auto-advance.", "Nhấp để đổi tốc độ; nhấp phải để bật/tắt tự động qua mùa.", "左键切换速度；右键开启/暂停自动推进。"),
    ),
    placement: "top-left",
  });
  const playTipProps = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:turn:play",
    inlineFallback: buildInlineTooltip(
      "ui:turn:play",
      running ? txTurn("Pause Auto-Turn", "Tạm dừng tự động", "暂停自动推进") : txTurn("Start Auto-Turn", "Bắt đầu tự động", "开始自动推进"),
      running ? txTurn("Pause continuous seasonal advancement.", "Tạm dừng tự động qua mùa.", "暂停连续自动推进季节。") : txTurn("Advance seasons automatically until paused or interrupted.", "Tự động qua mùa cho đến khi tạm dừng hoặc có sự kiện.", "自动推进季节，直至暂停或触发事件。"),
    ),
    placement: "top-left",
  });

  const cycleSpeed = (): void => {
    const idx = OBSERVER_SPEEDS.indexOf(speed);
    onSelectSpeed(OBSERVER_SPEEDS[(idx + 1) % OBSERVER_SPEEDS.length] ?? "1x");
  };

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
                style={{ ...MICRO_SPEED_BTN_STYLE, opacity: 1, color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-line)" }}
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
                <img src="/assets/icons/symbols/sym_time.png" alt="" width={15} height={15} style={{ objectFit: "contain", flexShrink: 0 }} />
                <span>{reminderCount}</span>
              </button>
            )}

            <span style={DIVIDER_STYLE} aria-hidden="true" data-testid="turn-controls-divider" />

            <button
              type="button"
              style={{
                ...MICRO_SPEED_BTN_STYLE,
                borderColor: running ? "var(--ttd-brass-bright)" : "var(--ttd-rail-full-border)",
                color: running ? "var(--ttd-gold-tab)" : "var(--ttd-outliner-collapse-fg)",
                opacity: running ? 1 : 0.78,
              }}
              onClick={cycleSpeed}
              onContextMenu={(ev) => { ev.preventDefault(); onToggleRunning(); }}
              data-testid={`btn-speed-${speed}`}
              {...speedTipProps}
            >
              <span>{speedGlyph}</span>
            </button>

            <button
              type="button"
              style={{
                ...MICRO_SPEED_BTN_STYLE,
                padding: "0 5px",
                borderColor: running ? "var(--ttd-brass-bright)" : "var(--ttd-rail-full-border)",
                backgroundColor: running ? "var(--ttd-lacquer-hover)" : "var(--ttd-recess)",
                opacity: running ? 1 : 0.78,
              }}
              onClick={onToggleRunning}
              aria-pressed={running}
              aria-label={running ? txTurn("Pause auto-turn", "Tạm dừng tự động", "暂停自动推进") : txTurn("Start auto-turn", "Bắt đầu tự động", "开始自动推进")}
              data-testid="btn-observer-play"
              {...playTipProps}
            >
              {running ? (
                <svg width={10} height={10} viewBox="0 0 12 12" aria-hidden="true">
                  <rect x={2} y={2} width={3} height={8} rx={0.5} fill="currentColor" />
                  <rect x={7} y={2} width={3} height={8} rx={0.5} fill="currentColor" />
                </svg>
              ) : (
                <svg width={10} height={10} viewBox="0 0 12 12" aria-hidden="true">
                  <polygon points="3,1.8 10.2,6 3,10.2" fill="currentColor" />
                </svg>
              )}
            </button>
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
