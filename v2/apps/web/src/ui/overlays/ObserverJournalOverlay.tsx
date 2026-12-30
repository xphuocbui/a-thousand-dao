/**
 * Auto-registered `observer_journal` v1 `520px` isolated Thiên Đạo Sandbox Milestone Journal
 * (`observer_journal_window.gd:3-46,245-410,636-857`, Wave 25E Parity).
 *
 * Primary experience:
 * - Header `ProgressPill` (`unlocked/10`), `74px` hero banner with `BannerProgressGauge`
 * - `IsolationNoticeBanner` stating strict sandbox isolation from mortal achievements
 * - 6 category tabs (`All / Observe / Intervene / Sculpt / World / Incarnate`) filtering the 10 full milestone cards
 * - Rich milestone cards: 44x44 medallion + corner check/lock badge, `Recorded`/`Unrecorded`, full description, meta
 * - Footer progress summary
 *
 * The `Quick Controls` tab opens the v2 observer controls directly (`btn-observer-toggle`,
 * `btn-observer-add-watch`, `btn-observer-pin-replay`, `btn-observer-pick-watch`, `STORYTELLER_PRESETS.map`).
 */

import { useEffect, useRef, useState } from "react";
import type { ObserverDashboardView, WorldSummaryView } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { RosewoodModalFrame } from "../components/RosewoodModalFrame.js";
import { TextPanel } from "../components/TextPanel.js";
import { watchStarMeta } from "../hud/observer_star_semantics.js";
import { useModalFocusTrap } from "./modal_focus.js";
import { classifyHeadline, isPersonWatchKind } from "./hud_overlays_helpers.js";
import {
  JOURNAL_CATEGORY_TABS,
  JOURNAL_MILESTONES,
  collectJournalUnlocks,
  filterJournalMilestones,
  type JournalCategoryId,
} from "./observer_journal_data.js";
import { JournalIsolationNotice, JournalMilestoneCard } from "./observer_journal_cards.js";
import {
  STORYTELLER_PRESETS,
  normalizeStorytellerPresetId,
} from "./storyteller_presets.js";
import {
  ERROR_NOTICE_STYLE, FILTER_ROW_STYLE, NOTICE_STYLE, SUBTLE_LABEL_STYLE,
  dispatchWindowCommand, formatUserCommandError, humanizeSlug, navigateToWindow,
  resolveBannerArt, uiText, useWindowLocale, useWindowQuery, type WindowCommandResult,
} from "../components/index.js";
import { QueryErrorNotice } from "../components/QueryErrorNotice.js";

export const overlay: OverlayMeta = {
  id: "observer_journal",
  zLayer: "modal",
};

type WatchFilterId = "all" | "person" | "sect" | "place" | "auction" | "arc";

function matchesCatHeadline(line: string, cat: JournalCategoryId): boolean {
  if (cat === "all" || cat === "observe") return true;
  const h = classifyHeadline(line);
  if (cat === "world") return h === "wars" || h === "economy";
  if (cat === "intervene") return h === "divine";
  return h === "cast" || h === "dramas";
}

