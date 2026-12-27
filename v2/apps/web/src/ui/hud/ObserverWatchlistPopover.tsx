/**
 * v1 `493px` Dark-Rosewood Observer Watchlist & Auto-Pause Popover (`V19` WL-01..WL-04).
 *
 * Wraps the inner matte parchment list inside a dark rosewood shell with
 * `2px` brass rim, uppercase `OBSERVER WATCHLIST & FATE THREADS` header, 6 icon-bearing
 * dark-wood tabs with `(n/cap)` counters (`Cultivators`, `Sects`, `Dramas`, `Memorials`,
 * `Ones to Watch`, `Auto-Pause`), dark-wood Search + `Clear`, `42x42` portrait NPC rows,
 * Auto-Pause 3 `TRIGGER_GROUPS` headings + `maxHeight: 420` + `Select All`/`Clear All`/
 * `Reset Defaults`, and hygiene footer note.
 * Preserves `observer_auto_pause_presets.ts` `story` preset verbatim!
 */

import { useEffect, useState, type CSSProperties } from "react";
import type { AutoPauseConfig } from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { CapsuleSwitch } from "../components/CapsuleSwitch.js";
import {
  OBSERVER_AUTO_PAUSE_TRIGGERS,
  type AutoPausePresetId,
  type AutoPauseTriggerKey,
  type NamedAutoPausePresetId,
} from "../overlays/observer_auto_pause_presets.js";
import {
  isCoveredByHigherSurface,
  isImeComposingEvent,
  isTextInputActive,
  isTopHudPopoverEsc,
  registerHudPopoverEsc,
} from "../input/input_guards.js";

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

export type WatchlistTabId = "npcs" | "sects" | "places" | "arcs" | "memorials" | "ones_to_watch" | "auto_pause";

export interface WatchlistEntry {
  readonly id: string;
  readonly name: string;
  readonly subtitle: string;
  readonly starLevel: 1 | 2;
  readonly portraitUrl?: string;
}

export interface ObserverWatchlistPopoverProps {
  readonly open: boolean;
  readonly npcs: readonly WatchlistEntry[];
  readonly sects: readonly WatchlistEntry[];
  readonly places?: readonly WatchlistEntry[];
  readonly arcs: readonly WatchlistEntry[];
  readonly memorials: readonly WatchlistEntry[];
  readonly autoPausePreset: AutoPausePresetId;
  readonly autoPauseConfig?: AutoPauseConfig | null;
  readonly spoilerSafeDuels: boolean;
  readonly locale?: string;
  readonly onChangePreset: (preset: NamedAutoPausePresetId) => void;
  readonly onToggleTrigger?: (key: AutoPauseTriggerKey, enabled: boolean) => void;
  readonly onToggleSpoilerSafe: (enabled: boolean) => void;
  readonly onCycleStar?: (kind: string, id: string, nextStar: 1 | 2) => void;
  readonly onRemove?: (kind: string, id: string) => void;
  readonly onSelectEntity?: (kind: string, id: string) => void;
  readonly onFollowEntity?: (id: string) => void;
  readonly onOpenFinder?: () => void;
  readonly onClose: () => void;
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

const DARK_BTN: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  gap: 4,
  height: 26,
  padding: "0 8px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-elevated)",
  color: "var(--ttd-gold-text)",
  fontSize: "var(--ttd-text-xs)",
  fontWeight: 600,
  cursor: "pointer",
};

