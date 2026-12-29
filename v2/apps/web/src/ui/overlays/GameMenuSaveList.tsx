/**
 * Save-slot card list for `GameMenuOverlay.tsx` (`V20` M-GM-05).
 * Renders v1-aligned recessed parchment `SlotCard` rows with 36x36 realm/observer
 * medallion sockets, season/time icons, semantic mode badges, and inline armed confirmation.
 * Named exports only so `overlay_registry.ts` skips this helper file.
 */

import type { CSSProperties } from "react";
import type { SaveSlotDto } from "@ttd/bridge-types";
import { isAutosaveSlotId, type SaveSlotCardMeta } from "./game_menu_storage.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";
import {
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  formatNum,
  formatSeason,
  uiText,
  type UiLang,
} from "../components/index.js";

/** Dedicated Save & Quit exit autosave slot (never clobbers manual F5 `quicksave`, `T-134`). */
export const EXIT_AUTOSAVE_SLOT_ID = "autosave_exit";

export type { SaveSlotCardMeta };

export type SaveSlotConfirmAction = {
  readonly kind: "overwrite" | "delete" | "load";
  readonly slotId: string;
};

export interface GameMenuSaveListProps {
  readonly mode?: "save" | "load";
  readonly slotList: readonly SaveSlotCardMeta[];
  readonly localIdSet: ReadonlySet<string>;
  readonly memoryKeys: ReadonlySet<string>;
  readonly busy: boolean;
  readonly canSave: boolean;
  readonly hasActiveWorld?: boolean;
  readonly lang: UiLang;
  readonly confirmSlotAction: SaveSlotConfirmAction | null;
  readonly onSetConfirm: (next: SaveSlotConfirmAction | null) => void;
  readonly onSave: (slotId: string) => void;
  readonly onLoad: (slotId: string) => void;
  readonly onExport: (slotId: string) => void;
  readonly onDelete: (slotId: string) => void;
}

const SEASON_ICONS: readonly string[] = [
  "/assets/icons/hud/season_spring.png",
  "/assets/icons/hud/season_summer.png",
  "/assets/icons/hud/season_autumn.png",
  "/assets/icons/hud/season_winter.png",
];

function resolveSeasonIcon(season: number): string {
  const idx = ((Math.trunc(season) % 4) + 4) % 4;
  return SEASON_ICONS[idx] ?? SEASON_ICONS[0]!;
}

const REALM_ICON_URLS: readonly string[] = [
  "/assets/icons/symbols/realm_luyen_khi.png",
  "/assets/icons/symbols/realm_truc_co.png",
  "/assets/icons/symbols/realm_ket_dan.png",
  "/assets/icons/symbols/realm_nguyen_anh.png",
  "/assets/icons/symbols/realm_hoa_than.png",
];

const REALM_LABELS: ReadonlyArray<readonly [string, string, string]> = [
  ["Qi Condensation", "Luyện Khí", "炼气"],
  ["Foundation", "Trúc Cơ", "筑基"],
  ["Golden Core", "Kết Đan", "结丹"],
  ["Nascent Soul", "Nguyên Anh", "元婴"],
  ["Deity Transformation", "Hóa Thần", "化神"],
];

function validTimestamp(ms: number | null | undefined): number {
  return typeof ms === "number" && Number.isFinite(ms) && ms > 0 ? ms : 0;
}

