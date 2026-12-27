/**
 * v1 `270px` `ELEVEN SCROLLS` dark-button left rail for Heavenly Codex (`V18` RL-C01).
 *
 * Matches `codex_window.gd:173-180,325-336,362-389`: matte paper inset panel with
 * `win_codex.png`, uppercase `ELEVEN SCROLLS`, `10px` brass filigree rule, and 11
 * full-width `30px` dark rosewood pill buttons displaying `[known/total]` counters.
 */

import type { ReactNode } from "react";
import { uiText, type UiLang } from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  CODEX_ICON_URL,
  resolveCodexBookIcon,
  resolveCodexScrollMeta,
} from "./codex_helpers.js";

export interface CodexRailItem {
  readonly id: string;
  readonly known: number;
  readonly total: number;
  readonly countLabel?: string;
  readonly testId?: string;
}

export interface CodexScrollRailProps {
  readonly items: readonly CodexRailItem[];
  readonly activeScrollId: string;
  readonly onSelect: (scrollId: string) => void;
  readonly renderItem?: (item: CodexRailItem, active: boolean, iconUrl: string, label: string) => ReactNode;
  readonly lang: UiLang;
}

/** Fixed `270px` left navigation rail rendering all Eleven Scrolls as dark rosewood pills. */
export function CodexScrollRail({
  items,
  activeScrollId,
  onSelect,
  renderItem,
  lang,
}: CodexScrollRailProps) {
  return (
    <aside
      data-testid="codex-eleven-scrolls-rail"
      className="ttd-v1-inset"
      style={{
        width: 270,
        flexShrink: 0,
        display: "flex",
        flexDirection: "column",
        gap: 6,
        padding: "8px 8px",
        overflowY: "auto",
      }}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
        <img src={CODEX_ICON_URL} alt="" aria-hidden="true" width={18} height={18} decoding="sync" />
        <strong
          style={{
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-small)",
            color: "var(--ttd-ink-gilt)",
            letterSpacing: "0.06em",
            textTransform: "uppercase",
          }}
        >
          {uiText(lang, "ELEVEN SCROLLS", "THẬP NHẤT QUYỂN", "十一卷天书")}
        </strong>
      </div>
      <hr style={FILIGREE_RULE_STYLE} />

      <div
        role="tablist"
        aria-orientation="vertical"
        aria-label={uiText(lang, "Eleven Scrolls", "Thập Nhất Quyển", "十一卷天书")}
        style={{ display: "flex", flexDirection: "column", gap: 4 }}
      >
        {items.map((item) => {
          const meta = resolveCodexScrollMeta(item.id);
          const active = activeScrollId === item.id;
          const iconUrl = resolveCodexBookIcon(item.id);
          const label = uiText(lang, meta.en, meta.vi, meta.zh);
          if (renderItem !== undefined) {
            return renderItem(item, active, iconUrl, label);
          }
          const itemTip = createTooltipTriggerProps<HTMLButtonElement>({
            entityKey: `ui:codex:scroll:${item.id}`,
            inlineFallback: buildInlineTooltip(
              `ui:codex:scroll:${item.id}`,
              label,
              uiText(lang, meta.effectEn, meta.effectVi, meta.effectZh),
            ),
          });
          return (
            <button
              key={item.id}
              type="button"
              role="tab"
              aria-selected={active}
              data-testid={item.testId ?? `codex-scroll-${item.id}`}
              className={`ttd-v1-tab ${active ? "ttd-v1-tab-active" : ""}`}
              onClick={() => onSelect(item.id)}
              style={{
                width: "100%",
                minHeight: 30,
                justifyContent: "space-between",
                padding: "4px 9px",
              }}
              {...itemTip}
            >
              <span style={{ display: "inline-flex", alignItems: "center", gap: 7, minWidth: 0 }}>
                <img
                  src={iconUrl}
                  alt=""
                  aria-hidden="true"
                  width={16}
                  height={16}
                  decoding="sync"
                  style={{ flexShrink: 0, objectFit: "contain" }}
                />
                <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {label}
                </span>
              </span>
              <span
                style={{
                  fontSize: "var(--ttd-text-xs)",
                  fontVariantNumeric: "tabular-nums",
                  color: active ? "var(--ttd-gold-tab)" : "var(--ttd-bone-muted)",
                  flexShrink: 0,
                }}
              >
                {item.countLabel ?? `[${item.known}/${item.total}]`}
              </span>
            </button>
          );
        })}
      </div>
    </aside>
  );
}
