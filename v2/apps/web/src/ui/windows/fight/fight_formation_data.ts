/**
 * Pure Formation Board preview derivation for Fight Arena bottom bays (`V06` P1-6, `W21-06-02`).
 *
 * Strictly honest telemetry:
 * - Side A renders its real `FormationBoardView` slot count without truncating or padding
 *   fake locked `L2..L4` nodes, visually distinguishing unlocked-empty vs locked slots,
 *   and deriving fill % and power readout strictly from `FormationBoardView`.
 * - Side B renders strictly from observed `log_rows` arts under an honest `"Observed Arts"`
 *   label with ZERO fabricated formation name (`"Three Flowers at the Crown"`), fake crown
 *   topology, fake hub, fake polarities, or fake `laid 100 %`.
 */

import type { FightPlaybackView, FormationBoardView } from "@ttd/bridge-types";
import type { SupportedUiLocale } from "../../../l10n/ui_text.js";
import { trFight } from "./fight_l10n.js";

export interface MiniFormationNode {
  readonly id: number;
  readonly artId: string | null;
  readonly artName?: string;
  readonly polarity: string;
  readonly condition?: string;
  readonly label: string;
  readonly feedsTo: readonly number[];
  readonly locked?: boolean;
  readonly isHub?: boolean;
}

export interface MiniFormationPreview {
  readonly name: string;
  readonly badgeText: string;
  readonly powerBadgeText: string;
  readonly fillPct: number;
  readonly filledCount: number;
  readonly totalSlots: number;
  readonly observedOnly: boolean;
  readonly nodes: readonly MiniFormationNode[];
}

function prettyFormationSlug(raw: string): string {
  const cleaned = raw.trim();
  if (!cleaned) return "Formation";
  const hasNonAscii = Array.from(cleaned).some((ch) => (ch.codePointAt(0) ?? 0) > 0x7f);
  if (hasNonAscii && !/[_-]/.test(cleaned)) return cleaned.replace(/\s+/g, " ");
  return cleaned
    .replace(/[_-]+/g, " ")
    .replace(/\s+/g, " ")
    .split(" ")
    .map((word) => (word.length > 0 ? word.slice(0, 1).toLocaleUpperCase() + word.slice(1) : word))
    .join(" ");
}

/**
 * Returns honest display nodes for `MiniFormationBoard` (`W21-06-02`):
 * - Never fabricates a 3-node crown + locked `L2` hub for Side B.
 * - Never truncates past 4 slots or pads fake locked slots on Side A.
 */
export function buildFormationDisplayNodes(
  preview: MiniFormationPreview,
  side: "A" | "B",
): readonly MiniFormationNode[] {
  if (side === "B" || preview.observedOnly) {
    return preview.nodes.map((n) => ({
      ...n,
      polarity: "",
      feedsTo: [],
      locked: false,
      isHub: false,
    }));
  }
  return preview.nodes.map((n) => ({ ...n }));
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
    const totalSlots = board.slots.length;
    const filled = board.slots.filter((s) => s.art_id !== null && s.art_id.length > 0).length;
    const fillPct = Math.round((filled / Math.max(1, totalSlots)) * 100);
    const reservePct = Math.round(board.qi_reserve_share * 100);
    const fuelLt = Math.round(board.stone_fuel_cost);
    const slotCount = activeDiag?.slot_count ?? totalSlots;
    const diagramLocked = activeDiag !== undefined && !activeDiag.unlocked;
    const nodes: MiniFormationNode[] = board.slots.map((s) => {
      const isFilled = s.art_id !== null && s.art_id.length > 0;
      const isLocked = diagramLocked || s.slot_index >= slotCount;
      const fullArtName = s.art_name && s.art_name.trim().length > 0
        ? s.art_name.trim()
        : s.art_id
          ? prettyFormationSlug(s.art_id)
          : "";
      return {
        id: s.slot_index,
        artId: isFilled ? s.art_id : null,
        artName: fullArtName,
        polarity: s.polarity,
        condition: s.condition ?? "",
        label: isFilled
          ? fullArtName.slice(0, 6)
          : isLocked
            ? `L${s.slot_index + 1}`
            : trFight(lang, "Open", "Trống", "空"),
        feedsTo: s.feeds_to.filter((t) => t >= 0 && t < totalSlots),
        locked: isLocked,
      };
    });
    return {
      name: activeDiag?.name ?? prettyFormationSlug(board.active_diagram_id ?? "Formation"),
      badgeText: trFight(
        lang,
        `Nodes ${filled}/${totalSlots} · Fuel ${fuelLt} · Qi ${reservePct}%`,
        `Nút ${filled}/${totalSlots} · Đá ${fuelLt} · Linh ${reservePct}%`,
        `阵眼 ${filled}/${totalSlots} · 耗石 ${fuelLt} · 留灵 ${reservePct}%`,
      ),
      powerBadgeText: trFight(
        lang,
        `Slots ${filled}/${totalSlots} · Qi ${reservePct}%`,
        `Ô ${filled}/${totalSlots} · Dự trữ ${reservePct}%`,
        `阵眼 ${filled}/${totalSlots} · 留灵 ${reservePct}%`,
      ),
      fillPct,
      filledCount: filled,
      totalSlots,
      observedOnly: false,
      nodes,
    };
  }

  const artsSeen: string[] = [];
  for (const row of playback?.log_rows ?? []) {
    if (row.side === side && row.kind === "art" && row.name.length > 0 && !artsSeen.includes(row.name)) {
      artsSeen.push(row.name);
      if (artsSeen.length >= 6) break;
    }
  }
  const hasObserved = artsSeen.length > 0;
  return {
    name: hasObserved
      ? trFight(lang, "Observed Arts", "Pháp thuật đã thi triển", "已见法术")
      : trFight(lang, "No Observed Arts", "Chưa thấy pháp thuật", "未见法术"),
    badgeText: hasObserved
      ? trFight(lang, `${artsSeen.length} arts observed`, `${artsSeen.length} pháp thuật đã thấy`, `已见 ${artsSeen.length} 术`)
      : trFight(lang, "None observed yet", "Chưa ghi nhận chiêu thức", "暂未观测到招式"),
    powerBadgeText: hasObserved
      ? trFight(lang, `${artsSeen.length} observed`, `Đã thấy ${artsSeen.length}`, `已见 ${artsSeen.length} 术`)
      : trFight(lang, "Unobserved", "Chưa rõ", "未知"),
    fillPct: 0,
    filledCount: artsSeen.length,
    totalSlots: artsSeen.length,
    observedOnly: true,
    nodes: artsSeen.map((artId, idx) => {
      const display = prettyFormationSlug(artId);
      return {
        id: idx,
        artId,
        artName: display,
        polarity: "",
        condition: "",
        label: display.slice(0, 6),
        feedsTo: [],
        locked: false,
      };
    }),
  };
}
