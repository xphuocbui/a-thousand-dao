/**
 * v1 `493px` Dark-Rosewood Observer Watchlist & Auto-Pause Popover (`V19` WL-01..WL-04, Wave 25E Parity).
 *
 * - 7 icon-bearing dark-wood tabs (`Cultivators`, `Sects`, `Places`, `Dramas`, `Memorials`, `Ones to Watch`, `Auto-Pause`)
 * - Accent-folding Vietnamese search via `fold()`
 * - Busy header banner + mutator locking during season advance
 * - Rich `Ones to Watch`, `Dramas`, and `Memorials` tabs via `observer_watchlist_tabs.tsx`
 * - NPC rows: `(Prior Host)` tag, goal pill, labeled `Pause`/`Notify` priority toggle
 * - Auto-Pause: exact `"Story (Default)"` preset label, 3 `TRIGGER_GROUPS`, `CapsuleSwitch` toggles
 */

import { useEffect, useRef, useState, type CSSProperties } from "react";
import type {
  AutoPauseConfig,
  ObserverPausePacingMetaDto,
  ObserverRunUntilStateDto,
  ObserverWatchlistItemDto,
  ObserverWatchlistRefillDto,
} from "@ttd/bridge-types";
import { PSEUDO_LOCALE, pseudoTransform } from "../../l10n/index.js";
import { fold } from "../../l10n/text_norm.js";
import { CapsuleSwitch } from "../components/CapsuleSwitch.js";
import {
  type AutoPausePresetId,
  type AutoPauseTriggerKey,
  type NamedAutoPausePresetId,
} from "../overlays/observer_auto_pause_presets.js";
import { projectHeadlineDramas } from "../overlays/observer_hud_projections.js";
import {
  isCoveredByHigherSurface,
  isImeComposingEvent,
  isTextInputActive,
  isTopHudPopoverEsc,
  registerHudPopoverEsc,
} from "../input/input_guards.js";
import { UncontrolledTextInput } from "../input/UncontrolledTextInput.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../tooltip/use_tooltip_trigger.js";
import { dispatchWindowCommand, formatUserCommandError } from "../components/window_runtime.js";
import { buildDismissWatchlistRefillCommand, dispatchObserverMiscOp } from "./observer_clock_run_until.js";
import { useWatchlistMaxHeight } from "./observer_dock_hooks.js";
import {
  mergeDramaEntries,
  mergeMemorialEntries,
  resolveWatchedDramaUsage,
  toObserverLang,
  useObserverDashboard,
} from "./observer_live_data.js";
import { ObserverPacingSummaryStrip, ObserverWatchlistRefillPanel } from "./ObserverRefillSection.js";
import { WatchStarButton, WatchStarLegend, watchStarMeta } from "./observer_star_semantics.js";
import { WatchlistAutoPauseTab } from "./observer_watchlist_autopause.js";
import {
  WatchlistDramasTab,
  WatchlistMemorialsTab,
  WatchlistOnesToWatchTab,
  type OneToWatchEntry,
  type WatchlistEntry,
} from "./observer_watchlist_tabs.js";

export type { OneToWatchEntry, WatchlistEntry };

function obsText(locale: string, en: string, vi: string, zh: string): string {
  if (locale === PSEUDO_LOCALE) return pseudoTransform(en);
  if (locale === "vi") return vi;
  if (locale === "zh_CN") return zh;
  return en;
}

export type WatchlistTabId = "npcs" | "sects" | "places" | "arcs" | "memorials" | "ones_to_watch" | "auto_pause";

