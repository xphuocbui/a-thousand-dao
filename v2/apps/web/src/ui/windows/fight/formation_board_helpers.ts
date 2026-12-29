/**
 * Shared constants, SVG geometry helpers, and talisman metadata loader extracted from
 * `FormationBoard.tsx` (`RC508-P1-21`, `RC508-P3-14`).
 *
 * Strictly zero raw `#hex` literals, strictly typed.
 */

import type { CSSProperties } from "react";
import type { DiagramArtPoolDto, DiagramSlotDto, DiagramSummaryDto, TalismanItemDto } from "@ttd/bridge-types";
import { fold } from "../../../l10n/text_norm.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { getWindowL10n } from "../../components/window_runtime.js";
import { formatElementName } from "../dao_do/dao_card_format.js";
import { trFight } from "./fight_l10n.js";
import type { DiagramVisualCatalogEntry, RawDiagramNodeSpec } from "./formation_figures.js";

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

/** `hp_lt_50` differs from `hp_le_50` only at exactly half health, so the picker offers one "HP 50%" choice. */
const GUARD_TWINS: Readonly<Record<string, string>> = { hp_lt_50: "hp_le_50" };

/**
 * Guard modes offered in the picker: one choice per threshold. The art's saved `current` mode always stays listed
 * (in place of its twin), so opening the board never shows or sends a different guard than the saved one.
 */
export function guardModeChoices(current: string): readonly string[] {
  const kept: string[] = GUARD_MODES.filter((mode) => GUARD_TWINS[mode] === undefined);
  const saved = current.trim();
  if (saved.length === 0 || kept.includes(saved)) return kept;
  const twin = GUARD_TWINS[saved];
  return twin === undefined ? [...kept, saved] : kept.map((mode) => (mode === twin ? saved : mode));
}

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

/** Art picker label: `Gate Hammer (Earth, 6.0s)`, or `Iron Body (3.0s)` for an art with no element. */
export function formatArtOptionLabel(
  art: Pick<DiagramArtPoolDto, "name" | "element" | "cooldown_s">, lang: SupportedUiLocale,
): string {
  const element = art.element.trim();
  const facts = [
    ...(element.length === 0 || element.toLowerCase() === "none" ? [] : [formatElementName(element, lang)]),
    `${art.cooldown_s.toFixed(1)}s`,
  ];
  return `${art.name} (${facts.join(", ")})`;
}

/** Feed pill text: a feed shortens the target art's cooldown, so its scaled seconds read as `-0.8s`. */
export function formatFeedReduction(authoredSeconds: number, strength: number): string {
  return `-${(authoredSeconds * strength).toFixed(1)}s`;
}

const RULE_KEY_WORDS: Readonly<Record<string, readonly [string, string, string]>> = {
  damage_pct: ["damage", "sát thương", "伤害"],
  art_speed_pct: ["art speed", "tốc độ chiêu thức", "法术速度"],
  art_cost_pct: ["art cost", "tiêu hao linh lực", "法术消耗"],
};

/** What a gate reads, for when the l10n catalog has not loaded; a raw read slug never reaches the player. */
const GATE_READ_WORDS: Readonly<Record<string, readonly [string, string, string]>> = {
  hp_share: ["health", "khí huyết", "气血"],
  hp_missing_share: ["health lost", "khí huyết đã mất", "已损气血"],
  qi_share: ["spiritual power", "linh lực", "灵力"],
  curses: ["curses", "chú ấn", "咒印"],
  distinct_statuses: ["statuses", "trạng thái", "状态"],
  body_shield_share: ["body shield", "hộ thể thuẫn", "护体盾"],
  since_hit: ["seconds since you were hit", "giây kể từ lúc trúng đòn", "受击后秒数"],
  buff_elements: ["elemental buffs", "lợi ích ngũ hành", "五行增益"],
  time: ["the fight's time", "thời gian giao đấu", "战斗时间"],
};

