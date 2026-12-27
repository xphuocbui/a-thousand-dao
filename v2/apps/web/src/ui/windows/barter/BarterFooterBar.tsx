/**
 * Barter Tier-1 Spare Goods itemized pane and progressive-disclosure Selected Item
 * Inspector extracted from `barter/route.tsx` (`W21-10-02`, `W21-10-08`, `W21-10-12`).
 *
 * Displays player fungible goods filtered by `foldedSearch`, painted icons with
 * `decoding="sync"` & `onError` fallbacks, `<SpiritStoneAmount>` unit prices, live
 * estimated subtotal preview before committing `barter_tier1`, and hover tooltips.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useMemo, useState } from "react";
import type { BarterItemDto, InventoryView, ItemCardDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  SpiritStoneAmount,
  formatNum,
  humanizeSlug,
  resolveItemIcon,
  uiText,
  useWindowQuery,
  warmImageUrls,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { WARM_MIN_ATTITUDE, estimateBarterItemRarity, type BarterTier1Status } from "./barter_helpers.js";

const FUNGIBLE_T1_KINDS = ["herb", "pill", "ore", "material", "talisman", "beast"] as const;

export interface BarterTier1PaneProps {
  readonly partnerLabel: string;
  readonly isHostActivePartner: boolean;
  readonly activePartnerId: string;
  readonly tier1Status?: BarterTier1Status;
  readonly alternativeTier1Peer?: { readonly id: string; readonly name: string } | null;
  readonly tier1Qty: number;
  readonly foldedSearch?: string;
  readonly disabledAll: boolean;
  readonly lang: UiLang;
  readonly onChangeTier1Qty: (qty: number) => void;
  readonly onCommitTier1: () => void;
  readonly onSwitchPartner?: (partnerId: string) => void;
}

/** Dedicated v1 Tier-1 Spare Goods itemized exchange pane (`W21-10-02`). */
export function BarterTier1Pane({
  partnerLabel,
  isHostActivePartner,
  activePartnerId,
  tier1Status = "unknown",
  alternativeTier1Peer = null,
  tier1Qty,
  foldedSearch = "",
  disabledAll,
  lang,
  onChangeTier1Qty,
  onCommitTier1,
  onSwitchPartner,
}: BarterTier1PaneProps) {
  const [selectedId, setSelectedId] = useState<string | null>(null);
  const [hoveredId, setHoveredId] = useState<string | null>(null);
  const [brokenIcons, setBrokenIcons] = useState<ReadonlySet<string>>(() => new Set());

  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "inventory:barter_t1",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 200 },
  );

  const fungibleGoods = useMemo<readonly ItemCardDto[]>(() => {
    const raw = invQuery.data?.items ?? [];
    return raw.filter((it) => {
      if (it.equipped || it.bound || it.reserved || it.consigned || it.planted) return false;
      if (it.is_non_fungible) return false;
      const k = it.kind.toLowerCase();
      if (!FUNGIBLE_T1_KINDS.some((tok) => k.includes(tok))) return false;
      if (foldedSearch.length > 0) {
        const hay = fold(`${it.name} ${it.kind} ${it.template_id ?? ""}`);
        if (!hay.includes(foldedSearch)) return false;
      }
      return true;
    });
  }, [foldedSearch, invQuery.data?.items]);

  useEffect(() => {
    const urls = fungibleGoods.map((it) =>
      resolveItemIcon(it.template_id ?? it.id, it.kind, it.element, it.rarity),
    );
    urls.push("/assets/icons/trade_goods/class_herb1.png");
    warmImageUrls(urls);
  }, [fungibleGoods]);

  const focusedGood = fungibleGoods.find((it) => it.id === selectedId) ?? fungibleGoods[0] ?? null;
  const estUnitLt = focusedGood !== null ? Math.max(1, Math.round(focusedGood.value_lt)) : null;
  const estSubtotalLt = estUnitLt !== null ? estUnitLt * tier1Qty : null;
  const tier1Blocked = tier1Status === "tier2_only" || tier1Status === "no_stock";
  const canCommitT1 = !disabledAll && activePartnerId.length > 0 && isHostActivePartner && !tier1Blocked;
  const tier1BlockedReason =
    tier1Status === "tier2_only"
      ? uiText(
          lang,
          `${partnerLabel} only carries Tier-2 / unique treasures — raise Regard to Warm (+${WARM_MIN_ATTITUDE}) for Tier-2 barter, or switch to a Tier-1-capable peer.`,
          `${partnerLabel} chỉ giữ bảo vật Bậc 2 / độc bản — cần thiện cảm Ấm áp (+${WARM_MIN_ATTITUDE}) để đổi Bậc 2, hoặc chuyển sang đối phương có hàng Bậc 1.`,
          `${partnerLabel}仅持有二阶或唯一珍宝——请提升好感至友善（+${WARM_MIN_ATTITUDE}）进行二阶易物，或切换至支持一阶易物的修士。`,
        )
      : tier1Status === "no_stock"
        ? uiText(
            lang,
            `${partnerLabel} currently has no spare Tier-1 stock to trade — switch to another peer or use Tier-2 barter.`,
            `${partnerLabel} hiện không có hàng dư Bậc 1 — hãy đổi sang đối phương khác hoặc dùng Bậc 2.`,
            `${partnerLabel}当前无一阶散货可换——请切换其他修士或使用二阶易物。`,
          )
        : null;

  const commitTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:barter:tier1_commit",
    placement: "top-left",
    inlineFallback: buildInlineTooltip(
      "ui:barter:tier1_commit",
      tier1Status === "tier2_only"
        ? uiText(lang, "Tier-2 Specialist", "Chuyên Bậc 2", "二阶专商")
        : uiText(lang, "Buy Tier-1 Stock", "Mua Hàng Bậc 1", "购入一阶库存"),
      !isHostActivePartner
        ? uiText(lang, "Switch to a colocated counterparty first.", "Hãy chuyển sang đối phương cùng địa điểm trước.", "请先切换至同地点的交易对象。")
        : tier1BlockedReason ??
          uiText(
            lang,
            `Spends Spirit Stones to buy ${tier1Qty} tier-1 item(s) from ${partnerLabel}'s stock at appraised value (reference list is not deducted).`,
            `Dùng Linh Thạch để mua ${tier1Qty} vật phẩm bậc 1 từ kho của ${partnerLabel} theo giá thẩm định (không trừ túi tham khảo).`,
            `消耗灵石按估价从${partnerLabel}库存购入 ${tier1Qty} 件一阶物品（不会扣除行囊参考物品）。`,
          ),
    ),
  });

  return (
    <section
      className="ttd-v1-inset"
      data-testid="barter-tier1-pane"
      style={{ display: "flex", flexDirection: "column", gap: 10, padding: "12px 14px", minHeight: 280 }}
    >
      <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 6,
            fontFamily: "var(--ttd-font-heading)",
            fontSize: "var(--ttd-text-body)",
            fontWeight: 700,
            letterSpacing: "0.05em",
            textTransform: "uppercase",
            color: "var(--ttd-ink-gilt)",
          }}
        >
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img src="/assets/icons/trade_goods/class_herb1.png" alt="" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
            {uiText(lang, "TIER-1 PARTNER PURCHASE", "MUA HÀNG BẬC 1 TỪ ĐỐI PHƯƠNG", "向对方购买一阶散货")}
          </span>
          <span style={{ fontSize: "var(--ttd-text-xs)", fontFamily: "var(--ttd-font-body)", color: "var(--ttd-ink-muted)", textTransform: "none" }}>
            ({fungibleGoods.length})
          </span>
        </div>
        <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
      </div>

      <p style={{ margin: 0, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", lineHeight: 1.45 }}>
        {uiText(
          lang,
          `Spend Spirit Stones to buy ${partnerLabel}'s Tier-1 herbs, pills, or materials at appraised unit value (no Warm regard gate required). Your satchel rows below are reference-only.`,
          `Dùng Linh Thạch để mua linh thảo, đan dược hoặc nguyên liệu Bậc 1 của ${partnerLabel} theo đơn giá thẩm định (không cần thiện cảm Ấm áp). Danh sách túi bên dưới chỉ để tham khảo.`,
          `消耗灵石按估价向${partnerLabel}购入一阶灵草、丹药或常见材料（无需友善好感门槛）。下方行囊条目仅供参考。`,
        )}
      </p>

      <div
        data-testid="barter-tier1-reference-label"
        style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", letterSpacing: "0.02em" }}
      >
        {uiText(
          lang,
          "Reference item type (your satchel — buys matching tier-1 stock from partner)",
          "Tham khảo loại vật phẩm (túi của bạn — mua hàng bậc 1 từ đối phương)",
          "参考物品类型（你的行囊——实际购买对方一阶库存）",
        )}
      </div>

      {/* Itemized Tier-1 Goods List (`W21-10-02`) */}
      <div
        data-testid="barter-tier1-goods-list"
        style={{
          display: "flex",
          flexDirection: "column",
          gap: 5,
          minHeight: 120,
          maxHeight: 240,
          overflowY: "auto",
          paddingRight: 2,
        }}
      >
        {invQuery.loading && fungibleGoods.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", padding: "12px 8px" }}>
            {uiText(lang, "Loading satchel spare goods...", "Đang tải hàng dư trong túi...", "正在载入行囊散货...")}
          </div>
        ) : fungibleGoods.length === 0 ? (
          <div
            style={{
              padding: "14px 10px",
              borderRadius: 2,
              border: "1px dashed var(--ttd-parchment-border)",
              backgroundColor: "var(--ttd-parchment-base)",
              fontSize: "var(--ttd-text-small)",
              color: "var(--ttd-ink-muted)",
              textAlign: "center",
            }}
          >
            {foldedSearch.length > 0
              ? uiText(lang, "No Tier-1 spare goods match your search.", "Không có hàng bậc 1 phù hợp từ khóa.", "无符合搜索条件的一阶散货。")
              : uiText(lang, "No spare herbs, pills, or materials in your satchel.", "Chưa có linh thảo, đan dược hay nguyên liệu dư trong túi.", "行囊中暂无可交易的一阶散货。")}
          </div>
        ) : (
          fungibleGoods.map((it) => {
            const isSelected = focusedGood?.id === it.id;
            const isHovered = hoveredId === it.id;
            const iconBroken = brokenIcons.has(it.id);
            const iconUrl = iconBroken
              ? "/assets/icons/trade_goods/class_herb1.png"
              : resolveItemIcon(it.template_id ?? it.id, it.kind, it.element, it.rarity);
            const rowTip = createTooltipTriggerProps<HTMLButtonElement>({
              entityKey: `item:${it.template_id ?? it.id}`,
              placement: "right",
              inlineFallback: buildInlineTooltip(
                `item:${it.template_id ?? it.id}`,
                it.name,
                `${humanizeSlug(it.kind)} · T${it.grade} · ×${formatNum(it.qty, 0)} · ${formatNum(Math.round(it.value_lt), 0)} LT`,
              ),
            });
            return (
              <button
                key={it.id}
                type="button"
                {...rowTip}
                onMouseEnter={(ev) => {
                  setHoveredId(it.id);
                  rowTip.onMouseEnter(ev);
                }}
                onMouseLeave={(ev) => {
                  setHoveredId((prev) => (prev === it.id ? null : prev));
                  rowTip.onMouseLeave(ev);
                }}
                onClick={() => setSelectedId(it.id)}
                data-testid={`barter-t1-item-${it.id}`}
                style={{
                  width: "100%",
                  display: "flex",
                  alignItems: "center",
                  gap: 10,
                  padding: "6px 8px",
                  borderRadius: 2,
                  border: isSelected || isHovered ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                  backgroundColor: isSelected ? "var(--ttd-row-paper-sel)" : isHovered ? "var(--ttd-parchment-card)" : "var(--ttd-row-paper)",
                  color: "var(--ttd-ink-dark)",
                  textAlign: "left",
                  cursor: "pointer",
                  transition: "background-color 110ms ease, border-color 110ms ease",
                }}
              >
                <span
                  style={{
                    width: 40,
                    height: 40,
                    borderRadius: 2,
                    border: `1.5px solid var(--ttd-rarity-wood-${Math.max(0, Math.min(5, it.rarity))})`,
                    backgroundColor: "var(--ttd-meter-trough)",
                    display: "inline-flex",
                    alignItems: "center",
                    justifyContent: "center",
                    flexShrink: 0,
                  }}
                >
                  <img
                    src={iconUrl}
                    alt=""
                    width={34}
                    height={34}
                    decoding="sync"
                    onError={() => {
                      if (!iconBroken) {
                        setBrokenIcons((prev) => {
                          const next = new Set(prev);
                          next.add(it.id);
                          return next;
                        });
                      }
                    }}
                    style={{ objectFit: "contain" }}
                  />
                </span>
                <div style={{ flex: 1, minWidth: 0 }}>
                  <div style={{ fontSize: "var(--ttd-text-body)", fontWeight: 700, color: `var(--ttd-rarity-${Math.max(0, Math.min(5, it.rarity))})`, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {it.name}
                  </div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
                    {humanizeSlug(it.kind)} · T{it.grade} · ×{formatNum(it.qty, 0)}
                  </div>
                </div>
                <SpiritStoneAmount amount={Math.round(it.value_lt)} size={14} style={{ fontWeight: 700 }} />
              </button>
            );
          })
        )}
      </div>

      {tier1BlockedReason !== null && (
        <div
          data-testid="barter-tier1-specialist-notice"
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
            flexWrap: "wrap",
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-dim)",
            backgroundColor: "var(--ttd-parchment-well)",
            fontSize: "var(--ttd-text-small)",
            color: "var(--ttd-delta-warn)",
            fontWeight: 600,
          }}
        >
          <span>{tier1BlockedReason}</span>
          {alternativeTier1Peer !== null && onSwitchPartner !== undefined && (
            <button
              type="button"
              className="ttd-wood-btn"
              data-testid="btn-barter-switch-tier1-peer"
              onClick={() => onSwitchPartner(alternativeTier1Peer.id)}
            >
              {uiText(lang, `Switch to ${alternativeTier1Peer.name}`, `Chuyển sang ${alternativeTier1Peer.name}`, `切换至 ${alternativeTier1Peer.name}`)}
            </button>
          )}
        </div>
      )}

      {/* Commit Bar with Subtotal Preview */}
      <div
        style={{
          display: "flex",
          alignItems: "center",
          gap: 10,
          flexWrap: "wrap",
          padding: "10px 12px",
          borderRadius: 2,
          border: "1px solid var(--ttd-parchment-border)",
          backgroundColor: "var(--ttd-parchment-base)",
        }}
      >
        <label style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-small)", fontWeight: 600, color: "var(--ttd-ink-dark)" }}>
          <span>{uiText(lang, "T1 Qty:", "SL B1:", "一阶数量：")}</span>
          <button
            type="button"
            className="ttd-wood-btn"
            style={{ minWidth: 32, minHeight: 32 }}
            disabled={!canCommitT1 || tier1Qty <= 1}
            onClick={() => onChangeTier1Qty(Math.max(1, tier1Qty - 1))}
            aria-label="Decrease Tier-1 quantity"
          >
            −
          </button>
          <input
            type="number"
            min={1}
            max={99}
            value={tier1Qty}
            data-testid="barter-tier1-qty"
            onChange={(ev) => onChangeTier1Qty(Math.max(1, Math.min(99, Math.round(Number(ev.target.value) || 1))))}
            style={{
              width: 62,
              height: 32,
              textAlign: "center",
              borderRadius: 2,
              border: "1px solid var(--ttd-sepia-line)",
              backgroundColor: "var(--ttd-row-paper)",
              color: "var(--ttd-ink-dark)",
              fontFamily: "var(--ttd-font-body)",
              fontSize: "var(--ttd-text-body)",
              fontWeight: 700,
            }}
          />
          <button
            type="button"
            className="ttd-wood-btn"
            style={{ minWidth: 32, minHeight: 32 }}
            disabled={!canCommitT1 || tier1Qty >= 99}
            onClick={() => onChangeTier1Qty(Math.min(99, tier1Qty + 1))}
            aria-label="Increase Tier-1 quantity"
          >
            +
          </button>
        </label>

        {estSubtotalLt !== null && (
          <div
            data-testid="barter-tier1-subtotal"
            style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}
          >
            <span>{uiText(lang, "Ref. Est. (from satchel):", "Ước tính tham khảo:", "参考估价：")}</span>
            <SpiritStoneAmount amount={estSubtotalLt} size={14} style={{ color: "var(--ttd-ink-dark)" }} />
          </div>
        )}

        <span {...commitTip} style={{ display: "inline-flex", marginLeft: "auto" }}>
          <button
            type="button"
            className={canCommitT1 ? "ttd-btn-gold" : "ttd-btn ttd-parchment-disabled"}
            disabled={!canCommitT1}
            data-testid="btn-barter-tier1"
            style={{
              minHeight: 34,
              ...(!canCommitT1 ? { opacity: 0.52, backgroundColor: "var(--ttd-lacquer-deep)", borderColor: "var(--ttd-brass-line)", color: "var(--ttd-gold-text)", cursor: "not-allowed" } : {}),
            }}
            onClick={onCommitTier1}
          >
            {uiText(lang, `Buy Tier-1 (×${tier1Qty})`, `Mua Bậc 1 (×${tier1Qty})`, `购入一阶 (×${tier1Qty})`)}
          </button>
        </span>
      </div>
    </section>
  );
}

