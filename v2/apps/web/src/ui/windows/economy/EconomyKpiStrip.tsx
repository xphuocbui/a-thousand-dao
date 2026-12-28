/**
 * Single-row 1×4 bronze-icon KPI strip matching v1 `economy_window.gd:816-905` (`V13` E5, `W21-11-11`).
 * Strictly zero raw `#hex` literals — consumes `rosewood.css` / `panel_v1_clone.css` vars.
 */

import type { CSSProperties, ReactNode } from "react";
import type { EconomyDetailView } from "@ttd/bridge-types";
import { buildInlineTooltip, useTooltipTrigger } from "../../tooltip/use_tooltip_trigger.js";
import {
  SUBTLE_LABEL_STYLE,
  formatLt,
  formatNum,
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  ECONOMY_ACCESS_ICON,
  ECONOMY_LT_URL,
  ECONOMY_MARKET_ICON,
  ECONOMY_SPECIALTY_ICON,
} from "./economy_helpers.js";

const STRIP_GRID_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "repeat(4, minmax(0, 1fr))",
  gap: 6,
  fontVariantNumeric: "tabular-nums",
};

const TILE_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 7,
  padding: "6px 8px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-base)",
  minWidth: 0,
};

const ICON_SOCKET_STYLE: CSSProperties = {
  width: 28,
  height: 28,
  flexShrink: 0,
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-bg)",
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
};

const VALUE_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-small)",
  fontWeight: 700,
  color: "var(--ttd-ink-dark)",
  overflow: "hidden",
  textOverflow: "ellipsis",
  whiteSpace: "nowrap",
};

export interface EconomyKpiStripProps {
  readonly data: EconomyDetailView;
  readonly formulaHGapText: string;
  readonly localMarketName: string | null;
  readonly ledgerStatusNode: ReactNode;
  readonly lang: UiLang;
}

