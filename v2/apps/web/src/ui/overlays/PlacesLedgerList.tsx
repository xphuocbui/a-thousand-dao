/**
 * Region-grouped v1 Places Ledger list inside a recessed parchment ListWell.
 *
 * Renders collapsible region header bands with count pills, `44x32` framed
 * landscape thumbnails, right-aligned semantic `Qi` & `Danger` pills, `Kind`/`Here`
 * badges, holder/people/market metadata, and full keyboard navigation.
 */

import { useState, type CSSProperties, type KeyboardEvent } from "react";
import { InlineSymbol, PILL_BADGE_STYLE, humanizeSlug, uiText, type UiLang } from "../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";

export type PlacesCategoryFilter = "all" | "seats" | "towns" | "markets" | "natural";
export type PlacesSortMode = "default" | "distance" | "qi" | "development" | "danger";

export interface PlacesLedgerRow {
  readonly placeId: string;
  readonly provinceId: string;
  readonly provinceName: string;
  readonly regionId: string;
  readonly regionName: string;
  readonly name: string;
  readonly kind: string;
  readonly artUrl: string;
  readonly tile: readonly [number, number] | null;
  readonly qiDensity: number | null;
  readonly danger: number | null;
  readonly hasMarket: boolean;
  readonly isHere: boolean;
  readonly holderName: string | null;
  readonly residentCount: number | null;
  readonly development: number | null;
}

/** Classifies a place kind into v1's 4 filter buckets (`seats`, `towns`, `markets`, `natural`). */
export function classifyPlaceCategory(kind: string, hasMarket: boolean): Exclude<PlacesCategoryFilter, "all"> {
  const k = kind.toLowerCase();
  if (k.includes("seat") || k.includes("sect") || k.includes("hall") || k.includes("capital")) {
    return "seats";
  }
  if (hasMarket || k.includes("market")) {
    return "markets";
  }
  if (k.includes("city") || k.includes("town") || k.includes("village") || k.includes("port") || k.includes("fort")) {
    return "towns";
  }
  return "natural";
}

/** Returns true when a row matches the selected category tab. */
export function matchesPlaceCategory(row: PlacesLedgerRow, filter: PlacesCategoryFilter): boolean {
  if (filter === "all") return true;
  if (filter === "markets") return row.hasMarket || row.kind.toLowerCase().includes("market");
  return classifyPlaceCategory(row.kind, row.hasMarket) === filter;
}

function tileDistanceSq(
  a: readonly [number, number] | null,
  b: readonly [number, number] | null,
): number {
  if (a === null || b === null) return Number.POSITIVE_INFINITY;
  const dx = a[0] - b[0];
  const dy = a[1] - b[1];
  return dx * dx + dy * dy;
}

/** Sorts ledger rows matching v1 `PlacesSortOption` (`default|distance|qi|development|danger`). */
export function sortLedgerRows(
  rows: readonly PlacesLedgerRow[],
  sortMode: PlacesSortMode,
  playerTile: readonly [number, number] | null,
): PlacesLedgerRow[] {
  const copy = [...rows];
  copy.sort((a, b) => {
    if (sortMode === "default") {
      if (a.isHere !== b.isHere) return a.isHere ? -1 : 1;
      const regCmp = a.regionName.localeCompare(b.regionName);
      if (regCmp !== 0) return regCmp;
      return a.name.localeCompare(b.name);
    }
    if (sortMode === "distance") {
      const da = tileDistanceSq(a.tile, playerTile);
      const db = tileDistanceSq(b.tile, playerTile);
      if (da !== db) return da - db;
      return a.name.localeCompare(b.name);
    }
    if (sortMode === "qi") {
      const qa = a.qiDensity ?? -1;
      const qb = b.qiDensity ?? -1;
      if (qa !== qb) return qb - qa;
      return a.name.localeCompare(b.name);
    }
    if (sortMode === "development") {
      const da = a.development ?? -1;
      const db = b.development ?? -1;
      if (da !== db) return db - da;
      return a.name.localeCompare(b.name);
    }
    const na = a.danger ?? -1;
    const nb = b.danger ?? -1;
    if (na !== nb) return nb - na;
    return a.name.localeCompare(b.name);
  });
  return copy;
}

