/**
 * Auto-registered `auction` full-screen Grand Auction House wrapped in
 * `<FullScreenParchmentShell columnWidth={1200}>` (`V13` A1–A7).
 *
 * Eliminates the stretched `0.51`-blur `event_market.png` banner and 10 competing
 * cinnabar buttons; restores the v1 Live Bidding Floor layout with <= 1 antique-gold
 * `.ttd-btn-gold` primary CTA and collapsible Sessions & Consignment drawers.
 */

import { useEffect, useMemo, useRef, useState } from "react";
import type { AuctionDetailView, CharacterView, InventoryView, ItemCardDto, SettingsView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import { FullScreenParchmentShell } from "../../components/FullScreenParchmentShell.js";
import { NonCombatFxController } from "../../../render/fx/non_combat_fx.js";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { useEffectiveReducedMotion } from "../fight/reduced_motion.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  InlineSymbol,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  dispatchWindowCommand,
  fetchWindowView,
  formatNum,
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
  AUCTION_CARD_STYLE,
  AUCTION_DISABLED_CONTROL_STYLE,
  AUCTION_SCROLL_STYLE,
  AUCTION_STAGE_STYLE,
  buildAuctionClaimBoxCommand,
  canCollectAuctionClaimBoxHere,
  canEnterAuctionSession,
} from "./auction_helpers.js";
import { AuctionMetaBar } from "./AuctionMetaBar.js";
import { AuctionLeaveConfirmPanel } from "./AuctionLeaveConfirmPanel.js";
import { AuctionLiveBanner } from "./AuctionLiveBanner.js";
import { AuctionLiveStage, buildWatchAuctionCommand } from "./AuctionLiveStage.js";
import {
  AuctionConsignBar,
  isAuctionItemConsignable,
  resolveConsignAppraisedValue,
} from "./AuctionConsignBar.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { ExtendedAuctionSessionDto } from "./auction_logic.js";
import { QueryErrorNotice } from "../../components/QueryErrorNotice.js";

export const route: WindowRouteMeta = {
  kind: "auction",
  surface: "full_screen",
  hotkey: "u",
  titleKey: "ui.auction.title",
};

/** Defensive active-first sort matching `IC-W17-M3-05`: `open`/`live` -> `announced` -> `settled`, then `(year, season, auction_id)` asc. */
export function sortAuctionSessions<
  T extends { readonly status: string; readonly year: number; readonly season: number; readonly auction_id: string },
