/**
 * Pure Character Header helpers mirroring v1 `character_window.gd` `_build_header`:
 * - Lifespan warning threshold (`age / lifespan_max >= 0.85` or `<= 15%` remaining).
 * - Provisional combat rating detection (`~` prefix + rated-fights tooltip).
 * - Social status badge resolution from sect rank, realm eminence, and loose standing.
 *
 * Strictly zero JSX, zero raw `#hex`/`rgb`/`hsl`, zero `as any`.
 */

import type { Breakdown, CharacterView } from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import { computeFlooredLifespanMetrics } from "./character_display_helpers.js";
import { findStatTotal, trChar } from "./character_helpers.js";

export const LIFESPAN_WARN_SHARE = 0.85;

export interface LifespanHeaderInfo {
  readonly warn: boolean;
  readonly remainingYears: number;
  readonly remainingPct: number;
  readonly breakdown: Breakdown | null;
}

export interface SocialStatusDtoExt {
  readonly status?: string;
  readonly label?: string;
  readonly summary?: string;
  readonly spouse_name?: string;
  readonly late_spouse_name?: string;
}

export interface SocialStatusBadgeInfo {
  readonly id: string;
  readonly status: string;
  readonly label: string;
  readonly detail: string;
  readonly fact: string | null;
  readonly icon: string;
  readonly tone: "gilt" | "jade" | "neutral";
}

/** Evaluates whether the character's lifespan is near its limit and extracts breakdown data. */
export function computeLifespanHeaderInfo(data: CharacterView): LifespanHeaderInfo {
  const maxLife = Math.max(0, data.lifespan_max);
  const age = Math.max(0, data.age);
  const floored = computeFlooredLifespanMetrics(age, maxLife);
  const usedShare = maxLife > 0 ? age / maxLife : 0;
  const warn = maxLife > 0 && (usedShare >= LIFESPAN_WARN_SHARE || floored.remainingYears <= 10);
  const statRow = data.stats.find((s) => s.key === "lifespan_max" || s.key === "lifespan");
  return {
    warn,
    remainingYears: floored.remainingYears,
    remainingPct: floored.remainingPct,
    breakdown: statRow?.breakdown ?? null,
  };
}

/** Detects whether the displayed combat rating is provisional (`~` prefix). */
export function isProvisionalCombatRating(data: CharacterView): boolean {
  if (data.combat_rating === null || !Number.isFinite(data.combat_rating) || data.combat_rating <= 0) {
    return false;
  }
  if (typeof data.provisional === "boolean") return data.provisional;
  const provStat = findStatTotal(data, "combat_rating_provisional");
  if (provStat !== null) return provStat > 0;
  const ratedFights = findStatTotal(data, "rated_fights_count");
  if (ratedFights !== null) return ratedFights < 5;
  return false;
}

/**
 * Resolves v1's actual marital / companionship social status badge
 * (`Dao Companion of X`, `Vowed Widow`, `Vowed Celibate`, `Widowed`, `Solitary Dao-Seeker`)
 * mirroring `character_window.gd:3150-3185`. Accepts both Rust's `Option<String>` format
 * (`"dao_lu:<name>"`, `"widowed:<name>"`, `"vowed_celibate"`, `"vowed_widow"`, `"solitary"`)
 * and structured objects. Never duplicates sect rank.
 */