const WELL_STYLE: CSSProperties = {
  flex: 1,
  minHeight: 96,
  overflowY: "auto",
  backgroundColor: "var(--ttd-parchment-well)",
  border: "1px solid var(--ttd-parchment-border)",
  borderRadius: 2,
  padding: 6,
  display: "flex",
  flexDirection: "column",
  gap: 5,
};

const REGION_BAND_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 6,
  width: "100%",
  padding: "4px 8px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  borderLeft: "3px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-parchment-region)",
  color: "var(--ttd-ink-dark)",
  cursor: "pointer",
  textAlign: "left",
};

function dangerPillStyle(danger: number): CSSProperties {
  if (danger >= 3) {
    return {
      ...PILL_BADGE_STYLE,
      backgroundColor: "var(--ttd-danger-high-bg)",
      color: "var(--ttd-danger-high-fg)",
      borderColor: "var(--ttd-danger-high-fg)",
      fontWeight: 600,
    };
  }
  if (danger >= 2) {
    return {
      ...PILL_BADGE_STYLE,
      backgroundColor: "var(--ttd-danger-mid-bg)",
      color: "var(--ttd-danger-mid-fg)",
      borderColor: "var(--ttd-brass-line)",
      fontWeight: 600,
    };
  }
  return {
    ...PILL_BADGE_STYLE,
    backgroundColor: "var(--ttd-danger-low-bg)",
    color: "var(--ttd-danger-low-fg)",
    borderColor: "var(--ttd-parchment-border)",
  };
}

export interface PlacesLedgerListProps {
  readonly rows: readonly PlacesLedgerRow[];
  readonly selectedPlaceId: string;
  readonly lang: UiLang;
  readonly onSelect: (row: PlacesLedgerRow) => void;
  readonly onActivateDetails: () => void;
}

