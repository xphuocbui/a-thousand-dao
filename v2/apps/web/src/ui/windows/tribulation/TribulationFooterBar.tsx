/**
 * Sticky v1 bottom action bar for Heavenly Tribulation (`V19` TR-07, `W21-12-09`, `W21-12-13`).
 *
 * Left: `Back out` + `Prepare (Combat) ›`
 * Right: single primary crimson-gold `Confirm Attempt` (`ttd-btn-compact`, fixed `216x42`,
 * `flex: "0 0 auto"`) wired to `TribulationPrepControls` armed lethal-confirm flow.
 */

import {
  closeActiveFullScreen,
  navigateToWindow,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, useTooltipTrigger } from "../../tooltip/use_tooltip_trigger.js";
import { TRIBULATION_SEAL_VERMILION } from "./tribulation_helpers.js";

export interface TribulationFooterBarProps {
  readonly canAttempt: boolean;
  readonly isPeakRealm: boolean;
  /** Death or ascension: nothing is left to prepare for. */
  readonly lifeEnded?: boolean;
  readonly onArmAttempt: () => void;
  readonly lang: UiLang;
}

/** Pinned footer mounted inside `<FullScreenParchmentShell footer={...}>`. */
export function TribulationFooterBar({
  canAttempt,
  isPeakRealm,
  lifeEnded = false,
  onArmAttempt,
  lang,
}: TribulationFooterBarProps) {
  const confirmTip = useTooltipTrigger<HTMLSpanElement>({
    entityKey: "ui:tribulation:footer:confirm",
    inlineFallback: buildInlineTooltip(
      "ui:tribulation:footer:confirm",
      uiText(lang, "Confirm Attempt", "Xác Nhận Độ Kiếp", "确认渡劫"),
      lifeEnded
        ? uiText(lang, "This life has ended. Go to Succession above.", "Kiếp này đã khép lại. Hãy tới Truyền Thừa ở trên.", "此生已尽，请由上方前往传承。")
        : isPeakRealm
        ? uiText(lang, "At peak mortal realm — use Ascension or Peaceful Retirement above.", "Đã đạt đỉnh cảnh giới — hãy Phi Thăng hoặc Tọa Hóa ở trên.", "已达凡境巅峰——请使用上方飞升或坐化。")
        : uiText(lang, "Arms the two-step lethal confirmation banner before committing your breakthrough.", "Mở bước xác nhận hai lần trước khi chính thức độ kiếp.", "开启二次确认横幅后再行正式渡劫。"),
    ),
  });

  return (
    <div
      data-testid="tribulation-footer-bar"
      style={{
        width: "100%",
        display: "flex",
        alignItems: "center",
        justifyContent: "space-between",
        gap: 10,
        flexWrap: "wrap",
      }}
    >
      <div style={{ display: "inline-flex", alignItems: "center", gap: 8 }}>
        <button
          type="button"
          className="ttd-v1-footer-btn"
          data-testid="btn-tribulation-back-out"
          onClick={() => closeActiveFullScreen()}
        >
          {uiText(lang, "Back out", "Quay lại", "暂退")}
        </button>
        <button
          type="button"
          className="ttd-v1-footer-btn"
          disabled={lifeEnded}
          data-testid="btn-tribulation-prepare-combat"
          onClick={() => navigateToWindow("character", "", "combat")}
        >
          {uiText(lang, "Prepare (Combat) ›", "Chuẩn bị (Chiến đấu) ›", "备战（斗法）›")}
        </button>
      </div>

      <span style={{ display: "inline-flex", flex: "0 0 auto" }} {...confirmTip}>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={!canAttempt}
          data-testid="btn-tribulation-footer-confirm"
          onClick={onArmAttempt}
          style={{
            flex: "0 0 auto",
            width: 216,
            minWidth: 216,
            height: 42,
            display: "inline-flex",
            alignItems: "center",
            justifyContent: "center",
            gap: 8,
            fontWeight: 700,
          }}
        >
          <img src={TRIBULATION_SEAL_VERMILION} alt="" aria-hidden="true" width={18} height={18} decoding="sync" />
          <span>{uiText(lang, "Confirm Attempt", "Xác Nhận Độ Kiếp", "确认渡劫")}</span>
        </button>
      </span>
    </div>
  );
}
