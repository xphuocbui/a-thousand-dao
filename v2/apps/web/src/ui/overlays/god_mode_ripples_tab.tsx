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
  type UiLang,
} from "../components/index.js";
import { useObserverDashboard } from "../hud/observer_live_data.js";
import { UncontrolledTextInput } from "../input/index.js";
import { GOD_TABS, localizeStorySeedDecree } from "./god_mode_catalog.js";
import {
  useGodSessionSnapshot,
  type GodInterventionLogEntry,
} from "./god_mode_state_store.js";

const DECREES_PER_PAGE = 6;

type RippleFilterCat = "all" | GodInterventionLogEntry["category"];

type RippleLogDto = NonNullable<ObserverDashboardView["ripple_log"]>[number];

/** Host event types that do not carry the name of the decree behind them. */
const RUST_OP_ALIASES: Readonly<Record<string, string>> = {
  relic_lure: "drop_relic_lure",
  world_cycle: "trigger_world_cycle",
  storyteller_rules: "set_storyteller_rules",
  tribulation_death: "trigger_tribulation",
  tribulation_ascension: "trigger_tribulation",
  tick_duel_kill: "force_duel",
};

/** Decrees whose host event names no target, or names the person they created instead. */
const NON_PERSON_MATCH_OPS: ReadonlySet<string> = new Set([
  "shift_land_qi", "edit_sect_politics", "edit_sect_treasury", "shatter_sect",
  "drop_relic_lure", "create_cultivator", "trigger_world_cycle", "set_storyteller_rules",
]);

const CATALOG_CATEGORY = { sculpt: "sculpt", fate: "weave", world: "world", forge: "forge" } as const;

/** Decree id behind a host event type: `divine_relic_lure` -> `drop_relic_lure`. */
export function normalizeRippleOp(rawOp: string): string {
  const bare = rawOp.trim().replace(/^(?:divine|god)_/, "");
  return RUST_OP_ALIASES[bare] ?? bare;
}

function describeRippleOp(op: string, lang: UiLang): Pick<GodInterventionLogEntry, "category" | "opLabel"> {
  for (const tab of GOD_TABS) {
    const def = tab.ops.find((o) => o.op === op);
    if (def !== undefined) return { category: CATALOG_CATEGORY[tab.id], opLabel: uiText(lang, def.en, def.vi, def.zh) };
  }
  const seedId = op.replace(/^seed:/, "");
  const opLabel = (localizeStorySeedDecree(seedId, lang) ?? seedId).replace(/_/g, " ");
  // Only v1 saves carry ops outside the catalog.
  if (op.includes("seed")) return { category: "seeds", opLabel };
  if (/(cultivator|relic|bloodline)/.test(op)) return { category: "forge", opLabel };
  if (/(tie|romance|feud|fate|marry|rival)/.test(op)) return { category: "weave", opLabel };
  if (/(realm|stone|vitality|trait|dao|mastery|item|relocate)/.test(op)) return { category: "sculpt", opLabel };
  return { category: "world", opLabel };
}

/** Ids like `l12` in a host summary, matched whole so `l1` is never found inside `l12`. */
function summaryIds(summary: string, prefix: string): readonly string[] {
  return (summary.match(/\b[a-z]\d+\b/g) ?? []).filter((id) => id.startsWith(prefix));
}

/**
 * Lists every decree once: this session's own records first, then the host's records of earlier decrees. Each
 * session record absorbs at most one host record, so two identical decrees in one season stay two.
 */
