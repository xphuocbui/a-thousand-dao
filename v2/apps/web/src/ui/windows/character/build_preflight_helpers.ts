/**
 * Pure helper utilities shared by `build_preflight_mapper.ts`: element localization,
 * stance clash wording, C¹ Breakthrough Soft-Knee telemetry, and E7 stat-override parser.
 *
 * Strictly zero JSX, zero raw `#hex`/`rgb`/`hsl`, zero `as any`.
 */

import type { BuildPreflightDto } from "@ttd/bridge-types";
import type {
  BreakthroughSoftKneeData,
  PreflightBadgeItem,
  PreflightIconKind,
  PreflightStatOverrideEntry,
  PreflightTone,
} from "../../components/BuildPreflightStrip.js";
import type { UiLang } from "../../components/index.js";
import { humanizeSlug, uiText } from "../../components/index.js";

export type PreflightSeverity = "error" | "warn" | "info" | "ok";

export function severityToTone(severity: PreflightSeverity): PreflightTone {
  return severity === "info" ? "neutral" : severity;
}

const ELEM_LABELS: Readonly<Record<string, readonly [string, string, string]>> = {
  kim: ["Metal", "Kim", "金"],
  metal: ["Metal", "Kim", "金"],
  moc: ["Wood", "Mộc", "木"],
  wood: ["Wood", "Mộc", "木"],
  thuy: ["Water", "Thủy", "水"],
  water: ["Water", "Thủy", "水"],
  hoa: ["Fire", "Hỏa", "火"],
  fire: ["Fire", "Hỏa", "火"],
  tho: ["Earth", "Thổ", "土"],
  earth: ["Earth", "Thổ", "土"],
  loi: ["Thunder", "Lôi", "雷"],
  thunder: ["Thunder", "Lôi", "雷"],
  bang: ["Ice", "Băng", "冰"],
  ice: ["Ice", "Băng", "冰"],
  phong: ["Wind", "Phong", "风"],
  wind: ["Wind", "Phong", "风"],
  quang: ["Light", "Quang", "光"],
  light: ["Light", "Quang", "光"],
  am: ["Dark", "Ám", "暗"],
  dark: ["Dark", "Ám", "暗"],
  huyet: ["Blood", "Huyết", "血"],
  blood: ["Blood", "Huyết", "血"],
  hu_khong: ["Void", "Hư Không", "虚空"],
  void: ["Void", "Hư Không", "虚空"],
  hon_don: ["Chaos", "Hỗn Độn", "混沌"],
  chaos: ["Chaos", "Hỗn Độn", "混沌"],
};

export function localizePreflightElem(elemKey: string, fallbackElem: string, lang: UiLang): string {
  const entry =
    ELEM_LABELS[elemKey.trim().toLowerCase()] ?? ELEM_LABELS[fallbackElem.trim().toLowerCase()];
  if (entry !== undefined) return uiText(lang, entry[0], entry[1], entry[2]);
  return humanizeSlug(fallbackElem || elemKey);
}

export function localizeClashReason(reason: string, group: string, lang: UiLang): string {
  switch (reason) {
    case "same_group":
      return uiText(
        lang,
        group.length > 0 ? `Shared stance group (${humanizeSlug(group)})` : "Shared stance group",
        group.length > 0 ? `Trùng nhóm thế (${humanizeSlug(group)})` : "Trùng nhóm thế",
        group.length > 0 ? `同属身法组（${humanizeSlug(group)}）` : "同属身法组",
      );
    case "stance_cap":
      return uiText(lang, "Exceeds 2 active stances cap", "Vượt quá giới hạn 2 thế cùng lúc", "超出同时生效 2 个身法的上限");
    default:
      return uiText(lang, "Stances cannot coexist", "Hai thế không thể đồng tồn", "两门身法无法共存");
  }
}

export function makePreflightBadge(
  id: string,
  severity: PreflightSeverity,
  icon: PreflightIconKind,
  label: string,
  detail?: string,
  targetKind?: string,
  targetSection?: string,
  strikethrough?: boolean,
): PreflightBadgeItem {
  return {
    id,
    label,
    ...(detail !== undefined ? { detail } : {}),
    tone: severityToTone(severity),
    icon,
    ...(strikethrough === true ? { strikethrough: true } : {}),
    ...(targetKind !== undefined ? { targetKind } : {}),
    ...(targetSection !== undefined ? { targetSection } : {}),
  };
}

