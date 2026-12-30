/**
 * v1 Overview tab, Hero Banner, and 2x2 KPI Strip (`Population`, `Development`,
 * `Access %`, `Main Good`) with hover tooltips for the Provinces window (`province_window.gd` parity).
 */

import type { ProvinceDetailView, ProvincePlaceDto } from "@ttd/bridge-types";
import {
  EntityLink,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  formatLt,
  formatNum,
  humanizeSlug,
  resolveBuildingIcon,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import {
  formatBiomeLabel,
  type StaticProvinceMeta,
} from "../../overlays/world_static_atlas.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { resolveTradeGoodIconUrl } from "../economy/economy_helpers.js";
import { computeProvinceValues, deriveProvinceTradeGoods } from "./province_works_logic.js";

export interface ProvinceOverviewTabProps {
  readonly province: ProvinceDetailView;
  readonly staticMeta: StaticProvinceMeta | null;
  readonly seatPlace: ProvincePlaceDto | null;
  readonly atSeatPlace: boolean;
  readonly playerInProvince: boolean;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onTravelSeat: () => void;
  readonly onExploreProvince: () => void;
}

/** Renders v1's OVERVIEW prose inset, Land biome shares, and quick Travel/Explore actions. */
export function ProvinceOverviewTab({
  province,
  staticMeta,
  seatPlace,
  atSeatPlace,
  playerInProvince,
  busy,
  lang,
  onTravelSeat,
  onExploreProvince,
}: ProvinceOverviewTabProps) {
  const landShares = Object.entries(staticMeta?.land ?? {})
    .filter(([, share]) => Number.isFinite(share) && share > 0.005)
    .sort((a, b) => b[1] - a[1]);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="province-overview-tab">
      <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/ui/win_provinces.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", letterSpacing: "0.06em", textTransform: "uppercase", color: "var(--ttd-ink-gilt)", whiteSpace: "nowrap" }}>
            {uiText(lang, "Overview", "Tổng quan", "总览")}
          </strong>
          <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
        </div>
        <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", lineHeight: 1.5, color: "var(--ttd-ink-dark)" }}>
          {staticMeta !== null && staticMeta.lore.length > 0
            ? staticMeta.lore
            : uiText(
                lang,
                `${province.name} lies in ${province.region_name || province.region_id}, containing ${province.places.length} recorded spirit sites and ${province.buildings.length} constructed works.`,
                `${province.name} nằm tại ${province.region_name || province.region_id}, có ${province.places.length} địa danh linh địa và ${province.buildings.length} kiến trúc.`,
                `${province.name}位于${province.region_name || province.region_id}，辖有${province.places.length}处灵地与${province.buildings.length}座建筑。`,
              )}
        </p>
      </section>

      {landShares.length > 0 && (
        <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }} data-testid="province-land-breakdown">
          <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
            <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
            <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", letterSpacing: "0.06em", textTransform: "uppercase", color: "var(--ttd-ink-gilt)", whiteSpace: "nowrap" }}>
              {uiText(lang, "Land", "Địa hình", "地貌")}
            </strong>
            <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
          </div>
          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {landShares.map(([biome, share]) => {
              const pct = Math.round(share * 100);
              return (
                <div key={biome} style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr) 72px 42px", alignItems: "center", gap: 8, fontSize: "var(--ttd-text-compact)", fontVariantNumeric: "tabular-nums" }}>
                  <span style={{ color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{formatBiomeLabel(biome, lang)}</span>
                  <div className="ttd-kit-bar-trough" style={{ height: 7 }}>
                    <div style={{ width: `${Math.min(100, Math.max(4, pct))}%`, height: "100%", backgroundColor: "var(--ttd-brass-bright)" }} />
                  </div>
                  <strong style={{ textAlign: "right", color: "var(--ttd-ink-gilt)" }}>{pct} %</strong>
                </div>
              );
            })}
          </div>
        </section>
      )}

      <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 7 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/buildings/road.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", letterSpacing: "0.05em", textTransform: "uppercase", color: "var(--ttd-ink-gilt)", whiteSpace: "nowrap" }}>
            {uiText(lang, "Infrastructure & Actions", "Hạ tầng & Hành động", "基建与行动")}
          </strong>
          <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
        </div>

        <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }}>
          {province.buildings.slice(0, 6).map((b) => (
            <span key={b.id} style={{ ...PILL_BADGE_STYLE, gap: 4 }}>
              <img src={resolveBuildingIcon(b.id)} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
              {b.name} Lv.{b.level}
            </span>
          ))}
          <span style={{ ...PILL_BADGE_STYLE, gap: 4 }}>
            <img src="/assets/icons/buildings/road.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, "Roads", "Đường xá", "道路")} {formatNum(province.infra, 1)}
          </span>
        </div>

        <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
          <span
            style={{ display: "inline-flex" }}
            {...createTooltipTriggerProps<HTMLSpanElement>({
              entityKey: `ui:prov:travel_seat:${province.province_id}`,
              disabled: !atSeatPlace,
              placement: "top-left",
              inlineFallback: atSeatPlace
                ? buildInlineTooltip(
                    `ui:prov:travel_seat:${province.province_id}`,
                    uiText(lang, "Travel to Seat", "Tới thủ phủ", "前往州治"),
                    uiText(lang, "Already at province seat.", "Đang ở thủ phủ.", "已在此州治。"),
                  )
                : undefined,
            })}
          >
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busy || seatPlace === null || atSeatPlace}
              onClick={onTravelSeat}
            >
              {atSeatPlace ? uiText(lang, "At Seat", "Đang ở thủ phủ", "已在此治") : uiText(lang, "Travel to Seat", "Tới thủ phủ", "前往州治")}
            </button>
          </span>
          <span
            style={{ display: "inline-flex" }}
            {...createTooltipTriggerProps<HTMLSpanElement>({
              entityKey: `ui:prov:explore:${province.province_id}`,
              disabled: playerInProvince,
              placement: "top-left",
              inlineFallback: !playerInProvince
                ? buildInlineTooltip(
                    `ui:prov:explore:${province.province_id}`,
                    uiText(lang, "Explore Province", "Thám hiểm", "探索州府"),
                    uiText(lang, "Travel to this province before exploring.", "Hãy tới châu này trước khi thám hiểm.", "须前往此州方可探索。"),
                  )
                : undefined,
            })}
          >
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busy || !playerInProvince}
              onClick={onExploreProvince}
            >
              {uiText(lang, "Explore Province", "Thám hiểm", "探索州府")}
            </button>
          </span>
        </div>
      </section>
    </div>
  );
}