/** Merges host/remote and disk/local slot metadata, preferring authoritative host mode/realm on matching snapshots. */
export function mergeSaveSlotMeta(
  remote: SaveSlotCardMeta | undefined,
  local: SaveSlotCardMeta,
): SaveSlotCardMeta {
  if (remote === undefined) return local;
  const preferRemote = remote.byte_len > 0 && local.byte_len === 0;
  const sameSnapshot =
    remote.year === local.year &&
    remote.season === local.season &&
    (remote.byte_len === local.byte_len || local.byte_len === 0);
  const base = preferRemote ? remote : local;
  const fallback = preferRemote ? local : remote;
  const authModeSrc = sameSnapshot ? remote : base;
  const authModeFallback = sameSnapshot ? local : fallback;
  const updatedMs = Math.max(validTimestamp(local.updated_at_ms), validTimestamp(remote.updated_at_ms));
  const charName =
    (typeof base.character_name === "string" && base.character_name.trim().length > 0
      ? base.character_name.trim()
      : null) ??
    (typeof fallback.character_name === "string" && fallback.character_name.trim().length > 0
      ? fallback.character_name.trim()
      : null);
  const realmName =
    (typeof base.realm_name === "string" && base.realm_name.trim().length > 0
      ? base.realm_name.trim()
      : null) ??
    (typeof fallback.realm_name === "string" && fallback.realm_name.trim().length > 0
      ? fallback.realm_name.trim()
      : null);
  return {
    ...base,
    playthrough_mode: authModeSrc.playthrough_mode ?? authModeFallback.playthrough_mode ?? null,
    sandbox_mode: authModeSrc.sandbox_mode ?? authModeFallback.sandbox_mode ?? null,
    realm_index: authModeSrc.realm_index ?? authModeFallback.realm_index ?? null,
    stage: authModeSrc.stage ?? authModeFallback.stage ?? null,
    ...(charName !== null ? { character_name: charName } : {}),
    ...(realmName !== null ? { realm_name: realmName } : {}),
    ...(updatedMs > 0 ? { updated_at_ms: updatedMs } : {}),
  };
}

/** Sorts save slots chronologically newest-first (`updated_at_ms`, then `year`/`season`, then `slot_id`). */
export function sortSaveSlotsNewestFirst(slots: readonly SaveSlotCardMeta[]): SaveSlotCardMeta[] {
  return [...slots].sort((a, b) => {
    const timeDiff = validTimestamp(b.updated_at_ms) - validTimestamp(a.updated_at_ms);
    if (timeDiff !== 0) return timeDiff;
    if (b.year !== a.year) return b.year - a.year;
    if (b.season !== a.season) return b.season - a.season;
    return a.slot_id.localeCompare(b.slot_id, undefined, { numeric: true });
  });
}

/** Formats a save timestamp (`updated_at_ms`) concisely as `YYYY-MM-DD HH:mm`, or `null` when absent. */
export function formatSlotTimestamp(updatedAtMs: number | null | undefined): string | null {
  const ts = validTimestamp(updatedAtMs);
  if (ts <= 0) return null;
  const d = new Date(ts);
  if (Number.isNaN(d.getTime())) return null;
  const pad = (n: number): string => String(n).padStart(2, "0");
  return `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())} ${pad(d.getHours())}:${pad(d.getMinutes())}`;
}

/** Formats localized realm + stage metadata for an embodied save slot card. */
export function formatSlotRealmLabel(slot: SaveSlotCardMeta, lang: UiLang): string | null {
  if (inferSlotMode(slot) === "observer") return null;
  const explicitName = typeof slot.realm_name === "string" && slot.realm_name.trim().length > 0 ? slot.realm_name.trim() : null;
  const hasRealmIdx = typeof slot.realm_index === "number" && Number.isFinite(slot.realm_index);
  const hasStage = typeof slot.stage === "number" && Number.isFinite(slot.stage);
  if (explicitName === null && !hasRealmIdx) return null;
  const idx = hasRealmIdx ? Math.max(0, Math.min(REALM_LABELS.length - 1, Math.trunc(slot.realm_index!))) : 0;
  const tuple = REALM_LABELS[idx] ?? REALM_LABELS[0]!;
  const realmText = explicitName ?? uiText(lang, tuple[0], tuple[1], tuple[2]);
  if (!hasStage) return realmText;
  const stageNum = Math.max(1, Math.trunc(slot.stage!) + 1);
  return `${realmText} · ${uiText(lang, `S${stageNum}`, `T${stageNum}`, `${stageNum}层`)}`;
}

function inferSlotMode(slot: SaveSlotDto): "observer" | "sandbox" | "one_life" | "continue" {
  if (slot.sandbox_mode === true || slot.playthrough_mode === "sandbox") return "sandbox";
  if (slot.playthrough_mode === "observer") return "observer";
  if (slot.playthrough_mode === "one_life") return "one_life";
  if (slot.playthrough_mode === "continue") return "continue";
  const hay = `${slot.slot_id} ${slot.label}`.toLowerCase();
  if (hay.includes("observer") || hay.includes("quan sat")) return "observer";
  if (hay.includes("sandbox")) return "sandbox";
  if (hay.includes("one_life") || hay.includes("ironman") || hay.includes("nhat sinh")) return "one_life";
  return "continue";
}

