/**
 * Auto-registered `provinces` panel matching v1 `province_window.gd` (`V15` + Wave 25b parity):
 * - Clean `Works` tab switching (`setActiveTab("works")`) plus exterior `WorksWing` hinge toggle
 * - `210px` unobstructed hero painting, 2x2 KPI strip with hover tooltips
 * - State badges (`struck`, `war_touched`, `under_connected`) above Modifiers breakdown cards
 * - Commission Great Project wiring (`commission_own_great_project`)
 * - Travel opens the Season Focus modal for that place; this window never holds a staged journey itself
 */

import { useEffect, useRef, useState } from "react";
import type { AbodeDetailView, CharacterView, MapSnapshotView, PlaceDetailView, ProvinceDetailView, ProvincePlaceDto } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostExterior, useProvinceWorksWing, useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import { useSimSession } from "../../hud/use_world_session.js";
import { isImeComposingEvent, isTextInputActive } from "../../input/input_guards.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { effectiveTravelSeasons, estimateTravelSeasonsRaw } from "../../overlays/focus_comparison_helpers.js";
import { hasOpenModalEscLayer, useModalEscLayer } from "../../overlays/modal_focus.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  ERROR_NOTICE_STYLE, NOTICE_STYLE, dispatchWindowCommand, formatUserCommandError,
  isWindowTooltipOpen, jumpToProvinceTile, uiText, useResolvedSubject, useWindowLocale,
  useWindowQuery, warmImageUrls, type WindowCommandResult,
} from "../../components/index.js";
import { getStaticPlaceArtUrl, getStaticProvinceMeta, parseNumericEntityId, useStaticProvinceAtlas } from "../../overlays/world_static_atlas.js";
import { ProvinceEconomyTab } from "./ProvinceEconomyTab.js";
import { ProvinceModifiersTab } from "./ProvinceModifiersTab.js";
import { ProvinceHeroBanner, ProvinceKpiStrip, ProvinceOverviewTab } from "./ProvinceOverviewTab.js";
import { ProvincePlacesTab, resolveProvinceJumpInput } from "./ProvincePlacesTab.js";
import { ProvinceWorksWing, normalizeProvinceBuildingWorkId, playGreatProjectActionSfx } from "./ProvinceWorksTab.js";
import {
  ABOVE_PROVINCES_DRAWER_SELECTOR, PROVINCE_TABS, PROVINCE_WARM_ICONS,
  isDistantProvinceTravelTarget, provinceFundBlockReason, shouldUnwindProvinceWorksOnEscape, type ProvinceTabId,
} from "./province_route_helpers.js";
import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";

export const route: WindowRouteMeta = {
  kind: "provinces",
  surface: "panel",
  hotkey: "v",
  titleKey: "ui.provinces.title",
};

type ExtendedCharacterView = CharacterView & { readonly sect_rank_id?: string | null };

/** Resolves the province ID to load, falling back to `"v1"` once player/place queries settle. */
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

