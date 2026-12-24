/**
 * Auto-registered `observer_journal` modal overlay backed by live `ViewReq::ObserverDashboard`.
 *
 * Manages observer mode (`SetObserverMode`), Storyteller presets (`SetStorytellerRules`),
 * watched entity watchlist (`ObserverWatch`), pinned spectator fight replays
 * (`ObserverPinReplay`, `ReplaySpectatorFight`), and recent chronicle headlines via `TextPanel`.
 */

import { useState, type CSSProperties } from "react";
import type { ObserverDashboardView } from "@ttd/bridge-types";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { IllustratedFrame } from "../components/IllustratedFrame.js";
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
  dispatchWindowCommand,
  formatSeason,
  humanizeSlug,
  navigateToWindow,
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
  { id: "story", en: "Story", vi: "Ký Sự" },
  { id: "classic", en: "Classic", vi: "Cổ Điển" },
  { id: "turbulent", en: "Turbulent", vi: "Loạn Thế" },
] as const;

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  zIndex: 68,
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  padding: 16,
  pointerEvents: "auto",
};

const MODAL_STYLE: CSSProperties = {
  width: 620,
  maxWidth: "calc(100vw - 32px)",
  maxHeight: "calc(100vh - 32px)",
  overflowY: "auto",
  backgroundColor: "var(--ttd-rosewood)",
  border: "1px solid var(--ttd-brass)",
  borderRadius: 4,
  boxShadow: "0 12px 32px var(--ttd-shadow)",
  padding: 12,
  display: "flex",
  flexDirection: "column",
  gap: 10,
};

