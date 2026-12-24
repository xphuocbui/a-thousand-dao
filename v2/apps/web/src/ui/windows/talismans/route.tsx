/**
 * Auto-registered `talismans` full-screen view backed by live `ViewReq::TalismanDetail`.
 *
 * Manages talisman drawing, pattern study, Phu Bao sealing jobs, safety latch and
 * blind auto-arm switches, utility toggles, and guard trigger rules.
 */

import { useState, type CSSProperties } from "react";
import type { TalismanDetailView } from "@ttd/bridge-types";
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
  humanizeSlug,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "talismans",
  surface: "full_screen",
  hotkey: "y",
  titleKey: "ui.talismans.title",
};

const SCREEN_STYLE: CSSProperties = {
  height: "100%",
  overflowY: "auto",
  padding: 14,
  display: "flex",
  flexDirection: "column",
  gap: 12,
  backgroundColor: "var(--ttd-rosewood)",
};

const TWO_COL_STYLE: CSSProperties = {
  display: "grid",
  gridTemplateColumns: "minmax(0, 1.15fr) minmax(0, 0.85fr)",
  gap: 12,
  alignItems: "start",
};

const CARD_STYLE: CSSProperties = {
  display: "flex",
  flexDirection: "column",
  gap: 6,
  padding: "8px 10px",
  border: "1px solid var(--ttd-tile-edge)",
  borderRadius: 4,
  backgroundColor: "var(--ttd-recess)",
  fontSize: "var(--ttd-text-compact)",
};

const GUARD_OPTIONS = ["auto", "hp_lt_50", "hp_lt_25", "manual"] as const;

