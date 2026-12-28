/**
 * `Biography` tab for the Character Window matching v1 `character_window.gd:9245-10288`:
 * - Real Fallen Epitaph Banner (`!alive`: lived years, peak realm, death year, cause, killer link, relics held).
 * - Unified Life Trajectory / Ambition / Prominence badge card + Observer `Locate` route CTA.
 * - Memories Timeline (`N/16`).
 * - Dao Lineage header pill (Renown, `+cult%`/`+bt%`, `Blessed`), 3-mode lineage filter pills
 *   (`All` / `Bloodline` / `Master-Disciple`), Collapse/Expand toggle, and 5-gen `LineageTreeCanvas`.
 * - Collapsible Paginated Ties (`Prev / Page X of Y / Next`).
 * - Searchable/filterable `<CharacterBioChronicleSection />` (7 chapter chips, `+N new`,
 *   `Caused by your hand` ripple badge, `Why?` cause links).
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`, zero static italic stubs.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { CharacterView, NewsView } from "@ttd/bridge-types";
import {
  EntityLink,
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
import { buildLineageGraph } from "./character_lineage.js";
import {
  getCachedPortraitManifest,
  loadPortraitManifest,
  type PortraitManifest,
} from "./portrait_resolver.js";
import {
  findStatTotal,
  formatCharRealm,
  formatCombatRating,
  iconSocketStyle,
  trChar,
} from "./character_helpers.js";
import {
  CHAR_GROUND_STYLE,
  CHAR_INSET_STYLE,
  CHAR_SUBHEAD_STYLE,
  CHAR_TILE_STYLE,
  charGaugeTroughStyle,
} from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";
import {
  CharacterBioChronicleSection,
  mapNewsRowsToBioEvents,
  type BioChronicleEvent,
} from "./CharacterBioChronicleSection.js";

export interface CharacterBiographyExtension {
  readonly epitaph?: {
    readonly death_year?: number | null;
    readonly death_cause?: string | null;
    readonly killer_id?: string | null;
    readonly killer_name?: string | null;
    readonly relics_held?: readonly { readonly item_id?: string; readonly name: string }[];
  };
  readonly trajectory?: {
    readonly prominence?: string | null;
    readonly milestone_label?: string | null;
    readonly milestone_progress?: number;
    readonly milestone_duration?: number;
    readonly goal_label?: string | null;
    readonly goal_desc?: string | null;
  };
  readonly memories?: readonly { readonly year: number; readonly season: number; readonly kind: string; readonly text: string }[];
  readonly dao_lineage?: {
    readonly name: string;
    readonly renown?: number;
    readonly cult_bonus_pct?: number;
    readonly bt_bonus_pct?: number;
    readonly blessed?: boolean;
  };
  readonly biography_events?: readonly BioChronicleEvent[];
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
  const [manifest, setManifest] = useState<PortraitManifest | null>(() => getCachedPortraitManifest());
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

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => { if (!cancelled && loaded !== null) setManifest(loaded); });
    return () => { cancelled = true; };
  }, [manifest]);

  const newsQuery = useWindowQuery<NewsView & { readonly kind: "news_feed" }>(
    `char_bio_news:${data.person_id}`,
    { kind: "news_feed", category: null, offset: 0, limit: 200 },
    true,
  );

  const ext = data as CharacterView & CharacterBiographyExtension;
  const lineage = useMemo(() => buildLineageGraph(data, lang, manifest), [data, lang, manifest]);
  const ratingInfo = formatCombatRating(data.combat_rating, lang, 1);

  const chronicleEvents = useMemo<readonly BioChronicleEvent[]>(() => {
    if (ext.biography_events && ext.biography_events.length > 0) return ext.biography_events;
    return mapNewsRowsToBioEvents(newsQuery.data?.rows ?? [], data.person_id, data.name);
  }, [data.name, data.person_id, ext.biography_events, newsQuery.data?.rows]);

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
    return chronicleEvents.slice(0, 16).map((ev) => ({ year: ev.year, season: ev.season, kind: ev.chapter, text: ev.text }));
  }, [chronicleEvents, ext.memories]);

  const prominenceLabel = (() => {
    if (ext.trajectory?.prominence) return ext.trajectory.prominence;
    if (data.realm_index >= 3 || (data.combat_rating ?? 0) >= 1500) return trChar(lang, "Continental Titan", "Cự Phách Đại Lục", "大陆巨擘");
    if (data.realm_index >= 1 || data.ties.length >= 4) return trChar(lang, "Rising Notable", "Danh Tu Đang Lên", "声名鹊起");
    return trChar(lang, "Local Cultivator", "Tu Sĩ Địa Phương", "一方修士");
  })();

  // Dao Lineage header pill (prefer explicit extension, then live top-level Rust fields)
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

  const epitaphYear = ext.epitaph?.death_year ?? data.epitaph_year ?? null;
  const epitaphCause = ext.epitaph?.death_cause ?? data.epitaph_cause ?? null;
  const epitaphKillerId = ext.epitaph?.killer_id ?? data.epitaph_killer_id ?? null;
  const epitaphKillerName = ext.epitaph?.killer_name ?? data.epitaph_killer_name ?? null;

  // Relics held for epitaph
  const epitaphRelics = ext.epitaph?.relics_held ??
    data.gear
      .filter((g) => g.item_name !== null && g.item_name.trim().length > 0)
      .map((g) => ({ item_id: g.item_id ?? undefined, name: g.item_name! }));

  // Paginated ties
  const totalTiesPages = Math.max(1, Math.ceil(data.ties.length / TIES_PAGE_SIZE));
  const curTiesPage = Math.max(1, Math.min(totalTiesPages, tiesPage));
  const tiesSlice = data.ties.slice((curTiesPage - 1) * TIES_PAGE_SIZE, curTiesPage * TIES_PAGE_SIZE);

  return (
    <div style={CHAR_GROUND_STYLE} data-testid="character-biography-tab" data-person-id={data.person_id}>
      {/* 1. Real Fallen Epitaph Banner when deceased */}
      {!data.alive && (
        <section
          data-testid="character-epitaph-section"
          style={{
            display: "flex",
            alignItems: "flex-start",
            gap: 10,
            padding: "9px 11px",
            borderRadius: 4,
            border: "2px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-lacquer-header)",
            color: "var(--ttd-gold-text)",
          }}
        >
          <img src="/assets/icons/ui/badge_memorial_tablet.png" alt="" width={28} height={28} style={{ objectFit: "contain", flexShrink: 0 }} />
          <div style={{ display: "flex", flexDirection: "column", gap: 4, flex: 1, minWidth: 0 }}>
            <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", fontWeight: 700, color: "var(--ttd-gold-tab)" }}>
              {data.name} · {trChar(lang, `Lived ${formatNum(data.age, 0)} Years`, `Hưởng thọ ${formatNum(data.age, 0)} năm`, `寿享 ${formatNum(data.age, 0)} 载`)} · {trChar(lang, "Peak:", "Đỉnh cao:", "生前巅峰：")} {formatCharRealm(data.realm_index, lang)}
              {epitaphYear !== null ? ` · Y${epitaphYear}` : ""}
            </div>
            <div style={{ display: "flex", flexWrap: "wrap", gap: "3px 12px", fontSize: "var(--ttd-text-xs)" }}>
              <span>
                {trChar(lang, "Cause:", "Nguyên nhân:", "陨因：")}{" "}
                <strong>
                  {epitaphCause
                    ? humanizeSlug(epitaphCause)
                    : data.age >= data.lifespan_max
                      ? trChar(lang, "Natural lifespan exhausted", "Thọ nguyên cạn kiệt", "寿元耗尽坐化")
                      : trChar(lang, "Fell on the Dao path", "Vẫn lạc trên đường tu tiên", "陨落仙途")}
                </strong>
              </span>
              {epitaphKillerId && (
                <span>
                  {trChar(lang, "Slain by:", "Bị sát hại bởi:", "斩于其手：")}{" "}
                  <EntityLink entityKey={epitaphKillerId} label={epitaphKillerName ?? epitaphKillerId} targetKind="character" />
                </span>
              )}
            </div>
            {epitaphRelics.length > 0 && (
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)" }}>
                {trChar(lang, "Relics Held:", "Di bảo lưu giữ:", "生前遗宝：")} {epitaphRelics.map((r) => r.name).join(", ")}
              </div>
            )}
          </div>
        </section>
      )}

      {/* 2. Life Trajectory / Ambition / Prominence Card */}
      {data.alive && (
        <section style={CHAR_INSET_STYLE} data-testid="character-life-trajectory-section">
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
              {trChar(lang, "LIFE TRAJECTORY & AMBITION", "QUỸ ĐẠO TU HÀNH & HOÀI BÃO", "生平轨迹与抱负")}
            </span>
            <span
              data-testid="bio-prominence-badge"
              style={{
                padding: "1px 7px",
                borderRadius: 3,
                border: "1px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-danger-mid-bg)",
                color: "var(--ttd-ink-gilt)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 700,
                textTransform: "none",
              }}
            >
              {prominenceLabel}
            </span>
          </div>
          <BrassDivider />
          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "space-between", gap: 8, fontSize: "var(--ttd-text-compact)" }}>
            <div style={{ display: "flex", flexDirection: "column", gap: 3, flex: 1, minWidth: 200 }}>
              <div>
                <strong>{trChar(lang, "Active Goal:", "Mục tiêu hiện tại:", "当前志向：")}</strong>{" "}
                {ext.trajectory?.goal_label ??
                  trChar(
                    lang,
                    `Advance in ${formatCharRealm(data.realm_index, lang)} (${data.location_name ?? "Wandering"})`,
                    `Tinh tiến tại cảnh giới ${formatCharRealm(data.realm_index, lang)} (${data.location_name ?? "Du phương"})`,
                    `精进${formatCharRealm(data.realm_index, lang)}修为（${data.location_name ?? "云游"}）`,
                  )}
              </div>
              {ext.trajectory?.milestone_label && (
                <div style={{ display: "flex", flexDirection: "column", gap: 2 }}>
                  <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {ext.trajectory.milestone_label} ({ext.trajectory.milestone_progress ?? 0}/{ext.trajectory.milestone_duration ?? 4} {trChar(lang, "seasons", "mùa", "季")})
                  </span>
                  <div style={charGaugeTroughStyle(6)}>
                    <div
                      style={{
                        width: `${Math.min(100, Math.round(((ext.trajectory.milestone_progress ?? 0) / Math.max(1, ext.trajectory.milestone_duration ?? 4)) * 100))}%`,
                        height: "100%",
                        backgroundColor: "var(--ttd-brass-bright)",
                      }}
                    />
                  </div>
                </div>
              )}
            </div>
            {(observerMode || !data.is_player) && data.location_id !== null && (
              <button
                type="button"
                className="ttd-wood-btn"
                data-testid="btn-bio-observer-locate"
                onClick={() => navigateToWindow("places", data.location_id ?? "")}
                style={{ fontSize: "var(--ttd-text-xs)" }}
              >
                <img src="/assets/icons/ui/win_places.png" alt="" width={13} height={13} />
                {trChar(lang, "Locate", "Định vị", "定位")}
              </button>
            )}
          </div>
        </section>
      )}

      {/* 3. Identity & Record Strip */}
      <section style={CHAR_INSET_STYLE}>
        <div style={CHAR_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/badge_biography_scroll.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
            {trChar(lang, "IDENTITY & RECORD", "THÂN THẾ & HỒ SƠ", "身世与档案")}
          </span>
        </div>
        <BrassDivider />
        <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 6, fontSize: "var(--ttd-text-small)" }}>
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

      {/* 4. Memories Timeline (N/16) */}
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
                <span style={{ color: "var(--ttd-ink-dark)" }}>{mem.text}</span>
              </div>
            ))}
          </div>
        )}
      </section>

      {/* 5. Lineage Tree with Dao Lineage Header Pill, 3-Mode Filter Pills & Collapse Toggle */}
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
            style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 8px" }}
          >
            {lineageExpanded
              ? trChar(lang, "Collapse", "Thu gọn", "收起")
              : trChar(lang, "Expand", "Mở rộng", "展开")}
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
                  style={{ fontSize: "var(--ttd-text-xs)" }}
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

      {/* 6. Collapsible Paginated Ties */}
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
                <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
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
                    <button type="button" className="ttd-wood-btn" disabled={curTiesPage <= 1} onClick={() => setTiesPage((p) => Math.max(1, p - 1))}>
                      {trChar(lang, "Prev", "Trước", "上一页")}
                    </button>
                    <span style={{ fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
                      {curTiesPage} / {totalTiesPages}
                    </span>
                    <button type="button" className="ttd-wood-btn" disabled={curTiesPage >= totalTiesPages} onClick={() => setTiesPage((p) => Math.min(totalTiesPages, p + 1))}>
                      {trChar(lang, "Next", "Sau", "下一页")}
                    </button>
                  </div>
                )}
              </>
            )}
          </div>
        </details>
      </section>

      {/* 7. Searchable/Filterable Life Biography Chronicle */}
      <CharacterBioChronicleSection events={chronicleEvents} newEntriesCount={newEntriesCount} onAckNewEntries={() => setSeenEventCount(chronicleEvents.length)} lang={lang} />
    </div>
  );
}
