/**
 * Extracted `GodModeDrawer` chrome helpers (checkpoint selector, reply strip,
 * map-pick banner) keeping `GodModeDrawer.tsx` <= 520 LOC.
 *
 * Named exports only so `overlay_registry.ts` skips this module.
 */

import { useEffect, type CSSProperties, type MutableRefObject } from "react";
import type { FrontendBlock } from "@ttd/bridge-types";
import {
  dispatchWindowCommand,
  formatUserCommandError,
  navigateToWindow,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../components/index.js";
import { GOD_DRAWER_TABS, type GodDrawerTabId } from "./god_mode_catalog.js";
import {
  GOD_MAP_PICK_RESULT_EVENT,
  computeCheckpointCooldownSec,
  recordGodIntervention,
  setGodMapPickMode,
  type GodCheckpointSlot,
  type GodMapPickRequest,
  type GodMapPickResult,
} from "./god_mode_state_store.js";

export const GOD_DOCKED_DRAWER_STYLE: CSSProperties = {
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

/** Side-effect lifecycle for `GodModeDrawer`: frontend flag sync, cooldown tick, and map-pick result listener. */
export function useGodModeDrawerEffects(opts: {
  readonly worldFrontendRef: MutableRefObject<FrontendBlock | null>;
  readonly checkpoints: readonly GodCheckpointSlot[];
  readonly targetInputRef: MutableRefObject<HTMLInputElement | null>;
  readonly secondaryInputRef: MutableRefObject<HTMLInputElement | null>;
  readonly onSetTargetId: (id: string) => void;
  readonly onSetSecondaryId: (id: string) => void;
  readonly onClearConfirm: () => void;
  readonly onSetCooldownSec: (sec: number) => void;
}): void {
  const {
    worldFrontendRef, checkpoints, targetInputRef, secondaryInputRef,
    onSetTargetId, onSetSecondaryId, onClearConfirm, onSetCooldownSec,
  } = opts;

  useEffect(() => {
    const fe = worldFrontendRef.current;
    if (fe !== null && !fe.observer_drawer_open) {
      void dispatchWindowCommand({ kind: "update_frontend", frontend: { ...fe, observer_drawer_open: true } });
    }
    return () => {
      setGodMapPickMode(null);
      const latest = worldFrontendRef.current;
      if (latest !== null && latest.observer_drawer_open) {
        void dispatchWindowCommand({ kind: "update_frontend", frontend: { ...latest, observer_drawer_open: false } });
      }
    };
  }, [worldFrontendRef]);

  useEffect(() => {
    onSetCooldownSec(computeCheckpointCooldownSec());
    if (typeof window === "undefined") return undefined;
    const id = window.setInterval(() => onSetCooldownSec(computeCheckpointCooldownSec()), 1000);
    return () => window.clearInterval(id);
  }, [checkpoints, onSetCooldownSec]);

  useEffect(() => {
    if (typeof window === "undefined") return undefined;
    const onPickResult = (ev: Event): void => {
      const detail = (ev as CustomEvent<GodMapPickResult | undefined>).detail;
      const picked = detail?.entityId.trim() ?? "";
      if (picked.length === 0) return;
      const req = detail?.req ?? null;
      if (req?.field === "secondary") {
        onSetSecondaryId(picked);
        if (secondaryInputRef.current !== null) secondaryInputRef.current.value = picked;
      } else if (req === null || req.field === "target") {
        onSetTargetId(picked);
        if (targetInputRef.current !== null) targetInputRef.current.value = picked;
      }
      onClearConfirm();
    };
    window.addEventListener(GOD_MAP_PICK_RESULT_EVENT, onPickResult);
    return () => window.removeEventListener(GOD_MAP_PICK_RESULT_EVENT, onPickResult);
  }, [onClearConfirm, onSetSecondaryId, onSetTargetId, secondaryInputRef, targetInputRef]);
}

/** Resolves the currently open Character sheet person ID from the live DOM or active player fallback. */
export function resolveOpenSheetPersonId(fallbackPlayerId: string | null | undefined): string | null {
  if (typeof document === "undefined") return null;
  const sheetEl = document.querySelector<HTMLElement>(
    '[data-testid="window-character"][data-person-id], [data-testid="window-host-drawer"][data-window-subject]',
  );
  const pid = (
    sheetEl?.getAttribute("data-person-id") ??
    sheetEl?.getAttribute("data-window-subject") ??
    fallbackPlayerId ??
    ""
  ).trim();
  return /^p\d+$/i.test(pid) ? pid : null;
}

/** Routes a Reply Strip `View` click to the matching entity window or Places overlay. */
export function routeGodAffectedEntity(
  entityId: string | null,
  openOverlay: (id: string, subject?: string) => void,
): void {
  if (!entityId) return;
  if (/^s\d+$/i.test(entityId)) navigateToWindow("sect", entityId);
  else if (/^l\d+$/i.test(entityId)) openOverlay("places_panel", entityId);
  else if (/^v\d+$/i.test(entityId)) navigateToWindow("provinces", entityId);
  else navigateToWindow("character", entityId);
}

/** Logs a successful decree into the session intervention store and returns the affected entity ID. */
export function logGodActionResult(
  res: WindowCommandResult,
  year: number,
  season: number,
  logMeta: {
    readonly op: string;
    readonly category: "sculpt" | "weave" | "world" | "forge" | "seeds";
    readonly opLabel: string;
    readonly targetId?: string | null;
    readonly secondaryId?: string | null;
    readonly icon?: string;
  },
): string | null {
  const tgt = logMeta.targetId?.trim() || undefined;
  const sec = logMeta.secondaryId?.trim() || undefined;
  const placeId = [tgt, sec].find((x) => x !== undefined && /^l\d+$/i.test(x));
  const sectId = [tgt, sec].find((x) => x !== undefined && /^s\d+$/i.test(x));
  recordGodIntervention({
    year,
    season,
    op: logMeta.op,
    category: logMeta.category,
    opLabel: logMeta.opLabel,
    summary: res.message || logMeta.opLabel,
    ...(tgt !== undefined ? { targetId: tgt } : {}),
    ...(sec !== undefined ? { secondaryId: sec } : {}),
    ...(placeId !== undefined ? { placeId } : {}),
    ...(sectId !== undefined ? { sectId } : {}),
    icon: logMeta.icon ?? "/assets/icons/ui/medallion_divine_decree.png",
  });
  return tgt ?? sec ?? null;
}

export function GodModeTabsBar({
  lang,
  activeTab,
  onSelectTab,
}: {
  readonly lang: UiLang;
  readonly activeTab: GodDrawerTabId;
  readonly onSelectTab: (tab: GodDrawerTabId) => void;
}) {
  return (
    <div className="ttd-tab-bar" style={{ padding: "6px 8px 4px", flexShrink: 0 }}>
      {GOD_DRAWER_TABS.map((t) => (
        <button
          key={t.id}
          type="button"
          aria-pressed={activeTab === t.id}
          className={`ttd-v1-tab ${activeTab === t.id ? "ttd-v1-tab-active" : ""}`}
          data-testid={`god-tab-${t.id}`}
          style={{ minHeight: 24, padding: "2px 6px", fontSize: "var(--ttd-text-xs)" }}
          onClick={() => onSelectTab(t.id)}
        >
          <img src={t.icon} alt="" width={12} height={12} />
          <span>{uiText(lang, t.en, t.vi, t.zh)}</span>
        </button>
      ))}
    </div>
  );
}

export function GodModeMapPickBanner({
  lang,
  activeMapPick,
}: {
  readonly lang: UiLang;
  readonly activeMapPick: GodMapPickRequest | null;
}) {
  if (activeMapPick === null) return null;
  return (
    <div
      data-testid="god-map-pick-banner"
      style={{
        padding: "5px 8px",
        backgroundColor: "var(--ttd-tab-active-bg)",
        borderBottom: "1px solid var(--ttd-brass-bright)",
        color: "var(--ttd-tab-active-fg)",
        fontSize: "var(--ttd-text-xs)",
        fontWeight: 700,
        display: "flex",
        justifyContent: "space-between",
        alignItems: "center",
        gap: 6,
        flexShrink: 0,
      }}
    >
      <span>
        {uiText(
          lang,
          `Pick on Map active (${activeMapPick.mode}) — click map entity`,
          `Đang chọn trên bản đồ (${activeMapPick.mode}) — nhấp vào bản đồ`,
          `地图点选模式（${activeMapPick.mode}）— 点击地图目标`,
        )}
      </span>
    </div>
  );
}

/** Formats a checkpoint slot label matching `#slot · Y{year} · {decree_label} · {living_count} living`. */
export function formatCheckpointSlotOptionLabel(slot: GodCheckpointSlot, lang: UiLang): string {
  const yr = slot.year !== null ? `Y${slot.year}` : "Y?";
  const decree = (slot.decree ?? "").trim() || uiText(lang, "Manual", "Thủ công", "手动");
  if (typeof slot.livingCount === "number" && Number.isFinite(slot.livingCount)) {
    const livingText = uiText(
      lang,
      `${slot.livingCount} living`,
      `${slot.livingCount} sống`,
      `${slot.livingCount} 在世`,
    );
    return `#${slot.slotIndex} · ${yr} · ${decree} · ${livingText}`;
  }
  return `#${slot.slotIndex} · ${yr} · ${decree}`;
}

export function GodModeReplyFooterStrip({
  lang,
  checkpoints,
  selectedCpSlot,
  cooldownSec,
  cooldownSeasons = null,
  hasCheckpoint,
  sandboxOn = true,
  activeMapPick,
  busyCmd,
  cmdStatus,
  lastAffectedEntity,
  onSelectCpSlot,
  onSaveCheckpoint,
  onDeleteCheckpoint,
  onArmRollback,
  onCancelMapPick,
  onViewEntity,
}: {
  readonly lang: UiLang;
  readonly checkpoints: readonly GodCheckpointSlot[];
  readonly selectedCpSlot: 1 | 2 | 3 | null;
  readonly cooldownSec: number;
  readonly cooldownSeasons?: number | null;
  readonly hasCheckpoint: boolean;
  readonly sandboxOn?: boolean;
  readonly activeMapPick: GodMapPickRequest | null;
  readonly busyCmd: boolean;
  readonly cmdStatus: WindowCommandResult | null;
  readonly lastAffectedEntity: string | null;
  readonly onSelectCpSlot: (slot: 1 | 2 | 3) => void;
  readonly onSaveCheckpoint?: () => void;
  readonly onDeleteCheckpoint?: () => void;
  readonly onArmRollback: () => void;
  readonly onCancelMapPick: () => void;
  readonly onViewEntity: () => void;
}) {
  const hasServerCooldown = typeof cooldownSeasons === "number" && cooldownSeasons > 0;
  const activeSlot = checkpoints.find((c) => c.slotIndex === selectedCpSlot) ?? checkpoints[0] ?? null;
  const canRollback = !busyCmd && (hasCheckpoint || activeSlot !== null);
  // Manual checkpoint saves pass `force = true` on the server; cooldown applies only to automatic decree checkpoints.
  const canSave = !busyCmd && sandboxOn && onSaveCheckpoint !== undefined;
  const canDelete = !busyCmd && sandboxOn && activeSlot !== null && onDeleteCheckpoint !== undefined;

  return (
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
      <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
        <select
          aria-label={uiText(lang, "Divine checkpoint slot", "Ô điểm lưu Thiên Đạo", "天道检查点槽位")}
          data-testid="god-checkpoint-slot-select"
          value={activeSlot !== null ? activeSlot.slotIndex : ""}
          disabled={checkpoints.length === 0}
          onChange={(ev) => {
            const parsed = Number(ev.target.value);
            if (parsed === 1 || parsed === 2 || parsed === 3) onSelectCpSlot(parsed);
          }}
          style={{
            flex: 1,
            minWidth: 0,
            height: 26,
            padding: "0 4px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-line)",
            backgroundColor: "var(--ttd-lacquer-deep)",
            color: "var(--ttd-gold-text)",
            fontSize: "var(--ttd-text-xs)",
          }}
        >
          {checkpoints.length > 0 ? (
            checkpoints.map((slot) => (
              <option key={slot.checkpointId ?? `slot-${slot.slotIndex}`} value={slot.slotIndex}>
                {formatCheckpointSlotOptionLabel(slot, lang)}
              </option>
            ))
          ) : (
            <option value="">{uiText(lang, "No saved slots", "Chưa có điểm lưu", "暂无检查点")}</option>
          )}
        </select>
        {onSaveCheckpoint !== undefined && (
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={!canSave}
            data-testid="btn-god-save-checkpoint"
            onClick={onSaveCheckpoint}
            style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)", flexShrink: 0 }}
            title={uiText(lang, "Save Checkpoint", "Lưu điểm hồi quy", "保存检查点")}
          >
            {uiText(lang, "Save", "Lưu", "保存")}
          </button>
        )}
        {onDeleteCheckpoint !== undefined && (
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={!canDelete}
            data-testid="btn-god-delete-checkpoint"
            onClick={onDeleteCheckpoint}
            style={{ padding: "2px 6px", fontSize: "var(--ttd-text-xs)", flexShrink: 0 }}
            title={uiText(lang, "Delete selected checkpoint slot", "Xóa điểm lưu đang chọn", "删除当前检查点槽位")}
          >
            {uiText(lang, "Del", "Xóa", "删")}
          </button>
        )}
      </div>

      <div style={{ display: "flex", alignItems: "center", gap: 5 }}>
        <button
          type="button"
          className="ttd-wood-btn"
          disabled={!canRollback}
          data-testid="btn-god-rollback"
          onClick={onArmRollback}
          style={{ flex: 1 }}
        >
          <img src="/assets/icons/ui/badge_clock_step.png" alt="" width={13} height={13} />
          <span>{uiText(lang, "Rollback Last Decree", "Hồi Quy Sắc Lệnh", "回溯上次敕令")}</span>
        </button>
        {activeMapPick !== null && (
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-commit" data-testid="btn-god-cancel-map-pick" onClick={onCancelMapPick}>
            {uiText(lang, "Cancel", "Hủy", "取消")}
          </button>
        )}
      </div>

      {hasServerCooldown ? (
        <div data-testid="god-checkpoint-cooldown" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)", fontVariantNumeric: "tabular-nums" }}>
          {uiText(
            lang,
            `Auto-checkpoint cooldown: ${cooldownSeasons} season${cooldownSeasons === 1 ? "" : "s"}`,
            `Hồi điểm lưu tự động: ${cooldownSeasons} mùa`,
            `自动检查点冷却：${cooldownSeasons} 季`,
          )}
        </div>
      ) : cooldownSec > 0 ? (
        <div data-testid="god-checkpoint-cooldown" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-gold-tab)", fontVariantNumeric: "tabular-nums" }}>
          {uiText(lang, `Auto-checkpoint cooldown: ${cooldownSec}s`, `Hồi điểm lưu tự động: ${cooldownSec}s`, `自动检查点冷却：${cooldownSec} 秒`)}
        </div>
      ) : (
        <div data-testid="god-checkpoint-ready" style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-jade)", fontVariantNumeric: "tabular-nums" }}>
          {uiText(lang, "Checkpoint ready", "Điểm lưu sẵn sàng", "检查点就绪")}
        </div>
      )}

      <div style={{ display: "flex", alignItems: "flex-start", justifyContent: "space-between", gap: 6 }}>
        <div
          role={cmdStatus !== null ? (cmdStatus.ok ? "status" : "alert") : undefined}
          data-testid="god-command-status"
          style={{
            flex: 1,
            fontSize: "var(--ttd-text-xs)",
            color: cmdStatus !== null && !cmdStatus.ok ? "var(--ttd-cinnabar-light)" : "var(--ttd-bone-muted)",
            whiteSpace: "normal",
            wordBreak: "break-word",
            lineHeight: 1.3,
          }}
        >
          {cmdStatus !== null
            ? cmdStatus.ok
              ? cmdStatus.message
              : formatUserCommandError(cmdStatus, lang)
            : uiText(lang, "Ready to enact a Thiên Đạo decree.", "Sẵn sàng ban hành sắc lệnh Thiên Đạo.", "天道敕令准备就绪。")}
        </div>
        {lastAffectedEntity !== null && (
          <button type="button" className="ttd-wood-btn" style={{ padding: "1px 6px", fontSize: "var(--ttd-text-xs)", flexShrink: 0 }} data-testid="btn-god-reply-view" onClick={onViewEntity}>
            {uiText(lang, "View", "Xem", "查看")}
          </button>
        )}
      </div>
    </footer>
  );
}
