/**
 * Preparation pill/talisman/action controls for `tribulation/route.tsx`.
 * Preserves all static & behavioral contracts (`useFullScreenEscUnwind`,
 * `setArmedAction(null)`, `canAscend`, `btn-tribulation-attempt`,
 * `tribulation-confirm-banner`, `btn-tribulation-confirm-commit`, `btn-tribulation-playback`).
 */

import { useEffect, useState } from "react";
import type { ItemCardDto, TribulationDetailView } from "@ttd/bridge-types";
import { useFullScreenEscUnwind } from "../fight/escape_guard.js";
import { CapsuleSwitch } from "../../components/CapsuleSwitch.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  FILTER_ROW_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  navigateToWindow,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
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
  const canUseTalisman = canUseTribulationTalisman(phaCanhCount, breakthroughPills.length);
  const effectiveUseTalisman = useTalisman && canUseTalisman;
  const canAscend = isPeakRealm && playerLevel >= 110 && !data.pending;
  const survivalPct = Math.round(data.survival_estimate * 100);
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
              uiText(lang, "Phá Cảnh Phù (+5%)", "Phá Cảnh Phù (+5%)", "破境符（+5%）"),
              !hasBreakthroughPill
                ? uiText(lang, "Phá Cảnh Phù only applies when using a breakthrough pill.", "Phá Cảnh Phù chỉ dùng kèm Đan Đột Phá.", "破境符仅在服用突破丹时生效。")
                : phaCanhCount <= 0
                  ? uiText(lang, "No Phá Cảnh Phù owned.", "Không có Phá Cảnh Phù.", "暂无破境符。")
                  : uiText(lang, "Expends one Phá Cảnh Phù alongside your breakthrough pill for +5% success odds.", "Tiêu hao 1 Phá Cảnh Phù kèm Đan Đột Phá để cộng thêm +5% tỉ lệ thành công.", "与突破丹同服消耗 1 张破境符，提升 +5% 破境机率。"),
            ),
          })}
        >
          <CapsuleSwitch
            checked={effectiveUseTalisman}
            disabled={disabled || !canUseTalisman}
            testId="checkbox-tribulation-talisman"
            label={uiText(
              lang,
              `Use Phá Cảnh Phù (${phaCanhCount}, +5%)`,
              `Dùng Phá Cảnh Phù (${phaCanhCount}, +5%)`,
              `使用破境符（${phaCanhCount}，+5%）`,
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
            <span>{uiText(lang, "Burn Life (Cap #23)", "Thiêu Thọ Nguyên (Đạo Quả #23)", "燃烧寿元（道果#23）")}</span>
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
                ? uiText(lang, `Confirm Ascension Ritual? Survival estimate: ${survivalPct}% across ${data.strike_waves} wave(s).`, `Xác nhận Phi Thăng? Tỷ lệ sống: ${survivalPct}%.`, `确认飞升仪式？预计存活率 ${survivalPct}%。`)
                : isMinor
                  ? uiText(lang, `Confirm Major Realm Breakthrough (${survivalPct}% odds)?`, `Xác nhận Đại Đột Phá (${survivalPct}%)?`, `确认大境界突破（${survivalPct}%）？`)
                  : uiText(lang, `Confirm Lethal Heavenly Tribulation (${survivalPct}% across ${data.strike_waves} waves)?`, `Xác nhận Độ Kiếp Sinh Tử (${survivalPct}% qua ${data.strike_waves} đợt)?`, `确认渡天劫（${data.strike_waves}波，${survivalPct}%）？`)}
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
