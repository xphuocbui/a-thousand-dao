/**
 * Clickable entity link and safe inline markup renderer (`[[key|shown]]`, `[i]...[/i]`).
 *
 * Uses Lane 2D `parseMarkup` exclusively (zero `dangerouslySetInnerHTML`), pushes
 * linked targets into `WindowHost` history, and hooks `TooltipChain` hover previews.
 */

import type { CSSProperties, MouseEvent, ReactNode } from "react";
import type { TooltipView } from "@ttd/bridge-types";
import { parseMarkup, type MarkupNode } from "../../l10n/index.js";
import {
  hoverWindowTooltip,
  leaveWindowTooltip,
  useActiveWindowTooltipRootKey,
} from "./WindowTooltipPortal.js";
import {
  inferWindowKindForEntity,
  navigateToWindow,
} from "./window_runtime.js";

export interface EntityLinkProps {
  readonly entityKey: string;
  readonly label: string;
  readonly targetKind?: string;
  readonly tooltipPreview?: TooltipView;
  readonly className?: string;
  readonly style?: CSSProperties;
  readonly testId?: string;
  readonly onAfterNavigate?: () => void;
}

/** Clickable Rosewood entity reference with `WindowHost` push and `TooltipChain` hover. */
export function EntityLink({
  entityKey,
  label,
  targetKind,
  tooltipPreview,
  className = "ttd-tooltip-link",
  style,
  testId,
  onAfterNavigate,
}: EntityLinkProps) {
  const activeTooltipRoot = useActiveWindowTooltipRootKey();
  const describedBy = activeTooltipRoot === entityKey.trim() ? "ttd-win-tooltip-card-0" : undefined;

  const handleMouseEnter = (ev: MouseEvent<HTMLButtonElement>): void => {
    const rect = ev.currentTarget.getBoundingClientRect();
    hoverWindowTooltip(entityKey, rect.left, rect.bottom, tooltipPreview);
  };

  const handleClick = (ev: MouseEvent<HTMLButtonElement>): void => {
    ev.stopPropagation();
    const resolvedKind = targetKind ?? inferWindowKindForEntity(entityKey);
    const cleanedSubject = entityKey
      .replace(/^(person|sect|prov|place|market|mk):/i, "")
      .trim();
    navigateToWindow(resolvedKind, cleanedSubject);
    onAfterNavigate?.();
  };

  return (
    <button
      type="button"
      className={className}
      style={style}
      data-entity-key={entityKey}
      data-testid={testId}
      aria-describedby={describedBy}
      onMouseEnter={handleMouseEnter}
      onMouseLeave={leaveWindowTooltip}
      onClick={handleClick}
    >
      {label}
    </button>
  );
}

export interface RichMarkupTextProps {
  readonly markup: string;
  readonly testId?: string;
}

function renderNodes(nodes: readonly MarkupNode[], prefix: string): ReactNode[] {
  return nodes.map((node, index) => {
    const key = `${prefix}-${index}`;
    if (node.kind === "text") {
      return <span key={key}>{node.text}</span>;
    }
    if (node.kind === "italic") {
      return <em key={key}>{renderNodes(node.children, key)}</em>;
    }
    return (
      <EntityLink
        key={key}
        entityKey={node.key}
        label={node.shown}
      />
    );
  });
}

/** Renders `[[key|shown]]` and `[i]...[/i]` markup safely without `dangerouslySetInnerHTML`. */
export function RichMarkupText({ markup, testId }: RichMarkupTextProps) {
  const nodes = parseMarkup(markup);
  return <span data-testid={testId}>{renderNodes(nodes, "mk")}</span>;
}