/** Renders the 4 bronze-icon summary tiles above the dark Economy tab strip. */
export function EconomyKpiStrip({
  data,
  formulaHGapText,
  localMarketName,
  ledgerStatusNode,
  lang,
}: EconomyKpiStripProps) {
  const playerSpread =
    data.player_market_id
      ? (data.spreads.find((s) => s.market_id === data.player_market_id) ?? data.spreads[0] ?? null)
      : (data.spreads[0] ?? null);
  const marketLabel = localMarketName ?? playerSpread?.label ?? "—";
  const marketIndexText = playerSpread !== null ? `${formatNum(playerSpread.price_index, 2)}x` : "—";
  const marketsSectsText = uiText(
    lang,
    `${data.market_count} Markets · ${data.sect_treasury_count} Sects`,
    `${data.market_count} Chợ · ${data.sect_treasury_count} Tông`,
    `${data.market_count} 坊市 · ${data.sect_treasury_count} 宗门`,
  );

  const supplyTip = useTooltipTrigger({
    entityKey: "ui:economy:kpi:supply",
    inlineFallback: buildInlineTooltip(
      "ui:economy:kpi:supply",
      uiText(lang, "World Money Supply", "Tổng Cung Linh Thạch", "天下灵石总供给"),
      `${uiText(lang, "Formula H Gap", "Sai số H", "公式H误差")}: ${formulaHGapText}`,
      formatLt(data.total_money_m, lang),
    ),
  });
  const countTip = useTooltipTrigger({
    entityKey: "ui:economy:kpi:counts",
    inlineFallback: buildInlineTooltip(
      "ui:economy:kpi:counts",
      uiText(lang, "Active Markets & Sects", "Phường Thị & Tông Môn", "活跃坊市与宗门"),
      uiText(
        lang,
        `${data.market_count} regional markets and ${data.sect_treasury_count} sect treasuries are tracked in MoneyLedger.`,
        `${data.market_count} phường thị và ${data.sect_treasury_count} ngân khố tông môn đang lưu thông.`,
        `当前账本追踪 ${data.market_count} 个活跃坊市与 ${data.sect_treasury_count} 个宗门国库。`,
      ),
      marketsSectsText,
    ),
  });
  const purseTip = useTooltipTrigger({
    entityKey: "ui:economy:kpi:purse",
    inlineFallback: buildInlineTooltip(
      "ui:economy:kpi:purse",
      uiText(lang, "Player Purse", "Túi Linh Thạch", "玩家私库"),
      uiText(
        lang,
        "Liquid Spirit Stones available for trading, auctions, and upkeep.",
        "Linh thạch khả dụng để giao dịch, đấu giá và duy trì động phủ.",
        "当前可用于交易、竞拍与日常维护的可用灵石。",
      ),
      formatLt(data.player_balance, lang),
    ),
  });
  const marketTip = useTooltipTrigger({
    entityKey: "ui:economy:kpi:market",
    inlineFallback: buildInlineTooltip(
      "ui:economy:kpi:market",
      uiText(lang, "Your Market Index", "Chỉ Số Phường Thị", "所在坊市物价指数"),
      uiText(
        lang,
        `Reference venue: ${marketLabel}. Index above 1.00x indicates scarcity; below 1.00x indicates surplus.`,
        `Phường thị tham chiếu: ${marketLabel}. Trên 1.00x là khan hiếm; dưới 1.00x là dồi dào.`,
        `参考坊市：${marketLabel}。高于 1.00x 表示紧缺，低于 1.00x 表示充裕。`,
      ),
      marketIndexText,
    ),
  });

  return (
    <div style={STRIP_GRID_STYLE} data-testid="economy-kpi-strip">
      <div style={TILE_STYLE} {...supplyTip}>
        <span style={ICON_SOCKET_STYLE}>
          <img src={ECONOMY_LT_URL} alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
            {uiText(lang, "World Output", "Tổng cung (M)", "总供给 (M)")}
          </div>
          <div style={{ display: "flex", alignItems: "baseline", gap: 4, minWidth: 0 }}>
            <div style={{ ...VALUE_STYLE, flex: 1 }} data-testid="economy-total-m">
              {formatLt(data.total_money_m, lang)}
            </div>
            {ledgerStatusNode}
          </div>
          <span className="ttd-sr-only" data-testid="economy-formula-h-gap">
            {formulaHGapText}
          </span>
        </div>
      </div>

      <div style={TILE_STYLE} {...countTip}>
        <span style={ICON_SOCKET_STYLE}>
          <img src={ECONOMY_MARKET_ICON} alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
            {uiText(lang, "Markets & Sects", "Chợ · Tông môn", "坊市 · 宗门")}
          </div>
          <div style={VALUE_STYLE}>
            {marketsSectsText}
          </div>
        </div>
      </div>

      <div style={TILE_STYLE} {...purseTip}>
        <span style={ICON_SOCKET_STYLE}>
          <img src={ECONOMY_SPECIALTY_ICON} alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
            {uiText(lang, "Player Purse", "Túi người chơi", "玩家私库")}
          </div>
          <div style={VALUE_STYLE}>{formatLt(data.player_balance, lang)}</div>
        </div>
      </div>

      <div style={TILE_STYLE} {...marketTip}>
        <span style={ICON_SOCKET_STYLE}>
          <img src={ECONOMY_ACCESS_ICON} alt="" aria-hidden="true" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ ...SUBTLE_LABEL_STYLE, color: "var(--ttd-ink-sepia)", whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis" }}>
            {uiText(lang, "Your Market", "Phường thị gần", "所在坊市")}
          </div>
          <div style={{ display: "flex", alignItems: "baseline", gap: 4, minWidth: 0 }}>
            <span style={{ ...VALUE_STYLE, flexShrink: 0 }}>
              {marketIndexText}
            </span>
            <span
              style={{
                fontSize: "var(--ttd-text-xs)",
                color: "var(--ttd-ink-sepia)",
                overflow: "hidden",
                textOverflow: "ellipsis",
                whiteSpace: "nowrap",
              }}
            >
              {marketLabel}
            </span>
          </div>
        </div>
      </div>
    </div>
  );
}
