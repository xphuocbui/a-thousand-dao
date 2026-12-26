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

import { useEffect, useRef, useState, type CSSProperties } from "react";
import type { GodModeStateView, WorldSummaryView } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { useModalFocusTrap } from "./modal_focus.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SUBTLE_LABEL_STYLE,
  WATERMARK_BAGUA_URL,
  dispatchWindowCommand,
  formatUserCommandError,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";
import {
  GOD_TABS,
  type GodOpDef,
  type GodTabId,
} from "./god_mode_catalog.js";
import { GodModeRollbackConfirm, GodModeSeedsSection, GodModeTokenSelect } from "./god_mode_seeds_section.js";

let recordedCheckpointMeta: { readonly year: number; readonly decree: string } | null = null;

export const overlay: OverlayMeta = {
  id: "god_mode",
  zLayer: "modal",
  hotkey: "g",
};

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  zIndex: "var(--ttd-z-god-mode, 70)",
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
  const dialogRef = useRef<HTMLDivElement | null>(null);
  useModalFocusTrap(dialogRef);
  const { openOverlay } = useSimSession();
  const [activeTab, setActiveTab] = useState<GodTabId>("sculpt");
  const [selectedOpId, setSelectedOpId] = useState<string>(GOD_TABS[0]!.ops[0]!.op);
  const targetInputRef = useRef<HTMLInputElement | null>(null);
  const secondaryInputRef = useRef<HTMLInputElement | null>(null);
  const amountInputRef = useRef<HTMLInputElement | null>(null);
  const textInputRef = useRef<HTMLInputElement | null>(null);
  const [targetId, setTargetId] = useState(subject);
  const [secondaryId, setSecondaryId] = useState("");
  const [amountText, setAmountText] = useState("");
  const [extraText, setExtraText] = useState("");
  const [tokenPreset, setTokenPreset] = useState("");
  const [resetLandQi, setResetLandQi] = useState(false);
  const [traitAddMode, setTraitAddMode] = useState<boolean>(true);
  const [secondaryPicker, setSecondaryPicker] = useState<"companion" | "item">("companion");
  const [pendingConfirmKey, setPendingConfirmKey] = useState<string | null>(null);
  const [armedRollback, setArmedRollback] = useState(false);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  // Sync targetId whenever the drawer reopens with a new `subject` prop (`RC08-P1-20`).
  useEffect(() => {
    if (subject.trim().length > 0) {
      setTargetId(subject.trim());
    }
  }, [subject]);

  const query = useWindowQuery<GodModeStateView & { readonly kind: "god_mode_state" }>(
    "god_mode_state",
    { kind: "god_mode_state" },
  );
  const worldQuery = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>(
    "world_summary",
    { kind: "world_summary" },
  );

  useEffect(() => {
    if (query.data !== null && !query.data.has_divine_checkpoint) {
      recordedCheckpointMeta = null;
      setArmedRollback(false);
    }
  }, [query.data]);

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    okSfx?: string,
    checkpointDecree?: string | null,
  ): Promise<void> => {
    const preYear = worldQuery.data?.year ?? null;
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    setPendingConfirmKey(null);
    setArmedRollback(false);
    if (res.ok) {
      if (checkpointDecree === null) recordedCheckpointMeta = null;
      else if (checkpointDecree !== undefined && preYear !== null) {
        recordedCheckpointMeta = { year: preYear, decree: checkpointDecree };
      }
      if (okSfx !== undefined) playGameSfx(okSfx);
      else playUiCue("button_click");
      query.refetch();
      worldQuery.refetch();
    } else {
      playUiCue("refusal");
    }
  };

  const readTargetLive = (): string => (targetInputRef.current?.value ?? targetId).trim();
  const readSecondaryLive = (): string => (secondaryInputRef.current?.value ?? secondaryId).trim();
  const readAmountLive = (): number | null => {
    const raw = (amountInputRef.current?.value ?? amountText).trim();
    const parsed = Number.parseFloat(raw);
    return Number.isFinite(parsed) ? parsed : null;
  };
  const readExtraLive = (): string => (textInputRef.current?.value ?? extraText).trim();

  const currentTab = GOD_TABS.find((t) => t.id === activeTab) ?? GOD_TABS[0]!;
  const data = query.data;
  const sandboxOn = Boolean(data?.sandbox_enabled);
  const selectedOp = currentTab.ops.find((o) => o.op === selectedOpId) ?? currentTab.ops[0]!;
  const activeTargetPickerMode = selectedOp.pickerMode ?? null;
  const activeSecondaryPickerMode = selectedOp.needsSecondary ? (selectedOp.secondaryPickerMode ?? null) : null;

  const openPickerFor = (field: "target" | "secondary", mode: "companion" | "item" | "material"): void => {
    playUiCue("button_click");
    openOverlay("material_picker", "", {
      mode,
      title: field === "target" ? uiText(lang, "Select Primary Target", "Chọn Mục Tiêu Chính", "选择主目标") : uiText(lang, "Select Secondary Target", "Chọn Mục Tiêu Phụ", "选择次目标"),
      onSelect: (pickedId: string) => {
        setPendingConfirmKey(null);
        if (field === "target") {
          setTargetId(pickedId);
          if (targetInputRef.current !== null) targetInputRef.current.value = pickedId;
        } else {
          setSecondaryId(pickedId);
          if (secondaryInputRef.current !== null) secondaryInputRef.current.value = pickedId;
        }
      },
    });
  };

  const executeOp = (item: GodOpDef): void => {
    const liveTarget = readTargetLive();
    const liveSecondary = readSecondaryLive();
    const liveAmount = readAmountLive();
    const liveExtra = readExtraLive();
    const confirmKey = `${item.op}|${liveTarget}|${item.needsSecondary ? liveSecondary : ""}`;
    if (item.destructive && pendingConfirmKey !== confirmKey) {
      setPendingConfirmKey(confirmKey);
      return;
    }
    const textValue =
      item.needsText
        ? liveExtra.length > 0
          ? liveExtra
          : item.tokenChoices !== undefined && tokenPreset.length > 0
            ? tokenPreset
            : null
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
          target_id: liveTarget.length > 0 ? liveTarget : null,
          secondary_id: item.needsSecondary && liveSecondary.length > 0 ? liveSecondary : null,
          amount: item.needsAmount ? liveAmount : null,
          text: textValue,
          flag: flagValue,
        }),
      item.op === "trigger_tribulation" ? "tribulation_start" : item.op === "advance_realm" ? "breakthrough" : undefined,
      uiText(lang, item.en, item.vi, item.zh),
    );
  };

  const selectedConfirming =
    selectedOp.destructive === true &&
    pendingConfirmKey === `${selectedOp.op}|${readTargetLive()}|${selectedOp.needsSecondary ? readSecondaryLive() : ""}`;

  return (
    <div style={BACKDROP_STYLE} role="presentation" onClick={busyCmd ? undefined : onClose}>
      <div
        ref={dialogRef}
        className="ttd-kit-card-framed"
        style={DRAWER_FRAME_STYLE}
        data-testid="overlay-god_mode"
        role="dialog"
        aria-modal="true"
        aria-label={uiText(lang, "God Mode Drawer", "Chế Độ Thiên Đạo", "天道权能抽屉")}
        onClick={(ev) => ev.stopPropagation()}
      >
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tl" />
        <img src="/assets/ui/ornaments/corner_flourish_brass.png" alt="" aria-hidden="true" className="ttd-kit-corner-tr" />

        {/* Dynamic Painted Tab Banner Header */}
        <div style={{ position: "relative", height: 92, overflow: "hidden", flexShrink: 0, borderBottom: "2px solid var(--ttd-brass-bright)" }}>
          <img src={currentTab.banner} alt={currentTab.en} style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} />
          <div style={{ position: "absolute", inset: 0, background: "linear-gradient(180deg, transparent 10%, var(--ttd-lacquer-translucent) 96%)" }} />
          <div style={{ position: "absolute", left: 12, right: 10, bottom: 8, display: "flex", alignItems: "center", gap: 10 }}>
            <span className="ttd-kit-crest-socket" style={{ width: 44, height: 44, flexShrink: 0 }}>
              <img src="/assets/icons/ui/seal_thien_dao.png" alt="" aria-hidden="true" width={30} height={30} style={{ objectFit: "contain" }} />
            </span>
            <div style={{ flex: 1, minWidth: 0 }}>
              <h2 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-gold-text)" }}>
                {uiText(lang, "Heavenly Authority (God Mode)", "Thiên Đạo Sáng Thế", "天道权能（上帝模式）")}
              </h2>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
                {data !== null
                  ? `${data.supported_ops.length} ${uiText(lang, "ops", "lệnh", "项权能")} · ${data.story_seeds.length} ${uiText(lang, "seeds", "hạt giống", "项种子")}`
                  : uiText(lang, "Sandbox authority tools", "Công cụ quyền năng sáng thế", "沙盒天道权能工具")}
              </div>
            </div>
            <button type="button" className="ttd-chrome-btn" disabled={busyCmd} onClick={onClose} data-testid="btn-close-god_mode" aria-label={uiText(lang, "Close", "Đóng", "关闭")}>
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
                disabled={busyCmd || Boolean(data?.sandbox_enabled)}
                data-testid="btn-god-sandbox-toggle"
                style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
                onClick={() => void runAction(() => dispatchWindowCommand({ kind: "enable_sandbox_mode" }))}
              >
                <img src="/assets/icons/ui/seal_sandbox.png" alt="" width={14} height={14} />
                {data?.sandbox_enabled ? uiText(lang, "Sandbox Active", "Đang Bật Sandbox", "沙盒已开启") : uiText(lang, "Enable Sandbox", "Bật Sandbox", "开启沙盒")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact ttd-btn-commit"
                disabled={busyCmd || !data?.has_divine_checkpoint}
                data-testid="btn-god-rollback"
                style={{ display: "inline-flex", alignItems: "center", gap: 5 }}
                onClick={() => {
                  setPendingConfirmKey(null);
                  setArmedRollback(true);
                }}
              >
                <img src="/assets/icons/ui/badge_clock_step.png" alt="" width={14} height={14} />
                {uiText(lang, "Divine Rollback", "Hồi Quy Thiên Mệnh", "天命回溯")}
              </button>
              {data !== null && (
                <span style={PILL_BADGE_STYLE}>
                  {data.has_divine_checkpoint ? uiText(lang, "Checkpoint Ready", "Có Điểm Lưu", "检查点就绪") : uiText(lang, "No Checkpoint", "Chưa Có Điểm Lưu", "无检查点")}
                </span>
              )}
            </div>

            {armedRollback && Boolean(data?.has_divine_checkpoint) && (
              <GodModeRollbackConfirm
                lang={lang}
                currentYear={worldQuery.data?.year ?? null}
                checkpointYear={recordedCheckpointMeta?.year ?? null}
                decreeLabel={recordedCheckpointMeta?.decree ?? data?.last_op_summary ?? null}
                busyCmd={busyCmd}
                onCancel={() => setArmedRollback(false)}
                onConfirm={() => void runAction(() => dispatchWindowCommand({ kind: "rollback_divine_checkpoint" }), undefined, null)}
              />
            )}

            {data !== null && !sandboxOn && (
              <div style={{ ...NOTICE_STYLE, fontSize: "var(--ttd-text-xs)" }} data-testid="god-sandbox-required-notice">
                {uiText(
                  lang,
                  "Enable Sandbox Mode first to execute divine operations or story seeds.",
                  "Hãy bật chế độ Sandbox trước khi thực thi quyền năng hoặc hạt giống.",
                  "请先开启沙盒模式后再执行天道权能或剧情种子。",
                )}
              </div>
            )}

            <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
              <div style={{ display: "flex", flexDirection: "column", gap: 2 }}>
                <div style={{ ...SUBTLE_LABEL_STYLE, display: "flex", justifyContent: "space-between" }}>
                  <label htmlFor="god-target-input">{uiText(lang, "Target ID", "Mã mục tiêu", "目标编号")}</label>
                  {activeTargetPickerMode !== null && (
                    <button type="button" className="ttd-tooltip-link" style={{ fontSize: "var(--ttd-text-xs)" }} onClick={() => openPickerFor("target", activeTargetPickerMode)}>
                      {uiText(lang, "Pick", "Chọn", "选择")}
                    </button>
                  )}
                </div>
                <UncontrolledTextInput id="god-target-input" inputRef={targetInputRef} className="ttd-input" defaultValue={targetId} placeholder="p1 / s1 / l1" debounceMs={60} onRawInput={() => setPendingConfirmKey(null)} onDebouncedChange={(raw) => setTargetId(raw.trim())} onCommit={(v) => setTargetId(v.trim())} />
              </div>
              <div style={{ display: "flex", flexDirection: "column", gap: 2 }}>
                <div style={{ ...SUBTLE_LABEL_STYLE, display: "flex", justifyContent: "space-between", alignItems: "center", gap: 4 }}>
                  <label htmlFor="god-secondary-input">{uiText(lang, "Secondary ID", "Mã phụ", "次要编号")}</label>
                  <span style={{ display: "inline-flex", gap: 4 }}>
                    {activeSecondaryPickerMode !== null && (
                      <button
                        type="button"
                        className="ttd-tooltip-link"
                        style={{ fontSize: "var(--ttd-text-xs)" }}
                        onClick={() => {
                          const pm = activeSecondaryPickerMode === "item" ? "item" : "companion";
                          setSecondaryPicker(pm);
                          openPickerFor("secondary", pm);
                        }}
                      >
                        {activeSecondaryPickerMode === "item" ? uiText(lang, "Item", "Vật phẩm", "物品") : uiText(lang, "NPC", "Tu sĩ", "修士")}
                      </button>
                    )}
                  </span>
                </div>
                <UncontrolledTextInput
                  id="god-secondary-input"
                  inputRef={secondaryInputRef}
                  className="ttd-input"
                  defaultValue={secondaryId}
                  placeholder={secondaryPicker === "item" ? "i123" : "p2 / s2 / l1"}
                  debounceMs={60}
                  onRawInput={() => setPendingConfirmKey(null)}
                  onDebouncedChange={(raw) => setSecondaryId(raw.trim())}
                  onCommit={(v) => setSecondaryId(v.trim())}
                />
              </div>
              <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Amount", "Số lượng", "数值")}</span>
                <UncontrolledTextInput id="god-amount-input" inputRef={amountInputRef} className="ttd-input" defaultValue={amountText} placeholder={uiText(lang, "Optional number...", "Số tùy chọn...", "可选数值...")} debounceMs={60} onRawInput={() => setPendingConfirmKey(null)} onDebouncedChange={(raw) => setAmountText(raw.trim())} onCommit={(v) => setAmountText(v.trim())} />
              </label>
              <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Text / Token", "Tên / Chuỗi", "文本 / 口令")}</span>
                <UncontrolledTextInput
                  id="god-text-input"
                  inputRef={textInputRef}
                  className="ttd-input"
                  defaultValue={extraText}
                  placeholder={uiText(lang, "Name, trait, preset...", "Tên, đặc tính...", "名称、特质或预设...")}
                  debounceMs={60}
                  onRawInput={() => {
                    setPendingConfirmKey(null);
                    setTokenPreset("");
                  }}
                  onDebouncedChange={(raw) => {
                    setExtraText(raw);
                    setTokenPreset("");
                  }}
                  onCommit={(v) => {
                    setExtraText(v);
                    setTokenPreset("");
                  }}
                />
              </label>
            </div>

            <div style={{ display: "flex", flexWrap: "wrap", gap: 8, alignItems: "center", fontSize: "var(--ttd-text-xs)" }}>
              {activeTab === "sculpt" && (
                <label style={{ display: "inline-flex", alignItems: "center", gap: 5, cursor: "pointer" }}>
                  <input type="checkbox" checked={traitAddMode} onChange={(ev) => setTraitAddMode(ev.target.checked)} data-testid="god-flag-trait-add" />
                  <span>{traitAddMode ? uiText(lang, "Trait Mode: Add", "Đặc tính: Thêm", "特质模式：添加") : uiText(lang, "Trait Mode: Remove", "Đặc tính: Gỡ", "特质模式：移除")}</span>
                </label>
              )}
              {activeTab === "world" && (
                <label style={{ display: "inline-flex", alignItems: "center", gap: 5, cursor: "pointer" }}>
                  <input type="checkbox" checked={resetLandQi} onChange={(ev) => setResetLandQi(ev.target.checked)} data-testid="god-flag-reset-qi" />
                  <span>{uiText(lang, "Shift Land Qi: Reset to 1.0", "Đổi Linh Khí: Đặt lại về 1.0", "调整地气：重置为 1.0")}</span>
                </label>
              )}
              <GodModeTokenSelect
                lang={lang}
                activeTab={activeTab}
                currentTab={currentTab}
                value={tokenPreset}
                onChange={(val) => {
                  setTokenPreset(val);
                  setExtraText(val);
                }}
              />
            </div>
          </section>

          {cmdStatus !== null && (
            <div style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE} role={cmdStatus.ok ? "status" : "alert"} data-testid="god-command-status">
              {cmdStatus.ok ? cmdStatus.message : formatUserCommandError(cmdStatus, lang)}
            </div>
          )}

          {/* 4-Category Tabbed Operations */}
          <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
            <div style={FILTER_ROW_STYLE}>
              {GOD_TABS.map((tab) => (
                <button
                  key={tab.id}
                  type="button"
                  aria-pressed={activeTab === tab.id}
                  className={`ttd-btn ttd-btn-compact ${activeTab === tab.id ? "ttd-btn-active" : ""}`}
                  data-testid={`god-tab-${tab.id}`}
                  style={{ display: "inline-flex", alignItems: "center", gap: 4 }}
                  onClick={() => {
                    playUiCue("tab_switch");
                    setPendingConfirmKey(null);
                    setArmedRollback(false);
                    setSecondaryId("");
                    setAmountText("");
                    setExtraText("");
                    setTokenPreset("");
                    if (secondaryInputRef.current !== null) secondaryInputRef.current.value = "";
                    if (amountInputRef.current !== null) amountInputRef.current.value = "";
                    if (textInputRef.current !== null) textInputRef.current.value = "";
                    setSecondaryPicker("companion");
                    const liveTgt = readTargetLive();
                    if (
                      (tab.id === "world" && /^p\d+$/i.test(liveTgt)) ||
                      ((tab.id === "sculpt" || tab.id === "fate") && /^[svlr]\d+$/i.test(liveTgt))
                    ) {
                      setTargetId("");
                      if (targetInputRef.current !== null) targetInputRef.current.value = "";
                    }
                    setActiveTab(tab.id);
                    setSelectedOpId(tab.ops[0]?.op ?? "");
                  }}
                >
                  <img src={tab.icon} alt="" width={14} height={14} />
                  {uiText(lang, `${tab.en} (${tab.ops.length})`, `${tab.vi} (${tab.ops.length})`, `${tab.zh} (${tab.ops.length})`)}
                </button>
              ))}
            </div>

            <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
              {currentTab.ops.map((item) => {
                const isSelected = selectedOpId === item.op;
                return (
                  <button
                    key={item.op}
                    type="button"
                    disabled={busyCmd}
                    data-testid={`god-op-${item.op}`}
                    aria-pressed={isSelected}
                    aria-label={`${uiText(lang, item.en, item.vi, item.zh)} — ${uiText(lang, item.hintEn, item.hintVi, item.hintZh)}`}
                    onClick={() => {
                      playUiCue("tab_switch");
                      setPendingConfirmKey(null);
                      setArmedRollback(false);
                      setTokenPreset("");
                      setSelectedOpId(item.op);
                    }}
                    style={{
                      display: "flex",
                      alignItems: "flex-start",
                      gap: 7,
                      padding: "7px 8px",
                      borderRadius: 4,
                      border: isSelected
                        ? "2px solid var(--ttd-brass-bright)"
                        : item.destructive
                          ? "1px solid var(--ttd-delta-neg)"
                          : "1px solid var(--ttd-parchment-border)",
                      backgroundColor: isSelected ? "var(--ttd-parchment-card)" : "var(--ttd-parchment-light)",
                      color: "var(--ttd-ink-dark)",
                      fontFamily: "var(--ttd-font-body)",
                      textAlign: "left",
                      cursor: "pointer",
                    }}
                  >
                    <img src={item.icon} alt="" width={22} height={22} style={{ objectFit: "contain", flexShrink: 0, marginTop: 1 }} />
                    <span style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
                      <strong style={{ fontSize: "var(--ttd-text-compact)", color: item.destructive ? "var(--ttd-delta-neg)" : "var(--ttd-ink-gilt)" }}>
                        {uiText(lang, item.en, item.vi, item.zh)}
                      </strong>
                      <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.3 }}>
                        {uiText(lang, item.hintEn, item.hintVi, item.hintZh)}
                      </span>
                    </span>
                  </button>
                );
              })}
            </div>
            <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8, marginTop: 4 }}>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {uiText(lang, selectedOp.en, selectedOp.vi, selectedOp.zh)}
              </span>
              <div style={{ display: "flex", gap: 6 }}>
                {pendingConfirmKey !== null && (
                  <button type="button" className="ttd-btn ttd-btn-compact" onClick={() => setPendingConfirmKey(null)}>
                    {uiText(lang, "Cancel Confirmation", "Hủy Xác Nhận", "取消确认")}
                  </button>
                )}
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busyCmd || !sandboxOn}
                  data-testid="btn-god-invoke-decree"
                  onClick={() => executeOp(selectedOp)}
                >
                  {selectedConfirming
                    ? uiText(lang, "Confirm Decree?", "Xác Nhận Sắc Lệnh?", "确认降下敕令？")
                    : uiText(lang, "Invoke Decree", "Thi Hành Thiên Lệnh", "降下天道敕令")}
                </button>
              </div>
            </div>
          </section>

          <GodModeSeedsSection
            lang={lang}
            loading={query.loading}
            error={query.error}
            data={data}
            busyCmd={busyCmd}
            sandboxOn={sandboxOn}
            readTargetLive={readTargetLive}
            onRunSeed={(seedId) => {
              const liveTarget = readTargetLive();
              void runAction(
                () =>
                  dispatchWindowCommand({
                    kind: "run_story_seed",
                    seed_id: seedId,
                    target_id: liveTarget.length > 0 ? liveTarget : null,
                  }),
                undefined,
                seedId,
              );
            }}
          />
        </div>
      </div>
    </div>
  );
}

export default GodModeDrawer;