function ObserverJournalOverlay({ onClose }: OverlayProps) {
  const lang = useWindowLocale();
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
      query.refetch();
    }
  };

  const data = query.data;

  return (
    <div
      style={BACKDROP_STYLE}
      data-testid="overlay-observer_journal"
      role="dialog"
      aria-modal="true"
      aria-label={uiText(lang, "Observer Journal", "Nhật Ký Quan Sát")}
    >
      <div style={MODAL_STYLE}>
        <IllustratedFrame
          title={uiText(lang, "Observer Chronicle & Watchlist", "Nhật Ký Quan Sát")}
          subtitle={
            data !== null
              ? `Y${data.year} · ${formatSeason(data.season, lang)} · ${humanizeSlug(data.storyteller_preset)}`
              : uiText(lang, "Continental watch desk", "Đài quan sát đại lục")
          }
          emblemLabel="QUAN"
          compact
          headerAction={
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={onClose}
              data-testid="btn-close-observer_journal"
            >
              ✕
            </button>
          }
        >
          {data !== null && (
            <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 6 }}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Mode", "Chế độ")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="observer-mode-status">
                  {data.observer_mode
                    ? uiText(lang, "Observer", "Quan Sát")
                    : uiText(lang, "Player", "Đạo Hữu")}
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
          )}

          {data !== null && (
            <div style={FILTER_ROW_STYLE}>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${data.observer_mode ? "ttd-btn-active" : ""}`}
                disabled={busyCmd}
                data-testid="btn-observer-toggle"
                onClick={() =>
                  void runAction(() =>
                    dispatchWindowCommand({
                      kind: "set_observer_mode",
                      enabled: !data.observer_mode,
                      detach: false,
                    }),
                  )
                }
              >
                {data.observer_mode
                  ? uiText(lang, "Exit Observer Mode", "Thoát Quan Sát")
                  : uiText(lang, "Enter Observer Mode", "Vào Quan Sát")}
              </button>
              {STORYTELLER_PRESETS.map((preset) => (
                <button
                  key={preset.id}
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${data.storyteller_preset === preset.id ? "ttd-btn-active" : ""}`}
                  disabled={busyCmd}
                  data-testid={`observer-preset-${preset.id}`}
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand({
                        kind: "set_storyteller_rules",
                        preset: preset.id,
                        overrides: {},
                      }),
                    )
                  }
                >
                  {uiText(lang, preset.en, preset.vi)}
                </button>
              ))}
            </div>
          )}
        </IllustratedFrame>

        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="observer-command-status"
          >
            {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
            {cmdStatus.message}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Loading observer dashboard...", "Đang tải nhật ký quan sát...")}
          </div>
        )}

        {query.error !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert">
            {query.error}
          </div>
        )}

        {data !== null && (
          <>
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Watchlist", "Danh Sách Theo Dõi")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.watched.length}</span>
              </h3>
              <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                <select
                  className="ttd-input"
                  style={{ flex: "none", width: 100 }}
                  value={watchKind}
                  onChange={(ev) =>
                    setWatchKind(ev.currentTarget.value as "person" | "sect" | "place")
                  }
                >
                  <option value="person">{uiText(lang, "Person", "Nhân vật")}</option>
                  <option value="sect">{uiText(lang, "Sect", "Tông môn")}</option>
                  <option value="place">{uiText(lang, "Place", "Địa điểm")}</option>
                </select>
                <UncontrolledTextInput
                  id="observer-watch-input"
                  className="ttd-input"
                  defaultValue={watchId}
                  placeholder="p1 / s1 / l1"
                  debounceMs={50}
                  onDebouncedChange={(raw) => setWatchId(raw.trim())}
                  onCommit={(v) => setWatchId(v.trim())}
                />
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busyCmd || watchId.length === 0}
                  data-testid="btn-observer-add-watch"
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand({
                        kind: "observer_watch",
                        watch_kind: watchKind,
                        target_id: watchId,
                        watched: true,
                      }),
                    )
                  }
                >
                  {uiText(lang, "Watch", "Theo dõi")}
                </button>
              </div>
              {data.watched.length === 0 ? (
                <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                  {uiText(lang, "No watched entities yet.", "Chưa theo dõi mục nào.")}
                </div>
              ) : (
                <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                  {data.watched.map((entry) => (
                    <div
                      key={`${entry.target_kind}-${entry.target_id}`}
                      style={{
                        display: "flex",
                        alignItems: "center",
                        gap: 8,
                        padding: "5px 8px",
                        border: "1px solid var(--ttd-tile-edge)",
                        borderRadius: 3,
                        backgroundColor: "var(--ttd-recess)",
                        fontSize: "var(--ttd-text-compact)",
                      }}
                    >
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(entry.target_kind)}</span>
                      <button
                        type="button"
                        className="ttd-tooltip-link"
                        onClick={() => {
                          const targetWindow =
                            entry.target_kind === "sect"
                              ? "sect"
                              : entry.target_kind === "person"
                                ? "character"
                                : "provinces";
                          navigateToWindow(targetWindow, entry.target_id);
                        }}
                      >
                        {entry.label}
                      </button>
                      <span style={{ flex: 1, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                        {entry.detail}
                      </span>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyCmd}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "observer_watch",
                              watch_kind: entry.target_kind,
                              target_id: entry.target_id,
                              watched: false,
                            }),
                          )
                        }
                      >
                        {uiText(lang, "Drop", "Bỏ")}
                      </button>
                    </div>
                  ))}
                </div>
              )}
            </section>

            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Pinned Spectator Replays", "Trận Đấu Đã Ghim")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.pinned_replays.length}</span>
              </h3>
              <div style={{ display: "flex", gap: 6 }}>
                <UncontrolledTextInput
                  id="observer-replay-input"
                  className="ttd-input"
                  defaultValue={replayId}
                  placeholder="preview_0"
                  debounceMs={50}
                  onDebouncedChange={(raw) => setReplayId(raw.trim())}
                  onCommit={(v) => setReplayId(v.trim())}
                />
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busyCmd || replayId.length === 0}
                  data-testid="btn-observer-pin-replay"
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand({
                        kind: "observer_pin_replay",
                        replay_id: replayId,
                        pinned: true,
                      }),
                    )
                  }
                >
                  {uiText(lang, "Pin Replay", "Ghim")}
                </button>
              </div>
              {data.pinned_replays.length > 0 && (
                <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                  {data.pinned_replays.map((rid) => (
                    <div
                      key={rid}
                      style={{
                        display: "flex",
                        alignItems: "center",
                        justifyContent: "space-between",
                        gap: 6,
                        padding: "4px 8px",
                        border: "1px solid var(--ttd-tile-edge)",
                        borderRadius: 3,
                        backgroundColor: "var(--ttd-recess)",
                        fontSize: "var(--ttd-text-compact)",
                      }}
                    >
                      <span style={{ color: "var(--ttd-parchment)" }}>{rid}</span>
                      <div style={FILTER_ROW_STYLE}>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd}
                          onClick={() =>
                            void runAction(() =>
                              dispatchWindowCommand({
                                kind: "replay_spectator_fight",
                                replay_id: rid,
                              }),
                            )
                          }
                        >
                          {uiText(lang, "Replay", "Phát lại")}
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd}
                          onClick={() =>
                            void runAction(() =>
                              dispatchWindowCommand({
                                kind: "observer_pin_replay",
                                replay_id: rid,
                                pinned: false,
                              }),
                            )
                          }
                        >
                          {uiText(lang, "Unpin", "Gỡ")}
                        </button>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </section>

            <TextPanel
              title={uiText(lang, "Recent Headlines", "Tin Tức Gần Đây")}
              sections={data.recent_headlines.map((line, idx) => ({
                id: `headline-${idx}`,
                markup: line,
              }))}
              emptyText={uiText(lang, "No recent world headlines recorded.", "Chưa có tin tức gần đây.")}
              maxHeight={180}
              testId="observer-headlines-panel"
            />
          </>
        )}
      </div>
    </div>
  );
}

export default ObserverJournalOverlay;
