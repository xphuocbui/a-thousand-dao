/**
 * Auto-registered `rankings` panel backed by live `ViewReq::Rankings`.
 *
 * Song-Ming warm-parchment leaderboard with painted rank medals (`medal_rank_1..3`),
 * live portraits (`resolvePortraitUrl`), realm medallions, category tabs (Combat,
 * Great Sects, Wealth, Renown, Dao Talents, Beasts), search filter, and click-to-inspect.
 */

import { useEffect, useMemo, useState } from "react";
import type { RankingRowDto, RankingsView } from "@ttd/bridge-types";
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
  WindowTooltipPortal,
  formatNum,
  formatRealm,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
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
  hotkey: "r",
  titleKey: "ui.rankings.title",
};

type LadderTabId = "power" | "sects" | "wealth" | "renown" | "talents" | "beasts";

const LADDER_TABS: ReadonlyArray<{
  readonly id: LadderTabId;
  readonly en: string;
  readonly vi: string;
  readonly iconUrl: string;
}> = [
  { id: "power", en: "Combat Power", vi: "Chiến lực", iconUrl: "/assets/icons/ui/medallion_realm_power.png" },
  { id: "sects", en: "Great Sects", vi: "Tông môn", iconUrl: "/assets/icons/ui/medallion_sect_politics.png" },
  { id: "wealth", en: "Wealth", vi: "Tài phú", iconUrl: "/assets/icons/ui/medallion_prosperity.png" },
  { id: "renown", en: "Renown", vi: "Danh vọng", iconUrl: "/assets/icons/hud/res_renown.png" },
  { id: "talents", en: "Dao Talents", vi: "Thiên tài", iconUrl: "/assets/icons/ui/badge_star_dao.png" },
  { id: "beasts", en: "Beasts", vi: "Linh thú", iconUrl: "/assets/icons/ui/win_beasts.png" },
];

const REALM_FILTERS: ReadonlyArray<{ readonly id: number | null; readonly en: string; readonly vi: string }> = [
  { id: null, en: "All", vi: "Tất cả" },
  { id: 0, en: "Qi", vi: "Luyện Khí" },
  { id: 1, en: "Found.", vi: "Trúc Cơ" },
  { id: 2, en: "Core", vi: "Kết Đan" },
  { id: 3, en: "Soul", vi: "Nguyên Anh" },
  { id: 4, en: "Sever", vi: "Hóa Thần" },
];

function rankMedalUrl(rank: number): string | null {
  if (rank === 1) return "/assets/icons/ui/medal_rank_1_gold.png";
  if (rank === 2) return "/assets/icons/ui/medal_rank_2_silver.png";
  if (rank === 3) return "/assets/icons/ui/medal_rank_3_bronze.png";
  return null;
}

function RankingsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [ladderTab, setLadderTab] = useState<LadderTabId>("power");
  const [realmFilter, setRealmFilter] = useState<number | null>(null);
  const [searchFold, setSearchFold] = useState("");
  const [, setManifestReady] = useState(0);

  useEffect(() => {
    void loadPortraitManifest().then(() => setManifestReady((v) => v + 1));
  }, []);

  const query = useWindowQuery<RankingsView & { readonly kind: "rankings" }>(
    `rankings:${realmFilter === null ? "all" : realmFilter}`,
    {
      kind: "rankings",
      realm_filter: realmFilter,
      offset: 0,
      limit: 500,
    },
  );

  const data = query.data;

  const isUnbackedLadder = ladderTab === "wealth" || ladderTab === "renown" || ladderTab === "beasts";

  const displayRows = useMemo(() => {
    if (data === null || isUnbackedLadder) return [];
    const base = searchFold.length === 0
      ? data.rows
      : data.rows.filter(
          (r) =>
            r.name.toLowerCase().includes(searchFold) ||
            (r.sect_name ?? "").toLowerCase().includes(searchFold) ||
            r.person_id.toLowerCase().includes(searchFold),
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
    return [...map.values()].sort((a, b) => b.totalRating - a.totalRating).slice(0, 12);
  }, [data]);

  const renderRow = (row: RankingRowDto) => {
    const medal = rankMedalUrl(row.rank);
    const portrait = resolvePortraitUrl({
      person_id: row.person_id,
      name: row.name,
      age: 30 + row.realm_index * 40,
      realm_index: row.realm_index,
      sect_id: row.sect_id,
      sect_name: row.sect_name,
    });
    const delta = row.prev_rating !== null ? row.rating - row.prev_rating : 0;

    return (
      <button
        type="button"
        data-testid={`ranking-row-${row.person_id}`}
        data-rank={row.rank}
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
          border: "none",
          borderBottom: "1px solid var(--ttd-parchment-border)",
          backgroundColor: row.rank <= 3 ? "var(--ttd-parchment-light)" : "transparent",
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
            <img src={medal} alt={`#${row.rank}`} width={22} height={22} style={{ objectFit: "contain" }} />
          ) : (
            `#${row.rank}`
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
            style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
          />
        </span>

        <span style={{ flex: 1, minWidth: 0 }}>
          <span style={{ display: "block", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
            <strong style={{ color: "var(--ttd-ink-dark)" }}>{row.name}</strong>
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
            {delta > 0 ? `+${formatNum(delta, 0)}` : delta < 0 ? formatNum(delta, 0) : `${row.matches}m`}
          </span>
        </span>
      </button>
    );
  };

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-rankings">
      <WindowTooltipPortal />

      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 38, height: 38, flexShrink: 0 }}>
          <img src="/assets/icons/ui/win_rankings.png" alt="" aria-hidden="true" width={24} height={24} style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 600, color: "var(--ttd-gold-text)" }}>
            {uiText(lang, "Heavenly Rankings", "Thiên Địa Bảng")}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {uiText(lang, "Season T-1 ratings across the realm", "Bảng xếp hạng chiến lực toàn châu lục")}
          </div>
        </div>
        {data !== null && (
          <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-deep)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" }}>
            S{data.ratings_season} · {data.total}
          </span>
        )}
      </header>

      <section style={PANEL_SECTION_STYLE}>
        <div style={FILTER_ROW_STYLE}>
          {LADDER_TABS.map((t) => (
            <button
              key={t.id}
              type="button"
              style={ladderTab === t.id ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid={`rankings-tab-${t.id}`}
              onClick={() => {
                setLadderTab(t.id);
                playUiCue("tab_switch");
              }}
            >
              <img src={t.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {uiText(lang, t.en, t.vi)}
            </button>
          ))}
        </div>

        <UncontrolledTextInput
          id="rankings-search-input"
          className="ttd-input"
          type="search"
          ariaLabel={uiText(lang, "Search rankings", "Tìm kiếm trên bảng")}
          placeholder={uiText(lang, "Filter name, ID, or sect...", "Lọc tên, mã, hoặc tông môn...")}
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
                playUiCue("tab_switch");
              }}
            >
              {uiText(lang, rf.en, rf.vi)}
            </button>
          ))}
        </div>
        <span style={SUBTLE_LABEL_STYLE}>
          {uiText(lang, "Click any row to inspect character", "Nhấp vào một dòng để xem nhân vật")}
        </span>
      </section>

      {ladderTab === "sects" && sectSummary.length > 0 && (
        <section style={PANEL_SECTION_STYLE}>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
            {sectSummary.slice(0, 6).map((s, idx) => (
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

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading live rankings...", "Đang tải bảng xếp hạng...")}</div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>
      )}

      {data !== null && isUnbackedLadder && (
        <div style={NOTICE_STYLE} role="status" data-testid="rankings-unbacked-notice">
          {uiText(
            lang,
            `The current host RankingsView provides combat rating, realm/level, and match counts only — dedicated ${ladderTab} metrics are not yet exposed (zero fabricated sorts).`,
            `Máy chủ RankingsView hiện chỉ trả chiến lực, cảnh giới/cấp và số trận — chưa có dữ liệu ${ladderTab} chuyên biệt.`,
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
            renderItem={(row) => renderRow(row)}
            testId="rankings-virtual-list"
            ariaLabel={uiText(lang, "Combat rankings ladder", "Bảng xếp hạng chiến lực")}
            emptyState={uiText(lang, "No ranked cultivators match filter.", "Không có tu sĩ phù hợp.")}
          />
        </div>
      )}
    </div>
  );
}

export default RankingsPanel;
