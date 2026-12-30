/**
 * v1 `ELEVEN SCROLLS` dark-button left rail for Heavenly Codex (`V18` RL-C01, `T-087`).
 *
 * At `>= 1500px` it is the v1 `270px` paper inset (`codex_window.gd:173-180,325-336,362-389`): filigree rule and
 * full-width rosewood pills with `[discovered/total]`. Below that it folds into a narrow icon-and-count column so
 * the reader keeps its width, and all 11 rows share the height so none needs scrolling to at 720p. Every button carries the same hover card in both forms.
 */

import { useEffect, useState } from "react";
import { formatNum, uiText, type UiLang } from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { UI_COMPACT_WIDTH } from "../../shell/ui_windows_config.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { CODEX_ICON_URL, resolveCodexBookIcon, resolveCodexScrollMeta } from "./codex_helpers.js";

export const CODEX_RAIL_WIDTH_PX = 270;
export const CODEX_RAIL_COMPACT_WIDTH_PX = 104;

export interface CodexRailItem {
  readonly id: string;
  /** Discovered entries: seen and known together. */
  readonly known: number;
  readonly total: number;
  readonly countLabel?: string;
  readonly testId?: string;
  /** Entries observed to be new in the current life. */
  readonly newThisLife?: number;
}

export interface CodexScrollRailProps {
  readonly items: readonly CodexRailItem[];
  readonly activeScrollId: string;
  readonly onSelect: (scrollId: string) => void;
  readonly lang: UiLang;
  readonly compact?: boolean;
  /** Search hits per scroll while a query is active. */
  readonly hitsByScroll?: ReadonlyMap<string, number> | null;
}

/** True below the shell's compact breakpoint (`1500px`), where the rail folds to icons. */
export function isCompactCodexRail(viewportWidth: number): boolean {
  return viewportWidth < UI_COMPACT_WIDTH;
}

export function useCompactCodexRail(): boolean {
  const [compact, setCompact] = useState(() => typeof window !== "undefined" && isCompactCodexRail(window.innerWidth));
  useEffect(() => {
    const onResize = (): void => setCompact(isCompactCodexRail(window.innerWidth));
    onResize();
    window.addEventListener("resize", onResize);
    return () => window.removeEventListener("resize", onResize);
  }, []);
  return compact;
}

function railCount(item: CodexRailItem, lang: UiLang): string {
  return item.countLabel ?? `[${formatNum(item.known, 0, lang)}/${formatNum(item.total, 0, lang)}]`;
}

/** Hover card of one scroll: its name, what it records and how much of it is filled in. */
export function buildScrollTooltip(item: CodexRailItem, lang: UiLang) {
  const meta = resolveCodexScrollMeta(item.id);
  const known = formatNum(item.known, 0, lang);
  const total = formatNum(item.total, 0, lang);
  const progress = item.id === "lives"
    ? uiText(lang, `${total} ${item.total === 1 ? "life" : "lives"} recorded`, `${total} tiền kiếp`, `${total} 世记载`)
    : item.id === "achievements"
      ? uiText(lang, `${known} of ${total} earned`, `Đạt ${known} / ${total}`, `已达成 ${known} / ${total}`)
      : uiText(lang, `${known} of ${total} discovered`, `Đã khám phá ${known} / ${total}`, `已发现 ${known} / ${total}`);
  const fresh = item.newThisLife ?? 0;
  const subtitle = fresh > 0 ? `${progress} · ${uiText(lang, `${fresh} new this life`, `${fresh} mới trong kiếp này`, `本世新增 ${fresh}`)}` : progress;
  return buildInlineTooltip(`ui:codex:scroll:${item.id}`, uiText(lang, meta.en, meta.vi, meta.zh), uiText(lang, meta.effectEn, meta.effectVi, meta.effectZh), subtitle);
}