/** Region-grouped v1 Places ledger inside a scrollable recessed ListWell. */
export function PlacesLedgerList({
  rows,
  selectedPlaceId,
  lang,
  onSelect,
  onActivateDetails,
}: PlacesLedgerListProps) {
  const [collapsedRegions, setCollapsedRegions] = useState<Readonly<Record<string, boolean>>>({});

  const groups: Array<{ readonly regionKey: string; readonly regionName: string; readonly items: PlacesLedgerRow[] }> = [];
  const groupIdx = new Map<string, number>();
  for (const row of rows) {
    const key = row.regionName || row.regionId;
    const existing = groupIdx.get(key);
    if (existing !== undefined) {
      groups[existing]?.items.push(row);
    } else {
      groupIdx.set(key, groups.length);
      groups.push({ regionKey: key, regionName: row.regionName, items: [row] });
    }
  }

  const handleKeyDown = (ev: KeyboardEvent<HTMLDivElement>): void => {
    if (rows.length === 0) return;
    const curIdx = rows.findIndex((r) => r.placeId === selectedPlaceId);
    if (ev.key === "ArrowDown") {
      ev.preventDefault();
      const next = rows[Math.min(rows.length - 1, curIdx < 0 ? 0 : curIdx + 1)];
      if (next !== undefined) onSelect(next);
    } else if (ev.key === "ArrowUp") {
      ev.preventDefault();
      const prev = rows[Math.max(0, curIdx <= 0 ? 0 : curIdx - 1)];
      if (prev !== undefined) onSelect(prev);
    } else if (ev.key === "Home") {
      ev.preventDefault();
      const first = rows[0];
      if (first !== undefined) onSelect(first);
    } else if (ev.key === "End") {
      ev.preventDefault();
      const last = rows[rows.length - 1];
      if (last !== undefined) onSelect(last);
    } else if (ev.key === "Enter") {
      ev.preventDefault();
      onActivateDetails();
    }
  };

  if (rows.length === 0) {
    return (
      <div style={WELL_STYLE} data-testid="places-ledger-list">
        <div style={{ padding: "12px 8px", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "No places match the current filter.", "Không có địa điểm phù hợp bộ lọc.", "暂无符合条件的地点。")}
        </div>
      </div>
    );
  }

  return (
    <div
      style={WELL_STYLE}
      role="listbox"
      tabIndex={0}
      aria-label={uiText(lang, "Known places ledger", "Danh lục địa điểm", "已知地点名录")}
      data-testid="places-ledger-list"
      onKeyDown={handleKeyDown}
    >
      {groups.map((grp) => {
        const collapsed = collapsedRegions[grp.regionKey] === true;
        return (
          <div key={grp.regionKey} style={{ display: "flex", flexDirection: "column", gap: 4 }}>
            <button
              type="button"
              style={REGION_BAND_STYLE}
              aria-expanded={!collapsed}
              onClick={() =>
                setCollapsedRegions((prev) => ({
                  ...prev,
                  [grp.regionKey]: !collapsed,
                }))
              }
            >
              <span style={{ display: "inline-flex", alignItems: "center", gap: 6, minWidth: 0 }}>
                <img src="/assets/icons/ui/win_provinces.png" alt="" aria-hidden="true" width={14} height={14} style={{ objectFit: "contain" }} />
                <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {grp.regionName}
                </strong>
              </span>
              <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-text)", borderColor: "var(--ttd-brass-line)" }}>
                {grp.items.length}
              </span>
            </button>

            {!collapsed &&
              grp.items.map((row) => {
                const selected = row.placeId === selectedPlaceId;
                const hasMeasuredQi = row.qiDensity !== null && row.qiDensity > 0;
                const tipLines = [
                  `${humanizeSlug(row.kind)} · ${row.regionName} / ${row.provinceName}`,
                  hasMeasuredQi ? `Qi ×${row.qiDensity!.toFixed(2)}` : uiText(lang, "Ambient Qi: Unsurveyed", "Linh khí: Chưa khảo sát", "灵气：未探明"),
                  row.danger !== null ? `${uiText(lang, "Danger", "Nguy hiểm", "危险")}: ${Math.round(row.danger)}` : null,
                  row.holderName !== null ? `${uiText(lang, "Held by", "Thuộc", "归属")}: ${row.holderName}` : null,
                ].filter((s): s is string => s !== null);
                const rowTip = createTooltipTriggerProps<HTMLButtonElement>({
                  entityKey: row.placeId,
                  inlineFallback: buildInlineTooltip(row.placeId, row.name, tipLines.join("\n")),
                });
                return (
                  <button
                    key={row.placeId}
                    type="button"
                    role="option"
                    aria-selected={selected}
                    data-testid={`places-row-${row.placeId}`}
                    onClick={() => onSelect(row)}
                    {...rowTip}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      gap: 8,
                      width: "100%",
                      padding: "5px 8px",
                      borderRadius: 2,
                      border: selected ? "1px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                      borderLeft: selected ? "4px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                      backgroundColor: selected ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)",
                      color: "var(--ttd-ink-dark)",
                      textAlign: "left",
                      cursor: "pointer",
                    }}
                  >
                    <img
                      src={row.artUrl}
                      alt=""
                      width={44}
                      height={32}
                      loading="lazy"
                      decoding="async"
                      style={{
                        width: 44,
                        height: 32,
                        objectFit: "cover",
                        objectPosition: "50% 42%",
                        borderRadius: 2,
                        flexShrink: 0,
                        border: "1px solid var(--ttd-sepia-line)",
                        backgroundColor: "var(--ttd-lacquer-deep)",
                      }}
                    />
                    <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
                      <div style={{ display: "flex", alignItems: "center", gap: 5, minWidth: 0 }}>
                        <strong
                          style={{
                            flex: 1,
                            minWidth: 0,
                            fontSize: "var(--ttd-text-small)",
                            color: "var(--ttd-ink-dark)",
                            overflow: "hidden",
                            textOverflow: "ellipsis",
                            whiteSpace: "nowrap",
                          }}
                        >
                          {row.name}
                        </strong>
                        {hasMeasuredQi && (
                          <span
                            style={{
                              ...PILL_BADGE_STYLE,
                              display: "inline-flex",
                              alignItems: "center",
                              gap: 3,
                              backgroundColor: "var(--ttd-qi-pill-bg)",
                              color: "var(--ttd-qi-pill-fg)",
                              borderColor: "var(--ttd-brass-line)",
                              fontVariantNumeric: "tabular-nums",
                            }}
                          >
                            <InlineSymbol id="sym_qi" size={14} />
                            Qi ×{row.qiDensity!.toFixed(2)}
                          </span>
                        )}
                        {row.danger !== null && (
                          <span style={{ ...dangerPillStyle(row.danger), display: "inline-flex", alignItems: "center", gap: 3, fontVariantNumeric: "tabular-nums" }}>
                            <InlineSymbol id="warning" size={14} />
                            {uiText(lang, "Danger", "Nguy", "险")} {Math.round(row.danger)}
                          </span>
                        )}
                      </div>

                      <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                        <span style={PILL_BADGE_STYLE}>{humanizeSlug(row.kind)}</span>
                        {row.isHere && (
                          <span
                            style={{
                              ...PILL_BADGE_STYLE,
                              backgroundColor: "var(--ttd-crimson-lacquer)",
                              color: "var(--ttd-gold-text)",
                              borderColor: "var(--ttd-brass-bright)",
                              fontWeight: 700,
                            }}
                          >
                            {uiText(lang, "Here", "Tại đây", "当前")}
                          </span>
                        )}
                        {row.hasMarket && row.kind.toLowerCase() !== "market" && (
                          <span style={{ ...PILL_BADGE_STYLE, display: "inline-flex", alignItems: "center", gap: 3, borderColor: "var(--ttd-brass-line)", color: "var(--ttd-ink-gilt)" }}>
                            <InlineSymbol id="bubble_market" size={14} />
                            {uiText(lang, "Market", "Phường thị", "坊市")}
                          </span>
                        )}
                        <span style={{ display: "inline-flex", alignItems: "center", gap: 4 }}>
                          <InlineSymbol id={row.holderName !== null ? "win_sect" : "win_provinces"} size={14} />
                          <span>
                            {row.holderName !== null
                              ? uiText(lang, `Held by ${row.holderName}`, `Thuộc ${row.holderName}`, `归属 ${row.holderName}`)
                              : row.provinceName}
                          </span>
                          {row.residentCount !== null && (
                            <span style={{ display: "inline-flex", alignItems: "center", gap: 3 }}>
                              · <InlineSymbol id="bubble_people" size={14} />
                              {row.residentCount} {uiText(lang, "people", "người", "人")}
                            </span>
                          )}
                        </span>
                      </div>
                    </div>
                  </button>
                );
              })}
          </div>
        );
      })}
    </div>
  );
}

