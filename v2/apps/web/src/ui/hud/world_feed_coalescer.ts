/**
 * Pure presentation helpers for Observer Mode World Pulse fall-cascade coalescing
 * and structured `ObserverPulseEntryDto` projection.
 * Ported from `main:src/ui/widgets/world_feed_coalescer.gd`: collapses same-date,
 * same-sect fall/shatter/ruin/power-shift ripples into one row with additive `rippleCount`.
 */

import type { ObserverDashboardView, ObserverPulseEntryDto } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { fold } from "../../l10n/text_norm.js";

/** Minimum row shape accepted by fall-cascade detection and coalescing. */
export interface CoalescableFeedRow {
  readonly eventType?: string | undefined;
  readonly op?: string | undefined;
  readonly textKey?: string | undefined;
  readonly summary?: string | undefined;
  readonly headline?: string | undefined;
  readonly dateLabel?: string | undefined;
  readonly year?: number | undefined;
  readonly season?: number | undefined;
  readonly sectId?: string | undefined;
  readonly sectIds?: readonly string[] | undefined;
  readonly targetKind?: string | undefined;
  readonly targetId?: string | undefined;
  readonly placeId?: string | undefined;
  readonly placeName?: string | undefined;
  readonly rippleCount?: number | undefined;
}

/** Structured World Pulse feed row consumed by `ObserverWorldPulseDock`. */
export interface PulseFeedRow extends CoalescableFeedRow {
  readonly id: string;
  readonly category: "wars" | "dramas" | "economy" | "cast" | "divine";
  readonly headline: string;
  readonly dateLabel: string;
  readonly targetKind?: "character" | "sect" | "places" | "economy" | "world_legends" | undefined;
}

const FALL_EVENT_TYPES: ReadonlySet<string> = new Set([
  "sect_fallen",
  "sect_shattered",
  "divine_shatter_sect",
  "ruin_formed",
  "great_power_shift",
]);

const PROMOTION_FOLDED_PHRASES: readonly string[] = [
  "rose to the rank of great sect",
  "buoc len hang dai tong mon",
  "跻身大宗门",
  "晋升大宗门",
  "步入大宗门",
];

const FALL_FOLDED_PHRASES: readonly string[] = [
  // Real Rust wars_log.rs, ops_world_shatter.rs, chronicle_prose.rs & en.po templates:
  "has fallen",
  "divine wrath shattered",
  "fell from the ranks of the great sects",
  "leaving a permanent ruin",
  "carving an enduring ruin",
  "settled into lasting ruins",
  "shattered into permanent ruin",
  "collapsed and fell into ruin",
  "vanished from active politics",
  "fell into ruin",
  // Real Rust wars_log.rs, chronicle_prose.rs & vi.po templates (folded):
  "diet vong",
  "pha diet thanh phe tich",
  "roi khoi hang dai tong mon",
  "de lai di tich vinh cuu",
  "hoa thanh tan tich co",
  "de lai phe tich",
  "cham dut ton tai",
  "di tich the luong",
  "tan vo thanh di tich",
  // Real ZH sect-fall / ruin / great-power-shift templates:
  "覆灭",
  "灭亡",
  "破碎为废墟",
  "化为永久废墟",
  "化为废墟",
  "沦为废墟",
  "宗门已灭",
  "跌出大宗门",
  "退出大宗门",
  "跌落大宗门之列",
  "留下永久遗迹",
  "化为古老遗迹",
  "化为永恒废墟",
  "留作古废墟",
  "遗迹形成",
  "形成遗迹",
];

const LEADING_NOISE_RE =
  /^(?:(?:by decree of thien dao|theo sac lenh thien dao|divine wrath shattered|divine decree|great power shift|power shift|sect fallen|ruin formed|bien dong the luc|su kien|thien dao|tin nong|breaking|chronicle|news|the)\b\s*[:,]?\s*|(?:天道降旨|天道敕令|大势变动|势力变动|宗门覆灭|遗迹形成|快讯|纪事)\s*[:：,，]?\s*)/i;