export interface ProvinceHeroBannerProps {
  readonly province: ProvinceDetailView | null;
  readonly staticMeta: StaticProvinceMeta | null;
  readonly seatPlace: ProvincePlaceDto | null;
  readonly resolvedProvinceId: string;
  readonly heroArtUrl: string;
  readonly lang: UiLang;
  readonly onJumpSeat: (tile: readonly [number, number], label: string) => void;
}

/** v1 2-band unified `BannerPlate` + unobstructed `210px` place hero painting. */
export function ProvinceHeroBanner({
  province,
  staticMeta,
  seatPlace,
  resolvedProvinceId,
  heroArtUrl,
  lang,
  onJumpSeat,
}: ProvinceHeroBannerProps) {
  const primaryName = province?.name ?? staticMeta?.name ?? resolvedProvinceId;
  const hanGloss =
    staticMeta !== null && (staticMeta.nameHan.length > 0 || staticMeta.gloss.length > 0)
      ? `${staticMeta.nameHan}${staticMeta.nameHan && staticMeta.gloss ? " · " : ""}${staticMeta.gloss}`
      : "";
  return (
    <section
      style={{ border: "1.5px solid var(--ttd-brass-line)", borderRadius: 2, overflow: "hidden", backgroundColor: "var(--ttd-lacquer-header)" }}
      data-testid="province-hero-banner"
    >
      <div style={{ display: "flex", alignItems: "center", gap: 8, padding: "6px 10px", borderBottom: "1px solid var(--ttd-brass-line)" }}>
        <div style={{ flex: 1, minWidth: 0 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-gold-text)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", display: "block" }} data-testid="province-name">
            {primaryName}
            {hanGloss.length > 0 && hanGloss !== primaryName ? (
              <span style={{ fontWeight: 500, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)", marginLeft: 6 }}>({hanGloss})</span>
            ) : null}
            {province?.is_coastal === true && (
              <span
                data-testid="province-hero-coastal-badge"
                style={{
                  ...PILL_BADGE_STYLE,
                  marginLeft: 6,
                  borderColor: "var(--ttd-el-water)",
                  color: "var(--ttd-gold-tab)",
                  backgroundColor: "var(--ttd-lacquer-deep)",
                  fontWeight: 700,
                }}
              >
                {uiText(lang, "Coastal", "Ven Biển", "沿海")}
              </span>
            )}
          </strong>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)", opacity: 0.9 }}>
            {seatPlace !== null ? `${humanizeSlug(seatPlace.kind)} · ` : staticMeta?.seatKind ? `${humanizeSlug(staticMeta.seatKind)} · ` : ""}
            {uiText(lang, "in", "tại", "隶属")} {province?.region_name || staticMeta?.regionName || province?.region_id || ""}
            {province?.owner_sect_id !== null && province?.owner_sect_id !== undefined && (
              <>
                {" · "}
                {uiText(lang, "held by", "do", "归属")}{" "}
                <EntityLink entityKey={province.owner_sect_id} label={province.owner_sect_name ?? province.owner_sect_id} targetKind="sect" style={{ color: "var(--ttd-gold-tab)" }} />
              </>
            )}
          </div>
        </div>
        {province !== null && province.seat_tile !== null && (
          <button type="button" className="ttd-wood-btn" data-testid="btn-province-jump" onClick={() => onJumpSeat(province.seat_tile ?? [0, 0], province.name)}>
            <img src="/assets/icons/ui/zoom_fit.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
            {uiText(lang, "Seat", "Thủ phủ", "州治")}
          </button>
        )}
      </div>

      <div style={{ height: 210, overflow: "hidden", backgroundColor: "var(--ttd-lacquer-deep)" }}>
        <img src={heroArtUrl} alt={primaryName} data-testid="province-hero-art" style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 38%", display: "block" }} />
      </div>
    </section>
  );
}

/** v1 2x2 KPI strip (`Population`, `Development`, `Access %`, `Main Good`) with rich hover tooltips. */
export function ProvinceKpiStrip({ province, lang }: { readonly province: ProvinceDetailView; readonly lang: UiLang }) {
  const vals = computeProvinceValues(province);
  const { flagship } = deriveProvinceTradeGoods(province);
  const flagshipName = flagship !== null ? uiText(lang, flagship.good.en, flagship.good.vi, flagship.good.zh) : "—";
  const flagshipIcon = flagship !== null ? resolveTradeGoodIconUrl(flagship.good.id) : "/assets/icons/ui/win_economy.png";

  const tiles = [
    {
      id: "pop",
      icon: "/assets/icons/ui/prov_pop.png",
      label: uiText(lang, "Population", "Dân số", "人口"),
      val: `${formatNum(province.population, 0)} / ${formatNum(vals.popCapacity, 0)}`,
      tip: uiText(lang, `Living inhabitants versus provincial carrying capacity (${formatNum(vals.popCapacity, 0)}).`, `Dân số hiện tại so với sức chứa châu quận (${formatNum(vals.popCapacity, 0)}).`, `当前在世人口与州府承载上限（${formatNum(vals.popCapacity, 0)}）。`),
    },
    {
      id: "dev",
      icon: "/assets/icons/ui/prov_dev.png",
      label: uiText(lang, "Development", "Phát triển", "发展度"),
      val: `${formatNum(vals.dev, 0)}`,
      tip: uiText(lang, `Tax base ${formatNum(province.tax_base, 1)} · ${province.buildings.length} works · unlocks building slots (${vals.slotsUsed}/${vals.slotsCap}).`, `Thuế sản ${formatNum(province.tax_base, 1)} · ${province.buildings.length} kiến trúc · mở khóa ô xây (${vals.slotsUsed}/${vals.slotsCap}).`, `税基 ${formatNum(province.tax_base, 1)} · ${province.buildings.length} 座建筑 · 解锁槽位（${vals.slotsUsed}/${vals.slotsCap}）。`),
    },
    {
      id: "access",
      icon: "/assets/icons/ui/prov_access.png",
      label: uiText(lang, "Access %", "Thông thương", "通达度"),
      val: `${formatNum(vals.accessPct, 0)}%`,
      tip: uiText(lang, `Infrastructure ${formatNum(vals.infra, 1)} vs Usage ${formatNum(vals.infraUsage, 0)} across ${province.places.length} sites.`, `Hạ tầng ${formatNum(vals.infra, 1)} / Nhu cầu ${formatNum(vals.infraUsage, 0)} trên ${province.places.length} địa danh.`, `基建 ${formatNum(vals.infra, 1)} / 负荷 ${formatNum(vals.infraUsage, 0)}，覆盖 ${province.places.length} 处地点。`),
    },
    {
      id: "main_good",
      icon: flagshipIcon,
      label: uiText(lang, "Main Good", "Sản vật chính", "主要产出"),
      val: flagshipName,
      tip: flagship !== null
        ? uiText(
            lang,
            `${flagshipName} (T${flagship.good.tier} · ${humanizeSlug(flagship.good.category)}) · ${flagship.outputUnits}/season (${flagship.sharePct}% share) · Unit ${formatLt(flagship.unitValueLt, lang)}${flagship.isSpecialty ? " · Regional Specialty" : ""}.`,
            `${flagshipName} (Bậc ${flagship.good.tier} · ${humanizeSlug(flagship.good.category)}) · ${flagship.outputUnits}/mùa (${flagship.sharePct}%) · Đơn giá ${formatLt(flagship.unitValueLt, lang)}${flagship.isSpecialty ? " · Đặc sản vùng" : ""}.`,
            `${flagshipName}（${flagship.good.tier}阶 · ${humanizeSlug(flagship.good.category)}）· ${flagship.outputUnits}/季（占比${flagship.sharePct}%）· 单价 ${formatLt(flagship.unitValueLt, lang)}${flagship.isSpecialty ? " · 区域特产" : ""}。`,
          )
        : uiText(lang, "No primary trade good recorded.", "Chưa ghi nhận sản vật chính.", "暂无主要产出记录。"),
    },
  ];

  return (
    <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }} data-testid="province-kpi-grid">
      {tiles.map((t) => {
        const tip = createTooltipTriggerProps<HTMLDivElement>({
          entityKey: `ui:prov:kpi:${province.province_id}:${t.id}`,
          inlineFallback: buildInlineTooltip(`ui:prov:kpi:${province.province_id}:${t.id}`, t.label, t.tip, t.val),
        });
        return (
          <div
            key={t.id}
            data-testid={`province-kpi-${t.id}`}
            {...tip}
            className="ttd-v1-inset"
            style={{ display: "flex", alignItems: "center", gap: 8, padding: "6px 8px", cursor: "help" }}
          >
            <img src={t.icon} alt="" aria-hidden="true" width={28} height={28} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
            <div style={{ minWidth: 0 }}>
              <div style={SUBTLE_LABEL_STYLE}>{t.label}</div>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)", display: "block", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{t.val}</strong>
            </div>
          </div>
        );
      })}
    </div>
  );
}
