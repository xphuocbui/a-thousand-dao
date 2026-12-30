/**
 * Standing-rule placeholder frame for missing or unwired portraits, paintings, and icons (`T-121`).
 *
 * - Default `"missing"` variant renders the unmistakable magenta-striped `PLACEHOLDER` frame
 *   overlaid with a crisp inline SVG Rosewood ink-wash crest/sigil (zero external image requests,
 *   zero 404 console spam, zero raw `?` boxes, zero broken `<img>` alt-text frames).
 * - Optional `"crest"` variant renders a stylized Rosewood lacquer ink-wash sigil plate for
 *   deliberate generic/unassigned slots.
 * - Uses explicit surface-safe Rosewood contrast tokens (`--ttd-lacquer-deep` / `--ttd-gold-tab`,
 *   `> 12:1` contrast on both dark lacquer and `.ttd-parchment-window` parchment), zero raw `#hex`,
 *   and shared Rosewood tooltips (`createTooltipTriggerProps`, zero native HTML `title=`).
 */

import { useEffect, useState, type CSSProperties } from "react";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";

export type PlaceholderArtKind = "portrait" | "painting" | "icon" | "banner";
export type PlaceholderArtVariant = "missing" | "crest";

export interface PlaceholderArtProps {
  readonly width?: number | string;
  readonly height?: number | string;
  readonly label?: string;
  readonly title?: string;
  readonly kind?: PlaceholderArtKind;
  readonly variant?: PlaceholderArtVariant;
  readonly tooltip?: string;
  readonly className?: string;
  readonly style?: CSSProperties;
  readonly testId?: string;
}

function InkWashSigil({ kind, compact }: { readonly kind: PlaceholderArtKind; readonly compact: boolean }) {
  const dim = compact ? 22 : 34;
  return (
    <svg
      width={dim}
      height={dim}
      viewBox="0 0 40 40"
      aria-hidden="true"
      data-testid="placeholder-art-sigil"
      style={{
        position: "absolute",
        opacity: 0.32,
        color: "var(--ttd-brass-bright)",
        pointerEvents: "none",
      }}
    >
      <circle cx={20} cy={20} r={17} fill="none" stroke="currentColor" strokeWidth={1.5} strokeDasharray="3 2" />
      <circle cx={20} cy={20} r={12} fill="none" stroke="currentColor" strokeWidth={1} />
      {kind === "portrait" ? (
        <>
          <circle cx={20} cy={15} r={4.5} fill="none" stroke="currentColor" strokeWidth={1.5} />
          <path d="M12 29c1.6-4.4 4.5-6.5 8-6.5s6.4 2.1 8 6.5" fill="none" stroke="currentColor" strokeWidth={1.5} strokeLinecap="round" />
        </>
      ) : kind === "painting" || kind === "banner" ? (
        <>
          <path d="M8 27l7-9 5 6 4-5 8 8" fill="none" stroke="currentColor" strokeWidth={1.5} strokeLinejoin="round" strokeLinecap="round" />
          <circle cx={27} cy={13} r={2.4} fill="currentColor" />
        </>
      ) : (
        <>
          <polygon points="20,9 29,20 20,31 11,20" fill="none" stroke="currentColor" strokeWidth={1.5} />
          <circle cx={20} cy={20} r={3} fill="currentColor" />
        </>
      )}
    </svg>
  );
}

