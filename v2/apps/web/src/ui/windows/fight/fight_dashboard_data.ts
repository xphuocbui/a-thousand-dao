/**
 * Pure zero-React / zero-Three data derivations for Fight Arena HUD, bottom dual trays,
 * mini Formation previews, and the centered Autopsy Verdict Card (`W21-06-03`, `W21-06-04`, `W21-06-06`).
 *
 * Every icon URL maps strictly to verified real assets under `/assets/icons/` or `/assets/ui/`.
 */

import type { FightPlaybackView } from "@ttd/bridge-types";
import {
  CombatRowTracker,
  isCritRow,
  isRefusedDeathRow,
  postMitigationDamage,
} from "../../../audio/combat_row_state.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { resolveItemIcon } from "../../components/index.js";
import { ART_ICON_SET } from "./art_icon_set.js";
import {
  buildMiniFormationPreview,
  type MiniFormationNode,
  type MiniFormationPreview,
} from "./fight_formation_data.js";
import { localizedRealmLabel, trFight } from "./fight_l10n.js";
import {
  buildVerdictSummary,
  resolveChannelSymbolId,
  resolveIncomingChannel,
  type VerdictSummary,
} from "./fight_verdict_data.js";

export {
  buildMiniFormationPreview,
  buildVerdictSummary,
  resolveChannelSymbolId,
  resolveIncomingChannel,
  type MiniFormationNode,
  type MiniFormationPreview,
  type VerdictSummary,
};

export const COMBAT_JIAN_ICON = "/assets/icons/ui/badge_combat_jian.png";
export const SEAL_VERMILION_URL = "/assets/ui/ornaments/seal_vermilion.png";
export const SEAL_JADE_URL = "/assets/ui/ornaments/seal_jade.png";
export const KEYFRET_STRIP_URL = "/assets/ui/topbar/topbar_strip.png";
export const WATERMARK_BAGUA_URL = "/assets/ui/ornaments/watermark_bagua.png";
export const CORNER_FLOURISH_URL = "/assets/ui/ornaments/corner_flourish_brass.png";
export const FILIGREE_DIVIDER_URL = "/assets/ui/ornaments/divider_brass_filigree.png";
export const CREST_SOCKET_URL = "/assets/ui/ornaments/crest_socket_realm.png";
export const ICON_STATUS_SHIELD = "/assets/icons/ui/status_shield.png";
export const ICON_WIN_INVENTORY = "/assets/icons/ui/win_inventory.png";
export const ICON_BADGE_STAR_DAO = "/assets/icons/ui/badge_star_dao.png";
export const ICON_STATUS_WARN = "/assets/icons/ui/status_warn.png";
export const ICON_TP_KHI_VAN = "/assets/icons/ui/tp_khi_van.png";
export const SYM_FORMATION_ICON = "/assets/icons/symbols/sym_formation.png";
export const SYM_ATK_ICON = "/assets/icons/symbols/sym_atk.png";
export const SYM_DEF_ICON = "/assets/icons/symbols/sym_def.png";
export const SYM_DODGE_ICON = "/assets/icons/symbols/sym_dodge.png";
export const SYM_CRIT_ICON = "/assets/icons/symbols/sym_crit.png";
export const SYM_WARD_ICON = "/assets/icons/symbols/sym_ward.png";
export const WARD_DEFAULT_ICON = "/assets/icons/wards/ward_default.png";

const REALM_ICON_SLUGS = ["realm_luyen_khi", "realm_truc_co", "realm_ket_dan", "realm_nguyen_anh", "realm_hoa_than"] as const;

