/**
 * Carved `50px` (`42px` @720p) Fight playback control strip matching v1 `26_combat.png`
 * (`V06` P1-11, `W21-06-05`, `W21-06-09`, `W21-06-12`):
 * - `↺` Restart (`0.0 s`, hotkey `R`), `◀◀` `Play`/`Pause` `▶▶`, `0.5× 1× 2× 4×`, `Auto-Pace`,
 *   `Skip to result`, brass-diamond scrub slider + clickable turning-point ticks w/ Rosewood tooltips,
 *   `X.X / Y.Y s`, `<InlineSymbol>` Fight Log (`L`), honest `Back to Map` (only showing `(Esc)` when
 *   one `Esc` press exits to map), compact `Calm` & `SFX` toggles, and dev-only `Flash: N/3s`.
 */

import type { CSSProperties } from "react";
import { InlineSymbol } from "../../components/InlineSymbol.js";
import { useActiveWindowTooltipRootKey } from "../../components/WindowTooltipPortal.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../components/use_tooltip_trigger.js";
import { useWindowLocale } from "../../components/window_runtime.js";
import { trFight } from "./fight_l10n.js";
import { isFightDevMode, type ScrubTurningPoint } from "./fight_screen_helpers.js";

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
  readonly isEnded?: boolean;
  readonly escExitsToMap?: boolean;
  readonly showAutopsyBtn?: boolean;
  readonly scrubMarkers?: readonly ScrubTurningPoint[];
  readonly flashesInWindow: number;
  readonly activeArchetype: string;
  readonly showDevFlashBadge?: boolean;
  readonly onTogglePlay: () => void;
  readonly onRestart?: () => void;
  readonly onSelectSpeed: (speed: PlaybackSpeed) => void;
  readonly onToggleAutoPace: () => void;
  readonly onStepBeat: (delta: -1 | 1) => void;
  readonly onScrub: (tMs: number) => void;
  readonly onSkipToEnd: () => void;
  readonly onToggleLog: () => void;
  readonly onOpenAutopsy?: () => void;
  readonly onBackToMap: () => void;
  readonly onToggleReducedMotion: () => void;
  readonly onToggleMute: () => void;
}

const COMPACT_BTN_STYLE: CSSProperties = {
  padding: "3px 6px",
  fontSize: "var(--ttd-text-xs)",
  lineHeight: 1.2,
  whiteSpace: "nowrap",
  flexShrink: 0,
  display: "inline-flex",
  alignItems: "center",
  gap: 3,
};

