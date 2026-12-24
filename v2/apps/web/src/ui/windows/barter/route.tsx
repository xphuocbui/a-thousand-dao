/**
 * Auto-registered `barter` side panel backed by live `ViewReq::BarterDetail`.
 *
 * Authentic v1 2-column Song-Ming Barter Table with counterparty portrait & regard
 * meter, painted `resolveItemIcon` offer grids, valuation scale with Linh Thach icon,
 * auto-balance helper, `barter_commit`, and `barter_tier1`.
 */

import { useEffect, useState } from "react";
import type { BarterDetailView, CharacterFinderView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { loadPortraitManifest } from "../character/portrait_resolver.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  resolvePortraitUrl,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import { PANEL_KPI_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { BarterSideColumn } from "./BarterSideColumn.js";

export const route: WindowRouteMeta = {
  kind: "barter",
  surface: "panel",
  hotkey: "v",
  titleKey: "ui.barter.title",
};

function BarterPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [selectedPartnerId, setSelectedPartnerId] = useState<string>("");
  const [giveIds, setGiveIds] = useState<readonly string[]>([]);
  const [takeIds, setTakeIds] = useState<readonly string[]>([]);
  const [tier1Qty, setTier1Qty] = useState<number>(1);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);
  const [, setManifestReady] = useState(0);

  useEffect(() => {
    void loadPortraitManifest().then(() => setManifestReady((v) => v + 1));
  }, []);

  const query = useWindowQuery<BarterDetailView & { readonly kind: "barter_detail" }>(
    "barter_detail",
    { kind: "barter_detail" },
  );
  const peersQuery = useWindowQuery<CharacterFinderView & { readonly kind: "character_finder" }>(
    "barter_peer_names",
    { kind: "character_finder", query: "", realm_filter: null, sect_filter: null, alive_only: true, offset: 0, limit: 100 },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) {
      setGiveIds([]);
      setTakeIds([]);
      query.refetch();
    }
  };

  const data = query.data;
  const peerNames = new Map<string, string>();
  for (const row of peersQuery.data?.rows ?? []) {
    peerNames.set(row.person_id, row.name);
  }
  const activePartnerId =
    selectedPartnerId.length > 0 ? selectedPartnerId : (data?.partner_id ?? "");
  const isHostActivePartner = data === null || data.partner_id === null || activePartnerId === data.partner_id;
  const activePartnerLabel =
    peerNames.get(activePartnerId) ??
    (activePartnerId === data?.partner_id ? data.partner_name : activePartnerId);

  const toggleId = (list: readonly string[], id: string): readonly string[] =>
    list.includes(id) ? list.filter((x) => x !== id) : [...list, id];

  const giveSum = (data?.player_items ?? [])
    .filter((it) => giveIds.includes(it.item_id))
    .reduce((acc, it) => acc + it.value_lt, 0);
  const takeSum = (data?.partner_items ?? [])
    .filter((it) => takeIds.includes(it.item_id))
    .reduce((acc, it) => acc + it.value_lt, 0);
  const totalVolume = giveSum + takeSum;
  const balancePct = totalVolume > 0 ? Math.round((giveSum / totalVolume) * 100) : 50;
  const isAcceptable = giveSum + 1e-6 >= takeSum && (giveIds.length > 0 || takeIds.length > 0);
  const attitudePct = Math.max(0, Math.min(100, ((data?.partner_attitude ?? 0) + 100) / 2));

  const autoBalance = (): void => {
    if (data === null || takeSum <= 0) return;
    const sorted = [...data.player_items].sort((a, b) => a.value_lt - b.value_lt);
    const next: string[] = [];
    let acc = 0;
    for (const item of sorted) {
      if (acc >= takeSum) break;
      next.push(item.item_id);
      acc += item.value_lt;
    }
    setGiveIds(next);
    playUiCue("button_click");
  };

  const partnerPortrait =
    data !== null
      ? resolvePortraitUrl({
          person_id: activePartnerId || "npc",
          name: data.partner_name,
          age: 40,
          realm_index: 1,
          sect_id: null,
          sect_name: null,
        })
      : "/assets/icons/ui/win_character.png";

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-barter">
      <WindowTooltipPortal />

      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 42, height: 42, flexShrink: 0 }}>
          <img
            src={partnerPortrait}
            alt={data?.partner_name ?? ""}
            width={34}
            height={34}
            style={{ width: "100%", height: "100%", borderRadius: "50%", objectFit: "cover" }}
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
            {data !== null ? activePartnerLabel : uiText(lang, "Barter Table", "Bàn Trao Đổi")}
          </h2>
          {activePartnerId.length > 0 && (
            <EntityLink
              entityKey={activePartnerId}
              label={activePartnerLabel}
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
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>{uiText(lang, "Loading Peer Barter...", "Đang tải Trao Đổi Vật Phẩm...")}</div>
      )}

      {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

      {data !== null && (
        <>
          <section style={PANEL_SECTION_STYLE}>
            <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
              {data.partner_ids.length > 1 && (
                <select
                  className="ttd-input"
                  value={activePartnerId}
                  aria-label={uiText(lang, "Counterparty", "Đối phương")}
                  onChange={(ev) => {
                    setSelectedPartnerId(ev.target.value);
                    setGiveIds([]);
                    setTakeIds([]);
                    playUiCue("tab_switch");
                  }}
                >
                  {data.partner_ids.map((pid) => (
                    <option key={pid} value={pid}>
                      {peerNames.get(pid) ?? (pid === data.partner_id ? data.partner_name : pid)}
                    </option>
                  ))}
                </select>
              )}
              <div style={{ flex: 1, minWidth: 120 }}>
                <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)" }}>
                  <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Regard", "Thái độ")}</span>
                  <strong style={{ color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                    {data.partner_attitude}
                  </strong>
                </div>
                <div className="ttd-kit-bar-trough" style={{ height: 7, marginTop: 2 }}>
                  <div style={{ width: `${attitudePct}%`, height: "100%", backgroundColor: data.partner_attitude >= 0 ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }} />
                </div>
              </div>
            </div>

            <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
              <div style={PANEL_KPI_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Your Offer", "Đưa ra")}</span>
                <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }} data-testid="barter-give-total">
                  {formatLt(giveSum)}
                </strong>
              </div>
              <div style={PANEL_KPI_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Counterparty", "Yêu cầu")}</span>
                <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }} data-testid="barter-take-total">
                  {formatLt(takeSum)}
                </strong>
              </div>
            </div>

            <div style={{ display: "flex", flexDirection: "column", gap: 3 }}>
              <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)" }}>
                <span style={{ display: "inline-flex", alignItems: "center", gap: 4, color: "var(--ttd-ink-muted)" }}>
                  <img src="/assets/icons/ui/medallion_trade_flow.png" alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
                  {uiText(lang, "Appraisal Balance Meter", "Cân Bằng Định Giá")}
                </span>
                <strong style={{ color: totalVolume === 0 ? "var(--ttd-ink-muted)" : isAcceptable ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)" }}>
                  {totalVolume === 0
                    ? uiText(lang, "Neutral", "Cân bằng")
                    : isAcceptable
                      ? uiText(lang, "Fair / Favorable", "Đạt giá trị")
                      : uiText(lang, "Under-offered", "Chưa đủ giá")}
                </strong>
              </div>
              <div className="ttd-kit-bar-trough" style={{ height: 10 }} data-testid="barter-balance-meter">
                <div
                  style={{
                    height: "100%",
                    width: `${balancePct}%`,
                    backgroundColor: totalVolume === 0 ? "var(--ttd-brass)" : isAcceptable ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
                  }}
                />
              </div>
            </div>

            <div style={FILTER_ROW_STYLE}>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busyCmd || activePartnerId.length === 0 || (giveIds.length === 0 && takeIds.length === 0)}
                data-testid="btn-barter-commit"
                onClick={() =>
                  void runAction(() =>
                    dispatchWindowCommand({
                      kind: "barter_commit",
                      partner_id: activePartnerId,
                      give_item_ids: [...giveIds],
                      take_item_ids: [...takeIds],
                    }),
                  )
                }
              >
                {uiText(lang, "Commit Barter", "Chốt Trao Đổi")}
              </button>
              <label style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)" }}>
                <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "T1 Qty:", "SL B1:")}</span>
                <input
                  type="number"
                  min={1}
                  max={99}
                  value={tier1Qty}
                  className="ttd-input"
                  style={{ flex: "none", width: 54 }}
                  data-testid="barter-tier1-qty"
                  onChange={(ev) => setTier1Qty(Math.max(1, Math.min(99, Math.round(Number(ev.target.value) || 1))))}
                />
              </label>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busyCmd || activePartnerId.length === 0}
                data-testid="btn-barter-tier1"
                title={uiText(lang, `Pays ${tier1Qty * 10} LT (10 LT per tier-1 item).`, `Trả ${tier1Qty * 10} LT (10 LT mỗi món bậc 1).`)}
                onClick={() =>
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
              >
                {uiText(lang, `Tier-1 Offer (${tier1Qty * 10} LT)`, `Đổi Bậc 1 (${tier1Qty * 10} LT)`)}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={takeSum <= 0 || data.player_items.length === 0}
                onClick={autoBalance}
              >
                {uiText(lang, "Auto-Balance", "Tự cân giá")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={giveIds.length === 0 && takeIds.length === 0}
                onClick={() => {
                  setGiveIds([]);
                  setTakeIds([]);
                }}
              >
                {uiText(lang, "Clear", "Xóa chọn")}
              </button>
            </div>
          </section>

          {!isHostActivePartner && (
            <div style={NOTICE_STYLE} role="status" data-testid="barter-partner-mismatch">
              {uiText(
                lang,
                `Host barter inventory currently loads for ${data.partner_name} (${data.partner_id}). Tier-1 offers still target ${activePartnerLabel}.`,
                `Kho đồ trao đổi hiện chỉ tải cho ${data.partner_name} (${data.partner_id}). Đổi Bậc 1 vẫn gửi tới ${activePartnerLabel}.`,
              )}
            </div>
          )}

          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8 }}>
            <BarterSideColumn
              title={uiText(lang, "Your Offer", "Của Bạn")}
              items={data.player_items}
              selectedIds={giveIds}
              emptyText={uiText(lang, "No tradeable items held.", "Không có vật phẩm khả dụng.")}
              lang={lang}
              sideTestId="barter-col-player"
              onToggle={(id) => {
                setGiveIds((prev) => toggleId(prev, id));
                playUiCue("tab_switch");
              }}
            />
            <BarterSideColumn
              title={uiText(lang, "Counterparty", "Đối Phương")}
              items={isHostActivePartner ? data.partner_items : []}
              selectedIds={takeIds}
              emptyText={
                isHostActivePartner
                  ? uiText(lang, "No items offered by peer.", "Đối phương không có vật phẩm.")
                  : uiText(lang, "Switch back to host-loaded peer to browse their satchel.", "Chọn lại đối phương mặc định để xem vật phẩm.")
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