const ELEMENT_SYMBOL_MAP: Readonly<Record<string, string>> = {
  metal: "elem_kim", kim: "elem_kim", wood: "elem_moc", moc: "elem_moc",
  water: "elem_thuy", thuy: "elem_thuy", fire: "elem_hoa", hoa: "elem_hoa",
  earth: "elem_tho", tho: "elem_tho", ice: "elem_bang", bang: "elem_bang",
  thunder: "elem_loi", lightning: "elem_loi", loi: "elem_loi",
  wind: "elem_phong", phong: "elem_phong", light: "elem_quang", quang: "elem_quang",
  dark: "elem_am", am: "elem_am", chaos: "elem_hon_don", hon_don: "elem_hon_don",
  blood: "elem_huyet", huyet: "elem_huyet", void: "elem_hu_khong", hu_khong: "elem_hu_khong",
  phys: "dmg_physical", physical: "dmg_physical", untyped: "dmg_physical",
  soul: "dmg_soul", elem: "dmg_force", phu_bao: "dmg_force", trigger: "dmg_force",
};

const STATUS_ELEMENT_SUFFIX: Readonly<Record<string, string>> = {
  metal: "metal", kim: "metal", wood: "wood", moc: "wood", water: "water", thuy: "water",
  fire: "fire", hoa: "fire", earth: "earth", tho: "earth", ice: "ice", bang: "ice",
  thunder: "thunder", lightning: "thunder", loi: "thunder", wind: "wind", phong: "wind",
  dark: "dark", am: "dark",
};

const DEBUFF_HINTS = [
  "bleed", "burn", "poison", "frost", "seal", "silence", "stun", "slow", "sunder",
  "expose", "wither", "disrupt", "rot", "stagnat", "curse", "heavy", "leak", "debuff", "wound", "slack",
];

/** Resolves a verified element/damage symbol PNG path. */
export function elementIconUrl(element: string): string {
  const key = element.trim().toLowerCase();
  const slug = ELEMENT_SYMBOL_MAP[key] ?? "dmg_physical";
  return `/assets/icons/symbols/${slug}.png`;
}

/** Resolves a verified realm symbol PNG path (`0..4`). */
export function realmIconUrl(realmIndex: number): string {
  const idx = Math.min(REALM_ICON_SLUGS.length - 1, Math.max(0, Math.round(realmIndex)));
  return `/assets/icons/symbols/${REALM_ICON_SLUGS[idx] ?? "realm_luyen_khi"}.png`;
}

/** Friendly localized realm label for tooltips/titles. */
export function realmLabel(realmIndex: number, lang: SupportedUiLocale = "en"): string {
  return localizedRealmLabel(realmIndex, lang);
}

/** Resolves a disk-verified combat art icon PNG path, falling back cleanly before any HTTP 404. */
export function artIconUrl(artId: string | null | undefined): string {
  if (!artId || artId.trim().length === 0) {
    return SYM_FORMATION_ICON;
  }
  const snake = artId
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
  if (snake.length === 0) {
    return SYM_FORMATION_ICON;
  }
  const fileName = `art_${snake}.png`;
  return ART_ICON_SET.has(fileName) ? `/assets/icons/arts/${fileName}` : SYM_FORMATION_ICON;
}

/** Returns true when `artId` matches a bespoke `assets/icons/arts/art_*.png` file on disk. */
export function hasArtIcon(artId: string | null | undefined): boolean {
  if (!artId || artId.trim().length === 0) return false;
  const snake = artId
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "_")
    .replace(/^_+|_+$/g, "");
  return snake.length > 0 && ART_ICON_SET.has(`art_${snake}.png`);
}

/** Formats slug/id names into clean title case while preserving localized Unicode/Vietnamese text. */
export function prettySlug(raw: string): string {
  const cleaned = raw.trim();
  if (!cleaned) return "Unknown";
  const hasNonAscii = Array.from(cleaned).some((ch) => (ch.codePointAt(0) ?? 0) > 0x7f);
  if (hasNonAscii && !/[_-]/.test(cleaned)) {
    return cleaned.replace(/\s+/g, " ");
  }
  return cleaned
    .replace(/[_-]+/g, " ")
    .replace(/\s+/g, " ")
    .split(" ")
    .map((word) => (word.length > 0 ? word.slice(0, 1).toLocaleUpperCase() + word.slice(1) : word))
    .join(" ");
}

