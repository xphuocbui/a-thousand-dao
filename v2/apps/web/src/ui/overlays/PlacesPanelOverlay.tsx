/**
 * Auto-registered `places_panel` modal overlay backed by live `ViewReq::PlaceDetail`.
 *
 * Displays `PlaceLandPlate`, resident samples, map jump button, and Great Project
 * controls (`Command::GreatProjectAction`: pledge, fund, repair, name).
 */

import { useEffect, useState, type CSSProperties } from "react";
import type { PlaceDetailView, ProvinceDetailView, ProvinceListView } from "@ttd/bridge-types";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { IllustratedFrame } from "../components/IllustratedFrame.js";
import { PlaceLandPlate } from "../components/PlaceLandPlate.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  fetchWindowView,
  jumpToProvinceTile,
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
  padding: 16,
  pointerEvents: "auto",
};

function PlacesPanelOverlay({ subject, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const [resolvedPlaceId, setResolvedPlaceId] = useState(subject.trim());
  const [fundAmountText, setFundAmountText] = useState("100");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  // If opened without an explicit place ID, resolve the first live place from Y200 WorldDb.
  useEffect(() => {
    const clean = subject.trim();
    if (clean.length > 0) {
      setResolvedPlaceId(clean);
      return undefined;
    }
    let cancelled = false;
    void fetchWindowView<ProvinceListView & { readonly kind: "province_list" }>({
      kind: "province_list",
      offset: 0,
      limit: 1,
    })
      .then((list) => {
        const provId = list.rows[0]?.id;
        if (provId === undefined) return null;
        return fetchWindowView<ProvinceDetailView & { readonly kind: "province_detail" }>({
          kind: "province_detail",
          province_id: provId,
        });
      })
      .then((detail) => {
        if (cancelled || detail === null) return;
        const firstPlace = detail.places[0]?.id ?? "l0";
        setResolvedPlaceId(firstPlace);
      })
      .catch(() => {
        if (!cancelled) setResolvedPlaceId("l0");
      });
    return () => {
      cancelled = true;
    };
  }, [subject]);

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
    if (res.ok) query.refetch();
  };

  const data = query.data;

  return (
    <div
      style={BACKDROP_STYLE}
      data-testid="overlay-places_panel"
      role="dialog"
      aria-modal="true"
      aria-label={uiText(lang, "Place Details", "Chi Tiết Địa Điểm")}
    >
      <div style={{ width: 520, maxWidth: "calc(100vw - 32px)", maxHeight: "calc(100vh - 32px)", overflowY: "auto" }}>
        <IllustratedFrame
          title={data?.name ?? uiText(lang, "Spirit Place Survey", "Khảo Sát Linh Địa")}
          subtitle={resolvedPlaceId || uiText(lang, "Resolving site...", "Đang tìm địa điểm...")}
          emblemLabel="ĐỊA"
          compact
          headerAction={
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={onClose}
              data-testid="btn-close-places_panel"
            >
              ✕
            </button>
          }
        >
          {cmdStatus !== null && (
            <div
              style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
              role={cmdStatus.ok ? "status" : "alert"}
              data-testid="places-command-status"
            >
              {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
              {cmdStatus.message}
            </div>
          )}

          {query.loading && data === null && (
            <div style={NOTICE_STYLE}>
              {uiText(lang, "Surveying local spirit veins...", "Đang khảo sát linh mạch...")}
            </div>
          )}

          {query.error !== null && (
            <div style={ERROR_NOTICE_STYLE} role="alert">
              {query.error}
            </div>
          )}

          {data !== null && (
            <>
              <PlaceLandPlate place={data} lang={lang} />

              <div style={FILTER_ROW_STYLE}>
                {data.tile !== null && (
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    onClick={() => {
                      if (data.tile !== null) {
                        jumpToProvinceTile(data.tile, 8);
                      }
                    }}
                  >
                    {uiText(lang, "Jump on Map", "Tới Trên Bản Đồ")}
                  </button>
                )}
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busyCmd}
                  onClick={() =>
                    void (async () => {
                      setBusyCmd(true);
                      const res = await dispatchWindowCommand({
                        kind: "run_turn_verb",
                        verb: { kind: "travel" },
                        count: 1,
                        target_id: data.place_id,
                      });
                      setBusyCmd(false);
                      setCmdStatus(res);
                    })()
                  }
                >
                  {uiText(lang, "Travel Here", "Di Chuyển Tới")}
                </button>
              </div>

              {data.residents_sample.length > 0 && (
                <section style={SECTION_STYLE}>
                  <h3 style={SECTION_TITLE_STYLE}>
                    <span>{uiText(lang, "Notable Residents", "Tu Sĩ Hiện Diện")}</span>
                    <span style={SUBTLE_LABEL_STYLE}>{data.resident_count}</span>
                  </h3>
                  <div style={FILTER_ROW_STYLE}>
                    {data.residents_sample.map((name, idx) => (
                      <span key={`${name}-${idx}`} style={PILL_BADGE_STYLE}>
                        {name}
                      </span>
                    ))}
                  </div>
                </section>
              )}

              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Great Project Controls", "Đại Công Trình")}</span>
                  <span style={PILL_BADGE_STYLE}>
                    {data.great_project_id ?? uiText(lang, "Site Slot", "Địa điểm")}
                  </span>
                </h3>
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
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    data-testid="btn-great-project-pledge"
                    onClick={() => void runProjectAction("pledge")}
                  >
                    {uiText(lang, "Pledge", "Cam kết")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    data-testid="btn-great-project-fund"
                    onClick={() => void runProjectAction("fund")}
                  >
                    {uiText(lang, "Fund", "Đóng góp")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    data-testid="btn-great-project-repair"
                    onClick={() => void runProjectAction("repair")}
                  >
                    {uiText(lang, "Repair", "Tu sửa")}
                  </button>
                </div>
              </section>
            </>
          )}
        </IllustratedFrame>
      </div>
    </div>
  );
}

export default PlacesPanelOverlay;
