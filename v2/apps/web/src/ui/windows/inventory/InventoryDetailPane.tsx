/**
 * v1-faithful BG3-hero `SELECTED` item inspector pane for the Inventory right column.
 *
 * Matches `item_card_view.gd` order without double-nested `IllustratedFrame` chrome:
 * `SELECTED` inset header + filigree -> dark rarity-tinted hero w/ `72x72` right icon
 * -> wrapped action verbs -> metadata/stats body -> `Compare vs Equipped` -> footer bar.
 */

import { useEffect, useMemo, useState, type CSSProperties } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import {
  FocusComparison, PILL_BADGE_STYLE, SpiritStoneAmount, humanizeSlug,
  isDocumentColorblind, rarityLabel, resolveElementIcon, resolveItemIcon,
  uiText, type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  buildItemComparisonRows, canDiscardBoundArtifact, canPawnInventoryItem,
  classifySpecialInventoryItemHint, describeDefaultItemEffect, formatItemKindLabel, isArtifactItem, isCombatSlottableTalisman,
  isManualItem, isUsableInventoryItem, localizeEquippedSlot, resolveInventoryIconKey, woodRarityBorderVar,
} from "./inventory_helpers.js";
import { resolveInventoryEquippedAction, resolveTreasureUseSpec } from "./inventory_logic.js";

export { resolveTreasureUseSpec };

export type InventoryActionKind =
  | "equip" | "equip_extra" | "unequip" | "use" | "learn_manual"
  | "slot_talisman" | "unslot_talisman" | "pawn" | "discard_bound";

export interface InventoryDetailPaneProps {
  readonly item: ItemCardDto;
  readonly ownedElements?: readonly string[];
  readonly isSlottedTalisman?: boolean;
  readonly equippedComparison: ItemCardDto | null;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly canPawn: boolean;
  readonly onAction: (item: ItemCardDto, action: InventoryActionKind, targetId?: string | null) => void;
  readonly onClose: () => void;
}

const HERO_PILL_STYLE: CSSProperties = {
  display: "inline-flex", alignItems: "center", padding: "1px 6px", borderRadius: 2,
  border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-recess)",
  color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 700,
  letterSpacing: "0.03em", textTransform: "uppercase",
};

const FOOTER_BAR_STYLE: CSSProperties = {
  display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8,
  padding: "6px 10px", backgroundColor: "var(--ttd-parchment-recess)",
  borderTop: "1px solid var(--ttd-brass-dim)", fontSize: "var(--ttd-text-compact)",
  color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums",
};

const META_ROW_STYLE: CSSProperties = {
  display: "flex", alignItems: "baseline", gap: 6,
  fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)",
};

