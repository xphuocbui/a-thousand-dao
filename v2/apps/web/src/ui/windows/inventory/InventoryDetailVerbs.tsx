/**
 * v1-faithful Inventory item verbs with Slot Chooser, Replace + Natal bond-break
 * warnings, Use/Hatch confirmations, Blueprint/Pattern learning, and Consigned/Reserved notices.
 */

import { useEffect, useMemo, useState, type CSSProperties } from "react";
import type { ItemCardDto } from "@ttd/bridge-types";
import { InlineSymbol, PILL_BADGE_STYLE, humanizeSlug, uiText, type UiLang } from "../../components/index.js";
import { formatNatalTenure, type ExtendedItemCardDto, type ItemNatalInfo } from "../../components/item_card_model.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  canDiscardBoundArtifact, canPawnInventoryItem, classifySpecialInventoryItemHint,
  isArtifactItem, isBeastEggItem, isBlueprintItem, isCombatSlottableTalisman,
  isInsectBroodItem, isManualItem, isTalismanItem, isTalismanPatternItem, isUsableInventoryItem,
} from "./inventory_helpers.js";
import { resolveInventoryEquippedAction, resolveTreasureUseSpec } from "./inventory_logic.js";
import {
  buildElementPreviewOptions, buildNatalBondBreakWarning, computeFittingSlotsForItem,
  type InventorySlotSummary, type SlotChooserOption,
} from "./inventory_slots.js";
import { InventoryVerbChoosers, type ArmedInventoryConfirm } from "./InventoryVerbChoosers.js";

export type InventoryActionKind =
  | "equip" | "equip_extra" | "unequip" | "use" | "learn_manual"
  | "slot_talisman" | "unslot_talisman" | "attune_natal" | "upgrade_temper"
  | "learn_blueprint" | "learn_talisman_pattern" | "hatch_beast" | "hatch_insect"
  | "open_workshop" | "pawn" | "discard_bound";

export interface InventoryBeastContext {
  readonly beastCount: number; readonly beastMax: number; readonly activeBeastFull: boolean;
  readonly colonyCount: number; readonly colonyMax: number; readonly hasCap17: boolean;
  readonly broodStartCount?: number;
}

export interface InventoryDetailVerbsProps {
  readonly item: ItemCardDto;
  readonly slotSummary?: InventorySlotSummary;
  readonly ownedElements?: readonly string[];
  readonly natalInfo?: ItemNatalInfo | null;
  readonly isSlottedTalisman?: boolean;
  readonly isPatternKnown?: boolean;
  readonly isBlueprintKnown?: boolean;
  readonly reservedSealing?: boolean;
  readonly beastContext?: InventoryBeastContext;
  readonly focusYieldPct?: number | null;
  readonly locked?: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly canPawn: boolean;
  readonly onAction: (item: ItemCardDto, action: InventoryActionKind, targetId?: string | null) => void;
}

const BANNER_STYLE: CSSProperties = {
  padding: "5px 8px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-text)",
  fontSize: "var(--ttd-text-compact)", lineHeight: 1.35,
};