const SECT_ID_TOKEN_RE = /\b(s\d+)\b/i;
const PLACE_ID_TOKEN_RE = /\b(l\d+)\b/i;

const ENTITY_PATTERNS: readonly RegExp[] = [
  /^(.+?)\s+(?:has\s+|was\s+)?(?:shattered into permanent ruin|collapsed and fell into ruin|vanished from active politics|fell into ruin|fell from the ranks of the great sects)\b/,
  /^(.+?)\s+has\s+fallen\b/,
  /divine wrath shattered\s+([^,;:.()—–]+)/,
  /fell at\s+(.+?)(?:\s+in\s+\d+|\s*,|\s*\.|$)/,
  /scarred\s+(.+?)(?:\s+in\s+\d+|\s*,|\s*\.|$)/,
  /settled into lasting ruins at\s+(.+?)(?:\s+in\s+\d+|\s*,|\s*\.|$)/,
  /^(.+?)\s+(?:suy yeu,?\s+)?roi khoi hang dai tong mon\b/,
  /^(.+?)\s+(?:da\s+|bi\s+)?(?:cham dut ton tai|di tich the luong|diet vong|tan vo thanh di tich|pha diet thanh phe tich)\b/,
  /nga xuong tai\s+(.+?)(?:\s+nam\s+\d+|\s*,|\s*\.|$)/,
  /quet qua\s+(.+?)(?:\s+nam\s+\d+|\s*,|\s*\.|$)/,
  /de lai phe tich tai\s+(.+?)(?:\s+nam\s+\d+|\s*,|\s*\.|$)/,
  /(?:ruin|ruins|fall|collapse|shattering)\s+(?:formed\s+)?(?:of|at|in)\s+(?:the\s+)?([^,;:.()—–]+)/,
  /(?:su\s+diet\s+vong|diet\s+vong|di\s+tich\s+the\s+luong|tan\s+vo\s+thanh\s+di\s+tich|cham\s+dut\s+ton\s+tai)\s+(?:cua|tai|o)\s+([^,;:.()—–]+)/,
  /^(.+?)(?:已经?|已|衰落[，,]?\s*)?(?:覆灭|灭亡|破碎为废墟|化为永久废墟|化为废墟|沦为废墟|跌出大宗门|退出大宗门|跌落大宗门之列)/,
  /(?:在|于|席卷)([^，,。；;：:()（）]+?)(?:[，,]?\s*(?:留下永久遗迹|化为古老遗迹|化为永恒废墟|留作古废墟|形成遗迹|沦为废墟))/,
];

const SEASON_EN = ["Spring", "Summer", "Autumn", "Winter"] as const;
const SEASON_VI = ["Xuân", "Hạ", "Thu", "Đông"] as const;
const SEASON_ZH = ["春", "夏", "秋", "冬"] as const;

function cleanEntityPhrase(raw: string): string {
  let out = raw.trim().replace(/^[—–\-:,，。；;：\s]+|[—–\-:,，。；;：\s]+$/g, "");
  const colonIdx = Math.max(out.lastIndexOf(":"), out.lastIndexOf("："));
  if (colonIdx >= 0 && colonIdx < out.length - 1) out = out.slice(colonIdx + 1).trim();
  let prev = "";
  while (out !== prev) {
    prev = out;
    out = out.replace(LEADING_NOISE_RE, "").trim();
  }
  out = out.replace(/\s+/g, " ").replace(/[。,.]+$/g, "").trim();
  return out.length >= 2 ? out : "";
}