/** v1 BG3-style dark hero item inspector rendered inside the Inventory right column. */
export function InventoryDetailPane({
  item, ownedElements, isSlottedTalisman = false, equippedComparison,
  lang, busy, canPawn, onAction, onClose,
}: InventoryDetailPaneProps) {
  const useCb = isDocumentColorblind();
  const [confirmDiscardId, setConfirmDiscardId] = useState<string | null>(null);
  const [useTargetId, setUseTargetId] = useState<string>("");
  const spec = useMemo(() => resolveTreasureUseSpec(item, useTargetId, ownedElements), [item, ownedElements, useTargetId]);
  useEffect(() => {
    setConfirmDiscardId(null);
    setUseTargetId(spec.effectiveTarget ?? "");
  }, [item.id, ownedElements, spec.useTargetKind]);

  const iconUrl = resolveItemIcon(resolveInventoryIconKey(item), item.kind, item.element, item.rarity);
  const rarityBorder = woodRarityBorderVar(item.rarity);
  const manual = isManualItem(item);
  const combatTalisman = isCombatSlottableTalisman(item);
  const specialHint = classifySpecialInventoryItemHint(item);
  const isLost = item.lost === true;
  const equippedAction = resolveInventoryEquippedAction(item);
  const equippable = !isLost && (isArtifactItem(item) || item.equipped);
  const usable = !isLost && isUsableInventoryItem(item);
  const canDiscard = canDiscardBoundArtifact(item);
  const pawnAllowed = canPawn && canPawnInventoryItem(item);
  const hasCharges = typeof item.charges === "number" && typeof item.max_charges === "number" && item.max_charges > 0;
  const heroBg = `color-mix(in srgb, var(--ttd-lacquer-header) 87%, ${rarityBorder})`;
  const kindLabel = formatItemKindLabel(item.kind, lang);
  const equippedSlotLabel = localizeEquippedSlot(item.equipped_slot, lang);
  const isManualSlotDup = (item.equipped_slot ?? "").trim().toLowerCase() === "manual" && manual;
  const showFooterSlot =
    equippedSlotLabel !== null &&
    !isManualSlotDup &&
    equippedSlotLabel.trim().toLowerCase() !== kindLabel.trim().toLowerCase();
  const fallbackEffectLine = item.stat_labels.length === 0 ? describeDefaultItemEffect(item, lang) : null;
  const showControlBadge = item.equipped && isArtifactItem(item);
  const extraFields = item as ItemCardDto & {
    readonly known?: boolean;
    readonly description?: string;
    readonly layers?: number;
    readonly granted_arts?: readonly string[];
  };
  const manualAlreadyKnown = item.equipped || extraFields.known === true;
  const showAppraised =
    typeof item.appraised_lt === "number" && item.appraised_lt !== item.value_lt;

  return (
    <section
      className="ttd-v1-inset"
      data-testid="inventory-detail-pane"
      style={{ display: "flex", flexDirection: "column", overflow: "hidden" }}
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 8, padding: "8px 10px" }}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
          <span
            style={{
              display: "inline-flex", alignItems: "center", gap: 6,
              fontSize: "var(--ttd-text-compact)", fontWeight: 700,
              textTransform: "uppercase", letterSpacing: "0.04em", color: "var(--ttd-ink-dark)",
            }}
          >
            <img src="/assets/icons/ui/badge_star_dao.png" alt="" aria-hidden="true" width={18} height={18} style={{ objectFit: "contain" }} />
            {uiText(lang, "Selected", "Đang chọn", "已选")}
          </span>
          <button
            type="button"
            className="ttd-wood-btn"
            onClick={onClose}
            aria-label={uiText(lang, "Close selected item", "Đóng chi tiết vật phẩm", "关闭已选物品")}
            style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
          >
            {uiText(lang, "Close", "Đóng", "关闭")}
          </button>
        </div>

        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />

        <div
          data-testid={`inventory-detail-card-${item.id}`}
          style={{
            display: "flex", alignItems: "flex-start", justifyContent: "space-between",
            gap: 10, padding: 10, borderRadius: 2, border: `2px solid ${rarityBorder}`,
            backgroundColor: heroBg, color: "var(--ttd-gold-tab)",
          }}
        >
          <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
            <h3
              style={{
                margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)",
                fontWeight: 700, lineHeight: 1.15, wordBreak: "break-word",
                color: `color-mix(in srgb, ${rarityBorder} 55%, var(--ttd-gold-tab))`,
              }}
            >
              {item.name}
            </h3>
            <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-text)" }}>
              {rarityLabel(item.rarity, lang)} · {kindLabel} · {uiText(lang, `Grade ${item.grade}`, `Bậc ${item.grade}`, `${item.grade}品`)}
              {item.qty > 1 ? ` · ×${Math.round(item.qty)}` : ""}
            </div>
            <div style={{ display: "flex", flexWrap: "wrap", gap: 4, paddingTop: 2 }}>
              {item.equipped && (
                <span style={{ ...HERO_PILL_STYLE, borderColor: "var(--ttd-brass-bright)" }}>
                  {uiText(lang, "Equipped", "Đang mặc", "已装备")}
                </span>
              )}
              {item.bound && (
                <span style={{ ...HERO_PILL_STYLE, borderColor: "var(--ttd-amber-wood)" }}>
                  {uiText(lang, "Bound", "Bản mệnh", "已绑定")}
                </span>
              )}
              {item.is_natal && (
                <span style={{ ...HERO_PILL_STYLE, borderColor: "var(--ttd-gold-underline)" }}>
                  {uiText(lang, "Natal", "Bổn mạng", "本命")}
                </span>
              )}
              {showControlBadge && (
                <span
                  data-testid="inventory-detail-control-badge"
                  style={{ ...HERO_PILL_STYLE, borderColor: item.controlled ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }}
                >
                  {item.controlled ? uiText(lang, "Controlled", "Khống chế", "已掌控") : uiText(lang, "Uncontrolled", "Chưa thuần", "未掌控")}
                </span>
              )}
              {item.overflow && (
                <span style={{ ...HERO_PILL_STYLE, borderColor: "var(--ttd-cinnabar-light)" }}>
                  {uiText(lang, "Overflow", "Vượt tải", "超载")}
                </span>
              )}
            </div>
          </div>

          <div
            style={{
              position: "relative", width: 72, height: 72, flexShrink: 0, borderRadius: 2,
              border: `1.5px solid ${rarityBorder}`, backgroundColor: "var(--ttd-recess)",
              display: "inline-flex", alignItems: "center", justifyContent: "center", overflow: "hidden",
            }}
          >
            <img src={iconUrl} alt={item.name} width={64} height={64} style={{ width: 64, height: 64, objectFit: "contain", display: "block" }} />
            {item.element !== null && (
              <img
                src={resolveElementIcon(item.element, useCb)}
                alt="" aria-hidden="true" width={18} height={18}
                style={{ position: "absolute", right: 2, bottom: 2, objectFit: "contain" }}
              />
            )}
          </div>
        </div>

        <div style={{ display: "flex", flexWrap: "wrap", gap: 6, width: "100%" }}>
          {item.equipped ? (
            equippedAction === "unslot_talisman" ? (
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-unslot-talisman-${item.id}`} onClick={() => onAction(item, "unslot_talisman")}>
                {uiText(lang, "Unslot", "Tháo phù", "卸下符箓")}
              </button>
            ) : equippedAction === "manage_manual" ? (
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-manage-manual-${item.id}`} onClick={() => onAction(item, "unequip")}>
                {uiText(lang, "Manage", "Quản lý", "管理")}
              </button>
            ) : (
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => onAction(item, "unequip")}>
                {uiText(lang, "Unequip", "Tháo xuống", "卸下")}
              </button>
            )
          ) : equippable ? (
            <>
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} onClick={() => onAction(item, "equip")}>
                {uiText(lang, "Equip", "Trang bị", "装备")}
              </button>
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-equip-extra-${item.id}`} onClick={() => onAction(item, "equip_extra")}>
                {uiText(lang, "Equip in Extra Slot", "Đeo ô phụ", "装备副槽")}
              </button>
            </>
          ) : null}

          {specialHint !== null && (
            <span
              style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-parchment-border)", color: "var(--ttd-ink-muted)" }}
              data-testid={specialHint === "keepsake" ? "notice-retired-relic" : `notice-special-hint-${specialHint}`}
            >
              {specialHint === "breakthrough"
                ? uiText(lang, "Use in Tribulation", "Dùng tại Độ Kiếp", "请于天劫台使用")
                : specialHint === "respec"
                  ? uiText(lang, "Use in Đạo Đồ", "Dùng tại Đạo Đồ", "请于道图洗点使用")
                  : uiText(lang, "Keepsake (retired legacy relic)", "Kỷ vật lưu niệm (di bảo cũ)", "旧版遗宝（仅供收藏）")}
            </span>
          )}

          {usable && (
            <>
              {spec.useTargetKind === "element" && spec.deepensWeakestRoot && (
                <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-jade)", color: "var(--ttd-jade)" }} data-testid="notice-deepen-weakest-root">
                  {uiText(lang, "Deepens weakest spirit root (+8 purity)", "Tăng tinh thuần linh căn yếu nhất (+8)", "淬炼最弱灵根纯度（+8）")}
                </span>
              )}
              {spec.useTargetKind === "element" && !spec.deepensWeakestRoot && (
                <select
                  className="ttd-input"
                  style={{ flex: "none", width: 140 }}
                  value={spec.effectiveTarget ?? ""}
                  disabled={spec.allowedElements.length === 0}
                  aria-label={uiText(lang, "Target element", "Ngũ hành đích", "目标五行")}
                  data-testid="select-use-target-element"
                  onChange={(ev) => setUseTargetId(ev.currentTarget.value)}
                >
                  {spec.allowedElements.length === 0 ? (
                    <option value="">{uiText(lang, "No eligible spirit root", "Không có linh căn phù hợp", "无适用灵根")}</option>
                  ) : (
                    spec.allowedElements.map((el) => (
                      <option key={el.id} value={el.id}>{uiText(lang, el.en, el.vi, el.zh)}</option>
                    ))
                  )}
                </select>
              )}
              {spec.useTargetKind === "way" && spec.attunedWayId !== null && (
                <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-jade)", color: "var(--ttd-jade)" }} data-testid="badge-attuned-way">
                  {uiText(lang, `Attuned Way: ${humanizeSlug(spec.attunedWayId)}`, `Đạo ấn định: ${humanizeSlug(spec.attunedWayId)}`, `已绑定大道：${humanizeSlug(spec.attunedWayId)}`)}
                </span>
              )}
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || spec.useDisabled} data-testid={`btn-use-detail-${item.id}`} onClick={() => onAction(item, "use", spec.effectiveTarget)}>
                {uiText(lang, "Use", "Sử dụng", "使用")}
              </button>
            </>
          )}

          {manual && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={busy || isLost || manualAlreadyKnown}
              data-testid={`btn-learn-manual-${item.id}`}
              onClick={() => onAction(item, "learn_manual")}
            >
              {manualAlreadyKnown
                ? uiText(lang, "Already Known / Equipped", "Đã lĩnh ngộ / Đang dùng", "已领悟 / 已装备")
                : uiText(lang, "Learn Manual", "Lĩnh ngộ", "领悟")}
            </button>
          )}
          {combatTalisman && !isSlottedTalisman && (
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || isLost} data-testid={`btn-slot-talisman-${item.id}`} onClick={() => onAction(item, "slot_talisman")}>
              {uiText(lang, "Slot Talisman", "Cài phù", "装载符箓")}
            </button>
          )}
          {combatTalisman && isSlottedTalisman && equippedAction !== "unslot_talisman" && (
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-unslot-talisman-${item.id}`} onClick={() => onAction(item, "unslot_talisman")}>
              {uiText(lang, "Unslot Talisman", "Tháo phù", "卸下符箓")}
            </button>
          )}
          {!item.equipped && !item.bound && (
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={busy || !pawnAllowed}
              title={
                item.lost || item.planted || item.reserved || item.consigned
                  ? uiText(lang, "Lost, planted, reserved, or consigned items cannot be pawned.", "Vật phẩm thất lạc, đang trồng, ký gửi hoặc phong ấn không thể cầm.", "遗失、已种、已预留或寄售的物品无法典当。")
                  : !canPawn ? uiText(lang, "Travel to a place with a market to pawn items.", "Hãy tới địa điểm có phường thị để cầm đồ.", "前往有坊市之地典当物品。") : undefined
              }
              data-testid={`btn-pawn-${item.id}`}
              onClick={() => onAction(item, "pawn")}
            >
              {uiText(lang, "Pawn", "Cầm đồ", "典当")}
            </button>
          )}
          {canDiscard && (
            confirmDiscardId === item.id ? (
              <>
                <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy} data-testid={`btn-confirm-discard-${item.id}`} onClick={() => { setConfirmDiscardId(null); onAction(item, "discard_bound"); }}>
                  {uiText(lang, "Confirm Destroy", "Xác nhận phá hủy", "确认销毁")}
                </button>
                <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} onClick={() => setConfirmDiscardId(null)}>
                  {uiText(lang, "Cancel", "Hủy", "取消")}
                </button>
              </>
            ) : (
              <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-discard-bound-${item.id}`} onClick={() => setConfirmDiscardId(item.id)}>
                {uiText(lang, "Destroy Bound Artifact", "Phá hủy pháp bảo bản mệnh", "销毁本命法宝")}
              </button>
            )
          )}
        </div>

        <div style={{ display: "flex", flexDirection: "column", gap: 4, paddingTop: 6, borderTop: "1px solid var(--ttd-parchment-border)" }}>
          {typeof extraFields.description === "string" && extraFields.description.trim().length > 0 && (
            <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", lineHeight: 1.4, color: "var(--ttd-ink-dark)", fontStyle: "italic" }}>
              {extraFields.description.trim()}
            </p>
          )}
          {item.tier !== null && item.tier !== undefined && (
            <div style={META_ROW_STYLE}>
              <span>{uiText(lang, `Tier ${item.tier}`, `Bậc ${item.tier}`, `${item.tier}阶`)}</span>
            </div>
          )}
          <div style={META_ROW_STYLE}>
            <strong style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Kind:", "Loại:", "类别：")}</strong>
            <span>{kindLabel}</span>
          </div>
          {typeof extraFields.layers === "number" && extraFields.layers > 0 && (
            <div style={META_ROW_STYLE}>
              <strong style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Layers:", "Tầng:", "层数：")}</strong>
              <span>{extraFields.layers}</span>
            </div>
          )}
          {Array.isArray(extraFields.granted_arts) && extraFields.granted_arts.length > 0 && (
            <div style={META_ROW_STYLE}>
              <strong style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Granted Arts:", "Pháp thuật:", "附带术法：")}</strong>
              <span>{extraFields.granted_arts.map((a) => humanizeSlug(a)).join(", ")}</span>
            </div>
          )}
          {item.element !== null && (
            <div style={{ ...META_ROW_STYLE, alignItems: "center" }}>
              <strong style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Element:", "Ngũ hành:", "五行：")}</strong>
              <img src={resolveElementIcon(item.element, useCb)} alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
              <span>{humanizeSlug(item.element)}</span>
            </div>
          )}
          {hasCharges && (
            <div style={META_ROW_STYLE}>
              <strong style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Charges:", "Lượt dùng:", "充能：")}</strong>
              <span>{item.charges} / {item.max_charges}</span>
            </div>
          )}
          {showAppraised && (
            <div style={META_ROW_STYLE}>
              <strong style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Appraised:", "Định giá:", "估价：")}</strong>
              <SpiritStoneAmount amount={item.appraised_lt!} size={14} mode="icon" />
            </div>
          )}
          {(item.stat_labels.length > 0 || fallbackEffectLine !== null) && (
            <div
              className="ttd-v1-ground"
              style={{
                display: "flex", flexDirection: "column", gap: 3, marginTop: 4, padding: "6px 8px",
                border: "1px solid var(--ttd-parchment-border)", borderRadius: 2, fontSize: "var(--ttd-text-compact)",
              }}
            >
              <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, textTransform: "uppercase", color: "var(--ttd-ink-gilt)" }}>
                {uiText(lang, "Effects & Properties", "Thuộc tính & Hiệu ứng", "词条与效果")}
              </span>
              {item.stat_labels.length > 0 ? (
                item.stat_labels.map((label, idx) => (
                  <div key={`${item.id}-stat-${idx}`} style={{ color: "var(--ttd-ink-dark)" }}>{label}</div>
                ))
              ) : (
                <div style={{ color: "var(--ttd-ink-dark)" }}>{fallbackEffectLine}</div>
              )}
            </div>
          )}
        </div>

        {equippedComparison !== null && (
          <FocusComparison
            title={uiText(lang, "Compare vs Equipped", "So Sánh Trang Bị", "与已装备对比")}
            lang={lang}
            testId="inventory-focus-comparison"
            left={{
              id: equippedComparison.id, title: equippedComparison.name,
              subtitle: `${uiText(lang, "Equipped", "Đang mặc", "已装备")} · G${equippedComparison.grade}`,
              badge: rarityLabel(equippedComparison.rarity, lang),
              iconUrl: resolveItemIcon(resolveInventoryIconKey(equippedComparison), equippedComparison.kind, equippedComparison.element, equippedComparison.rarity),
            }}
            right={{
              id: item.id, title: item.name,
              subtitle: `${uiText(lang, "Selected", "Đang chọn", "已选")} · G${item.grade}`,
              badge: rarityLabel(item.rarity, lang), iconUrl,
            }}
            metrics={buildItemComparisonRows(equippedComparison, item, lang)}
          />
        )}
      </div>

      <footer style={FOOTER_BAR_STYLE}>
        <span style={{ color: "var(--ttd-ink-muted)" }}>
          {kindLabel}{showFooterSlot ? ` · ${equippedSlotLabel}` : ""}
        </span>
        <SpiritStoneAmount
          amount={item.value_lt}
          size={14}
          mode="icon"
          style={{ fontWeight: 700, color: "var(--ttd-ink-dark)" }}
        />
      </footer>
    </section>
  );
}
