/**
 * Non-blocking coalesced Season Pause Banner and Fast-Forward Recap sheet
 * ported from v1 `src/ui/hud/season_pause_banner.gd`.
 *
 * Strictly uses Song-Ming Rosewood + Warm Parchment CSS vars (zero raw `#hex`)
 * and verified `/assets/icons/ui/` painted badges.
 */

import { useState, type CSSProperties } from "react";

export interface PauseEventRow {
  readonly id: string;
  readonly triggerKey: string;
  readonly headline: string;
  readonly detail?: string;
  readonly categoryLabel?: string;
  readonly isDuel?: boolean;
  readonly spoilerText?: string;
  readonly replayId?: string;
  readonly entityKind?: "npc" | "sect" | "place" | "arc";
  readonly entityId?: string;
}

export interface SeasonPausePayload {
  readonly seasonLabel: string;
  readonly title?: string;
  readonly events: readonly PauseEventRow[];
  readonly recap?: readonly PauseEventRow[];
  readonly spoilerSafeDefault?: boolean;
}

export interface SeasonPauseBannerProps {
  readonly payload: SeasonPausePayload | null;
  readonly compact?: boolean;
  readonly locale?: string;
  readonly onResume: () => void;
  readonly onStep: () => void;
  readonly onSpectate?: (replayId: string) => void;
  readonly onInspectEntity?: (kind: string, entityId: string) => void;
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
  display: "flex",
  flexDirection: "column",
  gap: 8,
  maxWidth: 680,
  minWidth: 320,
  maxHeight: 440,
  padding: "10px 12px",
  borderRadius: 5,
  backgroundColor: "var(--ttd-parchment-base)",
  border: "2px solid var(--ttd-brass-bright)",
  boxShadow: "0 10px 26px var(--ttd-shadow)",
  color: "var(--ttd-ink-dark)",
  fontFamily: "var(--ttd-font-body)",
  pointerEvents: "auto",
};

const DOCKED_PILL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 6,
  height: 36,
  padding: "0 10px",
  borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-translucent)",
  border: "1.5px solid var(--ttd-brass-bright)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  boxShadow: "0 6px 16px var(--ttd-shadow)",
  pointerEvents: "auto",
};

const HEADER_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 8,
  borderBottom: "1px solid var(--ttd-sepia-line)",
  paddingBottom: 6,
};

const ROW_CARD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "flex-start",
  gap: 8,
  padding: "6px 8px",
  borderRadius: 3,
  backgroundColor: "var(--ttd-parchment-light)",
  border: "1px solid var(--ttd-parchment-border)",
};

const TAB_STYLE: CSSProperties = {
  padding: "3px 10px",
  borderRadius: 3,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-tab)",
  color: "var(--ttd-ink-dark)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-caption)",
  fontWeight: 600,
  cursor: "pointer",
};

const TAB_ACTIVE_STYLE: CSSProperties = {
  ...TAB_STYLE,
  backgroundColor: "var(--ttd-tab-active-bg)",
  borderColor: "var(--ttd-brass-bright)",
  color: "var(--ttd-tab-active-fg)",
};

const SMALL_BTN_STYLE: CSSProperties = {
  padding: "3px 8px",
  borderRadius: 3,
  border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-tab)",
  color: "var(--ttd-ink-dark)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-caption)",
  fontWeight: 600,
  cursor: "pointer",
  whiteSpace: "nowrap",
};

const PRIMARY_BTN_STYLE: CSSProperties = {
  ...SMALL_BTN_STYLE,
  backgroundColor: "var(--ttd-crimson-lacquer)",
  borderColor: "var(--ttd-brass-bright)",
  color: "var(--ttd-gold-text)",
};

