/**
 * `Biography` tab for the Character Window matching v1 `character_window.gd:9245-10288` (`T-081`):
 * - Fallen Epitaph Banner & FoW-gated Life Trajectory / NPC Ambition via `<CharacterBioHeaderCards />`.
 * - Identity & Record Strip + Memories Timeline (`N/16`) rendered with `<RichMarkupText />`.
 * - Dao Lineage header pill, 3-mode lineage filter pills, Collapse/Expand toggle, and 5-gen `LineageTreeCanvas`.
 * - Collapsible Paginated Ties + Searchable/filterable `<CharacterBioChronicleSection />` consuming
 *   dedicated per-person `CharacterView.biography_events` with clickable `[[id|Name]]` links.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`, pure LF.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { CharacterView, NewsView } from "@ttd/bridge-types";
import {
  EntityLink,
  RichMarkupText,
  formatLt,
  formatNum,
  humanizeSlug,
  navigateToWindow,
  resolveTieIcon,
  useWindowQuery,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { LineageTreeCanvas, type LineageFilterMode } from "../../widgets/LineageTreeCanvas.js";
import { formatSectRank } from "../sect/sect_helpers.js";
import { useContainerWidth } from "./character_display_helpers.js";
import { buildLineageGraph } from "./character_lineage.js";
import {
  findStatTotal,
  formatCombatRating,
  iconSocketStyle,
  trChar,
} from "./character_helpers.js";
import {
  CHAR_GROUND_STYLE,
  CHAR_INSET_STYLE,
  CHAR_SUBHEAD_STYLE,
  CHAR_TILE_STYLE,
} from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";
import {
  CharacterBioChronicleSection,
  mapBiographyEventDtos,
  mapNewsRowsToBioEvents,
  type BioChronicleEvent,
} from "./CharacterBioChronicleSection.js";
import {
  CharacterBioHeaderCards,
  type CharacterBiographyEpitaphExt,
  type CharacterBiographyTrajectoryExt,
} from "./CharacterBioHeaderCards.js";
import { usePortraitManifest } from "./use_portrait_manifest.js";

export interface CharacterBiographyExtension {
  readonly epitaph?: CharacterBiographyEpitaphExt;
  readonly trajectory?: CharacterBiographyTrajectoryExt;
  readonly memories?: readonly { readonly year: number; readonly season: number; readonly kind: string; readonly text: string }[];
  readonly dao_lineage?: {
    readonly name: string;
    readonly renown?: number;
    readonly cult_bonus_pct?: number;
    readonly bt_bonus_pct?: number;
    readonly blessed?: boolean;
  };
}

const TIES_PAGE_SIZE = 10;

export function CharacterBiographyTab({
  data,
  lang,
  observerMode = false,
}: {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly observerMode?: boolean;
}) {
  const rootRef = useRef<HTMLDivElement | null>(null);
  const containerWidth = useContainerWidth(rootRef);
  const manifest = usePortraitManifest();
  const [lineageFilter, setLineageFilter] = useState<LineageFilterMode>("all");
  const [lineageExpanded, setLineageExpanded] = useState(true);
  const [tiesPage, setTiesPage] = useState(1);
  const [seenEventCount, setSeenEventCount] = useState<number | null>(null);
  const personRef = useRef(data.person_id);

  useEffect(() => {
    if (personRef.current !== data.person_id) {
      personRef.current = data.person_id;
      setTiesPage(1);
      setSeenEventCount(null);
    }
  }, [data.person_id]);

  const hasDedicatedBio = Array.isArray(data.biography_events);
  const newsQuery = useWindowQuery<NewsView & { readonly kind: "news_feed" }>(
    `char_bio_news:${data.person_id}`,
    { kind: "news_feed", category: null, offset: 0, limit: 200 },
    !hasDedicatedBio,
  );

  const ext = data as CharacterView & CharacterBiographyExtension;
  const lineage = useMemo(() => buildLineageGraph(data, lang, manifest), [data, lang, manifest]);
  const ratingInfo = formatCombatRating(data.combat_rating, lang, 1);

  const chronicleEvents = useMemo<readonly BioChronicleEvent[]>(() => {
    if (Array.isArray(data.biography_events)) {
      return mapBiographyEventDtos(data.biography_events);
    }
    return mapNewsRowsToBioEvents(newsQuery.data?.rows ?? [], data.person_id, data.name);
  }, [data.biography_events, data.name, data.person_id, newsQuery.data?.rows]);

  const newEntriesCount =
    seenEventCount !== null && chronicleEvents.length > seenEventCount
      ? chronicleEvents.length - seenEventCount
      : 0;

  useEffect(() => {
    if (seenEventCount === null && chronicleEvents.length > 0) {
      setSeenEventCount(chronicleEvents.length);
    }
  }, [chronicleEvents.length, seenEventCount]);

  const memories = useMemo(() => {
    if (ext.memories && ext.memories.length > 0) return ext.memories.slice(0, 16);
    return chronicleEvents.slice(0, 16).map((ev) => ({ year: ev.year, season: ev.season, kind: ev.chapter, text: ev.textMarkup }));
  }, [chronicleEvents, ext.memories]);

  const daoLineage =
    ext.dao_lineage ??
    (data.dao_lineage_name && data.dao_lineage_name.trim().length > 0
      ? {
          name: data.dao_lineage_name.trim(),
          renown: Math.max(0, Math.round(data.dao_lineage_renown ?? findStatTotal(data, "renown") ?? 0)),
          cult_bonus_pct: Math.max(0, Math.round(findStatTotal(data, "lineage_cult_bonus_pct") ?? 0)),
          bt_bonus_pct: Math.max(0, Math.round(findStatTotal(data, "lineage_bt_bonus_pct") ?? 0)),
          blessed: data.realm_index >= 2,
        }
      : null);

  const totalTiesPages = Math.max(1, Math.ceil(data.ties.length / TIES_PAGE_SIZE));
  const curTiesPage = Math.max(1, Math.min(totalTiesPages, tiesPage));
  const tiesSlice = data.ties.slice((curTiesPage - 1) * TIES_PAGE_SIZE, curTiesPage * TIES_PAGE_SIZE);

  const idCols = containerWidth > 0 && containerWidth < 560 ? 1 : 3;
  const tieCols = containerWidth > 0 && containerWidth < 520 ? 1 : 2;

  return (
    <div ref={rootRef} style={CHAR_GROUND_STYLE} data-testid="character-biography-tab" data-person-id={data.person_id}>
      <CharacterBioHeaderCards
        data={data}
        lang={lang}
        observerMode={observerMode}
        {...(ext.epitaph !== undefined ? { epitaphExt: ext.epitaph } : {})}
        {...(ext.trajectory !== undefined ? { trajectoryExt: ext.trajectory } : {})}
      />

      {/* Identity & Record Strip */}
      <section style={CHAR_INSET_STYLE}>
        <div style={CHAR_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/badge_biography_scroll.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
            {trChar(lang, "IDENTITY & RECORD", "THÂN THẾ & HỒ SƠ", "身世与档案")}
          </span>
        </div>
        <BrassDivider />
        <div style={{ display: "grid", gridTemplateColumns: `repeat(${idCols}, minmax(0, 1fr))`, gap: 6, fontSize: "var(--ttd-text-small)" }}>
          <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 2 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>{trChar(lang, "Name", "Đạo hiệu", "道号")}</span>
            <strong>{data.name}{data.nickname ? ` “${data.nickname.trim()}”` : ""}</strong>
          </div>
          <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 2 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>{trChar(lang, "Affiliation", "Môn phái", "所属宗门")}</span>
            <span>
              {data.sect_id !== null && /^s\d+$/i.test(data.sect_id) ? (
                <>
                  <EntityLink entityKey={data.sect_id} label={data.sect_name ?? data.sect_id} targetKind="sect" />
                  {data.sect_rank !== null && data.sect_rank !== "none" ? ` · ${formatSectRank(data.sect_rank, lang)}` : ""}
                </>
              ) : (
                trChar(lang, "Loose Cultivator", "Tán tu", "散修")
              )}
            </span>
          </div>
          <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 2 }}>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>{trChar(lang, "Purse · Power", "Linh thạch · Chiến lực", "灵石 · 战力")}</span>
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{formatLt(data.balance_lt)} · {ratingInfo.text}</strong>
          </div>
        </div>
      </section>

      {/* Memories Timeline (N/16) */}
      <section style={CHAR_INSET_STYLE} data-testid="character-memories-section">
        <div style={CHAR_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/symbols/sym_chronicle.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
            {trChar(lang, `MEMORIES TIMELINE (${memories.length}/16)`, `KÝ ỨC ĐỜI NGƯỜI (${memories.length}/16)`, `往事记忆（${memories.length}/16）`)}
          </span>
        </div>
        <BrassDivider />
        {memories.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
            {trChar(lang, "No formative memories recorded yet.", "Chưa có ký ức khắc cốt nào được ghi nhận.", "尚未铭刻重大往事。")}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
            {memories.map((mem, idx) => (
              <div key={idx} style={{ display: "flex", alignItems: "baseline", gap: 8, fontSize: "var(--ttd-text-xs)" }}>
                <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)", minWidth: 52, fontVariantNumeric: "tabular-nums" }}>Y{mem.year}</span>
                <span style={{ color: "var(--ttd-ink-dark)" }}>
                  <RichMarkupText markup={mem.text} />
                </span>
              </div>
            ))}
          </div>
        )}
      </section>

      {/* Lineage Tree with Dao Lineage Header Pill, 3-Mode Filter Pills & Collapse Toggle */}
      <section style={CHAR_INSET_STYLE} data-testid="character-lineage-section">
        <div style={CHAR_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ties/kin.png" alt="" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
            {trChar(lang, `LINEAGE & DISCIPLE TREE (${lineage.nodes.length})`, `GIA PHẢ & SƯ ĐỒ (${lineage.nodes.length})`, `家族与师门谱系（${lineage.nodes.length}）`)}
          </span>
          <button
            type="button"
            className="ttd-wood-btn"
            data-testid="btn-bio-lineage-toggle"
            onClick={() => setLineageExpanded((prev) => !prev)}
            style={{ minHeight: 32, fontSize: "var(--ttd-text-xs)", padding: "2px 8px" }}
          >
            {lineageExpanded ? trChar(lang, "Collapse", "Thu gọn", "收起") : trChar(lang, "Expand", "Mở rộng", "展开")}
          </button>
        </div>
        <BrassDivider />

        {daoLineage !== null && (
          <div
            data-testid="bio-dao-lineage-pill"
            style={{
              display: "flex",
              flexWrap: "wrap",
              alignItems: "center",
              gap: 6,
              padding: "4px 8px",
              borderRadius: 3,
              border: "1px solid var(--ttd-brass-bright)",
              backgroundColor: "var(--ttd-parchment-light)",
              fontSize: "var(--ttd-text-xs)",
              color: "var(--ttd-ink-gilt)",
              fontWeight: 600,
            }}
          >
            <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={13} height={13} />
            <span>
              {trChar(lang, "Dao Lineage:", "Đạo Mạch:", "道脉传承：")} <strong>{daoLineage.name}</strong> ·{" "}
              {trChar(lang, "Renown", "Danh vọng", "声望")} {daoLineage.renown ?? 0} ·{" "}
              +{daoLineage.cult_bonus_pct ?? 0}% {trChar(lang, "Cult", "Tu vi", "修")} / +{daoLineage.bt_bonus_pct ?? 0}% {trChar(lang, "Bt", "Đột phá", "突")}
            </span>
            {daoLineage.blessed && (
              <span style={{ padding: "1px 6px", borderRadius: 2, backgroundColor: "var(--ttd-tab-active-bg)", color: "var(--ttd-gold-tab)", fontWeight: 700 }}>
                {trChar(lang, "Blessed", "Hồng Phúc", "天佑")}
              </span>
            )}
          </div>
        )}

        {lineageExpanded && (
          <>
            <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }} data-testid="bio-lineage-filter-pills">
              {(
                [
                  ["all", trChar(lang, "All", "Tất cả", "全部")],
                  ["blood", trChar(lang, "Bloodline", "Huyết mạch", "血脉")],
                  ["su_mon", trChar(lang, "Master-Disciple", "Sư môn", "师门")],
                ] as const
              ).map(([fid, flbl]) => (
                <button
                  key={fid}
                  type="button"
                  aria-pressed={lineageFilter === fid}
                  className={`ttd-btn ttd-btn-compact ${lineageFilter === fid ? "ttd-btn-active" : ""}`}
                  data-testid={`bio-lineage-filter-${fid}`}
                  onClick={() => setLineageFilter(fid)}
                  style={{ minHeight: 32, fontSize: "var(--ttd-text-xs)" }}
                >
                  {flbl}
                </button>
              ))}
            </div>
            <LineageTreeCanvas
              nodes={lineage.nodes}
              edges={lineage.edges}
              locale={lang}
              height={250}
              nodeMinWidth={168}
              nodeMaxWidth={220}
              filterMode={lineageFilter}
              onFilterModeChange={setLineageFilter}
              hideFilterBar
              onSelectPerson={(personId) => navigateToWindow("character", personId)}
            />
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
              {trChar(
                lang,
                "Key: solid = bloodline · dashed = master-disciple · faded ring = fallen",
                "Chú giải: nét liền = huyết mạch · nét đứt = sư môn · viền mờ = đã quy tiên",
                "图例：实线 = 血脉 · 虚线 = 师门 · 淡环 = 已故",
              )}
            </div>
          </>
        )}
      </section>

      {/* Collapsible Paginated Ties */}
      <section style={CHAR_INSET_STYLE} data-testid="character-biography-ties-section">
        <details open={data.ties.length > 0 && data.ties.length <= 10}>
          <summary style={{ ...CHAR_SUBHEAD_STYLE, cursor: "pointer", listStyle: "none", paddingBottom: 2 }}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/ui/win_relationships.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
              {trChar(lang, "RELATIONSHIP TIES", "NHÂN DUYÊN", "人际羁绊")}
            </span>
            <span style={{ fontSize: "var(--ttd-text-compact)", fontFamily: "var(--ttd-font-body)", fontWeight: 600, color: "var(--ttd-ink-muted)", textTransform: "none", letterSpacing: 0 }}>
              {data.ties.length}
            </span>
          </summary>
          <div style={{ marginTop: 6, display: "flex", flexDirection: "column", gap: 6 }}>
            <BrassDivider />
            {data.ties.length === 0 ? (
              <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)" }}>
                {trChar(lang, "No recorded ties yet.", "Chưa có nhân duyên được ghi lại.", "尚无记录的人际羁绊。")}
              </div>
            ) : (
              <>
                <div style={{ display: "grid", gridTemplateColumns: `repeat(${tieCols}, minmax(0, 1fr))`, gap: 5 }}>
                  {tiesSlice.map((tie, idx) => (
                    <div
                      key={`${tie.target_id}-${tie.relation}-${idx}`}
                      tabIndex={0}
                      style={{ ...CHAR_TILE_STYLE, alignItems: "center", gap: 7, padding: "5px 7px", fontSize: "var(--ttd-text-small)" }}
                      {...createTooltipTriggerProps({
                        entityKey: tie.target_id,
                        inlineFallback: buildInlineTooltip(
                          tie.target_id,
                          tie.target_name,
                          `${humanizeSlug(tie.relation)} · ${trChar(lang, "Affinity", "Hảo cảm", "好感")}: ${formatNum(tie.score, 0)}`,
                        ),
                      })}
                    >
                      <span style={iconSocketStyle(24)}>
                        <img src={resolveTieIcon(tie.relation)} alt="" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
                      </span>
                      <div style={{ flex: 1, minWidth: 0 }}>
                        <EntityLink entityKey={tie.target_id} label={tie.target_name} targetKind="character" />
                        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                          {humanizeSlug(tie.relation)}
                        </div>
                      </div>
                      <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                        {formatNum(tie.score, 0)}
                      </span>
                    </div>
                  ))}
                </div>
                {totalTiesPages > 1 && (
                  <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }} data-testid="bio-ties-pagination">
                    <button type="button" className="ttd-wood-btn" style={{ minHeight: 32 }} disabled={curTiesPage <= 1} onClick={() => setTiesPage((p) => Math.max(1, p - 1))}>
                      {trChar(lang, "Prev", "Trước", "上一页")}
                    </button>
                    <span style={{ fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
                      {curTiesPage} / {totalTiesPages}
                    </span>
                    <button type="button" className="ttd-wood-btn" style={{ minHeight: 32 }} disabled={curTiesPage >= totalTiesPages} onClick={() => setTiesPage((p) => Math.min(totalTiesPages, p + 1))}>
                      {trChar(lang, "Next", "Sau", "下一页")}
                    </button>
                  </div>
                )}
              </>
            )}
          </div>
        </details>
      </section>

      {/* Searchable/Filterable Life Biography Chronicle */}
      <CharacterBioChronicleSection
        key={data.person_id}
        events={chronicleEvents}
        totalCount={data.biography_total ?? null}
        newEntriesCount={newEntriesCount}
        onAckNewEntries={() => setSeenEventCount(chronicleEvents.length)}
        lang={lang}
      />
    </div>
  );
}
