/**
 * Auto-registered `codex` v1-clone two-column panel backed by live `ViewReq::CodexState`
 * (`V18` RL-C01..C09).
 *
 * Removes the fabricated `62px` banner, progress trough, KPI cards, and horizontal
 * chip row; restores v1's 1-line `HeaderMetaBar`, `Search this book... (Ctrl+F)`,
 * `270px` dark-button `ELEVEN SCROLLS` left rail (`[known/total]`), active scroll
 * `CodexBookPane` (`Known`/`Seen`/`Total` seal pills + `Effect:`), dynamic window title,
 * and pinned `<WindowHostFooter>`.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { CodexEntryDto, CodexStateView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter, useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  formatUserCommandError,
  uiText,
  useResolvedSection,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  warmImageUrls,
} from "../../components/index.js";
import {
  CODEX_ELEVEN_SCROLLS,
  formatCodexEntryPreviewMarkup,
  isUnknownCodexEntry,
  resolveCodexBookIcon,
  resolveCodexScrollMeta,
} from "./codex_helpers.js";
import { CodexBookPane } from "./CodexBookPane.js";
import { CodexScrollRail, type CodexRailItem } from "./CodexScrollRail.js";
import { CodexLivesTab, CodexOriginsTab, parseAchievements } from "./CodexTabs.js";

export const route: WindowRouteMeta = {
  kind: "codex",
  surface: "panel",
  hotkey: "x",
  titleKey: "ui.codex.title",
};

function isMaskedSecretEntry(entry: CodexEntryDto): boolean {
  return entry.state.toLowerCase() === "unknown" && entry.book.toLowerCase() === "secrets";
}

function isKnownEntry(entry: CodexEntryDto): boolean {
  const st = entry.state.trim().toLowerCase();
  return st === "known" || st === "discovered" || st === "unlocked";
}

function isSeenEntry(entry: CodexEntryDto): boolean {
  return entry.state.trim().toLowerCase() === "seen";
}

function resolveScrollTestId(scrollId: string): string {
  if (scrollId === "recipes") return "codex-tab-entries";
  if (scrollId === "achievements") return "codex-tab-origins";
  if (scrollId === "lives") return "codex-tab-lives";
  return `codex-scroll-${scrollId}`;
}

function CodexPanel({ section, subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedSection = useResolvedSection("codex", section);
  const resolvedSubject = useResolvedSubject("codex", subject);
  const [activeScroll, setActiveScroll] = useState<string>("recipes");
  const [hideUndiscovered, setHideUndiscovered] = useState<boolean>(true);
  const [rawSearch, setRawSearch] = useState("");
  const [searchFolded, setSearchFolded] = useState("");

  const query = useWindowQuery<CodexStateView & { readonly kind: "codex_state" }>(
    "codex_state",
    { kind: "codex_state" },
  );
  const data = query.data;
  const prevUnlockedRef = useRef<number | null>(null);

  const activeMeta = resolveCodexScrollMeta(activeScroll);
  useWindowDynamicTitle(
    "codex",
    `${uiText(lang, "Codex", "Thiên Thư", "天书")}: ${uiText(lang, activeMeta.en, activeMeta.vi, activeMeta.zh)}`,
  );

  useEffect(() => {
    void warmImageUrls([
      ...CODEX_ELEVEN_SCROLLS.map((s) => resolveCodexBookIcon(s.id)),
      "/assets/icons/ui/badge_lock_brass.png",
      "/assets/ui/ornaments/seal_jade.png",
      "/assets/ui/ornaments/seal_vermilion.png",
    ]);
  }, []);

  useEffect(() => {
    const onKey = (ev: KeyboardEvent) => {
      if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "f") {
        const el = document.getElementById("codex-search-input");
        if (el instanceof HTMLInputElement) {
          ev.preventDefault();
          el.focus();
        }
      }
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, []);

  // Trigger `achievement_unlock` cue when a newly unlocked achievement arrives.
  useEffect(() => {
    if (data === null) return;
    const { unlockedCount } = parseAchievements(
      data.achievements,
      data.achievements_total,
      data.achievement_rows,
    );
    if (prevUnlockedRef.current !== null && unlockedCount > prevUnlockedRef.current) {
      playGameSfx("achievement_unlock");
    }
    prevUnlockedRef.current = unlockedCount;
  }, [data]);

  // Honor deep-link `section` / `subject` props.
  useEffect(() => {
    const sec = resolvedSection.trim().toLowerCase();
    if (sec === "origins" || sec === "achievements") {
      setActiveScroll("achievements");
    } else if (sec === "lives") {
      setActiveScroll("lives");
    } else if (sec === "entries") {
      setActiveScroll("recipes");
    } else if (sec.length > 0 && data !== null) {
      const matched = data.books.find((b) => b.toLowerCase() === sec);
      if (matched !== undefined) setActiveScroll(matched.toLowerCase());
    }
  }, [data, resolvedSection]);

  useEffect(() => {
    const sub = resolvedSubject.trim();
    if (sub.length === 0 || data === null) return;
    const subLow = sub.toLowerCase();
    const matchedEntry = data.entries.find((e) => e.entry_id === sub || e.entry_id.toLowerCase() === subLow);
    if (matchedEntry !== undefined) {
      setActiveScroll(matchedEntry.book.toLowerCase());
      if (isUnknownCodexEntry(matchedEntry)) setHideUndiscovered(false);
      return;
    }
    if (data.books.some((b) => b.toLowerCase() === subLow)) {
      setActiveScroll(subLow);
    }
  }, [data, resolvedSubject]);

  const achStats = useMemo(() => {
    if (data === null) return { unlockedCount: 0, totalCount: 50 };
    return parseAchievements(data.achievements, data.achievements_total, data.achievement_rows);
  }, [data]);

  const railItems = useMemo((): readonly CodexRailItem[] => {
    const canonicalIds = CODEX_ELEVEN_SCROLLS.map((s) => s.id);
    const extraBooks = (data?.books ?? [])
      .map((b) => b.toLowerCase())
      .filter((b) => !canonicalIds.includes(b));
    const allIds = [...canonicalIds, ...extraBooks];
    return allIds.map((id) => {
      const testId = resolveScrollTestId(id);
      if (id === "achievements") {
        return { id, known: achStats.unlockedCount, total: achStats.totalCount, testId };
      }
      if (id === "lives") {
        const n = data?.past_lives.length ?? 0;
        return { id, known: n, total: n, countLabel: `[${n}]`, testId };
      }
      const inBook = (data?.entries ?? []).filter((e) => e.book.toLowerCase() === id);
      const known = inBook.filter((e) => !isUnknownCodexEntry(e)).length;
      return { id, known, total: inBook.length, testId };
    });
  }, [achStats.totalCount, achStats.unlockedCount, data]);

  const activeBookEntriesAll = useMemo(() => {
    if (data === null) return [];
    return data.entries.filter((e) => e.book.toLowerCase() === activeScroll);
  }, [activeScroll, data]);

  const filteredEntries = useMemo(() => {
    return activeBookEntriesAll.filter((entry) => {
      const unknown = isUnknownCodexEntry(entry);
      if (hideUndiscovered && unknown) return false;
      if (searchFolded.length === 0) return true;
      const preview = formatCodexEntryPreviewMarkup(entry, lang);
      const hay = fold(
        unknown || isMaskedSecretEntry(entry)
          ? entry.book
          : `${entry.title} ${entry.book} ${entry.summary} ${preview}`,
      );
      return hay.includes(searchFolded);
    });
  }, [activeBookEntriesAll, hideUndiscovered, lang, searchFolded]);

  const knownInBook = activeBookEntriesAll.filter(isKnownEntry).length;
  const seenInBook = activeBookEntriesAll.filter(isSeenEntry).length;

  return (
    <div
      data-testid="window-codex"
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 8,
        flex: 1,
        minHeight: 0,
        height: "100%",
      }}
    >
      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Opening Thiên Thư codex...", "Đang mở Thiên Thư...", "正在开启天书...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {data !== null && (
        <>
          {/* v1 1-line HeaderMetaBar */}
          <div
            data-testid="codex-header-meta-bar"
            style={{
              display: "flex",
              alignItems: "center",
              justifyContent: "space-between",
              gap: 8,
              flexWrap: "wrap",
              flexShrink: 0,
              fontSize: "var(--ttd-text-small)",
              color: "var(--ttd-ink-dark)",
            }}
          >
            <span data-testid="codex-progress">
              {uiText(
                lang,
                `Codex · ${data.discovered_count} knowledge entries · ${data.past_lives.length} lives recorded · ${achStats.unlockedCount}/${achStats.totalCount} achievements`,
                `Thiên Thư · ${data.discovered_count} mục tri thức · ${data.past_lives.length} tiền kiếp · ${achStats.unlockedCount}/${achStats.totalCount} thành tựu`,
                `天书 · ${data.discovered_count} 条见闻 · ${data.past_lives.length} 世记载 · ${achStats.unlockedCount}/${achStats.totalCount} 成就`,
              )}
            </span>
          </div>

          {/* Full-width recessed Search bar */}
          <div style={{ flexShrink: 0, display: "flex" }}>
            <UncontrolledTextInput
              id="codex-search-input"
              type="search"
              className="ttd-input"
              defaultValue={rawSearch}
              ariaLabel={uiText(lang, "Search codex entries", "Tìm mục lục Thiên Thư", "搜索天书条目")}
              placeholder={uiText(
                lang,
                "Search this book... (Ctrl+F)",
                "Tìm trong quyển này... (Ctrl+F)",
                "搜索本卷... (Ctrl+F)",
              )}
              debounceMs={80}
              onDebouncedChange={(raw, folded) => {
                setRawSearch(raw);
                setSearchFolded(folded);
              }}
            />
          </div>

          {/* Two-Column Split: 270px ELEVEN SCROLLS rail + Active Book Pane */}
          <div
            style={{
              display: "flex",
              gap: 10,
              flex: 1,
              minHeight: 0,
              overflow: "hidden",
            }}
          >
            <CodexScrollRail
              items={railItems}
              activeScrollId={activeScroll}
              renderItem={(item, active, iconUrl, label) => {
                const testId = item.testId ?? `codex-scroll-${item.id}`;
                return (
                  <button
                    key={item.id}
                    type="button"
                    role="tab"
                    aria-selected={active}
                    data-testid={testId}
                    className={`ttd-v1-tab ${active ? "ttd-v1-tab-active" : ""}`}
                    onClick={() => {
                      playUiCue("tab_switch");
                      setActiveScroll(item.id);
                    }}
                    style={{
                      width: "100%",
                      minHeight: 30,
                      justifyContent: "space-between",
                      padding: "4px 9px",
                    }}
                  >
                    <span style={{ display: "inline-flex", alignItems: "center", gap: 7, minWidth: 0 }}>
                      <img src={iconUrl} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ flexShrink: 0, objectFit: "contain" }} />
                      <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{label}</span>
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
              }}
              onSelect={(scrollId) => {
                playUiCue("tab_switch");
                setActiveScroll(scrollId);
              }}
              lang={lang}
            />

            {activeScroll === "achievements" ? (
              <CodexOriginsTab data={data} lang={lang} />
            ) : activeScroll === "lives" ? (
              <CodexLivesTab data={data} lang={lang} />
            ) : (
              <CodexBookPane
                activeBook={activeScroll}
                entries={filteredEntries}
                knownCount={knownInBook}
                seenCount={seenInBook}
                totalCount={activeBookEntriesAll.length}
                hideUndiscovered={hideUndiscovered}
                onToggleHideUndiscovered={() => {
                  playUiCue("tab_switch");
                  setHideUndiscovered((v) => !v);
                }}
                lang={lang}
              />
            )}
          </div>

          <WindowHostFooter>
            <span
              data-testid="codex-footer-note"
              style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)" }}
            >
              {uiText(
                lang,
                "Codex · Profile memory shared across playthroughs (knowledge & badges only, never stat power)",
                "Thiên Thư · Ký ức hồ sơ dùng chung mọi lượt chơi (chỉ lưu tri thức & huy hiệu, không cộng chỉ số)",
                "天书 · 跨周目共享档案记忆（仅保留见闻与徽章，不附加属性战力）",
              )}
            </span>
          </WindowHostFooter>
        </>
      )}
    </div>
  );
}

export default CodexPanel;
