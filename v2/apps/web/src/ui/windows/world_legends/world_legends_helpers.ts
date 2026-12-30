/**
 * Verified banner, medal, portrait, chronicle projection, and tab definitions for
 * World Legends (`world_legends/`).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, zero fabricated history entries.
 */

import type {
  EraTimelineEntryDto,
  GreatPowerLegendDto,
  LegendRelicDto,
  LegendWarDto,
  ObserverWatchlistItemDto,
  WorldLegendsView,
} from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import { formatRealm, resolveBannerArt, uiText, type UiLang } from "../../components/index.js";
import { emitBorderScrubberChanged as emitShellBorderScrubberChanged } from "../../shell/shell_event_bus.js";
import type { LedgerAnnualSeries } from "../../widgets/historical_chart_helpers.js";

export type LegendsTabId = "eras" | "wars" | "relics" | "immortals" | "ledger";
export type WorldLegendsV1TabId = "eras" | "wars" | "dynasties" | "artifacts" | "arcs" | "ledger";

/** Forward-compatible optional fields supported when Rust streams richer legend payloads. */
export interface EraModifierDto {
  readonly key: string;
  readonly label?: string;
  readonly value: number;
  readonly unit?: string;
}

export interface ExtendedEraDto extends EraTimelineEntryDto {
  readonly name_hv?: string | null;
  readonly name_han?: string | null;
  readonly years_active?: number | null;
}

export interface ExtendedLegendWarDto extends LegendWarDto {
  readonly end_year?: number | null;
  readonly ordinal_name?: string | null;
  readonly outcome?: string | null;
  readonly treaty_kind?: string | null;
  readonly casualties?: number | null;
  readonly cause_ref?: string | null;
}

export interface DynastyTenureDto {
  readonly leader_id?: string | null;
  readonly leader_name: string;
  readonly start_year: number;
  readonly end_year?: number | null;
  readonly note?: string | null;
}

export interface ExtendedGreatPowerDto extends GreatPowerLegendDto {
  readonly power_score?: number | null;
  readonly regions?: number | null;
  readonly treasury?: number | null;
  readonly standing?: string | null;
  readonly founded_year?: number | null;
  readonly fell_year?: number | null;
  readonly earlier_lineage_lost?: boolean | null;
}

export interface RelicProvenanceEventDto {
  readonly year: number;
  readonly kind?: string | null;
  readonly actor_name?: string | null;
  readonly place_name?: string | null;
  readonly note?: string | null;
}

export interface ExtendedLegendRelicDto extends LegendRelicDto {
  readonly name_han?: string | null;
  readonly current_place?: string | null;
}

export interface LegendLandmarkDto {
  readonly id: string;
  readonly name: string;
  readonly kind?: string | null;
  readonly year?: number | null;
  readonly place_id?: string | null;
  readonly summary?: string | null;
}

export interface LegendLineageDto {
  readonly id: string;
  readonly name: string;
  readonly renown?: number | null;
  readonly member_count?: number | null;
  readonly sect_name?: string | null;
}

/** Adds unsent extras to the wire arc; `stage` (`1..=4`), `family` and `watched` come from the DTO (`T-079`). */
export interface ExtendedDramaArcDto extends ObserverWatchlistItemDto {
  readonly total_stages?: number | null;
  readonly start_year?: number | null;
  readonly lead_person_id?: string | null;
  readonly lead_name?: string | null;
  readonly lead_realm_index?: number | null;
}

export type ExtendedWorldLegendsView = Omit<
  WorldLegendsView,
  "eras" | "wars" | "great_powers" | "relics" | "annual_series" | "landmarks" | "top_lineages"
> & {
  readonly eras: readonly ExtendedEraDto[];
  readonly wars: readonly ExtendedLegendWarDto[];
  readonly great_powers: readonly ExtendedGreatPowerDto[];
  readonly relics: readonly ExtendedLegendRelicDto[];
  readonly hegemon_id?: string | null;
  readonly hegemony_ratio?: number | null;
  readonly annual_series?: LedgerAnnualSeries | null;
  readonly landmarks?: readonly LegendLandmarkDto[] | null;
  readonly top_lineages?: readonly LegendLineageDto[] | null;
  readonly arcs?: readonly ExtendedDramaArcDto[] | null;
};

