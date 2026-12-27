/**
 * Auto-registered `barter` side panel implementing v1 `barter_window.gd` 1:1 parity (`V12`).
 *
 * Removes double dark-wood header ribbon, pushes dynamic title via `useWindowDynamicTitle`,
 * restores strict top-down v1 flow: `BarterHeaderBar -> BarterSearch -> 2-Col Trays (or Tier-1)
 * -> BarterSelectedInspector -> Bottom BarterFooter (240x24 trough + Antique Gold Commit)`.
 */

import { useEffect, useMemo, useState } from "react";
import type { BarterDetailView, BarterItemDto, CharacterFinderView, MarketView } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../../audio/ui_cues.js";
import { fold } from "../../../l10n/text_norm.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { useWindowDynamicTitle } from "../../shell/WindowHostFooterContext.js";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import { loadPortraitManifest } from "../character/portrait_resolver.js";
import {
  ERROR_NOTICE_STYLE,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatLt,
  formatRealm,
  formatUserCommandError,
  resolvePortraitUrl,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import { BarterSelectedInspector, BarterTier1Pane } from "./BarterFooterBar.js";
import { BarterHeaderBar } from "./BarterHeaderBar.js";
import { BarterPartnerPanel } from "./barter_partner_panel.js";
import { BarterSideColumn } from "./BarterSideColumn.js";
import {
  WARM_MIN_ATTITUDE,
  buildBarterCommitCommand,
  classifyBarterTier1Error,
  computeBarterBootCalc,
  evaluateBarterCommitState,
  evaluateBarterHostPartner,
  formatBarterAutoSwitchNotice,
  mergeBarterPeerMeta,
  normalizeBarterBootState,
  reconcileBarterPartnerId,
  resolveBarterPartnerTier1Status,
  resolveDefaultBarterTab,
  selectBarterAutoBalanceIds,
  selectPreferredTier1PartnerId,
  type BarterBootDirection,
  type BarterTabId,
  type BarterTier1Feedback,
  type ExtendedBarterDetailView,
} from "./barter_helpers.js";

export const route: WindowRouteMeta = {
  kind: "barter",
  surface: "panel",
  titleKey: "ui.barter.title",
};

function BarterPanel({ subject, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedPartnerId = useResolvedSubject("barter", subject);
  const [selectedPartnerId, setSelectedPartnerId] = useState<string>(resolvedPartnerId);
  const [activeTab, setActiveTab] = useState<BarterTabId>("tier2");
  const [tabUserPinned, setTabUserPinned] = useState(false);
  const [rawSearch, setRawSearch] = useState("");
  const [foldedSearch, setFoldedSearch] = useState("");
  const [stoneFormat, setStoneFormat] = useState<"plain" | "graded">("plain");
  const [focusedItem, setFocusedItem] = useState<{ readonly item: BarterItemDto; readonly side: "player" | "partner" } | null>(null);
  const [giveIds, setGiveIds] = useState<readonly string[]>([]);
  const [takeIds, setTakeIds] = useState<readonly string[]>([]);
  const [bootDir, setBootDir] = useState<BarterBootDirection>("player");
  const [playerBoot, setPlayerBoot] = useState<number>(0);
  const [npcBoot, setNpcBoot] = useState<number>(0);
  const [playerBootDraft, setPlayerBootDraft] = useState<string>("");
  const [npcBootDraft, setNpcBootDraft] = useState<string>("");
  const [tier1Qty, setTier1Qty] = useState<number>(1);
  const [partnerUserPinned, setPartnerUserPinned] = useState(false);
  const [tier1Feedback, setTier1Feedback] = useState<Readonly<Record<string, BarterTier1Feedback>>>({});
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [, setManifestReady] = useState(0);

  const resetOffer = (): void => {
    setGiveIds([]);
    setTakeIds([]);
    setPlayerBoot(0);
    setNpcBoot(0);
    setPlayerBootDraft("");
    setNpcBootDraft("");
    setBootDir("player");
    setFocusedItem(null);
  };

  useEffect(() => {
    if (resolvedPartnerId.length > 0) {
      setSelectedPartnerId(resolvedPartnerId); setPartnerUserPinned(true); setTabUserPinned(false); setCmdStatus(null); resetOffer();
    }
  }, [resolvedPartnerId]);

  useEffect(() => {
    void loadPortraitManifest().then(() => setManifestReady((v) => v + 1));
  }, []);

  useEffect(() => {
    const onKeyDown = (ev: KeyboardEvent): void => {
      if ((ev.ctrlKey || ev.metaKey) && ev.key.toLowerCase() === "f") {
        const el = document.getElementById("barter-search-input");
        if (el instanceof HTMLInputElement) {
          ev.preventDefault();
          el.focus();
          el.select();
        }
      }
    };
    window.addEventListener("keydown", onKeyDown);
    return () => window.removeEventListener("keydown", onKeyDown);
  }, []);

  const reqPartnerId = selectedPartnerId.length > 0 ? selectedPartnerId : null;
  const query = useWindowQuery<BarterDetailView & { readonly kind: "barter_detail" }>(
    `barter_detail:${reqPartnerId ?? "default"}`,
    { kind: "barter_detail", partner_id: reqPartnerId },
  );
  const peersQuery = useWindowQuery<CharacterFinderView & { readonly kind: "character_finder" }>(
    "barter_peer_names_500",
    { kind: "character_finder", query: "", realm_filter: null, sect_filter: null, alive_only: true, offset: 0, limit: 500 },
  );
  const cargoQuery = useWindowQuery<MarketView & { readonly kind: "market_detail" }>(
    "market_detail:barter_cargo",
    { kind: "market_detail", market_id: null },
  );

  const data = query.data as (ExtendedBarterDetailView & { readonly kind: "barter_detail" }) | null;
  const peerMeta = useMemo(
    () => mergeBarterPeerMeta(peersQuery.data?.rows ?? [], data?.peers ?? []),
    [data?.peers, peersQuery.data?.rows],
  );

  useEffect(() => {
    if (data === null) return;
    const reconciled = reconcileBarterPartnerId(selectedPartnerId, data);
    if (reconciled !== selectedPartnerId) {
      setSelectedPartnerId(reconciled); setTabUserPinned(false); setCmdStatus(null); resetOffer();
    }
  }, [data, selectedPartnerId]);

  useEffect(() => {
    if (data === null || tabUserPinned) return;
    setActiveTab(resolveDefaultBarterTab(data.partner_attitude, data.player_items.length, data.partner_items.length));
  }, [data, tabUserPinned]);

  const activePartnerId = selectedPartnerId.length > 0 ? selectedPartnerId : (data?.partner_id ?? "");
  const activeTier1Status = resolveBarterPartnerTier1Status(data, activePartnerId, tier1Feedback);
  const preferredTier1Id = selectPreferredTier1PartnerId(data, activePartnerId, tier1Feedback);
  const alternativeTier1Peer = useMemo(() => {
    if (data === null || preferredTier1Id.length === 0 || preferredTier1Id === activePartnerId) return null;
    const label = peerMeta.get(preferredTier1Id)?.name ?? (preferredTier1Id === data.partner_id ? data.partner_name : preferredTier1Id);
    return { id: preferredTier1Id, name: label };
  }, [activePartnerId, data, peerMeta, preferredTier1Id]);
  const selectedPeerLookupQuery = useWindowQuery<CharacterFinderView & { readonly kind: "character_finder" }>(
    `barter_peer_exact:${activePartnerId}`,
    { kind: "character_finder", query: activePartnerId, realm_filter: null, sect_filter: null, alive_only: false, offset: 0, limit: 5 },
    activePartnerId.length > 0 && !peerMeta.has(activePartnerId) && activePartnerId !== data?.partner_id,
  );
  const exactPeer =
    peerMeta.get(activePartnerId) ??
    selectedPeerLookupQuery.data?.rows.find((r) => r.person_id === activePartnerId) ??
    null;

  const isHostActivePartner = data === null ? true : evaluateBarterHostPartner(activePartnerId, data.partner_id);
  const activePartnerLabel = exactPeer?.name ?? (activePartnerId === data?.partner_id ? data.partner_name : activePartnerId);
  const activeRealmIndex = exactPeer?.realm_index ?? data?.partner_realm_index ?? 0;

  useEffect(() => {
    if (data === null || activeTab !== "tier1" || partnerUserPinned) return;
    if (preferredTier1Id.length > 0 && preferredTier1Id !== activePartnerId) {
      const nextName = alternativeTier1Peer?.name ?? preferredTier1Id;
      setSelectedPartnerId(preferredTier1Id);
      resetOffer();
      setCmdStatus((prev) => prev !== null && !prev.ok && classifyBarterTier1Error(prev.errorCode, prev.message) === "tier2_only" ? { ok: true, errorCode: null, message: formatBarterAutoSwitchNotice(activePartnerLabel || activePartnerId, nextName, lang) } : null);
    }
  }, [activePartnerId, activePartnerLabel, activeTab, alternativeTier1Peer, data, lang, partnerUserPinned, preferredTier1Id]);

  useWindowDynamicTitle(
    "barter",
    data !== null && activePartnerLabel.length > 0 ? `${activePartnerLabel} (${formatRealm(activeRealmIndex, lang)})` : null,
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>, onResult?: (res: WindowCommandResult) => void): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    onResult?.(res);
    if (res.ok) {
      playGameSfx("sfx_trade_spirit_stones");
      resetOffer();
      query.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const toggleId = (list: readonly string[], id: string): readonly string[] =>
    list.includes(id) ? list.filter((x) => x !== id) : [...list, id];

  const visiblePlayerItems = useMemo(() => {
    const items = data?.player_items ?? [];
    return foldedSearch.length === 0 ? items : items.filter((it) => fold(`${it.name} ${it.category}`).includes(foldedSearch));
  }, [data?.player_items, foldedSearch]);
  const visiblePartnerItems = useMemo(() => {
    if (!isHostActivePartner) return [];
    const items = data?.partner_items ?? [];
    return foldedSearch.length === 0 ? items : items.filter((it) => fold(`${it.name} ${it.category}`).includes(foldedSearch));
  }, [data?.partner_items, foldedSearch, isHostActivePartner]);

  const giveSum = (data?.player_items ?? []).filter((it) => giveIds.includes(it.item_id)).reduce((acc, it) => acc + it.value_lt, 0);
  const takeSum = (data?.partner_items ?? []).filter((it) => takeIds.includes(it.item_id)).reduce((acc, it) => acc + it.value_lt, 0);

  const bootCalc = computeBarterBootCalc({
    giveSum,
    takeSum,
    giveCount: giveIds.length,
    takeCount: takeIds.length,
    playerBalance: data?.player_balance ?? 0,
    npcBalance: data?.partner_cash_max ?? null,
    bootDirection: bootDir,
    rawPlayerBoot: playerBoot,
    rawNpcBoot: npcBoot,
  });
  const {
    maxPlayerBoot,
    maxNpcBoot,
    effectiveBootDir,
    playerBootLt: clampedPlayerBoot,
    npcBootLt: clampedNpcBoot,
    effectiveGive,
    effectiveTake,
    totalVolume,
    balancePct,
    isAcceptable,
  } = bootCalc;

  useEffect(() => {
    const next = normalizeBarterBootState({
      giveSum, takeSum, giveCount: giveIds.length, takeCount: takeIds.length,
      bootDir, playerBoot, npcBoot, playerBootDraft, npcBootDraft, maxPlayerBoot, maxNpcBoot,
    });
    if (next.bootDir !== bootDir) setBootDir(next.bootDir);
    if (next.playerBoot !== playerBoot) setPlayerBoot(next.playerBoot);
    if (next.npcBoot !== npcBoot) setNpcBoot(next.npcBoot);
    if (next.playerBootDraft !== playerBootDraft) setPlayerBootDraft(next.playerBootDraft);
    if (next.npcBootDraft !== npcBootDraft) setNpcBootDraft(next.npcBootDraft);
  }, [bootDir, giveIds.length, giveSum, maxNpcBoot, maxPlayerBoot, npcBoot, npcBootDraft, playerBoot, playerBootDraft, takeIds.length, takeSum]);

  const activeBootDraft = effectiveBootDir === "player" ? playerBootDraft : npcBootDraft;
  const maxBootForDir = effectiveBootDir === "player" ? maxPlayerBoot : maxNpcBoot;
  const warmEnough = isHostActivePartner && (data?.partner_attitude ?? -100) >= WARM_MIN_ATTITUDE;
  const commitEval = evaluateBarterCommitState({
    isHostActivePartner, warmEnough, giveCount: giveIds.length, takeCount: takeIds.length, effectiveGive, effectiveTake,
  });
  const commitBlockedReason =
    commitEval.blockedCode === "mismatch"
      ? uiText(lang, "Switch back to host-loaded counterparty to commit barter.", "Chuyển về đối phương đã tải để chốt trao đổi.", "请切回已加载的交易对象。")
      : commitEval.blockedCode === "regard"
        ? uiText(lang, `Requires Warm regard (${WARM_MIN_ATTITUDE}+). Current: ${data?.partner_attitude ?? 0}.`, `Cần thái độ Ấm áp (${WARM_MIN_ATTITUDE}+). Hiện tại: ${data?.partner_attitude ?? 0}.`, `需要好感达友善（${WARM_MIN_ATTITUDE}+）。当前：${data?.partner_attitude ?? 0}。`)
        : commitEval.blockedCode === "empty"
          ? uiText(lang, "Select at least one item to barter.", "Chọn ít nhất 1 vật phẩm để trao đổi.", "请至少选择一件物品。")
          : null;

  const autoBalance = (): void => {
    if (data === null || takeSum <= 0) return;
    const { ids, shortfall } = selectBarterAutoBalanceIds(data.player_items, effectiveTake, clampedPlayerBoot);
    setGiveIds(ids);
    setCmdStatus(
      shortfall > 0
        ? { ok: false, message: uiText(lang, `Shortfall of ${formatLt(shortfall)} even with all eligible items selected.`, `Còn thiếu ${formatLt(shortfall)} dù đã chọn toàn bộ vật phẩm.`, `即使选齐全部物品仍差 ${formatLt(shortfall)}。`), errorCode: "insufficient_value" }
        : { ok: true, message: uiText(lang, "Auto-balanced using base item values; NPC appraisal multiplier applies on commit.", "Đã tự cân theo giá gốc; hệ số định giá NPC sẽ áp dụng khi chốt.", "已按基础估价自动配平；成交时按对方估价倍率核验。"), errorCode: null },
    );
    playUiCue(shortfall > 0 ? "refusal" : "button_click");
  };

  const matchBalance = (): void => {
    if (takeSum > giveSum) {
      const gap = Math.min(maxPlayerBoot, Math.ceil(takeSum - giveSum));
      setBootDir("player"); setNpcBoot(0); setNpcBootDraft(""); setPlayerBoot(gap); setPlayerBootDraft(gap > 0 ? String(gap) : "");
    } else if (giveSum > takeSum && maxNpcBoot > 0) {
      const gap = Math.min(maxNpcBoot, Math.floor(giveSum - takeSum));
      setBootDir("npc"); setPlayerBoot(0); setPlayerBootDraft(""); setNpcBoot(gap); setNpcBootDraft(gap > 0 ? String(gap) : "");
    }
    playUiCue("button_click");
  };

  const partnerPortrait =
    data !== null && isHostActivePartner
      ? resolvePortraitUrl({ person_id: activePartnerId || "npc", name: activePartnerLabel, age: exactPeer?.age ?? data.partner_age ?? 40, realm_index: activeRealmIndex, sect_id: null, sect_name: null })
      : "/assets/icons/ui/win_character.png";

  const carryWeight = cargoQuery.data?.cargo_weight ?? 0;
  const cargoCap = cargoQuery.data?.cargo_capacity && cargoQuery.data.cargo_capacity > 0 ? cargoQuery.data.cargo_capacity : 30;
  const disabledAll = busyCmd || locked;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 7, minHeight: "100%", color: "var(--ttd-ink-dark)" }} data-testid="window-barter">
      {cmdStatus !== null && (
        <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="barter-command-status">
          {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
        </div>
      )}
      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading Peer Barter...", "Đang tải Trao Đổi Vật Phẩm...", "正在载入易物台...")}</div>
      )}
      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {data !== null && (
        <>
          <BarterHeaderBar
            data={data}
            peerMeta={peerMeta}
            activePartnerId={activePartnerId}
            activePartnerLabel={activePartnerLabel}
            activeRealmIndex={activeRealmIndex}
            partnerPortrait={partnerPortrait}
            isHostActivePartner={isHostActivePartner}
            activeTab={activeTab}
            tier1Status={activeTier1Status}
            carryWeight={carryWeight}
            cargoCap={cargoCap}
            stoneFormat={stoneFormat}
            lang={lang}
            onSelectPartner={(pid) => { setSelectedPartnerId(pid); setPartnerUserPinned(true); setTabUserPinned(false); setCmdStatus(null); resetOffer(); }}
            onSwitchToHostPartner={() => { setSelectedPartnerId(data.partner_id ?? ""); setPartnerUserPinned(true); setTabUserPinned(false); setCmdStatus(null); resetOffer(); }}
            onSelectTab={(tab) => {
              setTabUserPinned(true);
              setActiveTab(tab);
              if (tab === "tier1" && preferredTier1Id.length > 0 && preferredTier1Id !== activePartnerId && (activeTier1Status === "tier2_only" || activeTier1Status === "no_stock")) {
                setSelectedPartnerId(preferredTier1Id); setPartnerUserPinned(false); resetOffer();
                setCmdStatus(activeTier1Status === "tier2_only" ? { ok: true, errorCode: null, message: formatBarterAutoSwitchNotice(activePartnerLabel || activePartnerId, alternativeTier1Peer?.name ?? preferredTier1Id, lang) } : null);
              }
            }}
            onToggleStoneFormat={() => setStoneFormat((prev) => (prev === "plain" ? "graded" : "plain"))}
          />

          <div className="ttd-v1-ground" style={{ flex: 1, display: "flex", flexDirection: "column", gap: 8, padding: 6, borderRadius: 2, border: "1px solid var(--ttd-sepia-line)" }}>
            <UncontrolledTextInput
              id="barter-search-input"
              className="ttd-input"
              type="search"
              defaultValue={rawSearch}
              ariaLabel={uiText(lang, "Search barter items", "Tìm vật phẩm trao đổi", "搜索易物物品")}
              placeholder={uiText(lang, "Search items... (Ctrl+F)", "Tìm vật phẩm... (Ctrl+F)", "搜索物品... (Ctrl+F)")}
              debounceMs={80}
              onDebouncedChange={(raw, folded) => { setRawSearch(raw); setFoldedSearch(folded); }}
            />

            {activeTab === "tier1" ? (
              <BarterTier1Pane
                partnerLabel={activePartnerLabel}
                isHostActivePartner={isHostActivePartner}
                activePartnerId={activePartnerId}
                tier1Status={activeTier1Status}
                alternativeTier1Peer={alternativeTier1Peer}
                tier1Qty={tier1Qty}
                foldedSearch={foldedSearch}
                disabledAll={disabledAll}
                lang={lang}
                onChangeTier1Qty={setTier1Qty}
                onSwitchPartner={(pid) => { setSelectedPartnerId(pid); setPartnerUserPinned(true); setCmdStatus(null); resetOffer(); }}
                onCommitTier1={() =>
                  void runAction(
                    () => dispatchWindowCommand({ kind: "auction_extra_op", op: "barter_tier1", auction_id: activePartnerId, lot_id: null, bid_lt: tier1Qty }),
                    (res) => {
                      if (res.ok) {
                        setTier1Feedback((prev) => ({ ...prev, [activePartnerId]: "capable" }));
                      } else {
                        const kind = classifyBarterTier1Error(res.errorCode, res.message);
                        if (kind !== null) setTier1Feedback((prev) => ({ ...prev, [activePartnerId]: kind }));
                      }
                    },
                  )
                }
              />
            ) : (
              <>
                <div data-testid="barter-tier2-heading" style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)", padding: "0 2px" }}>
                  <strong style={{ color: "var(--ttd-ink-dark)", fontFamily: "var(--ttd-font-heading)" }}>
                    {uiText(lang, "Tier-2 Non-Fungible Barter", "Trao Đổi Bậc 2 (Pháp Bảo & Bí Tịch)", "二阶非同质易物")}
                  </strong>
                  <span>
                    {uiText(lang, `Requires Regard ≥ ${WARM_MIN_ATTITUDE} · Fungible herbs & pills trade under Tier-1 or Market.`, `Cần thiện cảm ≥ ${WARM_MIN_ATTITUDE} · Linh thảo & đan dược giao dịch ở Bậc 1 hoặc Phường Thị.`, `需要好感 ≥ ${WARM_MIN_ATTITUDE} · 灵草与丹药请通过一阶易物或坊市交易。`)}
                  </span>
                </div>

                <div style={{ flex: 1, display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8 }}>
                  <BarterSideColumn
                    title={uiText(lang, "YOUR OFFER", "CỦA BẠN", "你的出价")}
                    headerIcon="/assets/icons/ui/win_inventory.png"
                    helperNote={uiText(lang, "Tier-2 trades split qty 1 per slot · Equipped items are never offered.", "Đổi bậc 2 tính lẻ từng món · Vật phẩm đang trang bị không xuất hiện.", "二阶易物按件计选 · 已装备物品不会列出。")}
                    pricePrefix="est"
                    items={visiblePlayerItems}
                    selectedIds={giveIds}
                    emptyText={uiText(lang, "No tradeable Tier-2 artifacts, manuals, or treasures held (fungible herbs & pills trade under Tier-1 or Market).", "Chưa có pháp bảo, công pháp hay bảo vật Bậc 2 khả dụng (linh thảo & đan dược giao dịch ở Bậc 1 hoặc Phường Thị).", "暂无可交换的二阶法宝、功法或珍宝（灵草丹药请走一阶易物或坊市）。")}
                    lang={lang}
                    sideTestId="barter-col-player"
                    onFocusItem={(item) => setFocusedItem({ item, side: "player" })}
                    onToggle={(id) => { setGiveIds((prev) => toggleId(prev, id)); playUiCue("tab_switch"); }}
                  />
                  <BarterSideColumn
                    title={uiText(lang, "THEIR UNEQUIPPED SURPLUS", "VẬT PHẨM DƯ CỦA ĐỐI PHƯƠNG", "对方闲置余品")}
                    headerIcon="/assets/icons/ui/medallion_trade_flow.png"
                    helperNote={uiText(lang, "Equipped & natal treasures stay locked by their owner.", "Trang bị đang dùng và bản mệnh bảo vật luôn bị khóa.", "对方已装备及本命之物不可交换。")}
                    pricePrefix="ask"
                    items={visiblePartnerItems}
                    selectedIds={takeIds}
                    emptyText={isHostActivePartner ? uiText(lang, "No Tier-2 items offered by peer.", "Đối phương chưa có vật phẩm Bậc 2 để đổi.", "对方暂无可换的二阶物品。") : uiText(lang, "Switch back to host-loaded peer to browse their satchel.", "Chọn lại đối phương mặc định để xem vật phẩm.", "请切回默认对象查看其行囊。")}
                    lang={lang}
                    sideTestId="barter-col-partner"
                    onFocusItem={(item) => setFocusedItem({ item, side: "partner" })}
                    onToggle={(id) => { setTakeIds((prev) => toggleId(prev, id)); playUiCue("tab_switch"); }}
                  />
                </div>

                {focusedItem !== null && (
                  <BarterSelectedInspector
                    item={focusedItem.item}
                    sideLabel={focusedItem.side === "player" ? uiText(lang, "Your Offer", "Của Bạn", "你的出价") : activePartnerLabel}
                    lang={lang}
                  />
                )}

                <BarterPartnerPanel
                  data={data}
                  activePartnerId={activePartnerId}
                  activePartnerLabel={activePartnerLabel}
                  isHostActivePartner={isHostActivePartner}
                  loading={query.loading}
                  giveSum={giveSum}
                  takeSum={takeSum}
                  giveCount={giveIds.length}
                  takeCount={takeIds.length}
                  effectiveBootDir={effectiveBootDir}
                  activeBootDraft={activeBootDraft}
                  maxBootForDir={maxBootForDir}
                  maxPlayerBoot={maxPlayerBoot}
                  maxNpcBoot={maxNpcBoot}
                  clampedPlayerBoot={clampedPlayerBoot}
                  clampedNpcBoot={clampedNpcBoot}
                  playerBoot={playerBoot}
                  npcBoot={npcBoot}
                  effectiveGive={effectiveGive}
                  effectiveTake={effectiveTake}
                  totalVolume={totalVolume}
                  balancePct={balancePct}
                  isAcceptable={isAcceptable}
                  commitBlockedReason={commitBlockedReason}
                  advisoryUnderOffer={commitEval.advisoryUnderOffer}
                  disabledAll={disabledAll}
                  lang={lang}
                  onSelectBootDir={(dir) => {
                    setBootDir(dir);
                    if (dir === "player") { setNpcBoot(0); setNpcBootDraft(""); } else { setPlayerBoot(0); setPlayerBootDraft(""); }
                  }}
                  onChangeBootDraft={(raw) => {
                    const v = Math.max(0, Math.min(maxBootForDir, Math.floor(Number(raw) || 0)));
                    if (effectiveBootDir === "player") { setPlayerBootDraft(raw); setPlayerBoot(v); } else { setNpcBootDraft(raw); setNpcBoot(v); }
                  }}
                  onBlurBootDraft={() => {
                    if (effectiveBootDir === "player") setPlayerBootDraft(clampedPlayerBoot > 0 ? String(clampedPlayerBoot) : "");
                    else setNpcBootDraft(clampedNpcBoot > 0 ? String(clampedNpcBoot) : "");
                  }}
                  onMatchBalance={matchBalance}
                  onCommitBarter={() => void runAction(() => dispatchWindowCommand(buildBarterCommitCommand({ partnerId: activePartnerId, giveIds, takeIds, playerBootLt: clampedPlayerBoot, npcBootLt: clampedNpcBoot })))}
                  onAutoBalance={autoBalance}
                  onResetOffer={resetOffer}
                />
              </>
            )}
          </div>
        </>
      )}
    </div>
  );
}

export default BarterPanel;
