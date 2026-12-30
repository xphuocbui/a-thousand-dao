/**
 * Collapsible A6 `AuctionLotsManifest` matching v1 `auction_house.gd` (`V13` A3/A6).
 *
 * Features `All` / `Starred` filter tabs, search input, and Star toggle buttons.
 * ZERO repeated Bid / Proxy / +15% / +30% / Pass buttons per row!
 */

import { useMemo, useState } from "react";
import { fold } from "../../../l10n/text_norm.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { createItemCardTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  InlineSymbol,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  formatLt,
  humanizeSlug,
  uiText,
  type UiLang,
} from "../../components/index.js";
import {
  AUCTION_SOCKET_STYLE,
  auctionBidDraftKey,
  buildAuctionLotCompositeId,
  resolveAuctionLotIcon,
} from "./auction_helpers.js";
import {
  buildAuctionLotItemCard,
  isAuctionLotStarred,
  loadPersistedAuctionStars,
  resolveAuctionBidderDisplay,
  savePersistedAuctionStars,
  type ExtendedAuctionLotDto,
} from "./auction_logic.js";

export interface AuctionLotsManifestProps {
  readonly lots: readonly ExtendedAuctionLotDto[];
  readonly activeAuctionId: string;
  readonly liveCompositeId: string;
  readonly featuredCompositeId: string;
  readonly entryBlocked: boolean;
  readonly stoneMode: "plain" | "graded";
  readonly playerId?: string | null;
  readonly sealedScreen?: boolean;
  readonly sessionWatched?: boolean;
  readonly starredIds?: ReadonlySet<string>;
  readonly onToggleStar?: (compositeId: string, lotId: string, currentlyStarred: boolean) => void;
  readonly onSelectSpotlight: (compositeId: string) => void;
  readonly lang: UiLang;
}

