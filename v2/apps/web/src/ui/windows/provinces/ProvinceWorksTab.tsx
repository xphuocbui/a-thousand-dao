/**
 * EU4-style 4-column Building Slot Grid (grouped duplicates, open `+` build picker,
 * locked `req_dev` slots), 2x3 `ProvinceValuesGrid` with hover tooltips, and composite
 * `ProvinceWorksWing` for Provinces (`province_window.gd` parity).
 */

import { useState } from "react";
import type { ProvinceDetailView } from "@ttd/bridge-types";
import {
  InlineSymbol,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  formatNum,
  humanizeSlug,
  resolveBuildingIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { useModalEscLayer } from "../../overlays/modal_focus.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  ProvinceProjectsTab,
  playGreatProjectActionSfx,
  type ProvinceProjectsTabProps,
} from "./ProvinceGreatProjectsSection.js";
import {
  GREAT_PROJECT_MAX_STAGES,
  buildProvinceSlotGrid,
  canRenameGreatProject,
  computeProvinceValues,
  evaluateGreatProjectAuth,
  maxStagesForKind,
  normalizeProvinceBuildingWorkId,
} from "./province_works_logic.js";

export {
  GREAT_PROJECT_MAX_STAGES,
  ProvinceProjectsTab,
  canRenameGreatProject,
  evaluateGreatProjectAuth,
  maxStagesForKind,
  normalizeProvinceBuildingWorkId,
  playGreatProjectActionSfx,
};
export type { ProvinceProjectsTabProps };

export interface ProvinceBuildingsTabProps {
  readonly province: ProvinceDetailView;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly canFund: boolean;
  readonly fundDisabledReason: string | null;
  readonly onFundBuilding: (buildingId: string) => void;
}

