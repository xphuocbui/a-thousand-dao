/**
 * Pure zero-React / zero-Three data derivations for Fight Arena HUD, bottom dual trays,
 * mini Formation previews, and the centered Autopsy Verdict Card.
 *
 * Every icon URL maps strictly to verified real assets under `/assets/icons/` or `/assets/ui/`.
 */

import type { FightPlaybackView, FormationBoardView, LogRowDto } from "@ttd/bridge-types";
import {
  isCritRow,
  postMitigationDamage,
} from "../../../audio/combat_row_state.js";
import { ART_ICON_SET } from "./art_icon_set.js";

export const COMBAT_JIAN_ICON = "/assets/icons/ui/badge_combat_jian.png";
export const SEAL_VERMILION_URL = "/assets/ui/ornaments/seal_vermilion.png";
export const SEAL_JADE_URL = "/assets/ui/ornaments/seal_jade.png";
export const KEYFRET_STRIP_URL = "/assets/ui/topbar/topbar_strip.png";
export const SYM_FORMATION_ICON = "/assets/icons/symbols/sym_formation.png";
export const SYM_ATK_ICON = "/assets/icons/symbols/sym_atk.png";
export const SYM_DEF_ICON = "/assets/icons/symbols/sym_def.png";
export const SYM_DODGE_ICON = "/assets/icons/symbols/sym_dodge.png";
export const SYM_CRIT_ICON = "/assets/icons/symbols/sym_crit.png";
export const SYM_WARD_ICON = "/assets/icons/symbols/sym_ward.png";
export const WARD_DEFAULT_ICON = "/assets/icons/wards/ward_default.png";

const REALM_ICON_SLUGS = ["realm_luyen_khi", "realm_truc_co", "realm_ket_dan", "realm_nguyen_anh", "realm_hoa_than"] as const;
const REALM_NAMES = ["Qi Refining", "Foundation", "Golden Core", "Nascent Soul", "Spirit Severing"] as const;

