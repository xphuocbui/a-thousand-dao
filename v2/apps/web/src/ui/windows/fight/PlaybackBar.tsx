/**
 * Single-row Fight playback control strip matching v1 `04_combat.png`:
 * `⏮` `Play`/`Pause` `⏭` | `0.5× 1× 2× 4×` | `Auto-Pace` | `Skip to result` |
 * scrub slider | `X.X / Y.Y s` | `● Fight Log (L)` | `Back to map (Esc)` |
 * `Calm` | `SFX On` | `Flash: N/3s`.
 */

import type { CSSProperties } from "react";
import { useWindowLocale } from "../../components/window_runtime.js";
import { trFight } from "./fight_l10n.js";

export const PLAYBACK_SPEEDS = [0.5, 1, 2, 4] as const;
export type PlaybackSpeed = (typeof PLAYBACK_SPEEDS)[number];

export interface PlaybackBarProps {
  readonly playing: boolean;
  readonly speed: PlaybackSpeed;
  readonly paceMult?: number;
  readonly autoPace: boolean;
  readonly tMs: number;
  readonly durationMs: number;
  readonly reducedMotion: boolean;
  readonly muted: boolean;
  readonly logOpen: boolean;
  readonly flashesInWindow: number;
  readonly activeArchetype: string;
  readonly onTogglePlay: () => void;
  readonly onSelectSpeed: (speed: PlaybackSpeed) => void;
  readonly onToggleAutoPace: () => void;
  readonly onStepBeat: (delta: -1 | 1) => void;
  readonly onScrub: (tMs: number) => void;
  readonly onSkipToEnd: () => void;
  readonly onToggleLog: () => void;
  readonly onBackToMap: () => void;
  readonly onToggleReducedMotion: () => void;
  readonly onToggleMute: () => void;
}

const BAR_STYLE: CSSProperties = {
  height: 40,
  flexShrink: 0,
  display: "flex",
  flexWrap: "nowrap",
  alignItems: "center",
  gap: 4,
  padding: "0 8px",
  backgroundColor: "var(--ttd-lacquer-deep)",
  borderTop: "1.5px solid var(--ttd-brass-bright)",
  pointerEvents: "auto",
  overflow: "hidden",
};

const COMPACT_BTN_STYLE: CSSProperties = {
  padding: "3px 6px",
  fontSize: "var(--ttd-text-xs)",
  lineHeight: 1.2,
  whiteSpace: "nowrap",
  flexShrink: 0,
};

const READOUT_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-xs)",
  fontVariantNumeric: "tabular-nums",
  color: "var(--ttd-gold-text)",
  padding: "3px 6px",
  borderRadius: 3,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-recess)",
  whiteSpace: "nowrap",
  flexShrink: 0,
};

const BADGE_STYLE: CSSProperties = {
  padding: "3px 6px",
  fontSize: "var(--ttd-text-xs)",
  borderRadius: 3,
  border: "1px solid var(--ttd-gilt)",
  backgroundColor: "var(--ttd-rosewood-elevated)",
  color: "var(--ttd-bone-muted)",
  whiteSpace: "nowrap",
  flexShrink: 0,
};

function fmtSec(ms: number): string {
  return `${(ms / 1000).toFixed(1)}`;
}

