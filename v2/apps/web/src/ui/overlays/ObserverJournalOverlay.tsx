/**
 * Auto-registered `observer_journal` v1 `520px` dark-rosewood dialog (`V19` GM-05).
 *
 * Matches `observer_journal_window.gd:19-45,120-132` (`520px` width, dark rosewood
 * shell, 6 category tabs `All / Observe / Intervene / Sculpt / World / Incarnate`) while
 * preserving `btn-observer-toggle`, `btn-observer-add-watch`, `btn-observer-pin-replay`,
 * and `STORYTELLER_PRESETS.map`.
 */

import { useEffect, useRef, useState } from "react";
import type { ObserverDashboardView, WorldSummaryView } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { RosewoodModalFrame } from "../components/RosewoodModalFrame.js";
import { TextPanel } from "../components/TextPanel.js";
import { useModalFocusTrap } from "./modal_focus.js";
import { classifyHeadline, isPersonWatchKind } from "./hud_overlays_helpers.js";
import {
  STORYTELLER_PRESETS,
  normalizeStorytellerPresetId,
  resolveStorytellerPresetLabel,
} from "./storyteller_presets.js";
import {
  ERROR_NOTICE_STYLE, FILTER_ROW_STYLE, NOTICE_STYLE, PILL_BADGE_STYLE, SUBTLE_LABEL_STYLE,
  dispatchWindowCommand, formatSeason, formatUserCommandError, humanizeSlug, navigateToWindow,
  resolveBannerArt, uiText, useWindowLocale, useWindowQuery, type WindowCommandResult,
} from "../components/index.js";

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

const JOURNAL_CAT_TABS = [
  { id: "all", en: "All", vi: "Tất cả", zh: "全部", banner: "thien_dao_header" },
  { id: "observe", en: "Observe", vi: "Quan sát", zh: "观世", banner: "observer_chronicle_header" },
  { id: "intervene", en: "Intervene", vi: "Can thiệp", zh: "干预", banner: "thien_dao_header" },
  { id: "sculpt", en: "Sculpt", vi: "Tạc nhân", zh: "塑形", banner: "observer_chronicle_header" },
  { id: "world", en: "World", vi: "Thế gian", zh: "天下", banner: "observer_war_header" },
  { id: "incarnate", en: "Incarnate", vi: "Nhập thể", zh: "降世", banner: "observer_economy_header" },
] as const;

type JournalCatId = (typeof JOURNAL_CAT_TABS)[number]["id"];
type WatchFilterId = "all" | "person" | "sect" | "place" | "auction" | "arc";

function matchesCat(line: string, cat: JournalCatId): boolean {
  if (cat === "all" || cat === "observe") return true;
  const h = classifyHeadline(line);
  if (cat === "world") return h === "wars" || h === "economy";
  if (cat === "intervene") return h === "divine";
  return h === "cast" || h === "dramas";
}

function kindIcon(kind: string): string {
  if (kind === "sect") return "/assets/icons/ui/win_sect.png";
  if (kind === "place") return "/assets/icons/ui/win_places.png";
  if (kind === "auction") return "/assets/icons/ui/medallion_trade_flow.png";
  if (kind === "arc") return "/assets/icons/ui/medallion_drama_climax.png";
  return "/assets/icons/ui/win_character.png";
}

