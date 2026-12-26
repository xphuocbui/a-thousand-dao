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

import { useRef, useState, type CSSProperties } from "react";
import type { ObserverDashboardView } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { TextPanel } from "../components/TextPanel.js";
import { useModalFocusTrap } from "./modal_focus.js";
import { classifyHeadline, isPersonWatchKind } from "./hud_overlays_helpers.js";
import {
  STORYTELLER_PRESETS,
  normalizeStorytellerPresetId,
  resolveStorytellerPresetLabel,
} from "./storyteller_presets.js";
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
  formatUserCommandError,
  humanizeSlug,
  navigateToWindow,
  resolveBannerArt,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";

// `o` rail hotkey is owned by `ShellWindowHosts.tsx` (Outliner) to avoid conflict (`W9-07`).
export const overlay: OverlayMeta = {
  id: "observer_journal",
  zLayer: "modal",
};

const JOURNAL_MILESTONES: ReadonlyArray<{ readonly id: string; readonly en: string; readonly vi: string; readonly zh: string }> = [
  { id: "first_century_watched", en: "A Century of Turning Seasons", vi: "Một Thế Kỷ Quan Sát", zh: "百年观世" },
  { id: "first_divine_intervention", en: "First Decree of Thiên Đạo", vi: "Thiên Đạo Sơ Lệnh", zh: "天道初谕" },
  { id: "first_possession", en: "Mortal Incarnation", vi: "Nhập Thể Phàm Trần", zh: "寄身凡躯" },
  { id: "sparked_great_war", en: "Spark of a Great Sect War", vi: "Châm Ngòi Đại Chiến", zh: "宗战燎原" },
  { id: "anointed_underdog", en: "Anointed Underdog", vi: "Đề Bạt Vô Danh", zh: "提拔微末" },
  { id: "witnessed_ascension", en: "Witness to Deity Transformation", vi: "Chứng Kiến Hóa Thần", zh: "见证化神" },
  { id: "spectated_duel", en: "Spectator of the Blade", vi: "Quan Chiến Kiếm Đạo", zh: "观剑论道" },
  { id: "shifted_dragon_vein", en: "Dragon Vein Reshaped", vi: "Cải Biến Long Mạch", zh: "重塑龙脉" },
  { id: "rebuilt_dynasty", en: "Dynasty Rewritten", vi: "Cải Lập Triều Đại", zh: "重写宗统" },
  { id: "chronicled_artifact", en: "Relic of Fate", vi: "Di Bảo Định Mệnh", zh: "宿命古宝" },
];

const TIMELINE_FILTERS = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部", banner: "thien_dao_header", icon: "/assets/icons/ui/medallion_world_happenings.png" },
  { id: "chronicle", en: "Chronicle", vi: "Biên niên", zh: "编年", banner: "observer_chronicle_header", icon: "/assets/icons/ui/medallion_realm_power.png" },
  { id: "war", en: "Wars & Duels", vi: "Chiến sự", zh: "战事与斗法", banner: "observer_war_header", icon: "/assets/icons/ui/medallion_battle_clash.png" },
  { id: "economy", en: "Economy", vi: "Kinh tế", zh: "经济", banner: "observer_economy_header", icon: "/assets/icons/ui/medallion_trade_flow.png" },
] as const;

type TimelineFilterId = (typeof TIMELINE_FILTERS)[number]["id"];
type WatchFilterId = "all" | "person" | "sect" | "place";

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  zIndex: "var(--ttd-z-observer-journal, 68)",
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
  const cat = classifyHeadline(line);
  if (filter === "war") return cat === "wars";
  if (filter === "economy") return cat === "economy";
  return cat === "cast" || cat === "divine";
}

function kindIcon(kind: string): string {
  if (kind === "sect") return "/assets/icons/ui/win_sect.png";
  if (kind === "place") return "/assets/icons/ui/win_places.png";
  return "/assets/icons/ui/win_character.png";
}