function extractEntityKeyFromText(rawText: string): string {
  const text = rawText.trim();
  if (text.length === 0) return "";
  const sidMatch = SECT_ID_TOKEN_RE.exec(text);
  if (sidMatch?.[1] !== undefined) return `sect:${sidMatch[1].toLowerCase()}`;
  const lidMatch = PLACE_ID_TOKEN_RE.exec(text);
  if (lidMatch?.[1] !== undefined) return `place:${lidMatch[1].toLowerCase()}`;

  const folded = fold(text).replace(/\s+/g, " ").trim();
  for (const re of ENTITY_PATTERNS) {
    const match = re.exec(folded);
    if (match?.[1] !== undefined) {
      const phrase = cleanEntityPhrase(match[1]);
      if (phrase.length >= 2) return `tok:${phrase}`;
    }
  }
  return "";
}

function resolveDatePart(row: CoalescableFeedRow): string {
  if (typeof row.year === "number" && Number.isFinite(row.year)) {
    const season = typeof row.season === "number" && Number.isFinite(row.season) ? row.season : 0;
    return `${Math.trunc(row.year)}:${Math.trunc(season)}`;
  }
  const label = row.dateLabel?.trim() ?? "";
  if (label.length > 0) return fold(label);
  return `0:${Math.trunc(row.season ?? 0)}`;
}

/** Infers UI locale from an explicit locale tag or a localized date label hint. */
export function inferPulseLocale(hint?: string): "en" | "vi" | "zh_CN" | typeof PSEUDO_LOCALE {
  if (hint === undefined || hint.length === 0) return "en";
  if (hint === PSEUDO_LOCALE) return PSEUDO_LOCALE;
  if (hint === "vi" || hint.startsWith("vi-") || hint.startsWith("vi_")) return "vi";
  if (hint === "zh_CN" || hint.startsWith("zh")) return "zh_CN";
  if (/(?:Xuân|Hạ|Thu|Đông|Chưa tải)/u.test(hint)) return "vi";
  if (/[春夏秋冬未载]/u.test(hint)) return "zh_CN";
  return "en";
}

/** Formats an event's true `(year, season)` into a localized World Pulse date label. */
export function formatPulseEntryDateLabel(
  year: number,
  season: number,
  localeOrFallback?: string,
): string {
  const lang = inferPulseLocale(localeOrFallback);
  const idx = ((Math.trunc(season) % 4) + 4) % 4;
  const seasonLabel =
    lang === "vi"
      ? (SEASON_VI[idx] ?? "Xuân")
      : lang === "zh_CN"
        ? (SEASON_ZH[idx] ?? "春")
        : lang === PSEUDO_LOCALE
          ? pseudoTransform(SEASON_EN[idx] ?? "Spring")
          : (SEASON_EN[idx] ?? "Spring");
  return `Y${Math.trunc(year)} · ${seasonLabel}`;
}

function classifyPulseCategory(
  headline: string,
  eventType: string | undefined,
  classifyHeadline: (line: string) => PulseFeedRow["category"],
): PulseFeedRow["category"] {
  const ev = (eventType ?? "").trim().toLowerCase();
  if (ev.startsWith("divine")) return "divine";
  if (ev.includes("market") || ev.includes("auction") || ev.includes("trade")) return "economy";
  if (ev.includes("war") || ev.includes("duel") || ev.includes("battle") || ev.includes("rebellion")) {
    return "wars";
  }
  return classifyHeadline(headline);
}