/** Every art tag a node rule in `crafting_diagrams.json` names, as `ui.formation.rule.tag.*` in the catalogs. */
const RULE_TAG_WORDS: Readonly<Record<string, readonly [string, string, string]>> = {
  bell: ["bell", "chuông", "钟"],
  body: ["body", "luyện thể", "炼体"],
  bulwark: ["bulwark", "kiên thủ", "坚盾"],
  chaos: ["chaos", "hỗn độn", "混沌"],
  cold: ["cold", "hàn băng", "寒冰"],
  control: ["control", "khống chế", "控制"],
  curse: ["curse", "chú ấn", "咒印"],
  earth: ["earth", "thổ", "土"],
  fire: ["fire", "hỏa", "火"],
  heal: ["heal", "trị liệu", "治疗"],
  heavy: ["heavy", "trọng kích", "重击"],
  lightning: ["lightning", "lôi", "雷"],
  metal: ["metal", "kim", "金"],
  poison: ["poison", "độc", "毒"],
  quick: ["quick", "tốc kích", "迅捷"],
  seal: ["seal", "ấn pháp", "印法"],
  song: ["song", "âm luật", "音律"],
  spear: ["spear", "thương", "枪"],
  summon: ["summon", "triệu hoán", "召唤"],
  sword: ["sword", "kiếm", "剑"],
  ward: ["ward", "hộ thuẫn", "护盾"],
  water: ["water", "thủy", "水"],
  wind: ["wind", "phong", "风"],
  wood: ["wood", "mộc", "木"],
};

/** Catalog text when the catalog speaks `locale`, else the inline words, so a rule never mixes two languages. */
function ruleText(
  key: string, locale: SupportedUiLocale, words: readonly [string, string, string], vars: Readonly<Record<string, string>> = {},
): string {
  const store = getWindowL10n();
  const exact = store.activeLocale() === locale ? store.tExact(key, "", vars) : null;
  if (exact !== null && exact.length > 0) return exact;
  return trFight(locale, ...words).replace(/\{(\w+)\}/g, (raw, name: string) => vars[name] ?? raw);
}

function ruleTagLabel(tag: string, locale: SupportedUiLocale): string {
  return ruleText(`ui.formation.rule.tag.${tag}`, locale, RULE_TAG_WORDS[tag] ?? [tag, tag, tag]);
}

function describeGate(cond: { readonly read?: string; readonly op?: string; readonly value?: number }, locale: SupportedUiLocale): string {
  const read = cond.read ?? "";
  const value = cond.value ?? 0;
  const what = read.split(".")[1] ?? read;
  if (read.startsWith("cycle.")) {
    return ruleText("ui.formation.rule.gate_cycle", locale,
      ["fires only on pulse {pulse} of every {period}", "chỉ phát động ở nhịp {pulse} mỗi {period} lượt", "仅在每 {period} 次中的第 {pulse} 次发动"], { pulse: String(value), period: what });
  }
  const shown = what.endsWith("_share")
    ? `${Math.round(value * 100)}%`
    : what === "time" ? ruleText("ui.formation.rule.seconds", locale, ["{num}s", "{num} giây", "{num} 秒"], { num: String(value) }) : String(value);
  const words: readonly [string, string, string] = GATE_READ_WORDS[what] ?? ["the reading", "chỉ số", "读数"];
  const vars = { metric: ruleText(`ui.formation.rule.read.${what}`, locale, words), op: cond.op ?? "", value: shown };
  if (read.startsWith("own.")) {
    return ruleText("ui.formation.rule.gate_own", locale, ["holds until your {metric} {op} {value}", "chỉ phát động khi {metric} của bạn {op} {value}", "自身{metric} {op} {value} 时方可发动"], vars);
  }
  if (read.startsWith("foe.")) {
    return ruleText("ui.formation.rule.gate_foe", locale, ["holds until the foe's {metric} {op} {value}", "chỉ phát động khi {metric} của địch {op} {value}", "敌方{metric} {op} {value} 时方可发动"], vars);
  }
  return ruleText("ui.formation.rule.gate", locale, ["holds until {metric} {op} {value}", "chỉ phát động khi {metric} {op} {value}", "{metric} {op} {value} 时方可发动"], vars);
}

/**
 * Words for one node's rule as v1 `Diagrams.rule_words`: diagram strength scales benefits and never a drawback
 * (`design/gdd/formations.md` rule 7). Every word is in `locale`. Returns `""` for a node without a rule.
 */
export function describeNodeRule(node: RawDiagramNodeSpec | undefined, strength: number, locale: SupportedUiLocale = "en"): string {
  const rule = node?.rule;
  if (rule === undefined) return "";
  if (rule.type === "gate") return rule.cond === undefined ? "" : describeGate(rule.cond, locale);
  if (rule.key === undefined || rule.value === undefined) return "";
  const pct = Math.round(node?.polarity === "-" ? rule.value : rule.value * strength);
  const words: readonly [string, string, string] = RULE_KEY_WORDS[rule.key] ?? [rule.key, rule.key, rule.key];
  const vars = {
    val: `${pct >= 0 ? "+" : ""}${pct}%`,
    stat: ruleText(`ui.formation.rule.key.${rule.key}`, locale, words),
  };
  if (rule.type === "adj_mod") {
    return ruleText("ui.formation.rule.adj_mod", locale, ["{val} {stat} beside {tag} arts", "{val} {stat} khi kề chiêu {tag}", "邻接{tag}法术时 {val} {stat}"], { ...vars, tag: ruleTagLabel(rule.tag ?? "", locale) });
  }
  const scope = rule.scope ?? [];
  return scope.length === 0
    ? ruleText("ui.formation.rule.mod", locale, ["{val} {stat}", "{val} {stat}", "{val} {stat}"], vars)
    : ruleText("ui.formation.rule.mod_scoped", locale, ["{val} {stat} ({tags} arts)", "{val} {stat} (chiêu {tags})", "{val} {stat}（{tags}法术）"], { ...vars, tags: scope.map((tag) => ruleTagLabel(tag, locale)).join(", ") });
}

