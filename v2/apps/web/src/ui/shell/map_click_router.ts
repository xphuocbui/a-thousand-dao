/**
 * Pure v1-parity campaign map click & hover-tooltip router (`map_screen.gd`).
 * Zero React, DOM, and `three` dependencies.
 */

import type { MapPlacePin, MapSnapshotView, MapTravelerCluster, TooltipView } from "@ttd/bridge-types";
import { normalizeLensId } from "../../render/map/map_palettes.js";
import { projectIconSlot, type MapPlace } from "../../render/map/map_place_marks.js";
import type { MapClickEvent, MapHoverEvent } from "../../render/map/map_scene_interact.js";
import { pickMedallionKind } from "../../render/map/province_picker.js";

/** Zoom threshold below which default Terrain/Political lenses show Region hover summaries (`map_view.gd:8074`). */
export const MAP_FAR_ZOOM_THRESHOLD_PX = 8.1;

export type MapClickAction =
  | {
      readonly kind: "window";
      readonly windowKind: string;
      readonly subject: string;
      readonly section: string;
    }
  | {
      readonly kind: "places";
      readonly subject: string;
    }
  | {
      readonly kind: "traveler_cluster";
      readonly traveler: MapTravelerCluster;
      readonly screenX: number;
      readonly screenY: number;
    }
  | null;

export interface MapClickRouterOptions {
  readonly observerMode: boolean;
  readonly playerTile?: readonly [number, number] | null | undefined;
  readonly abodeTile?: readonly [number, number] | null | undefined;
  readonly pxPerTile?: number | undefined;
}

export interface MapHoverTooltipOptions {
  readonly lens?: string | undefined;
  readonly pxPerTile?: number | undefined;
  readonly snapshot?: MapSnapshotView | null | undefined;
}

/**
 * Resolves a left-click on the campaign map into a v1-parity window/overlay action:
 * 1. Player medallion -> `character` (`""`); in observer mode, opens place if present else `null`.
 * 2. Abode medallion -> `abode` (`""`); in observer mode, opens place if present else `null`.
 * 3. Traveler cluster (`count > 1`) -> `traveler_cluster` picker popover; single traveler -> `character`.
 * 4. Place pin -> `provinces` (`works` section) when Great Project emblem is active/completed, else `places_panel` (`l<id>`).
 * 5. Open province land -> `provinces` (`v<id>`).
 */
export function resolveMapClickAction(
  ev: MapClickEvent,
  opts: MapClickRouterOptions,
): MapClickAction {
  const medallion =
    ev.medallionKind !== undefined
      ? ev.medallionKind
      : opts.pxPerTile !== undefined
        ? pickMedallionKind(
            ev.tileX,
            ev.tileY,
            opts.pxPerTile,
            opts.playerTile ?? null,
            opts.abodeTile ?? null,
          )
        : null;

  if (medallion === "player") {
    if (opts.observerMode) {
      return ev.place !== null ? { kind: "places", subject: `l${ev.place.id}` } : null;
    }
    return { kind: "window", windowKind: "character", subject: "", section: "" };
  }
  if (medallion === "abode") {
    if (opts.observerMode) {
      return ev.place !== null ? { kind: "places", subject: `l${ev.place.id}` } : null;
    }
    return { kind: "window", windowKind: "abode", subject: "", section: "" };
  }
  if (ev.traveler !== null) {
    if (ev.traveler.count > 1) {
      return {
        kind: "traveler_cluster",
        traveler: ev.traveler,
        screenX: ev.screenX,
        screenY: ev.screenY,
      };
    }
    const travelerId = ev.traveler.sample_person_id;
    if (typeof travelerId === "string" && travelerId.length > 0) {
      return {
        kind: "window",
        windowKind: "character",
        subject: travelerId,
        section: "",
      };
    }
  }
  if (ev.place !== null) {
    if (projectIconSlot(ev.place as MapPlace) !== null && ev.provinceId > 0) {
      return {
        kind: "window",
        windowKind: "provinces",
        subject: `v${ev.provinceId}`,
        section: "works",
      };
    }
    return { kind: "places", subject: `l${ev.place.id}` };
  }
  if (ev.provinceId > 0) {
    return {
      kind: "window",
      windowKind: "provinces",
      subject: `v${ev.provinceId}`,
      section: "",
    };
  }
  return null;
}

