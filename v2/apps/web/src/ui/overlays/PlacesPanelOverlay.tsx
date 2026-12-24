/**
 * Auto-registered `places_panel` modal overlay backed by live `ViewReq::ProvinceList`,
 * `ViewReq::ProvinceDetail`, and `ViewReq::PlaceDetail`.
 *
 * Expanded into an authentic v1 Places Atlas drawer on warm parchment:
 * - Left/top province selector & searchable place roster with verified `/assets/map/symbols/*.png`
 * - Real painted place illustrations via `resolvePlaceArt` & `PlaceLandPlate`
 * - Resident NPC links, lore/biome/qi badges, Great Project illustration (`resolveGreatProjectArt`)
 * - Actions: Travel, Explore, Open Abode, Jump on Map, Great Project Pledge / Fund / Repair.
 * Uses strictly painted art and CSS theme variables.
 */

import { useEffect, useState, type CSSProperties } from "react";
import type {
  PlaceDetailView,
  ProvinceDetailView,
  ProvinceListView,
} from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { PlaceLandPlate } from "../components/PlaceLandPlate.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WATERMARK_BAGUA_URL,
  dispatchWindowCommand,
  fetchWindowView,
  humanizeSlug,
  jumpToProvinceTile,
  navigateToWindow,
  resolveGreatProjectArt,
  resolvePlaceArt,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";

export const overlay: OverlayMeta = {
  id: "places_panel",
  zLayer: "modal",
};

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  zIndex: 66,
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  alignItems: "center",
  justifyContent: "center",
  padding: 14,
  pointerEvents: "auto",
};

const FRAME_STYLE: CSSProperties = {
  position: "relative",
  width: 780,
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "calc(100vh - 30px)",
  borderRadius: 5,
  border: "2px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  boxShadow: "0 16px 40px var(--ttd-shadow)",
  display: "flex",
  flexDirection: "column",
  overflow: "hidden",
};

function placeSymbolUrl(kind: string, hasMarket: boolean): string {
  const k = kind.toLowerCase();
  if (k.includes("great_seat") || k.includes("capital")) return "/assets/map/symbols/great_seat.png";
  if (k.includes("minor_seat")) return "/assets/map/symbols/minor_seat.png";
  if (k.includes("sect")) return "/assets/map/symbols/sect_hall.png";
  if (k.includes("mine") || k.includes("vein") || k.includes("ore")) return "/assets/map/symbols/mine.png";
  if (k.includes("city")) return "/assets/map/symbols/city.png";
  if (k.includes("town")) return "/assets/map/symbols/town.png";
  if (hasMarket || k.includes("market")) return "/assets/map/symbols/market.png";
  return "/assets/map/symbols/village.png";
}

