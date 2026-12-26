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
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { resolveItemIcon } from "../../components/index.js";
import { ART_ICON_SET } from "./art_icon_set.js";
import { formatVerdictCopy, localizedRealmLabel, trFight } from "./fight_l10n.js";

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

/** Formats slug/id names into clean title case while preserving localized Unicode/Vietnamese text. */
export function prettySlug(raw: string): string {
  const cleaned = raw.trim();
  if (!cleaned) return "Unknown";
  // Preserve already-localized Unicode strings (Vietnamese diacritics, CJK) without ASCII `\b\w` corruption.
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

function resolveIncomingChannelLabel(row: LogRowDto, _sourceElement: string, lang: SupportedUiLocale = "en"): string {
  if (row.kind === "soul") return trFight(lang, "Soul", "Thần Thức", "神识");
  if (row.kind === "fatigue") return trFight(lang, "Fatigue", "Kiệt Sức", "力竭");
  if (row.kind === "tick") {
    const k = row.name.trim().toLowerCase();
    if (k in ELEMENT_SYMBOL_MAP) return prettySlug(k);
    return prettySlug(row.name || trFight(lang, "DoT", "Duy trì", "持续伤害"));
  }
  const hk = row.hit_kind.trim().toLowerCase();
  if (hk === "phu_bao") return "Phù Bảo";
  if (hk === "companion") return trFight(lang, "Companion", "Linh thú", "灵宠");
  if (hk === "trigger") return trFight(lang, "Triggered", "Kích hoạt", "触发");
  if (hk && hk !== "normal" && hk !== "hit") return prettySlug(hk);
  return trFight(lang, "Untyped", "Vô hệ", "无属性");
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
      // tal_ward values[0] is shield HP, NOT Qi spent.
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

  // Strictly accumulate ward spend up to `tMs` instead of showing end-of-fight `ward_paid` from frame 0.
  const wardStat = Math.max(0, Math.round(wardSpent));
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
export function buildVerdictSummary(
  playback: FightPlaybackView | null,
  isPlayerA = true,
  lang: SupportedUiLocale = "en",
): VerdictSummary {
  if (playback === null) {
    return {
      headline: trFight(lang, "Practice fight ready", "Sẵn sàng tỷ thí", "演武就绪"),
      won: false,
      draw: true,
      durationSec: 0,
      bulletOne: trFight(lang, "Run a practice duel to inspect verdict & turning points.", "Chạy trận tỷ thí để xem kết quả và bước ngoặt.", "运行演武即可查看胜负与转折点。"),
      bulletOneElem: "metal",
      bulletTwo: trFight(lang, "No combat events recorded yet.", "Chưa ghi nhận diễn biến chiến đấu.", "尚无斗法记录。"),
      bulletThree: trFight(lang, "Zero damage dealt or taken.", "Chưa gây hoặc nhận sát thương.", "尚未造成或承受伤害。"),
      qiExhaustLabel: trFight(lang, "Not dry", "Chưa cạn", "未耗尽"),
      wardQiSpent: 0,
      turningPoint: "—",
    };
  }
  const durSec = playback.duration_ms / 1000;
  const playerSide: "A" | "B" = isPlayerA ? "A" : "B";
  const foeSide: "A" | "B" = isPlayerA ? "B" : "A";
  const playerLook = isPlayerA ? playback.side_a : playback.side_b;
  const foeLook = isPlayerA ? playback.side_b : playback.side_a;
  const won = playback.win_code === playerSide;
  const draw = playback.win_code !== "A" && playback.win_code !== "B";

  const takenByKind = new Map<string, number>();
  const takenByArt = new Map<string, number>();
  let totalTaken = 0;
  let totalDealt = 0;
  let firstHeavyMs: number | null = null;
  let firstQiDryMs: number | null = null;
  let lastFoeArtName = "";

  for (const row of playback.log_rows) {
    if (row.kind === "art" && row.side === foeSide) {
      lastFoeArtName = row.name;
    }
    const target =
      row.kind === "fatigue"
        ? row.side
        : row.other === "A" || row.other === "B"
          ? row.other
          : row.side === "A"
            ? "B"
            : "A";
    const dealt = postMitigationDamage(row);
    if (row.kind === "hit" || row.kind === "soul" || row.kind === "tick" || row.kind === "reflect" || row.kind === "return" || row.kind === "fatigue") {
      if (target === playerSide && dealt > 0) {
        totalTaken += dealt;
        const k = resolveIncomingChannelLabel(row, foeLook.element || "phys", lang);
        takenByKind.set(k, (takenByKind.get(k) ?? 0) + dealt);
        const src = row.kind === "fatigue" ? (row.name || "fatigue") : (row.name || lastFoeArtName || row.kind);
        takenByArt.set(src, (takenByArt.get(src) ?? 0) + dealt);
        if (firstHeavyMs === null && dealt >= Math.max(15, playerLook.hp_max * 0.16)) {
          firstHeavyMs = row.t_ms;
        }
      } else if (row.kind !== "fatigue" && row.side === playerSide && dealt > 0) {
        totalDealt += dealt;
      }
      if (firstQiDryMs === null && (row.kind === "hit" || row.kind === "soul" || row.kind === "tick")) {
        const pQi =
          row.kind === "hit" && row.side === playerSide
            ? row.values[5]
            : target === playerSide
              ? row.values[3]
              : undefined;
        if (pQi !== undefined && Number.isFinite(pQi) && pQi <= 1) {
          firstQiDryMs = row.t_ms;
        }
      }
    } else if (row.kind === "art" && row.side === playerSide && firstQiDryMs === null) {
      const pQi = row.values[2];
      if (pQi !== undefined && Number.isFinite(pQi) && pQi <= 1) firstQiDryMs = row.t_ms;
    } else if (row.kind === "pulse" && row.side === playerSide && firstQiDryMs === null) {
      const pQi = row.values[1];
      if (pQi !== undefined && Number.isFinite(pQi) && pQi <= 1) firstQiDryMs = row.t_ms;
    }
  }

  const dealtFinal = Math.round(Math.max(totalDealt, playerLook.dealt));
  const takenFinal = Math.round(Math.max(totalTaken, foeLook.dealt));
  let topKind = foeLook.element || "phys";
  let topKindVal = 0;
  for (const [k, v] of takenByKind) {
    if (v > topKindVal) {
      topKind = k;
      topKindVal = v;
    }
  }
  const kindShare = totalTaken > 0 ? Math.round((topKindVal / totalTaken) * 100) : 0;

  let topArt = lastFoeArtName || "None";
  let topArtVal = 0;
  for (const [k, v] of takenByArt) {
    if (v > topArtVal) {
      topArt = k;
      topArtVal = v;
    }
  }
  const artShare = totalTaken > 0 ? Math.round((topArtVal / totalTaken) * 100) : 0;
  const wardQiSpent = Math.round(playerLook.ward_paid);
  const topKindKey = topKind.trim().toLowerCase();
  const bulletOneElem = topKindKey in ELEMENT_SYMBOL_MAP ? topKindKey : (foeLook.element || "metal");
  const copy = formatVerdictCopy({
    lang,
    ending: playback.ending,
    durSec,
    won,
    draw,
    playerName: playerLook.name,
    foeName: foeLook.name,
    kindShare,
    topKindLabel: prettySlug(topKind),
    topArtLabel: prettySlug(topArt),
    artShare,
    dealtFinal,
    takenFinal,
    firstQiDryMs,
    qiEnd: playerLook.qi_end,
    qiMax: playerLook.qi_max,
    firstHeavyMs,
  });

  return {
    ...copy,
    won,
    draw,
    durationSec: durSec,
    bulletOneElem,
    wardQiSpent,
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
  readonly badgeText: string;
  readonly fillPct: number;
  readonly observedOnly: boolean;
  readonly nodes: readonly MiniFormationNode[];
}

/** Builds a compact live Formation diagram preview for Side A (real `FormationBoardView`) or observed Side B arts. */
export function buildMiniFormationPreview(
  board: FormationBoardView | null,
  playback: FightPlaybackView | null,
  side: "A" | "B",
  lang: SupportedUiLocale = "en",
): MiniFormationPreview {
  if (side === "A" && board !== null && board.slots.length > 0) {
    const activeDiag = board.diagrams.find((d) => d.id === board.active_diagram_id);
    const filled = board.slots.filter((s) => s.art_id !== null && s.art_id.length > 0).length;
    const fillPct = Math.round((filled / Math.max(1, board.slots.length)) * 100);
    const reservePct = Math.round(board.qi_reserve_share * 100);
    const fuelLt = Math.round(board.stone_fuel_cost);
    return {
      name: activeDiag?.name ?? prettySlug(board.active_diagram_id ?? "Formation"),
      badgeText: trFight(
        lang,
        `Nodes ${filled}/${board.slots.length} · Fuel ${fuelLt} · Qi ${reservePct}%`,
        `Nút ${filled}/${board.slots.length} · Đá ${fuelLt} · Linh ${reservePct}%`,
        `阵眼 ${filled}/${board.slots.length} · 耗石 ${fuelLt} · 留灵 ${reservePct}%`,
      ),
      fillPct,
      observedOnly: false,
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
    name:
      artsSeen.length > 0
        ? side === "A"
          ? trFight(lang, "Observed Arts", "Pháp thuật đã thi triển", "已施展法术")
          : trFight(lang, "Foe Observed Arts", "Pháp thuật đối phương", "敌方已施展法术")
        : trFight(lang, "No Diagram", "Không có trận đồ", "未布阵图"),
    badgeText:
      artsSeen.length > 0
        ? trFight(lang, `${artsSeen.length} arts observed`, `${artsSeen.length} pháp thuật`, `已见 ${artsSeen.length} 术`)
        : trFight(lang, "Unconfigured", "Chưa thiết lập", "未配置"),
    fillPct: artsSeen.length > 0 ? 100 : 0,
    observedOnly: true,
    nodes: artsSeen.map((artId, idx) => ({
      id: idx,
      artId,
      polarity: "",
      label: prettySlug(artId).slice(0, 6),
      feedsTo: [],
    })),
  };
}
