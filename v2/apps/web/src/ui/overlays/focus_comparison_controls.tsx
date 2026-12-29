/**
 * Expandable Travel and Closed-Door Retreat controls for `FocusComparisonModal.tsx`.
 * Named exports only so `overlay_registry.ts` skips this module.
 */

import type { CSSProperties, ReactNode } from "react";
import { playUiCue } from "../../audio/index.js";
import { InlineSymbol, uiText, type UiLang } from "../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../components/use_tooltip_trigger.js";
import {
  RETREAT_WAKE_PREF_SPECS,
  type HeldTravelTalismans,
  type RetreatWakePrefsMap,
  type RoutePosture,
  type SeclusionProjection,
} from "./focus_comparison_helpers.js";

const CONTROL_LABEL_STYLE: CSSProperties = { fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontWeight: 600 };
const CONTROL_ROW_STYLE: CSSProperties = { display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" };
const CONTROL_BLOCK_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 6,
  paddingTop: 5,
  borderTop: "1px solid var(--ttd-parchment-border)",
};

interface ToggleButtonProps {
  readonly on: boolean;
  readonly testId: string;
  readonly disabled?: boolean;
  readonly style?: CSSProperties;
  readonly onToggle: () => void;
  readonly children: ReactNode;
}

function ToggleButton({ on, testId, disabled = false, style, onToggle, children }: ToggleButtonProps) {
  return (
    <button
      type="button"
      className={`ttd-wood-btn ${on ? "ttd-tab-active" : ""}`}
      aria-pressed={on}
      disabled={disabled}
      style={style}
      data-testid={testId}
      onClick={() => { playUiCue("tab_switch"); onToggle(); }}
    >
      {on && <InlineSymbol id="check_done" size={14} />}
      <span>{children}</span>
    </button>
  );
}

export interface FocusTravelControlsProps {
  readonly lang: UiLang;
  readonly posture: RoutePosture;
  readonly sucDia: boolean;
  readonly anThan: boolean;
  /** Spendable talismans, or `null` while the inventory is loading. */
  readonly held: HeldTravelTalismans | null;
  readonly onPosture: (posture: RoutePosture) => void;
  readonly onSucDia: (on: boolean) => void;
  readonly onAnThan: (on: boolean) => void;
  readonly onClear: () => void;
}

/** Route posture, travel talismans the player holds, and the control that drops the staged destination. */
export function FocusTravelControls({ lang, posture, sucDia, anThan, held, onPosture, onSucDia, onAnThan, onClear }: FocusTravelControlsProps) {
  const talismanTip = (id: string, name: string, count: number | undefined, effect: string) =>
    createTooltipTriggerProps<HTMLSpanElement>({
      entityKey: `ui:focus:talisman:${id}`,
      inlineFallback: buildInlineTooltip(
        `ui:focus:talisman:${id}`,
        name,
        count === 0
          ? `${effect} ${uiText(lang, "You carry none.", "Bạn không mang theo lá nào.", "你身上没有此符。")}`
          : `${effect} ${uiText(lang, "One is used up on departure.", "Dùng hết một lá khi lên đường.", "启程时消耗一张。")}`,
      ),
    });
  return (
    <div style={CONTROL_BLOCK_STYLE} data-testid="focus-travel-controls">
      <div style={CONTROL_ROW_STYLE}>
        <span style={CONTROL_LABEL_STYLE}>{uiText(lang, "Route:", "Lộ trình:", "路线：")}</span>
        <ToggleButton on={posture === "fastest"} testId="btn-focus-route-fastest" onToggle={() => onPosture("fastest")}>
          {uiText(lang, "Fastest", "Nhanh nhất", "最快")}
        </ToggleButton>
        <ToggleButton on={posture === "safest"} testId="btn-focus-route-safest" onToggle={() => onPosture("safest")}>
          {uiText(lang, "Safest", "An toàn nhất", "最稳妥")}
        </ToggleButton>
        <button
          type="button"
          className="ttd-wood-btn"
          style={{ marginLeft: "auto" }}
          data-testid="btn-focus-clear-destination"
          onClick={onClear}
        >
          {uiText(lang, "Clear destination", "Bỏ điểm đến", "清除目的地")}
        </button>
      </div>
      <div style={CONTROL_ROW_STYLE} data-testid="focus-travel-talismans">
        <span style={CONTROL_LABEL_STYLE}>{uiText(lang, "Travel Talismans:", "Phù Hành Trình:", "行旅符箓：")}</span>
        <span
          style={{ display: "inline-flex" }}
          {...talismanTip("suc_dia", "Súc Địa Phù", held?.sucDia, uiText(lang, "Doubles travel speed for the first two seasons on the road.", "Tăng gấp đôi tốc độ trong hai mùa đầu trên đường.", "上路后前两季速度翻倍。"))}
        >
          <ToggleButton on={sucDia} testId="toggle-talisman-suc_dia" disabled={!held?.sucDia} onToggle={() => onSucDia(!sucDia)}>
            {uiText(lang, `Súc Địa Phù: ×2 speed (${held?.sucDia ?? "…"})`, `Súc Địa Phù: ×2 tốc độ (${held?.sucDia ?? "…"})`, `缩地符：速度 ×2（${held?.sucDia ?? "…"}）`)}
          </ToggleButton>
        </span>
        <span
          style={{ display: "inline-flex" }}
          {...talismanTip("an_than", "Ẩn Thân Phù", held?.anThan, uiText(lang, "Halves the chance of an ambush on this journey.", "Giảm một nửa nguy cơ bị phục kích trên hành trình này.", "此行遇袭概率减半。"))}
        >
          <ToggleButton on={anThan} testId="toggle-talisman-an_than" disabled={!held?.anThan} onToggle={() => onAnThan(!anThan)}>
            {uiText(lang, `Ẩn Thân Phù: ½ ambush (${held?.anThan ?? "…"})`, `Ẩn Thân Phù: ½ phục kích (${held?.anThan ?? "…"})`, `隐身符：遇袭减半（${held?.anThan ?? "…"}）`)}
          </ToggleButton>
        </span>
      </div>
    </div>
  );
}

