/**
 * Auto-registered `god_mode` non-modal `340px` docked rosewood drawer (`V19` GM-01..GM-04).
 *
 * Replaces the `560px` full-screen dimming modal (`mad=91.12`) with v1's non-modal
 * `340px` docked dark rosewood side drawer anchored flush beside the right rail
 * (`top: var(--ttd-topbar-bottom)`, `right: calc(var(--ttd-rail-width, 222px) + 12px)`,
 * ZERO backdrop dimming!), 6 dark-wood tabs (`Sculpt`, `Weave`, `World`, `Incarnate`,
 * `Ripples`, `Rules & Forge`), `Target Cultivator` portrait card, rosewood accordions,
 * neutral disabled buttons, and pinned `Rollback Last Decree` + `ReplyStrip` footer.
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import type { GodModeStateView, WorldSummaryView } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import { useSimSession } from "../hud/use_world_session.js";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import {
  dispatchWindowCommand,
  formatUserCommandError,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";
import {
  GOD_DRAWER_TABS,
  GOD_TABS,
  localizeStorySeedDecree,
  shouldClearGodTargetOnTabSwitch,
  type GodDrawerTabId,
  type GodOpDef,
  type GodTabId,
} from "./god_mode_catalog.js";
import { GodModeSculptTab } from "./god_mode_sculpt_tab.js";
import { GodModeRollbackConfirm, GodModeTokenSelect } from "./god_mode_seeds_section.js";
import { GodModeIncarnateTab, GodModeRipplesTab, GodModeWeaveTab } from "./god_mode_weave_tab.js";
import { GodModeWorldForgeTab } from "./god_mode_world_forge_tab.js";

export const overlay: OverlayMeta = {
  id: "god_mode",
  zLayer: "modal",
  hotkey: "g",
};

const DOCKED_DRAWER_STYLE: CSSProperties = {
  position: "fixed",
  top: "var(--ttd-topbar-bottom, 72px)",
  right: "calc(var(--ttd-rail-width, 222px) + 12px)",
  bottom: 12,
  width: 340,
  maxWidth: "calc(100vw - 24px)",
  zIndex: "var(--ttd-z-god-mode, 70)",
  borderRadius: 4,
  border: "2px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-bg)",
  boxShadow: "0 12px 32px var(--ttd-shadow)",
  color: "var(--ttd-gold-text)",
  display: "flex",
  flexDirection: "column",
  overflow: "hidden",
  pointerEvents: "auto",
};

function isOpCatalogTab(tab: GodDrawerTabId): tab is GodTabId {
  return tab === "sculpt" || tab === "fate" || tab === "world" || tab === "forge";
}

function GodModeDrawer({ subject, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const { openOverlay } = useSimSession();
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

  useEffect(() => {
    const fe = worldFrontendRef.current;
    if (fe !== null && !fe.observer_drawer_open) {
      void dispatchWindowCommand({ kind: "update_frontend", frontend: { ...fe, observer_drawer_open: true } });
    }
    return () => {
      const latest = worldFrontendRef.current;
      if (latest !== null && latest.observer_drawer_open) {
        void dispatchWindowCommand({ kind: "update_frontend", frontend: { ...latest, observer_drawer_open: false } });
      }
    };
  }, []);

  useEffect(() => {
    if (query.data !== null && !query.data.has_divine_checkpoint) {
      setArmedRollback(false);
    }
  }, [query.data]);

  const runAction = async (fn: () => Promise<WindowCommandResult>, okSfx?: string): Promise<void> => {
    setBusyCmd(true);
    setCmdStatus(null);
    const res = await fn();
    setBusyCmd(false);
    setCmdStatus(res);
    setPendingConfirmKey(null);
    setArmedRollback(false);
    if (res.ok) {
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

  const opCatalogTabId: GodTabId = isOpCatalogTab(activeTab) ? activeTab : "sculpt";
  const currentTab = GOD_TABS.find((t) => t.id === opCatalogTabId) ?? GOD_TABS[0]!;
  const data = query.data;
  const sandboxOn = Boolean(data?.sandbox_enabled);
  const selectedOp = currentTab.ops.find((o) => o.op === selectedOpId) ?? currentTab.ops[0]!;
  const hasEmbodiedPlayer = Boolean(worldQuery.data?.player_id && worldQuery.data.player_id.trim().length > 0);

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
    );
  };

  const selectedConfirming =
    selectedOp.destructive === true &&
    pendingConfirmKey === `${selectedOp.op}|${readTargetLive()}|${selectedOp.needsSecondary ? readSecondaryLive() : ""}`;
  const isObserverMode = Boolean(worldQuery.data?.observer_mode);
  const canPickSecondary =
    selectedOp.needsSecondary === true && selectedOp.secondaryPickerMode !== null;

  return (
    <aside
      style={{ ...DOCKED_DRAWER_STYLE, bottom: isObserverMode ? 16 : 132 }}
      data-testid="overlay-god_mode"
      data-drawer-mode="docked"
      role="dialog"
      aria-modal="false"
      aria-label={uiText(lang, "Thiên Đạo Drawer", "Ngăn Thiên Đạo", "天道权能抽屉")}
    >
      {/* Top Rosewood Action Header (GM-03) */}
      <div style={{ display: "flex", alignItems: "center", gap: 5, padding: "6px 8px", backgroundColor: "var(--ttd-lacquer-header)", borderBottom: "1px solid var(--ttd-brass-line)", flexShrink: 0 }}>
        <img src="/assets/icons/ui/seal_thien_dao.png" alt="" width={20} height={20} style={{ flexShrink: 0 }} />
        <strong style={{ flex: 1, minWidth: 0, whiteSpace: "nowrap", overflow: "hidden", textOverflow: "ellipsis", fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", color: "var(--ttd-gold-tab)" }}>
          {uiText(lang, "Thiên Đạo", "Thiên Đạo", "天道")}
        </strong>
        <button
          type="button"
          className={`ttd-v1-tab ${sandboxOn ? "ttd-v1-tab-active" : ""}`}
          disabled={busyCmd || sandboxOn}
          data-testid="btn-god-sandbox-toggle"
          style={{ minHeight: 24, padding: "2px 6px", fontSize: "var(--ttd-text-xs)", whiteSpace: "nowrap", flexShrink: 0 }}
          onClick={() => void runAction(() => dispatchWindowCommand({ kind: "enable_sandbox_mode" }))}
        >
          <img src="/assets/icons/ui/seal_sandbox.png" alt="" width={13} height={13} />
          <span>{sandboxOn ? uiText(lang, "Sandbox", "Sandbox", "沙盒") : uiText(lang, "Enable", "Bật", "开启")}</span>
        </button>
        <button
          type="button"
          className="ttd-wood-btn"
          style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)", whiteSpace: "nowrap", flexShrink: 0 }}
          onClick={() => openOverlay("observer_journal")}
        >
          {uiText(lang, "Journal", "Nhật ký", "日志")}
        </button>
        <button type="button" className="ttd-chrome-btn" style={{ flexShrink: 0 }} disabled={busyCmd} onClick={onClose} data-testid="btn-close-god_mode" aria-label={uiText(lang, "Close", "Đóng", "关闭")}>
          ×
        </button>
      </div>

      {/* 68px Painted Header Banner */}
      <div style={{ position: "relative", height: 68, flexShrink: 0, overflow: "hidden", borderBottom: "1px solid var(--ttd-brass-bright)" }}>
        <img src={currentTab.banner} alt="" style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 35%", display: "block" }} />
        <div style={{ position: "absolute", inset: 0, background: "linear-gradient(180deg, transparent 15%, var(--ttd-lacquer-translucent) 96%)" }} />
        <div style={{ position: "absolute", left: 10, right: 10, bottom: 5, display: "flex", justifyContent: "space-between", alignItems: "baseline", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)" }}>
          <strong>{uiText(lang, currentTab.en, currentTab.vi, currentTab.zh)}</strong>
          <span>{data !== null ? `${data.supported_ops.length} ops · ${data.story_seeds.length} seeds` : ""}</span>
        </div>
      </div>

      {/* 6 Dark-Wood Tabs */}
      <div className="ttd-tab-bar" style={{ padding: "6px 8px 4px", flexShrink: 0 }}>
        {GOD_DRAWER_TABS.map((t) => (
          <button
            key={t.id}
            type="button"
            aria-pressed={activeTab === t.id}
            className={`ttd-v1-tab ${activeTab === t.id ? "ttd-v1-tab-active" : ""}`}
            data-testid={`god-tab-${t.id}`}
            style={{ minHeight: 24, padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }}
            onClick={() => {
              playUiCue("tab_switch");
              setPendingConfirmKey(null);
              setArmedRollback(false);
              setCmdStatus(null);
              setSecondaryId("");
              setAmountText("");
              setExtraText("");
              setTokenPreset("");
              if (secondaryInputRef.current !== null) secondaryInputRef.current.value = "";
              if (amountInputRef.current !== null) amountInputRef.current.value = "";
              if (textInputRef.current !== null) textInputRef.current.value = "";
              setActiveTab(t.id);
              if (isOpCatalogTab(t.id)) {
                const nextCatalog = GOD_TABS.find((gt) => gt.id === t.id);
                if (shouldClearGodTargetOnTabSwitch(t.id, readTargetLive())) {
                  setTargetId("");
                  if (targetInputRef.current !== null) targetInputRef.current.value = "";
                }
                setSelectedOpId(nextCatalog?.ops[0]?.op ?? "");
                setOpFlag(nextCatalog?.ops[0]?.flagDefault ?? false);
              }
            }}
          >
            <img src={t.icon} alt="" width={12} height={12} />
            <span>{uiText(lang, t.en, t.vi, t.zh)}</span>
          </button>
        ))}
      </div>

      {/* Scrollable Dark-Rosewood Drawer Body */}
      <div style={{ flex: 1, minHeight: 0, overflowY: "auto", padding: "6px 8px 10px", display: "flex", flexDirection: "column", gap: 8 }}>
        {data !== null && !sandboxOn && (
          <div
            data-testid="god-sandbox-required-notice"
            style={{
              padding: "6px 8px",
              borderRadius: 2,
              border: "1px solid var(--ttd-brass-bright)",
              backgroundColor: "var(--ttd-lacquer-header)",
              color: "var(--ttd-gold-text)",
              fontSize: "var(--ttd-text-xs)",
            }}
          >
            {uiText(lang, "Enable Sandbox Mode first to execute divine decrees or story seeds.", "Hãy bật Sandbox trước khi thực thi sắc lệnh.", "请先开启沙盒模式后再执行天道敕令。")}
          </div>
        )}

        {armedRollback && Boolean(data?.has_divine_checkpoint) && (
          <GodModeRollbackConfirm
            lang={lang}
            currentYear={worldQuery.data?.year ?? null}
            checkpointYear={data?.checkpoint_year ?? null}
            decreeLabel={localizeStorySeedDecree(data?.checkpoint_decree ?? data?.last_op_summary ?? null, lang)}
            busyCmd={busyCmd}
            onCancel={() => setArmedRollback(false)}
            onConfirm={() => void runAction(() => dispatchWindowCommand({ kind: "rollback_divine_checkpoint" }))}
          />
        )}

        {/* Compact Dark-Wood Inputs Strip (only on Op tabs) */}
        {isOpCatalogTab(activeTab) && (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            <UncontrolledTextInput id="god-target-input" inputRef={targetInputRef} className="ttd-input" defaultValue={targetId} placeholder="Target (p1/s1/l1)" debounceMs={60} onRawInput={() => setPendingConfirmKey(null)} onDebouncedChange={(raw) => setTargetId(raw.trim())} onCommit={(v) => setTargetId(v.trim())} />
            <div style={{ display: "flex", gap: 4, minWidth: 0 }}>
              <UncontrolledTextInput id="god-secondary-input" inputRef={secondaryInputRef} className="ttd-input" defaultValue={secondaryId} placeholder="Secondary (p2/i1)" debounceMs={60} onRawInput={() => setPendingConfirmKey(null)} onDebouncedChange={(raw) => setSecondaryId(raw.trim())} onCommit={(v) => setSecondaryId(v.trim())} />
              {canPickSecondary && (
                <button
                  type="button"
                  className="ttd-wood-btn"
                  style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)", flexShrink: 0 }}
                  data-testid="btn-god-pick-secondary"
                  onClick={() => openPickerFor("secondary", selectedOp.secondaryPickerMode ?? "companion")}
                >
                  {uiText(lang, "Pick", "Chọn", "选")}
                </button>
              )}
            </div>
            <UncontrolledTextInput id="god-amount-input" inputRef={amountInputRef} className="ttd-input" defaultValue={amountText} placeholder="Amount" debounceMs={60} onRawInput={() => setPendingConfirmKey(null)} onDebouncedChange={(raw) => setAmountText(raw.trim())} onCommit={(v) => setAmountText(v.trim())} />
            <UncontrolledTextInput id="god-text-input" inputRef={textInputRef} className="ttd-input" defaultValue={extraText} placeholder="Text / Token" debounceMs={60} onRawInput={() => { setPendingConfirmKey(null); setTokenPreset(""); }} onDebouncedChange={(raw) => { setExtraText(raw); setTokenPreset(""); }} onCommit={(v) => { setExtraText(v); setTokenPreset(""); }} />
          </div>
        )}

        {isOpCatalogTab(activeTab) && (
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
          <GodModeSculptTab
            lang={lang}
            targetId={targetId}
            amountText={amountText}
            ops={currentTab.ops}
            selectedOpId={selectedOpId}
            busyCmd={busyCmd}
            sandboxOn={sandboxOn}
            onSelectOp={(op) => {
              setSelectedOpId(op.op);
              setPendingConfirmKey(null);
              setOpFlag(op.flagDefault ?? false);
            }}
            onSetAmount={(val) => {
              setAmountText(val);
              if (amountInputRef.current !== null) amountInputRef.current.value = val;
            }}
            onExecuteOp={executeOp}
            onPickTarget={() => openPickerFor("target", "companion")}
            onPickSecondary={() => openPickerFor("secondary", selectedOp.secondaryPickerMode ?? "companion")}
          />
        )}

        {activeTab === "fate" && (
          <GodModeWeaveTab
            lang={lang}
            ops={currentTab.ops}
            selectedOpId={selectedOpId}
            busyCmd={busyCmd}
            onSelectOp={(op) => {
              setSelectedOpId(op.op);
              setPendingConfirmKey(null);
              setOpFlag(op.flagDefault ?? false);
            }}
          />
        )}

        {(activeTab === "world" || activeTab === "forge") && (
          <GodModeWorldForgeTab
            lang={lang}
            mode={activeTab}
            ops={currentTab.ops}
            selectedOpId={selectedOpId}
            loading={query.loading}
            error={query.error}
            data={data}
            busyCmd={busyCmd}
            sandboxOn={sandboxOn}
            readTargetLive={readTargetLive}
            onSelectOp={(op) => {
              setSelectedOpId(op.op);
              setPendingConfirmKey(null);
              setOpFlag(op.flagDefault ?? false);
            }}
            onRunSeed={(seedId) => {
              const liveTarget = readTargetLive();
              void runAction(() =>
                dispatchWindowCommand({
                  kind: "run_story_seed",
                  seed_id: seedId,
                  target_id: liveTarget.length > 0 ? liveTarget : null,
                }),
              );
            }}
          />
        )}

        {activeTab === "incarnate" && (
          <GodModeIncarnateTab lang={lang} busyCmd={busyCmd} hasEmbodiedPlayer={hasEmbodiedPlayer} onRunAction={runAction} />
        )}

        {activeTab === "ripples" && <GodModeRipplesTab lang={lang} data={data} />}

        {isOpCatalogTab(activeTab) && (
          <div style={{ display: "flex", justifyContent: "flex-end", gap: 6, marginTop: 2 }}>
            {pendingConfirmKey !== null && (
              <button type="button" className="ttd-wood-btn" onClick={() => setPendingConfirmKey(null)}>
                {uiText(lang, "Cancel", "Hủy", "取消")}
              </button>
            )}
            <button
              type="button"
              className={selectedConfirming ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-btn-gold"}
              disabled={busyCmd || !sandboxOn}
              data-testid="btn-god-invoke-decree"
              onClick={() => executeOp(selectedOp)}
            >
              {selectedConfirming
                ? uiText(lang, "Confirm Decree?", "Xác Nhận Sắc Lệnh?", "确认降下敕令？")
                : uiText(lang, "Invoke Decree", "Thi Hành Thiên Lệnh", "降下天道敕令")}
            </button>
          </div>
        )}
      </div>

      {/* Pinned Dark-Wood Rollback & ReplyStrip Footer (GM-03, GM-04) */}
      <footer
        data-testid="god-drawer-footer"
        style={{
          padding: "6px 8px",
          backgroundColor: "var(--ttd-lacquer-header)",
          borderTop: "1px solid var(--ttd-brass-bright)",
          display: "flex",
          flexDirection: "column",
          gap: 5,
          flexShrink: 0,
        }}
      >
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busyCmd || !data?.has_divine_checkpoint}
            data-testid="btn-god-rollback"
            onClick={() => {
              setPendingConfirmKey(null);
              setArmedRollback(true);
            }}
            style={{ flex: 1 }}
          >
            <img src="/assets/icons/ui/badge_clock_step.png" alt="" width={13} height={13} />
            <span>{uiText(lang, "Rollback Last Decree", "Hồi Quy Sắc Lệnh", "回溯上次敕令")}</span>
          </button>
        </div>
        <div
          role={cmdStatus !== null ? (cmdStatus.ok ? "status" : "alert") : undefined}
          data-testid="god-command-status"
          style={{
            fontSize: "var(--ttd-text-xs)",
            color: cmdStatus !== null && !cmdStatus.ok ? "var(--ttd-cinnabar-light)" : "var(--ttd-bone-muted)",
            overflow: "hidden",
            textOverflow: "ellipsis",
            whiteSpace: "nowrap",
          }}
        >
          {cmdStatus !== null
            ? cmdStatus.ok
              ? cmdStatus.message
              : formatUserCommandError(cmdStatus, lang)
            : uiText(lang, "Ready to enact a Thiên Đạo decree.", "Sẵn sàng ban hành sắc lệnh Thiên Đạo.", "天道敕令准备就绪。")}
        </div>
      </footer>
    </aside>
  );
}

export default GodModeDrawer;
