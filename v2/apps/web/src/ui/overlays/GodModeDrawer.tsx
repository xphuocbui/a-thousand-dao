/**
 * Auto-registered `god_mode` modal drawer backed by live `ViewReq::GodModeState`.
 *
 * Full categorized v1 Thiên Đạo Authority Drawer (`god_mode_catalog.ts`):
 * - 4 category tabs (`Sculpt NPC` 10 ops, `Weave Fate` 5 ops, `World & Sects` 4 ops, `Creative Forge` 6 ops)
 * - Painted banner header, `seal_thien_dao.png` / `seal_sandbox.png`, painted op medallions
 * - Inline target pickers (delegating to `material_picker` overlay) + destructive confirmation guard
 * - All 10 Story Seeds with painted arc banners & icons + Divine Checkpoint Rollback.
 * Uses strictly painted art and CSS theme variables.
 */

import { useState, type CSSProperties } from "react";
import type { GodModeStateView } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  WATERMARK_BAGUA_URL,
  dispatchWindowCommand,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";
import {
  GOD_SECT_RELATIONS,
  GOD_TABS,
  resolveStorySeedBanner,
  resolveStorySeedIcon,
  type GodOpDef,
  type GodTabId,
} from "./god_mode_catalog.js";

export const overlay: OverlayMeta = {
  id: "god_mode",
  zLayer: "modal",
  hotkey: "g",
};

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  zIndex: 70,
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  justifyContent: "flex-end",
  alignItems: "stretch",
  padding: 10,
  pointerEvents: "auto",
};

const DRAWER_FRAME_STYLE: CSSProperties = {
  position: "relative",
  width: 560,
  maxWidth: "calc(100vw - 20px)",
  maxHeight: "100%",
  borderRadius: 5,
  border: "2px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-deep)",
  boxShadow: "0 14px 36px var(--ttd-shadow)",
  display: "flex",
  flexDirection: "column",
  overflow: "hidden",
};

