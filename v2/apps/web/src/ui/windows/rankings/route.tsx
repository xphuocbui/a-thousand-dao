/**
 * Auto-registered `rankings` panel backed by live `ViewReq::Rankings`.
 *
 * Fixes RC08-P1-42 (server pagination >500, ladder-specific rank/medals on re-sorted tabs,
 * removes 6-sect cap on `sectSummary`, localized unbacked tab notices), RC08-P1-45 (canonical
 * `Deity` label), RC08-P1-47 (hotkey `"k"`), RC08-P2-04 (`zh_CN`), RC08-P3-09 (ARIA
 * `tablist`/`tab` + removed redundant tooltip portal), and RC08-P3-10 (real age when present).
 */

import { useEffect, useMemo, useState } from "react";
import type { RankingRowDto, RankingsView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { loadPortraitManifest } from "../character/portrait_resolver.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  VirtualList,
  formatNum,
  formatRealm,
  formatUserCommandError,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";
import {
  PANEL_SECTION_STYLE,
  PANEL_TAB_ACTIVE_STYLE,
  PANEL_TAB_STYLE,
} from "../../components/panel_styles.js";

export const route: WindowRouteMeta = {
  kind: "rankings",
  surface: "panel",
  hotkey: "k",
  titleKey: "ui.rankings.title",
};

const PAGE_LIMIT = 500;
type LadderTabId = "power" | "sects" | "wealth" | "renown" | "talents" | "beasts";

const LADDER_TABS: ReadonlyArray<{
  readonly id: LadderTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly iconUrl: string;
}> = [
  { id: "power", en: "Combat Power", vi: "Chiến lực", zh: "战力", iconUrl: "/assets/icons/ui/medallion_realm_power.png" },
  { id: "sects", en: "Great Sects", vi: "Tông môn", zh: "宗门", iconUrl: "/assets/icons/ui/medallion_sect_politics.png" },
  { id: "wealth", en: "Wealth", vi: "Tài phú", zh: "财富", iconUrl: "/assets/icons/ui/medallion_prosperity.png" },
  { id: "renown", en: "Renown", vi: "Danh vọng", zh: "声望", iconUrl: "/assets/icons/hud/res_renown.png" },
  { id: "talents", en: "Dao Talents", vi: "Thiên tài", zh: "天骄", iconUrl: "/assets/icons/ui/badge_star_dao.png" },
  { id: "beasts", en: "Beasts", vi: "Linh thú", zh: "灵兽", iconUrl: "/assets/icons/ui/win_beasts.png" },
];

const REALM_FILTERS: ReadonlyArray<{ readonly id: number | null; readonly en: string; readonly vi: string; readonly zh: string }> = [
  { id: null, en: "All", vi: "Tất cả", zh: "全部" },
  { id: 0, en: "Qi", vi: "Luyện Khí", zh: "炼气" },
  { id: 1, en: "Found.", vi: "Trúc Cơ", zh: "筑基" },
  { id: 2, en: "Core", vi: "Kết Đan", zh: "结丹" },
  { id: 3, en: "Soul", vi: "Nguyên Anh", zh: "元婴" },
  { id: 4, en: "Deity", vi: "Hóa Thần", zh: "化神" },
];

function rankMedalUrl(rank: number): string | null {
  if (rank === 1) return "/assets/icons/ui/medal_rank_1_gold.png";
  if (rank === 2) return "/assets/icons/ui/medal_rank_2_silver.png";
  if (rank === 3) return "/assets/icons/ui/medal_rank_3_bronze.png";
  return null;
}

/**
 * Computes displayed rank and podium medal eligibility (`RC8C-P2-10`):
 * - On `"power"`, always preserves real `rowRank` even when filtered.
 * - Suppresses `#1/#2/#3` medals when filtered or on alphabetical `"sects"` views.
 */
export function computeRankingRowPresentation(params: {
  readonly ladderTab: LadderTabId;
  readonly searchFold: string;
  readonly offset: number;
  readonly idx: number;
  readonly rowRank: number;
}): { readonly displayRank: number; readonly showMedal: boolean; readonly showOriginalRank: boolean } {
  const isFiltered = params.searchFold.length > 0;
  const isResorted = params.ladderTab !== "power";
  const displayRank = isResorted ? params.offset + params.idx + 1 : params.rowRank;
  const showMedal = !isFiltered && params.ladderTab !== "sects" && displayRank <= 3;
  const showOriginalRank = isResorted && displayRank !== params.rowRank;
  return { displayRank, showMedal, showOriginalRank };
}

function RankingsPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedSubject = useResolvedSubject("rankings", subject);
  const [ladderTab, setLadderTab] = useState<LadderTabId>("power");
  const [realmFilter, setRealmFilter] = useState<number | null>(null);
  const [searchFold, setSearchFold] = useState("");
  const [offset, setOffset] = useState(0);
  const [, setManifestReady] = useState(0);

  useEffect(() => {
    void loadPortraitManifest().then(() => setManifestReady((v) => v + 1));
  }, []);

  const query = useWindowQuery<RankingsView & { readonly kind: "rankings" }>(
    `rankings:${realmFilter === null ? "all" : realmFilter}:${offset}`,
    {
      kind: "rankings",
      realm_filter: realmFilter,
      offset,
      limit: PAGE_LIMIT,
    },
  );

  const data = query.data;
  useEffect(() => {
    if (data !== null && offset > 0 && offset >= data.total) {
      const clamped = data.total <= 0 ? 0 : Math.floor((data.total - 1) / PAGE_LIMIT) * PAGE_LIMIT;
      setOffset(clamped);
    }
  }, [data, offset]);

  const activeTabSpec = LADDER_TABS.find((t) => t.id === ladderTab) ?? LADDER_TABS[0] ?? {
    id: "power" as const,
    en: "Combat Power",
    vi: "Chiến lực",
    zh: "战力",
    iconUrl: "/assets/icons/ui/medallion_realm_power.png",
  };
  const isUnbackedLadder = ladderTab === "wealth" || ladderTab === "renown" || ladderTab === "beasts";

  const displayRows = useMemo(() => {
    if (data === null || isUnbackedLadder) return [] as readonly RankingRowDto[];
    const rows = data.rows;
    const base = searchFold.length === 0
      ? rows
      : rows.filter(
          (r) =>
            fold(r.name).includes(searchFold) ||
            fold(r.sect_name ?? "").includes(searchFold) ||
            fold(r.person_id).includes(searchFold),
        );
    if (ladderTab === "sects") {
      return [...base].sort((a, b) => (a.sect_name ?? "zzz").localeCompare(b.sect_name ?? "zzz") || b.rating - a.rating);
    }
    if (ladderTab === "talents") {
      return [...base].sort((a, b) => b.realm_index - a.realm_index || b.level - a.level || b.rating - a.rating);
    }
    return base;
  }, [data, isUnbackedLadder, ladderTab, searchFold]);

  const sectSummary = useMemo(() => {
    if (data === null) return [];
    const map = new Map<string, { id: string; name: string; count: number; totalRating: number }>();
    for (const r of data.rows) {
      if (r.sect_id === null) continue;
      const cur = map.get(r.sect_id) ?? { id: r.sect_id, name: r.sect_name ?? r.sect_id, count: 0, totalRating: 0 };
      cur.count += 1;
      cur.totalRating += r.rating;
      map.set(r.sect_id, cur);
    }
    return [...map.values()].sort((a, b) => b.totalRating - a.totalRating);
  }, [data]);

  const renderRow = (row: RankingRowDto, idx: number) => {
    const { displayRank, showMedal, showOriginalRank } = computeRankingRowPresentation({
      ladderTab,
      searchFold,
      offset,
      idx,
      rowRank: row.rank,
    });
    const medal = showMedal ? rankMedalUrl(displayRank) : null;
    const portrait = resolvePortraitUrl({
      person_id: row.person_id,
      name: row.name,
      age: row.age ?? 30,
      realm_index: row.realm_index,
      sect_id: row.sect_id,
      sect_name: row.sect_name,
    });
    const delta = row.prev_rating !== null ? row.rating - row.prev_rating : 0;
    const isSubjectMatch = resolvedSubject.length > 0 && row.person_id === resolvedSubject;

    return (
      <button
        type="button"
        data-testid={`ranking-row-${row.person_id}`}
        data-rank={displayRank}
        data-highlighted={isSubjectMatch ? "true" : "false"}
        onClick={() => {
          playUiCue("button_click");
          navigateToWindow("character", row.person_id);
        }}
        style={{
          width: "100%",
          height: 48,
          display: "flex",
          alignItems: "center",
          gap: 8,
          padding: "4px 8px",
          border: isSubjectMatch ? "1.5px solid var(--ttd-brass-bright)" : "none",
          borderBottom: isSubjectMatch ? "1.5px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
          backgroundColor: isSubjectMatch
            ? "var(--ttd-parchment-recess)"
            : showMedal
              ? "var(--ttd-parchment-light)"
              : "transparent",
          color: "var(--ttd-ink-dark)",
          fontFamily: "var(--ttd-font-body)",
          fontSize: "var(--ttd-text-compact)",
          fontVariantNumeric: "tabular-nums",
          cursor: "pointer",
          textAlign: "left",
        }}
      >
        <span style={{ width: 30, display: "inline-flex", alignItems: "center", justifyContent: "center", fontWeight: 700, color: "var(--ttd-ink-gilt)", flexShrink: 0 }}>
          {medal !== null ? (
            <img src={medal} alt={`#${displayRank}`} width={22} height={22} style={{ objectFit: "contain" }} />
          ) : (
            `#${displayRank}`
          )}
        </span>

        <span
          style={{
            width: 34,
            height: 34,
            borderRadius: "50%",
            overflow: "hidden",
            flexShrink: 0,
            border: "1.5px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-lacquer-deep)",
          }}
        >
          <img
            src={portrait}
            alt={row.name}
            width={34}
            height={34}
            style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
          />
        </span>

        <span style={{ flex: 1, minWidth: 0 }}>
          <span style={{ display: "flex", alignItems: "center", gap: 5, overflow: "hidden", whiteSpace: "nowrap" }}>
            <strong style={{ color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis" }}>{row.name}</strong>
            {showOriginalRank && (
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                (#{row.rank})
              </span>
            )}
          </span>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            <img src="/assets/icons/ui/badge_cat_realm.png" alt="" aria-hidden="true" width={11} height={11} style={{ objectFit: "contain" }} />
            {formatRealm(row.realm_index, lang)} · Lv.{row.level}
            {row.sect_name !== null && (
              <>
                {" · "}
                <img src="/assets/icons/hud/res_sect.png" alt="" aria-hidden="true" width={11} height={11} style={{ objectFit: "contain" }} />
                {row.sect_name}
              </>
            )}
          </span>
        </span>

        <span style={{ textAlign: "right", flexShrink: 0 }}>
          <strong style={{ display: "block", color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>
            {formatNum(row.rating, 0)}
          </strong>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: delta > 0 ? "var(--ttd-jade)" : delta < 0 ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-muted)" }}>
            {delta > 0
              ? `+${formatNum(delta, 0)}`
              : delta < 0
                ? formatNum(delta, 0)
                : row.prev_rating !== null
                  ? "±0"
                  : `${row.matches} ${uiText(lang, "m", "trận", "场")}`}
          </span>
        </span>
      </button>
    );
  };

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-rankings">
      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 38, height: 38, flexShrink: 0 }}>
          <img src="/assets/icons/ui/win_rankings.png" alt="" aria-hidden="true" width={24} height={24} style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 600, color: "var(--ttd-gold-text)" }}>
            {uiText(lang, "Heavenly Rankings", "Thiên Địa Bảng", "天地榜")}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {uiText(lang, "Season T-1 ratings across the realm", "Bảng xếp hạng chiến lực toàn châu lục", "天下修士上季战力榜单")}
          </div>
        </div>
        {data !== null && (
          <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" }}>
            S{data.ratings_season} · {data.total}
          </span>
        )}
      </header>

      <section style={PANEL_SECTION_STYLE}>
        <div role="tablist" aria-label={uiText(lang, "Ranking ladders", "Các bảng xếp hạng", "榜单分页")} style={FILTER_ROW_STYLE}>
          {LADDER_TABS.map((t) => (
            <button
              key={t.id}
              type="button"
              role="tab"
              aria-selected={ladderTab === t.id}
              style={ladderTab === t.id ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid={`rankings-tab-${t.id}`}
              onClick={() => {
                setLadderTab(t.id);
                playUiCue("tab_switch");
              }}
            >
              <img src={t.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, t.en, t.vi, t.zh)}
            </button>
          ))}
        </div>

        <UncontrolledTextInput
          id="rankings-search-input"
          className="ttd-input"
          type="search"
          ariaLabel={uiText(lang, "Search rankings", "Tìm kiếm trên bảng", "搜索榜单")}
          placeholder={uiText(lang, "Filter name, ID, or sect...", "Lọc tên, mã, hoặc tông môn...", "筛选姓名、编号或宗门...")}
          debounceMs={80}
          onDebouncedChange={(_raw, folded) => setSearchFold(folded)}
        />

        <div style={FILTER_ROW_STYLE}>
          {REALM_FILTERS.map((rf) => (
            <button
              key={rf.id === null ? "all" : `r-${rf.id}`}
              type="button"
              className={`ttd-btn ttd-btn-compact ${realmFilter === rf.id ? "ttd-btn-active" : ""}`}
              data-testid={`rankings-realm-${rf.id === null ? "all" : rf.id}`}
              onClick={() => {
                setRealmFilter(rf.id);
                setOffset(0);
                playUiCue("tab_switch");
              }}
            >
              {uiText(lang, rf.en, rf.vi, rf.zh)}
            </button>
          ))}
        </div>
        <span style={SUBTLE_LABEL_STYLE}>
          {uiText(lang, "Click any row to inspect character", "Nhấp vào một dòng để xem nhân vật", "点击条目查看人物详情")}
        </span>
      </section>

      {data !== null && !isUnbackedLadder && (ladderTab === "sects" || ladderTab === "talents") && data.total > PAGE_LIMIT && (
        <div style={NOTICE_STYLE} role="status" data-testid="rankings-sample-caveat">
          {uiText(
            lang,
            `Page sample (${data.rows.length} / ${data.total}): re-sorting and sect totals reflect only the currently loaded page.`,
            `Mẫu trang (${data.rows.length} / ${data.total}): sắp xếp lại và tổng tông môn chỉ tính trên trang hiện tại.`,
            `分页样本（${data.rows.length} / ${data.total}）：重排与宗门汇总仅基于当前已载入页。`,
          )}
        </div>
      )}

      {ladderTab === "sects" && sectSummary.length > 0 && (
        <section style={PANEL_SECTION_STYLE}>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
            {sectSummary.map((s, idx) => (
              <button
                key={s.id}
                type="button"
                className="ttd-btn ttd-btn-compact"
                style={{ justifyContent: "space-between", display: "flex", textAlign: "left" }}
                onClick={() => navigateToWindow("sect", s.id)}
              >
                <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  #{idx + 1} {s.name}
                </span>
                <span style={{ color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                  {formatNum(s.totalRating, 0)}
                </span>
              </button>
            ))}
          </div>
        </section>
      )}

      {data !== null && !isUnbackedLadder && (offset > 0 || offset + PAGE_LIMIT < data.total) && (
        <div style={{ display: "flex", alignItems: "center", justifyContent: "center", gap: 8 }}>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={offset === 0}
            data-testid="btn-rankings-prev-page"
            onClick={() => setOffset((o) => Math.max(0, o - PAGE_LIMIT))}
          >
            {uiText(lang, "‹ Prev", "‹ Trước", "‹ 上一页")}
          </button>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
            {offset + 1}–{Math.min(offset + data.rows.length, data.total)} / {data.total}
          </span>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            disabled={offset + PAGE_LIMIT >= data.total}
            data-testid="btn-rankings-next-page"
            onClick={() => setOffset((o) => o + PAGE_LIMIT)}
          >
            {uiText(lang, "Next ›", "Tiếp ›", "下一页 ›")}
          </button>
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading live rankings...", "Đang tải bảng xếp hạng...", "正在载入榜单...")}</div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {data !== null && isUnbackedLadder && (
        <div style={NOTICE_STYLE} role="status" data-testid="rankings-unbacked-notice">
          {uiText(
            lang,
            `The current host RankingsView provides combat rating, realm/level, and match counts only — dedicated ${activeTabSpec.en} metrics are not yet exposed.`,
            `Máy chủ RankingsView hiện chỉ trả chiến lực, cảnh giới/cấp và số trận — chưa có dữ liệu ${activeTabSpec.vi} chuyên biệt.`,
            `当前榜单接口仅提供战力、境界/等级与战绩，尚未开放${activeTabSpec.zh}专项排行。`,
          )}
        </div>
      )}

      {data !== null && !isUnbackedLadder && (
        <div style={{ border: "1px solid var(--ttd-parchment-border)", borderRadius: 4, backgroundColor: "var(--ttd-parchment-card)", overflow: "hidden" }}>
          <VirtualList
            items={displayRows}
            estimateSize={48}
            height={440}
            getItemKey={(row) => row.person_id}
            renderItem={(row, idx) => renderRow(row, idx)}
            testId="rankings-virtual-list"
            ariaLabel={uiText(lang, "Combat rankings ladder", "Bảng xếp hạng chiến lực", "战力排行榜")}
            emptyState={uiText(lang, "No ranked cultivators match filter.", "Không có tu sĩ phù hợp.", "无符合条件的修士。")}
          />
        </div>
      )}
    </div>
  );
}

export default RankingsPanel;