export const LEGENDS_HEADER_BANNER = "/assets/art/ui_banners/observer_chronicle_header.png";
export const LEGENDS_WAR_BANNER = "/assets/art/ui_banners/observer_war_header.png";
export const LEGENDS_RELIC_BANNER = "/assets/art/ui_banners/arc_relic_scramble.png";
export const LEGENDS_SECT_BANNER = "/assets/art/ui_banners/event_sect.png";
export const LEGENDS_DRAMA_BANNER = "/assets/art/ui_banners/arc_prodigy_rivalry.png";
export const LEGENDS_ICON_URL = "/assets/icons/ui/badge_world_legends.png";
export const LEGENDS_CLASH_ICON = "/assets/icons/ui/medallion_battle_clash.png";
export const LEGENDS_RELIC_ICON = "/assets/icons/ui/medallion_relic_spark.png";
export const LEGENDS_DEATH_ICON = "/assets/icons/ui/medallion_legend_death.png";
export const LEGENDS_MEMORIAL_ICON = "/assets/icons/ui/badge_memorial_tablet.png";
export const LEGENDS_SEARCH_ICON = "/assets/icons/ui/badge_search_lens.png";
export const LEGENDS_ERA_MEDALLION = "/assets/icons/ui/medallion_realm_power.png";

/** Legacy 5-tab manifest preserved for backwards contract tests. */
export const LEGENDS_TABS: ReadonlyArray<{
  readonly id: LegendsTabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly testId: string;
}> = [
  { id: "eras", en: "Eras", vi: "Kỷ nguyên", zh: "纪元", testId: "legends-tab-eras" },
  { id: "wars", en: "Great Wars", vi: "Đại chiến", zh: "大战", testId: "legends-tab-wars" },
  { id: "relics", en: "Relics", vi: "Thần bảo", zh: "神宝", testId: "legends-tab-relics" },
  { id: "immortals", en: "Immortals", vi: "Tiên bảng", zh: "仙榜", testId: "legends-tab-immortals" },
  { id: "ledger", en: "Ledger", vi: "Sử liệu", zh: "史料", testId: "legends-tab-ledger" },
];

export interface WorldLegendsV1TabMeta {
  readonly id: WorldLegendsV1TabId;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly iconUrl: string;
  readonly bannerUrl: string;
  readonly testId: string;
}

/** Exact v1 6-tab bar metadata (`world_legends_window.gd:39,1015-1037,1553-1570`). */
export const WORLD_LEGENDS_V1_TABS: readonly WorldLegendsV1TabMeta[] = [
  { id: "eras", en: "Era Timeline", vi: "Dòng Kỷ Nguyên", zh: "纪元编年", iconUrl: "/assets/icons/ui/badge_cat_era.png", bannerUrl: LEGENDS_HEADER_BANNER, testId: "legends-tab-eras" },
  { id: "wars", en: "Wars & Treaties", vi: "Chiến Tranh & Minh Ước", zh: "战事与盟约", iconUrl: "/assets/icons/ui/badge_war_banner.png", bannerUrl: LEGENDS_WAR_BANNER, testId: "legends-tab-wars" },
  { id: "dynasties", en: "Sect Dynasties", vi: "Tông Môn Thế Gia", zh: "宗门世系", iconUrl: "/assets/icons/ui/win_sect.png", bannerUrl: LEGENDS_SECT_BANNER, testId: "legends-tab-dynasties" },
  { id: "artifacts", en: "Artifact Provenance", vi: "Truyền Thừa Thần Bảo", zh: "法宝传承", iconUrl: "/assets/icons/ui/badge_cat_relic.png", bannerUrl: LEGENDS_RELIC_BANNER, testId: "legends-tab-relics" },
  { id: "arcs", en: "Live Dramas", vi: "Biến Cố Đương Thời", zh: "当世风云", iconUrl: "/assets/icons/ui/seal_thien_dao.png", bannerUrl: LEGENDS_DRAMA_BANNER, testId: "legends-tab-arcs" },
  { id: "ledger", en: "World Ledger", vi: "Sử Liệu Đại Lục", zh: "天下总录", iconUrl: LEGENDS_ICON_URL, bannerUrl: LEGENDS_HEADER_BANNER, testId: "legends-tab-ledger" },
];