export interface PlacesHereCardProps {
  readonly hereName: string;
  readonly playerLocId: string | null;
  readonly lang: UiLang;
  readonly hideMarketButton?: boolean;
  readonly onOpenMarket: (placeId: string) => void;
  readonly onOpenPeople: () => void;
  readonly onOpenRefining: () => void;
}

/** v1 `HereCard` strip with free-action rosewood quick buttons (`PL-05`). */
export function PlacesHereCard({
  hereName,
  playerLocId,
  lang,
  hideMarketButton = false,
  onOpenMarket,
  onOpenPeople,
  onOpenRefining,
}: PlacesHereCardProps) {
  return (
    <div
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 5,
        padding: "6px 8px",
        borderRadius: 2,
        border: "1px solid var(--ttd-parchment-border)",
        backgroundColor: "var(--ttd-parchment-card)",
      }}
      data-testid="places-here-card"
    >
      <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
        <span style={{ color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "You are here:", "Bạn đang ở:", "当前所在：")}{" "}
        </span>
        <strong>{hereName}</strong>
      </div>
      <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
        {!hideMarketButton && (
          <button type="button" className="ttd-wood-btn" onClick={() => onOpenMarket(playerLocId ?? "")}>
            <img src="/assets/icons/ui/bubble_market.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
            {uiText(lang, "Market", "Phường thị", "坊市")}
          </button>
        )}
        <button type="button" className="ttd-wood-btn" onClick={onOpenPeople}>
          <img src="/assets/icons/ui/bubble_people.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
          {uiText(lang, "People here", "Người tại đây", "此地修士")}
        </button>
        <button type="button" className="ttd-wood-btn" onClick={onOpenRefining}>
          <img src="/assets/icons/buildings/artifact_forge.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
          {uiText(lang, "Artifact Refining", "Luyện khí", "炼器")}
        </button>
      </div>
    </div>
  );
}

