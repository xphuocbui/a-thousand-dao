/**
 * Auto-registered `codex` warm-parchment panel backed by live `ViewReq::CodexState`.
 *
 * Surfaces the 10-book Encyclopedia with painted chapter/entry icons, search filter,
 * completion progress bar (`ttd-kit-bar-trough`), 50-achievement showcase, origin
 * unlock banner gallery, past-lives chronicle, and safe `TextPanel` entry preview.
 */

import { useMemo, useState } from "react";
import type { CodexEntryDto, CodexStateView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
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
import {
  CODEX_BANNER_PROJECT_URL,
  CODEX_ICON_URL,
  resolveCodexBookIcon,
  resolveCodexEntryIcon,
} from "./codex_helpers.js";
import { CodexLivesTab, CodexOriginsTab } from "./CodexTabs.js";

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
  const [searchFolded, setSearchFolded] = useState("");
  const [selectedEntry, setSelectedEntry] = useState<CodexEntryDto | null>(null);

  const query = useWindowQuery<CodexStateView & { readonly kind: "codex_state" }>(
    "codex_state",
    { kind: "codex_state" },
  );

  const data = query.data;

  const filteredEntries = useMemo(() => {
    if (data === null) return [];
    return data.entries.filter((entry) => {
      if (bookFilter !== "all" && entry.book !== bookFilter) return false;
      if (searchFolded.length === 0) return true;
      return `${entry.title} ${entry.book} ${entry.summary}`.toLowerCase().includes(searchFolded);
    });
  }, [bookFilter, data, searchFolded]);

  const preview = selectedEntry ?? filteredEntries[0] ?? null;
  const pct =
    data !== null && data.total_count > 0
      ? Math.max(0, Math.min(100, (data.discovered_count / data.total_count) * 100))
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
            <div
              style={{
                position: "relative",
                height: 62,
                borderRadius: 4,
                overflow: "hidden",
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: "var(--ttd-lacquer-deep)",
              }}
            >
              <img
                src={CODEX_BANNER_PROJECT_URL}
                alt={uiText(lang, "Heavenly Codex", "Thiên Thư")}
                style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
              />
              <div
                style={{
                  position: "absolute",
                  inset: 0,
                  display: "flex",
                  alignItems: "center",
                  justifyContent: "space-between",
                  padding: "6px 10px",
                  background: "linear-gradient(90deg, var(--ttd-lacquer-translucent) 0%, transparent 100%)",
                  color: "var(--ttd-gold-text)",
                }}
              >
                <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                  <img src={CODEX_ICON_URL} alt="" aria-hidden="true" width={28} height={28} />
                  <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)" }}>
                    {uiText(lang, "Heavenly Codex", "Thiên Thư")}
                  </strong>
                </div>
                <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)" }} data-testid="codex-progress">
                  {data.discovered_count} / {data.total_count}
                </span>
              </div>
            </div>

            <div className="ttd-kit-bar-trough" style={{ height: 10 }}>
              <div
                style={{
                  height: "100%",
                  width: `${pct.toFixed(1)}%`,
                  backgroundColor: "var(--ttd-cult-bar-fill)",
                  borderRadius: 2,
                }}
              />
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
              {(
                [
                  ["entries", "Compendium", "Mục Lục", "codex-tab-entries"],
                  ["origins", "Achievements & Origins", "Thành Tựu & Xuất Thân", "codex-tab-origins"],
                  ["lives", "Past Lives", "Tiền Kiếp", "codex-tab-lives"],
                ] as const
              ).map(([id, en, vi, testId]) => (
                <button
                  key={id}
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${tab === id ? "ttd-btn-active" : ""}`}
                  data-testid={testId}
                  onClick={() => {
                    playUiCue("tab_switch");
                    setTab(id);
                  }}
                >
                  {uiText(lang, en, vi)}
                </button>
              ))}
            </div>
          </section>

          {tab === "entries" && (
            <>
              <section style={SECTION_STYLE}>
                <UncontrolledTextInput
                  id="codex-search-input"
                  type="search"
                  className="ttd-input"
                  ariaLabel={uiText(lang, "Search codex entries", "Tìm mục lục Thiên Thư")}
                  placeholder={uiText(lang, "Search compendium...", "Tìm trong Thiên Thư...")}
                  debounceMs={80}
                  onDebouncedChange={(_raw, folded) => setSearchFolded(folded)}
                />
                <div style={FILTER_ROW_STYLE}>
                  <button
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${bookFilter === "all" ? "ttd-btn-active" : ""}`}
                    onClick={() => {
                      playUiCue("tab_switch");
                      setBookFilter("all");
                    }}
                  >
                    {uiText(lang, "All", "Tất cả")}
                  </button>
                  {data.books.map((book) => (
                    <button
                      key={book}
                      type="button"
                      className={`ttd-btn ttd-btn-compact ${bookFilter === book ? "ttd-btn-active" : ""}`}
                      style={{ display: "inline-flex", alignItems: "center", gap: 4 }}
                      onClick={() => {
                        playUiCue("tab_switch");
                        setBookFilter(book);
                      }}
                    >
                      <img src={resolveCodexBookIcon(book)} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
                      <span>{humanizeSlug(book)}</span>
                    </button>
                  ))}
                </div>
              </section>

              <VirtualList
                items={filteredEntries}
                estimateSize={48}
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
                        padding: "5px 8px",
                        border: "none",
                        borderBottom: "1px solid var(--ttd-parchment-border)",
                        backgroundColor: active ? "var(--ttd-parchment-recess)" : "transparent",
                        color: "var(--ttd-ink-dark)",
                        fontFamily: "var(--ttd-font-body)",
                        fontSize: "var(--ttd-text-compact)",
                        cursor: "pointer",
                        textAlign: "left",
                      }}
                    >
                      <span style={{ display: "inline-flex", alignItems: "center", gap: 7, minWidth: 0 }}>
                        <img
                          src={resolveCodexEntryIcon(entry)}
                          alt=""
                          aria-hidden="true"
                          width={24}
                          height={24}
                          style={{
                            flexShrink: 0,
                            objectFit: "contain",
                            borderRadius: 3,
                            backgroundColor: "var(--ttd-lacquer-deep)",
                            padding: 2,
                          }}
                        />
                        <strong style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                          {entry.title}
                        </strong>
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

          {tab === "origins" && <CodexOriginsTab data={data} lang={lang} />}
          {tab === "lives" && <CodexLivesTab data={data} lang={lang} />}
        </>
      )}
    </div>
  );
}

export default CodexPanel;
