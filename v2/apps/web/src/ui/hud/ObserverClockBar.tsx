/**
 * v1 Observer Mode Z1 Clock Bar (`V19` OB-01, OB-04, `IC-W20-06`).
 *
 * Renders inline beneath `TopHudBar` by default so `top-hud-bar` and
 * `observer-clock-bar` maintain clean zero-overlap bounding geometry at both
 * 1080p and 720p (and supports optional portaling into `#ttd-topbar-observer-slot`
 * when `portalIntoTopbar` is enabled). Renders wide-viewport labeled controls
 * (`Resume`/`Pause`, `+1`, `Watch n/32`, `Thiên Đạo`, `Ratings preview`, active
 * dynamic era pill).
 */

import { useEffect, useState, type CSSProperties } from "react";
import { createPortal } from "react-dom";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import {
  buildInlineTooltip,
  createTooltipTriggerProps,
  useTooltipTrigger,
} from "../tooltip/use_tooltip_trigger.js";
import {
  isCoveredByHigherSurface,
  isImeComposingEvent,
  isTextInputActive,
  isTopHudPopoverEsc,
  registerHudPopoverEsc,
} from "../input/input_guards.js";

export type ObserverClockSpeed = "pause" | "1x" | "4x" | "10x";

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

const BTN_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 5,
  height: 28,
  padding: "0 8px",
  borderRadius: 2,
  backgroundColor: "var(--ttd-lacquer-elevated)",
  border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-caption)",
  fontWeight: 600,
  cursor: "pointer",
  whiteSpace: "nowrap",
};

const BTN_ACTIVE_STYLE: CSSProperties = {
  ...BTN_STYLE,
  backgroundColor: "var(--ttd-tab-active-bg)",
  borderColor: "var(--ttd-brass-bright)",
  color: "var(--ttd-gold-tab)",
};

const TOPBAR_OBSERVER_SLOT_ID = "ttd-topbar-observer-slot";

export interface ObserverClockBarProps {
  readonly speed: ObserverClockSpeed;
  readonly dateLabel: string;
  readonly eraLabel?: string;
  readonly watchCount: number;
  readonly watchCap?: number;
  readonly busy?: boolean;
  readonly peekOnly?: boolean;
  readonly sandboxMode?: boolean;
  readonly runUntilActive?: boolean;
  readonly portalIntoTopbar?: boolean;
  readonly locale?: string;
  readonly onSelectSpeed: (speed: ObserverClockSpeed) => void;
  readonly onStep: () => void;
  readonly onRunUntil?: (predicate: string) => void;
  readonly onExitPeek?: () => void;
  readonly onToggleWatchlist: () => void;
  readonly onOpenLegends?: () => void;
  readonly onToggleGodDrawer?: () => void;
  readonly onOpenFinder?: () => void;
  readonly onOpenRankings?: () => void;
}