export interface PlacesFooterBarProps {
  readonly canShowMortalActions: boolean;
  readonly hasPlace: boolean;
  readonly playerAtPlace: boolean;
  readonly hasMarket: boolean;
  readonly hasTile: boolean;
  readonly canTeleport?: boolean;
  readonly teleportFeeLt?: number;
  readonly canBlink?: boolean;
  readonly busy: boolean;
  readonly detailsExpanded: boolean;
  readonly lang: UiLang;
  readonly onTravel: () => void;
  readonly onTeleport?: () => void;
  readonly onBlink?: () => void;
  readonly onToggleDetails: () => void;
  readonly onOpenMarket: () => void;
  readonly onExplore: () => void;
  readonly onOpenAbode: () => void;
}

/** v1 Places bottom footer bar with cinnabar `Travel here`, `Teleport` (fee), and `Blink` CTAs (`PL-07`). */
export function PlacesFooterBar({
  canShowMortalActions, hasPlace, playerAtPlace, hasMarket, hasTile, canTeleport = false, teleportFeeLt,
  canBlink = false, busy, detailsExpanded, lang, onTravel, onTeleport, onBlink, onToggleDetails, onOpenMarket, onExplore, onOpenAbode,
}: PlacesFooterBarProps) {
  const teleportLabel =
    typeof teleportFeeLt === "number"
      ? uiText(lang, `Teleport (${teleportFeeLt} LT)`, `Truyền Tống (${teleportFeeLt} LT)`, `传送 (${teleportFeeLt} 灵石)`)
      : uiText(lang, "Teleport", "Truyền Tống", "传送");
  return (
    <div style={{ display: "flex", alignItems: "center", flexWrap: "wrap", gap: 6, paddingTop: 6, borderTop: "1px solid var(--ttd-sepia-line)", flexShrink: 0 }} data-testid="places-footer-actions">
      {canShowMortalActions && (
        <>
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" disabled={busy || !hasPlace || playerAtPlace} data-testid="btn-places-travel" onClick={onTravel}>
            <img src="/assets/icons/symbols/sym_travel.png" alt="" width={14} height={14} decoding="sync" />
            {uiText(lang, "Travel here", "Di chuyển tới", "前往此处")}
          </button>
          {onTeleport !== undefined && (
            <button type="button" className="ttd-wood-btn" disabled={busy || !hasPlace || playerAtPlace || !canTeleport} data-testid="btn-places-teleport" onClick={onTeleport}>
              <img src="/assets/icons/symbols/sym_travel.png" alt="" width={14} height={14} decoding="sync" />
              {teleportLabel}
            </button>
          )}
          {onBlink !== undefined && (
            <button type="button" className="ttd-wood-btn" disabled={busy || !hasPlace || playerAtPlace || !canBlink} data-testid="btn-places-blink" onClick={onBlink}>
              <img src="/assets/icons/symbols/sym_travel.png" alt="" width={14} height={14} decoding="sync" />
              {uiText(lang, "Blink", "Độn Ảnh", "缩地")}
            </button>
          )}
        </>
      )}
      <button type="button" className="ttd-wood-btn" disabled={!hasPlace} data-testid="btn-places-details" onClick={onToggleDetails}>
        {detailsExpanded ? uiText(lang, "Hide Details", "Thu gọn", "收起详情") : uiText(lang, "Details (Enter)", "Chi tiết (Enter)", "详情 (Enter)")}
      </button>
      <button type="button" className="ttd-wood-btn" disabled={!hasPlace || !hasMarket} data-testid="btn-places-open-market" onClick={onOpenMarket}>
        <img src="/assets/icons/ui/bubble_market.png" alt="" width={14} height={14} decoding="sync" />
        {uiText(lang, "Open Market", "Mở Phường thị", "打开坊市")}
      </button>
      {canShowMortalActions && (
        <>
          <button type="button" className="ttd-wood-btn" disabled={busy || !hasPlace || !playerAtPlace} data-testid="btn-places-explore" onClick={onExplore}>
            <img src="/assets/icons/ui/bubble_explore.png" alt="" width={14} height={14} decoding="sync" />
            {uiText(lang, "Explore", "Thám hiểm", "探索")}
          </button>
          <button type="button" className="ttd-wood-btn" disabled={!hasPlace || !hasTile} data-testid="btn-places-abode" onClick={onOpenAbode}>
            <img src="/assets/icons/ui/bubble_abode.png" alt="" width={14} height={14} decoding="sync" />
            {uiText(lang, "Abode", "Động phủ", "洞府")}
          </button>
        </>
      )}
    </div>
  );
}
