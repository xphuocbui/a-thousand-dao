/**
 * Auto-registered `map_context` right-click context menu overlay.
 *
 * Provides quick province/place actions: Focus & Inspect Province, Travel / Blink,
 * Pin to Outliner (`update_frontend` capped at 12 pins), and Open Places survey.
 */

import { useState, type CSSProperties } from "react";
import type { FrontendBlock } from "@ttd/bridge-types";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { useSimSession } from "../hud/use_world_session.js";
import { UI_OUTLINER_PINS_MAX } from "../shell/ui_windows_config.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  fetchWindowView,
  jumpToProvinceTile,
  navigateToWindow,
  uiText,
  useWindowLocale,
  type WindowCommandResult,
} from "../components/index.js";

export const overlay: OverlayMeta = {
  id: "map_context",
  zLayer: "modal",
};

interface MapContextPayload {
  readonly x?: number;
  readonly y?: number;
  readonly provinceId?: string;
  readonly placeId?: string;
  readonly label?: string;
  readonly tile?: readonly [number, number];
  readonly onOpenPlaces?: (placeId: string) => void;
}

function parseMapContextPayload(payload: unknown): MapContextPayload {
  if (typeof payload !== "object" || payload === null) {
    return {};
  }
  return payload as MapContextPayload;
}

function MapContextMenu({ subject, payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const sim = useSimSession();
  const ctx = parseMapContextPayload(payload);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const [busy, setBusy] = useState(false);

  const provinceId = ctx.provinceId ?? (subject.startsWith("v") ? subject : "v1");
  const placeId = ctx.placeId ?? (subject.startsWith("l") ? subject : "");
  const label = ctx.label ?? (subject.length > 0 ? subject : provinceId);

  const vw = typeof window !== "undefined" ? window.innerWidth : 1280;
  const vh = typeof window !== "undefined" ? window.innerHeight : 720;
  const left = Math.max(12, Math.min(vw - 248, ctx.x ?? vw / 2 - 110));
  const top = Math.max(12, Math.min(vh - 280, ctx.y ?? vh / 2 - 90));

  const menuStyle: CSSProperties = {
    position: "fixed",
    left,
    top,
    width: 232,
    zIndex: 72,
    display: "flex",
    flexDirection: "column",
    gap: 4,
    padding: 8,
    backgroundColor: "var(--ttd-rosewood-elevated)",
    border: "1px solid var(--ttd-brass)",
    borderRadius: 4,
    boxShadow: "0 10px 24px var(--ttd-shadow)",
    pointerEvents: "auto",
  };

  const itemBtnStyle: CSSProperties = {
    width: "100%",
    textAlign: "left",
    padding: "5px 8px",
  };

  const handlePinOutliner = async (): Promise<void> => {
    setBusy(true);
    setStatus(null);
    try {
      const fReply = await fetchWindowView<{ readonly kind: "frontend_state"; readonly frontend: FrontendBlock }>({
        kind: "frontend_state",
      });
      const existing = fReply.frontend.outliner_pins;
      const pinId = placeId.length > 0 ? placeId : provinceId;
      const nextPins = existing.includes(pinId)
        ? existing.filter((id) => id !== pinId)
        : [...existing, pinId].slice(0, UI_OUTLINER_PINS_MAX);
      const res = await dispatchWindowCommand({
        kind: "update_frontend",
        frontend: { ...fReply.frontend, outliner_pins: nextPins },
      });
      setStatus(res);
    } catch (err: unknown) {
      setStatus({
        ok: false,
        message: err instanceof Error ? err.message : String(err),
        errorCode: "pin_failed",
      });
    } finally {
      setBusy(false);
    }
  };

  const handleTravelBlink = async (): Promise<void> => {
    setBusy(true);
    setStatus(null);
    const target = placeId.length > 0 ? placeId : provinceId;
    const res = await dispatchWindowCommand({
      kind: "world_misc_op",
      op: "blink",
      target_id: target,
      aux_id: null,
      flag: null,
    });
    setBusy(false);
    setStatus(res);
  };

  return (
    <div
      style={menuStyle}
      data-testid="overlay-map_context"
      role="menu"
      aria-label={uiText(lang, "Map context menu", "Trình đơn bản đồ")}
    >
      <div
        style={{
          display: "flex",
          justifyContent: "space-between",
          alignItems: "center",
          gap: 6,
          paddingBottom: 4,
          borderBottom: "1px solid var(--ttd-gilt)",
        }}
      >
        <div style={{ minWidth: 0 }}>
          <div style={{ ...SUBTLE_LABEL_STYLE }}>{uiText(lang, "Map Tile", "Ô Bản Đồ")}</div>
          <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-brass)" }}>
            {label}
          </strong>
        </div>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={onClose}
          data-testid="btn-close-map_context"
        >
          ✕
        </button>
      </div>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={itemBtnStyle}
        data-testid="map-ctx-inspect"
        onClick={() => {
          if (ctx.tile !== undefined) {
            jumpToProvinceTile(ctx.tile, 8);
          }
          navigateToWindow("provinces", provinceId);
          onClose();
        }}
      >
        {uiText(lang, "Focus / Inspect Province", "Xem Châu / Quận")}
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={itemBtnStyle}
        disabled={busy}
        data-testid="map-ctx-travel"
        onClick={() => void handleTravelBlink()}
      >
        {uiText(lang, "Travel / Blink", "Di Chuyển / Độn")}
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={itemBtnStyle}
        disabled={busy}
        data-testid="map-ctx-pin"
        onClick={() => void handlePinOutliner()}
      >
        {uiText(lang, "Pin to Outliner", "Ghim Vào Danh Mục")}
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={itemBtnStyle}
        data-testid="map-ctx-places"
        onClick={() => {
          if (ctx.onOpenPlaces !== undefined) {
            ctx.onOpenPlaces(placeId);
          } else if (sim.client !== null) {
            sim.openOverlay("places_panel", placeId);
          }
          onClose();
        }}
      >
        {uiText(lang, "Open Places Survey", "Mở Khảo Sát Địa Điểm")}
      </button>

      {status !== null && (
        <div
          style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={status.ok ? "status" : "alert"}
          data-testid="map-ctx-status"
        >
          {status.errorCode !== null ? `${status.errorCode}: ` : ""}
          {status.message}
        </div>
      )}
    </div>
  );
}

export default MapContextMenu;
