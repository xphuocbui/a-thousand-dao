/**
 * Searchable & filterable Life Biography chronicle section for `CharacterBiographyTab`
 * mirroring v1 `character_window.gd:9980-10288`:
 * - Diacritic-insensitive search input + `+N new entries` badge.
 * - 7 chapter filter chips (`All`, `Youth`, `Sect`, `Rise`, `Bonds`, `Fall`, `Divine`).
 * - Grouped chapter dividers, `Caused by your hand` divine ripple badge, `Why?` cause links,
 *   and page-by-page pagination (`Prev` / `Page X of Y` / `Next`).
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`.
 */

import { useMemo, useState } from "react";
import type { NewsRowDto } from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { trChar } from "./character_helpers.js";
import { CHAR_INSET_STYLE, CHAR_SUBHEAD_STYLE, CHAR_TILE_STYLE } from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";

export type BioChapterId = "all" | "youth" | "sect" | "rise" | "bonds" | "fall" | "divine";

export interface BioChronicleEvent {
  readonly id: string;
  readonly year: number;
  readonly season: number;
  readonly chapter: Exclude<BioChapterId, "all">;
  readonly text: string;
  readonly divine?: boolean;
  readonly causeRef?: string | null;
  readonly causeText?: string | null;
}

export const BIO_CHAPTER_CHIPS: readonly {
  readonly id: BioChapterId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}[] = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部" },
  { id: "youth", en: "Youth", vi: "Thiếu niên", zh: "少年" },
  { id: "sect", en: "Sect", vi: "Tông môn", zh: "宗门" },
  { id: "rise", en: "Rise", vi: "Quật khởi", zh: "崛起" },
  { id: "bonds", en: "Bonds", vi: "Nhân duyên", zh: "羁绊" },
  { id: "fall", en: "Fall", vi: "Viên tịch", zh: "陨落" },
  { id: "divine", en: "Divine", vi: "Thiên ý", zh: "天意" },
];

const PAGE_SIZE = 10;

function foldSearchText(raw: string): string {
  return raw
    .normalize("NFD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[đĐ]/g, "d")
    .toLowerCase();
}

function stripLinkMarkup(raw: string): string {
  return raw.replace(/\[\[[^|\]]+\|([^\]]+)\]\]/g, "$1");
}

function seasonLabel(season: number, lang: UiLang): string {
  const idx = ((Math.trunc(season) % 4) + 4) % 4;
  if (lang === "vi") return (["Xuân", "Hạ", "Thu", "Đông"] as const)[idx] ?? "Xuân";
  if (lang === "zh_CN") return (["春", "夏", "秋", "冬"] as const)[idx] ?? "春";
  return (["Spring", "Summer", "Autumn", "Winter"] as const)[idx] ?? "Spring";
}

function chapterLabel(ch: Exclude<BioChapterId, "all">, lang: UiLang): string {
  const found = BIO_CHAPTER_CHIPS.find((c) => c.id === ch);
  return found ? trChar(lang, found.en, found.vi, found.zh) : ch;
}

function chapterIcon(ch: Exclude<BioChapterId, "all">): string {
  switch (ch) {
    case "sect":
      return "/assets/icons/hud/res_sect.png";
    case "rise":
      return "/assets/icons/ui/badge_cat_realm.png";
    case "bonds":
      return "/assets/icons/ui/badge_cat_bond.png";
    case "fall":
      return "/assets/icons/ui/badge_cat_death.png";
    case "divine":
      return "/assets/icons/ui/seal_thien_dao.png";
    default:
      return "/assets/icons/ui/badge_biography_scroll.png";
  }
}