export interface ChronicleCardEntry {
  readonly id: string;
  readonly category: "era" | "living_era" | "history";
  readonly year: number;
  readonly dateLabel: string;
  readonly headline: string;
  readonly body: string;
  readonly iconUrl: string;
  readonly eraId: string | null;
  readonly entityLinks: readonly {
    readonly label: string;
    readonly kind: "character" | "sect" | "places" | "market";
    readonly targetId: string;
  }[];
}

export interface CenturyBucket {
  readonly centuryStart: number;
  readonly label: string;
  readonly count: number;
}

/** Returns a verified rank medal icon for hegemony ranks 1..3. */
export function resolveRankMedalUrl(rank: number): string | null {
  if (rank === 1) return "/assets/icons/ui/medal_rank_1_gold.png";
  if (rank === 2) return "/assets/icons/ui/medal_rank_2_silver.png";
  if (rank === 3) return "/assets/icons/ui/medal_rank_3_bronze.png";
  return null;
}

/** Resolves a verified painted era banner via `resolveBannerArt`. */
export function resolveEraBannerUrl(era: Pick<EraTimelineEntryDto, "era_id" | "name">, idx: number): string {
  const hay = `${era.era_id} ${era.name}`.toLowerCase();
  if (hay.includes("war") || hay.includes("blood") || hay.includes("strife")) return resolveBannerArt("observer_war_header");
  if (hay.includes("relic") || hay.includes("treasure")) return resolveBannerArt("arc_relic_scramble");
  if (hay.includes("schism") || hay.includes("fall")) return resolveBannerArt("arc_sect_schism");
  const pool = ["observer_chronicle_header", "arc_fallen_sect_revival", "arc_prodigy_rivalry", "thien_dao_header"] as const;
  return resolveBannerArt(pool[idx % pool.length]);
}

export function findEraForYear(eras: readonly EraTimelineEntryDto[], yr: number): EraTimelineEntryDto | null {
  for (const era of eras) {
    if (yr >= era.start_year && (era.end_year === null || yr <= era.end_year)) return era;
  }
  return null;
}

function findEraIdForYear(eras: readonly EraTimelineEntryDto[], yr: number): string | null {
  return findEraForYear(eras, yr)?.era_id ?? eras[0]?.era_id ?? null;
}

/** True when a Great Power hegemony rank is a real dense standing (`1..=98`), never `0` or `#99` sentinel (`T-084`). */
export function isValidHegemonyRank(rank: number | null | undefined): rank is number {
  return typeof rank === "number" && Number.isFinite(rank) && rank > 0 && rank < 99;
}

/** Formats a Great Power hegemony rank without ever exposing `0` or `#99` sentinel values (`T-084`). */
export function formatHegemonyRankLabel(rank: number | null | undefined): string {
  return isValidHegemonyRank(rank) ? `#${Math.trunc(rank)}` : "—";
}

/**
 * Resolves a Top Dao Lineage entry into a clean navigation target (`T-084`):
 * living or historical person IDs (`p123`, `person:p123`, `founder:p123`, or matched legend)
 * navigate to `"character"`; sect IDs/names route to `"sect"`; pure lineage titles route to
 * `"character_finder"` instead of sending an invalid lineage slug to `character_detail`.
 */