/** Z1 Observer Clock Bar portaled into `#ttd-topbar-observer-slot` with safe inline fallback. */
export function ObserverClockBar({
  speed,
  dateLabel,
  eraLabel,
  watchCount,
  watchCap = 32,
  busy = false,
  peekOnly = false,
  sandboxMode = false,
  runUntilActive = false,
  portalIntoTopbar = false,
  locale = "en",
  onSelectSpeed,
  onStep,
  onRunUntil,
  onExitPeek,
  onToggleWatchlist,
  onOpenLegends,
  onToggleGodDrawer,
  onOpenFinder,
  onOpenRankings,
}: ObserverClockBarProps) {
  const [menuOpen, setMenuOpen] = useState(false);
  const [slotEl, setSlotEl] = useState<HTMLElement | null>(null);
  const clockDisabled = busy || peekOnly;
  const peekTip = obsText(
    locale,
    "Observer Peek is read-only — detach to observer or return to mortal play to advance seasons.",
    "Quan Sát Tạm chỉ đọc — tách sang Quan Sát hoặc quay lại phàm trần để qua mùa.",
    "观想预览为只读模式——脱离角色或返回凡尘后方可推进季节。",
  );
  const disabledStyle: CSSProperties = { ...BTN_STYLE, opacity: 0.55, cursor: "not-allowed" };

  useEffect(() => {
    if (!portalIntoTopbar || typeof document === "undefined") {
      setSlotEl(null);
      return undefined;
    }
    const findSlot = () => {
      const el = document.getElementById(TOPBAR_OBSERVER_SLOT_ID);
      setSlotEl((prev) => (prev === el ? prev : el));
    };
    findSlot();
    const obs = new MutationObserver(findSlot);
    obs.observe(document.body, { childList: true, subtree: true });
    return () => obs.disconnect();
  }, [portalIntoTopbar]);

  useEffect(() => {
    if (peekOnly && menuOpen) setMenuOpen(false);
  }, [menuOpen, peekOnly]);

  useEffect(() => {
    if (!menuOpen || typeof window === "undefined") return undefined;
    const unregister = registerHudPopoverEsc("observer-run-until", 34, () => setMenuOpen(false));
    const onEsc = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape" || ev.defaultPrevented) return;
      if (isImeComposingEvent(ev) || isTextInputActive(ev) || isCoveredByHigherSurface()) return;
      if (!isTopHudPopoverEsc("observer-run-until")) return;
      ev.preventDefault();
      ev.stopPropagation();
      setMenuOpen(false);
    };
    window.addEventListener("keydown", onEsc, { capture: true });
    return () => {
      unregister();
      window.removeEventListener("keydown", onEsc, { capture: true });
    };
  }, [menuOpen]);

  const isPortaled = slotEl !== null;
  const displayEra = eraLabel && eraLabel.trim().length > 0 ? eraLabel : obsText(locale, "Great Compact", "Đại Ước Kỷ", "大契纪元");
  const pauseTip = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:observer:pause",
    inlineFallback: buildInlineTooltip("ui:observer:pause", obsText(locale, "Pause / Resume", "Tạm dừng / Tiếp tục", "暂停 / 继续"), peekOnly ? peekTip : obsText(locale, "Toggle season auto-advance (Space).", "Bật/tắt tự qua mùa (Space).", "切换自动推进季节 (Space)。")),
  });
  const stepTip = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:observer:step",
    inlineFallback: buildInlineTooltip("ui:observer:step", obsText(locale, "Step +1 Season", "+1 Mùa", "前进 1 季"), peekOnly ? peekTip : obsText(locale, "Advance exactly one season (.).", "Tiến đúng một mùa (.).", "仅推进一个季节 (.)。")),
  });
  const runUntilTip = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:observer:run_until",
    inlineFallback: buildInlineTooltip("ui:observer:run_until", obsText(locale, "Run Until", "Tới khi...", "运行至..."), peekOnly ? peekTip : obsText(locale, "Fast-forward until the selected world milestone.", "Tua nhanh tới cột mốc thế giới đã chọn.", "快进至所选世界节点。")),
  });
  const peekReturnTip = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:observer:exit_peek",
    inlineFallback: buildInlineTooltip("ui:observer:exit_peek", obsText(locale, "Peek · Return", "Tạm · Quay lại", "预览 · 返回"), peekTip),
    disabled: !peekOnly,
  });
  const eraTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:observer:era",
    inlineFallback: buildInlineTooltip("ui:observer:era", displayEra, obsText(locale, "Open World Legends & active era chronicle.", "Mở Sử Ký Thế Giới & kỷ nguyên hiện tại.", "打开世间传说与当前纪元编年史。")),
  });
  const sandboxTip = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:observer:sandbox",
    inlineFallback: buildInlineTooltip("ui:observer:sandbox", obsText(locale, "Sandbox Mode", "Chế độ Sandbox", "沙盒模式"), obsText(locale, "Divine Thiên Đạo decrees are unlocked for this session.", "Các sắc lệnh Thiên Đạo đang mở khóa.", "本局已开启天道沙盒敕令。")),
    disabled: !sandboxMode,
  });

  const toolbar = (
    <div
      data-testid="observer-clock-bar"
      data-peek-only={peekOnly ? "true" : "false"}
      data-portaled={isPortaled ? "true" : "false"}
      role="toolbar"
      style={{
        position: "relative",
        display: "inline-flex",
        alignItems: "center",
        gap: 5,
        flexWrap: "nowrap",
        maxWidth: "100%",
        padding: isPortaled ? "2px 4px" : "4px 8px",
        borderRadius: isPortaled ? 2 : 4,
        backgroundColor: isPortaled ? "transparent" : "var(--ttd-lacquer-bg)",
        border: isPortaled ? "none" : "1px solid var(--ttd-brass-bright)",
        boxShadow: isPortaled ? "none" : "0 4px 12px var(--ttd-shadow)",
        color: "var(--ttd-gold-text)",
        fontFamily: "var(--ttd-font-body)",
        fontSize: "var(--ttd-text-caption)",
        pointerEvents: "auto",
      }}
    >
      <span style={{ display: "inline-flex" }} {...pauseTip}>
        <button
          type="button"
          style={peekOnly ? disabledStyle : speed === "pause" ? BTN_ACTIVE_STYLE : BTN_STYLE}
          disabled={peekOnly}
          onClick={() => onSelectSpeed(speed === "pause" ? "1x" : "pause")}
          aria-label={obsText(locale, "Pause", "Tạm dừng", "暂停")}
          data-testid="btn-observer-pause"
        >
          <img src="/assets/icons/ui/badge_clock_pause.png" alt="" width={14} height={14} />
          <span>{speed === "pause" ? obsText(locale, "Resume", "Tiếp tục", "继续") : obsText(locale, "Pause", "Dừng", "暂停")}</span>
        </button>
      </span>

      <span style={{ display: "inline-flex" }} {...stepTip}>
        <button
          type="button"
          style={clockDisabled ? disabledStyle : BTN_STYLE}
          disabled={clockDisabled}
          onClick={onStep}
          aria-label={obsText(locale, "Step +1 Season", "+1 Mùa", "前进 1 季")}
        >
          <img src="/assets/icons/ui/badge_clock_step.png" alt="" width={14} height={14} />
          <span>+1</span>
        </button>
      </span>

      {(["1x", "4x", "10x"] as const).map((sp) => {
        const speedTip = createTooltipTriggerProps<HTMLSpanElement>({
          entityKey: `ui:observer:speed:${sp}`,
          inlineFallback: buildInlineTooltip(`ui:observer:speed:${sp}`, `${obsText(locale, "Observer Speed", "Tốc độ Quan Sát", "观想速度")} ${sp}`, peekOnly ? peekTip : obsText(locale, `Run world simulation at ${sp} pace.`, `Chạy thế giới ở tốc độ ${sp}.`, `以 ${sp} 速度推演世界。`)),
        });
        return (
          <span key={sp} style={{ display: "inline-flex" }} {...speedTip}>
            <button
              type="button"
              style={peekOnly ? disabledStyle : speed === sp ? BTN_ACTIVE_STYLE : BTN_STYLE}
              disabled={peekOnly}
              onClick={() => onSelectSpeed(sp)}
              data-testid={`btn-observer-speed-${sp}`}
            >
              {sp}
            </button>
          </span>
        );
      })}

      {onRunUntil !== undefined && (
        <div style={{ position: "relative" }}>
          <span style={{ display: "inline-flex" }} {...runUntilTip}>
            <button
              type="button"
              style={clockDisabled ? disabledStyle : runUntilActive ? BTN_ACTIVE_STYLE : BTN_STYLE}
              disabled={clockDisabled}
              onClick={() => setMenuOpen((v) => !v)}
            >
              <img src="/assets/icons/ui/badge_clock_run_until.png" alt="" width={14} height={14} />
              <span>{obsText(locale, "Run Until", "Tới khi...", "运行至...")}</span>
            </button>
          </span>
          {menuOpen && !peekOnly && (
            <div
              role="menu"
              style={{
                position: "absolute",
                top: "calc(100% + 4px)",
                left: 0,
                minWidth: 196,
                padding: 6,
                borderRadius: 3,
                backgroundColor: "var(--ttd-lacquer-deep)",
                border: "1px solid var(--ttd-brass-bright)",
                boxShadow: "0 8px 20px var(--ttd-shadow)",
                display: "flex",
                flexDirection: "column",
                gap: 4,
                zIndex: 4,
              }}
            >
              {[
                ["next_watched_event", obsText(locale, "Next watched event", "Sự kiện theo dõi tiếp", "下次关注事件")],
                ["next_arc_climax", obsText(locale, "Next arc climax", "Cao trào biến cố tiếp", "下次剧情高潮")],
                ["next_era", obsText(locale, "Next era shift", "Chuyển kỷ nguyên mới", "下次纪元更迭")],
              ].map(([id, label]) => (
                <button
                  key={id}
                  type="button"
                  style={{ ...BTN_STYLE, justifyContent: "flex-start" }}
                  onClick={() => {
                    setMenuOpen(false);
                    onRunUntil(id!);
                  }}
                >
                  {label}
                </button>
              ))}
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", paddingTop: 2 }}>
                {obsText(locale, "Safety cap: 40 seasons", "Giới hạn an toàn: 40 mùa", "安全上限：40 季")}
              </div>
            </div>
          )}
        </div>
      )}

      {peekOnly && (
        <span style={{ display: "inline-flex" }} {...peekReturnTip}>
          <button
            type="button"
            style={BTN_ACTIVE_STYLE}
            disabled={busy || onExitPeek === undefined}
            onClick={() => onExitPeek?.()}
            data-testid="btn-observer-exit-peek"
          >
            {obsText(locale, "Peek · Return", "Tạm · Quay lại", "预览 · 返回")}
          </button>
        </span>
      )}

      <span style={{ padding: "0 6px", fontWeight: 700, color: "var(--ttd-gold-tab)", fontVariantNumeric: "tabular-nums" }}>
        {dateLabel}
      </span>

      {onOpenLegends !== undefined && (
        <button type="button" style={BTN_STYLE} onClick={onOpenLegends} {...eraTip}>
          <img src="/assets/icons/ui/badge_world_legends.png" alt="" width={14} height={14} />
          <span style={{ maxWidth: 130, overflow: "hidden", textOverflow: "ellipsis" }}>{displayEra}</span>
        </button>
      )}

      {onOpenFinder !== undefined && (
        <button type="button" style={BTN_STYLE} onClick={onOpenFinder} aria-label={obsText(locale, "Character Finder", "Tìm nhân vật", "寻人")}>
          <img src="/assets/icons/ui/badge_search_lens.png" alt="" width={14} height={14} />
        </button>
      )}

      <button type="button" style={BTN_STYLE} onClick={onToggleWatchlist} data-testid="btn-observer-watchlist">
        <img src="/assets/icons/ui/badge_watch_star.png" alt="" width={14} height={14} />
        <span>
          {obsText(locale, "Watch", "Theo dõi", "关注")} {watchCount}/{watchCap}
        </span>
      </button>

      {onToggleGodDrawer !== undefined && (
        <button
          type="button"
          style={BTN_STYLE}
          onClick={onToggleGodDrawer}
          aria-label={obsText(locale, "God Mode", "Thiên Đạo", "天道权能")}
          data-testid="btn-observer-god-mode"
        >
          <img src="/assets/icons/ui/seal_thien_dao.png" alt="" width={14} height={14} />
          <span>{obsText(locale, "Thiên Đạo", "Thiên Đạo", "天道")}</span>
        </button>
      )}

      {onOpenRankings !== undefined && (
        <button type="button" style={BTN_STYLE} onClick={onOpenRankings} data-testid="btn-observer-ratings-preview">
          <img src="/assets/icons/ui/win_rankings.png" alt="" width={14} height={14} />
          <span>{obsText(locale, "Ratings preview", "Xem Bảng", "战力预览")}</span>
        </button>
      )}

      {sandboxMode && (
        <span style={{ display: "inline-flex", alignItems: "center" }} {...sandboxTip}>
          <img
            src="/assets/icons/ui/seal_sandbox.png"
            alt={obsText(locale, "Sandbox", "Sandbox", "沙盒")}
            width={18}
            height={18}
          />
        </span>
      )}
    </div>
  );

  return slotEl !== null ? createPortal(toolbar, slotEl) : toolbar;
}
