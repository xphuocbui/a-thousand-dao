/**
 * Save-slot card list for `GameMenuOverlay.tsx` (`V20` M-GM-05).
 * Renders v1-aligned recessed parchment `SlotCard` rows with 36x36 realm/observer
 * medallion sockets, season/time icons, semantic mode badges, and inline armed confirmation.
 * Named exports only so `overlay_registry.ts` skips this helper file.
 */

import type { CSSProperties } from "react";
import type { SaveSlotDto } from "@ttd/bridge-types";
import { isAutosaveSlotId } from "./game_menu_storage.js";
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

export type SaveSlotConfirmAction = {
  readonly kind: "overwrite" | "delete" | "load";
  readonly slotId: string;
};

export interface GameMenuSaveListProps {
  readonly mode?: "save" | "load";
  readonly slotList: readonly SaveSlotDto[];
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
        const isCheckpoint = /checkpoint|divine/i.test(`${slot.slot_id} ${slot.label}`);
        const slotMode = inferSlotMode(slot);
        const realmIdx = typeof slot.realm_index === "number" ? Math.max(0, Math.min(REALM_ICON_URLS.length - 1, Math.trunc(slot.realm_index))) : 0;
        const realmStageTag = typeof slot.realm_index === "number" && typeof slot.stage === "number" ? `R${slot.realm_index + 1}·S${slot.stage + 1}` : null;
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
                      {uiText(lang, "Auto", "Tự động", "自动")}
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
                  <span style={META_ITEM_STYLE}>
                    <img src={resolveSeasonIcon(slot.season)} alt="" width={13} height={13} />
                    <span>Y{slot.year} {formatSeason(slot.season, lang)}</span>
                  </span>
                  {realmStageTag !== null && slotMode !== "observer" && <span>{realmStageTag}</span>}
                  <span style={META_ITEM_STYLE}>
                    <img src="/assets/icons/symbols/sym_time.png" alt="" width={12} height={12} />
                    <span>{slot.slot_id}</span>
                  </span>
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
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${armedDelete ? "ttd-btn-commit" : ""}`}
                disabled={busy}
                data-testid={`btn-delete-slot-${slot.slot_id}`}
                onClick={() => {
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
