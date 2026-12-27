/**
 * Auto-registered `map_context` right-click context menu overlay.
 *
 * Crisp Song-Ming rosewood anchored menu matching `map_context_menu.gd` with
 * verified painted icons and strictly separated clicked-subject vs province-seat
 * eligibility (`./map_context_actions.ts`). Uses `var(--ttd-z-map-context)` (`IC-M4-03`)
 * and strictly painted art + CSS theme variables.
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import type { AbodeDetailView, CharacterView, DaoDoView, FrontendBlock, ProvinceDetailView } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { trUiText } from "../../l10n/index.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { useSimSession } from "../hud/use_world_session.js";
import { UI_OUTLINER_PINS_MAX } from "../shell/ui_windows_config.js";
import { useModalFocusTrap } from "./modal_focus.js";
import { formatCleanAckToast } from "./event_modal_helpers.js";
import {
  MAP_CONTEXT_DEV_TOP_SAFE_Y, MAP_CONTEXT_RIGHT_DRAG_PX, MAP_CONTEXT_TOP_BAR_SAFE_Y,
  buildUpdatedOutlinerPins, computeMapContextActions, computeMapContextPosition, ctxText,
  formatMapContextSubtitle, hasBlinkMarkCapability, parseMapContextPayload,
  resolveMapContextDisabledReasons, shouldAllowOutsideRepick,
} from "./map_context_actions.js";
import { ERROR_NOTICE_STYLE, NOTICE_STYLE, dispatchWindowCommand, fetchWindowView, formatUserCommandError, getWindowL10n, jumpToProvinceTile, navigateToWindow, useWindowLocale, type WindowCommandResult } from "../components/index.js";
import { buildInlineTooltip, useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";

export const overlay: OverlayMeta = {
  id: "map_context",
  zLayer: "modal",
};

const ROW_BTN_STYLE: CSSProperties = {
  width: "100%", display: "flex", alignItems: "center", gap: 8, textAlign: "left", padding: "6px 9px", fontSize: "var(--ttd-text-compact)",
};

interface MenuRowProps {
  readonly testId: string; readonly icon: string; readonly label: string;
  readonly disabled?: boolean | undefined; readonly disabledReason?: string | undefined; readonly onClick: () => void;
}

function MenuRow({ testId, icon, label, disabled = false, disabledReason, onClick }: MenuRowProps) {
  const tipKey = `ui:map_ctx:${testId}`;
  const hasTip = disabled && disabledReason !== undefined && disabledReason.length > 0;
  const triggerProps = useTooltipTrigger<HTMLDivElement>({
    entityKey: tipKey,
    inlineFallback: hasTip ? buildInlineTooltip(tipKey, label, disabledReason) : undefined,
    disabled: !hasTip,
    placement: "right",
  });
  return (
    <div style={{ width: "100%" }} {...triggerProps}>
      <button type="button" role="menuitem" className="ttd-btn ttd-btn-compact" style={ROW_BTN_STYLE} disabled={disabled} data-testid={testId} onClick={onClick}>
        <img src={icon} alt="" width={15} height={15} />
        <span>{label}</span>
      </button>
    </div>
  );
}

function MapContextMenu({ subject, payload, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const sim = useSimSession();
  const menuRef = useRef<HTMLDivElement | null>(null);
  const mountedRef = useRef(true);
  const openSeqRef = useRef(0);
  const prevOpenKeyRef = useRef<string | null>(null);
  const rightDownPosRef = useRef<{ x: number; y: number } | null>(null);
  const rightDraggedRef = useRef(false);
  const rightDragSuppressUntilRef = useRef(0);
  useModalFocusTrap(menuRef);

  useEffect(() => {
    mountedRef.current = true;
    return () => { mountedRef.current = false; };
  }, []);

  const ctx = parseMapContextPayload(payload);
  const devMode =
    typeof window !== "undefined" && new URLSearchParams(window.location.search).get("dev") === "1";
  const [status, setStatus] = useState<WindowCommandResult | null>(null);
  const [busy, setBusy] = useState(false);
  const [resolvedSeatId, setResolvedSeatId] = useState("");
  const [provinceSubtitle, setProvinceSubtitle] = useState("");
  const [pinnedIds, setPinnedIds] = useState<readonly string[]>([]);
  const [playerLocationId, setPlayerLocationId] = useState<string | null>(null);
  const [playerAbodePlaceId, setPlayerAbodePlaceId] = useState<string | null>(null);
  const [playerHasBlinkMark, setPlayerHasBlinkMark] = useState(false);
  const [vp, setVp] = useState(() => ({
    w: typeof window !== "undefined" ? window.innerWidth : 1280,
    h: typeof window !== "undefined" ? window.innerHeight : 720,
  }));

  const rawProvinceId = ctx.provinceId?.trim() || (subject.startsWith("v") ? subject : "");
  const rawClickedPlaceId = ctx.placeId?.trim() || (subject.startsWith("l") ? subject : "");
  const openKey = `${subject}|${rawProvinceId}|${rawClickedPlaceId}|${ctx.x ?? ""}|${ctx.y ?? ""}`;
  if (prevOpenKeyRef.current !== openKey) {
    prevOpenKeyRef.current = openKey;
    openSeqRef.current += 1;
  }
  const actions = computeMapContextActions({
    subject,
    ctx,
    provinceSeatId: resolvedSeatId,
    observerModeActive: sim.observerModeActive,
    playerLocationId,
    playerAbodePlaceId,
    playerHasBlinkMark,
  });

  const isOceanTile = actions.clickedPlaceId.length === 0 && actions.provinceId.length === 0;
  const label =
    ctx.label ??
    (subject.length > 0
      ? subject
      : actions.provinceId ||
        (isOceanTile
          ? trUiText(lang, "Open Sea", "Biển Khơi", "茫茫海域", getWindowL10n())
          : ctxText("ui.map.context.site_fallback", "Map Site", "Địa Điểm", "地图地点")));
  const isPinned = actions.pinId.length > 0 && pinnedIds.includes(actions.pinId);

  // Reset transient command status whenever the menu re-opens (`openSeqRef` bumped synchronously above, `RC16-7A-P2-02`).
  useEffect(() => {
    setStatus(null);
    setBusy(false);
  }, [openKey]);

  useEffect(() => {
    let cancelled = false;
    setResolvedSeatId("");
    setProvinceSubtitle("");
    setPlayerLocationId(null);
    setPlayerAbodePlaceId(null);
    setPlayerHasBlinkMark(false);
    void fetchWindowView<{ readonly kind: "frontend_state"; readonly frontend: FrontendBlock }>({ kind: "frontend_state" })
      .then((res) => { if (!cancelled) setPinnedIds(res.frontend.outliner_pins); })
      .catch(() => { if (!cancelled) setPinnedIds([]); });
    if (rawProvinceId.startsWith("v")) {
      void fetchWindowView<ProvinceDetailView & { readonly kind: "province_detail" }>({
        kind: "province_detail",
        province_id: rawProvinceId,
      })
        .then((res) => {
          if (cancelled) return;
          setProvinceSubtitle(formatMapContextSubtitle(res.owner_sect_name, res.region_name));
          if (rawClickedPlaceId.length === 0) {
            const seat = res.places.find((p) => p.kind.includes("seat")) ?? res.places[0];
            if (seat !== undefined) setResolvedSeatId(seat.id);
          }
        })
        .catch(() => {
          if (!cancelled) {
            setResolvedSeatId("");
            setProvinceSubtitle("");
          }
        });
    }
    if (!sim.observerModeActive) {
      void fetchWindowView<CharacterView & { readonly kind: "character_detail" }>({ kind: "character_detail", person_id: null })
        .then((res) => { if (!cancelled && res.is_player) setPlayerLocationId(res.location_id); })
        .catch(() => { if (!cancelled) setPlayerLocationId(null); });
      void fetchWindowView<AbodeDetailView & { readonly kind: "abode_detail" }>({ kind: "abode_detail" })
        .then((res) => { if (!cancelled) setPlayerAbodePlaceId(res.has_abode ? res.place_id : null); })
        .catch(() => { if (!cancelled) setPlayerAbodePlaceId(null); });
      void fetchWindowView<DaoDoView & { readonly kind: "dao_do_state" }>({ kind: "dao_do_state", person_id: null })
        .then((res) => { if (!cancelled && res.is_player) setPlayerHasBlinkMark(hasBlinkMarkCapability(res)); })
        .catch(() => { if (!cancelled) setPlayerHasBlinkMark(false); });
    }
    return () => { cancelled = true; };
  }, [rawProvinceId, rawClickedPlaceId, sim.observerModeActive, sim.revision]);

  // Track window RMB movement/release across menu and HUD boundaries (`RC7A-P2-03`).
  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onMove = (ev: PointerEvent): void => {
      const down = rightDownPosRef.current;
      if (down !== null && Math.hypot(ev.clientX - down.x, ev.clientY - down.y) > MAP_CONTEXT_RIGHT_DRAG_PX) {
        rightDraggedRef.current = true;
        rightDownPosRef.current = null;
      }
    };
    const onUp = (ev: PointerEvent): void => {
      if (ev.button !== 2) return;
      const down = rightDownPosRef.current;
      const moved =
        rightDraggedRef.current ||
        (down !== null && Math.hypot(ev.clientX - down.x, ev.clientY - down.y) > MAP_CONTEXT_RIGHT_DRAG_PX);
      if (moved) rightDragSuppressUntilRef.current = performance.now() + 250;
      rightDownPosRef.current = null;
      rightDraggedRef.current = false;
    };
    const onClearRight = (): void => {
      rightDownPosRef.current = null;
      rightDraggedRef.current = false;
    };
    window.addEventListener("pointermove", onMove);
    window.addEventListener("pointerup", onUp);
    window.addEventListener("pointercancel", onClearRight);
    window.addEventListener("blur", onClearRight);
    return () => {
      window.removeEventListener("pointermove", onMove);
      window.removeEventListener("pointerup", onUp);
      window.removeEventListener("pointercancel", onClearRight);
      window.removeEventListener("blur", onClearRight);
    };
  }, []);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onResize = (): void => setVp({ w: window.innerWidth, h: window.innerHeight });
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);

  const [menuPos, setMenuPos] = useState<{ readonly left: number; readonly top: number }>(() =>
    computeMapContextPosition(ctx.x, ctx.y, 296, 420, vp.w, vp.h, devMode),
  );

  // Re-clamp menu position whenever rendered dimensions change (async rows/status, `RC7A-P3-03`).
  useEffect(() => {
    const el = menuRef.current;
    const updatePos = (): void => {
      const w = el ? Math.max(296, el.getBoundingClientRect().width) : 296;
      const h = el ? el.getBoundingClientRect().height : 420;
      setMenuPos(computeMapContextPosition(ctx.x, ctx.y, w, h, vp.w, vp.h, devMode));
    };
    updatePos();
    if (el === null || typeof ResizeObserver === "undefined") return undefined;
    const obs = new ResizeObserver(updatePos);
    obs.observe(el);
    return () => obs.disconnect();
  }, [ctx.x, ctx.y, devMode, status, vp.h, vp.w]);

  const minTopInset = devMode ? MAP_CONTEXT_DEV_TOP_SAFE_Y : MAP_CONTEXT_TOP_BAR_SAFE_Y;
  const bottomMarginInset = vp.h >= 600 ? 64 : 12;
  const menuStyle: CSSProperties = {
    position: "fixed",
    left: menuPos.left,
    top: menuPos.top,
    minWidth: 296,
    maxWidth: 360,
    maxHeight: `calc(100vh - ${minTopInset + bottomMarginInset}px)`,
    overflowY: "auto",
    zIndex: "calc(var(--ttd-z-map-context, 71) + 1)",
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

  const subjectTagKind: "place" | "province" | "ocean" =
    actions.clickedPlaceId.length > 0 ? "place" : actions.provinceId.length > 0 ? "province" : "ocean";
  const subjectTagLabel =
    subjectTagKind === "place"
      ? ctxText("ui.map.context.tag_place", "Place", "Địa điểm", "地点")
      : subjectTagKind === "province"
        ? ctxText("ui.map.context.tag_province", "Province", "Châu quận", "州郡")
        : trUiText(lang, "Ocean", "Biển khơi", "海域", getWindowL10n());
  const subjectTagBg =
    subjectTagKind === "place"
      ? "var(--ttd-lacquer-header)"
      : subjectTagKind === "province"
        ? "var(--ttd-codex-known-bg, var(--ttd-lacquer-deep))"
        : "var(--ttd-qi-pill-bg, var(--ttd-lacquer-deep))";

  const finishMenuAction = (res: WindowCommandResult, seq: number, fallbackToast?: string): void => {
    if (!mountedRef.current || openSeqRef.current !== seq) return;
    setBusy(false);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) {
      const cleanToast = formatCleanAckToast(res.message, lang, fallbackToast);
      if (cleanToast.length > 0 && typeof window !== "undefined") {
        window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "notice", title: cleanToast } }));
      }
      onClose();
    } else {
      setStatus(res);
    }
  };

  const handlePinOutliner = async (): Promise<void> => {
    if (actions.pinId.length === 0) return;
    const seq = openSeqRef.current;
    setBusy(true);
    setStatus(null);
    try {
      const fReply = await fetchWindowView<{ readonly kind: "frontend_state"; readonly frontend: FrontendBlock }>({
        kind: "frontend_state",
      });
      if (!mountedRef.current || openSeqRef.current !== seq) return;
      const updated = buildUpdatedOutlinerPins(fReply.frontend, actions.pinId, UI_OUTLINER_PINS_MAX);
      if (updated.capped) {
        playUiCue("refusal");
        setStatus({
          ok: false,
          message: ctxText(
            "ui.map.context.pin_limit_reached",
            "Pin limit reached (12/12). Unpin an item first.",
            "Đã đạt giới hạn ghim (12/12). Hãy bỏ ghim một mục trước.",
            "已达固定上限（12/12），请先取消固定一项。",
          ),
          errorCode: "pin_cap",
        });
        return;
      }
      const res = await dispatchWindowCommand({
        kind: "update_frontend",
        frontend: {
          ...fReply.frontend,
          outliner_pins: [...updated.nextPins],
          outliner_pins_structured: [...updated.nextStructured],
        },
      });
      if (!mountedRef.current || openSeqRef.current !== seq) return;
      if (res.ok) setPinnedIds(updated.nextPins);
      setStatus(res);
      playUiCue(res.ok ? "button_click" : "refusal");
    } catch (err: unknown) {
      if (!mountedRef.current || openSeqRef.current !== seq) return;
      playUiCue("refusal");
      setStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "pin_failed" });
    } finally {
      if (mountedRef.current && openSeqRef.current === seq) setBusy(false);
    }
  };

  const runGuardedAction = async (
    allowed: boolean,
    refusal: { readonly code: string; readonly key: string; readonly en: string; readonly vi: string; readonly zh: string },
    cmd: Parameters<typeof dispatchWindowCommand>[0],
  ): Promise<void> => {
    if (!allowed) {
      playUiCue("refusal");
      setStatus({ ok: false, message: ctxText(refusal.key, refusal.en, refusal.vi, refusal.zh), errorCode: refusal.code });
      return;
    }
    const seq = openSeqRef.current;
    setBusy(true);
    setStatus(null);
    finishMenuAction(await dispatchWindowCommand(cmd), seq);
  };

  const handleTravel = () => runGuardedAction(
    actions.canTravel,
    { code: "invalid_place", key: "ui.map.context.travel_invalid", en: "Select a specific distant place site to travel.", vi: "Hãy chọn một địa điểm cụ thể khác để di chuyển.", zh: "请选择具体的其他地点前往。" },
    { kind: "run_turn_verb", verb: { kind: "travel" }, count: 1, target_id: actions.clickedPlaceId },
  );

  const handleBlink = () => runGuardedAction(
    actions.canBlink,
    { code: "no_blink_mark", key: "ui.map.context.blink_requires_mark", en: "Requires holding a Blink Mark and selecting another place.", vi: "Cần sở hữu Độn Ảnh Ấn và chọn địa điểm khác.", zh: "需要持有缩地印记并选择其他地点。" },
    { kind: "world_misc_op", op: "blink", target_id: actions.clickedPlaceId, aux_id: null, flag: null },
  );

  const handleTeleport = () => runGuardedAction(
    actions.canTeleport,
    { code: "no_teleport_array", key: "ui.map.context.teleport_requires_array", en: "Requires standing at a Teleport Array and selecting another array.", vi: "Cần đứng tại Truyền Tống Trận và chọn trận khác.", zh: "需要身处传送阵并选择另一座传送阵。" },
    { kind: "world_misc_op", op: "teleport", target_id: actions.clickedPlaceId, aux_id: null, flag: null },
  );

  const handleWatchObserver = () => runGuardedAction(
    actions.canWatchTarget && actions.watchTargetKind !== null,
    { code: "invalid_watch_target", key: "ui.map.context.watch_invalid", en: "Select a specific place site or sect to watch.", vi: "Hãy chọn địa điểm cụ thể hoặc tông môn để theo dõi.", zh: "请选择具体地点或宗门进行关注。" },
    { kind: "observer_watch", watch_kind: actions.watchTargetKind ?? "place", target_id: actions.watchTargetId, watched: true },
  );

  const disabledReasons = resolveMapContextDisabledReasons(actions, sim.observerModeActive);
  const travelLabel = ctxText("ui.map.travel_here", "Travel here", "Đi tới đây", "前往此处");
  const blinkLabel = ctxText("ui.map.context.blink", "Blink (Mark)", "Độn Ảnh (Ấn)", "缩地（印记）");
  const teleportLabel = ctxText("ui.map.context.teleport", "Teleport (Array)", "Truyền Tống (Trận)", "阵法传送");
  const abodeLabel = actions.isPlayerAbode
    ? ctxText("ui.map.context.open_abode", "Open Abode", "Mở Động Phủ", "进入洞府")
    : ctxText("ui.map.context.claim_abode", "Claim Abode", "Khai Tịch Động Phủ", "开辟洞府");

  return (
    <div
      role="presentation"
      style={{
        position: "fixed",
        inset: 0,
        zIndex: "var(--ttd-z-map-context, 71)",
        background: "transparent",
        pointerEvents: "auto",
      }}
      onClick={onClose}
      onPointerDownCapture={(ev) => {
        if (ev.button === 2) {
          rightDownPosRef.current = { x: ev.clientX, y: ev.clientY };
          rightDraggedRef.current = false;
          rightDragSuppressUntilRef.current = 0;
        }
      }}
      onContextMenu={(ev) => {
        ev.preventDefault();
        const { clientX, clientY } = ev;
        const suppressedByDrag =
          rightDraggedRef.current ||
          performance.now() <= rightDragSuppressUntilRef.current;
        const downPos = rightDownPosRef.current;
        rightDownPosRef.current = null;
        rightDraggedRef.current = false;
        rightDragSuppressUntilRef.current = 0;
        onClose();
        if (typeof window !== "undefined") {
          window.setTimeout(() => {
            const hit =
              typeof document !== "undefined" && typeof document.elementFromPoint === "function"
                ? document.elementFromPoint(clientX, clientY)
                : null;
            if (!shouldAllowOutsideRepick({ rightDragged: suppressedByDrag, downPos, clientX, clientY, hitElement: hit })) {
              return;
            }
            window.dispatchEvent(new CustomEvent("ttd:map-context-repick", { detail: { clientX, clientY } }));
          }, 0);
        }
      }}
      data-testid="overlay-map_context-backdrop"
    >
      <div
        ref={menuRef}
        style={menuStyle}
        className="ttd-kit-card-framed"
        data-testid="overlay-map_context"
        role="menu"
        aria-label={ctxText("ui.map.context.menu_label", "Map context menu", "Trình đơn bản đồ", "地图右键菜单")}
        onClick={(ev) => ev.stopPropagation()}
        onPointerDown={(ev) => ev.stopPropagation()}
        onContextMenu={(ev) => { ev.preventDefault(); ev.stopPropagation(); }}
        onKeyDown={(ev) => {
          if (ev.key !== "ArrowDown" && ev.key !== "ArrowUp" && ev.key !== "Home" && ev.key !== "End") return;
          const buttons = Array.from(ev.currentTarget.querySelectorAll<HTMLButtonElement>("button:not([disabled])"));
          if (buttons.length === 0) return;
          ev.preventDefault();
          const curIdx = buttons.indexOf(document.activeElement as HTMLButtonElement);
          const nextIdx =
            ev.key === "Home" ? 0
              : ev.key === "End" ? buttons.length - 1
                : ev.key === "ArrowDown" ? (curIdx + 1) % buttons.length
                  : curIdx < 0 ? buttons.length - 1
                    : (curIdx - 1 + buttons.length) % buttons.length;
          buttons[nextIdx]?.focus();
        }}
      >
        <div className="ttd-kit-header-ribbon" style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8, padding: "5px 7px" }}>
          <div style={{ display: "flex", alignItems: "center", gap: 8, minWidth: 0 }}>
            <div style={{ width: 28, height: 28, display: "flex", alignItems: "center", justifyContent: "center", flexShrink: 0, borderRadius: 3, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-deep)" }}>
              <img src="/assets/icons/ui/win_places.png" alt="" width={20} height={20} style={{ objectFit: "contain" }} />
            </div>
            <div style={{ minWidth: 0 }}>
              <span data-testid="map-ctx-subject-pill" data-subject-kind={subjectTagKind} style={{
                display: "inline-block", fontSize: 10, fontWeight: 700, letterSpacing: "0.06em",
                textTransform: "uppercase", padding: "1px 6px", borderRadius: 3, marginBottom: 2,
                backgroundColor: subjectTagBg, border: "1px solid var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)",
              }}>
                {subjectTagLabel}
              </span>
              <strong style={{ display: "block", fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-text)", textShadow: "0 1px 0 var(--ttd-recess), 0 -1px 0 var(--ttd-recess), 1px 0 0 var(--ttd-recess), -1px 0 0 var(--ttd-recess)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {label}
              </strong>
              {provinceSubtitle.length > 0 && (
                <div data-testid="map-ctx-subtitle" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {provinceSubtitle}
                </div>
              )}
            </div>
          </div>
          <button type="button" className="ttd-chrome-btn" onClick={onClose} data-testid="btn-close-map_context" aria-label={ctxText("ui.common.close", "Close", "Đóng", "关闭")}>×</button>
        </div>

        <img src="/assets/ui/ornaments/divider_brass_filigree.png" alt="" aria-hidden="true" style={{ width: "100%", height: 6, objectFit: "contain", opacity: 0.7 }} />

        <MenuRow
          testId="map-ctx-travel" icon="/assets/icons/symbols/sym_travel.png" label={travelLabel}
          disabled={busy || !actions.canTravel}
          disabledReason={disabledReasons.travel}
          onClick={() => void handleTravel()}
        />
        <MenuRow
          testId="map-ctx-blink" icon="/assets/icons/symbols/sym_travel.png" label={blinkLabel}
          disabled={busy || !actions.canBlink}
          disabledReason={disabledReasons.blink}
          onClick={() => void handleBlink()}
        />
        {actions.showTeleportRow && (
          <MenuRow
            testId="map-ctx-teleport" icon="/assets/icons/symbols/sym_travel.png" label={teleportLabel}
            disabled={busy || !actions.canTeleport}
            disabledReason={disabledReasons.teleport}
            onClick={() => void handleTeleport()}
          />
        )}
        {actions.showTileDetails && (
          <MenuRow
            testId="map-ctx-tile-details" icon="/assets/icons/ui/win_provinces.png"
            label={ctxText("ui.map.context.tile_details", "Tile Details", "Chi Tiết Ô Đất", "地块详情")}
            onClick={() => {
              playUiCue("button_click");
              if (ctx.tile !== undefined) jumpToProvinceTile(ctx.tile, 10);
              if (actions.provinceId.length > 0) navigateToWindow("provinces", actions.provinceId);
              onClose();
            }}
          />
        )}
        <MenuRow
          testId="map-ctx-inspect" icon="/assets/icons/ui/win_provinces.png"
          label={ctxText("ui.map.context.inspect_province", "Inspect Province", "Xem Châu / Quận", "查看州郡")}
          disabled={actions.provinceId.length === 0}
          onClick={() => {
            playUiCue("button_click");
            if (ctx.tile !== undefined) jumpToProvinceTile(ctx.tile, 8);
            navigateToWindow("provinces", actions.provinceId);
            onClose();
          }}
        />
        <MenuRow
          testId="map-ctx-market" icon="/assets/icons/ui/bubble_market.png"
          label={ctxText("ui.map.context.open_market", "Open Market", "Mở Phường Thị", "打开坊市")}
          disabled={actions.marketTarget.length === 0}
          disabledReason={disabledReasons.market}
          onClick={() => { playUiCue("button_click"); navigateToWindow("market", actions.marketTarget); onClose(); }}
        />
        {actions.travelerId.length > 0 && (
          <>
            <MenuRow
              testId="map-ctx-traveler-inspect" icon="/assets/icons/ui/win_character.png"
              label={`${ctxText("ui.map.context.inspect_prefix", "Inspect", "Xem", "查看")} ${actions.travelerName}`}
              onClick={() => { playUiCue("button_click"); navigateToWindow("character", actions.travelerId); onClose(); }}
            />
            <MenuRow
              testId="map-ctx-traveler-watch" icon="/assets/icons/ui/badge_watch_star.png"
              label={ctxText("ui.map.context.watch_traveler", "Watch Traveler", "Theo dõi hành khách", "关注行旅修士")}
              disabled={busy}
              onClick={() =>
                void (async () => {
                  const seq = openSeqRef.current;
                  setBusy(true);
                  setStatus(null);
                  const res = await dispatchWindowCommand({ kind: "observer_watch", watch_kind: "person", target_id: actions.travelerId, watched: true });
                  finishMenuAction(res, seq);
                })()
              }
            />
          </>
        )}
        {actions.sectId.startsWith("s") && (
          <MenuRow
            testId="map-ctx-sect" icon="/assets/icons/ui/win_sect.png"
            label={ctxText("ui.map.context.open_sect", "Open Sect", "Mở Tông Môn", "进入宗门")}
            onClick={() => { playUiCue("button_click"); navigateToWindow("sect", actions.sectId); onClose(); }}
          />
        )}
        <MenuRow
          testId="map-ctx-places" icon="/assets/icons/ui/bubble_explore.png"
          label={ctxText("ui.map.context.explore_places", "Explore / Places Atlas", "Thám Hiểm / Địa Chí", "探索 / 地点志")}
          onClick={() => {
            playUiCue("button_click");
            const target = actions.clickedPlaceId || actions.provinceId;
            if (ctx.onOpenPlaces !== undefined) ctx.onOpenPlaces(target);
            else if (sim.client !== null) sim.openOverlay("places_panel", target);
            onClose();
          }}
        />
        <MenuRow
          testId="map-ctx-abode" icon="/assets/icons/ui/bubble_abode.png" label={abodeLabel}
          disabled={busy || !actions.canActAbode}
          disabledReason={disabledReasons.abode}
          onClick={() => { playUiCue("button_click"); navigateToWindow("abode", actions.abodeTileArg); onClose(); }}
        />
        <MenuRow
          testId="map-ctx-watch" icon="/assets/icons/ui/badge_watch_star.png"
          label={ctxText("ui.map.context.watch_observer", "Watch in Observer", "Theo Dõi Quan Sát", "在观想中关注")}
          disabled={busy || !actions.canWatchTarget}
          disabledReason={disabledReasons.watch}
          onClick={() => void handleWatchObserver()}
        />
        <MenuRow
          testId="map-ctx-pin" icon="/assets/icons/ui/status_star.png"
          label={isPinned ? ctxText("ui.map.context.unpin", "Unpin from Outliner", "Bỏ Ghim Khỏi Danh Mục", "从速览取消固定") : ctxText("ui.map.context.pin", "Pin to Outliner", "Ghim Vào Danh Mục", "固定至速览")}
          disabled={busy || actions.pinId.length === 0}
          onClick={() => void handlePinOutliner()}
        />

        {status !== null && (
          <div style={status.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={status.ok ? "status" : "alert"} data-testid="map-ctx-status">
            {status.ok ? (formatCleanAckToast(status.message, lang) || ctxText("ui.common.updated", "Updated.", "Đã cập nhật.", "已更新。")) : formatUserCommandError(status, lang)}
          </div>
        )}
      </div>
    </div>
  );
}

export default MapContextMenu;