function ObserverJournalOverlay({ subject, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { postCommand, openOverlay } = useSimSession();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  useModalFocusTrap(dialogRef);
  const [catTab, setCatTab] = useState<JournalCatId>("all");
  const [watchFilter, setWatchFilter] = useState<WatchFilterId>("all");
  const [watchKind, setWatchKind] = useState<"person" | "sect" | "place">("person");
  const [highlightedId, setHighlightedId] = useState<string>(subject.trim());
  const [confirmDetach, setConfirmDetach] = useState(false);
  const watchInputRef = useRef<HTMLInputElement | null>(null);
  const replayInputRef = useRef<HTMLInputElement | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  useEffect(() => {
    const clean = subject.trim();
    setHighlightedId(clean);
    if (clean.length > 0 && dialogRef.current !== null) {
      dialogRef.current.querySelector<HTMLElement>(`[data-journal-id="${clean}"]`)?.scrollIntoView?.({ block: "nearest" });
    }
  }, [subject]);

  const query = useWindowQuery<ObserverDashboardView & { readonly kind: "observer_dashboard" }>("observer_dashboard", { kind: "observer_dashboard" });
  const worldQuery = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>("observer_journal_world", { kind: "world_summary" });
  const hasEmbodiedPlayer = Boolean(worldQuery.data?.player_id && worldQuery.data.player_id.length > 0);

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
  const activeCat = JOURNAL_CAT_TABS.find((t) => t.id === catTab) ?? JOURNAL_CAT_TABS[0]!;
  const filteredWatched = (data?.watched ?? []).filter((e) =>
    watchFilter === "all" ? true : watchFilter === "person" ? isPersonWatchKind(e.target_kind) : e.target_kind === watchFilter,
  );
  const filteredHeadlines = (data?.recent_headlines ?? []).filter((line) => matchesCat(line, catTab));

  const openWatchTargetPicker = (): void => {
    playUiCue("button_click");
    openOverlay("material_picker", "", {
      mode: "companion",
      title: uiText(lang, "Pick Cultivator to Watch", "Chọn Tu Sĩ Theo Dõi", "选择关注修士"),
      onSelect: (pickedId: string) => {
        setWatchKind("person");
        if (watchInputRef.current !== null) watchInputRef.current.value = pickedId;
      },
    });
  };

  const subtitleBadge =
    data !== null ? (
      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", whiteSpace: "nowrap" }}>
        {`Y${data.year} · ${formatSeason(data.season, lang)} · ${resolveStorytellerPresetLabel(data.storyteller_preset, lang)}`}
      </span>
    ) : undefined;

  const sceneSlot = (
    <div style={{ position: "relative", height: 74, overflow: "hidden" }}>
      <img
        src={resolveBannerArt(activeCat.banner)}
        alt=""
        style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 35%", display: "block" }}
      />
      <div style={{ position: "absolute", inset: 0, background: "linear-gradient(180deg, transparent 10%, var(--ttd-lacquer-translucent) 96%)" }} />
    </div>
  );

  return (
    <div ref={dialogRef}>
      <RosewoodModalFrame
        width={520}
        maxWidth="calc(100vw - 24px)"
        maxHeight="min(640px, calc(100vh - 28px))"
        title={uiText(lang, "Observer Journal", "Nhật Ký Quan Sát", "观想日志")}
        emblemUrl="/assets/icons/ui/badge_observer_eye.png"
        {...(subtitleBadge !== undefined ? { badges: subtitleBadge } : {})}
        sceneSlot={sceneSlot}
        variant="parchment"
        scrimClose={!busyCmd}
        {...(!busyCmd ? { onClose } : {})}
        closeDisabled={busyCmd}
        closeTestId="btn-close-observer_journal"
        testId="overlay-observer_journal"
        zIndexVar="--ttd-z-observer-journal"
      >
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {/* 6 Category Tabs */}
          <div className="ttd-tab-bar">
            {JOURNAL_CAT_TABS.map((t) => (
              <button
                key={t.id}
                type="button"
                aria-pressed={catTab === t.id}
                className={`ttd-v1-tab ${catTab === t.id ? "ttd-v1-tab-active" : ""}`}
                style={{ minHeight: 24, padding: "2px 7px", fontSize: "var(--ttd-text-xs)" }}
                onClick={() => {
                  playUiCue("tab_switch");
                  setCatTab(t.id);
                }}
              >
                {uiText(lang, t.en, t.vi, t.zh)}
              </button>
            ))}
          </div>

          {cmdStatus !== null && (
            <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="observer-command-status">
              {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
            </div>
          )}

          {query.loading && data === null && <div style={NOTICE_STYLE}>{uiText(lang, "Loading observer dashboard...", "Đang tải nhật ký...", "正在加载...")}</div>}
          {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

          {data !== null && (
            <>
              {/* Mode & Storyteller Presets */}
              <section className="ttd-v1-inset" style={{ padding: 8, display: "flex", flexDirection: "column", gap: 6 }}>
                <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
                  <span data-testid="observer-mode-status">
                    {data.observer_mode
                      ? (hasEmbodiedPlayer ? uiText(lang, "Observer Peek", "Quan Sát Tạm", "观想预览") : uiText(lang, "Observer", "Quan Sát", "观想"))
                      : uiText(lang, "Player", "Đạo Hữu", "玩家")}
                  </span>
                  <span>{uiText(lang, `Living ${data.living_count} · Watched ${data.watched.length}`, `Còn sống ${data.living_count} · Theo dõi ${data.watched.length}`, `在世 ${data.living_count} · 关注 ${data.watched.length}`)}</span>
                </div>
                <div style={FILTER_ROW_STYLE}>
                  <button
                    type="button"
                    aria-pressed={data.observer_mode}
                    className={`ttd-v1-tab ${data.observer_mode ? "ttd-v1-tab-active" : ""}`}
                    disabled={busyCmd || (data.observer_mode && !hasEmbodiedPlayer)}
                    data-testid="btn-observer-toggle"
                    style={{ minHeight: 24, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
                    onClick={() => void runAction(() => dispatchWindowCommand({ kind: "set_observer_mode", enabled: !data.observer_mode, detach: false }))}
                  >
                    {data.observer_mode ? uiText(lang, "Exit Observer", "Thoát Quan Sát", "退出观想") : uiText(lang, "Observer Peek", "Quan Sát Tạm", "观想预览")}
                  </button>
                  {hasEmbodiedPlayer && (
                    <>
                      <button
                        type="button"
                        className={confirmDetach ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-wood-btn"}
                        disabled={busyCmd}
                        data-testid="btn-observer-detach"
                        onClick={() => {
                          if (!confirmDetach) { setConfirmDetach(true); return; }
                          setConfirmDetach(false);
                          void runAction(() => dispatchWindowCommand({ kind: "set_observer_mode", enabled: true, detach: true })).then((res) => {
                            if (res.ok) worldQuery.refetch();
                          });
                        }}
                      >
                        {confirmDetach ? uiText(lang, "Confirm Detach?", "Xác nhận tách?", "确认脱离？") : uiText(lang, "Detach", "Tách sang Quan Sát", "脱离观想")}
                      </button>
                      {confirmDetach && (
                        <button type="button" className="ttd-wood-btn" disabled={busyCmd} onClick={() => setConfirmDetach(false)}>
                          {uiText(lang, "Cancel", "Hủy", "取消")}
                        </button>
                      )}
                    </>
                  )}
                  {STORYTELLER_PRESETS.map((preset) => (
                    <button
                      key={preset.preset_id}
                      type="button"
                      aria-pressed={activeCanonicalPreset === preset.preset_id}
                      className={`ttd-v1-tab ${activeCanonicalPreset === preset.preset_id ? "ttd-v1-tab-active" : ""}`}
                      disabled={busyCmd}
                      data-testid={`observer-preset-${preset.preset_id}`}
                      style={{ minHeight: 24, padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }}
                      onClick={() => void runAction(() => dispatchWindowCommand({ kind: "set_storyteller_rules", preset: preset.preset_id, overrides: {} }))}
                    >
                      <img src={preset.icon} alt="" width={12} height={12} />
                      <span>{uiText(lang, preset.en, preset.vi, preset.zh)}</span>
                    </button>
                  ))}
                </div>
              </section>

              {/* Watchlist Management */}
              <section className="ttd-v1-inset" style={{ padding: 8, display: "flex", flexDirection: "column", gap: 6 }}>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                  <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
                    {uiText(lang, "Watched Cast & Pins", "Danh Sách Theo Dõi", "关注人物")}
                  </strong>
                  <span style={SUBTLE_LABEL_STYLE}>{filteredWatched.length}/{data.watched.length}</span>
                </div>
                <div style={FILTER_ROW_STYLE}>
                  {(["all", "person", "sect", "place", "auction", "arc"] as const).map((id) => (
                    <button key={id} type="button" className={`ttd-v1-tab ${watchFilter === id ? "ttd-v1-tab-active" : ""}`} style={{ minHeight: 22, padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }} onClick={() => setWatchFilter(id)}>
                      {humanizeSlug(id)}
                    </button>
                  ))}
                </div>
                <div style={{ display: "flex", gap: 4, flexWrap: "wrap", alignItems: "center" }}>
                  {([["person", "Person", "Tu sĩ", "修士"], ["sect", "Sect", "Tông", "宗门"], ["place", "Place", "Địa điểm", "地点"]] as const).map(([k, en, vi, zh]) => (
                    <button
                      key={k}
                      type="button"
                      aria-pressed={watchKind === k}
                      className={`ttd-v1-tab ${watchKind === k ? "ttd-v1-tab-active" : ""}`}
                      style={{ minHeight: 22, padding: "1px 7px", fontSize: "var(--ttd-text-xs)" }}
                      onClick={() => setWatchKind(k)}
                    >
                      {uiText(lang, en, vi, zh)}
                    </button>
                  ))}
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    disabled={busyCmd}
                    data-testid="btn-observer-pick-watch"
                    style={{ marginLeft: "auto", padding: "1px 7px", fontSize: "var(--ttd-text-xs)" }}
                    onClick={openWatchTargetPicker}
                  >
                    {uiText(lang, "Pick Target", "Chọn Mục Tiêu", "挑选目标")}
                  </button>
                </div>
                <div style={{ display: "flex", gap: 4 }}>
                  <UncontrolledTextInput
                    id="observer-watch-input"
                    inputRef={watchInputRef}
                    className="ttd-input"
                    placeholder={uiText(lang, "Pick target or enter ID...", "Chọn mục tiêu hoặc nhập mã...", "挑选目标或输入编号...")}
                  />
                  <button
                    type="button"
                    className="ttd-wood-btn"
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
                    {uiText(lang, "Watch", "Theo", "关注")}
                  </button>
                </div>
                {filteredWatched.map((entry) => {
                  const isHi = highlightedId.length > 0 && highlightedId === entry.target_id;
                  return (
                    <div key={`${entry.target_kind}-${entry.target_id}`} data-journal-id={entry.target_id} data-highlighted={isHi ? "true" : "false"} style={{ display: "flex", alignItems: "center", gap: 6, padding: "4px 6px", borderRadius: 2, border: isHi ? "2px solid var(--ttd-cinnabar)" : "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)", fontSize: "var(--ttd-text-xs)" }}>
                      <img src={kindIcon(entry.target_kind)} alt="" width={14} height={14} />
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(entry.target_kind)}</span>
                      <button
                        type="button"
                        className="ttd-tooltip-link"
                        data-testid={`observer-watch-link-${entry.target_id}`}
                        onClick={() => {
                          switch (entry.target_kind) {
                            case "place": onClose(); openOverlay("places_panel", entry.target_id); break;
                            case "sect": onClose(); navigateToWindow("sect", entry.target_id); break;
                            case "auction": onClose(); navigateToWindow("auction", entry.target_id); break;
                            case "arc": setHighlightedId(entry.target_id); break;
                            default: onClose(); navigateToWindow("character", entry.target_id); break;
                          }
                        }}
                      >
                        {entry.label}
                      </button>
                      <span style={{ flex: 1, color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{entry.detail}</span>
                      <button type="button" className="ttd-wood-btn" style={{ padding: "1px 5px", fontSize: "var(--ttd-text-xs)" }} disabled={busyCmd} onClick={() => void runAction(() => dispatchWindowCommand({ kind: "observer_watch", watch_kind: entry.target_kind, target_id: entry.target_id, watched: false }))}>
                        ×
                      </button>
                    </div>
                  );
                })}
              </section>

              {/* Pinned Replays */}
              <section className="ttd-v1-inset" style={{ padding: 8, display: "flex", flexDirection: "column", gap: 6 }}>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                  <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
                    {uiText(lang, "Pinned Spectator Replays", "Trận Đấu Đã Ghim", "置顶观战回放")}
                  </strong>
                  <span style={SUBTLE_LABEL_STYLE}>{data.pinned_replays.length}</span>
                </div>
                <div style={{ display: "flex", gap: 4 }}>
                  <UncontrolledTextInput id="observer-replay-input" inputRef={replayInputRef} className="ttd-input" placeholder="practice_0" />
                  <button
                    type="button"
                    className="ttd-wood-btn"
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
                    {uiText(lang, "Pin", "Ghim", "置顶")}
                  </button>
                </div>
                {data.pinned_replays.map((rid) => (
                  <div key={rid} style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, padding: "4px 6px", border: "1px solid var(--ttd-parchment-border)", borderRadius: 2, backgroundColor: "var(--ttd-parchment-base)", fontSize: "var(--ttd-text-xs)" }}>
                    <span>{rid}</span>
                    <div style={{ display: "flex", gap: 4 }}>
                      <button
                        type="button"
                        className="ttd-wood-btn"
                        disabled={busyCmd}
                        onClick={() =>
                          void (async () => {
                            setBusyCmd(true);
                            try {
                              const reply = await postCommand({ kind: "replay_spectator_fight", replay_id: rid });
                              if (reply.kind === "fight_playback") {
                                onClose();
                                navigateToWindow("fight", reply.fight_id || rid, "playback");
                              } else if (reply.kind === "error") {
                                setCmdStatus({ ok: false, message: reply.error.message, errorCode: reply.error.code });
                              }
                            } finally {
                              setBusyCmd(false);
                            }
                          })()
                        }
                      >
                        {uiText(lang, "Replay", "Phát", "回放")}
                      </button>
                      <button type="button" className="ttd-wood-btn" disabled={busyCmd} onClick={() => void runAction(() => dispatchWindowCommand({ kind: "observer_pin_replay", replay_id: rid, pinned: false }))}>
                        {uiText(lang, "Unpin", "Gỡ", "取消")}
                      </button>
                    </div>
                  </div>
                ))}
              </section>

              {/* Tracked Emergent Arcs */}
              <section className="ttd-v1-inset" style={{ padding: 8, display: "flex", flexDirection: "column", gap: 5 }} data-testid="observer-arcs-section">
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                  <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
                    {uiText(lang, "Emergent Dramas & Arcs", "Tuyến Biến Cố Nổi Bật", "涌现事变与剧情线")}
                  </strong>
                  <span style={SUBTLE_LABEL_STYLE}>{data.arcs.length}</span>
                </div>
                {data.arcs.length === 0 ? (
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {uiText(lang, "No tracked arcs yet.", "Chưa có biến cố đang theo dõi.", "暂无追踪事变。")}
                  </div>
                ) : (
                  data.arcs.map((arc) => {
                    const isHi = highlightedId.length > 0 && highlightedId === arc.id;
                    return (
                      <div key={arc.id} data-journal-id={arc.id} data-highlighted={isHi ? "true" : "false"} style={{ display: "flex", alignItems: "center", gap: 6, padding: "4px 6px", borderRadius: 2, border: isHi ? "2px solid var(--ttd-cinnabar)" : "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)", fontSize: "var(--ttd-text-xs)" }}>
                        <img src="/assets/icons/ui/medallion_drama_climax.png" alt="" width={14} height={14} />
                        <strong style={{ color: "var(--ttd-ink-dark)" }}>{arc.name}</strong>
                        <span style={{ flex: 1, color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{arc.subtitle}</span>
                      </div>
                    );
                  })
                )}
              </section>

              {/* Fallen Memorials */}
              <section className="ttd-v1-inset" style={{ padding: 8, display: "flex", flexDirection: "column", gap: 5 }} data-testid="observer-memorials-section">
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
                  <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
                    {uiText(lang, "Fallen Memorials", "Bia Tưởng Niệm", "陨落纪念碑")}
                  </strong>
                  <span style={SUBTLE_LABEL_STYLE}>{data.memorials.length}</span>
                </div>
                {data.memorials.length === 0 ? (
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                    {uiText(lang, "No fallen watched cultivators yet.", "Chưa có tu sĩ theo dõi nào vẫn lạc.", "暂无陨落关注修士。")}
                  </div>
                ) : (
                  data.memorials.map((mem) => {
                    const isHi = highlightedId.length > 0 && highlightedId === mem.id;
                    return (
                      <div key={mem.id} data-journal-id={mem.id} data-highlighted={isHi ? "true" : "false"} style={{ display: "flex", alignItems: "center", gap: 6, padding: "4px 6px", borderRadius: 2, border: isHi ? "2px solid var(--ttd-cinnabar)" : "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)", fontSize: "var(--ttd-text-xs)" }}>
                        <img src="/assets/icons/ui/badge_memorial_tablet.png" alt="" width={14} height={14} />
                        <button type="button" className="ttd-tooltip-link" onClick={() => { onClose(); navigateToWindow("character", mem.id); }}>
                          {mem.name}
                        </button>
                        <span style={{ flex: 1, color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{mem.subtitle}</span>
                      </div>
                    );
                  })
                )}
              </section>

              {/* Milestones + Headlines */}
              <section className="ttd-v1-inset" style={{ padding: 8, display: "flex", flexDirection: "column", gap: 5 }} data-testid="observer-milestones-section">
                <div style={{ display: "flex", justifyContent: "space-between" }}>
                  <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
                    {uiText(lang, "Journal Milestones", "Cột Mốc Nhật Ký", "日志里程碑")}
                  </strong>
                  <span style={SUBTLE_LABEL_STYLE}>{unlockedMilestones.size}/{JOURNAL_MILESTONES.length}</span>
                </div>
                <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 4 }}>
                  {JOURNAL_MILESTONES.map((ms) => {
                    const unlocked = unlockedMilestones.has(ms.id);
                    return (
                      <div key={ms.id} style={{ display: "flex", alignItems: "center", gap: 5, padding: "3px 5px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: unlocked ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)", fontSize: "var(--ttd-text-xs)", opacity: unlocked ? 1 : 0.72 }}>
                        <img src={unlocked ? "/assets/icons/ui/achievement_earned.png" : "/assets/icons/ui/badge_lock_brass.png"} alt="" width={13} height={13} />
                        <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{uiText(lang, ms.en, ms.vi, ms.zh)}</span>
                      </div>
                    );
                  })}
                </div>
              </section>

              <TextPanel
                title={uiText(lang, "Recent Headlines", "Tin Tức Gần Đây", "近期要闻")}
                sections={filteredHeadlines.map((line, idx) => ({ id: `headline-${idx}`, markup: line }))}
                emptyText={uiText(lang, "No headlines match this filter.", "Chưa có tin tức khớp bộ lọc.", "暂无符合筛选条件的要闻。")}
                maxHeight={150}
                testId="observer-headlines-panel"
              />
            </>
          )}
        </div>
      </RosewoodModalFrame>
    </div>
  );
}

export default ObserverJournalOverlay;
