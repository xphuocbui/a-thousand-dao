/**
 * Full v1 `Ripples` tab for `GodModeDrawer.tsx` (CRITICAL #3, `god_mode_drawer.gd:7638-7850`).
 *
 * Renders:
 * - `RipplesSearchInput` + category filter (`All`, `Sculpt`, `Weave`, `World`, `Forge`, `Seeds`)
 * - Paginated decree cards with medallion icon, timestamp + op label, full summary,
 *   clickable target/place/sect jump buttons
 * - Expandable `"What Happened Since (n)"` downstream ripple rows matched against live headlines
 */

import { useMemo, useState } from "react";
import type { GodModeStateView, ObserverDashboardView } from "@ttd/bridge-types";
import { fold } from "../../l10n/text_norm.js";
import {
  formatSeason,
  navigateToWindow,
  uiText,
  useWindowQuery,
  type UiLang,
} from "../components/index.js";
import { UncontrolledTextInput } from "../input/index.js";
import { localizeStorySeedDecree } from "./god_mode_catalog.js";
import {
  useGodSessionSnapshot,
  type GodInterventionLogEntry,
} from "./god_mode_state_store.js";

const DECREES_PER_PAGE = 6;

type RippleFilterCat = "all" | GodInterventionLogEntry["category"];

export interface GodModeRipplesTabProps {
  readonly lang: UiLang;
  readonly data: GodModeStateView | null;
  readonly onOpenPlace?: (placeId: string) => void;
}

