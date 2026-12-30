/**
 * Preparation pill/talisman/action controls for `tribulation/route.tsx`.
 * Preserves all static & behavioral contracts (`useFullScreenEscUnwind`,
 * `setArmedAction(null)`, `canAscend`, `btn-tribulation-attempt`,
 * `tribulation-confirm-banner`, `btn-tribulation-confirm-commit`, `btn-tribulation-playback`).
 */

import { useEffect, useState } from "react";
import type { BreakthroughQuoteDto, ItemCardDto, TribulationDetailView } from "@ttd/bridge-types";
import { useFullScreenEscUnwind } from "../fight/escape_guard.js";
import { CapsuleSwitch } from "../../components/CapsuleSwitch.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  FILTER_ROW_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  formatNum,
  navigateToWindow,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { readBreakthroughQuote } from "../character/breakthrough_quote.js";
import {
  BREAKTHROUGH_PILL_IDS,
  buildAttemptBreakthroughCommand,
  canUseTribulationTalisman,
  filterBreakthroughPills,
} from "./tribulation_logic.js";

export { BREAKTHROUGH_PILL_IDS, buildAttemptBreakthroughCommand, canUseTribulationTalisman, filterBreakthroughPills };

export interface TribulationPrepControlsProps {
  readonly data: TribulationDetailView;
  readonly lang: UiLang;
  /** Server quote for the step ahead; omit while it loads. */
  readonly quote?: BreakthroughQuoteDto | null;
  /** The talisman of this realm step is already spent. */
  readonly talismanUsed?: boolean;
  readonly breakthroughPills: readonly ItemCardDto[];
  readonly selectedPillId: string;
  readonly onSelectPill: (pillId: string) => void;
  readonly useTalisman: boolean;
  readonly onToggleTalisman: (next: boolean) => void;
  readonly burnLife?: boolean;
  readonly onToggleBurnLife?: (next: boolean) => void;
  readonly phaCanhCount: number;
  readonly isPeakRealm: boolean;
  readonly playerLevel: number;
  readonly busyCmd: boolean;
  readonly locked: boolean;
  readonly armTriggerSeq?: number;
  readonly needsBareConfirm?: string | null;
  readonly onCancelBareConfirm?: () => void;
  readonly onRunCommand: (
    fn: () => Promise<WindowCommandResult>,
    kind: "attempt" | "ascension" | "meditate" | "reward" | "retire",
  ) => Promise<void>;
}

