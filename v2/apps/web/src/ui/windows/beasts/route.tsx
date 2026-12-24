/**
 * Auto-registered `beasts` side panel backed by live `ViewReq::BeastsDetail`.
 *
 * Authentic v1 2-tab Song-Ming window (`Spirit Beasts` + `Insect Colonies`) with
 * real painted portraits (`portraits/beasts/*.webp`) and insect icons (`icons/insects/*.png`).
 */

import { useState } from "react";
import type { BeastDto, BeastsDetailView, InventoryView } from "@ttd/bridge-types";
import { playUiCue } from "../../../audio/ui_cues.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  PANEL_KPI_STYLE,
  PANEL_TAB_ACTIVE_STYLE,
  PANEL_TAB_STYLE,
} from "../../components/panel_styles.js";
import { BeastsTab } from "./BeastsTab.js";
import { InsectsTab } from "./InsectsTab.js";

export const route: WindowRouteMeta = {
  kind: "beasts",
  surface: "panel",
  hotkey: "b",
  titleKey: "ui.beasts.title",
};

type BeastsTabId = "beasts" | "insects";

function BeastsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [activeTab, setActiveTab] = useState<BeastsTabId>("beasts");
  const [selectedFeedItem, setSelectedFeedItem] = useState<string>("");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<BeastsDetailView & { readonly kind: "beasts_detail" }>(
    "beasts_detail",
    { kind: "beasts_detail" },
  );
  const invQuery = useWindowQuery<InventoryView & { readonly kind: "inventory" }>(
    "beasts_inventory_eggs",
    { kind: "inventory", filter: null, category: null, offset: 0, limit: 200 },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) {
      query.refetch();
      invQuery.refetch();
    }
  };

  const data = query.data;
  const eggItems = (invQuery.data?.items ?? []).filter((it) => it.kind.toLowerCase().includes("egg"));
  const broodItems = (invQuery.data?.items ?? []).filter((it) => it.kind.toLowerCase().includes("brood"));
  const activeFeed =
    selectedFeedItem.length > 0 ? selectedFeedItem : (data?.feed_item_ids[0] ?? "");

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-beasts">
      <WindowTooltipPortal />

      <header
        className="ttd-kit-header-ribbon"
        style={{ display: "flex", alignItems: "center", gap: 10, padding: "6px 10px" }}
      >
        <span className="ttd-kit-crest-socket" style={{ width: 38, height: 38, flexShrink: 0 }}>
          <img src="/assets/icons/ui/win_beasts.png" alt="" aria-hidden="true" width={24} height={24} style={{ objectFit: "contain" }} />
        </span>
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 600, color: "var(--ttd-gold-text)" }}>
            {uiText(lang, "Spirit Beasts & Colonies", "Linh Thú & Trùng Bầy")}
          </div>
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
            {uiText(lang, "Tamed companions, natal bonds & spirit insect swarms", "Đồng hành bản mệnh và bầy linh trùng")}
          </div>
        </div>
      </header>

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="beasts-command-status"
        >
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading Spirit Beasts & Colonies...", "Đang tải Linh Thú & Trùng Bầy...")}
        </div>
      )}

      {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}

      {data !== null && (
        <>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(3, minmax(0, 1fr))", gap: 6, fontVariantNumeric: "tabular-nums" }}>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Beasts", "Linh thú")}</span>
              <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }} data-testid="beasts-count">
                {data.beasts.length}
              </strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Colonies", "Trùng bầy")}</span>
              <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }} data-testid="colonies-count">
                {data.colonies.length}
              </strong>
            </div>
            <div style={PANEL_KPI_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Feed Cores", "Yêu đan")}</span>
              <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>
                {data.feed_item_ids.length}
              </strong>
            </div>
          </div>

          <div style={FILTER_ROW_STYLE}>
            <button
              type="button"
              style={activeTab === "beasts" ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid="beasts-tab-beasts"
              onClick={() => {
                setActiveTab("beasts");
                playUiCue("tab_switch");
              }}
            >
              <img src="/assets/portraits/beasts/family_lynx_tiger.webp" alt="" aria-hidden="true" width={16} height={16} style={{ borderRadius: 3, objectFit: "cover" }} />
              {uiText(lang, "Spirit Beasts", "Linh Thú")} ({data.beasts.length})
            </button>
            <button
              type="button"
              style={activeTab === "insects" ? PANEL_TAB_ACTIVE_STYLE : PANEL_TAB_STYLE}
              data-testid="beasts-tab-insects"
              onClick={() => {
                setActiveTab("insects");
                playUiCue("tab_switch");
              }}
            >
              <img src="/assets/icons/insects/thiet_khai.png" alt="" aria-hidden="true" width={16} height={16} style={{ objectFit: "contain" }} />
              {uiText(lang, "Insect Colonies", "Trùng Bầy")} ({data.colonies.length})
            </button>
          </div>

          {activeTab === "beasts" ? (
            <BeastsTab
              beasts={data.beasts}
              eggItems={eggItems}
              feedItemIds={data.feed_item_ids}
              selectedFeed={activeFeed}
              lang={lang}
              busy={busyCmd}
              onSelectFeed={setSelectedFeedItem}
              onBeastOp={(op, entityId, targetId = null, valueBool = null, materialIds = []) =>
                void runAction(() =>
                  dispatchWindowCommand({
                    kind: "beast_colony_op",
                    op,
                    entity_id: entityId,
                    target_id: targetId,
                    value_i32: null,
                    value_bool: valueBool,
                    material_ids: [...materialIds],
                  }),
                )
              }
              onToggleActive={(beast: BeastDto) =>
                void runAction(() =>
                  dispatchWindowCommand({
                    kind: "beast_colony_op",
                    op: "toggle_beast_active",
                    entity_id: beast.entity_id,
                    target_id: null,
                    value_i32: null,
                    value_bool: !beast.active_in_combat,
                    material_ids: [],
                  }),
                )
              }
            />
          ) : (
            <InsectsTab
              colonies={data.colonies}
              broodItems={broodItems}
              lang={lang}
              busy={busyCmd}
              onColonyOp={(op, colonyId, targetId = null, valueI32 = null, valueBool = null) =>
                void runAction(() =>
                  dispatchWindowCommand({
                    kind: "beast_colony_op",
                    op,
                    entity_id: colonyId,
                    target_id: targetId,
                    value_i32: valueI32,
                    value_bool: valueBool,
                    material_ids: [],
                  }),
                )
              }
            />
          )}
        </>
      )}
    </div>
  );
}

export default BeastsPanel;
