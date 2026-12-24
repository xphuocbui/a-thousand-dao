/**
 * Auto-registered `auction` full-screen warm-parchment Grand Auction House backed by
 * live `ViewReq::AuctionDetail` and `ViewReq::Inventory`.
 *
 * Uses real `/assets/icons/ui/medallion_auction_bell.png`, `event_market` banner,
 * painted lot icons via `resolveItemIcon`, `IllustratedFrame`, `NonCombatFxController`
 * (`auction_win` cinnabar seal burst), and `playGameSfx("auction_bid" | "auction_won")`.
 */

import { useEffect, useRef, useState } from "react";
import type { AuctionDetailView, InventoryView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { IllustratedFrame } from "../../components/IllustratedFrame.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  formatSeason,
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  AUCTION_BANNER_ID,
  AUCTION_BELL_URL,
  AUCTION_CARD_STYLE,
  AUCTION_LAYOUT_STYLE,
  AUCTION_LT_URL,
  AUCTION_SCREEN_STYLE,
} from "./auction_helpers.js";
import { AuctionLiveStage } from "./AuctionLiveStage.js";
import { AuctionConsignBar } from "./AuctionConsignBar.js";

export const route: WindowRouteMeta = {
  kind: "auction",
  surface: "full_screen",
  hotkey: "u",
  titleKey: "ui.auction.title",
};