export function resolveLegendLineageTarget(
  lineage: LegendLineageDto,
  data?: Pick<ExtendedWorldLegendsView, "legends" | "great_powers"> | null,
): { readonly kind: "character" | "sect" | "character_finder"; readonly targetId: string } | null {
  const rawId = lineage.id.trim();
  const personMatch = /^(?:(?:person|founder|leader):)?p(\d+)$/i.exec(rawId);
  if (personMatch !== null && personMatch[1] !== undefined) {
    return { kind: "character", targetId: `p${personMatch[1]}` };
  }
  const sectMatch = /^(?:sect:)?s(\d+)$/i.exec(rawId);
  if (sectMatch !== null && sectMatch[1] !== undefined) {
    return { kind: "sect", targetId: `s${sectMatch[1]}` };
  }
  const foldedName = fold(lineage.name.trim());
  if (foldedName.length > 0 && data !== null && data !== undefined) {
    const matchedLegend = data.legends.find((l) => fold(l.name) === foldedName);
    if (matchedLegend !== undefined) {
      return { kind: "character", targetId: matchedLegend.person_id };
    }
    const foldedSect = fold((lineage.sect_name ?? "").trim());
    if (foldedSect.length > 0) {
      const matchedSect = data.great_powers.find((g) => fold(g.name) === foldedSect);
      if (matchedSect !== undefined) {
        return { kind: "sect", targetId: matchedSect.sect_id };
      }
    }
  }
  if (lineage.name.trim().length > 0) {
    return { kind: "character_finder", targetId: lineage.name.trim() };
  }
  return null;
}

/** Dispatches the live `ttd:border-scrubber-changed` event via `ShellEventBus` (`T-084`). */
export function emitBorderScrubberChanged(year: number, season: number): void {
  emitShellBorderScrubberChanged(year, season);
}

/** Evaluates whether a war was active at `scrubYear`. */
export function isWarActiveInYear(war: ExtendedLegendWarDto, scrubYear: number, currentYear: number): boolean {
  const start = war.start_year ?? currentYear;
  if (start > scrubYear) return false;
  if (typeof war.end_year === "number") return war.end_year >= scrubYear;
  const st = (war.status ?? "active").toLowerCase();
  return st === "active" || st === "ongoing" || start === scrubYear;
}

