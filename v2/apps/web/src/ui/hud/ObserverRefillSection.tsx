/**
 * `T-080` Observer Watchlist sub-sections extracted from `ObserverWatchlistPopover.tsx`
 * and `observer_watchlist_tabs.tsx` (keeps both <= 550 LOC):
 * - `ObserverWatchlistRefillPanel`: replacement explanations & 1-click heir/rival Watch / Dismiss
 * - `ObserverHeadlineDramasStrip`: server-ranked Top 3–5 Headline Dramas with watched/arc indicators
 * - `ObserverPacingSummaryStrip`: per-speed real-time pause spacing & Run Until cap/scope summary
 */

import type { CSSProperties } from "react";
import type {
  ObserverPausePacingMetaDto,
  ObserverRunUntilStateDto,
  ObserverWatchlistItemDto,
  ObserverWatchlistRefillDto,
} from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { formatRealm, type UiLang } from "../components/panel_styles.js";
import {
  formatRunUntilScopeLabel,
  normalizeRunUntilScope,
  projectObserverPausePacing,
} from "../overlays/observer_hud_projections.js";

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

function toLang(locale: string): UiLang {
  return locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
}

function formatRelationKind(kind: string, locale: string): string {
  switch (kind.trim().toLowerCase()) {
    case "heir":
      return obsText(locale, "Heir", "Hậu duệ", "子嗣");
    case "killer":
      return obsText(locale, "Killer", "Hung thủ", "仇敌");
    case "rival":
      return obsText(locale, "Rival", "Túc địch", "宿敌");
    case "disciple":
      return obsText(locale, "Disciple", "Đệ tử", "弟子");
    case "dao_lu":
      return obsText(locale, "Dao Companion", "Đạo lữ", "道侣");
    case "sect_peer":
      return obsText(locale, "Sect Peer", "Đồng môn", "同宗");
    default:
      return obsText(locale, "Successor", "Kế tiếp", "接替者");
  }
}

const STAGE_ROMAN = ["I", "II", "III", "IV"] as const;

const SECTION_BOX: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 5,
  padding: "6px 8px",
  borderRadius: 3,
  backgroundColor: "var(--ttd-parchment-light)",
  border: "1.5px solid var(--ttd-brass-bright)",
  color: "var(--ttd-ink-dark)",
};

const ROW_BOX: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 6,
  padding: "4px 6px",
  borderRadius: 2,
  backgroundColor: "var(--ttd-parchment-base)",
  border: "1px solid var(--ttd-sepia-line)",
};

const PILL_STYLE: CSSProperties = {
  padding: "0 5px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-tab-active-bg)",
  color: "var(--ttd-tab-active-fg)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 700,
  whiteSpace: "nowrap",
};

