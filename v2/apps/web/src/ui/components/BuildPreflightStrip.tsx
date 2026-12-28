/**
 * Reusable Rosewood build pre-flight strip mirroring `build_preflight_strip.gd`.
 *
 * Uses painted verdict/warning/lock icons (`badge_lock_brass`, `badge_warn_brass`,
 * `badge_verdict_no`, `badge_verdict_yes`) instead of inline SVGs, with clickable
 * drill-down navigation and semantic CSS variables (zero raw `#hex`).
 */

import type { CSSProperties } from "react";
import { navigateToWindow } from "./window_runtime.js";
import { SUBTLE_LABEL_STYLE, uiText, type UiLang } from "./panel_styles.js";

export type PreflightTone = "ok" | "warn" | "error" | "neutral";
export type PreflightIconKind = "lock" | "warn" | "strike" | "ok";

export interface PreflightBadgeItem {
  readonly id: string;
  readonly label: string;
  readonly detail?: string;
  readonly tone: PreflightTone;
  readonly icon?: PreflightIconKind;
  readonly targetKind?: string;
  readonly targetSubject?: string;
  readonly targetSection?: string;
}

export interface BuildPreflightStripProps {
  readonly title?: string;
  readonly items: readonly PreflightBadgeItem[];
  readonly lang?: UiLang;
  readonly compact?: boolean;
  readonly testId?: string;
  readonly onSelectItem?: (item: PreflightBadgeItem) => void;
}

const PREFLIGHT_ICON_URLS: Readonly<Record<PreflightIconKind, string>> = {
  lock: "/assets/icons/ui/badge_lock_brass.png",
  warn: "/assets/icons/ui/badge_warn_brass.png",
  strike: "/assets/icons/ui/badge_verdict_no.png",
  ok: "/assets/icons/ui/badge_verdict_yes.png",
};

function toneVars(tone: PreflightTone): {
  readonly border: string;
  readonly bg: string;
  readonly fg: string;
} {
  switch (tone) {
    case "error":
      return {
        border: "var(--ttd-crimson-edge)",
        bg: "var(--ttd-crimson-lacquer)",
        fg: "var(--ttd-gold-text)",
      };
    case "warn":
      return {
        border: "var(--ttd-amber-wood)",
        bg: "var(--ttd-amber-paper)",
        fg: "var(--ttd-gold-text)",
      };
    case "ok":
      return {
        border: "var(--ttd-jade)",
        bg: "var(--ttd-jade-dim)",
        fg: "var(--ttd-surface-ink)",
      };
    case "neutral":
      return {
        border: "var(--ttd-brass-line)",
        bg: "var(--ttd-surface-card)",
        fg: "var(--ttd-surface-ink)",
      };
  }
}

/** Displays compact Rosewood pre-flight badges with painted icons and drill-down links. */
export function BuildPreflightStrip({
  title,
  items,
  lang = "en",
  compact = false,
  testId = "build-preflight-strip",
  onSelectItem,
}: BuildPreflightStripProps) {
  const stripStyle: CSSProperties = {
    display: "flex",
    flexDirection: "column",
    gap: compact ? 4 : 6,
    padding: compact ? "5px 7px" : "7px 9px",
    border: "1px solid var(--ttd-surface-border)",
    borderRadius: 4,
    backgroundColor: "var(--ttd-surface-recess)",
    color: "var(--ttd-surface-ink)",
  };

  const handleClick = (item: PreflightBadgeItem): void => {
    if (onSelectItem !== undefined) {
      onSelectItem(item);
      return;
    }
    if (item.targetKind !== undefined && item.targetKind.length > 0) {
      navigateToWindow(item.targetKind, item.targetSubject ?? "", item.targetSection ?? "");
    }
  };

  const errorCount = items.filter((it) => it.tone === "error").length;
  const warnCount = items.filter((it) => it.tone === "warn").length;

  return (
    <div
      style={stripStyle}
      data-testid={testId}
      role="region"
      aria-label={title ?? uiText(lang, "Preflight checks", "Kiểm tra trước", "行前检查")}
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
        }}
      >
        <span style={SUBTLE_LABEL_STYLE}>
          {title ?? uiText(lang, "Pre-Flight Check", "Kiểm Tra Chuẩn Bị", "战前准备检查")}
        </span>
        <span
          style={{
            fontSize: "var(--ttd-text-xs)",
            color: "var(--ttd-surface-muted)",
            fontVariantNumeric: "tabular-nums",
          }}
        >
          {errorCount > 0
            ? `${errorCount} ${uiText(lang, "critical", "nguy cấp", "严重")}`
            : warnCount > 0
              ? `${warnCount} ${uiText(lang, warnCount === 1 ? "warning" : "warnings", "cảnh báo", "警告")}`
              : uiText(lang, "Ready", "Sẵn sàng", "已就绪")}
        </span>
      </div>

      {items.length === 0 ? (
        <div
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 5,
            fontSize: "var(--ttd-text-compact)",
            color: "var(--ttd-jade)",
          }}
        >
          <img
            src={PREFLIGHT_ICON_URLS.ok}
            alt=""
            aria-hidden="true"
            width={13}
            height={13}
            style={{ objectFit: "contain" }}
          />
          {uiText(lang, "All readiness checks clear.", "Tất cả kiểm tra đều ổn.", "全部就绪检查已通过。")}
        </div>
      ) : (
        <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
          {items.map((item) => {
            const palette = toneVars(item.tone);
            const clickable = onSelectItem !== undefined || item.targetKind !== undefined;
            const iconKind =
              item.icon ??
              (item.tone === "error" ? "lock" : item.tone === "warn" ? "warn" : "ok");
            const badgeStyle: CSSProperties = {
              display: "inline-flex",
              alignItems: "center",
              gap: 5,
              padding: compact ? "2px 6px" : "3px 8px",
              borderRadius: 3,
              border: `1px solid ${palette.border}`,
              backgroundColor: palette.bg,
              color: palette.fg,
              fontFamily: "var(--ttd-font-body)",
              fontSize: "var(--ttd-text-xs)",
              lineHeight: 1.3,
              cursor: clickable ? "pointer" : "default",
              textAlign: "left",
            };

            const content = (
              <>
                <img
                  src={PREFLIGHT_ICON_URLS[iconKind]}
                  alt=""
                  aria-hidden="true"
                  width={13}
                  height={13}
                  style={{ flexShrink: 0, objectFit: "contain", display: "block" }}
                />
                <span>{item.label}</span>
                {item.detail !== undefined && !compact && (
                  <span style={{ opacity: 0.85 }}>· {item.detail}</span>
                )}
              </>
            );

            if (clickable) {
              return (
                <button
                  key={item.id}
                  type="button"
                  style={badgeStyle}
                  aria-label={item.detail ? `${item.label} — ${item.detail}` : item.label}
                  data-testid={`preflight-badge-${item.id}`}
                  data-tone={item.tone}
                  onClick={() => handleClick(item)}
                >
                  {content}
                </button>
              );
            }

            return (
              <span
                key={item.id}
                style={badgeStyle}
                aria-label={item.detail ? `${item.label} — ${item.detail}` : item.label}
                data-testid={`preflight-badge-${item.id}`}
                data-tone={item.tone}
              >
                {content}
              </span>
            );
          })}
        </div>
      )}
    </div>
  );
}
