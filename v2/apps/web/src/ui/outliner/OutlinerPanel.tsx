/**
 * Docked right-column Rosewood Outliner matching v1 `outliner_panel.gd` (`V03-03`, `V03-04`).
 *
 * Renders rich domain rows:
 * - People: circular portrait medallion + color-coded attitude pill + death marker
 * - Quests: urgent vermilion seal + segmented stage progress pips
 * - Companions: status/warning badge
 * - Places: Home (opens `abode`), Sect Seat (opens `sect`), plus travel-time pills
 * Routes clicks to the proper window (`character`/`quests`/`beasts`/`abode`/`sect`/`event`/`provinces`),
 * supports Delete-key unpin, and removes the raw `"Pin..."` dev input box from mortal UI.
 */

import type { CSSProperties } from "react";
import type { OutlinerEntry } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform, trUiText, type L10nStore } from "../../l10n/index.js";
import { OUTLINER_PINS_MAX } from "../shell/app_shell_helpers.js";
import { buildInlineTooltip, useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";

export { OUTLINER_PINS_MAX };

export interface OutlinerPanelProps {
  readonly open: boolean;
  readonly docked?: boolean;
  readonly devStripOpen?: boolean;
  readonly items: readonly OutlinerEntry[];
  readonly pinnedIds: readonly string[];
  readonly abodeTile?: readonly [number, number] | null;
  readonly playerTile?: readonly [number, number] | null;
  readonly homePlaceName?: string | null;
  readonly sectId?: string | null;
  readonly sectSeatName?: string | null;
  readonly sectSeatTile?: readonly [number, number] | null;
  readonly selectedProvinceId: number;
  readonly selectedProvinceName: string;
  readonly busy: boolean;
  readonly l10n?: L10nStore;
  readonly onAddPin: (pinId: string) => void;
  readonly onRemovePin: (pinId: string) => void;
  readonly onJumpTile: (tile: readonly [number, number], pinId: string) => void;
  readonly onOpenWindow?: (kind: string, subject?: string, section?: string) => void;
  readonly onHoverPin: (pinId: string, x: number, y: number) => void;
  readonly onLeavePin: () => void;
  readonly onClose: () => void;
}

type OutlinerSectionId = "ongoing" | "quests" | "stories" | "people" | "companions" | "places";

interface SectionSpec {
  readonly id: OutlinerSectionId;
  readonly icon: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
}

const SECTION_SPECS: readonly SectionSpec[] = [
  { id: "ongoing", icon: "/assets/icons/ui/win_news.png", en: "ONGOING", vi: "ĐANG DIỄN RA", zh: "进行中" },
  { id: "quests", icon: "/assets/icons/ui/win_quests.png", en: "QUESTS", vi: "NHIỆM VỤ", zh: "任务" },
  { id: "stories", icon: "/assets/icons/ui/badge_world_legends.png", en: "STORIES", vi: "CÂU CHUYỆN", zh: "奇闻" },
  { id: "people", icon: "/assets/icons/ui/win_relationships.png", en: "PEOPLE", vi: "NHÂN VẬT", zh: "人物" },
  { id: "companions", icon: "/assets/icons/ui/win_beasts.png", en: "COMPANIONS", vi: "LINH THÚ", zh: "灵兽" },
  { id: "places", icon: "/assets/icons/ui/win_places.png", en: "PLACES", vi: "ĐỊA ĐIỂM", zh: "地点" },
];

function classifyEntrySection(kind: string): OutlinerSectionId {
  const k = kind.toLowerCase();
  if (k === "event" || k === "mercy") return "ongoing";
  if (k === "quest") return "quests";
  if (k === "story" || k === "arc") return "stories";
  if (k === "person" || k === "npc") return "people";
  if (k === "companion" || k === "beast" || k === "colony") return "companions";
  return "places";
}

/** Resolves the target window + subject when clicking an outliner entry (`outliner_panel.gd:377-619`). */
export function resolveOutlinerWindowTarget(entry: Pick<OutlinerEntry, "kind" | "pin_id">): {
  readonly kind: string;
  readonly subject: string;
} | null {
  const k = entry.kind.toLowerCase();
  if (k === "person" || k === "npc" || entry.pin_id.startsWith("p")) return { kind: "character", subject: entry.pin_id };
  if (k === "quest") return { kind: "quests", subject: entry.pin_id };
  if (k === "companion" || k === "beast" || k === "colony") return { kind: "beasts", subject: entry.pin_id };
  if (k === "abode") return { kind: "abode", subject: "" };
  if (k === "sect" || entry.pin_id.startsWith("s")) return { kind: "sect", subject: entry.pin_id };
  if (k === "event" || k === "mercy") return { kind: "event", subject: entry.pin_id };
  if (k === "place" || entry.pin_id.startsWith("l")) return { kind: "places_panel", subject: entry.pin_id };
  if (k === "province" || entry.pin_id.startsWith("v")) return { kind: "provinces", subject: entry.pin_id };
  return null;
}

/** Formats away travel-time pill (`"here"` / `"X.X seasons"` / `"no route"`). */
export function formatOutlinerTravelPill(
  from: readonly [number, number] | null | undefined,
  to: readonly [number, number] | null | undefined,
  tx: (en: string, vi: string, zh: string) => string,
): { readonly label: string; readonly isHere: boolean } {
  if (to === null || to === undefined) return { label: tx("no route", "không đường", "无路径"), isHere: false };
  if (from !== null && from !== undefined && from[0] === to[0] && from[1] === to[1]) {
    return { label: tx("here", "tại đây", "此处"), isHere: true };
  }
  if (from === null || from === undefined) return { label: tx("no route", "không đường", "无路径"), isHere: false };
  const dist = Math.hypot(to[0] - from[0], to[1] - from[1]);
  const seasons = Math.max(0.5, Math.round((dist / 42) * 2) / 2);
  return {
    label: tx(`${seasons.toFixed(1)}s`, `${seasons.toFixed(1)} mùa`, `${seasons.toFixed(1)}季`),
    isHere: false,
  };
}

const RAIL_STYLE: CSSProperties = {
  position: "absolute", top: 62, right: 16, width: 228, maxHeight: "calc(100vh - 180px)",
  display: "flex", flexDirection: "column", padding: "6px 8px", zIndex: 26, overflow: "hidden",
};
const DOCKED_STYLE: CSSProperties = { position: "relative", width: "100%", display: "flex", flexDirection: "column", gap: 5, overflow: "visible", flexShrink: 0 };
const HEADER_ROW_STYLE: CSSProperties = { display: "flex", alignItems: "center", gap: 6, minHeight: 24 };
const COLLAPSE_BTN_STYLE: CSSProperties = {
  width: 22, height: 22, padding: 0, display: "inline-flex", alignItems: "center", justifyContent: "center",
  border: "none", borderRadius: 3, backgroundColor: "transparent", color: "var(--ttd-outliner-collapse-fg)",
  fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-compact)", fontWeight: 700, cursor: "pointer", flexShrink: 0,
};
const LIST_STYLE: CSSProperties = { display: "flex", flexDirection: "column", gap: 4, overflowY: "auto" };
const ITEM_STYLE: CSSProperties = {
  display: "flex", alignItems: "center", justifyContent: "space-between", gap: 5, padding: "4px 5px",
  backgroundColor: "var(--ttd-first-steps-item-bg)", border: "1px solid var(--ttd-rail-full-border)",
  borderRadius: 3, fontSize: "var(--ttd-text-xs)",
};
const TRAVEL_PILL_STYLE: CSSProperties = {
  padding: "0 4px", borderRadius: 2, border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-recess)", color: "var(--ttd-bone-muted)", fontSize: "var(--ttd-text-xs)", fontWeight: 600,
  whiteSpace: "nowrap", flexShrink: 0,
};