function resolvePulseTargets(
  headline: string,
  category: PulseFeedRow["category"],
  watched: ObserverDashboardView["watched"],
  structuredSectId?: string,
  structuredPlaceId?: string,
): {
  readonly targetKind: PulseFeedRow["targetKind"];
  readonly targetId?: string | undefined;
  readonly sectId?: string | undefined;
  readonly placeId?: string | undefined;
} {
  let targetKind: PulseFeedRow["targetKind"];
  let targetId: string | undefined;
  let sectId = structuredSectId?.trim().toLowerCase() || undefined;
  let placeId = structuredPlaceId?.trim().toLowerCase() || undefined;

  const pidMatch = /\b(p\d+)\b/i.exec(headline);
  const sidMatch = /\b(s\d+)\b/i.exec(headline);
  const lidMatch = /\b(l\d+)\b/i.exec(headline);
  if (placeId === undefined && lidMatch?.[1] !== undefined) {
    placeId = lidMatch[1].toLowerCase();
  }
  if (sectId === undefined && sidMatch?.[1] !== undefined) {
    sectId = sidMatch[1].toLowerCase();
  }

  if (pidMatch?.[1] !== undefined) {
    targetKind = "character";
    targetId = pidMatch[1].toLowerCase();
  } else if (sectId !== undefined) {
    targetKind = "sect";
    targetId = sectId;
  } else if (placeId !== undefined) {
    targetKind = "places";
    targetId = placeId;
  } else {
    const low = headline.toLowerCase();
    const hit = watched.find(
      (w) => w.label.trim().length >= 2 && low.includes(w.label.trim().toLowerCase()),
    );
    if (hit !== undefined) {
      const wk = hit.target_kind.trim().toLowerCase();
      if (wk === "sect") {
        targetKind = "sect";
        targetId = hit.target_id;
        sectId = hit.target_id;
      } else if (wk === "place") {
        targetKind = "places";
        targetId = hit.target_id;
        placeId = hit.target_id;
      } else if (wk === "person" || wk === "npc") {
        targetKind = "character";
        targetId = hit.target_id;
        if (typeof hit.place_id === "string" && hit.place_id.trim().length > 0) {
          placeId = hit.place_id.trim();
        }
      }
    }
  }
  if (targetKind === undefined) {
    targetKind = category === "economy" ? "economy" : "world_legends";
  }
  return { targetKind, targetId, sectId, placeId };
}

/**
 * Projects `ObserverDashboardView` onto `PulseFeedRow[]`, preferring structured
 * `recent_pulse_entries` (true `year`, `season`, `dateLabel`, `eventType`, `sectId`, `placeId`)
 * and falling back gracefully to `recent_headlines` on legacy snapshots.
 */
export function mapObserverDashboardToPulseRows(
  observerData: ObserverDashboardView | null,
  fallbackDateLabel: string,
  classifyHeadline: (line: string) => PulseFeedRow["category"],
  locale?: string,
): PulseFeedRow[] {
  const watched = observerData?.watched ?? [];
  const entries: readonly ObserverPulseEntryDto[] | null | undefined =
    observerData?.recent_pulse_entries;
  const localeHint = locale ?? fallbackDateLabel;

  if (
    Array.isArray(entries) &&
    (entries.length > 0 || (observerData?.recent_headlines.length ?? 0) === 0)
  ) {
    const out: PulseFeedRow[] = [];
    for (let idx = 0; idx < entries.length; idx += 1) {
      const entry = entries[idx]!;
      const headline = entry.headline.trim();
      if (headline.length === 0) continue;
      const eventType = entry.event_type.trim() || undefined;
      const category = classifyPulseCategory(headline, eventType, classifyHeadline);
      const targets = resolvePulseTargets(
        headline,
        category,
        watched,
        entry.sect_id ?? undefined,
        entry.place_id ?? undefined,
      );
      out.push({
        id: `pulse-${idx}`,
        category,
        headline,
        dateLabel: formatPulseEntryDateLabel(entry.year, entry.season, localeHint),
        year: entry.year,
        season: entry.season,
        ...(eventType !== undefined ? { eventType } : {}),
        ...(targets.sectId !== undefined ? { sectId: targets.sectId } : {}),
        targetKind: targets.targetKind,
        ...(targets.targetId !== undefined ? { targetId: targets.targetId } : {}),
        ...(targets.placeId !== undefined ? { placeId: targets.placeId } : {}),
      });
    }
    return out;
  }

  return (observerData?.recent_headlines ?? [])
    .filter((h) => h.trim().length > 0)
    .map((headline, idx) => {
      const category = classifyHeadline(headline);
      const targets = resolvePulseTargets(headline, category, watched);
      return {
        id: `pulse-${idx}`,
        category,
        headline,
        dateLabel: fallbackDateLabel,
        ...(targets.sectId !== undefined ? { sectId: targets.sectId } : {}),
        targetKind: targets.targetKind,
        ...(targets.targetId !== undefined ? { targetId: targets.targetId } : {}),
        ...(targets.placeId !== undefined ? { placeId: targets.placeId } : {}),
      };
    });
}

