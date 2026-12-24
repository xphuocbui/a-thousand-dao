/**
 * Auto-registered `beasts` side panel backed by live `ViewReq::BeastsDetail`.
 *
 * Manages spirit beasts (natal bind, feed core, tend, advance, rename, active toggle,
 * hatch, release) and insect colonies (mode, deploy, stone substitute, swarm evolve,
 * hatch, cull, disband).
 */

import { useState, type CSSProperties } from "react";
import type { BeastsDetailView } from "@ttd/bridge-types";
import { UncontrolledTextInput } from "../../input/UncontrolledTextInput.js";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  PlaceholderArt,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatNum,
  formatRealm,
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "beasts",
  surface: "panel",
  hotkey: "b",
  titleKey: "ui.beasts.title",
};

const CARD_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 6,
  padding: "8px 9px",
  border: "1px solid var(--ttd-tile-edge)",
  borderRadius: 4,
  backgroundColor: "var(--ttd-recess)",
  fontSize: "var(--ttd-text-compact)",
};

const COLONY_MODES = ["breed", "harvest", "deploy", "rest"] as const;

function BeastsPanel(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [selectedFeedItem, setSelectedFeedItem] = useState<string>("");
  const [renameDrafts, setRenameDrafts] = useState<Readonly<Record<string, string>>>({});
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<BeastsDetailView & { readonly kind: "beasts_detail" }>(
    "beasts_detail",
    { kind: "beasts_detail" },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    if (res.ok) {
      query.refetch();
    }
  };

  const data = query.data;
  const activeFeed =
    selectedFeedItem.length > 0 ? selectedFeedItem : (data?.feed_item_ids[0] ?? "");

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-beasts">
      <WindowTooltipPortal />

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

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert">
          {query.error}
        </div>
      )}

      {data !== null && (
        <>
          <div style={{ ...STAT_GRID_STYLE, gridTemplateColumns: "repeat(3, minmax(0, 1fr))" }}>
            <div style={KPI_BOX_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Beasts", "Linh thú")}</span>
              <span style={KPI_VALUE_STYLE} data-testid="beasts-count">
                {data.beasts.length}
              </span>
            </div>
            <div style={KPI_BOX_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Colonies", "Trùng bầy")}</span>
              <span style={KPI_VALUE_STYLE} data-testid="colonies-count">
                {data.colonies.length}
              </span>
            </div>
            <div style={KPI_BOX_STYLE}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Feed Cores", "Yêu đan")}</span>
              <span style={KPI_VALUE_STYLE}>{data.feed_item_ids.length}</span>
            </div>
          </div>

          {data.feed_item_ids.length > 0 && (
            <section style={SECTION_STYLE}>
              <label style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-compact)" }}>
                <span style={{ color: "var(--ttd-bone-muted)" }}>
                  {uiText(lang, "Feed Core:", "Thức ăn:")}
                </span>
                <select
                  className="ttd-input"
                  value={activeFeed}
                  onChange={(ev) => setSelectedFeedItem(ev.target.value)}
                >
                  {data.feed_item_ids.map((fid) => (
                    <option key={fid} value={fid}>
                      {fid}
                    </option>
                  ))}
                </select>
              </label>
            </section>
          )}

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Spirit Beasts", "Linh Thú")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.beasts.length}</span>
            </h3>
            {data.beasts.length === 0 ? (
              <div style={NOTICE_STYLE} data-testid="beasts-empty">
                {uiText(
                  lang,
                  "No bonded spirit beasts currently owned.",
                  "Hiện chưa sở hữu linh thú nào.",
                )}
              </div>
            ) : (
              <div style={LIST_STACK_STYLE}>
                {data.beasts.map((beast) => (
                  <article key={beast.entity_id} style={CARD_STYLE} data-testid={`beast-card-${beast.entity_id}`}>
                    <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                      <PlaceholderArt width={42} height={42} label="BEAST" />
                      <div style={{ flex: 1, minWidth: 0 }}>
                        <strong style={{ color: beast.is_natal ? "var(--ttd-amber-wood)" : "var(--ttd-parchment)" }}>
                          {beast.name} {beast.is_natal ? "★" : ""}
                        </strong>
                        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                          {humanizeSlug(beast.species)} · {formatRealm(beast.realm_index, lang)} · {uiText(lang, "Loyalty", "Trung thành")} {formatNum(beast.loyalty, 0)}
                        </div>
                      </div>
                      <span style={PILL_BADGE_STYLE}>
                        {!beast.hatched
                          ? uiText(lang, "Egg", "Trứng")
                          : beast.active_in_combat
                            ? uiText(lang, "Active", "Xuất chiến")
                            : uiText(lang, "Rest", "Nghỉ")}
                      </span>
                    </div>

                    <div style={{ display: "flex", gap: 6, alignItems: "center" }}>
                      <UncontrolledTextInput
                        className="ttd-input"
                        defaultValue={beast.name}
                        ariaLabel={`Rename ${beast.name}`}
                        placeholder={uiText(lang, "New name...", "Tên mới...")}
                        onCommit={(val) =>
                          setRenameDrafts((prev) => ({ ...prev, [beast.entity_id]: val }))
                        }
                      />
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyCmd}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "beast_colony_op",
                              op: "rename_beast",
                              entity_id: beast.entity_id,
                              target_id: renameDrafts[beast.entity_id] ?? beast.name,
                              value_i32: null,
                              value_bool: null,
                              material_ids: [],
                            }),
                          )
                        }
                      >
                        {uiText(lang, "Rename", "Đổi tên")}
                      </button>
                    </div>

                    <div style={FILTER_ROW_STYLE}>
                      <button
                        type="button"
                        className={`ttd-btn ttd-btn-compact ${beast.active_in_combat ? "ttd-btn-active" : ""}`}
                        disabled={busyCmd}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "craft_action",
                              action: "set_beast_active",
                              recipe_id: beast.entity_id,
                              qty: beast.active_in_combat ? 0 : 1,
                              target_item_id: beast.entity_id,
                            }),
                          )
                        }
                      >
                        {beast.active_in_combat ? uiText(lang, "Recall", "Thu hồi") : uiText(lang, "Deploy", "Xuất chiến")}
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyCmd}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "beast_colony_op",
                              op: beast.is_natal ? "unbind_natal_beast" : "bind_natal_beast",
                              entity_id: beast.entity_id,
                              target_id: null,
                              value_i32: null,
                              value_bool: !beast.is_natal,
                              material_ids: [],
                            }),
                          )
                        }
                      >
                        {beast.is_natal ? uiText(lang, "Unbind Natal", "Giải bản mệnh") : uiText(lang, "Bind Natal", "Lập bản mệnh")}
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyCmd || activeFeed.length === 0}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "beast_colony_op",
                              op: "feed_beast_core",
                              entity_id: beast.entity_id,
                              target_id: activeFeed,
                              value_i32: null,
                              value_bool: null,
                              material_ids: [activeFeed],
                            }),
                          )
                        }
                      >
                        {uiText(lang, "Feed Core", "Cho ăn")}
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyCmd}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "beast_colony_op",
                              op: beast.hatched ? "tend_beast" : "hatch_beast",
                              entity_id: beast.entity_id,
                              target_id: null,
                              value_i32: null,
                              value_bool: null,
                              material_ids: [],
                            }),
                          )
                        }
                      >
                        {beast.hatched ? uiText(lang, "Tend", "Chăm sóc") : uiText(lang, "Hatch", "Ấp nở")}
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyCmd}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "beast_colony_op",
                              op: "advance_beast",
                              entity_id: beast.entity_id,
                              target_id: null,
                              value_i32: null,
                              value_bool: null,
                              material_ids: [],
                            }),
                          )
                        }
                      >
                        {uiText(lang, "Advance", "Tiến giai")}
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyCmd}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "beast_colony_op",
                              op: "release_beast",
                              entity_id: beast.entity_id,
                              target_id: null,
                              value_i32: null,
                              value_bool: null,
                              material_ids: [],
                            }),
                          )
                        }
                      >
                        {uiText(lang, "Release", "Phóng sinh")}
                      </button>
                    </div>
                  </article>
                ))}
              </div>
            )}
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Insect Colonies", "Trùng Bầy")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.colonies.length}</span>
            </h3>
            {data.colonies.length === 0 ? (
              <div style={NOTICE_STYLE} data-testid="colonies-empty">
                {uiText(lang, "No insect colonies established.", "Chưa nuôi dưỡng trùng bầy nào.")}
              </div>
            ) : (
              <div style={LIST_STACK_STYLE}>
                {data.colonies.map((col) => (
                  <article key={col.colony_id} style={CARD_STYLE} data-testid={`colony-card-${col.colony_id}`}>
                    <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                      <div>
                        <strong style={{ color: "var(--ttd-parchment)" }}>{col.name}</strong>
                        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                          {humanizeSlug(col.species)} · {formatNum(col.population, 0)} {uiText(lang, "swarm", "cá thể")}
                        </div>
                      </div>
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(col.mode)}</span>
                    </div>
                    <div style={FILTER_ROW_STYLE}>
                      <select
                        className="ttd-input"
                        value={col.mode}
                        aria-label={`Colony mode for ${col.name}`}
                        onChange={(ev) =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "beast_colony_op",
                              op: "set_colony_mode",
                              entity_id: col.colony_id,
                              target_id: ev.target.value,
                              value_i32: null,
                              value_bool: null,
                              material_ids: [],
                            }),
                          )
                        }
                      >
                        {COLONY_MODES.map((m) => (
                          <option key={m} value={m}>
                            {humanizeSlug(m)}
                          </option>
                        ))}
                      </select>
                      <button
                        type="button"
                        className={`ttd-btn ttd-btn-compact ${col.deployed ? "ttd-btn-active" : ""}`}
                        disabled={busyCmd}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "beast_colony_op",
                              op: "set_colony_deploy",
                              entity_id: col.colony_id,
                              target_id: null,
                              value_i32: null,
                              value_bool: !col.deployed,
                              material_ids: [],
                            }),
                          )
                        }
                      >
                        {col.deployed ? uiText(lang, "Deployed", "Đang xuất trận") : uiText(lang, "Deploy", "Xuất trận")}
                      </button>
                      <button
                        type="button"
                        className={`ttd-btn ttd-btn-compact ${col.stone_substitute ? "ttd-btn-active" : ""}`}
                        disabled={busyCmd}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "beast_colony_op",
                              op: "set_colony_stone_substitute",
                              entity_id: col.colony_id,
                              target_id: null,
                              value_i32: null,
                              value_bool: !col.stone_substitute,
                              material_ids: [],
                            }),
                          )
                        }
                      >
                        {uiText(lang, "LT Feed", "Dùng LT")}
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact ttd-btn-commit"
                        disabled={busyCmd}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "beast_colony_op",
                              op: "evolve_swarm",
                              entity_id: col.colony_id,
                              target_id: null,
                              value_i32: null,
                              value_bool: null,
                              material_ids: [],
                            }),
                          )
                        }
                      >
                        {uiText(lang, "Evolve Swarm", "Tiến hóa")}
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyCmd}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "beast_colony_op",
                              op: "cull_colony",
                              entity_id: col.colony_id,
                              target_id: null,
                              value_i32: 10,
                              value_bool: null,
                              material_ids: [],
                            }),
                          )
                        }
                      >
                        {uiText(lang, "Cull", "Loại bớt")}
                      </button>
                      <button
                        type="button"
                        className="ttd-btn ttd-btn-compact"
                        disabled={busyCmd}
                        onClick={() =>
                          void runAction(() =>
                            dispatchWindowCommand({
                              kind: "beast_colony_op",
                              op: "disband_colony",
                              entity_id: col.colony_id,
                              target_id: null,
                              value_i32: null,
                              value_bool: null,
                              material_ids: [],
                            }),
                          )
                        }
                      >
                        {uiText(lang, "Disband", "Giải tán")}
                      </button>
                    </div>
                  </article>
                ))}
              </div>
            )}
          </section>
        </>
      )}
    </div>
  );
}

export default BeastsPanel;