function TalismansScreen(_props: WindowRouteProps) {
  const lang = useWindowLocale();
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<TalismanDetailView & { readonly kind: "talisman_detail" }>(
    "talisman_detail",
    { kind: "talisman_detail" },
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

  return (
    <div style={SCREEN_STYLE} data-testid="window-talismans">
      <WindowTooltipPortal />

      {cmdStatus !== null && (
        <div
          style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
          role={cmdStatus.ok ? "status" : "alert"}
          data-testid="talismans-command-status"
        >
          {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
          {cmdStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading Talisman Workshop...", "Đang tải Phù Lục Đài...")}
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
            <div style={{ display: "flex", alignItems: "center", gap: 12, flexWrap: "wrap" }}>
              <PlaceholderArt width={56} height={56} label="SEAL" />
              <div style={{ flex: 1, minWidth: 200 }}>
                <h2
                  style={{
                    margin: 0,
                    fontFamily: "var(--ttd-font-heading)",
                    fontSize: "var(--ttd-text-title)",
                    color: "var(--ttd-brass)",
                  }}
                >
                  {uiText(lang, "Talisman & Phu Bao Workshop", "Chế Phù & Phong Ấn Phù Bảo")}
                </h2>
                <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                  {uiText(
                    lang,
                    "Inscribe patterns, monitor sealing exhaustion, and tune Phu Bao safety latches.",
                    "Họa phù, theo dõi hao tổn phong ấn và tinh chỉnh khóa an toàn Phù Bảo.",
                  )}
                </div>
              </div>
              <div style={FILTER_ROW_STYLE}>
                <button
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${data.phu_bao_blind_auto_arm ? "ttd-btn-active" : ""}`}
                  disabled={busyCmd}
                  data-testid="btn-phu-bao-auto-arm"
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand({
                        kind: "talisman_op",
                        op: "set_phu_bao_blind_auto_arm",
                        pattern_id: null,
                        item_id: null,
                        slot_index: null,
                        flag: !data.phu_bao_blind_auto_arm,
                      }),
                    )
                  }
                >
                  {uiText(lang, "Blind Auto-Arm", "Tự Kích Hoạt Mù")}: {data.phu_bao_blind_auto_arm ? "ON" : "OFF"}
                </button>
                <button
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${data.phu_bao_safety_latch ? "ttd-btn-active" : ""}`}
                  disabled={busyCmd}
                  data-testid="btn-phu-bao-safety-latch"
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand({
                        kind: "talisman_op",
                        op: "set_phu_bao_safety_latch",
                        pattern_id: null,
                        item_id: null,
                        slot_index: null,
                        flag: !data.phu_bao_safety_latch,
                      }),
                    )
                  }
                >
                  {uiText(lang, "Safety Latch", "Khóa An Toàn")}: {data.phu_bao_safety_latch ? "ON" : "OFF"}
                </button>
              </div>
            </div>

            <div style={{ ...STAT_GRID_STYLE, gridTemplateColumns: "repeat(4, minmax(0, 1fr))" }}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Sealing Exhaustion", "Hao tổn phong ấn")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="talismans-exhaustion">
                  {data.sealing_exhaustion_seasons} {uiText(lang, "seasons", "quý")}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Active Sealing Job", "Đang phong ấn")}</span>
                <span style={KPI_VALUE_STYLE}>
                  {data.active_sealing_job ?? uiText(lang, "None", "Không")}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Patterns", "Phù văn")}</span>
                <span style={KPI_VALUE_STYLE} data-testid="talismans-pattern-count">
                  {data.patterns.length}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Owned Talismans", "Phù đang giữ")}</span>
                <span style={KPI_VALUE_STYLE}>{data.talismans.length}</span>
              </div>
            </div>

            {data.active_sealing_job !== null && (
              <div>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busyCmd}
                  onClick={() =>
                    void runAction(() =>
                      dispatchWindowCommand({
                        kind: "talisman_op",
                        op: "cancel_sealing_job",
                        pattern_id: data.active_sealing_job,
                        item_id: null,
                        slot_index: null,
                        flag: null,
                      }),
                    )
                  }
                >
                  {uiText(lang, "Cancel Sealing Job", "Hủy Công Việc Phong Ấn")}
                </button>
              </div>
            )}
          </section>

          <div style={TWO_COL_STYLE}>
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Talisman Patterns", "Phù Đồ Đã Biết / Hiện Có")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.patterns.length}</span>
              </h3>
              {data.patterns.length === 0 ? (
                <div style={NOTICE_STYLE}>
                  {uiText(lang, "No talisman patterns loaded.", "Chưa có phù đồ nào.")}
                </div>
              ) : (
                <div style={LIST_STACK_STYLE}>
                  {data.patterns.map((pat) => (
                    <div key={pat.pattern_id} style={CARD_STYLE} data-testid={`talisman-pattern-${pat.pattern_id}`}>
                      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
                        <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
                          <PlaceholderArt width={32} height={32} label={pat.is_phu_bao ? "PB" : "TL"} />
                          <div>
                            <strong style={{ color: pat.is_phu_bao ? "var(--ttd-amber-wood)" : "var(--ttd-parchment)" }}>
                              {pat.name}
                            </strong>
                            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                              {humanizeSlug(pat.element)} · T{pat.tier}
                            </div>
                          </div>
                        </div>
                        <span style={PILL_BADGE_STYLE}>
                          {pat.is_phu_bao ? "Phù Bảo" : pat.known ? uiText(lang, "Known", "Đã học") : uiText(lang, "Locked", "Khóa")}
                        </span>
                      </div>
                      <div style={FILTER_ROW_STYLE}>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact ttd-btn-commit"
                          disabled={busyCmd}
                          onClick={() =>
                            void runAction(() =>
                              dispatchWindowCommand({
                                kind: "craft_action",
                                action: "craft",
                                recipe_id: pat.pattern_id,
                                qty: 1,
                                target_item_id: null,
                              }),
                            )
                          }
                        >
                          {uiText(lang, "Draw", "Họa phù")}
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd}
                          onClick={() =>
                            void runAction(() =>
                              dispatchWindowCommand({
                                kind: "craft_action",
                                action: "slot_talisman",
                                recipe_id: pat.pattern_id,
                                qty: 1,
                                target_item_id: null,
                              }),
                            )
                          }
                        >
                          {uiText(lang, "Slot", "Gắn ô")}
                        </button>
                        <button
                          type="button"
                          className="ttd-btn ttd-btn-compact"
                          disabled={busyCmd}
                          onClick={() =>
                            void runAction(() =>
                              dispatchWindowCommand({
                                kind: "talisman_op",
                                op: "learn_talisman_pattern",
                                pattern_id: pat.pattern_id,
                                item_id: null,
                                slot_index: null,
                                flag: null,
                              }),
                            )
                          }
                        >
                          {uiText(lang, "Study", "Lĩnh ngộ")}
                        </button>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </section>

            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Owned Talismans & Guards", "Phù Đang Sở Hữu & Thiết Lập Hộ Thân")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.talismans.length}</span>
              </h3>
              {data.talismans.length === 0 ? (
                <div style={NOTICE_STYLE} data-testid="talismans-owned-empty">
                  {uiText(
                    lang,
                    "No crafted talismans in inventory yet.",
                    "Chưa có lá phù nào trong hành trang.",
                  )}
                </div>
              ) : (
                <div style={LIST_STACK_STYLE}>
                  {data.talismans.map((tal, idx) => (
                    <div key={tal.item_id} style={CARD_STYLE} data-testid={`talisman-item-${tal.item_id}`}>
                      <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 6 }}>
                        <strong style={{ color: tal.is_phu_bao ? "var(--ttd-amber-wood)" : "var(--ttd-parchment)" }}>
                          {tal.name}
                        </strong>
                        <span style={PILL_BADGE_STYLE}>
                          {tal.charges}/{tal.max_charges}
                        </span>
                      </div>
                      <div style={FILTER_ROW_STYLE}>
                        <button
                          type="button"
                          className={`ttd-btn ttd-btn-compact ${tal.active ? "ttd-btn-active" : ""}`}
                          disabled={busyCmd}
                          onClick={() =>
                            void runAction(() =>
                              dispatchWindowCommand({
                                kind: "talisman_op",
                                op: "toggle_utility_talisman",
                                pattern_id: null,
                                item_id: tal.item_id,
                                slot_index: idx,
                                flag: !tal.active,
                              }),
                            )
                          }
                        >
                          {tal.active ? uiText(lang, "Active", "Đang bật") : uiText(lang, "Standby", "Tạm nghỉ")}
                        </button>
                        <select
                          className="ttd-input"
                          value={tal.guard_rule ?? "auto"}
                          aria-label={`Guard rule for ${tal.name}`}
                          onChange={(ev) =>
                            void runAction(() =>
                              dispatchWindowCommand({
                                kind: "talisman_op",
                                op: "set_talisman_guard",
                                pattern_id: ev.target.value,
                                item_id: tal.item_id,
                                slot_index: idx,
                                flag: null,
                              }),
                            )
                          }
                        >
                          {GUARD_OPTIONS.map((g) => (
                            <option key={g} value={g}>
                              {humanizeSlug(g)}
                            </option>
                          ))}
                        </select>
                      </div>
                    </div>
                  ))}
                </div>
              )}
            </section>
          </div>
        </>
      )}
    </div>
  );
}

export default TalismansScreen;
