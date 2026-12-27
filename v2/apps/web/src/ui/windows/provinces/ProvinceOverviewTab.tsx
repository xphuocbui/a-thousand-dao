/**
 * v1 Overview tab for the Provinces window: parchment `OVERVIEW` lore prose
 * card, `Land` terrain biome share breakdown (read-only static metadata from
 * `world_provinces.json`), live building/road summary, and gated Travel/Explore.
 */

import type { ProvinceDetailView, ProvincePlaceDto } from "@ttd/bridge-types";
import {
  EntityLink,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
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
      {/* OVERVIEW Lore Inset */}
      <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/ui/win_provinces.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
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

      {/* Land Biome Share Breakdown */}
      {landShares.length > 0 && (
        <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 6 }} data-testid="province-land-breakdown">
          <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
            <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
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
              {uiText(lang, "Land", "Địa hình", "地貌")}
            </strong>
            <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
          </div>

          <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            {landShares.map(([biome, share]) => {
              const pct = Math.round(share * 100);
              return (
                <div
                  key={biome}
                  style={{
                    display: "grid",
                    gridTemplateColumns: "minmax(0, 1fr) 72px 42px",
                    alignItems: "center",
                    gap: 8,
                    fontSize: "var(--ttd-text-compact)",
                    fontVariantNumeric: "tabular-nums",
                  }}
                >
                  <span style={{ color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {formatBiomeLabel(biome, lang)}
                  </span>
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

      {/* Constructed Works Summary & Quick Field Actions */}
      <section className="ttd-v1-inset" style={{ padding: "8px 10px", display: "flex", flexDirection: "column", gap: 7 }}>
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/buildings/road.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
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
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busy || seatPlace === null || atSeatPlace}
            title={atSeatPlace ? uiText(lang, "Already at province seat.", "Đang ở thủ phủ.", "已在此州治。") : undefined}
            onClick={onTravelSeat}
          >
            {atSeatPlace
              ? uiText(lang, "At Seat", "Đang ở thủ phủ", "已在此治")
              : uiText(lang, "Travel to Seat", "Tới thủ phủ", "前往州治")}
          </button>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busy || !playerInProvince}
            title={!playerInProvince ? uiText(lang, "Travel to this province before exploring.", "Hãy tới châu này trước khi thám hiểm.", "须前往此州方可探索。") : undefined}
            onClick={onExploreProvince}
          >
            {uiText(lang, "Explore Province", "Thám hiểm", "探索州府")}
          </button>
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

/** v1 2-band unified `BannerPlate` + unobstructed `210px` place hero painting (`PR-02`, `W21-12-04`, `W21-12-05`). */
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
      style={{
        border: "1.5px solid var(--ttd-brass-line)",
        borderRadius: 2,
        overflow: "hidden",
        backgroundColor: "var(--ttd-lacquer-header)",
      }}
      data-testid="province-hero-banner"
    >
      <div style={{ display: "flex", alignItems: "center", gap: 8, padding: "6px 10px", borderBottom: "1px solid var(--ttd-brass-line)" }}>
        <div style={{ flex: 1, minWidth: 0 }}>
          <strong
            style={{
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-large)",
              color: "var(--ttd-gold-text)",
              overflow: "hidden",
              textOverflow: "ellipsis",
              whiteSpace: "nowrap",
              display: "block",
            }}
            data-testid="province-name"
          >
            {primaryName}
            {hanGloss.length > 0 && hanGloss !== primaryName ? (
              <span style={{ fontWeight: 500, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)", marginLeft: 6 }}>
                ({hanGloss})
              </span>
            ) : null}
          </strong>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)", opacity: 0.9 }}>
            {seatPlace !== null ? `${humanizeSlug(seatPlace.kind)} · ` : staticMeta?.seatKind ? `${humanizeSlug(staticMeta.seatKind)} · ` : ""}
            {uiText(lang, "in", "tại", "隶属")} {province?.region_name || staticMeta?.regionName || province?.region_id || ""}
            {province?.owner_sect_id !== null && province?.owner_sect_id !== undefined && (
              <>
                {" · "}
                {uiText(lang, "held by", "do", "归属")}{" "}
                <EntityLink
                  entityKey={province.owner_sect_id}
                  label={province.owner_sect_name ?? province.owner_sect_id}
                  targetKind="sect"
                  style={{ color: "var(--ttd-gold-tab)" }}
                />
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
        <img
          src={heroArtUrl}
          alt={primaryName}
          data-testid="province-hero-art"
          style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 38%", display: "block" }}
        />
      </div>
    </section>
  );
}

/** v1 2x2 painted medallion KPI strip mounted ABOVE section tabs (`PR-06`, `W21-12-04`, `W21-12-05`). */
export function ProvinceKpiStrip({ province, lang }: { readonly province: ProvinceDetailView; readonly lang: UiLang }) {
  const tiles = [
    { icon: "/assets/icons/ui/prov_pop.png", label: uiText(lang, "Population", "Dân số", "人口"), val: formatNum(province.population, 0) },
    { icon: "/assets/icons/ui/prov_dev.png", label: uiText(lang, "Infrastructure", "Hạ tầng", "基建"), val: formatNum(province.infra, 2) },
    { icon: "/assets/icons/hud/res_linh_thach.png", label: uiText(lang, "Tax Base", "Thuế sản", "税基"), val: formatNum(province.tax_base, 1) },
    { icon: "/assets/icons/ui/win_places.png", label: uiText(lang, "Places", "Địa danh", "地点"), val: String(province.places.length) },
  ];
  return (
    <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }} data-testid="province-kpi-grid">
      {tiles.map((t) => (
        <div key={t.label} className="ttd-v1-inset" style={{ display: "flex", alignItems: "center", gap: 8, padding: "6px 8px" }}>
          <img src={t.icon} alt="" aria-hidden="true" width={28} height={28} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
          <div style={{ minWidth: 0 }}>
            <div style={SUBTLE_LABEL_STYLE}>{t.label}</div>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>{t.val}</strong>
          </div>
        </div>
      ))}
    </div>
  );
}