/** True when a place carries an active or completed Great Project emblem. */
export function isGreatProjectPlace(place: MapPlacePin | null): boolean {
  return place !== null && projectIconSlot(place as MapPlace) !== null;
}

/** Builds a dedicated Great Project emblem hover tooltip (`map_view.gd:8084-8087`). */
export function buildGreatProjectHoverTooltip(place: MapPlacePin, locale = "en"): TooltipView {
  const key = `gp:${place.id}`;
  const stage = place.project_stage ?? 0;
  const completed = place.project_completed === true;
  const statusLine = completed
    ? locale === "vi"
      ? "Hoàn thành · Kỳ quan tông môn"
      : locale === "zh_CN"
        ? "已竣工 · 宗门奇观"
        : "Completed Great Project"
    : locale === "vi"
      ? `Đang xây dựng · Giai đoạn ${stage}/3`
      : locale === "zh_CN"
        ? `建造中 · 第 ${stage}/3 阶段`
        : `Under Construction · Stage ${stage}/3`;
  const kindText = (place.project_key ?? "monument").replace(/_/g, " ");
  return {
    key,
    title: place.name,
    subtitle: `${kindText} · ${statusLine}`,
    body_markup:
      locale === "vi"
        ? `${statusLine}\nNhấp để mở mục Công Trình của châu quận này.`
        : locale === "zh_CN"
          ? `${statusLine}\n点击打开所属州郡的奇观工程页面。`
          : `${statusLine}\nClick to open the province Works ledger.`,
    breakdown: null,
    wiki_slug: "great_projects",
  };
}

/** Builds a far-zoom Region summary tooltip or analytical per-lens tooltip for open province land. */
export function buildSyntheticMapHoverTooltip(
  ev: MapHoverEvent,
  opts: MapHoverTooltipOptions,
  locale = "en",
): TooltipView | null {
  if (ev.place !== null && isGreatProjectPlace(ev.place)) {
    return buildGreatProjectHoverTooltip(ev.place, locale);
  }
  if (ev.place !== null || ev.traveler !== null || ev.provinceId <= 0) {
    return null;
  }
  const snap = opts.snapshot ?? null;
  const cell = snap?.provinces.find((p) => p.id === ev.provinceId);
  if (cell === undefined) return null;
  const normLens = normalizeLensId(opts.lens ?? snap?.lens ?? "sect_realms");
  const isDefaultPolitical = normLens === "sect_realms" || normLens === "geography";
  const isFarZoom = opts.pxPerTile !== undefined && opts.pxPerTile < MAP_FAR_ZOOM_THRESHOLD_PX;
  const regionName =
    snap?.region_labels[`r${cell.region_id}`] ??
    snap?.region_labels[String(cell.region_id)] ??
    `Region ${cell.region_id}`;
  const holderId = cell.region_holder_id ?? cell.owner_sect_id;
  const holderName =
    holderId != null && holderId.length > 0
      ? (snap?.sect_labels[holderId] ?? holderId)
      : locale === "vi"
        ? "Chưa có tông môn nắm giữ"
        : locale === "zh_CN"
          ? "无主荒域"
          : "Unclaimed Wilds";

  if (isDefaultPolitical && isFarZoom) {
    const heldLine =
      locale === "vi"
        ? `Thuộc: ${holderName}`
        : locale === "zh_CN"
          ? `归属：${holderName}`
          : `Held by ${holderName}`;
    return {
      key: `region:r${cell.region_id}`,
      title: regionName,
      subtitle: heldLine,
      body_markup: `${heldLine}\n${ev.name}`,
      breakdown: null,
      wiki_slug: null,
    };
  }
  if (!isDefaultPolitical) {
    const pct = Math.round(Math.max(0, Math.min(1, cell.metric_norm)) * 100);
    const metricLabel =
      normLens === "tax_base"
        ? locale === "vi" ? "Phát triển" : locale === "zh_CN" ? "发展度" : "Development"
        : normLens === "trade_routes"
          ? locale === "vi" ? "Thương mại" : locale === "zh_CN" ? "商贸" : "Trade Flow"
          : normLens === "danger_beasts"
            ? locale === "vi" ? "Linh khí / Hiểm họa" : locale === "zh_CN" ? "灵气 / 险境" : "Spirit Qi & Danger"
            : normLens === "diplomatic"
              ? locale === "vi" ? "Chiến tranh & Ngoại giao" : locale === "zh_CN" ? "战事与外交" : "Diplomatic & War"
              : normLens === "calamity"
                ? locale === "vi" ? "Biến cố / Kịch tính" : locale === "zh_CN" ? "天劫 / 风云" : "Live Dramas & Calamity"
                : normLens === "great_projects"
                  ? locale === "vi" ? "Cự phách & Kỳ quan" : locale === "zh_CN" ? "巨擘与奇观" : "Titans & Great Projects"
                  : normLens === "qi_density"
                    ? locale === "vi" ? "Mật độ linh khí" : locale === "zh_CN" ? "灵气浓度" : "Spirit Qi"
                    : locale === "vi" ? "Dân số" : locale === "zh_CN" ? "人口" : "Population";
    return {
      key: `lens:${normLens}:v${ev.provinceId}`,
      title: ev.name,
      subtitle: `${regionName} · ${holderName}`,
      body_markup: `${metricLabel}: ${pct}%`,
      breakdown: null,
      wiki_slug: null,
    };
  }
  return null;
}