/** Single compact icon chip inside a bottom combat tray (`WARDS`, `ITEMS`, `BUFFS`, `DEBUFFS`, `STATUS`). */
export interface TrayChip {
  readonly id: string;
  readonly label: string;
  readonly iconUrl: string;
  readonly fallbackUrl: string;
  readonly count: number;
  readonly tone: "buff" | "debuff" | "ward" | "item" | "state";
  readonly remainingMs?: number | undefined;
  readonly detail?: string | undefined;
}

export interface FighterTraySummary {
  readonly wards: readonly TrayChip[];
  readonly items: readonly TrayChip[];
  readonly buffs: readonly TrayChip[];
  readonly debuffs: readonly TrayChip[];
  readonly statusStrip: readonly TrayChip[];
  readonly wardStat: number;
  readonly blockStat: number;
  readonly evadePct: number;
  readonly critPct: number;
  readonly hitsDealt: number;
  readonly critsDealt: number;
  readonly hitsTargeted: number;
  readonly evadesCount: number;
  readonly atkScore: number;
  readonly defScore: number;
  readonly qiSpentWard: number;
  readonly hpCur: number;
  readonly hpMax: number;
  readonly hpLagPct: number;
  readonly qiCur: number;
  readonly qiMax: number;
  readonly bodyShieldCur: number;
  readonly bodyShieldMax: number;
  readonly wardShieldCur: number;
  readonly wardShieldMax: number;
  readonly dealtToDate: number;
  readonly takenToDate: number;
}

interface TimedChipEntry {
  readonly chip: TrayChip;
  readonly untilMs: number;
}

function isDebuffName(name: string): boolean {
  const s = name.toLowerCase();
  return DEBUFF_HINTS.some((h) => s.includes(h));
}

function resolveStatusUntilMs(rowTMs: number, rawUntil: number | undefined, defaultDurMs = 5000): number {
  if (rawUntil !== undefined && Number.isFinite(rawUntil)) {
    if (rawUntil < 0) return Infinity;
    if (rawUntil > 0) return rawUntil;
  }
  return rowTMs + defaultDurMs;
}

function resolveStatusChipIcon(name: string, element: string, debuff: boolean): string {
  const s = name.toLowerCase();
  if (s.includes("bleed")) return "/assets/icons/status/status_bleed.png";
  if (s.includes("silence")) return "/assets/icons/status/status_silence.png";
  if (s.includes("seal")) return "/assets/icons/status/status_sealed_meridian.png";
  if (s.includes("expose")) return "/assets/icons/status/status_exposed.png";
  if (s.includes("sunder")) return "/assets/icons/status/status_sundered.png";
  if (s.includes("wither")) return "/assets/icons/status/status_withering.png";
  if (s.includes("slow")) return "/assets/icons/status/status_slowed_time.png";
  if (s.includes("disrupt")) return "/assets/icons/status/status_qi_disruption.png";
  if (s.includes("leak")) return "/assets/icons/status/status_leaking_ward.png";
  if (s.includes("rot")) return "/assets/icons/status/status_corpse_rot.png";
  if (s.includes("heavy")) return "/assets/icons/status/status_heavy_breath.png";
  if (s.includes("stagnat")) return "/assets/icons/status/status_stagnation.png";
  if (s.includes("frost") || s.includes("ice")) return "/assets/icons/status/counter_frost.png";
  if (s.includes("heat") || s.includes("burn")) return "/assets/icons/status/counter_heat.png";
  if (s.includes("seed")) return "/assets/icons/status/counter_seed.png";
  if (s.includes("charge")) return "/assets/icons/status/counter_charge.png";
  const el = STATUS_ELEMENT_SUFFIX[element.toLowerCase()] ?? "metal";
  return `/assets/icons/status/${debuff ? "debuff" : "buff"}_${el}.png`;
}

