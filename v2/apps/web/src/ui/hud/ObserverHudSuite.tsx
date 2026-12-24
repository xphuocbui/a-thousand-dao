/**
 * Observer Mode HUD Suite porting all 4 v1 observer widgets:
 * - `ObserverClockBar` (`src/ui/hud/observer_clock_bar.gd`)
 * - `ObserverSpotlightStrip` (`src/ui/hud/observer_spotlight_strip.gd`)
 * - `ObserverWatchlistPopover` (`src/ui/hud/observer_watchlist_popover.gd`)
 * - `ObserverWorldPulseDock` (`src/ui/hud/observer_world_pulse_dock.gd`)
 * Strictly Song-Ming Rosewood + Warm Parchment CSS vars (zero raw `#hex`) & verified icons.
 */

import { useState, type CSSProperties } from "react";

export type ObserverClockSpeed = "pause" | "1x" | "4x" | "10x";

const BAR_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", gap: 5, padding: "4px 8px", borderRadius: 4,
  backgroundColor: "var(--ttd-lacquer-bg)", border: "1px solid var(--ttd-brass-bright)",
  boxShadow: "0 4px 12px var(--ttd-shadow)", color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-caption)", pointerEvents: "auto",
};
const BTN_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", gap: 4, height: 26, padding: "0 7px", borderRadius: 3,
  backgroundColor: "var(--ttd-lacquer-elevated)", border: "1px solid var(--ttd-brass-line)",
  color: "var(--ttd-gold-text)", fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-caption)",
  fontWeight: 600, cursor: "pointer", whiteSpace: "nowrap",
};
const BTN_ACTIVE_STYLE: CSSProperties = {
  ...BTN_STYLE, backgroundColor: "var(--ttd-ink-gilt)", borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)",
};
const PARCH_PANEL: CSSProperties = {
  display: "flex", flexDirection: "column", gap: 8, padding: 10, borderRadius: 5,
  backgroundColor: "var(--ttd-parchment-base)", border: "2px solid var(--ttd-brass-bright)",
  boxShadow: "0 10px 26px var(--ttd-shadow)", color: "var(--ttd-ink-dark)", pointerEvents: "auto",
};
const PARCH_TAB: CSSProperties = {
  padding: "3px 8px", borderRadius: 3, border: "1px solid var(--ttd-sepia-line)",
  backgroundColor: "var(--ttd-parchment-tab)", color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-caption)",
  fontWeight: 600, cursor: "pointer",
};
const PARCH_TAB_ON: CSSProperties = {
  ...PARCH_TAB, backgroundColor: "var(--ttd-tab-active-bg)", borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-tab-active-fg)",
};

export interface ObserverClockBarProps {
  readonly speed: ObserverClockSpeed;
  readonly dateLabel: string;
  readonly eraLabel?: string;
  readonly watchCount: number;
  readonly watchCap?: number;
  readonly busy?: boolean;
  readonly sandboxMode?: boolean;
  readonly runUntilActive?: boolean;
  readonly locale?: string;
  readonly onSelectSpeed: (speed: ObserverClockSpeed) => void;
  readonly onStep: () => void;
  readonly onRunUntil?: (predicate: string) => void;
  readonly onToggleWatchlist: () => void;
  readonly onOpenLegends?: () => void;
  readonly onToggleGodDrawer?: () => void;
  readonly onOpenFinder?: () => void;
}