export interface ObserverWatchlistPopoverProps {
  readonly open: boolean;
  readonly npcs: readonly WatchlistEntry[];
  readonly sects: readonly WatchlistEntry[];
  readonly places?: readonly WatchlistEntry[];
  readonly arcs: readonly WatchlistEntry[];
  readonly memorials: readonly WatchlistEntry[];
  readonly onesToWatch?: readonly OneToWatchEntry[];
  readonly headlineDramas?: readonly ObserverWatchlistItemDto[];
  readonly refillSuggestions?: readonly ObserverWatchlistRefillDto[];
  readonly pausePacing?: ObserverPausePacingMetaDto | null;
  readonly runUntilState?: ObserverRunUntilStateDto | null;
  readonly autoPausePreset: AutoPausePresetId;
  readonly autoPauseConfig?: AutoPauseConfig | null;
  readonly spoilerSafeDuels: boolean;
  readonly busy?: boolean;
  readonly locale?: string;
  readonly onChangePreset: (preset: NamedAutoPausePresetId) => void;
  readonly onToggleTrigger?: (key: AutoPauseTriggerKey, enabled: boolean) => void;
  readonly onToggleSpoilerSafe: (enabled: boolean) => void;
  readonly onCycleStar?: (kind: string, id: string, nextStar: 1 | 2) => void;
  readonly onToggleWatchPerson?: (pid: string, watched: boolean) => void;
  readonly onWatchAllLeads?: (pids: readonly string[]) => void;
  readonly onLocatePlace?: (placeId: string) => void;
  readonly onRemove?: (kind: string, id: string) => void;
  readonly onSelectEntity?: (kind: string, id: string) => void;
  readonly onFollowEntity?: (id: string) => void;
  readonly onOpenFinder?: () => void;
  readonly onClose: () => void;
}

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
  arcs: baseArcs,
  memorials: baseMemorials,
  onesToWatch = [],
  headlineDramas: headlineDramasProp,
  refillSuggestions: refillSuggestionsProp,
  pausePacing: pausePacingProp,
  runUntilState: runUntilStateProp,
  autoPausePreset,
  autoPauseConfig = null,
  spoilerSafeDuels,
  busy = false,
  locale = "en",
  onChangePreset,
  onToggleTrigger,
  onToggleSpoilerSafe,
  onCycleStar,
  onToggleWatchPerson,
  onWatchAllLeads,
  onLocatePlace,
  onRemove,
  onSelectEntity,
  onFollowEntity,
  onOpenFinder,
  onClose,
}: ObserverWatchlistPopoverProps) {
  const [tab, setTab] = useState<WatchlistTabId>("npcs");
  const [searchText, setSearchText] = useState("");
  const [dismissedRefillIds, setDismissedRefillIds] = useState<ReadonlySet<string>>(() => new Set());
  const lang = toObserverLang(locale);
  const dashboard = useObserverDashboard(open);
  const popoverRef = useRef<HTMLElement | null>(null);
  const maxHeightPx = useWatchlistMaxHeight(open, popoverRef);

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

  const mergedArcs = mergeDramaEntries(baseArcs, dashboard);
  const headlineDramas =
    headlineDramasProp && headlineDramasProp.length > 0
      ? headlineDramasProp.slice(0, 5)
      : projectHeadlineDramas(dashboard);
  const headlineById = new Map(headlineDramas.map((h) => [h.id, h]));
  const arcs: readonly WatchlistEntry[] = mergedArcs.map((entry) => {
    const h = headlineById.get(entry.id);
    if (h === undefined) return entry;
    return {
      ...entry,
      ...(typeof h.headline_rank === "number" ? { headlineRank: h.headline_rank } : {}),
      ...(h.is_headline !== undefined && h.is_headline !== null ? { isHeadline: h.is_headline } : {}),
      ...(typeof h.drama_score === "number" ? { dramaScore: h.drama_score } : {}),
    };
  });
  const memorials = mergeMemorialEntries(baseMemorials, dashboard);
  const dramaUsage = resolveWatchedDramaUsage(arcs, dashboard);
  const activeRefills = (refillSuggestionsProp ?? dashboard?.watchlist_refill_suggestions ?? []).filter(
    (r) => !dismissedRefillIds.has(r.fallen_person_id),
  );
  const watchedPersonIds = new Set(npcs.map((n) => n.id));
  const livePacing = pausePacingProp ?? dashboard?.pause_pacing ?? null;
  const liveRunUntil = runUntilStateProp ?? dashboard?.run_until ?? null;
  const handleToggleWatchArc = (arcId: string, watched: boolean): void => {
    void dispatchWindowCommand({ kind: "observer_watch", watch_kind: "arc", target_id: arcId, watched }).then((res) => {
      if (!res.ok) window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "warning", title: formatUserCommandError(res, lang) } }));
    });
  };
  const handleWatchRefillCandidate = (personId: string): void => {
    if (onToggleWatchPerson !== undefined) {
      onToggleWatchPerson(personId, true);
      return;
    }
    void dispatchWindowCommand({ kind: "observer_watch", watch_kind: "person", target_id: personId, watched: true }).then((res) => {
      if (!res.ok) window.dispatchEvent(new CustomEvent("ttd:toast", { detail: { kind: "warning", title: formatUserCommandError(res, lang) } }));
    });
  };
  const handleDismissRefill = (fallenPersonId: string): void => {
    setDismissedRefillIds((prev) => new Set(prev).add(fallenPersonId));
    dispatchObserverMiscOp(buildDismissWatchlistRefillCommand(fallenPersonId), locale);
  };
  const listByTab = { npcs, sects, places, arcs, memorials } as const;
  const queryFolded = fold(searchText);
  const filterList = (list: readonly WatchlistEntry[]): readonly WatchlistEntry[] =>
    queryFolded.length === 0
      ? list
      : list.filter((e) => fold(`${e.name} ${e.subtitle} ${e.goalText ?? ""}`).includes(queryFolded));

  const activeEntries =
    tab === "auto_pause" || tab === "ones_to_watch" || tab === "arcs" || tab === "memorials"
      ? []
      : filterList(listByTab[tab]);
  const filteredMemorials = filterList(memorials);

  const tabs: readonly { readonly id: WatchlistTabId; readonly label: string; readonly icon: string }[] = [
    { id: "npcs", label: `${obsText(locale, "Cultivators", "Nhân vật", "修士")} (${npcs.length}/32)`, icon: "/assets/icons/ui/win_character.png" },
    { id: "sects", label: `${obsText(locale, "Sects", "Tông môn", "宗门")} (${sects.length}/8)`, icon: "/assets/icons/ui/win_sect.png" },
    { id: "places", label: `${obsText(locale, "Places", "Địa danh", "地点")} (${places.length})`, icon: "/assets/icons/ui/win_places.png" },
    { id: "arcs", label: `${obsText(locale, "Dramas", "Biến cố", "事变")} (${dramaUsage.count}/${dramaUsage.cap})`, icon: "/assets/icons/ui/medallion_drama_climax.png" },
    { id: "memorials", label: `${obsText(locale, "Memorials", "Bia tưởng", "碑林")} (${memorials.length}/64)`, icon: "/assets/icons/ui/badge_memorial_tablet.png" },
    { id: "ones_to_watch", label: obsText(locale, "Ones to Watch", "Đáng chú ý", "值得关注"), icon: "/assets/icons/ui/badge_watch_star.png" },
    { id: "auto_pause", label: obsText(locale, "Auto-Pause", "Tự dừng", "自动暂停"), icon: "/assets/icons/ui/badge_auto_pause_gear.png" },
  ];

  const refillBanner = (
    <ObserverWatchlistRefillPanel
      refills={activeRefills}
      watchedPersonIds={watchedPersonIds}
      busy={busy}
      locale={locale}
      onWatchCandidate={handleWatchRefillCandidate}
      {...(onSelectEntity !== undefined ? { onInspectPerson: (pid) => onSelectEntity("npcs", pid) } : {})}
      onDismissRefill={handleDismissRefill}
    />
  );

  const busyHint = obsText(locale, "Finishing current season...", "Đang hoàn tất mùa hiện tại...", "正在结算本季...");

  return (
    <section
      ref={popoverRef}
      data-testid="observer-watchlist-popover"
      role="dialog"
      aria-label={obsText(locale, "Observer Watchlist & Fate Threads", "Danh sách theo dõi & Duyên phận", "观想关注列表")}
      style={{
        width: "min(493px, calc(100vw - 24px))",
        maxHeight: maxHeightPx ?? "calc(100vh - 220px)",
        boxSizing: "border-box",
        overflow: "hidden",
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

      {busy && (
        <div
          data-testid="watchlist-busy-banner"
          role="status"
          style={{
            padding: "4px 8px",
            borderRadius: 2,
            backgroundColor: "var(--ttd-lacquer-header)",
            border: "1px solid var(--ttd-brass-bright)",
            color: "var(--ttd-gold-tab)",
            fontSize: "var(--ttd-text-xs)",
            fontWeight: 600,
          }}
        >
          {busyHint}
        </div>
      )}

      {/* Icon-Bearing Dark-Wood Tabs */}
      <div className="ttd-tab-bar" role="tablist">
        {tabs.map((t) => (
          <button
            key={t.id}
            type="button"
            role="tab"
            aria-selected={tab === t.id}
            data-testid={`watchlist-tab-${t.id}`}
            className={`ttd-v1-tab ${tab === t.id ? "ttd-v1-tab-active" : ""}`}
            style={{ minHeight: 26, padding: "2px 7px", fontSize: "var(--ttd-text-xs)" }}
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
          <UncontrolledTextInput
            type="search"
            syncValue={searchText}
            onRawInput={setSearchText}
            placeholder={obsText(locale, "Filter watched names or titles...", "Lọc tên hoặc danh hiệu (không cần dấu)...", "筛选关注姓名或称号...")}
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
        className="ttd-v1-inset ttd-parchment-window"
        style={{
          flex: 1,
          minHeight: 0,
          overflowY: "auto",
          padding: 8,
          display: "flex",
          flexDirection: "column",
          gap: 6,
        }}
      >
        {tab === "auto_pause" ? (
          <>
            <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, fontSize: "var(--ttd-text-compact)" }}>
              <span>{obsText(locale, "Spoiler-safe duel headlines", "Ẩn kết quả đấu pháp đến khi xem", "防剧透斗法标题")}</span>
              <CapsuleSwitch
                checked={spoilerSafeDuels}
                disabled={busy}
                onChange={onToggleSpoilerSafe}
                testId="toggle-spoiler-safe-duels"
                ariaLabel={obsText(locale, "Spoiler-safe duel headlines", "Ẩn kết quả đấu pháp đến khi xem", "防剧透斗法标题")}
                label={spoilerSafeDuels ? obsText(locale, "on", "bật", "开") : obsText(locale, "off", "tắt", "关")}
              />
            </div>
            <WatchStarLegend lang={lang} />
            <ObserverPacingSummaryStrip pausePacing={livePacing} runUntil={liveRunUntil} locale={locale} />
            <WatchlistAutoPauseTab
              autoPausePreset={autoPausePreset}
              autoPauseConfig={autoPauseConfig}
              busy={busy}
              busyHint={busyHint}
              locale={locale}
              onChangePreset={onChangePreset}
              {...(onToggleTrigger !== undefined ? { onToggleTrigger } : {})}
            />
          </>
        ) : tab === "ones_to_watch" ? (
          <WatchlistOnesToWatchTab
            entries={onesToWatch}
            searchFolded={queryFolded}
            busy={busy}
            locale={locale}
            {...(onSelectEntity !== undefined ? { onInspect: (pid) => onSelectEntity("npcs", pid) } : {})}
            {...(onToggleWatchPerson !== undefined ? { onToggleWatch: onToggleWatchPerson } : {})}
            {...(onOpenFinder !== undefined ? { onOpenFinder } : {})}
          />
        ) : tab === "arcs" ? (
          <WatchlistDramasTab
            arcs={arcs}
            headlineDramas={headlineDramas}
            usage={dramaUsage}
            searchFolded={queryFolded}
            busy={busy}
            locale={locale}
            {...(onSelectEntity !== undefined ? { onSelectEntity } : {})}
            {...(onCycleStar !== undefined ? { onCycleStar: (arcId, nextStar) => onCycleStar("arcs", arcId, nextStar) } : {})}
            {...(onWatchAllLeads !== undefined ? { onWatchAllLeads } : {})}
            {...(onLocatePlace !== undefined ? { onLocatePlace } : {})}
            onToggleWatchArc={handleToggleWatchArc}
          />
        ) : tab === "memorials" ? (
          <>
            {refillBanner}
            <WatchlistMemorialsTab
              memorials={filteredMemorials}
              busy={busy}
              locale={locale}
              {...(onSelectEntity !== undefined ? { onSelectEntity } : {})}
              {...(onRemove !== undefined ? { onRemove } : {})}
            />
          </>
        ) : activeEntries.length === 0 ? (
          <>
            {tab === "npcs" && refillBanner}
            <div style={{ padding: 10, display: "flex", flexDirection: "column", gap: 6, color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-compact)" }}>
              <span>{obsText(locale, "No watched entries.", "Danh sách trống.", "暂无关注条目。")}</span>
              {tab === "npcs" && onOpenFinder !== undefined && (
                <button type="button" className="ttd-wood-btn" style={{ alignSelf: "flex-start" }} onClick={onOpenFinder}>
                  {obsText(locale, "Browse Cultivators in Character Finder", "Tìm tu sĩ trong Tìm Nhân Vật", "前往寻人录挑选修士")}
                </button>
              )}
            </div>
          </>
        ) : (
          <>
            {tab === "npcs" && refillBanner}
            {activeEntries.map((entry) => (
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
                <div style={{ display: "flex", alignItems: "center", gap: 4, flexWrap: "wrap" }}>
                  <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    {entry.name}
                  </span>
                  {tab === "npcs" && entry.isPriorHost && (
                    <span
                      data-testid={`watchlist-prior-host-${entry.id}`}
                      style={{ padding: "0 4px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-tab-active-bg)", color: "var(--ttd-tab-active-fg)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}
                    >
                      {obsText(locale, "(Prior Host)", "(Tiền thân)", "（前宿）")}
                    </span>
                  )}
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{entry.subtitle}</div>
                {tab === "npcs" && entry.goalText && (
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", marginTop: 1 }}>
                    {entry.goalText}
                  </div>
                )}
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
                {onCycleStar === undefined ? (
                  <img
                    src={watchStarMeta(entry.starLevel, lang).icon}
                    alt={watchStarMeta(entry.starLevel, lang).label}
                    width={18}
                    height={18}
                  />
                ) : (
                  <WatchStarButton id={entry.id} name={entry.name} star={entry.starLevel} busy={busy} lang={lang} onCycle={(next) => onCycleStar(tab, entry.id, next)} />
                )}
                {onRemove !== undefined && (
                  <span style={{ display: "inline-flex" }} {...(busy ? createTooltipTriggerProps<HTMLSpanElement>({ entityKey: "ui:watchlist:busy", inlineFallback: buildInlineTooltip("ui:watchlist:busy", busyHint, busyHint) }) : {})}>
                    <button
                      type="button"
                      disabled={busy}
                      aria-label={obsText(locale, `Remove ${entry.name} from watchlist`, `Bỏ ${entry.name} khỏi danh sách theo dõi`, `将 ${entry.name} 移出关注列表`)}
                      onClick={() => onRemove(tab, entry.id)}
                      style={{ border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-tab)", color: "var(--ttd-ink-dark)", borderRadius: 2, cursor: busy ? "not-allowed" : "pointer", padding: "2px 6px", fontWeight: 700, opacity: busy ? 0.55 : 1 }}
                    >
                      ×
                    </button>
                  </span>
                )}
              </div>
            </div>
            ))}
          </>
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