/** Renders `ObserverWatchlistRefillDto[]` explanations and 1-click heir/rival replacement suggestions (`T-080`). */
export function ObserverWatchlistRefillPanel({
  refills,
  watchedPersonIds,
  busy,
  locale,
  onWatchCandidate,
  onInspectPerson,
  onDismissRefill,
}: {
  readonly refills: readonly ObserverWatchlistRefillDto[];
  readonly watchedPersonIds: ReadonlySet<string>;
  readonly busy: boolean;
  readonly locale: string;
  readonly onWatchCandidate: (personId: string) => void;
  readonly onInspectPerson?: (personId: string) => void;
  readonly onDismissRefill: (fallenPersonId: string) => void;
}) {
  if (refills.length === 0) return null;
  const lang = toLang(locale);
  return (
    <div style={SECTION_BOX} data-testid="observer-watchlist-refill-panel">
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
        <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", letterSpacing: "0.04em", textTransform: "uppercase" }}>
          {obsText(locale, `Watchlist Refill Suggestions (${refills.length})`, `Gợi Ý Kế Thừa Theo Dõi (${refills.length})`, `关注接替建议 (${refills.length})`)}
        </strong>
      </div>
      {refills.map((refill) => (
        <div
          key={refill.fallen_person_id}
          data-testid={`watchlist-refill-card-${refill.fallen_person_id}`}
          style={{ display: "flex", flexDirection: "column", gap: 4, padding: "5px 6px", borderRadius: 2, backgroundColor: "var(--ttd-parchment-base)", border: "1px solid var(--ttd-sepia-line)" }}
        >
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
            <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap", minWidth: 0 }}>
              <strong style={{ fontSize: "var(--ttd-text-compact)" }}>{refill.fallen_person_name}</strong>
              {refill.death_year !== null && refill.death_year !== undefined && (
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {obsText(locale, `Y${refill.death_year}`, `N${refill.death_year}`, `第${refill.death_year}年`)}
                </span>
              )}
              <span style={PILL_STYLE}>
                {refill.auto_applied
                  ? obsText(locale, "Auto-Filled", "Tự Điền", "已自动接替")
                  : obsText(locale, "Suggested", "Gợi Ý", "待选接替")}
              </span>
            </div>
            <button
              type="button"
              disabled={busy}
              data-testid={`btn-refill-dismiss-${refill.fallen_person_id}`}
              aria-label={obsText(locale, `Dismiss refill for ${refill.fallen_person_name}`, `Bỏ qua gợi ý cho ${refill.fallen_person_name}`, `忽略${refill.fallen_person_name}的接替建议`)}
              onClick={() => onDismissRefill(refill.fallen_person_id)}
              style={{ border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-tab)", color: "var(--ttd-ink-dark)", borderRadius: 2, padding: "1px 6px", fontSize: "var(--ttd-text-xs)", fontWeight: 700, cursor: busy ? "not-allowed" : "pointer" }}
            >
              {obsText(locale, "Dismiss", "Ẩn", "忽略")}
            </button>
          </div>
          <div
            data-testid={`watchlist-refill-explanation-${refill.fallen_person_id}`}
            style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", lineHeight: 1.35 }}
          >
            {refill.explanation}
          </div>
          {refill.suggestions.length > 0 && (
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {refill.suggestions.map((cand) => {
                const alreadyWatched = watchedPersonIds.has(cand.person_id);
                return (
                  <div key={cand.person_id} data-testid={`watchlist-refill-candidate-${cand.person_id}`} style={ROW_BOX}>
                    <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 1 }}>
                      <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
                        <strong style={{ fontSize: "var(--ttd-text-xs)" }}>{cand.name}</strong>
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 700 }}>
                          {formatRelationKind(cand.relation_kind, locale)}
                        </span>
                        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                          · {formatRealm(cand.realm_index, lang)}
                        </span>
                      </div>
                      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{cand.reason}</span>
                    </div>
                    <div style={{ display: "inline-flex", alignItems: "center", gap: 4, flexShrink: 0 }}>
                      {onInspectPerson !== undefined && (
                        <button type="button" className="ttd-wood-btn" onClick={() => onInspectPerson(cand.person_id)}>
                          {obsText(locale, "Inspect", "Xem", "查看")}
                        </button>
                      )}
                      <button
                        type="button"
                        disabled={busy || alreadyWatched}
                        className={alreadyWatched ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
                        data-testid={`btn-refill-watch-${cand.person_id}`}
                        onClick={() => onWatchCandidate(cand.person_id)}
                      >
                        {alreadyWatched ? obsText(locale, "Watched", "Đã theo", "已关注") : obsText(locale, "Watch", "Theo dõi", "关注")}
                      </button>
                    </div>
                  </div>
                );
              })}
            </div>
          )}
        </div>
      ))}
    </div>
  );
}

