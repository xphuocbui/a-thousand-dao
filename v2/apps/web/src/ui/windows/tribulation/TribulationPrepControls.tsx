/**
 * Extracted preparation pill/talisman/action controls for `tribulation/route.tsx`.
 * Implements:
 * - Breakthrough pill filter (`truc_co_dan`, `ngung_nguyen_dan`, `hoa_anh_dan`, `hoa_than_dan`)
 * - `Phá Cảnh Phù` enabled even on Auto-select best pill (`RC08-P1-26`)
 * - Armed two-step lethal confirmation on Breakthrough, Ascension & Peaceful Retirement
 * - Disables Breakthrough at peak realm (`>= 4`) and respects `locked` (`RC08-P1-47`)
 *
 * Strictly zero raw `#hex` literals, fonts `>= 10px`.
 */

import { useEffect, useState } from "react";
import type { ItemCardDto, TribulationDetailView } from "@ttd/bridge-types";
import { shouldIgnoreWindowEscape } from "../fight/escape_guard.js";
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
  readonly onRunCommand: (
    fn: () => Promise<WindowCommandResult>,
    kind: "attempt" | "ascension" | "meditate" | "reward" | "retire",
  ) => Promise<void>;
}

/** Pill selector, Phá Cảnh Phù toggle, Cap #23 Burn Life toggle, and armed two-step lethal confirmation controls. */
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
    if (locked || data.pending) setArmedAction(null);
  }, [data.pending, locked]);

  useEffect(() => {
    if (armedAction === null) return undefined;
    const onKey = (ev: KeyboardEvent): void => {
      if (shouldIgnoreWindowEscape(ev)) return;
      ev.preventDefault();
      setArmedAction(null);
    };
    window.addEventListener("keydown", onKey);
    return () => window.removeEventListener("keydown", onKey);
  }, [armedAction]);

  useEffect(() => {
    if (!canUseTalisman && useTalisman) onToggleTalisman(false);
  }, [canUseTalisman, onToggleTalisman, useTalisman]);

  return (
    <>
      <div style={{ ...FILTER_ROW_STYLE, alignItems: "center" }}>
        <label style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Breakthrough Pill:", "Đan Đột Phá:")}</span>
          <select
            className="ttd-input"
            value={effectivePillId}
            disabled={disabled}
            data-testid="select-tribulation-pill"
            onChange={(ev) => onSelectPill(ev.currentTarget.value)}
          >
            <option value="">
              {uiText(lang, "Auto-select best pill (or bare)", "Tự chọn đan tốt nhất (hoặc tay không)")}
            </option>
            {breakthroughPills.map((it) => (
              <option key={it.id} value={it.id}>
                {it.name} ×{Math.max(1, Math.round(it.qty))}
              </option>
            ))}
          </select>
        </label>
        <label style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-compact)" }}>
          <input
            type="checkbox"
            checked={effectiveUseTalisman}
            disabled={disabled || !canUseTalisman}
            data-testid="checkbox-tribulation-talisman"
            title={
              !hasBreakthroughPill
                ? uiText(lang, "Phá Cảnh Phù only applies when using a breakthrough pill (not bare attempts).", "Phá Cảnh Phù chỉ có tác dụng khi dùng kèm Đan Đột Phá (không áp dụng đột phá tay không).", "破境符仅在服用突破丹时生效（不可裸冲）。")
                : phaCanhCount <= 0
                  ? uiText(lang, "No Phá Cảnh Phù owned.", "Không có Phá Cảnh Phù trong hành trang.", "暂无破境符。")
                  : undefined
            }
            onChange={(ev) => onToggleTalisman(ev.currentTarget.checked)}
          />
          <span style={{ opacity: canUseTalisman ? 1 : 0.6 }}>
            {uiText(
              lang,
              `Use Phá Cảnh Phù (${phaCanhCount} owned, +5% odds)`,
              `Dùng Phá Cảnh Phù (còn ${phaCanhCount}, +5% tỷ lệ)`,
              `使用破境符（持有${phaCanhCount}，+5%）`,
            )}
          </span>
        </label>
        {!isPeakRealm && onToggleBurnLife !== undefined && (
          <label style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-compact)" }}>
            <input
              type="checkbox"
              checked={burnLife}
              disabled={disabled || data.pending}
              data-testid="checkbox-tribulation-burn-life"
              title={uiText(
                lang,
                "Cap #23: Burn remaining lifespan to force a second breakthrough chance if the attempt fails.",
                "Đạo Quả #23: Thiêu đốt thọ nguyên để đổi cơ hội đột phá thứ hai nếu thất bại.",
                "道果#23：燃烧寿元，在突破失败时强行再搏一次破境机缘。",
              )}
              onChange={(ev) => onToggleBurnLife(ev.currentTarget.checked)}
            />
            <span>
              {uiText(lang, "Burn Life (Cap #23)", "Thiêu Thọ Nguyên (Đạo Quả #23)", "燃烧寿元（道果#23）")}
            </span>
          </label>
        )}
      </div>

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
            borderRadius: 4,
            border: "1.5px solid var(--ttd-cinnabar-light)",
            backgroundColor: "var(--ttd-parchment-recess)",
            color: "var(--ttd-ink-dark)",
            fontSize: "var(--ttd-text-compact)",
          }}
        >
          <span>
            {armedAction === "retire"
              ? uiText(
                  lang,
                  "Confirm Peaceful Retirement (An nhiên tọa hóa)? This ends this mortal life cleanly.",
                  "Xác nhận An nhiên tọa hóa? Kiếp này sẽ viên mãn khép lại.",
                )
              : armedAction === "ascension"
                ? uiText(
                    lang,
                    `Confirm Ascension Ritual? Survival estimate: ${survivalPct}% across ${data.strike_waves} wave(s). Failure may be fatal.`,
                    `Xác nhận Phi Thăng? Xác suất sống: ${survivalPct}% qua ${data.strike_waves} đợt sét. Thất bại có thể tử vong.`,
                  )
                : isMinor
                  ? uiText(
                      lang,
                      `Confirm Minor Breakthrough (${survivalPct}% odds)? Failure may inflict qi deviation.`,
                      `Xác nhận Đột Phá (${survivalPct}% cơ hội)? Thất bại có thể tẩu hỏa nhập ma.`,
                    )
                  : uiText(
                      lang,
                      `Confirm Lethal Heavenly Tribulation? Survival odds: ${survivalPct}% across ${data.strike_waves} strike wave(s). Failure can kill you.`,
                      `Xác nhận Độ Kiếp Sinh Tử? Xác suất sống: ${survivalPct}% qua ${data.strike_waves} đợt sét. Thất bại có thể bỏ mạng.`,
                    )}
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
                    () =>
                      dispatchWindowCommand(
                        buildAttemptBreakthroughCommand(effectivePillId, effectiveUseTalisman, burnLife),
                      ),
                    "attempt",
                  );
                } else if (act === "ascension") {
                  void onRunCommand(
                    () => dispatchWindowCommand({ kind: "attempt_ascension" }),
                    "ascension",
                  );
                } else {
                  void onRunCommand(
                    () => dispatchWindowCommand({ kind: "end_playthrough", retire_peacefully: true }),
                    "retire",
                  );
                }
              }}
            >
              {uiText(lang, "Confirm", "Xác Nhận")}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={() => setArmedAction(null)}
            >
              {uiText(lang, "Cancel", "Hủy")}
            </button>
          </div>
        </div>
      )}

      <div style={FILTER_ROW_STYLE}>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={disabled || data.pending || isPeakRealm}
          title={
            isPeakRealm
              ? uiText(lang, "At peak mortal realm — use Ascension or Peaceful Retirement at Lv 110.", "Đã đạt đỉnh cảnh giới — hãy Phi Thăng hoặc Tọa Hóa ở cấp 110.")
              : undefined
          }
          data-testid="btn-tribulation-attempt"
          onClick={() => setArmedAction("attempt")}
        >
          {uiText(lang, "Attempt Breakthrough", "Bắt Đầu Độ Kiếp")}
        </button>
        {isPeakRealm && (
          <>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={disabled || !canAscend}
              title={
                !canAscend
                  ? uiText(lang, "Requires Lv 110 pinnacle with no pending reward.", "Cần đạt đỉnh cấp 110 và không có thưởng chờ nhận.")
                  : undefined
              }
              data-testid="btn-tribulation-ascension"
              onClick={() => setArmedAction("ascension")}
            >
              {uiText(lang, "Attempt Ascension", "Phi Thăng Nghi Thức")}
            </button>
            {canAscend && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={disabled}
                data-testid="btn-tribulation-retire"
                onClick={() => setArmedAction("retire")}
              >
                {uiText(lang, "Retire Peacefully", "An Nhiên Tọa Hóa")}
              </button>
            )}
          </>
        )}
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={disabled || data.pending}
          data-testid="btn-tribulation-meditate"
          onClick={() =>
            void onRunCommand(
              () => dispatchWindowCommand({ kind: "meditate_heart_demon" }),
              "meditate",
            )
          }
        >
          {uiText(lang, "Meditate Heart Demon", "Tĩnh Tâm Trừ Ma")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={data.replay_fight_id === null}
          title={
            data.replay_fight_id === null
              ? uiText(lang, "No recorded tribulation strike replay yet.", "Chưa có bản ghi lôi kiếp để xem lại.")
              : undefined
          }
          data-testid="btn-tribulation-playback"
          onClick={() => {
            if (data.replay_fight_id === null) return;
            navigateToWindow("fight", data.replay_fight_id, "playback");
          }}
        >
          {data.replay_fight_id !== null
            ? uiText(lang, "View Strike Playback", "Xem Lại Lôi Kiếp")
            : uiText(lang, "No Strike Replay", "Chưa Có Lôi Kiếp")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={() => navigateToWindow("dao_do", data.person_id ?? "")}
        >
          {uiText(lang, "Open Dao Do", "Mở Đạo Đồ")}
        </button>
      </div>
    </>
  );
}