>(sessions: readonly T[]): T[] {
  const rank = (status: string): number => {
    const s = status.trim().toLowerCase();
    if (s === "open" || s === "live") return 0;
    if (s === "announced") return 1;
    return 2;
  };
  return [...sessions].sort(
    (a, b) =>
      rank(a.status) - rank(b.status) ||
      a.year - b.year ||
      a.season - b.season ||
      a.auction_id.localeCompare(b.auction_id),
  );
}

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
  const [sessionsOpen, setSessionsOpen] = useState(false);
  const [consignOpen, setConsignOpen] = useState(false);
  const [gradedStones, setGradedStones] = useState(false);
  const [leaveConfirmTarget, setLeaveConfirmTarget] = useState<{
    readonly auctionId: string;
    readonly placeName: string;
  } | null>(null);

  const settingsQuery = useWindowQuery<SettingsView & { readonly kind: "settings" }>(
    "settings",
    { kind: "settings" },
  );
  const reducedMotion = useEffectiveReducedMotion(settingsQuery.data?.reduced_motion);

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

  useEffect(() => {
    const total = invQuery.data?.total ?? 0;
    if (total <= 500) { setExtraInvItems([]); setInvPageError(null); return undefined; }
    const controller = new AbortController();
    setInvPageError(null);
    const offsets: number[] = [];
    for (let off = 500; off < total; off += 500) offsets.push(off);
    void Promise.all(
      offsets.map((offset) =>
        fetchWindowView<InventoryView & { readonly kind: "inventory" }>({ kind: "inventory", filter: null, category: null, offset, limit: 500 }, undefined, controller.signal)
          .then((r) => ({ items: r.items, err: null as string | null }))
          .catch((e: unknown) => ({ items: [] as readonly ItemCardDto[], err: e instanceof Error ? e.message : String(e) })),
      ),
    ).then((chunks) => {
      if (controller.signal.aborted) return;
      setExtraInvItems(chunks.flatMap((c) => c.items));
      setInvPageError(chunks.find((c) => c.err !== null)?.err ?? null);
    });
    return () => controller.abort();
  }, [invQuery.data?.total, invQuery.data?.items.length, lang, revision]);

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
    } else {
      playUiCue("refusal");
    }
    return res.ok;
  };

  const data = query.data;
  const disabledAll = busyCmd || locked;
  const sortedAuctions = useMemo(() => (data !== null ? sortAuctionSessions(data.auctions) : []), [data]);
  const activeAuctionId = selectedAuctionId.length > 0 ? selectedAuctionId : (data?.active_auction_id ?? sortedAuctions[0]?.auction_id ?? "");
  useEffect(() => { setSpotlightLotId(""); }, [activeAuctionId]);
  const activeSession = sortedAuctions.find((s) => s.auction_id === activeAuctionId) ?? null;

  useWindowDynamicTitle(
    activeSession !== null
      ? `${activeSession.place_name} — ${uiText(lang, "Grand Auction", "Đấu Giá Hội", "拍卖会")}`
      : null,
  );

  const playerLocationId = playerQuery.data?.location_id ?? null;
  const isAtAuctionHouse =
    activeSession !== null && playerLocationId !== null && playerLocationId === activeSession.place_id;
  const canCollectClaimBoxHere = canCollectAuctionClaimBoxHere(data);
  const claimBoxVenues =
    data !== null && data.claim_box_place_names.length > 0
      ? data.claim_box_place_names
      : (data?.claim_box_place_ids ?? []);
  const allInvItems = useMemo<readonly ItemCardDto[]>(
    () => [...(invQuery.data?.items ?? []), ...extraInvItems],
    [extraInvItems, invQuery.data?.items],
  );
  const equippedInvItems = useMemo(() => allInvItems.filter((it) => it.equipped), [allInvItems]);
  const playerId = playerQuery.data?.person_id ?? null;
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
    const baseLt = resolveConsignAppraisedValue(item);
    setReserveDraft(String(baseLt > 0 ? Math.max(1, Math.floor(baseLt)) : 100));
  }, [activeConsignItem, consignableItems]);

  const showSessions = sessionsOpen || (data !== null && activeSession === null && sortedAuctions.length > 0);
  const showConsign = consignOpen || activeSession?.status.toLowerCase() === "announced";
  const stoneMode = gradedStones ? "graded" : "plain";

  return (
    <FullScreenParchmentShell
      kind="auction"
      columnWidth={1200}
      testId="fullscreen-shell-auction"
    >
      <div
        ref={fxStageRef}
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

          <QueryErrorNotice query={query} lang={lang} />

          {data !== null && (
            <>
              <AuctionMetaBar
                playerBalance={data.player_balance}
                reservedFeeLt={data.reserved_fee_lt}
                claimBoxHereCount={data.claim_box_here_count}
                claimBoxCount={data.claim_box_count}
                claimBoxVenues={claimBoxVenues}
                canCollectClaimBoxHere={canCollectClaimBoxHere}
                activeAuctionId={activeAuctionId}
                sessionCount={data.auctions.length}
                sessionsOpen={showSessions}
                onToggleSessions={() => setSessionsOpen((v) => !v)}
                sessionWatched={data.session_watched}
                onWatchSession={() =>
                  void runAction(() =>
                    dispatchWindowCommand(
                      buildWatchAuctionCommand(activeAuctionId, null),
                    ),
                  )
                }
                onCollectClaimBox={() =>
                  void runAction(
                    () => dispatchWindowCommand(buildAuctionClaimBoxCommand()),
                    "auction_won",
                    data.claim_box_here_count > 0,
                  )
                }
                gradedStones={gradedStones}
                onToggleStoneFormat={() => setGradedStones((v) => !v)}
                disabledAll={disabledAll}
                lang={lang}
              />

              <AuctionLiveBanner
                activeSession={activeSession as ExtendedAuctionSessionDto | null}
                entryBlocked={data.player_entered === false}
                entryUnverified={data.player_entered === undefined}
                lotCount={data.lots.length}
                {...(typeof data.sealed_screen === "boolean" ? { dataSealedScreen: data.sealed_screen } : {})}
                routeEtaSeasons={data.route_eta_seasons ?? activeSession?.route_eta_seasons ?? null}
                canEnterSession={activeSession !== null && canEnterAuctionSession(activeSession, playerLocationId)}
                disabledAll={disabledAll}
                onEnterSession={() => {
                  if (activeSession === null) return;
                  void runAction(() =>
                    dispatchWindowCommand({
                      kind: "auction_enter",
                      auction_id: activeSession.auction_id,
                    }),
                  );
                }}
                onRequestLeave={() => {
                  if (activeSession === null) return;
                  setLeaveConfirmTarget({
                    auctionId: activeSession.auction_id,
                    placeName: activeSession.place_name,
                  });
                }}
                lang={lang}
              />

              {leaveConfirmTarget !== null && (
                <AuctionLeaveConfirmPanel
                  placeName={leaveConfirmTarget.placeName}
                  busy={disabledAll}
                  lang={lang}
                  onCancel={() => setLeaveConfirmTarget(null)}
                  onConfirmLeave={() => {
                    const aid = leaveConfirmTarget.auctionId;
                    setLeaveConfirmTarget(null);
                    void runAction(() =>
                      dispatchWindowCommand({
                        kind: "auction_leave",
                        auction_id: aid,
                      }),
                    );
                  }}
                />
              )}

              {showSessions && (
                <section className="ttd-v1-inset" style={{ padding: "8px 10px" }}>
                  {data.auctions.length === 0 ? (
                    <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
                      {uiText(lang, "No active auctions in WorldDb.", "Hiện chưa có phiên đấu giá nào.", "暂无进行中的拍卖会。")}
                    </div>
                  ) : (
                    <div
                      style={{
                        display: "grid",
                        gridTemplateColumns: "repeat(auto-fill, minmax(230px, 1fr))",
                        gap: 6,
                      }}
                      data-testid="auction-sessions-list"
                    >
                      {sortedAuctions.map((sess) => {
                        const selected = sess.auction_id === activeAuctionId;
                        const isSettled = sess.status.toLowerCase() === "settled";
                        const canEnter = canEnterAuctionSession(sess, playerLocationId);
                        return (
                          <div
                            key={sess.auction_id}
                            style={{
                              ...AUCTION_CARD_STYLE,
                              borderColor: selected ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)",
                              backgroundColor: selected ? "var(--ttd-row-paper-sel)" : "var(--ttd-row-paper)",
                            }}
                          >
                            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                              <strong style={{ color: selected ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-dark)", display: "inline-flex", alignItems: "center", gap: 4 }}>
                                <span>{sess.place_name}</span>
                                {sess.is_great_seat && <InlineSymbol id="spark_gem" size={14} />}
                              </strong>
                              <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-ink-dark)" }}>
                                {humanizeSlug(sess.status)}
                              </span>
                            </div>
                            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-sepia)" }}>
                              Y{sess.year} {formatSeason(sess.season, lang)} · {sess.open_lots} {uiText(lang, "lots", "lô", "批")}
                              {typeof sess.route_eta_seasons === "number" && sess.route_eta_seasons > 0
                                ? ` · ETA ${formatNum(sess.route_eta_seasons, sess.route_eta_seasons % 1 === 0 ? 0 : 1)}s`
                                : ""}
                              {sess.sealed_screen === true ? ` · ${uiText(lang, "Silk Screen", "Màn Lụa", "纱幕")}` : ""}
                            </div>
                            <div style={FILTER_ROW_STYLE}>
                              <button
                                type="button"
                                className="ttd-wood-btn"
                                onClick={() => {
                                  playUiCue("tab_switch");
                                  setSelectedAuctionId(sess.auction_id);
                                }}
                              >
                                {uiText(lang, "View", "Xem", "查看")}
                              </button>
                              <span
                                {...createTooltipTriggerProps<HTMLSpanElement>({
                                  entityKey: `ui:auction:sess_enter:${sess.auction_id}`,
                                  disabled: canEnter,
                                  placement: "top-left",
                                  inlineFallback: !canEnter
                                    ? buildInlineTooltip(
                                        `ui:auction:sess_enter:${sess.auction_id}`,
                                        uiText(lang, "Enter", "Vào", "入场"),
                                        sess.status.toLowerCase() !== "open"
                                          ? uiText(lang, "Auction is not open for entry yet.", "Phiên đấu giá chưa mở cửa.", "拍卖会尚未开场。")
                                          : uiText(lang, `Travel to ${sess.place_name} to enter.`, `Hãy tới ${sess.place_name} để vào phiên.`, `请前往${sess.place_name}入场。`),
                                      )
                                    : undefined,
                                })}
                                style={{ display: "inline-flex" }}
                              >
                                <button
                                  type="button"
                                  className="ttd-wood-btn"
                                  disabled={disabledAll || !canEnter}
                                  style={disabledAll || !canEnter ? AUCTION_DISABLED_CONTROL_STYLE : undefined}
                                  data-testid={`btn-auction-enter-${sess.auction_id}`}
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
                              </span>
                              <button
                                type="button"
                                className="ttd-wood-btn"
                                disabled={disabledAll || isSettled}
                                style={disabledAll || isSettled ? AUCTION_DISABLED_CONTROL_STYLE : undefined}
                                data-testid={`btn-auction-leave-${sess.auction_id}`}
                                onClick={() =>
                                  setLeaveConfirmTarget({
                                    auctionId: sess.auction_id,
                                    placeName: sess.place_name,
                                  })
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
              )}

              <AuctionLiveStage
                lots={data.lots}
                activeAuctionId={activeAuctionId}
                activeSession={activeSession as ExtendedAuctionSessionDto | null}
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
                {...(typeof data.sealed_screen === "boolean" ? { dataSealedScreen: data.sealed_screen } : {})}
                canEnterSession={activeSession !== null && canEnterAuctionSession(activeSession, playerLocationId)}
                sessionWatched={data.session_watched}
                playerBalance={data.player_balance}
                playerId={playerId}
                equippedItems={equippedInvItems}
                reservedFeeLt={data.reserved_fee_lt}
                stoneMode={stoneMode}
                lang={lang}
                onFinishAuction={() => setSessionsOpen(true)}
                onRunAction={runAction}
              />

              <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
                <button
                  type="button"
                  className="ttd-wood-btn"
                  aria-expanded={showConsign}
                  onClick={() => setConsignOpen((v) => !v)}
                >
                  {uiText(lang, "Consign Item", "Ký gửi vật phẩm", "寄售物品")} {showConsign ? "▾" : "▸"}
                </button>
              </div>

              {showConsign && (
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
              )}
            </>
          )}
        </div>
      </div>
    </FullScreenParchmentShell>
  );
}

export default AuctionScreen;
