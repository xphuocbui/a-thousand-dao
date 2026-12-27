/**
 * Interactive Cong Phap slot editor extracted from `CharacterTabs.tsx` (`RC508-P0-07`, `RC608-P1-26`).
 *
 * Consumes typed `CharacterView.known_manuals` (zero unlearned inventory scroll fallback),
 * filters options by slot kind (`main`/`second` vs `aux:*`) and owned root usability,
 * and renders ONLY unlocked slots emitted by `data.cong_phap` (plus `"main"`).
 *
 * Strictly zero raw `#hex` literals, strictly typed.
 */

import { useEffect, useMemo, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatUserCommandError,
  humanizeSlug,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  formatCongPhapSlotLabel,
  iconSocketStyle,
  isCongPhapSlotFilled,
  resolveCongPhapIconUrl,
  resolveTechniqueIconUrl,
  trChar,
} from "./character_helpers.js";
import {
  buildUnlockedCongPhapSlots,
  collectEligibleManualOptions,
  type ManualOption,
} from "./character_logic.js";
import { buildConfirmCongPhapSlotCommand } from "./character_interact_catalog.js";

export { buildUnlockedCongPhapSlots, collectEligibleManualOptions, type ManualOption };

export interface CharacterCongPhapEditorProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly locked?: boolean;
  readonly onRefetch?: () => void;
}