export function pushPreflightOverflowBadge(
  items: PreflightBadgeItem[],
  groupId: string,
  hiddenCount: number,
  sampleNames: readonly string[],
  lang: UiLang,
  targetKind?: string,
  targetSection?: string,
): void {
  if (hiddenCount <= 0) return;
  const preview = sampleNames.filter((n) => n.trim().length > 0).slice(0, 3).join(", ");
  items.push(
    makePreflightBadge(
      `${groupId}-overflow`,
      "info",
      "warn",
      uiText(lang, `+${hiddenCount} more`, `+${hiddenCount} nữa`, `+${hiddenCount} 项更多`),
      preview.length > 0 ? preview : undefined,
      targetKind,
      targetSection,
    ),
  );
}

export function resolveScopedTarget(sourceId: string): {
  readonly targetKind: string;
  readonly targetSection?: string;
} {
  if (sourceId.startsWith("tree:")) return { targetKind: "dao_do" };
  if (/^i\d+$/i.test(sourceId)) return { targetKind: "inventory" };
  return { targetKind: "fight", targetSection: "formation" };
}

/**
 * Computes exact v1 Breakthrough Extras C¹ Soft-Knee telemetry (`6.0 pp` 1:1 -> logarithmic
 * above `6.0 pp`, and uncapped `>10.0 pp` failed-breakthrough backlash mitigation).
 */
export function computeBreakthroughSoftKnee(
  rawExtrasPp: number,
  softKneePp = 6.0,
  ceilingPp = 10.0,
): BreakthroughSoftKneeData {
  const raw = Math.max(0, Number.isFinite(rawExtrasPp) ? rawExtrasPp : 0);
  const knee = Math.max(0.1, softKneePp);
  const ceil = Math.max(knee, ceilingPp);
  const span = Math.max(1.0, ceil - knee);
  const eff = raw <= knee ? raw : knee + span * Math.log(1 + (raw - knee) / span);
  const overflow = Math.max(0, raw - ceil);
  const mitFrac = overflow > 0 ? overflow / (overflow + 20.0) : 0;
  return {
    rawExtrasPp: raw,
    effectiveExtrasPp: eff,
    softKneePp: knee,
    ceilingPp: ceil,
    overflowPp: overflow,
    backlashMitigationFrac: mitFrac,
  };
}

const STAT_OVERRIDE_LABEL_MAP: Readonly<Record<string, string>> = {
  block: "block",
  "block rating": "block",
  block_rating: "block",
  crit: "crit",
  "crit chance": "crit",
  crit_chance: "crit",
  ward: "ward_pts",
  "ward strength": "ward_pts",
  ward_strength: "ward_pts",
  evade: "evade",
  dodge: "evade",
  "body shield": "body_shield",
  body_shield: "body_shield",
  "healing taken": "hregen",
  healing_taken: "hregen",
};

/** Parses E7 `stat_override_summaries` lines into a lookup keyed by canonical combat stat key. */
export function extractStatOverridesFromPreflight(
  preflight: BuildPreflightDto | null | undefined,
): ReadonlyMap<string, PreflightStatOverrideEntry> {
  const out = new Map<string, PreflightStatOverrideEntry>();
  if (preflight == null) return out;
  const re = /^([^:]+):\s*([^\s(]+)\s*(?:->|→)\s*([^\s(]+)(?:\s*\(([^)]+)\))?/;
  for (const raw of preflight.stat_override_summaries) {
    const m = re.exec(raw.trim());
    if (m === null) continue;
    const rawStat = (m[1] ?? "").trim().toLowerCase();
    const before = (m[2] ?? "").trim();
    const after = (m[3] ?? "").trim();
    const sourceName = (m[4] ?? "Keystone").trim();
    const mappedKey = STAT_OVERRIDE_LABEL_MAP[rawStat] ?? rawStat.replace(/\s+/g, "_");
    const isZero = after === "0" || after === "0%" || after === "0.0";
    out.set(mappedKey, {
      statKey: mappedKey,
      before,
      after,
      sourceName,
      severity: isZero ? "error" : "warn",
    });
  }
  return out;
}
