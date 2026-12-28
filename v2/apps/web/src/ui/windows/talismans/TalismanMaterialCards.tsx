/**
 * Manual Material & Catalyst Picker, `PouchSnapshotCard`, and collapsible
 * `SourcingHintsCard` for Talisman Desk Draw tab (`talismans/`, audit #31, #32).
 */

import { useMemo, useState } from "react";
import type { ItemCardDto, TalismanItemDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatNum,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { formatTalismanElementLabel } from "./talisman_helpers.js";
import { buildPouchSnapshot, filterEligibleTalismanMaterials } from "./talisman_preview_logic.js";

export interface TalismanMaterialCardsProps {
  readonly inventoryItems: readonly ItemCardDto[];
  readonly ownedTalismans: readonly TalismanItemDto[];
  readonly requiredElement: string;
  readonly requiredMatValueLt: number;
  readonly minMatRarity: number;
  readonly ownedQualifyingMatLt: number;
  readonly manualCounts: Readonly<Record<string, number>>;
  readonly onChangeManualCounts: (next: Readonly<Record<string, number>>) => void;
  readonly manualCatalystId: string;
  readonly onChangeCatalystId: (id: string) => void;
  readonly lang: UiLang;
}

/** Renders Material & Catalyst Picker (`Smart Default` vs `Pick Manually`), Pouch Snapshot & Sourcing Hints. */
export function TalismanMaterialCards({
  inventoryItems,
  ownedTalismans,
  requiredElement,
  requiredMatValueLt,
  minMatRarity,
  ownedQualifyingMatLt,
  manualCounts,
  onChangeManualCounts,
  manualCatalystId,
  onChangeCatalystId,
  lang,
}: TalismanMaterialCardsProps) {
  const [manualOpen, setManualOpen] = useState(false);
  const [hintsOpen, setHintsOpen] = useState(false);

  const eligibleMats = useMemo(() => filterEligibleTalismanMaterials(inventoryItems), [inventoryItems]);
  const pouch = useMemo(() => buildPouchSnapshot(ownedTalismans, ownedQualifyingMatLt), [ownedTalismans, ownedQualifyingMatLt]);

  const manualPickedEntries = useMemo(() => {
    const rows: Array<{ readonly item: ItemCardDto; readonly qty: number; readonly val: number }> = [];
    for (const it of eligibleMats) {
      const q = Math.max(0, Math.min(Math.floor(it.qty || 1), manualCounts[it.id] ?? 0));
      if (q > 0) rows.push({ item: it, qty: q, val: Math.round((it.value_lt || 0) * q) });
    }
    return rows;
  }, [eligibleMats, manualCounts]);

  const manualTotalValue = manualPickedEntries.reduce((acc, r) => acc + r.val, 0);
  const usingManual = manualPickedEntries.length > 0 || manualCatalystId.length > 0;
  const activeStructValue = usingManual ? manualTotalValue : ownedQualifyingMatLt;
  const meetsStruct = activeStructValue >= requiredMatValueLt;

  const stepMat = (id: string, maxQty: number, delta: number): void => {
    const cur = manualCounts[id] ?? 0;
    const next = Math.max(0, Math.min(maxQty, cur + delta));
    const copy = { ...manualCounts };
    if (next <= 0) delete copy[id];
    else copy[id] = next;
    onChangeManualCounts(copy);
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
      {/* Material & Catalyst Picker Card */}
      <section style={{ ...PANEL_SECTION_STYLE, minWidth: 0 }} data-testid="talisman-materials-card">
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
          <h4 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, "Materials & Catalyst", "Giấy Phù & Chu Sa", "符纸与朱砂")} ({usingManual ? uiText(lang, "Manual", "Tự chọn", "手动") : uiText(lang, "Smart Default", "Mặc định", "智能默认")})
          </h4>
          <div style={FILTER_ROW_STYLE}>
            <button
              type="button"
              className={`ttd-wood-btn ${manualOpen ? "ttd-v1-tab-active" : ""}`}
              data-testid="btn-talisman-manual-picker-toggle"
              onClick={() => setManualOpen((o) => !o)}
            >
              {manualOpen ? uiText(lang, "Hide Picker", "Ẩn chọn", "收起") : uiText(lang, "Pick Manually", "Chọn Thủ Công", "手动挑选")}
            </button>
            {usingManual && (
              <button
                type="button"
                className="ttd-wood-btn"
                data-testid="btn-talisman-reset-smart-default"
                onClick={() => {
                  onChangeManualCounts({});
                  onChangeCatalystId("");
                }}
              >
                {uiText(lang, "Smart Default", "Mặc định", "智能默认")}
              </button>
            )}
          </div>
        </div>
        <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

        <div style={{ fontSize: "var(--ttd-text-xs)", display: "flex", flexWrap: "wrap", gap: 8, alignItems: "center", justifyContent: "space-between", whiteSpace: "normal", overflowWrap: "break-word" }}>
          <span style={{ color: meetsStruct ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)", fontWeight: 600 }} data-testid="talisman-structural-value-readout">
            {uiText(lang, "Structural Value", "Giá trị cấu trúc", "结构估值")}: {formatNum(activeStructValue, 0)} / {requiredMatValueLt} LT (R{minMatRarity}+)
          </span>
          {manualCatalystId.length > 0 && (
            <span style={PILL_BADGE_STYLE}>
              {uiText(lang, "Catalyst Selected", "Đã chọn xúc tác", "已选引物")}
            </span>
          )}
        </div>

        {manualPickedEntries.length > 0 && (
          <div style={{ display: "flex", flexWrap: "wrap", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
            {manualPickedEntries.map((r) => (
              <span key={r.item.id} style={PILL_BADGE_STYLE}>
                {r.item.name} ×{r.qty} ({r.val} LT)
              </span>
            ))}
          </div>
        )}

        {manualOpen && (
          <div
            data-testid="talisman-manual-picker-drawer"
            style={{
              display: "flex",
              flexDirection: "column",
              gap: 4,
              maxHeight: 185,
              overflowY: "auto",
              padding: 6,
              borderRadius: 2,
              border: "1px solid var(--ttd-parchment-border)",
              backgroundColor: "var(--ttd-parchment-base)",
            }}
          >
            {eligibleMats.length === 0 ? (
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {uiText(lang, "No eligible crafting materials in bag.", "Không có nguyên liệu chế phù khả dụng.", "行囊中暂无可用制符材料。")}
              </span>
            ) : (
              eligibleMats.slice(0, 30).map((m) => {
                const maxQ = Math.max(1, Math.floor(m.qty || 1));
                const curQ = manualCounts[m.id] ?? 0;
                const isCat = manualCatalystId === m.id;
                const matchesReq = requiredElement.trim().length === 0 || (m.element ?? "").toLowerCase() === requiredElement.toLowerCase();
                return (
                  <div
                    key={m.id}
                    data-testid={`talisman-manual-mat-${m.id}`}
                    style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, fontSize: "var(--ttd-text-xs)", flexWrap: "wrap" }}
                  >
                    <span style={{ color: "var(--ttd-ink-dark)", flex: 1, minWidth: 120 }}>
                      <strong>{m.name}</strong> (R{Math.max(1, m.rarity || 1)} · {Math.round(m.value_lt)} LT · own {maxQ})
                    </span>
                    <div style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
                      <button type="button" className="ttd-wood-btn" style={{ minWidth: 22, padding: "1px 5px" }} disabled={curQ <= 0} onClick={() => stepMat(m.id, maxQ, -1)}>-</button>
                      <span style={{ minWidth: 18, textAlign: "center", fontWeight: 700 }}>{curQ}</span>
                      <button type="button" className="ttd-wood-btn" style={{ minWidth: 22, padding: "1px 5px" }} disabled={curQ >= maxQ} onClick={() => stepMat(m.id, maxQ, 1)}>+</button>
                      {requiredElement.trim().length > 0 && (
                        <button
                          type="button"
                          className={`ttd-wood-btn ${isCat ? "ttd-v1-tab-active" : ""}`}
                          disabled={!matchesReq}
                          data-testid={`btn-talisman-catalyst-${m.id}`}
                          onClick={() => onChangeCatalystId(isCat ? "" : m.id)}
                        >
                          {isCat ? uiText(lang, "Catalyst On", "Đã gắn", "引物已选") : uiText(lang, "Catalyst", "Xúc tác", "引物")}
                        </button>
                      )}
                    </div>
                  </div>
                );
              })
            )}
          </div>
        )}
      </section>

      {/* PouchSnapshotCard + Collapsible SourcingHintsCard */}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))", gap: 10 }}>
        <section style={PANEL_SECTION_STYLE} data-testid="talisman-pouch-snapshot-card">
          <h4 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, "Pouch Snapshot", "Tổng Quan Túi Phù", "符袋速览")}
          </h4>
          <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontSize: "var(--ttd-text-xs)" }}>
            <div><span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Stacks", "Loại phù", "符种")}: </span><strong>{pouch.stacks}</strong></div>
            <div><span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Charges", "Số lần", "总次数")}: </span><strong>{pouch.totalCharges}</strong></div>
            <div><span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Slotted", "Đang gắn", "已装配")}: </span><strong>{pouch.slottedCount}</strong></div>
            <div><span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Phù Bảo", "Phù Bảo", "符宝")}: </span><strong>{pouch.phuBaoCount}</strong></div>
          </div>
        </section>

        <section style={PANEL_SECTION_STYLE} data-testid="talisman-sourcing-hints-card">
          <button
            type="button"
            className="ttd-wood-btn"
            style={{ width: "100%", justifyContent: "space-between", display: "flex", alignItems: "center" }}
            data-testid="btn-talisman-sourcing-hints-toggle"
            onClick={() => setHintsOpen((o) => !o)}
          >
            <span>{uiText(lang, "Material Sourcing Hints", "Gợi Ý Tìm Nguyên Liệu", "材料来源提示")}</span>
            <span>{hintsOpen ? "-" : "+"}</span>
          </button>
          {hintsOpen && (
            <div style={{ display: "flex", flexDirection: "column", gap: 4, fontSize: "var(--ttd-text-xs)", maxHeight: 150, overflowY: "auto" }} data-testid="talisman-sourcing-hints-drawer">
              {eligibleMats.length === 0 ? (
                <span style={{ color: "var(--ttd-ink-muted)" }}>
                  {uiText(lang, "Visit Markets, Auction Houses, or harvest Spirit Field herbs to gather materials.", "Ghé Phường Thị, Đấu Giá hoặc thu hoạch Linh Điền để kiếm nguyên liệu.", "前往坊市、拍卖行或采收灵田获取制符材料。")}
                </span>
              ) : (
                eligibleMats.slice(0, 12).map((h) => (
                  <div key={h.id} style={{ display: "flex", justifyContent: "space-between", gap: 6, color: "var(--ttd-ink-dark)" }}>
                    <span>
                      <strong>{h.name}</strong> (R{Math.max(1, h.rarity || 1)} · {formatTalismanElementLabel(h.element ?? "", lang)})
                    </span>
                    <span style={{ color: "var(--ttd-ink-muted)" }}>
                      {Math.round(h.value_lt)} LT · own {Math.floor(h.qty)} · {uiText(lang, "Market / Loot", "Phường Thị / Chiến Lợi", "坊市/掉落")}
                    </span>
                  </div>
                ))
              )}
            </div>
          )}
        </section>
      </div>
    </div>
  );
}