export function GodModeRipplesTab({ lang, data, onOpenPlace }: GodModeRipplesTabProps) {
  const godSession = useGodSessionSnapshot();
  const [search, setSearch] = useState("");
  const [filterCat, setFilterCat] = useState<RippleFilterCat>("all");
  const [page, setPage] = useState(0);
  const [expandedIds, setExpandedIds] = useState<ReadonlySet<string>>(() => new Set());

  const obsQuery = useWindowQuery<ObserverDashboardView & { readonly kind: "observer_dashboard" }>(
    "god_ripples_obs",
    { kind: "observer_dashboard" },
  );

  // Merge Rust's authoritative `ripple_log` with session interventions and latest DTO decree.
  const allEntries = useMemo<readonly GodInterventionLogEntry[]>(() => {
    const inferRippleCat = (op: string): GodInterventionLogEntry["category"] => {
      if (op.startsWith("seed:") || op.includes("seed")) return "seeds";
      if (/(cultivator|relic|found_sect|shatter_sect|bloodline)/.test(op)) return "forge";
      if (/(tie|romance|feud|fate|marry|rival)/.test(op)) return "weave";
      if (/(realm|stone|vitality|trait|dao|mastery|item|relocate)/.test(op)) return "sculpt";
      return "world";
    };
    const serverRipples: GodInterventionLogEntry[] = (obsQuery.data?.ripple_log ?? []).map((r, idx) => ({
      id: r.id || `srv-ripple-${idx}`,
      year: r.year,
      season: r.season,
      op: r.op,
      category: inferRippleCat(r.op),
      opLabel: localizeStorySeedDecree(r.op, lang) ?? r.op.replace(/_/g, " "),
      summary: r.summary,
      ...(r.target_id ? { targetId: r.target_id } : {}),
      ...(r.secondary_id ? { secondaryId: r.secondary_id } : {}),
      ...(r.place_id ? { placeId: r.place_id } : {}),
      ...(r.sect_id ? { sectId: r.sect_id } : {}),
      icon: "/assets/icons/ui/medallion_divine_decree.png",
    }));
    if (serverRipples.length > 0 || godSession.interventions.length > 0) {
      const seen = new Set<string>();
      const merged: GodInterventionLogEntry[] = [];
      for (const entry of [...godSession.interventions, ...serverRipples]) {
        const key = `${entry.op}:${entry.year}:${entry.season}:${entry.targetId ?? ""}:${entry.summary}`;
        if (seen.has(key)) continue;
        seen.add(key);
        merged.push(entry);
      }
      return merged;
    }
    const dtoDecree = localizeStorySeedDecree(data?.checkpoint_decree ?? data?.last_op_summary ?? null, lang);
    if (dtoDecree === null) return [];
    return [
      {
        id: "dto-latest-decree",
        year: data?.checkpoint_year ?? obsQuery.data?.year ?? 1200,
        season: obsQuery.data?.season ?? 0,
        op: "divine_decree",
        category: "world",
        opLabel: uiText(lang, "Divine Decree", "Sắc Lệnh Thiên Đạo", "天道敕令"),
        summary: dtoDecree,
        icon: "/assets/icons/ui/medallion_divine_decree.png",
      },
    ];
  }, [data?.checkpoint_decree, data?.checkpoint_year, data?.last_op_summary, godSession.interventions, lang, obsQuery.data?.ripple_log, obsQuery.data?.season, obsQuery.data?.year]);

  const queryFolded = fold(search);
  const filtered = useMemo(() => {
    return allEntries.filter((e) => {
      if (filterCat !== "all" && e.category !== filterCat) return false;
      if (queryFolded.length === 0) return true;
      return fold(`${e.opLabel} ${e.summary} ${e.targetId ?? ""} ${e.placeId ?? ""} ${e.sectId ?? ""}`).includes(queryFolded);
    });
  }, [allEntries, filterCat, queryFolded]);

  const totalPages = Math.max(1, Math.ceil(filtered.length / DECREES_PER_PAGE));
  const safePage = Math.min(page, totalPages - 1);
  const pageEntries = filtered.slice(safePage * DECREES_PER_PAGE, (safePage + 1) * DECREES_PER_PAGE);

  const headlines = obsQuery.data?.recent_headlines ?? [];

  const findDownstreamRipples = (entry: GodInterventionLogEntry): readonly string[] => {
    const tokens = [entry.targetId, entry.secondaryId, entry.placeId, entry.sectId]
      .filter((t): t is string => Boolean(t && t.trim().length > 0))
      .map((t) => t.trim().toLowerCase());
    if (tokens.length === 0) return headlines.slice(0, 2);
    return headlines.filter((line) => {
      const low = line.toLowerCase();
      return tokens.some((tok) => low.includes(tok));
    });
  };

  const toggleExpand = (id: string): void => {
    setExpandedIds((prev) => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 7 }} data-testid="god-ripples-tab">
      {/* Search + Category Filter */}
      <div style={{ display: "flex", gap: 4 }}>
        <UncontrolledTextInput
          type="search"
          syncValue={search}
          onRawInput={(raw) => { setSearch(raw); setPage(0); }}
          data-testid="god-ripples-search"
          placeholder={uiText(lang, "Search decrees or entities...", "Tìm sắc lệnh hoặc thực thể...", "搜索敕令或对象...")}
          style={{
            flex: 1,
            height: 26,
            padding: "2px 7px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-lacquer-header)",
            color: "var(--ttd-gold-text)",
            fontSize: "var(--ttd-text-xs)",
          }}
        />
        <select
          aria-label={uiText(lang, "Filter ripple category", "Lọc loại sắc lệnh", "筛选敕令类别")}
          data-testid="god-ripples-filter"
          value={filterCat}
          onChange={(ev) => { setFilterCat(ev.target.value as RippleFilterCat); setPage(0); }}
          style={{
            height: 26,
            padding: "0 5px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-lacquer-header)",
            color: "var(--ttd-gold-text)",
            fontSize: "var(--ttd-text-xs)",
          }}
        >
          <option value="all">{uiText(lang, "All", "Tất cả", "全部")}</option>
          <option value="sculpt">{uiText(lang, "Sculpt", "Tạc", "塑形")}</option>
          <option value="weave">{uiText(lang, "Weave", "Dệt", "因果")}</option>
          <option value="world">{uiText(lang, "World", "Thế", "天下")}</option>
          <option value="forge">{uiText(lang, "Forge", "Lò", "法则")}</option>
          <option value="seeds">{uiText(lang, "Seeds", "Hạt giống", "种子")}</option>
        </select>
      </div>

      {/* Meta Strip */}
      <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
        <span>{uiText(lang, `Decrees: ${filtered.length}`, `Sắc lệnh: ${filtered.length}`, `敕令：${filtered.length}`)}</span>
        <span>{uiText(lang, `Overrides: ${data?.override_count ?? 0}`, `Ghi đè: ${data?.override_count ?? 0}`, `覆写：${data?.override_count ?? 0}`)}</span>
      </div>

      {/* Paginated Decree Cards */}
      {pageEntries.length === 0 ? (
        <div className="ttd-v1-inset" style={{ padding: 10, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "No divine decrees recorded yet. Enact a decree or story seed to trace its ripples.", "Chưa có sắc lệnh Thiên Đạo nào. Ban hành sắc lệnh để theo dõi dư chấn.", "尚未降下任何敕令。执行天道敕令后可在此追踪因果涟漪。")}
        </div>
      ) : (
        pageEntries.map((entry) => {
          const ripples = findDownstreamRipples(entry);
          const expanded = expandedIds.has(entry.id);
          return (
            <article
              key={entry.id}
              data-testid={`god-ripple-card-${entry.id}`}
              className="ttd-v1-inset"
              style={{ padding: 7, display: "flex", flexDirection: "column", gap: 5 }}
            >
              <div style={{ display: "flex", alignItems: "flex-start", gap: 7 }}>
                <img src={entry.icon} alt="" width={24} height={24} style={{ flexShrink: 0, marginTop: 1 }} />
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ display: "flex", justifyContent: "space-between", gap: 4, fontSize: "var(--ttd-text-xs)" }}>
                    <strong style={{ color: "var(--ttd-ink-gilt)" }}>{entry.opLabel}</strong>
                    <span style={{ color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
                      Y{entry.year} · {formatSeason(entry.season, lang)}
                    </span>
                  </div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", lineHeight: 1.35 }}>
                    {entry.summary}
                  </div>
                </div>
              </div>

              {/* Entity Jump Links */}
              <div style={{ display: "flex", flexWrap: "wrap", gap: 4, alignItems: "center" }}>
                {entry.targetId && /^p\d+$/i.test(entry.targetId) && (
                  <button type="button" className="ttd-wood-btn" style={{ padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }} onClick={() => navigateToWindow("character", entry.targetId!)}>
                    {uiText(lang, `View ${entry.targetId}`, `Xem ${entry.targetId}`, `查看 ${entry.targetId}`)}
                  </button>
                )}
                {(entry.sectId || (entry.targetId && /^s\d+$/i.test(entry.targetId))) && (
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    style={{ padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }}
                    onClick={() => navigateToWindow("sect", entry.sectId ?? entry.targetId!)}
                  >
                    {uiText(lang, `Sect ${entry.sectId ?? entry.targetId}`, `Tông ${entry.sectId ?? entry.targetId}`, `宗门 ${entry.sectId ?? entry.targetId}`)}
                  </button>
                )}
                {(entry.placeId || (entry.targetId && /^l\d+$/i.test(entry.targetId))) && (
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    style={{ padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }}
                    onClick={() => {
                      const lid = entry.placeId ?? entry.targetId!;
                      if (onOpenPlace !== undefined) onOpenPlace(lid);
                      else navigateToWindow("places", lid);
                    }}
                  >
                    {uiText(lang, `Place ${entry.placeId ?? entry.targetId}`, `Địa điểm ${entry.placeId ?? entry.targetId}`, `地点 ${entry.placeId ?? entry.targetId}`)}
                  </button>
                )}
                <button
                  type="button"
                  className="ttd-wood-btn"
                  data-testid={`btn-god-ripple-expand-${entry.id}`}
                  style={{ marginLeft: "auto", padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }}
                  onClick={() => toggleExpand(entry.id)}
                >
                  {expanded ? "▾ " : "▸ "}
                  {uiText(lang, `What Happened Since (${ripples.length})`, `Diễn biến sau đó (${ripples.length})`, `后续涟漪 (${ripples.length})`)}
                </button>
              </div>

              {expanded && (
                <div
                  data-testid={`god-ripple-downstream-${entry.id}`}
                  style={{
                    padding: "5px 7px",
                    borderRadius: 2,
                    backgroundColor: "var(--ttd-parchment-base)",
                    border: "1px solid var(--ttd-parchment-border)",
                    display: "flex",
                    flexDirection: "column",
                    gap: 3,
                    fontSize: "var(--ttd-text-xs)",
                    color: "var(--ttd-ink-muted)",
                  }}
                >
                  {ripples.length === 0 ? (
                    <span>{uiText(lang, "No downstream chronicle entries detected yet.", "Chưa phát hiện dư chấn tiếp nối.", "暂未检测到后续因果事件。")}</span>
                  ) : (
                    ripples.map((line, i) => (
                      <div key={i} style={{ color: "var(--ttd-ink-dark)" }}>• {line}</div>
                    ))
                  )}
                </div>
              )}
            </article>
          );
        })
      )}

      {totalPages > 1 && (
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-xs)" }}>
          <button type="button" className="ttd-wood-btn" disabled={safePage <= 0} onClick={() => setPage((p) => Math.max(0, p - 1))}>
            {uiText(lang, "Prev", "Trước", "上一页")}
          </button>
          <span>{safePage + 1} / {totalPages}</span>
          <button type="button" className="ttd-wood-btn" disabled={safePage >= totalPages - 1} onClick={() => setPage((p) => Math.min(totalPages - 1, p + 1))}>
            {uiText(lang, "Next", "Sau", "下一页")}
          </button>
        </div>
      )}
    </div>
  );
}
