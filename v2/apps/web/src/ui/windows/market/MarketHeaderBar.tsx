/**
 * Extracted Market top status ribbon separating Market Status (Open/Closed) from
 * Remote Read-Only state (RC508-P1-37), keeping `market/route.tsx` well under 500 LOC.
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { formatLt, navigateToWindow, type UiLang } from "../../components/index.js";
import { trMarket } from "./market_helpers.js";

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
  readonly lang: UiLang;
}

/** Top Market summary bar displaying market open status, remote badge, pool, cargo weight & balance. */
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
  lang,
}: MarketHeaderBarProps) {
  return (
    <div
      style={{
        display: "flex",
        flexWrap: "wrap",
        alignItems: "center",
        gap: 6,
        padding: "4px 7px",
        borderRadius: 3,
        border: "1px solid var(--ttd-parchment-border)",
        backgroundColor: "var(--ttd-parchment-card)",
        fontSize: "var(--ttd-text-xs)",
        fontVariantNumeric: "tabular-nums",
      }}
    >
      <img src="/assets/map/symbols/market.png" alt="" width={18} height={18} style={{ borderRadius: 2, objectFit: "contain" }} />
      <strong
        data-testid="market-name"
        style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", whiteSpace: "nowrap" }}
      >
        {marketTitle}{tierRangeLabel}
      </strong>
      <span
        data-testid="market-status-badge"
        style={{
          padding: "1px 6px",
          borderRadius: 2,
          border: `1px solid ${isMarketOpen ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)"}`,
          backgroundColor: isMarketOpen ? "var(--ttd-delta-pos-bg)" : "var(--ttd-parchment-recess)",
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
            backgroundColor: "var(--ttd-parchment-recess)",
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
            backgroundColor: "var(--ttd-parchment-recess)",
            color: "var(--ttd-ink-muted)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 700,
          }}
        >
          {trMarket(lang, "Remote Read-Only", "Ở xa (chỉ đọc)", "远程只读")}
        </span>
      ) : null}
      <span style={{ color: "var(--ttd-ink-muted)" }}>
        {trMarket(lang, "Pool:", "Quỹ:", "公池：")} <strong style={{ color: "var(--ttd-ink-dark)" }}>{formatLt(poolBalanceLt)}</strong>
      </span>
      <div style={{ marginLeft: "auto", display: "flex", alignItems: "center", gap: 4 }}>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          data-testid="market-carry-weight"
          title={
            cargoVerified
              ? undefined
              : trMarket(lang, "Estimated locally from satchel (verified by server on trade).", "Ước tính cục bộ từ hành trang (máy chủ kiểm tra khi giao dịch).", "本地估算载重（交易时由服务器校验）。")
          }
          onClick={() => navigateToWindow("inventory")}
          style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 6px" }}
        >
          {cargoVerified ? `${carryWeight}/${cargoCap} wt ›` : `~${carryWeight}/${cargoCap} wt ›`}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-active"
          style={{ fontSize: "var(--ttd-text-xs)", padding: "2px 7px", display: "inline-flex", alignItems: "center", gap: 4 }}
          onClick={() => navigateToWindow("economy")}
        >
          <img src="/assets/icons/ui/win_economy.png" alt="" width={12} height={12} style={{ objectFit: "contain" }} />
          {trMarket(lang, "World Economy ›", "Kinh Tế ›", "天下经济 ›")}
        </button>
        <span
          data-testid="market-player-balance"
          style={{
            display: "inline-flex",
            alignItems: "center",
            gap: 3,
            padding: "2px 7px",
            borderRadius: 3,
            border: "1px solid var(--ttd-brass-bright)",
            backgroundColor: "var(--ttd-tab-active-bg)",
            color: "var(--ttd-gold-tab)",
            fontWeight: 700,
            fontSize: "var(--ttd-text-xs)",
          }}
        >
          <img src="/assets/icons/hud/res_linh_thach.png" alt="" width={12} height={12} style={{ objectFit: "contain" }} />
          {formatLt(playerBalanceLt)}
        </span>
      </div>
    </div>
  );
}
