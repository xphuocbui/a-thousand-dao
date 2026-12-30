/**
 * Auto-registered `codex` v1-clone two-column panel backed by live `ViewReq::CodexState`.
 * Restores `CodexKarmaPill` (`continue` mode), `CodexNotice`, in-place search dimming
 * (`0.35` alpha), and defaults `hideUndiscovered = false` (`MINOR #24`). `T-087`: `Ctrl+F` search over every
 * scroll with scroll-to-match, `New This Life` marks, typed eligibility and the compact scroll rail.
 */

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import type { CodexEntryDto, CodexStateView, WorldSummaryView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter, useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import {
  NOTICE_STYLE, PILL_BADGE_STYLE, formatNum, uiText, useResolvedSection, useResolvedSubject, useWindowLocale, useWindowQuery,
  useWindowRuntimeEpoch, warmImageUrls,
} from "../../components/index.js";
import { CODEX_ELEVEN_SCROLLS, isUnknownCodexEntry, resolveCodexBookIcon, resolveCodexScrollMeta } from "./codex_helpers.js";
import { codexLifeLedger, isKnownCodexEntry } from "./codex_life_ledger.js";
import { achievementSearchDocs, entrySearchDocs, lifeSearchDocs, type CodexSearchDoc } from "./codex_search.js";
import { useCodexSearch } from "./use_codex_search.js";
import { CodexBookPane, type ExtendedCodexEntryDto } from "./CodexBookPane.js";
import { CodexScrollRail, useCompactCodexRail, type CodexRailItem } from "./CodexScrollRail.js";
import { CodexSearchBar } from "./CodexSearchBar.js";
import { CodexLivesTab, CodexOriginsTab, orderAchievements, parseAchievements, type ExtendedCodexStateView } from "./CodexTabs.js";
import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";

export const route: WindowRouteMeta = { kind: "codex", surface: "panel", hotkey: "x", titleKey: "ui.codex.title" };

const isSeenEntry = (entry: CodexEntryDto) => entry.state.trim().toLowerCase() === "seen";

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
  const [hideUndiscovered, setHideUndiscovered] = useState<boolean>(false);
  const rootRef = useRef<HTMLDivElement | null>(null);
  const searchInputRef = useRef<HTMLInputElement | null>(null);
  const compactRail = useCompactCodexRail();

  const query = useWindowQuery<CodexStateView & { readonly kind: "codex_state" }>("codex_state", { kind: "codex_state" });
  const data: ExtendedCodexStateView | null = query.data;
  const summary = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>("codex_life", { kind: "world_summary" });
  const { worldResetEpoch } = useWindowRuntimeEpoch();
  const prevUnlockedRef = useRef<number | null>(null);

  const activeMeta = resolveCodexScrollMeta(activeScroll);
  useWindowDynamicTitle("codex", `${uiText(lang, "Codex", "Thiên Thư", "天书")}: ${uiText(lang, activeMeta.en, activeMeta.vi, activeMeta.zh)}`);

  useEffect(() => {
    void warmImageUrls([...CODEX_ELEVEN_SCROLLS.map((s) => resolveCodexBookIcon(s.id)), "/assets/icons/ui/badge_lock_brass.png", "/assets/ui/ornaments/seal_jade.png", "/assets/ui/ornaments/seal_vermilion.png"]);
  }, []);

  useEffect(() => {
    if (data === null) return;
    const { unlockedCount } = parseAchievements(data.achievements, data.achievements_total, data.achievement_rows);
    if (prevUnlockedRef.current !== null && unlockedCount > prevUnlockedRef.current) playGameSfx("achievement_unlock");
    prevUnlockedRef.current = unlockedCount;
  }, [data]);

  useEffect(() => {
    const sec = resolvedSection.trim().toLowerCase();
    if (sec === "origins" || sec === "achievements") setActiveScroll("achievements");
    else if (sec === "lives") setActiveScroll("lives");
    else if (sec === "entries") setActiveScroll("recipes");
    else if (sec.length > 0 && data !== null) {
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
    if (data.books.some((b) => b.toLowerCase() === subLow)) setActiveScroll(subLow);
  }, [data, resolvedSubject]);

  const achStats = useMemo(() => (data === null ? { unlockedCount: 0, totalCount: 50 } : parseAchievements(data.achievements, data.achievements_total, data.achievement_rows)), [data]);

  // Both views must describe the same moment, or an heir would be credited with their predecessor's finds.
  const playerId = summary.data?.player_id ?? null;
  const settled = !query.loading && !summary.loading;
  const lifeKey = playerId === null ? null : `${worldResetEpoch}:${playerId}`;
  const [newThisLife, setNewThisLife] = useState<ReadonlySet<string>>(() => codexLifeLedger.peek(lifeKey));
  useEffect(() => {
    if (data === null || !settled) return;
    const next = codexLifeLedger.observe({
      lifeKey,
      entries: data.entries,
      recordsCodex: data.eligibility?.can_earn_normal === true,
    });
    setNewThisLife((prev) => (prev === next ? prev : next));
  }, [data, lifeKey, settled]);

  const railItems = useMemo((): readonly CodexRailItem[] => {
    const canonicalIds = CODEX_ELEVEN_SCROLLS.map((s) => s.id);
    const extraBooks = (data?.books ?? []).map((b) => b.toLowerCase()).filter((b) => !canonicalIds.includes(b));
    return [...canonicalIds, ...extraBooks].map((id) => {
      const testId = resolveScrollTestId(id);
      if (id === "achievements") return { id, known: achStats.unlockedCount, total: achStats.totalCount, testId };
      if (id === "lives") {
        const n = data?.past_lives.length ?? 0;
        return { id, known: n, total: n, countLabel: `[${n}]`, testId };
      }
      const inBook = (data?.entries ?? []).filter((e) => e.book.toLowerCase() === id);
      return {
        id, known: inBook.filter((e) => !isUnknownCodexEntry(e)).length, total: inBook.length, testId,
        newThisLife: inBook.filter((e) => newThisLife.has(e.entry_id)).length,
      };
    });
  }, [achStats.totalCount, achStats.unlockedCount, data, newThisLife]);

  const activeBookEntriesAll = useMemo(() => (data === null ? [] : (data.entries as readonly ExtendedCodexEntryDto[]).filter((e) => e.book.toLowerCase() === activeScroll)), [activeScroll, data]);
  const visibleEntries = useMemo(() => (hideUndiscovered ? activeBookEntriesAll.filter((e) => !isUnknownCodexEntry(e)) : activeBookEntriesAll), [activeBookEntriesAll, hideUndiscovered]);

  const buildSearchDocs = useCallback((): ReadonlyMap<string, readonly CodexSearchDoc[]> => {
    const docs = new Map<string, readonly CodexSearchDoc[]>();
    if (data === null) return docs;
    const byBook = new Map<string, CodexEntryDto[]>();
    for (const entry of data.entries) {
      const book = entry.book.toLowerCase();
      const list = byBook.get(book);
      if (list === undefined) byBook.set(book, [entry]);
      else list.push(entry);
    }
    for (const [book, entries] of byBook) docs.set(book, entrySearchDocs(entries, lang));
    const { items } = parseAchievements(data.achievements, data.achievements_total, data.achievement_rows);
    docs.set("lives", lifeSearchDocs(data.past_lives, lang));
    docs.set("achievements", achievementSearchDocs(orderAchievements(items), data.unlocked_origins, lang));
    return docs;
  }, [data, lang]);
  const search = useCodexSearch({ activeScroll, buildDocs: buildSearchDocs, rootRef, inputRef: searchInputRef });

  const knownInBook = activeBookEntriesAll.filter(isKnownCodexEntry).length;
  const seenInBook = activeBookEntriesAll.filter(isSeenEntry).length;
  const discoveredText = data === null ? "" : `${formatNum(data.discovered_count, 0, lang)}/${formatNum(data.total_count, 0, lang)}`;
  const showKarmaPill = data !== null && ((data.playthrough_mode ?? "").toLowerCase() === "continue" || typeof data.karma_total === "number");

  return (
    <div ref={rootRef} data-testid="window-codex" style={{ display: "flex", flexDirection: "column", gap: 8, flex: 1, minHeight: 0, minWidth: 0, height: "100%" }}>
      {query.loading && data === null && <div style={NOTICE_STYLE}>{uiText(lang, "Opening Thiên Thư codex...", "Đang mở Thiên Thư...", "正在开启天书...")}</div>}
      <QueryErrorNotice query={query} lang={lang} />

      {data !== null && (
        <>
          <div data-testid="codex-header-meta-bar" style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap", flexShrink: 0, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
            <span data-testid="codex-progress">
              {uiText(lang, `Codex · ${discoveredText} knowledge entries · ${data.past_lives.length} ${data.past_lives.length === 1 ? "life" : "lives"} recorded · ${achStats.unlockedCount}/${achStats.totalCount} achievements`, `Thiên Thư · ${discoveredText} mục tri thức · ${data.past_lives.length} tiền kiếp · ${achStats.unlockedCount}/${achStats.totalCount} thành tựu`, `天书 · ${discoveredText} 条见闻 · ${data.past_lives.length} 世记载 · ${achStats.unlockedCount}/${achStats.totalCount} 成就`)}
            </span>
            {showKarmaPill && (
              <span data-testid="codex-karma-pill" style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" }}>
                {uiText(lang, `Karma: ${formatNum(data.karma_total ?? 0, 0)}`, `Nghiệp lực: ${formatNum(data.karma_total ?? 0, 0)}`, `业力：${formatNum(data.karma_total ?? 0, 0)}`)}
              </span>
            )}
          </div>

          {data.notice && <div data-testid="codex-notice" style={NOTICE_STYLE}>{data.notice}</div>}

          <CodexSearchBar search={search} inputRef={searchInputRef} lang={lang} />

          <div style={{ display: "flex", gap: 10, flex: 1, minHeight: 0, overflow: "hidden" }}>
            <CodexScrollRail
              items={railItems}
              activeScrollId={activeScroll}
              compact={compactRail}
              hitsByScroll={search.hitsByScroll}
              onSelect={(scrollId) => { playUiCue("tab_switch"); setActiveScroll(scrollId); }}
              lang={lang}
            />

            {activeScroll === "achievements" ? (
              <CodexOriginsTab data={data} search={search} lang={lang} />
            ) : activeScroll === "lives" ? (
              <CodexLivesTab data={data} search={search} lang={lang} />
            ) : (
              <CodexBookPane
                activeBook={activeScroll}
                entries={visibleEntries}
                search={search}
                newThisLife={newThisLife}
                knownCount={knownInBook}
                seenCount={seenInBook}
                totalCount={activeBookEntriesAll.length}
                hideUndiscovered={hideUndiscovered}
                onToggleHideUndiscovered={() => { playUiCue("tab_switch"); setHideUndiscovered((v) => !v); }}
                lang={lang}
              />
            )}
          </div>

          <WindowHostFooter>
            <span data-testid="codex-footer-note" style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)" }}>
              {uiText(lang, "Codex · Profile memory shared across playthroughs (knowledge & badges only, never stat power)", "Thiên Thư · Ký ức hồ sơ dùng chung mọi lượt chơi (chỉ lưu tri thức & huy hiệu, không cộng chỉ số)", "天书 · 跨周目共享档案记忆（仅保留见闻与徽章，不附加属性战力）")}
            </span>
          </WindowHostFooter>
        </>
      )}
    </div>
  );
}

export default CodexPanel;
