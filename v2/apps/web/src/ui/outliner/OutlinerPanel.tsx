/**
 * Collapsible right Rosewood Outliner rail capped strictly at `12` pins (`ui_contract.json`).
 *
 * Persists pin additions/removals via `Command::UpdateFrontend` so `sim_hash`
 * remains strictly invariant per `ADR-0007`.
 */

import { useState, type CSSProperties } from "react";
import type { OutlinerEntry } from "@ttd/bridge-types";
import type { L10nStore } from "../../l10n/index.js";
import { UncontrolledTextInput } from "../input/index.js";

export const OUTLINER_PINS_MAX = 12;

export interface OutlinerPanelProps {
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
}

const RAIL_STYLE: CSSProperties = {
  position: "absolute",
  top: 64,
  right: 10,
  width: 242,
  maxHeight: "calc(100vh - 150px)",
  display: "flex",
  flexDirection: "column",
  padding: "8px 10px",
  zIndex: 18,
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

const INPUT_STYLE: CSSProperties = {
  flex: 1,
  minWidth: 0,
  padding: "3px 6px",
  backgroundColor: "var(--ttd-recess)",
  color: "var(--ttd-bone)",
  border: "1px solid var(--ttd-gilt)",
  borderRadius: 3,
  fontFamily: "var(--ttd-font-body)",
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
}: OutlinerPanelProps) {
  const [collapsed, setCollapsed] = useState(false);
  const [draftPin, setDraftPin] = useState("");
  const atCap = pinnedIds.length >= OUTLINER_PINS_MAX;
  const selKey = selectedProvinceId > 0 ? `v${selectedProvinceId}` : "";
  const selPinned = selKey.length > 0 && pinnedIds.includes(selKey);

  return (
    <aside
      className="ttd-panel"
      style={{ ...RAIL_STYLE, width: collapsed ? 164 : 242 }}
      aria-label="Outliner Rail"
      data-testid="outliner-panel"
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
        <h2
          style={{
            margin: 0,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: 16,
            color: "var(--ttd-brass)",
            whiteSpace: "nowrap",
          }}
        >
          Outliner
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
          aria-expanded={!collapsed}
          onClick={() => setCollapsed((prev) => !prev)}
          data-testid="btn-toggle-outliner"
        >
          {collapsed ? "▸" : "▾"}
        </button>
      </div>

      {!collapsed && (
        <>
          {selKey.length > 0 && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              style={{ marginTop: 6, width: "100%" }}
              disabled={busy || (!selPinned && atCap)}
              data-testid="btn-pin-selected"
              onClick={() => (selPinned ? onRemovePin(selKey) : onAddPin(selKey))}
            >
              {selPinned ? `Unpin ${selectedProvinceName}` : `Pin ${selectedProvinceName}`}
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
                    aria-label={`Unpin ${entry.title}`}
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
              placeholder="Pin ID (v1, p5267)..."
              ariaLabel="Pin ID"
              maxLengthCommit={48}
              onDebouncedChange={(raw) => setDraftPin(raw.trim())}
              onCommit={(val) => {
                const clean = val.trim();
                if (clean.length > 0 && !atCap) {
                  onAddPin(clean);
                }
              }}
              className="ttd-outliner-input"
            />
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              style={{ ...INPUT_STYLE, flex: "none", padding: "3px 7px", cursor: "pointer" }}
              disabled={busy || atCap || draftPin.length === 0}
              data-testid="btn-add-pin"
              onClick={() => {
                if (draftPin.length > 0) {
                  onAddPin(draftPin);
                }
              }}
            >
              +
            </button>
          </div>
        </>
      )}
    </aside>
  );
}
