/**
 * Auto-registered `auction` full-screen warm-parchment Grand Auction House backed by
 * live `ViewReq::AuctionDetail` and `ViewReq::Inventory`.
 *
 * Fixes RC08-P1-33 (item lock filtering & pagination > 500), RC08-P1-35 (global claim box
 * `auction_id: null`, settled Enter/Leave gate, no English regex sniffing, T2+ non-fungible
 * consign filter), RC08-P1-47 (`locked`), RC08-P2-04 (`zh_CN`), RC08-P3-09 (removed
 * redundant tooltip portal), and RC08-P3-10 (removed stale mismatch notice).
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { AuctionDetailView, CharacterView, InventoryView, ItemCardDto, SettingsView } from "@ttd/bridge-types";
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
  dispatchWindowCommand,
  fetchWindowView,
  formatLt,
  formatSeason,
  formatUserCommandError,
  humanizeSlug,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  useWindowRuntimeEpoch,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  AUCTION_BANNER_ID,
  AUCTION_BELL_URL,
  AUCTION_CARD_STYLE,
  AUCTION_LAYOUT_STYLE,
  AUCTION_LT_URL,
  AUCTION_SCROLL_STYLE,
  AUCTION_STAGE_STYLE,
  buildAuctionClaimBoxCommand,
  canCollectAuctionClaimBoxHere,
  canEnterAuctionSession,
} from "./auction_helpers.js";
import { AuctionLiveStage } from "./AuctionLiveStage.js";
import { AuctionConsignBar, isAuctionItemConsignable } from "./AuctionConsignBar.js";

export const route: WindowRouteMeta = {
  kind: "auction",
  surface: "full_screen",
  hotkey: "u",
  titleKey: "ui.auction.title",
};

function AuctionScreen({ subject, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const { revision } = useWindowRuntimeEpoch();
  const resolvedAuctionId = useResolvedSubject("auction", subject);
  const fxStageRef = useRef<HTMLDivElement | null>(null);
  const fxRef = useRef<NonCombatFxController | null>(null);
  const [selectedAuctionId, setSelectedAuctionId] = useState<string>(resolvedAuctionId);
  useEffect(() => {
    if (resolvedAuctionId.length > 0) setSelectedAuctionId(resolvedAuctionId);
  }, [resolvedAuctionId]);
  const [spotlightLotId, setSpotlightLotId] = useState<string>("");
  const [bidDrafts, setBidDrafts] = useState<Readonly<Record<string, string>>>({});
  const [consignItemId, setConsignItemId] = useState<string>("");
  const [reserveDraft, setReserveDraft] = useState<string>("100");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [extraInvItems, setExtraInvItems] = useState<readonly ItemCardDto[]>([]);
  const [invPageError, setInvPageError] = useState<string | null>(null);

  const settingsQuery = useWindowQuery<SettingsView & { readonly kind: "settings" }>(
    "settings",
    { kind: "settings" },
  );
  const reducedMotion =
    settingsQuery.data?.reduced_motion ??
    (typeof window !== "undefined" &&
      typeof window.matchMedia === "function" &&
      window.matchMedia("(prefers-reduced-motion: reduce)").matches);

  useEffect(() => {
    const controller = new NonCombatFxController(reducedMotion);
    fxRef.current = controller;
    if (fxStageRef.current !== null) controller.attachOverlay(fxStageRef.current);
    return () => {
      controller.dispose();
      fxRef.current = null;
    };
  }, []);

  useEffect(() => {
    fxRef.current?.setReducedMotion(reducedMotion);
  }, [reducedMotion]);

  const reqAuctionId = selectedAuctionId.length > 0 ? selectedAuctionId : null;
  const query = useWindowQuery<AuctionDetailView & { readonly kind: "auction_detail" }>(
    `auction_detail:${reqAuctionId ?? "default"}`,
    { kind: "auction_detail", auction_id: reqAuctionId },
  );

  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "auction_inventory",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 500 },
  );
  const playerQuery = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    "character_detail:auction_player",
    { kind: "character_detail", person_id: null },
  );

  // Paginate past 500 items so high-tier gear in large satchels can be consigned.
  useEffect(() => {
    const total = invQuery.data?.total ?? 0;
    if (total <= 500) {
      setExtraInvItems([]);
      setInvPageError(null);
      return undefined;
    }
    let cancelled = false;
    setInvPageError(null);
    const offsets: number[] = [];
    for (let off = 500; off < total; off += 500) offsets.push(off);
    void Promise.all(
      offsets.map((offset) =>
        fetchWindowView<InventoryView & { readonly kind: "inventory" }>({
          kind: "inventory",
          filter: null,
          category: null,
          offset,
          limit: 500,
        })
          .then((r) => ({ items: r.items, err: null as string | null }))
          .catch((e: unknown) => ({ items: [] as readonly ItemCardDto[], err: e instanceof Error ? e.message : String(e) })),
      ),
    ).then((chunks) => {
      if (cancelled) return;
      setExtraInvItems(chunks.flatMap((c) => c.items));
      setInvPageError(chunks.find((c) => c.err !== null)?.err ?? null);
    });
    return () => {
      cancelled = true;
    };
  }, [invQuery.data?.total, invQuery.data?.items.length, revision]);

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    sfxCue?: "auction_bid" | "auction_won",
    winBurst = false,
  ): Promise<boolean> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      if (sfxCue !== undefined) playGameSfx(sfxCue);
      else playUiCue("button_click");
      if (winBurst && fxRef.current !== null) {
        fxRef.current.trigger("auction_win", { intensity: 0.85, durationSec: 1.05 });
      }
      query.refetch();
      invQuery.refetch();
    } else {
      playUiCue("refusal");
    }
    return res.ok;
  };

  const data = query.data;
  const disabledAll = busyCmd || locked;
  const activeAuctionId =
    selectedAuctionId.length > 0
      ? selectedAuctionId
      : (data?.active_auction_id ?? data?.auctions[0]?.auction_id ?? "");
  useEffect(() => {
    setSpotlightLotId("");
  }, [activeAuctionId]);
  const activeSession = data?.auctions.find((s) => s.auction_id === activeAuctionId) ?? null;
  const playerLocationId = playerQuery.data?.location_id ?? null;
  const isAtAuctionHouse =
    activeSession !== null && playerLocationId !== null && playerLocationId === activeSession.place_id;
  const canCollectClaimBoxHere = canCollectAuctionClaimBoxHere(data);
  const claimBoxVenues = data?.claim_box_place_ids ?? [];
  const allInvItems = useMemo<readonly ItemCardDto[]>(
    () => [...(invQuery.data?.items ?? []), ...extraInvItems],
    [extraInvItems, invQuery.data?.items],
  );
  const consignableItems = useMemo(() => allInvItems.filter(isAuctionItemConsignable), [allInvItems]);
  const activeConsignItem =
    consignItemId.length > 0 && consignableItems.some((it) => it.id === consignItemId)
      ? consignItemId
      : (consignableItems[0]?.id ?? "");

  const prevConsignItemRef = useRef<string>("");
  useEffect(() => {
    if (prevConsignItemRef.current === activeConsignItem) return;
    prevConsignItemRef.current = activeConsignItem;
    const item = consignableItems.find((it) => it.id === activeConsignItem) ?? null;
    setReserveDraft(String(item !== null && item.value_lt > 0 ? Math.max(1, Math.floor(item.value_lt)) : 100));
  }, [activeConsignItem, consignableItems]);

  return (
    <div
      ref={fxStageRef}
      className="ttd-parchment-window"
      style={AUCTION_STAGE_STYLE}
      data-testid="window-auction"
    >
      <div style={AUCTION_SCROLL_STYLE}>
        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="auction-command-status"
          >
            {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
          </div>
        )}

        {invPageError !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="auction-inv-page-warning">
            {uiText(
              lang,
              `Partial consignment inventory loaded (pagination error: ${invPageError}).`,
              `Chỉ tải được một phần hành trang ký gửi (lỗi phân trang: ${invPageError}).`,
              `仅载入部分可寄售行囊（分页失败：${invPageError}）。`,
            )}
          </div>
        )}

        {query.loading && data === null && (
          <div style={NOTICE_STYLE}>
            {uiText(lang, "Loading Auction House...", "Đang tải Đấu Giá Hội...", "正在载入拍卖行...")}
          </div>
        )}

        {query.error !== null && (
          <div style={ERROR_NOTICE_STYLE} role="alert">
            {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
          </div>
        )}

        {data !== null && (
          <>
            <IllustratedFrame
              title={uiText(lang, "Grand Auction House", "Vạn Bảo Đấu Giá Hội", "万宝拍卖行")}
              subtitle={uiText(
                lang,
                "Live lots, proxy & jump bidding, consignment escrow (2%), and claim box settlement.",
                "Lô hàng trực tiếp, đấu giá ủy thác / nhảy giá, ký gửi giữ cọc (2%) và nhận bảo hộp.",
                "实时拍品、代理与跳价竞拍、寄售托管（2%）与领拍箱结算。",
              )}
              iconUrl={AUCTION_BELL_URL}
              bannerId={AUCTION_BANNER_ID}
              compact
              headerAction={
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={disabledAll || !canCollectClaimBoxHere}
                  title={
                    !canCollectClaimBoxHere && data.claim_box_count > 0
                      ? uiText(
                          lang,
                          `Travel to the venue holding your won lots${claimBoxVenues.length > 0 ? ` (${claimBoxVenues.join(", ")})` : ""} to collect your Claim Box.`,
                          `Hãy tới hội trường giữ vật phẩm trúng đấu giá${claimBoxVenues.length > 0 ? ` (${claimBoxVenues.join(", ")})` : ""} để nhận Hộp Bảo.`,
                          `请前往存放竞得拍品的场馆${claimBoxVenues.length > 0 ? `（${claimBoxVenues.join(", ")}）` : ""}领取拍品箱。`,
                        )
                      : uiText(
                          lang,
                          `Collect ${data.claim_box_here_count} won lot(s) waiting at this venue.`,
                          `Nhận ${data.claim_box_here_count} vật phẩm trúng đấu giá tại hội trường này.`,
                          `领取当前场馆存放的 ${data.claim_box_here_count} 件拍品。`,
                        )
                  }
                  data-testid="btn-auction-claim-box"
                  onClick={() =>
                    void runAction(
                      () => dispatchWindowCommand(buildAuctionClaimBoxCommand()),
                      "auction_won",
                      data.claim_box_here_count > 0,
                    )
                  }
                >
                  {uiText(
                    lang,
                    `Collect Claim Box (${data.claim_box_here_count}/${data.claim_box_count})`,
                    `Nhận Hộp Bảo (${data.claim_box_here_count}/${data.claim_box_count})`,
                    `领取拍品箱 (${data.claim_box_here_count}/${data.claim_box_count})`,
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
                    {uiText(lang, "Player Balance", "Linh thạch khả dụng", "可用灵石")}
                  </span>
                  <span style={KPI_VALUE_STYLE} data-testid="auction-balance">
                    {formatLt(data.player_balance)}
                  </span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>
                    {uiText(lang, "Held Escrow (2%)", "Cọc ký gửi (2%)", "寄售托管 (2%)")}
                  </span>
                  <span style={KPI_VALUE_STYLE} data-testid="auction-escrow-held">
                    {formatLt(Math.abs(data.reserved_fee_lt) < 0.005 ? 0 : data.reserved_fee_lt)}
                  </span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Claim Box", "Chờ nhận", "待领取")}</span>
                  <span style={KPI_VALUE_STYLE}>{data.claim_box_count}</span>
                </div>
                <div style={KPI_BOX_STYLE}>
                  <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Known Sessions", "Phiên đấu giá", "已知场次")}</span>
                  <span style={KPI_VALUE_STYLE} data-testid="auction-session-count">
                    {data.auctions.length}
                  </span>
                </div>
              </div>
            </IllustratedFrame>

            <div style={AUCTION_LAYOUT_STYLE}>
              <section style={SECTION_STYLE}>
                <h3 style={SECTION_TITLE_STYLE}>
                  <span>{uiText(lang, "Auction Sessions", "Các Phiên Đấu Giá", "拍卖场次")}</span>
                </h3>
                {data.auctions.length === 0 ? (
                  <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-surface-muted)" }}>
                    {uiText(lang, "No active auctions in WorldDb.", "Hiện chưa có phiên đấu giá nào.", "暂无进行中的拍卖会。")}
                  </div>
                ) : (
                  <div style={LIST_STACK_STYLE} data-testid="auction-sessions-list">
                    {data.auctions.map((sess) => {
                      const selected = sess.auction_id === activeAuctionId;
                      const isSettled = sess.status.toLowerCase() === "settled";
                      const canEnter = canEnterAuctionSession(sess, playerLocationId);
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
                              {sess.place_name} {sess.is_great_seat ? "✦" : ""}
                            </strong>
                            <span style={PILL_BADGE_STYLE}>{humanizeSlug(sess.status)}</span>
                          </div>
                          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                            Y{sess.year} {formatSeason(sess.season, lang)} · {sess.open_lots}{" "}
                            {uiText(lang, "lots", "lô", "批")}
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
                              {uiText(lang, "View", "Xem", "查看")}
                            </button>
                            <button
                              type="button"
                              className="ttd-btn ttd-btn-compact"
                              disabled={disabledAll || !canEnter}
                              data-testid={`btn-auction-enter-${sess.auction_id}`}
                              title={
                                !canEnter
                                  ? sess.status.toLowerCase() !== "open"
                                    ? uiText(lang, "Auction is not open for entry yet.", "Phiên đấu giá chưa mở cửa.", "拍卖会尚未开场。")
                                    : uiText(lang, `Travel to ${sess.place_name} to enter.`, `Hãy tới ${sess.place_name} để vào phiên.`, `请前往${sess.place_name}入场。`)
                                  : undefined
                              }
                              onClick={() => {
                                setSelectedAuctionId(sess.auction_id);
                                void runAction(() =>
                                  dispatchWindowCommand({
                                    kind: "auction_enter",
                                    auction_id: sess.auction_id,
                                  }),
                                );
                              }}
                            >
                              {uiText(lang, "Enter", "Vào", "入场")}
                            </button>
                            <button
                              type="button"
                              className="ttd-btn ttd-btn-compact"
                              disabled={disabledAll || isSettled}
                              onClick={() =>
                                void runAction(() =>
                                  dispatchWindowCommand({
                                    kind: "auction_leave",
                                    auction_id: sess.auction_id,
                                  }),
                                )
                              }
                            >
                              {uiText(lang, "Leave", "Rời", "离场")}
                            </button>
                          </div>
                        </div>
                      );
                    })}
                  </div>
                )}
              </section>

              <div style={LIST_STACK_STYLE}>
                <AuctionLiveStage
                  lots={data.lots}
                  activeAuctionId={activeAuctionId}
                  spotlightLotId={spotlightLotId}
                  onSelectSpotlight={setSpotlightLotId}
                  bidDrafts={bidDrafts}
                  onChangeBidDraft={(draftKey, raw) =>
                    setBidDrafts((prev) => ({ ...prev, [draftKey]: raw }))
                  }
                  onClearBidDraft={(draftKey) =>
                    setBidDrafts((prev) => {
                      if (!(draftKey in prev)) return prev;
                      const next = { ...prev };
                      delete next[draftKey];
                      return next;
                    })
                  }
                  busyCmd={disabledAll}
                  playerEntered={data.player_entered}
                  lang={lang}
                  onRunAction={runAction}
                />
                <AuctionConsignBar
                  consignableItems={consignableItems}
                  activeConsignItem={activeConsignItem}
                  onChangeConsignItem={setConsignItemId}
                  reserveDraft={reserveDraft}
                  onChangeReserveDraft={setReserveDraft}
                  activeAuctionId={activeAuctionId}
                  activeSessionStatus={activeSession?.status ?? null}
                  isAtAuctionHouse={isAtAuctionHouse}
                  busyCmd={disabledAll}
                  lang={lang}
                  onRunAction={async (fn) => {
                    await runAction(fn);
                  }}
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
