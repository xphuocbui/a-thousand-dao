/**
 * Selected item inspector pane pairing `ItemCardView`, side-by-side `FocusComparison`
 * against the currently equipped piece in the same slot, and live item action verbs.
 */

import { useEffect, useMemo, useState } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import {
  FocusComparison,
  IllustratedFrame,
  ItemCardView,
  PILL_BADGE_STYLE,
  humanizeSlug,
  rarityLabel,
  resolveItemIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  buildItemComparisonRows,
  canDiscardBoundArtifact,
  canPawnInventoryItem,
  classifySpecialInventoryItemHint,
  isArtifactItem,
  isCombatSlottableTalisman,
  isManualItem,
  isUsableInventoryItem,
} from "./inventory_helpers.js";
import { resolveTreasureUseSpec } from "./inventory_logic.js";

export { resolveTreasureUseSpec };

export type InventoryActionKind =
  | "equip"
  | "equip_extra"
  | "unequip"
  | "use"
  | "learn_manual"
  | "slot_talisman"
  | "unslot_talisman"
  | "pawn"
  | "discard_bound";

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

/** Framed warm-parchment item detail and slot-comparison inspector. */
export function InventoryDetailPane({
  item,
  ownedElements,
  isSlottedTalisman = false,
  equippedComparison,
  lang,
  busy,
  canPawn,
  onAction,
  onClose,
}: InventoryDetailPaneProps) {
  const [confirmDiscardId, setConfirmDiscardId] = useState<string | null>(null);
  const [useTargetId, setUseTargetId] = useState<string>("");
  const spec = useMemo(
    () => resolveTreasureUseSpec(item, useTargetId, ownedElements),
    [item, ownedElements, useTargetId],
  );
  useEffect(() => {
    setConfirmDiscardId(null);
    setUseTargetId(spec.effectiveTarget ?? "");
  }, [item.id, ownedElements, spec.useTargetKind]);
  const iconUrl = resolveItemIcon(item.template_id ?? item.id, item.kind, item.element, item.rarity);
  const manual = isManualItem(item);
  const combatTalisman = isCombatSlottableTalisman(item);
  const specialHint = classifySpecialInventoryItemHint(item);
  const equippable = isArtifactItem(item) || item.equipped;
  const usable = isUsableInventoryItem(item);
  const canDiscard = canDiscardBoundArtifact(item);
  const pawnAllowed = canPawn && canPawnInventoryItem(item);

  return (
    <IllustratedFrame
      compact
      title={item.name}
      subtitle={`${rarityLabel(item.rarity, lang)} · ${humanizeSlug(item.kind)} · G${item.grade}`}
      iconUrl={iconUrl}
      realmTone={Math.min(4, Math.max(0, item.rarity))}
      testId="inventory-detail-pane"
      headerAction={
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          onClick={onClose}
          style={{ fontSize: "var(--ttd-text-xs)" }}
        >
          {uiText(lang, "Close", "Đóng")}
        </button>
      }
    >
      <ItemCardView
        item={item}
        lang={lang}
        testId={`inventory-detail-card-${item.id}`}
        actions={
          <div style={{ display: "flex", flexWrap: "wrap", gap: 6, width: "100%" }}>
            {item.equipped ? (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy}
                onClick={() => onAction(item, "unequip")}
              >
                {uiText(lang, "Unequip", "Tháo xuống")}
              </button>
            ) : equippable ? (
              <>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busy}
                  onClick={() => onAction(item, "equip")}
                >
                  {uiText(lang, "Equip", "Trang bị")}
                </button>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busy}
                  data-testid={`btn-equip-extra-${item.id}`}
                  onClick={() => onAction(item, "equip_extra")}
                >
                  {uiText(lang, "Equip in Extra Slot", "Đeo ô phụ")}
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
                  <span
                    style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-jade)", color: "var(--ttd-jade)" }}
                    data-testid="notice-deepen-weakest-root"
                  >
                    {uiText(
                      lang,
                      "Deepens weakest spirit root (+8 purity)",
                      "Tăng tinh thuần linh căn yếu nhất (+8)",
                      "淬炼最弱灵根纯度（+8）",
                    )}
                  </span>
                )}
                {spec.useTargetKind === "element" && !spec.deepensWeakestRoot && (
                  <select
                    className="ttd-input"
                    style={{ flex: "none", width: 140 }}
                    value={spec.effectiveTarget ?? ""}
                    disabled={spec.allowedElements.length === 0}
                    aria-label={uiText(lang, "Target element", "Ngũ hành đích")}
                    data-testid="select-use-target-element"
                    onChange={(ev) => setUseTargetId(ev.currentTarget.value)}
                  >
                    {spec.allowedElements.length === 0 ? (
                      <option value="">{uiText(lang, "No eligible spirit root", "Không có linh căn phù hợp", "无适用灵根")}</option>
                    ) : (
                      spec.allowedElements.map((el) => (
                        <option key={el.id} value={el.id}>
                          {uiText(lang, el.en, el.vi, el.zh)}
                        </option>
                      ))
                    )}
                  </select>
                )}
                {spec.useTargetKind === "way" && spec.attunedWayId !== null && (
                  <span
                    style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-jade)", color: "var(--ttd-jade)" }}
                    data-testid="badge-attuned-way"
                  >
                    {uiText(
                      lang,
                      `Attuned Way: ${humanizeSlug(spec.attunedWayId)}`,
                      `Đạo ấn định: ${humanizeSlug(spec.attunedWayId)}`,
                      `已绑定大道：${humanizeSlug(spec.attunedWayId)}`,
                    )}
                  </span>
                )}
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busy || spec.useDisabled}
                  data-testid={`btn-use-detail-${item.id}`}
                  onClick={() => onAction(item, "use", spec.effectiveTarget)}
                >
                  {uiText(lang, "Use", "Sử dụng")}
                </button>
              </>
            )}
            {manual && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy}
                data-testid={`btn-learn-manual-${item.id}`}
                onClick={() => onAction(item, "learn_manual")}
              >
                {uiText(lang, "Learn Manual", "Lĩnh ngộ")}
              </button>
            )}
            {combatTalisman && !isSlottedTalisman && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy}
                data-testid={`btn-slot-talisman-${item.id}`}
                onClick={() => onAction(item, "slot_talisman")}
              >
                {uiText(lang, "Slot Talisman", "Cài phù")}
              </button>
            )}
            {combatTalisman && isSlottedTalisman && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy}
                data-testid={`btn-unslot-talisman-${item.id}`}
                onClick={() => onAction(item, "unslot_talisman")}
              >
                {uiText(lang, "Unslot Talisman", "Tháo phù", "卸下符箓")}
              </button>
            )}
            {!item.equipped && !item.bound && (
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || !pawnAllowed}
                title={
                  item.reserved || item.consigned
                    ? uiText(lang, "Reserved or consigned items cannot be pawned.", "Vật phẩm đang ký gửi hoặc phong ấn không thể cầm.", "已预留或寄售的物品无法典当。")
                    : !canPawn
                      ? uiText(lang, "Travel to a place with a market to pawn items.", "Hãy tới địa điểm có phường thị để cầm đồ.")
                      : undefined
                }
                data-testid={`btn-pawn-${item.id}`}
                onClick={() => onAction(item, "pawn")}
              >
                {uiText(lang, "Pawn", "Cầm đồ")}
              </button>
            )}
            {canDiscard && (
              confirmDiscardId === item.id ? (
                <>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busy}
                    data-testid={`btn-confirm-discard-${item.id}`}
                    onClick={() => {
                      setConfirmDiscardId(null);
                      onAction(item, "discard_bound");
                    }}
                  >
                    {uiText(lang, "Confirm Destroy", "Xác nhận phá hủy")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy}
                    onClick={() => setConfirmDiscardId(null)}
                  >
                    {uiText(lang, "Cancel", "Hủy")}
                  </button>
                </>
              ) : (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busy}
                  data-testid={`btn-discard-bound-${item.id}`}
                  onClick={() => setConfirmDiscardId(item.id)}
                >
                  {uiText(lang, "Destroy Bound Artifact", "Phá hủy pháp bảo bản mệnh")}
                </button>
              )
            )}
          </div>
        }
      />

      {equippedComparison !== null && (
        <FocusComparison
          title={uiText(lang, "Compare vs Equipped", "So Sánh Trang Bị")}
          lang={lang}
          testId="inventory-focus-comparison"
          left={{
            id: equippedComparison.id,
            title: equippedComparison.name,
            subtitle: `${uiText(lang, "Equipped", "Đang mặc")} · G${equippedComparison.grade}`,
            badge: rarityLabel(equippedComparison.rarity, lang),
            iconUrl: resolveItemIcon(
              equippedComparison.template_id ?? equippedComparison.id,
              equippedComparison.kind,
              equippedComparison.element,
              equippedComparison.rarity,
            ),
          }}
          right={{
            id: item.id,
            title: item.name,
            subtitle: `${uiText(lang, "Selected", "Đang chọn")} · G${item.grade}`,
            badge: rarityLabel(item.rarity, lang),
            iconUrl,
          }}
          metrics={buildItemComparisonRows(equippedComparison, item, lang)}
        />
      )}
    </IllustratedFrame>
  );
}