export function mergeGodRipples(
  sessionInterventions: readonly GodInterventionLogEntry[],
  serverRipples: readonly RippleLogDto[] | null | undefined,
  lang: UiLang,
): readonly GodInterventionLogEntry[] {
  const host = (serverRipples ?? []).map((r, idx): GodInterventionLogEntry => {
    const op = normalizeRippleOp(r.op);
    return {
      id: r.id || `srv-ripple-${idx}`,
      year: r.year,
      season: r.season,
      op,
      ...describeRippleOp(op, lang),
      summary: r.summary,
      ...(r.target_id ? { targetId: r.target_id } : {}),
      ...(r.secondary_id ? { secondaryId: r.secondary_id } : {}),
      ...(r.place_id ? { placeId: r.place_id } : {}),
      ...(r.sect_id ? { sectId: r.sect_id } : {}),
      icon: "/assets/icons/ui/medallion_divine_decree.png",
    };
  });

  const free = new Set(sessionInterventions);
  let unmatched: readonly GodInterventionLogEntry[] = host;
  const claim = (same: (own: GodInterventionLogEntry, r: GodInterventionLogEntry) => boolean): void => {
    unmatched = unmatched.filter((r) => {
      for (const own of free) {
        if (normalizeRippleOp(own.op) !== r.op || own.year !== r.year || own.season !== r.season || !same(own, r)) continue;
        free.delete(own);
        return false;
      }
      return true;
    });
  };
  const loose = (own: GodInterventionLogEntry, r: GodInterventionLogEntry): boolean =>
    NON_PERSON_MATCH_OPS.has(r.op) || (own.targetId === undefined && r.targetId === undefined);

  // Surest evidence first, over the whole log, so a vague match never takes a record that fits another one exactly.
  claim((own, r) => own.targetId !== undefined && own.targetId === r.targetId);
  claim((own, r) => loose(own, r) && own.summary === r.summary);
  claim((own, r) => {
    const id = own.targetId;
    return id !== undefined && loose(own, r) && (r.placeId === id || r.sectId === id || summaryIds(r.summary, id.charAt(0)).includes(id));
  });
  // A summary that names some other place or sect belongs to an older decree, not to this one.
  claim((own, r) => loose(own, r) && (own.targetId === undefined || summaryIds(r.summary, own.targetId.charAt(0)).length === 0));
  return [...sessionInterventions, ...unmatched];
}

/** Every recorded decree plus the dashboard it came from; the tab and its banner both count this list. */
export function useGodRipples(
  lang: UiLang,
  data: GodModeStateView | null,
  enabled = true,
): { readonly entries: readonly GodInterventionLogEntry[]; readonly dashboard: ObserverDashboardView | null } {
  const { interventions } = useGodSessionSnapshot();
  const dashboard = useObserverDashboard(enabled);
  const rawDecree = data?.checkpoint_decree ?? data?.last_op_summary ?? null;
  const entries = useMemo<readonly GodInterventionLogEntry[]>(() => {
    const merged = mergeGodRipples(interventions, dashboard?.ripple_log, lang);
    if (merged.length > 0) return merged;
    const summary = localizeStorySeedDecree(rawDecree, lang);
    if (summary === null) return [];
    return [
      {
        id: "dto-latest-decree",
        year: data?.checkpoint_year ?? dashboard?.year ?? 1200,
        season: dashboard?.season ?? 0,
        op: "divine_decree",
        category: "world",
        opLabel: uiText(lang, "Divine Decree", "Sắc Lệnh Thiên Đạo", "天道敕令"),
        summary,
        icon: "/assets/icons/ui/medallion_divine_decree.png",
      },
    ];
  }, [dashboard?.ripple_log, dashboard?.season, dashboard?.year, data?.checkpoint_year, interventions, lang, rawDecree]);
  return { entries, dashboard };
}

export interface GodModeRipplesTabProps {
  readonly lang: UiLang;
  readonly data: GodModeStateView | null;
  readonly onOpenPlace?: (placeId: string) => void;
}

export function GodModeRipplesTab({ lang, data, onOpenPlace }: GodModeRipplesTabProps) {
  const [search, setSearch] = useState("");
  const [filterCat, setFilterCat] = useState<RippleFilterCat>("all");
  const [page, setPage] = useState(0);
  const [expandedIds, setExpandedIds] = useState<ReadonlySet<string>>(() => new Set());
  const { entries: allEntries, dashboard } = useGodRipples(lang, data);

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

  const headlines = dashboard?.recent_headlines ?? [];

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
