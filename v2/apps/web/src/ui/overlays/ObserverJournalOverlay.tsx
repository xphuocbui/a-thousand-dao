/**
 * Auto-registered `observer_journal` modal overlay backed by live `ViewReq::ObserverDashboard`.
 *
 * Authentic v1 `observer_journal_window.gd` parity on warm parchment:
 * - Painted era/category header banners (`observer_chronicle_header`, `observer_war_header`,
 *   `observer_economy_header`, `thien_dao_header`) via `resolveBannerArt`
 * - Watched-cast filter pills (`All`, `Person`, `Sect`, `Place`) + milestone pin badges
 * - Timeline category filter on recent headlines + click-to-inspect entity navigation
 * - Storyteller presets, Observer Mode toggle, pinned spectator fight replays.
 * Uses strictly painted art and CSS theme variables.
 */

import { useState, type CSSProperties } from "react";
import type { ObserverDashboardView } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { TextPanel } from "../components/TextPanel.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WATERMARK_BAGUA_URL,
  dispatchWindowCommand,
  formatSeason,
  humanizeSlug,
  navigateToWindow,
  resolveBannerArt,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";

export const overlay: OverlayMeta = {
  id: "observer_journal",
  zLayer: "modal",
  hotkey: "o",
};

const STORYTELLER_PRESETS = [
  { id: "story", en: "Story", vi: "Ký Sự", icon: "/assets/icons/ui/medallion_prosperity.png" },
  { id: "classic", en: "Classic", vi: "Cổ Điển", icon: "/assets/icons/ui/medallion_world_happenings.png" },
  { id: "peaceful", en: "Peaceful", vi: "Thái Bình", icon: "/assets/icons/ui/medallion_prosperity.png" },
  { id: "turbulent_jianghu", en: "Turbulent Jianghu", vi: "Giang Hồ Loạn Thế", icon: "/assets/icons/ui/medallion_battle_clash.png" },
] as const;

const TIMELINE_FILTERS = [
  { id: "all", en: "All", vi: "Tất cả", banner: "thien_dao_header", icon: "/assets/icons/ui/medallion_world_happenings.png" },
  { id: "chronicle", en: "Chronicle", vi: "Biên niên", banner: "observer_chronicle_header", icon: "/assets/icons/ui/medallion_realm_power.png" },
  { id: "war", en: "Wars & Duels", vi: "Chiến sự", banner: "observer_war_header", icon: "/assets/icons/ui/medallion_battle_clash.png" },
  { id: "economy", en: "Economy", vi: "Kinh tế", banner: "observer_economy_header", icon: "/assets/icons/ui/medallion_trade_flow.png" },
] as const;

type TimelineFilterId = (typeof TIMELINE_FILTERS)[number]["id"];
type WatchFilterId = "all" | "person" | "sect" | "place";

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  zIndex: 68,
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  padding: 14,
  pointerEvents: "auto",
};

const FRAME_STYLE: CSSProperties = {
  position: "relative",
  width: 660,
  maxWidth: "calc(100vw - 28px)",
  maxHeight: "calc(100vh - 28px)",
  borderRadius: 5,
  border: "2px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  boxShadow: "0 16px 40px var(--ttd-shadow)",
  display: "flex",
  flexDirection: "column",
  overflow: "hidden",
};

function matchesTimeline(line: string, filter: TimelineFilterId): boolean {
  if (filter === "all") return true;
  const low = line.toLowerCase();
  if (filter === "war") return low.includes("war") || low.includes("duel") || low.includes("battle") || low.includes("chiến") || low.includes("đấu");
  if (filter === "economy") return low.includes("market") || low.includes("trade") || low.includes("auction") || low.includes("lt") || low.includes("thương");
  return low.includes("ascend") || low.includes("era") || low.includes("realm") || low.includes("sect") || low.includes("breakthrough") || low.includes("đột phá");
}

function kindIcon(kind: string): string {
  if (kind === "sect") return "/assets/icons/ui/win_sect.png";
  if (kind === "place") return "/assets/icons/ui/win_places.png";
  return "/assets/icons/ui/win_character.png";
}