function modeBadgeStyle(mode: "observer" | "sandbox" | "one_life" | "continue"): CSSProperties {
  const bg =
    mode === "observer"
      ? "var(--ttd-qi-pill-bg)"
      : mode === "one_life"
        ? "var(--ttd-crimson-lacquer)"
        : mode === "sandbox"
          ? "var(--ttd-rarity-3)"
          : "var(--ttd-ink-gilt)";
  return {
    display: "inline-flex",
    alignItems: "center",
    padding: "1px 6px",
    borderRadius: 2,
    border: "1px solid var(--ttd-brass-bright)",
    backgroundColor: bg,
    color: "var(--ttd-gold-text)",
    fontSize: "var(--ttd-text-xs)",
    fontWeight: 700,
    lineHeight: 1.3,
    whiteSpace: "nowrap",
  };
}

function modeLabel(mode: "observer" | "sandbox" | "one_life" | "continue", lang: UiLang): string {
  if (mode === "observer") return uiText(lang, "Observer", "Quan Sát", "观想");
  if (mode === "sandbox") return uiText(lang, "Sandbox", "Sandbox", "沙盒");
  if (mode === "one_life") return uiText(lang, "One Life", "Nhất Sinh", "一世");
  return uiText(lang, "Continue", "Kế Thừa", "传承");
}

const SLOT_CARD_STYLE: CSSProperties = {
  display: "flex",
  flexWrap: "wrap",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 8,
  padding: "7px 9px",
  border: "1px solid var(--ttd-parchment-border)",
  borderRadius: 2,
  backgroundColor: "var(--ttd-parchment-base)",
  fontSize: "var(--ttd-text-compact)",
};

const META_ITEM_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 3,
};

