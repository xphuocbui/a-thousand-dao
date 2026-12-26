/**
 * Auto-registered `provinces` panel backed by live `ViewReq::ProvinceDetail`.
 *
 * Fixes RC08-P1-37 (default empty subject to player's province, province switcher bar,
 * exact `fund_building` rank+sect ownership check, remote `Explore` & already-here `Travel`
 * guards with 2-step season-spend confirm, removed fabricated place metrics),
 * RC08-P1-47 (hotkey `"v"`, honors `locked`), RC08-P2-04 (`zh_CN`),
 * and RC08-P3-09 (ARIA `tablist`/`tab` + removed redundant tooltip portal).
 */

import { useEffect, useRef, useState } from "react";
import type { AbodeDetailView, CharacterView, PlaceDetailView, ProvinceDetailView, ProvincePlaceDto } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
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
  dispatchWindowCommand,
  formatNum,
  formatUserCommandError,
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
import { isSectLeadRank } from "../sect/sect_helpers.js";
import { ProvincePlacesTab } from "./ProvincePlacesTab.js";
import { ProvinceBuildingsTab, ProvinceProjectsTab, normalizeProvinceBuildingWorkId } from "./ProvinceWorksTab.js";

export const route: WindowRouteMeta = {
  kind: "provinces",
  surface: "panel",
  hotkey: "v",
  titleKey: "ui.provinces.title",
};

type ProvinceTabId = "overview" | "places" | "buildings" | "projects" | "modifiers";
type ExtendedCharacterView = CharacterView & { readonly sect_rank_id?: string | null };

const TABS: ReadonlyArray<{
  readonly id: ProvinceTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly iconUrl: string;
}> = [
  { id: "overview", en: "Overview", vi: "Tổng quan", zh: "总览", iconUrl: "/assets/icons/ui/win_provinces.png" },
  { id: "places", en: "Places", vi: "Địa danh", zh: "地点", iconUrl: "/assets/icons/ui/win_places.png" },
  { id: "buildings", en: "Buildings", vi: "Kiến trúc", zh: "建筑", iconUrl: "/assets/icons/buildings/scripture_pavilion.png" },
  { id: "projects", en: "Projects", vi: "Công trình", zh: "大工程", iconUrl: "/assets/icons/ui/bubble_work.png" },
  { id: "modifiers", en: "Breakdown", vi: "Chi tiết", zh: "明细", iconUrl: "/assets/icons/ui/badge_star_dao.png" },
];

/**
 * Resolves the province ID to load, falling back to `"v1"` once player/place queries
 * have settled in Observer mode or unembodied states so the panel never renders blank (`RC8C-P1-08`).
 */
export function resolveProvinceTargetId(params: {
  readonly manualProvinceId: string;
  readonly explicitSubject: string;
  readonly homeProvinceId: string;
  readonly playerLoading: boolean;
  readonly playerPlaceLoading: boolean;
}): string {
  if (params.manualProvinceId.length > 0) return params.manualProvinceId;
  if (params.explicitSubject.length > 0) return params.explicitSubject;
  if (params.homeProvinceId.length > 0) return params.homeProvinceId;
  if (!params.playerLoading && !params.playerPlaceLoading) return "v1";
  return "";
}

