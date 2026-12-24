/**
 * Auto-registered `codex` panel backed by live `ViewReq::CodexState`.
 *
 * Surfaces the 10-book compendium, discovery progress, achievements, unlocked
 * origins, past-lives chronicle, and a safe `TextPanel` entry preview.
 */

import { useMemo, useState } from "react";
import type { CodexEntryDto, CodexStateView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { TextPanel } from "../../components/TextPanel.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  VirtualList,
  WindowTooltipPortal,
  formatNum,
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "codex",
  surface: "panel",
  hotkey: "x",
  titleKey: "ui.codex.title",
};

type CodexTab = "entries" | "origins" | "lives";

function CodexPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [tab, setTab] = useState<CodexTab>("entries");
  const [bookFilter, setBookFilter] = useState<string>("all");
  const [selectedEntry, setSelectedEntry] = useState<CodexEntryDto | null>(null);

  const query = useWindowQuery<CodexStateView & { readonly kind: "codex_state" }>(
    "codex_state",
    { kind: "codex_state" },
  );

  const data = query.data;

  const filteredEntries = useMemo(() => {
    if (data === null) return [];
    if (bookFilter === "all") return data.entries;
    return data.entries.filter((entry) => entry.book === bookFilter);
  }, [bookFilter, data]);

  const preview = selectedEntry ?? filteredEntries[0] ?? null;
  const pct =
    data !== null && data.total_count > 0
      ? (data.discovered_count / data.total_count) * 100
      : 0;

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-codex">
      <WindowTooltipPortal />

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Opening Thiên Thư codex...", "Đang mở Thiên Thư...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <>
          <section style={SECTION_STYLE}>
            <div style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Heavenly Codex", "Thiên Thư")}</span>
              <span style={PILL_BADGE_STYLE} data-testid="codex-progress">
                {data.discovered_count} / {data.total_count}
              </span>
            </div>

            <div style={STAT_GRID_STYLE}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Discovery", "Khám phá")}</span>
                <span style={KPI_VALUE_STYLE}>{formatNum(pct, 1)}%</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Past Lives", "Tiền kiếp")}</span>
                <span style={KPI_VALUE_STYLE}>{data.past_lives.length}</span>
              </div>
            </div>

            <div style={FILTER_ROW_STYLE}>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${tab === "entries" ? "ttd-btn-active" : ""}`}
                data-testid="codex-tab-entries"
                onClick={() => setTab("entries")}
              >
                {uiText(lang, "Compendium", "Mục Lục")}
              </button>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${tab === "origins" ? "ttd-btn-active" : ""}`}
                data-testid="codex-tab-origins"
                onClick={() => setTab("origins")}
              >
                {uiText(lang, "Achievements & Origins", "Thành Tựu & Xuất Thân")}
              </button>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${tab === "lives" ? "ttd-btn-active" : ""}`}
                data-testid="codex-tab-lives"
                onClick={() => setTab("lives")}
              >
                {uiText(lang, "Past Lives", "Tiền Kiếp")}
              </button>
            </div>
          </section>

          {tab === "entries" && (
            <>
              <section style={SECTION_STYLE}>
                <div style={FILTER_ROW_STYLE}>
                  <button
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${bookFilter === "all" ? "ttd-btn-active" : ""}`}
                    onClick={() => setBookFilter("all")}
                  >
                    {uiText(lang, "All", "Tất cả")}
                  </button>
                  {data.books.map((book) => (
                    <button
                      key={book}
                      type="button"
                      className={`ttd-btn ttd-btn-compact ${bookFilter === book ? "ttd-btn-active" : ""}`}
                      onClick={() => setBookFilter(book)}
                    >
                      {humanizeSlug(book)}
                    </button>
                  ))}
                </div>
              </section>

              <VirtualList
                items={filteredEntries}
                estimateSize={46}
                height={240}
                getItemKey={(entry) => entry.entry_id}
                testId="codex-virtual-list"
                emptyState={uiText(lang, "No entries recorded in this book.", "Chưa có mục nào.")}
                renderItem={(entry) => {
                  const active = preview?.entry_id === entry.entry_id;
                  return (
                    <button
                      type="button"
                      onClick={() => setSelectedEntry(entry)}
                      style={{
                        width: "100%",
                        display: "flex",
                        alignItems: "center",
                        justifyContent: "space-between",
                        gap: 8,
                        padding: "6px 8px",
                        border: "none",
                        borderBottom: "1px solid var(--ttd-tile-edge)",
                        backgroundColor: active ? "var(--ttd-parchment-dim)" : "transparent",
                        color: "var(--ttd-bone)",
                        fontFamily: "var(--ttd-font-body)",
                        fontSize: "var(--ttd-text-compact)",
                        cursor: "pointer",
                        textAlign: "left",
                      }}
                    >
                      <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                        <strong style={{ color: "var(--ttd-parchment)" }}>{entry.title}</strong>
                      </span>
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(entry.book)}</span>
                    </button>
                  );
                }}
              />

              {preview !== null && (
                <TextPanel
                  title={preview.title}
                  subtitle={`${humanizeSlug(preview.book)} · ${humanizeSlug(preview.state)}`}
                  markup={preview.summary}
                  maxHeight={140}
                  testId="codex-entry-preview"
                />
              )}
            </>
          )}

          {tab === "origins" && (
            <>
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Achievements", "Thành Tựu")}</span>
                  <span style={SUBTLE_LABEL_STYLE}>{data.achievements.length}</span>
                </h3>
                {data.achievements.length === 0 ? (
                  <div style={NOTICE_STYLE}>
                    {uiText(lang, "No achievements unlocked yet.", "Chưa mở khóa thành tựu.")}
                  </div>
                ) : (
                  <div style={FILTER_ROW_STYLE}>
                    {data.achievements.map((ach) => (
                      <span key={ach} style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-jade)", color: "var(--ttd-jade)" }}>
                        {ach}
                      </span>
                    ))}
                  </div>
                )}
              </section>

              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Unlocked Origins", "Xuất Thân Đã Mở")}</span>
                  <span style={SUBTLE_LABEL_STYLE}>{data.unlocked_origins.length}</span>
                </h3>
                <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
                  {data.unlocked_origins.map((orig) => (
                    <div
                      key={orig}
                      style={{
                        padding: "6px 8px",
                        border: "1px solid var(--ttd-gilt)",
                        borderRadius: 3,
                        backgroundColor: "var(--ttd-recess)",
                        color: "var(--ttd-amber-wood)",
                        fontSize: "var(--ttd-text-compact)",
                      }}
                    >
                      {humanizeSlug(orig)}
                    </div>
                  ))}
                </div>
              </section>
            </>
          )}

          {tab === "lives" && (
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Past-Lives Chronicle", "Sử Ký Tiền Kiếp")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.past_lives.length}</span>
              </h3>
              {data.past_lives.length === 0 ? (
                <div style={NOTICE_STYLE}>
                  {uiText(lang, "This is your first recorded life.", "Đây là kiếp đầu tiên được ghi chép.")}
                </div>
              ) : (
                <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
                  {data.past_lives.map((life) => (
                    <article
                      key={`life-${life.life_number}`}
                      style={{
                        padding: "7px 9px",
                        border: "1px solid var(--ttd-tile-edge)",
                        borderRadius: 3,
                        backgroundColor: "var(--ttd-recess)",
                        fontSize: "var(--ttd-text-compact)",
                      }}
                    >
                      <div style={{ display: "flex", justifyContent: "space-between", gap: 6 }}>
                        <strong style={{ color: "var(--ttd-brass)" }}>
                          #{life.life_number} {life.name}
                        </strong>
                        <span style={PILL_BADGE_STYLE}>{life.peak_realm}</span>
                      </div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                        {humanizeSlug(life.origin_id)} · {formatNum(life.years_lived, 0)}{" "}
                        {uiText(lang, "yr", "năm")} · {life.ending}
                      </div>
                    </article>
                  ))}
                </div>
              )}
            </section>
          )}
        </>
      )}
    </div>
  );
}

export default CodexPanel;
