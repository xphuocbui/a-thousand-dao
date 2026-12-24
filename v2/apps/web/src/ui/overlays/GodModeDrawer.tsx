/**
 * Auto-registered `god_mode` modal drawer backed by live `ViewReq::GodModeState`.
 *
 * Exposes all 25 `GodModeOp` verbs organized across 4 tabs, all 10 Story Seeds
 * (`RunStorySeed`), Divine Checkpoint Rollback (`RollbackDivineCheckpoint`), and
 * Sandbox toggle (`EnableSandboxMode`) on the single shared `PortGameClient`.
 */

import { useState, type CSSProperties } from "react";
import type { GodModeStateView } from "@ttd/bridge-types";
import type { OverlayMeta, OverlayProps } from "../shell/overlay_registry.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { IllustratedFrame } from "../components/IllustratedFrame.js";
import {
  ERROR_NOTICE_STYLE,
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  uiText,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../components/index.js";

export const overlay: OverlayMeta = {
  id: "god_mode",
  zLayer: "modal",
  hotkey: "g",
};

type GodTabId = "sculpt" | "fate" | "world" | "forge";

interface GodOpDef {
  readonly op: string;
  readonly en: string;
  readonly vi: string;
  readonly needsAmount?: boolean;
  readonly hintEn: string;
}

const GOD_TABS: ReadonlyArray<{
  readonly id: GodTabId;
  readonly en: string;
  readonly vi: string;
  readonly ops: readonly GodOpDef[];
}> = [
  {
    id: "sculpt",
    en: "Sculpt NPC (10)",
    vi: "Tạc Nhân Vật (10)",
    ops: [
      { op: "grant_stones", en: "Grant Stones", vi: "Ban Linh Thạch", needsAmount: true, hintEn: "Add LT to target NPC" },
      { op: "drain_stones", en: "Drain Stones", vi: "Rút Linh Thạch", needsAmount: true, hintEn: "Remove LT from target NPC" },
      { op: "spawn_item", en: "Spawn Item", vi: "Tạo Pháp Bảo", hintEn: "Spawn template ID onto target" },
      { op: "transfer_artifact", en: "Transfer Artifact", vi: "Chuyển Bảo Vật", hintEn: "Move item ID to secondary ID" },
      { op: "advance_realm", en: "Advance Realm", vi: "Thăng Cảnh Giới", hintEn: "Elevate cultivation realm" },
      { op: "grant_technique", en: "Grant Technique", vi: "Truyền Công Pháp", hintEn: "Teach technique ID" },
      { op: "restore_vitality", en: "Restore Vitality", vi: "Hồi Phục Khí Huyết", hintEn: "Restore health & injuries" },
      { op: "adjust_lifespan", en: "Adjust Lifespan", vi: "Điều Chỉnh Thọ Nguyên", needsAmount: true, hintEn: "Add/subtract years" },
      { op: "edit_trait", en: "Edit Trait", vi: "Sửa Đặc Tính", hintEn: "Toggle trait slug" },
      { op: "trigger_tribulation", en: "Trigger Tribulation", vi: "Giáng Thiên Kiếp", hintEn: "Force breakthrough trial" },
    ],
  },
  {
    id: "fate",
    en: "Weave Fate (5)",
    vi: "Dệt Nhân Duyên (5)",
    ops: [
      { op: "trigger_event", en: "Trigger Event", vi: "Kích Hoạt Sự Kiện", hintEn: "Fire event template ID" },
      { op: "trigger_arc", en: "Trigger Arc", vi: "Mở Tuyến Truyện", hintEn: "Advance NPC narrative arc" },
      { op: "edit_tie", en: "Edit Tie", vi: "Sửa Quan Hệ", needsAmount: true, hintEn: "Adjust tie between target & secondary" },
      { op: "relocate_npc", en: "Relocate NPC", vi: "Dịch Chuyển Tu Sĩ", hintEn: "Move target to place ID" },
      { op: "force_duel", en: "Force Duel", vi: "Ép Giao Đấu", hintEn: "Pit target against secondary" },
    ],
  },
  {
    id: "world",
    en: "World & Sects (4)",
    vi: "Thế Giới & Tông (4)",
    ops: [
      { op: "trigger_world_cycle", en: "Trigger World Cycle", vi: "Kích Chu Kỳ Thế Giới", hintEn: "Advance macro era pulse" },
      { op: "shift_land_qi", en: "Shift Land Qi", vi: "Đổi Linh Khí Đất", needsAmount: true, hintEn: "Adjust Qi density at place" },
      { op: "edit_sect_politics", en: "Edit Sect Politics", vi: "Đổi Chính Trị Tông", hintEn: "Update diplomacy or rank" },
      { op: "edit_sect_treasury", en: "Edit Sect Treasury", vi: "Sửa Ngân Khố Tông", needsAmount: true, hintEn: "Adjust sect LT pool" },
    ],
  },
  {
    id: "forge",
    en: "Creative Forge (6)",
    vi: "Sáng Thế Lò (6)",
    ops: [
      { op: "set_storyteller_rules", en: "Storyteller Rules", vi: "Luật Kể Chuyện", hintEn: "Set preset slug in text" },
      { op: "create_cultivator", en: "Create Cultivator", vi: "Tạo Tu Sĩ Mới", hintEn: "Spawn cultivator named in text" },
      { op: "drop_relic_lure", en: "Drop Relic Lure", vi: "Rải Mồi Di Bảo", hintEn: "Place relic contention lure" },
      { op: "found_sect", en: "Found Sect", vi: "Lập Tông Môn", hintEn: "Create sect named in text" },
      { op: "shatter_sect", en: "Shatter Sect", vi: "Đánh Tan Tông Môn", hintEn: "Fall target sect ID" },
      { op: "bless_bloodline", en: "Bless Bloodline", vi: "Chúc Phúc Huyết Mạch", hintEn: "Empower clan/target lineage" },
    ],
  },
];

const BACKDROP_STYLE: CSSProperties = {
  position: "fixed",
  inset: 0,
  zIndex: 70,
  backgroundColor: "var(--ttd-backdrop)",
  display: "flex",
  justifyContent: "flex-end",
  alignItems: "stretch",
  padding: 12,
  pointerEvents: "auto",
};

const DRAWER_SHELL_STYLE: CSSProperties = {
  width: 540,
  maxWidth: "calc(100vw - 24px)",
  maxHeight: "100%",
  overflowY: "auto",
  backgroundColor: "var(--ttd-rosewood)",
  border: "1px solid var(--ttd-brass)",
  borderRadius: 4,
  boxShadow: "0 12px 32px var(--ttd-shadow)",
  padding: 12,
  display: "flex",
  flexDirection: "column",
  gap: 10,
};

function GodModeDrawer({ subject, onClose }: OverlayProps) {
  const lang = useWindowLocale();
  const [activeTab, setActiveTab] = useState<GodTabId>("sculpt");
  const [targetId, setTargetId] = useState(subject);
  const [secondaryId, setSecondaryId] = useState("");
  const [amountText, setAmountText] = useState("100");
  const [extraText, setExtraText] = useState("");
  const [cmdStatus, setCmdStatus] = useState<WindowCommandResult | null>(null);
  const [busyCmd, setBusyCmd] = useState(false);

  const query = useWindowQuery<GodModeStateView & { readonly kind: "god_mode_state" }>(
    "god_mode_state",
    { kind: "god_mode_state" },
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

  const parsedAmount = Number.parseFloat(amountText);
  const validAmount = Number.isFinite(parsedAmount) ? parsedAmount : null;
  const currentTab = GOD_TABS.find((t) => t.id === activeTab) ?? GOD_TABS[0]!;
  const data = query.data;

  return (
    <div style={BACKDROP_STYLE} data-testid="overlay-god_mode" role="dialog" aria-modal="true" aria-label={uiText(lang, "God Mode Drawer", "Chế Độ Thiên Đạo")}>
      <div style={DRAWER_SHELL_STYLE}>
        <IllustratedFrame
          title={uiText(lang, "Heavenly Authority (God Mode)", "Thiên Đạo Sáng Thế")}
          subtitle={
            data !== null
              ? `${data.supported_ops.length} ${uiText(lang, "ops", "lệnh")} · ${data.story_seeds.length} ${uiText(lang, "seeds", "hạt giống")}`
              : uiText(lang, "Sandbox tools", "Công cụ sáng thế")
          }
          emblemLabel="THẦN"
          compact
          headerAction={
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              onClick={onClose}
              data-testid="btn-close-god_mode"
            >
              ✕
            </button>
          }
        >
          <div style={FILTER_ROW_STYLE}>
            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${data?.sandbox_enabled ? "ttd-btn-active" : ""}`}
              disabled={busyCmd}
              data-testid="btn-god-sandbox-toggle"
              onClick={() =>
                void runAction(() => dispatchWindowCommand({ kind: "enable_sandbox_mode" }))
              }
            >
              {data?.sandbox_enabled
                ? uiText(lang, "Sandbox Active", "Đang Bật Sandbox")
                : uiText(lang, "Enable Sandbox", "Bật Sandbox")}
            </button>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact ttd-btn-commit"
              disabled={busyCmd}
              data-testid="btn-god-rollback"
              onClick={() =>
                void runAction(() =>
                  dispatchWindowCommand({ kind: "rollback_divine_checkpoint" }),
                )
              }
            >
              {uiText(lang, "Divine Rollback", "Hồi Quy Thiên Mệnh")}
            </button>
            {data !== null && (
              <span style={PILL_BADGE_STYLE}>
                {data.has_divine_checkpoint
                  ? uiText(lang, "Checkpoint Ready", "Có Điểm Lưu")
                  : uiText(lang, "No Checkpoint", "Chưa Có Điểm Lưu")}
              </span>
            )}
          </div>

          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 6 }}>
            <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Target ID", "Mã mục tiêu")}</span>
              <UncontrolledTextInput
                id="god-target-input"
                className="ttd-input"
                defaultValue={targetId}
                placeholder="p1 / s1 / l1"
                debounceMs={60}
                onDebouncedChange={(raw) => setTargetId(raw.trim())}
                onCommit={(v) => setTargetId(v.trim())}
              />
            </label>
            <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Secondary ID", "Mã phụ")}</span>
              <UncontrolledTextInput
                id="god-secondary-input"
                className="ttd-input"
                defaultValue={secondaryId}
                placeholder="p2 / s2 / item"
                debounceMs={60}
                onDebouncedChange={(raw) => setSecondaryId(raw.trim())}
                onCommit={(v) => setSecondaryId(v.trim())}
              />
            </label>
            <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Amount", "Số lượng")}</span>
              <UncontrolledTextInput
                id="god-amount-input"
                className="ttd-input"
                defaultValue={amountText}
                placeholder="100"
                debounceMs={60}
                onDebouncedChange={(raw) => setAmountText(raw.trim())}
                onCommit={(v) => setAmountText(v.trim())}
              />
            </label>
            <label style={{ display: "flex", flexDirection: "column", gap: 2 }}>
              <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Text / Token", "Tên / Chuỗi")}</span>
              <UncontrolledTextInput
                id="god-text-input"
                className="ttd-input"
                defaultValue={extraText}
                placeholder={uiText(lang, "Name, trait, preset...", "Tên, đặc tính...")}
                debounceMs={60}
                onDebouncedChange={(raw) => setExtraText(raw)}
                onCommit={(v) => setExtraText(v)}
              />
            </label>
          </div>
        </IllustratedFrame>

        {cmdStatus !== null && (
          <div
            style={cmdStatus.ok ? NOTICE_STYLE : ERROR_NOTICE_STYLE}
            role={cmdStatus.ok ? "status" : "alert"}
            data-testid="god-command-status"
          >
            {cmdStatus.errorCode !== null ? `${cmdStatus.errorCode}: ` : ""}
            {cmdStatus.message}
          </div>
        )}

        <section style={SECTION_STYLE}>
          <div style={FILTER_ROW_STYLE}>
            {GOD_TABS.map((tab) => (
              <button
                key={tab.id}
                type="button"
                className={`ttd-btn ttd-btn-compact ${activeTab === tab.id ? "ttd-btn-active" : ""}`}
                data-testid={`god-tab-${tab.id}`}
                onClick={() => setActiveTab(tab.id)}
              >
                {uiText(lang, tab.en, tab.vi)}
              </button>
            ))}
          </div>

          <div
            style={{
              display: "grid",
              gridTemplateColumns: "repeat(2, minmax(0, 1fr))",
              gap: 6,
            }}
          >
            {currentTab.ops.map((item) => (
              <button
                key={item.op}
                type="button"
                disabled={busyCmd}
                data-testid={`god-op-${item.op}`}
                title={item.hintEn}
                onClick={() =>
                  void runAction(() =>
                    dispatchWindowCommand({
                      kind: "god_mode_op",
                      op: item.op,
                      target_id: targetId.length > 0 ? targetId : null,
                      secondary_id: secondaryId.length > 0 ? secondaryId : null,
                      amount: item.needsAmount ? validAmount : null,
                      text: extraText.trim().length > 0 ? extraText.trim() : null,
                      flag: true,
                    }),
                  )
                }
                style={{
                  display: "flex",
                  flexDirection: "column",
                  gap: 2,
                  padding: "6px 8px",
                  borderRadius: 3,
                  border: "1px solid var(--ttd-gilt)",
                  backgroundColor: "var(--ttd-recess)",
                  color: "var(--ttd-bone)",
                  fontFamily: "var(--ttd-font-body)",
                  textAlign: "left",
                  cursor: "pointer",
                }}
              >
                <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-brass)" }}>
                  {uiText(lang, item.en, item.vi)}
                </strong>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                  {item.hintEn}
                </span>
              </button>
            ))}
          </div>
        </section>

        <section style={SECTION_STYLE}>
          <h3 style={SECTION_TITLE_STYLE}>
            <span>{uiText(lang, "Story Seeds (10)", "Hạt Giống Cốt Truyện (10)")}</span>
            <span style={SUBTLE_LABEL_STYLE}>{data?.story_seeds.length ?? 0}</span>
          </h3>
          {query.loading && data === null && (
            <div style={NOTICE_STYLE}>
              {uiText(lang, "Loading story seed catalog...", "Đang tải danh sách hạt giống...")}
            </div>
          )}
          {query.error !== null && (
            <div style={ERROR_NOTICE_STYLE} role="alert">
              {query.error}
            </div>
          )}
          {data !== null && (
            <div style={LIST_STACK_STYLE}>
              {data.story_seeds.map((seed) => (
                <div
                  key={seed.seed_id}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 8,
                    padding: "6px 8px",
                    border: "1px solid var(--ttd-tile-edge)",
                    borderRadius: 3,
                    backgroundColor: "var(--ttd-recess)",
                  }}
                >
                  <div style={{ minWidth: 0, flex: 1 }}>
                    <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                      <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-parchment)" }}>
                        {seed.title}
                      </strong>
                      {seed.requires_target && (
                        <span style={{ ...PILL_BADGE_STYLE, borderColor: "var(--ttd-amber-wood)", color: "var(--ttd-amber-wood)" }}>
                          {uiText(lang, "Target", "Cần mục tiêu")}
                        </span>
                      )}
                    </div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                      {seed.summary}
                    </div>
                  </div>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={busyCmd}
                    data-testid={`story-seed-${seed.seed_id}`}
                    onClick={() =>
                      void runAction(() =>
                        dispatchWindowCommand({
                          kind: "run_story_seed",
                          seed_id: seed.seed_id,
                          target_id: targetId.length > 0 ? targetId : null,
                        }),
                      )
                    }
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
  );
}

export default GodModeDrawer;
