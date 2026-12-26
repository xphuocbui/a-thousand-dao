/**
 * Auto-registered `barter` side panel backed by live `ViewReq::BarterDetail`.
 *
 * Fixes RC08-P1-36 (`WARM_MIN_ATTITUDE = 10` & under-offer/0-for-N/host-partner commit
 * gates, peer names > 100, hidden fallback attitude/portrait on mismatch, autoBalance
 * shortfall notice, Spirit-Stone Boot preview), RC08-P1-47 (removed colliding hotkey `"v"`,
 * honors `locked`), RC08-P2-04 (`zh_CN`), RC08-P3-09 (removed redundant tooltip portal),
 * and RC08-P3-10 (real age/realm in portrait resolver).
 */

import { useEffect, useMemo, useState } from "react";
import type { BarterDetailView, CharacterFinderView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { loadPortraitManifest } from "../character/portrait_resolver.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  dispatchWindowCommand,
  formatLt,
  formatUserCommandError,
  resolvePortraitUrl,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import { BarterPartnerPanel } from "./barter_partner_panel.js";
import { BarterSideColumn } from "./BarterSideColumn.js";
import {
  WARM_MIN_ATTITUDE,
  buildBarterCommitCommand,
  computeBarterBootCalc,
  evaluateBarterCommitState,
  evaluateBarterHostPartner,
  mergeBarterPeerMeta,
  normalizeBarterBootState,
  reconcileBarterPartnerId,
  selectBarterAutoBalanceIds,
  type BarterBootDirection,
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
  const resetOffer = (): void => {
    setGiveIds([]);
    setTakeIds([]);
    setPlayerBoot(0);
    setNpcBoot(0);
    setPlayerBootDraft("");
    setNpcBootDraft("");
    setBootDir("player");
  };

  useEffect(() => {
    if (resolvedPartnerId.length > 0) {
      setSelectedPartnerId(resolvedPartnerId);
      resetOffer();
    }
  }, [resolvedPartnerId]);
  const [giveIds, setGiveIds] = useState<readonly string[]>([]);
  const [takeIds, setTakeIds] = useState<readonly string[]>([]);
  const [bootDir, setBootDir] = useState<BarterBootDirection>("player");
  const [playerBoot, setPlayerBoot] = useState<number>(0);
  const [npcBoot, setNpcBoot] = useState<number>(0);
  const [playerBootDraft, setPlayerBootDraft] = useState<string>("");
  const [npcBootDraft, setNpcBootDraft] = useState<string>("");
  const [tier1Qty, setTier1Qty] = useState<number>(1);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [, setManifestReady] = useState(0);

  useEffect(() => {
    void loadPortraitManifest().then(() => setManifestReady((v) => v + 1));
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

  const data = query.data;
  const peerMeta = useMemo(
    () => mergeBarterPeerMeta(peersQuery.data?.rows ?? [], data?.peers ?? []),
    [data?.peers, peersQuery.data?.rows],
  );

  // Auto-reconcile stale/remote selectedPartnerId to host-loaded colocated peer (`RC15-8C-P1-03`).
  useEffect(() => {
    if (data === null) return;
    const reconciled = reconcileBarterPartnerId(selectedPartnerId, data);
    if (reconciled !== selectedPartnerId) {
      setSelectedPartnerId(reconciled);
      resetOffer();
    }
  }, [data, selectedPartnerId]);

  const activePartnerId =
    selectedPartnerId.length > 0 ? selectedPartnerId : (data?.partner_id ?? "");
  const selectedPeerLookupQuery = useWindowQuery<CharacterFinderView & { readonly kind: "character_finder" }>(
    `barter_peer_exact:${activePartnerId}`,
    { kind: "character_finder", query: activePartnerId, realm_filter: null, sect_filter: null, alive_only: false, offset: 0, limit: 5 },
    activePartnerId.length > 0 && !peerMeta.has(activePartnerId) && activePartnerId !== data?.partner_id,
  );

  const exactPeer =
    peerMeta.get(activePartnerId) ??
    selectedPeerLookupQuery.data?.rows.find((r) => r.person_id === activePartnerId) ??
    null;

  const isHostActivePartner =
    data === null ? true : evaluateBarterHostPartner(activePartnerId, data.partner_id);
  const activePartnerLabel =
    exactPeer?.name ??
    (activePartnerId === data?.partner_id ? data.partner_name : activePartnerId);

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) {
      resetOffer();
      query.refetch();
    }
  };

  const toggleId = (list: readonly string[], id: string): readonly string[] =>
    list.includes(id) ? list.filter((x) => x !== id) : [...list, id];

  const giveSum = (data?.player_items ?? [])
    .filter((it) => giveIds.includes(it.item_id))
    .reduce((acc, it) => acc + it.value_lt, 0);
  const takeSum = (data?.partner_items ?? [])
    .filter((it) => takeIds.includes(it.item_id))
    .reduce((acc, it) => acc + it.value_lt, 0);

  const bootCalc = computeBarterBootCalc({
    giveSum,
    takeSum,
    giveCount: giveIds.length,
    takeCount: takeIds.length,
    playerBalance: data?.player_balance ?? 0,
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
      giveSum,
      takeSum,
      giveCount: giveIds.length,
      takeCount: takeIds.length,
      bootDir,
      playerBoot,
      npcBoot,
      playerBootDraft,
      npcBootDraft,
      maxPlayerBoot,
      maxNpcBoot,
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
    isHostActivePartner,
    warmEnough,
    giveCount: giveIds.length,
    takeCount: takeIds.length,
    effectiveGive,
    effectiveTake,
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
    if (shortfall > 0) {
      setCmdStatus({
        ok: false,
        message: uiText(
          lang,
          `Shortfall of ${formatLt(shortfall)} even with all eligible items selected (NPC appraisal multiplier may shift final acceptance).`,
          `Còn thiếu ${formatLt(shortfall)} dù đã chọn toàn bộ vật phẩm (hệ số định giá NPC có thể ảnh hưởng mức chấp nhận).`,
          `即使选齐全部物品仍差 ${formatLt(shortfall)}（对方估价倍率可能影响成交）。`,
        ),
        errorCode: "insufficient_value",
      });
      playUiCue("refusal");
    } else {
      setCmdStatus({
        ok: true,
        message: uiText(
          lang,
          "Auto-balanced using base item values; NPC appraisal multiplier applies on commit.",
          "Đã tự cân theo giá gốc; hệ số định giá NPC sẽ áp dụng khi chốt.",
          "已按基础估价自动配平；成交时按对方估价倍率核验。",
        ),
        errorCode: null,
      });
      playUiCue("button_click");
    }
  };

  const partnerPortrait =
    data !== null && isHostActivePartner
      ? resolvePortraitUrl({
          person_id: activePartnerId || "npc",
          name: activePartnerLabel,
          age: exactPeer?.age ?? data.partner_age ?? 40,
          realm_index: exactPeer?.realm_index ?? data.partner_realm_index ?? 1,
          sect_id: null,
          sect_name: null,
        })
      : "/assets/icons/ui/win_character.png";

  const disabledAll = busyCmd || locked;

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-barter">
      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 42, height: 42, flexShrink: 0 }}>
          <img
            src={partnerPortrait}
            alt={activePartnerLabel}
            width={34}
            height={34}
            style={{ width: "100%", height: "100%", borderRadius: "50%", objectFit: "cover", objectPosition: "top center" }}
          />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <h2
            style={{
              margin: 0,
              fontFamily: "var(--ttd-font-heading)",
              fontSize: "var(--ttd-text-large)",
              color: "var(--ttd-gold-text)",
              overflow: "hidden",
              textOverflow: "ellipsis",
              whiteSpace: "nowrap",
            }}
            data-testid="barter-partner-name"
          >
            {data !== null ? activePartnerLabel : uiText(lang, "Barter Table", "Bàn Trao Đổi", "以物易物")}
          </h2>
          {activePartnerId.length > 0 && (
            <EntityLink
              entityKey={activePartnerId}
              label={uiText(lang, "Inspect profile", "Xem hồ sơ", "查看人物")}
              targetKind="character"
              style={{ color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)" }}
            />
          )}
        </div>
        {data !== null && (
          <span
            style={{
              ...PILL_BADGE_STYLE,
              backgroundColor: "var(--ttd-lacquer-deep)",
              color: "var(--ttd-gold-tab)",
              borderColor: "var(--ttd-brass-bright)",
              gap: 4,
            }}
          >
            <img src="/assets/icons/hud/res_linh_thach.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
            {formatLt(data.player_balance)}
          </span>
        )}
      </header>

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="barter-command-status"
        >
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
          <BarterPartnerPanel
            data={data}
            peerMeta={peerMeta}
            activePartnerId={activePartnerId}
            activePartnerLabel={activePartnerLabel}
            isHostActivePartner={isHostActivePartner}
            warmEnough={warmEnough}
            loading={query.loading}
            giveSum={giveSum}
            takeSum={takeSum}
            giveCount={giveIds.length}
            takeCount={takeIds.length}
            effectiveBootDir={effectiveBootDir}
            activeBootDraft={activeBootDraft}
            maxBootForDir={maxBootForDir}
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
            tier1Qty={tier1Qty}
            disabledAll={disabledAll}
            lang={lang}
            onSelectPartner={(pid) => {
              setSelectedPartnerId(pid);
              resetOffer();
            }}
            onSwitchToHostPartner={() => {
              setSelectedPartnerId(data.partner_id ?? "");
              resetOffer();
            }}
            onSelectBootDir={(dir) => {
              setBootDir(dir);
              if (dir === "player") {
                setNpcBoot(0);
                setNpcBootDraft("");
              } else {
                setPlayerBoot(0);
                setPlayerBootDraft("");
              }
            }}
            onChangeBootDraft={(raw) => {
              const v = Math.max(0, Math.min(maxBootForDir, Math.floor(Number(raw) || 0)));
              if (effectiveBootDir === "player") {
                setPlayerBootDraft(raw);
                setPlayerBoot(v);
              } else {
                setNpcBootDraft(raw);
                setNpcBoot(v);
              }
            }}
            onBlurBootDraft={() => {
              if (effectiveBootDir === "player") {
                setPlayerBootDraft(clampedPlayerBoot > 0 ? String(clampedPlayerBoot) : "");
              } else {
                setNpcBootDraft(clampedNpcBoot > 0 ? String(clampedNpcBoot) : "");
              }
            }}
            onChangeTier1Qty={setTier1Qty}
            onCommitBarter={() =>
              void runAction(() =>
                dispatchWindowCommand(
                  buildBarterCommitCommand({
                    partnerId: activePartnerId,
                    giveIds,
                    takeIds,
                    playerBootLt: clampedPlayerBoot,
                    npcBootLt: clampedNpcBoot,
                  }),
                ),
              )
            }
            onCommitTier1={() =>
              void runAction(() =>
                dispatchWindowCommand({
                  kind: "auction_extra_op",
                  op: "barter_tier1",
                  auction_id: activePartnerId,
                  lot_id: null,
                  bid_lt: tier1Qty,
                }),
              )
            }
            onAutoBalance={autoBalance}
            onResetOffer={resetOffer}
          />

          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8 }}>
            <BarterSideColumn
              title={uiText(lang, "Your Offer", "Của Bạn", "你的出价")}
              items={data.player_items}
              selectedIds={giveIds}
              emptyText={uiText(lang, "No tradeable items held.", "Không có vật phẩm khả dụng.", "暂无可交易物品。")}
              lang={lang}
              sideTestId="barter-col-player"
              onToggle={(id) => {
                setGiveIds((prev) => toggleId(prev, id));
                playUiCue("tab_switch");
              }}
            />
            <BarterSideColumn
              title={uiText(lang, "Counterparty", "Đối Phương", "对方物品")}
              items={isHostActivePartner ? data.partner_items : []}
              selectedIds={takeIds}
              emptyText={
                isHostActivePartner
                  ? uiText(lang, "No items offered by peer.", "Đối phương không có vật phẩm.", "对方暂无可换物品。")
                  : uiText(lang, "Switch back to host-loaded peer to browse their satchel.", "Chọn lại đối phương mặc định để xem vật phẩm.", "请切回默认对象查看其行囊。")
              }
              lang={lang}
              sideTestId="barter-col-partner"
              onToggle={(id) => {
                setTakeIds((prev) => toggleId(prev, id));
                playUiCue("tab_switch");
              }}
            />
          </div>
        </>
      )}
    </div>
  );
}

export default BarterPanel;
