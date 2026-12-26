/**
 * Collapsible right Rosewood Outliner rail capped strictly at `12` pins (`ui_contract.json`).
 *
 * Persists pin additions/removals via `Command::UpdateFrontend` so `sim_hash`
 * remains strictly invariant per `ADR-0007`.
 */

import { useRef, useState, type CSSProperties } from "react";
import type { OutlinerEntry } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform, trUiText, type L10nStore } from "../../l10n/index.js";
import { UncontrolledTextInput } from "../input/index.js";
import { OUTLINER_PINS_MAX } from "../shell/app_shell_helpers.js";

export { OUTLINER_PINS_MAX };

export interface OutlinerPanelProps {
  readonly open: boolean;
  readonly items: readonly OutlinerEntry[];
  readonly pinnedIds: readonly string[];
  readonly selectedProvinceId: number;
  readonly selectedProvinceName: string;
  readonly busy: boolean;
  readonly l10n?: L10nStore;
  readonly onAddPin: (pinId: string) => void;
  readonly onRemovePin: (pinId: string) => void;
  readonly onJumpTile: (tile: readonly [number, number], pinId: string) => void;
  readonly onHoverPin: (pinId: string, x: number, y: number) => void;
  readonly onLeavePin: () => void;
  readonly onClose: () => void;
}

const RAIL_STYLE: CSSProperties = {
  position: "absolute",
  top: 62,
  right: 132,
  width: 242,
  maxHeight: "calc(100vh - 180px)",
  display: "flex",
  flexDirection: "column",
  padding: "8px 10px",
  zIndex: 26,
  overflow: "hidden",
};

const LIST_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 4,
  marginTop: 6,
  overflowY: "auto",
};

const ITEM_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 6,
  padding: "4px 6px",
  backgroundColor: "var(--ttd-rosewood)",
  border: "1px solid var(--ttd-gilt)",
  borderRadius: 3,
  fontSize: "var(--ttd-text-compact)",
};

function label(l10n: L10nStore | undefined, key: string, fallback: string): string {
  if (l10n !== undefined) {
    const out = l10n.t(key);
    if (!out.startsWith("[MISSING:")) {
      return out;
    }
  }
  return fallback;
}