/** Z1 Observer Top-Bar clock, era pill, Run-Until menu, and quick-action strip. */
export function ObserverClockBar({
  speed, dateLabel, eraLabel, watchCount, watchCap = 32, busy = false, sandboxMode = false,
  runUntilActive = false, locale = "en", onSelectSpeed, onStep, onRunUntil,
  onToggleWatchlist, onOpenLegends, onToggleGodDrawer, onOpenFinder,
}: ObserverClockBarProps) {
  const [menuOpen, setMenuOpen] = useState(false);
  return (
    <div style={{ ...BAR_STYLE, position: "relative" }} data-testid="observer-clock-bar" role="toolbar">
      <button type="button" style={speed === "pause" ? BTN_ACTIVE_STYLE : BTN_STYLE} disabled={busy} onClick={() => onSelectSpeed("pause")} aria-label="Pause">
        <img src="/assets/icons/ui/badge_clock_pause.png" alt="" width={14} height={14} />
      </button>
      <button type="button" style={BTN_STYLE} disabled={busy} onClick={onStep} title={locale === "vi" ? "+1 Mùa" : "Step +1 Season"}>
        <img src="/assets/icons/ui/badge_clock_step.png" alt="" width={14} height={14} />
      </button>
      {(["1x", "4x", "10x"] as const).map((sp) => (
        <button key={sp} type="button" style={speed === sp ? BTN_ACTIVE_STYLE : BTN_STYLE} disabled={busy} onClick={() => onSelectSpeed(sp)}>
          {sp}
        </button>
      ))}
      {onRunUntil !== undefined && (
        <div style={{ position: "relative" }}>
          <button type="button" style={runUntilActive ? BTN_ACTIVE_STYLE : BTN_STYLE} disabled={busy} onClick={() => setMenuOpen((v) => !v)}>
            <img src="/assets/icons/ui/badge_clock_run_until.png" alt="" width={14} height={14} />
            <span>{locale === "vi" ? "Tới khi..." : "Run Until"}</span>
          </button>
          {menuOpen && (
            <div role="menu" style={{ position: "absolute", top: "calc(100% + 4px)", left: 0, minWidth: 185, padding: 6, borderRadius: 4, backgroundColor: "var(--ttd-lacquer-deep)", border: "1px solid var(--ttd-brass-bright)", boxShadow: "0 8px 20px var(--ttd-shadow)", display: "flex", flexDirection: "column", gap: 4, zIndex: 50 }}>
              {[
                ["next_watched_event", locale === "vi" ? "Sự kiện theo dõi tiếp" : "Next watched event"],
                ["next_arc_climax", locale === "vi" ? "Cao trào biến cố tiếp" : "Next arc climax"],
                ["next_era", locale === "vi" ? "Chuyển kỷ nguyên mới" : "Next era shift"],
              ].map(([id, label]) => (
                <button key={id} type="button" style={{ ...BTN_STYLE, justifyContent: "flex-start" }} onClick={() => { setMenuOpen(false); onRunUntil(id!); }}>
                  {label}
                </button>
              ))}
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", paddingTop: 2 }}>
                {locale === "vi" ? "Giới hạn an toàn: 40 mùa" : "Safety cap: 40 seasons"}
              </div>
            </div>
          )}
        </div>
      )}
      <span style={{ padding: "0 6px", fontWeight: 600, fontVariantNumeric: "tabular-nums" }}>{dateLabel}</span>
      {eraLabel && onOpenLegends !== undefined && (
        <button type="button" style={BTN_STYLE} onClick={onOpenLegends} title={eraLabel}>
          <img src="/assets/icons/ui/badge_world_legends.png" alt="" width={14} height={14} />
          <span style={{ maxWidth: 120, overflow: "hidden", textOverflow: "ellipsis" }}>{eraLabel}</span>
        </button>
      )}
      {onOpenFinder !== undefined && (
        <button type="button" style={BTN_STYLE} onClick={onOpenFinder} aria-label="Character Finder">
          <img src="/assets/icons/ui/badge_search_lens.png" alt="" width={14} height={14} />
        </button>
      )}
      <button type="button" style={BTN_STYLE} onClick={onToggleWatchlist} data-testid="btn-observer-watchlist">
        <img src="/assets/icons/ui/badge_watch_star.png" alt="" width={14} height={14} />
        <span>{watchCount}/{watchCap}</span>
      </button>
      {onToggleGodDrawer !== undefined && (
        <button type="button" style={BTN_STYLE} onClick={onToggleGodDrawer} aria-label="God Mode">
          <img src="/assets/icons/ui/seal_thien_dao.png" alt="" width={14} height={14} />
        </button>
      )}
      {sandboxMode && <img src="/assets/icons/ui/seal_sandbox.png" alt="Sandbox" width={18} height={18} title="Sandbox Mode" />}
    </div>
  );
}

