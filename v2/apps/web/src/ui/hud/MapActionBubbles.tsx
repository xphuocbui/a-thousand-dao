/**
 * On-map floating local action bubbles (`map_bubble.gd` / `map_view.gd:564-595`).
 *
 * Appears around the player's current location when zoomed in (`pxPerTile >= 8.0`),
 * providing 1-click access to Market, People, Sect, Work, Explore, and Abode with
 * count badges and shared Rosewood tooltips.
 */

import { useEffect, useState, type CSSProperties } from "react";
import type { PlaceDetailView } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import {
  ACTION_BUBBLE_MIN_ZOOM_PX,
  buildLocalActionBubbles,
  type LocalActionBubbleKind,
} from "../../render/map/map_markers.js";
import { fetchWindowView } from "../components/window_runtime.js";
import { uiText, type UiLang } from "../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";

export interface MapActionBubblesProps {
  readonly screenPos: readonly [number, number] | null;
  readonly pxPerTile: number;
  readonly placeId: string;
  readonly sectId?: string | null;
  readonly hasMarket: boolean;
  readonly residentCount: number;
  readonly hasSect: boolean;
  readonly hasAbodeHere: boolean;
  readonly observerMode: boolean;
  readonly hidden?: boolean;
  readonly locale: string;
  readonly sampleAnchor?: () => { readonly screenPos: readonly [number, number] | null; readonly pxPerTile: number };
  readonly onActivate: (kind: LocalActionBubbleKind, placeId: string, sectId?: string | null) => void;
}

const BUBBLE_LABELS: Readonly<
  Record<LocalActionBubbleKind, { readonly en: string; readonly vi: string; readonly zh: string; readonly tipEn: string; readonly tipVi: string; readonly tipZh: string }>
> = {
  market: {
    en: "Market", vi: "Phường thị", zh: "坊市",
    tipEn: "Open the local market to trade goods and showcase treasures.",
    tipVi: "Mở phường thị địa phương để giao dịch vật phẩm.",
    tipZh: "打开当地坊市交易灵物与特产。",
  },
  people: {
    en: "People", vi: "Nhân vật", zh: "修士",
    tipEn: "Inspect cultivators currently staying at this place.",
    tipVi: "Xem các tu sĩ đang hiện diện tại địa điểm này.",
    tipZh: "查看当前驻留于此地的修士。",
  },
  sect: {
    en: "Sect", vi: "Tông môn", zh: "宗门",
    tipEn: "Open the controlling sect's hall and affairs.",
    tipVi: "Mở thông tin và sự vụ của tông môn sở tại.",
    tipZh: "打开所属宗门殿堂与事务。",
  },
  work: {
    en: "Work", vi: "Nhiệm vụ", zh: "历练",
    tipEn: "Compare seasonal focus options and mission work here.",
    tipVi: "So sánh trọng tâm mùa vụ và nhận nhiệm vụ tại đây.",
    tipZh: "对比本季修行重心与当地历练任务。",
  },
  explore: {
    en: "Explore", vi: "Thám hiểm", zh: "探索",
    tipEn: "Compare seasonal exploration focus and risks in this area.",
    tipVi: "So sánh lựa chọn thám hiểm và mức nguy hiểm quanh đây.",
    tipZh: "查看并选择周边探索重心与风险。",
  },
  abode: {
    en: "Abode", vi: "Động phủ", zh: "洞府",
    tipEn: "Enter your cave abode anchored at this location.",
    tipVi: "Vào động phủ của bạn tại địa điểm này.",
    tipZh: "进入设于此处的洞府。",
  },
};

const BUBBLE_BTN_STYLE: CSSProperties = {
  position: "absolute",
  transform: "translate(-50%, -50%)",
  width: 34,
  height: 34,
  borderRadius: "50%",
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  backgroundColor: "var(--ttd-lacquer-deep)",
  border: "1.5px solid var(--ttd-brass-bright)",
  boxShadow: "0 4px 12px var(--ttd-shadow)",
  color: "var(--ttd-gold-text)",
  cursor: "pointer",
  pointerEvents: "auto",
  padding: 0,
};

const COUNT_BADGE_STYLE: CSSProperties = {
  position: "absolute",
  right: -4,
  bottom: -4,
  minWidth: 16,
  minHeight: 16,
  padding: "1px 4px",
  borderRadius: 8,
  backgroundColor: "var(--ttd-crimson-lacquer)",
  border: "1px solid var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  lineHeight: 1,
};