function PlacesPanelOverlay({ subject, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const [selectedProvId, setSelectedProvId] = useState("");
  const [resolvedPlaceId, setResolvedPlaceId] = useState(subject.trim());
  const [foldedFilter, setFoldedFilter] = useState("");
  const [fundAmountText, setFundAmountText] = useState("100");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const provListQuery = useWindowQuery<ProvinceListView & { readonly kind: "province_list" }>(
    "places_atlas_provinces",
    { kind: "province_list", offset: 0, limit: 200 },
  );

  useEffect(() => {
    const clean = subject.trim();
    if (clean.startsWith("v")) {
      setSelectedProvId(clean);
      return;
    }
    if (clean.length > 0) {
      setResolvedPlaceId(clean);
    }
    if (selectedProvId.length === 0 && provListQuery.data?.rows[0]?.id !== undefined) {
      setSelectedProvId(provListQuery.data.rows[0].id);
    }
  }, [provListQuery.data, selectedProvId.length, subject]);

  const provDetailQuery = useWindowQuery<ProvinceDetailView & { readonly kind: "province_detail" }>(
    `places_atlas_prov:${selectedProvId}`,
    { kind: "province_detail", province_id: selectedProvId },
    selectedProvId.length > 0,
  );

  useEffect(() => {
    if (resolvedPlaceId.length > 0) return undefined;
    const first = provDetailQuery.data?.places[0]?.id;
    if (first !== undefined) {
      setResolvedPlaceId(first);
      return undefined;
    }
    if (selectedProvId.length > 0) return undefined;
    let cancelled = false;
    void fetchWindowView<ProvinceListView & { readonly kind: "province_list" }>({
      kind: "province_list",
      offset: 0,
      limit: 1,
    })
      .then((list) => {
        const pid = list.rows[0]?.id;
        if (pid === undefined) return null;
        return fetchWindowView<ProvinceDetailView & { readonly kind: "province_detail" }>({
          kind: "province_detail",
          province_id: pid,
        });
      })
      .then((detail) => {
        if (!cancelled && detail !== null) setResolvedPlaceId(detail.places[0]?.id ?? "l0");
      })
      .catch(() => {
        if (!cancelled) setResolvedPlaceId("l0");
      });
    return () => {
      cancelled = true;
    };
  }, [provDetailQuery.data, resolvedPlaceId.length, selectedProvId.length]);

  const query = useWindowQuery<PlaceDetailView & { readonly kind: "place_detail" }>(
    `place_detail:${resolvedPlaceId}`,
    { kind: "place_detail", place_id: resolvedPlaceId },
    resolvedPlaceId.length > 0,
  );

  const runProjectAction = async (action: string): Promise<void> => {
    const place = query.data;
    if (place === null) return;
    const amt = Number.parseFloat(fundAmountText);
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({
      kind: "great_project_action",
      project_id: place.great_project_id ?? place.place_id,
      action,
      amount_lt: Number.isFinite(amt) ? amt : 0,
    });
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      playUiCue("save_ok");
      query.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const runPlaceVerb = async (verbKind: "travel" | "explore"): Promise<void> => {
    const place = query.data;
    if (place === null) return;
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({
      kind: "run_turn_verb",
      verb: { kind: verbKind },
      count: 1,
      target_id: place.place_id,
    });
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) playUiCue("button_click");
    else playUiCue("refusal");
  };

  const data = query.data;
  const heroArtUrl = data !== null
    ? resolvePlaceArt(data.place_id, data.place_kind, null)
    : resolvePlaceArt(resolvedPlaceId || "l1");
  const provincePlaces = (provDetailQuery.data?.places ?? []).filter(
    (p) => foldedFilter.length === 0 || `${p.name} ${p.kind} ${p.id}`.toLowerCase().includes(foldedFilter),
  );

  return (
    <div style={BACKDROP_STYLE} data-testid="overlay-places_panel" role="dialog" aria-modal="true" aria-label={uiText(lang, "Places Atlas", "Địa Chí Linh Địa")} onClick={onClose}>
      <div className="ttd-kit-card-framed" style={FRAME_STYLE} onClick={(ev) => ev.stopPropagation()}>
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />

        {/* Painted Place Landscape Banner */}
        <div style={{ position: "relative", height: 108, overflow: "hidden", flexShrink: 0, borderBottom: "2px solid var(--ttd-brass-bright)" }}>
          <img src={heroArtUrl} alt={data?.name ?? "Spirit Place"} style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} />
          <div style={{ position: "absolute", inset: 0, background: "linear-gradient(180deg, transparent 10%, var(--ttd-lacquer-translucent) 96%)" }} />
          <div style={{ position: "absolute", left: 14, right: 12, bottom: 10, display: "flex", alignItems: "center", gap: 10 }}>
            <span className="ttd-kit-crest-socket" style={{ width: 46, height: 46, flexShrink: 0 }}>
              <img src={placeSymbolUrl(data?.place_kind ?? "", data?.has_market ?? false)} alt="" width={28} height={28} style={{ objectFit: "contain" }} />
            </span>
            <div style={{ flex: 1, minWidth: 0 }}>
              <h2 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-gold-text)" }}>
                {data?.name ?? uiText(lang, "Places Atlas", "Địa Chí Linh Địa")}
              </h2>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
                {provDetailQuery.data?.name ? `${provDetailQuery.data.name} · ` : ""}
                {resolvedPlaceId || uiText(lang, "Surveying realm...", "Đang khảo sát...")}
              </div>
            </div>
            <button type="button" className="ttd-chrome-btn" onClick={onClose} data-testid="btn-close-places_panel" aria-label="Close">
              ×
            </button>
          </div>
        </div>

        {/* Warm Parchment Atlas Layout */}
        <div className="ttd-parchment-window" style={{ position: "relative", padding: "10px 12px 14px", overflowY: "auto", display: "grid", gridTemplateColumns: "minmax(200px, 240px) minmax(0, 1fr)", gap: 10 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", right: -24, bottom: -24, width: 180, height: 180, opacity: 0.05, objectFit: "contain", pointerEvents: "none" }} />

          {/* Left: Province Place Roster */}
          <aside style={{ ...SECTION_STYLE, position: "relative", zIndex: 1, maxHeight: 460, overflowY: "auto" }}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                <img src="/assets/icons/ui/win_places.png" alt="" width={15} height={15} />
                {uiText(lang, "Atlas Sites", "Danh Lục")}
              </span>
              <span style={SUBTLE_LABEL_STYLE}>{provincePlaces.length}</span>
            </h3>
            <select
              className="ttd-input"
              aria-label={uiText(lang, "Select province", "Chọn châu quận")}
              value={selectedProvId}
              onChange={(ev) => {
                playUiCue("tab_switch");
                setSelectedProvId(ev.currentTarget.value);
              }}
            >
              {(provListQuery.data?.rows ?? []).map((p) => (
                <option key={p.id} value={p.id}>
                  {p.name}
                </option>
              ))}
            </select>
            <UncontrolledTextInput
              id="places-atlas-search"
              type="search"
              className="ttd-input"
              placeholder={uiText(lang, "Filter sites...", "Lọc địa điểm...")}
              debounceMs={70}
              onDebouncedChange={(_raw, folded) => setFoldedFilter(folded)}
            />
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {provincePlaces.map((pl) => {
                const active = pl.id === resolvedPlaceId;
                return (
                  <button
                    key={pl.id}
                    type="button"
                    onClick={() => {
                      playUiCue("button_click");
                      setResolvedPlaceId(pl.id);
                    }}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      gap: 7,
                      padding: "5px 6px",
                      borderRadius: 3,
                      border: active ? "1.5px solid var(--ttd-crimson-lacquer)" : "1px solid var(--ttd-parchment-border)",
                      backgroundColor: active ? "var(--ttd-parchment-light)" : "var(--ttd-parchment-recess)",
                      color: "var(--ttd-ink-dark)",
                      textAlign: "left",
                      cursor: "pointer",
                    }}
                  >
                    <img src={resolvePlaceArt(pl.id, pl.kind)} alt="" width={34} height={26} style={{ objectFit: "cover", borderRadius: 2, flexShrink: 0, border: "1px solid var(--ttd-sepia-line)" }} />
                    <div style={{ flex: 1, minWidth: 0 }}>
                      <div style={{ fontSize: "var(--ttd-text-caption)", fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                        {pl.name}
                      </div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        {humanizeSlug(pl.kind)} · Qi {pl.density.toFixed(1)}
                      </div>
                    </div>
                  </button>
                );
              })}
            </div>
          </aside>

          {/* Right: Selected Place Detail */}
          <div style={{ display: "flex", flexDirection: "column", gap: 8, position: "relative", zIndex: 1 }}>
            {cmdStatus !== null && (
              <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="places-command-status">
                {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
                {cmdStatus.message}
              </div>
            )}

            {query.loading && data === null && (
              <div style={NOTICE_STYLE}>{uiText(lang, "Surveying local spirit veins...", "Đang khảo sát linh mạch...")}</div>
            )}

            {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

            {data !== null && (
              <>
                <PlaceLandPlate place={data} lang={lang} />

                <div style={FILTER_ROW_STYLE}>
                  {data.tile !== null && (
                    <button type="button" className="ttd-btn ttd-btn-compact" style={{ display: "inline-flex", alignItems: "center", gap: 4 }} onClick={() => data.tile !== null && jumpToProvinceTile(data.tile, 8)}>
                      <img src="/assets/icons/ui/prov_access.png" alt="" width={13} height={13} />
                      {uiText(lang, "Jump on Map", "Tới Bản Đồ")}
                    </button>
                  )}
                  <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-active" disabled={busyCmd} style={{ display: "inline-flex", alignItems: "center", gap: 4 }} onClick={() => void runPlaceVerb("travel")}>
                    <img src="/assets/icons/symbols/sym_travel.png" alt="" width={13} height={13} />
                    {uiText(lang, "Travel Here", "Di Chuyển")}
                  </button>
                  <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd} style={{ display: "inline-flex", alignItems: "center", gap: 4 }} onClick={() => void runPlaceVerb("explore")}>
                    <img src="/assets/icons/ui/bubble_explore.png" alt="" width={13} height={13} />
                    {uiText(lang, "Explore", "Thám Hiểm")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    style={{ display: "inline-flex", alignItems: "center", gap: 4 }}
                    onClick={() => {
                      onClose();
                      navigateToWindow("abode", data.place_id);
                    }}
                  >
                    <img src="/assets/icons/ui/bubble_abode.png" alt="" width={13} height={13} />
                    {uiText(lang, "Abode", "Động Phủ")}
                  </button>
                </div>

                {data.residents_sample.length > 0 && (
                  <section style={SECTION_STYLE}>
                    <h3 style={SECTION_TITLE_STYLE}>
                      <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                        <img src="/assets/icons/ui/bubble_people.png" alt="" width={14} height={14} />
                        {uiText(lang, "Resident Cultivators", "Tu Sĩ Hiện Diện")}
                      </span>
                      <span style={SUBTLE_LABEL_STYLE}>{data.resident_count}</span>
                    </h3>
                    <div style={FILTER_ROW_STYLE}>
                      {data.residents_sample.map((name, idx) => (
                        <span key={`${name}-${idx}`} style={PILL_BADGE_STYLE}>{name}</span>
                      ))}
                    </div>
                  </section>
                )}

                <section style={SECTION_STYLE}>
                  <h3 style={SECTION_TITLE_STYLE}>
                    <span>{uiText(lang, "Great Project", "Đại Công Trình")}</span>
                    <span style={PILL_BADGE_STYLE}>{data.great_project_id ?? uiText(lang, "Site Slot", "Địa điểm")}</span>
                  </h3>
                  {data.great_project_id !== null && (
                    <img
                      src={resolveGreatProjectArt(data.great_project_id, 1)}
                      alt={data.great_project_id}
                      style={{ width: "100%", height: 92, objectFit: "cover", borderRadius: 3, border: "1px solid var(--ttd-sepia-line)" }}
                    />
                  )}
                  <div style={{ display: "flex", gap: 6, alignItems: "center", flexWrap: "wrap" }}>
                    <UncontrolledTextInput
                      id="places-fund-input"
                      className="ttd-input"
                      defaultValue={fundAmountText}
                      placeholder="100"
                      debounceMs={60}
                      onDebouncedChange={(raw) => setFundAmountText(raw.trim())}
                      onCommit={(v) => setFundAmountText(v.trim())}
                    />
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd || data.great_project_id === null} data-testid="btn-great-project-pledge" onClick={() => void runProjectAction("pledge")}>
                      {uiText(lang, "Pledge", "Cam kết")}
                    </button>
                    <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busyCmd || data.great_project_id === null} data-testid="btn-great-project-fund" onClick={() => void runProjectAction("fund")}>
                      {uiText(lang, "Fund", "Đóng góp")}
                    </button>
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd || data.great_project_id === null} data-testid="btn-great-project-repair" onClick={() => void runProjectAction("repair")}>
                      {uiText(lang, "Repair", "Tu sửa")}
                    </button>
                  </div>
                </section>
              </>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}

export default PlacesPanelOverlay;