/** 4-column EU4 building slot grid with duplicate grouping, open `+` build picker, and locked future slots (`req_dev`). */
export function ProvinceBuildingsTab({
  province,
  lang,
  busy,
  canFund,
  fundDisabledReason,
  onFundBuilding,
}: ProvinceBuildingsTabProps) {
  const [buildPickerOpen, setBuildPickerOpen] = useState(false);
  const [selectedWorkId, setSelectedWorkId] = useState<string | null>(null);
  const [armedWork, setArmedWork] = useState<{ readonly id: string; readonly label: string } | null>(null);
  useModalEscLayer(() => { if (!busy) setArmedWork(null); }, armedWork !== null);
  const vals = computeProvinceValues(province);
  const slotGrid = buildProvinceSlotGrid(province.buildings, province.slots_used, province.slots_cap, vals.dev);
  const selectedSlot = slotGrid.find((s) => s.kind === "built" && s.building.workId === selectedWorkId);

  return (
    <section style={PANEL_SECTION_STYLE} data-testid="province-buildings-tab">
      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/buildings/scripture_pavilion.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          {uiText(lang, "Provincial Buildings", "Kiến Trúc Châu Quận", "州府建筑")}
        </strong>
        {vals.isCoastal && (
          <span
            data-testid="province-works-coastal-badge"
            style={{ padding: "1px 6px", borderRadius: 2, border: "1px solid var(--ttd-el-water)", color: "var(--ttd-el-water)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}
          >
            {uiText(lang, "Coastal", "Ven Biển", "沿海")}
          </span>
        )}
        <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
        <span style={SUBTLE_LABEL_STYLE} data-testid="province-building-slots">
          {province.slots_cap > 0 ? `${province.slots_used} / ${province.slots_cap}` : province.buildings.length}
        </span>
      </div>

      {vals.infraOverloaded && (
        <div
          data-testid="province-works-overload-notice"
          style={{
            padding: "4px 7px",
            borderRadius: 2,
            border: "1px solid var(--ttd-cinnabar-light)",
            backgroundColor: "var(--ttd-delta-bad-bg)",
            color: "var(--ttd-cinnabar-light)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 700,
          }}
        >
          {uiText(
            lang,
            `Infrastructure overloaded (${formatNum(vals.infraUsage, 1)} / ${formatNum(vals.infra, 1)}) — ${vals.infraSurchargeMult.toFixed(2)}× build cost surcharge active.`,
            `Hạ tầng quá tải (${formatNum(vals.infraUsage, 1)} / ${formatNum(vals.infra, 1)}) — áp dụng phụ phí xây dựng ${vals.infraSurchargeMult.toFixed(2)}×.`,
            `基建超载（${formatNum(vals.infraUsage, 1)} / ${formatNum(vals.infra, 1)}）——建筑造价上浮 ${vals.infraSurchargeMult.toFixed(2)}×。`,
          )}
        </div>
      )}

      {!canFund && fundDisabledReason !== null && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="province-fund-guard">
          {fundDisabledReason}
        </div>
      )}

      {/* 4-column EU4 Building Slot Grid */}
      <div
        style={{ display: "grid", gridTemplateColumns: "repeat(4, minmax(0, 1fr))", gap: 5 }}
        data-testid="province-building-slot-grid"
      >
        {slotGrid.map((slot) => {
          if (slot.kind === "built") {
            const b = slot.building;
            const active = selectedWorkId === b.workId;
            const tip = createTooltipTriggerProps<HTMLButtonElement>({
              entityKey: `ui:prov:slot:${b.workId}`,
              inlineFallback: buildInlineTooltip(
                `ui:prov:slot:${b.workId}`,
                b.name,
                `${uiText(lang, `Level ${b.level}`, `Cấp ${b.level}`, `${b.level}级`)}${b.count > 1 ? ` · ×${b.count}` : ""}${!canFund && fundDisabledReason ? ` · ${fundDisabledReason}` : ""}`,
                uiText(lang, "Provincial Building", "Kiến trúc châu", "州府建筑"),
              ),
            });
            return (
              <button
                key={`built-${b.workId}`}
                type="button"
                data-testid={`province-building-${b.rawId}`}
                onClick={() => setSelectedWorkId((cur) => (cur === b.workId ? null : b.workId))}
                {...tip}
                style={{
                  position: "relative",
                  display: "flex",
                  flexDirection: "column",
                  alignItems: "center",
                  justifyContent: "center",
                  gap: 2,
                  padding: "5px 4px",
                  minHeight: 62,
                  borderRadius: 2,
                  border: `1.5px solid ${active ? "var(--ttd-crimson-lacquer)" : "var(--ttd-brass-line)"}`,
                  backgroundColor: active ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)",
                  cursor: "pointer",
                  color: "var(--ttd-ink-dark)",
                }}
              >
                <img src={resolveBuildingIcon(b.workId)} alt={b.name} width={28} height={28} style={{ objectFit: "contain" }} />
                <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, maxWidth: "100%", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {uiText(lang, `Lv.${b.level}`, `C${b.level}`, `${b.level}级`)}{b.count > 1 ? ` ×${b.count}` : ""}
                </span>
              </button>
            );
          }

          if (slot.kind === "open") {
            const openTip = createTooltipTriggerProps<HTMLButtonElement>({
              entityKey: `ui:prov:slot-open:${slot.slotIndex}`,
              inlineFallback: buildInlineTooltip(
                `ui:prov:slot-open:${slot.slotIndex}`,
                uiText(lang, "Open Building Slot", "Ô Kiến Trúc Trống", "空闲建筑槽"),
                uiText(lang, "Click to open the provincial construction picker.", "Nhấn để mở danh mục khởi công kiến trúc mới.", "点击展开州府新建筑列表。"),
              ),
            });
            return (
              <button
                key={`open-${slot.slotIndex}`}
                type="button"
                data-testid={`province-slot-open-${slot.slotIndex}`}
                onClick={() => setBuildPickerOpen((v) => !v)}
                {...openTip}
                style={{
                  display: "flex",
                  flexDirection: "column",
                  alignItems: "center",
                  justifyContent: "center",
                  minHeight: 62,
                  borderRadius: 2,
                  border: `1.5px dashed ${buildPickerOpen ? "var(--ttd-brass-bright)" : "var(--ttd-sepia-line)"}`,
                  backgroundColor: "var(--ttd-parchment-well)",
                  color: "var(--ttd-ink-gilt)",
                  fontSize: "var(--ttd-text-large)",
                  fontWeight: 700,
                  cursor: "pointer",
                }}
              >
                <span>+</span>
              </button>
            );
          }

          const lockTip = createTooltipTriggerProps<HTMLDivElement>({
            entityKey: `ui:prov:slot-locked:${slot.slotIndex}`,
            inlineFallback: buildInlineTooltip(
              `ui:prov:slot-locked:${slot.slotIndex}`,
              uiText(lang, "Locked Building Slot", "Ô Kiến Trúc Khóa", "未解锁槽位"),
              uiText(lang, `Unlocks at Province Development ${slot.reqDev}+ (current Dev ${vals.dev}).`, `Mở khóa khi Độ Phát Triển châu đạt ${slot.reqDev}+ (hiện tại ${vals.dev}).`, `州府发展度达 ${slot.reqDev}+ 时解锁（当前 ${vals.dev}）。`),
            ),
          });
          return (
            <div
              key={`locked-${slot.slotIndex}`}
              data-testid={`province-slot-locked-${slot.slotIndex}`}
              {...lockTip}
              style={{
                display: "flex",
                flexDirection: "column",
                alignItems: "center",
                justifyContent: "center",
                gap: 2,
                minHeight: 62,
                borderRadius: 2,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-parchment-recess)",
                opacity: 0.65,
                fontSize: "var(--ttd-text-xs)",
                color: "var(--ttd-ink-muted)",
              }}
            >
              <img src="/assets/icons/ui/badge_lock_brass.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
              <span>Dev {slot.reqDev}+</span>
            </div>
          );
        })}
      </div>

      {/* Selected Building Upgrade Action Bar */}
      {selectedSlot !== undefined && selectedSlot.kind === "built" && (
        <div
          style={{ ...PANEL_CARD_STYLE, flexDirection: "row", alignItems: "center", justifyContent: "space-between", padding: "6px 8px" }}
          data-testid="province-selected-building-bar"
        >
          <div style={{ minWidth: 0 }}>
            <strong style={{ fontSize: "var(--ttd-text-compact)" }}>{selectedSlot.building.name}</strong>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, `Lv.${selectedSlot.building.level}`, `Cấp ${selectedSlot.building.level}`, `${selectedSlot.building.level}级`)}
              {selectedSlot.building.count > 1 ? ` · ×${selectedSlot.building.count}` : ""}
            </div>
          </div>
          {armedWork?.id === selectedSlot.building.rawId ? (
            <div style={{ display: "inline-flex", alignItems: "center", gap: 5 }} data-testid="province-fund-confirm">
              <button type="button" className="ttd-wood-btn" autoFocus onClick={() => setArmedWork(null)}>
                {uiText(lang, "Cancel", "Hủy", "取消")}
              </button>
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy || !canFund} data-testid={`btn-province-fund-confirm-${selectedSlot.building.rawId}`} onClick={() => { const id = armedWork.id; setArmedWork(null); onFundBuilding(id); }}>
                {uiText(lang, "Confirm", "Xác nhận", "确认")}
              </button>
            </div>
          ) : (
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busy || !canFund}
              data-testid={`btn-province-fund-${selectedSlot.building.rawId}`}
              onClick={() => setArmedWork({ id: selectedSlot.building.rawId, label: selectedSlot.building.name })}
            >
              <InlineSymbol id="linh_thach" size={14} />
              {uiText(lang, "Fund Work", "Góp vốn", "资助工程")}
            </button>
          )}
        </div>
      )}

      {/* Visual Build Picker Drawer (opened by clicking an open `+` slot) */}
      {buildPickerOpen && (
        <div style={{ display: "flex", flexDirection: "column", gap: 6, paddingTop: 6, borderTop: "1px solid var(--ttd-sepia-line)" }} data-testid="province-buildable-section">
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
            <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
              {uiText(lang, "Construct New Building", "Khởi Công Kiến Trúc Mới", "兴建新建筑")}
            </strong>
            <button type="button" className="ttd-wood-btn" style={{ fontSize: "var(--ttd-text-xs)" }} onClick={() => setBuildPickerOpen(false)}>
              {uiText(lang, "Close", "Đóng", "关闭")}
            </button>
          </div>
          {province.buildable_kinds.length === 0 ? (
            <div data-testid="province-buildable-empty" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {uiText(lang, "No new buildings are currently available to construct in this province.", "Hiện chưa có kiến trúc mới nào khả dụng tại châu này.", "本州当前暂无可兴建的新建筑。")}
            </div>
          ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
            {province.buildable_kinds.map((entry) => {
              const slotFull = province.slots_cap > 0 && province.slots_used >= province.slots_cap;
              const prereqBlocked = entry.prereq !== null && entry.prereq !== undefined && entry.prereq.trim().length > 0 && !entry.prereq_met;
              const buildDisabled = busy || !canFund || !entry.can_build;
              const buildTip = !canFund && fundDisabledReason !== null
                ? fundDisabledReason
                : prereqBlocked
                  ? uiText(lang, `Requires ${humanizeSlug(entry.prereq ?? "")}.`, `Cần kiến trúc ${humanizeSlug(entry.prereq ?? "")}.`, `需前置建筑：${humanizeSlug(entry.prereq ?? "")}。`)
                  : slotFull
                    ? uiText(lang, "All provincial building slots are occupied.", "Đã hết ô xây dựng của châu quận.", "州府建筑槽位已满。")
                    : !entry.can_build
                      ? uiText(lang, "Cannot construct this building right now.", "Hiện chưa đủ điều kiện khởi công.", "暂不可兴建此建筑。")
                      : undefined;
              const tipProps = buildTip !== undefined
                ? createTooltipTriggerProps<HTMLSpanElement>({
                    entityKey: `ui:prov:construct:${entry.id}`,
                    inlineFallback: buildInlineTooltip(`ui:prov:construct:${entry.id}`, entry.name, buildTip),
                  })
                : {};
              return (
                <article key={entry.id} style={PANEL_CARD_STYLE} data-testid={`province-buildable-${entry.id}`}>
                  <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                    <div style={{ width: 34, height: 34, borderRadius: 2, flexShrink: 0, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-deep)", display: "inline-flex", alignItems: "center", justifyContent: "center" }}>
                      <img src={resolveBuildingIcon(entry.id)} alt={entry.name} width={28} height={28} style={{ objectFit: "contain" }} />
                    </div>
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontWeight: 600, fontSize: "var(--ttd-text-compact)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{entry.name}</div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", display: "flex", alignItems: "center", gap: 4 }}>
                        <SpiritStoneAmount amount={entry.cost_lt} size={13} />
                        {entry.prereq ? <span style={{ color: entry.prereq_met ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }}>· {humanizeSlug(entry.prereq)}</span> : null}
                      </div>
                    </div>
                  </div>
                  {armedWork?.id === entry.id ? (
                    <div style={{ display: "flex", gap: 4 }} data-testid={`province-construct-confirm-${entry.id}`}>
                      <button type="button" className="ttd-wood-btn" autoFocus style={{ flex: 1 }} onClick={() => setArmedWork(null)}>
                        {uiText(lang, "Cancel", "Hủy", "取消")}
                      </button>
                      <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" style={{ flex: 1 }} disabled={buildDisabled} data-testid={`btn-province-construct-confirm-${entry.id}`} onClick={() => { const id = armedWork.id; setArmedWork(null); onFundBuilding(id); }}>
                        {uiText(lang, "Confirm", "Xác nhận", "确认")}
                      </button>
                    </div>
                  ) : (
                    <span style={{ display: "flex" }} {...tipProps}>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact ttd-btn-commit"
                        style={{ width: "100%" }}
                        disabled={buildDisabled}
                        data-testid={`btn-province-construct-${entry.id}`}
                        onClick={() => setArmedWork({ id: entry.id, label: entry.name })}
                      >
                        {uiText(lang, "Construct (Lv.1)", "Khởi công (Cấp 1)", "兴建 (1级)")}
                      </button>
                    </span>
                  )}
                </article>
              );
            })}
          </div>
          )}
        </div>
      )}
    </section>
  );
}

