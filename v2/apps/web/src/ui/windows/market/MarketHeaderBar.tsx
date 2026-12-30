/**
 * Frameless v1 `header_meta_bar` for the Market window (`V12` `MKT-05`).
 *
 * Keeps `market-name`, `market-status-badge`, `market-remote-badge`,
 * `market-location-pending-badge`, `market-carry-weight`, and `market-player-balance`
 * visible directly on warm parchment while matching v1 `17_market.png` Pool, Cargo,
 * Purse, `World Economy ›`, `1,000` stone-format toggle, and conditional `Claim (N)` controls.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { SpiritStoneAmount, navigateToWindow, type UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  formatMarketStones,
  trMarket,
  type MarketStoneFormat,
} from "./market_helpers.js";

export interface MarketHeaderBarProps {
  readonly marketTitle: string;
  readonly tierRangeLabel: string;
  readonly isMarketOpen: boolean;
  readonly isRemoteMarket: boolean;
  readonly locationPending: boolean;
  readonly poolBalanceLt: number;
  readonly playerBalanceLt: number;
  readonly carryWeight: number;
  readonly cargoCap: number;
  readonly cargoVerified: boolean;
  readonly stoneFormat: MarketStoneFormat;
  readonly onToggleStoneFormat: () => void;
  readonly claimBoxCount?: number;
  readonly claimBoxOpen?: boolean;
  readonly canClaimHere?: boolean;
  readonly onClaimBox?: () => void;
  readonly onToggleClaimBox?: () => void;
  readonly busyCmd?: boolean;
  readonly lang: UiLang;
}

/** Frameless parchment status strip matching v1 `market_window.gd:932-1126`. */
export function MarketHeaderBar({
  marketTitle,
  tierRangeLabel,
  isMarketOpen,
  isRemoteMarket,
  locationPending,
  poolBalanceLt,
  playerBalanceLt,
  carryWeight,
  cargoCap,
  cargoVerified,
  stoneFormat,
  onToggleStoneFormat,
  claimBoxCount = 0,
  claimBoxOpen = false,
  canClaimHere = false,
  onClaimBox,
  onToggleClaimBox,
  busyCmd = false,
  lang,
}: MarketHeaderBarProps) {
  const fmtTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:market:stone_format",
    placement: "bottom-left",
    inlineFallback: buildInlineTooltip(
      "ui:market:stone_format",
      trMarket(lang, "Spirit Stone Display Format", "Định dạng hiển thị linh thạch", "灵石显示格式"),
      trMarket(
        lang,
        "Switch between grouped plain numbers (1,000) and graded denomination format (High / Mid / Low).",
        "Chuyển giữa số nguyên nhóm (1,000) và định dạng phân phẩm (Thượng / Trung / Hạ).",
        "在千分位数字（1,000）与品阶换算显示间切换。",
      ),
    ),
  });
  const cargoTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:market:cargo_weight",
    disabled: cargoVerified,
    placement: "bottom-left",
    inlineFallback: buildInlineTooltip(
      "ui:market:cargo_weight",
      trMarket(lang, "Estimated Cargo Weight", "Ước tính hành lý", "负重估算"),
      trMarket(lang, "Estimated locally from satchel (verified by server on trade).", "Ước tính cục bộ từ hành trang (máy chủ kiểm tra khi giao dịch).", "本地估算载重（交易时由服务器校验）。"),
    ),
  });

  return (
    <div
      style={{
        display: "flex",
        flexWrap: "wrap",
        alignItems: "center",
        gap: 6,
        rowGap: 4,
        minHeight: 28,
        padding: "1px 4px",
        fontSize: "var(--ttd-text-xs)",
        fontVariantNumeric: "tabular-nums",
        color: "var(--ttd-ink-dark)",
      }}
    >
      <span
        data-testid="market-name"
        style={{
          display: "inline-flex",
          alignItems: "center",
          gap: 4,
          fontFamily: "var(--ttd-font-heading)",
          fontSize: "var(--ttd-text-small)",
          fontWeight: 700,
          color: "var(--ttd-ink-dark)",
          whiteSpace: "nowrap",
          maxWidth: 210,
          overflow: "hidden",
          textOverflow: "ellipsis",
        }}
      >
        <img src="/assets/map/symbols/market.png" alt="" width={14} height={14} style={{ objectFit: "contain", flexShrink: 0 }} />
        <span style={{ overflow: "hidden", textOverflow: "ellipsis" }}>{marketTitle}{tierRangeLabel}</span>
      </span>

      <span
        data-testid="market-status-badge"
        style={{
          padding: "1px 6px",
          borderRadius: 2,
          border: `1px solid ${isMarketOpen ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)"}`,
          backgroundColor: isMarketOpen ? "var(--ttd-delta-good-bg)" : "var(--ttd-delta-bad-bg)",
          color: isMarketOpen ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)",
          fontSize: "var(--ttd-text-xs)",
          fontWeight: 700,
        }}
      >
        {isMarketOpen ? trMarket(lang, "Open", "Mở cửa", "营业中") : trMarket(lang, "Closed", "Đóng cửa", "已歇业")}
      </span>

      {locationPending ? (
        <span
          data-testid="market-location-pending-badge"
          style={{
            padding: "1px 6px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-well)",
            color: "var(--ttd-ink-muted)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 600,
          }}
        >
          {trMarket(lang, "Checking...", "Đang kiểm tra...", "核验位置...")}
        </span>
      ) : isRemoteMarket ? (
        <span
          data-testid="market-remote-badge"
          style={{
            padding: "1px 6px",
            borderRadius: 2,
            border: "1px solid var(--ttd-sepia-line)",
            backgroundColor: "var(--ttd-parchment-well)",
            color: "var(--ttd-ink-muted)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 700,
          }}
        >
          {trMarket(lang, "Remote Read-Only", "Ở xa (chỉ đọc)", "远程只读")}
        </span>
      ) : null}

      <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: "var(--ttd-ink-dark)" }}>
        <span style={{ color: "var(--ttd-ink-gilt)" }}>{trMarket(lang, "Pool:", "Quỹ:", "公池：")}</span>
        <SpiritStoneAmount amount={formatMarketStones(poolBalanceLt, stoneFormat, lang)} size={15} style={{ fontWeight: 700 }} />
      </span>

      <button
        type="button"
        {...cargoTip}
        data-testid="market-carry-weight"
        onClick={() => navigateToWindow("inventory")}
        style={{
          display: "inline-flex",
          alignItems: "center",
          gap: 4,
          background: "none",
          border: "none",
          padding: "2px 4px",
          color: "var(--ttd-ink-gilt)",
          fontFamily: "var(--ttd-font-body)",
          fontSize: "var(--ttd-text-small)",
          fontWeight: 600,
          textDecoration: "underline",
          textUnderlineOffset: 2,
          cursor: "pointer",
        }}
      >
        <img src="/assets/icons/ui/win_inventory.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
        {trMarket(lang, "Cargo:", "Hành lý:", "负重：")}{" "}
        {cargoVerified ? `${carryWeight}/${cargoCap} wt ›` : `~${carryWeight}/${cargoCap} wt ›`}
      </button>

      <div style={{ marginLeft: "auto", display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
        <span
          data-testid="market-player-balance"
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 3,
            color: "var(--ttd-ink-dark)",
            fontWeight: 700,
            fontSize: "var(--ttd-text-xs)",
          }}
        >
          <span style={{ color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>{trMarket(lang, "Purse:", "Túi:", "灵石：")}</span>
          <SpiritStoneAmount amount={formatMarketStones(playerBalanceLt, stoneFormat, lang)} size={14} style={{ fontWeight: 700 }} />
        </span>

        <button
          type="button"
          className="ttd-wood-btn"
          style={{ minHeight: 24, padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => navigateToWindow("economy")}
        >
          <img src="/assets/icons/ui/win_economy.png" alt="" width={13} height={13} decoding="sync" style={{ objectFit: "contain" }} />
          {trMarket(lang, "World Economy ›", "Kinh Tế ›", "天下经济 ›")}
        </button>

        <button
          type="button"
          className="ttd-wood-btn"
          {...fmtTip}
          data-testid="btn-market-stone-format"
          style={{ minHeight: 24, padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }}
          onClick={onToggleStoneFormat}
        >
          <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
          {stoneFormat === "plain"
            ? trMarket(lang, "Fmt: 1,000", "Kiểu: 1,000", "格式: 1,000")
            : trMarket(lang, "Fmt: Graded", "Kiểu: Phẩm cấp", "格式: 品阶")}
        </button>

        {claimBoxCount > 0 && (onToggleClaimBox !== undefined || onClaimBox !== undefined) && (
          <button
            type="button"
            className="ttd-wood-btn"
            aria-expanded={onToggleClaimBox !== undefined ? claimBoxOpen : undefined}
            disabled={onToggleClaimBox === undefined && (busyCmd || !canClaimHere)}
            data-testid="btn-market-header-claim"
            style={{
              minHeight: 30,
              fontSize: "var(--ttd-text-small)",
              borderColor: claimBoxOpen ? "var(--ttd-brass-bright)" : undefined,
            }}
            onClick={onToggleClaimBox ?? onClaimBox}
          >
            {trMarket(
              lang,
              `Claim Box (${claimBoxCount})`,
              `Hòm Lưu (${claimBoxCount})`,
              `拍品箱 (${claimBoxCount})`,
            )}
          </button>
        )}
      </div>
    </div>
  );
}