/** Right-rail pinned entities panel with cap enforcement (`<= 12`). */
export function OutlinerPanel({
  open,
  items,
  pinnedIds,
  selectedProvinceId,
  selectedProvinceName,
  busy,
  l10n,
  onAddPin,
  onRemovePin,
  onJumpTile,
  onHoverPin,
  onLeavePin,
  onClose,
}: OutlinerPanelProps) {
  const [draftPin, setDraftPin] = useState("");
  const pinInputRef = useRef<HTMLInputElement | null>(null);
  if (!open) {
    return null;
  }
  const rawLoc = l10n?.activeLocale() ?? "en";
  const uiLoc = rawLoc === "vi" || rawLoc === "zh_CN" || rawLoc === PSEUDO_LOCALE ? rawLoc : "en";
  const tx = (en: string, vi: string, zh: string): string =>
    uiLoc === PSEUDO_LOCALE ? pseudoTransform(en) : trUiText(uiLoc, en, vi, zh, l10n);
  const atCap = pinnedIds.length >= OUTLINER_PINS_MAX;
  const selKey = selectedProvinceId > 0 ? `v${selectedProvinceId}` : "";
  const selPinned = selKey.length > 0 && pinnedIds.includes(selKey);

  const submitPin = (rawVal?: string): void => {
    const clean = (rawVal ?? pinInputRef.current?.value ?? draftPin).trim();
    if (clean.length === 0 || atCap || busy) {
      return;
    }
    onAddPin(clean);
    setDraftPin("");
    if (pinInputRef.current !== null) {
      pinInputRef.current.value = "";
    }
  };

  return (
    <aside
      className="ttd-panel"
      style={RAIL_STYLE}
      aria-label={tx("Outliner Rail", "Thanh sổ ghi nhớ", "速览侧栏")}
      data-testid="outliner-panel"
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
        <h2
          style={{
            margin: 0,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-body)",
            color: "var(--ttd-brass)",
            whiteSpace: "nowrap",
          }}
        >
          {tx("Outliner", "Sổ ghi nhớ", "速览")}
        </h2>
        <span
          style={{
            fontSize: "var(--ttd-text-xs)",
            color: atCap ? "var(--ttd-cinnabar-light)" : "var(--ttd-bone-muted)",
            fontVariantNumeric: "tabular-nums",
            marginLeft: "auto",
          }}
          data-testid="outliner-count"
        >
          {pinnedIds.length}/{OUTLINER_PINS_MAX}
        </span>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ padding: "1px 6px" }}
          aria-label={tx("Close outliner", "Đóng sổ ghi nhớ", "关闭速览")}
          onClick={onClose}
          data-testid="btn-toggle-outliner"
        >
          ×
        </button>
      </div>

      {selKey.length > 0 && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ marginTop: 6, width: "100%" }}
          disabled={busy || (!selPinned && atCap)}
          data-testid="btn-pin-selected"
          onClick={() => (selPinned ? onRemovePin(selKey) : onAddPin(selKey))}
        >
          {selPinned
            ? `${tx("Unpin", "Bỏ ghim", "取消固定")} ${selectedProvinceName}`
            : `${tx("Pin", "Ghim", "固定")} ${selectedProvinceName}`}
        </button>
      )}

      <div style={LIST_STYLE} data-testid="outliner-list">
        {items.length === 0 ? (
          <div
            style={{
              fontSize: "var(--ttd-text-xs)",
              color: "var(--ttd-bone-muted)",
              padding: "8px 2px",
              textAlign: "center",
            }}
          >
            {label(l10n, "ui.outliner.nothing_pinned_yet", "Nothing pinned yet.")}
          </div>
        ) : (
          items.slice(0, OUTLINER_PINS_MAX).map((entry) => (
            <div
              key={entry.pin_id}
              style={ITEM_STYLE}
              data-testid={`outliner-item-${entry.pin_id}`}
              onMouseEnter={(ev) => onHoverPin(entry.pin_id, ev.clientX, ev.clientY)}
              onMouseLeave={onLeavePin}
            >
              <button
                type="button"
                style={{
                  flex: 1,
                  minWidth: 0,
                  border: "none",
                  background: "transparent",
                  color: "var(--ttd-bone)",
                  textAlign: "left",
                  padding: 0,
                  cursor: entry.tile !== null ? "pointer" : "default",
                  fontFamily: "inherit",
                  fontSize: "inherit",
                }}
                onClick={() => {
                  if (entry.tile !== null) {
                    onJumpTile(entry.tile, entry.pin_id);
                  }
                }}
              >
                <div
                  style={{
                    overflow: "hidden",
                    textOverflow: "ellipsis",
                    whiteSpace: "nowrap",
                    color: "var(--ttd-parchment)",
                  }}
                >
                  {entry.title}
                </div>
                <div
                  style={{
                    fontSize: "var(--ttd-text-xs)",
                    color: "var(--ttd-bone-muted)",
                    overflow: "hidden",
                    textOverflow: "ellipsis",
                    whiteSpace: "nowrap",
                  }}
                >
                  {entry.subtitle ?? entry.kind}
                </div>
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                style={{ padding: "1px 5px" }}
                disabled={busy}
                aria-label={`${tx("Unpin", "Bỏ ghim", "取消固定")} ${entry.title}`}
                data-testid={`outliner-unpin-${entry.pin_id}`}
                onClick={() => onRemovePin(entry.pin_id)}
              >
                ×
              </button>
            </div>
          ))
        )}
      </div>

      <div style={{ display: "flex", gap: 4, marginTop: 6 }}>
        <UncontrolledTextInput
          inputRef={pinInputRef}
          placeholder={tx("Pin ID (v1, p5267)...", "Mã ghim (v1, p5267)...", "固定编号 (v1, p5267)...")}
          ariaLabel={tx("Pin ID", "Mã ghim", "固定编号")}
          maxLengthCommit={48}
          onRawInput={(raw) => setDraftPin(raw.trim())}
          onEnterCommit={(val) => submitPin(val)}
          className="ttd-outliner-input"
        />
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ flex: "none", padding: "3px 8px" }}
          disabled={busy || atCap || draftPin.length === 0}
          aria-label={tx("Add pin", "Thêm ghim", "添加固定")}
          data-testid="btn-add-pin"
          onClick={() => submitPin()}
        >
          +
        </button>
      </div>
    </aside>
  );
}