/** 2x3 Province Values grid (`Slots`, `Upkeep /s`, `Infra/Usage`, `Access %`, `Qi density`, `Dev`) with hover tooltips. */
export function ProvinceValuesGrid({ province, lang }: { readonly province: ProvinceDetailView; readonly lang: UiLang }) {
  const vals = computeProvinceValues(province);
  const cells = [
    {
      id: "slots",
      icon: "bubble_work" as const,
      label: uiText(lang, "Slots", "Ô kiến trúc", "建筑槽"),
      value: `${vals.slotsUsed} / ${vals.slotsCap}`,
      tip: uiText(lang, "Occupied building slots out of current provincial cap; higher Development unlocks more slots.", "Số ô kiến trúc đã dùng trên hạn mức châu; Độ Phát Triển cao mở thêm ô mới.", "已占用建筑槽位与当前上限；发展度提升可解锁更多槽位。"),
    },
    {
      id: "upkeep",
      icon: "linh_thach" as const,
      label: uiText(lang, "Upkeep /s", "Duy trì /mùa", "季维护"),
      value: `${formatNum(vals.upkeepPerSeason, 0)} LT`,
      tip: uiText(lang, "Seasonal Spirit Stone maintenance paid by the governing sect for provincial buildings and monuments.", "Linh thạch bảo trì mỗi mùa cho kiến trúc và đại công trình tại châu này.", "管辖宗门每季支付的州府建筑与大工程维护费。"),
    },
    {
      id: "infra_usage",
      icon: "prov_dev" as const,
      label: uiText(lang, "Infra / Usage", "Hạ tầng / Dùng", "基建 / 负荷"),
      value: `${formatNum(vals.infra, 1)} / ${formatNum(vals.infraUsage, 1)}${vals.infraOverloaded ? ` · ${vals.infraSurchargeMult.toFixed(2)}×` : ""}`,
      overloaded: vals.infraOverloaded,
      tip: vals.infraOverloaded
        ? uiText(lang, `Infrastructure overloaded (${formatNum(vals.infraUsage, 1)} > ${formatNum(vals.infra, 1)}): ${vals.infraSurchargeMult.toFixed(2)}× surcharge on provincial building costs.`, `Hạ tầng quá tải (${formatNum(vals.infraUsage, 1)} > ${formatNum(vals.infra, 1)}): phụ phí ${vals.infraSurchargeMult.toFixed(2)}× lên chi phí xây dựng châu.`, `基建超载（${formatNum(vals.infraUsage, 1)} > ${formatNum(vals.infra, 1)}）：州府建筑造价上浮 ${vals.infraSurchargeMult.toFixed(2)}×。`)
        : uiText(lang, "Road and logistics capacity versus active provincial load; shortfall depresses Market Access.", "Năng lực hạ tầng so với tải sử dụng thực tế; thiếu hụt sẽ làm giảm Thông Thương.", "道路基建容量对比实际负荷；不足将降低市场通达度。"),
    },
    {
      id: "access",
      icon: "prov_access" as const,
      label: uiText(lang, "Access %", "Thông thương", "通达度"),
      value: `${formatNum(vals.accessPct, 0)}%`,
      tip: uiText(lang, "Market Access percentage governing how efficiently local output reaches regional markets.", "Tỷ lệ thông thương quyết định hiệu suất lưu thông sản vật tới phường thị khu vực.", "决定本地产出流通至区域坊市效率的市场通达率。"),
    },
    {
      id: "qi_density",
      icon: "qi" as const,
      label: uiText(lang, "Qi Density", "Linh khí", "灵气密度"),
      value: `×${formatNum(vals.qiDensity, 2)}`,
      tip: uiText(lang, "Mean ambient Spirit-Qi density across spirit sites in this province.", "Mật độ linh khí trung bình tại các linh địa thuộc châu này.", "本州各处灵地的平均环境灵气密度。"),
    },
    {
      id: "dev",
      icon: "prov_pop" as const,
      label: uiText(lang, "Dev", "Phát triển", "发展度"),
      value: `${formatNum(vals.dev, 0)}`,
      tip: uiText(lang, "Provincial Development level determining building slot unlocks and tax capacity.", "Độ Phát Triển châu quyết định mở khóa ô kiến trúc và tiềm lực thuế sản.", "州府发展度，决定建筑槽位解锁与税基上限。"),
    },
  ];

  return (
    <section className="ttd-v1-inset" style={{ padding: "7px 9px", display: "flex", flexDirection: "column", gap: 6 }} data-testid="province-values-grid">
      <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
        {uiText(lang, "Province Values", "Chỉ Số Châu Quận", "州府数值")}
      </strong>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 5, fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
        {cells.map((c) => {
          const tip = createTooltipTriggerProps<HTMLDivElement>({
            entityKey: `ui:prov:val:${province.province_id}:${c.id}`,
            inlineFallback: buildInlineTooltip(`ui:prov:val:${province.province_id}:${c.id}`, c.label, c.tip, c.value),
          });
          return (
            <div
              key={c.id}
              data-testid={`province-val-${c.id}`}
              {...tip}
              style={{
                padding: "4px 6px",
                backgroundColor: "var(--ttd-parchment-base)",
                borderRadius: 2,
                border: "1px solid var(--ttd-parchment-border)",
                display: "flex",
                alignItems: "center",
                gap: 5,
                cursor: "help",
              }}
            >
              <InlineSymbol id={c.icon} size={14} />
              <div style={{ minWidth: 0 }}>
                <div style={{ color: "var(--ttd-ink-muted)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>{c.label}</div>
                <strong
                  data-testid={"overloaded" in c && c.overloaded ? "province-values-overload-surcharge" : undefined}
                  style={{ color: "overloaded" in c && c.overloaded ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-dark)" }}
                >
                  {c.value}
                </strong>
              </div>
            </div>
          );
        })}
      </div>
    </section>
  );
}

/** Composite EU4 `WorksWing` combining Great Projects, 4-col Building Slot Grid, and 2x3 Province Values. */
export function ProvinceWorksWing(props: ProvinceBuildingsTabProps & ProvinceProjectsTabProps) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="province-works-wing">
      <ProvinceProjectsTab {...props} />
      <ProvinceBuildingsTab {...props} />
      <ProvinceValuesGrid province={props.province} lang={props.lang} />
    </div>
  );
}