function AuctionScreen(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxRef = useRef<NonCombatFxController | null>(null);
  const [selectedAuctionId, setSelectedAuctionId] = useState<string>("");
  const [spotlightLotId, setSpotlightLotId] = useState<string>("");
  const [bidAmounts, setBidAmounts] = useState<Readonly<Record<string, number>>>({});
  const [consignItemId, setConsignItemId] = useState<string>("");
  const [reserveLt, setReserveLt] = useState<number>(100);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  useEffect(() => {
    const controller = new NonCombatFxController(false);
    fxRef.current = controller;
    if (fxStageRef.current !== null) controller.attachOverlay(fxStageRef.current);
    return () => {
      controller.dispose();
      fxRef.current = null;
    };
  }, []);

  const query = useWindowQuery<AuctionDetailView & { readonly kind: "auction_detail" }>(
    "auction_detail",
    { kind: "auction_detail" },
  );

  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "auction_inventory",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 80 },
  );

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    sfxCue?: "auction_bid" | "auction_won",
    winBurst = false,
  ): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      if (sfxCue !== undefined) playGameSfx(sfxCue);
      else playUiCue("button_click");
      if (winBurst && fxRef.current !== null) {
        fxRef.current.trigger("auction_win", { intensity: 0.85, durationSec: 1.05 }, performance.now());
        fxRef.current.advance(0.18);
      }
      query.refetch();
      invQuery.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const data = query.data;
  const activeAuctionId =
    selectedAuctionId.length > 0
      ? selectedAuctionId
      : (data?.active_auction_id ?? data?.auctions[0]?.auction_id ?? "");
  const consignableItems = (invQuery.data?.items ?? []).filter((it) => !it.bound && !it.equipped);
  const activeConsignItem =
    consignItemId.length > 0 ? consignItemId : (consignableItems[0]?.id ?? "");

  return (
    <div
      ref={fxStageRef}
      className="ttd-parchment-window"
      style={AUCTION_SCREEN_STYLE}
      data-testid="window-auction"
    >
      <WindowTooltipPortal />

      <div style={{ ...LIST_STACK_STYLE, position: "relative", zIndex: 10 }}>
        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="auction-command-status"
          >
            {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
            {cmdStatus.message}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Loading Auction House...", "Đang tải Đấu Giá Hội...")}
          </div>
        )}

        {query.error !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert">
            {query.error}
          </div>
        )}

        {data !== null && (
          <>
            <IllustratedFrame
              title={uiText(lang, "Grand Auction House", "Vạn Bảo Đấu Giá Hội")}
              subtitle={uiText(
                lang,
                "Live lots, proxy & jump bidding, consignment escrow (2%), and claim box settlement.",
                "Lô hàng trực tiếp, đấu giá ủy thác / nhảy giá, ký gửi giữ cọc (2%) và nhận bảo hộp.",
              )}
              iconUrl={AUCTION_BELL_URL}
              bannerId={AUCTION_BANNER_ID}
              compact
              headerAction={
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busyCmd}
                  data-testid="btn-auction-claim-box"
                  onClick={() =>
                    void runAction(
                      () =>
                        dispatchWindowCommand({
                          kind: "collect_claim_box",
                          auction_id: activeAuctionId.length > 0 ? activeAuctionId : null,
                        }),
                      "auction_won",
                      true,
                    )
                  }
                >
                  {uiText(
                    lang,
                    `Collect Claim Box (${data.claim_box_count})`,
                    `Nhận Hộp Bảo (${data.claim_box_count})`,
                  )}
                </button>
              }
            >
              <div
                style={{
                  display: "grid",
                  gridTemplateColumns: "repeat(auto-fit, minmax(150px, 1fr))",
                  gap: 6,
                }}
              >
                <div style={KPI_BOX_STYLE}>
                  <span style={{ ...SUBTLE_LABEL_STYLE, display: "inline-flex", alignItems: "center", gap: 4 }}>
                    <img src={AUCTION_LT_URL} alt="" aria-hidden="true" width={12} height={12} />
                    {uiText(lang, "Player Balance", "Linh thạch khả dụng")}
                  </span>
                  <span style={KPI_VALUE_STYLE} data-testid="auction-balance">
                    {formatLt(data.player_balance)}
                  </span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>
                    {uiText(lang, "Held Escrow (2%)", "Cọc ký gửi (2%)")}
                  </span>
                  <span style={KPI_VALUE_STYLE} data-testid="auction-escrow-held">
                    {formatLt(Math.abs(data.reserved_fee_lt) < 0.005 ? 0 : data.reserved_fee_lt)}
                  </span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Claim Box", "Chờ nhận")}</span>
                  <span style={KPI_VALUE_STYLE}>{data.claim_box_count}</span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Known Sessions", "Phiên đấu giá")}</span>
                  <span style={KPI_VALUE_STYLE} data-testid="auction-session-count">
                    {data.auctions.length}
                  </span>
                </div>
              </div>
            </IllustratedFrame>

            <div style={AUCTION_LAYOUT_STYLE}>
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Auction Sessions", "Các Phiên Đấu Giá")}</span>
                </h3>
                {data.auctions.length === 0 ? (
                  <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-surface-muted)" }}>
                    {uiText(lang, "No active auctions in WorldDb.", "Hiện chưa có phiên đấu giá nào.")}
                  </div>
                ) : (
                  <div style={LIST_STACK_STYLE} data-testid="auction-sessions-list">
                    {data.auctions.map((sess) => {
                      const selected = sess.auction_id === activeAuctionId;
                      return (
                        <div
                          key={sess.auction_id}
                          style={{
                            ...AUCTION_CARD_STYLE,
                            borderColor: selected ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)",
                          }}
                        >
                          <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                            <strong style={{ color: selected ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)" }}>
                              {sess.place_name} {sess.is_great_seat ? "★" : ""}
                            </strong>
                            <span style={PILL_BADGE_STYLE}>{humanizeSlug(sess.status)}</span>
                          </div>
                          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                            Y{sess.year} {formatSeason(sess.season, lang)} · {sess.open_lots}{" "}
                            {uiText(lang, "lots", "lô")}
                          </div>
                          <div style={FILTER_ROW_STYLE}>
                            <button
                              type="button"
                              className={`ttd-btn ttd-btn-compact ${selected ? "ttd-btn-active" : ""}`}
                              onClick={() => {
                                playUiCue("tab_switch");
                                setSelectedAuctionId(sess.auction_id);
                              }}
                            >
                              {uiText(lang, "View", "Xem")}
                            </button>
                            <button
                              type="button"
                              className="ttd-btn ttd-btn-compact"
                              disabled={busyCmd}
                              onClick={() =>
                                void runAction(() =>
                                  dispatchWindowCommand({
                                    kind: "auction_enter",
                                    auction_id: sess.auction_id,
                                  }),
                                )
                              }
                            >
                              {uiText(lang, "Enter", "Vào")}
                            </button>
                            <button
                              type="button"
                              className="ttd-btn ttd-btn-compact"
                              disabled={busyCmd}
                              onClick={() =>
                                void runAction(() =>
                                  dispatchWindowCommand({
                                    kind: "auction_leave",
                                    auction_id: sess.auction_id,
                                  }),
                                )
                              }
                            >
                              {uiText(lang, "Leave", "Rời")}
                            </button>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                )}
              </section>

              <div style={LIST_STACK_STYLE}>
                {data.active_auction_id !== null && activeAuctionId !== data.active_auction_id && (
                  <div style={NOTICE_STYLE} role="status" data-testid="auction-lots-mismatch-notice">
                    {uiText(
                      lang,
                      `Host currently serves live lot listings for session ${data.active_auction_id} only. Switch back to view its lots.`,
                      `Máy chủ hiện chỉ trả danh sách lô trực tiếp cho phiên ${data.active_auction_id}. Chọn lại phiên đó để xem lô hàng.`,
                    )}
                  </div>
                )}
                <AuctionLiveStage
                  lots={data.active_auction_id === null || activeAuctionId === data.active_auction_id ? data.lots : []}
                  activeAuctionId={activeAuctionId}
                  spotlightLotId={spotlightLotId}
                  onSelectSpotlight={setSpotlightLotId}
                  bidAmounts={bidAmounts}
                  onChangeBid={(lotId, amount) =>
                    setBidAmounts((prev) => ({ ...prev, [lotId]: amount }))
                  }
                  busyCmd={busyCmd}
                  lang={lang}
                  onRunAction={runAction}
                />
                <AuctionConsignBar
                  consignableItems={consignableItems}
                  activeConsignItem={activeConsignItem}
                  onChangeConsignItem={setConsignItemId}
                  reserveLt={reserveLt}
                  onChangeReserveLt={setReserveLt}
                  activeAuctionId={activeAuctionId}
                  busyCmd={busyCmd}
                  lang={lang}
                  onRunAction={runAction}
                />
              </div>
            </div>
          </>
        )}
      </div>
    </div>
  );
}

export default AuctionScreen;