export interface SpotlightEntry {
  readonly pid: string;
  readonly name: string;
  readonly realmLabel: string;
  readonly alive: boolean;
  readonly portraitUrl?: string;
  readonly placeId?: string;
}

export interface ObserverSpotlightStripProps {
  readonly entries: readonly SpotlightEntry[];
  readonly followedPid?: string;
  readonly locale?: string;
  readonly onFollow: (pid: string) => void;
  readonly onInspect: (pid: string) => void;
  readonly onLocate?: (pid: string, placeId: string) => void;
}

/** Z3 bottom-left collapsible Spotlight Strip of up to 4 watched cultivator medallions. */
export function ObserverSpotlightStrip({
  entries, followedPid = "", locale = "en", onFollow, onInspect, onLocate,
}: ObserverSpotlightStripProps) {
  const [collapsed, setCollapsed] = useState(false);
  const shown = entries.slice(0, 4);
  return (
    <aside data-testid="observer-spotlight-strip" style={{ display: "flex", flexDirection: "column", gap: 5, padding: 6, minWidth: 220, maxWidth: 300, borderRadius: 4, backgroundColor: "var(--ttd-lacquer-translucent)", border: "1px solid var(--ttd-brass-bright)", boxShadow: "0 6px 16px var(--ttd-shadow)", color: "var(--ttd-gold-text)", pointerEvents: "auto" }}>
      <button type="button" onClick={() => setCollapsed((v) => !v)} style={{ ...BTN_STYLE, width: "100%", justifyContent: "space-between" }}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
          <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={14} height={14} />
          <span>{locale === "vi" ? "Tiêu điểm" : "Spotlights"} ({shown.length}/4)</span>
        </span>
        <span>{collapsed ? "+" : "−"}</span>
      </button>
      {!collapsed && (
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          {shown.length === 0 && (
            <div style={{ fontSize: "var(--ttd-text-caption)", color: "var(--ttd-bone-muted)", padding: "4px 6px" }}>
              {locale === "vi" ? "Chưa theo dõi nhân vật nào." : "No watched cultivators yet."}
            </div>
          )}
          {shown.map((item) => {
            const isFollowed = followedPid === item.pid;
            return (
              <div key={item.pid} style={{ display: "flex", alignItems: "center", gap: 6, padding: "4px 6px", borderRadius: 3, backgroundColor: isFollowed ? "var(--ttd-lacquer-hover)" : "var(--ttd-lacquer-elevated)", border: `1px solid ${isFollowed ? "var(--ttd-brass-bright)" : "var(--ttd-brass-line)"}` }}>
                <img src={item.alive ? (item.portraitUrl ?? "/assets/icons/ui/win_character.png") : "/assets/icons/ui/badge_memorial_tablet.png"} alt="" width={30} height={30} style={{ objectFit: "cover", borderRadius: 3, flexShrink: 0 }} />
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: "var(--ttd-text-caption)", fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{item.name}</div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>{item.realmLabel}</div>
                </div>
                <button type="button" style={{ ...BTN_STYLE, height: 22, padding: "0 5px" }} onClick={() => onInspect(item.pid)}>{locale === "vi" ? "Xem" : "Bio"}</button>
                {item.alive ? (
                  <button type="button" style={{ ...(isFollowed ? BTN_ACTIVE_STYLE : BTN_STYLE), height: 22, padding: "0 5px" }} onClick={() => onFollow(item.pid)}>{locale === "vi" ? "Theo" : "Lock"}</button>
                ) : item.placeId !== undefined && onLocate !== undefined ? (
                  <button type="button" style={{ ...BTN_STYLE, height: 22, padding: "0 5px" }} onClick={() => onLocate(item.pid, item.placeId!)}>{locale === "vi" ? "Mộ" : "Site"}</button>
                ) : null}
              </div>
            );
          })}
        </div>
      )}
    </aside>
  );
}