function resolveWardChipIcon(name: string): string {
  const s = name.toLowerCase();
  if (s.includes("bell") || s.includes("chung")) return "/assets/icons/wards/ward_golden_bell.png";
  if (s.includes("light") || s.includes("quang")) return "/assets/icons/wards/ward_golden_light_shield.png";
  if (s.includes("tortoise") || s.includes("quy")) return "/assets/icons/wards/ward_black_tortoise_shell.png";
  if (s.includes("mountain") || s.includes("son")) return "/assets/icons/wards/ward_mountain_screen.png";
  if (s.includes("robe") || s.includes("bao")) return "/assets/icons/wards/ward_qi_scattering_robe.png";
  if (s.includes("heart") || s.includes("tam")) return "/assets/icons/wards/ward_clear_heart_ward.png";
  if (s.includes("tide") || s.includes("thuy")) return "/assets/icons/wards/ward_surging_tide.png";
  if (s.includes("iron") || s.includes("thiet")) return "/assets/icons/wards/ward_iron_shirt.png";
  return "/assets/icons/wards/ward_shield.png";
}

function finalizeTimedChips(
  map: Map<string, TimedChipEntry>,
  tMs: number,
  limit: number,
): readonly TrayChip[] {
  const out: TrayChip[] = [];
  for (const entry of map.values()) {
    if (tMs > entry.untilMs) continue;
    const rem = Number.isFinite(entry.untilMs) ? Math.max(0, Math.round(entry.untilMs - tMs)) : undefined;
    out.push(rem !== undefined ? { ...entry.chip, remainingMs: rem } : entry.chip);
    if (out.length >= limit) break;
  }
  return out;
}

/**
 * Derives deterministic live trays, HP/Qi integers, and stat strip values for one side up to `tMs`
 * (`W21-06-03` expiry/cleanse/deduped `STATUS` strip, `W21-06-04` exact hit/crit/evade telemetry).
 */
