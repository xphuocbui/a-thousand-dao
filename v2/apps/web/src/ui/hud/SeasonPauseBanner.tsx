/**
 * Non-blocking coalesced Season Pause Banner and Fast-Forward Recap sheet
 * ported from v1 `src/ui/hud/season_pause_banner.gd`.
 *
 * Restores v1 parity:
 * - 36x36 brass category medallion sockets & optional 36x36 actor portrait medallions
 *   (with grayscale dead state)
 * - Uppercase category eyebrow
 * - Dedicated `[Map]` fly-to CTA (`tile` -> `onLocateTile`)
 * - Run-Until stop-reason subtitle (`payload.runUntilReason`)
 * - Linked-outcome spoiler deferral: suppresses death/succession rows linked to an
 *   unrevealed duel while spoiler-safe mode is active
 */

import { useEffect, useState, type CSSProperties } from "react";
import type {
  ObserverPausePacingMetaDto,
  SeclusionDigestDto,
  SeclusionSeasonReceiptDto,
} from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { SeclusionDigestPanel } from "./SeclusionDigestPanel.js";
import { formatSeclusionVerbLabel, formatSeclusionWakeReason } from "./seclusion_digest_format.js";

function spText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

export interface PauseEventRow {
  readonly id: string;
  readonly triggerKey: string;
  readonly headline: string;
  readonly detail?: string;
  readonly categoryLabel?: string;
  readonly isDuel?: boolean;
  readonly linkedDuelId?: string;
  readonly actorPortraitUrl?: string;
  readonly actorDead?: boolean;
  readonly tile?: readonly [number, number];
  readonly spoilerText?: string;
  readonly replayId?: string;
  readonly entityKind?: "npc" | "sect" | "place" | "arc";
  readonly entityId?: string;
  /** True when active-story follow-up bypassed normal story pacing cooldown (`T-080`). */
  readonly followupBypass?: boolean;
  /** True when triggered by a 2-star VIP watched target (`T-080`). */
  readonly vipPriority?: boolean;
  /** Recommended real-time minimum pause spacing in milliseconds (`T-080`). */
  readonly minRealtimeGapMs?: number;
  /** Associated emergent drama arc ID (`T-080`). */
  readonly arcId?: string;
}

export interface SeasonPausePayload {
  readonly seasonLabel: string;
  readonly title?: string;
  readonly runUntilReason?: string;
  readonly events: readonly PauseEventRow[];
  readonly recap?: readonly PauseEventRow[];
  readonly spoilerSafeDefault?: boolean;
  /** Authoritative 3–5 line seclusion digest for multi-season cultivation/retreat loops (`T-059`). */
  readonly seclusionDigest?: SeclusionDigestDto | null;
  /** Optional per-season receipt timeline accumulated across a seclusion loop (`T-059`). */
  readonly seasonReceipts?: readonly SeclusionSeasonReceiptDto[] | null;
  /** Per-speed real-time auto-pause spacing & Run-Until cap metadata (`T-080`). */
  readonly pacingMeta?: ObserverPausePacingMetaDto | null;
}

export interface SeasonPauseBannerProps {
  readonly payload: SeasonPausePayload | null;
  readonly compact?: boolean;
  readonly locale?: string;
  readonly onResume: () => void;
  readonly onStep: () => void;
  readonly onSpectate?: (replayId: string) => void;
  readonly onInspectEntity?: (kind: string, entityId: string) => void;
  readonly onLocateTile?: (tile: readonly [number, number]) => void;
  readonly onToggleSpoilerSafe?: (enabled: boolean) => void;
  readonly onDismiss: () => void;
}

const MAX_ROWS = 8;
const MAX_RECAP_ROWS = 10;

