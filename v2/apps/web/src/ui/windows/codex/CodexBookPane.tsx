/**
 * Active scroll right pane for Heavenly Codex (`W21-12-04`, `W21-12-13`, `W21-12-15`).
 *
 * Virtualizes long entry books via `<VirtualList>` (never mounting 2,000+ DOM nodes),
 * wires rich Rosewood tooltips onto status pills & entry cards, enforces `>= 14px`
 * + `decoding="sync"` on seal/entry icons, and preserves all Wave 20 contracts.
 */

import { useEffect, useRef, useState } from "react";
import type { CodexEntryDto } from "@ttd/bridge-types";
import { VirtualList, uiText, type UiLang } from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  CODEX_SEAL_JADE_ICON,
  CODEX_SEAL_VERMILION_ICON,
  formatCodexEntryDisplayTitle,
  formatCodexEntryPreviewMarkup,
  isUnknownCodexEntry,
  resolveCodexBookIcon,
  resolveCodexEntryIcon,
  resolveCodexScrollMeta,
} from "./codex_helpers.js";

export interface CodexBookPaneProps {
  readonly activeBook: string;
  readonly entries: readonly CodexEntryDto[];
  readonly knownCount: number;
  readonly seenCount: number;
  readonly totalCount: number;
  readonly hideUndiscovered: boolean;
  readonly onToggleHideUndiscovered: () => void;
  readonly lang: UiLang;
}

const LOCK_ICON_URL = "/assets/icons/ui/badge_lock_brass.png";

