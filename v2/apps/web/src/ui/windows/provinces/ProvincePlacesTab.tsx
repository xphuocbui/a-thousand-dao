/**
 * Places & Markets tab for the Song-Ming Provinces panel (`V15`).
 *
 * Renders `48x36` framed landscape thumbnails, semantic `Qi`/`Danger`/`Here`
 * pills, deduplicated `Market` badge, `province-seat-land-plate`, and gated
 * Travel/Explore verbs.
 */

import type { MapProvinceCell, ProvinceDetailView, ProvincePlaceDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import {
  PILL_BADGE_STYLE,
  PlaceLandPlate,
  SUBTLE_LABEL_STYLE,
  formatNum,
  humanizeSlug,
  resolvePlaceArt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";

type ExtendedProvincePlaceDto = ProvincePlaceDto & {
  readonly is_famous?: boolean;
  readonly resident_count?: number;
  readonly great_project_id?: string | null;
};

/** Resolves either a `v<N>` province ID or a case/diacritic-folded exact/unique-prefix/unique-partial province name (`RC19-8B-07`). */
export function resolveProvinceJumpInput(
  raw: string,
  cells: readonly Pick<MapProvinceCell, "id" | "name">[],
): string | null {
  const trimmed = raw.trim();
  if (trimmed.length === 0) return null;
  if (/^v\d+$/i.test(trimmed)) return trimmed.toLowerCase();
  const q = fold(trimmed);
  if (q.length === 0) return null;
  const exact = cells.filter((c) => fold(c.name) === q);
  if (exact.length >= 1 && exact[0] !== undefined) return `v${exact[0].id}`;
  const prefix = cells.filter((c) => fold(c.name).startsWith(q));
  if (prefix.length === 1 && prefix[0] !== undefined) return `v${prefix[0].id}`;
  const partial = cells.filter((c) => fold(c.name).includes(q));
  if (partial.length === 1 && partial[0] !== undefined) return `v${partial[0].id}`;
  return null;
}

export interface ProvincePlacesTabProps {
  readonly province: ProvinceDetailView;
  readonly playerLocationId: string | null;
  readonly playerInProvince: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onJumpTile: (tile: readonly [number, number], label: string) => void;
  readonly onTravelPlace: (place: ProvincePlaceDto) => void;
  readonly onExploreProvince: (place: ProvincePlaceDto | null) => void;
}

/** Displays province places with `48x36` framed landscape thumbnails and gated Travel/Explore verbs. */
export function ProvincePlacesTab({
  province,
  playerLocationId,
  playerInProvince,
  lang,
  busy,
  onJumpTile,
  onTravelPlace,
  onExploreProvince,
}: ProvincePlacesTabProps) {
  const seatPlace =
    (province.places.find((p) => p.id === province.seat_place_id) ??
      province.places[0] ??
      null) as ExtendedProvincePlaceDto | null;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
      {seatPlace !== null && (
        <PlaceLandPlate
          lang={lang}
          testId="province-seat-land-plate"
          place={{
            place_id: seatPlace.id,
            name: seatPlace.name,
            place_kind: seatPlace.kind,
            province_id: province.province_id,
            region_id: province.region_id,
            tile: seatPlace.tile,
            qi_density: seatPlace.density,
            danger: seatPlace.danger,
            has_market: seatPlace.has_market,
            is_famous: seatPlace.is_famous ?? false,
            owner_sect_id: province.owner_sect_id,
            owner_sect_name: province.owner_sect_name,
            resident_count: seatPlace.resident_count ?? 0,
            residents_sample: [],
            residents: [],
            great_project_id: seatPlace.great_project_id ?? null,
            hall_of: null,
            clues: [],
          }}
        />
      )}

      <section style={PANEL_SECTION_STYLE}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
            {uiText(lang, "Places & Landmarks", "Địa Danh & Kỳ Cảnh", "地点与胜景")}
          </strong>
          <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
          <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
            <span style={SUBTLE_LABEL_STYLE}>{province.places.length}</span>
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={busy || !playerInProvince}
              title={!playerInProvince ? uiText(lang, "Travel to this province before exploring.", "Hãy tới châu này trước khi thám hiểm.", "须前往此州方可探索。") : undefined}
              onClick={() => onExploreProvince(seatPlace)}
            >
              <img src="/assets/icons/ui/bubble_explore.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
              {uiText(lang, "Explore", "Thám hiểm", "探索")}
            </button>
          </div>
        </div>

        <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
          {province.places.map((pl) => {
            const alreadyHere = playerLocationId !== null && playerLocationId === pl.id;
            return (
              <article key={pl.id} style={{ ...PANEL_CARD_STYLE, backgroundColor: alreadyHere ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)" }}>
                <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
                  <div
                    style={{
                      width: 48,
                      height: 36,
                      borderRadius: 2,
                      overflow: "hidden",
                      flexShrink: 0,
                      border: "1px solid var(--ttd-brass-line)",
                      backgroundColor: "var(--ttd-lacquer-deep)",
                    }}
                  >
                    <img
                      src={resolvePlaceArt(pl.id, pl.kind, null)}
                      alt={pl.name}
                      loading="lazy"
                      decoding="async"
                      style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 42%", display: "block" }}
                    />
                  </div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                      <strong style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-small)" }}>
                        {pl.name}
                      </strong>
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(pl.kind)}</span>
                      {alreadyHere && (
                        <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-crimson-lacquer)", color: "var(--ttd-gold-text)", borderColor: "var(--ttd-brass-bright)" }}>
                          {uiText(lang, "Here", "Tại đây", "在此")}
                        </span>
                      )}
                      {pl.has_market && pl.kind.toLowerCase() !== "market" && (
                        <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-ink-gilt)" }}>
                          <img src="/assets/icons/ui/bubble_market.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain", marginRight: 3 }} />
                          {uiText(lang, "Market", "Phường thị", "坊市")}
                        </span>
                      )}
                    </div>
                    <div style={{ display: "flex", gap: 5, flexWrap: "wrap", alignItems: "center", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", marginTop: 3, fontVariantNumeric: "tabular-nums" }}>
                      <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-qi-pill-bg)", color: "var(--ttd-qi-pill-fg)" }}>
                        Qi ×{formatNum(pl.density, 2)}
                      </span>
                      <span
                        style={{
                          ...PILL_BADGE_STYLE,
                          backgroundColor: pl.danger >= 3 ? "var(--ttd-danger-high-bg)" : pl.danger >= 2 ? "var(--ttd-danger-mid-bg)" : "var(--ttd-danger-low-bg)",
                          color: pl.danger >= 3 ? "var(--ttd-danger-high-fg)" : pl.danger >= 2 ? "var(--ttd-danger-mid-fg)" : "var(--ttd-danger-low-fg)",
                        }}
                      >
                        {uiText(lang, "Danger", "Nguy hiểm", "危险")} {formatNum(pl.danger, 1)}
                      </span>
                      <span>({pl.tile[0]}, {pl.tile[1]})</span>
                    </div>
                  </div>
                </div>

                <div style={{ display: "flex", gap: 6, justifyContent: "flex-end" }}>
                  <button type="button" className="ttd-wood-btn" onClick={() => onJumpTile(pl.tile, pl.name)}>
                    <img src="/assets/icons/ui/zoom_fit.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                    {uiText(lang, "Focus Map", "Xem bản đồ", "定位地图")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busy || alreadyHere}
                    title={alreadyHere ? uiText(lang, "Already at this place.", "Đang ở địa điểm này.", "已在此处。") : undefined}
                    onClick={() => onTravelPlace(pl)}
                  >
                    <img src="/assets/icons/ui/badge_cat_travel.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                    {alreadyHere
                      ? uiText(lang, "Here", "Tại đây", "在此")
                      : uiText(lang, "Travel", "Lên đường", "前往")}
                  </button>
                </div>
              </article>
            );
          })}
        </div>
      </section>
    </div>
  );
}