const CATEGORY_ICON_BY_TRIGGER: Readonly<Record<string, string>> = {
  watched_npc_death: "/assets/icons/ui/badge_cat_death.png",
  watched_npc_duel: "/assets/icons/ui/badge_cat_duel.png",
  world_realm_ascension_hoa_than_plus: "/assets/icons/ui/badge_cat_realm.png",
  watched_sect_war_or_treaty: "/assets/icons/ui/badge_war_banner.png",
  watched_sect_succession_or_rebellion: "/assets/icons/ui/badge_cat_era.png",
  world_catastrophe_or_cycle: "/assets/icons/ui/badge_cat_relic.png",
  watched_npc_arc_climax: "/assets/icons/ui/seal_thien_dao.png",
  watched_betrayal: "/assets/icons/ui/badge_cat_bond.png",
  watched_milestone: "/assets/icons/ui/badge_cat_realm.png",
  watched_npc_realm_breakthrough: "/assets/icons/ui/badge_cat_realm.png",
  watched_npc_major_bond: "/assets/icons/ui/badge_cat_bond.png",
  watched_arc_stage_advance: "/assets/icons/ui/seal_thien_dao.png",
  world_artifact_forged_or_claimed: "/assets/icons/ui/badge_cat_relic.png",
  world_era_change: "/assets/icons/ui/badge_cat_era.png",
  era_shift: "/assets/icons/ui/badge_cat_era.png",
  great_power_shift: "/assets/icons/ui/medal_rank_1_gold.png",
  run_until_target_reached: "/assets/icons/ui/badge_clock_run_until.png",
};

const PANEL_STYLE: CSSProperties = {
  display: "flex", flexDirection: "column", gap: 8, maxWidth: 690, minWidth: 320, maxHeight: 450,
  boxSizing: "border-box", overflow: "hidden",
  padding: "10px 12px", borderRadius: 5, backgroundColor: "var(--ttd-parchment-base)",
  border: "2px solid var(--ttd-brass-bright)", boxShadow: "0 10px 26px var(--ttd-shadow)",
  color: "var(--ttd-ink-dark)", fontFamily: "var(--ttd-font-body)", pointerEvents: "auto",
};
const DOCKED_PILL_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", gap: 6, height: 36, padding: "0 10px", borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-translucent)", border: "1.5px solid var(--ttd-brass-bright)",
  color: "var(--ttd-gold-text)", fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-compact)",
  boxShadow: "0 6px 16px var(--ttd-shadow)", pointerEvents: "auto",
};
const HEADER_STYLE: CSSProperties = { display: "flex", alignItems: "center", gap: 8, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 6 };
const ROW_CARD_STYLE: CSSProperties = {
  display: "flex", alignItems: "flex-start", gap: 8, padding: "6px 8px", borderRadius: 3,
  backgroundColor: "var(--ttd-parchment-light)", border: "1px solid var(--ttd-parchment-border)",
};
const TAB_STYLE: CSSProperties = {
  padding: "3px 10px", borderRadius: 3, border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-tab)", color: "var(--ttd-ink-dark)", fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-caption)", fontWeight: 600, cursor: "pointer",
};
const TAB_ACTIVE_STYLE: CSSProperties = { ...TAB_STYLE, backgroundColor: "var(--ttd-tab-active-bg)", borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-tab-active-fg)" };
const SMALL_BTN_STYLE: CSSProperties = {
  padding: "3px 8px", borderRadius: 3, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-tab)",
  color: "var(--ttd-ink-dark)", fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-caption)", fontWeight: 600, cursor: "pointer", whiteSpace: "nowrap",
};
const PRIMARY_BTN_STYLE: CSSProperties = { ...SMALL_BTN_STYLE, backgroundColor: "var(--ttd-crimson-lacquer)", borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-gold-text)" };

/** Filters out duel-linked death/succession rows while their duel remains spoiler-masked (`season_pause_banner.gd:1049-1193`). */
export function filterSpoilerDeferredRows(
  rows: readonly PauseEventRow[],
  spoilerSafe: boolean,
  revealedIds: ReadonlySet<string>,
): { readonly visible: readonly PauseEventRow[]; readonly deferredCount: number } {
  if (!spoilerSafe) return { visible: rows, deferredCount: 0 };
  const unrevealedDuelIds = new Set(rows.filter((r) => r.isDuel && !revealedIds.has(r.id)).map((r) => r.id));
  if (unrevealedDuelIds.size === 0) return { visible: rows, deferredCount: 0 };
  const visible: PauseEventRow[] = [];
  let deferredCount = 0;
  for (const row of rows) {
    const isLinkedDeathOrSuccession =
      (row.linkedDuelId !== undefined && unrevealedDuelIds.has(row.linkedDuelId)) ||
      (!row.isDuel && (row.triggerKey === "watched_npc_death" || row.triggerKey === "watched_sect_succession_or_rebellion") && row.entityId !== undefined && rows.some((d) => d.isDuel && unrevealedDuelIds.has(d.id) && d.entityId === row.entityId));
    if (isLinkedDeathOrSuccession) {
      deferredCount += 1;
      continue;
    }
    visible.push(row);
  }
  return { visible, deferredCount };
}