/**
 * Returns true when a feed entry represents a sect fall, ruin formation, shatter
 * decree, or power-shift cascade echo that should coalesce under one summary row.
 */
export function isFallCascadeRow(row: CoalescableFeedRow): boolean {
  const evType = (row.eventType ?? "").trim().toLowerCase();
  const op = (row.op ?? "").trim().toLowerCase();
  const textKey = (row.textKey ?? "").trim().toLowerCase();
  const summaryFolded = fold(row.summary ?? "");
  const headlineFolded = fold(row.headline ?? "");

  if (evType === "great_power_shift") {
    const isPromotion = PROMOTION_FOLDED_PHRASES.some(
      (phrase) => summaryFolded.includes(phrase) || headlineFolded.includes(phrase),
    );
    return !isPromotion;
  }
  if (FALL_EVENT_TYPES.has(evType)) return true;
  if (evType === "divine_intervention" && op === "shatter_sect") return true;
  if (textKey === "history.sect_fallen" || textKey === "history.divine_shatter_sect") return true;

  return FALL_FOLDED_PHRASES.some(
    (phrase) => summaryFolded.includes(phrase) || headlineFolded.includes(phrase),
  );
}

/**
 * Computes the coalescing group key `(year:season || dateLabel, entity)` for a
 * fall-cascade row, or `""` when no sect/place entity token can be resolved so
 * unrelated rows never merge erroneously.
 */
export function fallCascadeGroupKey(row: CoalescableFeedRow): string {
  const sectId = row.sectId?.trim() ?? "";
  let entityKey: string;
  if (sectId.length > 0) {
    entityKey = `sect:${fold(sectId)}`;
  } else if (row.sectIds?.[0]?.trim()) {
    entityKey = `sect:${fold(row.sectIds[0].trim())}`;
  } else if (row.targetKind === "sect" && row.targetId?.trim()) {
    entityKey = `sect:${fold(row.targetId.trim())}`;
  } else if (row.placeId?.trim()) {
    entityKey = `place:${fold(row.placeId.trim())}`;
  } else if (row.targetKind === "places" && row.targetId?.trim()) {
    entityKey = `place:${fold(row.targetId.trim())}`;
  } else if (row.placeName?.trim()) {
    entityKey = `pn:${fold(row.placeName.trim())}`;
  } else {
    entityKey =
      extractEntityKeyFromText(row.summary ?? "") ||
      extractEntityKeyFromText(row.headline ?? "");
  }
  return entityKey.length === 0 ? "" : `${resolveDatePart(row)}|${entityKey}`;
}

/**
 * Collapses same-date, same-sect fall-cascade rows into one representative row,
 * preserving original ordering and accumulating `rippleCount` additively while
 * leaving all non-cascade rows completely untouched.
 */
export function coalesceFallCascadeRows<T extends CoalescableFeedRow>(
  rows: readonly T[],
): Array<T & { rippleCount?: number | undefined }> {
  const out: Array<T & { rippleCount?: number | undefined }> = [];
  const groupIdx = new Map<string, number>();
  for (const row of rows) {
    if (isFallCascadeRow(row)) {
      const key = fallCascadeGroupKey(row);
      if (key.length > 0) {
        const existingIdx = groupIdx.get(key);
        if (existingIdx !== undefined) {
          const kept = out[existingIdx]!;
          const prev = Math.max(0, Math.trunc(kept.rippleCount ?? 0));
          const added = 1 + Math.max(0, Math.trunc(row.rippleCount ?? 0));
          out[existingIdx] = { ...kept, rippleCount: prev + added };
          continue;
        }
        groupIdx.set(key, out.length);
      }
    }
    out.push(row);
  }
  return out;
}