/** Coalesced Season Pause Banner with overflow folding, spoiler-safe duels, and recap tab. */
export function SeasonPauseBanner({
  payload,
  compact = false,
  locale = "en",
  onResume,
  onStep,
  onSpectate,
  onInspectEntity,
  onToggleSpoilerSafe,
  onDismiss,
}: SeasonPauseBannerProps) {
  const [docked, setDocked] = useState(compact);
  const [tab, setTab] = useState<"season" | "recap">("season");
  const [overflowOpen, setOverflowOpen] = useState(false);
  const [spoilerSafe, setSpoilerSafe] = useState(payload?.spoilerSafeDefault ?? false);
  const [revealedIds, setRevealedIds] = useState<ReadonlySet<string>>(() => new Set());

  if (payload === null) {
    return null;
  }

  const hasRecap = (payload.recap?.length ?? 0) > 0;
  const activeRows = tab === "recap" && hasRecap ? (payload.recap ?? []) : payload.events;
  const cap = tab === "recap" ? MAX_RECAP_ROWS : MAX_ROWS;
  const shown = overflowOpen ? activeRows : activeRows.slice(0, cap);
  const hiddenCount = Math.max(0, activeRows.length - cap);

  const toggleReveal = (id: string): void => {
    setRevealedIds((prev) => {
      const next = new Set(prev);
      next.add(id);
      return next;
    });
  };

  if (docked) {
    return (
      <div style={DOCKED_PILL_STYLE} data-testid="season-pause-banner-pill" role="status">
        <img src="/assets/icons/ui/badge_clock_pause.png" alt="" width={16} height={16} />
        <button
          type="button"
          style={{ ...SMALL_BTN_STYLE, backgroundColor: "transparent", borderColor: "var(--ttd-brass-line)", color: "var(--ttd-gold-text)" }}
          onClick={() => setDocked(false)}
          data-testid="season-pause-expand"
        >
          {payload.seasonLabel} ({activeRows.length})
        </button>
        <button type="button" style={PRIMARY_BTN_STYLE} onClick={onResume} data-testid="season-pause-resume">
          {locale === "vi" ? "Tiếp tục" : "Resume"}
        </button>
      </div>
    );
  }

  return (
    <section
      style={PANEL_STYLE}
      role="region"
      aria-live="polite"
      aria-label={payload.title ?? payload.seasonLabel}
      data-testid="season-pause-banner"
    >
      <div style={HEADER_STYLE}>
        <img src="/assets/icons/ui/medallion_world_happenings.png" alt="" width={26} height={26} style={{ objectFit: "contain" }} />
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontWeight: 700, fontSize: "var(--ttd-text-body)", color: "var(--ttd-ink-dark)" }}>
            {payload.title ?? (locale === "vi" ? "Tạm dừng theo mùa" : "Paused on Events")}
          </div>
          <div style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-ink-muted)" }}>
            {payload.seasonLabel}
          </div>
        </div>
        <button type="button" style={SMALL_BTN_STYLE} onClick={() => setDocked(true)} title={locale === "vi" ? "Thu gọn" : "Dock"}>
          —
        </button>
        <button type="button" style={SMALL_BTN_STYLE} onClick={onDismiss} aria-label="Dismiss" data-testid="season-pause-dismiss">
          ×
        </button>
      </div>

      <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
        {hasRecap && (
          <>
            <button type="button" style={tab === "season" ? TAB_ACTIVE_STYLE : TAB_STYLE} onClick={() => setTab("season")}>
              {locale === "vi" ? "Mùa này" : "This Season"} ({payload.events.length})
            </button>
            <button type="button" style={tab === "recap" ? TAB_ACTIVE_STYLE : TAB_STYLE} onClick={() => setTab("recap")}>
              {locale === "vi" ? "Tổng kết" : "While You Watched"} ({payload.recap?.length ?? 0})
            </button>
          </>
        )}
        <label style={{ marginLeft: "auto", display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-caption)", color: "var(--ttd-ink-muted)", cursor: "pointer" }}>
          <input
            type="checkbox"
            checked={spoilerSafe}
            onChange={(ev) => {
              setSpoilerSafe(ev.target.checked);
              onToggleSpoilerSafe?.(ev.target.checked);
            }}
          />
          <span>{locale === "vi" ? "Ẩn kết quả đấu pháp" : "Spoiler-safe duels"}</span>
        </label>
      </div>

      <div style={{ flex: 1, overflowY: "auto", display: "flex", flexDirection: "column", gap: 5, maxHeight: 270 }}>
        {shown.map((ev) => {
          const iconUrl = CATEGORY_ICON_BY_TRIGGER[ev.triggerKey] ?? "/assets/icons/ui/status_star.png";
          const masked = Boolean(ev.isDuel && spoilerSafe && !revealedIds.has(ev.id));
          return (
            <div key={ev.id} style={ROW_CARD_STYLE} data-testid={`pause-event-${ev.id}`}>
              <img src={iconUrl} alt="" width={20} height={20} style={{ objectFit: "contain", flexShrink: 0, marginTop: 1 }} />
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 600 }}>
                  {masked ? (locale === "vi" ? "Một trận quyết đấu đã diễn ra (đang ẩn kết quả)" : "A duel unfolded (outcome hidden)") : ev.headline}
                </div>
                {!masked && ev.detail !== undefined && ev.detail.length > 0 && (
                  <div style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-ink-muted)", marginTop: 1 }}>
                    {ev.detail}
                  </div>
                )}
                {masked && ev.spoilerText !== undefined && (
                  <div style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-ink-gilt)", marginTop: 1 }}>
                    {ev.spoilerText}
                  </div>
                )}
              </div>
              <div style={{ display: "flex", gap: 4, flexShrink: 0 }}>
                {masked && (
                  <button type="button" style={SMALL_BTN_STYLE} onClick={() => toggleReveal(ev.id)}>
                    {locale === "vi" ? "Hiện" : "Reveal"}
                  </button>
                )}
                {ev.replayId !== undefined && ev.replayId.length > 0 && onSpectate !== undefined && (
                  <button type="button" style={SMALL_BTN_STYLE} onClick={() => onSpectate(ev.replayId!)}>
                    {locale === "vi" ? "Quan chiến" : "Spectate"}
                  </button>
                )}
                {ev.entityKind !== undefined && ev.entityId !== undefined && onInspectEntity !== undefined && (
                  <button type="button" style={SMALL_BTN_STYLE} onClick={() => onInspectEntity(ev.entityKind!, ev.entityId!)}>
                    {locale === "vi" ? "Xem" : "Inspect"}
                  </button>
                )}
              </div>
            </div>
          );
        })}
      </div>

      <div style={{ display: "flex", alignItems: "center", gap: 6, borderTop: "1px solid var(--ttd-parchment-border)", paddingTop: 6 }}>
        {hiddenCount > 0 && (
          <button
            type="button"
            style={SMALL_BTN_STYLE}
            onClick={() => setOverflowOpen((v) => !v)}
            data-testid="season-pause-overflow"
          >
            {overflowOpen ? (locale === "vi" ? "Thu gọn" : "Show less") : `+${hiddenCount} ${locale === "vi" ? "khác" : "more"}`}
          </button>
        )}
        <div style={{ marginLeft: "auto", display: "flex", gap: 6 }}>
          <button type="button" style={SMALL_BTN_STYLE} onClick={onStep} data-testid="season-pause-step">
            {locale === "vi" ? "+1 Mùa" : "Step +1"}
          </button>
          <button type="button" style={PRIMARY_BTN_STYLE} onClick={onResume} data-testid="season-pause-resume">
            {locale === "vi" ? "Tiếp tục" : "Resume"}
          </button>
        </div>
      </div>
    </section>
  );
}
