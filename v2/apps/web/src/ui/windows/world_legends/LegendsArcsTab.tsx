/**
 * Live `Live Dramas` (`arcs`) tab for World Legends (`world_legends_window.gd:2493-2740`).
 *
 * Replaces the hardcoded empty mortal-fog stub with a real view backed by
 * `observer_dashboard.arcs` (and optional `world_legends.arcs`), complete with:
 * - Family & stage filter chips + sort selector + active count badge
 * - Lead portrait medallion, stage progress track, watch toggle (`observer_watch`)
 * - Clear mortal-fog notice only when genuinely empty.
 */

import { useMemo, useState, type CSSProperties } from "react";
import type { ObserverDashboardView } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import {
  PILL_BADGE_STYLE,
  dispatchWindowCommand,
  humanizeSlug,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
  type UiLang,
} from "../../components/index.js";
import type { PortraitManifest } from "../character/portrait_resolver.js";
import type { ExtendedDramaArcDto } from "./world_legends_helpers.js";

const CARD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "flex-start",
  gap: 10,
  padding: 8,
  border: "1px solid var(--ttd-sepia-line)",
  borderRadius: 2,
  backgroundColor: "var(--ttd-parchment-card)",
  color: "var(--ttd-ink-dark)",
};

const MEDALLION_SOCKET_STYLE: CSSProperties = {
  width: 40,
  height: 40,
  flexShrink: 0,
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  borderRadius: "50%",
  overflow: "hidden",
  border: "2px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-header)",
};

/** Infers a drama family token from an arc DTO when Rust only provides name/subtitle. */
export function inferDramaFamily(arc: ExtendedDramaArcDto): string {
  if (arc.family && arc.family.trim().length > 0) return arc.family.trim().toLowerCase();
  const hay = `${arc.id} ${arc.name} ${arc.subtitle}`.toLowerCase();
  if (hay.includes("war") || hay.includes("feud") || hay.includes("revenge")) return "war";
  if (hay.includes("relic") || hay.includes("treasure")) return "relic";
  if (hay.includes("schism") || hay.includes("sect") || hay.includes("coup")) return "sect";
  if (hay.includes("rival") || hay.includes("prodigy") || hay.includes("duel")) return "rivalry";
  return "fate";
}

/** Drama arcs run through four stages (`observer_dashboard.arcs[].stage`, `1..=4`). */
const ARC_STAGE_COUNT = 4;

const RAW_ARC_TOKEN_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  STAGE_ACTIVE: ["Active", "Đang diễn ra", "进行中"],
  CLIMAX_IMMINENT: ["Climax Imminent", "Sắp cao trào", "高潮将至"],
  FALLBACK_RESOLVED: ["Concluded", "Đã khép lại", "已落幕"],
  SEEDED: ["Brewing", "Đang manh nha", "酝酿中"],
  RESOLVED: ["Resolved", "Đã kết thúc", "已解决"],
  ABORTED: ["Interrupted", "Bị gián đoạn", "已中断"],
  STAGE_1: ["Stage 1", "Giai đoạn 1", "阶段 1"],
  STAGE_2: ["Stage 2", "Giai đoạn 2", "阶段 2"],
  STAGE_3: ["Stage 3", "Giai đoạn 3", "阶段 3"],
  STAGE_4: ["Stage 4", "Giai đoạn 4", "阶段 4"],
};

/** Replaces raw arc lifecycle enum/sentinel tokens (e.g. `STAGE_ACTIVE`) with localized copy (`T-084`). */
export function formatArcDisplayCopy(raw: string | null | undefined, lang: UiLang): string {
  const text = (raw ?? "").trim();
  if (text.length === 0) return "";
  return text.replace(
    /\b(STAGE_ACTIVE|CLIMAX_IMMINENT|FALLBACK_RESOLVED|SEEDED|RESOLVED|ABORTED|STAGE_[1-4])\b/g,
    (match) => {
      const hit = RAW_ARC_TOKEN_LABELS[match];
      return hit !== undefined ? uiText(lang, hit[0], hit[1], hit[2]) : humanizeSlug(match);
    },
  );
}

/** Stage filter key: the wire stage number, or `active` when the server sends none. */
function arcStageKey(arc: ExtendedDramaArcDto): string {
  return typeof arc.stage === "number" ? String(arc.stage) : "active";
}

function arcStageLabel(key: string, lang: UiLang): string {
  const norm = key.trim().toUpperCase();
  if (norm === "ACTIVE" || norm === "STAGE_ACTIVE") {
    return uiText(lang, "Active", "Đang diễn ra", "进行中");
  }
  if (/^\d+$/.test(norm)) {
    return uiText(lang, `Stage ${norm}`, `Giai đoạn ${norm}`, `阶段 ${norm}`);
  }
  return formatArcDisplayCopy(key, lang) || humanizeSlug(key);
}