/** Renders an unmistakable Rosewood ink-wash & magenta-striped `PLACEHOLDER` art frame. */
export function PlaceholderArt({
  width = 44,
  height = 44,
  label = "PLACEHOLDER",
  title,
  kind = "icon",
  variant = "missing",
  tooltip,
  className,
  style,
  testId = "placeholder-art",
}: PlaceholderArtProps) {
  const numW = typeof width === "number" ? width : 64;
  const numH = typeof height === "number" ? height : 64;
  const compact = numW < 48 || numH < 48;
  const cleanLabel = label.trim().length > 0 && label.trim() !== "?" ? label.trim() : "PLACEHOLDER";
  const accessibleName = title?.trim() || cleanLabel;
  const tipProps = tooltip !== undefined && tooltip.trim().length > 0
    ? createTooltipTriggerProps<HTMLDivElement>({
        entityKey: `ui:placeholder:${testId}:${kind}`,
        inlineFallback: buildInlineTooltip(`ui:placeholder:${testId}:${kind}`, accessibleName, tooltip.trim()),
      })
    : undefined;

  const isCrest = variant === "crest";
  const frameStyle: CSSProperties = {
    position: "relative",
    flex: "none",
    width,
    height,
    borderRadius: 3,
    border: `1px solid ${isCrest ? "var(--ttd-brass-line)" : "var(--ttd-placeholder-border)"}`,
    backgroundColor: "var(--ttd-lacquer-deep)",
    backgroundImage: isCrest
      ? "radial-gradient(circle at center, var(--ttd-lacquer-elevated), var(--ttd-lacquer-deep))"
      : "repeating-linear-gradient(-45deg, var(--ttd-placeholder-stripe) 0px, var(--ttd-placeholder-stripe) 5px, var(--ttd-lacquer-deep) 5px, var(--ttd-lacquer-deep) 10px)",
    display: "flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
    userSelect: "none",
    ...style,
  };

  const microBadge = typeof width === "number" && width < 56;
  const narrowBadge = typeof width === "number" && width < 84;
  const badgeStyle: CSSProperties = {
    position: "relative",
    zIndex: 1,
    padding: narrowBadge ? "1px 2px" : "2px 6px",
    borderRadius: 2,
    backgroundColor: "var(--ttd-lacquer-deep)",
    border: `1px solid ${isCrest ? "var(--ttd-brass-bright)" : "var(--ttd-placeholder-border)"}`,
    color: "var(--ttd-gold-tab)",
    fontSize: microBadge
      ? 6.5
      : narrowBadge
        ? (cleanLabel.length >= 10 ? 6.5 : 8)
        : "var(--ttd-text-xs)",
    fontWeight: 700,
    letterSpacing: narrowBadge ? 0 : "0.03em",
    lineHeight: microBadge ? 1.05 : 1.15,
    textAlign: "center",
    maxWidth: "96%",
    overflow: "hidden",
    textOverflow: microBadge ? "clip" : "ellipsis",
    whiteSpace: microBadge ? "normal" : "nowrap",
    ...(microBadge ? { overflowWrap: "anywhere" } : {}),
  };

  return (
    <div
      className={className}
      style={frameStyle}
      role="img"
      aria-label={accessibleName}
      data-testid={testId}
      data-placeholder-art="true"
      data-placeholder-kind={kind}
      data-placeholder-variant={variant}
      {...(tipProps ?? {})}
    >
      <InkWashSigil kind={kind} compact={compact} />
      <span style={badgeStyle}>{cleanLabel}</span>
    </div>
  );
}

export interface ArtImageWithFallbackProps {
  readonly src: string | null | undefined;
  readonly alt: string;
  readonly width: number;
  readonly height: number;
  readonly kind?: PlaceholderArtKind;
  readonly fallbackLabel?: string;
  readonly imgStyle?: CSSProperties;
  readonly className?: string;
  readonly testId?: string;
  readonly placeholderTestId?: string;
}

/** Renders an illustration `<img>` that automatically falls back to `<PlaceholderArt>` on missing URL or load error. */
export function ArtImageWithFallback({
  src,
  alt,
  width,
  height,
  kind = "portrait",
  fallbackLabel = "PLACEHOLDER",
  imgStyle,
  className,
  testId,
  placeholderTestId,
}: ArtImageWithFallbackProps) {
  const cleanSrc = typeof src === "string" ? src.trim() : "";
  const [failedSrc, setFailedSrc] = useState<string | null>(null);

  useEffect(() => {
    setFailedSrc(null);
  }, [cleanSrc]);

  if (cleanSrc.length === 0 || failedSrc === cleanSrc) {
    return (
      <PlaceholderArt
        width={width}
        height={height}
        kind={kind}
        label={fallbackLabel}
        title={alt}
        {...(className !== undefined ? { className } : {})}
        testId={placeholderTestId ?? (testId !== undefined ? `${testId}-placeholder` : "placeholder-art")}
      />
    );
  }

  return (
    <img
      src={cleanSrc}
      alt={alt}
      width={width}
      height={height}
      className={className}
      data-testid={testId}
      onError={() => setFailedSrc(cleanSrc)}
      style={{ width, height, objectFit: "cover", display: "block", ...imgStyle }}
    />
  );
}
