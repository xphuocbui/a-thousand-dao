/**
 * Auto-registered `provinces` panel backed by live `ViewReq::ProvinceDetail`.
 *
 * Song-Ming multi-section province sheet (Overview, Places, Buildings, Great Projects,
 * Breakdowns) with real `PlaceLandPlate`, 21 building icons, 55 Great Project stage
 * illustrations, `abode_op` (`fund_building`), `great_project_action`, and map jumps.
 */

import { useState } from "react";
import type { CharacterView, ProvinceDetailView, ProvincePlaceDto } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  PlaceLandPlate,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatNum,
  getWindowL10n,
  jumpToProvinceTile,
  resolveBuildingIcon,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  PANEL_KPI_STYLE,
  PANEL_SECTION_STYLE,
  PANEL_TAB_ACTIVE_STYLE,
  PANEL_TAB_STYLE,
} from "../../components/panel_styles.js";
import { ProvincePlacesTab } from "./ProvincePlacesTab.js";
import { ProvinceBuildingsTab, ProvinceProjectsTab } from "./ProvinceWorksTab.js";

export const route: WindowRouteMeta = {
  kind: "provinces",
  surface: "panel",
  hotkey: "p",
  titleKey: "ui.provinces.title",
};

type ProvinceTabId = "overview" | "places" | "buildings" | "projects" | "modifiers";

const TABS: ReadonlyArray<{
  readonly id: ProvinceTabId;
  readonly en: string;
  readonly vi: string;
  readonly iconUrl: string;
}> = [
  { id: "overview", en: "Overview", vi: "Tổng quan", iconUrl: "/assets/icons/ui/win_provinces.png" },
  { id: "places", en: "Places", vi: "Địa danh", iconUrl: "/assets/icons/ui/win_places.png" },
  { id: "buildings", en: "Buildings", vi: "Kiến trúc", iconUrl: "/assets/icons/buildings/scripture_pavilion.png" },
  { id: "projects", en: "Projects", vi: "Công trình", iconUrl: "/assets/icons/ui/bubble_work.png" },
  { id: "modifiers", en: "Breakdown", vi: "Chi tiết", iconUrl: "/assets/icons/ui/badge_star_dao.png" },
];

function ProvincesPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedProvinceId = useResolvedSubject("provinces", subject) || "v1";
  const [activeTab, setActiveTab] = useState<ProvinceTabId>("overview");
  const [jumpMessage, setJumpMessage] = useState<string | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busy, setBusy] = useState(false);

  const query = useWindowQuery<ProvinceDetailView & { readonly kind: "province_detail" }>(
    `province_detail:${resolvedProvinceId}`,
    { kind: "province_detail", province_id: resolvedProvinceId },
  );
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "provinces_player_state",
    { kind: "character_detail", person_id: null },
  );

  const data = query.data;
  const playerLoc = playerQuery.data?.location_id ?? null;
  const playerInProvince =
    data !== null && playerLoc !== null && data.places.some((p) => p.id === playerLoc);
  const playerHasSect =
    playerQuery.data !== null && (playerQuery.data.sect_id ?? "").length > 0;
  const canFundBuilding = playerInProvince && playerHasSect;
  const fundBlockReason = !playerHasSect
    ? uiText(lang, "Join a sect to fund province buildings.", "Cần gia nhập tông môn để góp vốn kiến trúc châu.")
    : !playerInProvince
      ? uiText(lang, "Travel to this province first — host funds buildings at your current location.", "Hãy di chuyển tới châu này trước khi góp vốn kiến trúc.")
      : null;

  const handleJump = (tile: readonly [number, number], label: string): void => {
    const ok = jumpToProvinceTile(tile, 8);
    playUiCue(ok ? "button_click" : "refusal");
    setJumpMessage(
      ok
        ? uiText(lang, `Camera jumped to ${label} (${tile[0]}, ${tile[1]})`, `Đã di chuyển tới ${label} (${tile[0]}, ${tile[1]})`)
        : uiText(lang, "Map controls unavailable", "Chưa kết nối bản đồ"),
    );
  };

  const runCmd = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusy(true);
    setCmdStatus(null);
    const res = await fn();
    setBusy(false);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) query.refetch();
  };

  const seatPlace =
    data !== null
      ? (data.places.find((p) => p.id === data.seat_place_id) ?? data.places[0] ?? null)
      : null;

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-provinces">
      <WindowTooltipPortal />

      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 38, height: 38, flexShrink: 0 }}>
          <img src="/assets/icons/ui/win_provinces.png" alt="" aria-hidden="true" width={24} height={24} style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <h2
            style={{
              margin: 0,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-large)",
              color: "var(--ttd-gold-text)",
              overflow: "hidden",
              textOverflow: "ellipsis",
              whiteSpace: "nowrap",
            }}
            data-testid="province-name"
          >
            {data !== null ? data.name : uiText(lang, "Province Ledger", "Hồ Sơ Châu Quận")}
          </h2>
          {data !== null && (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
              {data.province_id} · {data.region_id}
              {data.owner_sect_id !== null && (
                <>
                  {" · "}
                  <EntityLink
                    entityKey={data.owner_sect_id}
                    label={data.owner_sect_name ?? data.owner_sect_id}
                    targetKind="sect"
                    style={{ color: "var(--ttd-gold-tab)" }}
                  />
                </>
              )}
            </div>
          )}
        </div>
        {data !== null && data.seat_tile !== null && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact"
            data-testid="btn-province-jump"
            onClick={() => handleJump(data.seat_tile ?? [0, 0], data.name)}
          >
            <img src="/assets/icons/ui/zoom_fit.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain", marginRight: 3 }} />
            {uiText(lang, "Seat", "Thủ phủ")}
          </button>
        )}
      </header>

      <div style={FILTER_ROW_STYLE}>
        {TABS.map((t) => (
          <button
            key={t.id}
            type="button"
            style={activeTab === t.id ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
            data-testid={`province-tab-${t.id}`}
            onClick={() => {
              setActiveTab(t.id);
              playUiCue("tab_switch");
            }}
          >
            <img src={t.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, t.en, t.vi)}
          </button>
        ))}
      </div>

      {jumpMessage !== null && <div style={NOTICE_STYLE} role="status">{jumpMessage}</div>}
      {cmdStatus !== null && (
        <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"}>
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}
      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading province details...", "Đang tải thông tin châu quận...")}</div>
      )}
      {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

      {data !== null && (
        <>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(4, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
            <div style={PANEL_KPI_STYLE}>
              <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
                <img src="/assets/icons/ui/prov_pop.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "Pop.", "Dân số")}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>{formatNum(data.population, 0)}</strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
                <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "Tax", "Thuế")}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>{formatNum(data.tax_base, 1)}</strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
                <img src="/assets/icons/ui/prov_dev.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "Infra", "Hạ tầng")}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>{formatNum(data.infra, 2)}</strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
                <img src="/assets/icons/ui/prov_access.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "Places", "Địa danh")}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>{data.places.length}</strong>
            </div>
          </div>

          {activeTab === "overview" && (
            <>
              {seatPlace !== null && (
                <PlaceLandPlate
                  lang={lang}
                  place={{
                    place_id: seatPlace.id,
                    name: seatPlace.name,
                    place_kind: seatPlace.kind,
                    province_id: data.province_id,
                    region_id: data.region_id,
                    tile: seatPlace.tile,
                    qi_density: seatPlace.density,
                    danger: seatPlace.danger,
                    has_market: seatPlace.has_market,
                    is_famous: seatPlace.density >= 2.2,
                    owner_sect_id: data.owner_sect_id,
                    owner_sect_name: data.owner_sect_name,
                    resident_count: Math.round(data.population / Math.max(1, data.places.length)),
                    residents_sample: [],
                    great_project_id: data.great_projects[0]?.id ?? null,
                  }}
                />
              )}

              <section style={PANEL_SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Province Terrain & Infrastructure", "Địa Thế & Kiến Trúc")}</span>
                  <span style={PILL_BADGE_STYLE}>{data.buildings.length}</span>
                </h3>
                <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
                  {data.buildings.slice(0, 6).map((b) => (
                    <span key={b.id} style={{ ...PILL_BADGE_STYLE, gap: 4 }}>
                      <img src={resolveBuildingIcon(b.id)} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
                      {b.name} Lv.{b.level}
                    </span>
                  ))}
                  <span style={{ ...PILL_BADGE_STYLE, gap: 4 }}>
                    <img src="/assets/icons/buildings/road.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
                    {uiText(lang, "Roads", "Đường xá")} {formatNum(data.infra, 1)}
                  </span>
                </div>
                <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={busy || seatPlace === null}
                    onClick={() => {
                      if (seatPlace !== null) {
                        void runCmd(() => dispatchWindowCommand({ kind: "run_turn_verb", verb: { kind: "travel" }, count: 1, target_id: seatPlace.id }));
                      }
                    }}
                  >
                    {uiText(lang, "Travel to Seat", "Tới thủ phủ")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busy}
                    onClick={() =>
                      void runCmd(() => dispatchWindowCommand({ kind: "run_turn_verb", verb: { kind: "explore" }, count: 1, target_id: seatPlace?.id ?? data.province_id }))
                    }
                  >
                    {uiText(lang, "Explore Province", "Thám hiểm")}
                  </button>
                </div>
              </section>
            </>
          )}

          {activeTab === "places" && (
            <ProvincePlacesTab
              province={data}
              lang={lang}
              busy={busy}
              onJumpTile={handleJump}
              onTravelPlace={(pl: ProvincePlaceDto) =>
                void runCmd(() => dispatchWindowCommand({ kind: "run_turn_verb", verb: { kind: "travel" }, count: 1, target_id: pl.id }))
              }
              onExploreProvince={(pl: ProvincePlaceDto | null) =>
                void runCmd(() => dispatchWindowCommand({ kind: "run_turn_verb", verb: { kind: "explore" }, count: 1, target_id: pl?.id ?? data.province_id }))
              }
            />
          )}

          {activeTab === "buildings" && (
            <ProvinceBuildingsTab
              province={data}
              lang={lang}
              busy={busy}
              canFund={canFundBuilding}
              fundDisabledReason={fundBlockReason}
              onFundBuilding={(buildingId) =>
                void runCmd(() =>
                  dispatchWindowCommand({
                    kind: "abode_op",
                    op: "fund_building",
                    place_id: data.seat_place_id ?? data.province_id,
                    work_id: buildingId,
                    herb_id: null,
                    plot_index: null,
                    seasons: null,
                  }),
                )
              }
            />
          )}

          {activeTab === "projects" && (
            <ProvinceProjectsTab
              province={data}
              lang={lang}
              busy={busy}
              onProjectAction={(projectId, action, amountLt) =>
                void runCmd(() =>
                  dispatchWindowCommand({
                    kind: "great_project_action",
                    project_id: projectId,
                    action,
                    amount_lt: amountLt,
                  }),
                )
              }
            />
          )}

          {activeTab === "modifiers" && (
            <section style={PANEL_SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Detailed Breakdowns", "Chi Tiết Tính Toán")}</span>
              </h3>
              {data.breakdowns.length === 0 ? (
                <div style={NOTICE_STYLE}>{uiText(lang, "No modifiers recorded.", "Không có hiệu ứng bổ sung.")}</div>
              ) : (
                data.breakdowns.map((bd, idx) => (
                  <BreakdownTable key={`${bd.label_key}-${idx}`} breakdown={bd} l10n={getWindowL10n()} />
                ))
              )}
            </section>
          )}
        </>
      )}
    </div>
  );
}

export default ProvincesPanel;