/** Projects `observer_dashboard.arcs` + optional `world_legends.arcs` into deduplicated drama rows. */
export function mergeLiveDramaArcs(
  observerData: ObserverDashboardView | null,
  legendsArcs?: readonly ExtendedDramaArcDto[] | null,
): readonly ExtendedDramaArcDto[] {
  const map = new Map<string, ExtendedDramaArcDto>();
  for (const arc of legendsArcs ?? []) map.set(arc.id, arc);
  for (const item of observerData?.arcs ?? []) {
    if (!map.has(item.id)) map.set(item.id, item);
  }
  return [...map.values()];
}

export function LegendsArcsTab({
  lang,
  observerData = null,
  legendsArcs = null,
  searchFold = "",
  manifest = null,
}: {
  readonly lang: UiLang;
  readonly observerData?: ObserverDashboardView | null;
  readonly legendsArcs?: readonly ExtendedDramaArcDto[] | null;
  readonly searchFold?: string;
  readonly manifest?: PortraitManifest | null;
}) {
  const [familyFilter, setFamilyFilter] = useState<string>("all");
  const [stageFilter, setStageFilter] = useState<string>("all");
  const [sortMode, setSortMode] = useState<"priority" | "newest" | "name">("priority");
  const [watchedOverrides, setWatchedOverrides] = useState<Readonly<Record<string, boolean>>>({});
  const [busyId, setBusyId] = useState<string | null>(null);

  const allArcs = useMemo(() => mergeLiveDramaArcs(observerData, legendsArcs), [legendsArcs, observerData]);
  const families = useMemo(() => ["all", ...new Set(allArcs.map(inferDramaFamily))], [allArcs]);
  const stages = useMemo(
    () => ["all", ...new Set(allArcs.map(arcStageKey).sort())],
    [allArcs],
  );

  const filteredArcs = useMemo(() => {
    const out = allArcs.filter((a) => {
      if (familyFilter !== "all" && inferDramaFamily(a) !== familyFilter) return false;
      if (stageFilter !== "all" && arcStageKey(a) !== stageFilter) return false;
      if (searchFold.length > 0 && !fold(`${a.name} ${a.subtitle} ${a.lead_name ?? ""} ${inferDramaFamily(a)}`).includes(searchFold)) return false;
      return true;
    });
    return [...out].sort((a, b) => {
      if (sortMode === "name") return a.name.localeCompare(b.name);
      if (sortMode === "newest") return (b.start_year ?? 0) - (a.start_year ?? 0);
      return b.star_level - a.star_level || a.name.localeCompare(b.name);
    });
  }, [allArcs, familyFilter, searchFold, sortMode, stageFilter]);

  const toggleWatch = async (arc: ExtendedDramaArcDto, nextWatched: boolean) => {
    setBusyId(arc.id);
    setWatchedOverrides((prev) => ({ ...prev, [arc.id]: nextWatched }));
    const res = await dispatchWindowCommand({
      kind: "observer_watch",
      watch_kind: "arc",
      target_id: arc.id,
      watched: nextWatched,
    });
    setBusyId(null);
    if (!res.ok) setWatchedOverrides((prev) => ({ ...prev, [arc.id]: !nextWatched }));
  };

  const activeCount = observerData?.active_drama_count ?? allArcs.length;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="legends-arcs-tab">
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", letterSpacing: "0.06em" }}>
            {uiText(lang, "LIVE CONTINENTAL DRAMAS", "BIẾN CỐ ĐƯƠNG THỜI", "当世风云")}
          </strong>
          <span style={PILL_BADGE_STYLE} data-testid="legends-arcs-active-count">
            {uiText(lang, `${activeCount} active`, `${activeCount} đang diễn ra`, `${activeCount} 条进行中`)}
          </span>
        </div>
        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          <select
            value={familyFilter}
            aria-label={uiText(lang, "Drama family filter", "Lọc nhóm biến cố", "筛选风云类型")}
            data-testid="legends-arcs-family-filter"
            onChange={(ev) => setFamilyFilter(ev.target.value)}
            style={{ height: 26, padding: "1px 6px", borderRadius: 2, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-card)", color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-xs)" }}
          >
            {families.map((f) => <option key={f} value={f}>{f === "all" ? uiText(lang, "All Families", "Mọi nhóm", "全部类型") : humanizeSlug(f)}</option>)}
          </select>
          <select
            value={stageFilter}
            aria-label={uiText(lang, "Drama stage filter", "Lọc giai đoạn biến cố", "筛选风云阶段")}
            data-testid="legends-arcs-stage-filter"
            onChange={(ev) => setStageFilter(ev.target.value)}
            style={{ height: 26, padding: "1px 6px", borderRadius: 2, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-card)", color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-xs)" }}
          >
            {stages.map((st) => <option key={st} value={st}>{st === "all" ? uiText(lang, "All Stages", "Mọi giai đoạn", "全部阶段") : arcStageLabel(st, lang)}</option>)}
          </select>
          <select
            value={sortMode}
            aria-label={uiText(lang, "Sort dramas", "Sắp xếp biến cố", "风云排序")}
            data-testid="legends-arcs-sort"
            onChange={(ev) => setSortMode(ev.target.value as "priority" | "newest" | "name")}
            style={{ height: 26, padding: "1px 6px", borderRadius: 2, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-card)", color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-xs)" }}
          >
            <option value="priority">{uiText(lang, "Priority", "Ưu tiên", "按星级")}</option>
            <option value="newest">{uiText(lang, "Newest", "Mới nhất", "最新")}</option>
            <option value="name">{uiText(lang, "Name", "Tên", "按名称")}</option>
          </select>
        </div>
      </div>

      {filteredArcs.length === 0 ? (
        <article style={CARD_STYLE} data-testid="legends-arcs-empty">
          <span style={MEDALLION_SOCKET_STYLE}>
            <img src="/assets/icons/ui/seal_thien_dao.png" alt="" aria-hidden="true" width={22} height={22} />
          </span>
          <div style={{ flex: 1, minWidth: 0 }}>
            <strong style={{ fontSize: "var(--ttd-text-compact)" }}>{uiText(lang, "No live dramas visible", "Chưa thấy biến cố đang diễn ra", "暂无可见当世风云")}</strong>
            <p style={{ margin: "4px 0 0", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {allArcs.length === 0 && !(observerData?.observer_mode || observerData?.sandbox_enabled)
                ? uiText(lang, "Distant continent dramas remain veiled in mortal play — gather rumours or observe the world.", "Các biến cố phương xa vẫn bị che phủ trong phàm trần — hãy thu thập tin đồn hoặc quan sát thế gian.", "凡尘视界难窥万里风云——请广收传闻或以天道观世。")
                : uiText(lang, "No active drama arcs match the current filters.", "Không có biến cố nào khớp bộ lọc hiện tại.", "没有符合当前筛选条件的风云。")}
            </p>
          </div>
        </article>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
          {filteredArcs.map((arc) => {
            const family = inferDramaFamily(arc);
            const stageIdx = Math.max(1, arc.stage ?? (arc.star_level >= 2 ? 2 : 1));
            const totalStages = Math.max(stageIdx, arc.total_stages ?? ARC_STAGE_COUNT);
            const isWatched = watchedOverrides[arc.id] ?? arc.watched ?? false;
            const portrait = arc.lead_person_id
              ? resolvePortraitUrl({ person_id: arc.lead_person_id, name: arc.lead_name ?? arc.name, age: 30, realm_index: arc.lead_realm_index ?? 1, sect_id: null, sect_name: null }, manifest)
              : "/assets/icons/ui/seal_thien_dao.png";
            return (
              <article key={arc.id} style={CARD_STYLE} data-testid={`legends-arc-card-${arc.id}`}>
                <span style={MEDALLION_SOCKET_STYLE}>
                  <img src={portrait} alt={arc.lead_name ?? arc.name} width={36} height={36} decoding="sync" style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center" }} />
                </span>
                <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
                  <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
                    <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                      <strong style={{ fontSize: "var(--ttd-text-compact)" }}>{formatArcDisplayCopy(arc.name, lang)}</strong>
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(family)}</span>
                      <span style={PILL_BADGE_STYLE}>{arcStageLabel(arcStageKey(arc), lang)}</span>
                    </div>
                    <button
                      type="button"
                      className={isWatched ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
                      disabled={busyId === arc.id}
                      data-testid={`btn-arc-watch-${arc.id}`}
                      onClick={() => void toggleWatch(arc, !isWatched)}
                      style={{ minHeight: 24, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
                    >
                      {isWatched ? uiText(lang, "Watching", "Đang theo dõi", "已关注") : uiText(lang, "Watch", "Theo dõi", "关注")}
                    </button>
                  </div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{formatArcDisplayCopy(arc.subtitle, lang)}</div>
                  <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
                    <div style={{ display: "flex", gap: 3, flex: 1, maxWidth: 160 }} aria-label={uiText(lang, `Stage ${stageIdx} of ${totalStages}`, `Giai đoạn ${stageIdx}/${totalStages}`, `阶段 ${stageIdx}/${totalStages}`)}>
                      {Array.from({ length: totalStages }, (_, idx) => (
                        <span
                          key={idx}
                          style={{
                            flex: 1,
                            height: 6,
                            borderRadius: 2,
                            backgroundColor: idx < stageIdx ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)",
                          }}
                        />
                      ))}
                    </div>
                    {arc.lead_person_id && (
                      <button
                        type="button"
                        className="ttd-tooltip-link"
                        style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-link)" }}
                        onClick={() => navigateToWindow("character", arc.lead_person_id!)}
                      >
                        {arc.lead_name ?? uiText(lang, "Lead Figure", "Nhân vật chính", "核心人物")}
                      </button>
                    )}
                  </div>
                </div>
              </article>
            );
          })}
        </div>
      )}
    </div>
  );
}