/** Renders the server-ranked Top 3–5 Headline Dramas strip with watched & arc indicators (`T-080`). */
export function ObserverHeadlineDramasStrip({
  headlines,
  capReached,
  busy,
  locale,
  onInspectArc,
  onToggleWatchArc,
}: {
  readonly headlines: readonly ObserverWatchlistItemDto[];
  readonly capReached: boolean;
  readonly busy: boolean;
  readonly locale: string;
  readonly onInspectArc?: (arcId: string) => void;
  readonly onToggleWatchArc?: (arcId: string, watched: boolean) => void;
}) {
  if (headlines.length === 0) return null;
  const ranked = [...headlines]
    .sort((a, b) => (a.headline_rank ?? 99) - (b.headline_rank ?? 99))
    .slice(0, 5);

  return (
    <div style={SECTION_BOX} data-testid="observer-headline-dramas">
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
        <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", letterSpacing: "0.04em", textTransform: "uppercase" }}>
          {obsText(locale, `Top ${ranked.length} Headline Dramas`, `Top ${ranked.length} Biến Cố Tiêu Điểm`, `前 ${ranked.length} 焦灼大戏`)}
        </strong>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {obsText(locale, "Server-ranked", "Xếp hạng thế giới", "全界风云榜")}
        </span>
      </div>
      {ranked.map((arc, idx) => {
        const rank = arc.headline_rank ?? idx + 1;
        const stageIdx = Math.max(0, Math.min(3, (arc.stage ?? 1) - 1));
        const isWatched = arc.watched === true;
        return (
          <div key={arc.id} data-testid={`headline-drama-row-${arc.id}`} style={ROW_BOX}>
            <div style={{ display: "flex", alignItems: "center", gap: 6, flex: 1, minWidth: 0 }}>
              <span data-testid={`headline-drama-rank-${arc.id}`} style={PILL_STYLE}>
                #{rank}
              </span>
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
                  <strong style={{ fontSize: "var(--ttd-text-xs)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {arc.name}
                  </strong>
                  <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontWeight: 700 }}>
                    {STAGE_ROMAN[stageIdx]}
                  </span>
                  {arc.climax_imminent && (
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-cinnabar)", fontWeight: 700 }}>
                      {obsText(locale, "Climax", "Cao trào", "高潮")}
                    </span>
                  )}
                  {isWatched && (
                    <span
                      data-testid={`headline-drama-watched-${arc.id}`}
                      style={{ display: "inline-flex", alignItems: "center", gap: 2, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-jade)", fontWeight: 700 }}
                    >
                      <img src="/assets/icons/ui/badge_watch_star.png" alt="" width={12} height={12} />
                      {obsText(locale, "Watched", "Đang theo", "已关注")}
                    </span>
                  )}
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {arc.subtitle}
                </div>
              </div>
            </div>
            <div style={{ display: "inline-flex", alignItems: "center", gap: 4, flexShrink: 0 }}>
              {onInspectArc !== undefined && (
                <button type="button" className="ttd-wood-btn" onClick={() => onInspectArc(arc.id)}>
                  {obsText(locale, "Details", "Chi tiết", "详情")}
                </button>
              )}
              {onToggleWatchArc !== undefined && (
                <button
                  type="button"
                  className={isWatched ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
                  disabled={busy || (!isWatched && capReached)}
                  data-testid={`btn-headline-watch-${arc.id}`}
                  onClick={() => onToggleWatchArc(arc.id, !isWatched)}
                >
                  {isWatched ? obsText(locale, "Unwatch", "Bỏ", "取消") : obsText(locale, "Watch", "Theo", "关注")}
                </button>
              )}
            </div>
          </div>
        );
      })}
    </div>
  );
}

/** Displays per-speed real-time auto-pause spacing & Run-Until cap/scope metadata in Auto-Pause tab (`T-080`). */
export function ObserverPacingSummaryStrip({
  pausePacing,
  runUntil,
  locale,
}: {
  readonly pausePacing: ObserverPausePacingMetaDto | null | undefined;
  readonly runUntil: ObserverRunUntilStateDto | null | undefined;
  readonly locale: string;
}) {
  if (!pausePacing) return null;
  const lang = toLang(locale);
  const projected = projectObserverPausePacing(pausePacing, pausePacing.active_speed, lang);
  const scopeLabel = formatRunUntilScopeLabel(normalizeRunUntilScope(runUntil?.scope ?? pausePacing.run_until_scope), lang);
  const activeCap = runUntil?.cap_seasons ?? projected.activeCap;

  return (
    <div style={SECTION_BOX} data-testid="observer-pacing-meta">
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
        <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", letterSpacing: "0.04em", textTransform: "uppercase" }}>
          {obsText(locale, "Real-Time Pause Pacing", "Nhịp Tạm Dừng Thực Tế", "实时暂停节律")}
        </strong>
        <span style={PILL_STYLE} data-testid="observer-pacing-active-gap">
          {projected.activeSpeed} · {projected.minGapSeconds}s {obsText(locale, "min gap", "cách tối thiểu", "最小间隔")}
        </span>
      </div>
      <div style={{ display: "flex", flexWrap: "wrap", gap: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>
        {projected.speedRows.map((row) => (
          <span
            key={row.speed}
            data-testid={`observer-pacing-speed-${row.speed}`}
            style={{
              padding: "1px 6px",
              borderRadius: 2,
              border: row.speed === projected.activeSpeed ? "1px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-sepia-line)",
              backgroundColor: row.speed === projected.activeSpeed ? "var(--ttd-tab-active-bg)" : "var(--ttd-parchment-base)",
              color: row.speed === projected.activeSpeed ? "var(--ttd-tab-active-fg)" : "var(--ttd-ink-dark)",
              fontWeight: row.speed === projected.activeSpeed ? 700 : 500,
            }}
          >
            {row.speed}: {Math.round(row.minGapMs / 1000)}s
          </span>
        ))}
      </div>
      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.35 }}>
        {obsText(
          locale,
          `Follow-up story bypass: ${projected.followupWindowSeasons}s window · VIP reliable pause: ${projected.vipStarThreshold}★ · Run Until cap: ${activeCap}s (${scopeLabel})`,
          `Bỏ qua hồi chiêu tình tiết nối tiếp: ${projected.followupWindowSeasons} mùa · Ưu tiên VIP: ${projected.vipStarThreshold}★ · Giới hạn Chạy Tới: ${activeCap} mùa (${scopeLabel})`,
          `连贯剧情豁免冷却：${projected.followupWindowSeasons} 季 · VIP 必停：${projected.vipStarThreshold}★ · 运行上限：${activeCap} 季（${scopeLabel}）`,
        )}
      </div>
    </div>
  );
}
