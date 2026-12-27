/**
 * Docked right-column Rosewood Outliner matching v1 `outliner_panel.gd` (`V03-03`, `V03-04`, `V03-15`).
 *
 * When mounted inside `RightRailStack` (`docked={true}`), renders directly beneath `FirstStepsCard`
 * inside the unified `228px` right plate with `win_news.png` + `"Outliner"` + `"−"` header,
 * grouped `#1A100A` section strips (`ONGOING`, `QUESTS`, `STORIES`, `PEOPLE`, `COMPANIONS`,
 * `PLACES` + `Home` `[here]` pill), `"Nothing pinned yet"`, and a razor-thin recessed pin bar.
 *
 * Persists pin additions/removals via `Command::UpdateFrontend` (`<= 12` cap, `ADR-0007`) and
 * preserves all E2E `data-testid`s & `aria-label="Pin ID"`.
 */

import { useRef, useState, type CSSProperties } from "react";
import type { OutlinerEntry } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform, trUiText, type L10nStore } from "../../l10n/index.js";
import { UncontrolledTextInput } from "../input/index.js";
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
  readonly selectedProvinceId: number;
  readonly selectedProvinceName: string;
  readonly busy: boolean;
  readonly l10n?: L10nStore;
  readonly onAddPin: (pinId: string) => void;
  readonly onRemovePin: (pinId: string) => void;
  readonly onJumpTile: (tile: readonly [number, number], pinId: string) => void;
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

const RAIL_STYLE: CSSProperties = {
  position: "absolute",
  top: 62,
  right: 16,
  width: 228,
  maxHeight: "calc(100vh - 180px)",
  display: "flex",
  flexDirection: "column",
  padding: "6px 8px",
  zIndex: 26,
  overflow: "hidden",
};

const DOCKED_STYLE: CSSProperties = {
  position: "relative",
  width: "100%",
  display: "flex",
  flexDirection: "column",
  gap: 5,
  overflow: "visible",
  flexShrink: 0,
};

const HEADER_ROW_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 6,
  minHeight: 24,
};

const COLLAPSE_BTN_STYLE: CSSProperties = {
  width: 22,
  height: 22,
  padding: 0,
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  border: "none",
  borderRadius: 3,
  backgroundColor: "transparent",
  color: "var(--ttd-outliner-collapse-fg)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 700,
  cursor: "pointer",
  flexShrink: 0,
};

const LIST_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 4,
  overflowY: "auto",
};

const ITEM_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 5,
  padding: "3px 5px",
  backgroundColor: "var(--ttd-first-steps-item-bg)",
  border: "1px solid var(--ttd-rail-full-border)",
  borderRadius: 3,
  fontSize: "var(--ttd-text-xs)",
};

const FOOTER_BAR_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 3,
  marginTop: 2,
  padding: "1px 2px",
  borderRadius: 3,
  backgroundColor: "var(--ttd-outliner-heading-bg)",
  border: "1px solid var(--ttd-rail-divider)",
};

function label(l10n: L10nStore | undefined, key: string, fallback: string): string {
  if (l10n !== undefined) {
    const out = l10n.t(key);
    if (!out.startsWith("[MISSING:")) {
      return out;
    }
  }
  return fallback;
}

function sameTile(
  a: readonly [number, number] | null | undefined,
  b: readonly [number, number] | null | undefined,
): boolean {
  return a !== null && a !== undefined && b !== null && b !== undefined && a[0] === b[0] && a[1] === b[1];
}