function HitBadge({ id, hits, compact }: { readonly id: string; readonly hits: number; readonly compact: boolean }) {
  return (
    <span
      data-testid={`codex-rail-hits-${id}`}
      style={{
        padding: "0 4px", borderRadius: 7, fontSize: "var(--ttd-text-xs)", fontWeight: 700, lineHeight: "14px", fontVariantNumeric: "tabular-nums",
        backgroundColor: "var(--ttd-crimson-lacquer)", color: "var(--ttd-gold-tab)", flexShrink: 0,
        ...(compact ? { position: "absolute", top: 0, left: 1, pointerEvents: "none" } : {}),
      }}
    >
      {hits}
    </span>
  );
}

/** Left navigation rail over all Eleven Scrolls (plus any extra book a newer host sends). */
export function CodexScrollRail({ items, activeScrollId, onSelect, lang, compact = false, hitsByScroll = null }: CodexScrollRailProps) {
  const title = uiText(lang, "ELEVEN SCROLLS", "THẬP NHẤT QUYỂN", "十一卷天书");
  return (
    <aside
      data-testid="codex-eleven-scrolls-rail"
      data-compact={compact ? "true" : "false"}
      className="ttd-v1-inset"
      style={{
        width: compact ? CODEX_RAIL_COMPACT_WIDTH_PX : CODEX_RAIL_WIDTH_PX, boxSizing: "border-box", flexShrink: 0,
        display: "flex", flexDirection: "column", gap: 6, padding: compact ? 3 : 8, overflowX: "hidden", overflowY: "auto",
      }}
    >
      {!compact && (
        <>
          <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
            <img src={CODEX_ICON_URL} alt="" aria-hidden="true" width={18} height={18} decoding="sync" />
            <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", letterSpacing: "0.06em", textTransform: "uppercase" }}>
              {title}
            </strong>
          </div>
          <hr style={FILIGREE_RULE_STYLE} />
        </>
      )}

      <div role="tablist" aria-orientation="vertical" aria-label={title} style={{ display: "flex", flexDirection: "column", gap: compact ? 2 : 4, ...(compact ? { flex: 1, minHeight: 0 } : {}) }}>
        {items.map((item) => {
          const meta = resolveCodexScrollMeta(item.id);
          const active = activeScrollId === item.id;
          const label = uiText(lang, meta.en, meta.vi, meta.zh);
          const count = railCount(item, lang);
          const hits = hitsByScroll?.get(item.id) ?? 0;
          const tip = createTooltipTriggerProps<HTMLButtonElement>({
            entityKey: `ui:codex:scroll:${item.id}`, inlineFallback: buildScrollTooltip(item, lang), placement: "right",
          });
          const icon = (size: number) => (
            <img src={resolveCodexBookIcon(item.id)} alt="" aria-hidden="true" width={size} height={size} decoding="sync" style={{ flexShrink: 0, objectFit: "contain" }} />
          );
          const countStyle = { fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums", color: "inherit", flexShrink: 0 } as const;
          return (
            <button
              key={item.id} type="button" role="tab" aria-selected={active} aria-label={`${label} ${count}`}
              data-testid={item.testId ?? `codex-scroll-${item.id}`}
              className={`ttd-v1-tab ${active ? "ttd-v1-tab-active" : ""}`}
              onClick={() => onSelect(item.id)}
              style={compact
                ? { width: "100%", flex: "1 1 24px", minHeight: 22, maxHeight: 40, position: "relative", justifyContent: "space-between", gap: 3, padding: "0 5px" }
                : { width: "100%", minHeight: 30, justifyContent: "space-between", padding: "4px 9px" }}
              {...tip}
            >
              {compact ? (
                <>
                  {icon(18)}
                  <span style={{ ...countStyle, lineHeight: 1.1, whiteSpace: "nowrap" }}>{count.replace(/^\[|\]$/g, "")}</span>
                  {hits > 0 && <HitBadge id={item.id} hits={hits} compact />}
                </>
              ) : (
                <>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 7, minWidth: 0 }}>
                    {icon(16)}
                    <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{label}</span>
                  </span>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 5, flexShrink: 0 }}>
                    {hits > 0 && <HitBadge id={item.id} hits={hits} compact={false} />}
                    <span style={countStyle}>{count}</span>
                  </span>
                </>
              )}
            </button>
          );
        })}
      </div>
    </aside>
  );
}
