/** Tab definitions and sect-funding eligibility for the `provinces` window route. */

import { uiText, type UiLang } from "../../components/index.js";

export type ProvinceTabId = "overview" | "places" | "economy" | "works" | "modifiers";

export const PROVINCE_TABS: ReadonlyArray<{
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

export const PROVINCE_WARM_ICONS: readonly string[] = [
  "/assets/icons/ui/prov_pop.png",
  "/assets/icons/ui/prov_dev.png",
  "/assets/icons/ui/prov_access.png",
  "/assets/icons/hud/res_linh_thach.png",
  "/assets/icons/ui/win_places.png",
  "/assets/icons/ui/win_provinces.png",
  "/assets/icons/ui/win_economy.png",
  "/assets/icons/ui/bubble_work.png",
  "/assets/icons/ui/badge_star_dao.png",
];

/** Season ETA threshold above which province travel prompts a distant-target confirmation (`T-044`). */
export const DISTANT_TRAVEL_THRESHOLD_SEASONS = 2;

/** True when traveling to a province target is distant enough to require Cancel-first confirmation (`T-044`). */
export function isDistantProvinceTravelTarget(
  etaSeasons: number | null,
  playerInProvince: boolean,
): boolean {
  if (etaSeasons !== null && Number.isFinite(etaSeasons)) {
    return etaSeasons >= DISTANT_TRAVEL_THRESHOLD_SEASONS;
  }
  return !playerInProvince;
}

/** Surfaces stacked above `window-host-drawer` that outrank non-modal Works tab Escape unwind (`RC-W5B4A-05`). */
export const ABOVE_PROVINCES_DRAWER_SELECTOR = [
  '[data-testid="debug-console-drawer"]',
  '[data-testid="tooltip-layer"]',
  '[data-testid^="tooltip-card-"]',
  '[data-testid="settings-modal"]',
  '[data-testid="map-lens-popover"]',
  '[data-testid="full-screen-host"]',
  '[data-testid="season-pause-banner"]',
  '[data-testid="season-pause-banner-pill"]',
  '[data-testid^="overlay-"]:not([data-testid="overlay-places_panel"]):not([data-testid="overlay-god_mode"])',
].join(", ");

/** True strictly when a clean Escape keydown should unwind the non-modal Works tab to Overview (`RC-W5B4A-05`). */
export function shouldUnwindProvinceWorksOnEscape(ctx: {
  readonly key: string;
  readonly defaultPrevented: boolean;
  readonly worksOpen: boolean;
  readonly imeComposing: boolean;
  readonly textInputActive: boolean;
  readonly modalEscLayerOpen: boolean;
  readonly windowTooltipOpen: boolean;
  readonly higherSurfaceVisible: boolean;
  readonly placesPanelFocused: boolean;
}): boolean {
  if (ctx.key !== "Escape" || ctx.defaultPrevented || !ctx.worksOpen) return false;
  if (ctx.imeComposing || ctx.textInputActive || ctx.modalEscLayerOpen) return false;
  if (ctx.windowTooltipOpen || ctx.higherSurfaceVisible || ctx.placesPanelFocused) return false;
  return true;
}

/** Why the player may not fund this province's buildings, or `null` when they may. */
export function provinceFundBlockReason(
  who: { readonly inSect: boolean; readonly ownsProvince: boolean; readonly expelled: boolean; readonly standingOk: boolean },
  lang: UiLang,
): string | null {
  if (!who.inSect) return uiText(lang, "Join a sect to fund province buildings.", "Cần gia nhập tông môn để góp vốn kiến trúc châu.", "须加入宗门方可资助州府建筑。");
  if (!who.ownsProvince) return uiText(lang, "Your sect does not control this province.", "Tông môn của bạn không quản lý châu này.", "本宗未管辖此州。");
  if (who.expelled) return uiText(lang, "Expelled members cannot fund sect buildings.", "Đệ tử bị trục xuất không thể góp vốn kiến trúc tông môn.", "被逐成员无法资助宗门建筑。");
  if (!who.standingOk) return uiText(lang, "Requires non-negative sect standing (>= 0) to fund buildings.", "Cần uy tín tông môn không âm (>= 0) để góp vốn.", "须宗门声望不低于 0 方可资助建筑。");
  return null;
}