function ProvincesPanel({ subject, section, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const explicitSubject = useResolvedSubject("provinces", subject);
  const worksWing = useProvinceWorksWing();
  const { openOverlay } = useSimSession();
  const staticAtlas = useStaticProvinceAtlas(lang);
  const [manualProvinceId, setManualProvinceId] = useState("");
  const jumpInputRef = useRef<HTMLInputElement | null>(null);
  const [jumpDraft, setJumpDraft] = useState("");
  const [jumpFocused, setJumpFocused] = useState(false);
  const [activeTab, setActiveTab] = useState<ProvinceTabId>("overview");
  const [jumpMessage, setJumpMessage] = useState<string | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [armedExplore, setArmedExplore] = useState<{ readonly targetId: string; readonly label: string } | null>(null);
  const [armedDistantTravel, setArmedDistantTravel] = useState<{ readonly place: ProvincePlaceDto; readonly eta: number | null } | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    setManualProvinceId("");
  }, [explicitSubject]);

  const setWingOpen = worksWing.setOpen;
  useEffect(() => () => setWingOpen(false), [setWingOpen]);
  useEffect(() => { if (section === "works") setActiveTab("works"); }, [section, explicitSubject]);
  // Scope `832px` WorksWing widening strictly to the Works tab (`T-044`).
  useEffect(() => { setWingOpen(activeTab === "works"); }, [activeTab, setWingOpen]);
  useEffect(() => { void warmImageUrls(PROVINCE_WARM_ICONS); }, []);

  const playerQuery = useWindowQuery<ExtendedCharacterView & { readonly kind: "character_detail" }>(
    "provinces_player_state",
    { kind: "character_detail", person_id: null },
  );
  const playerLoc = playerQuery.data?.location_id ?? null;

  const playerPlaceQuery = useWindowQuery<PlaceDetailView & { readonly kind: "place_detail" }>(
    `place_detail:prov_home:${playerLoc ?? "none"}`,
    { kind: "place_detail", place_id: playerLoc ?? "" },
    playerLoc !== null && playerLoc.length > 0,
  );
  const homeProvinceId = playerPlaceQuery.data?.province_id ?? "";

  const jumpIndexQuery = useWindowQuery<MapSnapshotView & { readonly kind: "map_snapshot" }>(
    "provinces_jump_index",
    { kind: "map_snapshot", lens: "sect_realms" },
    jumpFocused || jumpDraft.trim().length > 0,
  );
  const provinceCells = jumpIndexQuery.data?.provinces ?? [];
  const jumpTargetId = resolveProvinceJumpInput(jumpDraft, provinceCells);

  useEffect(() => {
    jumpInputRef.current?.setAttribute("list", "province-jump-options");
  }, []);

  const commitProvinceJump = (raw: string): void => {
    const target = resolveProvinceJumpInput(raw, provinceCells);
    if (target === null) return;
    setManualProvinceId(target);
    setJumpDraft("");
    if (jumpInputRef.current !== null) jumpInputRef.current.value = "";
  };

  const abodeQuery = useWindowQuery<AbodeDetailView & { readonly kind: "abode_detail" }>(
    "abode_detail:prov_home",
    { kind: "abode_detail" },
    worksWing.open || activeTab === "works",
  );
  const playerHomeId = abodeQuery.data?.place_id ?? null;

  const preferredProvinceId = resolveProvinceTargetId({
    manualProvinceId,
    explicitSubject,
    homeProvinceId,
    playerLoading: false,
    playerPlaceLoading: false,
  });
  const resolvedProvinceId = preferredProvinceId || "v1";

  // Prompts and results describe the province and position they were raised in.
  useEffect(() => {
    setArmedExplore(null);
    setArmedDistantTravel(null);
    setCmdStatus(null);
    setJumpMessage(null);
  }, [resolvedProvinceId]);
  useEffect(() => {
    setArmedExplore(null);
    setArmedDistantTravel(null);
  }, [playerLoc]);

  const query = useWindowQuery<ProvinceDetailView & { readonly kind: "province_detail" }>(
    `province_detail:${resolvedProvinceId}`,
    { kind: "province_detail", province_id: resolvedProvinceId },
    resolvedProvinceId.length > 0,
  );

  const data = query.data;
  useWindowDynamicTitle("provinces", data?.name ?? null);

  const staticMeta = getStaticProvinceMeta(staticAtlas, data?.province_id ?? resolvedProvinceId);
  const provNum = parseNumericEntityId(data?.province_id ?? resolvedProvinceId);
  const seatPlace = data !== null ? (data.places.find((p) => p.id === data.seat_place_id) ?? data.places[0] ?? null) : null;
  const seatPlaceQuery = useWindowQuery<PlaceDetailView & { readonly kind: "place_detail" }>(
    `place_detail:prov_seat:${seatPlace?.id ?? "none"}`,
    { kind: "place_detail", place_id: seatPlace?.id ?? "" },
    activeTab === "places" && seatPlace !== null && seatPlace.id.length > 0,
  );
  const heroArtUrl = getStaticPlaceArtUrl(
    staticAtlas,
    provNum,
    data?.seat_place_id ?? seatPlace?.id ?? null,
    seatPlace?.name ?? null,
    seatPlace?.kind ?? staticMeta?.seatKind ?? null,
  );

  const playerInProvince =
    data !== null && playerLoc !== null && data.places.some((p) => p.id === playerLoc);
  const atSeatPlace = seatPlace !== null && playerLoc !== null && seatPlace.id === playerLoc;
  const playerSectId = playerQuery.data?.sect_id ?? "";
  const playerExt = playerQuery.data as (ExtendedCharacterView & { readonly sect_standing?: number; readonly sect_expelled?: boolean }) | null;
  const playerStandingOk = typeof playerExt?.sect_standing !== "number" || playerExt.sect_standing >= 0;
  const ownsProvince = data !== null && playerSectId.length > 0 && data.owner_sect_id === playerSectId;
  const fundBlockReason = provinceFundBlockReason(
    { inSect: playerSectId.length > 0, ownsProvince, expelled: playerExt?.sect_expelled === true, standingOk: playerStandingOk },
    lang,
  );

  const handleJump = (tile: readonly [number, number], label: string): void => {
    const ok = jumpToProvinceTile(tile, 8);
    playUiCue(ok ? "button_click" : "refusal");
    setJumpMessage(
      ok
        ? uiText(lang, `Camera jumped to ${label} (${tile[0]}, ${tile[1]})`, `Đã di chuyển tới ${label} (${tile[0]}, ${tile[1]})`, `镜头已移至 ${label} (${tile[0]}, ${tile[1]})`)
        : uiText(lang, "Map controls unavailable", "Chưa kết nối bản đồ", "地图控制暂不可用"),
    );
  };

  const travelEtaSeasons = (tile: readonly [number, number]): number | null => {
    const raw = estimateTravelSeasonsRaw({
      from: playerPlaceQuery.data?.tile,
      to: tile,
      realmIndex: playerQuery.data?.realm_index ?? 0,
      posture: "fastest",
    });
    return raw === null ? null : effectiveTravelSeasons(raw, false);
  };

  const openTravelModal = (place: ProvincePlaceDto, travelSeasons: number | null): void => {
    openOverlay("focus_comparison", place.id, {
      preselectId: "travel",
      targetPlaceId: place.id,
      targetPlaceName: place.name,
      ...(travelSeasons !== null ? { travelSeasons } : {}),
    });
  };

  const planTravel = (place: ProvincePlaceDto): void => {
    playUiCue("button_click");
    setArmedExplore(null);
    const travelSeasons = travelEtaSeasons(place.tile);
    if (isDistantProvinceTravelTarget(travelSeasons, playerInProvince)) {
      setArmedDistantTravel({ place, eta: travelSeasons });
      return;
    }
    setArmedDistantTravel(null);
    openTravelModal(place, travelSeasons);
  };

  const runCmd = async (fn: () => Promise<WindowCommandResult>, onResultSfx?: (ok: boolean) => boolean): Promise<void> => {
    setBusy(true);
    setCmdStatus(null);
    const res = await fn();
    setBusy(false);
    setCmdStatus(res);
    if (onResultSfx === undefined || !onResultSfx(res.ok)) playUiCue(res.ok ? "button_click" : "refusal");
  };

  const disabledAll = busy || locked;
  // Unwind non-modal Works tab on Escape via document bubble (never push Works onto modal escLayers, `RC-W5B4A-05`).
  useEffect(() => {
    if ((activeTab !== "works" && !worksWing.open) || typeof document === "undefined") return undefined;
    const onWorksEsc = (ev: KeyboardEvent): void => {
      const activeEl = document.activeElement;
      const placesPanelFocused = activeEl instanceof Element && activeEl.closest('[data-testid="overlay-places_panel"]') !== null;
      const higherSurfaceVisible = document.querySelector(ABOVE_PROVINCES_DRAWER_SELECTOR) !== null;
      if (!shouldUnwindProvinceWorksOnEscape({
        key: ev.key,
        defaultPrevented: ev.defaultPrevented,
        worksOpen: true,
        imeComposing: isImeComposingEvent(ev),
        textInputActive: isTextInputActive(ev),
        modalEscLayerOpen: hasOpenModalEscLayer(),
        windowTooltipOpen: isWindowTooltipOpen(),
        higherSurfaceVisible,
        placesPanelFocused,
      })) return;
      ev.preventDefault();
      setActiveTab("overview");
      setWingOpen(false);
    };
    document.addEventListener("keydown", onWorksEsc);
    return () => document.removeEventListener("keydown", onWorksEsc);
  }, [activeTab, setWingOpen, worksWing.open]);
  useModalEscLayer(() => { if (!disabledAll) setArmedDistantTravel(null); }, armedDistantTravel !== null);
  useModalEscLayer(() => { if (!disabledAll) setArmedExplore(null); }, armedExplore !== null);
  const worksProps = data !== null
    ? {
        province: data,
        playerId: playerQuery.data?.person_id ?? null,
        playerLocationId: playerLoc,
        playerHomeId,
        playerSectId: playerSectId.length > 0 ? playerSectId : null,
        playerRank: playerQuery.data?.sect_rank ?? null,
        playerRankId: playerQuery.data?.sect_rank_id ?? null,
        playerBalanceLt: playerQuery.data?.balance_lt ?? null,
        ownsProvince,
        lang,
        busy: disabledAll,
        canFund: fundBlockReason === null,
        fundDisabledReason: fundBlockReason,
        onFundBuilding: (buildingId: string) =>
          void runCmd(() => dispatchWindowCommand({ kind: "abode_op", op: "fund_building", place_id: data.province_id, work_id: normalizeProvinceBuildingWorkId(buildingId), herb_id: null, plot_index: null, seasons: null })),
        onProjectAction: (projectId: string, action: "pledge" | "fund" | "repair" | "refine", amountLt: number) =>
          void runCmd(() => dispatchWindowCommand({ kind: "great_project_action", project_id: projectId, action, amount_lt: action === "refine" ? 0 : amountLt }), (ok) => playGreatProjectActionSfx(action, ok)),
        onRenameProject: (projectId: string, nextName: string) =>
          void runCmd(() => dispatchWindowCommand({ kind: "great_project_action", project_id: projectId, action: `name:${nextName}`, amount_lt: 0 })),
        onToggleAccess: (projectId: string, nextOpen: boolean) =>
          void runCmd(() => dispatchWindowCommand({ kind: "great_project_action", project_id: projectId, action: "toggle_public_access", amount_lt: nextOpen ? 1 : -1 })),
        onToggleVisitorPass: (projectId: string, nextActive: boolean) =>
          void runCmd(() => dispatchWindowCommand({ kind: "great_project_action", project_id: projectId, action: "toggle_pass", amount_lt: nextActive ? 1 : -1 })),
        onCommissionProject: (placeId: string, gpKind: string) =>
          void runCmd(() => dispatchWindowCommand({ kind: "world_misc_op", op: "commission_own_great_project", target_id: placeId, aux_id: gpKind, flag: null })),
      }
    : null;

  const isWorksActive = activeTab === "works";
  const worksWingTip = createTooltipTriggerProps<HTMLButtonElement>({
    entityKey: "ui:prov:works_wing_tab",
    placement: "right",
    inlineFallback: buildInlineTooltip(
      "ui:prov:works_wing_tab",
      uiText(lang, "Works & Great Projects", "Kiến trúc & Đại Công Trình", "建筑与大工程"),
      uiText(lang, "Toggle the Provincial Works & Great Projects wing.", "Mở hoặc đóng cánh Kiến trúc & Đại Công Trình.", "展开或收起州府建筑与大工程侧翼。"),
    ),
  });

  return (
    <div style={{ display: "grid", gridTemplateColumns: "minmax(0, 1fr)", gap: 10, alignItems: "start" }} data-testid="window-provinces">
      <WindowHostExterior>
        <button
          type="button"
          className="ttd-works-wing-tab"
          data-testid="btn-province-works-wing"
          aria-expanded={isWorksActive}
          aria-label={uiText(lang, "Toggle Works Wing", "Mở/đóng cánh công trình", "展开/收起工程侧翼")}
          {...worksWingTip}
          onClick={() => {
            playUiCue("tab_switch");
            if (activeTab !== "works") setActiveTab("works");
            else setActiveTab("overview");
          }}
        >
          <img src="/assets/icons/ui/bubble_work.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          <span>{isWorksActive ? "‹" : "›"}</span>
        </button>
      </WindowHostExterior>

      <div style={{ display: "flex", flexDirection: "column", gap: 8, minWidth: 0 }}>
        <ProvinceHeroBanner
          province={data}
          staticMeta={staticMeta}
          seatPlace={seatPlace}
          resolvedProvinceId={resolvedProvinceId}
          heroArtUrl={heroArtUrl}
          lang={lang}
          onJumpSeat={handleJump}
        />

        <div style={{ display: "flex", gap: 4, alignItems: "center", flexWrap: "wrap" }}>
          {homeProvinceId.length > 0 && (
            <button
              type="button"
              className={resolvedProvinceId === homeProvinceId ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-wood-btn"}
              data-testid="btn-province-home"
              onClick={() => setManualProvinceId(homeProvinceId)}
            >
              {uiText(lang, "Current Province", "Châu hiện tại", "当前州府")}
            </button>
          )}
          <div style={{ flex: 1, minWidth: 140, display: "flex" }} onFocus={() => setJumpFocused(true)}>
            <UncontrolledTextInput
              inputRef={jumpInputRef}
              className="ttd-input"
              type="text"
              placeholder={uiText(lang, "Jump to province...", "Chuyển tới châu...", "跳转至州府...")}
              ariaLabel={uiText(lang, "Switch province ID or name", "Chuyển châu quận theo ID hoặc tên", "按编号或名称切换州府")}
              debounceMs={60}
              onDebouncedChange={(raw) => setJumpDraft(raw)}
              onCommit={commitProvinceJump}
            />
            <datalist id="province-jump-options">
              {provinceCells.map((cell) => <option key={cell.id} value={cell.name}>{`v${cell.id}`}</option>)}
            </datalist>
          </div>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={jumpTargetId === null && resolveProvinceJumpInput(jumpInputRef.current?.value ?? jumpDraft, provinceCells) === null}
            data-testid="btn-province-switch"
            onClick={() => commitProvinceJump(jumpInputRef.current?.value ?? jumpDraft)}
          >
            {uiText(lang, "Go", "Mở", "前往")}
          </button>
        </div>

        {data !== null && <ProvinceKpiStrip province={data} lang={lang} />}

        <div
          className="ttd-tab-bar"
          role="tablist"
          aria-label={uiText(lang, "Province tabs", "Mục châu quận", "州府分页")}
          style={{ gap: 3, flexWrap: "nowrap" }}
        >
          {PROVINCE_TABS.map((t) => {
            const active = activeTab === t.id;
            return (
              <button
                key={t.id}
                type="button"
                role="tab"
                aria-selected={active}
                data-wing-open={t.id === "works" ? (worksWing.open || active ? "true" : "false") : undefined}
                className={active ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
                style={{ padding: "3px 6px", gap: 3, fontSize: "var(--ttd-text-xs)", whiteSpace: "nowrap", flex: "1 1 auto", justifyContent: "center" }}
                data-testid={`province-tab-${t.id}`}
                onClick={() => {
                  playUiCue("tab_switch");
                  setActiveTab(t.id);
                }}
              >
                <img src={t.iconUrl} alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
                {uiText(lang, t.en, t.vi, t.zh)}
              </button>
            );
          })}
        </div>

        {armedDistantTravel !== null && (
          <div style={{ ...NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap", borderColor: "var(--ttd-delta-warn)" }} role="alertdialog" data-testid="province-distant-travel-confirm">
            <span>
              {uiText(
                lang,
                `Distant destination: plan travel to ${armedDistantTravel.place.name}${armedDistantTravel.eta !== null ? ` (~${armedDistantTravel.eta} seasons away)` : " (outside current province)"}?`,
                `Đích đến ở xa: lên kế hoạch tới ${armedDistantTravel.place.name}${armedDistantTravel.eta !== null ? ` (cách ~${armedDistantTravel.eta} mùa)` : " (ngoài châu hiện tại)"}?`,
                `远途目标：确定规划前往 ${armedDistantTravel.place.name}${armedDistantTravel.eta !== null ? `（约 ${armedDistantTravel.eta} 季路程）` : "（跨州远行）"}？`,
              )}
            </span>
            <span style={{ display: "flex", gap: 4 }}>
              <button type="button" className="ttd-wood-btn" autoFocus data-testid="btn-province-distant-cancel" onClick={() => setArmedDistantTravel(null)}>
                {uiText(lang, "Cancel", "Hủy", "取消")}
              </button>
              <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={disabledAll} data-testid="btn-province-distant-confirm" onClick={() => { const cur = armedDistantTravel; setArmedDistantTravel(null); openTravelModal(cur.place, cur.eta); }}>
                {uiText(lang, "Plan Journey", "Lập lộ trình", "规划行程")}
              </button>
            </span>
          </div>
        )}

        {armedExplore !== null && (
          <div style={{ ...NOTICE_STYLE, display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }} role="alertdialog" data-testid="province-season-confirm">
            <span>
              {uiText(lang, `Spend 1 season to explore ${armedExplore.label}?`, `Tốn 1 mùa để thám hiểm ${armedExplore.label}?`, `消耗 1 季探索 ${armedExplore.label}？`)}
            </span>
            <span style={{ display: "flex", gap: 4 }}>
              <button type="button" className="ttd-wood-btn" data-testid="btn-province-cancel-verb" onClick={() => setArmedExplore(null)}>
                {uiText(lang, "Cancel", "Hủy", "取消")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={disabledAll}
                data-testid="btn-province-confirm-verb"
                onClick={() => {
                  const { targetId } = armedExplore;
                  setArmedExplore(null);
                  void runCmd(() => dispatchWindowCommand({ kind: "run_turn_verb", verb: { kind: "explore" }, count: 1, target_id: targetId }));
                }}
              >
                {uiText(lang, "Confirm (1 season)", "Xác nhận (1 mùa)", "确认 (1季)")}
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
        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>{uiText(lang, "Loading province details...", "Đang tải thông tin châu quận...", "正在载入州府详情...")}</div>
        )}
        <QueryErrorNotice query={query} lang={lang} />
        {!query.loading && query.error === null && data === null && (
          <div style={NOTICE_STYLE} data-testid="province-empty-notice">
            {uiText(lang, "No province selected. Enter a province ID above or click a province on the map.", "Chưa chọn châu quận nào. Nhập mã châu ở trên hoặc nhấn vào bản đồ.", "未选择州府。请在上方输入州府编号或在地图上点击州府。")}
          </div>
        )}

        {data !== null && activeTab === "overview" && (
          <ProvinceOverviewTab
            province={data}
            staticMeta={staticMeta}
            seatPlace={seatPlace}
            atSeatPlace={atSeatPlace}
            playerInProvince={playerInProvince}
            busy={disabledAll}
            lang={lang}
            onTravelSeat={() => { if (seatPlace !== null && !atSeatPlace) planTravel(seatPlace); }}
            onExploreProvince={() => { if (playerInProvince) setArmedExplore({ targetId: playerLoc, label: data.name }); }}
          />
        )}

        {data !== null && activeTab === "places" && (
          <ProvincePlacesTab
            province={data}
            seatPlaceDetail={seatPlaceQuery.data}
            playerLocationId={playerLoc}
            playerInProvince={playerInProvince}
            lang={lang}
            busy={disabledAll}
            onJumpTile={handleJump}
            travelEtaSeasons={travelEtaSeasons}
            onTravelPlace={planTravel}
            onExploreProvince={() => { if (playerInProvince) setArmedExplore({ targetId: playerLoc, label: data.name }); }}
          />
        )}

        {data !== null && activeTab === "economy" && <ProvinceEconomyTab province={data} lang={lang} />}

        {data !== null && activeTab === "works" && worksProps !== null && (
          <ProvinceWorksWing {...worksProps} />
        )}

        {data !== null && activeTab === "modifiers" && <ProvinceModifiersTab province={data} lang={lang} />}
      </div>
    </div>
  );
}

export default ProvincesPanel;
