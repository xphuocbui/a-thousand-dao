/**
 * Auto-registered `provinces` panel matching v1 `province_window.gd` (`V15` PR-01..09):
 * - Eliminates the serial 3-hop query waterfall so `province_detail` loads immediately on frame 0
 * - Renders v1 2-band `BannerPlate` (`name_han · gloss`) + unobstructed `210px` place hero painting
 * - Places 2x2 painted medallion KPI strip ABOVE 5 v1 dark-gilt section tabs
 * - Mounts unclipped exterior `<WindowHostExterior>` brass `WorksWing` pull-tab (`462px <-> 832px`)
 * - Pushes active province name to `WindowHost` header via `useWindowDynamicTitle`
 */

import { useEffect, useRef, useState } from "react";
import type {
  AbodeDetailView,
  CharacterView,
  MapSnapshotView,
  PlaceDetailView,
  ProvinceDetailView,
  ProvincePlaceDto,
} from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  WindowHostExterior,
  useProvinceWorksWing,
  useWindowDynamicTitle,
} from "../../shell/WindowHostFooterContext.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  SECTION_TITLE_STYLE,
  dispatchWindowCommand,
  formatUserCommandError,
  getWindowL10n,
  jumpToProvinceTile,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  warmImageUrls,
  type WindowCommandResult,
} from "../../components/index.js";
import { PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import {
  getStaticPlaceArtUrl,
  getStaticProvinceMeta,
  parseNumericEntityId,
  useStaticProvinceAtlas,
} from "../../overlays/world_static_atlas.js";
import { isSectLeadRank } from "../sect/sect_helpers.js";
import { ProvinceEconomyTab } from "./ProvinceEconomyTab.js";
import {
  ProvinceHeroBanner,
  ProvinceKpiStrip,
  ProvinceOverviewTab,
} from "./ProvinceOverviewTab.js";
import { ProvincePlacesTab, resolveProvinceJumpInput } from "./ProvincePlacesTab.js";
import {
  ProvinceWorksWing,
  normalizeProvinceBuildingWorkId,
  playGreatProjectActionSfx,
} from "./ProvinceWorksTab.js";

export const route: WindowRouteMeta = {
  kind: "provinces",
  surface: "panel",
  hotkey: "v",
  titleKey: "ui.provinces.title",
};

type ProvinceTabId = "overview" | "places" | "economy" | "works" | "modifiers";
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
  { id: "economy", en: "Economy", vi: "Kinh tế", zh: "经济", iconUrl: "/assets/icons/ui/win_economy.png" },
  { id: "works", en: "Works", vi: "Công trình", zh: "工程", iconUrl: "/assets/icons/ui/bubble_work.png" },
  { id: "modifiers", en: "Modifiers", vi: "Hiệu ứng", zh: "修正", iconUrl: "/assets/icons/ui/badge_star_dao.png" },
];

