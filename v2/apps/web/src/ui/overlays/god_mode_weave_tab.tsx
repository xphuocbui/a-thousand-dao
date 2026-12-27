/**
 * v1 `Weave`, `Incarnate`, and `Ripples` tabs for `GodModeDrawer.tsx` (`V19` GM-02, GM-04).
 *
 * Uses neutral wood/parchment borders on unselected destructive ops (reserving cinnabar
 * strictly for final armed confirm) and honest DTO-backed displays for `Incarnate` and `Ripples`.
 */

import type { GodModeStateView } from "@ttd/bridge-types";
import {
  dispatchWindowCommand,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../components/index.js";
import { localizeStorySeedDecree, type GodOpDef } from "./god_mode_catalog.js";

export interface GodModeWeaveTabProps {
  readonly lang: UiLang;
  readonly ops: readonly GodOpDef[];
  readonly selectedOpId: string;
  readonly busyCmd: boolean;
  readonly onSelectOp: (op: GodOpDef) => void;
}

/** `Weave` tab listing the 5 fate-weaving operations cleanly on parchment cards. */
export function GodModeWeaveTab({
  lang,
  ops,
  selectedOpId,
  busyCmd,
  onSelectOp,
}: GodModeWeaveTabProps) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 5 }} data-testid="god-weave-tab">
      {ops.map((item) => {
        const isSelected = selectedOpId === item.op;
        return (
          <button
            key={item.op}
            type="button"
            disabled={busyCmd}
            data-testid={`god-op-${item.op}`}
            aria-pressed={isSelected}
            onClick={() => onSelectOp(item)}
            style={{
              display: "flex",
              alignItems: "flex-start",
              gap: 7,
              padding: "6px 8px",
              borderRadius: 2,
              border: isSelected ? "2px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-sepia-line)",
              backgroundColor: isSelected ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-card)",
              color: "var(--ttd-ink-dark)",
              textAlign: "left",
              cursor: "pointer",
            }}
          >
            <img src={item.icon} alt="" width={18} height={18} style={{ flexShrink: 0, marginTop: 1 }} />
            <span style={{ flex: 1, minWidth: 0 }}>
              <strong style={{ display: "block", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>
                {uiText(lang, item.en, item.vi, item.zh)}
              </strong>
              <span style={{ display: "block", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.3 }}>
                {uiText(lang, item.hintEn, item.hintVi, item.hintZh)}
              </span>
            </span>
          </button>
        );
      })}
    </div>
  );
}

/** `Incarnate` tab wiring `set_observer_mode` cleanly without fabricating unsupported possession ops. */
export function GodModeIncarnateTab({
  lang,
  busyCmd,
  hasEmbodiedPlayer,
  onRunAction,
}: {
  readonly lang: UiLang;
  readonly busyCmd: boolean;
  readonly hasEmbodiedPlayer: boolean;
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}) {
  return (
    <div className="ttd-v1-inset" style={{ padding: 10, display: "flex", flexDirection: "column", gap: 8 }} data-testid="god-incarnate-tab">
      <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
        {uiText(lang, "Mortal Incarnation & Observer Detach", "Nhập Thể & Tách Khỏi Phàm Trần", "降世化身与脱离观世")}
      </strong>
      <p style={{ margin: 0, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
        {hasEmbodiedPlayer
          ? uiText(
              lang,
              "You currently hold an embodied cultivator. Return to mortal play or detach permanently into Observer Mode.",
              "Bạn đang gắn với một tu sĩ. Có thể quay về phàm trần hoặc tách vĩnh viễn sang Quan Sát.",
              "当前已附身于一名修士，可返回凡尘视角或永久脱离进入观想模式。",
            )
          : uiText(
              lang,
              "Detached Observer session active. Use Rules & Forge to shape the realm or open Title to start an embodied mortal life.",
              "Đang ở chế độ Quan Sát thuần túy. Dùng Lò & Luật để tác động thế gian hoặc mở Màn Hình Chính để nhập kiếp mới.",
              "当前处于纯粹观想模式。可使用法则造化影响天下，或返回标题开启凡人新局。",
            )}
      </p>
      {hasEmbodiedPlayer && (
        <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busyCmd}
            onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "set_observer_mode", enabled: false, detach: false }))}
          >
            {uiText(lang, "Return to Mortal Play", "Quay Lại Phàm Trần", "返回凡尘游玩")}
          </button>
          <button
            type="button"
            className="ttd-wood-btn"
            disabled={busyCmd}
            onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "set_observer_mode", enabled: true, detach: true }))}
          >
            {uiText(lang, "Detach Permanently to Observer", "Tách Vĩnh Viễn Sang Quan Sát", "永久脱离进入观想")}
          </button>
        </div>
      )}
    </div>
  );
}

/** `Ripples` tab rendering honest `last_op_summary`, `checkpoint_decree`, and `override_count`. */
export function GodModeRipplesTab({
  lang,
  data,
}: {
  readonly lang: UiLang;
  readonly data: GodModeStateView | null;
}) {
  const decree = localizeStorySeedDecree(data?.checkpoint_decree ?? data?.last_op_summary ?? null, lang);
  return (
    <div className="ttd-v1-inset" style={{ padding: 10, display: "flex", flexDirection: "column", gap: 6 }} data-testid="god-ripples-tab">
      <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>
        {uiText(lang, "Divine Intervention Ripples", "Dư Chấn Thiên Đạo", "天道涟漪记录")}
      </strong>
      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)" }}>
        <strong>{uiText(lang, "Latest Decree: ", "Sắc lệnh gần nhất: ", "最近敕令：")}</strong>
        {decree ?? uiText(lang, "None recorded yet.", "Chưa ghi nhận sắc lệnh nào.", "尚未降下任何敕令。")}
      </div>
      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
        {uiText(lang, "Active Storyteller Overrides: ", "Ghi đè luật kể chuyện: ", "生效法则覆写：")}
        <strong>{data?.override_count ?? 0}</strong>
      </div>
      {data?.checkpoint_year !== null && data?.checkpoint_year !== undefined && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, `Checkpoint saved at Year ${data.checkpoint_year}.`, `Điểm lưu tại Năm ${data.checkpoint_year}.`, `检查点保存于第 ${data.checkpoint_year} 年。`)}
        </div>
      )}
    </div>
  );
}
