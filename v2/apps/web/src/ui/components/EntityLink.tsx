/**
 * Clickable entity link and safe inline markup renderer (`[[key|shown]]`, `[i]...[/i]`,
 * `{sym:id}` / `{sym_id}`, and safe v1 `[img]...[/img]` tokens).
 *
 * Uses `parseMarkup` exclusively (zero `dangerouslySetInnerHTML`), pushes linked
 * targets into `WindowHost` history, hooks `TooltipChain` hover previews, and renders
 * crisp `>= 14px` painted inline symbols with `white-space: nowrap` icon-word binding.
 */

import type { CSSProperties, FocusEvent, KeyboardEvent, MouseEvent, ReactNode } from "react";
import type { TooltipView } from "@ttd/bridge-types";
import { parseMarkup, type MarkupNode } from "../../l10n/index.js";
import { isImeComposingEvent } from "../input/index.js";
import { getCachedPersistedSettings } from "../settings/settings_helpers.js";
import { isTooltipFocusRestoring } from "../tooltip/tooltip_chain.js";
import { toWireEntityKey } from "../tooltip/tooltip_layout.js";
import { InlineSymbol, resolveEntityInlineIcon } from "./InlineSymbol.js";
import { useDocumentColorblind } from "./asset_resolvers.js";
import {
  hoverWindowTooltip,
  leaveWindowTooltip,
  openWindowTooltipImmediate,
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
  /** Prepend a crisp painted inline icon derived from `entityKey` (default `false`; enabled in `RichMarkupText`). */
  readonly showIcon?: boolean;
  /** Inline prefix icon size in px (clamped `>= 14`, default `14`). */
  readonly iconSize?: number;
  readonly className?: string;
  readonly style?: CSSProperties;
  readonly testId?: string;
  readonly onAfterNavigate?: () => void;
}

function splitFirstWord(text: string): readonly [string, string] {
  const match = /^(\S+)([\s\S]*)$/.exec(text);
  if (match === null) return [text, ""];
  return [match[1] ?? text, match[2] ?? ""];
}

/**
 * Resolves the window and subject an entity key opens. `province:v12`, `province:12` and `prov:v12`
 * all open the `provinces` window on `v12`.
 */
export function resolveEntityLinkTarget(
  entityKey: string,
  targetKind?: string,
): { readonly kind: string; readonly subject: string } {
  const key = toWireEntityKey(entityKey);
  return {
    kind: targetKind ?? inferWindowKindForEntity(key),
    subject: key.replace(/^(person|sect|prov|place|market|mk):/i, "").trim(),
  };
}

/** Clickable Rosewood entity reference with `WindowHost` push and `TooltipChain` hover. */
export function EntityLink({
  entityKey,
  label,
  targetKind,
  tooltipPreview,
  showIcon = false,
  iconSize = 14,
  className = "ttd-tooltip-link",
  style,
  testId,
  onAfterNavigate,
}: EntityLinkProps) {
  const activeTooltipRoot = useActiveWindowTooltipRootKey();
  const colorblind = useDocumentColorblind();
  const describedBy = activeTooltipRoot === entityKey.trim() ? "ttd-win-tooltip-card-0" : undefined;
  const iconUrl = showIcon ? resolveEntityInlineIcon(entityKey, colorblind) : null;
  const px = Math.max(14, Math.round(iconSize));

  const previewTooltip = (ev: MouseEvent<HTMLButtonElement> | FocusEvent<HTMLButtonElement>): void => {
    const rect = ev.currentTarget.getBoundingClientRect();
    hoverWindowTooltip(entityKey, rect.left, rect.bottom, tooltipPreview, ev.currentTarget);
  };

  const handleClick = (ev: MouseEvent<HTMLButtonElement>): void => {
    ev.stopPropagation();
    const target = resolveEntityLinkTarget(entityKey, targetKind);
    navigateToWindow(target.kind, target.subject);
    onAfterNavigate?.();
  };

  const handleKeyDown = (ev: KeyboardEvent<HTMLButtonElement>): void => {
    if (isImeComposingEvent(ev.nativeEvent)) return;
    const allowQ = getCachedPersistedSettings().letter_hotkeys !== false;
    const wantsTip = ev.key === "F2" || ((ev.key === "q" || ev.key === "Q") && allowQ);
    if (!wantsTip) return;
    ev.preventDefault();
    ev.stopPropagation();
    const rect = ev.currentTarget.getBoundingClientRect();
    openWindowTooltipImmediate(entityKey, rect.left, rect.bottom, tooltipPreview, ev.currentTarget);
  };

  const [firstWord, restLabel] = iconUrl !== null ? splitFirstWord(label) : [label, ""];

  return (
    <button
      type="button"
      className={className}
      style={style}
      data-entity-key={entityKey}
      data-testid={testId}
      aria-describedby={describedBy}
      onMouseEnter={previewTooltip}
      onMouseLeave={leaveWindowTooltip}
      onFocus={(ev) => {
        if (!isTooltipFocusRestoring()) previewTooltip(ev);
      }}
      onBlur={() => leaveWindowTooltip()}
      onKeyDown={handleKeyDown}
      onClick={handleClick}
    >
      {iconUrl !== null ? (
        <>
          <span style={{ whiteSpace: "nowrap" }}>
            <img
              src={iconUrl}
              alt=""
              aria-hidden="true"
              width={px}
              height={px}
              decoding="sync"
              style={{
                display: "inline-block",
                width: px,
                height: px,
                verticalAlign: "-0.15em",
                marginRight: "0.22em",
                objectFit: "contain",
              }}
            />
            {firstWord}
          </span>
          {restLabel}
        </>
      ) : (
        label
      )}
    </button>
  );
}

export interface RichMarkupTextProps {
  readonly markup: string;
  /** Prepend a `14px` painted inline icon on `[[key|shown]]` links (default `true`). */
  readonly showLinkIcons?: boolean;
  /** Inline symbol and link icon size in px (clamped `>= 14`, default `14`). */
  readonly iconSize?: number;
  readonly testId?: string;
}

function renderNodes(
  nodes: readonly MarkupNode[],
  prefix: string,
  showLinkIcons: boolean,
  iconSize: number,
): ReactNode[] {
  return nodes.map((node, index) => {
    const key = `${prefix}-${index}`;
    if (node.kind === "text") {
      return <span key={key}>{node.text}</span>;
    }
    if (node.kind === "symbol") {
      return <InlineSymbol key={key} id={node.src ?? node.id} size={iconSize} gapRight={2} />;
    }
    if (node.kind === "italic") {
      return <em key={key}>{renderNodes(node.children, key, showLinkIcons, iconSize)}</em>;
    }
    return (
      <EntityLink
        key={key}
        entityKey={node.key}
        label={node.shown}
        showIcon={showLinkIcons}
        iconSize={iconSize}
      />
    );
  });
}

/**
 * Renders `[[key|shown]]`, `[i]...[/i]`, `{sym:id}`, `{sym_id}`, and safe `[img]...[/img]`
 * markup with painted inline icons and zero `dangerouslySetInnerHTML`.
 */
export function RichMarkupText({
  markup,
  showLinkIcons = true,
  iconSize = 14,
  testId,
}: RichMarkupTextProps) {
  const nodes = parseMarkup(markup);
  return <span data-testid={testId}>{renderNodes(nodes, "mk", showLinkIcons, iconSize)}</span>;
}
