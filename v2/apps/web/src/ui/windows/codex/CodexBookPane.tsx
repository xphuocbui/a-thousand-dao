/**
 * Active scroll right pane for Heavenly Codex (`W21-12-04` + Lane 5 `#19`, `#24`, `T-087`).
 * - Virtualized long entry books via `<CodexVirtualList>`, which search can scroll to any match
 * - In-place search dimming (`opacity: 0.35`) instead of hiding non-matches
 * - `New This Life` badge on entries first known in the current life
 * - Knowledge entry extras (`VariantFormation`, `Candidates`, `CastFates`,
 *   `EntryProvenance`, `EntryLore`, `FirstRecorded`)
 */

import type { CodexEntryDto } from "@ttd/bridge-types";
import { PILL_BADGE_STYLE, formatNum, uiText, type UiLang } from "../../components/index.js";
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
import { CodexVirtualList } from "./CodexVirtualList.js";
import { isKnownCodexEntry } from "./codex_life_ledger.js";
import { NO_SEARCH, matchStateOf, matchStyle, type CodexSearchView, type MatchState } from "./codex_match_style.js";

export interface ExtendedCodexEntryDto extends CodexEntryDto {
  readonly variant_formation?: string | null;
  readonly candidates?: readonly string[] | null;
  readonly cast_fates?: readonly string[] | null;
  readonly provenance?: string | null;
  readonly lore?: string | null;
  readonly first_recorded?: string | null;
}

export interface CodexBookPaneProps {
  readonly activeBook: string;
  readonly entries: readonly ExtendedCodexEntryDto[];
  readonly search?: CodexSearchView;
  /** Entries first known in the current life (`CodexLifeLedger`). */
  readonly newThisLife?: ReadonlySet<string>;
  readonly knownCount: number;
  readonly seenCount: number;
  readonly totalCount: number;
  readonly hideUndiscovered: boolean;
  readonly onToggleHideUndiscovered: () => void;
  readonly lang: UiLang;
}

const NONE_NEW: ReadonlySet<string> = new Set<string>();
const LOCK_ICON_URL = "/assets/icons/ui/badge_lock_brass.png";

export interface CodexEntryCardProps {
  readonly entry: ExtendedCodexEntryDto;
  readonly bookLabel: string;
  readonly match?: MatchState;
  readonly isNewThisLife?: boolean;
  readonly lang: UiLang;
}

