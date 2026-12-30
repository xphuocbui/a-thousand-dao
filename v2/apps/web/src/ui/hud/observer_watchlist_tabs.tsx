/**
 * Extracted rich Watchlist tabs (`Ones to Watch`, `Dramas / Arcs`, `Memorials`)
 * for `ObserverWatchlistPopover.tsx` (Wave 25E v1 parity, keeps files <= 550 LOC).
 */

import { useMemo, useState, type CSSProperties } from "react";
import type { ObserverWatchlistItemDto } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { fold } from "../../l10n/text_norm.js";
import {
  formatMemorialCause,
  formatMemorialFate,
  toObserverLang,
  type WatchedDramaUsage,
} from "./observer_live_data.js";
import { ObserverHeadlineDramasStrip } from "./ObserverRefillSection.js";
import { WatchStarButton } from "./observer_star_semantics.js";

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

export type OnesToWatchCategory = "all" | "prodigies" | "arc_leads" | "upsets" | "relics" | "successors";

export interface OneToWatchEntry {
  readonly pid: string;
  readonly name: string;
  readonly realmLabel: string;
  readonly sectName?: string;
  readonly placeName?: string;
  readonly reason: string;
  readonly category: Exclude<OnesToWatchCategory, "all">;
  readonly portraitUrl?: string;
  readonly watched: boolean;
}

export interface WatchlistArcParticipant {
  readonly pid: string;
  readonly name: string;
  readonly portraitUrl?: string;
}

export interface WatchlistEntry {
  readonly id: string;
  readonly name: string;
  readonly subtitle: string;
  readonly starLevel: 1 | 2;
  readonly portraitUrl?: string;
  readonly isPriorHost?: boolean;
  readonly goalText?: string;
  // Rich Dramas / Arcs metadata
  readonly family?: string;
  readonly stage?: number;
  readonly climaxImminent?: boolean;
  readonly watchedArc?: boolean;
  readonly placeId?: string;
  readonly placeName?: string;
  readonly latestHeadline?: string;
  readonly nextBeat?: string;
  readonly participants?: readonly WatchlistArcParticipant[];
  readonly headlineRank?: number;
  readonly isHeadline?: boolean;
  readonly dramaScore?: number;
  // Rich Memorials metadata
  readonly deathYear?: number;
  readonly ascended?: boolean;
  readonly peakRealm?: string;
  readonly deathCause?: string;
  readonly killerId?: string;
  readonly killerName?: string;
}

const ARC_STAGE_ROMAN = ["I", "II", "III", "IV"] as const;
const ARCS_PER_PAGE = 15;

const ARC_FAMILY_ICONS: Readonly<Record<string, string>> = {
  blood_vendetta: "/assets/art/ui_banners/arc_blood_vendetta.png",
  forbidden_bond: "/assets/art/ui_banners/arc_forbidden_bond.png",
  relic_scramble: "/assets/art/ui_banners/arc_relic_scramble.png",
  mentor_betrayal: "/assets/art/ui_banners/arc_mentor_betrayal.png",
  prodigy_rivalry: "/assets/art/ui_banners/arc_prodigy_rivalry.png",
  sect_schism: "/assets/art/ui_banners/arc_sect_schism.png",
  fallen_sect_revival: "/assets/art/ui_banners/arc_fallen_sect_revival.png",
  hermit_inheritance: "/assets/art/ui_banners/arc_hermit_inheritance.png",
};

const ROW_CARD_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 5,
  padding: "6px 8px",
  borderRadius: 2,
  backgroundColor: "var(--ttd-parchment-base)",
  border: "1px solid var(--ttd-sepia-line)",
};

const CHIP_BTN: CSSProperties = {
  padding: "2px 6px",
  borderRadius: 2,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-tab)",
  color: "var(--ttd-ink-dark)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  cursor: "pointer",
};

const CHIP_ACTIVE: CSSProperties = {
  ...CHIP_BTN,
  border: "1px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-tab-active-bg)",
  color: "var(--ttd-tab-active-fg)",
};

