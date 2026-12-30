/**
 * Bottom-center HUD Toast stack ported from v1 `src/ui/hud/toast_stack.gd`.
 *
 * Wraps toast title up to 3 lines & detail up to 2 lines (never single-line ellipsis truncation),
 * auto-infers v1 domain icons from text/kind when `iconUrl` is omitted, shows at most 3 toasts,
 * sits in the open lane above the hint banner, pauses its timers while hovered or focused,
 * supports deferred FIFO queueing, honors reduced motion, and announces via `aria-live="polite"`.
 */

import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import { createPortal } from "react-dom";
import type { SeclusionSeasonReceiptDto } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { useActiveFullScreenKind } from "../shell/WindowHostFooterContext.js";
import { computeToastPlacement } from "./hud_layout_math.js";
import {
  buildSeclusionReceiptToasts,
  type SeclusionReceiptsEventDetail,
} from "./seclusion_digest_format.js";

export type ToastKind = "achievement" | "notice" | "warning" | "milestone";

export interface ToastItem {
  readonly id: string;
  readonly kind: ToastKind;
  readonly title: string;
  readonly detail?: string;
  readonly iconUrl?: string;
  readonly durationMs?: number;
  /** True when projected from a `T-059` `SeclusionSeasonReceiptDto` burst. */
  readonly isSeclusionReceipt?: boolean;
}

export interface ToastStackProps {
  readonly toasts: readonly ToastItem[];
  /** Optional `T-059` per-season seclusion receipts rendered cleanly with anti-spam coalescing. */
  readonly seclusionReceipts?: readonly SeclusionSeasonReceiptDto[];
  readonly deferred?: boolean;
  readonly compact?: boolean;
  readonly reducedMotion?: boolean;
  readonly locale?: string;
  readonly leftWindowWidthPx?: number;
  /** Clearance above the bottom map bar and turn dock. */
  readonly barClearancePx?: number;
  readonly onDismiss: (id: string) => void;
}

export const MAX_VISIBLE_TOASTS = 3;
export const DEFAULT_TOAST_MS = 4500;
export const WARNING_TOAST_MS = 6500;
const TRICKLE_STAGGER_MS = 250;
/** Shortest time a toast stays up after the pointer leaves it. */
const MIN_RESUME_MS = 1200;

interface ToastTimer {
  timerId: number | null;
  startedAt: number;
  remainingMs: number;
}

const KIND_META: Readonly<
  Record<
    ToastKind,
    {
      readonly border: string;
      readonly eyebrowVar: string;
      readonly icon: string;
      readonly labelEn: string;
      readonly labelVi: string;
      readonly labelZh: string;
    }
  >
> = {
  achievement: {
    border: "var(--ttd-brass-bright)", eyebrowVar: "var(--ttd-amber-wood)", icon: "/assets/icons/ui/achievement_earned.png",
    labelEn: "Achievement Earned", labelVi: "Thành Tựu Mới", labelZh: "达成成就",
  },
  notice: {
    border: "var(--ttd-brass-line)", eyebrowVar: "var(--ttd-gold-tab)", icon: "/assets/icons/ui/status_star.png",
    labelEn: "Notice", labelVi: "Thông báo", labelZh: "提示",
  },
  warning: {
    border: "var(--ttd-cinnabar-light)", eyebrowVar: "var(--ttd-foe-wood)", icon: "/assets/icons/ui/badge_warn_brass.png",
    labelEn: "Warning", labelVi: "Cảnh báo", labelZh: "警示",
  },
  milestone: {
    border: "var(--ttd-jade)", eyebrowVar: "var(--ttd-delta-pos-wood)", icon: "/assets/icons/ui/medallion_breakthrough.png",
    labelEn: "Milestone", labelVi: "Cột mốc", labelZh: "里程碑",
  },
};

