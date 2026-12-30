/**
 * Pure structured-field resolvers and route-graph ETA formatters for `OutlinerPanel` (`T-108`).
 *
 * Consumes authoritative `OutlinerEntry` fields (`stage`, `stage_count`, `seasons_left`,
 * `alive`, `attitude`, `urgent`, `portrait_path`, `eta_seasons`, `place_id`, `status_tag`)
 * with clean fallback for legacy/test fixtures omitting optional fields.
 * Strictly zero raw color literals, zero untyped casts, pure LF.
 */

import type { OutlinerEntry } from "@ttd/bridge-types";

export type OutlinerSectionId =
  | "ongoing"
  | "quests"
  | "stories"
  | "people"
  | "companions"
  | "works"
  | "places";

export interface OutlinerSectionSpec {
  readonly id: OutlinerSectionId;
  readonly icon: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

export const OUTLINER_SECTION_SPECS: readonly OutlinerSectionSpec[] = [
  { id: "ongoing", icon: "/assets/icons/ui/win_news.png", en: "ONGOING", vi: "ĐANG DIỄN RA", zh: "进行中" },
  { id: "quests", icon: "/assets/icons/ui/win_quests.png", en: "QUESTS", vi: "NHIỆM VỤ", zh: "任务" },
  { id: "stories", icon: "/assets/icons/ui/badge_world_legends.png", en: "STORIES", vi: "CÂU CHUYỆN", zh: "奇闻" },
  { id: "people", icon: "/assets/icons/ui/win_relationships.png", en: "PEOPLE", vi: "NHÂN VẬT", zh: "人物" },
  { id: "companions", icon: "/assets/icons/ui/win_beasts.png", en: "COMPANIONS", vi: "LINH THÚ", zh: "灵兽" },
  { id: "works", icon: "/assets/icons/ui/win_abode.png", en: "WORKS", vi: "CÔNG TRÌNH", zh: "营建" },
  { id: "places", icon: "/assets/icons/ui/win_places.png", en: "PLACES", vi: "ĐỊA ĐIỂM", zh: "地点" },
];

/** Classifies an `OutlinerEntry.kind` into its display section. */
export function classifyOutlinerSection(kind: string): OutlinerSectionId {
  const k = kind.toLowerCase();
  if (k === "event" || k === "mercy") return "ongoing";
  if (k === "quest") return "quests";
  if (k === "story" || k === "arc") return "stories";
  if (k === "person" || k === "npc") return "people";
  if (k === "companion" || k === "beast" || k === "colony") return "companions";
  if (k === "work") return "works";
  return "places";
}

/** Resolves the target window + subject when clicking an outliner entry (`T-108`). */
export function resolveOutlinerWindowTarget(
  entry: Pick<OutlinerEntry, "kind" | "pin_id" | "place_id">,
): { readonly kind: string; readonly subject: string } | null {
  const k = entry.kind.toLowerCase();
  if (k === "person" || k === "npc") return { kind: "character", subject: entry.pin_id };
  if (k === "quest") return { kind: "quests", subject: entry.pin_id };
  if (k === "companion" || k === "beast" || k === "colony") {
    const clean = entry.pin_id.replace(/^(?:beast|colony|insect):/i, "");
    return { kind: "beasts", subject: clean };
  }
  if (k === "work") {
    if (entry.pin_id.startsWith("works:")) return { kind: "sect", subject: entry.pin_id.slice(6) };
    if (entry.pin_id.startsWith("gp:") && entry.place_id) return { kind: "places_panel", subject: entry.place_id };
    const provMatch = /^(v\d+)[:|]/i.exec(entry.pin_id);
    if (provMatch !== null && provMatch[1] !== undefined) return { kind: "provinces", subject: provMatch[1] };
    return { kind: "abode", subject: "" };
  }
  if (k === "abode") return { kind: "abode", subject: "" };
  if (k === "sect") return { kind: "sect", subject: entry.pin_id };
  if (k === "event" || k === "mercy") return { kind: "event", subject: entry.pin_id };
  if (k === "place") return { kind: "places_panel", subject: entry.place_id ?? entry.pin_id };
  if (k === "province") return { kind: "provinces", subject: entry.pin_id };
  if (/^p\d+$/i.test(entry.pin_id)) return { kind: "character", subject: entry.pin_id };
  if (/^s\d+$/i.test(entry.pin_id)) return { kind: "sect", subject: entry.pin_id };
  if (/^l\d+$/i.test(entry.pin_id)) return { kind: "places_panel", subject: entry.pin_id };
  if (/^v\d+$/i.test(entry.pin_id)) return { kind: "provinces", subject: entry.pin_id };
  return null;
}

/** Formats travel-time pill preferring authoritative server route-graph `eta_seasons` (`T-108`). */
export function formatOutlinerTravelPill(
  from: readonly [number, number] | null | undefined,
  to: readonly [number, number] | null | undefined,
  tx: (en: string, vi: string, zh: string) => string,
  serverEtaSeasons?: number | null,
): { readonly label: string; readonly isHere: boolean; readonly fromServer: boolean } {
  if (typeof serverEtaSeasons === "number" && Number.isFinite(serverEtaSeasons)) {
    if (serverEtaSeasons <= 0.001) {
      return { label: tx("here", "tại đây", "此处"), isHere: true, fromServer: true };
    }
    const rounded = Math.max(0.1, Math.round(serverEtaSeasons * 10) / 10);
    return {
      label: tx(`${rounded.toFixed(1)}s`, `${rounded.toFixed(1)} mùa`, `${rounded.toFixed(1)}季`),
      isHere: false,
      fromServer: true,
    };
  }
  if (to === null || to === undefined) {
    return { label: tx("no route", "không đường", "无路径"), isHere: false, fromServer: false };
  }
  if (from !== null && from !== undefined && from[0] === to[0] && from[1] === to[1]) {
    return { label: tx("here", "tại đây", "此处"), isHere: true, fromServer: false };
  }
  if (from === null || from === undefined) {
    return { label: tx("no route", "không đường", "无路径"), isHere: false, fromServer: false };
  }
  const dist = Math.hypot(to[0] - from[0], to[1] - from[1]);
  const seasons = Math.max(0.5, Math.round((dist / 42) * 2) / 2);
  return {
    label: tx(`${seasons.toFixed(1)}s`, `${seasons.toFixed(1)} mùa`, `${seasons.toFixed(1)}季`),
    isHere: false,
    fromServer: false,
  };
}

export interface ResolvedOutlinerMeta {
  readonly isDead: boolean;
  readonly attitudeTone: "hostile" | "friendly" | "neutral";
  readonly isUrgent: boolean;
  readonly avatarUrl: string;
  readonly hasCustomPortrait: boolean;
  readonly pips: { readonly filled: number; readonly total: number } | null;
  readonly seasonsLeft: number | null;
  readonly statusBadge: { readonly label: string; readonly urgent: boolean } | null;
}

const STATUS_TAG_LABELS: Readonly<Record<string, { readonly en: string; readonly vi: string; readonly zh: string; readonly urgent: boolean }>> = {
  dead: { en: "Fallen", vi: "Đã mất", zh: "已故", urgent: true },
  injured: { en: "Injured", vi: "Bị thương", zh: "受伤", urgent: true },
  low_loyalty: { en: "Restless", vi: "Bất ổn", zh: "低忠", urgent: true },
  decaying: { en: "Decaying", vi: "Suy tàn", zh: "衰败", urgent: true },
  depleted: { en: "Depleted", vi: "Cạn kiệt", zh: "枯竭", urgent: true },
  damaged: { en: "Damaged", vi: "Hư hại", zh: "受损", urgent: true },
  unpaid: { en: "Unpaid", vi: "Thiếu phí", zh: "欠费", urgent: true },
  dormant: { en: "Dormant", vi: "Ngủ đông", zh: "休眠", urgent: false },
  deployed: { en: "Deployed", vi: "Xuất trận", zh: "出战", urgent: false },
  breeding: { en: "Breeding", vi: "Sinh sản", zh: "繁育", urgent: false },
  stabled: { en: "Stabled", vi: "Dưỡng thú", zh: "休养", urgent: false },
  building: { en: "Building", vi: "Đang xây", zh: "兴建中", urgent: false },
  saving: { en: "Funding", vi: "Tích quỹ", zh: "筹资中", urgent: false },
  completed: { en: "Complete", vi: "Hoàn thành", zh: "已竣工", urgent: false },
};

/** Normalizes a backend portrait asset path (`assets/...` -> `/assets/...`). */
export function normalizeOutlinerPortraitUrl(
  portraitPath: string | null | undefined,
  fallbackIcon: string,
): { readonly url: string; readonly custom: boolean } {
  const clean = (portraitPath ?? "").trim();
  if (clean.length === 0) return { url: fallbackIcon, custom: false };
  if (clean.startsWith("/") || clean.startsWith("http://") || clean.startsWith("https://")) {
    return { url: clean, custom: true };
  }
  return { url: `/${clean}`, custom: true };
}

/** Resolves all structured `OutlinerEntry` indicators (`T-108`) with legacy subtitle fallback. */
export function resolveOutlinerEntryMeta(
  entry: OutlinerEntry,
  sec: OutlinerSectionId,
  tx: (en: string, vi: string, zh: string) => string,
): ResolvedOutlinerMeta {
  const subLow = (entry.subtitle ?? "").toLowerCase();
  const tag = (entry.status_tag ?? "").trim().toLowerCase();

  const isDead =
    entry.alive === false ||
    tag === "dead" ||
    tag === "depleted" ||
    (entry.alive === undefined && tag.length === 0 && /dead|fallen|deceased|viên tịch|đã mất|陨落|已故/.test(subLow));

  let attitudeTone: "hostile" | "friendly" | "neutral" = "neutral";
  if (typeof entry.attitude === "number" && Number.isFinite(entry.attitude)) {
    if (entry.attitude <= -30) attitudeTone = "hostile";
    else if (entry.attitude >= 30) attitudeTone = "friendly";
  } else if (tag === "hostile" || tag === "friendly") {
    attitudeTone = tag;
  } else if (sec === "people") {
    if (/hostile|enemy|rival|feud|thù|địch|敌对|血仇/.test(subLow)) attitudeTone = "hostile";
    else if (/ally|friend|bonded|master|disciple|thân|hảo|đồng minh|盟友|亲密/.test(subLow)) attitudeTone = "friendly";
  }

  const urgentTags = new Set(["urgent", "injured", "low_loyalty", "decaying", "depleted", "damaged", "unpaid"]);
  const isUrgent =
    entry.urgent === true ||
    urgentTags.has(tag) ||
    (entry.urgent === undefined && tag.length === 0 && /urgent|deadline|overdue|gấp|hạn|紧急|到期/.test(subLow));

  const fallbackIcon = sec === "companions" ? "/assets/icons/ui/win_beasts.png" : "/assets/icons/ui/win_character.png";
  const portrait = normalizeOutlinerPortraitUrl(entry.portrait_path, fallbackIcon);

  let pips: { readonly filled: number; readonly total: number } | null = null;
  if (typeof entry.stage_count === "number" && Number.isFinite(entry.stage_count) && entry.stage_count > 0) {
    const total = Math.max(1, Math.min(8, Math.trunc(entry.stage_count)));
    const rawStage = typeof entry.stage === "number" && Number.isFinite(entry.stage) ? Math.trunc(entry.stage) : 0;
    const isCompleted = tag === "completed";
    const filled = isCompleted
      ? total
      : (sec === "quests" || sec === "companions")
        ? Math.max(1, Math.min(total, rawStage + 1))
        : Math.max(0, Math.min(total, rawStage));
    pips = { filled, total };
  } else if (sec === "quests") {
    const rawStage = typeof entry.stage === "number" && Number.isFinite(entry.stage) ? Math.trunc(entry.stage) : 0;
    pips = { filled: Math.max(1, Math.min(3, rawStage + 1)), total: 3 };
  }

  const seasonsLeft =
    typeof entry.seasons_left === "number" && Number.isFinite(entry.seasons_left) && entry.seasons_left >= 0
      ? Math.trunc(entry.seasons_left)
      : null;

  let statusBadge: { readonly label: string; readonly urgent: boolean } | null = null;
  if (sec === "companions" || sec === "works") {
    const spec = STATUS_TAG_LABELS[tag];
    if (spec !== undefined) {
      statusBadge = { label: tx(spec.en, spec.vi, spec.zh), urgent: spec.urgent };
    }
  }

  return {
    isDead,
    attitudeTone,
    isUrgent,
    avatarUrl: portrait.url,
    hasCustomPortrait: portrait.custom,
    pips,
    seasonsLeft,
    statusBadge,
  };
}