export type WatchlistTabId = "npcs" | "sects" | "arcs" | "memorials" | "auto_pause";

export interface WatchlistEntry {
  readonly id: string;
  readonly name: string;
  readonly subtitle: string;
  readonly starLevel: 1 | 2;
}

export interface ObserverWatchlistPopoverProps {
  readonly open: boolean;
  readonly npcs: readonly WatchlistEntry[];
  readonly sects: readonly WatchlistEntry[];
  readonly arcs: readonly WatchlistEntry[];
  readonly memorials: readonly WatchlistEntry[];
  readonly autoPausePreset: "quiet" | "story" | "everything";
  readonly spoilerSafeDuels: boolean;
  readonly locale?: string;
  readonly onChangePreset: (preset: "quiet" | "story" | "everything") => void;
  readonly onToggleSpoilerSafe: (enabled: boolean) => void;
  readonly onCycleStar?: (kind: string, id: string, nextStar: 1 | 2) => void;
  readonly onRemove?: (kind: string, id: string) => void;
  readonly onSelectEntity?: (kind: string, id: string) => void;
  readonly onClose: () => void;
}

/** Floating Rosewood & Parchment Observer Watchlist & Auto-Pause Popover. */
export function ObserverWatchlistPopover({
  open, npcs, sects, arcs, memorials, autoPausePreset, spoilerSafeDuels, locale = "en",
  onChangePreset, onToggleSpoilerSafe, onCycleStar, onRemove, onSelectEntity, onClose,
}: ObserverWatchlistPopoverProps) {
  const [tab, setTab] = useState<WatchlistTabId>("npcs");
  if (!open) return null;
  const listByTab = { npcs, sects, arcs, memorials } as const;
  return (
    <section data-testid="observer-watchlist-popover" role="dialog" style={{ ...PARCH_PANEL, width: 390, maxHeight: 420 }}>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 5 }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)" }}>{locale === "vi" ? "Danh sách theo dõi" : "Observer Watchlist"}</strong>
        <button type="button" style={{ ...BTN_STYLE, height: 24 }} onClick={onClose}>×</button>
      </div>
      <div style={{ display: "flex", gap: 4, flexWrap: "wrap" }}>
        {([
          ["npcs", locale === "vi" ? "Nhân vật" : "Cultivators"],
          ["sects", locale === "vi" ? "Tông môn" : "Sects"],
          ["arcs", locale === "vi" ? "Biến cố" : "Arcs"],
          ["memorials", locale === "vi" ? "Bia tưởng" : "Memorials"],
          ["auto_pause", locale === "vi" ? "Tự dừng" : "Auto-Pause"],
        ] as const).map(([id, label]) => (
          <button key={id} type="button" onClick={() => setTab(id)} style={tab === id ? PARCH_TAB_ON : PARCH_TAB}>{label}</button>
        ))}
      </div>
      {tab === "auto_pause" ? (
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          <div style={{ display: "flex", gap: 6 }}>
            {(["quiet", "story", "everything"] as const).map((preset) => (
              <button key={preset} type="button" onClick={() => onChangePreset(preset)} style={{ flex: 1, padding: "5px 6px", borderRadius: 3, border: "1px solid var(--ttd-sepia-line)", backgroundColor: autoPausePreset === preset ? "var(--ttd-crimson-lacquer)" : "var(--ttd-parchment-tab)", color: autoPausePreset === preset ? "var(--ttd-gold-text)" : "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-caption)", fontWeight: 600, textTransform: "capitalize", cursor: "pointer" }}>
                {preset}
              </button>
            ))}
          </div>
          <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
            <input type="checkbox" checked={spoilerSafeDuels} onChange={(ev) => onToggleSpoilerSafe(ev.target.checked)} />
            <span>{locale === "vi" ? "Ẩn kết quả đấu pháp đến khi xem" : "Spoiler-safe duel headlines"}</span>
          </label>
        </div>
      ) : (
        <div style={{ flex: 1, overflowY: "auto", display: "flex", flexDirection: "column", gap: 4, maxHeight: 280 }}>
          {listByTab[tab].length === 0 && <div style={{ padding: 8, fontSize: "var(--ttd-text-caption)", color: "var(--ttd-ink-muted)" }}>{locale === "vi" ? "Danh sách trống." : "No watched entries."}</div>}
          {listByTab[tab].map((entry) => (
            <div key={entry.id} style={{ display: "flex", alignItems: "center", gap: 6, padding: "5px 7px", borderRadius: 3, backgroundColor: "var(--ttd-parchment-light)", border: "1px solid var(--ttd-parchment-border)" }}>
              <img src={tab === "memorials" ? "/assets/icons/ui/badge_memorial_tablet.png" : entry.starLevel === 2 ? "/assets/icons/ui/badge_watch_star_double.png" : "/assets/icons/ui/badge_watch_star.png"} alt="" width={18} height={18} style={{ cursor: onCycleStar ? "pointer" : "default" }} onClick={() => onCycleStar?.(tab, entry.id, entry.starLevel === 2 ? 1 : 2)} />
              <button type="button" onClick={() => onSelectEntity?.(tab, entry.id)} style={{ flex: 1, minWidth: 0, textAlign: "left", background: "transparent", border: "none", color: "var(--ttd-ink-dark)", cursor: "pointer", padding: 0 }}>
                <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 600, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{entry.name}</div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{entry.subtitle}</div>
              </button>
              {onRemove !== undefined && (
                <button type="button" onClick={() => onRemove(tab, entry.id)} style={{ border: "1px solid var(--ttd-sepia-line)", background: "var(--ttd-parchment-tab)", borderRadius: 3, cursor: "pointer", padding: "1px 6px" }}>×</button>
              )}
            </div>
          ))}
        </div>
      )}
    </section>
  );
}