function ProvincesPanel({ subject, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const explicitSubject = useResolvedSubject("provinces", subject);
  const [manualProvinceId, setManualProvinceId] = useState("");
  const jumpInputRef = useRef<HTMLInputElement | null>(null);
  const [jumpDraft, setJumpDraft] = useState("");
  const [activeTab, setActiveTab] = useState<ProvinceTabId>("overview");
  const [jumpMessage, setJumpMessage] = useState<string | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [armedVerb, setArmedVerb] = useState<{ kind: "travel" | "explore"; targetId: string; label: string } | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    setManualProvinceId("");
    setArmedVerb(null);
  }, [explicitSubject]);

  const playerQuery = useWindowQuery<ExtendedCharacterView & { readonly kind: "character_detail" }>(
    "provinces_player_state",
    { kind: "character_detail", person_id: null },
  );
  const playerLoc = playerQuery.data?.location_id ?? null;
  const abodeQuery = useWindowQuery<AbodeDetailView & { readonly kind: "abode_detail" }>(
    "abode_detail:prov_home",
    { kind: "abode_detail" },
  );
  const playerHomeId = abodeQuery.data?.place_id ?? null;
  const playerPlaceQuery = useWindowQuery<PlaceDetailView & { readonly kind: "place_detail" }>(
    `place_detail:prov_home:${playerLoc ?? "none"}`,
    { kind: "place_detail", place_id: playerLoc ?? "" },
    playerLoc !== null && playerLoc.length > 0,
  );
  const homeProvinceId = playerPlaceQuery.data?.province_id ?? "";
  const resolvedProvinceId = resolveProvinceTargetId({
    manualProvinceId,
    explicitSubject,
    homeProvinceId,
    playerLoading: playerQuery.loading,
    playerPlaceLoading: playerPlaceQuery.loading,
  });
  const shouldLoadProvince =
    resolvedProvinceId.length > 0 &&
    (manualProvinceId.length > 0 || explicitSubject.length > 0 || (!playerQuery.loading && !playerPlaceQuery.loading));

  useEffect(() => {
    setArmedVerb(null);
  }, [resolvedProvinceId]);

  const query = useWindowQuery<ProvinceDetailView & { readonly kind: "province_detail" }>(
    `province_detail:${resolvedProvinceId || "pending"}`,
    { kind: "province_detail", province_id: resolvedProvinceId },
    shouldLoadProvince,
  );

  const data = query.data;
  const playerInProvince =
    data !== null && playerLoc !== null && data.places.some((p) => p.id === playerLoc);
  const playerSectId = playerQuery.data?.sect_id ?? "";
  const playerIsLead = isSectLeadRank(playerQuery.data?.sect_rank, playerQuery.data?.sect_rank_id);
  const ownsProvince =
    data !== null &&
    playerSectId.length > 0 &&
    data.owner_sect_id === playerSectId;
  // Matches `abode_beasts.rs:609-646`: sect membership + Elder/Head rank + owning sect (no colocation requirement).
  const canFundBuilding = playerSectId.length > 0 && playerIsLead && ownsProvince;
  const fundBlockReason = playerSectId.length === 0
    ? uiText(lang, "Join a sect to fund province buildings.", "Cần gia nhập tông môn để góp vốn kiến trúc châu.", "须加入宗门方可资助州府建筑。")
    : !playerIsLead
      ? uiText(lang, "Only Elders or the Sect Head may fund province buildings.", "Chỉ Trưởng Lão hoặc Tông Chủ mới được góp vốn kiến trúc.", "仅长老或宗主可资助州府建筑。")
      : !ownsProvince
        ? uiText(lang, "Your sect does not control this province.", "Tông môn của bạn không quản lý châu này.", "本宗未管辖此州。")
        : null;

  const handleJump = (tile: readonly [number, number], label: string): void => {
    const ok = jumpToProvinceTile(tile, 8);
    playUiCue(ok ? "button_click" : "refusal");
    setJumpMessage(
      ok
        ? uiText(lang, `Camera jumped to ${label} (${tile[0]}, ${tile[1]})`, `Đã di chuyển tới ${label} (${tile[0]}, ${tile[1]})`, `镜头已移至 ${label} (${tile[0]}, ${tile[1]})`)
        : uiText(lang, "Map controls unavailable", "Chưa kết nối bản đồ", "地图控制暂不可用"),
    );
  };

  const runCmd = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusy(true);
    setCmdStatus(null);
    const res = await fn();
    setBusy(false);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) {
      query.refetch();
      playerQuery.refetch();
    }
  };

  const disabledAll = busy || locked;
  const seatPlace =
    data !== null
      ? (data.places.find((p) => p.id === data.seat_place_id) ?? data.places[0] ?? null)
      : null;
  const seatPlaceQuery = useWindowQuery<PlaceDetailView & { readonly kind: "place_detail" }>(
    `place_detail:prov_seat:${seatPlace?.id ?? "none"}`,
    { kind: "place_detail", place_id: seatPlace?.id ?? "" },
    seatPlace !== null && seatPlace.id.length > 0,
  );
  const atSeatPlace = seatPlace !== null && playerLoc !== null && seatPlace.id === playerLoc;

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-provinces">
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
            {data !== null ? data.name : uiText(lang, "Province Ledger", "Hồ Sơ Châu Quận", "州府录")}
          </h2>
          {data !== null && (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
              {data.region_name || data.region_id}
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
            {uiText(lang, "Seat", "Thủ phủ", "州治")}
          </button>
        )}
      </header>

      {/* Province switcher */}
      <div style={{ display: "flex", gap: 4, alignItems: "center", flexWrap: "wrap" }}>
        {homeProvinceId.length > 0 && (
          <button
            type="button"
            className={`ttd-btn ttd-btn-compact ${resolvedProvinceId === homeProvinceId ? "ttd-btn-active" : ""}`}
            data-testid="btn-province-home"
            onClick={() => setManualProvinceId(homeProvinceId)}
          >
            {uiText(lang, "Current Province", "Châu hiện tại", "当前州府")}
          </button>
        )}
        <div style={{ flex: 1, minWidth: 120 }}>
          <UncontrolledTextInput
            inputRef={jumpInputRef}
            className="ttd-input"
            type="text"
            placeholder={uiText(lang, "Province ID (e.g. v12)...", "Mã châu (vd: v12)...", "州府编号（如 v12）...")}
            ariaLabel={uiText(lang, "Switch province ID", "Chuyển châu quận", "切换州府")}
            debounceMs={60}
            onDebouncedChange={(raw) => setJumpDraft(raw)}
            onCommit={(val) => {
              const trimmed = val.trim();
              if (/^v\d+$/i.test(trimmed)) {
                setManualProvinceId(trimmed.toLowerCase());
                setJumpDraft("");
                if (jumpInputRef.current !== null) jumpInputRef.current.value = "";
              }
            }}
          />
        </div>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={!/^v\d+$/i.test((jumpInputRef.current?.value ?? jumpDraft).trim())}
          data-testid="btn-province-switch"
          onClick={() => {
            const trimmed = (jumpInputRef.current?.value ?? jumpDraft).trim();
            if (!/^v\d+$/i.test(trimmed)) return;
            setManualProvinceId(trimmed.toLowerCase());
            setJumpDraft("");
            if (jumpInputRef.current !== null) jumpInputRef.current.value = "";
          }}
        >
          {uiText(lang, "Go", "Mở", "前往")}
        </button>
      </div>

      <div role="tablist" aria-label={uiText(lang, "Province tabs", "Mục châu quận", "州府分页")} style={FILTER_ROW_STYLE}>
        {TABS.map((t) => (
          <button
            key={t.id}
            type="button"
            role="tab"
            aria-selected={activeTab === t.id}
            style={activeTab === t.id ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
            data-testid={`province-tab-${t.id}`}
            onClick={() => {
              setActiveTab(t.id);
              playUiCue("tab_switch");
            }}
          >
            <img src={t.iconUrl} alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
            {uiText(lang, t.en, t.vi, t.zh)}
          </button>
        ))}
      </div>

      {armedVerb !== null && (
        <div style={{ ...NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }} role="alertdialog" data-testid="province-season-confirm">
          <span>
            {armedVerb.kind === "travel"
              ? uiText(lang, `Spend 1 season to travel to ${armedVerb.label}?`, `Tốn 1 mùa để tới ${armedVerb.label}?`, `消耗 1 季前往 ${armedVerb.label}？`)
              : uiText(lang, `Spend 1 season to explore ${armedVerb.label}?`, `Tốn 1 mùa để thám hiểm ${armedVerb.label}?`, `消耗 1 季探索 ${armedVerb.label}？`)}
          </span>
          <span style={{ display: "flex", gap: 4 }}>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={disabledAll}
              data-testid="btn-province-confirm-verb"
              onClick={() => {
                const v = armedVerb;
                setArmedVerb(null);
                void runCmd(() => dispatchWindowCommand({ kind: "run_turn_verb", verb: { kind: v.kind }, count: 1, target_id: v.targetId }));
              }}
            >
              {uiText(lang, "Confirm (1 season)", "Xác nhận (1 mùa)", "确认 (1季)")}
            </button>
            <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setArmedVerb(null)}>
              {uiText(lang, "Cancel", "Hủy", "取消")}
            </button>
          </span>
        </div>
      )}

      {jumpMessage !== null && <div style={NOTICE_STYLE} role="status">{jumpMessage}</div>}
      {cmdStatus !== null && (
        <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"}>
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}
      {(query.loading || (!shouldLoadProvince && data === null)) && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading province details...", "Đang tải thông tin châu quận...", "正在载入州府详情...")}</div>
      )}
      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}
      {!query.loading && shouldLoadProvince && query.error === null && data === null && (
        <div style={NOTICE_STYLE} data-testid="province-empty-notice">
          {uiText(
            lang,
            "No province selected. Enter a province ID above or click a province on the map.",
            "Chưa chọn châu quận nào. Nhập mã châu ở trên hoặc nhấn vào bản đồ.",
            "未选择州府。请在上方输入州府编号或在地图上点击州府。",
          )}
        </div>
      )}

      {data !== null && (
        <>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(4, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
            <div style={PANEL_KPI_STYLE}>
              <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
                <img src="/assets/icons/ui/prov_pop.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "Pop.", "Dân số", "人口")}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>{formatNum(data.population, 0)}</strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
                <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "Tax", "Thuế", "税基")}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>{formatNum(data.tax_base, 1)}</strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
                <img src="/assets/icons/ui/prov_dev.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "Infra", "Hạ tầng", "基建")}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>{formatNum(data.infra, 2)}</strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 3 }}>
                <img src="/assets/icons/ui/prov_access.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
                {uiText(lang, "Places", "Địa danh", "地点")}
              </span>
              <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>{data.places.length}</strong>
            </div>
          </div>

          {activeTab === "overview" && (
            <>
              {seatPlace !== null && seatPlaceQuery.data !== null && (
                <PlaceLandPlate lang={lang} place={seatPlaceQuery.data} />
              )}

              <section style={PANEL_SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Province Terrain & Infrastructure", "Địa Thế & Kiến Trúc", "地势与基建")}</span>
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
                    {uiText(lang, "Roads", "Đường xá", "道路")} {formatNum(data.infra, 1)}
                  </span>
                </div>
                <div style={{ display: "flex", gap: 6, flexWrap: "wrap" }}>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-commit"
                    disabled={disabledAll || seatPlace === null || atSeatPlace}
                    title={atSeatPlace ? uiText(lang, "Already at province seat.", "Đang ở thủ phủ.", "已在此州治。") : undefined}
                    onClick={() => {
                      if (seatPlace !== null && !atSeatPlace) {
                        setArmedVerb({ kind: "travel", targetId: seatPlace.id, label: seatPlace.name });
                      }
                    }}
                  >
                    {atSeatPlace
                      ? uiText(lang, "At Seat", "Đang ở thủ phủ", "已在此治")
                      : uiText(lang, "Travel to Seat", "Tới thủ phủ", "前往州治")}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={disabledAll || !playerInProvince}
                    title={!playerInProvince ? uiText(lang, "Travel to this province before exploring.", "Hãy tới châu này trước khi thám hiểm.", "须前往此州方可探索。") : undefined}
                    onClick={() => {
                      if (playerInProvince) {
                        setArmedVerb({ kind: "explore", targetId: playerLoc ?? seatPlace?.id ?? data.province_id, label: data.name });
                      }
                    }}
                  >
                    {uiText(lang, "Explore Province", "Thám hiểm", "探索州府")}
                  </button>
                </div>
              </section>
            </>
          )}

          {activeTab === "places" && (
            <ProvincePlacesTab
              province={data}
              playerLocationId={playerLoc}
              playerInProvince={playerInProvince}
              lang={lang}
              busy={disabledAll}
              onJumpTile={handleJump}
              onTravelPlace={(pl: ProvincePlaceDto) => setArmedVerb({ kind: "travel", targetId: pl.id, label: pl.name })}
              onExploreProvince={(pl: ProvincePlaceDto | null) =>
                setArmedVerb({ kind: "explore", targetId: playerLoc ?? pl?.id ?? data.province_id, label: data.name })
              }
            />
          )}

          {activeTab === "buildings" && (
            <ProvinceBuildingsTab
              province={data}
              lang={lang}
              busy={disabledAll}
              canFund={canFundBuilding}
              fundDisabledReason={fundBlockReason}
              onFundBuilding={(buildingId) =>
                void runCmd(() =>
                  dispatchWindowCommand({
                    kind: "abode_op",
                    op: "fund_building",
                    place_id: data.province_id,
                    work_id: normalizeProvinceBuildingWorkId(buildingId),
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
              playerId={playerQuery.data?.person_id ?? null}
              playerLocationId={playerLoc}
              playerHomeId={playerHomeId}
              playerSectId={playerSectId.length > 0 ? playerSectId : null}
              playerRank={playerQuery.data?.sect_rank ?? null}
              playerRankId={playerQuery.data?.sect_rank_id ?? null}
              playerBalanceLt={playerQuery.data?.balance_lt ?? null}
              ownsProvince={ownsProvince}
              lang={lang}
              busy={disabledAll}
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
              onToggleAccess={(projectId, nextOpen) =>
                void runCmd(() =>
                  dispatchWindowCommand({
                    kind: "world_misc_op",
                    op: "toggle_great_project_access",
                    target_id: projectId,
                    aux_id: null,
                    flag: nextOpen,
                  }),
                )
              }
            />
          )}

          {activeTab === "modifiers" && (
            <section style={PANEL_SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Detailed Breakdowns", "Chi Tiết Tính Toán", "详细构成")}</span>
              </h3>
              {data.breakdowns.length === 0 ? (
                <div style={NOTICE_STYLE}>{uiText(lang, "No modifiers recorded.", "Không có hiệu ứng bổ sung.", "暂无修正项。")}</div>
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
