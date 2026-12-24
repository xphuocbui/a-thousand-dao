/**
 * Auto-registered `barter` side panel backed by live `ViewReq::BarterDetail`.
 *
 * Displays counterparty attitude, appraisal balance meter comparing offered vs requested
 * Linh Thach value, toggleable item lists (virtualized past 30 rows), `BarterCommit`,
 * and tier-1 `AuctionExtraOp` trade requests.
 */

import { useState, type CSSProperties } from "react";
import type { BarterDetailView, BarterItemDto } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  VirtualList,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatLt,
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "barter",
  surface: "panel",
  hotkey: "v",
  titleKey: "ui.barter.title",
};

const ROW_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  gap: 6,
  padding: "5px 6px",
  borderBottom: "1px solid var(--ttd-tile-edge)",
  fontSize: "var(--ttd-text-compact)",
};

const METER_TRACK_STYLE: CSSProperties = {
  height: 10,
  borderRadius: 4,
  border: "1px solid var(--ttd-gilt)",
  backgroundColor: "var(--ttd-recess)",
  overflow: "hidden",
};

function BarterPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [selectedPartnerId, setSelectedPartnerId] = useState<string>("");
  const [giveIds, setGiveIds] = useState<readonly string[]>([]);
  const [takeIds, setTakeIds] = useState<readonly string[]>([]);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<BarterDetailView & { readonly kind: "barter_detail" }>(
    "barter_detail",
    { kind: "barter_detail" },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      setGiveIds([]);
      setTakeIds([]);
      query.refetch();
    }
  };

  const data = query.data;
  const activePartnerId =
    selectedPartnerId.length > 0 ? selectedPartnerId : (data?.partner_id ?? "");

  const toggleId = (list: readonly string[], id: string): readonly string[] =>
    list.includes(id) ? list.filter((x) => x !== id) : [...list, id];

  const giveSum = (data?.player_items ?? [])
    .filter((it) => giveIds.includes(it.item_id))
    .reduce((acc, it) => acc + it.value_lt, 0);
  const takeSum = (data?.partner_items ?? [])
    .filter((it) => takeIds.includes(it.item_id))
    .reduce((acc, it) => acc + it.value_lt, 0);
  const totalVolume = giveSum + takeSum;
  const balancePct =
    totalVolume > 0 ? Math.round((giveSum / totalVolume) * 100) : 50;
  const isAcceptable = giveSum + 1e-6 >= takeSum && (giveIds.length > 0 || takeIds.length > 0);

  const renderItemRow = (
    item: BarterItemDto,
    checked: boolean,
    onToggle: () => void,
  ) => (
    <label key={item.item_id} style={{ ...ROW_STYLE, cursor: "pointer" }}>
      <input type="checkbox" checked={checked} onChange={onToggle} />
      <span style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
        {item.name}
      </span>
      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
        {humanizeSlug(item.category)}
      </span>
      <span style={{ color: "var(--ttd-amber-wood)", whiteSpace: "nowrap" }}>
        {formatLt(item.value_lt)}
      </span>
    </label>
  );

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-barter">
      <WindowTooltipPortal />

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
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading Peer Barter...", "Đang tải Trao Đổi Vật Phẩm...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <>
          <section style={SECTION_STYLE}>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
              <div>
                <h2
                  style={{
                    margin: 0,
                    fontFamily: "var(--ttd-font-heading)",
                    fontSize: "var(--ttd-text-heading)",
                    color: "var(--ttd-brass)",
                  }}
                  data-testid="barter-partner-name"
                >
                  {data.partner_name}
                </h2>
                {activePartnerId.length > 0 && (
                  <EntityLink entityKey={activePartnerId} label={activePartnerId} targetKind="character" />
                )}
              </div>
              <span style={PILL_BADGE_STYLE}>
                {uiText(lang, "Attitude:", "Thái độ:")} {data.partner_attitude}
              </span>
            </div>

            {data.partner_ids.length > 1 && (
              <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
                <span style={{ color: "var(--ttd-bone-muted)" }}>
                  {uiText(lang, "Counterparty:", "Đối phương:")}
                </span>
                <select
                  className="ttd-input"
                  value={activePartnerId}
                  onChange={(ev) => setSelectedPartnerId(ev.target.value)}
                >
                  {data.partner_ids.map((pid) => (
                    <option key={pid} value={pid}>
                      {pid}
                    </option>
                  ))}
                </select>
              </label>
            )}

            <div style={STAT_GRID_STYLE}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Offering", "Đưa ra")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="barter-give-total">
                  {formatLt(giveSum)}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Requesting", "Yêu cầu")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="barter-take-total">
                  {formatLt(takeSum)}
                </span>
              </div>
            </div>

            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)" }}>
                <span style={{ color: "var(--ttd-bone-muted)" }}>
                  {uiText(lang, "Appraisal Balance Meter", "Cân Bằng Định Giá")}
                </span>
                <span
                  style={{
                    color:
                      totalVolume === 0
                        ? "var(--ttd-bone-muted)"
                        : isAcceptable
                          ? "var(--ttd-jade)"
                          : "var(--ttd-cinnabar-light)",
                  }}
                >
                  {totalVolume === 0
                    ? uiText(lang, "Neutral", "Cân bằng")
                    : isAcceptable
                      ? uiText(lang, "Fair / Favorable", "Đạt giá trị")
                      : uiText(lang, "Under-offered", "Chưa đủ giá")}
                </span>
              </div>
              <div style={METER_TRACK_STYLE} data-testid="barter-balance-meter">
                <div
                  style={{
                    height: "100%",
                    width: `${balancePct}%`,
                    backgroundColor:
                      totalVolume === 0
                        ? "var(--ttd-brass)"
                        : isAcceptable
                          ? "var(--ttd-jade)"
                          : "var(--ttd-cinnabar-light)",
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
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busyCmd || activePartnerId.length === 0}
                data-testid="btn-barter-tier1"
                onClick={() =>
                  void runAction(() =>
                    dispatchWindowCommand({
                      kind: "auction_extra_op",
                      op: "barter_tier1",
                      auction_id: activePartnerId,
                      lot_id: takeIds[0] ?? null,
                      bid_lt: takeSum > 0 ? takeSum : null,
                    }),
                  )
                }
              >
                {uiText(lang, "Tier-1 Offer", "Đổi Bậc 1")}
              </button>
              <span style={{ marginLeft: "auto", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                {formatLt(data.player_balance)}
              </span>
            </div>
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Your Offered Items", "Vật Phẩm Của Bạn")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.player_items.length}</span>
            </h3>
            {data.player_items.length > 30 ? (
              <VirtualList
                items={data.player_items}
                estimateSize={32}
                height={180}
                getItemKey={(it) => it.item_id}
                renderItem={(it) =>
                  renderItemRow(it, giveIds.includes(it.item_id), () =>
                    setGiveIds((prev) => toggleId(prev, it.item_id)),
                  )
                }
              />
            ) : data.player_items.length === 0 ? (
              <div style={NOTICE_STYLE}>
                {uiText(lang, "No unbound items available to offer.", "Không có vật phẩm khả dụng để đưa ra.")}
              </div>
            ) : (
              <div style={{ border: "1px solid var(--ttd-tile-edge)", borderRadius: 3, backgroundColor: "var(--ttd-recess)" }}>
                {data.player_items.map((it) =>
                  renderItemRow(it, giveIds.includes(it.item_id), () =>
                    setGiveIds((prev) => toggleId(prev, it.item_id)),
                  ),
                )}
              </div>
            )}
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Peer Items", "Vật Phẩm Đối Phương")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.partner_items.length}</span>
            </h3>
            {data.partner_items.length > 30 ? (
              <VirtualList
                items={data.partner_items}
                estimateSize={32}
                height={180}
                getItemKey={(it) => it.item_id}
                renderItem={(it) =>
                  renderItemRow(it, takeIds.includes(it.item_id), () =>
                    setTakeIds((prev) => toggleId(prev, it.item_id)),
                  )
                }
              />
            ) : data.partner_items.length === 0 ? (
              <div style={NOTICE_STYLE}>
                {uiText(lang, "Partner has no tradeable items listed.", "Đối phương không có vật phẩm trao đổi.")}
              </div>
            ) : (
              <div style={{ border: "1px solid var(--ttd-tile-edge)", borderRadius: 3, backgroundColor: "var(--ttd-recess)" }}>
                {data.partner_items.map((it) =>
                  renderItemRow(it, takeIds.includes(it.item_id), () =>
                    setTakeIds((prev) => toggleId(prev, it.item_id)),
                  ),
                )}
              </div>
            )}
          </section>
        </>
      )}
    </div>
  );
}

export default BarterPanel;
