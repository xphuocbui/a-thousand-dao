/**
 * Extracted `T-109` EventDialogueModal sub-components:
 * - `EventTalismanAidBar`: server-authoritative Talisman Aid toggle & bonus preview
 *   using verified `/assets/icons/symbols/sym_talisman.png`.
 * - `EventMinimizedPill`: pulsing Rosewood floating banner for Peek Map / Minimize mode.
 * - `EventLethalConfirmBar`: inline Cancel-first confirmation plaque for lethal choices & Mercy execute.
 *
 * Named exports only so `overlay_registry.ts` skips this helper module.
 * Strictly zero raw color literals, zero untyped casts, zero native HTML `title=`.
 */

import { useEffect, useRef, type CSSProperties } from "react";
import { playUiCue } from "../../audio/index.js";
import { uiText, type UiLang } from "../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";
import type { EventTalismanAidState } from "./event_modal_helpers.js";

export const TALISMAN_AID_ICON_URL = "/assets/icons/symbols/sym_talisman.png";

const PREP_BAR_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  flexWrap: "wrap",
  gap: 6,
  padding: "6px 9px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-well)",
  fontSize: "var(--ttd-text-xs)",
  color: "var(--ttd-ink-dark)",
};

const BONUS_PILL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  padding: "1px 6px",
  borderRadius: 2,
  border: "1px solid var(--ttd-odds-high-fg)",
  backgroundColor: "var(--ttd-odds-high-bg)",
  color: "var(--ttd-odds-high-fg)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
};

const NAME_PILL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  padding: "1px 6px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  color: "var(--ttd-gold-tab)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
};

export interface EventTalismanAidBarProps {
  readonly aid: EventTalismanAidState;
  readonly armed: boolean;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onToggle: () => void;
}

/** Server-authoritative Talisman Aid bar with verified icon, bonus preview, and Rosewood tooltip. */
export function EventTalismanAidBar({
  aid,
  armed,
  busy,
  lang,
  onToggle,
}: EventTalismanAidBarProps) {
  const effectiveArmed = aid.available && armed;
  const bonusLabel = aid.bonus !== null ? `+${Math.round(aid.bonus)}` : null;
  const tipTitle = uiText(lang, "Event Check Talisman Aid", "Phù Trợ Kiểm Tra Sự Kiện", "事件检定符箓辅助");
  const tipBody = aid.available
    ? aid.name !== null
      ? uiText(
          lang,
          `Consumes 1 ${aid.name}${bonusLabel !== null ? ` (${bonusLabel} check bonus)` : ""} when resolving a check choice.`,
          `Tiêu hao 1 ${aid.name}${bonusLabel !== null ? ` (${bonusLabel} điểm kiểm tra)` : ""} khi chọn nhánh có kiểm tra.`,
          `选择检定分支时消耗 1 张${aid.name}${bonusLabel !== null ? `（${bonusLabel} 检定加成）` : ""}。`,
        )
      : uiText(
          lang,
          "Arm an owned check talisman to boost your odds on eligible skill checks.",
          "Chuẩn bị phù trợ sở hữu để tăng tỷ lệ thành công cho kiểm tra.",
          "启用所持辅助符以提升本次事件检定成功率。",
        )
    : uiText(
        lang,
        "No eligible check talisman owned (or this event has no active check). Craft or acquire check talismans in the Talisman Workshop.",
        "Không sở hữu phù trợ phù hợp (hoặc sự kiện không có kiểm tra). Hãy chế tác tại Phường Phù.",
        "当前未持有适用辅助符（或本事件无可检定分支）。可于符箓工坊绘制获取。",
      );

  const toggleTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:event:talisman_aid",
    inlineFallback: buildInlineTooltip("ui:event:talisman_aid", tipTitle, tipBody),
  });

  return (
    <div style={PREP_BAR_STYLE} data-testid="event-talisman-bar" data-talisman-available={aid.available ? "true" : "false"}>
      <img src={TALISMAN_AID_ICON_URL} alt="" width={14} height={14} style={{ objectFit: "contain", flexShrink: 0 }} />
      <strong>{uiText(lang, "Talisman Aid:", "Phù Trợ:", "符箓辅助：")}</strong>
      {aid.name !== null && (
        <span style={NAME_PILL_STYLE} data-testid="event-talisman-name">
          {aid.name}
        </span>
      )}
      {bonusLabel !== null && (
        <span style={BONUS_PILL_STYLE} data-testid="event-talisman-bonus">
          {uiText(lang, `${bonusLabel} check`, `${bonusLabel} kiểm tra`, `${bonusLabel} 检定`)}
        </span>
      )}
      <span style={{ display: "inline-flex" }} {...toggleTip}>
        <button
          type="button"
          disabled={busy || !aid.available}
          aria-pressed={effectiveArmed}
          className={`ttd-wood-btn ${effectiveArmed ? "ttd-tab-active" : ""}`}
          data-testid="btn-event-talisman-toggle"
          onClick={() => {
            playUiCue("tab_switch");
            onToggle();
          }}
        >
          {!aid.available
            ? uiText(lang, "Unavailable", "Không khả dụng", "不可用")
            : effectiveArmed
              ? uiText(
                  lang,
                  `Armed${bonusLabel !== null ? ` (${bonusLabel})` : ""}`,
                  `Đã trang bị${bonusLabel !== null ? ` (${bonusLabel})` : ""}`,
                  `已启用${bonusLabel !== null ? ` (${bonusLabel})` : ""}`,
                )
              : uiText(lang, "None armed", "Không dùng", "未启用")}
        </button>
      </span>
    </div>
  );
}

export interface EventMinimizedPillProps {
  readonly title: string;
  readonly emblemUrl: string;
  readonly badgeText: string | null;
  readonly lang: UiLang;
  readonly onRestore: () => void;
}