function GodModeDrawer({ subject, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { openOverlay } = useSimSession();
  const [activeTab, setActiveTab] = useState<GodTabId>("sculpt");
  const [targetId, setTargetId] = useState(subject);
  const [secondaryId, setSecondaryId] = useState("");
  const [amountText, setAmountText] = useState("1.5");
  const [extraText, setExtraText] = useState("");
  const [tokenPreset, setTokenPreset] = useState("");
  const [resetLandQi, setResetLandQi] = useState(false);
  const [traitAddMode, setTraitAddMode] = useState<boolean>(true);
  const [secondaryPicker, setSecondaryPicker] = useState<"companion" | "item">("companion");
  const [pendingConfirmOp, setPendingConfirmOp] = useState<string | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<GodModeStateView & { readonly kind: "god_mode_state" }>(
    "god_mode_state",
    { kind: "god_mode_state" },
  );

  const runAction = async (fn: () => Promise<WindowCommandResult>, okSfx?: string): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    setPendingConfirmOp(null);
    if (res.ok) {
      if (okSfx !== undefined) playGameSfx(okSfx);
      else playUiCue("button_click");
      query.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const parsedAmount = Number.parseFloat(amountText);
  const validAmount = Number.isFinite(parsedAmount) ? parsedAmount : null;
  const currentTab = GOD_TABS.find((t) => t.id === activeTab) ?? GOD_TABS[0]!;
  const data = query.data;

  const openPickerFor = (field: "target" | "secondary", mode: "companion" | "item" | "material"): void => {
    playUiCue("button_click");
    openOverlay("material_picker", "", {
      mode,
      title: field === "target" ? uiText(lang, "Select Primary Target", "Chọn Mục Tiêu Chính") : uiText(lang, "Select Secondary Target", "Chọn Mục Tiêu Phụ"),
      onSelect: (pickedId: string) => {
        if (field === "target") setTargetId(pickedId);
        else setSecondaryId(pickedId);
      },
    });
  };

  const executeOp = (item: GodOpDef): void => {
    if (item.destructive && pendingConfirmOp !== item.op) {
      setPendingConfirmOp(item.op);
      return;
    }
    const textValue =
      extraText.trim().length > 0
        ? extraText.trim()
        : item.tokenChoices !== undefined && tokenPreset.length > 0
          ? tokenPreset
          : null;
    const flagValue: boolean | null =
      item.op === "shift_land_qi"
        ? resetLandQi
        : item.op === "edit_trait"
          ? traitAddMode
          : null;
    void runAction(
      () =>
        dispatchWindowCommand({
          kind: "god_mode_op",
          op: item.op,
          target_id: targetId.length > 0 ? targetId : null,
          secondary_id: secondaryId.length > 0 ? secondaryId : null,
          amount: item.needsAmount ? validAmount : null,
          text: textValue,
          flag: flagValue,
        }),
      item.op === "trigger_tribulation" ? "tribulation_start" : item.op === "advance_realm" ? "breakthrough" : undefined,
    );
  };

  return (
    <div style={BACKDROP_STYLE} data-testid="overlay-god_mode" role="dialog" aria-modal="true" aria-label={uiText(lang, "God Mode Drawer", "Chế Độ Thiên Đạo")} onClick={onClose}>
      <div className="ttd-kit-card-framed" style={DRAWER_FRAME_STYLE} onClick={(ev) => ev.stopPropagation()}>
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />

        {/* Dynamic Painted Tab Banner Header */}
        <div style={{ position: "relative", height: 92, overflow: "hidden", flexShrink: 0, borderBottom: "2px solid var(--ttd-brass-bright)" }}>
          <img src={currentTab.banner} alt={currentTab.en} style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} />
          <div style={{ position: "absolute", inset: 0, background: "linear-gradient(180deg, transparent 10%, var(--ttd-lacquer-translucent) 96%)" }} />
          <div style={{ position: "absolute", left: 12, right: 10, bottom: 8, display: "flex", alignItems: "center", gap: 10 }}>
            <span className="ttd-kit-crest-socket" style={{ width: 44, height: 44, flexShrink: 0 }}>
              <img src="/assets/icons/ui/seal_thien_dao.png" alt="Thiên Đạo" width={30} height={30} style={{ objectFit: "contain" }} />
            </span>
            <div style={{ flex: 1, minWidth: 0 }}>
              <h2 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-gold-text)" }}>
                {uiText(lang, "Heavenly Authority (God Mode)", "Thiên Đạo Sáng Thế")}
              </h2>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
                {data !== null
                  ? `${data.supported_ops.length} ${uiText(lang, "ops", "lệnh")} · ${data.story_seeds.length} ${uiText(lang, "seeds", "hạt giống")}`
                  : uiText(lang, "Sandbox authority tools", "Công cụ quyền năng sáng thế")}
              </div>
            </div>
            <button type="button" className="ttd-chrome-btn" onClick={onClose} data-testid="btn-close-god_mode" aria-label="Close">
              ×
            </button>
          </div>
        </div>

        {/* Warm Parchment Body */}
        <div className="ttd-parchment-window" style={{ position: "relative", padding: "10px 12px 14px", overflowY: "auto", display: "flex", flexDirection: "column", gap: 9 }}>
          <img src={WATERMARK_BAGUA_URL} alt="" aria-hidden="true" style={{ position: "absolute", right: -30, bottom: -30, width: 200, height: 200, opacity: 0.06, objectFit: "contain", pointerEvents: "none" }} />

          {/* Sandbox & Divine Checkpoint Strip */}
          <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
            <div style={FILTER_ROW_STYLE}>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${data?.sandbox_enabled ? "ttd-btn-active" : ""}`}
                disabled={busyCmd}
                data-testid="btn-god-sandbox-toggle"
                style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
                onClick={() => void runAction(() => dispatchWindowCommand({ kind: "enable_sandbox_mode" }))}
              >
                <img src="/assets/icons/ui/seal_sandbox.png" alt="" width={14} height={14} />
                {data?.sandbox_enabled ? uiText(lang, "Sandbox Active", "Đang Bật Sandbox") : uiText(lang, "Enable Sandbox", "Bật Sandbox")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busyCmd}
                data-testid="btn-god-rollback"
                style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
                onClick={() => void runAction(() => dispatchWindowCommand({ kind: "rollback_divine_checkpoint" }))}
              >
                <img src="/assets/icons/ui/badge_clock_step.png" alt="" width={14} height={14} />
                {uiText(lang, "Divine Rollback", "Hồi Quy Thiên Mệnh")}
              </button>
              {data !== null && (
                <span style={PILL_BADGE_STYLE}>
                  {data.has_divine_checkpoint ? uiText(lang, "Checkpoint Ready", "Có Điểm Lưu") : uiText(lang, "No Checkpoint", "Chưa Có Điểm Lưu")}
                </span>
              )}
            </div>

            <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
              <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
                <span style={{ ...SUBTLE_LABEL_STYLE, display: "flex", justifyContent: "space-between" }}>
                  <span>{uiText(lang, "Target ID", "Mã mục tiêu")}</span>
                  <button type="button" className="ttd-tooltip-link" style={{ fontSize: "var(--ttd-text-xs)" }} onClick={() => openPickerFor("target", "companion")}>
                    {uiText(lang, "Pick", "Chọn")}
                  </button>
                </span>
                <UncontrolledTextInput id="god-target-input" className="ttd-input" defaultValue={targetId} placeholder="p1 / s1 / l1" debounceMs={60} onDebouncedChange={(raw) => setTargetId(raw.trim())} onCommit={(v) => setTargetId(v.trim())} />
              </label>
              <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
                <span style={{ ...SUBTLE_LABEL_STYLE, display: "flex", justifyContent: "space-between", alignItems: "center", gap: 4 }}>
                  <span>{uiText(lang, "Secondary ID", "Mã phụ")}</span>
                  <span style={{ display: "inline-flex", gap: 4 }}>
                    <button
                      type="button"
                      className="ttd-tooltip-link"
                      style={{ fontSize: "var(--ttd-text-xs)" }}
                      onClick={() => {
                        setSecondaryPicker("companion");
                        openPickerFor("secondary", "companion");
                      }}
                    >
                      {uiText(lang, "NPC", "Tu sĩ")}
                    </button>
                    <button
                      type="button"
                      className="ttd-tooltip-link"
                      style={{ fontSize: "var(--ttd-text-xs)" }}
                      onClick={() => {
                        setSecondaryPicker("item");
                        openPickerFor("secondary", "item");
                      }}
                    >
                      {uiText(lang, "Item", "Vật phẩm")}
                    </button>
                  </span>
                </span>
                <UncontrolledTextInput
                  id="god-secondary-input"
                  className="ttd-input"
                  defaultValue={secondaryId}
                  placeholder={secondaryPicker === "item" ? "i123" : "p2 / s2 / l1"}
                  debounceMs={60}
                  onDebouncedChange={(raw) => setSecondaryId(raw.trim())}
                  onCommit={(v) => setSecondaryId(v.trim())}
                />
              </label>
              <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Amount", "Số lượng")}</span>
                <UncontrolledTextInput id="god-amount-input" className="ttd-input" defaultValue={amountText} placeholder="1.5 / 100" debounceMs={60} onDebouncedChange={(raw) => setAmountText(raw.trim())} onCommit={(v) => setAmountText(v.trim())} />
              </label>
              <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Text / Token", "Tên / Chuỗi")}</span>
                <UncontrolledTextInput id="god-text-input" className="ttd-input" defaultValue={extraText} placeholder={uiText(lang, "Name, trait, preset...", "Tên, đặc tính...")} debounceMs={60} onDebouncedChange={(raw) => setExtraText(raw)} onCommit={(v) => setExtraText(v)} />
              </label>
            </div>

            <div style={{ display: "flex", flexWrap: "wrap", gap: 8, alignItems: "center", fontSize: "var(--ttd-text-xs)" }}>
              {activeTab === "sculpt" && (
                <label style={{ display: "inline-flex", alignItems: "center", gap: 5, cursor: "pointer" }}>
                  <input type="checkbox" checked={traitAddMode} onChange={(ev) => setTraitAddMode(ev.target.checked)} data-testid="god-flag-trait-add" />
                  <span>{traitAddMode ? uiText(lang, "Trait Mode: Add", "Đặc tính: Thêm") : uiText(lang, "Trait Mode: Remove", "Đặc tính: Gỡ")}</span>
                </label>
              )}
              {activeTab === "world" && (
                <label style={{ display: "inline-flex", alignItems: "center", gap: 5, cursor: "pointer" }}>
                  <input type="checkbox" checked={resetLandQi} onChange={(ev) => setResetLandQi(ev.target.checked)} data-testid="god-flag-reset-qi" />
                  <span>{uiText(lang, "Shift Land Qi: Reset to 1.0", "Đổi Linh Khí: Đặt lại về 1.0")}</span>
                </label>
              )}
              {currentTab.ops.some((o) => o.tokenChoices !== undefined) && (
                <label style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                  <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Quick Token:", "Mã chọn nhanh:")}</span>
                  <select
                    className="ttd-input"
                    style={{ flex: "none", width: 156 }}
                    value={tokenPreset}
                    data-testid="god-token-select"
                    onChange={(ev) => {
                      const val = ev.target.value;
                      setTokenPreset(val);
                      setExtraText(val);
                    }}
                  >
                    <option value="">{uiText(lang, "— select token —", "— chọn mã —")}</option>
                    {currentTab.ops
                      .flatMap((o) => o.tokenChoices ?? [])
                      .filter((v, idx, arr) => arr.indexOf(v) === idx)
                      .map((tok) => (
                        <option key={tok} value={tok}>
                          {tok}
                        </option>
                      ))}
                    {activeTab === "world" &&
                      GOD_SECT_RELATIONS.map((rel) => (
                        <option key={`rel-${rel}`} value={rel}>
                          {rel}
                        </option>
                      ))}
                  </select>
                </label>
              )}
            </div>
          </section>

          {cmdStatus !== null && (
            <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="god-command-status">
              {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
              {cmdStatus.message}
            </div>
          )}

          {/* 4-Category Tabbed Operations */}
          <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
            <div style={FILTER_ROW_STYLE}>
              {GOD_TABS.map((tab) => (
                <button
                  key={tab.id}
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${activeTab === tab.id ? "ttd-btn-active" : ""}`}
                  data-testid={`god-tab-${tab.id}`}
                  style={{ display: "inline-flex", alignItems: "center", gap: 4 }}
                  onClick={() => {
                    playUiCue("tab_switch");
                    setPendingConfirmOp(null);
                    setActiveTab(tab.id);
                  }}
                >
                  <img src={tab.icon} alt="" width={14} height={14} />
                  {uiText(lang, `${tab.en} (${tab.ops.length})`, `${tab.vi} (${tab.ops.length})`)}
                </button>
              ))}
            </div>

            <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
              {currentTab.ops.map((item) => {
                const confirming = pendingConfirmOp === item.op;
                return (
                  <button
                    key={item.op}
                    type="button"
                    disabled={busyCmd}
                    data-testid={`god-op-${item.op}`}
                    title={uiText(lang, item.hintEn, item.hintVi)}
                    onClick={() => executeOp(item)}
                    style={{
                      display: "flex",
                      alignItems: "flex-start",
                      gap: 7,
                      padding: "7px 8px",
                      borderRadius: 4,
                      border: confirming
                        ? "2px solid var(--ttd-crimson-lacquer)"
                        : item.destructive
                          ? "1px solid var(--ttd-delta-neg)"
                          : "1px solid var(--ttd-parchment-border)",
                      backgroundColor: confirming ? "var(--ttd-parchment-card)" : "var(--ttd-parchment-light)",
                      color: "var(--ttd-ink-dark)",
                      fontFamily: "var(--ttd-font-body)",
                      textAlign: "left",
                      cursor: "pointer",
                    }}
                  >
                    <img src={item.icon} alt="" width={22} height={22} style={{ objectFit: "contain", flexShrink: 0, marginTop: 1 }} />
                    <span style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
                      <strong style={{ fontSize: "var(--ttd-text-compact)", color: item.destructive ? "var(--ttd-delta-neg)" : "var(--ttd-ink-gilt)" }}>
                        {confirming ? uiText(lang, "Confirm Decree?", "Xác Nhận?") : uiText(lang, item.en, item.vi)}
                      </strong>
                      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.3 }}>
                        {uiText(lang, item.hintEn, item.hintVi)}
                      </span>
                    </span>
                  </button>
                );
              })}
            </div>
            {pendingConfirmOp !== null && (
              <div style={{ display: "flex", justifyContent: "flex-end" }}>
                <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setPendingConfirmOp(null)}>
                  {uiText(lang, "Cancel Confirmation", "Hủy Xác Nhận")}
                </button>
              </div>
            )}
          </section>

          {/* All 10 Story Seeds with painted arc banners */}
          <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
                <img src="/assets/icons/ui/medallion_drama_climax.png" alt="" width={16} height={16} />
                {uiText(lang, "Story Seeds (10)", "Hạt Giống Cốt Truyện (10)")}
              </span>
              <span style={SUBTLE_LABEL_STYLE}>{data?.story_seeds.length ?? 0}</span>
            </h3>
            {query.loading && data === null && (
              <div style={NOTICE_STYLE}>{uiText(lang, "Loading story seed catalog...", "Đang tải danh sách hạt giống...")}</div>
            )}
            {query.error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{query.error}</div>}
            {data !== null && (
              <div style={LIST_STACK_STYLE}>
                {data.story_seeds.map((seed, idx) => (
                  <div
                    key={seed.seed_id}
                    style={{
                      display: "flex",
                      alignItems: "center",
                      gap: 8,
                      padding: 6,
                      border: "1px solid var(--ttd-parchment-border)",
                      borderRadius: 4,
                      backgroundColor: "var(--ttd-parchment-light)",
                    }}
                  >
                    <div style={{ position: "relative", width: 52, height: 42, borderRadius: 3, overflow: "hidden", flexShrink: 0, border: "1px solid var(--ttd-sepia-line)" }}>
                      <img src={resolveStorySeedBanner(seed.seed_id)} alt="" style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} />
                      <img src={resolveStorySeedIcon(seed.seed_id, idx)} alt="" width={18} height={18} style={{ position: "absolute", right: 2, bottom: 2, objectFit: "contain" }} />
                    </div>
                    <div style={{ minWidth: 0, flex: 1 }}>
                      <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                        <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>{seed.title}</strong>
                        {seed.requires_target && (
                          <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-delta-warn)", color: "var(--ttd-delta-warn)" }}>
                            {uiText(lang, "Target", "Cần mục tiêu")}
                          </span>
                        )}
                      </div>
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{seed.summary}</div>
                    </div>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-commit"
                      disabled={busyCmd}
                      data-testid={`story-seed-${seed.seed_id}`}
                      onClick={() => void runAction(() => dispatchWindowCommand({ kind: "run_story_seed", seed_id: seed.seed_id, target_id: targetId.length > 0 ? targetId : null }))}
                    >
                      {uiText(lang, "Seed", "Gieo")}
                    </button>
                  </div>
                ))}
              </div>
            )}
          </section>
        </div>
      </div>
    </div>
  );
}

export default GodModeDrawer;