function ObserverJournalOverlay({ onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { postCommand, openOverlay } = useSimSession();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  useModalFocusTrap(dialogRef);
  const [timelineFilter, setTimelineFilter] = useState<TimelineFilterId>("all");
  const [watchFilter, setWatchFilter] = useState<WatchFilterId>("all");
  const [watchKind, setWatchKind] = useState<"person" | "sect" | "place">("person");
  const watchInputRef = useRef<HTMLInputElement | null>(null);
  const replayInputRef = useRef<HTMLInputElement | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<ObserverDashboardView & { readonly kind: "observer_dashboard" }>(
    "observer_dashboard",
    { kind: "observer_dashboard" },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<WindowCommandResult> => {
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
    return res;
  };

  const data = query.data;
  const activeCanonicalPreset = normalizeStorytellerPresetId(data?.storyteller_preset);
  const unlockedMilestones = new Set<string>(data?.milestones ?? []);
  const activeTimeline = TIMELINE_FILTERS.find((t) => t.id === timelineFilter) ?? TIMELINE_FILTERS[0]!;
  const filteredWatched = (data?.watched ?? []).filter((e) =>
    watchFilter === "all"
      ? true
      : watchFilter === "person"
        ? isPersonWatchKind(e.target_kind)
        : e.target_kind === watchFilter,
  );
  const filteredHeadlines = (data?.recent_headlines ?? []).filter((line) => matchesTimeline(line, timelineFilter));

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={busyCmd ? undefined : onClose}>
      <div
        ref={dialogRef}
        className="ttd-kit-card-framed"
        style={FRAME_STYLE}
        data-testid="overlay-observer_journal"
        role="dialog"
        aria-modal="true"
        aria-label={uiText(lang, "Observer Journal", "Nhật Ký Quan Sát", "观想日志")}
        onClick={(ev) => ev.stopPropagation()}
      >
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />

        {/* Dynamic Painted Category Banner Header */}
        <div style={{ position: "relative", height: 98, overflow: "hidden", flexShrink: 0, borderBottom: "2px solid var(--ttd-brass-bright)" }}>
          <img
            src={resolveBannerArt(activeTimeline.banner)}
            alt={uiText(lang, "Observer Chronicle", "Nhật Ký Quan Sát", "观想日志")}
            style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
          />
          <div style={{ position: "absolute", inset: 0, background: "linear-gradient(180deg, transparent 10%, var(--ttd-lacquer-translucent) 96%)" }} />
          <div style={{ position: "absolute", left: 14, right: 12, bottom: 10, display: "flex", alignItems: "center", gap: 10 }}>
            <span className="ttd-kit-crest-socket" style={{ width: 46, height: 46, flexShrink: 0 }}>
              <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={28} height={28} style={{ objectFit: "contain" }} />
            </span>
            <div style={{ flex: 1, minWidth: 0 }}>
              <h2 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-gold-text)" }}>
                {uiText(lang, "Observer Chronicle & Watchlist", "Nhật Ký Quan Sát", "观想日志与关注")}
              </h2>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
                {data !== null
                  ? `Y${data.year} · ${formatSeason(data.season, lang)} · ${resolveStorytellerPresetLabel(data.storyteller_preset, lang)}`
                  : uiText(lang, "Continental watch desk", "Đài quan sát đại lục", "大陆观想台")}
              </div>
            </div>
            <button type="button" className="ttd-chrome-btn" disabled={busyCmd} onClick={onClose} data-testid="btn-close-observer_journal" aria-label={uiText(lang, "Close", "Đóng", "关闭")}>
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
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Mode", "Chế độ", "模式")}</span>
                  <span style={KPI_VALUE_STYLE} data-testid="observer-mode-status">
                    {data.observer_mode ? uiText(lang, "Observer", "Quan Sát", "观想") : uiText(lang, "Player", "Đạo Hữu", "玩家")}
                  </span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Living", "Còn sống", "在世")}</span>
                  <span style={KPI_VALUE_STYLE}>{data.living_count.toLocaleString(lang === "vi" ? "vi-VN" : lang === "zh_CN" ? "zh-CN" : "en-US")}</span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Watched", "Đang theo dõi", "已关注")}</span>
                  <span style={KPI_VALUE_STYLE}>{data.watched.length}</span>
                </div>
              </div>
              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  aria-pressed={data.observer_mode}
                  className={`ttd-btn ttd-btn-compact ${data.observer_mode ? "ttd-btn-active" : ""}`}
                  disabled={busyCmd}
                  data-testid="btn-observer-toggle"
                  style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
                  onClick={() =>
                    void runAction(() => dispatchWindowCommand({ kind: "set_observer_mode", enabled: !data.observer_mode, detach: false }))
                  }
                >
                  <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={14} height={14} />
                  {data.observer_mode ? uiText(lang, "Exit Observer Mode", "Thoát Quan Sát", "退出观想模式") : uiText(lang, "Enter Observer Mode", "Vào Quan Sát", "进入观想模式")}
                </button>
                {STORYTELLER_PRESETS.map((preset) => (
                  <button
                    key={preset.preset_id}
                    type="button"
                    aria-pressed={activeCanonicalPreset === preset.preset_id}
                    className={`ttd-btn ttd-btn-compact ${activeCanonicalPreset === preset.preset_id ? "ttd-btn-active" : ""}`}
                    disabled={busyCmd}
                    data-testid={`observer-preset-${preset.preset_id}`}
                    style={{ display: "inline-flex", alignItems: "center", gap: 4 }}
                    onClick={() =>
                      void runAction(() => dispatchWindowCommand({ kind: "set_storyteller_rules", preset: preset.preset_id, overrides: {} }))
                    }
                  >
                    <img src={preset.icon} alt="" width={14} height={14} />
                    {uiText(lang, preset.en, preset.vi, preset.zh)}
                  </button>
                ))}
              </div>
            </section>
          )}

          {cmdStatus !== null && (
            <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="observer-command-status">
              {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
            </div>
          )}

          {query.loading && data === null && (
            <div style={NOTICE_STYLE}>{uiText(lang, "Loading observer dashboard...", "Đang tải nhật ký quan sát...", "正在加载观想仪表盘...")}</div>
          )}
          {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

          {data !== null && (
            <>
              {/* Watchlist with category filter & milestone star badges */}
              <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
                    <img src="/assets/icons/ui/badge_watch_star_double.png" alt="" width={16} height={16} />
                    {uiText(lang, "Watched Cast & Pins", "Danh Sách Theo Dõi", "关注人物与标记")}
                  </span>
                  <span style={SUBTLE_LABEL_STYLE}>{filteredWatched.length}/{data.watched.length}</span>
                </h3>
                <div style={FILTER_ROW_STYLE}>
                  {([
                    ["all", "All", "Tất cả", "全部"],
                    ["person", "Cultivators", "Tu sĩ", "修士"],
                    ["sect", "Sects", "Tông môn", "宗门"],
                    ["place", "Places", "Địa điểm", "地点"],
                  ] as const).map(([id, en, vi, zh]) => (
                    <button
                      key={id}
                      type="button"
                      aria-pressed={watchFilter === id}
                      className={`ttd-btn ttd-btn-compact ${watchFilter === id ? "ttd-btn-active" : ""}`}
                      onClick={() => {
                        playUiCue("tab_switch");
                        setWatchFilter(id);
                      }}
                    >
                      {uiText(lang, en, vi, zh)}
                    </button>
                  ))}
                </div>
                <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                  <select className="ttd-input" style={{ flex: "none", width: 102 }} value={watchKind} onChange={(ev) => setWatchKind(ev.currentTarget.value as "person" | "sect" | "place")}>
                    <option value="person">{uiText(lang, "Person", "Nhân vật", "修士")}</option>
                    <option value="sect">{uiText(lang, "Sect", "Tông môn", "宗门")}</option>
                    <option value="place">{uiText(lang, "Place", "Địa điểm", "地点")}</option>
                  </select>
                  <UncontrolledTextInput
                    id="observer-watch-input"
                    inputRef={watchInputRef}
                    className="ttd-input"
                    ariaLabel={uiText(lang, "Entity ID to watch", "Mã thực thể cần theo dõi", "要关注的实体编号")}
                    placeholder="p1 / s1 / l1"
                  />
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busyCmd}
                    data-testid="btn-observer-add-watch"
                    onClick={() => {
                      const rawId = watchInputRef.current?.value.trim() ?? "";
                      if (rawId.length === 0) return;
                      void runAction(() => dispatchWindowCommand({ kind: "observer_watch", watch_kind: watchKind, target_id: rawId, watched: true })).then((res) => {
                        if (res.ok && watchInputRef.current !== null) watchInputRef.current.value = "";
                      });
                    }}
                  >
                    {uiText(lang, "Watch", "Theo dõi", "关注")}
                  </button>
                </div>
                {filteredWatched.length === 0 ? (
                  <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
                    {uiText(lang, "No watched entities match this filter.", "Chưa theo dõi mục nào khớp bộ lọc.", "没有匹配此筛选的关注对象。")}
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
                            onClose();
                            if (entry.target_kind === "place") {
                              openOverlay("places_panel", entry.target_id);
                            } else {
                              navigateToWindow(entry.target_kind === "sect" ? "sect" : "character", entry.target_id);
                            }
                          }}
                        >
                          {entry.label}
                        </button>
                        <span style={{ flex: 1, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{entry.detail}</span>
                        <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd} onClick={() => void runAction(() => dispatchWindowCommand({ kind: "observer_watch", watch_kind: entry.target_kind, target_id: entry.target_id, watched: false }))}>
                          {uiText(lang, "Drop", "Bỏ", "取消")}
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
                    {uiText(lang, "Pinned Spectator Replays", "Trận Đấu Đã Ghim", "已置顶观战回放")}
                  </span>
                  <span style={SUBTLE_LABEL_STYLE}>{data.pinned_replays.length}</span>
                </h3>
                <div style={{ display: "flex", gap: 6 }}>
                  <UncontrolledTextInput
                    id="observer-replay-input"
                    inputRef={replayInputRef}
                    className="ttd-input"
                    ariaLabel={uiText(lang, "Replay ID to pin", "Mã trận đấu cần ghim", "要置顶的回放编号")}
                    placeholder="practice_0 / divine_duel_0"
                  />
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    data-testid="btn-observer-pin-replay"
                    onClick={() => {
                      const rawRid = replayInputRef.current?.value.trim() ?? "";
                      if (rawRid.length === 0) return;
                      void runAction(() => dispatchWindowCommand({ kind: "observer_pin_replay", replay_id: rawRid, pinned: true })).then((res) => {
                        if (res.ok && replayInputRef.current !== null) replayInputRef.current.value = "";
                      });
                    }}
                  >
                    {uiText(lang, "Pin Replay", "Ghim", "置顶回放")}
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
                          <button
                            type="button"
                            className="ttd-btn ttd-btn-compact"
                            disabled={busyCmd}
                            onClick={() =>
                              void (async () => {
                                setBusyCmd(true);
                                setCmdStatus(null);
                                try {
                                  const reply = await postCommand({ kind: "replay_spectator_fight", replay_id: rid });
                                  if (reply.kind === "fight_playback") {
                                    playUiCue("button_click");
                                    onClose();
                                    navigateToWindow("fight", reply.fight_id || rid, "playback");
                                  } else if (reply.kind === "error") {
                                    playUiCue("refusal");
                                    setCmdStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
                                  } else if (reply.kind === "sim_fault") {
                                    playUiCue("refusal");
                                    setCmdStatus({ ok: false, message: reply.reason, errorCode: "sim_fault" });
                                  }
                                } catch (err: unknown) {
                                  playUiCue("refusal");
                                  setCmdStatus({ ok: false, message: err instanceof Error ? err.message : String(err), errorCode: "replay_failed" });
                                } finally {
                                  setBusyCmd(false);
                                }
                              })()
                            }
                          >
                            {uiText(lang, "Replay", "Phát lại", "回放")}
                          </button>
                          <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd} onClick={() => void runAction(() => dispatchWindowCommand({ kind: "observer_pin_replay", replay_id: rid, pinned: false }))}>
                            {uiText(lang, "Unpin", "Gỡ", "取消置顶")}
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
                    aria-pressed={timelineFilter === tf.id}
                    className={`ttd-btn ttd-btn-compact ${timelineFilter === tf.id ? "ttd-btn-active" : ""}`}
                    style={{ display: "inline-flex", alignItems: "center", gap: 4 }}
                    onClick={() => {
                      playUiCue("tab_switch");
                      setTimelineFilter(tf.id);
                    }}
                  >
                    <img src={tf.icon} alt="" width={14} height={14} />
                    {uiText(lang, tf.en, tf.vi, tf.zh)}
                  </button>
                ))}
              </div>

              <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }} data-testid="observer-milestones-section">
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Thiên Đạo Journal Milestones", "Cột Mốc Nhật Ký Thiên Đạo", "天道日志里程碑")}</span>
                  <span style={SUBTLE_LABEL_STYLE}>{unlockedMilestones.size}/{JOURNAL_MILESTONES.length}</span>
                </h3>
                <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(180px, 1fr))", gap: 5 }}>
                  {JOURNAL_MILESTONES.map((ms) => {
                    const unlocked = unlockedMilestones.has(ms.id);
                    return (
                      <div key={ms.id} style={{ display: "flex", alignItems: "center", gap: 6, padding: "4px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: unlocked ? "var(--ttd-parchment-light)" : "var(--ttd-parchment-recess)", fontSize: "var(--ttd-text-xs)", opacity: unlocked ? 1 : 0.72 }}>
                        <img src={unlocked ? "/assets/icons/ui/achievement_earned.png" : "/assets/icons/ui/badge_lock_brass.png"} alt="" width={14} height={14} />
                        <span style={{ color: "var(--ttd-ink-dark)" }}>{uiText(lang, ms.en, ms.vi, ms.zh)}</span>
                      </div>
                    );
                  })}
                </div>
              </section>

              <div style={{ position: "relative", zIndex: 1 }}>
                <TextPanel
                  title={uiText(lang, "Recent Headlines", "Tin Tức Gần Đây", "近期要闻")}
                  sections={filteredHeadlines.map((line, idx) => ({ id: `headline-${idx}`, markup: line }))}
                  emptyText={uiText(lang, "No headlines match this timeline filter.", "Chưa có tin tức khớp bộ lọc dòng thời gian.", "暂无符合筛选条件的要闻。")}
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