/** Right-column pinned entities outliner with v1 section strips, Home row & `<= 12` cap. */
export function OutlinerPanel({
  open,
  docked = false,
  devStripOpen = false,
  items,
  pinnedIds,
  abodeTile = null,
  playerTile = null,
  homePlaceName = null,
  selectedProvinceId,
  selectedProvinceName,
  busy,
  l10n,
  onAddPin,
  onRemovePin,
  onJumpTile,
  onHoverPin,
  onLeavePin,
  onClose,
}: OutlinerPanelProps) {
  const [draftPin, setDraftPin] = useState("");
  const pinInputRef = useRef<HTMLInputElement | null>(null);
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
  if (!open) {
    return null;
  }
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
  const isAtHome = showHomeRow && sameTile(playerTile, abodeTile);

  const submitPin = (rawVal?: string): void => {
    const clean = (rawVal ?? pinInputRef.current?.value ?? draftPin).trim();
    if (clean.length === 0 || atCap || busy) {
      return;
    }
    onAddPin(clean);
    setDraftPin("");
    if (pinInputRef.current !== null) {
      pinInputRef.current.value = "";
    }
  };

  return (
    <aside
      className={docked ? undefined : "ttd-panel"}
      style={docked ? DOCKED_STYLE : { ...RAIL_STYLE, top: devStripOpen ? 90 : 62 }}
      aria-label={tx("Outliner Rail", "Thanh sổ ghi nhớ", "速览侧栏")}
      data-testid="outliner-panel"
    >
      <div style={HEADER_ROW_STYLE}>
        <img
          src="/assets/icons/ui/win_news.png"
          alt=""
          width={16}
          height={16}
          style={{ objectFit: "contain", flexShrink: 0 }}
        />
        <h2
          style={{
            margin: 0,
            flex: 1,
            fontFamily: "var(--ttd-font-body)",
            fontSize: "var(--ttd-text-compact)",
            fontWeight: 700,
            color: "var(--ttd-rail-full-fg)",
            whiteSpace: "nowrap",
          }}
        >
          {tx("Outliner", "Sổ ghi nhớ", "速览")}
        </h2>
        <span
          style={{
            fontSize: "var(--ttd-text-xs)",
            color: atCap ? "var(--ttd-cinnabar-light)" : "var(--ttd-outliner-collapse-fg)",
            opacity: atCap ? 1 : 0.72,
            fontVariantNumeric: "tabular-nums",
          }}
          data-testid="outliner-count"
        >
          {pinnedIds.length}/{OUTLINER_PINS_MAX}
        </span>
        <button
          type="button"
          style={COLLAPSE_BTN_STYLE}
          aria-label={tx("Collapse outliner", "Thu gọn sổ ghi nhớ", "收起速览")}
          {...collapseTipProps}
          onClick={onClose}
          data-testid="btn-toggle-outliner"
        >
          −
        </button>
      </div>

      {selKey.length > 0 && (
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ width: "100%", minHeight: 22, padding: "1px 6px", fontSize: "var(--ttd-text-xs)" }}
          disabled={busy || (!selPinned && atCap)}
          data-testid="btn-pin-selected"
          onClick={() => (selPinned ? onRemovePin(selKey) : onAddPin(selKey))}
        >
          {selPinned
            ? `${tx("Unpin", "Bỏ ghim", "取消固定")} ${selectedProvinceName}`
            : `${tx("Pin", "Ghim", "固定")} ${selectedProvinceName}`}
        </button>
      )}

      <div style={{ ...LIST_STYLE, overflowY: docked ? "visible" : "auto" }} data-testid="outliner-list">
        {SECTION_SPECS.map((sec) => {
          const secItems = grouped.get(sec.id) ?? [];
          const hasHome = sec.id === "places" && showHomeRow;
          if (secItems.length === 0 && !hasHome) {
            return null;
          }
          return (
            <div key={sec.id} style={{ display: "flex", flexDirection: "column", gap: 3 }}>
              <div className="ttd-outliner-section-strip" data-testid={`outliner-section-${sec.id}`}>
                <img src={sec.icon} alt="" width={14} height={14} style={{ objectFit: "contain", flexShrink: 0 }} />
                <span>{tx(sec.en, sec.vi, sec.zh)}</span>
              </div>

              {hasHome && abodeTile !== null && (
                <button
                  type="button"
                  style={{
                    ...ITEM_STYLE,
                    width: "100%",
                    color: "var(--ttd-rail-full-fg)",
                    cursor: "pointer",
                  }}
                  data-testid="outliner-home-row"
                  onClick={() => onJumpTile(abodeTile, "home")}
                >
                  <img
                    src="/assets/icons/ui/win_abode.png"
                    alt=""
                    width={14}
                    height={14}
                    style={{ objectFit: "contain", flexShrink: 0 }}
                  />
                  <span
                    style={{
                      flex: 1,
                      minWidth: 0,
                      textAlign: "left",
                      overflow: "hidden",
                      textOverflow: "ellipsis",
                      whiteSpace: "nowrap",
                    }}
                  >
                    {homePlaceName && homePlaceName.trim().length > 0
                      ? `${tx("Home", "Động phủ", "洞府")}: ${homePlaceName}`
                      : tx("Home Abode", "Động phủ", "洞府")}
                  </span>
                  {isAtHome && (
                    <span className="ttd-outliner-here-pill" data-testid="outliner-home-here">
                      {tx("here", "tại đây", "此处")}
                    </span>
                  )}
                </button>
              )}

              {secItems.map((entry) => (
                <div
                  key={entry.pin_id}
                  style={ITEM_STYLE}
                  data-testid={`outliner-item-${entry.pin_id}`}
                  onMouseEnter={(ev) => onHoverPin(entry.pin_id, ev.clientX, ev.clientY)}
                  onMouseLeave={onLeavePin}
                >
                  <button
                    type="button"
                    style={{
                      flex: 1,
                      minWidth: 0,
                      border: "none",
                      background: "transparent",
                      color: "var(--ttd-rail-full-fg)",
                      textAlign: "left",
                      padding: 0,
                      cursor: entry.tile !== null ? "pointer" : "default",
                      fontFamily: "inherit",
                      fontSize: "inherit",
                    }}
                    onClick={() => {
                      if (entry.tile !== null) {
                        onJumpTile(entry.tile, entry.pin_id);
                      }
                    }}
                  >
                    <div
                      style={{
                        overflow: "hidden",
                        textOverflow: "ellipsis",
                        whiteSpace: "nowrap",
                        color: "var(--ttd-gold-text)",
                      }}
                    >
                      {entry.title}
                    </div>
                    <div
                      style={{
                        fontSize: "var(--ttd-text-xs)",
                        color: "var(--ttd-bone-muted)",
                        overflow: "hidden",
                        textOverflow: "ellipsis",
                        whiteSpace: "nowrap",
                      }}
                    >
                      {entry.subtitle ?? entry.kind}
                    </div>
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    style={{ padding: "0 4px", minHeight: 18 }}
                    disabled={busy}
                    aria-label={`${tx("Unpin", "Bỏ ghim", "取消固定")} ${entry.title}`}
                    data-testid={`outliner-unpin-${entry.pin_id}`}
                    onClick={() => onRemovePin(entry.pin_id)}
                  >
                    ×
                  </button>
                </div>
              ))}
            </div>
          );
        })}

        {cappedItems.length === 0 && (
          <div
            style={{
              fontSize: "var(--ttd-text-xs)",
              color: "var(--ttd-bone-muted)",
              padding: "4px 2px",
              textAlign: "left",
            }}
          >
            {label(l10n, "ui.outliner.nothing_pinned_yet", "Nothing pinned yet")}
          </div>
        )}
      </div>

      {/* Ultra-slim recessed pin footer preserving E2E Pin ID & btn-add-pin contracts */}
      <div style={FOOTER_BAR_STYLE}>
        <UncontrolledTextInput
          inputRef={pinInputRef}
          placeholder={tx("Pin...", "Ghim...", "固定...")}
          ariaLabel={tx("Pin ID", "Mã ghim", "固定编号")}
          maxLengthCommit={48}
          onRawInput={(raw) => setDraftPin(raw.trim())}
          onEnterCommit={(val) => submitPin(val)}
          className="ttd-outliner-input ttd-outliner-pin-input"
        />
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          style={{ flex: "none", padding: "0 6px", minHeight: 20, height: 20 }}
          disabled={busy || atCap || draftPin.length === 0}
          aria-label={tx("Add pin", "Thêm ghim", "添加固定")}
          data-testid="btn-add-pin"
          onClick={() => submitPin()}
        >
          +
        </button>
      </div>
    </aside>
  );
}