/** Projects live DTO records (`eras`, `wars`, `legends`, `relics`) into honest v1 chronicle cards. */
export function buildWorldChronicleEntries(data: ExtendedWorldLegendsView | WorldLegendsView, lang: UiLang): readonly ChronicleCardEntry[] {
  const out: ChronicleCardEntry[] = [];
  for (const era of data.eras) {
    const ongoing = era.end_year === null;
    out.push({
      id: `era:${era.era_id}`,
      category: ongoing ? "living_era" : "era",
      year: era.start_year,
      dateLabel: ongoing ? `Y${era.start_year} – ${uiText(lang, "Present", "Hiện tại", "今")}` : `Y${era.start_year} – Y${era.end_year}`,
      headline: era.name,
      body: era.summary,
      iconUrl: LEGENDS_ERA_MEDALLION,
      eraId: era.era_id,
      entityLinks: [],
    });
  }
  for (const war of data.wars ?? []) {
    const yr = war.start_year ?? data.year;
    const links: { label: string; kind: "sect"; targetId: string }[] = [];
    if (war.attacker_id) links.push({ label: war.attacker_name ?? war.attacker_id, kind: "sect", targetId: war.attacker_id });
    if (war.defender_id) links.push({ label: war.defender_name ?? war.defender_id, kind: "sect", targetId: war.defender_id });
    out.push({
      id: `war:${war.war_id ?? `${war.attacker_id}-${war.defender_id}-${yr}`}`,
      category: "history",
      year: yr,
      dateLabel: `Y${yr}`,
      headline: `${war.attacker_name ?? war.attacker_id ?? "?"} vs ${war.defender_name ?? war.defender_id ?? "?"}`,
      body: uiText(lang, `Status: ${war.status ?? "active"}.`, `Trạng thái: ${war.status ?? "active"}.`, `状态：${war.status ?? "active"}。`),
      iconUrl: LEGENDS_CLASH_ICON,
      eraId: findEraIdForYear(data.eras, yr),
      entityLinks: links,
    });
  }
  for (const leg of data.legends) {
    const yr = leg.death_year ?? data.year;
    const realmText = formatRealm(leg.realm_index, lang);
    const rawEpitaph = (leg.epitaph ?? "").trim();
    const isGenericStub = rawEpitaph.length === 0 || /^notable\s+cultivator$/i.test(rawEpitaph);
    const ageSuffix = typeof leg.age === "number" && Number.isFinite(leg.age) && leg.age > 0
      ? uiText(lang, `age ${Math.round(leg.age)}`, `tuổi ${Math.round(leg.age)}`, `年${Math.round(leg.age)}岁`)
      : "";
    const detailLine = isGenericStub
      ? leg.death_year !== null
        ? uiText(lang, `Ascended to ${realmText}${ageSuffix ? ` (${ageSuffix})` : ""} before falling in Y${leg.death_year}.`, `Tu tới ${realmText}${ageSuffix ? ` (${ageSuffix})` : ""} trước khi vẫn lạc năm Y${leg.death_year}.`, `修至${realmText}${ageSuffix ? `（${ageSuffix}）` : ""}，陨落于第${leg.death_year}年。`)
        : uiText(lang, `Living ${realmText} figure${ageSuffix ? ` (${ageSuffix})` : ""} recorded in the continental annals.`, `Cao thủ ${realmText} đương thời${ageSuffix ? ` (${ageSuffix})` : ""} được ghi vào thiên hạ sử ký.`, `载入天下史志的当世${realmText}强者${ageSuffix ? `（${ageSuffix}）` : ""}。`)
      : `${realmText}${ageSuffix ? ` · ${ageSuffix}` : ""} — ${rawEpitaph}`;
    out.push({
      id: `leg:${leg.person_id}`,
      category: "history",
      year: yr,
      dateLabel: leg.death_year !== null ? `Y${leg.death_year}` : `Y${data.year}`,
      headline: leg.death_year !== null ? uiText(lang, `Memorial of ${realmText}`, `Tưởng Niệm Cao Thủ ${realmText}`, `${realmText}陨落铭`) : uiText(lang, `${realmText} Luminary`, `Danh Nhân ${realmText}`, `${realmText}名宿`),
      body: detailLine,
      iconUrl: leg.death_year !== null ? LEGENDS_MEMORIAL_ICON : LEGENDS_DEATH_ICON,
      eraId: findEraIdForYear(data.eras, yr),
      entityLinks: [{ label: leg.name, kind: "character", targetId: leg.person_id }],
    });
  }
  for (const rel of data.relics ?? []) {
    out.push({
      id: `rel:${rel.relic_id}`,
      category: "history",
      year: data.year,
      dateLabel: `Y${data.year}`,
      headline: rel.name || rel.relic_id,
      body: uiText(lang, `Grade ${rel.grade} relic · Holder: ${rel.holder_name ?? rel.holder_id ?? "Unknown"}`, `Thần bảo bậc ${rel.grade} · Chủ nhân: ${rel.holder_name ?? rel.holder_id ?? "Chưa rõ"}`, `${rel.grade}阶神宝 · 持有者：${rel.holder_name ?? rel.holder_id ?? "未知"}`),
      iconUrl: LEGENDS_RELIC_ICON,
      eraId: data.eras[0]?.era_id ?? null,
      entityLinks: [],
    });
  }
  return out;
}

/** Builds century histogram buckets (`Y0`, `Y100`, ..., current century) from live entries. */
export function buildCenturyBuckets(entries: readonly Pick<ChronicleCardEntry, "year">[], currentYear: number): readonly CenturyBucket[] {
  const maxCentury = Math.max(0, Math.floor(Math.max(0, currentYear) / 100) * 100);
  const bucketCount = Math.max(5, Math.floor(maxCentury / 100) + 1);
  const counts = new Map<number, number>();
  for (const e of entries) {
    const c = Math.max(0, Math.floor(e.year / 100) * 100);
    counts.set(c, (counts.get(c) ?? 0) + 1);
  }
  return Array.from({ length: bucketCount }, (_, i) => ({
    centuryStart: i * 100,
    label: `Y${i * 100}`,
    count: counts.get(i * 100) ?? 0,
  }));
}

