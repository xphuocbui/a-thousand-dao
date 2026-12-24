/**
 * Explicit magenta-striped placeholder frame for unwired or missing icons/art.
 *
 * Ensures missing assets are visibly flagged as `PLACEHOLDER` and never
 * disguised as finished-looking stand-ins. Uses zero raw `#hex` literals.
 */

import type { CSSProperties } from "react";

export interface PlaceholderArtProps {
  readonly width?: number;
  readonly height?: number;
  readonly label?: string;
  readonly title?: string;
  readonly className?: string;
  readonly testId?: string;
}

/** Renders an unmistakable magenta-striped `PLACEHOLDER` art frame. */
export function PlaceholderArt({
  width = 44,
  height = 44,
  label = "PLACEHOLDER",
  title,
  className,
  testId = "placeholder-art",
}: PlaceholderArtProps) {
  const frameStyle: CSSProperties = {
    position: "relative",
    flex: "none",
    width,
    height,
    borderRadius: 3,
    border: "1px solid magenta",
    backgroundImage:
      "repeating-linear-gradient(-45deg, hsl(300 100% 50% / 0.42) 0px, hsl(300 100% 50% / 0.42) 5px, var(--ttd-recess) 5px, var(--ttd-recess) 10px)",
    display: "flex",
    alignItems: "center",
    justifyContent: "center",
    overflow: "hidden",
    userSelect: "none",
  };

  const badgeStyle: CSSProperties = {
    padding: "1px 3px",
    borderRadius: 2,
    backgroundColor: "var(--ttd-recess-translucent)",
    border: "1px solid magenta",
    color: "var(--ttd-bone)",
    fontSize: "var(--ttd-text-xs)",
    fontWeight: 700,
    letterSpacing: "0.03em",
    lineHeight: 1.1,
    textAlign: "center",
    maxWidth: "94%",
    overflow: "hidden",
    textOverflow: "ellipsis",
    whiteSpace: "nowrap",
  };

  return (
    <div
      className={className}
      style={frameStyle}
      role="img"
      aria-label={title ?? label}
      title={title ?? label}
      data-testid={testId}
      data-placeholder-art="true"
    >
      <span style={badgeStyle}>{label}</span>
    </div>
  );
}