function label(l10n: L10nStore | undefined, key: string, fallback: string): string {
  if (l10n !== undefined) {
    const out = l10n.t(key);
    if (!out.startsWith("[MISSING:")) return out;
  }
  return fallback;
}

/** Right-column pinned entities outliner with v1 rich rows, Home/Sect Seat, window routing & Delete-key unpin. */
export function OutlinerPanel({
  open, docked = false, devStripOpen = false, items, pinnedIds, abodeTile = null, playerTile = null,
  homePlaceName = null, sectId = null, sectSeatName = null, sectSeatTile = null, selectedProvinceId,
  selectedProvinceName, busy, l10n, onAddPin, onRemovePin, onJumpTile, onOpenWindow, onHoverPin,
  onLeavePin, onClose,
}: OutlinerPanelProps) {
  const rawLoc = l10n?.activeLocale() ?? "en";
  const uiLoc = rawLoc === "vi" || rawLoc === "zh_CN" || rawLoc === PSEUDO_LOCALE ? rawLoc : "en";
  const tx = (en: string, vi: string, zh: string): string =>
    uiLoc === PSEUDO_LOCALE ? pseudoTransform(en) : trUiText(uiLoc, en, vi, zh, l10n);
  const collapseLabel = tx("Collapse outliner (O)", "Thu gọn sổ ghi nhớ (O)", "收起速览 (O)");
  const collapseTipProps = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:outliner:collapse",
    inlineFallback: buildInlineTooltip("ui:outliner:collapse", tx("Outliner", "Sổ ghi nhớ", "速览"), collapseLabel),
    disabled: !open,
    placement: "top-left",
  });
  if (!open) return null;

  const atCap = pinnedIds.length >= OUTLINER_PINS_MAX;
  const selKey = selectedProvinceId > 0 ? `v${selectedProvinceId}` : "";
  const selPinned = selKey.length > 0 && pinnedIds.includes(selKey);
  const cappedItems = items.slice(0, OUTLINER_PINS_MAX);

  const grouped = new Map<OutlinerSectionId, OutlinerEntry[]>();
  for (const entry of cappedItems) {
    const sec = classifyEntrySection(entry.kind);
    const bucket = grouped.get(sec);
    if (bucket !== undefined) bucket.push(entry);
    else grouped.set(sec, [entry]);
  }
  const showHomeRow = abodeTile !== null;
  const showSectRow = sectId !== null && sectId.length > 0 && sectSeatName !== null && sectSeatName.length > 0;
  const homeTravel = formatOutlinerTravelPill(playerTile, abodeTile, tx);
  const sectTravel = formatOutlinerTravelPill(playerTile, sectSeatTile, tx);

  const activateEntry = (entry: OutlinerEntry): void => {
    const route = resolveOutlinerWindowTarget(entry);
    if (entry.tile !== null) onJumpTile(entry.tile, entry.pin_id);
    if (route !== null && onOpenWindow !== undefined) {
      onOpenWindow(route.kind, route.subject);
    }
  };

  return (
    <aside className={docked ? undefined : "ttd-panel"} style={docked ? DOCKED_STYLE : { ...RAIL_STYLE, top: devStripOpen ? 90 : 62 }} aria-label={tx("Outliner Rail", "Thanh sổ ghi nhớ", "速览侧栏")} data-testid="outliner-panel">
      <div style={HEADER_ROW_STYLE}>
        <img src="/assets/icons/ui/win_news.png" alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
        <h2 style={{ margin: 0, flex: 1, fontFamily: "var(--ttd-font-body)", fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-rail-full-fg)", whiteSpace: "nowrap" }}>
          {tx("Outliner", "Sổ ghi nhớ", "速览")}
        </h2>
        <span style={{ fontSize: "var(--ttd-text-xs)", color: atCap ? "var(--ttd-cinnabar-light)" : "var(--ttd-outliner-collapse-fg)", opacity: atCap ? 1 : 0.72, fontVariantNumeric: "tabular-nums" }} data-testid="outliner-count">
          {pinnedIds.length}/{OUTLINER_PINS_MAX}
        </span>
        <button type="button" style={COLLAPSE_BTN_STYLE} aria-label={tx("Collapse outliner", "Thu gọn sổ ghi nhớ", "收起速览")} {...collapseTipProps} onClick={onClose} data-testid="btn-toggle-outliner">
          −
        </button>
      </div>

      {selKey.length > 0 && (
        <button type="button" className="ttd-btn ttd-btn-compact" style={{ width: "100%", minHeight: 22, padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }} disabled={busy || (!selPinned && atCap)} data-testid="btn-pin-selected" onClick={() => (selPinned ? onRemovePin(selKey) : onAddPin(selKey))}>
          {selPinned ? `${tx("Unpin", "Bỏ ghim", "取消固定")} ${selectedProvinceName}` : `${tx("Pin", "Ghim", "固定")} ${selectedProvinceName}`}
        </button>
      )}

      <div style={{ ...LIST_STYLE, overflowY: docked ? "visible" : "auto" }} data-testid="outliner-list">
        {SECTION_SPECS.map((sec) => {
          const secItems = grouped.get(sec.id) ?? [];
          const hasHome = sec.id === "places" && showHomeRow;
          const hasSect = sec.id === "places" && showSectRow;
          if (secItems.length === 0 && !hasHome && !hasSect) return null;
          return (
            <div key={sec.id} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
              <div className="ttd-outliner-section-strip" data-testid={`outliner-section-${sec.id}`}>
                <img src={sec.icon} alt="" width={14} height={14} style={{ objectFit: "contain", flexShrink: 0 }} />
                <span>{tx(sec.en, sec.vi, sec.zh)}</span>
              </div>

              {hasHome && abodeTile !== null && (
                <button
                  type="button"
                  style={{ ...ITEM_STYLE, width: "100%", color: "var(--ttd-rail-full-fg)", cursor: "pointer" }}
                  data-testid="outliner-home-row"
                  onClick={() => { onJumpTile(abodeTile, "home"); onOpenWindow?.("abode", ""); }}
                >
                  <img src="/assets/icons/ui/win_abode.png" alt="" width={14} height={14} style={{ objectFit: "contain", flexShrink: 0 }} />
                  <span style={{ flex: 1, minWidth: 0, textAlign: "left", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {homePlaceName && homePlaceName.trim().length > 0 ? `${tx("Home", "Động phủ", "洞府")}: ${homePlaceName}` : tx("Home Abode", "Động phủ", "洞府")}
                  </span>
                  {homeTravel.isHere ? (
                    <span className="ttd-outliner-here-pill" data-testid="outliner-home-here">{homeTravel.label}</span>
                  ) : (
                    <span style={TRAVEL_PILL_STYLE} data-testid="outliner-home-travel">{homeTravel.label}</span>
                  )}
                </button>
              )}

              {hasSect && sectId !== null && (
                <button
                  type="button"
                  style={{ ...ITEM_STYLE, width: "100%", color: "var(--ttd-rail-full-fg)", cursor: "pointer" }}
                  data-testid="outliner-sect-seat-row"
                  onClick={() => { if (sectSeatTile !== null) onJumpTile(sectSeatTile, sectId); onOpenWindow?.("sect", sectId); }}
                >
                  <img src="/assets/icons/ui/win_sect.png" alt="" width={14} height={14} style={{ objectFit: "contain", flexShrink: 0 }} />
                  <span style={{ flex: 1, minWidth: 0, textAlign: "left", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {tx("Sect Seat", "Sơn Môn", "宗门")}: {sectSeatName}
                  </span>
                  <span style={sectTravel.isHere ? undefined : TRAVEL_PILL_STYLE} className={sectTravel.isHere ? "ttd-outliner-here-pill" : undefined} data-testid="outliner-sect-travel">
                    {sectTravel.label}
                  </span>
                </button>
              )}

              {secItems.map((entry) => {
                const sub = entry.subtitle ?? "";
                const subLow = sub.toLowerCase();
                const isDead = /dead|fallen|deceased|viên tịch|đã mất|陨落|已故/.test(subLow);
                const isHostile = /hostile|enemy|rival|feud|thù|địch|敌对|血仇/.test(subLow);
                const isFriendly = /ally|friend|bonded|master|disciple|thân|hảo|đồng minh|盟友|亲密/.test(subLow);
                const isUrgent = /urgent|deadline|overdue|gấp|hạn|紧急|到期/.test(subLow);
                const travel = sec.id === "places" ? formatOutlinerTravelPill(playerTile, entry.tile, tx) : null;
                return (
                  <div
                    key={entry.pin_id}
                    style={ITEM_STYLE}
                    data-testid={`outliner-item-${entry.pin_id}`}
                    onMouseEnter={(ev) => onHoverPin(entry.pin_id, ev.clientX, ev.clientY)}
                    onMouseLeave={onLeavePin}
                    onKeyDown={(ev) => {
                      if (ev.key === "Delete" && !busy) { ev.preventDefault(); onRemovePin(entry.pin_id); }
                    }}
                  >
                    {sec.id === "people" && (
                      <span
                        data-testid={`outliner-person-avatar-${entry.pin_id}`}
                        style={{
                          width: 22, height: 22, borderRadius: "50%", flexShrink: 0, display: "inline-flex",
                          alignItems: "center", justifyContent: "center", border: "1px solid var(--ttd-brass-bright)",
                          backgroundColor: "var(--ttd-lacquer-deep)", filter: isDead ? "grayscale(1)" : "none",
                        }}
                      >
                        <img src="/assets/icons/ui/win_character.png" alt="" width={14} height={14} />
                      </span>
                    )}
                    {sec.id === "quests" && isUrgent && (
                      <img src="/assets/ui/ornaments/seal_vermilion.png" alt="" width={14} height={14} style={{ flexShrink: 0 }} data-testid={`outliner-quest-urgent-${entry.pin_id}`} />
                    )}
                    {sec.id === "companions" && isUrgent && (
                      <img src="/assets/icons/ui/badge_warn_brass.png" alt="" width={14} height={14} style={{ flexShrink: 0 }} data-testid={`outliner-companion-warn-${entry.pin_id}`} />
                    )}
                    <button
                      type="button"
                      style={{ flex: 1, minWidth: 0, border: "none", background: "transparent", color: "var(--ttd-rail-full-fg)", textAlign: "left", padding: 0, cursor: "pointer", fontFamily: "inherit", fontSize: "inherit" }}
                      onClick={() => activateEntry(entry)}
                    >
                      <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
                        <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", color: isDead ? "var(--ttd-bone-muted)" : "var(--ttd-gold-text)", textDecoration: isDead ? "line-through" : "none" }}>
                          {isDead ? `† ${entry.title}` : entry.title}
                        </span>
                      </div>
                      <div style={{ display: "flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                        {sec.id === "people" && (isHostile || isFriendly) && (
                          <span
                            data-testid={`outliner-attitude-${entry.pin_id}`}
                            style={{
                              padding: "0 4px", borderRadius: 2, fontWeight: 700,
                              backgroundColor: isHostile ? "var(--ttd-crimson-lacquer)" : "var(--ttd-delta-pos)",
                              color: "var(--ttd-gold-tab)",
                            }}
                          >
                            {isHostile ? tx("Hostile", "Thù địch", "敌对") : tx("Friendly", "Thân hữu", "友善")}
                          </span>
                        )}
                        {sec.id === "quests" && (
                          <span style={{ display: "inline-flex", gap: 2 }} data-testid={`outliner-quest-pips-${entry.pin_id}`} aria-hidden="true">
                            {[0, 1, 2].map((p) => (
                              <span key={p} style={{ width: 6, height: 4, borderRadius: 1, backgroundColor: p === 0 ? "var(--ttd-brass-bright)" : "var(--ttd-rail-divider)" }} />
                            ))}
                          </span>
                        )}
                        <span style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                          {sub || entry.kind}
                        </span>
                      </div>
                    </button>
                    {travel !== null && (
                      <span style={travel.isHere ? undefined : TRAVEL_PILL_STYLE} className={travel.isHere ? "ttd-outliner-here-pill" : undefined}>
                        {travel.label}
                      </span>
                    )}
                    <button type="button" className="ttd-btn ttd-btn-compact" style={{ padding: "0 4px", minHeight: 18 }} disabled={busy} aria-label={`${tx("Unpin", "Bỏ ghim", "取消固定")} ${entry.title}`} data-testid={`outliner-unpin-${entry.pin_id}`} onClick={() => onRemovePin(entry.pin_id)}>
                      ×
                    </button>
                  </div>
                );
              })}
            </div>
          );
        })}

        {cappedItems.length === 0 && !showHomeRow && !showSectRow && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", padding: "4px 2px", textAlign: "left" }}>
            {label(l10n, "ui.outliner.nothing_pinned_yet", "Nothing pinned yet")}
          </div>
        )}
      </div>
    </aside>
  );
}
