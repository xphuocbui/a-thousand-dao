/**
 * Extracted Story Seeds section of `GodModeDrawer` keeping `GodModeDrawer.tsx` under 540 LOC.
 * Named exports only so `overlay_registry.ts` skips this helper.
 */

import type { GodModeStateView } from "@ttd/bridge-types";
import {
  ERROR_NOTICE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  uiText,
  type UiLang,
} from "../components/index.js";
import {
  GOD_SECT_POLITICS_ACTIONS,
  GOD_SECT_RELATIONS,
  GOD_WORLD_CYCLE_IDS,
  STORY_SEED_LOCALIZED,
  formatDivineRollbackConfirm,
  resolveStorySeedBanner,
  resolveStorySeedIcon,
  type GodTabDef,
  type GodTabId,
} from "./god_mode_catalog.js";

export interface GodModeRollbackConfirmProps {
  readonly lang: UiLang;
  readonly currentYear: number | null;
  readonly checkpointYear: number | null;
  readonly decreeLabel: string | null;
  readonly busyCmd: boolean;
  readonly onCancel: () => void;
  readonly onConfirm: () => void;
}

/** Cancel-first armed confirmation banner for Divine Rollback showing years lost (`god_mode_v2_ui_contract_test.gd:839`). */
export function GodModeRollbackConfirm({
  lang,
  currentYear,
  checkpointYear,
  decreeLabel,
  busyCmd,
  onCancel,
  onConfirm,
}: GodModeRollbackConfirmProps) {
  const info = formatDivineRollbackConfirm(currentYear, checkpointYear, decreeLabel);
  return (
    <div
      style={{
        ...ERROR_NOTICE_STYLE,
        display: "flex",
        flexDirection: "column",
        gap: 6,
        fontSize: "var(--ttd-text-xs)",
      }}
      role="alert"
      data-testid="god-rollback-confirm"
      data-years-lost={info.yearsLost === null ? "" : String(info.yearsLost)}
    >
      <span>{uiText(lang, info.summaryEn, info.summaryVi, info.summaryZh)}</span>
      <div style={{ display: "flex", gap: 6, justifyContent: "flex-end" }}>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact"
          disabled={busyCmd}
          data-testid="btn-god-rollback-cancel"
          onClick={onCancel}
        >
          {uiText(lang, "Cancel", "Hủy", "取消")}
        </button>
        <button
          type="button"
          className="ttd-btn ttd-btn-compact ttd-btn-commit"
          disabled={busyCmd}
          data-testid="btn-god-rollback-confirm"
          onClick={onConfirm}
        >
          {uiText(lang, "Confirm Rollback", "Xác Nhận Hồi Quy", "确认回溯")}
        </button>
      </div>
    </div>
  );
}

export interface GodModeSeedsSectionProps {
  readonly lang: UiLang;
  readonly loading: boolean;
  readonly error: string | null;
  readonly data: GodModeStateView | null;
  readonly busyCmd: boolean;
  readonly sandboxOn: boolean;
  readonly readTargetLive: () => string;
  readonly onRunSeed: (seedId: string) => void;
}

