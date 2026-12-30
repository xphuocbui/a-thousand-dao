/**
 * v1 Observer Mode Z1 Clock Bar (`V19` OB-01, OB-04, `IC-W20-06`, Wave 25E Parity).
 *
 * Features:
 * - Pause/Resume remembers `lastRunSpeed` (`1x`/`4x`/`10x`); Pause stays interactive while `busy` for <=16ms latching
 * - 5-predicate `Run Until...` menu (`next_watched_event`, `next_arc_climax`, `year_n` with year input,
 *   `npc_breakthrough_or_death` tied to selected cultivator, `next_era`), armed target label + `Cancel` chip
 * - Active Dynamic Era pill (`OC11`) with start year, years active, and modifier summary tooltip -> World Legends Ledger
 * - Clickable `Sandbox` seal with `{n}` divine decree count tooltip
 * - Rating freshness timestamp tooltip on `Ratings preview`, inline `BusyStatusBanner`, compact icon-only mode (<794px, or a narrow top bar slot)
 * - Docked in the top bar by default (`T-079`)
 * - No duplicate `dateLabel` inside the clock bar (date lives once in TopHudBar)
 */

import { useEffect, useRef, useState } from "react";
import { createPortal } from "react-dom";
import type { ObserverPausePacingMetaDto, ObserverRunUntilStateDto } from "@ttd/bridge-types";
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
import {
  normalizeRunUntilCap,
  normalizeRunUntilScope,
  type RunUntilCapSeasons,
  type RunUntilScope,
} from "../overlays/observer_hud_projections.js";
import { BirthIntoEraModal, resolveBirthIntoEraEligibility } from "./BirthIntoEraModal.js";
import { ObserverRunUntilMenu } from "./observer_clock_menu.js";
import {
  CLOCK_BTN_ACTIVE_STYLE as BTN_ACTIVE_STYLE,
  CLOCK_BTN_DISABLED_STYLE as DISABLED_STYLE,
  CLOCK_BTN_STYLE as BTN_STYLE,
  CLOCK_BUSY_BANNER_STYLE,
  buildClearRunUntilCommand,
  buildClockToolbarStyle,
  buildSetRunUntilCapCommand,
  buildSetRunUntilCommand,
  dispatchObserverMiscOp,
  formatRunUntilTooltipBody,
} from "./observer_clock_run_until.js";
import { useObserverDashboard } from "./observer_live_data.js";
import { useCompactToFit, useTopbarObserverSlot } from "./observer_topbar_slot.js";

export type ObserverClockSpeed = "pause" | "1x" | "4x" | "10x";
export type ObserverRunSpeed = "1x" | "4x" | "10x";

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

export interface ObserverClockBarProps {
  readonly speed: ObserverClockSpeed;
  readonly lastRunSpeed?: ObserverRunSpeed;
  readonly dateLabel: string;
  readonly currentYear?: number;
  readonly eraLabel?: string;
  readonly eraTooltipBody?: string;
  readonly watchCount: number;
  readonly watchCap?: number;
  readonly busy?: boolean;
  readonly peekOnly?: boolean;
  readonly sandboxMode?: boolean;
  readonly decreeCount?: number;
  readonly runUntilActive?: boolean;
  readonly runUntilLabel?: string;
  readonly pausePacing?: ObserverPausePacingMetaDto | null;
  readonly serverRunUntil?: ObserverRunUntilStateDto | null;
  readonly canBirthIntoEra?: boolean;
  readonly birthIntoEraReason?: string | null;
  readonly selectedNpcId?: string;
  readonly selectedNpcName?: string;
  readonly ratingsFreshnessLabel?: string;
  readonly compact?: boolean;
  readonly portalIntoTopbar?: boolean;
  readonly locale?: string;
  readonly onSelectSpeed: (speed: ObserverClockSpeed) => void;
  readonly onStep: () => void;
  readonly onRunUntil?: (predicate: string, opts?: { readonly cap: RunUntilCapSeasons; readonly scope: RunUntilScope }) => void;
  readonly onCancelRunUntil?: () => void;
  readonly onExitPeek?: () => void;
  readonly onToggleWatchlist: () => void;
  readonly onOpenLegends?: () => void;
  readonly onToggleGodDrawer?: () => void;
  readonly onSandboxSealClick?: () => void;
  readonly onOpenFinder?: () => void;
  readonly onOpenRankings?: () => void;
}

