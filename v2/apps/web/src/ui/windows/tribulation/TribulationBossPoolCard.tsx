/**
 * Extracted `TRIBULATION BOSS POOL` inset from `TribulationConfirmGrid.tsx`
 * (respects AC-TK-80 `bossRevealed` secrecy; keeps every file <= 550 LOC).
 */

import type { TribulationDetailView } from "@ttd/bridge-types";
import { PILL_BADGE_STYLE, uiText, type UiLang } from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";

export interface TribulationBossPoolCardProps {
  readonly data: TribulationDetailView;
  readonly isHeavenlyTribulation: boolean;
  readonly bossRevealed: boolean;
  readonly bossPortraitUrl: string;
  readonly phase2Preview: boolean;
  readonly onTogglePhase2: () => void;
  readonly lang: UiLang;
}

/** Framed Boss Pool preview inset with Phase 1 / Phase 2 toggle when manifested. */
export function TribulationBossPoolCard({
  data,
  isHeavenlyTribulation,
  bossRevealed,
  bossPortraitUrl,
  phase2Preview,
  onTogglePhase2,
  lang,
}: TribulationBossPoolCardProps) {
  return (
    <section
      data-testid="tribulation-boss-pool"
      tabIndex={0}
      className="ttd-v1-inset"
      style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 8 }}
      {...createTooltipTriggerProps<HTMLElement>({
        entityKey: `ui:tribulation:boss:${data.boss_id || "sealed"}`,
        inlineFallback: buildInlineTooltip(
          `ui:tribulation:boss:${data.boss_id || "sealed"}`,
          isHeavenlyTribulation ? data.boss_name : uiText(lang, "Major Realm Breakthrough", "Đột Phá Đại Cảnh Giới", "大境界突破"),
          bossRevealed
            ? uiText(lang, "Manifested guardian for this tribulation cycle.", "Thủ lĩnh thiên kiếp đã hiển lộ trong kỳ này.", "此劫镇守灵尊已然显形。")
            : uiText(lang, "Guardian identity stays sealed until attempt confirmation.", "Thủ lĩnh thiên kiếp được phong ấn tới khi xác nhận.", "具体灵尊于启阵前方才揭晓。"),
        ),
      })}
    >
      <div
        style={{
          display: "flex",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
          fontSize: "var(--ttd-text-small)",
          fontWeight: 700,
          color: "var(--ttd-ink-gilt)",
          textTransform: "uppercase",
          letterSpacing: "0.04em",
        }}
      >
        <span>{uiText(lang, "TRIBULATION BOSS POOL", "THIÊN KIẾP THỦ LĨNH", "天劫镇守灵尊")}</span>
        <span style={PILL_BADGE_STYLE}>
          {bossRevealed
            ? uiText(lang, "Manifested", "Đã Hiện Hình", "已显形")
            : uiText(lang, "Draw Sealed Until Confirm", "Ẩn Cho Tới Khi Xác Nhận", "启阵前方显真身")}
        </span>
      </div>
      <hr style={FILIGREE_RULE_STYLE} />
      <div style={{ display: "flex", alignItems: "center", gap: 12, flexWrap: "wrap" }}>
        <div style={{ display: "flex", flexDirection: "column", alignItems: "center", gap: 4 }}>
          <div
            style={{
              width: 68,
              height: 68,
              borderRadius: 3,
              overflow: "hidden",
              border: "2px solid var(--ttd-brass-bright)",
              backgroundColor: "var(--ttd-lacquer-header)",
            }}
          >
            <img
              src={bossPortraitUrl}
              alt={data.boss_name}
              style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }}
            />
          </div>
          {bossRevealed && (
            <button
              type="button"
              className="ttd-wood-btn"
              style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 6px" }}
              onClick={onTogglePhase2}
            >
              {phase2Preview
                ? uiText(lang, "Phase 1 Form", "Hình Thái 1", "一阶形态")
                : uiText(lang, "Phase 2 Wrath", "Hình Thái 2", "二阶狂怒")}
            </button>
          )}
        </div>
        <div style={{ flex: 1, minWidth: 220, display: "flex", flexDirection: "column", gap: 3 }}>
          <strong
            data-testid="tribulation-boss-name"
            style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-link)" }}
          >
            {isHeavenlyTribulation
              ? data.boss_name
              : uiText(lang, "Major Realm Breakthrough (no heavenly boss)", "Đột phá đại cảnh giới (không có thiên kiếp)", "大境界突破（无天劫boss）")}
          </strong>
          <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
            {bossRevealed
              ? uiText(
                  lang,
                  "Guardian spirit manifested for this tribulation cycle. Survive all strike waves to claim heavenly rewards.",
                  "Lôi kiếp thủ lĩnh đã hiển lộ trong kỳ này. Vượt qua tất cả các đợt sét để lĩnh thưởng thiên địa.",
                  "此劫镇守灵尊已然显形，撑过全部雷劫波次即可领取天地赐福。",
                )
              : uiText(
                  lang,
                  "The exact guardian draw stays sealed until you confirm the attempt — prepare balanced elemental defenses.",
                  "Thủ lĩnh thiên kiếp được phong ấn cho tới khi xác nhận độ kiếp — hãy chuẩn bị phòng ngự ngũ hành cân bằng.",
                  "具体天劫灵尊于启阵前方才揭晓，请均衡备战五行防御。",
                )}
          </span>
        </div>
      </div>
    </section>
  );
}