/** Renders a single Codex entry card with knowledge extras and search dimming. */
export function CodexEntryCard({ entry, bookLabel, match = "none", isNewThisLife = false, lang }: CodexEntryCardProps) {
  const unknown = isUnknownCodexEntry(entry);
  const isKnown = isKnownCodexEntry(entry);
  const displayTitle = formatCodexEntryDisplayTitle(entry, lang);
  const bodyText = formatCodexEntryPreviewMarkup(entry, lang);
  const statusText = isKnown ? uiText(lang, "Known", "Đã biết", "已知") : unknown ? uiText(lang, "Unknown", "Chưa rõ", "未知") : uiText(lang, "Seen", "Đã thấy", "已见");
  const entryTip = createTooltipTriggerProps<HTMLElement>({
    entityKey: `ui:codex:entry:${entry.entry_id}`,
    inlineFallback: buildInlineTooltip(`ui:codex:entry:${entry.entry_id}`, displayTitle, bodyText, `${bookLabel} · ${statusText}`),
  });

  return (
      <article
        tabIndex={0}
        data-testid={`codex-entry-${entry.entry_id}`}
        data-dimmed={match === "miss" ? "true" : "false"}
        data-match={match}
        style={{
          display: "flex", alignItems: "flex-start", gap: 10, padding: "7px 9px",
          borderRadius: 2, border: "1px solid var(--ttd-sepia-line)",
          backgroundColor: unknown ? "var(--ttd-parchment-base)" : "var(--ttd-parchment-card)",
          color: unknown ? "var(--ttd-ink-muted)" : "var(--ttd-ink-dark)",
          opacity: unknown ? 0.72 : 1,
          ...matchStyle(match),
        }}
        {...entryTip}
      >
        <span style={{ width: 44, height: 44, flexShrink: 0, display: "inline-flex", alignItems: "center", justifyContent: "center", borderRadius: 2, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-header)", padding: 3 }}>
          <img src={unknown ? LOCK_ICON_URL : resolveCodexEntryIcon(entry)} alt="" aria-hidden="true" width={36} height={36} decoding="sync" onError={(ev) => { if (ev.currentTarget.src !== LOCK_ICON_URL) ev.currentTarget.src = LOCK_ICON_URL; }} style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: unknown ? "var(--ttd-ink-muted)" : "var(--ttd-ink-dark)" }}>{displayTitle}</strong>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5, flexShrink: 0 }}>
              {isNewThisLife && (
                <span data-testid={`codex-new-${entry.entry_id}`} style={{ ...PILL_BADGE_STYLE, fontWeight: 700, backgroundColor: "var(--ttd-crimson-lacquer)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" }}>
                  {uiText(lang, "New This Life", "Mới Trong Kiếp Này", "本世新得")}
                </span>
              )}
              <span style={{ padding: "1px 6px", borderRadius: 2, fontSize: "var(--ttd-text-xs)", fontWeight: 600, backgroundColor: isKnown ? "var(--ttd-codex-known-bg)" : unknown ? "var(--ttd-parchment-recess)" : "var(--ttd-codex-seen-bg)", color: unknown ? "var(--ttd-ink-muted)" : "var(--ttd-gold-tab)", border: "1px solid var(--ttd-brass-line)" }}>
                {statusText}
              </span>
            </span>
          </div>
          <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>{bodyText}</p>
          {!unknown && (entry.variant_formation || (entry.candidates?.length ?? 0) > 0 || (entry.cast_fates?.length ?? 0) > 0 || entry.provenance || entry.lore || entry.first_recorded) && (
            <div style={{ display: "flex", flexDirection: "column", gap: 2, marginTop: 2, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>
              {entry.variant_formation && <div data-testid={`codex-formation-${entry.entry_id}`}><strong>{uiText(lang, "Formation:", "Trận thức:", "形成：")}</strong> {entry.variant_formation}</div>}
              {(entry.candidates?.length ?? 0) > 0 && <div data-testid={`codex-candidates-${entry.entry_id}`}><strong>{uiText(lang, "Candidates:", "Tin đồn:", "传闻线索：")}</strong> {entry.candidates!.join(", ")}</div>}
              {(entry.cast_fates?.length ?? 0) > 0 && <div data-testid={`codex-cast-fates-${entry.entry_id}`}><strong>{uiText(lang, "Cast fates:", "Số phận:", "人物结局：")}</strong> {entry.cast_fates!.join(" · ")}</div>}
              {entry.provenance && <div data-testid={`codex-provenance-${entry.entry_id}`}><strong>{uiText(lang, "Provenance:", "Nguồn gốc:", "出处：")}</strong> {entry.provenance}</div>}
              {entry.lore && <div data-testid={`codex-lore-${entry.entry_id}`} style={{ fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>{entry.lore}</div>}
              {entry.first_recorded && <div data-testid={`codex-first-${entry.entry_id}`}><span style={PILL_BADGE_STYLE}>{uiText(lang, "First recorded:", "Lần đầu ghi:", "首次收录：")} {entry.first_recorded}</span></div>}
            </div>
          )}
        </div>
      </article>
  );
}

/** Right-side active scroll reader with v1 seal pills, `Effect:` line, search dimming, and virtualized cards. */
export function CodexBookPane({
  activeBook,
  entries,
  search = NO_SEARCH,
  newThisLife = NONE_NEW,
  knownCount,
  seenCount,
  totalCount,
  hideUndiscovered,
  onToggleHideUndiscovered,
  lang,
}: CodexBookPaneProps) {
  const meta = resolveCodexScrollMeta(activeBook);
  const discovered = `${formatNum(knownCount + seenCount, 0, lang)} / ${formatNum(totalCount, 0, lang)}`;
  const newCount = entries.filter((e) => newThisLife.has(e.entry_id)).length;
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

  const newTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:codex:pill:new:${activeBook}`,
    inlineFallback: buildInlineTooltip(
      `ui:codex:pill:new:${activeBook}`,
      uiText(lang, "New This Life", "Mới Trong Kiếp Này", "本世新得"),
      uiText(
        lang,
        "Entries this life added to your Codex since you first opened it. Everything else was already on record.",
        "Các mục kiếp này đã thêm vào Thiên Thư kể từ lần mở đầu tiên. Phần còn lại đã có sẵn trong hồ sơ.",
        "自本世首次翻开天书以来新增的条目，其余均为既有记录。",
      ),
    ),
  });

  return (
    <section
      data-testid="codex-book-pane"
      className="ttd-v1-inset"
      style={{ flex: 1, minWidth: 0, minHeight: 0, display: "flex", flexDirection: "column", gap: 8, padding: "8px 10px", overflow: "hidden" }}
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 4, flexShrink: 0 }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
          <div style={{ display: "inline-flex", alignItems: "center", gap: 7 }}>
            <img src={resolveCodexBookIcon(activeBook)} alt="" aria-hidden="true" width={18} height={18} decoding="sync" />
            <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase", letterSpacing: "0.05em" }}>
              {uiText(lang, meta.en, meta.vi, meta.zh)}
            </h3>
          </div>

          <div style={{ display: "inline-flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
            <span data-testid="codex-pill-known" tabIndex={0} style={{ display: "inline-flex", alignItems: "center", gap: 4, padding: "2px 7px", borderRadius: 2, backgroundColor: "var(--ttd-codex-known-bg)", border: "1px solid var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 600 }} {...knownTip}>
              <img src={CODEX_SEAL_JADE_ICON} alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
              {uiText(lang, `Known: ${knownCount}`, `Đã biết: ${knownCount}`, `已知：${knownCount}`)}
            </span>
            <span data-testid="codex-pill-seen" tabIndex={0} style={{ display: "inline-flex", alignItems: "center", gap: 4, padding: "2px 7px", borderRadius: 2, backgroundColor: "var(--ttd-codex-seen-bg)", border: "1px solid var(--ttd-brass-line)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 600 }} {...seenTip}>
              <img src={CODEX_SEAL_VERMILION_ICON} alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
              {uiText(lang, `Seen: ${seenCount}`, `Đã thấy: ${seenCount}`, `已见：${seenCount}`)}
            </span>
            {newCount > 0 && (
              <span data-testid="codex-pill-new" tabIndex={0} style={{ display: "inline-flex", alignItems: "center", padding: "2px 7px", borderRadius: 2, backgroundColor: "var(--ttd-crimson-lacquer)", border: "1px solid var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }} {...newTip}>
                {uiText(lang, `New this life: ${newCount}`, `Mới kiếp này: ${newCount}`, `本世新得：${newCount}`)}
              </span>
            )}
            <span data-testid="codex-pill-total" style={{ display: "inline-flex", alignItems: "center", padding: "2px 7px", borderRadius: 2, backgroundColor: "var(--ttd-parchment-base)", border: "1px solid var(--ttd-sepia-line)", color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-xs)", fontWeight: 600 }}>
              {uiText(lang, `Discovered: ${discovered}`, `Đã khám phá: ${discovered}`, `已发现：${discovered}`)}
            </span>
          </div>
        </div>
        <hr style={FILIGREE_RULE_STYLE} />

        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
          <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", flex: 1, minWidth: 200 }}>
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{uiText(lang, "Effect: ", "Hiệu ứng: ", "效用：")}</strong>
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
            {hideUndiscovered ? uiText(lang, "Show undiscovered", "Hiện chưa mở", "显示未收录") : uiText(lang, "Hide undiscovered", "Ẩn chưa mở", "隐藏未收录")}
          </button>
        </div>
      </div>

      <div className="ttd-v1-ground" style={{ flex: 1, minHeight: 0, display: "flex", flexDirection: "column", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", overflow: "hidden" }}>
        <CodexVirtualList
          key={activeBook}
          items={entries}
          estimateSize={82}
          testId="codex-virtual-list"
          ariaLabel={uiText(lang, "Codex scroll entries", "Danh mục quyển Thiên Thư", "天书卷目列表")}
          getItemKey={(entry) => entry.entry_id}
          scrollTarget={search.scrollTarget}
          emptyState={
            <div style={{ padding: "18px 12px", textAlign: "center", color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-small)", fontStyle: "italic" }}>
              {uiText(lang, "No entries recorded in this book yet.", "Chưa có ghi chép nào trong quyển này.", "此卷尚未载入任何条目。")}
            </div>
          }
          renderItem={(entry) => (
            <CodexEntryCard
              entry={entry}
              bookLabel={uiText(lang, meta.en, meta.vi, meta.zh)}
              match={matchStateOf(search, entry.entry_id)}
              isNewThisLife={newThisLife.has(entry.entry_id)}
              lang={lang}
            />
          )}
        />
      </div>
    </section>
  );
}