/**
 * Filters the diagram list by name (English or Vietnamese, accents optional), idea, or grade (`g2`), and
 * optionally to the diagrams the character knows. Every typed word must match; host order is kept.
 */
export function filterDiagrams(
  diagrams: readonly DiagramSummaryDto[],
  catalog: ReadonlyMap<string, DiagramVisualCatalogEntry>,
  query: string,
  knownOnly: boolean,
): readonly DiagramSummaryDto[] {
  const words = fold(query).split(/\s+/).filter((w) => w.length > 0);
  return diagrams.filter((diag) => {
    if (knownOnly && !diag.unlocked) return false;
    if (words.length === 0) return true;
    const entry = catalog.get(diag.id);
    const hay = fold([diag.name, entry?.name_vi ?? "", entry?.idea ?? "", `g${diag.grade}`].join(" "));
    return words.every((w) => hay.includes(w));
  });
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

/** Centre distance two `34x16` feed pills need on at least one axis: the pill plus a `2px` gutter. */
const PILL_GAP_X = 36;
const PILL_GAP_Y = 18;

/**
 * Centres of the feed timing pills, keyed `from-to`. A pill sits just above the middle of its feed, or beside its own
 * curve when the two nodes feed each other, and slides off an empty end so it never covers that node's `!` warning.
 * Pills that would still overlap are pushed apart, inside the board.
 */
export function layoutFeedPills(
  slots: readonly Pick<DiagramSlotDto, "slot_index" | "feeds_to">[],
  nodeCoords: ReadonlyMap<number, { readonly x: number; readonly y: number }>,
  emptyOpen: ReadonlySet<number>,
): readonly { readonly key: string; readonly x: number; readonly y: number }[] {
  const feedsOf = new Map(slots.map((s) => [s.slot_index, s.feeds_to]));
  const pills: { readonly key: string; x: number; y: number }[] = [];
  for (const slot of slots) {
    for (const to of slot.feeds_to) {
      const p0 = nodeCoords.get(slot.slot_index);
      const p1 = nodeCoords.get(to);
      const back = feedsOf.get(to);
      if (p0 === undefined || p1 === undefined || back === undefined) continue;
      const dx = p1.x - p0.x;
      const dy = p1.y - p0.y;
      const slide = (emptyOpen.has(slot.slot_index) ? 1 : 0) - (emptyOpen.has(to) ? 1 : 0);
      const key = `${slot.slot_index}-${to}`;
      if (!back.includes(slot.slot_index)) {
        const at = 0.5 + slide * 0.12;
        pills.push({ key, x: p0.x + dx * at, y: p0.y + dy * at - 10 });
        continue;
      }
      // Mutual: a point on this direction's own curve (`buildFeedArrowPath`), 12px further out. It is short of the
      // middle, so the two directions land on opposite sides and opposite halves of the pair.
      const len = Math.max(1, Math.hypot(dx, dy));
      const t = 0.36 + slide * 0.06;
      const bow = 2 * (1 - t) * t * 24 + 12;
      pills.push({ key, x: p0.x + dx * t - (dy / len) * bow, y: p0.y + dy * t + (dx / len) * bow });
    }
  }
  for (let pass = 0; pass < 6; pass += 1) {
    for (const [i, a] of pills.entries()) {
      for (const b of pills.slice(i + 1)) {
        const ox = PILL_GAP_X - Math.abs(b.x - a.x);
        const oy = PILL_GAP_Y - Math.abs(b.y - a.y);
        if (ox <= 0 || oy <= 0) continue;
        const axis = oy <= ox ? "y" : "x";
        const push = (Math.min(ox, oy) * 0.5 + 0.5) * (b[axis] >= a[axis] ? 1 : -1);
        a[axis] -= push;
        b[axis] += push;
        for (const pill of [a, b]) {
          pill.x = Math.min(500, Math.max(20, pill.x));
          pill.y = Math.min(356, Math.max(14, pill.y));
        }
      }
    }
  }
  return pills;
}