/** Single-row scrub-exact Fight playback control bar matching v1 `04_combat.png`. */
export function PlaybackBar({
  playing,
  speed,
  paceMult = 1,
  autoPace,
  tMs,
  durationMs,
  reducedMotion,
  muted,
  logOpen,
  flashesInWindow,
  activeArchetype,
  onTogglePlay,
  onSelectSpeed,
  onToggleAutoPace,
  onStepBeat,
  onScrub,
  onSkipToEnd,
  onToggleLog,
  onBackToMap,
  onToggleReducedMotion,
  onToggleMute,
}: PlaybackBarProps) {
  const lang = useWindowLocale();
  return (
    <div style={BAR_STYLE} data-testid="fight-playback-bar">
      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={COMPACT_BTN_STYLE}
        onClick={() => onStepBeat(-1)}
        title={trFight(lang, "Previous beat", "Nhịp trước", "上一节拍")}
        aria-label={trFight(lang, "Previous beat", "Nhịp trước", "上一节拍")}
        data-testid="btn-fight-step-prev"
      >
        ⏮
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={{ ...COMPACT_BTN_STYLE, minWidth: 46 }}
        onClick={onTogglePlay}
        data-testid="btn-fight-play-pause"
      >
        {playing ? trFight(lang, "Pause", "Tạm dừng", "暂停") : trFight(lang, "Play", "Phát", "播放")}
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={COMPACT_BTN_STYLE}
        onClick={() => onStepBeat(1)}
        title={trFight(lang, "Next beat", "Nhịp tiếp", "下一节拍")}
        aria-label={trFight(lang, "Next beat", "Nhịp tiếp", "下一节拍")}
        data-testid="btn-fight-step-next"
      >
        ⏭
      </button>

      <div style={{ display: "flex", gap: 2, flexShrink: 0 }} role="group" aria-label={trFight(lang, "Playback speed", "Tốc độ phát", "播放倍速")}>
        {PLAYBACK_SPEEDS.map((spd) => (
          <button
            key={spd}
            type="button"
            className={`ttd-btn ttd-btn-compact ${speed === spd ? "ttd-btn-active" : ""}`}
            style={COMPACT_BTN_STYLE}
            onClick={() => onSelectSpeed(spd)}
            data-testid={`btn-fight-speed-${String(spd).replace(".", "_")}`}
          >
            {spd}×
          </button>
        ))}
      </div>

      <button
        type="button"
        className={`ttd-btn ttd-btn-compact ${autoPace ? "ttd-btn-active" : ""}`}
        style={COMPACT_BTN_STYLE}
        onClick={onToggleAutoPace}
        title={`${trFight(lang, "Current archetype:", "Hiệu ứng hiện tại:", "当前招式原型：")} ${activeArchetype}`}
        data-testid="btn-fight-auto-pace"
      >
        {trFight(lang, "Auto-Pace", "Tự Điều Nhịp", "自动节奏")} · {Number((autoPace ? speed * paceMult : speed).toFixed(2))}×
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={COMPACT_BTN_STYLE}
        onClick={onSkipToEnd}
        data-testid="btn-fight-skip-result"
      >
        {trFight(lang, "Skip to result", "Bỏ qua tới kết quả", "跳过至结果")}
      </button>

      <input
        type="range"
        min={0}
        max={Math.max(durationMs, 1)}
        step={10}
        value={Math.round(tMs)}
        onChange={(ev) => onScrub(Number(ev.currentTarget.value))}
        aria-label={trFight(lang, "Fight timeline", "Thanh thời gian trận đấu", "战斗进度条")}
        data-testid="input-fight-scrub"
        style={{ flex: 1, minWidth: 80, accentColor: "var(--ttd-brass-bright)", margin: "0 2px" }}
      />

      <span style={READOUT_STYLE} data-testid="fight-time-readout">
        {fmtSec(tMs)} / {fmtSec(durationMs)} s
      </span>

      <button
        type="button"
        className={`ttd-btn ttd-btn-compact ${logOpen ? "ttd-btn-active" : ""}`}
        style={COMPACT_BTN_STYLE}
        onClick={onToggleLog}
        data-testid="btn-fight-log"
      >
        ● {trFight(lang, "Fight Log (L)", "Nhật Ký Đấu (L)", "战报 (L)")}
      </button>

      <button
        type="button"
        className="ttd-btn ttd-btn-compact"
        style={COMPACT_BTN_STYLE}
        onClick={onBackToMap}
        data-testid="btn-fight-back-map"
      >
        {trFight(lang, "Back to map (Esc)", "Về bản đồ (Esc)", "返回地图 (Esc)")}
      </button>

      <button
        type="button"
        className={`ttd-btn ttd-btn-compact ${reducedMotion ? "ttd-btn-active" : ""}`}
        style={COMPACT_BTN_STYLE}
        onClick={onToggleReducedMotion}
        data-testid="btn-fight-reduced-motion"
      >
        {reducedMotion ? trFight(lang, "Calm ✓", "Êm Dịu ✓", "护眼 ✓") : trFight(lang, "Calm", "Êm Dịu", "护眼")}
      </button>

      <button
        type="button"
        className={`ttd-btn ttd-btn-compact ${muted ? "ttd-btn-active" : ""}`}
        style={COMPACT_BTN_STYLE}
        onClick={onToggleMute}
        data-testid="btn-fight-mute"
      >
        {muted ? trFight(lang, "Muted", "Tắt tiếng", "静音") : trFight(lang, "SFX On", "Âm thanh", "音效开")}
      </button>

      <span style={BADGE_STYLE} data-testid="fight-flash-badge" title={`${trFight(lang, "Archetype:", "Kiểu chiêu:", "招式类型：")} ${activeArchetype}`}>
        {trFight(lang, "Flash", "Chớp", "闪光")}: {flashesInWindow}/3s
      </span>

      <span style={{ display: "none" }} data-testid="fight-archetype-badge">
        {activeArchetype}
      </span>
    </div>
  );
}