/** Classifies a `NewsRowDto` into one of the 6 canonical biography chapters. */
export function classifyNewsRowChapter(row: NewsRowDto): Exclude<BioChapterId, "all"> {
  const cat = row.category.trim().toLowerCase();
  const txt = foldSearchText(row.text_markup);
  if (cat.includes("divine") || cat.includes("god") || txt.includes("heavenly decree") || txt.includes("thien dao")) {
    return "divine";
  }
  if (cat.includes("death") || cat.includes("fall") || txt.includes("passed away") || txt.includes("slain")) {
    return "fall";
  }
  if (cat.includes("bond") || cat.includes("tie") || cat.includes("marriage") || cat.includes("disciple") || txt.includes("dao companion")) {
    return "bonds";
  }
  if (cat.includes("sect") || cat.includes("war") || cat.includes("diplo")) {
    return "sect";
  }
  if (cat.includes("breakthrough") || cat.includes("tribulation") || cat.includes("realm") || cat.includes("duel")) {
    return "rise";
  }
  return "youth";
}

/** Converts live `NewsRowDto` entries referencing `personId`/`personName` into structured `BioChronicleEvent[]`. */
export function mapNewsRowsToBioEvents(
  rows: readonly NewsRowDto[],
  personId: string,
  personName: string,
): readonly BioChronicleEvent[] {
  const foldedName = foldSearchText(personName);
  const out: BioChronicleEvent[] = [];
  for (const r of rows) {
    const mentionsId = r.entity_ids.includes(personId);
    const plain = stripLinkMarkup(r.text_markup);
    const mentionsName = foldedName.length >= 2 && foldSearchText(plain).includes(foldedName);
    if (!mentionsId && !mentionsName) continue;
    const chapter = classifyNewsRowChapter(r);
    const isDivine = chapter === "divine";
    out.push({
      id: r.id,
      year: r.year,
      season: r.season,
      chapter,
      text: plain,
      divine: isDivine,
      causeRef: isDivine ? `div:${r.id}` : `ev:${r.id}`,
      causeText: `${r.category} · Y${r.year}`,
    });
  }
  return out;
}

export interface CharacterBioChronicleSectionProps {
  readonly events: readonly BioChronicleEvent[];
  readonly newEntriesCount?: number;
  readonly onAckNewEntries?: () => void;
  readonly lang: UiLang;
}