/** Real `Ones to Watch` tab with 6 category filter chips, 48px portraits, Inspect & 1-click Watch. */
export function WatchlistOnesToWatchTab({
  entries,
  searchFolded,
  busy,
  locale,
  onInspect,
  onToggleWatch,
  onOpenFinder,
}: {
  readonly entries: readonly OneToWatchEntry[];
  readonly searchFolded: string;
  readonly busy: boolean;
  readonly locale: string;
  readonly onInspect?: (pid: string) => void;
  readonly onToggleWatch?: (pid: string, watched: boolean) => void;
  readonly onOpenFinder?: () => void;
}) {
  const [cat, setCat] = useState<OnesToWatchCategory>("all");

  const filtered = useMemo(() => {
    return entries.filter((e) => {
      if (cat !== "all" && e.category !== cat) return false;
      if (searchFolded.length === 0) return true;
      const hay = fold(`${e.name} ${e.realmLabel} ${e.sectName ?? ""} ${e.placeName ?? ""} ${e.reason}`);
      return hay.includes(searchFolded);
    });
  }, [cat, entries, searchFolded]);

  const filters: readonly { readonly id: OnesToWatchCategory; readonly label: string }[] = [
    { id: "all", label: obsText(locale, "All", "Tất cả", "全部") },
    { id: "prodigies", label: obsText(locale, "Prodigies", "Thiên kiêu", "天骄") },
    { id: "arc_leads", label: obsText(locale, "Arc Leads", "Nhân vật chính", "剧情主角") },
    { id: "upsets", label: obsText(locale, "Upset Winners", "Hắc mã", "黑马") },
    { id: "relics", label: obsText(locale, "Relics", "Cổ bảo", "古宝") },
    { id: "successors", label: obsText(locale, "Successors", "Kế vị", "继承人") },
  ];

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="watchlist-ones-to-watch">
      <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
        {filters.map((f) => (
          <button
            key={f.id}
            type="button"
            style={cat === f.id ? CHIP_ACTIVE : CHIP_BTN}
            data-testid={`ones-filter-${f.id}`}
            onClick={() => setCat(f.id)}
          >
            {f.label}
          </button>
        ))}
      </div>

      {filtered.length === 0 ? (
        <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 6, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
          <span>{obsText(locale, "No matching rising cultivators right now.", "Chưa có tu sĩ nổi bật khớp bộ lọc.", "暂无符合条件的瞩目修士。")}</span>
          {onOpenFinder !== undefined && (
            <button type="button" className="ttd-wood-btn" style={{ alignSelf: "flex-start" }} onClick={onOpenFinder}>
              {obsText(locale, "Open Character Finder (F)", "Mở Tìm Nhân Vật (F)", "打开寻人录 (F)")}
            </button>
          )}
        </div>
      ) : (
        filtered.map((item) => (
          <div key={item.pid} data-testid={`ones-card-${item.pid}`} style={{ ...ROW_CARD_STYLE, flexDirection: "row", alignItems: "center", gap: 8 }}>
            <img
              src={item.portraitUrl ?? "/assets/icons/ui/win_character.png"}
              alt=""
              width={48}
              height={48}
              style={{
                flexShrink: 0,
                borderRadius: 2,
                objectFit: "cover",
                objectPosition: "top center",
                border: "1.5px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-lacquer-deep)",
              }}
            />
            <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 1 }}>
              <strong style={{ fontSize: "var(--ttd-text-compact)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{item.name}</strong>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {[item.realmLabel, item.sectName, item.placeName].filter((s) => s && s.trim().length > 0).join(" · ")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>{item.reason}</span>
            </div>
            <div style={{ display: "inline-flex", alignItems: "center", gap: 4, flexShrink: 0 }}>
              {onInspect !== undefined && (
                <button type="button" className="ttd-wood-btn" onClick={() => onInspect(item.pid)}>
                  {obsText(locale, "Inspect", "Xem", "查看")}
                </button>
              )}
              {onToggleWatch !== undefined && (
                <button
                  type="button"
                  disabled={busy}
                  className={item.watched ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
                  data-testid={`btn-ones-watch-${item.pid}`}
                  onClick={() => onToggleWatch(item.pid, !item.watched)}
                >
                  {item.watched ? obsText(locale, "Watched", "Đã theo", "已关注") : obsText(locale, "Watch", "Theo dõi", "关注")}
                </button>
              )}
            </div>
          </div>
        ))
      )}
    </div>
  );
}