export interface FocusRetreatControlsProps {
  readonly lang: UiLang;
  readonly projection: SeclusionProjection;
  readonly bottleneckSeasons: number;
  readonly wakePrefs: RetreatWakePrefsMap;
  readonly onSeasons: (seasons: number) => void;
  readonly onToggleWake: (key: keyof RetreatWakePrefsMap) => void;
}

/** Retreat length, the closed-door versus open cultivation versus explore projection, and the six wake keys. */
export function FocusRetreatControls({ lang, projection, bottleneckSeasons, wakePrefs, onSeasons, onToggleWake }: FocusRetreatControlsProps) {
  const { seasons, atHome, warmupSeasons } = projection;
  const extra = Math.round(projection.gain) - Math.round(projection.openGain);
  const note = !atHome
    ? uiText(lang, "You are away from your abode, so seclusion earns no bonus here.", "Bạn đang ở ngoài động phủ nên bế quan không được tăng tốc.", "你不在自家洞府，此处闭关没有加成。")
    : warmupSeasons > 0
      ? uiText(lang, "The first season is spent settling in at the normal rate.", "Mùa đầu nhập định, tu vi tăng như thường.", "首季用于入定，按常规速度增长。")
      : uiText(lang, "Already settled in: the bonus applies from this season.", "Đã nhập định: được tăng tốc ngay từ mùa này.", "已然入定：本季起即享加成。");
  const wakesOnNothing = Object.values(wakePrefs).every((on) => !on);
  const cells: ReadonlyArray<{ readonly id: string; readonly label: string; readonly value: string }> = [
    { id: "closed", label: uiText(lang, "Closed door", "Bế quan", "闭关"), value: `+${Math.round(projection.gain)}${extra > 0 ? ` (+${extra})` : ""}` },
    { id: "open", label: uiText(lang, "Open cultivation", "Tu luyện thường", "常规修炼"), value: `+${Math.round(projection.openGain)}` },
    { id: "explore", label: uiText(lang, "Explore", "Thám hiểm", "探索"), value: "+0" },
  ];
  return (
    <div style={CONTROL_BLOCK_STYLE} data-testid="focus-retreat-controls">
      <div style={CONTROL_ROW_STYLE}>
        <span style={CONTROL_LABEL_STYLE}>{uiText(lang, "Retreat Duration:", "Thời lượng bế quan:", "闭关季数：")}</span>
        <button type="button" className="ttd-wood-btn" data-testid="btn-retreat-minus" aria-label={uiText(lang, "One season fewer", "Bớt một mùa", "减少一季")} onClick={() => onSeasons(Math.max(1, seasons - 1))}>−</button>
        <strong style={{ minWidth: 26, textAlign: "center", fontSize: "var(--ttd-text-compact)" }} data-testid="retreat-seasons-val">{seasons}</strong>
        <button type="button" className="ttd-wood-btn" data-testid="btn-retreat-plus" aria-label={uiText(lang, "One season more", "Thêm một mùa", "增加一季")} onClick={() => onSeasons(Math.min(40, seasons + 1))}>+</button>
        <button type="button" className="ttd-wood-btn" data-testid="btn-retreat-to-bottleneck" onClick={() => { playUiCue("tab_switch"); onSeasons(bottleneckSeasons); }}>
          {uiText(lang, `To Bottleneck (~${bottleneckSeasons}s)`, `Đến Bình Cảnh (~${bottleneckSeasons} mùa)`, `至瓶颈（约${bottleneckSeasons}季）`)}
        </button>
      </div>

      <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 6 }} data-testid="focus-seclusion-projection">
        {cells.map((c) => (
          <div key={c.id} data-testid={`focus-projection-${c.id}`} style={{ padding: "4px 7px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-well)" }}>
            <div style={CONTROL_LABEL_STYLE}>{c.label}</div>
            <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
              {c.value} {uiText(lang, "Tu Vi", "tu vi", "修为")}
            </strong>
          </div>
        ))}
      </div>
      <div style={{ fontSize: "var(--ttd-text-xs)", color: atHome ? "var(--ttd-ink-muted)" : "var(--ttd-delta-neg)" }} data-testid="focus-seclusion-note">{note}</div>

      <div style={CONTROL_LABEL_STYLE}>{uiText(lang, "Leave seclusion early for:", "Xuất quan sớm khi có:", "遇下列情形提前出关：")}</div>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 4 }} data-testid="focus-retreat-wake-prefs">
        {RETREAT_WAKE_PREF_SPECS.map((spec) => (
          <ToggleButton
            key={spec.key}
            on={wakePrefs[spec.key]}
            testId={`focus-wake-pref-${spec.key}`}
            style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 7px", justifyContent: "flex-start" }}
            onToggle={() => onToggleWake(spec.key)}
          >
            {uiText(lang, spec.en, spec.vi, spec.zh)}
          </ToggleButton>
        ))}
      </div>
      {wakesOnNothing && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)", fontWeight: 600 }} data-testid="focus-wake-none">
          {uiText(lang, "Nothing will wake you early.", "Không điều gì đánh thức bạn sớm.", "没有任何情形会让你提前出关。")}
        </div>
      )}
    </div>
  );
}