/**
 * Resolves the hover tooltip lookup key matching v1 entity priority:
 * Great Project emblem (`gp:<id>`) > place (`l<id>`) > traveler (`sample_person_id`) >
 * far-zoom region (`region:r<id>`) > per-lens province (`lens:<lens>:v<id>`) > province (`v<id>`).
 */
export function resolveMapHoverTooltipKey(
  ev: MapHoverEvent,
  opts?: MapHoverTooltipOptions,
): string | null {
  if (ev.place !== null) {
    if (isGreatProjectPlace(ev.place)) {
      return `gp:${ev.place.id}`;
    }
    return `l${ev.place.id}`;
  }
  const travelerId = ev.traveler?.sample_person_id;
  if (typeof travelerId === "string" && travelerId.length > 0) {
    return travelerId;
  }
  if (ev.provinceId > 0) {
    if (opts !== undefined) {
      const synthetic = buildSyntheticMapHoverTooltip(ev, opts);
      if (synthetic !== null) return synthetic.key;
    }
    return `v${ev.provinceId}`;
  }
  return null;
}

/** Formats the bottom-bar hover caption for the entity under the map cursor. */
export function resolveMapHoverLabel(
  ev: MapHoverEvent,
  opts?: MapHoverTooltipOptions,
  locale = "en",
): string {
  if (ev.place !== null) {
    if (isGreatProjectPlace(ev.place)) {
      const stage = ev.place.project_completed ? "Done" : `Stage ${ev.place.project_stage ?? 0}`;
      return `${ev.place.name} · ${stage} (${ev.name})`;
    }
    return `${ev.place.name} (${ev.name})`;
  }
  const travelerName = ev.traveler?.sample_name;
  if (typeof travelerName === "string" && travelerName.length > 0) {
    if (opts !== undefined && (ev.traveler?.count ?? 1) > 1) {
      return `${travelerName} (+${(ev.traveler?.count ?? 1) - 1})`;
    }
    return travelerName;
  }
  if (opts !== undefined && ev.provinceId > 0) {
    const synthetic = buildSyntheticMapHoverTooltip(ev, opts, locale);
    if (synthetic !== null && synthetic.subtitle !== null) {
      return `${synthetic.title} (${synthetic.subtitle})`;
    }
  }
  return ev.name;
}
