/**
 * R1 Tab Bar + R2 Furnace & Skill Status Header Bar for Refining & Alchemy (`refining/`).
 *
 * Displays the server-quoted facility, `Khí Đạo Lv.X/9` XP bar, `Metal` / `Fire` roots, season
 * time left, blueprint count, active kiln status, and spirit stone balance.
 */

import type { RefiningDetailView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  REFINING_FORGE_ICON,
  REFINING_TABS,
  type RefiningTabId,
} from "./refining_helpers.js";
import { formatFacilityLabel, type CrafterStatsSnapshot } from "./refining_preview_logic.js";

export interface RefiningHeaderBarProps {
  readonly tab: RefiningTabId;
  readonly onSelectTab: (tab: RefiningTabId) => void;
  readonly selectedMaterialsCount: number;
  readonly busyOrLocked: boolean;
  readonly onPickMaterial: () => void;
  readonly data: RefiningDetailView | null;
  readonly crafter: CrafterStatsSnapshot;
  readonly lang: UiLang;
}

/** Renders the R1 mahogany tab bar and R2 furnace/skill status bar. */
export function RefiningHeaderBar({
  tab,
  onSelectTab,
  selectedMaterialsCount,
  busyOrLocked,
  onPickMaterial,
  data,
  crafter,
  lang,
}: RefiningHeaderBarProps) {
  const activeJobLabel = data?.active_multi_job ?? null;
  const atMaxSkill = crafter.quoted && crafter.skillNextXp <= 0;
  const xpPct = atMaxSkill ? 100 : Math.max(0, Math.min(100, Math.round((crafter.skillXp / Math.max(1, crafter.skillNextXp)) * 100)));
  const xpText = atMaxSkill ? uiText(lang, "max level", "cấp tối đa", "满级") : `${crafter.skillXp}/${crafter.skillNextXp} XP`;
  const facility = formatFacilityLabel(crafter.facilityKind, crafter.furnaceLevel || crafter.sectHallLevel, lang);
  const facilityPts = Math.round(crafter.furnaceSuccessPts + crafter.sectHallSuccessPts);

  return (
    <div style={{ display: "flex", flexDirection: "column" }} data-testid="refining-workbench-header">
      <div
        style={{
          display: "flex",
          flexWrap: "wrap",
          alignItems: "center",
          justifyContent: "space-between",
          gap: 8,
          padding: "6px 12px",
          backgroundColor: "var(--ttd-lacquer-bg)",
          borderBottom: "2px solid var(--ttd-brass-dim)",
        }}
        data-testid="refining-r1-tabs"
      >
        <div className="ttd-tab-bar">
          {REFINING_TABS.map((t, idx) => (
            <button
              key={t.id}
              type="button"
              className={`ttd-v1-tab ${tab === t.id ? "ttd-v1-tab-active" : ""}`}
              data-testid={t.testId}
              onClick={() => {
                playUiCue("tab_switch");
                onSelectTab(t.id);
              }}
            >
              <img src={t.icon} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
              <span>{idx + 1}. {uiText(lang, t.en, t.vi, t.zh)}</span>
            </button>
          ))}
        </div>
        <button
          type="button"
          className="ttd-wood-btn"
          disabled={busyOrLocked}
          data-testid="btn-refining-pick-material"
          onClick={onPickMaterial}
        >
          {uiText(
            lang,
            `Pick Materials (${selectedMaterialsCount})`,
            `Chọn Nguyên Liệu (${selectedMaterialsCount})`,
            `选择材料 (${selectedMaterialsCount})`,
          )}
        </button>
      </div>

      {data !== null && (
        <div
          style={{
            display: "flex",
            flexWrap: "wrap",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 10,
            padding: "6px 12px",
            backgroundColor: "var(--ttd-parchment-card)",
            color: "var(--ttd-ink-dark)",
            fontSize: "var(--ttd-text-compact)",
          }}
          data-testid="refining-r2-context"
        >
          <div style={{ display: "flex", alignItems: "center", gap: 10, flexWrap: "wrap" }}>
            <span
              data-testid="refining-facility-badge"
              style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700, color: "var(--ttd-ink-gilt)" }}
              tabIndex={0}
              {...createTooltipTriggerProps({
                entityKey: "ui:refining:facility",
                inlineFallback: buildInlineTooltip(
                  "ui:refining:facility",
                  facility,
                  crafter.facilityKind === "portable"
                    ? uiText(lang, "No facility bonus. Build an Earth-Fire Furnace in your Cave Abode.", "Không có thưởng cơ sở. Hãy xây Địa Hỏa Lò tại Động Phủ.", "无设施加成，可在洞府营建地火炉。")
                    : uiText(lang, `+${facilityPts}% forge odds. Fuel cut ${(crafter.fuelCutPct ?? 0).toFixed(1)}%.`, `+${facilityPts}% tỷ lệ rèn. Giảm nhiên liệu ${(crafter.fuelCutPct ?? 0).toFixed(1)}%.`, `成功率 +${facilityPts}%，燃料减免 ${(crafter.fuelCutPct ?? 0).toFixed(1)}%。`),
                ),
              })}
            >
              <img src={REFINING_FORGE_ICON} alt="" aria-hidden="true" width={16} height={16} decoding="sync" />
              {facility}
              {crafter.isSeatForge && (
                <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)" }} data-testid="refining-seat-forge-pill">
                  {uiText(lang, "Seat Kiln active", "Lò Tông Môn", "宗门炉启用")}
                </span>
              )}
            </span>

            <span
              data-testid="refining-skill-chip"
              style={{ display: "inline-flex", alignItems: "center", gap: 6 }}
              tabIndex={0}
              {...createTooltipTriggerProps({
                entityKey: "ui:refining:skill",
                inlineFallback: buildInlineTooltip(
                  "ui:refining:skill",
                  uiText(lang, "Khí Đạo Mastery", "Tạo Nghệ Khí Đạo", "器道造诣"),
                  uiText(lang, `Level ${crafter.skillLevel}/${crafter.skillMaxLevel} (${xpText}). Higher levels raise forge odds and the grade cap.`, `Cấp ${crafter.skillLevel}/${crafter.skillMaxLevel} (${xpText}). Cấp cao hơn tăng tỷ lệ rèn và trần phẩm cấp.`, `等级 ${crafter.skillLevel}/${crafter.skillMaxLevel}（${xpText}），等级越高成功率与品阶上限越高。`),
                ),
              })}
            >
              <span style={SUBTLE_LABEL_STYLE}>Khí Đạo Lv.{crafter.skillLevel}/{crafter.skillMaxLevel}</span>
              <span className="ttd-kit-bar-trough" style={{ width: 58, height: 7, minHeight: 7, display: "inline-block" }}>
                <span style={{ display: "block", height: "100%", width: `${xpPct}%`, backgroundColor: "var(--ttd-brass-bright)", borderRadius: 2 }} />
              </span>
            </span>

            <span data-testid="refining-roots-chip" style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Metal", "Kim", "金")}:</span>
              <strong>{crafter.metalPurity}</strong>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Fire", "Hỏa", "火")}:</span>
              <strong>{crafter.firePurity}</strong>
            </span>

            <span
              data-testid="refining-focus-chip"
              style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)" }}
            >
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Season left", "Mùa còn lại", "本季剩余")}:</span>
              <span className="ttd-kit-bar-trough" style={{ width: 48, height: 7, minHeight: 7, display: "inline-block" }}>
                <span style={{ display: "block", height: "100%", width: `${crafter.focusPct}%`, backgroundColor: "var(--ttd-cult-bar-fill)", borderRadius: 2 }} />
              </span>
              <strong>{crafter.focusPct}%</strong>
            </span>

            <span>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Named Blueprints", "Đồ Phổ Danh Bảo", "名器图谱")}: </span>
              <strong data-testid="refining-blueprint-count">{data.known_blueprint_count}</strong>
            </span>
            <span>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Kiln", "Lò", "炼炉")}: </span>
              <strong>{activeJobLabel ?? uiText(lang, "Idle", "Rảnh", "空闲")}</strong>
              {activeJobLabel !== null ? ` · ${uiText(lang, `Step ${data.multi_step_index}`, `Bước ${data.multi_step_index}`, `第${data.multi_step_index}步`)}` : ""}
            </span>
          </div>

          <div style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <span style={{ fontWeight: 700, color: "var(--ttd-ink-gilt)" }} data-testid="refining-balance">
              <SpiritStoneAmount amount={data.player_balance} mode="icon_unit" size={14} />
            </span>
          </div>
        </div>
      )}
    </div>
  );
}