/** Searchable, chapter-filterable, paginated Life Biography chronicle card. */
export function CharacterBioChronicleSection({
  events,
  newEntriesCount = 0,
  onAckNewEntries,
  lang,
}: CharacterBioChronicleSectionProps) {
  const [searchDraft, setSearchDraft] = useState("");
  const [searchQuery, setSearchQuery] = useState("");
  const [chapterFilter, setChapterFilter] = useState<BioChapterId>("all");
  const [page, setPage] = useState(1);
  const [activeCauseId, setActiveCauseId] = useState<string | null>(null);

  const filtered = useMemo(() => {
    const q = foldSearchText(searchQuery.trim());
    return events.filter((ev) => {
      if (chapterFilter !== "all" && ev.chapter !== chapterFilter) return false;
      if (q.length > 0 && !foldSearchText(ev.text).includes(q)) return false;
      return true;
    });
  }, [chapterFilter, events, searchQuery]);

  const totalPages = Math.max(1, Math.ceil(filtered.length / PAGE_SIZE));
  const curPage = Math.max(1, Math.min(totalPages, page));
  const slice = filtered.slice((curPage - 1) * PAGE_SIZE, curPage * PAGE_SIZE);

  return (
    <section style={CHAR_INSET_STYLE} data-testid="character-bio-chronicle-section">
      <div style={CHAR_SUBHEAD_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
          <img src="/assets/icons/ui/badge_biography_scroll.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
          {trChar(lang, `LIFE BIOGRAPHY (${filtered.length})`, `BIÊN NIÊN CUỘC ĐỜI (${filtered.length})`, `生平纪事（${filtered.length}）`)}
        </span>
        {newEntriesCount > 0 && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-active"
            data-testid="bio-new-entries-badge"
            onClick={() => {
              setPage(1);
              onAckNewEntries?.();
            }}
            style={{ fontSize: "var(--ttd-text-xs)" }}
          >
            +{newEntriesCount} {trChar(lang, "new", "mới", "条新增")}
          </button>
        )}
      </div>
      <BrassDivider />

      {/* Search toolbar */}
      <div style={{ display: "flex", gap: 6, alignItems: "center" }}>
        <input
          type="search"
          className="ttd-input"
          value={searchDraft}
          data-testid="input-bio-search"
          placeholder={trChar(lang, "Search biography...", "Tìm trong tiểu sử...", "搜索生平纪事...")}
          onChange={(ev) => {
            const val = ev.currentTarget.value;
            setSearchDraft(val);
            if (val.trim().length === 0) {
              setSearchQuery("");
              setPage(1);
            }
          }}
          onKeyDown={(ev) => {
            if (ev.key === "Enter") {
              setSearchQuery(searchDraft);
              setPage(1);
            }
          }}
          style={{ flex: 1, fontSize: "var(--ttd-text-xs)", padding: "4px 7px" }}
        />
        <button
          type="button"
          className="ttd-wood-btn"
          data-testid="btn-bio-search"
          onClick={() => {
            setSearchQuery(searchDraft);
            setPage(1);
          }}
          style={{ fontSize: "var(--ttd-text-xs)" }}
        >
          {trChar(lang, "Search", "Tìm", "搜索")}
        </button>
      </div>

      {/* 7 Chapter Filter Chips */}
      <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }} data-testid="bio-chapter-filters" role="tablist" aria-label="Biography chapters">
        {BIO_CHAPTER_CHIPS.map((ch) => (
          <button
            key={ch.id}
            type="button"
            role="tab"
            aria-selected={chapterFilter === ch.id}
            className={`ttd-btn ttd-btn-compact ${chapterFilter === ch.id ? "ttd-btn-active" : ""}`}
            data-testid={`bio-chapter-chip-${ch.id}`}
            onClick={() => {
              setChapterFilter(ch.id);
              setPage(1);
            }}
            style={{ fontSize: "var(--ttd-text-xs)" }}
          >
            {trChar(lang, ch.en, ch.vi, ch.zh)}
          </button>
        ))}
      </div>

      {/* Grouped Chapter Event List */}
      {slice.length === 0 ? (
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }} data-testid="bio-chronicle-empty">
          {trChar(lang, "No biography records match this filter.", "Không có ghi chép nào khớp bộ lọc này.", "当前筛选下暂无生平记录。")}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
          {slice.map((ev, idx) => {
            const prevChapter = idx > 0 ? slice[idx - 1]?.chapter : null;
            const showDivider = prevChapter !== ev.chapter;
            const isDivine = ev.divine === true || (ev.causeRef ?? "").startsWith("div:");
            return (
              <div key={ev.id} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
                {showDivider && (
                  <div style={{ display: "flex", alignItems: "center", gap: 6, paddingTop: idx > 0 ? 4 : 0 }}>
                    <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", textTransform: "uppercase", letterSpacing: "0.04em" }}>
                      {chapterLabel(ev.chapter, lang)}
                    </span>
                    <span style={{ flex: 1, height: 1, backgroundColor: "var(--ttd-parchment-border)" }} />
                  </div>
                )}
                <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 3, padding: "5px 7px" }} data-testid={`bio-event-row-${ev.id}`}>
                  <div style={{ display: "flex", alignItems: "flex-start", gap: 6, width: "100%", fontSize: "var(--ttd-text-compact)" }}>
                    <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", whiteSpace: "nowrap", fontVariantNumeric: "tabular-nums" }}>
                      Y{ev.year} {seasonLabel(ev.season, lang)}
                    </span>
                    <img src={chapterIcon(ev.chapter)} alt="" width={14} height={14} style={{ objectFit: "contain", marginTop: 2, flexShrink: 0 }} />
                    <span style={{ flex: 1, color: "var(--ttd-ink-dark)" }}>{ev.text}</span>
                  </div>
                  {(isDivine || (ev.causeRef && ev.causeRef.length > 0)) && (
                    <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 8, paddingLeft: 4 }}>
                      {isDivine && (
                        <button
                          type="button"
                          data-testid={`bio-divine-ripple-${ev.id}`}
                          onClick={() => setActiveCauseId(activeCauseId === ev.id ? null : ev.id)}
                          {...createTooltipTriggerProps<HTMLButtonElement>({
                            entityKey: `ui:bio:divine:${ev.id}`,
                            inlineFallback: buildInlineTooltip(
                              `ui:bio:divine:${ev.id}`,
                              trChar(lang, "Caused by your hand", "Do Thiên Ý của ngươi", "天意因果"),
                              ev.causeText ?? trChar(lang, "Divine intervention ripple in this cultivator's life.", "Hệ quả từ sự can thiệp của Thiên Đạo.", "天道干预引发的命运涟漪。"),
                            ),
                          })}
                          style={{
                            display: "inline-flex",
                            alignItems: "center",
                            gap: 4,
                            padding: "1px 6px",
                            borderRadius: 3,
                            border: "1px solid var(--ttd-brass-bright)",
                            backgroundColor: "var(--ttd-parchment-light)",
                            color: "var(--ttd-ink-gilt)",
                            fontSize: "var(--ttd-text-xs)",
                            fontWeight: 700,
                            cursor: "pointer",
                          }}
                        >
                          <img src="/assets/icons/ui/seal_thien_dao.png" alt="" width={12} height={12} />
                          {trChar(lang, "Caused by your hand", "Do bàn tay ngươi", "天意所定")}
                        </button>
                      )}
                      {ev.causeRef && ev.causeRef.length > 0 && (
                        <button
                          type="button"
                          className="ttd-tooltip-link"
                          data-testid={`bio-cause-why-${ev.id}`}
                          onClick={() => setActiveCauseId(activeCauseId === ev.id ? null : ev.id)}
                          {...createTooltipTriggerProps<HTMLButtonElement>({
                            entityKey: `ui:bio:cause:${ev.id}`,
                            inlineFallback: buildInlineTooltip(
                              `ui:bio:cause:${ev.id}`,
                              trChar(lang, "Why did this happen?", "Nguyên nhân sự việc", "缘由追溯"),
                              ev.causeText ?? ev.causeRef,
                            ),
                          })}
                          style={{ fontSize: "var(--ttd-text-xs)", background: "transparent", border: "none", cursor: "pointer", padding: 0 }}
                        >
                          {trChar(lang, "Why?", "Vì sao?", "何因？")}
                        </button>
                      )}
                    </div>
                  )}
                  {activeCauseId === ev.id && (
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", paddingLeft: 4 }}>
                      {ev.causeText ?? ev.causeRef}
                    </div>
                  )}
                </div>
              </div>
            );
          })}
        </div>
      )}

      {/* Pagination */}
      {totalPages > 1 && (
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, paddingTop: 4 }} data-testid="bio-events-pagination">
          <button type="button" className="ttd-wood-btn" disabled={curPage <= 1} onClick={() => setPage((p) => Math.max(1, p - 1))}>
            {trChar(lang, "Prev", "Trước", "上一页")}
          </button>
          <span style={{ fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
            {trChar(lang, `Page ${curPage} of ${totalPages}`, `Trang ${curPage} / ${totalPages}`, `第 ${curPage} / ${totalPages} 页`)}
          </span>
          <button type="button" className="ttd-wood-btn" disabled={curPage >= totalPages} onClick={() => setPage((p) => Math.min(totalPages, p + 1))}>
            {trChar(lang, "Next", "Sau", "下一页")}
          </button>
        </div>
      )}
    </section>
  );
}