/** Rich `Dramas` (`Arcs`) tab with scope/climax/family filters, pagination, 44px family art, stage pips & leads. */
export function WatchlistDramasTab({
  arcs,
  headlineDramas = [],
  usage,
  searchFolded,
  busy,
  locale,
  onSelectEntity,
  onCycleStar,
  onToggleWatchArc,
  onWatchAllLeads,
  onLocatePlace,
}: {
  readonly arcs: readonly WatchlistEntry[];
  readonly headlineDramas?: readonly ObserverWatchlistItemDto[];
  readonly usage: WatchedDramaUsage;
  readonly searchFolded: string;
  readonly busy: boolean;
  readonly locale: string;
  readonly onSelectEntity?: (kind: string, id: string) => void;
  readonly onCycleStar?: (arcId: string, nextStar: 1 | 2) => void;
  readonly onToggleWatchArc?: (arcId: string, watched: boolean) => void;
  readonly onWatchAllLeads?: (pids: readonly string[]) => void;
  readonly onLocatePlace?: (placeId: string) => void;
}) {
  const lang = toObserverLang(locale);
  const capReached = usage.count >= usage.cap;
  const [scope, setScope] = useState<"all" | "watching">("all");
  const [climaxOnly, setClimaxOnly] = useState(false);
  const [familyFilter, setFamilyFilter] = useState("all");
  const [page, setPage] = useState(0);

  const families = useMemo(
    () => Array.from(new Set(arcs.map((a) => a.family).filter((f): f is string => Boolean(f && f.trim().length > 0)))).sort(),
    [arcs],
  );

  const filtered = useMemo(() => {
    return arcs.filter((a) => {
      if (scope === "watching" && a.watchedArc === false) return false;
      if (climaxOnly && !a.climaxImminent && (a.stage ?? 0) < 3) return false;
      if (familyFilter !== "all" && a.family !== familyFilter) return false;
      if (searchFolded.length === 0) return true;
      return fold(`${a.name} ${a.subtitle} ${a.latestHeadline ?? ""} ${a.placeName ?? ""}`).includes(searchFolded);
    });
  }, [arcs, climaxOnly, familyFilter, scope, searchFolded]);

  const totalPages = Math.max(1, Math.ceil(filtered.length / ARCS_PER_PAGE));
  const safePage = Math.min(page, totalPages - 1);
  const pageItems = filtered.slice(safePage * ARCS_PER_PAGE, (safePage + 1) * ARCS_PER_PAGE);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="watchlist-dramas-tab">
      {searchFolded.length === 0 && (
        <ObserverHeadlineDramasStrip
          headlines={headlineDramas}
          capReached={capReached}
          busy={busy}
          locale={locale}
          {...(onSelectEntity !== undefined ? { onInspectArc: (id) => onSelectEntity("arcs", id) } : {})}
          {...(onToggleWatchArc !== undefined ? { onToggleWatchArc } : {})}
        />
      )}
      <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 4 }}>
        <button type="button" style={scope === "all" ? CHIP_ACTIVE : CHIP_BTN} data-testid="btn-dramas-scope-all" onClick={() => { setScope("all"); setPage(0); }}>
          {obsText(locale, `All Active (${arcs.length})`, `Đang diễn (${arcs.length})`, `全部进行中 (${arcs.length})`)}
        </button>
        <button type="button" style={scope === "watching" ? CHIP_ACTIVE : CHIP_BTN} data-testid="btn-dramas-scope-watching" onClick={() => { setScope("watching"); setPage(0); }}>
          {obsText(locale, `Watching (${usage.count}/${usage.cap})`, `Đang theo (${usage.count}/${usage.cap})`, `关注中 (${usage.count}/${usage.cap})`)}
        </button>
        <button type="button" style={climaxOnly ? CHIP_ACTIVE : CHIP_BTN} data-testid="btn-dramas-climax-only" onClick={() => { setClimaxOnly((v) => !v); setPage(0); }}>
          {obsText(locale, "Climax Imminent", "Sắp cao trào", "临近高潮")}
        </button>
        <select
          aria-label={obsText(locale, "Drama family filter", "Lọc dòng biến cố", "筛选剧情类型")}
          value={familyFilter}
          onChange={(ev) => { setFamilyFilter(ev.target.value); setPage(0); }}
          data-testid="select-dramas-family"
          style={{ minHeight: "var(--ttd-control-h-compact)", padding: "0 4px", fontSize: "var(--ttd-text-xs)", borderRadius: 2, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-ink-dark)" }}
        >
          <option value="all">{obsText(locale, "All Families", "Mọi dòng", "全部类型")}</option>
          {families.map((fam) => (
            <option key={fam} value={fam}>{fam.replace(/_/g, " ")}</option>
          ))}
        </select>
      </div>

      {pageItems.length === 0 ? (
        <div style={{ padding: 10, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
          {obsText(locale, "No active dramas match this filter.", "Không có biến cố nào khớp bộ lọc.", "没有符合条件的进行中剧情。")}
        </div>
      ) : (
        pageItems.map((arc) => {
          const thumb = (arc.family ? ARC_FAMILY_ICONS[arc.family] : undefined) ?? "/assets/icons/ui/medallion_drama_climax.png";
          const stageNum = Math.max(1, Math.min(4, arc.stage ?? 1));
          const leadPids = (arc.participants ?? []).map((p) => p.pid);
          return (
            <div key={arc.id} data-testid={`drama-card-${arc.id}`} style={ROW_CARD_STYLE}>
              <div style={{ display: "flex", gap: 8, alignItems: "flex-start" }}>
                <img
                  src={thumb}
                  alt=""
                  width={44}
                  height={44}
                  style={{ flexShrink: 0, borderRadius: 2, objectFit: "cover", border: "1.5px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-deep)" }}
                />
                <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
                  <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 4 }}>
                    <span style={{ display: "inline-flex", alignItems: "center", gap: 4, minWidth: 0 }}>
                      {arc.headlineRank !== undefined && (
                        <span data-testid={`drama-headline-rank-${arc.id}`} style={{ padding: "0 4px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-tab-active-bg)", color: "var(--ttd-tab-active-fg)", fontSize: "var(--ttd-text-xs)", fontWeight: 700, flexShrink: 0 }}>
                          #{arc.headlineRank}
                        </span>
                      )}
                      <strong style={{ fontSize: "var(--ttd-text-compact)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{arc.name}</strong>
                    </span>
                    <span data-testid={`drama-stage-pips-${arc.id}`} style={{ display: "inline-flex", gap: 2, flexShrink: 0 }}>
                      {ARC_STAGE_ROMAN.map((rom, idx) => (
                        <span
                          key={rom}
                          style={{
                            padding: "0 4px",
                            borderRadius: 2,
                            fontSize: "var(--ttd-text-xs)",
                            fontWeight: 700,
                            backgroundColor: idx + 1 <= stageNum ? "var(--ttd-tab-active-bg)" : "var(--ttd-parchment-tab)",
                            color: idx + 1 <= stageNum ? "var(--ttd-tab-active-fg)" : "var(--ttd-ink-muted)",
                            border: "1px solid var(--ttd-sepia-line)",
                          }}
                        >
                          {rom}
                        </span>
                      ))}
                    </span>
                  </div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {arc.latestHeadline ?? arc.subtitle}
                  </div>
                  {arc.nextBeat && (
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
                      {obsText(locale, `Next beat: ${arc.nextBeat}`, `Bước kế: ${arc.nextBeat}`, `下一节点：${arc.nextBeat}`)}
                    </div>
                  )}
                  {arc.placeId && (
                    <button
                      type="button"
                      className="ttd-tooltip-link"
                      style={{ alignSelf: "flex-start", fontSize: "var(--ttd-text-xs)" }}
                      onClick={() => onLocatePlace?.(arc.placeId!)}
                    >
                      {arc.placeName ?? arc.placeId}
                    </button>
                  )}
                </div>
              </div>

              {arc.participants && arc.participants.length > 0 && (
                <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
                  {arc.participants.map((p) => (
                    <button
                      key={p.pid}
                      type="button"
                      style={{ ...CHIP_BTN, display: "inline-flex", alignItems: "center", gap: 4, padding: "1px 5px" }}
                      onClick={() => onSelectEntity?.("npcs", p.pid)}
                    >
                      <img src={p.portraitUrl ?? "/assets/icons/ui/win_character.png"} alt="" width={20} height={20} style={{ borderRadius: 2, objectFit: "cover" }} />
                      <span>{p.name}</span>
                    </button>
                  ))}
                </div>
              )}

              <div style={{ display: "flex", flexWrap: "wrap", gap: 4, justifyContent: "flex-end" }}>
                {leadPids.length > 0 && onWatchAllLeads !== undefined && (
                  <button type="button" className="ttd-wood-btn" disabled={busy} onClick={() => onWatchAllLeads(leadPids)}>
                    {obsText(locale, "Watch All Leads", "Theo dõi nhân vật", "关注全部主角")}
                  </button>
                )}
                {arc.placeId && onLocatePlace !== undefined && (
                  <button type="button" className="ttd-wood-btn" onClick={() => onLocatePlace(arc.placeId!)}>
                    {obsText(locale, "Map", "Bản đồ", "地图")}
                  </button>
                )}
                {onSelectEntity !== undefined && (
                  <button type="button" className="ttd-wood-btn" onClick={() => onSelectEntity("arcs", arc.id)}>
                    {obsText(locale, "Details", "Chi tiết", "详情")}
                  </button>
                )}
                {arc.watchedArc === false ? (
                  onToggleWatchArc !== undefined && (
                    <button type="button" className="ttd-wood-btn" disabled={busy || capReached} data-testid={`btn-drama-watch-${arc.id}`} onClick={() => onToggleWatchArc(arc.id, true)}>
                      {capReached ? obsText(locale, `List full (${usage.count}/${usage.cap})`, `Đã đầy (${usage.count}/${usage.cap})`, `已满 (${usage.count}/${usage.cap})`) : obsText(locale, "Watch", "Theo dõi", "关注")}
                    </button>
                  )
                ) : (
                  <>
                    {onCycleStar !== undefined && (
                      <WatchStarButton id={arc.id} name={arc.name} star={arc.starLevel} busy={busy} lang={lang} onCycle={(next) => onCycleStar(arc.id, next)} />
                    )}
                    {onToggleWatchArc !== undefined && (
                      <button type="button" style={CHIP_BTN} disabled={busy} data-testid={`btn-drama-unwatch-${arc.id}`} aria-label={obsText(locale, `Stop watching ${arc.name}`, `Bỏ theo dõi ${arc.name}`, `取消关注${arc.name}`)} onClick={() => onToggleWatchArc(arc.id, false)}>×</button>
                    )}
                  </>
                )}
              </div>
            </div>
          );
        })
      )}

      {totalPages > 1 && (
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-xs)" }}>
          <button type="button" className="ttd-wood-btn" disabled={safePage <= 0} onClick={() => setPage((p) => Math.max(0, p - 1))}>
            {obsText(locale, "Prev", "Trước", "上一页")}
          </button>
          <span>{safePage + 1} / {totalPages}</span>
          <button type="button" className="ttd-wood-btn" disabled={safePage >= totalPages - 1} onClick={() => setPage((p) => Math.min(totalPages - 1, p + 1))}>
            {obsText(locale, "Next", "Sau", "下一页")}
          </button>
        </div>
      )}
    </div>
  );
}