export interface BarterSelectedInspectorProps {
  readonly item: BarterItemDto | null;
  readonly sideLabel: string;
  readonly lang: UiLang;
}

/** Progressive-disclosure item appraisal card shown beneath Tier-2 trays (`BRT-11`). */
export function BarterSelectedInspector({
  item,
  sideLabel,
  lang,
}: BarterSelectedInspectorProps) {
  if (item === null) return null;
  const estRarity = estimateBarterItemRarity(item);
  const iconKey = /^(?:i\d+|lot_)/i.test(item.item_id.trim()) ? item.name : item.item_id;
  const iconUrl = resolveItemIcon(iconKey, item.category, null, estRarity);

  return (
    <section
      className="ttd-v1-inset"
      data-testid="barter-selected-inspector"
      style={{ display: "flex", alignItems: "center", gap: 10, padding: "8px 10px" }}
    >
      <span
        style={{
          width: 48,
          height: 48,
          borderRadius: 2,
          flexShrink: 0,
          border: `2px solid var(--ttd-rarity-wood-${estRarity})`,
          backgroundColor: "var(--ttd-meter-trough)",
          display: "inline-flex",
          alignItems: "center",
          justifyContent: "center",
        }}
      >
        <img src={iconUrl} alt={item.name} width={42} height={42} decoding="sync" style={{ objectFit: "contain" }} />
      </span>
      <div style={{ flex: 1, minWidth: 0 }}>
        <div style={{ fontSize: "var(--ttd-text-body)", fontWeight: 700, color: `var(--ttd-rarity-${estRarity})` }}>
          {item.name}
        </div>
        <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
          {sideLabel} · {humanizeSlug(item.category)}
        </div>
      </div>
      <div style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-body)", fontWeight: 700, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
        <span style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
          {uiText(lang, "Appraised:", "Định giá:", "估价：")}
        </span>
        <SpiritStoneAmount amount={Math.round(item.value_lt)} size={15} />
      </div>
    </section>
  );
}
