/**
 * Extracted save-slot list view for `GameMenuOverlay.tsx` so `GameMenuOverlay.tsx`
 * stays comfortably under 600 LOC (RC508-P2-12).
 * Named exports only so `overlay_registry.ts` skips this helper file.
 */

import type { SaveSlotDto } from "@ttd/bridge-types";
import { isAutosaveSlotId } from "./game_menu_storage.js";
import {
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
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

export function GameMenuSaveList({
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
    <div style={LIST_STACK_STYLE} data-testid="save-slots-list">
      {slotList.map((slot) => {
        const hasLocalBytes = localIdSet.has(slot.slot_id) || memoryKeys.has(slot.slot_id);
        const isAutosave = slot.is_autosave || isAutosaveSlotId(slot.slot_id);
        const armedOverwrite =
          confirmSlotAction?.kind === "overwrite" && confirmSlotAction.slotId === slot.slot_id;
        const armedLoad =
          confirmSlotAction?.kind === "load" && confirmSlotAction.slotId === slot.slot_id;
        const armedDelete =
          confirmSlotAction?.kind === "delete" && confirmSlotAction.slotId === slot.slot_id;
        return (
          <div
            key={slot.slot_id}
            data-testid={`save-slot-${slot.slot_id}`}
            style={{
              display: "flex",
              flexWrap: "wrap",
              alignItems: "center",
              justifyContent: "space-between",
              gap: 8,
              padding: "6px 8px",
              border: "1px solid var(--ttd-parchment-border)",
              borderRadius: 3,
              backgroundColor: "var(--ttd-parchment-light)",
              fontSize: "var(--ttd-text-compact)",
            }}
          >
            <div style={{ minWidth: 160, flex: 1 }}>
              <strong style={{ color: "var(--ttd-ink-dark)" }}>{slot.label}</strong>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {slot.slot_id} · Y{slot.year} {formatSeason(slot.season, lang)} · {uiText(lang, "Seed", "Hạt giống", "种子")} {slot.seed}
                {slot.byte_len > 0 ? ` · ${formatNum(slot.byte_len, 0, lang)} B` : ""}
                {!hasLocalBytes && ` · ${uiText(lang, "Local bytes missing (server-only slot)", "Thiếu dữ liệu cục bộ", "缺少本地存档数据（仅服务端记录）")}`}
              </div>
            </div>
            <div style={FILTER_ROW_STYLE}>
              {isAutosave && <span style={PILL_BADGE_STYLE}>{uiText(lang, "Auto", "Tự động", "自动")}</span>}
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${armedOverwrite ? "ttd-btn-commit" : ""}`}
                disabled={busy || !canSave || isAutosave}
                title={
                  isAutosave
                    ? uiText(
                        lang,
                        "Autosave slots are managed automatically and cannot be manually overwritten.",
                        "Ô lưu tự động do hệ thống quản lý, không thể ghi đè thủ công.",
                        "自动存档槽由系统管理，不可手动覆盖。",
                      )
                    : undefined
                }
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
                  : uiText(lang, "Save", "Lưu", "保存")}
              </button>
              <button
                type="button"
                className={`ttd-btn ttd-btn-compact ${armedLoad ? "ttd-btn-commit" : ""}`}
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