/** `493px` Dark-Rosewood Observer Watchlist & Auto-Pause Popover. */
export function ObserverWatchlistPopover({
  open,
  npcs,
  sects,
  places = [],
  arcs,
  memorials,
  autoPausePreset,
  autoPauseConfig = null,
  spoilerSafeDuels,
  locale = "en",
  onChangePreset,
  onToggleTrigger,
  onToggleSpoilerSafe,
  onCycleStar,
  onRemove,
  onSelectEntity,
  onFollowEntity,
  onOpenFinder,
  onClose,
}: ObserverWatchlistPopoverProps) {
  const [tab, setTab] = useState<WatchlistTabId>("npcs");
  const [searchText, setSearchText] = useState("");

  useEffect(() => {
    if (!open || typeof window === "undefined") return undefined;
    const unregister = registerHudPopoverEsc("observer-watchlist", 34, onClose);
    const onEsc = (ev: KeyboardEvent): void => {
      if (ev.key !== "Escape" || ev.defaultPrevented) return;
      if (isImeComposingEvent(ev) || isTextInputActive(ev) || isCoveredByHigherSurface()) return;
      if (!isTopHudPopoverEsc("observer-watchlist")) return;
      ev.preventDefault();
      ev.stopPropagation();
      onClose();
    };
    window.addEventListener("keydown", onEsc, { capture: true });
    return () => {
      unregister();
      window.removeEventListener("keydown", onEsc, { capture: true });
    };
  }, [onClose, open]);

  if (!open) return null;

  const listByTab = { npcs, sects, places, arcs, memorials } as const;
  const queryLow = searchText.trim().toLowerCase();
  const activeEntries =
    tab === "auto_pause" || tab === "ones_to_watch"
      ? []
      : listByTab[tab].filter((e) =>
          queryLow.length === 0 ||
          e.name.toLowerCase().includes(queryLow) ||
          e.subtitle.toLowerCase().includes(queryLow),
        );

  const tabs: readonly { readonly id: WatchlistTabId; readonly label: string; readonly icon: string }[] = [
    { id: "npcs", label: `${obsText(locale, "Cultivators", "Nhân vật", "修士")} (${npcs.length}/32)`, icon: "/assets/icons/ui/win_character.png" },
    { id: "sects", label: `${obsText(locale, "Sects", "Tông môn", "宗门")} (${sects.length}/8)`, icon: "/assets/icons/ui/win_sect.png" },
    { id: "arcs", label: `${obsText(locale, "Dramas", "Biến cố", "事变")} (${arcs.length}/16)`, icon: "/assets/icons/ui/medallion_drama_climax.png" },
    { id: "memorials", label: `${obsText(locale, "Memorials", "Bia tưởng", "碑林")} (${memorials.length}/64)`, icon: "/assets/icons/ui/badge_memorial_tablet.png" },
    { id: "ones_to_watch", label: obsText(locale, "Ones to Watch", "Đáng chú ý", "值得关注"), icon: "/assets/icons/ui/badge_watch_star.png" },
    { id: "auto_pause", label: obsText(locale, "Auto-Pause", "Tự dừng", "自动暂停"), icon: "/assets/icons/ui/badge_auto_pause_gear.png" },
  ];

  const triggerByKey = new Map(OBSERVER_AUTO_PAUSE_TRIGGERS.map((t) => [t.key, t]));

  return (
    <section
      data-testid="observer-watchlist-popover"
      role="dialog"
      aria-label={obsText(locale, "Observer Watchlist & Fate Threads", "Danh sách theo dõi & Duyên phận", "观想关注列表")}
      style={{
        width: "min(493px, calc(100vw - 24px))",
        maxHeight: "calc(100vh - 110px)",
        display: "flex",
        flexDirection: "column",
        gap: 8,
        padding: 10,
        borderRadius: 4,
        backgroundColor: "var(--ttd-lacquer-bg)",
        border: "2px solid var(--ttd-brass-bright)",
        boxShadow: "0 12px 32px var(--ttd-shadow)",
        color: "var(--ttd-gold-text)",
        pointerEvents: "auto",
      }}
    >
      {/* Rosewood Header */}
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, borderBottom: "1px solid var(--ttd-brass-line)", paddingBottom: 6 }}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 7 }}>
          <img src="/assets/icons/ui/badge_watch_star_double.png" alt="" width={18} height={18} />
          <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-body)", color: "var(--ttd-gold-tab)", letterSpacing: "0.04em", textTransform: "uppercase" }}>
            {obsText(locale, "OBSERVER WATCHLIST & FATE THREADS", "DANH SÁCH THEO DÕI & NHÂN DUYÊN", "观想关注与命运丝线")}
          </strong>
        </span>
        <button type="button" aria-label={obsText(locale, "Close", "Đóng", "关闭")} style={DARK_BTN} onClick={onClose}>×</button>
      </div>

      {/* 6 Icon-Bearing Dark-Wood Tabs */}
      <div className="ttd-tab-bar" role="tablist">
        {tabs.map((t) => (
          <button
            key={t.id}
            type="button"
            role="tab"
            aria-selected={tab === t.id}
            className={`ttd-v1-tab ${tab === t.id ? "ttd-v1-tab-active" : ""}`}
            style={{ minHeight: 26, padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
            onClick={() => setTab(t.id)}
          >
            <img src={t.icon} alt="" aria-hidden="true" width={14} height={14} />
            <span>{t.label}</span>
          </button>
        ))}
      </div>

      {/* Dark-Wood Search + Clear Bar (non-Auto-Pause tabs) */}
      {tab !== "auto_pause" && (
        <div style={{ display: "flex", alignItems: "center", gap: 6 }}>
          <input
            type="search"
            value={searchText}
            onChange={(ev) => setSearchText(ev.target.value)}
            placeholder={obsText(locale, "Filter watched names or titles...", "Lọc tên hoặc danh hiệu...", "筛选关注姓名或称号...")}
            data-testid="watchlist-search-input"
            style={{
              flex: 1,
              height: 28,
              padding: "2px 8px",
              borderRadius: 2,
              border: "1px solid var(--ttd-brass-line)",
              backgroundColor: "var(--ttd-lacquer-header)",
              color: "var(--ttd-gold-text)",
              fontSize: "var(--ttd-text-compact)",
            }}
          />
          <button
            type="button"
            style={DARK_BTN}
            disabled={searchText.length === 0}
            onClick={() => setSearchText("")}
          >
            {obsText(locale, "Clear", "Xóa", "清除")}
          </button>
        </div>
      )}

      {/* Inner Matte Parchment Body */}
      <div
        className="ttd-v1-inset"
        style={{
          flex: 1,
          minHeight: 160,
          overflowY: "auto",
          padding: 8,
          display: "flex",
          flexDirection: "column",
          gap: 6,
        }}
      >
        {tab === "auto_pause" ? (
          <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
            <div style={{ display: "flex", gap: 6, alignItems: "center" }}>
              {(["quiet", "story", "everything"] as const).map((preset) => (
                <button
                  key={preset}
                  type="button"
                  data-testid={`btn-auto-pause-preset-${preset}`}
                  onClick={() => onChangePreset(preset)}
                  className={`ttd-v1-tab ${autoPausePreset === preset ? "ttd-v1-tab-active" : ""}`}
                  style={{ flex: 1, textTransform: "capitalize" }}
                >
                  {preset === "quiet" ? obsText(locale, "quiet", "yên tĩnh", "静谧") : preset === "story" ? obsText(locale, "story", "ký sự", "叙事") : obsText(locale, "everything", "toàn bộ", "全部")}
                </button>
              ))}
              {autoPausePreset === "custom" && (
                <span data-testid="badge-auto-pause-custom" style={{ padding: "3px 6px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-tab-active-bg)", color: "var(--ttd-tab-active-fg)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}>
                  {obsText(locale, "Custom", "Tùy chỉnh", "自定义")}
                </span>
              )}
            </div>

            <div
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "space-between",
                gap: 8,
                fontSize: "var(--ttd-text-compact)",
              }}
            >
              <span>{obsText(locale, "Spoiler-safe duel headlines", "Ẩn kết quả đấu pháp đến khi xem", "防剧透斗法标题")}</span>
              <CapsuleSwitch
                checked={spoilerSafeDuels}
                onChange={onToggleSpoilerSafe}
                testId="toggle-spoiler-safe-duels"
                ariaLabel={obsText(locale, "Spoiler-safe duel headlines", "Ẩn kết quả đấu pháp đến khi xem", "防剧透斗法标题")}
                label={spoilerSafeDuels ? obsText(locale, "on", "bật", "开") : obsText(locale, "off", "tắt", "关")}
              />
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
                          <div
                            key={tr.key}
                            style={{
                              display: "flex",
                              alignItems: "center",
                              justifyContent: "space-between",
                              gap: 8,
                              fontSize: "var(--ttd-text-xs)",
                            }}
                          >
                            <span style={{ flex: 1, minWidth: 0 }}>{trLabel}</span>
                            <CapsuleSwitch
                              checked={enabled}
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
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    onClick={() => {
                      for (const tr of OBSERVER_AUTO_PAUSE_TRIGGERS) onToggleTrigger?.(tr.key, true);
                    }}
                  >
                    {obsText(locale, "Select All", "Chọn tất cả", "全选")}
                  </button>
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    onClick={() => {
                      for (const tr of OBSERVER_AUTO_PAUSE_TRIGGERS) onToggleTrigger?.(tr.key, false);
                    }}
                  >
                    {obsText(locale, "Clear All", "Bỏ chọn hết", "全不选")}
                  </button>
                  <button type="button" className="ttd-wood-btn" onClick={() => onChangePreset("story")}>
                    {obsText(locale, "Reset Defaults", "Mặc định", "恢复默认")}
                  </button>
                </div>
              </>
            )}
          </div>
        ) : tab === "ones_to_watch" ? (
          <div style={{ display: "flex", flexDirection: "column", gap: 8, padding: 6 }}>
            <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
              {obsText(
                locale,
                "Rising prodigies and sect contenders can be starred directly from Character Finder (F).",
                "Các thiên kiêu đang nổi có thể gắn sao theo dõi trực tiếp từ Tìm Nhân Vật (F).",
                "可在寻人录 (F) 中直接标星关注新晋天骄与宗门翘楚。",
              )}
            </p>
            {onOpenFinder !== undefined && (
              <button type="button" className="ttd-wood-btn" style={{ alignSelf: "flex-start" }} onClick={onOpenFinder}>
                {obsText(locale, "Open Character Finder (F)", "Mở Tìm Nhân Vật (F)", "打开寻人录 (F)")}
              </button>
            )}
          </div>
        ) : activeEntries.length === 0 ? (
          <div style={{ padding: 10, display: "flex", flexDirection: "column", gap: 6, color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-compact)" }}>
            <span>{obsText(locale, "No watched entries.", "Danh sách trống.", "暂无关注条目。")}</span>
            {tab === "npcs" && onOpenFinder !== undefined && (
              <button type="button" className="ttd-wood-btn" style={{ alignSelf: "flex-start" }} onClick={onOpenFinder}>
                {obsText(locale, "Browse Cultivators in Character Finder", "Tìm tu sĩ trong Tìm Nhân Vật", "前往寻人录挑选修士")}
              </button>
            )}
          </div>
        ) : (
          activeEntries.map((entry) => (
            <div
              key={entry.id}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 8,
                padding: "6px 8px",
                borderRadius: 2,
                backgroundColor: "var(--ttd-parchment-base)",
                border: "1px solid var(--ttd-sepia-line)",
              }}
            >
              {tab === "npcs" && (
                <img
                  src={entry.portraitUrl ?? "/assets/icons/ui/win_character.png"}
                  alt=""
                  width={42}
                  height={42}
                  style={{
                    flexShrink: 0,
                    borderRadius: 2,
                    objectFit: "cover",
                    objectPosition: "top center",
                    border: "1.5px solid var(--ttd-brass-bright)",
                    backgroundColor: "var(--ttd-lacquer-deep)",
                  }}
                />
              )}
              <div style={{ flex: 1, minWidth: 0 }}>
                <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                  {entry.name}
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{entry.subtitle}</div>
              </div>
              <div style={{ display: "inline-flex", alignItems: "center", gap: 4, flexShrink: 0 }}>
                {tab === "npcs" && onFollowEntity !== undefined && (
                  <button type="button" className="ttd-wood-btn" onClick={() => onFollowEntity(entry.id)}>
                    {obsText(locale, "Follow", "Theo", "跟随")}
                  </button>
                )}
                {onSelectEntity !== undefined && (
                  <button type="button" className="ttd-wood-btn" onClick={() => onSelectEntity(tab, entry.id)}>
                    {obsText(locale, "Inspect", "Xem", "查看")}
                  </button>
                )}
                {tab === "memorials" || onCycleStar === undefined ? (
                  <img
                    src={tab === "memorials" ? "/assets/icons/ui/badge_memorial_tablet.png" : entry.starLevel === 2 ? "/assets/icons/ui/badge_watch_star_double.png" : "/assets/icons/ui/badge_watch_star.png"}
                    alt=""
                    width={18}
                    height={18}
                  />
                ) : (
                  <button
                    type="button"
                    aria-label={obsText(locale, `Toggle star priority for ${entry.name}`, `Đổi mức ưu tiên cho ${entry.name}`, `切换 ${entry.name} 关注星级`)}
                    onClick={() => onCycleStar(tab, entry.id, entry.starLevel === 2 ? 1 : 2)}
                    style={{ display: "inline-flex", alignItems: "center", justifyContent: "center", padding: 2, border: "1px solid var(--ttd-sepia-line)", borderRadius: 2, backgroundColor: "var(--ttd-lacquer-header)", cursor: "pointer" }}
                  >
                    <img src={entry.starLevel === 2 ? "/assets/icons/ui/badge_watch_star_double.png" : "/assets/icons/ui/badge_watch_star.png"} alt="" width={16} height={16} />
                  </button>
                )}
                {onRemove !== undefined && (
                  <button
                    type="button"
                    aria-label={obsText(locale, `Remove ${entry.name} from watchlist`, `Bỏ ${entry.name} khỏi danh sách theo dõi`, `将 ${entry.name} 移出关注列表`)}
                    onClick={() => onRemove(tab, entry.id)}
                    style={{ border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-tab)", color: "var(--ttd-ink-dark)", borderRadius: 2, cursor: "pointer", padding: "2px 6px", fontWeight: 700 }}
                  >
                    ×
                  </button>
                )}
              </div>
            </div>
          ))
        )}
      </div>

      {/* Footer Hygiene Note */}
      <footer style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)", textAlign: "center", borderTop: "1px solid var(--ttd-brass-line)", paddingTop: 5 }}>
        {obsText(
          locale,
          "Watched lives keep their full chronicle without altering fate.",
          "Những sinh mệnh được theo dõi sẽ giữ trọn sử ký mà không can dự vào vận mệnh.",
          "被关注者将保留完整生平纪事，且不干涉其既定天命。",
        )}
      </footer>
    </section>
  );
}
