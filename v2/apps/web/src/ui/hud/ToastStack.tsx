/**
 * Bottom-center HUD Toast stack ported from v1 `src/ui/hud/toast_stack.gd`.
 *
 * Wraps toast title up to 3 lines & detail up to 2 lines (never single-line ellipsis truncation),
 * auto-infers v1 domain icons from text/kind when `iconUrl` is omitted, shows at most 3 toasts,
 * supports deferred FIFO queueing, honors reduced motion, and announces via `aria-live="polite"`.
 */

import { useEffect, useMemo, useRef, useState, type CSSProperties } from "react";
import { createPortal } from "react-dom";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";

export type ToastKind = "achievement" | "notice" | "warning" | "milestone";

export interface ToastItem {
  readonly id: string;
  readonly kind: ToastKind;
  readonly title: string;
  readonly detail?: string;
  readonly iconUrl?: string;
  readonly durationMs?: number;
}

export interface ToastStackProps {
  readonly toasts: readonly ToastItem[];
  readonly deferred?: boolean;
  readonly compact?: boolean;
  readonly reducedMotion?: boolean;
  readonly locale?: string;
  readonly onDismiss: (id: string) => void;
}

export const MAX_VISIBLE_TOASTS = 3;
export const DEFAULT_TOAST_MS = 3000;
export const WARNING_TOAST_MS = 4500;
const TRICKLE_STAGGER_MS = 250;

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
  if (/talisman|sealing|phù|符箓/.test(hay)) return "/assets/icons/ui/win_talismans.png";
  return (KIND_META[toast.kind] ?? KIND_META.notice).icon;
}

const STACK_STYLE: CSSProperties = {
  position: "fixed", bottom: 162, left: "50%", transform: "translateX(-50%)",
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

/** Renders up to 3 stacked HUD toast cards with multi-line wrapping & domain icons. */
export function ToastStack({
  toasts,
  deferred = false,
  compact = false,
  reducedMotion = false,
  locale = "en",
  onDismiss,
}: ToastStackProps) {
  const timersRef = useRef<Map<string, number>>(new Map());
  const onDismissRef = useRef(onDismiss);
  onDismissRef.current = onDismiss;
  const [staggerCap, setStaggerCap] = useState(MAX_VISIBLE_TOASTS);

  const deduped = useMemo(() => {
    const out: Array<{ readonly toast: ToastItem; readonly ids: readonly string[]; readonly count: number }> = [];
    for (const t of toasts) {
      const prev = out[out.length - 1];
      if (prev !== undefined && prev.toast.kind === t.kind && prev.toast.title === t.title && (prev.toast.detail ?? "") === (t.detail ?? "")) {
        out[out.length - 1] = { toast: t, ids: [...prev.ids, t.id], count: prev.count + 1 };
        continue;
      }
      out.push({ toast: t, ids: [t.id], count: 1 });
    }
    return out;
  }, [toasts]);

  const dismissGroup = (ids: readonly string[]): void => {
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

  useEffect(() => {
    const timers = timersRef.current;
    if (deferred) {
      for (const timerId of timers.values()) window.clearTimeout(timerId);
      timers.clear();
      return;
    }
    const visibleIds = new Set(visible.map((t) => t.id));
    for (const [id, timerId] of Array.from(timers.entries())) {
      if (!visibleIds.has(id)) { window.clearTimeout(timerId); timers.delete(id); }
    }
    for (const entry of visibleEntries) {
      const { toast } = entry;
      if (timers.has(toast.id)) continue;
      const ms = toast.durationMs ?? (toast.kind === "warning" ? WARNING_TOAST_MS : DEFAULT_TOAST_MS);
      const timerId = window.setTimeout(() => {
        timers.delete(toast.id);
        const currentGroup = visibleEntriesRef.current.find((e) => e.toast.id === toast.id);
        dismissGroup(currentGroup !== undefined ? currentGroup.ids : entry.ids);
      }, ms);
      timers.set(toast.id, timerId);
    }
  }, [deferred, visible, visibleEntries]);

  useEffect(() => {
    const timers = timersRef.current;
    return () => { for (const timerId of timers.values()) window.clearTimeout(timerId); timers.clear(); };
  }, []);

  if (visible.length === 0) return null;

  const width = compact ? 340 : 400;

  const stackNode = (
    <div style={STACK_STYLE} role="status" aria-live="polite" aria-relevant="additions" data-testid="toast-stack">
      {visibleEntries.map(({ toast, ids, count }) => {
        const meta = KIND_META[toast.kind] ?? KIND_META.notice;
        const resolvedIcon = inferToastDomainIcon(toast);
        return (
          <div
            key={toast.id}
            data-testid={`toast-item-${toast.id}`}
            data-toast-kind={toast.kind}
            style={{ ...CARD_BASE_STYLE, width, borderColor: meta.border, transition: reducedMotion ? "none" : "opacity 180ms ease" }}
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
              onClick={() => dismissGroup(ids)}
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
