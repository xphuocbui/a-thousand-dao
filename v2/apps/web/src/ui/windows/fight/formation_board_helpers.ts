/**
 * Shared constants, SVG geometry helpers, and talisman metadata loader extracted from
 * `FormationBoard.tsx` (`RC508-P1-21`, `RC508-P3-14`).
 *
 * Strictly zero raw `#hex` literals, strictly typed.
 */

import type { CSSProperties } from "react";
import type { TalismanItemDto } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { trFight } from "./fight_l10n.js";

export const PRESETS = ["default", "foreseen", "ambush"] as const;
/** Canonical lay modes accepted by Rust `actions/observer.rs:set_diagram_lay` (`RC608-P2-23`). */
export const LAY_MODES = ["auto", "always", "foreseen", "ambush", "manual", "off"] as const;
export const CONDITIONS = ["", "hp_le_50", "hp_le_30", "qi_ge_25", "qi_ge_40", "foe_hp_le_35", "cleanse_any", "after_6s"] as const;
/** All 13 canonical guard modes accepted by Rust `actions/observer.rs:VALID_GUARD_MODES` (`RC608-P2-23`). */
export const GUARD_MODES = [
  "auto",
  "always",
  "hp_le_50",
  "hp_le_30",
  "hp_lt_50",
  "hp_lt_25",
  "qi_ge_25",
  "qi_ge_40",
  "qi_ge_65",
  "foe_hp_le_35",
  "cleanse_any",
  "after_6s",
  "manual",
] as const;

export const BOARD_LAYOUT: CSSProperties = {
  position: "absolute", inset: 0, display: "grid", gridTemplateColumns: "280px 1fr 300px",
  gap: 10, padding: 12, backgroundColor: "var(--ttd-rosewood)", overflow: "hidden", pointerEvents: "auto",
};
export const COL_STYLE: CSSProperties = {
  backgroundColor: "var(--ttd-recess)", border: "1px solid var(--ttd-brass)",
  borderRadius: 4, display: "flex", flexDirection: "column", overflow: "hidden",
};
export const HEAD_STYLE: CSSProperties = {
  padding: "6px 10px", borderBottom: "1px solid var(--ttd-gilt)", backgroundColor: "var(--ttd-rosewood-elevated)",
  display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6,
};

let talismanUseMapPromise: Promise<ReadonlyMap<string, string>> | null = null;

/** Loads template `id -> use` from `/assets/data/crafting_talismans.json` with retry on failure. */
export function loadTalismanUseMap(): Promise<ReadonlyMap<string, string>> {
  if (talismanUseMapPromise !== null) return talismanUseMapPromise;
  talismanUseMapPromise = fetch("/assets/data/crafting_talismans.json")
    .then(async (res) => {
      if (!res.ok) {
        talismanUseMapPromise = null;
        return new Map<string, string>();
      }
      const json = (await res.json()) as { talismans?: unknown };
      const map = new Map<string, string>();
      if (Array.isArray(json.talismans)) {
        for (const row of json.talismans) {
          if (typeof row !== "object" || row === null) continue;
          const rec = row as { id?: unknown; name?: unknown; name_en?: unknown; use?: unknown; use_kind?: unknown };
          if (typeof rec.id !== "string") continue;
          const useVal = typeof rec.use === "string" ? rec.use : typeof rec.use_kind === "string" ? rec.use_kind : "";
          if (useVal.length === 0) continue;
          map.set(rec.id.toLowerCase(), useVal);
          if (typeof rec.name === "string" && rec.name.trim().length > 0) map.set(rec.name.trim().toLowerCase(), useVal);
          if (typeof rec.name_en === "string" && rec.name_en.trim().length > 0) map.set(rec.name_en.trim().toLowerCase(), useVal);
        }
      }
      return map;
    })
    .catch(() => {
      talismanUseMapPromise = null;
      return new Map<string, string>();
    });
  return talismanUseMapPromise;
}

/** Resolves a talisman's `use_kind` preferring DTO field, falling back to `crafting_talismans.json`. */
export function resolveTalismanUseKind(
  tal: Pick<TalismanItemDto, "item_id" | "name" | "template_id" | "use_kind">,
  useMap: ReadonlyMap<string, string>,
): string {
  if (typeof tal.use_kind === "string" && tal.use_kind.trim().length > 0) return tal.use_kind.trim();
  const tplKey = (tal.template_id ?? "").trim().toLowerCase();
  if (tplKey.length > 0) {
    const byTpl = useMap.get(tplKey);
    if (byTpl !== undefined) return byTpl;
  }
  const byId = useMap.get(tal.item_id.trim().toLowerCase());
  if (byId !== undefined) return byId;
  const byName = useMap.get(tal.name.trim().toLowerCase());
  if (byName !== undefined) return byName;
  return "";
}

/**
 * Filters owned talismans strictly to a Fight Prep slot (`"prep_offense"` or `"prep_defense"`),
 * matching Rust `actions/observer_diagrams.rs:validate_prep_talisman` (never accepts empty `use_kind`).
 */
export function filterPrepTalismans<
  T extends Pick<
    TalismanItemDto,
    "item_id" | "name" | "template_id" | "use_kind" | "charges" | "is_phu_bao" | "reserved" | "consigned"
  > & { readonly tier?: number },
>(
  talismans: readonly T[],
  useMap: ReadonlyMap<string, string>,
  slot: "prep_offense" | "prep_defense",
  playerRealmIndex?: number | null,
): readonly T[] {
  const maxTier =
    typeof playerRealmIndex === "number" && Number.isFinite(playerRealmIndex)
      ? Math.trunc(playerRealmIndex)
      : null;
  return talismans.filter(
    (t) =>
      t.charges > 0 &&
      !t.is_phu_bao &&
      !t.reserved &&
      !t.consigned &&
      (maxTier === null || typeof t.tier !== "number" || t.tier <= maxTier) &&
      resolveTalismanUseKind(t, useMap).trim().toLowerCase() === slot,
  );
}

