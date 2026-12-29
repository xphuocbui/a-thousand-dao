/**
 * Auto-registered `god_mode` non-modal `340px` docked rosewood drawer (`V19` GM-01..GM-04, Wave 25E Parity).
 *
 * - Registered as non-blocking `zLayer: "panel"` (`aria-modal="false"`)
 * - Header: `Branch Save`, `Sandbox` toggle, `Journal`, Close
 * - Live interactive `opFlag` toggle for all 4 flag-bearing ops
 * - Pick-on-Map targeting mode (`npc`, `place`, `province`, `tile_drop`, `sect`) + active banner + footer Cancel
 * - Full `Incarnate`, `Ripples`, `Rules & Forge`, `Weave` (with Story Seeds), and `Sculpt` tabs
 * - Cancel-first inline destructive confirmation card with multi-line impact summary
 * - Preserves `amountText` across tab switches; footer multi-slot Checkpoint Selector (1..3), cooldown countdown,
 *   and non-truncated Reply Strip with clickable `View` entity link
 */

import { useEffect, useRef, useState } from "react";
import type { GodModeStateView, WorldSummaryView } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import {
  dispatchWindowCommand,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";
import {
  GOD_TABS,
  localizeStorySeedDecree,
  shouldClearGodTargetOnTabSwitch,
  type GodDrawerTabId,
  type GodOpDef,
  type GodTabId,
} from "./god_mode_catalog.js";
import {
  GOD_DOCKED_DRAWER_STYLE,
  GodModeMapPickBanner,
  GodModeReplyFooterStrip,
  GodModeTabsBar,
  logGodActionResult,
  resolveOpenSheetPersonId,
  routeGodAffectedEntity,
  useGodModeDrawerEffects,
} from "./god_mode_chrome.js";
import { GodModeIncarnateTab } from "./god_mode_incarnate_tab.js";
import { GodModeRipplesTab } from "./god_mode_ripples_tab.js";
import { GodModeSculptTab } from "./god_mode_sculpt_tab.js";
import {
  GodModeDestructiveConfirmCard,
  GodModeRollbackConfirm,
  GodModeTokenSelect,
} from "./god_mode_seeds_section.js";
import {
  buildDivineRollbackCommand,
  checkpointsFromGodModeView,
  computeCheckpointCooldownSec,
  resolveSelectedCheckpointSlot,
  setGodMapPickMode,
  useGodSessionSnapshot,
  type GodMapPickMode,
} from "./god_mode_state_store.js";
import { GodModeWeaveTab } from "./god_mode_weave_tab.js";
import { GodModeWorldForgeTab, type StructuredGodOpPayload } from "./god_mode_world_forge_tab.js";

export const overlay: OverlayMeta = {
  id: "god_mode",
  zLayer: "panel",
  hotkey: "g",
};

function isOpCatalogTab(tab: GodDrawerTabId): tab is GodTabId {
  return tab === "sculpt" || tab === "fate" || tab === "world" || tab === "forge";
}

function GodModeDrawer({ subject, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { openOverlay } = useSimSession();
  const godSession = useGodSessionSnapshot();
  const [activeTab, setActiveTab] = useState<GodDrawerTabId>("sculpt");
  const [selectedOpId, setSelectedOpId] = useState<string>(GOD_TABS[0]!.ops[0]!.op);
  const targetInputRef = useRef<HTMLInputElement | null>(null);
  const secondaryInputRef = useRef<HTMLInputElement | null>(null);
  const amountInputRef = useRef<HTMLInputElement | null>(null);
  const textInputRef = useRef<HTMLInputElement | null>(null);
  const [targetId, setTargetId] = useState(subject);
  const [secondaryId, setSecondaryId] = useState("");
  const [amountText, setAmountText] = useState("1000");
  const [extraText, setExtraText] = useState("");
  const [tokenPreset, setTokenPreset] = useState("");
  const [opFlag, setOpFlag] = useState<boolean>(false);
  const [pendingConfirmKey, setPendingConfirmKey] = useState<string | null>(null);
  const [armedRollback, setArmedRollback] = useState(false);
  const [selectedCpSlot, setSelectedCpSlot] = useState<1 | 2 | 3 | null>(null);
  const [cooldownSec, setCooldownSec] = useState<number>(() => computeCheckpointCooldownSec());
  const [lastAffectedEntity, setLastAffectedEntity] = useState<string | null>(null);
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  useEffect(() => {
    if (subject.trim().length > 0) setTargetId(subject.trim());
  }, [subject]);

  const query = useWindowQuery<GodModeStateView & { readonly kind: "god_mode_state" }>(
    "god_mode_state",
    { kind: "god_mode_state" },
  );
  const worldQuery = useWindowQuery<WorldSummaryView & { readonly kind: "world_summary" }>(
    "world_summary",
    { kind: "world_summary" },
  );
  const worldFrontendRef = useRef(worldQuery.data?.frontend ?? null);
  worldFrontendRef.current = worldQuery.data?.frontend ?? null;

  useGodModeDrawerEffects({
    worldFrontendRef,
    checkpoints: godSession.checkpoints,
    targetInputRef,
    secondaryInputRef,
    onSetTargetId: setTargetId,
    onSetSecondaryId: setSecondaryId,
    onClearConfirm: () => setPendingConfirmKey(null),
    onSetCooldownSec: setCooldownSec,
  });

  useEffect(() => {
    if (query.data !== null && !query.data.has_divine_checkpoint && (query.data.checkpoints?.length ?? 0) === 0) setArmedRollback(false);
  }, [query.data]);

  const runAction = async (
    fn: () => Promise<WindowCommandResult>,
    okSfx?: string,
    logMeta?: {
      readonly op: string;
      readonly category: "sculpt" | "weave" | "world" | "forge" | "seeds";
      readonly opLabel: string;
      readonly targetId?: string | null;
      readonly secondaryId?: string | null;
      readonly icon?: string;
    },
    onOk?: () => void,
  ): Promise<void> => {
    setBusyCmd(true); setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false); setCmdStatus(res); setPendingConfirmKey(null); setArmedRollback(false);
    if (res.ok) {
      if (okSfx !== undefined) playGameSfx(okSfx); else playUiCue("button_click");
      if (logMeta !== undefined) {
        setLastAffectedEntity(logGodActionResult(res, worldQuery.data?.year ?? 1200, worldQuery.data?.season ?? 0, logMeta));
      }
      onOk?.();
      query.refetch(); worldQuery.refetch();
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

  const opCatalogTabId: GodTabId = isOpCatalogTab(activeTab) ? activeTab : "sculpt";
  const currentTab = GOD_TABS.find((t) => t.id === opCatalogTabId) ?? GOD_TABS[0]!;
  const data = query.data;
  const sandboxOn = Boolean(data?.sandbox_enabled);
  const selectedOp = currentTab.ops.find((o) => o.op === selectedOpId) ?? currentTab.ops[0]!;
  const hasEmbodiedPlayer = Boolean(worldQuery.data?.player_id && worldQuery.data.player_id.trim().length > 0);
  const showGenericInputBar = activeTab === "sculpt" || activeTab === "fate" || activeTab === "world";

  const openPickerFor = (field: "target" | "secondary", mode: "companion" | "item" | "material"): void => {
    playUiCue("button_click");
    openOverlay("material_picker", "", {
      mode,
      title: field === "target" ? uiText(lang, "Select Primary Target", "Chọn Mục Tiêu", "选择目标") : uiText(lang, "Select Secondary Target", "Chọn Mục Tiêu Phụ", "选择次目标"),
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

  const openNpcPickerCallback = (cb: (pid: string) => void): void => {
    playUiCue("button_click");
    openOverlay("material_picker", "", {
      mode: "companion",
      title: uiText(lang, "Select Cultivator", "Chọn Tu Sĩ", "选择修士"),
      onSelect: cb,
    });
  };

  const handleSyncOpenSheet = (): void => {
    const pid = resolveOpenSheetPersonId(worldQuery.data?.player_id);
    if (pid !== null) {
      setTargetId(pid);
      if (targetInputRef.current !== null) targetInputRef.current.value = pid;
      playUiCue("button_click");
    } else {
      playUiCue("refusal");
    }
  };

  const handleBranchSave = (): void => {
    const yr = worldQuery.data?.year ?? 1200;
    const slotId = `branch_y${yr}`;
    void runAction(() =>
      dispatchWindowCommand({
        kind: "save_to_slot",
        slot_id: slotId,
        label: uiText(lang, `Divine Branch Y${yr}`, `Nhánh Thiên Đạo N${yr}`, `天道分支 第${yr}年`),
      }),
    );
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
    const flagValue: boolean | null = item.flagLabelEn !== undefined ? opFlag : null;
    const cat = activeTab === "fate" ? "weave" : activeTab === "world" ? "world" : activeTab === "forge" ? "forge" : "sculpt";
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
      { op: item.op, category: cat, opLabel: uiText(lang, item.en, item.vi, item.zh), targetId: liveTarget || null, secondaryId: liveSecondary || null, icon: item.icon },
    );
  };

  const handleDispatchStructuredOp = (payload: StructuredGodOpPayload): void => {
    const opDef = GOD_TABS.flatMap((t) => t.ops).find((o) => o.op === payload.op);
    void runAction(
      () => dispatchWindowCommand({
        kind: "god_mode_op", op: payload.op, target_id: payload.targetId ?? null,
        secondary_id: payload.secondaryId ?? null, amount: payload.amount ?? null,
        text: payload.text ?? null, flag: payload.flag ?? null,
        ...(payload.params ? { params: { ...payload.params } } : {}),
      }),
      undefined,
      {
        op: payload.op, category: "forge", opLabel: opDef ? uiText(lang, opDef.en, opDef.vi, opDef.zh) : payload.op,
        targetId: payload.targetId ?? null, secondaryId: payload.secondaryId ?? null,
        ...(opDef?.icon !== undefined ? { icon: opDef.icon } : {}),
      },
    );
  };

  const selectedConfirming =
    selectedOp.destructive === true &&
    pendingConfirmKey === `${selectedOp.op}|${readTargetLive()}|${selectedOp.needsSecondary ? readSecondaryLive() : ""}`;
  const isObserverMode = Boolean(worldQuery.data?.observer_mode);
  const canPickSecondary = selectedOp.needsSecondary === true && selectedOp.secondaryPickerMode !== null;

  const serverCheckpoints = checkpointsFromGodModeView(data, godSession.checkpoints);
  const effectiveCpSlot = resolveSelectedCheckpointSlot(serverCheckpoints, selectedCpSlot);
  const activeCpSlot = effectiveCpSlot !== null ? (serverCheckpoints.find((c) => c.slotIndex === effectiveCpSlot) ?? null) : null;
  const hasAnyCheckpoint = Boolean(data?.has_divine_checkpoint) || serverCheckpoints.length > 0;
  const handleSaveCheckpoint = (): void => {
    const yr = worldQuery.data?.year ?? 1200;
    const sn = (worldQuery.data?.season ?? 0) + 1;
    void runAction(
      () => dispatchWindowCommand({ kind: "save_divine_checkpoint", label: `Y${yr} S${sn} Manual` }),
      undefined,
      undefined,
      () => setSelectedCpSlot(null),
    );
  };
  const handleDeleteCheckpoint = (): void => {
    if (effectiveCpSlot === null) return;
    void runAction(
      () => dispatchWindowCommand({ kind: "delete_divine_checkpoint_slot", slot: effectiveCpSlot }),
      undefined,
      undefined,
      () => setSelectedCpSlot(null),
    );
  };

  const handleSelectTab = (tabId: GodDrawerTabId): void => {
    playUiCue("tab_switch");
    setPendingConfirmKey(null);
    setArmedRollback(false);
    setCmdStatus(null);
    setSecondaryId("");
    setExtraText("");
    setTokenPreset("");
    if (secondaryInputRef.current !== null) secondaryInputRef.current.value = "";
    if (textInputRef.current !== null) textInputRef.current.value = "";
    setActiveTab(tabId);
    if (isOpCatalogTab(tabId)) {
      const nextCatalog = GOD_TABS.find((gt) => gt.id === tabId);
      if (shouldClearGodTargetOnTabSwitch(tabId, readTargetLive())) {
        setTargetId("");
        if (targetInputRef.current !== null) targetInputRef.current.value = "";
      }
      setSelectedOpId(nextCatalog?.ops[0]?.op ?? "");
      setOpFlag(nextCatalog?.ops[0]?.flagDefault ?? false);
    }
  };

  const handleReplyViewEntity = (): void => routeGodAffectedEntity(lastAffectedEntity, openOverlay);

  return (
    <aside
      style={{ ...GOD_DOCKED_DRAWER_STYLE, bottom: isObserverMode ? 16 : 132 }}
      data-testid="overlay-god_mode"
      data-drawer-mode="docked"
      role="dialog"
      aria-modal="false"
      aria-label={uiText(lang, "Thiên Đạo Drawer", "Ngăn Thiên Đạo", "天道权能抽屉")}
    >
      <div style={{ display: "flex", alignItems: "center", gap: 4, padding: "6px 8px", backgroundColor: "var(--ttd-lacquer-header)", borderBottom: "1px solid var(--ttd-brass-line)", flexShrink: 0 }}>
        <img src="/assets/icons/ui/seal_thien_dao.png" alt="" width={18} height={18} style={{ flexShrink: 0 }} />
        <strong style={{ flex: 1, minWidth: 0, whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis", fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-compact)", color: "var(--ttd-gold-tab)" }}>{uiText(lang, "Thiên Đạo", "Thiên Đạo", "天道")}</strong>
        <button type="button" className="ttd-wood-btn" disabled={busyCmd} data-testid="btn-god-branch-save" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)", whiteSpace: "nowrap", flexShrink: 0 }} onClick={handleBranchSave}>{uiText(lang, "Branch Save", "Lưu Nhánh", "分支存档")}</button>
        <button type="button" className={`ttd-v1-tab ${sandboxOn ? "ttd-v1-tab-active" : ""}`} disabled={busyCmd || sandboxOn} data-testid="btn-god-sandbox-toggle" style={{ minHeight: 24, padding: "2px 6px", fontSize: "var(--ttd-text-xs)", whiteSpace: "nowrap", flexShrink: 0 }} onClick={() => void runAction(() => dispatchWindowCommand({ kind: "enable_sandbox_mode" }))}>
          <img src="/assets/icons/ui/seal_sandbox.png" alt="" width={12} height={12} />
          <span>{sandboxOn ? uiText(lang, "Sandbox", "Sandbox", "沙盒") : uiText(lang, "Enable", "Bật", "开启")}</span>
        </button>
        <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)", whiteSpace: "nowrap", flexShrink: 0 }} onClick={() => openOverlay("observer_journal")}>{uiText(lang, "Journal", "Nhật ký", "日志")}</button>
        <button type="button" className="ttd-chrome-btn" style={{ flexShrink: 0 }} disabled={busyCmd} onClick={onClose} data-testid="btn-close-god_mode" aria-label={uiText(lang, "Close", "Đóng", "关闭")}>×</button>
      </div>
      <div style={{ position: "relative", height: 68, flexShrink: 0, overflow: "hidden", borderBottom: "1px solid var(--ttd-brass-bright)" }}>
        <img src={currentTab.banner} alt="" style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 35%", display: "block" }} />
        <div style={{ position: "absolute", inset: 0, background: "linear-gradient(180deg, transparent 15%, var(--ttd-lacquer-translucent) 96%)" }} />
        <div style={{ position: "absolute", left: 10, right: 10, bottom: 5, display: "flex", justifyContent: "space-between", alignItems: "baseline", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
          <strong>{uiText(lang, currentTab.en, currentTab.vi, currentTab.zh)}</strong>
          <span>{data !== null ? `${data.supported_ops.length} ops · ${data.story_seeds.length} seeds` : ""}</span>
        </div>
      </div>

      <GodModeTabsBar lang={lang} activeTab={activeTab} onSelectTab={handleSelectTab} />

      <GodModeMapPickBanner lang={lang} activeMapPick={godSession.activeMapPick} />

      {/* Scrollable Dark-Rosewood Drawer Body */}
      <div style={{ flex: 1, minHeight: 0, overflowY: "auto", padding: "6px 8px 10px", display: "flex", flexDirection: "column", gap: 8 }}>
        {data !== null && !sandboxOn && (
          <div data-testid="god-sandbox-required-notice" style={{ padding: "6px 8px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-xs)" }}>
            {uiText(lang, "Enable Sandbox Mode first to execute divine decrees or story seeds.", "Hãy bật Sandbox trước khi thực thi sắc lệnh.", "请先开启沙盒模式后再执行天道敕令。")}
          </div>
        )}

        {armedRollback && hasAnyCheckpoint && (
          <GodModeRollbackConfirm
            lang={lang}
            currentYear={worldQuery.data?.year ?? null}
            checkpointYear={activeCpSlot?.year ?? data?.checkpoint_year ?? null}
            decreeLabel={localizeStorySeedDecree(activeCpSlot?.decree ?? data?.checkpoint_decree ?? data?.last_op_summary ?? null, lang)}
            busyCmd={busyCmd}
            onCancel={() => setArmedRollback(false)}
            onConfirm={() => void runAction(() => dispatchWindowCommand(buildDivineRollbackCommand(effectiveCpSlot)), undefined, undefined, () => setSelectedCpSlot(null))}
          />
        )}

        {/* Compact Dark-Wood Inputs Strip (Sculpt / Weave / World only — Forge uses structured forms) */}
        {showGenericInputBar && (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            <UncontrolledTextInput id="god-target-input" inputRef={targetInputRef} className="ttd-input" defaultValue={targetId} placeholder={uiText(lang, "Primary ID (p/s/l)", "Mã chính (p/s/l)", "主目标编号")} debounceMs={60} onRawInput={() => setPendingConfirmKey(null)} onDebouncedChange={(raw) => setTargetId(raw.trim())} onCommit={(v) => setTargetId(v.trim())} />
            <div style={{ display: "flex", gap: 4, minWidth: 0 }}>
              <UncontrolledTextInput id="god-secondary-input" inputRef={secondaryInputRef} className="ttd-input" defaultValue={secondaryId} placeholder={uiText(lang, "Secondary ID", "Mã phụ", "次目标编号")} debounceMs={60} onRawInput={() => setPendingConfirmKey(null)} onDebouncedChange={(raw) => setSecondaryId(raw.trim())} onCommit={(v) => setSecondaryId(v.trim())} />
              {canPickSecondary && (
                <button type="button" className="ttd-wood-btn" style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)", flexShrink: 0 }} data-testid="btn-god-pick-secondary" onClick={() => openPickerFor("secondary", selectedOp.secondaryPickerMode ?? "companion")}>
                  {uiText(lang, "Pick", "Chọn", "选")}
                </button>
              )}
            </div>
            <UncontrolledTextInput id="god-amount-input" inputRef={amountInputRef} className="ttd-input" defaultValue={amountText} placeholder={uiText(lang, "Amount", "Số lượng", "数值")} debounceMs={60} onRawInput={() => setPendingConfirmKey(null)} onDebouncedChange={(raw) => setAmountText(raw.trim())} onCommit={(v) => setAmountText(v.trim())} />
            <UncontrolledTextInput id="god-text-input" inputRef={textInputRef} className="ttd-input" defaultValue={extraText} placeholder={uiText(lang, "Token / Name", "Mã / Tên", "词条 / 名称")} debounceMs={60} onRawInput={() => { setPendingConfirmKey(null); setTokenPreset(""); }} onDebouncedChange={(raw) => { setExtraText(raw); setTokenPreset(""); }} onCommit={(v) => { setExtraText(v); setTokenPreset(""); }} />
          </div>
        )}

        {showGenericInputBar && (
          <GodModeTokenSelect
            lang={lang}
            activeTab={opCatalogTabId}
            currentTab={currentTab}
            value={tokenPreset}
            onChange={(val) => {
              setTokenPreset(val);
              setExtraText(val);
              if (textInputRef.current !== null) textInputRef.current.value = val;
            }}
          />
        )}

        {activeTab === "sculpt" && (
          <GodModeSculptTab lang={lang} targetId={targetId} amountText={amountText} ops={currentTab.ops} selectedOpId={selectedOpId} opFlag={opFlag} busyCmd={busyCmd} sandboxOn={sandboxOn} onSelectOp={(op) => { setSelectedOpId(op.op); setPendingConfirmKey(null); setOpFlag(op.flagDefault ?? false); }} onChangeOpFlag={setOpFlag} onSetAmount={(val) => { setAmountText(val); if (amountInputRef.current !== null) amountInputRef.current.value = val; }} onExecuteOp={executeOp} onPickTarget={() => openPickerFor("target", "companion")} onPickOnMap={(m: GodMapPickMode, f: string) => setGodMapPickMode({ mode: m, field: f })} onSyncOpenSheet={handleSyncOpenSheet} onPickSecondary={() => openPickerFor("secondary", selectedOp.secondaryPickerMode ?? "companion")} />
        )}
        {activeTab === "fate" && (
          <GodModeWeaveTab lang={lang} ops={currentTab.ops} selectedOpId={selectedOpId} opFlag={opFlag} loading={query.loading} error={query.error} data={data} busyCmd={busyCmd} sandboxOn={sandboxOn} readTargetLive={readTargetLive} onSelectOp={(op) => { setSelectedOpId(op.op); setPendingConfirmKey(null); setOpFlag(op.flagDefault ?? false); }} onChangeOpFlag={setOpFlag} onPickOnMap={(m: GodMapPickMode, f: string) => setGodMapPickMode({ mode: m, field: f })} onRunSeed={(seedId) => { const liveTarget = readTargetLive(); void runAction(() => dispatchWindowCommand({ kind: "run_story_seed", seed_id: seedId, target_id: liveTarget.length > 0 ? liveTarget : null }), undefined, { op: `seed:${seedId}`, category: "seeds", opLabel: localizeStorySeedDecree(seedId, lang) ?? seedId, targetId: liveTarget || null }); }} />
        )}
        {(activeTab === "world" || activeTab === "forge") && (
          <GodModeWorldForgeTab lang={lang} mode={activeTab} ops={currentTab.ops} selectedOpId={selectedOpId} opFlag={opFlag} data={data} busyCmd={busyCmd} sandboxOn={sandboxOn} onSelectOp={(op) => { setSelectedOpId(op.op); setPendingConfirmKey(null); setOpFlag(op.flagDefault ?? false); }} onChangeOpFlag={setOpFlag} onPickNpc={openNpcPickerCallback} onPickOnMap={(m: GodMapPickMode, f: string) => setGodMapPickMode({ mode: m, field: f })} onDispatchStructuredOp={handleDispatchStructuredOp} onRunAction={runAction} />
        )}
        {activeTab === "incarnate" && (
          <GodModeIncarnateTab lang={lang} targetId={targetId} currentYear={worldQuery.data?.year ?? 1200} busyCmd={busyCmd} sandboxOn={sandboxOn} hasEmbodiedPlayer={hasEmbodiedPlayer} playerId={worldQuery.data?.player_id ?? null} onSetTargetId={(pid) => { setTargetId(pid); if (targetInputRef.current !== null) targetInputRef.current.value = pid; }} onPickTarget={() => openPickerFor("target", "companion")} onPickOnMap={(m: GodMapPickMode, f: string) => setGodMapPickMode({ mode: m, field: f })} onRunAction={runAction} />
        )}

        {activeTab === "ripples" && (
          <GodModeRipplesTab lang={lang} data={data} onOpenPlace={(lid) => openOverlay("places_panel", lid)} />
        )}

        {/* Cancel-first Inline Destructive Confirmation Card OR Invoke Button */}
        {showGenericInputBar && (
          selectedConfirming ? (
            <GodModeDestructiveConfirmCard
              lang={lang}
              op={selectedOp}
              targetId={readTargetLive()}
              secondaryId={readSecondaryLive()}
              amount={readAmountLive()}
              opFlag={opFlag}
              cooldownSec={cooldownSec}
              busyCmd={busyCmd}
              onCancel={() => setPendingConfirmKey(null)}
              onConfirm={() => executeOp(selectedOp)}
            />
          ) : (
            <div style={{ display: "flex", justifyContent: "flex-end", gap: 6, marginTop: 2 }}>
              <button type="button" className="ttd-btn-gold" disabled={busyCmd || !sandboxOn} data-testid="btn-god-invoke-decree" onClick={() => executeOp(selectedOp)}>
                {uiText(lang, "Invoke Decree", "Thi Hành Thiên Lệnh", "降下天道敕令")}
              </button>
            </div>
          )
        )}
      </div>

      {/* Pinned Dark-Wood Checkpoint Selector (`btn-god-rollback`), Cooldown & ReplyStrip Footer */}
      <GodModeReplyFooterStrip
        lang={lang}
        checkpoints={serverCheckpoints}
        selectedCpSlot={effectiveCpSlot}
        cooldownSec={cooldownSec}
        cooldownSeasons={data?.checkpoint_cooldown_seasons ?? null}
        hasCheckpoint={hasAnyCheckpoint}
        sandboxOn={sandboxOn}
        activeMapPick={godSession.activeMapPick}
        busyCmd={busyCmd}
        cmdStatus={cmdStatus}
        lastAffectedEntity={lastAffectedEntity}
        onSelectCpSlot={setSelectedCpSlot}
        onSaveCheckpoint={handleSaveCheckpoint}
        onDeleteCheckpoint={handleDeleteCheckpoint}
        onArmRollback={() => { setPendingConfirmKey(null); setArmedRollback(true); }}
        onCancelMapPick={() => setGodMapPickMode(null)}
        onViewEntity={handleReplyViewEntity}
      />
    </aside>
  );
}

export default GodModeDrawer;
