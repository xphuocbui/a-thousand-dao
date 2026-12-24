/**
 * Reusable Rosewood build pre-flight strip mirroring `build_preflight_strip.gd`.
 *
 * Renders clutter-free pre-flight status badges, vector micro-icons (zero font tofu),
 * zero-offense / padlock warnings, and clickable drill-down navigation using only
 * semantic CSS variables from `src/theme/rosewood.css`.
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

function toneVars(tone: PreflightTone): {
  readonly border: string;
  readonly bg: string;
  readonly fg: string;
} {
  switch (tone) {
    case "error":
      return {
        border: "var(--ttd-cinnabar-light)",
        bg: "var(--ttd-cinnabar)",
        fg: "var(--ttd-bone)",
      };
    case "warn":
      return {
        border: "var(--ttd-amber-wood)",
        bg: "var(--ttd-amber-paper)",
        fg: "var(--ttd-parchment)",
      };
    case "ok":
      return {
        border: "var(--ttd-jade)",
        bg: "var(--ttd-jade-dim)",
        fg: "var(--ttd-parchment)",
      };
    case "neutral":
      return {
        border: "var(--ttd-gilt)",
        bg: "var(--ttd-recess)",
        fg: "var(--ttd-bone)",
      };
  }
}

function PreflightMicroIcon({
  kind,
  color,
}: {
  readonly kind: PreflightIconKind;
  readonly color: string;
}) {
  return (
    <svg
      width={12}
      height={12}
      viewBox="0 0 16 16"
      fill="none"
      aria-hidden="true"
      style={{ flex: "none", display: "block" }}
    >
      {kind === "lock" && (
        <>
          <path
            d="M4.5 7V5.2a3.5 3.5 0 0 1 7 0V7"
            stroke={color}
            strokeWidth={1.6}
            strokeLinecap="round"
          />
          <rect x={3} y={7} width={10} height={7} rx={1.5} fill={color} />
          <circle cx={8} cy={10.5} r={1.2} fill="var(--ttd-recess)" />
        </>
      )}
      {kind === "warn" && (
        <>
          <path d="M8 2L14.5 13.5H1.5L8 2Z" fill={color} />
          <path d="M8 6V9.4" stroke="var(--ttd-recess)" strokeWidth={1.6} strokeLinecap="round" />
          <circle cx={8} cy={11.5} r={1} fill="var(--ttd-recess)" />
        </>
      )}
      {kind === "strike" && (
        <>
          <circle cx={8} cy={8} r={5.8} stroke={color} strokeWidth={1.6} />
          <path d="M4.2 4.2L11.8 11.8" stroke={color} strokeWidth={1.6} strokeLinecap="round" />
        </>
      )}
      {kind === "ok" && (
        <path
          d="M3 8.4L6.5 11.8L13.2 4.5"
          stroke={color}
          strokeWidth={1.8}
          strokeLinecap="round"
          strokeLinejoin="round"
        />
      )}
    </svg>
  );
}

/** Displays compact Rosewood pre-flight badges with drill-down click targets. */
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
    border: "1px solid var(--ttd-gilt)",
    borderRadius: 4,
    backgroundColor: "var(--ttd-recess)",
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
    <div style={stripStyle} data-testid={testId} role="region" aria-label={title ?? uiText(lang, "Preflight checks", "Kiểm tra trước")}>
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
        }}
      >
        <span style={SUBTLE_LABEL_STYLE}>
          {title ?? uiText(lang, "Pre-Flight Check", "Kiểm Tra Chuẩn Bị")}
        </span>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", fontVariantNumeric: "tabular-nums" }}>
          {errorCount > 0
            ? `${errorCount} ${uiText(lang, "critical", "nguy cấp")}`
            : warnCount > 0
              ? `${warnCount} ${uiText(lang, "warning", "cảnh báo")}`
              : uiText(lang, "Ready", "Sẵn sàng")}
        </span>
      </div>

      {items.length === 0 ? (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-jade)" }}>
          {uiText(lang, "All readiness checks clear.", "Tất cả kiểm tra đều ổn.")}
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

            if (clickable) {
              return (
                <button
                  key={item.id}
                  type="button"
                  style={badgeStyle}
                  title={item.detail ?? item.label}
                  data-testid={`preflight-badge-${item.id}`}
                  data-tone={item.tone}
                  onClick={() => handleClick(item)}
                >
                  <PreflightMicroIcon kind={iconKind} color={palette.border} />
                  <span>{item.label}</span>
                  {item.detail !== undefined && !compact && (
                    <span style={{ opacity: 0.85 }}>· {item.detail}</span>
                  )}
                </button>
              );
            }

            return (
              <span
                key={item.id}
                style={badgeStyle}
                title={item.detail ?? item.label}
                data-testid={`preflight-badge-${item.id}`}
                data-tone={item.tone}
              >
                <PreflightMicroIcon kind={iconKind} color={palette.border} />
                <span>{item.label}</span>
                {item.detail !== undefined && !compact && (
                  <span style={{ opacity: 0.85 }}>· {item.detail}</span>
                )}
              </span>
            );
          })}
        </div>
      )}
    </div>
  );
}