/** Z1 Observer Clock Bar portaled into `#ttd-topbar-observer-slot` with safe inline fallback. */
export function ObserverClockBar({
  speed,
  lastRunSpeed,
  dateLabel,
  currentYear = 1200,
  eraLabel,
  eraTooltipBody,
  watchCount,
  watchCap = 32,
  busy = false,
  peekOnly = false,
  sandboxMode = false,
  decreeCount = 0,
  runUntilActive = false,
  runUntilLabel,
  pausePacing: pausePacingProp,
  serverRunUntil: serverRunUntilProp,
  canBirthIntoEra,
  birthIntoEraReason,
  selectedNpcId = "",
  selectedNpcName = "",
  ratingsFreshnessLabel,
  compact: compactProp,
  portalIntoTopbar = true,
  locale = "en",
  onSelectSpeed,
  onStep,
  onRunUntil,
  onCancelRunUntil,
  onExitPeek,
  onToggleWatchlist,
  onOpenLegends,
  onToggleGodDrawer,
  onSandboxSealClick,
  onOpenFinder,
  onOpenRankings,
}: ObserverClockBarProps) {
  const [menuOpen, setMenuOpen] = useState(false);
  const [birthModalOpen, setBirthModalOpen] = useState(false);
  const dashboard = useObserverDashboard(true);
  const livePacing = pausePacingProp ?? dashboard?.pause_pacing ?? null;
  const liveRunUntil = serverRunUntilProp ?? dashboard?.run_until ?? null;
  const serverCap = normalizeRunUntilCap(liveRunUntil?.cap_seasons ?? livePacing?.active_run_until_cap ?? 40);
  const serverScope = normalizeRunUntilScope(liveRunUntil?.scope ?? livePacing?.run_until_scope ?? "watched_and_top");
  const [capOverride, setCapOverride] = useState<RunUntilCapSeasons | null>(null);
  const [scopeOverride, setScopeOverride] = useState<RunUntilScope | null>(null);
  useEffect(() => { setCapOverride(null); }, [serverCap]);
  useEffect(() => { setScopeOverride(null); }, [serverScope]);
  const activeRunUntilCap: RunUntilCapSeasons = capOverride ?? serverCap;
  const activeRunUntilScope: RunUntilScope = scopeOverride ?? serverScope;
  const birthEligibility = resolveBirthIntoEraEligibility({
    dashboard, peekOnly, sandboxMode, decreeCount, locale,
    ...(canBirthIntoEra !== undefined ? { overrideEligible: canBirthIntoEra } : {}),
    ...(birthIntoEraReason !== undefined ? { overrideReason: birthIntoEraReason } : {}),
  });
  const slotEl = useTopbarObserverSlot(portalIntoTopbar);
  const barRef = useRef<HTMLDivElement | null>(null);
  const runUntilBtnRef = useRef<HTMLButtonElement | null>(null);
  const [yearInput, setYearInput] = useState<string>(() => String(Math.max(1, Math.trunc(currentYear) + 5)));
  const [narrowViewport, setNarrowViewport] = useState<boolean>(() =>
    typeof window !== "undefined" ? window.innerWidth < 794 : false,
  );
  const lastRunSpeedRef = useRef<ObserverRunSpeed>(lastRunSpeed ?? "1x");
  if (speed !== "pause") lastRunSpeedRef.current = speed;
  else if (lastRunSpeed !== undefined) lastRunSpeedRef.current = lastRunSpeed;

  const isPortaled = slotEl !== null;
  const displayEra = eraLabel && eraLabel.trim().length > 0 ? eraLabel : obsText(locale, "Great Compact", "Đại Ước Kỷ", "大契纪元");
  const slotTooNarrow = useCompactToFit(
    slotEl,
    barRef,
    [locale, narrowViewport, displayEra, watchCount, watchCap, speed === "pause", peekOnly, sandboxMode, decreeCount, runUntilActive, runUntilLabel ?? "", birthEligibility.eligible].join("|"),
  );
  const isCompact = compactProp ?? (narrowViewport || slotTooNarrow);
  const clockDisabled = busy || peekOnly;
  const peekTip = obsText(
    locale,
    "Observer Peek is read-only — detach to observer or return to mortal play to advance seasons.",
    "Quan Sát Tạm chỉ đọc — tách sang Quan Sát hoặc quay lại phàm trần để qua mùa.",
    "观想预览为只读模式——脱离角色或返回凡尘后方可推进季节。",
  );
  const disabledStyle = DISABLED_STYLE;

  useEffect(() => {
    setYearInput((prev) => {
      const parsed = Number.parseInt(prev, 10);
      if (!Number.isFinite(parsed) || parsed <= currentYear) {
        return String(Math.max(1, Math.trunc(currentYear) + 5));
      }
      return prev;
    });
  }, [currentYear]);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onResize = (): void => setNarrowViewport(window.innerWidth < 794);
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);

  useEffect(() => {
    if (peekOnly && menuOpen) setMenuOpen(false);
  }, [menuOpen, peekOnly]);

  useEffect(() => {
    if (!menuOpen || typeof window === "undefined") return undefined;
    const unregister = registerHudPopoverEsc("observer-run-until", 44, () => setMenuOpen(false));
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

  const resumeTarget = lastRunSpeedRef.current;
  const ratingsDate = (ratingsFreshnessLabel && ratingsFreshnessLabel.trim().length > 0 ? ratingsFreshnessLabel : dateLabel).trim();

  const pauseTip = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:observer:pause",
    inlineFallback: buildInlineTooltip(
      "ui:observer:pause",
      obsText(locale, "Pause / Resume", "Tạm dừng / Tiếp tục", "暂停 / 继续"),
      peekOnly
        ? peekTip
        : speed === "pause"
          ? obsText(locale, `Resume auto-advance at ${resumeTarget} (Space).`, `Tiếp tục tự qua mùa ở mức ${resumeTarget} (Space).`, `以 ${resumeTarget} 继续自动推进 (Space)。`)
          : obsText(locale, "Pause season auto-advance immediately (Space).", "Tạm dừng tự qua mùa ngay lập tức (Space).", "立即暂停自动推进 (Space)。"),
    ),
  });
  const stepTip = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:observer:step",
    inlineFallback: buildInlineTooltip("ui:observer:step", obsText(locale, "Step +1 Season", "+1 Mùa", "前进 1 季"), peekOnly ? peekTip : obsText(locale, "Advance exactly one season (.).", "Tiến đúng một mùa (.).", "仅推进一个季节 (.)。")),
  });
  const runUntilTip = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:observer:run_until",
    inlineFallback: buildInlineTooltip(
      "ui:observer:run_until",
      obsText(locale, "Run Until", "Tới khi...", "运行至..."),
      peekOnly ? peekTip : formatRunUntilTooltipBody(activeRunUntilCap, activeRunUntilScope, livePacing, speed === "pause" ? resumeTarget : speed, locale),
    ),
  });
  const birthEraTip = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:observer:birth_into_era",
    inlineFallback: buildInlineTooltip(
      "ui:observer:birth_into_era",
      obsText(locale, "Birth Into This Evolved Era", "Nhập Thế Kỷ Nguyên Này", "入世此演进纪元"),
      birthEligibility.reasonText,
    ),
  });
  const peekReturnTip = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:observer:exit_peek",
    inlineFallback: buildInlineTooltip("ui:observer:exit_peek", obsText(locale, "Peek · Return", "Tạm · Quay lại", "预览 · 返回"), peekTip),
    disabled: !peekOnly,
  });
  const eraTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:observer:era",
    inlineFallback: buildInlineTooltip(
      "ui:observer:era",
      displayEra,
      eraTooltipBody && eraTooltipBody.trim().length > 0
        ? eraTooltipBody
        : obsText(locale, "Open World Legends → Chronicle Ledger.", "Mở Sử Ký Thế Giới → Biên Niên Sổ.", "打开世间传说 → 纪年名录。"),
    ),
  });
  const ratingsTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:observer:ratings",
    inlineFallback: buildInlineTooltip(
      "ui:observer:ratings",
      obsText(locale, `Ratings · ${ratingsDate}`, `Bảng xếp hạng · ${ratingsDate}`, `战力榜 · ${ratingsDate}`),
      obsText(locale, `Combat ratings refreshed as of ${ratingsDate}. Click to open Rankings.`, `Chiến lực cập nhật tính tới ${ratingsDate}. Nhấp để mở Bảng Xếp Hạng.`, `战力评级更新至 ${ratingsDate}。点击查看排行榜。`),
    ),
  });
  const sandboxTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:observer:sandbox",
    inlineFallback: buildInlineTooltip(
      "ui:observer:sandbox",
      obsText(locale, "Thiên Đạo Sandbox Active", "Thiên Đạo Sandbox đang bật", "天道沙盒已开启"),
      obsText(
        locale,
        `${decreeCount} divine ${decreeCount === 1 ? "decree" : "decrees"} enacted in this run. Click to open Thiên Đạo Drawer.`,
        `Đã ban hành ${decreeCount} sắc lệnh Thiên Đạo. Nhấp để mở Ngăn Thiên Đạo.`,
        `本局已降下 ${decreeCount} 道天道敕令。点击打开天道权能抽屉。`,
      ),
    ),
    disabled: !sandboxMode,
  });

  const handleSpeedClick = (next: ObserverClockSpeed): void => {
    if (next !== "pause") lastRunSpeedRef.current = next;
    onSelectSpeed(next);
  };
  const handleSelectCap = (cap: RunUntilCapSeasons): void => {
    const prev = capOverride;
    setCapOverride(cap);
    dispatchObserverMiscOp(buildSetRunUntilCapCommand(cap, activeRunUntilScope), locale, () => setCapOverride(prev));
  };
  const handleSelectScope = (scope: RunUntilScope): void => {
    const prev = scopeOverride;
    setScopeOverride(scope);
    dispatchObserverMiscOp(buildSetRunUntilCapCommand(activeRunUntilCap, scope), locale, () => setScopeOverride(prev));
  };
  const armRunUntil = (pred: string): void => {
    setMenuOpen(false);
    if (pred === "next_watched_event" && watchCount === 0 && activeRunUntilScope !== "world") {
      if (onRunUntil !== undefined) {
        onRunUntil(pred, { cap: activeRunUntilCap, scope: activeRunUntilScope });
      } else if (typeof window !== "undefined") {
        window.dispatchEvent(new CustomEvent("ttd:toast", {
          detail: { kind: "warning", title: obsText(locale, "Add a watched entity first to run until a watched event.", "Hãy theo dõi ít nhất một mục tiêu trước.", "请先关注至少一个目标再运行。") },
        }));
      }
      return;
    }
    dispatchObserverMiscOp(buildSetRunUntilCommand(pred, activeRunUntilCap, activeRunUntilScope), locale);
    onRunUntil?.(pred, { cap: activeRunUntilCap, scope: activeRunUntilScope });
  };
  const handleOpenBirthModal = (): void => {
    if (!birthEligibility.eligible || busy) return;
    if (speed !== "pause") onSelectSpeed("pause");
    if (runUntilActive) {
      dispatchObserverMiscOp(buildClearRunUntilCommand(), locale);
      onCancelRunUntil?.();
    }
    setBirthModalOpen(true);
  };
  const handleYearRunUntil = (): void => {
    const parsed = Number.parseInt(yearInput.trim(), 10);
    armRunUntil(`year_n:${Number.isFinite(parsed) ? Math.max(Math.trunc(currentYear) + 1, parsed) : Math.trunc(currentYear) + 5}`);
  };

  const toolbar = (
    <div
      ref={barRef}
      data-testid="observer-clock-bar"
      data-peek-only={peekOnly ? "true" : "false"}
      data-compact={isCompact ? "true" : "false"}
      data-portaled={isPortaled ? "true" : "false"}
      role="toolbar"
      style={buildClockToolbarStyle(isPortaled)}
    >
      {/* Pause stays interactive during busy for <=16ms latching */}
      <span style={{ display: "inline-flex" }} {...pauseTip}>
        <button
          type="button"
          style={peekOnly ? disabledStyle : speed === "pause" ? BTN_ACTIVE_STYLE : BTN_STYLE}
          disabled={peekOnly}
          onClick={() => handleSpeedClick(speed === "pause" ? resumeTarget : "pause")}
          aria-label={speed === "pause" ? obsText(locale, "Resume", "Tiếp tục", "继续") : obsText(locale, "Pause", "Tạm dừng", "暂停")}
          data-testid="btn-observer-pause"
        >
          <img src="/assets/icons/ui/badge_clock_pause.png" alt="" width={14} height={14} />
          {!isCompact && (
            <span>{speed === "pause" ? obsText(locale, "Resume", "Tiếp tục", "继续") : obsText(locale, "Pause", "Dừng", "暂停")}</span>
          )}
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
              onClick={() => handleSpeedClick(sp)}
              data-testid={`btn-observer-speed-${sp}`}
            >
              {sp}
            </button>
          </span>
        );
      })}

      {onRunUntil !== undefined && (
        <div style={{ position: "relative", display: "inline-flex", alignItems: "center", gap: 4 }}>
          <span style={{ display: "inline-flex" }} {...runUntilTip}>
            <button
              ref={runUntilBtnRef}
              type="button"
              style={clockDisabled ? disabledStyle : runUntilActive ? BTN_ACTIVE_STYLE : BTN_STYLE}
              disabled={clockDisabled}
              onClick={() => setMenuOpen((v) => !v)}
              data-testid="btn-observer-run-until"
            >
              <img src="/assets/icons/ui/badge_clock_run_until.png" alt="" width={14} height={14} />
              {!isCompact && <span>{runUntilActive && runUntilLabel ? runUntilLabel : obsText(locale, "Run Until", "Tới khi...", "运行至...")}</span>}
            </button>
          </span>
          {runUntilActive && (
            <button
              type="button"
              style={{ ...BTN_ACTIVE_STYLE, padding: "0 6px" }}
              data-testid="btn-observer-run-until-cancel"
              onClick={() => {
                dispatchObserverMiscOp(buildClearRunUntilCommand(), locale);
                if (onCancelRunUntil) onCancelRunUntil();
                else handleSpeedClick("pause");
              }}
              aria-label={obsText(locale, "Cancel Run Until", "Hủy Chạy Tới", "取消运行至")}
            >
              {obsText(locale, "Cancel", "Hủy", "取消")} ×
            </button>
          )}
          {menuOpen && !peekOnly && (
            <ObserverRunUntilMenu
              anchorEl={isPortaled ? runUntilBtnRef.current : null} locale={locale} currentYear={currentYear}
              yearInput={yearInput} selectedNpcId={selectedNpcId} selectedNpcName={selectedNpcName}
              btnStyle={BTN_STYLE} disabledStyle={disabledStyle} selectedCap={activeRunUntilCap}
              selectedScope={activeRunUntilScope} serverRunUntil={liveRunUntil}
              {...(livePacing?.run_until_cap_options ? { capOptions: livePacing.run_until_cap_options } : {})}
              onSelectCap={handleSelectCap} onSelectScope={handleSelectScope}
              onChangeYearInput={setYearInput} onSelectPredicate={armRunUntil} onTriggerYear={handleYearRunUntil}
            />
          )}
        </div>
      )}

      {/* Docked: a fixed-width ring, so the bar does not jump on every season tick. */}
      {isPortaled && (
        <span role="status" data-testid={busy ? "observer-busy-banner" : undefined} style={{ width: 14, height: 14, flexShrink: 0, borderRadius: "50%", borderStyle: "solid", borderWidth: 2, borderColor: busy ? "transparent var(--ttd-gold-tab) var(--ttd-gold-tab)" : "transparent" }}>
          {busy && <span className="ttd-sr-only">{obsText(locale, "Finishing current season...", "Đang hoàn tất mùa hiện tại...", "正在结算本季...")}</span>}
        </span>
      )}
      {busy && !isPortaled && (
        <span data-testid="observer-busy-banner" role="status" style={CLOCK_BUSY_BANNER_STYLE}>
          {obsText(locale, "Finishing current season...", "Đang hoàn tất mùa hiện tại...", "正在结算本季...")}
        </span>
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

      {onOpenLegends !== undefined && (
        <button type="button" style={BTN_STYLE} onClick={onOpenLegends} data-testid="btn-observer-era-pill" {...eraTip}>
          <img src="/assets/icons/ui/badge_world_legends.png" alt="" width={14} height={14} />
          {!isCompact && <span style={{ maxWidth: 144, overflow: "hidden", textOverflow: "ellipsis" }}>{displayEra}</span>}
        </button>
      )}
      {onOpenFinder !== undefined && (
        <button type="button" style={BTN_STYLE} onClick={onOpenFinder} aria-label={obsText(locale, "Character Finder", "Tìm nhân vật", "寻人")}>
          <img src="/assets/icons/ui/badge_search_lens.png" alt="" width={14} height={14} />
        </button>
      )}
      <button type="button" style={BTN_STYLE} onClick={onToggleWatchlist} data-testid="btn-observer-watchlist">
        <img src="/assets/icons/ui/badge_watch_star.png" alt="" width={14} height={14} />
        <span>{isCompact ? `${watchCount}/${watchCap}` : `${obsText(locale, "Watch", "Theo dõi", "关注")} ${watchCount}/${watchCap}`}</span>
      </button>
      {onToggleGodDrawer !== undefined && (
        <button type="button" style={BTN_STYLE} onClick={onToggleGodDrawer} aria-label={obsText(locale, "God Mode", "Thiên Đạo", "天道权能")} data-testid="btn-observer-god-mode">
          <img src="/assets/icons/ui/seal_thien_dao.png" alt="" width={14} height={14} />
          {!isCompact && <span>{obsText(locale, "Thiên Đạo", "Thiên Đạo", "天道")}</span>}
        </button>
      )}
      {onOpenRankings !== undefined && (
        <button type="button" style={BTN_STYLE} onClick={onOpenRankings} data-testid="btn-observer-ratings-preview" {...ratingsTip}>
          <img src="/assets/icons/ui/win_rankings.png" alt="" width={14} height={14} />
          {!isCompact && <span>{obsText(locale, "Ratings preview", "Xem Bảng", "战力预览")}</span>}
        </button>
      )}

      {!peekOnly && (
        <span style={{ display: "inline-flex" }} {...birthEraTip}>
          <button
            type="button"
            disabled={busy || !birthEligibility.eligible}
            style={busy || !birthEligibility.eligible ? disabledStyle : BTN_ACTIVE_STYLE}
            data-testid="btn-observer-birth-into-era"
            data-birth-eligible={birthEligibility.eligible ? "true" : "false"}
            data-birth-reason={birthEligibility.reasonCode ?? ""}
            aria-label={obsText(locale, "Birth Into This Evolved Era", "Nhập Thế Kỷ Nguyên Tiến Hóa", "入世演进纪元")}
            onClick={handleOpenBirthModal}
          >
            <img src="/assets/icons/ui/badge_cat_era.png" alt="" width={14} height={14} />
            {!isCompact && <span>{obsText(locale, "Birth Into Era", "Nhập Thế", "入世")}</span>}
          </button>
        </span>
      )}

      {sandboxMode && (
        <button
          type="button"
          data-testid="btn-observer-sandbox-seal"
          onClick={() => (onSandboxSealClick ?? onToggleGodDrawer)?.()}
          aria-label={obsText(locale, `Sandbox active (${decreeCount} decrees)`, `Sandbox đang bật (${decreeCount} sắc lệnh)`, `沙盒模式（${decreeCount} 道敕令）`)}
          style={{ ...BTN_ACTIVE_STYLE, padding: "0 5px", gap: 3 }}
          {...sandboxTip}
        >
          <img src="/assets/icons/ui/seal_sandbox.png" alt={obsText(locale, "Sandbox", "Sandbox", "沙盒")} width={16} height={16} />
          {decreeCount > 0 && <span style={{ fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>{decreeCount}</span>}
        </button>
      )}
    </div>
  );

  return (
    <>
      {slotEl !== null ? createPortal(toolbar, slotEl) : toolbar}
      <BirthIntoEraModal
        open={birthModalOpen}
        currentYear={currentYear}
        eraLabel={displayEra}
        locale={locale}
        onSuccess={() => { if (speed !== "pause") onSelectSpeed("pause"); }}
        onClose={() => setBirthModalOpen(false)}
      />
    </>
  );
}