/** Coalesced Season Pause Banner with 36px brass medallions, portraits, `[Map]` locate & spoiler deferral. */
export function SeasonPauseBanner({
  payload, compact = false, locale = "en", onResume, onStep, onSpectate, onInspectEntity, onLocateTile, onToggleSpoilerSafe, onDismiss,
}: SeasonPauseBannerProps) {
  const payloadHasSeclusionDigest = payload?.seclusionDigest !== undefined && payload?.seclusionDigest !== null;
  const [docked, setDocked] = useState(compact && !payloadHasSeclusionDigest);
  const [tab, setTab] = useState<"season" | "recap">("season");
  const [overflowOpen, setOverflowOpen] = useState(false);
  const [spoilerSafe, setSpoilerSafe] = useState(payload?.spoilerSafeDefault ?? false);
  const [revealedIds, setRevealedIds] = useState<ReadonlySet<string>>(() => new Set());
  const payloadKey = payload !== null
    ? `${payload.seasonLabel}|${payload.seclusionDigest?.verb ?? ""}:${payload.seclusionDigest?.seasons_elapsed ?? 0}|${payload.events.map((e) => e.id).join(",")}|${(payload.recap ?? []).map((r) => r.id).join(",")}`
    : "";
  const payloadHasRecapOnly = payload !== null && payload.events.length === 0 && (payload.recap?.length ?? 0) > 0;

  useEffect(() => {
    setDocked(compact && !payloadHasSeclusionDigest);
    setTab(payloadHasRecapOnly ? "recap" : "season");
    setOverflowOpen(false);
    setRevealedIds(new Set());
  }, [compact, payloadHasRecapOnly, payloadHasSeclusionDigest, payloadKey]);

  useEffect(() => {
    if (payload?.spoilerSafeDefault !== undefined) setSpoilerSafe(payload.spoilerSafeDefault);
  }, [payloadKey, payload?.spoilerSafeDefault]);

  if (payload === null) return null;

  const hasSeclusionDigest = payload.seclusionDigest !== undefined && payload.seclusionDigest !== null;
  const hasRecap = (payload.recap?.length ?? 0) > 0;
  const rawRows = tab === "recap" && hasRecap ? (payload.recap ?? []) : payload.events;
  const isMortalSeclusionOnly = hasSeclusionDigest && rawRows.length === 0;
  const { visible: filteredRows, deferredCount } = filterSpoilerDeferredRows(rawRows, spoilerSafe, revealedIds);
  const cap = tab === "recap" ? MAX_RECAP_ROWS : MAX_ROWS;
  const shown = overflowOpen ? filteredRows : filteredRows.slice(0, cap);
  const hiddenCount = Math.max(0, filteredRows.length - cap);
  const pacingMeta = payload.pacingMeta ?? null;
  const pacingGapSec = pacingMeta !== null ? Math.max(1, Math.round(pacingMeta.active_min_gap_ms / 1000)) : null;

  const toggleReveal = (id: string): void => {
    setRevealedIds((prev) => { const next = new Set(prev); next.add(id); return next; });
  };

  if (docked) {
    const dockedTitle = isMortalSeclusionOnly && payload.seclusionDigest
      ? `${payload.title ?? formatSeclusionVerbLabel(payload.seclusionDigest.verb, locale)} · ${payload.seasonLabel}`
      : `${payload.seasonLabel} (${filteredRows.length})`;
    return (
      <div style={DOCKED_PILL_STYLE} data-testid="season-pause-banner-pill" role="status">
        <img src="/assets/icons/ui/badge_clock_pause.png" alt="" width={16} height={16} />
        <button type="button" style={{ ...SMALL_BTN_STYLE, backgroundColor: "transparent", borderColor: "var(--ttd-brass-line)", color: "var(--ttd-gold-text)" }} onClick={() => setDocked(false)} data-testid="season-pause-expand">
          {dockedTitle}
        </button>
        {isMortalSeclusionOnly ? (
          <button type="button" style={PRIMARY_BTN_STYLE} onClick={onDismiss} data-testid="season-pause-continue">
            {spText(locale, "Continue", "Tiếp tục", "继续")}
          </button>
        ) : (
          <button type="button" style={PRIMARY_BTN_STYLE} onClick={onResume} data-testid="season-pause-resume">
            {spText(locale, "Resume", "Tiếp tục", "继续")}
          </button>
        )}
      </div>
    );
  }

  const panelDynamicStyle: CSSProperties = compact
    ? hasSeclusionDigest
      ? { ...PANEL_STYLE, gap: 5, padding: "6px 10px", maxHeight: "min(280px, calc(100vh - 440px))" }
      : { ...PANEL_STYLE, maxHeight: "min(216px, calc(100vh - 504px))" }
    : PANEL_STYLE;

  const headerIconUrl =
    isMortalSeclusionOnly && payload.seclusionDigest && (payload.seclusionDigest.levels_gained > 0 || payload.seclusionDigest.realm_changed)
      ? "/assets/icons/ui/medallion_breakthrough.png"
      : "/assets/icons/ui/medallion_world_happenings.png";
  const headerTitle = isMortalSeclusionOnly && payload.seclusionDigest
    ? (payload.title ?? formatSeclusionVerbLabel(payload.seclusionDigest.verb, locale))
    : (payload.title ?? spText(locale, "Paused on Events", "Tạm dừng theo mùa", "因事件暂停"));

  return (
    <section
      className="ttd-parchment-window"
      style={panelDynamicStyle}
      role="region"
      aria-live="polite"
      aria-label={headerTitle}
      data-testid="season-pause-banner"
    >
      <div style={compact && isMortalSeclusionOnly ? { ...HEADER_STYLE, paddingBottom: 4, gap: 6 } : HEADER_STYLE}>
        <img src={headerIconUrl} alt="" width={compact && isMortalSeclusionOnly ? 24 : 28} height={compact && isMortalSeclusionOnly ? 24 : 28} style={{ objectFit: "contain" }} />
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
            <span
              data-testid={isMortalSeclusionOnly ? "seclusion-digest-verb" : undefined}
              style={{ fontFamily: "var(--ttd-font-heading)", fontWeight: 700, fontSize: compact && isMortalSeclusionOnly ? "var(--ttd-text-compact)" : "var(--ttd-text-body)", color: "var(--ttd-ink-dark)" }}
            >
              {headerTitle}
            </span>
            {isMortalSeclusionOnly && payload.seclusionDigest && (
              <span
                data-testid="seclusion-digest-seasons"
                style={{
                  padding: "0 6px",
                  borderRadius: 2,
                  backgroundColor: "var(--ttd-tab-active-bg)",
                  border: "1px solid var(--ttd-brass-bright)",
                  color: "var(--ttd-tab-active-fg)",
                  fontSize: "var(--ttd-text-xs)",
                  fontWeight: 700,
                }}
              >
                {spText(
                  locale,
                  `${payload.seclusionDigest.seasons_elapsed} season${payload.seclusionDigest.seasons_elapsed === 1 ? "" : "s"}`,
                  `${payload.seclusionDigest.seasons_elapsed} mùa`,
                  `${payload.seclusionDigest.seasons_elapsed} 季`,
                )}
              </span>
            )}
          </div>
          <div style={{ fontSize: compact && isMortalSeclusionOnly ? "var(--ttd-text-xs)" : "var(--ttd-text-caption)", color: "var(--ttd-ink-muted)" }}>
            {payload.seasonLabel}
            {isMortalSeclusionOnly && payload.seclusionDigest && (
              <span data-testid="seclusion-digest-wake" style={{ marginLeft: 8, color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                · {spText(locale, "Wake", "Tỉnh lại", "出关")}: {formatSeclusionWakeReason(payload.seclusionDigest.wake_reason, locale)}
              </span>
            )}
            {payload.runUntilReason !== undefined && payload.runUntilReason.length > 0 && (
              <span data-testid="season-pause-run-until-reason" style={{ marginLeft: 8, color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                · {payload.runUntilReason}
              </span>
            )}
            {pacingMeta !== null && pacingGapSec !== null && (
              <span data-testid="season-pause-pacing-meta" style={{ marginLeft: 8, color: "var(--ttd-ink-muted)", fontWeight: 600 }}>
                · {pacingMeta.active_speed} ({pacingGapSec}s {spText(locale, "gap", "giãn cách", "间隔")} · {pacingMeta.active_run_until_cap}s {spText(locale, "cap", "giới hạn", "上限")})
              </span>
            )}
          </div>
        </div>
        <button type="button" style={SMALL_BTN_STYLE} onClick={() => setDocked(true)} aria-label={spText(locale, "Dock", "Thu gọn", "收起")}>—</button>
        <button type="button" style={SMALL_BTN_STYLE} onClick={onDismiss} aria-label={spText(locale, "Dismiss", "Đóng", "忽略")} data-testid="season-pause-dismiss">×</button>
      </div>

      {hasSeclusionDigest && payload.seclusionDigest && (
        <div style={{ flex: rawRows.length === 0 ? 1 : undefined, minHeight: 0, overflowY: "auto" }}>
          <SeclusionDigestPanel
            digest={payload.seclusionDigest}
            seasonReceipts={payload.seasonReceipts ?? null}
            compact={compact}
            hideHeader={isMortalSeclusionOnly}
            locale={locale}
          />
        </div>
      )}

      {(hasRecap || rawRows.length > 0) && (
        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          {hasRecap && (
            <>
              <button type="button" style={tab === "season" ? TAB_ACTIVE_STYLE : TAB_STYLE} onClick={() => setTab("season")}>
                {spText(locale, "This Season", "Mùa này", "本季")} ({payload.events.length})
              </button>
              <button type="button" style={tab === "recap" ? TAB_ACTIVE_STYLE : TAB_STYLE} onClick={() => setTab("recap")}>
                {spText(locale, "While You Watched", "Tổng kết", "观想期间")} ({payload.recap?.length ?? 0})
              </button>
            </>
          )}
          <label style={{ marginLeft: "auto", display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-caption)", color: "var(--ttd-ink-muted)", cursor: "pointer" }}>
            <input type="checkbox" checked={spoilerSafe} onChange={(ev) => { setSpoilerSafe(ev.target.checked); onToggleSpoilerSafe?.(ev.target.checked); }} />
            <span>{spText(locale, "Spoiler-safe duels", "Ẩn kết quả đấu pháp", "隐藏斗法结果")}</span>
          </label>
        </div>
      )}

      {deferredCount > 0 && (
        <div data-testid="season-pause-deferred-notice" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontStyle: "italic" }}>
          {spText(locale, `${deferredCount} linked outcome(s) hidden until duel is revealed or spectated.`, `${deferredCount} kết quả liên quan đang tạm ẩn cho đến khi xem đấu pháp.`, `已隐藏 ${deferredCount} 条关联战果，待揭晓或观战后显示。`)}
        </div>
      )}

      {shown.length > 0 && (
        <div style={{ flex: 1, minHeight: 0, overflowY: "auto", display: "flex", flexDirection: "column", gap: 5, maxHeight: 270 }}>
        {shown.map((ev) => {
          const iconUrl = CATEGORY_ICON_BY_TRIGGER[ev.triggerKey] ?? "/assets/icons/ui/status_star.png";
          const masked = Boolean(ev.isDuel && spoilerSafe && !revealedIds.has(ev.id));
          const eyebrow = (ev.categoryLabel ?? ev.triggerKey.replace(/_/g, " ")).toUpperCase();
          return (
            <div key={ev.id} style={ROW_CARD_STYLE} data-testid={`pause-event-${ev.id}`}>
              <span className="ttd-kit-crest-socket" style={{ width: 36, height: 36, flexShrink: 0 }} data-testid={`pause-medallion-${ev.id}`}>
                <img src={iconUrl} alt="" width={22} height={22} style={{ objectFit: "contain" }} />
              </span>
              {ev.actorPortraitUrl !== undefined && ev.actorPortraitUrl.length > 0 && (
                <span className="ttd-kit-crest-socket" style={{ width: 36, height: 36, flexShrink: 0, overflow: "hidden" }} data-testid={`pause-portrait-${ev.id}`}>
                  <img
                    src={ev.actorPortraitUrl}
                    alt=""
                    width={34}
                    height={34}
                    style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", filter: ev.actorDead ? "grayscale(1)" : "none" }}
                  />
                </span>
              )}
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                  <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, letterSpacing: "0.06em", color: "var(--ttd-ink-gilt)" }} data-testid={`pause-eyebrow-${ev.id}`}>
                    {eyebrow}
                  </span>
                  {ev.vipPriority === true && (
                    <span
                      data-testid={`pause-vip-${ev.id}`}
                      style={{ padding: "0 4px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-tab-active-bg)", color: "var(--ttd-tab-active-fg)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}
                    >
                      {spText(locale, "VIP ★★", "VIP ★★", "焦点 ★★")}
                    </span>
                  )}
                  {ev.followupBypass === true && (
                    <span
                      data-testid={`pause-followup-${ev.id}`}
                      style={{ padding: "0 4px", borderRadius: 2, border: "1px solid var(--ttd-delta-pos)", backgroundColor: "var(--ttd-delta-pos-bg)", color: "var(--ttd-delta-pos)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}
                    >
                      {spText(locale, "Follow-up", "Tiếp diễn", "后续")}
                    </span>
                  )}
                </div>
                <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 600 }}>
                  {masked ? spText(locale, "A duel unfolded (outcome hidden)", "Một trận quyết đấu đã diễn ra (đang ẩn kết quả)", "一场斗法已发生（结果已隐藏）") : ev.headline}
                </div>
                {!masked && ev.detail !== undefined && ev.detail.length > 0 && (
                  <div style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-ink-muted)", marginTop: 1 }}>{ev.detail}</div>
                )}
                {masked && ev.spoilerText !== undefined && (
                  <div style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-ink-gilt)", marginTop: 1 }}>{ev.spoilerText}</div>
                )}
              </div>
              <div style={{ display: "flex", gap: 4, flexShrink: 0, flexWrap: "wrap", justifyContent: "flex-end" }}>
                {ev.tile !== undefined && onLocateTile !== undefined && (
                  <button type="button" style={SMALL_BTN_STYLE} data-testid={`btn-pause-map-${ev.id}`} onClick={() => onLocateTile(ev.tile!)}>
                    {spText(locale, "Map", "Bản đồ", "地图")}
                  </button>
                )}
                {masked && (
                  <button type="button" style={SMALL_BTN_STYLE} data-testid={`btn-pause-reveal-${ev.id}`} onClick={() => toggleReveal(ev.id)}>
                    {spText(locale, "Reveal", "Hiện", "显示")}
                  </button>
                )}
                {ev.replayId !== undefined && ev.replayId.length > 0 && onSpectate !== undefined && (
                  <button type="button" style={SMALL_BTN_STYLE} onClick={() => onSpectate(ev.replayId!)}>
                    {spText(locale, "Spectate", "Quan chiến", "观战")}
                  </button>
                )}
                {ev.entityKind !== undefined && ev.entityId !== undefined && onInspectEntity !== undefined && (
                  <button type="button" style={SMALL_BTN_STYLE} onClick={() => onInspectEntity(ev.entityKind!, ev.entityId!)}>
                    {spText(locale, "Inspect", "Xem", "查看")}
                  </button>
                )}
              </div>
            </div>
          );
        })}
        </div>
      )}

      <div style={{ display: "flex", alignItems: "center", gap: 6, borderTop: "1px solid var(--ttd-parchment-border)", paddingTop: compact && isMortalSeclusionOnly ? 4 : 6 }}>
        {hiddenCount > 0 && (
          <button type="button" style={SMALL_BTN_STYLE} onClick={() => setOverflowOpen((v) => !v)} data-testid="season-pause-overflow">
            {overflowOpen ? spText(locale, "Show less", "Thu gọn", "收起") : `+${hiddenCount} ${spText(locale, "more", "khác", "更多")}`}
          </button>
        )}
        <div style={{ marginLeft: "auto", display: "flex", gap: 6 }}>
          {isMortalSeclusionOnly ? (
            <button type="button" style={PRIMARY_BTN_STYLE} onClick={onDismiss} data-testid="season-pause-continue">
              {spText(locale, "Continue", "Tiếp tục", "继续")}
            </button>
          ) : (
            <>
              <button type="button" style={SMALL_BTN_STYLE} onClick={onStep} data-testid="season-pause-step">
                {spText(locale, "Step +1", "+1 Mùa", "+1 季")}
              </button>
              <button type="button" style={PRIMARY_BTN_STYLE} onClick={onResume} data-testid="season-pause-resume">
                {spText(locale, "Resume", "Tiếp tục", "继续")}
              </button>
            </>
          )}
        </div>
      </div>
    </section>
  );
}
