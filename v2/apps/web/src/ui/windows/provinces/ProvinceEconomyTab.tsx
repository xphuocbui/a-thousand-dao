/**
 * v1 Economy tab for the Provinces window: honest live production/tax/infra
 * summary from `ProvinceDetailView`, infrastructure meter, market access status,
 * and `"World Economy ›"` navigation button (zero fabricated seed output).
 */

import type { ProvinceDetailView } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatNum,
  navigateToWindow,
  resolveBuildingIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";

export interface ProvinceEconomyTabProps {
  readonly province: ProvinceDetailView;
  readonly lang: UiLang;
}

/** Normalizes provincial infrastructure meter onto a realistic `0..2500` scale (`W21-12-05`). */
export function computeProvinceInfraPct(infra: number): number {
  if (!Number.isFinite(infra) || infra <= 0) return 4;
  return Math.max(4, Math.min(100, (infra / 2500) * 100));
}

/** Displays live provincial economy metrics and links to the World Economy ledger. */
export function ProvinceEconomyTab({ province, lang }: ProvinceEconomyTabProps) {
  const marketPlaces = province.places.filter((p) => p.has_market || p.kind.toLowerCase() === "market");
  const infraPct = computeProvinceInfraPct(province.infra);
  const ecoBuildings = province.buildings.filter((b) => {
    const k = b.id.toLowerCase();
    return (
      k.includes("market") ||
      k.includes("road") ||
      k.includes("mine") ||
      k.includes("field") ||
      k.includes("grove") ||
      k.includes("granary") ||
      k.includes("caravan") ||
      k.includes("storehouse")
    );
  });

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="province-economy-tab">
      <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 8 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/ui/win_economy.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          <strong
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-small)",
              letterSpacing: "0.06em",
              textTransform: "uppercase",
              color: "var(--ttd-ink-gilt)",
              whiteSpace: "nowrap",
            }}
          >
            {uiText(lang, "Provincial Output & Trade", "Sản Lượng & Giao Thương", "州府产出与贸易")}
          </strong>
          <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
        </div>

        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
          <div style={{ padding: "6px 8px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)" }}>
            <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Tax & Output Base", "Cơ sở thuế sản", "税产基数")}</span>
            <div style={{ fontSize: "var(--ttd-text-body)", fontWeight: 700, color: "var(--ttd-ink-gilt)", marginTop: 2 }}>
              {formatNum(province.tax_base, 1)}
            </div>
          </div>
          <div style={{ padding: "6px 8px", borderRadius: 2, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-base)" }}>
            <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Local Markets", "Phường thị", "本地坊市")}</span>
            <div style={{ fontSize: "var(--ttd-text-body)", fontWeight: 700, color: "var(--ttd-ink-dark)", marginTop: 2 }}>
              {marketPlaces.length}
            </div>
          </div>
        </div>

        <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
          <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Infrastructure & Road Access", "Hạ tầng & thông thương", "基建与通达度")}
            </span>
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{formatNum(province.infra, 2)}</strong>
          </div>
          <div className="ttd-kit-bar-trough" style={{ height: 8 }}>
            <div style={{ width: `${infraPct.toFixed(0)}%`, height: "100%", backgroundColor: "var(--ttd-brass-bright)" }} />
          </div>
        </div>

        {marketPlaces.length > 0 && (
          <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
            {marketPlaces.map((mp) => (
              <button
                key={mp.id}
                type="button"
                className="ttd-wood-btn"
                onClick={() => navigateToWindow("market", mp.id)}
              >
                <img src="/assets/icons/ui/bubble_market.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                {mp.name}
              </button>
            ))}
          </div>
        )}
      </section>

      <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/buildings/market_hall.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
          <strong
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-small)",
              letterSpacing: "0.05em",
              textTransform: "uppercase",
              color: "var(--ttd-ink-gilt)",
              whiteSpace: "nowrap",
            }}
          >
            {uiText(lang, "Economic Works", "Công Trình Kinh Tế", "经济建筑")}
          </strong>
          <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
        </div>

        {ecoBuildings.length > 0 ? (
          <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
            {ecoBuildings.map((b) => (
              <span key={b.id} style={{ ...PILL_BADGE_STYLE, gap: 4 }}>
                <img src={resolveBuildingIcon(b.id)} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
                {b.name} Lv.{b.level}
              </span>
            ))}
          </div>
        ) : (
          <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "No specialized trade works built yet.", "Chưa có công trình giao thương chuyên biệt.", "暂未兴建专职商贸建筑。")}
          </div>
        )}

        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
          {uiText(
            lang,
            "Per-good seasonal ledger details are tracked in the continental World Economy ledger.",
            "Chi tiết sản lượng theo từng loại hàng được ghi trong Kinh Tế Thiên Hạ.",
            "各类货物季度产销明细请于天下经济录中查阅。",
          )}
        </div>

        <div style={{ display: "flex", justifyContent: "flex-end" }}>
          <button
            type="button"
            className="ttd-wood-btn"
            data-testid="btn-province-world-economy"
            onClick={() => navigateToWindow("economy")}
          >
            <img src="/assets/icons/ui/win_economy.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, "World Economy ›", "Kinh tế thiên hạ ›", "天下经济 ›")}
          </button>
        </div>
      </section>
    </div>
  );
}