/** Renders all v1 inventory verbs, choosers, confirmations, and consigned/reserved notices. */
export function InventoryDetailVerbs({
  item, slotSummary, ownedElements, natalInfo = null, isSlottedTalisman = false,
  isPatternKnown = false, isBlueprintKnown = false, reservedSealing = false,
  beastContext, focusYieldPct = null, locked = false, lang, busy, canPawn, onAction,
}: InventoryDetailVerbsProps) {
  const mutateBusy = busy || locked;
  const lowFocus = typeof focusYieldPct === "number" && Number.isFinite(focusYieldPct) && focusYieldPct < 50;
  const ext = item as ExtendedItemCardDto;
  const [chooser, setChooser] = useState<"none" | "slot" | "element">("none");
  const [armed, setArmed] = useState<ArmedInventoryConfirm | null>(null);
  const [useTargetId, setUseTargetId] = useState<string>("");

  const spec = useMemo(() => resolveTreasureUseSpec(item, useTargetId, ownedElements), [item, ownedElements, useTargetId]);

  useEffect(() => {
    setChooser("none");
    setArmed(null);
    setUseTargetId(spec.effectiveTarget ?? "");
  }, [item.id, ownedElements, spec.useTargetKind]);

  useEffect(() => {
    if (armed === null && chooser === "none") return undefined;
    const onEsc = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape") return;
      ev.stopPropagation();
      if (armed !== null) setArmed(null);
      else setChooser("none");
    };
    window.addEventListener("keydown", onEsc, true);
    return () => window.removeEventListener("keydown", onEsc, true);
  }, [armed, chooser]);

  const isConsigned = item.consigned === true;
  const isReservedLock = reservedSealing || ext.reserved_sealing === true || item.reserved === true;
  const isLost = item.lost === true;
  const isArtifact = isArtifactItem(item);
  const isBlueprint = isBlueprintItem(item);
  const isPattern = isTalismanPatternItem(item);
  const isManual = isManualItem(item) && !isBlueprint && !isPattern;
  const isTalisman = isTalismanItem(item);
  const isEgg = isBeastEggItem(item);
  const isBrood = isInsectBroodItem(item);
  const combatTalisman = isCombatSlottableTalisman(item);
  const specialHint = classifySpecialInventoryItemHint(item);
  const equippedAction = resolveInventoryEquippedAction(item);
  const equippable = !isLost && (isArtifact || item.equipped);
  const usable = !isLost && isUsableInventoryItem(item);
  const canDiscard = canDiscardBoundArtifact(item);
  const pawnAllowed = canPawn && canPawnInventoryItem(item);
  const manualAlreadyKnown = item.equipped || ext.known === true;
  const blueprintKnown = isBlueprintKnown || ext.known === true;
  const patternKnown = isPatternKnown || ext.known === true;

  const fittingSlots = useMemo(
    () => (slotSummary !== undefined ? computeFittingSlotsForItem(item, slotSummary, lang) : []),
    [item, lang, slotSummary],
  );
  const elementOptions = useMemo(
    () => buildElementPreviewOptions(item, spec.allowedElements, lang),
    [item, lang, spec.allowedElements],
  );

  const pawnReason =
    item.lost || item.planted || item.reserved || item.consigned
      ? uiText(lang, "Lost, planted, reserved, or consigned items cannot be pawned.", "Vật phẩm thất lạc, đang trồng, ký gửi hoặc phong ấn không thể cầm.", "遗失、已种、已预留或寄售的物品无法典当。")
      : !canPawn
        ? uiText(lang, "Travel to a place with a market to pawn items.", "Hãy tới địa điểm có phường thị để cầm đồ.", "前往有坊市之地典当物品。")
        : null;
  const pawnTipProps = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: `ui:inv:pawn:${item.id}`,
    inlineFallback: pawnReason !== null ? buildInlineTooltip(`ui:inv:pawn:${item.id}`, uiText(lang, "Pawn", "Cầm đồ", "典当"), pawnReason) : undefined,
    disabled: pawnReason === null,
    placement: "top-left",
  });

  const handlePickSlot = (opt: SlotChooserOption): void => {
    const act: InventoryActionKind = opt.slotKey === "extra" ? "equip_extra" : "equip";
    if (opt.occupiedBy !== null) {
      const msg = opt.displacesNatal
        ? buildNatalBondBreakWarning(opt.occupiedBy.name, item.name, natalInfo, lang)
        : uiText(lang, `Replace ${opt.occupiedBy.name} with ${item.name}?`, `Thay thế ${opt.occupiedBy.name} bằng ${item.name}?`, `用 ${item.name} 替换 ${opt.occupiedBy.name}？`);
      setChooser("none");
      setArmed({ action: act, targetId: opt.commandSlot, message: msg, confirmLabel: uiText(lang, "Replace", "Thay thế", "替换"), isNatalWarning: opt.displacesNatal, testId: `btn-confirm-replace-${opt.slotKey}` });
      return;
    }
    setChooser("none");
    onAction(item, act, opt.commandSlot);
  };

  const handleEquipExtra = (): void => {
    const extraOpt = fittingSlots.find((s) => s.slotKey === "extra");
    if (extraOpt !== undefined && extraOpt.occupiedBy !== null) {
      handlePickSlot(extraOpt);
      return;
    }
    onAction(item, "equip_extra", "extra");
  };

  const handleUnequip = (): void => {
    if (item.is_natal && equippedAction === "unequip_artifact") {
      setArmed({
        action: "unequip", targetId: item.id,
        message: buildNatalBondBreakWarning(item.name, null, natalInfo, lang),
        confirmLabel: uiText(lang, "Unequip Natal", "Tháo Bản Mệnh", "卸下本命"),
        isNatalWarning: true, testId: "btn-confirm-unequip-natal",
      });
      return;
    }
    onAction(item, "unequip");
  };

  const handleUseClick = (): void => {
    if (spec.useTargetKind === "element" && !spec.deepensWeakestRoot && elementOptions.length > 0) {
      setChooser("element");
      setArmed(null);
      return;
    }
    const ask = item.kind.toLowerCase() === "pill"
      ? uiText(lang, `Consume 1 × ${item.name}?`, `Dùng 1 × ${item.name}?`, `服用 1 × ${item.name}？`)
      : uiText(lang, `Use ${item.name}?`, `Sử dụng ${item.name}?`, `使用 ${item.name}？`);
    setArmed({ action: "use", targetId: spec.effectiveTarget, message: ask, confirmLabel: uiText(lang, "Confirm Use", "Xác nhận dùng", "确认使用"), testId: `btn-confirm-use-${item.id}` });
  };

  const handleHatch = (isInsect: boolean): void => {
    const startCount = beastContext?.broodStartCount ?? 40;
    const parts: string[] = [
      isInsect
        ? uiText(lang, `Hatch ${item.name}? Spends 1 season and starts colony at ${startCount} insects.`, `Ấp ${item.name}? Tốn 1 mùa, khởi tạo đàn với ${startCount} linh trùng.`, `孵化 ${item.name}？消耗 1 季，初始虫群数量 ${startCount}。`)
        : uiText(lang, `Hatch ${item.name}? Spends 1 season.`, `Ấp ${item.name}? Tốn 1 mùa.`, `孵化 ${item.name}？消耗 1 季。`),
    ];
    if (!isInsect && beastContext?.activeBeastFull) {
      parts.push(uiText(lang, "Active beast slots are full — the new beast will enter reserve.", "Ô linh thú xuất chiến đã đầy — linh thú mới sẽ vào dự bị.", "出战灵兽槽位已满，新灵兽将进入备用。"));
    }
    if (beastContext?.hasCap17) {
      parts.push(uiText(lang, "Cap #17 (Beast-Soul Union) active: 1 active slot limit.", "Giới hạn #17 (Thú Hồn Hợp Nhất): tối đa 1 ô xuất chiến.", "上限#17（兽魂合一）生效：最多1个出战槽。"));
    }
    setArmed({
      action: isInsect ? "hatch_insect" : "hatch_beast", targetId: item.id, message: parts.join(" "),
      confirmLabel: isInsect ? uiText(lang, "Hatch Colony", "Ấp đàn trùng", "孵化虫群") : uiText(lang, "Hatch", "Ấp nở", "孵化"),
      testId: `btn-confirm-${isInsect ? "hatch-insect" : "hatch-beast"}-${item.id}`,
    });
  };

  const handleDiscardClick = (): void => {
    const parts: string[] = [
      uiText(lang, `Permanently destroys bound artifact ${item.name} (0 LT).`, `Phá hủy vĩnh viễn pháp bảo bản mệnh ${item.name} (0 LT).`, `永久销毁绑定法宝 ${item.name}（0 灵石）。`),
    ];
    if (item.is_natal) {
      const tenure = formatNatalTenure(natalInfo?.seasons ?? 0, lang);
      parts.push(uiText(lang, `Resets Natal bond (${tenure}, +${(natalInfo?.bonusPct ?? 0).toFixed(1)}% ATK/DEF) to 0 seasons (+0 heart demon).`, `Đặt lại liên kết Bản Mệnh (${tenure}, +${(natalInfo?.bonusPct ?? 0).toFixed(1)}% Công/Thủ) về 0 mùa (+0 tâm ma).`, `重置本命温养（${tenure}，+${(natalInfo?.bonusPct ?? 0).toFixed(1)}% 攻防）至0季（+0心魔）。`));
    }
    if (ext.unique === true || item.rarity >= 6) {
      parts.push(uiText(lang, "Unique artifact may return to the world after 50 years.", "Pháp bảo độc nhất có thể tái hiện sau 50 năm.", "唯一法宝可能在50年后重现世间。"));
    }
    setArmed({ action: "discard_bound", targetId: item.id, message: parts.join(" "), confirmLabel: uiText(lang, "Confirm Destroy", "Xác nhận phá hủy", "确认销毁"), isNatalWarning: item.is_natal, testId: `btn-confirm-discard-${item.id}` });
  };

  if (isConsigned) {
    return (
      <div style={BANNER_STYLE} data-testid="inventory-consigned-notice">
        <InlineSymbol id="lock" size={14} gapRight={4} />
        {uiText(lang, `Read-only · Consigned lot${ext.consigned_place_name ? ` at ${ext.consigned_place_name}` : ""} (0 wt carried). Cancel consignment at the auction house to regain control.`, `Chỉ đọc · Đang ký gửi đấu giá${ext.consigned_place_name ? ` tại ${ext.consigned_place_name}` : ""} (0 trọng lượng). Hủy ký gửi tại Đấu Giá Trường để thao tác lại.`, `只读 · 拍卖行寄售拍品${ext.consigned_place_name ? `（${ext.consigned_place_name}）` : ""}（不占负重）。请于拍卖行撤拍后操作。`)}
      </div>
    );
  }

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="inventory-detail-verbs">
      {isReservedLock && (
        <div style={{ ...BANNER_STYLE, borderColor: "var(--ttd-amber-wood)" }} data-testid="inventory-reserved-sealing-badge">
          <InlineSymbol id="lock" size={14} gapRight={4} />
          {uiText(lang, "Reserved (Sealing) — unsellable and locked while an active sealing or work job uses this item.", "Phong ấn giữ chỗ — không thể bán hay cầm đồ trong lúc đang dùng cho công việc phong ấn.", "封符占用中 — 正在用于封符或工坊任务，暂时无法出售或典当。")}
        </div>
      )}

      <div style={{ display: "flex", flexWrap: "wrap", gap: 6, width: "100%" }}>
        {item.equipped ? (
          equippedAction === "unslot_talisman" ? (
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={mutateBusy} data-testid={`btn-unslot-talisman-${item.id}`} onClick={() => onAction(item, "unslot_talisman")}>{uiText(lang, "Unslot", "Tháo phù", "卸下符箓")}</button>
          ) : equippedAction === "manage_manual" ? (
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-manage-manual-${item.id}`} onClick={() => onAction(item, "unequip")}>{uiText(lang, "Manage", "Quản lý", "管理")}</button>
          ) : (
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={mutateBusy} data-testid={`btn-unequip-${item.id}`} onClick={handleUnequip}>{uiText(lang, "Unequip", "Tháo xuống", "卸下")}</button>
          )
        ) : equippable ? (
          <>
            <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={mutateBusy} data-testid={`btn-equip-${item.id}`} onClick={() => { if (fittingSlots.length > 0) { setChooser((c) => (c === "slot" ? "none" : "slot")); setArmed(null); } else onAction(item, "equip"); }}>
              {uiText(lang, "Equip…", "Trang bị…", "装备…")}
            </button>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={mutateBusy} data-testid={`btn-equip-extra-${item.id}`} onClick={handleEquipExtra}>
              {uiText(lang, "Equip in Extra Slot", "Đeo ô phụ", "装备副槽")}
            </button>
          </>
        ) : null}

        {isArtifact && !isLost && !item.is_natal && (
          <button type="button" className="ttd-btn ttd-btn-compact" disabled={mutateBusy || lowFocus} data-testid={`btn-attune-natal-${item.id}`} onClick={() => setArmed({ action: "attune_natal", targetId: item.id, message: uiText(lang, `Attune ${item.name} as your Natal Treasure? Spends 1 season and binds it to your spirit.`, `Luyện hóa ${item.name} làm Bản Mệnh Pháp Bảo? Tốn 1 mùa và gắn kết bản mệnh.`, `将 ${item.name} 温养为本命法宝？消耗 1 季并永久绑定。`), confirmLabel: uiText(lang, "Attune Natal", "Luyện Bản Mệnh", "炼化本命"), testId: `btn-confirm-attune-natal-${item.id}` })}>
            {uiText(lang, "Attune Natal", "Luyện Bản Mệnh", "温养本命")}
          </button>
        )}

        {isArtifact && !isLost && (
          <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-upgrade-temper-${item.id}`} onClick={() => onAction(item, "upgrade_temper")}>
            {uiText(lang, "Upgrade & Temper", "Nâng bậc & Tế luyện", "升阶与淬炼")}
          </button>
        )}

        {specialHint !== null && (
          <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-parchment-border)", color: "var(--ttd-ink-muted)" }} data-testid={specialHint === "keepsake" ? "notice-retired-relic" : `notice-special-hint-${specialHint}`}>
            {specialHint === "breakthrough" ? uiText(lang, "Use in Tribulation", "Dùng tại Độ Kiếp", "请于天劫台使用") : specialHint === "respec" ? uiText(lang, "Use in Đạo Đồ", "Dùng tại Đạo Đồ", "请于道图洗点使用") : uiText(lang, "Keepsake (retired legacy relic)", "Kỷ vật lưu niệm (di bảo cũ)", "旧版遗宝（仅供收藏）")}
          </span>
        )}

        {usable && (
          <>
            {spec.useTargetKind === "element" && spec.deepensWeakestRoot && (
              <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-delta-pos)", color: "var(--ttd-delta-pos)" }} data-testid="notice-deepen-weakest-root">
                {uiText(lang, "Deepens weakest spirit root (+8 purity)", "Tăng tinh thuần linh căn yếu nhất (+8)", "淬炼最弱灵根纯度（+8）")}
              </span>
            )}
            {spec.useTargetKind === "way" && spec.attunedWayId !== null && (
              <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-delta-pos)", color: "var(--ttd-delta-pos)" }} data-testid="badge-attuned-way">
                {uiText(lang, `Attuned Way: ${humanizeSlug(spec.attunedWayId)}`, `Đạo ấn định: ${humanizeSlug(spec.attunedWayId)}`, `已绑定大道：${humanizeSlug(spec.attunedWayId)}`)}
              </span>
            )}
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={mutateBusy || spec.useDisabled} data-testid={`btn-use-detail-${item.id}`} onClick={handleUseClick}>
              {uiText(lang, "Use", "Sử dụng", "使用")}
            </button>
          </>
        )}

        {isManual && (
          <button type="button" className="ttd-btn ttd-btn-compact" disabled={mutateBusy || isLost || manualAlreadyKnown} data-testid={`btn-learn-manual-${item.id}`} onClick={() => onAction(item, "learn_manual")}>
            {manualAlreadyKnown ? uiText(lang, "Already Known / Equipped", "Đã lĩnh ngộ / Đang dùng", "已领悟 / 已装备") : uiText(lang, "Learn Manual", "Lĩnh ngộ", "领悟")}
          </button>
        )}

        {isBlueprint && (
          <>
            <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={mutateBusy || isLost || blueprintKnown} data-testid={`btn-learn-blueprint-${item.id}`} onClick={() => onAction(item, "learn_blueprint")}>
              {blueprintKnown ? uiText(lang, "Known Blueprint", "Đã biết đồ phổ", "已习得图谱") : uiText(lang, "Learn Blueprint", "Học đồ phổ", "研习图谱")}
            </button>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-open-workshop-${item.id}`} onClick={() => onAction(item, "open_workshop", "refining")}>
              {uiText(lang, "Open Workshop", "Mở Luyện Khí", "打开工坊")}
            </button>
          </>
        )}

        {isPattern && (
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={mutateBusy || isLost || patternKnown} data-testid={`btn-learn-pattern-${item.id}`} onClick={() => onAction(item, "learn_talisman_pattern")}>
            {patternKnown ? uiText(lang, "Known", "Đã biết", "已习得") : uiText(lang, "Learn Talisman Pattern", "Học phù văn", "研习符纹")}
          </button>
        )}

        {combatTalisman && !isSlottedTalisman && (
          <button type="button" className="ttd-btn ttd-btn-compact" disabled={mutateBusy || isLost} data-testid={`btn-slot-talisman-${item.id}`} onClick={() => onAction(item, "slot_talisman")}>
            {uiText(lang, "Slot Talisman", "Cài phù", "装载符箓")}
          </button>
        )}

        {combatTalisman && isSlottedTalisman && equippedAction !== "unslot_talisman" && (
          <button type="button" className="ttd-btn ttd-btn-compact" disabled={mutateBusy} data-testid={`btn-unslot-talisman-${item.id}`} onClick={() => onAction(item, "unslot_talisman")}>
            {uiText(lang, "Unslot Talisman", "Tháo phù", "卸下符箓")}
          </button>
        )}

        {(isTalisman || isPattern) && (
          <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy} data-testid={`btn-open-workshop-${item.id}`} onClick={() => onAction(item, "open_workshop", "talismans")}>
            {uiText(lang, "Open Workshop", "Mở Phù Đường", "打开符堂")}
          </button>
        )}

        {isEgg && (
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={mutateBusy || lowFocus || isLost || (beastContext !== undefined && beastContext.beastMax > 0 && beastContext.beastCount >= beastContext.beastMax)} data-testid={`btn-hatch-beast-${item.id}`} onClick={() => handleHatch(false)}>
            {uiText(lang, "Hatch Beast… (1 season)", "Ấp Linh Thú… (1 mùa)", "孵化灵兽…（1季）")}
          </button>
        )}

        {isBrood && (
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={mutateBusy || lowFocus || isLost || (beastContext !== undefined && beastContext.colonyMax > 0 && beastContext.colonyCount >= beastContext.colonyMax)} data-testid={`btn-hatch-insect-${item.id}`} onClick={() => handleHatch(true)}>
            {uiText(lang, "Hatch Insect… (1 season)", "Ấp Trùng Đàn… (1 mùa)", "孵化灵虫…（1季）")}
          </button>
        )}

        {!item.equipped && !item.bound && (
          <span {...pawnTipProps} style={{ display: "inline-flex" }}>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={mutateBusy || !pawnAllowed} data-testid={`btn-pawn-${item.id}`} onClick={() => onAction(item, "pawn")}>
              {uiText(lang, "Pawn", "Cầm đồ", "典当")}
            </button>
          </span>
        )}

        {canDiscard && (
          <button type="button" className="ttd-btn ttd-btn-compact" disabled={mutateBusy} data-testid={`btn-discard-bound-${item.id}`} onClick={handleDiscardClick}>
            {uiText(lang, "Destroy Bound Artifact", "Phá hủy pháp bảo bản mệnh", "销毁本命法宝")}
          </button>
        )}
      </div>

      <InventoryVerbChoosers
        chooser={chooser}
        fittingSlots={fittingSlots}
        elementOptions={elementOptions}
        armed={armed}
        lang={lang}
        busy={mutateBusy}
        onPickSlot={handlePickSlot}
        onPickElement={(elId) => {
          setUseTargetId(elId);
          setChooser("none");
          onAction(item, "use", elId);
        }}
        onConfirmArmed={(pending) => {
          setArmed(null);
          onAction(item, pending.action as InventoryActionKind, pending.targetId);
        }}
        onCancelChooser={() => setChooser("none")}
        onCancelArmed={() => setArmed(null)}
      />
    </div>
  );
}