export interface PulseFeedRow {
  readonly id: string;
  readonly category: "wars" | "dramas" | "economy" | "cast" | "divine";
  readonly headline: string;
  readonly dateLabel: string;
}

export interface ObserverWorldPulseDockProps {
  readonly dateLabel: string;
  readonly livingCount: number;
  readonly warCount: number;
  readonly dramaCount: number;
  readonly marketCount: number;
  readonly feed: readonly PulseFeedRow[];
  readonly locale?: string;
  readonly onRequestMode?: (modeId: string) => void;
  readonly onOpenLegends?: () => void;
}

/** Right-side collapsible World Pulse Dashboard (320px expanded, compact vertical tab collapsed). */
export function ObserverWorldPulseDock({
  dateLabel, livingCount, warCount, dramaCount, marketCount, feed, locale = "en", onRequestMode, onOpenLegends,
}: ObserverWorldPulseDockProps) {
  const [collapsed, setCollapsed] = useState(false);
  const [filter, setFilter] = useState<"all" | PulseFeedRow["category"]>("all");
  if (collapsed) {
    return (
      <button type="button" data-testid="observer-world-pulse-tab" onClick={() => setCollapsed(false)} style={{ width: 48, height: 116, display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 6, borderRadius: 4, backgroundColor: "var(--ttd-lacquer-bg)", border: "1.5px solid var(--ttd-brass-bright)", color: "var(--ttd-gold-text)", cursor: "pointer", pointerEvents: "auto" }}>
        <img src="/assets/icons/ui/medallion_world_happenings.png" alt="" width={22} height={22} />
        <span style={{ writingMode: "vertical-rl", fontSize: "var(--ttd-text-caption)", fontWeight: 700 }}>{locale === "vi" ? "Thế sự" : "Pulse"}</span>
      </button>
    );
  }
  const rows = (filter === "all" ? feed : feed.filter((r) => r.category === filter)).slice(0, 25);
  return (
    <aside data-testid="observer-world-pulse-dock" style={{ width: 320, maxHeight: 520, display: "flex", flexDirection: "column", gap: 8, padding: 10, borderRadius: 5, backgroundColor: "var(--ttd-lacquer-translucent)", border: "1.5px solid var(--ttd-brass-bright)", boxShadow: "0 10px 24px var(--ttd-shadow)", color: "var(--ttd-gold-text)", pointerEvents: "auto" }}>
      <div style={{ display: "flex", alignItems: "center", gap: 6, borderBottom: "1px solid var(--ttd-brass-line)", paddingBottom: 6 }}>
        <img src="/assets/icons/ui/medallion_world_happenings.png" alt="" width={22} height={22} />
        <div style={{ flex: 1 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontWeight: 700 }}>{locale === "vi" ? "Nhịp đập Thiên Hạ" : "World Pulse"}</div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>{dateLabel}</div>
        </div>
        <button type="button" style={{ ...BTN_STYLE, height: 24 }} onClick={() => setCollapsed(true)}>—</button>
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(2, 1fr)", gap: 5 }}>
        {[
          { id: "diplomatic", label: locale === "vi" ? "Sinh linh" : "Living", val: livingCount, icon: "/assets/icons/ui/prov_pop.png" },
          { id: "danger_beasts", label: locale === "vi" ? "Chiến sự" : "Wars", val: warCount, icon: "/assets/icons/ui/badge_war_banner.png" },
          { id: "great_projects", label: locale === "vi" ? "Biến cố" : "Dramas", val: dramaCount, icon: "/assets/icons/ui/medallion_drama_climax.png" },
          { id: "trade_routes", label: locale === "vi" ? "Thương hội" : "Markets", val: marketCount, icon: "/assets/icons/ui/medallion_trade_flow.png" },
        ].map((tile) => (
          <button key={tile.id} type="button" onClick={() => onRequestMode?.(tile.id)} style={{ display: "flex", alignItems: "center", gap: 6, padding: "6px 8px", borderRadius: 4, backgroundColor: "var(--ttd-lacquer-elevated)", border: "1px solid var(--ttd-brass-line)", color: "var(--ttd-gold-text)", cursor: "pointer", textAlign: "left" }}>
            <img src={tile.icon} alt="" width={18} height={18} />
            <div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>{tile.label}</div>
              <div style={{ fontWeight: 700, fontVariantNumeric: "tabular-nums" }}>{tile.val.toLocaleString("en-US")}</div>
            </div>
          </button>
        ))}
      </div>
      <div style={{ display: "flex", gap: 3, flexWrap: "wrap" }}>
        {(["all", "wars", "dramas", "economy", "cast", "divine"] as const).map((fid) => (
          <button key={fid} type="button" onClick={() => setFilter(fid)} style={{ ...(filter === fid ? BTN_ACTIVE_STYLE : BTN_STYLE), height: 22, padding: "0 6px", textTransform: "capitalize" }}>{fid}</button>
        ))}
      </div>
      <div style={{ flex: 1, overflowY: "auto", display: "flex", flexDirection: "column", gap: 4, maxHeight: 240 }}>
        {rows.map((row) => (
          <div key={row.id} style={{ padding: "5px 7px", borderRadius: 3, backgroundColor: "var(--ttd-lacquer-bg)", border: "1px solid var(--ttd-brass-line)", fontSize: "var(--ttd-text-caption)" }}>
            <div style={{ fontWeight: 600 }}>{row.headline}</div>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>{row.dateLabel}</div>
          </div>
        ))}
      </div>
      {onOpenLegends !== undefined && (
        <button type="button" style={{ ...BTN_ACTIVE_STYLE, justifyContent: "center" }} onClick={onOpenLegends}>
          <img src="/assets/icons/ui/badge_world_legends.png" alt="" width={14} height={14} />
          <span>{locale === "vi" ? "Mở Sử Ký Thiên Hạ" : "Open World Legends"}</span>
        </button>
      )}
    </aside>
  );
}