/** Filters & sorts World Legends wars by sub-filter, era, search query, and chronology (`W21-12-11`). */
export function filterLegendWars(
  wars: readonly ExtendedLegendWarDto[],
  eras: readonly EraTimelineEntryDto[],
  currentYear: number,
  subFilter: string,
  searchFold: string,
  eraFilter: string,
  sortOrder: "newest" | "oldest",
): readonly ExtendedLegendWarDto[] {
  const filtered = wars.filter((w) => {
    const st = (w.status ?? "active").toLowerCase();
    if (subFilter === "active" && st !== "active" && st !== "ongoing") return false;
    if (subFilter === "ended" && st !== "ended" && st !== "concluded") return false;
    if (subFilter === "treaties" && !st.includes("treaty") && !st.includes("truce") && !w.treaty_kind) return false;
    const yr = w.start_year ?? currentYear;
    if (eraFilter !== "all" && findEraIdForYear(eras, yr) !== eraFilter) return false;
    if (searchFold.length > 0) {
      const hay = fold(`${w.ordinal_name ?? ""} ${w.attacker_name ?? ""} ${w.defender_name ?? ""} ${w.status ?? ""} ${w.outcome ?? ""} ${w.treaty_kind ?? ""} Y${yr}`);
      if (!hay.includes(searchFold)) return false;
    }
    return true;
  });
  return [...filtered].sort((a, b) => {
    const ya = a.start_year ?? currentYear;
    const yb = b.start_year ?? currentYear;
    return sortOrder === "newest" ? yb - ya : ya - yb;
  });
}

/** Filters & sorts Great Power sect dynasties (`W21-12-11`). */
export function filterLegendDynasties(
  powers: readonly ExtendedGreatPowerDto[],
  subFilter: string,
  searchFold: string,
  sortOrder: "newest" | "oldest",
): readonly ExtendedGreatPowerDto[] {
  const filtered = powers.filter((gp) => {
    const fallen = gp.status.toLowerCase() === "fallen";
    if (subFilter === "active" && fallen) return false;
    if (subFilter === "fallen" && !fallen) return false;
    if (searchFold.length > 0) {
      const hay = fold(`${gp.name} ${gp.alignment} ${gp.status} ${(gp.tenures ?? []).map((t) => t.leader_name).join(" ")}`);
      if (!hay.includes(searchFold)) return false;
    }
    return true;
  });
  return [...filtered].sort((a, b) => {
    const aValid = isValidHegemonyRank(a.hegemony_rank);
    const bValid = isValidHegemonyRank(b.hegemony_rank);
    if (aValid !== bValid) return aValid ? -1 : 1;
    if (!aValid && !bValid) return a.name.localeCompare(b.name);
    return sortOrder === "newest" ? a.hegemony_rank - b.hegemony_rank : b.hegemony_rank - a.hegemony_rank;
  });
}

/** Filters & sorts legendary artifacts by provenance status, search query, and grade/order (`W21-12-11`). */
export function filterLegendRelics(
  relics: readonly ExtendedLegendRelicDto[],
  subFilter: string,
  searchFold: string,
  sortOrder: "newest" | "oldest",
): readonly ExtendedLegendRelicDto[] {
  const filtered = relics.filter((rel) => {
    const held = (rel.holder_id ?? "").trim().length > 0 && !(rel.holder_id ?? "").startsWith("lost");
    if (subFilter === "held" && !held) return false;
    if (subFilter === "lost" && held) return false;
    if (searchFold.length > 0) {
      const hay = fold(`${rel.name} ${rel.name_han ?? ""} ${rel.relic_id} ${rel.holder_name ?? ""} ${rel.current_place ?? ""}`);
      if (!hay.includes(searchFold)) return false;
    }
    return true;
  });
  return [...filtered].sort((a, b) => (sortOrder === "newest" ? b.grade - a.grade || a.name.localeCompare(b.name) : a.grade - b.grade || a.name.localeCompare(b.name)));
}