export function resolveSocialStatusBadge(
  data: CharacterView,
  lang: UiLang,
): SocialStatusBadgeInfo {
  const rawVal = data.social_status as string | SocialStatusDtoExt | null | undefined;
  let statusK = "";
  let spouseName = "";
  let lateSpouse = "";
  let explicitLabel = "";
  let explicitSummary = "";

  if (typeof rawVal === "string") {
    const trimmed = rawVal.trim();
    const colonIdx = trimmed.indexOf(":");
    const rawKind = (colonIdx >= 0 ? trimmed.slice(0, colonIdx) : trimmed).trim().toLowerCase();
    const rawArg = colonIdx >= 0 ? trimmed.slice(colonIdx + 1).trim() : "";
    if (rawKind === "dao_lu" || rawKind === "married" || rawKind === "spouse") {
      statusK = "married";
      spouseName = rawArg;
    } else if (rawKind === "widowed" || rawKind === "widowed_open") {
      statusK = "widowed_open";
      lateSpouse = rawArg;
    } else if (rawKind === "vowed_widow") {
      statusK = "vowed_widow";
      lateSpouse = rawArg;
    } else if (rawKind === "vowed_celibate") {
      statusK = "vowed_celibate";
    } else if (rawKind.length > 0) {
      statusK = rawKind;
    }
  } else if (rawVal !== null && rawVal !== undefined && typeof rawVal === "object") {
    statusK = (rawVal.status ?? "").trim().toLowerCase();
    spouseName = (rawVal.spouse_name ?? "").trim();
    lateSpouse = (rawVal.late_spouse_name ?? "").trim();
    explicitLabel = (rawVal.label ?? "").trim();
    explicitSummary = (rawVal.summary ?? "").trim();
  }

  if (statusK.length > 0) {
    const isMarried = statusK === "married" || statusK === "dao_lu";
    const isWidow = statusK === "vowed_widow" || statusK === "widowed_open" || statusK === "widowed";
    if (isWidow && lateSpouse.length === 0) {
      const deadTie = data.ties.find((t) => {
        const r = t.relation.toLowerCase();
        return t.alive === false && (r.includes("dao_lu") || r.includes("spouse"));
      });
      if (deadTie !== undefined) lateSpouse = deadTie.target_name.trim();
    }
    if (isMarried && spouseName.length === 0) {
      const livingTie = data.ties.find((t) => {
        const r = t.relation.toLowerCase();
        return (t.alive ?? true) && (r.includes("dao_lu") || r.includes("spouse"));
      });
      if (livingTie !== undefined) spouseName = livingTie.target_name.trim();
    }
    const defaultLabel = isMarried
      ? spouseName.length > 0
        ? trChar(lang, `Dao Companion of ${spouseName}`, `Đạo lữ của ${spouseName}`, `${spouseName}之道侣`)
        : trChar(lang, "Dao Companion", "Đạo lữ", "道侣")
      : statusK === "vowed_widow"
        ? trChar(lang, "Vowed Widow", "Thủ tiết đạo tâm", "守节寡居")
        : statusK === "vowed_celibate"
          ? trChar(lang, "Vowed Celibate", "Phát nguyện độc tu", "立誓清修")
          : isWidow
            ? trChar(lang, "Widowed", "Góa đạo lữ", "丧偶")
            : trChar(lang, "Solitary Dao-Seeker", "Độc hành cầu đạo", "孤修求道");
    const label = explicitLabel || defaultLabel;
    const summary =
      explicitSummary ||
      (isMarried
        ? trChar(lang, "Bound in Dao companionship.", "Đã kết duyên đạo lữ.", "已结道侣之缘。")
        : statusK === "vowed_widow"
          ? lateSpouse.length > 0
            ? trChar(lang, `Vowed fidelity to late Dao companion ${lateSpouse}.`, `Thủ tiết vì đạo lữ quá cố ${lateSpouse}.`, `守节于亡故道侣 ${lateSpouse}。`)
            : trChar(lang, "Vowed fidelity after losing their Dao companion.", "Thủ tiết sau khi mất đi đạo lữ.", "道侣陨落后立誓守节。")
          : statusK === "vowed_celibate"
            ? trChar(lang, "Sworn to walk the Dao without taking a companion.", "Phát nguyện độc tu, không kết đạo lữ.", "立誓清修，不结道侣。")
            : isWidow
              ? lateSpouse.length > 0
                ? trChar(lang, `Lost Dao companion ${lateSpouse}.`, `Đã mất đạo lữ ${lateSpouse}.`, `道侣 ${lateSpouse} 已故。`)
                : trChar(lang, "Lost their Dao companion.", "Đã mất đi đạo lữ.", "道侣已故。")
              : trChar(lang, "Unmarried cultivator walking the Dao alone.", "Tu sĩ chưa kết đạo lữ, độc hành cầu đạo.", "未结道侣，独行求道。"));
    return {
      id: `social-${statusK}`,
      status: statusK,
      label,
      detail: summary,
      fact: isWidow && lateSpouse.length > 0 ? lateSpouse : isMarried && spouseName.length > 0 ? spouseName : null,
      icon: isMarried ? "/assets/icons/symbols/sym_dao_lu.png" : "/assets/icons/ui/win_relationships.png",
      tone: isMarried ? "gilt" : "neutral",
    };
  }

  // Fallback strictly from companionship ties (`dao_lu` / `spouse`), never sect rank.
  const livingSpouse = data.ties.find((t) => {
    const r = t.relation.toLowerCase();
    return (t.alive ?? true) && (r.includes("dao_lu") || r.includes("spouse"));
  });
  if (livingSpouse !== undefined) {
    const label = trChar(
      lang,
      `Dao Companion of ${livingSpouse.target_name}`,
      `Đạo lữ của ${livingSpouse.target_name}`,
      `${livingSpouse.target_name}之道侣`,
    );
    return {
      id: "social-married",
      status: "married",
      label,
      detail: trChar(lang, "Bound in Dao companionship.", "Đã kết duyên đạo lữ.", "已结道侣之缘。"),
      fact: livingSpouse.target_name,
      icon: "/assets/icons/symbols/sym_dao_lu.png",
      tone: "gilt",
    };
  }

  const lateSpouseTie = data.ties.find((t) => {
    const r = t.relation.toLowerCase();
    return t.alive === false && (r.includes("dao_lu") || r.includes("spouse"));
  });
  if (lateSpouseTie !== undefined) {
    return {
      id: "social-widowed",
      status: "widowed_open",
      label: trChar(lang, "Widowed", "Góa đạo lữ", "丧偶"),
      detail: trChar(lang, "Lost their Dao companion.", "Đã mất đi đạo lữ.", "道侣已故。"),
      fact: lateSpouseTie.target_name,
      icon: "/assets/icons/ui/win_relationships.png",
      tone: "neutral",
    };
  }

  return {
    id: "social-solitary",
    status: "solitary",
    label: trChar(lang, "Solitary Dao-Seeker", "Độc hành cầu đạo", "孤修求道"),
    detail: trChar(
      lang,
      "Unmarried cultivator walking the Dao alone.",
      "Tu sĩ chưa kết đạo lữ, độc hành cầu đạo.",
      "未结道侣，独行求道。",
    ),
    fact: null,
    icon: "/assets/icons/ui/win_relationships.png",
    tone: "neutral",
  };
}
