/**
 * Places & Markets tab for Provinces (`province_window.gd` parity):
 * - Seat `PlaceLandPlate`
 * - Collapsible `IncomingTravelersCard` sorted by watched/arc_lead/elite/realm/ETA with pagination & person links
 * - Places list with `48x36` framed landscape thumbnails, Qi/Danger/Here/Market badges, and gated Travel/Explore
 */

import { useEffect, useState } from "react";
import type { MapProvinceCell, PlaceDetailView, ProvinceDetailView, ProvincePlaceDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import {
  EntityLink,
  PILL_BADGE_STYLE,
  PlaceLandPlate,
  SUBTLE_LABEL_STYLE,
  formatNum,
  formatRealm,
  humanizeSlug,
  resolvePlaceArt,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { sortIncomingTravelers, type IncomingTravelerRow } from "./province_works_logic.js";

type ExtendedProvincePlaceDto = ProvincePlaceDto & {
  readonly is_famous?: boolean;
  readonly resident_count?: number;
  readonly great_project_id?: string | null;
};

type ExtendedProvinceDetail = ProvinceDetailView & {
  readonly incoming_travelers?: readonly IncomingTravelerRow[];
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
  readonly seatPlaceDetail?: PlaceDetailView | null;
  readonly incomingTravelers?: readonly IncomingTravelerRow[];
  readonly playerLocationId: string | null;
  readonly playerInProvince: boolean;
  readonly lang: UiLang;
  readonly busy: boolean;
  readonly onJumpTile: (tile: readonly [number, number], label: string) => void;
  /** Approximate seasons to reach a map tile, or `null` while the player's position is unknown. */
  readonly travelEtaSeasons?: (tile: readonly [number, number]) => number | null;
  readonly onTravelPlace: (place: ProvincePlaceDto) => void;
  readonly onExploreProvince: (place: ProvincePlaceDto | null) => void;
}

/** Displays seat PlaceLandPlate, collapsible IncomingTravelersCard (collapsed when empty), and province places list. */
export function ProvincePlacesTab({
  province,
  seatPlaceDetail = null,
  incomingTravelers,
  playerLocationId,
  playerInProvince,
  lang,
  busy,
  onJumpTile,
  travelEtaSeasons,
  onTravelPlace,
  onExploreProvince,
}: ProvincePlacesTabProps) {
  const rawTravelers =
    incomingTravelers ??
    (province as ExtendedProvinceDetail).incoming_travelers ??
    [];
  const sortedTravelers = sortIncomingTravelers(rawTravelers);
  const [travelersOpen, setTravelersOpen] = useState(sortedTravelers.length > 0);
  const [showAllTravelers, setShowAllTravelers] = useState(false);

  useEffect(() => {
    setTravelersOpen(sortedTravelers.length > 0);
    setShowAllTravelers(false);
  }, [province.province_id, sortedTravelers.length > 0]);

  const seatPlace =
    (province.places.find((p) => p.id === province.seat_place_id) ??
      province.places[0] ??
      null) as ExtendedProvincePlaceDto | null;

  const visibleTravelers = showAllTravelers ? sortedTravelers : sortedTravelers.slice(0, 5);
  const liveSeatPlatePlace: PlaceDetailView | null =
    seatPlaceDetail !== null && (seatPlace === null || seatPlaceDetail.place_id === seatPlace.id)
      ? seatPlaceDetail
      : seatPlace !== null
        ? {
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
          }
        : null;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
      {liveSeatPlatePlace !== null && (
        <PlaceLandPlate
          lang={lang}
          testId="province-seat-land-plate"
          isCoastal={province.is_coastal === true}
          place={liveSeatPlatePlace}
        />
      )}

      {/* Collapsible Incoming Travelers Card */}
      <section style={PANEL_SECTION_STYLE} data-testid="province-incoming-travelers">
        <button
          type="button"
          onClick={() => setTravelersOpen((v) => !v)}
          aria-expanded={travelersOpen}
          data-testid="btn-province-toggle-travelers"
          style={{
            display: "flex",
            alignItems: "center",
            gap: 6,
            width: "100%",
            background: "transparent",
            border: "none",
            padding: 0,
            cursor: "pointer",
            textAlign: "left",
          }}
        >
          <img src="/assets/icons/ui/badge_cat_travel.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)" }}>
            {uiText(lang, `Incoming Travelers (${sortedTravelers.length})`, `Khách Lữ Hành Đang Tới (${sortedTravelers.length})`, `途经行旅 (${sortedTravelers.length})`)}
          </strong>
          <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{travelersOpen ? "▾" : "▸"}</span>
        </button>

        {travelersOpen && (
          sortedTravelers.length === 0 ? (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
              {uiText(lang, "No cultivators currently en route to this province.", "Chưa có tu sĩ nào đang hành lộ tới châu này.", "当前暂无修士正赶往本州。")}
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {visibleTravelers.map((tr) => (
                <div
                  key={tr.person_id}
                  data-testid={`province-traveler-${tr.person_id}`}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 6,
                    padding: "4px 7px",
                    borderRadius: 2,
                    border: `1px solid ${tr.watched ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                    backgroundColor: tr.watched ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)",
                    fontSize: "var(--ttd-text-xs)",
                  }}
                >
                  <div style={{ minWidth: 0, flex: 1 }}>
                    <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
                      {tr.watched && (
                        <img src="/assets/icons/ui/badge_watch_star.png" alt="" width={12} height={12} style={{ objectFit: "contain" }} />
                      )}
                      <EntityLink entityKey={tr.person_id} label={tr.name} targetKind="character" />
                      <span style={PILL_BADGE_STYLE}>{formatRealm(tr.realm_index, lang)}</span>
                      {tr.elite && (
                        <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-brass-bright)", color: "var(--ttd-ink-gilt)" }}>
                          {uiText(lang, "Elite", "Tinh anh", "精英")}
                        </span>
                      )}
                    </div>
                    {(tr.origin_name || tr.goal) && (
                      <div style={{ color: "var(--ttd-ink-muted)", marginTop: 1 }}>
                        {tr.origin_name ? `${uiText(lang, "From", "Từ", "自")} ${tr.origin_name}` : ""}
                        {tr.origin_name && tr.goal ? " · " : ""}
                        {tr.goal ?? ""}
                      </div>
                    )}
                  </div>
                  <span style={{ ...PILL_BADGE_STYLE, flexShrink: 0, fontVariantNumeric: "tabular-nums" }}>
                    {uiText(lang, `ETA ${formatNum(tr.eta_seasons, 1)}s`, `Còn ${formatNum(tr.eta_seasons, 1)}m`, `预计 ${formatNum(tr.eta_seasons, 1)}季`)}
                  </span>
                </div>
              ))}
              {sortedTravelers.length > 5 && (
                <button
                  type="button"
                  className="ttd-wood-btn"
                  style={{ alignSelf: "flex-end", fontSize: "var(--ttd-text-xs)" }}
                  data-testid="btn-province-travelers-more"
                  onClick={() => setShowAllTravelers((v) => !v)}
                >
                  {showAllTravelers
                    ? uiText(lang, "Show less", "Thu gọn", "收起")
                    : uiText(lang, `Show more (+${sortedTravelers.length - 5})`, `Xem thêm (+${sortedTravelers.length - 5})`, `展开更多 (+${sortedTravelers.length - 5})`)}
                </button>
              )}
            </div>
          )
        )}
      </section>

      <section style={PANEL_SECTION_STYLE}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8 }}>
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", textTransform: "uppercase", letterSpacing: "0.05em", color: "var(--ttd-ink-gilt)", display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={15} height={15} style={{ objectFit: "contain" }} />
            {uiText(lang, "Places & Landmarks", "Địa Danh & Kỳ Cảnh", "地点与胜景")}
          </strong>
          <span aria-hidden="true" style={{ ...FILIGREE_RULE_STYLE, flex: 1, width: "auto" }} />
          <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
            <span style={SUBTLE_LABEL_STYLE}>{province.places.length}</span>
            <span
              style={{ display: "inline-flex" }}
              {...createTooltipTriggerProps<HTMLSpanElement>({
                entityKey: `ui:prov:places:explore:${province.province_id}`,
                disabled: playerInProvince,
                placement: "top-left",
                inlineFallback: !playerInProvince
                  ? buildInlineTooltip(
                      `ui:prov:places:explore:${province.province_id}`,
                      uiText(lang, "Explore", "Thám hiểm", "探索"),
                      uiText(lang, "Travel to this province before exploring.", "Hãy tới châu này trước khi thám hiểm.", "须前往此州方可探索。"),
                    )
                  : undefined,
              })}
            >
              <button
                type="button"
                className="ttd-wood-btn"
                disabled={busy || !playerInProvince}
                onClick={() => onExploreProvince(seatPlace)}
              >
                <img src="/assets/icons/ui/bubble_explore.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                {uiText(lang, "Explore", "Thám hiểm", "探索")}
              </button>
            </span>
          </div>
        </div>

        <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
          {province.places.map((pl) => {
            const alreadyHere = playerLocationId !== null && playerLocationId === pl.id;
            const eta = alreadyHere ? null : (travelEtaSeasons?.(pl.tile) ?? null);
            return (
              <article key={pl.id} style={{ ...PANEL_CARD_STYLE, backgroundColor: alreadyHere ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)" }}>
                <div style={{ display: "flex", gap: 8, alignItems: "center" }}>
                  <div style={{ width: 48, height: 36, borderRadius: 2, overflow: "hidden", flexShrink: 0, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-deep)" }}>
                    <img src={resolvePlaceArt(pl.id, pl.kind, null)} alt={pl.name} loading="lazy" decoding="async" style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 42%", display: "block" }} />
                  </div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                      <strong style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-small)" }}>{pl.name}</strong>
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
                      {eta !== null && (
                        <span style={PILL_BADGE_STYLE} data-testid={`province-place-eta-${pl.id}`}>
                          {uiText(lang, `~${eta} season${eta === 1 ? "" : "s"} away`, `Cách ~${eta} mùa`, `约 ${eta} 季路程`)}
                        </span>
                      )}
                      <span>({pl.tile[0]}, {pl.tile[1]})</span>
                    </div>
                  </div>
                </div>

                <div style={{ display: "flex", gap: 6, justifyContent: "flex-end" }}>
                  <button type="button" className="ttd-wood-btn" onClick={() => onJumpTile(pl.tile, pl.name)}>
                    <img src="/assets/icons/ui/zoom_fit.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                    {uiText(lang, "Focus Map", "Xem bản đồ", "定位地图")}
                  </button>
                  <span
                    style={{ display: "inline-flex" }}
                    {...createTooltipTriggerProps<HTMLSpanElement>({
                      entityKey: `ui:prov:travel:${pl.id}`,
                      disabled: !alreadyHere,
                      placement: "top-left",
                      inlineFallback: alreadyHere
                        ? buildInlineTooltip(
                            `ui:prov:travel:${pl.id}`,
                            uiText(lang, "Travel", "Lên đường", "前往"),
                            uiText(lang, "Already at this place.", "Đang ở địa điểm này.", "已在此处。"),
                          )
                        : undefined,
                    })}
                  >
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      disabled={busy || alreadyHere}
                      data-testid={`btn-province-travel-${pl.id}`}
                      onClick={() => onTravelPlace(pl)}
                    >
                      <img src="/assets/icons/ui/badge_cat_travel.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
                      {alreadyHere ? uiText(lang, "Here", "Tại đây", "在此") : uiText(lang, "Travel", "Lên đường", "前往")}
                    </button>
                  </span>
                </div>
              </article>
            );
          })}
        </div>
      </section>
    </div>
  );
}