/** Renders recessed parchment save slot cards with realm/observer crests and inline armed confirmations. */
export function GameMenuSaveList({
  mode = "save",
  slotList,
  localIdSet,
  memoryKeys,
  busy,
  canSave,
  hasActiveWorld = false,
  lang,
  confirmSlotAction,
  onSetConfirm,
  onSave,
  onLoad,
  onExport,
  onDelete,
}: GameMenuSaveListProps) {
  if (slotList.length === 0) {
    return (
      <div style={NOTICE_STYLE} data-testid="save-slots-empty">
        {uiText(
          lang,
          "No save slots recorded yet. Save your current chronicle or import a .ttd2 / JSON file.",
          "Chưa có bản lưu nào. Hãy lưu hành trình hiện tại hoặc nhập tệp .ttd2 / JSON.",
          "暂无存档记录。请保存当前历程或导入 .ttd2 / JSON 文件。",
        )}
      </div>
    );
  }

  return (
    <div style={LIST_STACK_STYLE} data-testid="save-slots-list" data-save-list-mode={mode}>
      {slotList.map((slot) => {
        const hasLocalBytes = localIdSet.has(slot.slot_id) || memoryKeys.has(slot.slot_id);
        const isAutosave = slot.is_autosave || isAutosaveSlotId(slot.slot_id);
        const isExitAutosave = slot.slot_id === EXIT_AUTOSAVE_SLOT_ID;
        const isCheckpoint = /checkpoint|divine/i.test(`${slot.slot_id} ${slot.label}`);
        const slotMode = inferSlotMode(slot);
        const realmIdx = typeof slot.realm_index === "number" ? Math.max(0, Math.min(REALM_ICON_URLS.length - 1, Math.trunc(slot.realm_index))) : 0;
        const realmLabel = formatSlotRealmLabel(slot, lang);
        const charName = typeof slot.character_name === "string" && slot.character_name.trim().length > 0 ? slot.character_name.trim() : null;
        const updatedLabel = formatSlotTimestamp(slot.updated_at_ms);
        const emblemSrc =
          slotMode === "observer"
            ? "/assets/icons/ui/badge_observer_eye.png"
            : (REALM_ICON_URLS[realmIdx] ?? REALM_ICON_URLS[0]!);
        const armedOverwrite =
          confirmSlotAction?.kind === "overwrite" && confirmSlotAction.slotId === slot.slot_id;
        const armedLoad =
          confirmSlotAction?.kind === "load" && confirmSlotAction.slotId === slot.slot_id;
        const armedDelete =
          confirmSlotAction?.kind === "delete" && confirmSlotAction.slotId === slot.slot_id;

        return (
          <div key={slot.slot_id} data-testid={`save-slot-${slot.slot_id}`} style={SLOT_CARD_STYLE}>
            <div style={{ display: "flex", alignItems: "center", gap: 9, minWidth: 200, flex: 1 }}>
              <span className="ttd-kit-crest-socket" style={{ width: 36, height: 36, flexShrink: 0 }}>
                <img src={emblemSrc} alt="" width={22} height={22} style={{ objectFit: "contain" }} />
              </span>
              <div style={{ minWidth: 0, flex: 1, display: "flex", flexDirection: "column", gap: 3 }}>
                <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                  <strong style={{ color: "var(--ttd-ink-dark)", fontSize: "var(--ttd-text-small)" }}>
                    {slot.label}
                  </strong>
                  <span style={modeBadgeStyle(slotMode)}>{modeLabel(slotMode, lang)}</span>
                  {isAutosave && (
                    <span style={modeBadgeStyle("continue")}>
                      {isExitAutosave
                        ? uiText(lang, "Exit Auto", "Lưu Thoát", "退出自动")
                        : uiText(lang, "Auto", "Tự động", "自动")}
                    </span>
                  )}
                  {isCheckpoint && (
                    <span style={modeBadgeStyle("sandbox")}>
                      {uiText(lang, "Divine Checkpoint", "Mốc Thiên Ý", "天意节点")}
                    </span>
                  )}
                </div>
                <div
                  style={{
                    display: "flex",
                    flexWrap: "wrap",
                    alignItems: "center",
                    gap: 8,
                    fontSize: "var(--ttd-text-xs)",
                    color: "var(--ttd-ink-muted)",
                  }}
                >
                  {charName !== null && (
                    <span data-testid={`save-slot-char-${slot.slot_id}`} style={{ color: "var(--ttd-ink-dark)", fontWeight: 600 }}>
                      {charName}
                    </span>
                  )}
                  {realmLabel !== null && (
                    <span data-testid={`save-slot-realm-${slot.slot_id}`}>{realmLabel}</span>
                  )}
                  <span style={META_ITEM_STYLE}>
                    <img src={resolveSeasonIcon(slot.season)} alt="" width={13} height={13} />
                    <span>Y{slot.year} {formatSeason(slot.season, lang)}</span>
                  </span>
                  {updatedLabel !== null && (
                    <span style={META_ITEM_STYLE} data-testid={`save-slot-time-${slot.slot_id}`}>
                      <img src="/assets/icons/symbols/sym_time.png" alt="" width={12} height={12} />
                      <span>{updatedLabel}</span>
                    </span>
                  )}
                  <span>{slot.slot_id}</span>
                  <span>
                    {uiText(lang, "Seed", "Hạt giống", "种子")} {slot.seed}
                  </span>
                  {slot.byte_len > 0 && <span>{formatNum(slot.byte_len, 0, lang)} B</span>}
                  {!hasLocalBytes && (
                    <span style={{ color: "var(--ttd-delta-neg)" }}>
                      {uiText(lang, "Local bytes missing", "Thiếu dữ liệu cục bộ", "缺少本地数据")}
                    </span>
                  )}
                </div>
              </div>
            </div>

            <div style={FILTER_ROW_STYLE}>
              {mode === "save" && (
                <span
                  {...createTooltipTriggerProps<HTMLSpanElement>({
                    entityKey: `ui:save_slot:overwrite:${slot.slot_id}`,
                    inlineFallback: isAutosave
                      ? buildInlineTooltip(
                          `ui:save_slot:overwrite:${slot.slot_id}`,
                          uiText(lang, "Autosave Slot", "Ô Lưu Tự Động", "自动存档槽"),
                          uiText(
                            lang,
                            "Autosave slots are managed automatically and cannot be manually overwritten.",
                            "Ô lưu tự động do hệ thống quản lý, không thể ghi đè thủ công.",
                            "自动存档槽由系统管理，不可手动覆盖。",
                          ),
                        )
                      : undefined,
                    disabled: !isAutosave,
                    placement: "bottom-left",
                  })}
                >
                  <button
                    type="button"
                    className={armedOverwrite ? "ttd-btn ttd-btn-compact ttd-btn-commit" : "ttd-btn-gold"}
                    disabled={busy || !canSave || isAutosave}
                    data-testid={`btn-save-overwrite-${slot.slot_id}`}
                    onClick={() => {
                      if (isAutosave) return;
                      if (!armedOverwrite) {
                        onSetConfirm({ kind: "overwrite", slotId: slot.slot_id });
                        return;
                      }
                      onSave(slot.slot_id);
                    }}
                  >
                    {armedOverwrite
                      ? uiText(lang, "Confirm Overwrite?", "Xác nhận ghi đè?", "确认覆盖？")
                      : uiText(lang, "Overwrite", "Ghi đè", "覆盖")}
                  </button>
                </span>
              )}
              <button
                type="button"
                className={
                  armedLoad
                    ? "ttd-btn ttd-btn-compact ttd-btn-commit"
                    : mode === "load"
                      ? "ttd-btn-gold"
                      : "ttd-btn ttd-btn-compact"
                }
                disabled={busy || !hasLocalBytes}
                data-testid={`btn-load-slot-${slot.slot_id}`}
                onClick={() => {
                  if (hasActiveWorld && !armedLoad) {
                    onSetConfirm({ kind: "load", slotId: slot.slot_id });
                    return;
                  }
                  onLoad(slot.slot_id);
                }}
              >
                {armedLoad
                  ? uiText(lang, "Confirm Load?", "Xác nhận tải?", "确认读取？")
                  : uiText(lang, "Load", "Tải", "读取")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={busy || !hasLocalBytes}
                onClick={() => onExport(slot.slot_id)}
              >
                {uiText(lang, "Export", "Xuất", "导出")}
              </button>
              <span
                {...createTooltipTriggerProps<HTMLSpanElement>({
                  entityKey: `ui:save_slot:delete:${slot.slot_id}`,
                  inlineFallback: isAutosave
                    ? buildInlineTooltip(
                        `ui:save_slot:delete:${slot.slot_id}`,
                        uiText(lang, "Autosave Slot", "Ô Lưu Tự Động", "自动存档槽"),
                        uiText(
                          lang,
                          "Autosave slots are managed automatically and cannot be manually deleted.",
                          "Ô lưu tự động do hệ thống quản lý, không thể xóa thủ công.",
                          "自动存档槽由系统管理，不可手动删除。",
                        ),
                      )
                    : undefined,
                  disabled: !isAutosave,
                  placement: "bottom-left",
                })}
              >
                <button
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${armedDelete ? "ttd-btn-commit" : ""}`}
                  disabled={busy || isAutosave}
                  data-testid={`btn-delete-slot-${slot.slot_id}`}
                  onClick={() => {
                    if (isAutosave) return;
                    if (!armedDelete) {
                      onSetConfirm({ kind: "delete", slotId: slot.slot_id });
                      return;
                    }
                    onDelete(slot.slot_id);
                  }}
                >
                  {armedDelete
                    ? uiText(lang, "Confirm Delete?", "Xác nhận xóa?", "确认删除？")
                    : uiText(lang, "Delete", "Xóa", "删除")}
                </button>
              </span>
              {(armedOverwrite || armedLoad || armedDelete) && (
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact"
                  disabled={busy}
                  data-testid={`btn-cancel-slot-${slot.slot_id}`}
                  onClick={() => onSetConfirm(null)}
                >
                  {uiText(lang, "Cancel", "Hủy", "取消")}
                </button>
              )}
            </div>
          </div>
        );
      })}
    </div>
  );
}