function ObserverJournalOverlay({ subject, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { postCommand, openOverlay } = useSimSession();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  useModalFocusTrap(dialogRef);
  const [catTab, setCatTab] = useState<JournalCategoryId>("all");
  // A subject names a watched entity, which is listed under Quick Controls.
  const [quickOpen, setQuickOpen] = useState(subject.trim().length > 0);
  const [watchFilter, setWatchFilter] = useState<WatchFilterId>("all");
  const [watchKind, setWatchKind] = useState<"person" | "sect" | "place" | "arc">("person");
  const [highlightedId, setHighlightedId] = useState<string>(subject.trim());
  const [confirmDetach, setConfirmDetach] = useState(false);
  const watchInputRef = useRef<HTMLInputElement | null>(null);
  const replayInputRef = useRef<HTMLInputElement | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  useEffect(() => {
    const clean = subject.trim();
    setHighlightedId(clean);
    if (clean.length > 0) setQuickOpen(true);
    if (clean.length > 0 && dialogRef.current !== null) {
      dialogRef.current.querySelector<HTMLElement>(`[data-journal-id="${clean}"]`)?.scrollIntoView?.({ block: "nearest" });
    }
  }, [subject]);

  const query = useWindowQuery<ObserverDashboardView & { readonly kind: "observer_dashboard" }>(
    "observer_dashboard",
    { kind: "observer_dashboard" },
  );
  const worldQuery = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>(
    "observer_journal_world",
    { kind: "world_summary" },
  );
  const hasEmbodiedPlayer = Boolean(worldQuery.data?.player_id && worldQuery.data.player_id.length > 0);

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<WindowCommandResult> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn().finally(() => setBusyCmd(false));
    setCmdStatus(res);
    if (res.ok) {
      playUiCue("button_click");
    } else {
      playUiCue("refusal");
    }
    return res;
  };

  const data = query.data;
  const activeCanonicalPreset = normalizeStorytellerPresetId(data?.storyteller_preset);
  const unlockedMilestones = collectJournalUnlocks(data);
  const unlockedCount = JOURNAL_MILESTONES.filter((m) => unlockedMilestones.has(m.id)).length;
  const totalCount = JOURNAL_MILESTONES.length;
  const progressPct = totalCount > 0 ? Math.round((unlockedCount / totalCount) * 100) : 0;
  const visibleMilestones = filterJournalMilestones(catTab);
  const activeCat = JOURNAL_CATEGORY_TABS.find((t) => t.id === catTab) ?? JOURNAL_CATEGORY_TABS[0]!;
  const filteredWatched = (data?.watched ?? []).filter((e) =>
    watchFilter === "all" ? true : watchFilter === "person" ? isPersonWatchKind(e.target_kind) : e.target_kind === watchFilter,
  );
  const filteredHeadlines = (data?.recent_headlines ?? []).filter((line) => quickOpen || matchesCatHeadline(line, catTab));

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

  const progressPill = (
    <span
      data-testid="journal-progress-pill"
      style={{
        padding: "2px 8px",
        borderRadius: 999,
        border: "1px solid var(--ttd-brass-bright)",
        backgroundColor: "var(--ttd-lacquer-header)",
        color: "var(--ttd-gold-tab)",
        fontSize: "var(--ttd-text-xs)",
        fontWeight: 700,
        fontVariantNumeric: "tabular-nums",
        whiteSpace: "nowrap",
      }}
    >
      {unlockedCount}/{totalCount}
    </span>
  );

  const sceneSlot = (
    <div style={{ position: "relative", height: 74, overflow: "hidden" }}>
      <img
        src={resolveBannerArt(activeCat.banner)}
        alt=""
        style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 35%", display: "block" }}
      />
      <div style={{ position: "absolute", inset: 0, background: "linear-gradient(180deg, transparent 10%, var(--ttd-lacquer-translucent) 96%)" }} />
      <div
        style={{
          position: "absolute",
          left: 12,
          right: 12,
          bottom: 7,
          display: "flex",
          flexDirection: "column",
          gap: 3,
        }}
      >
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "baseline", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
          <strong>{uiText(lang, "Thiên Đạo Chronicle Progress", "Tiến độ Nhật Ký Thiên Đạo", "天道日志进度")}</strong>
          <span style={{ fontVariantNumeric: "tabular-nums" }}>{unlockedCount}/{totalCount} ({progressPct}%)</span>
        </div>
        <div
          data-testid="journal-progress-gauge"
          role="progressbar"
          aria-valuenow={unlockedCount}
          aria-valuemin={0}
          aria-valuemax={totalCount}
          style={{
            height: 6,
            borderRadius: 3,
            backgroundColor: "var(--ttd-lacquer-deep)",
            border: "1px solid var(--ttd-brass-line)",
            overflow: "hidden",
          }}
        >
          <div style={{ width: `${progressPct}%`, height: "100%", backgroundColor: "var(--ttd-brass-bright)" }} />
        </div>
      </div>
    </div>
  );

  return (
    <div ref={dialogRef}>
      <RosewoodModalFrame
        width={520}
        maxWidth="calc(100vw - 24px)"
        maxHeight="min(660px, calc(100vh - 28px))"
        title={uiText(lang, "Thiên Đạo Journal", "Nhật Ký Thiên Đạo", "天道日志")}
        emblemUrl="/assets/icons/ui/seal_thien_dao.png"
        badges={progressPill}
        sceneSlot={sceneSlot}
        variant="parchment"
        scrimClose={!busyCmd}
        {...(!busyCmd ? { onClose } : {})}
        closeDisabled={busyCmd}
        closeTestId="btn-close-observer_journal"
        testId="overlay-observer_journal"
        zIndexVar="--ttd-z-window-modal"
      >
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {!quickOpen && <JournalIsolationNotice lang={lang} />}

          {/* 6 Category Tabs filtering the 10 Milestones */}
          <div className="ttd-tab-bar" role="tablist">
            {JOURNAL_CATEGORY_TABS.map((t) => {
              const catItems = filterJournalMilestones(t.id);
              const catDone = catItems.filter((m) => unlockedMilestones.has(m.id)).length;
              return (
                <button
                  key={t.id}
                  type="button"
                  role="tab"
                  aria-selected={!quickOpen && catTab === t.id}
                  data-testid={`journal-cat-${t.id}`}
                  className={`ttd-v1-tab ${!quickOpen && catTab === t.id ? "ttd-v1-tab-active" : ""}`}
                  style={{ minHeight: 24, padding: "2px 7px", fontSize: "var(--ttd-text-xs)" }}
                  onClick={() => {
                    playUiCue("tab_switch");
                    setCatTab(t.id);
                    setQuickOpen(false);
                  }}
                >
                  {uiText(lang, t.en, t.vi, t.zh)} ({catDone}/{catItems.length})
                </button>
              );
            })}
            <button
              type="button"
              role="tab"
              aria-selected={quickOpen}
              data-testid="journal-tab-quick-controls"
              className={`ttd-v1-tab ${quickOpen ? "ttd-v1-tab-active" : ""}`}
              style={{ minHeight: 24, padding: "2px 7px", fontSize: "var(--ttd-text-xs)" }}
              onClick={() => { playUiCue("tab_switch"); setQuickOpen(true); }}
            >
              {uiText(lang, "Quick Controls", "Điều Khiển Nhanh", "快捷控制")}
            </button>
          </div>

          {query.loading && data === null && (
            <div style={NOTICE_STYLE}>
              {uiText(lang, "Loading Thiên Đạo Journal...", "Đang tải Nhật Ký Thiên Đạo...", "正在加载天道日志...")}
            </div>
          )}
          <QueryErrorNotice query={query} lang={lang} />

          {/* Primary 10-Card Milestone Journal Grid */}
          {!quickOpen && <section style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="observer-milestones-section">
            {visibleMilestones.map((ms) => (
              <JournalMilestoneCard
                key={ms.id}
                ms={ms}
                unlocked={unlockedMilestones.has(ms.id)}
                stamp={unlockedMilestones.get(ms.id) ?? null}
                lang={lang}
              />
            ))}
          </section>}

          {/* Footer Progress Summary */}
          {!quickOpen && <footer
            data-testid="journal-footer-summary"
            style={{
              display: "flex",
              justifyContent: "space-between",
              alignItems: "center",
              padding: "6px 8px",
              borderRadius: 2,
              backgroundColor: "var(--ttd-parchment-tab)",
              border: "1px solid var(--ttd-sepia-line)",
              fontSize: "var(--ttd-text-xs)",
              color: "var(--ttd-ink-gilt)",
              fontWeight: 600,
            }}
          >
            <span>
              {uiText(
                lang,
                `${unlockedCount} of ${totalCount} Thiên Đạo milestones recorded`,
                `Đã ghi nhận ${unlockedCount}/${totalCount} cột mốc Thiên Đạo`,
                `已载录 ${unlockedCount}/${totalCount} 项天道里程碑`,
              )}
            </span>
            <span style={{ fontVariantNumeric: "tabular-nums" }}>{progressPct}%</span>
          </footer>}

          {/* Quick Controls tab: observer toggles, storyteller, watchlist and pinned replays */}
          {data !== null && quickOpen && (
            <section
              role="tabpanel"
              data-testid="journal-quick-controls"
              style={{
                borderRadius: 2,
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: "var(--ttd-parchment-card)",
                overflow: "hidden",
              }}
            >
              <div style={{ padding: 8, display: "flex", flexDirection: "column", gap: 8 }}>
                {cmdStatus !== null && (
                  <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="observer-command-status">
                    {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
                  </div>
                )}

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
                          void runAction(() => dispatchWindowCommand({ kind: "set_observer_mode", enabled: true, detach: true }));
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

                <div style={{ display: "flex", gap: 4, flexWrap: "wrap", alignItems: "center" }}>
                  {(["all", "person", "sect", "place", "auction", "arc"] as const).map((id) => (
                    <button key={id} type="button" className={`ttd-v1-tab ${watchFilter === id ? "ttd-v1-tab-active" : ""}`} style={{ minHeight: 20, padding: "1px 5px", fontSize: "var(--ttd-text-xs)" }} onClick={() => setWatchFilter(id)}>
                      {humanizeSlug(id)}
                    </button>
                  ))}
                  <button type="button" className="ttd-wood-btn" disabled={busyCmd} data-testid="btn-observer-pick-watch" style={{ marginLeft: "auto", padding: "1px 7px", fontSize: "var(--ttd-text-xs)" }} onClick={openWatchTargetPicker}>
                    {uiText(lang, "Pick Target", "Chọn Mục Tiêu", "挑选目标")}
                  </button>
                </div>

                <div style={{ display: "flex", gap: 4, flexWrap: "wrap", alignItems: "center" }}>
                  <div
                    role="radiogroup"
                    aria-label={uiText(lang, "Watch target kind", "Loại mục tiêu theo dõi", "关注对象类型")}
                    data-testid="observer-watch-kind-select"
                    style={{ display: "inline-flex", gap: 2 }}
                  >
                    {(
                      [
                        ["person", "Person", "Nhân vật", "人物"],
                        ["sect", "Sect", "Tông môn", "宗门"],
                        ["place", "Place", "Địa điểm", "地点"],
                        ["arc", "Arc", "Biến cố", "事变"],
                      ] as const
                    ).map(([kindId, en, vi, zh]) => (
                      <button
                        key={kindId}
                        type="button"
                        role="radio"
                        aria-checked={watchKind === kindId}
                        className={`ttd-v1-tab ${watchKind === kindId ? "ttd-v1-tab-active" : ""}`}
                        style={{ minHeight: 24, padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }}
                        onClick={() => setWatchKind(kindId)}
                      >
                        {uiText(lang, en, vi, zh)}
                      </button>
                    ))}
                  </div>
                  <UncontrolledTextInput id="observer-watch-input" inputRef={watchInputRef} className="ttd-input" placeholder={uiText(lang, "Target ID...", "Mã mục tiêu...", "目标编号...")} />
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

                {filteredWatched.map((entry) => (
                  <div key={`${entry.target_kind}-${entry.target_id}`} data-journal-id={entry.target_id} data-highlighted={highlightedId === entry.target_id ? "true" : "false"} style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
                    <span style={SUBTLE_LABEL_STYLE}>{humanizeSlug(entry.target_kind)}</span>
                    <button
                      type="button"
                      className="ttd-tooltip-link"
                      onClick={() => {
                        onClose();
                        const target =
                          entry.target_kind === "sect"
                            ? "sect"
                            : entry.target_kind === "place"
                              ? "places_panel"
                              : entry.target_kind === "arc"
                                ? "world_legends"
                                : "character";
                        navigateToWindow(target, entry.target_id);
                      }}
                    >
                      {entry.label}
                    </button>
                    {entry.star_level != null && (
                      <img src={watchStarMeta(entry.star_level >= 2 ? 2 : 1, lang).icon} alt={watchStarMeta(entry.star_level >= 2 ? 2 : 1, lang).label} width={14} height={14} style={{ flexShrink: 0 }} />
                    )}
                    <span style={{ flex: 1, color: "var(--ttd-ink-muted)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{entry.detail}</span>
                  </div>
                ))}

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
                    {uiText(lang, "Pin Replay", "Ghim", "置顶回放")}
                  </button>
                </div>

                {data.pinned_replays.map((rid) => (
                  <div key={rid} style={{ display: "flex", alignItems: "center", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)" }}>
                    <span>{rid}</span>
                    <button
                      type="button"
                      className="ttd-wood-btn"
                      disabled={busyCmd}
                      onClick={() =>
                        void postCommand({ kind: "replay_spectator_fight", replay_id: rid }).then((reply) => {
                          if (reply.kind === "fight_playback") {
                            onClose();
                            navigateToWindow("fight", reply.fight_id || rid, "playback");
                          }
                        })
                      }
                    >
                      {uiText(lang, "Replay", "Phát", "回放")}
                    </button>
                  </div>
                ))}

                <TextPanel
                  title={uiText(lang, "Recent Headlines", "Tin Tức Gần Đây", "近期要闻")}
                  sections={filteredHeadlines.map((line, idx) => ({ id: `headline-${idx}`, markup: line }))}
                  emptyText={uiText(lang, "No headlines match this filter.", "Chưa có tin tức khớp bộ lọc.", "暂无符合筛选条件的要闻。")}
                  maxHeight={120}
                  testId="observer-headlines-panel"
                />
              </div>
            </section>
          )}
        </div>
      </RosewoodModalFrame>
    </div>
  );
}

export default ObserverJournalOverlay;
