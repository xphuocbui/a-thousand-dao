/**
 * v1 Economy tab for the Provinces window (`province_window.gd` parity):
 * - Per-good seasonal production cards with share gauges & `from_the_wilds` badge
 * - Clickable trade-good rows with specialty badge & rich hover tooltips jumping to `economy` `good:<id>`
 * - Secondary goods chip strip
 * - Infrastructure vs Usage meter (never punts with a disclaimer to World Economy)
 */

import type { ProvinceDetailView } from "@ttd/bridge-types";
import {
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatLt,
  formatNum,
  humanizeSlug,
  navigateToWindow,
  resolveBuildingIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { ECONOMY_CLASS_ICON_BY_CAT, resolveTradeGoodIconUrl } from "../economy/economy_helpers.js";
import { computeProvinceValues, deriveProvinceTradeGoods } from "./province_works_logic.js";

export interface ProvinceEconomyTabProps {
  readonly province: ProvinceDetailView;
  readonly lang: UiLang;
}

/** Normalizes provincial infrastructure meter onto a realistic `0..2500` scale (`W21-12-05`). */
export function computeProvinceInfraPct(infra: number): number {
  if (!Number.isFinite(infra) || infra <= 0) return 4;
  return Math.max(4, Math.min(100, (infra / 2500) * 100));
}

/** Displays per-good seasonal production cards, clickable good links, secondary goods, and Infra/Usage meter. */
export function ProvinceEconomyTab({ province, lang }: ProvinceEconomyTabProps) {
  const marketPlaces = province.places.filter((p) => p.has_market || p.kind.toLowerCase() === "market");
  const vals = computeProvinceValues(province);
  const infraRatioPct = Math.max(4, Math.min(100, (vals.infra / Math.max(1, vals.infraUsage)) * 100));
  const { primary, secondary } = deriveProvinceTradeGoods(province);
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
      {/* Per-Good Seasonal Production Cards */}
      <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 7 }} data-testid="province-goods-production">
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/ui/win_economy.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", letterSpacing: "0.06em", textTransform: "uppercase", color: "var(--ttd-ink-gilt)", whiteSpace: "nowrap" }}>
            {uiText(lang, "Seasonal Production", "Sản Lượng Theo Mùa", "季度产出")}
          </strong>
          <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
          <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, `Tax ${formatNum(province.tax_base, 1)}`, `Thuế ${formatNum(province.tax_base, 1)}`, `税基 ${formatNum(province.tax_base, 1)}`)}</span>
        </div>

        <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
          {primary.map((row) => {
            const name = uiText(lang, row.good.en, row.good.vi, row.good.zh);
            const tip = createTooltipTriggerProps<HTMLButtonElement>({
              entityKey: `ui:prov:good:${province.province_id}:${row.good.id}`,
              inlineFallback: buildInlineTooltip(
                `ui:prov:good:${province.province_id}:${row.good.id}`,
                name,
                `${uiText(lang, "Unit Value", "Đơn giá", "单价")}: ${formatLt(row.unitValueLt, lang)} · T${row.good.tier} · ${humanizeSlug(row.good.category)}${row.element ? ` · ${humanizeSlug(row.element)}` : ""} · ${row.fromWilds ? uiText(lang, "From the wilds", "Thu từ hoang dã", "采自荒野") : uiText(lang, "Provincial holdings", "Sản xuất tại châu", "州府领地产出")}`,
                uiText(lang, "Click to inspect in World Economy", "Nhấn để xem tại Kinh Tế Thế Giới", "点击于天下经济中查看"),
              ),
            });
            return (
              <button
                key={row.good.id}
                type="button"
                data-testid={`province-good-row-${row.good.id}`}
                onClick={() => navigateToWindow("economy", `good:${row.good.id}`, "goods")}
                {...tip}
                style={{
                  display: "flex",
                  flexDirection: "column",
                  gap: 4,
                  padding: "6px 8px",
                  borderRadius: 2,
                  border: "1px solid var(--ttd-parchment-border)",
                  backgroundColor: "var(--ttd-row-paper)",
                  color: "var(--ttd-ink-dark)",
                  textAlign: "left",
                  cursor: "pointer",
                }}
              >
                <div style={{ display: "flex", alignItems: "center", gap: 7 }}>
                  <img
                    src={resolveTradeGoodIconUrl(row.good.id)}
                    alt={name}
                    width={24}
                    height={24}
                    decoding="sync"
                    onError={(ev) => {
                      const fb = ECONOMY_CLASS_ICON_BY_CAT[row.good.category];
                      if (!ev.currentTarget.src.endsWith(fb)) ev.currentTarget.src = fb;
                    }}
                    style={{ objectFit: "contain", flexShrink: 0 }}
                  />
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                      <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-link)" }}>{name}</strong>
                      {row.isSpecialty && (
                        <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-ink-gilt)", fontWeight: 700 }}>
                          {uiText(lang, "Specialty", "Đặc sản", "特产")}
                        </span>
                      )}
                      {row.fromWilds && (
                        <span style={{ ...PILL_BADGE_STYLE, color: "var(--ttd-ink-muted)" }}>
                          {uiText(lang, "From the wilds", "Hoang dã", "荒野采集")}
                        </span>
                      )}
                    </div>
                  </div>
                  <div style={{ textAlign: "right", fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
                    <strong style={{ color: "var(--ttd-ink-gilt)" }}>{formatNum(row.outputUnits, 0)}/s</strong>
                    <div style={{ color: "var(--ttd-ink-muted)" }}>{row.sharePct}%</div>
                  </div>
                </div>
                <div className="ttd-kit-bar-trough" style={{ height: 5 }}>
                  <div style={{ width: `${Math.max(6, Math.min(100, row.sharePct))}%`, height: "100%", backgroundColor: row.isSpecialty ? "var(--ttd-brass-bright)" : "var(--ttd-jade)" }} />
                </div>
              </button>
            );
          })}
        </div>

        {/* Secondary Goods Chip Strip */}
        {secondary.length > 0 && (
          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 5 }} data-testid="province-secondary-goods">
            <span style={{ ...SUBTLE_LABEL_STYLE, marginRight: 2 }}>
              {uiText(lang, "Secondary:", "Phụ sản:", "副产：")}
            </span>
            {secondary.map((g) => {
              const name = uiText(lang, g.en, g.vi, g.zh);
              return (
                <button
                  key={g.id}
                  type="button"
                  className="ttd-wood-btn"
                  style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)", gap: 4 }}
                  data-testid={`province-secondary-good-${g.id}`}
                  onClick={() => navigateToWindow("economy", `good:${g.id}`, "goods")}
                >
                  <img src={resolveTradeGoodIconUrl(g.id)} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                  {name}
                </button>
              );
            })}
          </div>
        )}
      </section>

      {/* Infrastructure vs Usage Meter & Markets */}
      <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 7 }}>
        <div style={{ display: "flex", flexDirection: "column", gap: 4 }} data-testid="province-infra-usage-meter">
          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
            <span style={{ color: "var(--ttd-ink-muted)", display: "inline-flex", alignItems: "center", gap: 5 }}>
              {uiText(lang, "Infrastructure vs Usage", "Hạ tầng / Nhu cầu sử dụng", "基建与负荷")}
              {vals.isCoastal && (
                <span data-testid="province-economy-coastal-badge" style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-el-water)", color: "var(--ttd-el-water)", fontWeight: 700 }}>
                  {uiText(lang, "Coastal", "Ven Biển", "沿海")}
                </span>
              )}
            </span>
            <strong style={{ color: vals.infraOverloaded ? "var(--ttd-cinnabar-light)" : "var(--ttd-ink-gilt)" }}>
              {formatNum(vals.infra, 1)} / {formatNum(vals.infraUsage, 1)} · {uiText(lang, `Access ${vals.accessPct}%`, `Thông thương ${vals.accessPct}%`, `通达 ${vals.accessPct}%`)}
            </strong>
          </div>
          {vals.infraOverloaded && (
            <div
              data-testid="province-infra-overload-badge"
              style={{
                padding: "3px 7px",
                borderRadius: 2,
                border: "1px solid var(--ttd-cinnabar-light)",
                backgroundColor: "var(--ttd-delta-bad-bg)",
                color: "var(--ttd-cinnabar-light)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 700,
              }}
            >
              {uiText(
                lang,
                `Overloaded Infrastructure (${formatNum(vals.infraUsage, 1)} > ${formatNum(vals.infra, 1)}) · ${vals.infraSurchargeMult.toFixed(2)}× build surcharge`,
                `Quá tải hạ tầng (${formatNum(vals.infraUsage, 1)} > ${formatNum(vals.infra, 1)}) · Phụ phí xây dựng ${vals.infraSurchargeMult.toFixed(2)}×`,
                `基建超载（${formatNum(vals.infraUsage, 1)} > ${formatNum(vals.infra, 1)}）· 建筑造价 ${vals.infraSurchargeMult.toFixed(2)}×`,
              )}
            </div>
          )}
          <div className="ttd-kit-bar-trough" style={{ height: 8 }}>
            <div
              style={{
                width: `${infraRatioPct.toFixed(0)}%`,
                height: "100%",
                backgroundColor: vals.infraOverloaded ? "var(--ttd-cinnabar-light)" : "var(--ttd-brass-bright)",
              }}
            />
          </div>
        </div>

        {marketPlaces.length > 0 && (
          <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
            {marketPlaces.map((mp) => (
              <button key={mp.id} type="button" className="ttd-wood-btn" onClick={() => navigateToWindow("market", mp.id)}>
                <img src="/assets/icons/ui/bubble_market.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                {mp.name}
              </button>
            ))}
          </div>
        )}

        {ecoBuildings.length > 0 && (
          <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
            {ecoBuildings.map((b) => (
              <span key={b.id} style={{ ...PILL_BADGE_STYLE, gap: 4 }}>
                <img src={resolveBuildingIcon(b.id)} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
                {b.name} Lv.{b.level}
              </span>
            ))}
          </div>
        )}

        <div style={{ display: "flex", justifyContent: "flex-end" }}>
          <button type="button" className="ttd-wood-btn" data-testid="btn-province-world-economy" onClick={() => navigateToWindow("economy")}>
            <img src="/assets/icons/ui/win_economy.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, "World Economy ›", "Kinh tế thiên hạ ›", "天下经济 ›")}
          </button>
        </div>
      </section>
    </div>
  );
}