const MICRO_TOGGLE_STYLE: CSSProperties = {
  padding: "2px 5px",
  fontSize: "var(--ttd-text-xs)",
  lineHeight: 1.15,
  whiteSpace: "nowrap",
  flexShrink: 0,
  display: "inline-flex",
  alignItems: "center",
  gap: 3,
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

function markerColorVar(tone: ScrubTurningPoint["tone"]): string {
  if (tone === "ko") return "var(--ttd-cinnabar-light)";
  if (tone === "crit") return "var(--ttd-amber-wood)";
  if (tone === "ward") return "var(--ttd-player-wood)";
  return "var(--ttd-brass-bright)";
}

/** Single-row carved Fight playback control bar matching v1 `26_combat.png`. */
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
  isEnded = false,
  escExitsToMap = false,
  showAutopsyBtn = false,
  scrubMarkers = [],
  flashesInWindow,
  activeArchetype,
  showDevFlashBadge,
  onTogglePlay,
  onRestart,
  onSelectSpeed,
  onToggleAutoPace,
  onStepBeat,
  onScrub,
  onSkipToEnd,
  onToggleLog,
  onOpenAutopsy,
  onBackToMap,
  onToggleReducedMotion,
  onToggleMute,
}: PlaybackBarProps) {
  const lang = useWindowLocale();
  const activeTipKey = useActiveWindowTooltipRootKey();
  const isDevMode = isFightDevMode(showDevFlashBadge);
  const autoPaceDisplay = Number((autoPace ? speed * paceMult : speed).toFixed(2));

  const restartTip = createTooltipTriggerProps(
    {
      entityKey: "ui:fight:playback:restart",
      inlineFallback: buildInlineTooltip(
        "ui:fight:playback:restart",
        trFight(lang, "Restart Bout (R)", "Phát Lại Từ Đầu (R)", "从头重播 (R)"),
        trFight(lang, "Seek back to 0.0 s and replay from the opening exchange.", "Tua về 0.0 giây và phát lại từ nhịp mở màn.", "回到 0.0 秒并从开场重新播放。"),
      ),
      placement: "top-left",
    },
    activeTipKey,
  );
  const autoPaceTip = createTooltipTriggerProps(
    {
      entityKey: "ui:fight:playback:autopace",
      inlineFallback: buildInlineTooltip(
        "ui:fight:playback:autopace",
        trFight(lang, "Auto-Pace", "Tự Điều Nhịp", "自动节奏"),
        trFight(
          lang,
          `Slows dramatic crits/KOs and speeds quiet lulls. Active archetype: ${activeArchetype}.`,
          `Làm chậm đòn bạo kích/hạ gục và tăng tốc nhịp nghỉ. Kiểu chiêu: ${activeArchetype}.`,
          `暴击/击倒自动放慢，空档自动加快。当前招式：${activeArchetype}。`,
        ),
      ),
      placement: "top-left",
    },
    activeTipKey,
  );
  const backTip = createTooltipTriggerProps(
    {
      entityKey: "ui:fight:playback:back",
      inlineFallback: buildInlineTooltip(
        "ui:fight:playback:back",
        escExitsToMap
          ? trFight(lang, "Back to Map (Esc)", "Quay về bản đồ (Esc)", "返回地图 (Esc)")
          : trFight(lang, "Back to Map", "Quay về bản đồ", "返回地图"),
        escExitsToMap
          ? trFight(lang, "Return to the campaign map (single Esc exits post-fight).", "Quay về bản đồ chiến dịch (nhấn Esc để rời trận sau khi kết thúc).", "返回大地图（战后按 Esc 可直接退出）。")
          : trFight(lang, "Click to leave the fight and return to the map. Mid-fight Esc opens Settings.", "Nhấn để rời trận và về bản đồ. Giữa trận phím Esc mở Cài Đặt.", "点击离开斗法并返回大地图。战斗中按 Esc 打开设置。"),
      ),
      placement: "top-left",
    },
    activeTipKey,
  );

  return (
    <div className="ttd-fight-carved-strip" data-testid="fight-playback-bar">
      <div className="ttd-fight-strip-scrim">
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={COMPACT_BTN_STYLE}
          onClick={() => (onRestart !== undefined ? onRestart() : onScrub(0))}
          aria-label={trFight(lang, "Restart fight (R)", "Phát lại từ đầu (R)", "从头重播 (R)")}
          data-testid="btn-fight-restart"
          {...restartTip}
        >
          ↺{isEnded ? " (R)" : ""}
        </button>

        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={COMPACT_BTN_STYLE}
          onClick={() => onStepBeat(-1)}
          aria-label={trFight(lang, "Previous beat", "Nhịp trước", "上一节拍")}
          data-testid="btn-fight-step-prev"
        >
          ◀◀
        </button>

        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ ...COMPACT_BTN_STYLE, minWidth: 44, justifyContent: "center" }}
          onClick={onTogglePlay}
          data-testid="btn-fight-play-pause"
        >
          {playing ? trFight(lang, "Pause", "Dừng", "暂停") : trFight(lang, "Play", "Phát", "播放")}
        </button>

        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={COMPACT_BTN_STYLE}
          onClick={() => onStepBeat(1)}
          aria-label={trFight(lang, "Next beat", "Nhịp tiếp", "下一节拍")}
          data-testid="btn-fight-step-next"
        >
          ▶▶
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
          data-testid="btn-fight-auto-pace"
          {...autoPaceTip}
        >
          {trFight(lang, "Auto-Pace", "Điều Nhịp", "自动节奏")} · {autoPaceDisplay}×
        </button>

        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={COMPACT_BTN_STYLE}
          onClick={onSkipToEnd}
          data-testid="btn-fight-skip-result"
        >
          {trFight(lang, "Skip", "Kết quả", "跳至结果")}
        </button>

        <div className="ttd-fight-scrub-wrap">
          <input
            type="range"
            min={0}
            max={Math.max(durationMs, 1)}
            step={10}
            value={Math.round(tMs)}
            onChange={(ev) => onScrub(Number(ev.currentTarget.value))}
            aria-label={trFight(lang, "Fight timeline", "Thanh thời gian trận đấu", "战斗进度条")}
            data-testid="input-fight-scrub"
            className="ttd-fight-scrub-range"
          />
          <div className="ttd-fight-scrub-markers" data-testid="fight-scrub-markers">
            {scrubMarkers.map((m, idx) => {
              const tickKey = `ui:fight:scrub:${idx}:${m.tMs}`;
              const tickTip = createTooltipTriggerProps(
                {
                  entityKey: tickKey,
                  inlineFallback: buildInlineTooltip(
                    tickKey,
                    m.summary,
                    trFight(lang, "Click to jump to this turning point.", "Nhấn để nhảy tới bước ngoặt này.", "点击跳转至此转折点。"),
                  ),
                  placement: "top-left",
                },
                activeTipKey,
              );
              return (
                <button
                  key={`${m.tMs}-${idx}`}
                  type="button"
                  className="ttd-fight-scrub-tick"
                  aria-label={m.summary}
                  data-testid={`fight-scrub-tick-${idx}`}
                  onClick={() => onScrub(m.tMs)}
                  style={{
                    left: `${m.posPct.toFixed(1)}%`,
                    width: m.tone === "ko" ? 5 : 4,
                    backgroundColor: markerColorVar(m.tone),
                  }}
                  {...tickTip}
                />
              );
            })}
          </div>
        </div>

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
          <InlineSymbol id="sym_scroll" size={14} />
          <span>{trFight(lang, "Log (L)", "Nhật Ký (L)", "战报 (L)")}</span>
        </button>

        {showAutopsyBtn && onOpenAutopsy !== undefined && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            style={COMPACT_BTN_STYLE}
            onClick={onOpenAutopsy}
            data-testid="btn-toggle-autopsy"
          >
            {trFight(lang, "Autopsy", "Phân Tích", "复盘")}
          </button>
        )}

        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={COMPACT_BTN_STYLE}
          onClick={onBackToMap}
          data-testid="btn-fight-back-map"
          {...backTip}
        >
          {escExitsToMap
            ? trFight(lang, "Back to Map (Esc)", "Về bản đồ (Esc)", "返回地图 (Esc)")
            : trFight(lang, "Back to Map", "Về bản đồ", "返回地图")}
        </button>

        <button
          type="button"
          className={`ttd-wood-btn ${reducedMotion ? "ttd-btn-active" : ""}`}
          style={MICRO_TOGGLE_STYLE}
          onClick={onToggleReducedMotion}
          data-testid="btn-fight-reduced-motion"
        >
          <span>{trFight(lang, "Calm", "Êm Dịu", "护眼")}</span>
          {reducedMotion && <InlineSymbol id="check_done" size={14} />}
        </button>

        <button
          type="button"
          className={`ttd-wood-btn ${muted ? "ttd-btn-active" : ""}`}
          style={MICRO_TOGGLE_STYLE}
          onClick={onToggleMute}
          data-testid="btn-fight-mute"
        >
          {muted ? trFight(lang, "Muted", "Tắt tiếng", "静音") : trFight(lang, "SFX", "Âm thanh", "音效")}
        </button>

        {isDevMode && (
          <span style={BADGE_STYLE} data-testid="fight-flash-badge">
            {trFight(lang, "Flash", "Chớp", "闪光")}: {flashesInWindow}/3s
          </span>
        )}

        <span style={{ display: "none" }} data-testid="fight-archetype-badge">
          {activeArchetype}
        </span>
      </div>
    </div>
  );
}