/** Pulsing Song-Ming Rosewood floating banner displayed while `EventDialogueModal` is minimized (`T-109`). */
export function EventMinimizedPill({
  title,
  emblemUrl,
  badgeText,
  lang,
  onRestore,
}: EventMinimizedPillProps) {
  const restoreTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:event:restore_pill",
    inlineFallback: buildInlineTooltip(
      "ui:event:restore_pill",
      uiText(lang, "Restore Pending Event", "Mở Lại Sự Kiện", "恢复待决事件"),
      uiText(lang, "Return to the paused event modal (or press Escape).", "Quay lại hộp thoại sự kiện đang chờ (hoặc nhấn Escape).", "返回待决事件弹窗（或按 Escape 键）。"),
    ),
  });

  return (
    <div
      role="region"
      aria-label={uiText(lang, `Minimized Event: ${title}`, `Sự kiện thu gọn: ${title}`, `已最小化事件：${title}`)}
      data-testid="event-modal-minimized-pill"
      data-minimized="true"
      className="ttd-modal-enter"
      style={{
        position: "fixed",
        top: 82,
        left: 0,
        right: 0,
        margin: "0 auto",
        width: "fit-content",
        zIndex: "var(--ttd-z-event-modal, 78)",
        maxWidth: "min(540px, calc(100vw - 32px))",
        display: "inline-flex",
        alignItems: "center",
        gap: 10,
        padding: "7px 12px",
        borderRadius: 4,
        backgroundColor: "var(--ttd-lacquer-translucent)",
        border: "2px solid var(--ttd-crimson-edge)",
        boxShadow: "0 0 0 2px var(--ttd-crimson-lacquer), 0 8px 22px var(--ttd-shadow)",
        color: "var(--ttd-gold-text)",
        pointerEvents: "auto",
      }}
    >
      <span
        aria-hidden="true"
        data-testid="event-minimized-pulse"
        style={{
          width: 10,
          height: 10,
          borderRadius: "50%",
          flexShrink: 0,
          backgroundColor: "var(--ttd-crimson-edge)",
          boxShadow: "0 0 0 3px var(--ttd-crimson-lacquer)",
        }}
      />
      <img src={emblemUrl} alt="" width={22} height={22} style={{ objectFit: "contain", flexShrink: 0 }} />
      <div style={{ minWidth: 0, display: "flex", flexDirection: "column", gap: 1 }}>
        <span
          style={{
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 700,
            color: "var(--ttd-brass-bright)",
            textTransform: "uppercase",
            letterSpacing: "0.05em",
            whiteSpace: "nowrap",
          }}
        >
          {badgeText ?? uiText(lang, "Event Pending", "Sự Kiện Đang Chờ", "事件待决")} ·{" "}
          {uiText(lang, "Peeking Map", "Xem Bản Đồ", "查看地图中")}
        </span>
        <strong
          style={{
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-small)",
            color: "var(--ttd-gold-tab)",
            overflow: "hidden",
            textOverflow: "ellipsis",
            whiteSpace: "nowrap",
          }}
        >
          {title}
        </strong>
      </div>
      <button
        type="button"
        className="ttd-btn ttd-btn-compact ttd-btn-commit"
        data-testid="btn-event-restore"
        style={{ flexShrink: 0 }}
        onClick={() => {
          playUiCue("button_click");
          onRestore();
        }}
        {...restoreTip}
      >
        {uiText(lang, "Restore Event", "Mở Lại Sự Kiện", "恢复事件")}
      </button>
    </div>
  );
}

export interface EventLethalConfirmBarProps {
  readonly heading: string;
  readonly detail: string;
  readonly commitLabel: string;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly testId: string;
  readonly cancelTestId: string;
  readonly commitTestId: string;
  readonly onCancel: () => void;
  readonly onConfirm: () => void;
}

/** Inline Cancel-first confirmation plaque for irreversible lethal/execute choices (`T-109`). */
export function EventLethalConfirmBar({
  heading,
  detail,
  commitLabel,
  busy,
  lang,
  testId,
  cancelTestId,
  commitTestId,
  onCancel,
  onConfirm,
}: EventLethalConfirmBarProps) {
  const containerRef = useRef<HTMLDivElement | null>(null);
  const cancelBtnRef = useRef<HTMLButtonElement | null>(null);
  useEffect(() => {
    containerRef.current?.scrollIntoView({ block: "nearest" });
    cancelBtnRef.current?.focus({ preventScroll: true });
  }, []);

  return (
    <div
      ref={containerRef}
      role="alertdialog"
      aria-live="assertive"
      aria-label={heading}
      data-testid={testId}
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 7,
        padding: "9px 11px",
        borderRadius: 3,
        border: "2px solid var(--ttd-crimson-lacquer)",
        backgroundColor: "var(--ttd-parchment-light)",
        color: "var(--ttd-ink-dark)",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
        <img src="/assets/icons/ui/badge_warn_brass.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
        <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-delta-neg)" }}>{heading}</strong>
      </div>
      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", lineHeight: 1.45 }}>
        {detail}
      </div>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "flex-end", gap: 8, flexWrap: "wrap" }}>
        <span style={{ marginRight: "auto", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "Press Esc to cancel", "Nhấn Esc để hủy", "按 Esc 取消")}
        </span>
        <button
          ref={cancelBtnRef}
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busy}
          data-testid={cancelTestId}
          onClick={() => {
            playUiCue("tab_switch");
            onCancel();
          }}
        >
          {uiText(lang, "Cancel", "Hủy", "取消")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={busy}
          data-testid={commitTestId}
          onClick={onConfirm}
        >
          {commitLabel}
        </button>
      </div>
    </div>
  );
}