/** Right-side active scroll reader with v1 seal pills, `Effect:` line, and virtualized cards. */
export function CodexBookPane({
  activeBook,
  entries,
  knownCount,
  seenCount,
  totalCount,
  hideUndiscovered,
  onToggleHideUndiscovered,
  lang,
}: CodexBookPaneProps) {
  const meta = resolveCodexScrollMeta(activeBook);
  const listWrapRef = useRef<HTMLDivElement | null>(null);
  const [listHeight, setListHeight] = useState(420);

  useEffect(() => {
    const el = listWrapRef.current;
    if (el === null || typeof ResizeObserver === "undefined") return undefined;
    const obs = new ResizeObserver((obsEntries) => {
      const h = obsEntries[0]?.contentRect.height ?? 0;
      if (h >= 120) setListHeight(Math.floor(h));
    });
    obs.observe(el);
    return () => obs.disconnect();
  }, []);

  const knownTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:codex:pill:known:${activeBook}`,
    inlineFallback: buildInlineTooltip(
      `ui:codex:pill:known:${activeBook}`,
      uiText(lang, "Known Entries", "Mục Đã Biết", "已知条目"),
      uiText(lang, `${knownCount} entries fully mastered or recorded across lives.`, `${knownCount} mục đã nắm vững hoặc ghi chép qua các kiếp.`, `已掌握或跨世记录 ${knownCount} 条。`),
    ),
  });
  const seenTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:codex:pill:seen:${activeBook}`,
    inlineFallback: buildInlineTooltip(
      `ui:codex:pill:seen:${activeBook}`,
      uiText(lang, "Seen Entries", "Mục Đã Thấy", "已见条目"),
      uiText(lang, `${seenCount} entries glimpsed in passing but not yet mastered.`, `${seenCount} mục từng bắt gặp nhưng chưa thấu hiểu.`, `已见过 ${seenCount} 条，尚未彻底掌握。`),
    ),
  });

  return (
    <section
      data-testid="codex-book-pane"
      className="ttd-v1-inset"
      style={{
        flex: 1,
        minWidth: 0,
        minHeight: 0,
        display: "flex",
        flexDirection: "column",
        gap: 8,
        padding: "8px 10px",
        overflow: "hidden",
      }}
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 4, flexShrink: 0 }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
          <div style={{ display: "inline-flex", alignItems: "center", gap: 7 }}>
            <img src={resolveCodexBookIcon(activeBook)} alt="" aria-hidden="true" width={18} height={18} decoding="sync" />
            <h3
              style={{
                margin: 0,
                fontFamily: "var(--ttd-font-heading)",
                fontSize: "var(--ttd-text-large)",
                color: "var(--ttd-ink-gilt)",
                textTransform: "uppercase",
                letterSpacing: "0.05em",
              }}
            >
              {uiText(lang, meta.en, meta.vi, meta.zh)}
            </h3>
          </div>

          <div style={{ display: "inline-flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
            <span
              data-testid="codex-pill-known"
              tabIndex={0}
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 4,
                padding: "2px 7px",
                borderRadius: 2,
                backgroundColor: "var(--ttd-codex-known-bg)",
                border: "1px solid var(--ttd-brass-bright)",
                color: "var(--ttd-gold-tab)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 600,
              }}
              {...knownTip}
            >
              <img src={CODEX_SEAL_JADE_ICON} alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
              {uiText(lang, `Known: ${knownCount}`, `Đã biết: ${knownCount}`, `已知：${knownCount}`)}
            </span>
            <span
              data-testid="codex-pill-seen"
              tabIndex={0}
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 4,
                padding: "2px 7px",
                borderRadius: 2,
                backgroundColor: "var(--ttd-codex-seen-bg)",
                border: "1px solid var(--ttd-brass-line)",
                color: "var(--ttd-gold-tab)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 600,
              }}
              {...seenTip}
            >
              <img src={CODEX_SEAL_VERMILION_ICON} alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
              {uiText(lang, `Seen: ${seenCount}`, `Đã thấy: ${seenCount}`, `已见：${seenCount}`)}
            </span>
            <span
              data-testid="codex-pill-total"
              style={{
                display: "inline-flex",
                alignItems: "center",
                padding: "2px 7px",
                borderRadius: 2,
                backgroundColor: "var(--ttd-parchment-base)",
                border: "1px solid var(--ttd-sepia-line)",
                color: "var(--ttd-ink-dark)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 600,
              }}
            >
              {uiText(lang, `Total: ${totalCount}`, `Tổng: ${totalCount}`, `总计：${totalCount}`)}
            </span>
          </div>
        </div>
        <hr style={FILIGREE_RULE_STYLE} />

        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
          <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", flex: 1, minWidth: 200 }}>
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>
              {uiText(lang, "Effect: ", "Hiệu ứng: ", "效用：")}
            </strong>
            {uiText(lang, meta.effectEn, meta.effectVi, meta.effectZh)}
          </p>
          <button
            type="button"
            aria-pressed={hideUndiscovered}
            data-testid="codex-toggle-hide-undiscovered"
            className={`ttd-v1-tab ${!hideUndiscovered ? "ttd-v1-tab-active" : ""}`}
            style={{ minHeight: 24, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
            onClick={onToggleHideUndiscovered}
          >
            {hideUndiscovered
              ? uiText(lang, "Show undiscovered", "Hiện chưa mở", "显示未收录")
              : uiText(lang, "Hide undiscovered", "Ẩn chưa mở", "隐藏未收录")}
          </button>
        </div>
      </div>

      {/* Virtualized entry cards (`W21-12-15`) */}
      <div
        ref={listWrapRef}
        className="ttd-v1-ground"
        style={{
          flex: 1,
          minHeight: 0,
          borderRadius: 2,
          border: "1px solid var(--ttd-parchment-border)",
          overflow: "hidden",
        }}
      >
        <VirtualList
          items={entries}
          estimateSize={74}
          height={listHeight}
          overscan={10}
          testId="codex-virtual-list"
          ariaLabel={uiText(lang, "Codex scroll entries", "Danh mục quyển Thiên Thư", "天书卷目列表")}
          getItemKey={(entry) => entry.entry_id}
          style={{ border: "none", borderRadius: 0, backgroundColor: "transparent", padding: "6px 8px", boxSizing: "border-box" }}
          emptyState={
            <div style={{ padding: "18px 12px", textAlign: "center", color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-small)", fontStyle: "italic" }}>
              {uiText(
                lang,
                "No entries recorded in this book yet.",
                "Chưa có ghi chép nào trong quyển này.",
                "此卷尚未载入任何条目。",
              )}
            </div>
          }
          renderItem={(entry) => {
            const unknown = isUnknownCodexEntry(entry);
            const stateLow = entry.state.toLowerCase();
            const isKnown = stateLow === "known" || stateLow === "discovered" || stateLow === "unlocked";
            const displayTitle = formatCodexEntryDisplayTitle(entry, lang);
            const bodyText = formatCodexEntryPreviewMarkup(entry, lang);
            const statusText = isKnown
              ? uiText(lang, "Known", "Đã biết", "已知")
              : unknown
                ? uiText(lang, "Unknown", "Chưa rõ", "未知")
                : uiText(lang, "Seen", "Đã thấy", "已见");
            const entryTip = createTooltipTriggerProps<HTMLElement>({
              entityKey: `ui:codex:entry:${entry.entry_id}`,
              inlineFallback: buildInlineTooltip(
                `ui:codex:entry:${entry.entry_id}`,
                displayTitle,
                bodyText,
                `${uiText(lang, meta.en, meta.vi, meta.zh)} · ${statusText}`,
              ),
            });

            return (
              <div style={{ paddingBottom: 6 }}>
                <article
                  tabIndex={0}
                  data-testid={`codex-entry-${entry.entry_id}`}
                  style={{
                    display: "flex",
                    alignItems: "flex-start",
                    gap: 10,
                    padding: "7px 9px",
                    borderRadius: 2,
                    border: "1px solid var(--ttd-sepia-line)",
                    backgroundColor: unknown ? "var(--ttd-parchment-base)" : "var(--ttd-parchment-card)",
                    color: unknown ? "var(--ttd-ink-muted)" : "var(--ttd-ink-dark)",
                    opacity: unknown ? 0.72 : 1,
                  }}
                  {...entryTip}
                >
                  <span
                    style={{
                      width: 44,
                      height: 44,
                      flexShrink: 0,
                      display: "inline-flex",
                      alignItems: "center",
                      justifyContent: "center",
                      borderRadius: 2,
                      border: "1px solid var(--ttd-brass-line)",
                      backgroundColor: "var(--ttd-lacquer-header)",
                      padding: 3,
                    }}
                  >
                    <img
                      src={unknown ? LOCK_ICON_URL : resolveCodexEntryIcon(entry)}
                      alt=""
                      aria-hidden="true"
                      width={36}
                      height={36}
                      decoding="sync"
                      onError={(ev) => {
                        if (ev.currentTarget.src !== LOCK_ICON_URL) ev.currentTarget.src = LOCK_ICON_URL;
                      }}
                      style={{ objectFit: "contain" }}
                    />
                  </span>
                  <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
                    <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                      <strong style={{ fontSize: "var(--ttd-text-small)", color: unknown ? "var(--ttd-ink-muted)" : "var(--ttd-ink-dark)" }}>
                        {displayTitle}
                      </strong>
                      <span
                        style={{
                          padding: "1px 6px",
                          borderRadius: 2,
                          fontSize: "var(--ttd-text-xs)",
                          fontWeight: 600,
                          backgroundColor: isKnown
                            ? "var(--ttd-codex-known-bg)"
                            : unknown
                              ? "var(--ttd-parchment-recess)"
                              : "var(--ttd-codex-seen-bg)",
                          color: unknown ? "var(--ttd-ink-muted)" : "var(--ttd-gold-tab)",
                          border: "1px solid var(--ttd-brass-line)",
                        }}
                      >
                        {statusText}
                      </span>
                    </div>
                    <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
                      {bodyText}
                    </p>
                  </div>
                </article>
              </div>
            );
          }}
        />
      </div>
    </section>
  );
}