export function computeFighterTraySummary(
  playback: FightPlaybackView | null,
  side: "A" | "B",
  tMs: number,
  hpRatio: number,
  qiRatio: number,
  lang: SupportedUiLocale = "en",
): FighterTraySummary {
  const look = side === "A" ? playback?.side_a : playback?.side_b;
  const elem = look?.element ?? (side === "A" ? "earth" : "metal");
  const hpMax = Math.max(1, Math.round(look?.hp_max ?? 100));
  const qiMax = Math.max(1, Math.round(look?.qi_max ?? 100));
  const hpCur = Math.max(0, Math.min(hpMax, Math.round(hpMax * hpRatio)));
  const qiCur = Math.max(0, Math.min(qiMax, Math.round(qiMax * qiRatio)));

  const wardsMap = new Map<string, TimedChipEntry>();
  const itemsMap = new Map<string, TrayChip>();
  const buffsMap = new Map<string, TimedChipEntry>();
  const debuffsMap = new Map<string, TimedChipEntry>();
  let dealtToDate = 0;
  let takenToDate = 0;
  let mitigatedToDate = 0;
  let hitsDealt = 0;
  let hitsTargeted = 0;
  let critsDealt = 0;
  let evades = 0;
  let wardSoakTotal = 0;
  let wardSpent = 0;
  // Ward bars (standing, raised and talisman) share the tracker the combat audio and stage already use.
  const wardBars = new CombatRowTracker();
  let wardShieldMax = 0;
  let bodySoakTotal = 0;
  let loggedBodyShield = 0;
  let recentDamage = 0;
  let fatigueActive = false;
  let lastStandUntilMs = -1;
  let pbWindupName = "";
  let pbWindupUntilMs = -1;

  for (const row of playback?.log_rows ?? []) {
    if (row.t_ms > tMs) break;
    const isSelf = row.side === side;
    const target = row.other === "A" || row.other === "B" ? row.other : row.side === "A" ? "B" : "A";
    const dealt = postMitigationDamage(row);
    if (row.kind === "hit" || row.kind === "soul" || row.kind === "tick") {
      if (isSelf) {
        dealtToDate += dealt;
        if (row.hit_kind === "phu_bao") pbWindupUntilMs = -1;
        if (row.kind === "hit") {
          hitsDealt += 1;
          if (isCritRow(row)) critsDealt += 1;
        }
      }
      if (target === side) {
        takenToDate += dealt;
        if (tMs - row.t_ms <= 650 && dealt > 0) recentDamage += dealt;
        if (row.kind === "hit") {
          hitsTargeted += 1;
          const dIn = row.values[0] ?? 0;
          const wSoak = Math.max(0, row.values[7] ?? 0);
          const wDrain = Math.max(0, row.values[9] ?? 0);
          wardSoakTotal += wSoak;
          wardSpent += wDrain;
          bodySoakTotal += Math.max(0, row.values[8] ?? 0);
          if (wardBars.consumeHitWard(side, row).event === "shatter") {
            for (const wk of [...wardsMap.keys()]) if (!wk.startsWith("body")) wardsMap.delete(wk);
          }
          // Everything between the blow and Health lost: resistance, block, ward soak and body-shield soak.
          if (dIn > dealt) mitigatedToDate += dIn - dealt;
        } else if (row.kind === "tick") {
          const dIn = row.values[0] ?? 0;
          if (dIn > dealt) mitigatedToDate += dIn - dealt;
        }
      }
    } else if (row.kind === "reflect" || row.kind === "return") {
      if (isSelf) dealtToDate += dealt;
      if (target === side) takenToDate += dealt;
    } else if (row.kind === "evade" && isSelf) {
      evades += 1;
      hitsTargeted += 1;
    } else if (row.kind === "fatigue" && isSelf) {
      fatigueActive = true;
    } else if (row.kind === "pb_start" && isSelf) {
      pbWindupName = row.name || "phu_bao";
      pbWindupUntilMs = resolveStatusUntilMs(row.t_ms, row.values[2], 2400);
    } else if (row.kind === "pb_interrupt" && (isSelf || target === side)) {
      pbWindupUntilMs = -1;
    } else if (isRefusedDeathRow(row) && isSelf) {
      lastStandUntilMs = row.t_ms + 3000;
    } else if (row.kind === "tal_ward" && isSelf) {
      const shieldVal = Math.max(0, row.values[0] ?? 0);
      const untilMs =
        row.values[1] !== undefined && Number.isFinite(row.values[1]) && row.values[1] > 0
          ? row.values[1]
          : Infinity;
      wardBars.applyTalWard(side, row.name, shieldVal, Number.isFinite(untilMs) ? untilMs : -1, row.t_ms);
      wardShieldMax = Math.max(wardShieldMax, wardBars.getSide(side).wardCap);
      const key = (row.name || "spirit_ward").trim().toLowerCase();
      const prev = wardsMap.get(key);
      wardsMap.set(key, {
        untilMs,
        chip: {
          id: key,
          label: prettySlug(row.name || "spirit_ward"),
          iconUrl: resolveWardChipIcon(key),
          fallbackUrl: WARD_DEFAULT_ICON,
          count: (prev?.chip.count ?? 0) + 1,
          tone: "ward",
        },
      });
    } else if (row.kind === "effect" && isSelf) {
      const nameLow = row.name.toLowerCase();
      if (nameLow.startsWith("ward_raise")) {
        const left = row.values[0] ?? 0;
        const untilMs =
          row.values[1] !== undefined && Number.isFinite(row.values[1]) && row.values[1] > 0
            ? row.values[1]
            : Infinity;
        if (nameLow.startsWith("ward_raise:body")) {
          loggedBodyShield = Math.max(loggedBodyShield, left, row.values[3] ?? 0);
        } else {
          // `standing:N` and `sh:N` are ward bars; the host never logs the body shield as a raise.
          wardBars.applyWardRaise(side, row);
          wardShieldMax = Math.max(wardShieldMax, wardBars.getSide(side).wardCap);
        }
        const key = (row.name.replace(/^ward_raise:/i, "") || "spirit_ward").trim().toLowerCase();
        if (left > 0) {
          wardsMap.set(key, {
            untilMs,
            chip: {
              id: key,
              label: prettySlug(key),
              iconUrl: resolveWardChipIcon(key),
              fallbackUrl: WARD_DEFAULT_ICON,
              count: 1,
              tone: "ward",
            },
          });
        } else {
          wardsMap.delete(key);
        }
      } else if (nameLow.startsWith("combat_belt:")) {
        const key = row.name.slice("combat_belt:".length) || "pill";
        const prev = itemsMap.get(key);
        itemsMap.set(key, {
          id: key,
          label: prettySlug(key),
          iconUrl: resolveItemIcon(key, "pill"),
          fallbackUrl: "/assets/icons/items/artifact_phu.png",
          count: (prev?.count ?? 0) + 1,
          tone: "item",
        });
      }
    } else if ((row.kind === "empower" || row.kind === "step") && isSelf) {
      const key = (row.name || row.kind).trim().toLowerCase();
      const untilMs = resolveStatusUntilMs(row.t_ms, row.values[1], 5000);
      const prev = buffsMap.get(key);
      buffsMap.set(key, {
        untilMs,
        chip: {
          id: key,
          label: prettySlug(row.name || row.kind),
          iconUrl: resolveStatusChipIcon(key, elem, false),
          fallbackUrl: "/assets/icons/status/buff_metal.png",
          count: prev !== undefined && row.t_ms <= prev.untilMs ? prev.chip.count + 1 : 1,
          tone: "buff",
        },
      });
    } else if (row.kind === "cleanse") {
      // Never insert "cleanse" as a buff; prune cleansed debuffs matching `vfx_timeline_scan.ts` (`W21-06-03`).
      const cleanseTarget: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : (row.side === "B" ? "B" : "A");
      if (cleanseTarget === side) {
        const cleanKey = row.name.trim().toLowerCase();
        if (cleanKey.length > 0) {
          debuffsMap.delete(cleanKey);
          buffsMap.delete(cleanKey);
        } else {
          debuffsMap.clear();
        }
      }
    } else if (row.kind === "status" && row.name.length > 0) {
      const statusTarget: "A" | "B" = row.other === "A" || row.other === "B" ? row.other : (row.side === "B" ? "B" : "A");
      if (statusTarget === side) {
        const isDebuff = isDebuffName(row.name);
        const bucket = isDebuff ? debuffsMap : buffsMap;
        const key = row.name.trim().toLowerCase();
        const stacks = row.values[0] ?? 1;
        const untilMs = resolveStatusUntilMs(row.t_ms, row.values[1], 5000);
        bucket.set(key, {
          untilMs,
          chip: {
            id: key,
            label: prettySlug(row.name),
            iconUrl: resolveStatusChipIcon(row.name, elem, isDebuff),
            fallbackUrl: `/assets/icons/status/${isDebuff ? "debuff" : "buff"}_metal.png`,
            count: Math.max(1, Math.round(stacks)),
            tone: isDebuff ? "debuff" : "buff",
          },
        });
      }
    }
  }

  wardBars.pruneExpiredWards(tMs);
  const wardShieldCur = wardBars.getSide(side).wardLeft;
  const bodyShieldMax = Math.max(0, look?.body_shield_max ?? loggedBodyShield);
  const bodyShieldCur = Math.max(0, bodyShieldMax - bodySoakTotal);

  const wards = finalizeTimedChips(wardsMap, tMs, 4);
  const items = Array.from(itemsMap.values()).slice(0, 4);
  const buffs = finalizeTimedChips(buffsMap, tMs, 5);
  const debuffs = finalizeTimedChips(debuffsMap, tMs, 5);

  // Deduplicated battle-state strip: never repeats `wards`/`buffs`/`debuffs` (`W21-06-03`).
  const statusStrip: TrayChip[] = [];
  if (pbWindupUntilMs >= tMs) {
    statusStrip.push({
      id: "state:pb_windup",
      label: trFight(lang, `Channeling ${prettySlug(pbWindupName)}`, `Đang vận ${prettySlug(pbWindupName)}`, `蓄力 ${prettySlug(pbWindupName)}`),
      iconUrl: "/assets/icons/symbols/sym_talisman.png",
      fallbackUrl: ICON_STATUS_WARN,
      count: 1,
      tone: "state",
      remainingMs: Math.max(0, Math.round(pbWindupUntilMs - tMs)),
    });
  }
  if (qiMax > 0 && qiCur <= 0) {
    statusStrip.push({
      id: "state:qi_dry",
      label: trFight(lang, "Qi Exhausted", "Cạn Linh Lực", "灵力耗竭"),
      iconUrl: "/assets/icons/symbols/sym_qi.png",
      fallbackUrl: ICON_STATUS_WARN,
      count: 1,
      tone: "state",
      detail: trFight(lang, "No Spiritual Power left for Qi-cost arts.", "Hết linh lực để thi triển pháp thuật tốn linh.", "已无灵力施展耗灵法术。"),
    });
  }
  if (fatigueActive) {
    statusStrip.push({
      id: "state:fatigue",
      label: trFight(lang, "Fatigue", "Kiệt Sức", "力竭"),
      iconUrl: "/assets/icons/status/status_heavy_breath.png",
      fallbackUrl: ICON_STATUS_WARN,
      count: 1,
      tone: "state",
      detail: trFight(lang, "Overtime fatigue damage active.", "Đang chịu sát thương kiệt sức.", "正在承受力竭持续伤害。"),
    });
  }
  if (lastStandUntilMs >= tMs) {
    statusStrip.push({
      id: "state:last_stand",
      label: trFight(lang, "Last Stand", "Hồi Quang Phản Chiếu", "绝境回光"),
      iconUrl: "/assets/icons/symbols/sym_heart_demon.png",
      fallbackUrl: ICON_STATUS_WARN,
      count: 1,
      tone: "state",
      remainingMs: Math.max(0, Math.round(lastStandUntilMs - tMs)),
    });
  } else if (hpCur > 0 && hpRatio <= 0.25) {
    statusStrip.push({
      id: "state:critical_hp",
      label: trFight(lang, "Critical HP", "Trọng Thương", "重伤"),
      iconUrl: "/assets/icons/symbols/sym_hp.png",
      fallbackUrl: ICON_STATUS_WARN,
      count: 1,
      tone: "state",
      detail: trFight(lang, "Health below 25%.", "Khí huyết dưới 25%.", "气血低于 25%。"),
    });
  }

  const wardStat = Math.max(0, Math.round(wardSpent));
  const blockStat = Number(wardSoakTotal.toFixed(2));
  const evadePct = hitsTargeted > 0 ? Math.round((evades / hitsTargeted) * 100) : 0;
  const critPct = hitsDealt > 0 ? Math.round((critsDealt / hitsDealt) * 100) : 0;
  const atkScore = Math.round(dealtToDate);
  const defScore = Math.round(mitigatedToDate);

  const hpPct = Math.min(100, Math.max(0, Math.round((hpCur / Math.max(1, hpMax)) * 100)));
  const hpLagPct = Math.min(100, Math.max(hpPct, Math.round(((hpCur + recentDamage) / Math.max(1, hpMax)) * 100)));

  return {
    wards,
    items,
    buffs,
    debuffs,
    statusStrip,
    wardStat,
    blockStat,
    evadePct,
    critPct,
    hitsDealt,
    critsDealt,
    hitsTargeted,
    evadesCount: evades,
    atkScore,
    defScore,
    qiSpentWard: wardStat,
    hpCur,
    hpMax,
    hpLagPct,
    qiCur,
    qiMax,
    bodyShieldCur: Math.round(bodyShieldCur),
    bodyShieldMax: Math.round(bodyShieldMax),
    wardShieldCur: Math.round(wardShieldCur),
    wardShieldMax: Math.round(wardShieldMax),
    dealtToDate: Math.round(dealtToDate),
    takenToDate: Math.round(takenToDate),
  };
}