function ObserverJournalOverlay({ onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const [timelineFilter, setTimelineFilter] = useState<TimelineFilterId>("all");
  const [watchFilter, setWatchFilter] = useState<WatchFilterId>("all");
  const [watchKind, setWatchKind] = useState<"person" | "sect" | "place">("person");
  const [watchId, setWatchId] = useState("");
  const [replayId, setReplayId] = useState("");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<ObserverDashboardView & { readonly kind: "observer_dashboard" }>(
    "observer_dashboard",
    { kind: "observer_dashboard" },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      playUiCue("button_click");
      query.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const data = query.data;
  const activeTimeline = TIMELINE_FILTERS.find((t) => t.id === timelineFilter) ?? TIMELINE_FILTERS[0]!;
  const filteredWatched = (data?.watched ?? []).filter((e) => watchFilter === "all" || e.target_kind === watchFilter);
  const filteredHeadlines = (data?.recent_headlines ?? []).filter((line) => matchesTimeline(line, timelineFilter));

  return (
    <div
      style={BACKDROP_STYLE}
      data-testid="overlay-observer_journal"
      role="dialog"
      aria-modal="true"
      aria-label={uiText(lang, "Observer Journal", "Nhật Ký Quan Sát")}
      onClick={onClose}
    >
      <div className="ttd-kit-card-framed" style={FRAME_STYLE} onClick={(ev) => ev.stopPropagation()}>
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />

        {/* Dynamic Painted Category Banner Header */}
        <div style={{ position: "relative", height: 98, overflow: "hidden", flexShrink: 0, borderBottom: "2px solid var(--ttd-brass-bright)" }}>
          <img
            src={resolveBannerArt(activeTimeline.banner)}
            alt={uiText(lang, "Observer Chronicle", "Nhật Ký Quan Sát")}
            style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
          />
          <div style={{ position: "absolute", inset: 0, background: "linear-gradient(180deg, transparent 10%, var(--ttd-lacquer-translucent) 96%)" }} />
          <div style={{ position: "absolute", left: 14, right: 12, bottom: 10, display: "flex", alignItems: "center", gap: 10 }}>
            <span className="ttd-kit-crest-socket" style={{ width: 46, height: 46, flexShrink: 0 }}>
              <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={28} height={28} style={{ objectFit: "contain" }} />
            </span>
            <div style={{ flex: 1, minWidth: 0 }}>
              <h2 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-gold-text)" }}>
                {uiText(lang, "Observer Chronicle & Watchlist", "Nhật Ký Quan Sát")}
              </h2>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
                {data !== null
                  ? `Y${data.year} · ${formatSeason(data.season, lang)} · ${humanizeSlug(data.storyteller_preset)}`
                  : uiText(lang, "Continental watch desk", "Đài quan sát đại lục")}
              </div>
            </div>
            <button type="button" className="ttd-chrome-btn" onClick={onClose} data-testid="btn-close-observer_journal" aria-label="Close">
              ×
            </button>
          </div>
        </div>

        {/* Warm Parchment Body */}
        <div className="ttd-parchment-window" style={{ position: "relative", padding: "10px 14px 14px", overflowY: "auto", display: "flex", flexDirection: "column", gap: 10 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", right: -24, bottom: -24, width: 180, height: 180, opacity: 0.06, objectFit: "contain", pointerEvents: "none" }} />

          {data !== null && (
            <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
              <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 6 }}>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Mode", "Chế độ")}</span>
                  <span style={KPI_VALUE_STYLE} data-testid="observer-mode-status">
                    {data.observer_mode ? uiText(lang, "Observer", "Quan Sát") : uiText(lang, "Player", "Đạo Hữu")}
                  </span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Living", "Còn sống")}</span>
                  <span style={KPI_VALUE_STYLE}>{data.living_count.toLocaleString("en-US")}</span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Watched", "Đang theo dõi")}</span>
                  <span style={KPI_VALUE_STYLE}>{data.watched.length}</span>
                </div>
              </div>
              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${data.observer_mode ? "ttd-btn-active" : ""}`}
                  disabled={busyCmd}
                  data-testid="btn-observer-toggle"
                  style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
                  onClick={() =>
                    void runAction(() => dispatchWindowCommand({ kind: "set_observer_mode", enabled: !data.observer_mode, detach: false }))
                  }
                >
                  <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={14} height={14} />
                  {data.observer_mode ? uiText(lang, "Exit Observer Mode", "Thoát Quan Sát") : uiText(lang, "Enter Observer Mode", "Vào Quan Sát")}
                </button>
                {STORYTELLER_PRESETS.map((preset) => (
                  <button
                    key={preset.id}
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${data.storyteller_preset === preset.id ? "ttd-btn-active" : ""}`}
                    disabled={busyCmd}
                    data-testid={`observer-preset-${preset.id}`}
                    style={{ display: "inline-flex", alignItems: "center", gap: 4 }}
                    onClick={() =>
                      void runAction(() => dispatchWindowCommand({ kind: "set_storyteller_rules", preset: preset.id, overrides: {} }))
                    }
                  >
                    <img src={preset.icon} alt="" width={14} height={14} />
                    {uiText(lang, preset.en, preset.vi)}
                  </button>
                ))}
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {uiText(
                  lang,
                  "Note: Storyteller preset selection is persisted; simulation event multipliers are pending host wiring.",
                  "Lưu ý: Thiết lập Người Kể Chuyện đã được lưu; hệ số biến cố mô phỏng đang chờ đồng bộ máy chủ.",
                )}
              </div>
            </section>
          )}

          {cmdStatus !== null && (
            <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="observer-command-status">
              {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
              {cmdStatus.message}
            </div>
          )}

          {query.loading && data === null && (
            <div style={NOTICE_STYLE}>{uiText(lang, "Loading observer dashboard...", "Đang tải nhật ký quan sát...")}</div>
          )}
          {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

          {data !== null && (
            <>
              {/* Watchlist with category filter & milestone star badges */}
              <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
                    <img src="/assets/icons/ui/badge_watch_star_double.png" alt="" width={16} height={16} />
                    {uiText(lang, "Watched Cast & Pins", "Danh Sách Theo Dõi")}
                  </span>
                  <span style={SUBTLE_LABEL_STYLE}>{filteredWatched.length}/{data.watched.length}</span>
                </h3>
                <div style={FILTER_ROW_STYLE}>
                  {([
                    ["all", "All", "Tất cả"],
                    ["person", "Cultivators", "Tu sĩ"],
                    ["sect", "Sects", "Tông môn"],
                    ["place", "Places", "Địa điểm"],
                  ] as const).map(([id, en, vi]) => (
                    <button
                      key={id}
                      type="button"
                      className={`ttd-btn ttd-btn-compact ${watchFilter === id ? "ttd-btn-active" : ""}`}
                      onClick={() => {
                        playUiCue("tab_switch");
                        setWatchFilter(id);
                      }}
                    >
                      {uiText(lang, en, vi)}
                    </button>
                  ))}
                </div>
                <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                  <select className="ttd-input" style={{ flex: "none", width: 102 }} value={watchKind} onChange={(ev) => setWatchKind(ev.currentTarget.value as "person" | "sect" | "place")}>
                    <option value="person">{uiText(lang, "Person", "Nhân vật")}</option>
                    <option value="sect">{uiText(lang, "Sect", "Tông môn")}</option>
                    <option value="place">{uiText(lang, "Place", "Địa điểm")}</option>
                  </select>
                  <UncontrolledTextInput id="observer-watch-input" className="ttd-input" defaultValue={watchId} placeholder="p1 / s1 / l1" debounceMs={50} onDebouncedChange={(raw) => setWatchId(raw.trim())} onCommit={(v) => setWatchId(v.trim())} />
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busyCmd || watchId.length === 0}
                    data-testid="btn-observer-add-watch"
                    onClick={() => void runAction(() => dispatchWindowCommand({ kind: "observer_watch", watch_kind: watchKind, target_id: watchId, watched: true }))}
                  >
                    {uiText(lang, "Watch", "Theo dõi")}
                  </button>
                </div>
                {filteredWatched.length === 0 ? (
                  <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
                    {uiText(lang, "No watched entities match this filter.", "Chưa theo dõi mục nào khớp bộ lọc.")}
                  </div>
                ) : (
                  <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                    {filteredWatched.map((entry) => (
                      <div key={`${entry.target_kind}-${entry.target_id}`} style={{ display: "flex", alignItems: "center", gap: 8, padding: "5px 8px", border: "1px solid var(--ttd-parchment-border)", borderRadius: 3, backgroundColor: "var(--ttd-parchment-light)", fontSize: "var(--ttd-text-compact)" }}>
                        <img src="/assets/icons/ui/badge_watch_star.png" alt="" width={16} height={16} />
                        <img src={kindIcon(entry.target_kind)} alt="" width={16} height={16} />
                        <span style={PILL_BADGE_STYLE}>{humanizeSlug(entry.target_kind)}</span>
                        <button
                          type="button"
                          className="ttd-tooltip-link"
                          onClick={() => {
                            const targetWindow = entry.target_kind === "sect" ? "sect" : entry.target_kind === "person" ? "character" : "provinces";
                            navigateToWindow(targetWindow, entry.target_id);
                          }}
                        >
                          {entry.label}
                        </button>
                        <span style={{ flex: 1, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{entry.detail}</span>
                        <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd} onClick={() => void runAction(() => dispatchWindowCommand({ kind: "observer_watch", watch_kind: entry.target_kind, target_id: entry.target_id, watched: false }))}>
                          {uiText(lang, "Drop", "Bỏ")}
                        </button>
                      </div>
                    ))}
                  </div>
                )}
              </section>

              {/* Pinned Spectator Replays */}
              <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
                    <img src="/assets/icons/ui/achievement_earned.png" alt="" width={16} height={16} />
                    {uiText(lang, "Pinned Spectator Replays", "Trận Đấu Đã Ghim")}
                  </span>
                  <span style={SUBTLE_LABEL_STYLE}>{data.pinned_replays.length}</span>
                </h3>
                <div style={{ display: "flex", gap: 6 }}>
                  <UncontrolledTextInput id="observer-replay-input" className="ttd-input" defaultValue={replayId} placeholder="preview_0" debounceMs={50} onDebouncedChange={(raw) => setReplayId(raw.trim())} onCommit={(v) => setReplayId(v.trim())} />
                  <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd || replayId.length === 0} data-testid="btn-observer-pin-replay" onClick={() => void runAction(() => dispatchWindowCommand({ kind: "observer_pin_replay", replay_id: replayId, pinned: true }))}>
                    {uiText(lang, "Pin Replay", "Ghim")}
                  </button>
                </div>
                {data.pinned_replays.length > 0 && (
                  <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                    {data.pinned_replays.map((rid) => (
                      <div key={rid} style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, padding: "4px 8px", border: "1px solid var(--ttd-parchment-border)", borderRadius: 3, backgroundColor: "var(--ttd-parchment-light)", fontSize: "var(--ttd-text-compact)" }}>
                        <span style={{ display: "inline-flex", alignItems: "center", gap: 6, color: "var(--ttd-ink-dark)" }}>
                          <img src="/assets/icons/ui/badge_combat_jian.png" alt="" width={14} height={14} />
                          {rid}
                        </span>
                        <div style={FILTER_ROW_STYLE}>
                          <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd} onClick={() => void runAction(() => dispatchWindowCommand({ kind: "replay_spectator_fight", replay_id: rid }))}>
                            {uiText(lang, "Replay", "Phát lại")}
                          </button>
                          <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd} onClick={() => void runAction(() => dispatchWindowCommand({ kind: "observer_pin_replay", replay_id: rid, pinned: false }))}>
                            {uiText(lang, "Unpin", "Gỡ")}
                          </button>
                        </div>
                      </div>
                    ))}
                  </div>
                )}
              </section>

              {/* Timeline Filter + Headlines */}
              <div style={{ ...FILTER_ROW_STYLE, position: "relative", zIndex: 1 }}>
                {TIMELINE_FILTERS.map((tf) => (
                  <button
                    key={tf.id}
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${timelineFilter === tf.id ? "ttd-btn-active" : ""}`}
                    style={{ display: "inline-flex", alignItems: "center", gap: 4 }}
                    onClick={() => {
                      playUiCue("tab_switch");
                      setTimelineFilter(tf.id);
                    }}
                  >
                    <img src={tf.icon} alt="" width={14} height={14} />
                    {uiText(lang, tf.en, tf.vi)}
                  </button>
                ))}
              </div>

              <div style={{ position: "relative", zIndex: 1 }}>
                <TextPanel
                  title={uiText(lang, "Recent Headlines", "Tin Tức Gần Đây")}
                  sections={filteredHeadlines.map((line, idx) => ({ id: `headline-${idx}`, markup: line }))}
                  emptyText={uiText(lang, "No headlines match this timeline filter.", "Chưa có tin tức khớp bộ lọc dòng thời gian.")}
                  maxHeight={180}
                  testId="observer-headlines-panel"
                />
              </div>
            </>
          )}
        </div>
      </div>
    </div>
  );
}

export default ObserverJournalOverlay;