/** Localized human-readable label for a Formation preset slot (`W21-06-10`). */
export function formatPresetLabel(preset: string, lang: SupportedUiLocale): string {
  switch (preset.trim().toLowerCase()) {
    case "default": return trFight(lang, "Default", "Mặc định", "默认");
    case "foreseen": return trFight(lang, "Foreseen", "Đã liệu trước", "预见");
    case "ambush": return trFight(lang, "Ambush", "Phục kích", "伏击");
    default: return preset;
  }
}

/** Localized human-readable label for a Formation lay mode (`W21-06-10`). */
export function formatLayModeLabel(mode: string, lang: SupportedUiLocale): string {
  switch (mode.trim().toLowerCase()) {
    case "auto": return trFight(lang, "Auto", "Tự động", "自动");
    case "always": return trFight(lang, "Always", "Luôn bố trận", "始终布阵");
    case "foreseen": return trFight(lang, "Foreseen", "Khi liệu trước", "预见时");
    case "ambush": return trFight(lang, "Ambush", "Khi phục kích", "伏击时");
    case "manual": return trFight(lang, "Manual", "Thủ công", "手动");
    case "off": return trFight(lang, "Off", "Tắt", "关闭");
    default: return mode;
  }
}

/** Localized human-readable label for a Formation slot condition trigger (`W21-06-10`). */
export function formatConditionLabel(cond: string, lang: SupportedUiLocale): string {
  switch (cond.trim().toLowerCase()) {
    case "": return trFight(lang, "Always (open)", "Luôn thi triển", "常开（无条件）");
    case "hp_le_50": return trFight(lang, "HP ≤ 50%", "Khí huyết ≤ 50%", "气血 ≤ 50%");
    case "hp_le_30": return trFight(lang, "HP ≤ 30%", "Khí huyết ≤ 30%", "气血 ≤ 30%");
    case "hp_lt_50": return trFight(lang, "HP < 50%", "Khí huyết < 50%", "气血 < 50%");
    case "hp_lt_25": return trFight(lang, "HP < 25%", "Khí huyết < 25%", "气血 < 25%");
    case "qi_ge_25": return trFight(lang, "Qi ≥ 25%", "Linh lực ≥ 25%", "灵力 ≥ 25%");
    case "qi_ge_40": return trFight(lang, "Qi ≥ 40%", "Linh lực ≥ 40%", "灵力 ≥ 40%");
    case "qi_ge_65": return trFight(lang, "Qi ≥ 65%", "Linh lực ≥ 65%", "灵力 ≥ 65%");
    case "foe_hp_le_35": return trFight(lang, "Foe HP ≤ 35%", "Địch ≤ 35% huyết", "敌气血 ≤ 35%");
    case "cleanse_any": return trFight(lang, "When debuffed", "Khi dính bất lợi", "受负面状态时");
    case "after_6s": return trFight(lang, "After 6 s", "Sau 6 giây", "开战 6 秒后");
    default: return cond;
  }
}

/** Localized human-readable label for an Art guard mode (`W21-06-10`). */
export function formatGuardModeLabel(guard: string, lang: SupportedUiLocale): string {
  const norm = guard.trim().toLowerCase();
  if (norm === "auto") return trFight(lang, "Auto", "Tự động", "自动");
  if (norm === "always") return trFight(lang, "Always", "Luôn dùng", "始终施放");
  if (norm === "manual") return trFight(lang, "Manual", "Thủ công", "手动");
  return formatConditionLabel(norm, lang);
}

export function polarityGlyph(pol: string): string {
  if (pol === "plus") return "+";
  if (pol === "minus") return "−";
  return "?";
}

export function polarityColor(pol: string): string {
  if (pol === "plus") return "var(--ttd-jade)";
  if (pol === "minus") return "var(--ttd-cinnabar-light)";
  return "var(--ttd-player-wood)";
}

export function slotCoord(index: number, total: number): { readonly x: number; readonly y: number } {
  const n = Math.max(total, 1);
  if (n === 1) return { x: 260, y: 185 };
  const ang = -Math.PI * 0.5 + (index / n) * Math.PI * 2;
  const rx = Math.min(185, 110 + n * 12);
  const ry = Math.min(130, 82 + n * 8);
  return { x: 260 + Math.cos(ang) * rx, y: 185 + Math.sin(ang) * ry };
}

/**
 * Builds a quadratic Bezier path for a directional `feed` arrow.
 * When `isMutual` is true, offsets the curve perpendicularly so both directions stay clearly legible.
 */
export function buildFeedArrowPath(
  p0: { readonly x: number; readonly y: number },
  p1: { readonly x: number; readonly y: number },
  isMutual: boolean,
): string {
  if (isMutual) {
    const dx = p1.x - p0.x;
    const dy = p1.y - p0.y;
    const len = Math.max(1, Math.hypot(dx, dy));
    const nx = -dy / len;
    const ny = dx / len;
    const mx = (p0.x + p1.x) * 0.5 + nx * 24;
    const my = (p0.y + p1.y) * 0.5 + ny * 24;
    return `M ${p0.x} ${p0.y} Q ${mx} ${my} ${p1.x} ${p1.y}`;
  }
  const mx = (p0.x + p1.x) * 0.5 + (260 - (p0.x + p1.x) * 0.5) * 0.25;
  const my = (p0.y + p1.y) * 0.5 + (185 - (p0.y + p1.y) * 0.5) * 0.25;
  return `M ${p0.x} ${p0.y} Q ${mx} ${my} ${p1.x} ${p1.y}`;
}