/** Floating on-map action bubbles projected around the player's current location when zoomed in. */
export function MapActionBubbles({
  screenPos,
  pxPerTile,
  placeId,
  sectId = null,
  hasMarket,
  residentCount,
  hasSect,
  hasAbodeHere,
  observerMode,
  hidden = false,
  locale,
  sampleAnchor,
  onActivate,
}: MapActionBubblesProps) {
  const [liveAnchor, setLiveAnchor] = useState<{
    readonly screenPos: readonly [number, number] | null;
    readonly pxPerTile: number;
  } | null>(null);
  const [liveResidentCount, setLiveResidentCount] = useState<number | null>(null);

  useEffect(() => {
    setLiveAnchor(null);
  }, [screenPos?.[0], screenPos?.[1], pxPerTile]);

  useEffect(() => {
    if (hidden || observerMode || !/^l\d+$/i.test(placeId)) {
      setLiveResidentCount(null);
      return undefined;
    }
    let cancelled = false;
    void fetchWindowView<PlaceDetailView & { readonly kind: "place_detail" }>(
      { kind: "place_detail", place_id: placeId },
      { autoImportWorld: false },
    )
      .then((place) => {
        if (!cancelled) setLiveResidentCount(Math.max(0, place.resident_count));
      })
      .catch(() => {
        if (!cancelled) setLiveResidentCount(null);
      });
    return () => { cancelled = true; };
  }, [hidden, observerMode, placeId]);

  useEffect(() => {
    if (hidden || sampleAnchor === undefined || typeof window === "undefined") return undefined;
    let rafId = 0;
    let disposed = false;
    let activeUntilMs = 0;
    const heldKeys = new Set<string>();
    const sampleNow = (): void => {
      const next = sampleAnchor();
      setLiveAnchor((prev) => {
        if (
          prev !== null &&
          prev.pxPerTile === next.pxPerTile &&
          prev.screenPos?.[0] === next.screenPos?.[0] &&
          prev.screenPos?.[1] === next.screenPos?.[1]
        ) {
          return prev;
        }
        return next;
      });
    };
    const tick = (): void => {
      rafId = 0;
      if (disposed) return;
      sampleNow();
      if (heldKeys.size > 0 || performance.now() < activeUntilMs) {
        rafId = window.requestAnimationFrame(tick);
      }
    };
    const startLoop = (durationMs = 0): void => {
      if (durationMs > 0) activeUntilMs = Math.max(activeUntilMs, performance.now() + durationMs);
      if (rafId === 0) rafId = window.requestAnimationFrame(tick);
    };
    const onPointerMove = (ev: PointerEvent): void => {
      if (ev.buttons !== 0) startLoop(120);
    };
    const onKeyDown = (ev: KeyboardEvent): void => {
      if (ev.key.startsWith("Arrow") || ev.key === "+" || ev.key === "-" || ev.key === "=") {
        heldKeys.add(ev.key);
        startLoop(250);
      }
    };
    const onKeyUp = (ev: KeyboardEvent): void => {
      heldKeys.delete(ev.key);
      startLoop(250);
    };
    const onGlide = (): void => startLoop(650);
    const onPointerUp = (): void => startLoop(300);
    window.addEventListener("pointermove", onPointerMove, { passive: true });
    window.addEventListener("pointerup", onPointerUp, { passive: true });
    window.addEventListener("wheel", onGlide, { passive: true });
    window.addEventListener("keydown", onKeyDown, { passive: true });
    window.addEventListener("keyup", onKeyUp, { passive: true });
    window.addEventListener("resize", onGlide, { passive: true });
    startLoop(450);
    return () => {
      disposed = true;
      if (rafId !== 0) window.cancelAnimationFrame(rafId);
      window.removeEventListener("pointermove", onPointerMove);
      window.removeEventListener("pointerup", onPointerUp);
      window.removeEventListener("wheel", onGlide);
      window.removeEventListener("keydown", onKeyDown);
      window.removeEventListener("keyup", onKeyUp);
      window.removeEventListener("resize", onGlide);
    };
  }, [hidden, sampleAnchor]);

  const activeScreenPos = liveAnchor !== null ? liveAnchor.screenPos : screenPos;
  const activePxPerTile = liveAnchor !== null ? liveAnchor.pxPerTile : pxPerTile;
  const resolvedResidentCount = liveResidentCount ?? residentCount;
  if (hidden || activeScreenPos === null || activePxPerTile < ACTION_BUBBLE_MIN_ZOOM_PX) return null;
  const bubbles = buildLocalActionBubbles({
    pxPerTile: activePxPerTile,
    placeId,
    hasMarket,
    residentCount: resolvedResidentCount,
    hasSect,
    hasAbodeHere,
    observerMode,
  });
  if (bubbles.length === 0) return null;

  const lang: UiLang = locale === "vi" || locale === "zh_CN" ? locale : "en";

  return (
    <div
      style={{ position: "absolute", inset: 0, pointerEvents: "none", zIndex: 18 }}
      data-testid="map-action-bubbles"
    >
      {bubbles.map((b) => {
        const meta = BUBBLE_LABELS[b.kind];
        const title = uiText(lang, meta.en, meta.vi, meta.zh);
        const body = uiText(lang, meta.tipEn, meta.tipVi, meta.tipZh);
        const tipProps = createTooltipTriggerProps<HTMLButtonElement>({
          entityKey: `ui:map_bubble:${b.kind}:${b.placeId}`,
          inlineFallback: buildInlineTooltip(`ui:map_bubble:${b.kind}`, title, body),
        });
        return (
          <button
            key={b.kind}
            type="button"
            style={{
              ...BUBBLE_BTN_STYLE,
              left: Math.round(activeScreenPos[0] + b.offsetPx[0]),
              top: Math.round(activeScreenPos[1] + b.offsetPx[1]),
            }}
            aria-label={title}
            data-testid={`map-bubble-${b.kind}`}
            onClick={() => {
              playUiCue("button_click");
              onActivate(b.kind, b.placeId, sectId);
            }}
            {...tipProps}
          >
            <img src={b.iconUrl} alt="" width={18} height={18} style={{ objectFit: "contain" }} />
            {b.count > 0 && (
              <span style={COUNT_BADGE_STYLE} data-testid={`map-bubble-count-${b.kind}`}>
                {b.count > 99 ? "99+" : b.count}
              </span>
            )}
          </button>
        );
      })}
    </div>
  );
}
