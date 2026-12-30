/**
 * R6 craft result card shared by Refining, Alchemy and Talismans.
 *
 * Mirrors v1 `refining_window.gd:3969-4188` and renders only the server's `CraftOutcomeDto`
 * values (`T-048`). `Back to Workbench` closes the card. `Forge Again` never closes it by
 * itself: it asks the screen to repeat the same craft, and is disabled with the live reason
 * when that craft can no longer be repeated. Hidden on `natal_attuned` and one-off crafts.
 */

import { useRef } from "react";
import {
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  formatNum,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { RosewoodModalFrame } from "../../components/RosewoodModalFrame.js";
import { formatCraftDiscipline, type RefiningOutcomePayload } from "./craft_outcome.js";

export interface RefiningOutcomeModalProps {
  readonly payload: RefiningOutcomePayload;
  /** Further results of the same action, such as the second pill of a Dual-Furnace brew. */
  readonly extraPayloads?: readonly RefiningOutcomePayload[];
  readonly lang: UiLang;
  readonly busy?: boolean;
  readonly onClose: () => void;
  /** Repeats the same craft. Omit when the craft cannot be repeated at all. */
  readonly onForgeAgain?: () => void;
  readonly forgeAgainBlockReason?: string | null;
  /** Why the server refused the latest command; the workbench notice sits behind this card. */
  readonly refusalMessage?: string | null;
  readonly onReturn?: () => void;
}

function outcomeHeading(payload: RefiningOutcomePayload, lang: UiLang): string {
  const discipline = payload.discipline ?? "refining";
  switch (payload.outcome) {
    case "crit":
      if (discipline === "alchemy") return uiText(lang, "Critical Brew!", "Đan Thành Chí Mạng!", "暴击成丹！");
      if (discipline === "talisman") return uiText(lang, "Critical Inscription!", "Họa Phù Chí Mạng!", "暴击成符！");
      return uiText(lang, "Masterwork Critical Forge!", "Tuyệt Phẩm Khí Vận!", "气运绝品成器！");
    case "safe_fail":
      return uiText(lang, "Safe Failure — Original Intact", "Thất Bại An Toàn — Vật Gốc Còn Nguyên", "稳妥失手——原物完好");
    case "cracked_billet":
      if (discipline === "alchemy") return uiText(lang, "Brew Failed", "Luyện Đan Thất Bại", "炼丹失败");
      if (payload.op === "seal_phu_bao") return uiText(lang, "Sealing Failed", "Phong Ấn Thất Bại", "封印失败");
      if (discipline === "talisman") return uiText(lang, "Inscription Failed", "Họa Phù Thất Bại", "绘符失败");
      return uiText(lang, "Cracked Billet — Forge Failed", "Nứt Phôi — Luyện Chế Thất Bại", "坯体开裂——炼制失败");
    case "natal_attuned":
      return uiText(lang, "Natal Bond Attuned", "Bản Mệnh Tế Luyện Thành Công", "本命祭炼完成");
    case "stepped":
      return uiText(lang, "Kiln Step Complete", "Hoàn Tất Một Bước Lò", "炉序推进一步");
    default:
      if (discipline === "alchemy") return uiText(lang, "Pills Brewed", "Luyện Đan Thành Công", "丹成");
      if (payload.op === "seal_phu_bao") return uiText(lang, "Phù Bảo Sealed", "Phong Ấn Phù Bảo Thành Công", "符宝封成");
      if (discipline === "talisman") return uiText(lang, "Talisman Inscribed", "Họa Phù Thành Công", "符成");
      return uiText(lang, "Forge Succeeded", "Khai Lò Thành Công", "开炉成器");
  }
}

function failureText(payload: RefiningOutcomePayload, lang: UiLang): string {
  const discipline = payload.discipline ?? "refining";
  if (discipline === "alchemy") {
    return uiText(lang, "The brew scorched. Herbs and fuel were consumed.", "Đan bị cháy hỏng. Dược liệu và nhiên liệu đã hao tổn.", "丹液焦毁，药材与燃料已损耗。");
  }
  if (discipline === "talisman") {
    return uiText(lang, "The strokes broke before the seal set. Materials and ink were consumed.", "Nét phù đứt trước khi ấn định hình. Nguyên liệu và mực đã hao tổn.", "符纹未成即断，材料与灵墨已损耗。");
  }
  return uiText(lang, "Thermal stress cracked the billet. Fuel and materials were consumed.", "Nhiệt độ lệch nhịp làm nứt phôi. Nhiên liệu và nguyên liệu đã hao tổn.", "淬火失衡致坯体开裂，燃料与主材已损耗。");
}

/** Result body for one craft: banners, odds, cost, XP and rolled stats. */
function OutcomeCard({ payload, lang, primary }: { readonly payload: RefiningOutcomePayload; readonly lang: UiLang; readonly primary: boolean }) {
  const isNatal = payload.outcome === "natal_attuned";
  const discipline = formatCraftDiscipline(payload.discipline ?? "refining", lang);
  const talisman = payload.discipline === "talisman";
  const failed = payload.outcome === "cracked_billet";
  return (
    <div data-testid={primary ? "refining-r6-card" : "refining-r6-extra-card"} style={{ display: "flex", flexDirection: "column", gap: 10 }}>
      {!primary && <strong style={{ color: failed ? "var(--ttd-delta-neg)" : "var(--ttd-ink-gilt)" }}>{outcomeHeading(payload, lang)}</strong>}
      {payload.outcome === "safe_fail" && (
        <div data-testid="refining-safe-fail-banner" style={{ padding: "8px 10px", borderRadius: 2, border: "1px solid var(--ttd-jade)", backgroundColor: "var(--ttd-delta-pos-bg)", color: "var(--ttd-delta-pos)", fontSize: "var(--ttd-text-compact)" }}>
          {uiText(lang, "The attempt failed, but the original artifact was not harmed.", "Thất bại, nhưng pháp bảo gốc không hề hấn gì.", "此次失手，但原法宝未受损毁。")}
        </div>
      )}
      {failed && (
        <div data-testid="refining-cracked-billet-banner" style={{ padding: "8px 10px", borderRadius: 2, border: "1px solid var(--ttd-delta-neg)", backgroundColor: "var(--ttd-parchment-recess)", color: "var(--ttd-delta-neg)", fontSize: "var(--ttd-text-compact)" }}>
          {failureText(payload, lang)}
        </div>
      )}
      {payload.leveledUp && !isNatal && (
        <div data-testid="refining-r6-level-up" style={{ padding: "6px 10px", borderRadius: 2, border: "1px solid var(--ttd-jade)", backgroundColor: "var(--ttd-delta-pos-bg)", color: "var(--ttd-delta-pos)", fontWeight: 700, fontSize: "var(--ttd-text-compact)" }}>
          {uiText(
            lang,
            `${discipline} Leveled Up! Lv.${payload.oldLevel} -> Lv.${payload.newLevel}`,
            `${discipline} Thăng Cấp! C${payload.oldLevel} -> C${payload.newLevel}`,
            `${discipline}突破！${payload.oldLevel}级 -> ${payload.newLevel}级`,
          )}
        </div>
      )}

      <div style={{ display: "flex", flexDirection: "column", gap: 6, padding: "8px 10px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)", fontSize: "var(--ttd-text-compact)" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
          <strong style={{ minWidth: 0, overflowWrap: "anywhere" }} data-testid="refining-r6-item-name">
            {payload.itemName}{(payload.qty ?? 0) > 1 ? ` ×${payload.qty}` : ""}
          </strong>
          <span style={{ display: "inline-flex", gap: 6, flexWrap: "wrap" }}>
            {payload.gradeLabel !== undefined && payload.gradeLabel !== null && <span style={PILL_BADGE_STYLE} data-testid="refining-r6-grade">{payload.gradeLabel}</span>}
            {payload.tierLabel.length > 0 && <span style={PILL_BADGE_STYLE}>{payload.tierLabel}</span>}
          </span>
        </div>

        {!isNatal && (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 8, fontSize: "var(--ttd-text-xs)" }}>
            <div>
              <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Roll Odds", "Tỷ lệ đổ", "结算概率")}</div>
              <strong data-testid="refining-r6-odds">{formatNum(payload.oddsPct, 1)}%</strong>
            </div>
            <div>
              <div style={SUBTLE_LABEL_STYLE}>{talisman ? uiText(lang, "Ink Burned", "Mực đã dùng", "灵墨耗损") : uiText(lang, "Fuel Burned", "Linh thạch tiêu", "炉费耗损")}</div>
              <strong data-testid="refining-r6-fuel" style={{ display: "inline-flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
                <SpiritStoneAmount amount={payload.fuelBurnedLt} mode="icon_unit" size={14} />
                {payload.commissionFeeLt > 0 && <span>+{formatNum(payload.commissionFeeLt, 0)} {uiText(lang, "fee", "phí", "工费")}</span>}
              </strong>
            </div>
            <div>
              <div style={SUBTLE_LABEL_STYLE}>{uiText(lang, `${discipline} XP`, `Kinh nghiệm ${discipline}`, `${discipline}经验`)}</div>
              <strong data-testid="refining-r6-xp">+{payload.xpGained} XP</strong>
            </div>
          </div>
        )}

        {(payload.refundLt ?? 0) > 0 && (
          <div data-testid="refining-r6-refund" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-pos)" }}>
            {uiText(lang, `Ink refunded: ${formatNum(payload.refundLt ?? 0, 0)} LT`, `Hoàn mực: ${formatNum(payload.refundLt ?? 0, 0)} LT`, `灵墨返还：${formatNum(payload.refundLt ?? 0, 0)} 灵石`)}
          </div>
        )}
        {(payload.exhaustionSeasons ?? 0) > 0 && (
          <div data-testid="refining-r6-exhaustion" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }}>
            {uiText(lang, `Sealing exhaustion: ${payload.exhaustionSeasons} season(s)`, `Suy kiệt phong ấn: ${payload.exhaustionSeasons} mùa`, `封印疲惫：${payload.exhaustionSeasons} 季`)}
          </div>
        )}

        {payload.rolledStats.length > 0 && (
          <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }} data-testid="refining-r6-rolled-stats">
            {payload.rolledStats.map((st, idx) => (
              <span key={`${st}-${idx}`} style={PILL_BADGE_STYLE}>{st}</span>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}

/** Craft result overlay matching v1 `R6ResultCard`. */
export function RefiningOutcomeModal({
  payload,
  extraPayloads = [],
  lang,
  busy = false,
  onClose,
  onForgeAgain,
  forgeAgainBlockReason = null,
  refusalMessage = null,
  onReturn,
}: RefiningOutcomeModalProps) {
  const backBtnRef = useRef<HTMLButtonElement | null>(null);
  const isCrit = payload.outcome === "crit";
  const isSafeFail = payload.outcome === "safe_fail";
  const isCracked = payload.outcome === "cracked_billet";
  const isNatal = payload.outcome === "natal_attuned";
  const showAgain = !isNatal && onForgeAgain !== undefined;
  const discipline = payload.discipline ?? "refining";
  const againLabel = discipline === "alchemy"
    ? uiText(lang, "Brew Again", "Luyện Tiếp", "再次开炉")
    : discipline === "talisman"
      ? uiText(lang, "Draw Again", "Họa Tiếp", "再次绘制")
      : uiText(lang, "Forge Again", "Luyện Tiếp", "再次炼制");

  return (
    <RosewoodModalFrame
      portal
      initialFocusRef={backBtnRef}
      width={600}
      locale={lang}
      title={<span data-testid="refining-r6-heading">{outcomeHeading(payload, lang)}</span>}
      badges={
        <>
          {isCrit && (
            <span data-testid="refining-khi-van-crit-seal" style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)", fontWeight: 700 }}>
              {discipline === "refining"
                ? uiText(lang, "Khí Vận Crit (+1 Rank)", "Khí Vận Chí Mạng (+1 Phẩm)", "气运暴击（+1品）")
                : uiText(lang, "Khí Vận Crit", "Khí Vận Chí Mạng", "气运暴击")}
            </span>
          )}
          {isSafeFail && (
            <span data-testid="refining-safe-fail-seal" style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-jade)", color: "var(--ttd-delta-pos)" }}>
              {uiText(lang, "Safe Fail", "Thất bại an toàn", "保底无损")}
            </span>
          )}
          {isCracked && (
            <span data-testid="refining-cracked-billet-seal" style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-delta-neg)", color: "var(--ttd-delta-neg)" }}>
              {uiText(lang, "Failed", "Thất bại", "失败")}
            </span>
          )}
        </>
      }
      scrimClose
      onClose={onClose}
      testId="refining-r6-overlay"
      backdropTestId="refining-r6-overlay-backdrop"
      footer={
        <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "flex-end", gap: 8, width: "100%" }}>
          {refusalMessage !== null && refusalMessage.length > 0 && (
            <span role="alert" data-testid="refining-r6-refusal" style={{ marginRight: "auto", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }}>
              {refusalMessage}
            </span>
          )}
          {showAgain && forgeAgainBlockReason !== null && (
            <span data-testid="refining-r6-again-reason" style={{ marginRight: "auto", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)" }}>
              {forgeAgainBlockReason}
            </span>
          )}
          <button ref={backBtnRef} type="button" className="ttd-wood-btn" data-testid="btn-refining-r6-back" onClick={onClose}>
            {uiText(lang, "Back to Workbench", "Về Đài Luyện", "返回工作台")}
          </button>
          {showAgain && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busy || forgeAgainBlockReason !== null}
              data-testid="btn-refining-r6-again"
              onClick={onForgeAgain}
            >
              {againLabel}
            </button>
          )}
          {onReturn !== undefined && (
            <button
              type="button"
              className="ttd-wood-btn"
              data-testid="btn-refining-r6-return"
              onClick={() => {
                onClose();
                onReturn();
              }}
            >
              {uiText(lang, "Return", "Quay Lại", "返回")}
            </button>
          )}
        </div>
      }
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 12 }}>
        <OutcomeCard payload={payload} lang={lang} primary />
        {extraPayloads.map((extra, idx) => (
          <OutcomeCard key={`${extra.itemName}-${idx}`} payload={extra} lang={lang} primary={false} />
        ))}
      </div>
    </RosewoodModalFrame>
  );
}
