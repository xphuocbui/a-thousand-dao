/**
 * Extracted `Auto-Pause` tab for `ObserverWatchlistPopover.tsx` (keeps files <= 550 LOC).
 */

import type { AutoPauseConfig } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { CapsuleSwitch } from "../components/CapsuleSwitch.js";
import {
  OBSERVER_AUTO_PAUSE_TRIGGERS,
  type AutoPausePresetId,
  type AutoPauseTriggerKey,
  type NamedAutoPausePresetId,
} from "../overlays/observer_auto_pause_presets.js";

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

const TRIGGER_GROUPS: readonly {
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly keys: readonly AutoPauseTriggerKey[];
}[] = [
  {
    id: "cultivators",
    en: "WATCHED CULTIVATORS & DRAMAS",
    vi: "TU SĨ & BIẾN CỐ THEO DÕI",
    zh: "关注修士与剧情",
    keys: [
      "watched_npc_death",
      "watched_npc_duel",
      "watched_betrayal",
      "watched_npc_arc_climax",
      "watched_milestone",
      "watched_npc_realm_breakthrough",
      "watched_npc_major_bond",
      "watched_arc_stage_advance",
    ],
  },
  {
    id: "sects",
    en: "WATCHED SECTS",
    vi: "TÔNG MÔN THEO DÕI",
    zh: "关注宗门",
    keys: ["watched_sect_war_or_treaty", "watched_sect_succession_or_rebellion"],
  },
  {
    id: "continent",
    en: "CONTINENT-WIDE & CLOCK",
    vi: "TOÀN ĐẠI LỤC & ĐỒNG HỒ",
    zh: "天下大事与时钟",
    keys: [
      "world_realm_ascension_hoa_than_plus",
      "world_catastrophe_or_cycle",
      "world_artifact_forged_or_claimed",
      "world_era_change",
      "era_shift",
      "great_power_shift",
      "run_until_target_reached",
    ],
  },
];

export function WatchlistAutoPauseTab({
  autoPausePreset,
  autoPauseConfig,
  busy,
  busyHint,
  locale,
  onChangePreset,
  onToggleTrigger,
}: {
  readonly autoPausePreset: AutoPausePresetId;
  readonly autoPauseConfig: AutoPauseConfig | null;
  readonly busy: boolean;
  readonly busyHint: string;
  readonly locale: string;
  readonly onChangePreset: (preset: NamedAutoPausePresetId) => void;
  readonly onToggleTrigger?: (key: AutoPauseTriggerKey, enabled: boolean) => void;
}) {
  const triggerByKey = new Map(OBSERVER_AUTO_PAUSE_TRIGGERS.map((t) => [t.key, t]));

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
      <div style={{ display: "flex", gap: 6, alignItems: "center" }}>
        {(["quiet", "story", "everything"] as const).map((preset) => (
          <button
            key={preset}
            type="button"
            disabled={busy}
            title={busy ? busyHint : undefined}
            data-testid={`btn-auto-pause-preset-${preset}`}
            onClick={() => onChangePreset(preset)}
            className={`ttd-v1-tab ${autoPausePreset === preset ? "ttd-v1-tab-active" : ""}`}
            style={{ flex: 1 }}
          >
            {preset === "quiet"
              ? obsText(locale, "Quiet", "Yên tĩnh", "静谧")
              : preset === "story"
                ? obsText(locale, "Story (Default)", "Cốt truyện (Mặc định)", "叙事（默认）")
                : obsText(locale, "Everything", "Toàn bộ", "全部")}
          </button>
        ))}
        {autoPausePreset === "custom" && (
          <span data-testid="badge-auto-pause-custom" style={{ padding: "3px 6px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-tab-active-bg)", color: "var(--ttd-tab-active-fg)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}>
            {obsText(locale, "Custom", "Tùy chỉnh", "自定义")}
          </span>
        )}
      </div>

      {autoPauseConfig !== null && (
        <>
          <div
            data-testid="observer-auto-pause-triggers"
            style={{ maxHeight: 420, overflowY: "auto", display: "flex", flexDirection: "column", gap: 8, paddingTop: 4, borderTop: "1px solid var(--ttd-parchment-border)" }}
          >
            {TRIGGER_GROUPS.map((grp) => (
              <div key={grp.id} style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", letterSpacing: "0.05em" }}>
                  {obsText(locale, grp.en, grp.vi, grp.zh)}
                </strong>
                {grp.keys.map((key) => {
                  const tr = triggerByKey.get(key);
                  if (tr === undefined) return null;
                  const enabled = Boolean(autoPauseConfig[tr.key]);
                  const trLabel = obsText(locale, tr.en, tr.vi, tr.zh);
                  return (
                    <div key={tr.key} style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, fontSize: "var(--ttd-text-xs)" }}>
                      <span style={{ flex: 1, minWidth: 0 }}>{trLabel}</span>
                      <CapsuleSwitch
                        checked={enabled}
                        disabled={busy}
                        testId={`toggle-auto-pause-${tr.key}`}
                        ariaLabel={trLabel}
                        label={enabled ? obsText(locale, "on", "bật", "开") : obsText(locale, "off", "tắt", "关")}
                        onChange={(next) => onToggleTrigger?.(tr.key, next)}
                      />
                    </div>
                  );
                })}
              </div>
            ))}
          </div>

          <div style={{ display: "flex", gap: 6, flexWrap: "wrap", borderTop: "1px solid var(--ttd-parchment-border)", paddingTop: 6 }}>
            <button type="button" className="ttd-wood-btn" disabled={busy} onClick={() => { for (const tr of OBSERVER_AUTO_PAUSE_TRIGGERS) onToggleTrigger?.(tr.key, true); }}>
              {obsText(locale, "Select All", "Chọn tất cả", "全选")}
            </button>
            <button type="button" className="ttd-wood-btn" disabled={busy} onClick={() => { for (const tr of OBSERVER_AUTO_PAUSE_TRIGGERS) onToggleTrigger?.(tr.key, false); }}>
              {obsText(locale, "Clear All", "Bỏ chọn hết", "全不选")}
            </button>
            <button type="button" className="ttd-wood-btn" disabled={busy} onClick={() => onChangePreset("story")}>
              {obsText(locale, "Reset Defaults", "Mặc định", "恢复默认")}
            </button>
          </div>
        </>
      )}
    </div>
  );
}