/** Quick-token preset selector extracted from `GodModeDrawer.tsx`. */
export function GodModeTokenSelect({
  lang,
  activeTab,
  currentTab,
  value,
  onChange,
}: {
  readonly lang: UiLang;
  readonly activeTab: GodTabId;
  readonly currentTab: GodTabDef;
  readonly value: string;
  readonly onChange: (val: string) => void;
}) {
  if (!currentTab.ops.some((o) => o.tokenChoices !== undefined)) return null;
  return (
    <label style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
      <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Quick Token:", "Mã chọn nhanh:", "快捷词条：")}</span>
      <select
        className="ttd-input"
        style={{ flex: "none", width: 156 }}
        value={value}
        data-testid="god-token-select"
        onChange={(ev) => onChange(ev.target.value)}
      >
        <option value="">{uiText(lang, "— select token —", "— chọn mã —", "— 选择词条 —")}</option>
        {activeTab === "world" ? (
          <>
            <optgroup label={uiText(lang, "World Cycles", "Chu kỳ thế giới", "世界周期")}>
              {GOD_WORLD_CYCLE_IDS.map((tok) => <option key={tok} value={tok}>{tok}</option>)}
            </optgroup>
            <optgroup label={uiText(lang, "Sect Politics", "Chính trị tông môn", "宗门政治")}>
              {GOD_SECT_POLITICS_ACTIONS.map((tok) => <option key={tok} value={tok}>{tok}</option>)}
            </optgroup>
            <optgroup label={uiText(lang, "Sect Relations", "Quan hệ tông môn", "宗门外交关系")}>
              {GOD_SECT_RELATIONS.map((rel) => {
                const token = `set_relation:${rel}`;
                return <option key={`rel-${rel}`} value={token}>{token}</option>;
              })}
            </optgroup>
          </>
        ) : (
          currentTab.ops
            .flatMap((o) => o.tokenChoices ?? [])
            .filter((v, idx, arr) => arr.indexOf(v) === idx)
            .map((tok) => <option key={tok} value={tok}>{tok}</option>)
        )}
      </select>
    </label>
  );
}

/** Renders the 10 Story Seeds catalog cards inside `GodModeDrawer`. */
export function GodModeSeedsSection({
  lang,
  loading,
  error,
  data,
  busyCmd,
  sandboxOn,
  readTargetLive,
  onRunSeed,
}: GodModeSeedsSectionProps) {
  return (
    <section style={{ ...SECTION_STYLE, position: "relative", zIndex: 1 }}>
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src="/assets/icons/ui/medallion_drama_climax.png" alt="" width={16} height={16} />
          {uiText(lang, "Story Seeds (10)", "Hạt Giống Cốt Truyện (10)", "剧情种子 (10)")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>{data?.story_seeds.length ?? 0}</span>
      </h3>
      {loading && data === null && (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "Loading story seed catalog...", "Đang tải danh sách hạt giống...", "正在加载剧情种子...")}
        </div>
      )}
      {error !== null && <div style={ERROR_NOTICE_STYLE} role="alert">{error}</div>}
      {data !== null && (
        <div style={LIST_STACK_STYLE}>
          {data.story_seeds.map((seed, idx) => {
            const locSeed = STORY_SEED_LOCALIZED[seed.seed_id];
            const seedTitle = locSeed !== undefined ? uiText(lang, locSeed[0], locSeed[1], locSeed[2]) : seed.title;
            const seedSummary = locSeed !== undefined ? uiText(lang, locSeed[3], locSeed[4], locSeed[5]) : seed.summary;
            return (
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
                <div
                  style={{
                    position: "relative",
                    width: 52,
                    height: 42,
                    borderRadius: 3,
                    overflow: "hidden",
                    flexShrink: 0,
                    border: "1px solid var(--ttd-sepia-line)",
                  }}
                >
                  <img
                    src={resolveStorySeedBanner(seed.seed_id)}
                    alt=""
                    style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
                  />
                  <img
                    src={resolveStorySeedIcon(seed.seed_id, idx)}
                    alt=""
                    width={18}
                    height={18}
                    style={{ position: "absolute", right: 2, bottom: 2, objectFit: "contain" }}
                  />
                </div>
                <div style={{ minWidth: 0, flex: 1 }}>
                  <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                    <strong style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
                      {seedTitle}
                    </strong>
                    {seed.requires_target && (
                      <span
                        style={{
                          ...PILL_BADGE_STYLE,
                          borderColor: "var(--ttd-delta-warn)",
                          color: "var(--ttd-delta-warn)",
                        }}
                      >
                        {uiText(lang, "Target", "Cần mục tiêu", "需指定目标")}
                      </span>
                    )}
                  </div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{seedSummary}</div>
                </div>
                <button
                  type="button"
                  className="ttd-btn ttd-btn-compact ttd-btn-commit"
                  disabled={busyCmd || !sandboxOn || (seed.requires_target && readTargetLive().length === 0)}
                  data-testid={`story-seed-${seed.seed_id}`}
                  onClick={() => onRunSeed(seed.seed_id)}
                >
                  {uiText(lang, "Seed", "Gieo", "播下种子")}
                </button>
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}
