/** Codex search field with hit counter and previous/next (`Enter` / `Shift+Enter`), safe for Vietnamese IMEs. */

import { useRef, type RefObject } from "react";
import { fold, nfc } from "../../../l10n/text_norm.js";
import { formatNum, uiText, type UiLang } from "../../components/index.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import type { CodexSearch } from "./use_codex_search.js";

export interface CodexSearchBarProps {
  readonly search: CodexSearch;
  readonly inputRef: RefObject<HTMLInputElement | null>;
  readonly lang: UiLang;
}

/** Counter text, including where else the query hits when this scroll has none. */
export function formatMatchCount(search: Pick<CodexSearch, "total" | "activeIndex" | "hitsByScroll">, lang: UiLang): string {
  if (search.total > 0) {
    const at = formatNum(search.activeIndex + 1, 0, lang);
    const of = formatNum(search.total, 0, lang);
    return uiText(lang, `${at} of ${of}`, `${at} / ${of}`, `第 ${at} / ${of} 条`);
  }
  const elsewhere = [...(search.hitsByScroll?.values() ?? [])].filter((n) => n > 0).length;
  if (elsewhere === 0) return uiText(lang, "No matches", "Không có kết quả", "无匹配");
  return uiText(
    lang,
    `None here; found in ${elsewhere} other ${elsewhere === 1 ? "scroll" : "scrolls"}`,
    `Quyển này không có; ${elsewhere} quyển khác có`,
    `本卷无匹配；另有 ${elsewhere} 卷命中`,
  );
}

export function CodexSearchBar({ search, inputRef, lang }: CodexSearchBarProps) {
  const directionRef = useRef<1 | -1>(1);
  const searching = search.folded.length > 0;
  const stepButton = (direction: 1 | -1, testId: string, label: string) => (
    <button
      type="button" className="ttd-v1-tab" data-testid={testId} aria-label={label}
      disabled={search.total === 0} onClick={() => search.step(direction)}
      style={{ minHeight: 26, minWidth: 28, padding: "2px 6px" }}
    >
      <span
        aria-hidden="true"
        style={{ width: 7, height: 7, borderTop: "2px solid currentColor", borderLeft: "2px solid currentColor", transform: direction === -1 ? "translateY(2px) rotate(45deg)" : "translateY(-2px) rotate(225deg)" }}
      />
    </button>
  );
  return (
    <div data-testid="codex-search-bar" style={{ flexShrink: 0, display: "flex", alignItems: "center", gap: 6 }}>
      <UncontrolledTextInput
        id="codex-search-input" data-testid="codex-search-input" type="search" className="ttd-input" inputRef={inputRef} defaultValue={search.raw}
        style={{ flex: 1, minWidth: 0 }}
        ariaLabel={uiText(lang, "Search codex entries", "Tìm mục lục Thiên Thư", "搜索天书条目")}
        placeholder={uiText(lang, "Search this scroll... (Ctrl+F)", "Tìm trong quyển này... (Ctrl+F)", "搜索本卷... (Ctrl+F)")}
        debounceMs={80}
        onDebouncedChange={search.setQuery}
        onEscapeBlur={() => {
          const el = inputRef.current;
          if (el === null) return;
          const raw = nfc(el.value);
          if (el.value !== raw) el.value = raw;
          search.setQuery(raw, fold(raw));
        }}
        onKeyDown={(ev) => { if (ev.key === "Enter") directionRef.current = ev.shiftKey ? -1 : 1; }}
        onEnterCommit={(value) => {
          // A query still inside the debounce has just been committed: its first hit is already the answer.
          if (searching && fold(value).trim() === search.folded) search.step(directionRef.current);
        }}
      />
      {searching && (
        <>
          <span data-testid="codex-search-matches" role="status" style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 600, fontVariantNumeric: "tabular-nums", color: "var(--ttd-ink-gilt)", whiteSpace: "nowrap" }}>
            {formatMatchCount(search, lang)}
          </span>
          {stepButton(-1, "codex-search-prev", uiText(lang, "Previous match (Shift+Enter)", "Kết quả trước (Shift+Enter)", "上一条（Shift+Enter）"))}
          {stepButton(1, "codex-search-next", uiText(lang, "Next match (Enter)", "Kết quả sau (Enter)", "下一条（Enter）"))}
        </>
      )}
    </div>
  );
}
