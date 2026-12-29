/**
 * Cave Abode (`V09`) Hero Banner (`1416x180` unobstructed place plate + 4 brass
 * corners + hero-scoped spirit-array FX stage), 4-column `52px` brass KPI strip,
 * and 7-tab dark rosewood `SectionJumpBar`.
 */

import type { ReactNode, RefObject } from "react";
import type { AbodeDetailView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  formatNum,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  ABODE_CHECK_OK_URL,
  ABODE_CORNER_URL,
  ABODE_HUD_LT_URL,
  ABODE_HUD_QI_URL,
  ABODE_HUD_SECT_URL,
  ABODE_JUMP_TABS,
  ABODE_UPKEEP_FRAC_BY_GRADE,
  resolveAbodePlacePlate,
  type AbodeSectionTabId,
} from "./abode_helpers.js";

export interface AbodeHeroSectionProps {
  readonly data: AbodeDetailView;
  readonly lang: UiLang;
  readonly isRented: boolean;
  readonly fxStageRef: RefObject<HTMLDivElement | null>;
  readonly placeTitleNode: ReactNode;
  readonly activeTab: AbodeSectionTabId;
  readonly onJumpSection: (tabId: AbodeSectionTabId) => void;
}

/** Renders framed landscape place plate (<=2.0x natural aspect) paired beside 2x2 KPI strip, plus 7-tab jump bar. */
export function AbodeHeroSection({
  data,
  lang,
  isRented,
  fxStageRef,
  placeTitleNode,
  activeTab,
  onJumpSection,
}: AbodeHeroSectionProps) {
  const builtWorksCount = data.works.filter((w) => w.built).length;
  const slotCap = typeof data.slot_cap === "number" && Number.isFinite(data.slot_cap) && data.slot_cap > 0
    ? Math.max(builtWorksCount, Math.trunc(data.slot_cap))
    : Math.max(builtWorksCount, Math.max(2, data.abode_grade * 2));
  const isHere = data.here !== false;
  const qiPct = Math.max(0, Math.min(100, (data.qi_density / 4.0) * 100));
  const gradeIdx = Math.max(0, Math.min(4, Math.trunc(data.abode_grade) - 1));
  const hasLiveUpkeepLt = typeof data.upkeep_lt === "number" && Number.isFinite(data.upkeep_lt);
  const upkeepLtVal = hasLiveUpkeepLt ? Math.max(0, Math.round(data.upkeep_lt ?? 0)) : null;
  const upkeepSharePct = data.has_abode
    ? ((ABODE_UPKEEP_FRAC_BY_GRADE[gradeIdx] ?? 0.0005) * 100).toFixed(2)
    : "0";

  const gradeTip = createTooltipTriggerProps({
    entityKey: "ui:abode:kpi:grade",
    inlineFallback: buildInlineTooltip(
      "ui:abode:kpi:grade",
      uiText(lang, "Abode Grade & Tenure", "Bậc Động Phủ & Quyền Sở Hữu", "洞府阶位与权属"),
      data.has_abode
        ? uiText(
            lang,
            `Grade ${data.abode_grade} ${isRented ? "rented settlement residence" : "owned cave abode"}. Higher grades unlock more work slots and Spirit Field plots.`,
            `Bậc ${data.abode_grade} (${isRented ? "cư xá thuê" : "động phủ sở hữu"}). Bậc cao mở rộng ô công trình và linh điền.`,
            `${data.abode_grade}阶${isRented ? "租住居所" : "自有洞府"}。阶位越高，可建槽位与灵田越多。`,
          )
        : uiText(
            lang,
            "No residence claimed yet. Claim a cave abode or rent a settlement room in Home.",
            "Chưa có cư xá. Hãy khai động phủ hoặc thuê phòng tại mục Động Phủ.",
            "尚未开辟居所，可在洞府总览中开辟或租住。",
          ),
    ),
  });

  const arrayTip = createTooltipTriggerProps({
    entityKey: "ui:abode:kpi:array",
    inlineFallback: buildInlineTooltip(
      "ui:abode:kpi:array",
      uiText(lang, "Work Slots & Gathering Array", "Ô Công Trình & Tụ Linh Trận", "建筑槽位与聚灵阵"),
      uiText(
        lang,
        `${builtWorksCount} of ${slotCap} home work slots built. Gathering Array Lv.${data.array_level} boosts local Qi density.`,
        `Đã dựng ${builtWorksCount}/${slotCap} ô công trình. Tụ Linh Trận C${data.array_level} tăng linh khí bản địa.`,
        `已建 ${builtWorksCount}/${slotCap} 个槽位。聚灵阵 ${data.array_level}级提升当地灵气浓度。`,
      ),
    ),
  });

  const rentTip = createTooltipTriggerProps({
    entityKey: "ui:abode:kpi:rent",
    inlineFallback: buildInlineTooltip(
      "ui:abode:kpi:rent",
      uiText(lang, "Purse & Seasonal Upkeep", "Linh Thạch & Phí Duy Trì", "灵石与季度租金"),
      uiText(
        lang,
        `Balance: ${data.player_balance} LT. ${upkeepLtVal !== null ? `Seasonal upkeep: ${upkeepLtVal} LT/season.` : `Base upkeep rate: ~${upkeepSharePct}% of grade tier budget per season (reduced by Earth root).`} Overdue seasons: ${data.unpaid_seasons}.`,
        `Số dư: ${data.player_balance} LT. ${upkeepLtVal !== null ? `Phí duy trì: ${upkeepLtVal} LT/quý.` : `Phí duy trì cơ bản: ~${upkeepSharePct}% ngân sách bậc động phủ/quý.`} Quý nợ: ${data.unpaid_seasons}.`,
        `余额：${data.player_balance} 灵石。${upkeepLtVal !== null ? `季度维护：${upkeepLtVal} 灵石/季。` : `基础维护约占洞府品阶预算 ${upkeepSharePct}%/季（受土灵根减免）。`} 欠费：${data.unpaid_seasons} 季。`,
      ),
    ),
  });

  const qiTip = createTooltipTriggerProps({
    entityKey: "ui:abode:kpi:qi",
    inlineFallback: buildInlineTooltip(
      "ui:abode:kpi:qi",
      uiText(lang, "Local Qi Density", "Mật Độ Linh Khí", "灵气浓度"),
      uiText(
        lang,
        `Current spiritual density is ${formatNum(data.qi_density, 2)}×. Scales cultivation speed, herb growth, and Monument eligibility (>= 1.50×).`,
        `Mật độ linh khí hiện tại ${formatNum(data.qi_density, 2)}×. Ảnh hưởng tốc độ tu luyện, sinh trưởng linh thảo và điều kiện Kỳ Quan (>= 1.50×).`,
        `当前灵气浓度 ${formatNum(data.qi_density, 2)}×，影响修炼速度、灵药生长与奇观条件（>= 1.50×）。`,
      ),
    ),
  });

  return (
    <>
      <div className="ttd-abode-hero-band">
        <div className="ttd-abode-hero-box" data-testid="abode-hero-frame">
          <img
            src={resolveAbodePlacePlate(data.place_id)}
            alt={data.place_name}
            className="ttd-abode-hero-img"
            style={{ objectPosition: "50% 36%" }}
          />
          <div
            ref={fxStageRef}
            className="ttd-abode-hero-fx-stage"
            data-testid="abode-hero-fx-stage"
          />
          <div className="ttd-abode-hero-scrim" aria-hidden="true" />
          <img src={ABODE_CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
          <img src={ABODE_CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-tr" />
          <img src={ABODE_CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-bl" />
          <img src={ABODE_CORNER_URL} alt="" aria-hidden="true" className="ttd-kit-corner-br" />

          <div
            className="ttd-abode-here-pill"
            data-testid="abode-here-badge"
            data-here={isHere ? "true" : "false"}
            {...createTooltipTriggerProps({
              entityKey: "ui:abode:here",
              inlineFallback: buildInlineTooltip(
                "ui:abode:here",
                isHere
                  ? uiText(lang, "Current Residence", "Vị Trí Hiện Tại", "当前所在")
                  : uiText(lang, "Away from Abode", "Đang Ở Xa Phủ", "离府在外"),
                isHere
                  ? uiText(lang, `Your abode rests at ${data.place_name}.`, `Động phủ tọa lạc tại ${data.place_name}.`, `洞府位于${data.place_name}。`)
                  : uiText(lang, `You are currently away from ${data.place_name}.`, `Bạn hiện không có mặt tại ${data.place_name}.`, `你当前不在${data.place_name}。`),
              ),
            })}
          >
            {isHere && <img src={ABODE_CHECK_OK_URL} alt="" aria-hidden="true" width={14} height={14} decoding="sync" />}
            <span>{isHere ? uiText(lang, "You are here", "Đang tại đây", "身处此处") : uiText(lang, "Away", "Đang ở xa", "在外")}</span>
          </div>

          <div className="ttd-abode-hero-plaque">
            {placeTitleNode}
          </div>
        </div>

        <div className="ttd-abode-kpi-strip" data-testid="abode-kpi-strip">
          <div className="ttd-abode-kpi-tile" tabIndex={0} {...gradeTip}>
            <span className="ttd-abode-kpi-socket" aria-hidden="true">
              <img src={ABODE_HUD_SECT_URL} alt="" width={24} height={24} decoding="sync" style={{ objectFit: "contain" }} />
            </span>
            <div className="ttd-abode-kpi-body">
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Grade", "Bậc Phủ", "阶位")}</span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
                {data.has_abode
                  ? `${isRented ? uiText(lang, "Rented", "Thuê", "租住") : uiText(lang, "Cave", "Động Phủ", "洞府")} · G${data.abode_grade}`
                  : uiText(lang, "Unclaimed", "Chưa khai", "未开辟")}
              </strong>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {data.has_abode
                  ? uiText(lang, `Plots: ${data.plots.length}`, `Linh điền: ${data.plots.length}`, `药田：${data.plots.length}`)
                  : uiText(lang, "Open below", "Mở bên dưới", "可在下方开辟")}
              </span>
            </div>
          </div>

          <div className="ttd-abode-kpi-tile" tabIndex={0} {...arrayTip}>
            <span className="ttd-abode-kpi-socket" aria-hidden="true">
              <img src="/assets/icons/buildings/gathering_array.png" alt="" width={24} height={24} decoding="sync" style={{ objectFit: "contain" }} />
            </span>
            <div className="ttd-abode-kpi-body">
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Slots & Array", "Ô & Tụ Linh", "槽位与阵法")}</span>
              <strong
                style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}
                data-testid="abode-array-level"
              >
                {builtWorksCount}/{slotCap} · {uiText(lang, `Lv. ${data.array_level}`, `Cấp ${data.array_level}`, `${data.array_level}级`)}
              </strong>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {uiText(
                  lang,
                  `${data.works.length - builtWorksCount} available to build`,
                  `${data.works.length - builtWorksCount} hạng mục khả dụng`,
                  `${data.works.length - builtWorksCount} 项可营建`,
                )}
              </span>
            </div>
          </div>

          <div className="ttd-abode-kpi-tile" tabIndex={0} {...rentTip}>
            <span className="ttd-abode-kpi-socket" aria-hidden="true">
              <img src={ABODE_HUD_LT_URL} alt="" width={24} height={24} decoding="sync" style={{ objectFit: "contain" }} />
            </span>
            <div className="ttd-abode-kpi-body">
              <span style={SUBTLE_LABEL_STYLE}>
                {data.unpaid_seasons > 0
                  ? uiText(lang, `Rent (${data.unpaid_seasons} unpaid)`, `Thuê (nợ ${data.unpaid_seasons} quý)`, `欠费 ${data.unpaid_seasons} 季`)
                  : uiText(lang, "Purse & Rent", "Linh Thạch", "灵石与租金")}
              </span>
              <strong
                style={{
                  fontSize: "var(--ttd-text-small)",
                  color: data.unpaid_seasons > 0 ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-dark)",
                }}
                data-testid="abode-balance"
              >
                <SpiritStoneAmount amount={data.player_balance} mode="icon_unit" size={14} />
              </strong>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {data.has_abode
                  ? upkeepLtVal !== null
                    ? uiText(lang, `Upkeep: ${upkeepLtVal} LT/season`, `Phí: ${upkeepLtVal} LT/quý`, `维护 ${upkeepLtVal} 灵石/季`)
                    : uiText(
                        lang,
                        `Upkeep: ~${upkeepSharePct}%/season`,
                        `Phí: ~${upkeepSharePct}%/quý`,
                        `维护约 ${upkeepSharePct}%/季`,
                      )
                  : uiText(lang, "No upkeep yet", "Chưa có phí", "暂无维护费")}
              </span>
            </div>
          </div>

          <div className="ttd-abode-kpi-tile" tabIndex={0} {...qiTip}>
            <span className="ttd-abode-kpi-socket" aria-hidden="true">
              <img src={ABODE_HUD_QI_URL} alt="" width={24} height={24} decoding="sync" style={{ objectFit: "contain" }} />
            </span>
            <div className="ttd-abode-kpi-body">
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Density", "Linh Khí", "灵气浓度")}</span>
                <strong
                  style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}
                  data-testid="abode-qi-density"
                >
                  {formatNum(data.qi_density, 2)}x
                </strong>
              </div>
              <div className="ttd-kit-bar-trough" style={{ height: 7, minHeight: 7 }}>
                <div
                  style={{
                    height: "100%",
                    width: `${qiPct.toFixed(1)}%`,
                    backgroundColor: "var(--ttd-brass-bright)",
                    borderRadius: 2,
                  }}
                />
              </div>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {data.qi_density >= 1.5
                  ? uiText(lang, "Monument Qi met (>=1.5×)", "Đạt ngưỡng Kỳ Quan", "满足奇观灵气")
                  : uiText(lang, "Monument needs 1.50×", "Kỳ Quan cần 1.50×", "奇观需 1.50×")}
              </span>
            </div>
          </div>
        </div>
      </div>

      <nav
        className="ttd-abode-jump-bar"
        aria-label={uiText(lang, "Abode sections", "Các mục Động Phủ", "洞府分区")}
        data-testid="abode-section-jump-bar"
      >
        {ABODE_JUMP_TABS.map((t) => {
          const isActive = activeTab === t.id;
          const label =
            t.id === "works"
              ? `${uiText(lang, t.en, t.vi, t.zh)} (${builtWorksCount})`
              : uiText(lang, t.en, t.vi, t.zh);
          return (
            <button
              key={t.id}
              type="button"
              className={`ttd-v1-tab ${isActive ? "ttd-v1-tab-active" : ""}`}
              data-testid={`abode-jump-${t.id}`}
              aria-current={isActive ? "location" : undefined}
              {...createTooltipTriggerProps({
                entityKey: `ui:abode:jump:${t.id}`,
                inlineFallback: buildInlineTooltip(
                  `ui:abode:jump:${t.id}`,
                  label,
                  uiText(lang, `Jump to ${t.en} section.`, `Chuyển đến mục ${t.vi}.`, `跳转至${t.zh}分区。`),
                ),
              })}
              onClick={() => {
                playUiCue("tab_switch");
                onJumpSection(t.id);
              }}
            >
              <img src={t.icon} alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
              <span>{label}</span>
            </button>
          );
        })}
      </nav>
    </>
  );
}
