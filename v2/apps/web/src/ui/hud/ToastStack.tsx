/**
 * Bottom-center HUD Toast stack ported from v1 `src/ui/hud/toast_stack.gd`.
 *
 * Shows at most 3 simultaneous toasts (newest on top), supports deferred FIFO queueing
 * during fight/tribulation/menu overlays, honors reduced motion, announces via
 * `aria-live="polite"`, and uses verified painted icons (`achievement_earned.png`, etc.)
 * with strictly Song-Ming Rosewood CSS variables (zero raw `#hex`).
 */

import { useEffect, type CSSProperties } from "react";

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

const KIND_META: Readonly<
  Record<ToastKind, { readonly border: string; readonly eyebrowVar: string; readonly icon: string; readonly labelEn: string; readonly labelVi: string }>
> = {
  achievement: {
    border: "var(--ttd-brass-bright)",
    eyebrowVar: "var(--ttd-amber-wood)",
    icon: "/assets/icons/ui/achievement_earned.png",
    labelEn: "Achievement Earned",
    labelVi: "Thành Tựu Mới",
  },
  notice: {
    border: "var(--ttd-brass-line)",
    eyebrowVar: "var(--ttd-gold-tab)",
    icon: "/assets/icons/ui/status_star.png",
    labelEn: "Notice",
    labelVi: "Thông báo",
  },
  warning: {
    border: "var(--ttd-cinnabar-light)",
    eyebrowVar: "var(--ttd-foe-wood)",
    icon: "/assets/icons/ui/badge_warn_brass.png",
    labelEn: "Warning",
    labelVi: "Cảnh báo",
  },
  milestone: {
    border: "var(--ttd-jade)",
    eyebrowVar: "var(--ttd-delta-pos-wood)",
    icon: "/assets/icons/ui/medallion_breakthrough.png",
    labelEn: "Milestone",
    labelVi: "Cột mốc",
  },
};

const STACK_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  alignItems: "center",
  gap: 6,
  pointerEvents: "none",
};

const CARD_BASE_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 10,
  padding: "8px 10px",
  borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-translucent)",
  border: "1.5px solid var(--ttd-brass-bright)",
  boxShadow: "0 6px 16px var(--ttd-shadow)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  pointerEvents: "auto",
};

/** Renders up to 3 stacked HUD toast cards with deterministic auto-dismiss timers. */
export function ToastStack({
  toasts,
  deferred = false,
  compact = false,
  reducedMotion = false,
  locale = "en",
  onDismiss,
}: ToastStackProps) {
  const visible = deferred ? [] : toasts.slice(0, MAX_VISIBLE_TOASTS);

  useEffect(() => {
    if (deferred || visible.length === 0) return undefined;
    const timers = visible.map((toast) => {
      const ms = toast.durationMs ?? (toast.kind === "warning" ? WARNING_TOAST_MS : DEFAULT_TOAST_MS);
      return window.setTimeout(() => onDismiss(toast.id), ms);
    });
    return () => {
      for (const id of timers) window.clearTimeout(id);
    };
  }, [deferred, onDismiss, visible]);

  if (visible.length === 0) {
    return null;
  }

  const width = compact ? 340 : 400;

  return (
    <div
      style={STACK_STYLE}
      role="status"
      aria-live="polite"
      aria-relevant="additions"
      data-testid="toast-stack"
    >
      {visible.map((toast) => {
        const meta = KIND_META[toast.kind] ?? KIND_META.notice;
        return (
          <div
            key={toast.id}
            data-testid={`toast-item-${toast.id}`}
            data-toast-kind={toast.kind}
            style={{
              ...CARD_BASE_STYLE,
              width,
              borderColor: meta.border,
              transition: reducedMotion ? "none" : "opacity 180ms ease",
            }}
          >
            <img
              src={toast.iconUrl ?? meta.icon}
              alt=""
              width={28}
              height={28}
              style={{ objectFit: "contain", flexShrink: 0 }}
            />
            <div style={{ flex: 1, minWidth: 0 }}>
              <div
                style={{
                  fontSize: "var(--ttd-text-xs)",
                  textTransform: "uppercase",
                  letterSpacing: "0.06em",
                  fontWeight: 700,
                  color: meta.eyebrowVar,
                }}
              >
                {locale === "vi" ? meta.labelVi : meta.labelEn}
              </div>
              <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 600, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {toast.title}
              </div>
              {toast.detail !== undefined && toast.detail.length > 0 && (
                <div style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-bone-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {toast.detail}
                </div>
              )}
            </div>
            <button
              type="button"
              onClick={() => onDismiss(toast.id)}
              aria-label="Dismiss notification"
              style={{
                background: "transparent",
                border: "1px solid var(--ttd-brass-line)",
                borderRadius: 3,
                color: "var(--ttd-gold-text)",
                width: 22,
                height: 22,
                cursor: "pointer",
                flexShrink: 0,
              }}
            >
              ×
            </button>
          </div>
        );
      })}
    </div>
  );
}
