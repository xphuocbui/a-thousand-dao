/**
 * Auto-registered `map_context` right-click context menu overlay.
 *
 * Crisp Song-Ming rosewood anchored menu matching `map_context_menu.gd` with
 * verified painted icons for all province/place quick actions:
 * - Travel / Blink, Inspect Province, Open Market, Open Sect, Explore, Open Abode,
 *   Watch in Observer, and Pin to Outliner.
 * Uses strictly painted art and CSS theme variables.
 */

import { useState, type CSSProperties } from "react";
import type { FrontendBlock } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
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
  readonly sectId?: string;
  readonly label?: string;
  readonly tile?: readonly [number, number];
  readonly onOpenPlaces?: (placeId: string) => void;
}

function parseMapContextPayload(payload: unknown): MapContextPayload {
  if (typeof payload !== "object" || payload === null) return {};
  return payload as MapContextPayload;
}

const ROW_BTN_STYLE: CSSProperties = {
  width: "100%",
  display: "flex",
  alignItems: "center",
  gap: 8,
  textAlign: "left",
  padding: "6px 9px",
  fontSize: "var(--ttd-text-compact)",
};

function MapContextMenu({ subject, payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const sim = useSimSession();
  const ctx = parseMapContextPayload(payload);
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const [busy, setBusy] = useState(false);

  const provinceId = ctx.provinceId ?? (subject.startsWith("v") ? subject : "v1");
  const placeId = ctx.placeId ?? (subject.startsWith("l") ? subject : "");
  const sectId = ctx.sectId ?? (subject.startsWith("s") ? subject : "");
  const label = ctx.label ?? (subject.length > 0 ? subject : provinceId);

  const vw = typeof window !== "undefined" ? window.innerWidth : 1280;
  const vh = typeof window !== "undefined" ? window.innerHeight : 720;
  const left = Math.max(12, Math.min(vw - 268, ctx.x ?? vw / 2 - 124));
  const top = Math.max(12, Math.min(vh - 370, ctx.y ?? vh / 2 - 130));

  const menuStyle: CSSProperties = {
    position: "fixed",
    left,
    top,
    width: 256,
    zIndex: 72,
    display: "flex",
    flexDirection: "column",
    gap: 4,
    padding: 8,
    backgroundColor: "var(--ttd-lacquer-bg)",
    border: "2px solid var(--ttd-brass-bright)",
    borderRadius: 5,
    boxShadow: "0 12px 28px var(--ttd-shadow)",
    pointerEvents: "auto",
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
      playUiCue(res.ok ? "button_click" : "refusal");
    } catch (err: unknown) {
      playUiCue("refusal");
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "pin_failed" });
    } finally {
      setBusy(false);
    }
  };

  const handleTravel = async (): Promise<void> => {
    if (!placeId.startsWith("l")) {
      playUiCue("refusal");
      setStatus({
        ok: false,
        message: uiText(lang, "Select a specific place site (l*) to travel.", "Hãy chọn một địa điểm cụ thể (l*) để di chuyển."),
        errorCode: "invalid_place",
      });
      return;
    }
    setBusy(true);
    setStatus(null);
    const res = await dispatchWindowCommand({
      kind: "run_turn_verb",
      verb: { kind: "travel" },
      count: 1,
      target_id: placeId,
    });
    setBusy(false);
    setStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
  };

  const handleBlink = async (): Promise<void> => {
    if (!placeId.startsWith("l")) {
      playUiCue("refusal");
      setStatus({
        ok: false,
        message: uiText(lang, "Blink requires a specific place site (l*).", "Độn ảnh cần một địa điểm cụ thể (l*)."),
        errorCode: "invalid_place",
      });
      return;
    }
    setBusy(true);
    setStatus(null);
    const res = await dispatchWindowCommand({
      kind: "world_misc_op",
      op: "blink",
      target_id: placeId,
      aux_id: null,
      flag: null,
    });
    setBusy(false);
    setStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
  };

  const handleWatchObserver = async (): Promise<void> => {
    setBusy(true);
    setStatus(null);
    const watchKind = placeId.length > 0 ? "place" : sectId.length > 0 ? "sect" : "place";
    const targetId = placeId.length > 0 ? placeId : sectId.length > 0 ? sectId : provinceId;
    const res = await dispatchWindowCommand({
      kind: "observer_watch",
      watch_kind: watchKind,
      target_id: targetId,
      watched: true,
    });
    setBusy(false);
    setStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
  };

  return (
    <div style={menuStyle} className="ttd-kit-card-framed" data-testid="overlay-map_context" role="menu" aria-label={uiText(lang, "Map context menu", "Trình đơn bản đồ")}>
      <div
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, padding: "4px 6px" }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 7, minWidth: 0 }}>
          <img src="/assets/icons/ui/win_places.png" alt="" width={20} height={20} style={{ objectFit: "contain", flexShrink: 0 }} />
          <div style={{ minWidth: 0 }}>
            <div style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-gold-tab)" }}>{uiText(lang, "Map Site", "Địa Điểm")}</div>
            <strong style={{ display: "block", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
              {label}
            </strong>
          </div>
        </div>
        <button type="button" className="ttd-chrome-btn" onClick={onClose} data-testid="btn-close-map_context" aria-label="Close">
          ×
        </button>
      </div>

      <img src="/assets/ui/ornaments/divider_brass_filigree.png" alt="" aria-hidden="true" style={{ width: "100%", height: 6, objectFit: "contain", opacity: 0.7 }} />

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={ROW_BTN_STYLE}
        disabled={busy || !placeId.startsWith("l")}
        title={!placeId.startsWith("l") ? uiText(lang, "No specific place site at cursor.", "Không có địa điểm cụ thể tại đây.") : undefined}
        data-testid="map-ctx-travel"
        onClick={() => void handleTravel()}
      >
        <img src="/assets/icons/symbols/sym_travel.png" alt="" width={15} height={15} />
        <span>{uiText(lang, "Travel Here", "Di Chuyển")}</span>
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={ROW_BTN_STYLE}
        disabled={busy || !placeId.startsWith("l")}
        title={uiText(lang, "Requires holding a Blink Mark.", "Cần sở hữu Độn Ảnh Ấn.")}
        data-testid="map-ctx-blink"
        onClick={() => void handleBlink()}
      >
        <img src="/assets/icons/symbols/sym_travel.png" alt="" width={15} height={15} />
        <span>{uiText(lang, "Blink (Mark)", "Độn Ảnh (Ấn)")}</span>
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={ROW_BTN_STYLE}
        data-testid="map-ctx-inspect"
        onClick={() => {
          playUiCue("button_click");
          if (ctx.tile !== undefined) jumpToProvinceTile(ctx.tile, 8);
          navigateToWindow("provinces", provinceId);
          onClose();
        }}
      >
        <img src="/assets/icons/ui/win_provinces.png" alt="" width={15} height={15} />
        <span>{uiText(lang, "Inspect Province", "Xem Châu / Quận")}</span>
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={ROW_BTN_STYLE}
        data-testid="map-ctx-market"
        onClick={() => {
          playUiCue("button_click");
          navigateToWindow("market", "");
          onClose();
        }}
      >
        <img src="/assets/icons/ui/bubble_market.png" alt="" width={15} height={15} />
        <span>{uiText(lang, "Open Market", "Mở Phường Thị")}</span>
      </button>

      {sectId.startsWith("s") && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={ROW_BTN_STYLE}
          data-testid="map-ctx-sect"
          onClick={() => {
            playUiCue("button_click");
            navigateToWindow("sect", sectId);
            onClose();
          }}
        >
          <img src="/assets/icons/ui/win_sect.png" alt="" width={15} height={15} />
          <span>{uiText(lang, "Open Sect", "Mở Tông Môn")}</span>
        </button>
      )}

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={ROW_BTN_STYLE}
        data-testid="map-ctx-places"
        onClick={() => {
          playUiCue("button_click");
          if (ctx.onOpenPlaces !== undefined) ctx.onOpenPlaces(placeId || provinceId);
          else if (sim.client !== null) sim.openOverlay("places_panel", placeId || provinceId);
          onClose();
        }}
      >
        <img src="/assets/icons/ui/bubble_explore.png" alt="" width={15} height={15} />
        <span>{uiText(lang, "Explore / Places Atlas", "Thám Hiểm / Địa Chí")}</span>
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={ROW_BTN_STYLE}
        data-testid="map-ctx-abode"
        onClick={() => {
          playUiCue("button_click");
          navigateToWindow("abode", placeId || provinceId);
          onClose();
        }}
      >
        <img src="/assets/icons/ui/bubble_abode.png" alt="" width={15} height={15} />
        <span>{uiText(lang, "Claim / Open Abode", "Động Phủ")}</span>
      </button>

      <button type="button" className="ttd-btn ttd-btn-compact" style={ROW_BTN_STYLE} disabled={busy} data-testid="map-ctx-watch" onClick={() => void handleWatchObserver()}>
        <img src="/assets/icons/ui/badge_watch_star.png" alt="" width={15} height={15} />
        <span>{uiText(lang, "Watch in Observer", "Theo Dõi Quan Sát")}</span>
      </button>

      <button type="button" className="ttd-btn ttd-btn-compact" style={ROW_BTN_STYLE} disabled={busy} data-testid="map-ctx-pin" onClick={() => void handlePinOutliner()}>
        <img src="/assets/icons/ui/status_star.png" alt="" width={15} height={15} />
        <span>{uiText(lang, "Pin to Outliner", "Ghim Vào Danh Mục")}</span>
      </button>

      {status !== null && (
        <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"} data-testid="map-ctx-status">
          {status.errorCode !== null ? `${status.errorCode}: ` : ""}
          {status.message}
        </div>
      )}
    </div>
  );
}

export default MapContextMenu;