/** Infers v1 domain-specific icon from toast prose when no explicit `iconUrl` was supplied (`toast_stack.gd:600-645`). */
export function inferToastDomainIcon(toast: Pick<ToastItem, "kind" | "title" | "detail" | "iconUrl">): string {
  if (toast.iconUrl !== undefined && toast.iconUrl.length > 0) return toast.iconUrl;
  const hay = `${toast.title} ${toast.detail ?? ""}`.toLowerCase();
  if (/linh thạch|spirit stone|\blt\b|灵石|gold|coin/.test(hay)) return "/assets/icons/hud/res_linh_thach.png";
  if (/alchemy|pill|brew|luyện đan|đan dược|炼丹|丹药/.test(hay)) return "/assets/icons/symbols/sym_alchemy.png";
  if (/forge|refin|artifact|luyện khí|pháp bảo|炼器|法宝/.test(hay)) return "/assets/icons/buildings/artifact_forge.png";
  if (/quest|mission|nhiệm vụ|任务|历练/.test(hay)) return "/assets/icons/ui/win_quests.png";
  if (/sect|tông môn|宗门|掌教/.test(hay)) return "/assets/icons/ui/win_sect.png";
  if (/abode|herb|harvest|động phủ|linh thảo|洞府|灵草/.test(hay)) return "/assets/icons/ui/win_abode.png";
  if (/beast|swarm|insect|linh thú|linh trùng|灵兽|灵虫/.test(hay)) return "/assets/icons/ui/win_beasts.png";
  if (/market|auction|trade|phường thị|đấu giá|坊市|拍卖/.test(hay)) return "/assets/icons/ui/bubble_market.png";
  if (/travel|blink|teleport|di chuyển|độn ảnh|前往|传送/.test(hay)) return "/assets/icons/symbols/sym_travel.png";
  if (/breakthrough|realm|đột phá|cảnh giới|突破|破境/.test(hay)) return "/assets/icons/ui/medallion_breakthrough.png";
  if (/talisman|sealing|phù|符箓/.test(hay)) return "/assets/icons/symbols/sym_talisman.png";
  return (KIND_META[toast.kind] ?? KIND_META.notice).icon;
}

const STACK_STYLE: CSSProperties = {
  position: "fixed", transform: "translateX(-50%)",
  zIndex: "var(--ttd-z-toast, 62)", display: "flex", flexDirection: "column",
  alignItems: "center", gap: 6, pointerEvents: "none",
};

const CARD_BASE_STYLE: CSSProperties = {
  display: "flex", alignItems: "flex-start", gap: 10, padding: "8px 10px", borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-translucent)", border: "1.5px solid var(--ttd-brass-bright)",
  boxShadow: "0 6px 16px var(--ttd-shadow)", color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)", pointerEvents: "auto",
};

const TITLE_WRAP_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 600,
  lineHeight: 1.35,
  overflow: "hidden",
  display: "-webkit-box",
  WebkitLineClamp: 3,
  WebkitBoxOrient: "vertical",
  overflowWrap: "anywhere",
};

const DETAIL_WRAP_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-caption)",
  color: "var(--ttd-bone-muted)",
  lineHeight: 1.35,
  marginTop: 2,
  overflow: "hidden",
  display: "-webkit-box",
  WebkitLineClamp: 2,
  WebkitBoxOrient: "vertical",
  overflowWrap: "anywhere",
};

