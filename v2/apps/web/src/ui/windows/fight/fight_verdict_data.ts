/**
 * Pure Verdict & Turning-Point synthesis extracted from `fight_dashboard_data.ts`
 * (`W21-06-06`: canonical unlocalized channel slug -> accurate Bullet 1 symbol ID,
 * plus `topArtId` for Bullet 2 painted art thumbnail).
 */

import type { FightPlaybackView, LogRowDto } from "@ttd/bridge-types";
import { postMitigationDamage } from "../../../audio/combat_row_state.js";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { formatVerdictCopy, trFight } from "./fight_l10n.js";

const ELEMENT_CHANNEL_ICONS: Readonly<Record<string, string>> = {
  metal: "elem_kim", kim: "elem_kim", wood: "elem_moc", moc: "elem_moc",
  water: "elem_thuy", thuy: "elem_thuy", fire: "elem_hoa", hoa: "elem_hoa",
  earth: "elem_tho", tho: "elem_tho", ice: "elem_bang", bang: "elem_bang",
  thunder: "elem_loi", lightning: "elem_loi", loi: "elem_loi",
  wind: "elem_phong", phong: "elem_phong", light: "elem_quang", quang: "elem_quang",
  dark: "elem_am", am: "elem_am", chaos: "elem_hon_don", hon_don: "elem_hon_don",
  blood: "elem_huyet", huyet: "elem_huyet", void: "elem_hu_khong", hu_khong: "elem_hu_khong",
  phys: "dmg_physical", physical: "dmg_physical", untyped: "dmg_physical",
  soul: "dmg_soul", elem: "dmg_force", phu_bao: "dmg_force", trigger: "dmg_force",
  companion: "sym_beast", fatigue: "sym_warning", dot: "sym_dao_mark",
};