/** Renders the collapsible, searchable All/Starred lot manifest table with persistent stars. */
export function AuctionLotsManifest({
  lots,
  activeAuctionId,
  liveCompositeId,
  featuredCompositeId,
  entryBlocked,
  stoneMode,
  playerId = null,
  sealedScreen = false,
  sessionWatched = false,
  starredIds: externalStars,
  onToggleStar,
  onSelectSpotlight,
  lang,
}: AuctionLotsManifestProps) {
  const [open, setOpen] = useState(true);
  const [filterMode, setFilterMode] = useState<"all" | "starred">("all");
  const [searchFolded, setSearchFolded] = useState("");
  const [localStars, setLocalStars] = useState<ReadonlySet<string>>(() =>
    loadPersistedAuctionStars(activeAuctionId),
  );
  const starredIds = externalStars ?? localStars;

  const lotIdCounts = useMemo(() => {
    const counts = new Map<string, number>();
    for (const lot of lots) {
      counts.set(lot.lot_id, (counts.get(lot.lot_id) ?? 0) + 1);
    }
    return counts;
  }, [lots]);

  const lotNameCounts = useMemo(() => {
    const counts = new Map<string, number>();
    for (const lot of lots) {
      counts.set(lot.name, (counts.get(lot.name) ?? 0) + 1);
    }
    return counts;
  }, [lots]);

  const toggleStar = (compositeId: string, lotId: string, currentlyStarred: boolean): void => {
    if (onToggleStar !== undefined) {
      onToggleStar(compositeId, lotId, currentlyStarred);
      return;
    }
    setLocalStars((prev) => {
      const next = new Set(prev);
      if (currentlyStarred) next.delete(compositeId);
      else next.add(compositeId);
      savePersistedAuctionStars(activeAuctionId, next);
      return next;
    });
  };

  const visibleRows = useMemo(() => {
    return lots
      .map((lot, idx) => ({ lot, idx, compositeId: buildAuctionLotCompositeId(lot, idx) }))
      .filter(({ lot, compositeId }) => {
        const isStarred = isAuctionLotStarred(lot, compositeId, starredIds, sessionWatched);
        if (filterMode === "starred" && !isStarred) return false;
        if (searchFolded.length === 0) return true;
        return fold(`${lot.name} ${lot.category} ${lot.status}`).includes(searchFolded);
      });
  }, [filterMode, lots, searchFolded, sessionWatched, starredIds]);

  const starredTotal = lots.filter((lot, idx) => isAuctionLotStarred(lot, buildAuctionLotCompositeId(lot, idx), starredIds, sessionWatched)).length;

  return (
    <section
      className="ttd-v1-inset"
      style={{ padding: "7px 10px", display: "flex", flexDirection: "column", gap: 6 }}
      data-testid="auction-lots-manifest"
    >
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
        <button
          type="button"
          className="ttd-wood-btn"
          aria-expanded={open}
          onClick={() => setOpen((v) => !v)}
        >
          {uiText(lang, `Lots Manifest (${lots.length})`, `Danh Mục Lô (${lots.length})`, `拍品清单 (${lots.length})`)} {open ? "▾" : "▸"}
        </button>

        {open && (
          <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", flex: 1, justifyContent: "flex-end" }}>
            <div className="ttd-tab-bar" style={{ gap: 3 }}>
              <button
                type="button"
                className={`ttd-v1-tab ${filterMode === "all" ? "ttd-v1-tab-active" : ""}`}
                style={{ minHeight: 26, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
                onClick={() => setFilterMode("all")}
              >
                {uiText(lang, `All (${lots.length})`, `Tất cả (${lots.length})`, `全部 (${lots.length})`)}
              </button>
              <button
                type="button"
                className={`ttd-v1-tab ${filterMode === "starred" ? "ttd-v1-tab-active" : ""}`}
                style={{ minHeight: 26, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
                onClick={() => setFilterMode("starred")}
              >
                {uiText(lang, `Starred (${starredTotal})`, `Đánh dấu (${starredTotal})`, `已收藏 (${starredTotal})`)}
              </button>
            </div>
            <div style={{ width: 200, maxWidth: "100%" }}>
              <UncontrolledTextInput
                id="auction-lots-search"
                type="search"
                className="ttd-input"
                ariaLabel={uiText(lang, "Search lots", "Tìm lô đấu giá", "搜索拍品")}
                placeholder={uiText(lang, "Search lots...", "Tìm lô...", "搜索拍品...")}
                debounceMs={40}
                onDebouncedChange={(_raw, folded) => setSearchFolded(folded)}
              />
            </div>
          </div>
        )}
      </div>

      {open && lots.length > 0 && (
        <div style={{ overflowX: "auto" }}>
          <table style={TABLE_STYLE}>
            <thead>
              <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                <th style={{ ...TABLE_CELL_STYLE, width: 36 }}>#</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Lot", "Lô hàng", "拍品")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Reserve", "Giá sàn", "起拍价")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "High Bid", "Giá cao nhất", "最高价")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Leader", "Người dẫn", "领先者")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "center", width: 58 }}>{uiText(lang, "Star", "Sao", "星标")}</th>
              </tr>
            </thead>
            <tbody>
              {visibleRows.length === 0 ? (
                <tr>
                  <td colSpan={6} style={{ ...TABLE_CELL_STYLE, textAlign: "center", color: "var(--ttd-ink-muted)", fontStyle: "italic", padding: 12 }}>
                    {uiText(lang, "No lots match this filter.", "Không có lô nào phù hợp.", "暂无匹配拍品。")}
                  </td>
                </tr>
              ) : (
                visibleRows.map(({ lot, idx, compositeId }) => {
                  const rowKey = auctionBidDraftKey(activeAuctionId, lot, idx);
                  const isSpot = compositeId === featuredCompositeId;
                  const isLive =
                    !entryBlocked &&
                    liveCompositeId.length > 0 &&
                    compositeId === liveCompositeId &&
                    lot.status !== "sold" &&
                    lot.status !== "unsold" &&
                    lot.status !== "pending";
                  const isStarred = isAuctionLotStarred(lot, compositeId, starredIds, sessionWatched);
                  const rowTestId =
                    (lotIdCounts.get(lot.lot_id) ?? 0) > 1
                      ? `auction-lot-${compositeId}`
                      : `auction-lot-${lot.lot_id}`;
                  const isDupName = (lotNameCounts.get(lot.name) ?? 0) > 1;
                  const leaderText = resolveAuctionBidderDisplay({
                    bidderId: lot.leader_id,
                    bidderName: lot.leader_name ?? null,
                    playerId,
                    sealedScreen,
                    slotIndex: idx,
                    lang,
                  });
                  const lotCard = buildAuctionLotItemCard(lot);
                  const rowTip = createItemCardTooltipTriggerProps<HTMLButtonElement>({
                    item: {
                      ...lotCard,
                      stat_labels: [
                        ...lotCard.stat_labels,
                        `${uiText(lang, "Reserve", "Giá sàn", "起拍价")}: ${formatLt(lot.reserve_lt, lang, stoneMode)}`,
                        `${uiText(lang, "High Bid", "Giá cao nhất", "最高价")}: ${formatLt(lot.current_bid_lt, lang, stoneMode)}`,
                        `${uiText(lang, "Leader", "Dẫn đầu", "领先")}: ${leaderText}`,
                      ],
                    },
                    lang,
                    placement: "right",
                  });
                  return (
                    <tr
                      key={rowKey}
                      data-testid={rowTestId}
                      data-live={isLive ? "true" : "false"}
                      style={{
                        backgroundColor: isSpot ? "var(--ttd-row-paper-sel)" : idx % 2 === 0 ? "var(--ttd-row-paper)" : "transparent",
                        borderLeft: isSpot ? "3px solid var(--ttd-brass-bright)" : undefined,
                      }}
                    >
                      <td style={{ ...TABLE_CELL_STYLE, color: "var(--ttd-ink-sepia)" }}>#{idx + 1}</td>
                      <td style={TABLE_CELL_STYLE}>
                        <button
                          type="button"
                          onClick={() => onSelectSpotlight(compositeId)}
                          {...rowTip}
                          style={{
                            display: "flex",
                            alignItems: "center",
                            gap: 8,
                            border: "none",
                            padding: 0,
                            background: "transparent",
                            color: "inherit",
                            textAlign: "left",
                            cursor: "pointer",
                          }}
                        >
                          <span style={{ ...AUCTION_SOCKET_STYLE, width: 32, height: 32 }}>
                            <img src={resolveAuctionLotIcon(lot)} alt={lot.name} width={26} height={26} decoding="sync" style={{ objectFit: "contain" }} />
                          </span>
                          <div>
                            <div style={{ color: "var(--ttd-ink-dark)", fontWeight: 600 }}>
                              {lot.name}
                              {isDupName && (
                                <span style={{ marginLeft: 5, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)", fontWeight: 400 }}>
                                  (#{idx + 1})
                                </span>
                              )}
                            </div>
                            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }}>
                              {humanizeSlug(lot.category)} · {humanizeSlug(lot.status)}
                              {isDupName ? ` · ${formatLt(lot.reserve_lt, lang, stoneMode)}` : ""}
                              {lot.is_player_consigned ? ` · ${uiText(lang, "Mine", "Của bạn", "寄售")}` : ""}
                            </div>
                          </div>
                        </button>
                      </td>
                      <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{formatLt(lot.reserve_lt, lang, stoneMode)}</td>
                      <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)", fontWeight: 700 }}>
                        {formatLt(lot.current_bid_lt, lang, stoneMode)}
                      </td>
                      <td style={TABLE_CELL_STYLE}>
                        {leaderText}
                      </td>
                      <td style={{ ...TABLE_CELL_STYLE, textAlign: "center" }}>
                        <button
                          type="button"
                          className="ttd-wood-btn"
                          style={{ minWidth: 28, padding: "2px 6px", display: "inline-flex", alignItems: "center", justifyContent: "center" }}
                          aria-pressed={isStarred}
                          aria-label={uiText(lang, `Star ${lot.name}`, `Đánh dấu ${lot.name}`, `收藏 ${lot.name}`)}
                          onClick={() => toggleStar(compositeId, lot.lot_id, isStarred)}
                        >
                          <InlineSymbol id={isStarred ? "star_on" : "star_off"} size={14} />
                        </button>
                      </td>
                    </tr>
                  );
                })
              )}
            </tbody>
          </table>
        </div>
      )}
    </section>
  );
}