/** Renders up to 3 stacked HUD toast cards with multi-line wrapping, domain icons & `T-059` seclusion receipts. */
export function ToastStack({
  toasts,
  seclusionReceipts,
  deferred = false,
  compact = false,
  reducedMotion = false,
  locale = "en",
  leftWindowWidthPx = 0,
  barClearancePx = 128,
  onDismiss,
}: ToastStackProps) {
  const timersRef = useRef<Map<string, ToastTimer>>(new Map());
  const heldRef = useRef({ hover: false, focus: false });
  const fullScreenKind = useActiveFullScreenKind();
  const onDismissRef = useRef(onDismiss);
  onDismissRef.current = onDismiss;
  const [staggerCap, setStaggerCap] = useState(MAX_VISIBLE_TOASTS);
  const [eventReceiptToasts, setEventReceiptToasts] = useState<readonly ToastItem[]>([]);
  const [dismissedReceiptIds, setDismissedReceiptIds] = useState<ReadonlySet<string>>(() => new Set());
  const receiptSeqRef = useRef(0);

  const receiptCap = compact ? 2 : MAX_VISIBLE_TOASTS;
  const propReceiptToasts = useMemo(
    () =>
      seclusionReceipts && seclusionReceipts.length > 0
        ? buildSeclusionReceiptToasts(seclusionReceipts, locale, { maxToasts: receiptCap })
        : [],
    [locale, receiptCap, seclusionReceipts],
  );
  const propReceiptIdsRef = useRef<ReadonlySet<string>>(new Set());
  propReceiptIdsRef.current = new Set(propReceiptToasts.map((item) => item.id));

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onReceipts = (ev: Event): void => {
      const detail = (ev as CustomEvent<SeclusionReceiptsEventDetail | undefined>).detail;
      if (!detail || !Array.isArray(detail.receipts) || detail.receipts.length === 0) return;
      receiptSeqRef.current += 1;
      const prefix = detail.idPrefix ?? `seclusion-receipt-ev-${receiptSeqRef.current}`;
      const projected = buildSeclusionReceiptToasts(detail.receipts, detail.locale ?? locale, {
        maxToasts: receiptCap,
        idPrefix: prefix,
      });
      setEventReceiptToasts(projected);
      setDismissedReceiptIds((prev) => {
        if (prev.size === 0) return prev;
        const retained = new Set<string>();
        for (const id of prev) {
          if (propReceiptIdsRef.current.has(id)) retained.add(id);
        }
        return retained;
      });
    };
    window.addEventListener("ttd:seclusion-receipts", onReceipts);
    return () => window.removeEventListener("ttd:seclusion-receipts", onReceipts);
  }, [locale, receiptCap]);

  const cappedEventReceipts = useMemo(
    () => eventReceiptToasts.slice(0, receiptCap),
    [eventReceiptToasts, receiptCap],
  );

  const receiptIdSet = useMemo(
    () =>
      new Set(
        [...propReceiptToasts, ...cappedEventReceipts]
          .filter((item) => item.isSeclusionReceipt === true)
          .map((item) => item.id),
      ),
    [cappedEventReceipts, propReceiptToasts],
  );
  const receiptIdSetRef = useRef<ReadonlySet<string>>(receiptIdSet);
  receiptIdSetRef.current = receiptIdSet;

  const combinedToasts = useMemo(() => {
    const activeReceiptToasts = [...propReceiptToasts, ...cappedEventReceipts].filter(
      (item) => !dismissedReceiptIds.has(item.id),
    );
    if (activeReceiptToasts.length === 0) return toasts;
    return [...toasts, ...activeReceiptToasts];
  }, [cappedEventReceipts, dismissedReceiptIds, propReceiptToasts, toasts]);

  const deduped = useMemo(() => {
    const out: Array<{ readonly toast: ToastItem; readonly ids: readonly string[]; readonly count: number }> = [];
    for (const t of combinedToasts) {
      const prev = out[out.length - 1];
      if (prev !== undefined && prev.toast.kind === t.kind && prev.toast.title === t.title && (prev.toast.detail ?? "") === (t.detail ?? "")) {
        out[out.length - 1] = { toast: t, ids: [...prev.ids, t.id], count: prev.count + 1 };
        continue;
      }
      out.push({ toast: t, ids: [t.id], count: 1 });
    }
    return out;
  }, [combinedToasts]);

  const dismissGroup = (ids: readonly string[]): void => {
    const receiptIds = ids.filter((id) => receiptIdSetRef.current.has(id));
    if (receiptIds.length > 0) {
      const removed = new Set(receiptIds);
      setDismissedReceiptIds((prev) => {
        const next = new Set(prev);
        for (const id of removed) next.add(id);
        return next;
      });
      setEventReceiptToasts((prev) => prev.filter((item) => !removed.has(item.id)));
    }
    for (const id of ids) onDismissRef.current(id);
  };

  useEffect(() => {
    if (deferred) { setStaggerCap(1); return undefined; }
    if (staggerCap >= MAX_VISIBLE_TOASTS || deduped.length <= staggerCap) return undefined;
    const timer = window.setTimeout(() => setStaggerCap((c) => Math.min(MAX_VISIBLE_TOASTS, c + 1)), TRICKLE_STAGGER_MS);
    return () => window.clearTimeout(timer);
  }, [deduped.length, deferred, staggerCap]);

  const visibleEntries = useMemo(
    () => (deferred ? [] : [...deduped].reverse().slice(0, Math.min(MAX_VISIBLE_TOASTS, staggerCap))),
    [deduped, deferred, staggerCap],
  );
  const visibleEntriesRef = useRef(visibleEntries);
  visibleEntriesRef.current = visibleEntries;
  const visible = useMemo(() => visibleEntries.map((e) => e.toast), [visibleEntries]);

  const startTimer = (id: string, timer: ToastTimer): void => {
    timer.startedAt = performance.now();
    timer.timerId = window.setTimeout(() => {
      timersRef.current.delete(id);
      dismissGroup(visibleEntriesRef.current.find((e) => e.toast.id === id)?.ids ?? [id]);
    }, timer.remainingMs);
  };

  /** Pauses or resumes every running timer as the pointer or keyboard focus enters and leaves the stack. */
  const setHeld = (patch: Partial<{ hover: boolean; focus: boolean }>): void => {
    const was = heldRef.current.hover || heldRef.current.focus;
    heldRef.current = { ...heldRef.current, ...patch };
    const now = heldRef.current.hover || heldRef.current.focus;
    if (was === now) return;
    for (const [id, timer] of timersRef.current) {
      if (now && timer.timerId !== null) {
        window.clearTimeout(timer.timerId);
        timer.timerId = null;
        timer.remainingMs = Math.max(MIN_RESUME_MS, timer.remainingMs - (performance.now() - timer.startedAt));
      } else if (!now && timer.timerId === null) {
        startTimer(id, timer);
      }
    }
  };

  useEffect(() => {
    const timers = timersRef.current;
    // An unmounted stack never fires leave or blur events, so release the hold here.
    if (deferred || visible.length === 0) heldRef.current = { hover: false, focus: false };
    const visibleIds = new Set(deferred ? [] : visible.map((t) => t.id));
    for (const [id, timer] of Array.from(timers)) {
      if (visibleIds.has(id)) continue;
      if (timer.timerId !== null) window.clearTimeout(timer.timerId);
      timers.delete(id);
    }
    if (deferred) return;
    for (const { toast } of visibleEntries) {
      if (timers.has(toast.id)) continue;
      const remainingMs = toast.durationMs ?? (toast.kind === "warning" ? WARNING_TOAST_MS : DEFAULT_TOAST_MS);
      const timer: ToastTimer = { timerId: null, startedAt: 0, remainingMs };
      timers.set(toast.id, timer);
      if (!heldRef.current.hover && !heldRef.current.focus) startTimer(toast.id, timer);
    }
  }, [deferred, visible, visibleEntries]);

  useEffect(() => {
    const timers = timersRef.current;
    return () => {
      for (const timer of timers.values()) if (timer.timerId !== null) window.clearTimeout(timer.timerId);
      timers.clear();
    };
  }, []);

  const hasVisible = visible.length > 0;
  const [viewport, setViewport] = useState<{ readonly w: number; readonly h: number; readonly hintTop: number | null }>({ w: 1280, h: 720, hintTop: null });
  useLayoutEffect(() => {
    if (!hasVisible) return undefined;
    const measure = (): void => {
      const hint = document.querySelector('[data-testid="onboarding-hint-banner"]');
      setViewport({ w: window.innerWidth, h: window.innerHeight, hintTop: hint?.getBoundingClientRect().top ?? null });
    };
    measure();
    window.addEventListener("resize", measure);
    return () => window.removeEventListener("resize", measure);
  }, [barClearancePx, fullScreenKind, hasVisible, leftWindowWidthPx, visible.length]);

  if (!hasVisible) return null;

  const place = computeToastPlacement({
    viewportWidth: viewport.w, viewportHeight: viewport.h, hintTopPx: viewport.hintTop,
    leftWindowWidthPx, barClearancePx, fullScreenKind, compact,
  });

  const stackNode = (
    <div
      style={{ ...STACK_STYLE, left: place.centerPx, bottom: place.bottomPx }}
      onMouseEnter={() => setHeld({ hover: true })}
      onMouseLeave={() => setHeld({ hover: false })}
      onFocus={() => setHeld({ focus: true })}
      onBlur={() => setHeld({ focus: false })}
      role="status" aria-live="polite" aria-relevant="additions" data-testid="toast-stack">
      {visibleEntries.map(({ toast, ids, count }) => {
        const meta = KIND_META[toast.kind] ?? KIND_META.notice;
        const resolvedIcon = inferToastDomainIcon(toast);
        return (
          <div
            key={toast.id}
            data-testid={`toast-item-${toast.id}`}
            data-toast-kind={toast.kind}
            data-seclusion-receipt={toast.isSeclusionReceipt ? "true" : undefined}
            style={{
              ...CARD_BASE_STYLE,
              ...(compact ? { padding: "6px 9px" } : {}),
              width: place.widthPx,
              borderColor: meta.border,
              transition: reducedMotion ? "none" : "opacity 180ms ease",
            }}
          >
            <img src={resolvedIcon} alt="" width={28} height={28} style={{ objectFit: "contain", flexShrink: 0, marginTop: 2 }} />
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ fontSize: "var(--ttd-text-xs)", textTransform: "uppercase", letterSpacing: "0.06em", fontWeight: 700, color: meta.eyebrowVar }}>
                {locale === PSEUDO_LOCALE ? pseudoTransform(meta.labelEn) : locale === "vi" ? meta.labelVi : locale === "zh_CN" ? meta.labelZh : meta.labelEn}
              </div>
              <div style={TITLE_WRAP_STYLE}>
                {toast.title}{count > 1 ? ` ×${count}` : ""}
              </div>
              {toast.detail !== undefined && toast.detail.length > 0 && (
                <div style={DETAIL_WRAP_STYLE}>{toast.detail}</div>
              )}
            </div>
            <button
              type="button"
              onClick={() => { setHeld({ focus: false }); dismissGroup(ids); }}
              aria-label={locale === PSEUDO_LOCALE ? pseudoTransform("Dismiss notification") : locale === "vi" ? "Đóng thông báo" : locale === "zh_CN" ? "关闭通知" : "Dismiss notification"}
              style={{ background: "transparent", border: "1px solid var(--ttd-brass-line)", borderRadius: 3, color: "var(--ttd-gold-text)", width: 22, height: 22, cursor: "pointer", flexShrink: 0 }}
            >
              ×
            </button>
          </div>
        );
      })}
    </div>
  );

  if (typeof document !== "undefined") return createPortal(stackNode, document.body);
  return stackNode;
}