/** Title-cases an id or slug for display, keeping Vietnamese/Chinese text as it is. */
export function prettyChannelSlug(raw: string): string {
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

/** Resolves both canonical unlocalized channel slug (for icon lookup) and localized display label (`W21-06-06`). */
export function resolveIncomingChannel(
  row: LogRowDto,
  lang: SupportedUiLocale = "en",
): { readonly slug: string; readonly label: string } {
  if (row.kind === "soul") return { slug: "soul", label: trFight(lang, "Soul", "Thần Thức", "神识") };
  if (row.kind === "fatigue") return { slug: "fatigue", label: trFight(lang, "Fatigue", "Kiệt Sức", "力竭") };
  if (row.kind === "tick") {
    const k = row.name.trim().toLowerCase();
    if (k in ELEMENT_CHANNEL_ICONS) return { slug: k, label: prettyChannelSlug(k) };
    return { slug: k || "dot", label: prettyChannelSlug(row.name || trFight(lang, "DoT", "Duy trì", "持续伤害")) };
  }
  const hk = row.hit_kind.trim().toLowerCase();
  if (hk === "phu_bao") return { slug: "phu_bao", label: "Phù Bảo" };
  if (hk === "companion") return { slug: "companion", label: trFight(lang, "Companion", "Linh thú", "灵宠") };
  if (hk === "trigger") return { slug: "trigger", label: trFight(lang, "Triggered", "Kích hoạt", "触发") };
  if (hk && hk !== "normal" && hk !== "hit") return { slug: hk, label: prettyChannelSlug(hk) };
  return { slug: "untyped", label: trFight(lang, "Untyped", "Vô hệ", "无属性") };
}

/** Maps a canonical unlocalized incoming damage channel slug onto a verified `<InlineSymbol>` ID. */
export function resolveChannelSymbolId(channelSlug: string): string {
  const key = channelSlug.trim().toLowerCase();
  return ELEMENT_CHANNEL_ICONS[key] ?? "dmg_physical";
}

export interface VerdictSummary {
  readonly headline: string;
  readonly won: boolean;
  readonly draw: boolean;
  readonly durationSec: number;
  readonly bulletOne: string;
  readonly bulletOneElem: string;
  readonly bulletOneIconId: string;
  readonly bulletTwo: string;
  readonly topArtId: string;
  readonly bulletThree: string;
  readonly qiExhaustLabel: string;
  readonly firstQiDryMs: number | null;
  readonly wardQiSpent: number;
  readonly fatigueLabel: string;
  readonly firstFatigueMs: number | null;
  readonly evadesPlayer: number;
  readonly evadesFoe: number;
  readonly turningPoint: string;
}

/** Keeps only the missed casts of `side`, so an opponent's misses never read as the player's. */
export function filterMissedCastsForSide<T extends { readonly side: string }>(
  missedCasts: readonly T[],
  side: "A" | "B",
): readonly T[] {
  return missedCasts.filter((mc) => mc.side === side);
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
      bulletOneElem: "phys",
      bulletOneIconId: "dmg_physical",
      bulletTwo: trFight(lang, "No combat events recorded yet.", "Chưa ghi nhận diễn biến chiến đấu.", "尚无斗法记录。"),
      topArtId: "",
      bulletThree: trFight(lang, "Zero damage dealt or taken.", "Chưa gây hoặc nhận sát thương.", "尚未造成或承受伤害。"),
      qiExhaustLabel: trFight(lang, "Not dry", "Chưa cạn", "未耗尽"),
      firstQiDryMs: null,
      wardQiSpent: 0,
      fatigueLabel: trFight(lang, "None", "Không", "无"),
      firstFatigueMs: null,
      evadesPlayer: 0,
      evadesFoe: 0,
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

  const takenByKind = new Map<string, { readonly label: string; readonly total: number }>();
  const takenByArt = new Map<string, number>();
  let totalTaken = 0;
  let totalDealt = 0;
  let firstHeavyMs: number | null = null;
  // Host telemetry is already per side; the row scan below only fills it in for playbacks without it.
  let firstQiDryMs: number | null = playerLook.first_qi_dry_ms ?? null;
  let firstFatigueMs: number | null = playerLook.first_fatigue_ms ?? null;
  let evadesPlayer = 0;
  let evadesFoe = 0;
  let lastFoeArtName = "";

  for (const row of playback.log_rows) {
    if (row.kind === "evade") {
      if (row.side === playerSide) evadesPlayer += 1;
      else evadesFoe += 1;
    } else if (row.kind === "fatigue" && row.side === playerSide && firstFatigueMs === null) {
      firstFatigueMs = row.t_ms;
    }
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
        const ch = resolveIncomingChannel(row, lang);
        const prevCh = takenByKind.get(ch.slug);
        takenByKind.set(ch.slug, { label: ch.label, total: (prevCh?.total ?? 0) + dealt });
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
  let topKindSlug = "untyped";
  let topKindLabel = trFight(lang, "Untyped", "Vô hệ", "无属性");
  let topKindVal = 0;
  for (const [slug, entry] of takenByKind) {
    if (entry.total > topKindVal) {
      topKindSlug = slug;
      topKindLabel = entry.label;
      topKindVal = entry.total;
    }
  }
  const kindShare = totalTaken > 0 ? Math.round((topKindVal / totalTaken) * 100) : 0;

  let topArt = lastFoeArtName || "";
  let topArtVal = 0;
  for (const [k, v] of takenByArt) {
    if (v > topArtVal) {
      topArt = k;
      topArtVal = v;
    }
  }
  const artShare = totalTaken > 0 ? Math.round((topArtVal / totalTaken) * 100) : 0;
  const wardQiSpent = Math.round(playerLook.ward_paid);
  const bulletOneIconId = resolveChannelSymbolId(topKindSlug);
  const copy = formatVerdictCopy({
    lang,
    ending: playback.ending,
    durSec,
    won,
    draw,
    playerName: playerLook.name,
    foeName: foeLook.name,
    kindShare,
    topKindLabel: prettyChannelSlug(topKindLabel),
    topArtLabel: topArt.length > 0 ? prettyChannelSlug(topArt) : trFight(lang, "None", "Không có", "无"),
    artShare,
    dealtFinal,
    takenFinal,
    firstQiDryMs,
    qiEnd: playerLook.qi_end,
    qiMax: playerLook.qi_max,
    firstHeavyMs,
  });

  const fatigueLabel =
    firstFatigueMs !== null
      ? trFight(
          lang,
          `Started at ${(firstFatigueMs / 1000).toFixed(1)} s`,
          `Bắt đầu ở ${(firstFatigueMs / 1000).toFixed(1)}s`,
          `始于 ${(firstFatigueMs / 1000).toFixed(1)} 秒`,
        )
      : trFight(lang, "None", "Không", "无");

  return {
    ...copy,
    won,
    draw,
    durationSec: durSec,
    bulletOneElem: topKindSlug,
    bulletOneIconId,
    topArtId: topArt,
    firstQiDryMs,
    wardQiSpent,
    fatigueLabel,
    firstFatigueMs,
    evadesPlayer,
    evadesFoe,
  };
}
