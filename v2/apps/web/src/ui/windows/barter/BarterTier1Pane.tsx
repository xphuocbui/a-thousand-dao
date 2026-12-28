/**
 * Dual-column Tier-1 Barter Trade view matching v1 `barter_window.gd:970-1177`.
 *
 * Left: NPC Spare Goods (Buy) from `tier1_buy` (never mislabeling player's satchel as partner stock!).
 * Right: Your Tier-1 Goods (Sell) from unequipped fungible satchel goods.
 * Footer: Price Breakdown tooltip + `Ctrl+C` copy, bulk stepper, after-trade purse/weight preview,
 * cargo-full refusal + Open Inventory link, natal-bond Cancel-first confirm, and exact item IDs.
 *
 * Strictly zero raw `#hex` literals and zero unwrapped disabled button tooltips.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { InventoryView, ItemCardDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  SpiritStoneAmount,
  formatNum,
  humanizeSlug,
  navigateToWindow,
  resolveItemIcon,
  uiText,
  useWindowQuery,
  warmImageUrls,
  type UiLang,
} from "../../components/index.js";
import {
  buildInlineTooltip,
  createItemCardTooltipTriggerProps,
  createTooltipTriggerProps,
} from "../../tooltip/use_tooltip_trigger.js";
import {
  computeBarterTier1Quote,
  type BarterTier1ItemDto,
  type BarterTier1Side,
} from "./barter_appraisal.js";
import { WARM_MIN_ATTITUDE, type BarterTier1Status } from "./barter_helpers.js";

const FUNGIBLE_T1_KINDS = ["herb", "pill", "ore", "material", "talisman", "beast"] as const;

export interface BarterTier1CommitPayload {
  readonly side: BarterTier1Side;
  readonly itemId: string;
  readonly qty: number;
  readonly itemName: string;
}

export interface BarterTier1PaneProps {
  readonly partnerLabel: string;
  readonly isHostActivePartner: boolean;
  readonly activePartnerId: string;
  readonly partnerAttitude?: number;
  readonly playerBalance?: number;
  readonly npcBalance?: number;
  readonly carryWeight?: number;
  readonly cargoCap?: number;
  readonly haggled?: boolean;
  readonly npcTier1Goods?: readonly BarterTier1ItemDto[];
  readonly playerTier1Goods?: readonly BarterTier1ItemDto[];
  readonly tier1Status?: BarterTier1Status;
  readonly alternativeTier1Peer?: { readonly id: string; readonly name: string } | null;
  readonly tier1Qty: number;
  readonly foldedSearch?: string;
  readonly disabledAll: boolean;
  readonly lang: UiLang;
  readonly onChangeTier1Qty: (qty: number) => void;
  readonly onCommitTier1: (payload: BarterTier1CommitPayload) => void;
  readonly onSwitchPartner?: (partnerId: string) => void;
}

/** Dual-column v1 Tier-1 Buy (NPC Spare Goods) + Sell (Your Tier-1 Goods) pane. */
export function BarterTier1Pane({
  partnerLabel,
  isHostActivePartner,
  activePartnerId,
  partnerAttitude = 0,
  playerBalance = 0,
  npcBalance = 0,
  carryWeight = 0,
  cargoCap = 30,
  haggled = false,
  npcTier1Goods = [],
  playerTier1Goods,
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
  const [selected, setSelected] = useState<{ readonly side: BarterTier1Side; readonly id: string } | null>(null);
  const [natalConfirmArmed, setNatalConfirmArmed] = useState(false);
  const [copiedBreakdown, setCopiedBreakdown] = useState(false);
  const [brokenIcons, setBrokenIcons] = useState<ReadonlySet<string>>(() => new Set());
  const natalCancelRef = useRef<HTMLButtonElement | null>(null);

  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "inventory:barter_t1",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 200 },
    playerTier1Goods === undefined,
  );

  const buyGoods = useMemo<readonly BarterTier1ItemDto[]>(() => {
    if (!isHostActivePartner) return [];
    return foldedSearch.length === 0 ? npcTier1Goods : npcTier1Goods.filter((it) => fold(`${it.name} ${it.kind} ${it.template_id ?? ""}`).includes(foldedSearch));
  }, [foldedSearch, isHostActivePartner, npcTier1Goods]);

  const sellGoods = useMemo<readonly BarterTier1ItemDto[]>(() => {
    const base: readonly BarterTier1ItemDto[] =
      playerTier1Goods ??
      (invQuery.data?.items ?? [])
        .filter((it) => !it.equipped && !it.bound && !it.reserved && !it.consigned && !it.planted && !it.is_non_fungible && FUNGIBLE_T1_KINDS.some((tok) => it.kind.toLowerCase().includes(tok)))
        .map((it) => ({
          id: it.id, name: it.name, kind: it.kind, grade: it.grade, rarity: it.rarity,
          qty: it.qty, value_lt: it.value_lt, element: it.element, template_id: it.template_id,
          is_natal: it.is_natal, weight_unit: it.kind.toLowerCase() === "storage" ? 0 : 1,
        }));
    return foldedSearch.length === 0 ? base : base.filter((it) => fold(`${it.name} ${it.kind} ${it.template_id ?? ""}`).includes(foldedSearch));
  }, [foldedSearch, invQuery.data?.items, playerTier1Goods]);

  useEffect(() => {
    const urls = [...buyGoods, ...sellGoods].map((it) => resolveItemIcon(it.template_id ?? it.id, it.kind, it.element ?? null, it.rarity));
    urls.push("/assets/icons/trade_goods/class_herb1.png");
    warmImageUrls(urls);
  }, [buyGoods, sellGoods]);

  useEffect(() => { setNatalConfirmArmed(false); setCopiedBreakdown(false); }, [selected?.id, selected?.side, activePartnerId]);
  useEffect(() => { if (natalConfirmArmed) natalCancelRef.current?.focus(); }, [natalConfirmArmed]);

  const activeEntry = useMemo<{ readonly side: BarterTier1Side; readonly item: BarterTier1ItemDto } | null>(() => {
    if (selected !== null) {
      const pool = selected.side === "buy" ? buyGoods : sellGoods;
      const found = pool.find((it) => it.id === selected.id);
      if (found !== undefined) return { side: selected.side, item: found };
    }
    if (buyGoods[0] !== undefined) return { side: "buy", item: buyGoods[0] };
    if (sellGoods[0] !== undefined) return { side: "sell", item: sellGoods[0] };
    return null;
  }, [buyGoods, selected, sellGoods]);

  const maxQty = activeEntry !== null ? Math.max(1, Math.floor(activeEntry.item.qty)) : 1;
  const clampedQty = Math.max(1, Math.min(maxQty, Math.floor(tier1Qty || 1)));
  const quote = activeEntry !== null
    ? computeBarterTier1Quote({ item: activeEntry.item, side: activeEntry.side, qty: clampedQty, attitude: partnerAttitude, haggled, playerBalance, npcBalance, carryWeight, cargoCap, lang })
    : null;
  const attOk = partnerAttitude >= 0;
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

  const commitRefusal = !isHostActivePartner
    ? uiText(lang, "Switch to a colocated counterparty first.", "Hãy chuyển sang đối phương cùng địa điểm trước.", "请先切换至同地点的交易对象。")
    : !attOk
      ? uiText(lang, "Requires at least Neutral (0) attitude.", "Cần thái độ tối thiểu Trung lập (0).", "需要好感至少达中立 (0)。")
      : tier1BlockedReason !== null && activeEntry?.side !== "sell"
        ? tier1BlockedReason
        : activeEntry === null
          ? uiText(lang, "Select a Tier-1 item to buy or sell.", "Chọn một vật phẩm Bậc 1 để mua hoặc bán.", "请选择一件一阶物品进行买卖。")
          : quote?.refusalReason ?? null;

  const canCommitT1 = !disabledAll && activePartnerId.length > 0 && commitRefusal === null && activeEntry !== null;

  const copyBreakdown = (): void => {
    if (activeEntry === null || quote === null) return;
    const text = `${activeEntry.item.name} (${activeEntry.side === "buy" ? "Buy" : "Sell"})\n${quote.breakdownLines.join("\n")}`;
    if (typeof navigator !== "undefined" && navigator.clipboard?.writeText) {
      void navigator.clipboard.writeText(text).then(() => setCopiedBreakdown(true)).catch(() => {});
    } else {
      setCopiedBreakdown(true);
    }
  };

  const breakdownTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: `ui:barter:t1_bd:${activeEntry?.item.id ?? "none"}`,
    placement: "top-left",
    inlineFallback: buildInlineTooltip(
      `ui:barter:t1_bd:${activeEntry?.item.id ?? "none"}`,
      uiText(lang, "Tier-1 Unit Price Breakdown (Ctrl+C)", "Chi tiết đơn giá Bậc 1 (Ctrl+C)", "一阶单价明细 (Ctrl+C)"),
      quote !== null ? quote.breakdownLines.join(" · ") : "",
    ),
  });
  const commitTip = createTooltipTriggerProps<HTMLSpanElement>({
    entityKey: "ui:barter:tier1_commit",
    disabled: commitRefusal === null,
    placement: "top-left",
    inlineFallback:
      commitRefusal !== null
        ? buildInlineTooltip("ui:barter:tier1_commit", uiText(lang, "Tier-1 Trade", "Giao dịch Bậc 1", "一阶交易"), commitRefusal)
        : undefined,
  });

  const renderRow = (it: BarterTier1ItemDto, side: BarterTier1Side) => {
    const isSel = activeEntry?.side === side && activeEntry.item.id === it.id;
    const iconBroken = brokenIcons.has(`${side}:${it.id}`);
    const iconUrl = iconBroken
      ? "/assets/icons/trade_goods/class_herb1.png"
      : resolveItemIcon(it.template_id ?? it.id, it.kind, it.element ?? null, it.rarity);
    const previewQ = computeBarterTier1Quote({
      item: it,
      side,
      qty: 1,
      attitude: partnerAttitude,
      haggled,
      playerBalance,
      npcBalance,
      carryWeight,
      cargoCap,
      lang,
    });
    const t1Card: ItemCardDto = {
      id: it.id, name: it.name, kind: it.kind, template_id: it.template_id ?? it.id,
      element: it.element ?? null, grade: it.grade, rarity: it.rarity, qty: it.qty,
      value_lt: previewQ.unitPrice, equipped: false, equipped_slot: null, bound: false,
      controlled: false, overflow: false, set_id: null,
      stat_labels: [...previewQ.breakdownLines], reserved: false, consigned: false,
      is_natal: it.is_natal === true, is_phu_bao: false, is_non_fungible: false,
      fence_eligible: false, consign_eligible: false, lost: false, planted: false,
      is_bt: false, is_combat_pill: false,
    };
    const rowTip = createItemCardTooltipTriggerProps<HTMLButtonElement>({
      item: t1Card,
      lang,
      placement: "right",
    });
    return (
      <button
        key={`${side}-${it.id}`}
        type="button"
        {...rowTip}
        data-testid={`barter-t1-${side}-item-${it.id}`}
        onClick={() => {
          setSelected({ side, id: it.id });
          onChangeTier1Qty(1);
        }}
        style={{
          width: "100%",
          display: "flex",
          alignItems: "center",
          gap: 8,
          padding: "6px 8px",
          borderRadius: 2,
          border: isSel ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
          backgroundColor: isSel ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)",
          color: "var(--ttd-ink-dark)",
          textAlign: "left",
          cursor: "pointer",
        }}
      >
        <span
          style={{
            width: 38,
            height: 38,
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
            width={32}
            height={32}
            decoding="sync"
            onError={() => {
              if (!iconBroken) {
                setBrokenIcons((prev) => new Set(prev).add(`${side}:${it.id}`));
              }
            }}
            style={{ objectFit: "contain" }}
          />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700, color: `var(--ttd-rarity-${Math.max(0, Math.min(5, it.rarity))})`, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
            {it.name}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
            {humanizeSlug(it.kind)} · T{it.grade} · ×{formatNum(it.qty, 0)}
          </div>
        </div>
        <SpiritStoneAmount amount={previewQ.unitPrice} size={14} style={{ fontWeight: 700 }} />
      </button>
    );
  };

  const handlePrimaryClick = (): void => {
    if (activeEntry === null || !canCommitT1) return;
    if (activeEntry.side === "sell" && activeEntry.item.is_natal === true && !natalConfirmArmed) {
      setNatalConfirmArmed(true);
      return;
    }
    setNatalConfirmArmed(false);
    onCommitTier1({
      side: activeEntry.side,
      itemId: activeEntry.item.id,
      qty: clampedQty,
      itemName: activeEntry.item.name,
    });
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="barter-tier1-pane">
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

      {/* Dual-Column Tier-1 Trade View: Left = NPC Spare Goods (Buy), Right = Your Tier-1 Goods (Sell) */}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8 }}>
        <section className="ttd-v1-inset" data-testid="barter-tier1-buy-col" style={{ display: "flex", flexDirection: "column", gap: 6, padding: "8px 10px", minHeight: 210 }}>
          <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
              <span>{uiText(lang, "NPC SPARE GOODS (BUY)", "HÀNG DƯ CỦA NPC (MUA)", "对方散货（购入）")}</span>
              <span style={{ fontFamily: "var(--ttd-font-body)", color: "var(--ttd-ink-muted)" }}>({buyGoods.length})</span>
            </div>
            <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
          </div>
          {buyGoods.length === 0 ? (
            <div data-testid="barter-tier1-buy-empty" style={{ padding: "14px 8px", textAlign: "center", fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {uiText(lang, `${partnerLabel} has no Tier-1 spare goods to trade this season.`, `${partnerLabel} mùa này không có hàng dư Bậc 1 để trao đổi.`, `${partnerLabel}本季暂无可交易的一阶散货。`)}
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 220, overflowY: "auto" }}>
              {buyGoods.map((it) => renderRow(it, "buy"))}
            </div>
          )}
        </section>

        <section className="ttd-v1-inset" data-testid="barter-tier1-sell-col" style={{ display: "flex", flexDirection: "column", gap: 6, padding: "8px 10px", minHeight: 210 }}>
          <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
              <span>{uiText(lang, "YOUR TIER-1 GOODS (SELL)", "HÀNG BẬC 1 CỦA BẠN (BÁN)", "你的一阶散货（出售）")}</span>
              <span style={{ fontFamily: "var(--ttd-font-body)", color: "var(--ttd-ink-muted)" }}>({sellGoods.length})</span>
            </div>
            <hr aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, opacity: 0.9 }} />
          </div>
          {sellGoods.length === 0 ? (
            <div data-testid="barter-tier1-sell-empty" style={{ padding: "14px 8px", textAlign: "center", fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {uiText(lang, "You carry no unequipped Tier-1 goods to sell.", "Bạn không mang hàng Bậc 1 nào chưa trang bị để bán.", "你未携带可出售的闲置一阶散货。")}
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 4, maxHeight: 220, overflowY: "auto" }}>
              {sellGoods.map((it) => renderRow(it, "sell"))}
            </div>
          )}
        </section>
      </div>

      {/* Selected Tier-1 Trade Footer */}
      <section className="ttd-v1-inset" data-testid="barter-tier1-footer" style={{ display: "flex", flexDirection: "column", gap: 7, padding: "9px 12px" }}>
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
          {uiText(lang, "Clamped ±30% haggle · 0.84× buy floor · 0.792× sell ceiling.", "Mặc cả giới hạn ±30% · sàn mua 0.84× · trần bán 0.792×.", "讲价限幅 ±30% · 购入下限 0.84× · 出售上限 0.792×。")}
        </div>

        {activeEntry === null || quote === null ? (
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
            <span style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {uiText(lang, "Select an item above to inspect its price breakdown and trade.", "Chọn vật phẩm phía trên để xem chi tiết giá và giao dịch.", "选择上方物品查看单价明细并交易。")}
            </span>
            <span {...commitTip} style={{ display: "inline-flex", marginLeft: "auto" }}>
              <button
                type="button"
                className="ttd-btn ttd-parchment-disabled"
                disabled
                data-testid="btn-barter-tier1"
                style={{ minHeight: 34, opacity: 0.52, backgroundColor: "var(--ttd-lacquer-deep)", borderColor: "var(--ttd-brass-line)", color: "var(--ttd-gold-text)", cursor: "not-allowed" }}
              >
                {uiText(lang, `Trade Tier-1 (×${clampedQty})`, `Giao dịch Bậc 1 (×${clampedQty})`, `一阶交易 (×${clampedQty})`)}
              </button>
            </span>
          </div>
        ) : (
          <>
            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap", fontSize: "var(--ttd-text-small)", fontVariantNumeric: "tabular-nums" }}>
              <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                <strong>{activeEntry.item.name}</strong>
                <span>({activeEntry.side === "buy" ? uiText(lang, "Buy", "Mua", "购入") : uiText(lang, "Sell", "Bán", "出售")}):</span>
                <SpiritStoneAmount amount={quote.unitPrice} size={14} style={{ fontWeight: 700 }} />
                <button
                  type="button"
                  className="ttd-tooltip-link"
                  {...breakdownTip}
                  data-testid="btn-barter-t1-copy-breakdown"
                  onClick={copyBreakdown}
                  onKeyDown={(ev) => {
                    if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "c") {
                      ev.preventDefault();
                      copyBreakdown();
                    }
                  }}
                  style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-neg)", padding: 0 }}
                >
                  ({copiedBreakdown ? uiText(lang, "Copied!", "Đã chép!", "已复制！") : uiText(lang, "Breakdown · Ctrl+C", "Chi tiết · Ctrl+C", "明细 · Ctrl+C")})
                </button>
              </div>

              <div data-testid="barter-tier1-preview" style={{ color: quote.cargoFull || quote.afterPurse < 0 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)", fontWeight: 600 }}>
                {uiText(lang, "Total", "Tổng", "总计")}: {formatNum(quote.totalPrice, 0)} LT ({activeEntry.side === "buy" ? "+" : "−"}{quote.totalWt} wt) ·{" "}
                {uiText(lang, "After", "Sau", "交易后")}: {formatNum(quote.afterPurse, 0)} LT · {quote.afterWt}/{cargoCap} wt
              </div>
            </div>

            {natalConfirmArmed ? (
              <div
                data-testid="barter-t1-natal-confirm"
                style={{
                  display: "flex",
                  flexDirection: "column",
                  gap: 6,
                  padding: "8px 10px",
                  borderRadius: 2,
                  border: "2px solid var(--ttd-delta-neg)",
                  backgroundColor: "var(--ttd-parchment-well)",
                  fontSize: "var(--ttd-text-small)",
                }}
              >
                <strong style={{ color: "var(--ttd-delta-neg)" }}>
                  {uiText(lang, "Confirm Natal Bond Break", "Xác Nhận Phá Liên Kết Bản Mệnh", "确认斩断本命契约")}
                </strong>
                <div>
                  {uiText(
                    lang,
                    `Selling ${activeEntry.item.name} permanently breaks its unbound Natal Treasure bond!`,
                    `Bán ${activeEntry.item.name} sẽ phá vỡ vĩnh viễn liên kết Bản Mệnh Pháp Bảo!`,
                    `出售 ${activeEntry.item.name} 将永久斩断其本命法宝契约！`,
                  )}
                </div>
                <div style={{ display: "flex", gap: 8 }}>
                  <button ref={natalCancelRef} type="button" className="ttd-wood-btn" data-testid="btn-barter-t1-natal-cancel" onClick={() => setNatalConfirmArmed(false)}>
                    {uiText(lang, "Cancel", "Hủy", "取消")}
                  </button>
                  <button type="button" className="ttd-btn-gold" data-testid="btn-barter-t1-natal-confirm" onClick={handlePrimaryClick}>
                    {uiText(lang, "Confirm Sale", "Xác Nhận Bán", "确认出售")}
                  </button>
                </div>
              </div>
            ) : (
              <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
                <label style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-small)", fontWeight: 600 }}>
                  <span>{uiText(lang, "Qty:", "SL:", "数量：")}</span>
                  <button type="button" className="ttd-wood-btn" style={{ minWidth: 32, minHeight: 32 }} disabled={clampedQty <= 1} onClick={() => onChangeTier1Qty(Math.max(1, clampedQty - 1))} aria-label="Decrease Tier-1 quantity">−</button>
                  <input
                    type="number"
                    min={1}
                    max={maxQty}
                    value={clampedQty}
                    data-testid="barter-tier1-qty"
                    onChange={(ev) => onChangeTier1Qty(Math.max(1, Math.min(maxQty, Math.round(Number(ev.target.value) || 1))))}
                    style={{ width: 58, height: 32, textAlign: "center", borderRadius: 2, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-row-paper)", color: "var(--ttd-ink-dark)", fontWeight: 700 }}
                  />
                  <button type="button" className="ttd-wood-btn" style={{ minWidth: 32, minHeight: 32 }} disabled={clampedQty >= maxQty} onClick={() => onChangeTier1Qty(Math.min(maxQty, clampedQty + 1))} aria-label="Increase Tier-1 quantity">+</button>
                  {maxQty > 1 && (
                    <button type="button" className="ttd-wood-btn" style={{ minHeight: 32 }} onClick={() => onChangeTier1Qty(maxQty)}>
                      {uiText(lang, "Max", "Tối đa", "全部")}
                    </button>
                  )}
                </label>

                {quote.cargoFull && (
                  <button
                    type="button"
                    className="ttd-tooltip-link"
                    data-testid="btn-barter-t1-open-inventory"
                    style={{ fontSize: "var(--ttd-text-small)", fontWeight: 700 }}
                    onClick={() => navigateToWindow("inventory")}
                  >
                    {uiText(lang, "Open Inventory ›", "Mở Túi Đồ ›", "打开背包 ›")}
                  </button>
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
                    onClick={handlePrimaryClick}
                  >
                    {activeEntry.side === "buy"
                      ? uiText(lang, `Buy ${clampedQty} from ${partnerLabel} (${formatNum(quote.totalPrice, 0)} LT)`, `Mua ${clampedQty} từ ${partnerLabel} (${formatNum(quote.totalPrice, 0)} LT)`, `向${partnerLabel}购入 ${clampedQty} 件 (${formatNum(quote.totalPrice, 0)} 灵石)`)
                      : uiText(lang, `Sell ${clampedQty} to ${partnerLabel} (${formatNum(quote.totalPrice, 0)} LT)`, `Bán ${clampedQty} cho ${partnerLabel} (${formatNum(quote.totalPrice, 0)} LT)`, `向${partnerLabel}出售 ${clampedQty} 件 (${formatNum(quote.totalPrice, 0)} 灵石)`)}
                  </button>
                </span>
              </div>
            )}

            {commitRefusal !== null && (
              <div data-testid="barter-tier1-refusal" style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-delta-warn)" }}>
                {commitRefusal}
              </div>
            )}
          </>
        )}
      </section>
    </div>
  );
}