const ELEMENT_SYMBOL_MAP: Readonly<Record<string, string>> = {
  metal: "elem_kim", kim: "elem_kim", wood: "elem_moc", moc: "elem_moc",
  water: "elem_thuy", thuy: "elem_thuy", fire: "elem_hoa", hoa: "elem_hoa",
  earth: "elem_tho", tho: "elem_tho", ice: "elem_bang", bang: "elem_bang",
  thunder: "elem_loi", lightning: "elem_loi", loi: "elem_loi",
  wind: "elem_phong", phong: "elem_phong", light: "elem_quang", quang: "elem_quang",
  dark: "elem_am", am: "elem_am", chaos: "elem_hon_don", hon_don: "elem_hon_don",
  blood: "elem_huyet", huyet: "elem_huyet", void: "elem_hu_khong", hu_khong: "elem_hu_khong",
  phys: "dmg_physical", soul: "dmg_soul", elem: "dmg_force",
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

/** Resolves a verified element symbol PNG path. */
export function elementIconUrl(element: string): string {
  const key = element.trim().toLowerCase();
  const slug = ELEMENT_SYMBOL_MAP[key] ?? "elem_kim";
  return `/assets/icons/symbols/${slug}.png`;
}

/** Resolves a verified realm symbol PNG path (`0..4`). */
export function realmIconUrl(realmIndex: number): string {
  const idx = Math.min(REALM_ICON_SLUGS.length - 1, Math.max(0, Math.round(realmIndex)));
  return `/assets/icons/symbols/${REALM_ICON_SLUGS[idx] ?? "realm_luyen_khi"}.png`;
}

/** Friendly realm label for tooltips/titles. */
export function realmLabel(realmIndex: number): string {
  const idx = Math.min(REALM_NAMES.length - 1, Math.max(0, Math.round(realmIndex)));
  return REALM_NAMES[idx] ?? "Cultivator";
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

/** Formats slug/id names into clean title case (never raw snake_case). */
export function prettySlug(raw: string): string {
  if (!raw) return "Unknown";
  return raw
    .replace(/[_-]+/g, " ")
    .replace(/\s+/g, " ")
    .trim()
    .replace(/\b\w/g, (ch) => ch.toUpperCase());
}

/** Single compact icon chip inside a bottom combat tray (`WARDS`, `ITEMS`, `BUFFS`, `DEBUFFS`). */
export interface TrayChip {
  readonly id: string;
  readonly label: string;
  readonly iconUrl: string;
  readonly fallbackUrl: string;
  readonly count: number;
  readonly tone: "buff" | "debuff" | "ward" | "item";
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
  readonly atkScore: number;
  readonly defScore: number;
  readonly qiSpentWard: number;
  readonly hpCur: number;
  readonly hpMax: number;
  readonly qiCur: number;
  readonly qiMax: number;
  readonly dealtToDate: number;
  readonly takenToDate: number;
}

function isDebuffName(name: string): boolean {
  const s = name.toLowerCase();
  return DEBUFF_HINTS.some((h) => s.includes(h));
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

function resolveIncomingChannelLabel(row: LogRowDto, sourceElement: string): string {
  if (row.kind === "soul") return "Soul";
  if (row.kind === "tick") {
    const k = row.name.trim().toLowerCase();
    if (k in ELEMENT_SYMBOL_MAP) return prettySlug(k);
    return prettySlug(row.name || sourceElement || "DoT");
  }
  const hk = row.hit_kind.trim().toLowerCase();
  if (hk === "phu_bao") return "Phù Bảo";
  if (hk === "companion") return "Companion";
  if (hk === "trigger") return "Triggered";
  return prettySlug(sourceElement || "phys");
}

/** Derives deterministic live trays, HP/Qi integers, and stat strip values for one side up to `tMs`. */
export function computeFighterTraySummary(
  playback: FightPlaybackView | null,
  side: "A" | "B",
  tMs: number,
  hpRatio: number,
  qiRatio: number,
): FighterTraySummary {
  const look = side === "A" ? playback?.side_a : playback?.side_b;
  const elem = look?.element ?? (side === "A" ? "earth" : "metal");
  const hpMax = Math.max(1, Math.round(look?.hp_max ?? 100));
  const qiMax = Math.max(1, Math.round(look?.qi_max ?? 100));
  const hpCur = Math.max(0, Math.min(hpMax, Math.round(hpMax * hpRatio)));
  const qiCur = Math.max(0, Math.min(qiMax, Math.round(qiMax * qiRatio)));

  const wardsMap = new Map<string, TrayChip>();
  const itemsMap = new Map<string, TrayChip>();
  const buffsMap = new Map<string, TrayChip>();
  const debuffsMap = new Map<string, TrayChip>();
  let dealtToDate = 0;
  let takenToDate = 0;
  let mitigatedToDate = 0;
  let hitsDealt = 0;
  let hitsTargeted = 0;
  let critsDealt = 0;
  let evades = 0;
  let wardSoakTotal = 0;
  let wardSpent = 0;

  for (const row of playback?.log_rows ?? []) {
    if (row.t_ms > tMs) break;
    const isSelf = row.side === side;
    const target = row.other === "A" || row.other === "B" ? row.other : row.side === "A" ? "B" : "A";
    const dealt = postMitigationDamage(row);
    if (row.kind === "hit" || row.kind === "soul" || row.kind === "tick") {
      if (isSelf) {
        dealtToDate += dealt;
        if (row.kind === "hit") {
          hitsDealt += 1;
          if (isCritRow(row)) critsDealt += 1;
        }
      }
      if (target === side) {
        takenToDate += dealt;
        if (row.kind === "hit") {
          hitsTargeted += 1;
          const dIn = row.values[0] ?? 0;
          const wSoak = Math.max(0, row.values[7] ?? 0);
          const wDrain = Math.max(0, row.values[9] ?? 0);
          wardSoakTotal += wSoak;
          wardSpent += wDrain;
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
    } else if (row.kind === "tal_ward" && isSelf) {
      const wAmt = row.values[0] ?? 0;
      if (wAmt > 0) wardSpent += wAmt;
      const key = row.name || "spirit_ward";
      const prev = wardsMap.get(key);
      wardsMap.set(key, {
        id: key,
        label: prettySlug(key),
        iconUrl: resolveWardChipIcon(key),
        fallbackUrl: WARD_DEFAULT_ICON,
        count: (prev?.count ?? 0) + 1,
        tone: "ward",
      });
    } else if (row.kind === "effect" && isSelf) {
      const nameLow = row.name.toLowerCase();
      if (nameLow.startsWith("ward_raise")) {
        const left = row.values[0] ?? 0;
        const key = row.name.replace(/^ward_raise:/i, "") || "spirit_ward";
        if (left > 0) {
          wardsMap.set(key, {
            id: key,
            label: prettySlug(key),
            iconUrl: resolveWardChipIcon(key),
            fallbackUrl: WARD_DEFAULT_ICON,
            count: 1,
            tone: "ward",
          });
        }
      } else if (nameLow.startsWith("combat_belt:")) {
        const key = row.name.slice("combat_belt:".length) || "pill";
        const prev = itemsMap.get(key);
        itemsMap.set(key, {
          id: key,
          label: prettySlug(key),
          iconUrl: "/assets/icons/items/herb_xich_huyet_dang.png",
          fallbackUrl: "/assets/icons/items/artifact_phu.png",
          count: (prev?.count ?? 0) + 1,
          tone: "item",
        });
      }
    } else if ((row.kind === "empower" || row.kind === "step" || row.kind === "cleanse") && isSelf) {
      const key = row.name || row.kind;
      const prev = buffsMap.get(key);
      buffsMap.set(key, {
        id: key,
        label: prettySlug(key),
        iconUrl: resolveStatusChipIcon(key, elem, false),
        fallbackUrl: "/assets/icons/status/buff_metal.png",
        count: (prev?.count ?? 0) + 1,
        tone: "buff",
      });
    } else if (row.kind === "status" && row.name.length > 0) {
      const isDebuff = isDebuffName(row.name);
      const bucket = isDebuff ? debuffsMap : buffsMap;
      if (target === side) {
        const stacks = row.values[0] ?? 1;
        bucket.set(row.name, {
          id: row.name,
          label: prettySlug(row.name),
          iconUrl: resolveStatusChipIcon(row.name, elem, isDebuff),
          fallbackUrl: `/assets/icons/status/${isDebuff ? "debuff" : "buff"}_metal.png`,
          count: Math.max(1, Math.round(stacks)),
          tone: isDebuff ? "debuff" : "buff",
        });
      }
    }
  }

  const wards = Array.from(wardsMap.values()).slice(0, 4);
  const items = Array.from(itemsMap.values()).slice(0, 4);
  const buffs = Array.from(buffsMap.values()).slice(0, 5);
  const debuffs = Array.from(debuffsMap.values()).slice(0, 5);
  const statusStrip = [...wards.slice(0, 2), ...buffs.slice(0, 2), ...debuffs.slice(0, 2)];

  const totalWardPaid = Math.round(look?.ward_paid ?? 0);
  const wardStat = Math.max(0, Math.round(totalWardPaid > 0 ? totalWardPaid : wardSpent));
  const blockStat = Number(wardSoakTotal.toFixed(2));
  const evadePct = hitsTargeted > 0 ? Math.round((evades / hitsTargeted) * 100) : 0;
  const critPct = hitsDealt > 0 ? Math.round((critsDealt / hitsDealt) * 100) : 0;
  const atkScore = Math.round(dealtToDate);
  const defScore = Math.round(mitigatedToDate + wardSoakTotal);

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
    atkScore,
    defScore,
    qiSpentWard: wardStat,
    hpCur,
    hpMax,
    qiCur,
    qiMax,
    dealtToDate: Math.round(dealtToDate),
    takenToDate: Math.round(takenToDate),
  };
}

export interface VerdictSummary {
  readonly headline: string;
  readonly won: boolean;
  readonly draw: boolean;
  readonly durationSec: number;
  readonly bulletOne: string;
  readonly bulletOneElem: string;
  readonly bulletTwo: string;
  readonly bulletThree: string;
  readonly qiExhaustLabel: string;
  readonly wardQiSpent: number;
  readonly turningPoint: string;
}

/** Synthesizes v1-style numbered Verdict & Turning Points directly from live `FightPlaybackView`. */
export function buildVerdictSummary(playback: FightPlaybackView | null): VerdictSummary {
  if (playback === null) {
    return {
      headline: "Practice fight ready",
      won: false,
      draw: true,
      durationSec: 0,
      bulletOne: "Run a practice duel to inspect verdict & turning points.",
      bulletOneElem: "metal",
      bulletTwo: "No combat events recorded yet.",
      bulletThree: "Zero damage dealt or taken.",
      qiExhaustLabel: "Not dry",
      wardQiSpent: 0,
      turningPoint: "—",
    };
  }
  const durSec = playback.duration_ms / 1000;
  const won = playback.win_code === "A";
  const draw = playback.win_code !== "A" && playback.win_code !== "B";
  const endVerb = playback.ending === 0 ? "Knockout" : playback.ending === 2 ? "Flight" : "Decision";
  const outcomeText = draw ? "draw" : won ? "you won" : "you lost";
  const headline = `${endVerb} at ${durSec.toFixed(1)} s: ${outcomeText}`;

  const takenByKind = new Map<string, number>();
  const takenByArt = new Map<string, number>();
  let totalTakenA = 0;
  let totalDealtA = 0;
  let firstHeavyMs: number | null = null;
  let firstQiDryMs: number | null = null;
  let qiSpentSum = 0;
  let lastArtName = "";

  for (const row of playback.log_rows) {
    if (row.kind === "art" && row.side === "B") {
      lastArtName = row.name;
    }
    const target = row.other === "A" || row.other === "B" ? row.other : row.side === "A" ? "B" : "A";
    const dealt = postMitigationDamage(row);
    if (row.kind === "hit" || row.kind === "soul" || row.kind === "tick") {
      if (target === "A" && dealt > 0) {
        totalTakenA += dealt;
        const k = resolveIncomingChannelLabel(row, playback.side_b.element || "phys");
        takenByKind.set(k, (takenByKind.get(k) ?? 0) + dealt);
        const src = row.name || lastArtName || "strike";
        takenByArt.set(src, (takenByArt.get(src) ?? 0) + dealt);
        if (firstHeavyMs === null && dealt >= Math.max(15, playback.side_a.hp_max * 0.16)) {
          firstHeavyMs = row.t_ms;
        }
      } else if (row.side === "A" && dealt > 0) {
        totalDealtA += dealt;
      }
      if (firstQiDryMs === null) {
        const aQi =
          row.kind === "hit" && row.side === "A"
            ? row.values[5]
            : target === "A"
              ? row.values[3]
              : undefined;
        if (aQi !== undefined && Number.isFinite(aQi) && aQi <= 1) {
          firstQiDryMs = row.t_ms;
        }
      }
    } else if (row.kind === "art" && row.side === "A" && firstQiDryMs === null) {
      const aQi = row.values[2];
      if (aQi !== undefined && Number.isFinite(aQi) && aQi <= 1) firstQiDryMs = row.t_ms;
    } else if (row.kind === "pulse" && row.side === "A" && firstQiDryMs === null) {
      const aQi = row.values[1];
      if (aQi !== undefined && Number.isFinite(aQi) && aQi <= 1) firstQiDryMs = row.t_ms;
    } else if (row.kind === "tal_ward" && row.side === "A") {
      const wVal = row.values[0] ?? 0;
      if (wVal > 0) qiSpentSum += wVal;
    }
  }

  const dealtFinal = Math.round(Math.max(totalDealtA, playback.side_a.dealt));
  const takenFinal = Math.round(Math.max(totalTakenA, playback.side_b.dealt));
  let topKind = playback.side_b.element || "phys";
  let topKindVal = 0;
  for (const [k, v] of takenByKind) {
    if (v > topKindVal) {
      topKind = k;
      topKindVal = v;
    }
  }
  const kindShare = totalTakenA > 0 ? Math.round((topKindVal / totalTakenA) * 100) : 0;

  let topArt = lastArtName || "None";
  let topArtVal = 0;
  for (const [k, v] of takenByArt) {
    if (v > topArtVal) {
      topArt = k;
      topArtVal = v;
    }
  }
  const artShare = totalTakenA > 0 ? Math.round((topArtVal / totalTakenA) * 100) : 0;
  const wardQiSpent = Math.round(Math.max(playback.side_a.ward_paid, qiSpentSum));
  const qiExhaustLabel =
    firstQiDryMs !== null
      ? `Dry at ${(firstQiDryMs / 1000).toFixed(1)} s`
      : playback.side_a.qi_end <= 1
        ? "Dry by end"
        : `${Math.round(playback.side_a.qi_end)} / ${Math.round(playback.side_a.qi_max)} left`;

  return {
    headline,
    won,
    draw,
    durationSec: durSec,
    bulletOne: `${kindShare}% of damage ${playback.side_a.name} took was ${prettySlug(topKind)}`,
    bulletOneElem: playback.side_b.element || "metal",
    bulletTwo: `${prettySlug(topArt)} dealt ${artShare}% of incoming pressure`,
    bulletThree: `${playback.side_a.name} dealt ${dealtFinal.toLocaleString()} and took ${takenFinal.toLocaleString()}`,
    qiExhaustLabel,
    wardQiSpent,
    turningPoint: firstHeavyMs !== null ? `Heavy break at ${(firstHeavyMs / 1000).toFixed(1)} s` : "Steady exchange",
  };
}

export interface MiniFormationNode {
  readonly id: number;
  readonly artId: string | null;
  readonly polarity: string;
  readonly label: string;
  readonly feedsTo: readonly number[];
}

export interface MiniFormationPreview {
  readonly name: string;
  readonly powerBonus: number;
  readonly fillPct: number;
  readonly nodes: readonly MiniFormationNode[];
}

/** Builds a compact live Formation diagram preview for Side A (real `FormationBoardView`) or Side B. */
export function buildMiniFormationPreview(
  board: FormationBoardView | null,
  playback: FightPlaybackView | null,
  side: "A" | "B",
): MiniFormationPreview {
  if (side === "A" && board !== null && board.slots.length > 0) {
    const activeDiag = board.diagrams.find((d) => d.id === board.active_diagram_id);
    const filled = board.slots.filter((s) => s.art_id !== null && s.art_id.length > 0).length;
    const fillPct = Math.round((filled / Math.max(1, board.slots.length)) * 100);
    return {
      name: activeDiag?.name ?? prettySlug(board.active_diagram_id ?? "Long Serpent Line"),
      powerBonus: Math.round(board.qi_reserve_share * 10 + filled * 2),
      fillPct,
      nodes: board.slots.slice(0, 5).map((s) => ({
        id: s.slot_index,
        artId: s.art_id,
        polarity: s.polarity,
        label: s.art_name ? s.art_name.slice(0, 6) : `L${s.slot_index + 1}`,
        feedsTo: s.feeds_to.filter((t) => t < 5),
      })),
    };
  }
  const artsSeen: string[] = [];
  for (const row of playback?.log_rows ?? []) {
    if (row.side === side && row.kind === "art" && row.name.length > 0 && !artsSeen.includes(row.name)) {
      artsSeen.push(row.name);
      if (artsSeen.length >= 5) break;
    }
  }
  return {
    name: artsSeen.length > 0 ? (side === "A" ? "Observed Arts" : "Foe Observed Arts") : "No Diagram",
    powerBonus: 0,
    fillPct: artsSeen.length > 0 ? 100 : 0,
    nodes: artsSeen.map((artId, idx) => ({
      id: idx,
      artId,
      polarity: idx === 0 ? "plus" : idx === 1 ? "cond" : "minus",
      label: prettySlug(artId).slice(0, 6),
      feedsTo: idx < artsSeen.length - 1 ? [idx + 1] : [],
    })),
  };
}
