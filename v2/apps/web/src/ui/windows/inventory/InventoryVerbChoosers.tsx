/**
 * Inline Slot Chooser, Element Chooser (with preview lines), and Cancel-first
 * confirmation box (including Natal bond-break warnings) split from `InventoryDetailVerbs.tsx`.
 */

import type { CSSProperties } from "react";
import { resolveElementIcon, uiText, type UiLang } from "../../components/index.js";
import type { ElementChooserOption, SlotChooserOption } from "./inventory_slots.js";

export interface ArmedInventoryConfirm {
  readonly action: string;
  readonly targetId: string | null;
  readonly message: string;
  readonly confirmLabel: string;
  readonly isNatalWarning?: boolean;
  readonly testId: string;
}

const INLINE_PANEL_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 5,
  padding: "6px 8px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-dim)",
  backgroundColor: "var(--ttd-parchment-recess)",
  fontSize: "var(--ttd-text-compact)",
  color: "var(--ttd-ink-dark)",
};

export interface InventoryVerbChoosersProps {
  readonly chooser: "none" | "slot" | "element";
  readonly fittingSlots: readonly SlotChooserOption[];
  readonly elementOptions: readonly ElementChooserOption[];
  readonly armed: ArmedInventoryConfirm | null;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onPickSlot: (opt: SlotChooserOption) => void;
  readonly onPickElement: (elId: string) => void;
  readonly onConfirmArmed: (pending: ArmedInventoryConfirm) => void;
  readonly onCancelChooser: () => void;
  readonly onCancelArmed: () => void;
}

/** Inline slot chooser, element chooser, and Cancel-first confirmation drawer for Inventory verbs. */
export function InventoryVerbChoosers({
  chooser,
  fittingSlots,
  elementOptions,
  armed,
  lang,
  busy,
  onPickSlot,
  onPickElement,
  onConfirmArmed,
  onCancelChooser,
  onCancelArmed,
}: InventoryVerbChoosersProps) {
  return (
    <>
      {chooser === "slot" && fittingSlots.length > 0 && (
        <div style={INLINE_PANEL_STYLE} data-testid="inventory-slot-chooser">
          <strong style={{ fontSize: "var(--ttd-text-xs)", textTransform: "uppercase", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Choose Equipment Slot", "Chọn Ô Trang Bị", "选择装备槽位")}
          </strong>
          {fittingSlots.map((opt) => (
            <button
              key={opt.slotKey}
              type="button"
              className="ttd-btn ttd-btn-compact"
              data-testid={`slot-choice-${opt.slotKey}`}
              style={{ justifyContent: "flex-start", textAlign: "left" }}
              onClick={() => onPickSlot(opt)}
            >
              <img src={opt.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              <span>
                {opt.label} —{" "}
                {opt.occupiedBy !== null
                  ? uiText(lang, `Replaces ${opt.occupiedBy.name}`, `Thay ${opt.occupiedBy.name}`, `替换 ${opt.occupiedBy.name}`)
                  : uiText(lang, "Free", "Trống", "空闲")}
                {opt.displacesNatal ? ` · ${uiText(lang, "NATAL", "BẢN MỆNH", "本命")}` : ""}
              </span>
            </button>
          ))}
          <button type="button" className="ttd-btn ttd-btn-compact" onClick={onCancelChooser}>
            {uiText(lang, "Cancel (Esc)", "Hủy (Esc)", "取消 (Esc)")}
          </button>
        </div>
      )}

      {chooser === "element" && elementOptions.length > 0 && (
        <div style={INLINE_PANEL_STYLE} data-testid="inventory-element-chooser">
          <strong style={{ fontSize: "var(--ttd-text-xs)", textTransform: "uppercase", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Choose Target Element", "Chọn Ngũ Hành Đích", "选择目标五行")}
          </strong>
          {elementOptions.map((el) => (
            <button
              key={el.id}
              type="button"
              className="ttd-btn ttd-btn-compact"
              data-testid={`element-choice-${el.id}`}
              style={{ justifyContent: "flex-start", textAlign: "left" }}
              onClick={() => onPickElement(el.id)}
            >
              <img src={resolveElementIcon(el.id)} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              <span>{el.previewLine}</span>
            </button>
          ))}
          <button type="button" className="ttd-btn ttd-btn-compact" onClick={onCancelChooser}>
            {uiText(lang, "Cancel (Esc)", "Hủy (Esc)", "取消 (Esc)")}
          </button>
        </div>
      )}

      {armed !== null && (
        <div
          style={{
            ...INLINE_PANEL_STYLE,
            borderColor: armed.isNatalWarning ? "var(--ttd-delta-neg)" : "var(--ttd-brass-bright)",
          }}
          data-testid="inventory-inline-confirm"
          data-natal-warning={armed.isNatalWarning ? "true" : "false"}
        >
          <div style={{ color: armed.isNatalWarning ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)", fontWeight: armed.isNatalWarning ? 700 : 500 }}>
            {armed.message}
          </div>
          <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
            <button type="button" className="ttd-btn ttd-btn-compact" data-testid="btn-confirm-cancel" onClick={onCancelArmed}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busy}
              data-testid={armed.testId}
              onClick={() => onConfirmArmed(armed)}
            >
              {armed.confirmLabel}
            </button>
          </div>
        </div>
      )}
    </>
  );
}
