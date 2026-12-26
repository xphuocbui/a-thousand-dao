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

import { useEffect, useRef, useState, type CSSProperties } from "react";
import type {
  CharacterView,
  PlaceDetailView,
  ProvinceDetailView,
  ProvinceListView,
  ProvinceRow,
} from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import { fold } from "../../l10n/text_norm.js";
import { useSimSession } from "../hud/use_world_session.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { PlaceLandPlate } from "../components/PlaceLandPlate.js";
import { PlacesDiscoverySection } from "./places_discovery_section.js";
import { useModalFocusTrap } from "./modal_focus.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WATERMARK_BAGUA_URL,
  dispatchWindowCommand,
  fetchWindowView,
  formatUserCommandError,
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
  zLayer: "places",
};

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  zIndex: "var(--ttd-z-places, 66)",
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

function normalizePlaceSubject(raw: string): string {
  return raw.trim().replace(/^place:/i, "").toLowerCase();
}

function PlacesPanelOverlay({ subject, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { revision } = useSimSession();
  const dialogRef = useRef<HTMLDivElement | null>(null);
  const fundInputRef = useRef<HTMLInputElement | null>(null);
  useModalFocusTrap(dialogRef);
  const initialClean = normalizePlaceSubject(subject);
  const lastSyncedSubjectRef = useRef<string>(initialClean);
  const lastSyncedPlaceRef = useRef<string>("");
  const [selectedProvId, setSelectedProvId] = useState(/^v\d+$/i.test(initialClean) ? initialClean : "");
  const [resolvedPlaceId, setResolvedPlaceId] = useState(/^l\d+$/i.test(initialClean) ? initialClean : "");
  const [foldedFilter, setFoldedFilter] = useState("");
  const [fundAmountText, setFundAmountText] = useState("100");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [allProvinces, setAllProvinces] = useState<readonly ProvinceRow[]>([]);
  const [provincesError, setProvincesError] = useState<string | null>(null);
  const [provincesRetryNonce, setProvincesRetryNonce] = useState(0);

  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "places_player_loc",
    { kind: "character_detail", person_id: null },
  );

  // Fetch all provinces in 200-row pages; surface errors with retry (`RC608-P2-10`).
  useEffect(() => {
    let cancelled = false;
    setProvincesError(null);
    void (async () => {
      const collected: ProvinceRow[] = [];
      let offset = 0;
      const limit = 200;
      while (!cancelled) {
        const page = await fetchWindowView<ProvinceListView & { readonly kind: "province_list" }>({
          kind: "province_list",
          offset,
          limit,
        });
        collected.push(...page.rows);
        offset += page.rows.length;
        if (page.rows.length === 0 || offset >= page.total || offset >= 2000) break;
      }
      if (!cancelled) setAllProvinces(collected);
    })().catch((err: unknown) => {
      if (!cancelled) {
        setProvincesError(err instanceof Error ? err.message : String(err));
      }
    });
    return () => {
      cancelled = true;
    };
  }, [lang, provincesRetryNonce, revision]);

  // Sync strictly when `subject` prop changes — normalizing `place:` and case (`RC608-P1-18`).
  useEffect(() => {
    const clean = normalizePlaceSubject(subject);
    if (clean === lastSyncedSubjectRef.current) return;
    lastSyncedSubjectRef.current = clean;
    if (/^v\d+$/i.test(clean)) {
      setSelectedProvId(clean);
      setResolvedPlaceId("");
      return;
    }
    if (/^l\d+$/i.test(clean)) {
      setResolvedPlaceId(clean);
    }
  }, [subject]);

  useEffect(() => {
    if (selectedProvId.length === 0 && allProvinces[0]?.id !== undefined) {
      setSelectedProvId(allProvinces[0].id);
    }
  }, [allProvinces, selectedProvId]);

  const provDetailQuery = useWindowQuery<ProvinceDetailView & { readonly kind: "province_detail" }>(
    `places_atlas_prov:${selectedProvId}`,
    { kind: "province_detail", province_id: selectedProvId },
    selectedProvId.length > 0,
  );

  useEffect(() => {
    if (/^l\d+$/i.test(resolvedPlaceId)) return;
    const first = provDetailQuery.data?.places[0]?.id;
    if (first !== undefined && /^l\d+$/i.test(first)) {
      setResolvedPlaceId(first.toLowerCase());
    }
  }, [provDetailQuery.data, resolvedPlaceId]);

  const query = useWindowQuery<PlaceDetailView & { readonly kind: "place_detail" }>(
    `place_detail:${resolvedPlaceId}`,
    { kind: "place_detail", place_id: resolvedPlaceId },
    /^l\d+$/i.test(resolvedPlaceId),
  );

  // Sync the province dropdown once per newly loaded direct `l*` place subject.
  useEffect(() => {
    const ownerProv = query.data?.province_id;
    if (
      ownerProv &&
      /^v\d+$/i.test(ownerProv) &&
      resolvedPlaceId.length > 0 &&
      lastSyncedPlaceRef.current !== resolvedPlaceId
    ) {
      lastSyncedPlaceRef.current = resolvedPlaceId;
      setSelectedProvId(ownerProv);
    }
  }, [query.data?.province_id, resolvedPlaceId]);

  const runProjectAction = async (action: string): Promise<void> => {
    const place = query.data;
    if (place === null) return;
    const rawAmt = (fundInputRef.current?.value ?? fundAmountText).trim();
    const amt = Number.parseFloat(rawAmt);
    if (!Number.isFinite(amt) || amt <= 0) {
      playUiCue("refusal");
      setCmdStatus({
        ok: false,
        message: uiText(
          lang,
          "Enter a valid positive Linh Thạch amount.",
          "Hãy nhập số lượng Linh Thạch hợp lệ (> 0).",
          "请输入有效的正数灵石金额。",
        ),
        errorCode: "invalid_amount",
      });
      return;
    }
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await dispatchWindowCommand({
      kind: "great_project_action",
      project_id: place.great_project_id ?? place.place_id,
      action,
      amount_lt: amt,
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
  const playerAtPlace =
    data !== null &&
    playerQuery.data?.location_id !== null &&
    playerQuery.data?.location_id !== undefined &&
    playerQuery.data.location_id === data.place_id;
  const matchedProject =
    data?.great_project_id !== null && data?.great_project_id !== undefined
      ? provDetailQuery.data?.great_projects.find((gp) => gp.id === data.great_project_id)
      : undefined;
  const heroArtUrl = data !== null
    ? resolvePlaceArt(data.place_id, data.place_kind, null)
    : resolvePlaceArt(resolvedPlaceId || "l1");
  const provincePlaces = (provDetailQuery.data?.places ?? []).filter(
    (p) => foldedFilter.length === 0 || fold(`${p.name} ${p.kind} ${p.id}`).includes(foldedFilter),
  );

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={busyCmd ? undefined : onClose}>
      <div
        ref={dialogRef}
        className="ttd-kit-card-framed"
        style={FRAME_STYLE}
        data-testid="overlay-places_panel"
        role="dialog"
        aria-modal="true"
        aria-label={uiText(lang, "Places Atlas", "Địa Chí Linh Địa", "地点图志")}
        onClick={(ev) => ev.stopPropagation()}
      >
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
                {data?.name ?? uiText(lang, "Places Atlas", "Địa Chí Linh Địa", "地点图志")}
              </h2>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
                {provDetailQuery.data?.name ? `${provDetailQuery.data.name} · ` : ""}
                {resolvedPlaceId || uiText(lang, "Surveying realm...", "Đang khảo sát...", "正在勘察...")}
              </div>
            </div>
            <button type="button" className="ttd-chrome-btn" disabled={busyCmd} onClick={onClose} data-testid="btn-close-places_panel" aria-label={uiText(lang, "Close", "Đóng", "关闭")}>
              ×
            </button>
          </div>
        </div>

        {/* Warm Parchment Atlas Layout */}
        <div className="ttd-parchment-window" style={{ position: "relative", padding: "10px 12px 14px", overflowY: "auto", display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))", gap: 10 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", right: -24, bottom: -24, width: 180, height: 180, opacity: 0.05, objectFit: "contain", pointerEvents: "none" }} />

          {/* Left: Province Place Roster */}
          <aside style={{ ...SECTION_STYLE, position: "relative", zIndex: 1, maxHeight: 460, overflowY: "auto" }}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                <img src="/assets/icons/ui/win_places.png" alt="" width={15} height={15} />
                {uiText(lang, "Atlas Sites", "Danh Lục", "地点名录")}
              </span>
              <span style={SUBTLE_LABEL_STYLE}>{provincePlaces.length}</span>
            </h3>
            {provincesError !== null && (
              <div style={{ ...ERROR_NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }} role="alert" data-testid="places-province-list-error">
                <span>{formatUserCommandError({ ok: false, message: provincesError, errorCode: null }, lang)}</span>
                <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setProvincesRetryNonce((n) => n + 1)}>
                  {uiText(lang, "Retry", "Thử lại", "重试")}
                </button>
              </div>
            )}
            <select
              className="ttd-input"
              aria-label={uiText(lang, "Select province", "Chọn châu quận", "选择州郡")}
              value={selectedProvId}
              onChange={(ev) => {
                playUiCue("tab_switch");
                setSelectedProvId(ev.currentTarget.value);
                setResolvedPlaceId("");
              }}
            >
              {allProvinces.map((p) => (
                <option key={p.id} value={p.id}>
                  {p.name}
                </option>
              ))}
            </select>
            <UncontrolledTextInput
              id="places-atlas-search"
              type="search"
              className="ttd-input"
              ariaLabel={uiText(lang, "Filter sites", "Lọc địa điểm", "筛选地点")}
              placeholder={uiText(lang, "Filter sites...", "Lọc địa điểm...", "筛选地点...")}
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
                {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
              </div>
            )}

            {!/^l\d+$/i.test(resolvedPlaceId) && !query.loading && (
              <div style={NOTICE_STYLE}>
                {provDetailQuery.data !== null && provDetailQuery.data.places.length === 0
                  ? uiText(lang, "This province currently has no recorded place sites.", "Châu quận này hiện chưa có địa điểm nào.", "此州郡暂无已记录地点。")
                  : uiText(lang, "No specific place site at cursor.", "Không có địa điểm cụ thể tại đây.", "光标处无具体地点。")}
              </div>
            )}

            {query.loading && data === null && (
              <div style={NOTICE_STYLE}>{uiText(lang, "Surveying local spirit veins...", "Đang khảo sát linh mạch...", "正在勘察当地灵脉...")}</div>
            )}

            {query.error !== null && (
              <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="places-detail-error">
                {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
              </div>
            )}

            {data !== null && (
              <>
                <PlaceLandPlate place={data} lang={lang} />

                <div style={FILTER_ROW_STYLE}>
                  {data.tile !== null && (
                    <button type="button" className="ttd-btn ttd-btn-compact" style={{ display: "inline-flex", alignItems: "center", gap: 4 }} onClick={() => data.tile !== null && jumpToProvinceTile(data.tile, 8)}>
                      <img src="/assets/icons/ui/prov_access.png" alt="" width={13} height={13} />
                      {uiText(lang, "Jump on Map", "Tới Bản Đồ", "定位到地图")}
                    </button>
                  )}
                  <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-active" disabled={busyCmd} style={{ display: "inline-flex", alignItems: "center", gap: 4 }} onClick={() => void runPlaceVerb("travel")}>
                    <img src="/assets/icons/symbols/sym_travel.png" alt="" width={13} height={13} />
                    {uiText(lang, "Travel Here", "Di Chuyển", "前往此处")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd || !playerAtPlace}
                    style={{ display: "inline-flex", alignItems: "center", gap: 4 }}
                    onClick={() => void runPlaceVerb("explore")}
                  >
                    <img src="/assets/icons/ui/bubble_explore.png" alt="" width={13} height={13} />
                    {uiText(lang, "Explore", "Thám Hiểm", "探索")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={data.tile === null}
                    style={{ display: "inline-flex", alignItems: "center", gap: 4 }}
                    onClick={() => {
                      if (data.tile === null) return;
                      onClose();
                      navigateToWindow("abode", `${data.tile[0]},${data.tile[1]}`);
                    }}
                  >
                    <img src="/assets/icons/ui/bubble_abode.png" alt="" width={13} height={13} />
                    {uiText(lang, "Abode", "Động Phủ", "洞府")}
                  </button>
                </div>

                {(data.residents.length > 0 || data.residents_sample.length > 0) && (
                  <section style={SECTION_STYLE}>
                    <h3 style={SECTION_TITLE_STYLE}>
                      <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                        <img src="/assets/icons/ui/bubble_people.png" alt="" width={14} height={14} />
                        {uiText(lang, "Resident Cultivators", "Tu Sĩ Hiện Diện", "驻留修士")}
                      </span>
                      <span style={SUBTLE_LABEL_STYLE}>{data.resident_count}</span>
                    </h3>
                    <div style={FILTER_ROW_STYLE}>
                      {data.residents.length > 0
                        ? data.residents.map((resident) => (
                            <EntityLink
                              key={resident.person_id}
                              entityKey={resident.person_id}
                              label={resident.name}
                              targetKind="character"
                              onAfterNavigate={onClose}
                            />
                          ))
                        : data.residents_sample.map((entry, idx) =>
                            /^p\d+$/i.test(entry.trim()) ? (
                              <EntityLink
                                key={`${entry}-${idx}`}
                                entityKey={entry.trim()}
                                label={entry.trim()}
                                targetKind="character"
                                onAfterNavigate={onClose}
                              />
                            ) : (
                              <button
                                key={`${entry}-${idx}`}
                                type="button"
                                className="ttd-tooltip-link"
                                style={{ ...PILL_BADGE_STYLE, cursor: "pointer" }}
                                onClick={() => {
                                  onClose();
                                  navigateToWindow("character_finder", entry);
                                }}
                              >
                                {entry}
                              </button>
                            ),
                          )}
                    </div>
                  </section>
                )}

                <section style={SECTION_STYLE}>
                  <h3 style={SECTION_TITLE_STYLE}>
                    <span>{uiText(lang, "Great Project", "Đại Công Trình", "奇观工程")}</span>
                    <span style={PILL_BADGE_STYLE}>{data.great_project_id ?? uiText(lang, "Site Slot", "Địa điểm", "工程位")}</span>
                  </h3>
                  {data.great_project_id !== null && (
                    <img
                      src={resolveGreatProjectArt(
                        matchedProject?.kind ?? data.great_project_id,
                        matchedProject?.stage ?? 0,
                      )}
                      alt={matchedProject?.name ?? data.great_project_id}
                      style={{ width: "100%", height: 92, objectFit: "cover", borderRadius: 3, border: "1px solid var(--ttd-sepia-line)" }}
                    />
                  )}
                  <div style={{ display: "flex", gap: 6, alignItems: "center", flexWrap: "wrap" }}>
                    <UncontrolledTextInput
                      id="places-fund-input"
                      inputRef={fundInputRef}
                      className="ttd-input"
                      ariaLabel={uiText(lang, "Great project funding amount", "Số Linh Thạch đóng góp công trình", "奇观工程出资额")}
                      defaultValue={fundAmountText}
                      placeholder="100"
                      debounceMs={60}
                      onDebouncedChange={(raw) => setFundAmountText(raw.trim())}
                      onCommit={(v) => setFundAmountText(v.trim())}
                    />
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd || data.great_project_id === null} data-testid="btn-great-project-pledge" onClick={() => void runProjectAction("pledge")}>
                      {uiText(lang, "Pledge", "Cam kết", "认捐")}
                    </button>
                    <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busyCmd || data.great_project_id === null} data-testid="btn-great-project-fund" onClick={() => void runProjectAction("fund")}>
                      {uiText(lang, "Fund", "Đóng góp", "出资")}
                    </button>
                    <button type="button" className="ttd-btn ttd-btn-compact" disabled={busyCmd || data.great_project_id === null} data-testid="btn-great-project-repair" onClick={() => void runProjectAction("repair")}>
                      {uiText(lang, "Repair", "Tu sửa", "修缮")}
                    </button>
                  </div>
                </section>

                <PlacesDiscoverySection
                  placeId={data.place_id}
                  placeKind={data.place_kind}
                  playerAtPlace={playerAtPlace}
                  residents={data.residents}
                  busy={busyCmd}
                  lang={lang}
                  onResult={(res) => {
                    setCmdStatus(res);
                    if (res.ok) query.refetch();
                  }}
                />
              </>
            )}
          </div>
        </div>
      </div>
    </div>
  );
}

export default PlacesPanelOverlay;