/** Interactive Cong Phap slot controls (`main`, and unlocked `second`/`aux:*`) for the player sheet. */
export function CharacterCongPhapEditor({
  data,
  lang,
  locked = false,
  onRefetch,
}: CharacterCongPhapEditorProps) {
  const [drafts, setDrafts] = useState<Readonly<Record<string, string>>>({});
  const [busySlot, setBusySlot] = useState<string | null>(null);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const [pendingConfirm, setPendingConfirm] = useState<{
    readonly slotKey: string;
    readonly techId: string | null;
    readonly message: string;
  } | null>(null);

  useEffect(() => {
    setDrafts({});
    setStatus(null);
    setPendingConfirm(null);
  }, [data.person_id]);

  const editableSlots = useMemo(
    () => (data.is_player ? buildUnlockedCongPhapSlots(data.cong_phap) : data.cong_phap),
    [data.cong_phap, data.is_player],
  );

  const applySlot = async (slotKey: string, techId: string | null, confirmed = false): Promise<void> => {
    setBusySlot(slotKey);
    setStatus(null);
    const cmd = confirmed
      ? buildConfirmCongPhapSlotCommand(slotKey, techId)
      : ({ kind: "set_cong_phap_slot", slot: slotKey, tech_id: techId } as const);
    const res = await dispatchWindowCommand(cmd);
    setBusySlot(null);
    if (!res.ok && res.errorCode === "needs_confirm") {
      setPendingConfirm({ slotKey, techId, message: res.message });
      playUiCue("refusal");
      return;
    }
    setPendingConfirm(null);
    setStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) {
      setDrafts((prev) => {
        const next = { ...prev };
        delete next[slotKey];
        return next;
      });
      onRefetch?.();
    }
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 5 }} data-testid="character-cong-phap-editor">
      {pendingConfirm !== null && (
        <div
          style={{
            ...ERROR_NOTICE_STYLE,
            display: "flex",
            flexWrap: "wrap",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
          }}
          role="alert"
          data-testid="cong-phap-confirm-banner"
        >
          <span>
            {trChar(
              lang,
              `Lethal lifespan warning: ${pendingConfirm.message || "Changing this Công Pháp will reduce your lifespan below your current age and kill you."}`,
              `Cảnh báo tử vong thọ nguyên: ${pendingConfirm.message || "Thay đổi Công Pháp này sẽ khiến thọ nguyên thấp hơn tuổi hiện tại và tử vong."}`,
              `寿元致命警告：${pendingConfirm.message || "更换此功法将导致寿元低于当前年龄而身死。"}`,
            )}
          </span>
          <div style={{ display: "flex", gap: 6 }}>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={locked || busySlot !== null}
              data-testid="btn-confirm-fatal-cong-phap"
              onClick={() => void applySlot(pendingConfirm.slotKey, pendingConfirm.techId, true)}
            >
              {trChar(lang, "Confirm Swap (Fatal)", "Xác Nhận Đổi (Tử Vong)", "确认更换（致命）")}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={busySlot !== null}
              onClick={() => setPendingConfirm(null)}
            >
              {trChar(lang, "Cancel", "Hủy", "取消")}
            </button>
          </div>
        </div>
      )}

      {status !== null && (
        <div
          style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={status.ok ? "status" : "alert"}
          data-testid="cong-phap-status"
        >
          {status.ok ? status.message : formatUserCommandError(status, lang)}
        </div>
      )}

      {editableSlots.map((slot) => {
        const hasManual = isCongPhapSlotFilled(slot);
        const currentId = hasManual ? (slot.tech_id ?? "").trim() : "";
        const selectedId = drafts[slot.slot] ?? currentId;
        const disabled = locked || busySlot !== null;
        const slotOptions = collectEligibleManualOptions(data, slot.slot, hasManual ? slot.tech_id : null);
        const slotLabel = formatCongPhapSlotLabel(slot.slot, lang);
        return (
          <div
            key={slot.slot}
            data-testid={`cong-phap-slot-${slot.slot}`}
            style={{
              display: "flex",
              flexWrap: "wrap",
              alignItems: "center",
              gap: 6,
              padding: "4px 6px",
              borderRadius: 3,
              border: "1px solid var(--ttd-parchment-border)",
              backgroundColor: hasManual ? "var(--ttd-parchment-light)" : "var(--ttd-parchment-recess)",
              fontSize: "var(--ttd-text-compact)",
            }}
          >
            <span style={{ ...iconSocketStyle(26), opacity: hasManual ? 1 : 0.38 }}>
              <img
                src={hasManual ? resolveTechniqueIconUrl(slot.tech_id, slot.elements, slot.tech_kind) : resolveCongPhapIconUrl(slot.elements)}
                alt=""
                width={24}
                height={24}
                decoding="sync"
                onError={(ev) => {
                  const fallback = resolveCongPhapIconUrl(slot.elements);
                  if (ev.currentTarget.getAttribute("src") !== fallback) {
                    ev.currentTarget.src = fallback;
                  }
                }}
                style={{ width: "100%", height: "100%", objectFit: "cover" }}
              />
            </span>
            <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", minWidth: 52 }}>
              {slotLabel}
            </span>
            {data.is_player ? (
              <>
                <select
                  className="ttd-input"
                  style={{ flex: 1, minWidth: 130 }}
                  value={selectedId}
                  disabled={disabled}
                  aria-label={`${slotLabel} Cong Phap manual`}
                  data-testid={`select-cong-phap-${slot.slot}`}
                  onChange={(ev) => {
                    const val = ev.currentTarget.value;
                    setDrafts((prev) => ({ ...prev, [slot.slot]: val }));
                  }}
                >
                  <option value="">{trChar(lang, "(empty slot)", "(ô trống)", "（空槽）")}</option>
                  {slotOptions.map((opt) => (
                    <option key={opt.id} value={opt.id}>
                      {opt.label}
                    </option>
                  ))}
                </select>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={disabled || selectedId === currentId}
                  data-testid={`btn-apply-cong-phap-${slot.slot}`}
                  onClick={() => void applySlot(slot.slot, selectedId.length > 0 ? selectedId : null)}
                >
                  {busySlot === slot.slot
                    ? "..."
                    : trChar(lang, "Apply", "Đặt", "应用")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={disabled || currentId.length === 0}
                  data-testid={`btn-clear-cong-phap-${slot.slot}`}
                  onClick={() => void applySlot(slot.slot, null)}
                >
                  {trChar(lang, "Clear", "Tháo", "清空")}
                </button>
              </>
            ) : (
              <>
                <span style={{ flex: 1, color: hasManual ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)" }}>
                  {hasManual ? (slot.name.trim() || humanizeSlug(slot.tech_id ?? "")) : trChar(lang, "Empty", "Trống", "空槽")}
                </span>
                {hasManual && slot.layer > 0 && (
                  <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-muted)" }}>
                    L{slot.layer}
                  </span>
                )}
              </>
            )}
          </div>
        );
      })}
    </div>
  );
}