/** Rich `Memorials` tab with desaturated sepia 48px portrait + corner tablet badge, killer link & Bio. */
export function WatchlistMemorialsTab({
  memorials,
  busy,
  locale,
  onSelectEntity,
  onRemove,
}: {
  readonly memorials: readonly WatchlistEntry[];
  readonly busy: boolean;
  readonly locale: string;
  readonly onSelectEntity?: (kind: string, id: string) => void;
  readonly onRemove?: (kind: string, id: string) => void;
}) {
  const lang = toObserverLang(locale);
  if (memorials.length === 0) {
    return (
      <div style={{ padding: 10, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
        {obsText(locale, "No watched cultivator has fallen or ascended yet.", "Chưa có tu sĩ theo dõi nào vẫn lạc hay phi thăng.", "暂无关注修士陨落或飞升。")}
      </div>
    );
  }
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="watchlist-memorials-tab">
      {memorials.map((mem) => (
        <div key={mem.id} data-testid={`memorial-card-${mem.id}`} style={{ ...ROW_CARD_STYLE, flexDirection: "row", alignItems: "center", gap: 8 }}>
          <div style={{ position: "relative", width: 48, height: 48, flexShrink: 0 }}>
            <img
              src={mem.portraitUrl ?? "/assets/icons/ui/win_character.png"}
              alt=""
              width={48}
              height={48}
              style={{
                width: 48,
                height: 48,
                borderRadius: 2,
                objectFit: "cover",
                objectPosition: "top center",
                border: "1.5px solid var(--ttd-sepia-line)",
                filter: "grayscale(0.85) sepia(0.35)",
                backgroundColor: "var(--ttd-lacquer-deep)",
              }}
            />
            <img
              src="/assets/icons/ui/badge_memorial_tablet.png"
              alt=""
              width={16}
              height={16}
              style={{ position: "absolute", right: -2, bottom: -2 }}
            />
          </div>
          <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 1 }}>
            <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
              <strong style={{ fontSize: "var(--ttd-text-compact)" }}>{mem.name}</strong>
              <span data-testid={`memorial-fate-${mem.id}`} style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: mem.ascended === true ? "var(--ttd-ink-gilt)" : "var(--ttd-cinnabar)" }}>
                {formatMemorialFate(mem, lang)}
              </span>
            </div>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {[mem.peakRealm, formatMemorialCause(mem, lang), mem.placeName].filter((s) => s && s.trim().length > 0).join(" · ")}
            </div>
            {mem.killerName && (
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-cinnabar)" }}>
                {obsText(locale, `Slain by ${mem.killerName}`, `Bị sát hại bởi ${mem.killerName}`, `死于 ${mem.killerName} 之手`)}
              </div>
            )}
          </div>
          <div style={{ display: "inline-flex", alignItems: "center", gap: 4, flexShrink: 0 }}>
            {mem.killerId && onSelectEntity !== undefined && (
              <button type="button" className="ttd-wood-btn" data-testid={`btn-memorial-slayer-${mem.id}`} onClick={() => onSelectEntity("npcs", mem.killerId!)}>
                {obsText(locale, "Slayer", "Hung thủ", "凶手")}
              </button>
            )}
            {onSelectEntity !== undefined && (
              <button type="button" className="ttd-wood-btn" data-testid={`btn-memorial-bio-${mem.id}`} onClick={() => onSelectEntity("npcs", mem.id)}>
                {obsText(locale, "Bio", "Sử", "传")}
              </button>
            )}
            {onRemove !== undefined && (
              <button type="button" style={CHIP_BTN} disabled={busy} onClick={() => onRemove("memorials", mem.id)}>×</button>
            )}
          </div>
        </div>
      ))}
    </div>
  );
}