/**
 * Resolves the province ID to load, falling back to `"v1"` once player/place queries
 * have settled in Observer mode or unembodied states (`RC8C-P1-08`).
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

function ProvincesPanel({ subject, section, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const explicitSubject = useResolvedSubject("provinces", subject);
  const worksWing = useProvinceWorksWing();
  const staticAtlas = useStaticProvinceAtlas(lang);
  const [manualProvinceId, setManualProvinceId] = useState("");
  const jumpInputRef = useRef<HTMLInputElement | null>(null);
  const [jumpDraft, setJumpDraft] = useState("");
  const [jumpFocused, setJumpFocused] = useState(false);
  const [activeTab, setActiveTab] = useState<ProvinceTabId>("overview");
  const [jumpMessage, setJumpMessage] = useState<string | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [armedVerb, setArmedVerb] = useState<{ kind: "travel" | "explore"; targetId: string; label: string } | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    setManualProvinceId("");
    setArmedVerb(null);
  }, [explicitSubject]);

  const setWingOpen = worksWing.setOpen;
  useEffect(() => () => setWingOpen(false), [setWingOpen]);
  useEffect(() => {
    if (section === "works") setWingOpen(true);
  }, [section, setWingOpen, explicitSubject]);

  useEffect(() => {
    void warmImageUrls([
      "/assets/icons/ui/prov_pop.png",
      "/assets/icons/ui/prov_dev.png",
      "/assets/icons/hud/res_linh_thach.png",
      "/assets/icons/ui/win_places.png",
      "/assets/icons/ui/win_provinces.png",
      "/assets/icons/ui/win_economy.png",
      "/assets/icons/ui/bubble_work.png",
      "/assets/icons/ui/badge_star_dao.png",
    ]);
  }, []);

  // Background non-blocking queries: NEVER gate `province_detail` on these (`PR-01`)!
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

  // Lazy-load heavy map_snapshot ONLY when the jump box is focused/typed (`PR-01`).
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

  // Lazy-load abode_detail ONLY when WorksWing or Works tab is open (`PR-01`).
  const abodeQuery = useWindowQuery<AbodeDetailView & { readonly kind: "abode_detail" }>(
    "abode_detail:prov_home",
    { kind: "abode_detail" },
    worksWing.open || activeTab === "works",
  );
  const playerHomeId = abodeQuery.data?.place_id ?? null;

  // Immediate frame-0 resolution: fires on explicit subject, homeProvinceId, or "v1" without blocking.
  const preferredProvinceId = resolveProvinceTargetId({
    manualProvinceId,
    explicitSubject,
    homeProvinceId,
    playerLoading: false,
    playerPlaceLoading: false,
  });
  const resolvedProvinceId = preferredProvinceId || "v1";

  useEffect(() => {
    setArmedVerb(null);
  }, [resolvedProvinceId]);

  const query = useWindowQuery<ProvinceDetailView & { readonly kind: "province_detail" }>(
    `province_detail:${resolvedProvinceId}`,
    { kind: "province_detail", province_id: resolvedProvinceId },
    resolvedProvinceId.length > 0,
  );

  const data = query.data;
  useWindowDynamicTitle("provinces", data?.name ?? null);

  const staticMeta = getStaticProvinceMeta(staticAtlas, data?.province_id ?? resolvedProvinceId);
  const provNum = parseNumericEntityId(data?.province_id ?? resolvedProvinceId);
  const seatPlace =
    data !== null
      ? (data.places.find((p) => p.id === data.seat_place_id) ?? data.places[0] ?? null)
      : null;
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
  const playerIsLead = isSectLeadRank(playerQuery.data?.sect_rank, playerQuery.data?.sect_rank_id);
  const ownsProvince = data !== null && playerSectId.length > 0 && data.owner_sect_id === playerSectId;
  const canFundBuilding = playerSectId.length > 0 && playerIsLead && ownsProvince;
  const fundBlockReason =
    playerSectId.length === 0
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

  const runCmd = async (
    fn: () => Promise<WindowCommandResult>,
    onResultSfx?: (ok: boolean) => boolean,
  ): Promise<void> => {
    setBusy(true);
    setCmdStatus(null);
    const res = await fn();
    setBusy(false);
    setCmdStatus(res);
    if (onResultSfx === undefined || !onResultSfx(res.ok)) {
      playUiCue(res.ok ? "button_click" : "refusal");
    }
    if (res.ok) {
      query.refetch();
      playerQuery.refetch();
    }
  };

  const disabledAll = busy || locked;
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
        canFund: canFundBuilding,
        fundDisabledReason: fundBlockReason,
        onFundBuilding: (buildingId: string) =>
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
          ),
        onProjectAction: (projectId: string, action: "pledge" | "fund" | "repair" | "refine", amountLt: number) =>
          void runCmd(
            () =>
              dispatchWindowCommand({
                kind: "great_project_action",
                project_id: projectId,
                action,
                amount_lt: action === "refine" ? 0 : amountLt,
              }),
            (ok) => playGreatProjectActionSfx(action, ok),
          ),
        onRenameProject: (projectId: string, nextName: string) =>
          void runCmd(() =>
            dispatchWindowCommand({
              kind: "great_project_action",
              project_id: projectId,
              action: `name:${nextName}`,
              amount_lt: 0,
            }),
          ),
        onToggleAccess: (projectId: string, nextOpen: boolean) =>
          void runCmd(() =>
            dispatchWindowCommand({
              kind: "world_misc_op",
              op: "toggle_great_project_access",
              target_id: projectId,
              aux_id: null,
              flag: nextOpen,
            }),
          ),
      }
    : null;

  return (
    <div
      style={{
        display: "grid",
        gridTemplateColumns: worksWing.open ? "minmax(0, 1fr) 348px" : "minmax(0, 1fr)",
        gap: 10,
        alignItems: "start",
      }}
      data-testid="window-provinces"
    >
      <WindowHostExterior>
        <button
          type="button"
          className="ttd-works-wing-tab"
          data-testid="btn-province-works-wing"
          aria-expanded={worksWing.open}
          aria-label={uiText(lang, "Toggle Works Wing", "Mở/đóng cánh công trình", "展开/收起工程侧翼")}
          title={uiText(lang, "Works & Great Projects", "Kiến trúc & Đại Công Trình", "建筑与大工程")}
          onClick={() => {
            playUiCue("tab_switch");
            worksWing.toggle();
          }}
        >
          <img src="/assets/icons/ui/bubble_work.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
          <span>{worksWing.open ? "‹" : "›"}</span>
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
          {TABS.map((t) => {
            const isWorksToggle = t.id === "works";
            const active = activeTab === t.id;
            const wingLit = isWorksToggle && worksWing.open;
            return (
              <button
                key={t.id}
                type="button"
                role="tab"
                aria-selected={active}
                data-wing-open={isWorksToggle ? (worksWing.open ? "true" : "false") : undefined}
                className={active || wingLit ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
                style={{ padding: "3px 6px", gap: 3, fontSize: "var(--ttd-text-xs)", whiteSpace: "nowrap", flex: "1 1 auto", justifyContent: "center" }}
                data-testid={`province-tab-${t.id}`}
                onClick={() => {
                  playUiCue("tab_switch");
                  if (isWorksToggle) {
                    worksWing.toggle();
                  } else {
                    setActiveTab(t.id);
                  }
                }}
              >
                <img src={t.iconUrl} alt="" aria-hidden="true" width={14} height={14} decoding="sync" style={{ objectFit: "contain", flexShrink: 0 }} />
                {uiText(lang, t.en, t.vi, t.zh)}
              </button>
            );
          })}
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
              <button type="button" className="ttd-wood-btn" onClick={() => setArmedVerb(null)}>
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
        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>{uiText(lang, "Loading province details...", "Đang tải thông tin châu quận...", "正在载入州府详情...")}</div>
        )}
        {query.error !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert">
            {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
          </div>
        )}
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
            onTravelSeat={() => { if (seatPlace !== null && !atSeatPlace) setArmedVerb({ kind: "travel", targetId: seatPlace.id, label: seatPlace.name }); }}
            onExploreProvince={() => { if (playerInProvince) setArmedVerb({ kind: "explore", targetId: playerLoc ?? seatPlace?.id ?? data.province_id, label: data.name }); }}
          />
        )}

        {data !== null && activeTab === "places" && (
          <ProvincePlacesTab
            province={data}
            playerLocationId={playerLoc}
            playerInProvince={playerInProvince}
            lang={lang}
            busy={disabledAll}
            onJumpTile={handleJump}
            onTravelPlace={(pl: ProvincePlaceDto) => setArmedVerb({ kind: "travel", targetId: pl.id, label: pl.name })}
            onExploreProvince={(pl: ProvincePlaceDto | null) => setArmedVerb({ kind: "explore", targetId: playerLoc ?? pl?.id ?? data.province_id, label: data.name })}
          />
        )}

        {data !== null && activeTab === "economy" && <ProvinceEconomyTab province={data} lang={lang} />}

        {data !== null && activeTab === "modifiers" && (
          <section style={PANEL_SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Detailed Breakdowns", "Chi Tiết Tính Toán", "详细构成")}</span>
            </h3>
            {data.breakdowns.length === 0 ? (
              <div style={NOTICE_STYLE}>{uiText(lang, "No modifiers recorded.", "Không có hiệu ứng bổ sung.", "暂无修正项。")}</div>
            ) : (
              data.breakdowns.map((bd, idx) => <BreakdownTable key={`${bd.label_key}-${idx}`} breakdown={bd} l10n={getWindowL10n()} />)
            )}
          </section>
        )}
      </div>

      {worksWing.open && worksProps !== null && (
        <aside style={{ borderLeft: "1px solid var(--ttd-sepia-line)", paddingLeft: 10, minWidth: 0 }}>
          <ProvinceWorksWing {...worksProps} />
        </aside>
      )}
    </div>
  );
}

export default ProvincesPanel;