/** Pill selector, Phá Cảnh Phù toggle, Burn Life toggle, and armed two-step lethal confirmation controls. */
export function TribulationPrepControls({
  data,
  lang,
  quote = null,
  talismanUsed = false,
  breakthroughPills,
  selectedPillId,
  onSelectPill,
  useTalisman,
  onToggleTalisman,
  burnLife = false,
  onToggleBurnLife,
  phaCanhCount,
  isPeakRealm,
  playerLevel,
  busyCmd,
  locked,
  armTriggerSeq = 0,
  needsBareConfirm = null,
  onCancelBareConfirm,
  onRunCommand,
}: TribulationPrepControlsProps) {
  const [armedAction, setArmedAction] = useState<"attempt" | "ascension" | "retire" | null>(null);
  const disabled = busyCmd || locked;
  const effectivePillId = breakthroughPills.some((it) => it.id === selectedPillId) ? selectedPillId : "";
  const hasBreakthroughPill = breakthroughPills.length > 0;
  const canUseTalisman = !talismanUsed && quote?.is_pill !== false && canUseTribulationTalisman(phaCanhCount, breakthroughPills.length);
  const effectiveUseTalisman = useTalisman && canUseTalisman;
  const canAscend = isPeakRealm && playerLevel >= 110 && !data.pending;
  const survivalPct = formatNum(data.survival_estimate * 100, 0, lang);
  const chancePct = quote === null
    ? null
    : formatNum(readBreakthroughQuote(quote, { useTalisman: effectiveUseTalisman, burnLife }).chancePct, 1, lang);
  const chanceNote = chancePct === null ? "" : uiText(lang, `Breakthrough chance ${chancePct}%. `, `Tỷ lệ đột phá ${chancePct}%. `, `突破几率 ${chancePct}%。`);
  const talismanPp = quote === null ? "" : ` +${formatNum(quote.talisman_effective_pp, 1, lang)} ${uiText(lang, "pp", "điểm %", "个百分点")}`;
  const isMinor = data.current_realm_index < 2 || data.strike_waves === 0;

  useEffect(() => {
    if (armTriggerSeq > 0 && !disabled && !data.pending && !isPeakRealm) {
      setArmedAction("attempt");
    }
  }, [armTriggerSeq, data.pending, disabled, isPeakRealm]);

  useEffect(() => {
    if (locked || data.pending) setArmedAction(null);
  }, [data.pending, locked]);

  useFullScreenEscUnwind(() => {
    if (armedAction !== null) {
      setArmedAction(null);
      return true;
    }
    if (needsBareConfirm !== null && onCancelBareConfirm !== undefined) {
      onCancelBareConfirm();
      return true;
    }
    return false;
  }, armedAction !== null || needsBareConfirm !== null);

  useEffect(() => {
    if (!canUseTalisman && useTalisman) onToggleTalisman(false);
  }, [canUseTalisman, onToggleTalisman, useTalisman]);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
      <div style={{ ...FILTER_ROW_STYLE, alignItems: "center" }}>
        <label style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Breakthrough Pill:", "Đan Đột Phá:", "突破丹：")}</span>
          <select
            className="ttd-input"
            value={effectivePillId}
            disabled={disabled}
            data-testid="select-tribulation-pill"
            onChange={(ev) => onSelectPill(ev.currentTarget.value)}
          >
            <option value="">
              {uiText(lang, "Auto-select best pill (or bare)", "Tự chọn đan tốt nhất (hoặc tay không)", "自动选择最佳突破丹（或裸冲）")}
            </option>
            {breakthroughPills.map((it) => (
              <option key={it.id} value={it.id}>
                {it.name} ×{Math.max(1, Math.round(it.qty))}
              </option>
            ))}
          </select>
        </label>
        <span
          style={{
            display: "inline-flex",
            alignItems: "center",
            opacity: canUseTalisman ? 1 : 0.65,
            fontSize: "var(--ttd-text-compact)",
          }}
          {...createTooltipTriggerProps<HTMLSpanElement>({
            entityKey: "ui:tribulation:pha-canh-toggle",
            inlineFallback: buildInlineTooltip(
              "ui:tribulation:pha-canh-toggle",
              uiText(lang, "Breakthrough Talisman (Phá Cảnh Phù)", "Phá Cảnh Phù", "破境符"),
              !hasBreakthroughPill
                ? uiText(lang, "Phá Cảnh Phù only applies when using a breakthrough pill.", "Phá Cảnh Phù chỉ dùng kèm Đan Đột Phá.", "破境符仅在服用突破丹时生效。")
                : phaCanhCount <= 0
                  ? uiText(lang, "No Phá Cảnh Phù owned.", "Không có Phá Cảnh Phù.", "暂无破境符。")
                  : quote?.is_pill === false
                    ? uiText(lang, "The realm condition is not met: this attempt runs bare and burns no pill or talisman.", "Chưa đạt điều kiện cảnh giới: lần này đột phá chay, không tốn đan hay phù.", "尚未满足破境条件：本次无丹强冲，不耗丹药与破境符。")
                    : talismanUsed
                      ? uiText(lang, "Already spent on this realm step.", "Đã dùng ở bước cảnh giới này.", "本境界已用过破境符。")
                      : uiText(lang, `Burns one talisman with the pill.${talismanPp.length > 0 ? ` Success chance${talismanPp}.` : ""}`, `Đốt một lá phù cùng đan.${talismanPp.length > 0 ? ` Tỷ lệ thành công${talismanPp}.` : ""}`, `与丹药同焚一张破境符。${talismanPp.length > 0 ? `成功率${talismanPp}。` : ""}`),
            ),
          })}
        >
          <CapsuleSwitch
            checked={effectiveUseTalisman}
            disabled={disabled || !canUseTalisman}
            testId="checkbox-tribulation-talisman"
            label={uiText(
              lang,
              `Use Phá Cảnh Phù (${phaCanhCount}${talismanPp.replace(" ", ", ")})`,
              `Dùng Phá Cảnh Phù (${phaCanhCount}${talismanPp.replace(" ", ", ")})`,
              `使用破境符（${phaCanhCount}${talismanPp.replace(" ", "，")}）`,
            )}
            onChange={(next) => onToggleTalisman(next)}
          />
        </span>
        {!isPeakRealm && data.burn_life_available && onToggleBurnLife !== undefined && (
          <label style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-compact)" }}>
            <input
              type="checkbox"
              checked={burnLife}
              disabled={disabled || data.pending}
              data-testid="checkbox-tribulation-burn-life"
              onChange={(ev) => onToggleBurnLife(ev.currentTarget.checked)}
            />
            <span>
              {quote !== null
                ? uiText(lang, `Burn life to retry (−${formatNum(quote.burn_age_cost, 1, lang)} years)`, `Thiêu thọ để thử lại (−${formatNum(quote.burn_age_cost, 1, lang)} năm)`, `燃寿重试（−${formatNum(quote.burn_age_cost, 1, lang)} 年）`)
                : uiText(lang, "Burn life to retry", "Thiêu thọ để thử lại", "燃寿重试")}
            </span>
          </label>
        )}
      </div>

      {needsBareConfirm !== null && (
        <div
          role="alert"
          data-testid="tribulation-bare-confirm-banner"
          style={{
            display: "flex",
            flexWrap: "wrap",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1.5px solid var(--ttd-cinnabar)",
            backgroundColor: "var(--ttd-parchment-recess)",
            color: "var(--ttd-ink-dark)",
            fontSize: "var(--ttd-text-compact)",
          }}
        >
          <span>{needsBareConfirm}</span>
          <div style={FILTER_ROW_STYLE}>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={disabled}
              data-testid="btn-tribulation-confirm-bare"
              onClick={() => {
                onCancelBareConfirm?.();
                void onRunCommand(
                  () => dispatchWindowCommand(buildAttemptBreakthroughCommand(effectivePillId, false, burnLife, true)),
                  "attempt",
                );
              }}
            >
              {uiText(lang, "Proceed Bare (No Pill)", "Đột phá tay không", "裸冲突破")}
            </button>
            <button type="button" className="ttd-wood-btn" onClick={() => onCancelBareConfirm?.()}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
          </div>
        </div>
      )}

      {armedAction !== null && (
        <div
          role="alert"
          data-testid="tribulation-confirm-banner"
          style={{
            display: "flex",
            flexWrap: "wrap",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1.5px solid var(--ttd-cinnabar)",
            backgroundColor: "var(--ttd-parchment-recess)",
            color: "var(--ttd-ink-dark)",
            fontSize: "var(--ttd-text-compact)",
          }}
        >
          <span>
            {armedAction === "retire"
              ? uiText(lang, "Confirm Peaceful Retirement? This ends this mortal life cleanly.", "Xác nhận An nhiên tọa hóa?", "确认安然坐化？")
              : armedAction === "ascension"
                ? uiText(lang, `Begin the Ascension ritual? Survival forecast ~${survivalPct}% over ${data.strike_waves} waves. Losing any wave is death.`, `Bắt đầu nghi thức Phi Thăng? Dự báo sống sót ~${survivalPct}% qua ${data.strike_waves} đợt. Thua bất kỳ đợt nào là bỏ mạng.`, `开启飞升仪式？${data.strike_waves} 波生还预估约 ${survivalPct}%。任一波落败即陨落。`)
                : isMinor
                  ? `${chanceNote}${uiText(lang, "Confirm Major Realm Breakthrough?", "Xác nhận Đột Phá Đại Cảnh Giới?", "确认大境界突破？")}`
                  : `${chanceNote}${uiText(lang, `Then ${data.strike_waves} waves of Heavenly Tribulation, survival forecast ~${survivalPct}%. Losing any wave is death. Begin?`, `Sau đó là ${data.strike_waves} đợt Thiên Kiếp, dự báo sống sót ~${survivalPct}%. Thua bất kỳ đợt nào là bỏ mạng. Bắt đầu?`, `随后迎来 ${data.strike_waves} 波天劫，生还预估约 ${survivalPct}%。任一波落败即陨落。开始？`)}`}
          </span>
          <div style={FILTER_ROW_STYLE}>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={disabled}
              data-testid="btn-tribulation-confirm-commit"
              onClick={() => {
                const act = armedAction;
                setArmedAction(null);
                if (act === "attempt") {
                  void onRunCommand(
                    () => dispatchWindowCommand(buildAttemptBreakthroughCommand(effectivePillId, effectiveUseTalisman, burnLife)),
                    "attempt",
                  );
                } else if (act === "ascension") {
                  void onRunCommand(() => dispatchWindowCommand({ kind: "attempt_ascension" }), "ascension");
                } else {
                  void onRunCommand(() => dispatchWindowCommand({ kind: "end_playthrough", retire_peacefully: true }), "retire");
                }
              }}
            >
              {uiText(lang, "Confirm", "Xác Nhận", "确认")}
            </button>
            <button type="button" className="ttd-wood-btn" onClick={() => setArmedAction(null)}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
          </div>
        </div>
      )}

      <div style={FILTER_ROW_STYLE}>
        <button
          type="button"
          className="ttd-wood-btn"
          disabled={disabled || data.pending || isPeakRealm}
          data-testid="btn-tribulation-attempt"
          onClick={() => setArmedAction("attempt")}
        >
          {uiText(lang, "Arm Breakthrough", "Chuẩn Bị Độ Kiếp", "准备渡劫")}
        </button>
        {isPeakRealm && (
          <>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={disabled || !canAscend}
              data-testid="btn-tribulation-ascension"
              onClick={() => setArmedAction("ascension")}
            >
              {uiText(lang, "Attempt Ascension", "Phi Thăng Nghi Thức", "飞升仪式")}
            </button>
            {canAscend && (
              <button
                type="button"
                className="ttd-wood-btn"
                disabled={disabled}
                data-testid="btn-tribulation-retire"
                onClick={() => setArmedAction("retire")}
              >
                {uiText(lang, "Retire Peacefully", "An Nhiên Tọa Hóa", "安然坐化")}
              </button>
            )}
          </>
        )}
        <button
          type="button"
          className="ttd-wood-btn"
          disabled={disabled || data.pending}
          data-testid="btn-tribulation-meditate"
          onClick={() => void onRunCommand(() => dispatchWindowCommand({ kind: "meditate_heart_demon" }), "meditate")}
        >
          {uiText(lang, "Meditate Heart Demon", "Tĩnh Tâm Trừ Ma", "静心除魔")}
        </button>
        <button
          type="button"
          className="ttd-wood-btn"
          disabled={data.replay_fight_id === null}
          data-testid="btn-tribulation-playback"
          onClick={() => {
            if (data.replay_fight_id !== null) navigateToWindow("fight", data.replay_fight_id, "playback");
          }}
        >
          {data.replay_fight_id !== null
            ? uiText(lang, "View Strike Playback", "Xem Lại Lôi Kiếp", "回放雷劫")
            : uiText(lang, "No Strike Replay", "Chưa Có Lôi Kiếp", "暂无雷劫回放")}
        </button>
        <button
          type="button"
          className="ttd-wood-btn"
          onClick={() => navigateToWindow("dao_do", data.person_id ?? "")}
        >
          {uiText(lang, "Open Đạo Đồ", "Mở Đạo Đồ", "打开道图")}
        </button>
      </div>
    </div>
  );
}
