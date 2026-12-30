/**
 * Authentic v1 Song-Ming Rosewood top HUD bar (`01_map.png`, `V02` F-01..F-11, `IC-W20-06`).
 *
 * Displays all 5 v1 resource boxes: Spirit Stones (full plain+graded tooltip), Lifespan
 * (`→ character/lifespan`), Stacked Gold Cultivation (`→ character/cultivation`), Combat
 * Rating (`→ rankings`), and Sect Contribution (`→ sect` when in a sect), with
 * season-over-season `▲/▼` deltas, Music Player pill, Season & Year cartouche, and `[Wiki]`/`[Menu]`.
 */

import { useEffect, useMemo, useRef, useState, useSyncExternalStore, type CSSProperties, type ReactNode } from "react";
import type { CharacterView, ClientTransport, WorldSummaryView } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import { PSEUDO_LOCALE, pseudoTransform, type L10nStore } from "../../l10n/index.js";
import { InlineSymbol } from "../components/InlineSymbol.js";
import { buildAdvisorFoldSections, useMutedAlertKinds } from "../overlays/hud_advisor_alerts.js";
import { isSharedGameDataIndexing, subscribeSharedDataIndexing } from "../shell/shared_session.js";
import { buildInlineTooltip, useTooltipTrigger } from "../tooltip/use_tooltip_trigger.js";
import { AdvisorFoldPopover } from "./AdvisorFoldPopover.js";
import {
  formatNewsUnreadBadge,
  getNewsUnreadCount,
  subscribeNewsUnread,
  syncNewsUnreadFromSummary,
} from "./advisor_news_sync.js";
import {
  formatCultivationHud,
  formatDateLong,
  formatLifespanLeft,
  formatStoneCount,
  seasonIconUrl,
  type RealmCurveSpec,
} from "./hud_format.js";
import {
  buildFullSpiritStoneTooltip,
  formatHudDeltaBadge,
  stepTopHudTurn,
  ZERO_TOP_HUD_DELTAS,
  type TopHudDeltas,
  type TopHudTurnBaseline,
} from "./top_hud_helpers.js";
import { useActiveFullScreenKind } from "../shell/WindowHostFooterContext.js";
import { TOPBAR_ALERT_SLOT_ID } from "./AlertRow.js";

export interface TopHudBarProps {
  readonly transport: ClientTransport;
  readonly summary: WorldSummaryView | null;
  readonly player: CharacterView | null;
  /** False while `player` still lags the season shown by `summary`. */
  readonly playerSettled?: boolean;
  readonly realmSpecs: readonly RealmCurveSpec[];
  readonly activeLens: string;
  readonly locale: string;
  readonly statusMessage: string;
  readonly busy: boolean;
  readonly canImport: boolean;
  readonly devMode: boolean;
  readonly compact?: boolean;
  readonly outlinerOpen: boolean;
  readonly ledgerOpen: boolean;
  readonly observerMode?: boolean;
  readonly hideVitals?: boolean;
  readonly spiritStoneFormat?: string;
  readonly worldResetNonce?: number;
  readonly l10n?: L10nStore;
  readonly musicWidget?: ReactNode;
  readonly onToggleOutliner: () => void;
  readonly onToggleLedger: () => void;
  readonly onCycleLens: () => void;
  readonly onImportY200: () => void;
  readonly onOpenSettings: () => void;
  readonly onOpenGameMenu: () => void;
  readonly onOpenWiki?: () => void;
  readonly onOpenWindow?: (kind: string, subject?: string, section?: string) => void;
}

/**
 * True for a boot that is not a player's: the page URL asks for a developer (`?dev=1`) or automated-test (`?e2e=1`)
 * session, or there is no page at all (static render). The empty world then stays reachable: no auto-opened
 * Title Screen, and `btn-import-y200` is offered (`T-105`).
 */
export function isDevOrE2eBoot(search: string | null = typeof window !== "undefined" ? window.location.search : null): boolean {
  if (search === null) return true;
  const params = new URLSearchParams(search);
  return params.get("dev") === "1" || params.get("e2e") === "1";
}

const DEV_KV_STYLE: CSSProperties = { display: "inline-flex", alignItems: "center", gap: 4, whiteSpace: "nowrap" };
const DEV_LABEL_STYLE: CSSProperties = { color: "var(--ttd-bone-muted)", textTransform: "uppercase", letterSpacing: "0.04em" };
const DEV_VAL_STYLE: CSSProperties = { color: "var(--ttd-amber-wood)", fontWeight: 600 };

function deltaStyle(delta: number): CSSProperties {
  return {
    fontSize: "var(--ttd-text-xs)",
    fontWeight: 700,
    fontVariantNumeric: "tabular-nums",
    color: delta > 0 ? "var(--ttd-delta-pos-wood)" : "var(--ttd-delta-neg-wood)",
    marginLeft: 3,
    whiteSpace: "nowrap",
  };
}

function formatCount(value: number, locale: string): string {
  const tag = locale === "vi" ? "vi-VN" : locale === "zh_CN" ? "zh-CN" : "en-US";
  return value.toLocaleString(tag);
}

function SettingsIcon() {
  return (
    <svg width={14} height={14} viewBox="0 0 18 18" aria-hidden="true">
      <circle cx={9} cy={9} r={3} fill="none" stroke="currentColor" strokeWidth={1.6} />
      <path d="M9 2v2M9 14v2M2 9h2M14 9h2M4.1 4.1l1.4 1.4M12.5 12.5l1.4 1.4M13.9 4.1l-1.4 1.4M5.5 12.5l-1.4 1.4" stroke="currentColor" strokeWidth={1.6} strokeLinecap="round" />
    </svg>
  );
}

function OutlinerIcon() {
  return (
    <svg width={14} height={14} viewBox="0 0 18 18" aria-hidden="true">
      <rect x={2} y={3} width={14} height={12} rx={1.5} fill="none" stroke="currentColor" strokeWidth={1.5} />
      <line x1={9} y1={3} x2={9} y2={15} stroke="currentColor" strokeWidth={1.3} />
      <line x1={4.5} y1={6.5} x2={7} y2={6.5} stroke="currentColor" strokeWidth={1.2} />
      <line x1={4.5} y1={9.5} x2={7} y2={9.5} stroke="currentColor" strokeWidth={1.2} />
      <line x1={11} y1={6.5} x2={13.5} y2={6.5} stroke="currentColor" strokeWidth={1.2} />
      <line x1={11} y1={9.5} x2={13.5} y2={9.5} stroke="currentColor" strokeWidth={1.2} />
    </svg>
  );
}

function MenuIcon() {
  return (
    <svg width={20} height={20} viewBox="0 0 20 20" aria-hidden="true">
      <line x1={4} y1={5.5} x2={16} y2={5.5} stroke="currentColor" strokeWidth={2} strokeLinecap="round" />
      <circle cx={4} cy={5.5} r={1.3} fill="currentColor" /><circle cx={16} cy={5.5} r={1.3} fill="currentColor" />
      <line x1={4} y1={10} x2={16} y2={10} stroke="currentColor" strokeWidth={2} strokeLinecap="round" />
      <circle cx={4} cy={10} r={1.3} fill="currentColor" /><circle cx={16} cy={10} r={1.3} fill="currentColor" />
      <line x1={4} y1={14.5} x2={16} y2={14.5} stroke="currentColor" strokeWidth={2} strokeLinecap="round" />
      <circle cx={4} cy={14.5} r={1.3} fill="currentColor" /><circle cx={16} cy={14.5} r={1.3} fill="currentColor" />
    </svg>
  );
}

/** Single-row floating Song-Ming Rosewood top HUD bar with all 5 resource boxes & season deltas. */
export function TopHudBar({
  transport, summary, player, playerSettled = true, realmSpecs, activeLens, locale, statusMessage, busy, canImport,
  devMode, compact = false, outlinerOpen, ledgerOpen, observerMode = false, hideVitals = false,
  spiritStoneFormat = "plain", worldResetNonce = 0, musicWidget, onToggleOutliner, onToggleLedger,
  onCycleLens, onImportY200, onOpenSettings, onOpenGameMenu, onOpenWiki, onOpenWindow,
}: TopHudBarProps) {
  const worldLoaded = summary !== null && summary.living_count > 0;
  const dataIndexing = useSyncExternalStore(
    subscribeSharedDataIndexing,
    isSharedGameDataIndexing,
    isSharedGameDataIndexing,
  );
  const hasEmbodiedPlayer = summary !== null && summary.player_id !== null && summary.player_id.length > 0;
  const showMortalVitals = !observerMode && !hideVitals && hasEmbodiedPlayer;

  const stonesVal = player?.balance_lt ?? summary?.player_balance ?? 0;
  const lifespanLeftVal = player !== null ? Math.max(0, player.lifespan_max - player.age) : 0;
  const combatRatingVal = player?.combat_rating !== null && player?.combat_rating !== undefined ? Math.round(player.combat_rating) : 0;
  const sectContribStat = player?.stats.find((s) => s.key === "sect_contribution" || s.key === "contribution")?.total ?? 0;
  const inSect = player !== null && player.sect_id !== null && player.sect_id.length > 0;

  const overFullScreen = useActiveFullScreenKind() !== null;
  const absSeason = summary !== null ? summary.year * 4 + summary.season : 0;
  const playerId = summary?.player_id ?? "";

  const baselineRef = useRef<TopHudTurnBaseline | null>(null);
  const sfxSeasonRef = useRef<number | null>(null);
  const lastResetNonceRef = useRef(worldResetNonce);
  const [deltas, setDeltas] = useState<TopHudDeltas>(ZERO_TOP_HUD_DELTAS);
  const [advisorOpen, setAdvisorOpen] = useState(false);
  const newsUnreadCount = useSyncExternalStore(subscribeNewsUnread, getNewsUnreadCount, getNewsUnreadCount);

  useEffect(() => {
    syncNewsUnreadFromSummary(summary?.event_count ?? 0, worldLoaded, worldResetNonce);
  }, [summary?.event_count, worldLoaded, worldResetNonce]);

  useEffect(() => {
    if (!worldLoaded || observerMode) setAdvisorOpen(false);
  }, [observerMode, worldLoaded]);

  const advisorLang = locale === "vi" || locale === "zh_CN" || locale === PSEUDO_LOCALE ? locale : "en";
  const mutedAlertKinds = useMutedAlertKinds();
  const advisorCount = useMemo(() => {
    if (!worldLoaded || observerMode || player === null) return 0;
    return buildAdvisorFoldSections(advisorLang, player, summary?.advisor, mutedAlertKinds).reduce((acc, s) => acc + s.items.length, 0);
  }, [advisorLang, mutedAlertKinds, observerMode, player, summary?.advisor, worldLoaded]);
  const advisorBadgeText = formatNewsUnreadBadge(advisorCount + newsUnreadCount, 99);

  useEffect(() => {
    if (lastResetNonceRef.current !== worldResetNonce) {
      lastResetNonceRef.current = worldResetNonce;
      baselineRef.current = null;
      sfxSeasonRef.current = null;
    }
    if (worldLoaded && sfxSeasonRef.current !== null && sfxSeasonRef.current !== absSeason) playGameSfx("turn_settle");
    sfxSeasonRef.current = worldLoaded ? absSeason : null;
    const step = stepTopHudTurn(
      baselineRef.current,
      worldLoaded
        ? {
            playerId,
            absSeason,
            snap: { stones: stonesVal, lifespanLeft: lifespanLeftVal, combatRating: combatRatingVal, sectContribution: Math.round(sectContribStat) },
          }
        : null,
      playerSettled,
    );
    baselineRef.current = step.baseline;
    if (step.deltas !== null) setDeltas(step.deltas);
  }, [absSeason, combatRatingVal, lifespanLeftVal, playerId, playerSettled, sectContribStat, stonesVal, worldLoaded, worldResetNonce]);

  const stonesText = summary !== null ? formatStoneCount(stonesVal, locale, spiritStoneFormat) : "—";
  const life = player !== null ? formatLifespanLeft(player.age, player.lifespan_max, locale) : null;
  const cult = formatCultivationHud(player, realmSpecs, locale);
  const dateText = worldLoaded ? formatDateLong(summary.year, summary.season, locale) : "—";
  const seasonSrc = seasonIconUrl(summary?.season ?? 0);
  const isPseudo = locale === PSEUDO_LOCALE;
  const txBar = (en: string, vi: string, zh: string): string =>
    isPseudo ? pseudoTransform(en) : locale === "vi" ? vi : locale === "zh_CN" ? zh : en;
  const hudAria = txBar("Campaign World HUD", "Giao diện thế giới", "世界界面");
  const stonesLabel = txBar("Spirit Stones", "Linh thạch", "灵石");
  const lifespanLabel = txBar("Lifespan", "Thọ nguyên", "寿元");
  const ratingLabel = txBar("Combat Rating", "Chiến lực", "战力评级");
  const sectContribLabel = txBar("Sect Contribution", "Cống hiến tông môn", "宗门贡献");
  const lifespanDetail = player !== null ? `${Math.floor(player.age)} / ${Math.floor(player.lifespan_max)}` : lifespanLabel;

  const stonesTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:hud:stones",
    inlineFallback: buildInlineTooltip("ui:hud:stones", stonesLabel, buildFullSpiritStoneTooltip(stonesVal, locale, deltas.stones)),
    disabled: !showMortalVitals,
  });
  const lifespanTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:hud:lifespan",
    inlineFallback: buildInlineTooltip("ui:hud:lifespan", lifespanLabel, `${lifespanDetail} — ${txBar("Open Character → Lifespan", "Mở Nhân vật → Thọ nguyên", "打开人物 → 寿元")}`),
    disabled: !showMortalVitals,
  });
  const cultTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:hud:cultivation",
    inlineFallback: buildInlineTooltip("ui:hud:cultivation", txBar("Cultivation", "Tu vi", "修为"), `${cult.label}${cult.rateText ? ` (${cult.rateText})` : ""} — ${txBar("Open Character → Cultivation", "Mở Nhân vật → Tu vi", "打开人物 → 修为")}`),
    disabled: !showMortalVitals,
  });
  const ratingTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:hud:rating",
    inlineFallback: buildInlineTooltip("ui:hud:rating", ratingLabel, `${formatCount(combatRatingVal, locale)} — ${txBar("Open World Rankings", "Mở Bảng Xếp Hạng", "打开天骄榜")}`),
    disabled: !showMortalVitals,
  });
  const sectContribTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:hud:sect_contrib",
    inlineFallback: buildInlineTooltip("ui:hud:sect_contrib", sectContribLabel, `${player?.sect_name ?? ""} · ${formatCount(Math.round(sectContribStat), locale)} — ${txBar("Open Sect Hall", "Mở Tông Môn", "打开宗门")}`),
    disabled: !showMortalVitals || !inSect,
  });
  const dateTip = useTooltipTrigger<HTMLDivElement>({
    entityKey: "ui:hud:date",
    inlineFallback: buildInlineTooltip("ui:hud:date", dateText, statusMessage),
  });
  const outlinerTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:hud:outliner",
    inlineFallback: buildInlineTooltip("ui:hud:outliner", txBar("Outliner", "Sổ ghi nhớ", "速览"), txBar("Toggle Outliner (O)", "Sổ ghi nhớ (O)", "切换速览 (O)")),
    disabled: observerMode,
  });
  const advisorTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:hud:advisor_fold",
    inlineFallback: buildInlineTooltip(
      "ui:hud:advisor_fold",
      txBar("Cultivation Advisor", "Cố Vấn Tu Luyện", "修行参谋"),
      txBar(
        `${advisorCount} counsel alerts · ${newsUnreadCount} unread news`,
        `${advisorCount} cảnh báo cố vấn · ${newsUnreadCount} tin chưa đọc`,
        `${advisorCount} 条参谋提醒 · ${newsUnreadCount} 条未读邸报`,
      ),
    ),
    disabled: observerMode || !worldLoaded,
  });
  const settingsTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:hud:settings",
    inlineFallback: buildInlineTooltip("ui:hud:settings", txBar("Settings", "Cài đặt", "设置"), txBar(`Settings (${locale})`, `Cài đặt (${locale})`, `设置 (${locale})`)),
  });
  const wikiTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:hud:wiki",
    inlineFallback: buildInlineTooltip("ui:hud:wiki", txBar("Wiki", "Bách khoa", "百科"), txBar("Open Dao Codex / Wiki (F1)", "Mở Bách khoa (F1)", "打开百科 (F1)")),
  });
  const menuTip = useTooltipTrigger<HTMLButtonElement>({
    entityKey: "ui:hud:game_menu",
    inlineFallback: buildInlineTooltip("ui:hud:game_menu", txBar("Game Menu", "Thực đơn trò chơi", "菜单"), txBar("Game Menu (Esc)", "Thực đơn (Esc)", "菜单 (Esc)")),
  });

  const openVitalTarget = (kind: string, subject = "", section = ""): void => {
    if (onOpenWindow === undefined) return;
    playUiCue("button_click");
    onOpenWindow(kind, subject, section);
  };

  const stonesDeltaText = formatHudDeltaBadge(deltas.stones);
  const lifeDeltaText = formatHudDeltaBadge(deltas.lifespanLeft, "y");
  const ratingDeltaText = formatHudDeltaBadge(deltas.combatRating);
  const contribDeltaText = formatHudDeltaBadge(deltas.sectContribution);

  return (
    <>
      <header className={`ttd-topbar ${compact ? "ttd-topbar-compact" : ""}`} aria-label={hudAria} data-testid="top-hud-bar">
        {observerMode && <div id="ttd-topbar-observer-slot" className="ttd-topbar-observer-slot" data-testid="topbar-observer-slot" />}

        {showMortalVitals && (
          <div style={{ display: "flex", alignItems: "center", gap: 4, minWidth: 0, flexShrink: 1 }}>
            <button type="button" className="ttd-topbar-vital" {...stonesTip} onClick={() => openVitalTarget("inventory")}>
              <span className="ttd-topbar-socket" aria-hidden="true"><img src="/assets/icons/hud/res_linh_thach.png" alt="" /></span>
              <span data-testid="hud-stones">{stonesText}</span>
              {stonesDeltaText.length > 0 && <span style={deltaStyle(deltas.stones)} data-testid="hud-stones-delta">{stonesDeltaText}</span>}
            </button>

            <span className="ttd-topbar-divider" aria-hidden="true" />

            <button type="button" className="ttd-topbar-vital" {...lifespanTip} onClick={() => openVitalTarget("character", "", "lifespan")}>
              <span className="ttd-topbar-socket" aria-hidden="true"><img src="/assets/icons/hud/res_lifespan.png" alt="" /></span>
              <span data-testid="hud-lifespan" style={life?.severity === "urgent" ? { color: "var(--ttd-delta-neg-wood)" } : life?.severity === "warn" ? { color: "var(--ttd-amber-wood)" } : undefined}>
                {life !== null ? life.text : "—"}
              </span>
              {lifeDeltaText.length > 0 && <span style={deltaStyle(deltas.lifespanLeft)} data-testid="hud-lifespan-delta">{lifeDeltaText}</span>}
            </button>

            <span className="ttd-topbar-divider" aria-hidden="true" />

            <button type="button" className="ttd-topbar-vital ttd-topbar-vital-cult" {...cultTip} onClick={() => openVitalTarget("character", "", "cultivation")}>
              <span className="ttd-topbar-socket" aria-hidden="true"><img src="/assets/icons/hud/res_cultivation.png" alt="" /></span>
              <span className="ttd-topbar-cult-stack">
                <span className="ttd-topbar-cult-row">
                  <span className="ttd-topbar-cult-label" data-testid="hud-cultivation">
                    <span className="ttd-topbar-cult-rank">{cult.rankText}</span>
                    {player !== null && <span>{` ${cult.pct}%`}</span>}
                  </span>
                </span>
                {worldLoaded && (
                  <span className="ttd-topbar-cult-row" style={{ alignItems: "center" }}>
                  <span className="ttd-topbar-cult-track" role="progressbar" aria-label={cult.label} aria-valuenow={cult.pct} aria-valuemin={0} aria-valuemax={100}>
                    <span className="ttd-topbar-cult-fill" style={{ width: `${cult.pct}%` }} />
                  </span>
                  {cult.rateText.length > 0 && (
                    <span className="ttd-topbar-cult-rate">
                      <InlineSymbol id="trend_up" size={12} />
                      <span data-testid="hud-cultivation-rate">{cult.rateText}</span>
                    </span>
                  )}
                  </span>
                )}
              </span>
            </button>

            <span className="ttd-topbar-divider" aria-hidden="true" />

            <button type="button" className="ttd-topbar-vital" {...ratingTip} data-testid="btn-hud-rating" onClick={() => openVitalTarget("rankings")}>
              <span className="ttd-topbar-socket" aria-hidden="true"><img src="/assets/icons/ui/badge_combat_jian.png" alt="" /></span>
              <span data-testid="hud-combat-rating">{player?.combat_rating != null ? formatCount(combatRatingVal, locale) : "—"}</span>
              {ratingDeltaText.length > 0 && <span style={deltaStyle(deltas.combatRating)} data-testid="hud-rating-delta">{ratingDeltaText}</span>}
            </button>

            {inSect && (
              <>
                <span className="ttd-topbar-divider" aria-hidden="true" />
                <button type="button" className="ttd-topbar-vital" {...sectContribTip} data-testid="btn-hud-sect-contrib" onClick={() => openVitalTarget("sect", player.sect_id ?? "")}>
                  <span className="ttd-topbar-socket" aria-hidden="true"><img src="/assets/icons/ui/win_sect.png" alt="" /></span>
                  <span data-testid="hud-sect-contribution">{formatCount(Math.round(sectContribStat), locale)}</span>
                  {contribDeltaText.length > 0 && <span style={deltaStyle(deltas.sectContribution)} data-testid="hud-contrib-delta">{contribDeltaText}</span>}
                </button>
              </>
            )}
          </div>
        )}

        {!observerMode && <div id={TOPBAR_ALERT_SLOT_ID} className="ttd-topbar-alert-slot" data-testid="topbar-alert-slot" />}

        {(devMode || (!worldLoaded && isDevOrE2eBoot())) && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            style={{ minWidth: 140 }}
            disabled={busy || dataIndexing || !canImport}
            onClick={() => { playUiCue("button_click"); onImportY200(); }}
            data-testid="btn-import-y200"
          >
            {busy
              ? txBar("Importing…", "Đang nhập…", "正在导入…")
              : dataIndexing
                ? txBar("Indexing…", "Đang lập chỉ mục…", "正在索引…")
                : txBar("Import Y200 World", "Nhập thế giới Y200", "导入 Y200 世界")}
          </button>
        )}

        {musicWidget !== undefined && <div className="ttd-music-topbar">{musicWidget}</div>}

        <div className="ttd-topbar-cartouche" data-testid="stat-year-season" {...dateTip}>
          <img src={seasonSrc} alt="" width={28} height={28} style={{ objectFit: "contain", flexShrink: 0 }} />
          <span>{dateText}</span>
        </div>

        {!observerMode && worldLoaded && (
          <button
            type="button"
            className={`ttd-topbar-icon-btn ttd-topbar-micro-btn ${advisorOpen ? "ttd-btn-active" : ""}`}
            style={{ position: "relative" }}
            aria-label={txBar("Cultivation Advisor", "Cố Vấn Tu Luyện", "修行参谋")}
            aria-expanded={advisorOpen}
            {...advisorTip}
            data-testid="btn-toggle-advisor-fold"
            onClick={() => { playUiCue("button_click"); setAdvisorOpen((v) => !v); }}
          >
            <img src="/assets/icons/ui/seal_thien_dao.png" alt="" width={18} height={18} style={{ objectFit: "contain", display: "block" }} />
            {advisorBadgeText.length > 0 && (
              <span
                className="ttd-news-unread-badge"
                style={{ top: -4, right: -4 }}
                data-testid="topbar-advisor-badge"
              >
                {advisorBadgeText}
              </span>
            )}
          </button>
        )}

        {!observerMode && (
          <button type="button" className={`ttd-topbar-icon-btn ttd-topbar-micro-btn ${outlinerOpen ? "ttd-btn-active" : ""}`} aria-label={txBar("Outliner", "Sổ ghi nhớ", "速览")} aria-expanded={outlinerOpen} disabled={overFullScreen} {...outlinerTip} data-testid="btn-toggle-outliner-bar" onClick={() => { playUiCue("button_click"); onToggleOutliner(); }}>
            <OutlinerIcon />
          </button>
        )}

        <button type="button" className="ttd-topbar-icon-btn ttd-topbar-micro-btn" aria-label={txBar(`Settings (${locale})`, `Cài đặt (${locale})`, `设置 (${locale})`)} {...settingsTip} data-testid="btn-open-settings" onClick={() => { playUiCue("button_click"); onOpenSettings(); }}>
          <SettingsIcon />
        </button>

        <button type="button" className="ttd-topbar-icon-btn" aria-label={txBar("Wiki (F1)", "Bách khoa (F1)", "百科 (F1)")} {...wikiTip} data-testid="btn-open-wiki" onClick={() => { playUiCue("button_click"); if (onOpenWiki !== undefined) onOpenWiki(); else onOpenWindow?.("wiki"); }}>
          <img src="/assets/icons/ui/win_wiki.png" alt="" width={22} height={22} style={{ objectFit: "contain", display: "block" }} />
        </button>

        <button type="button" className="ttd-topbar-icon-btn" aria-label={txBar("Game Menu", "Thực đơn trò chơi", "菜单")} {...menuTip} data-testid="btn-open-game-menu" onClick={() => { playUiCue("button_click"); onOpenGameMenu(); }}>
          <MenuIcon />
        </button>

        {!devMode && (
          <div className="ttd-sr-only" aria-hidden="true">
            <span data-testid="hud-status">{statusMessage}</span>
            <span data-testid="stat-transport">{transport}</span>
            <span data-testid="stat-living">{summary !== null ? formatCount(summary.living_count, locale) : "—"}</span>
            <span data-testid="stat-provinces">{summary !== null ? formatCount(summary.province_count, locale) : "—"}</span>
            <span data-testid="stat-sects">{summary !== null ? formatCount(summary.sect_count, locale) : "—"}</span>
            <span data-testid="stat-ledger-gap">{summary !== null ? summary.money_ledger_gap.toExponential(1) : "—"}</span>
            <span data-testid="stat-sim-hash">{summary !== null ? summary.sim_hash : "—"}</span>
            <span data-testid="stat-map-lens">{activeLens}</span>
          </div>
        )}
      </header>

      {!observerMode && worldLoaded && (
        <AdvisorFoldPopover
          open={advisorOpen}
          player={player}
          advisor={summary?.advisor}
          newsUnreadCount={newsUnreadCount}
          locale={locale}
          devMode={devMode}
          {...(onOpenWindow !== undefined ? { onOpenWindow } : {})}
          onOpenNews={() => openVitalTarget("news")}
          onClose={() => setAdvisorOpen(false)}
        />
      )}

      {devMode && (
        <div className="ttd-dev-strip" data-testid="dev-telemetry-strip" role="status">
          <span style={DEV_KV_STYLE}><span style={DEV_LABEL_STYLE}>Status</span><span style={DEV_VAL_STYLE} data-testid="hud-status">{statusMessage}</span></span>
          <span style={DEV_KV_STYLE}><span style={DEV_LABEL_STYLE}>Transport</span><span style={DEV_VAL_STYLE} data-testid="stat-transport">{transport}</span></span>
          <span style={DEV_KV_STYLE}><span style={DEV_LABEL_STYLE}>Living</span><span style={DEV_VAL_STYLE} data-testid="stat-living">{summary !== null ? formatCount(summary.living_count, locale) : "—"}</span></span>
          <span style={DEV_KV_STYLE}><span style={DEV_LABEL_STYLE}>Provinces</span><span style={DEV_VAL_STYLE} data-testid="stat-provinces">{summary !== null ? formatCount(summary.province_count, locale) : "—"}</span></span>
          <span style={DEV_KV_STYLE}><span style={DEV_LABEL_STYLE}>Sects</span><span style={DEV_VAL_STYLE} data-testid="stat-sects">{summary !== null ? formatCount(summary.sect_count, locale) : "—"}</span></span>
          <span style={DEV_KV_STYLE}><span style={DEV_LABEL_STYLE}>Gap</span><span style={DEV_VAL_STYLE} data-testid="stat-ledger-gap">{summary !== null ? summary.money_ledger_gap.toExponential(1) : "—"}</span></span>
          <span style={DEV_KV_STYLE}><span style={DEV_LABEL_STYLE}>Hash</span><span style={DEV_VAL_STYLE} data-testid="stat-sim-hash">{summary !== null ? summary.sim_hash : "—"}</span></span>
          <span style={DEV_KV_STYLE}><span style={DEV_LABEL_STYLE}>Lens</span><span style={DEV_VAL_STYLE} data-testid="stat-map-lens">{activeLens}</span></span>
          <div style={{ marginLeft: "auto", display: "flex", gap: 6 }}>
            <button type="button" className="ttd-btn ttd-btn-compact" disabled={busy || summary === null} onClick={() => { playUiCue("button_click"); onCycleLens(); }} data-testid="btn-cycle-lens">Cycle Lens</button>
            <button type="button" className={`ttd-btn ttd-btn-compact ${ledgerOpen ? "ttd-btn-active" : ""}`} onClick={() => { playUiCue("button_click"); onToggleLedger(); }} data-testid="btn-toggle-ledger-bar">Ledger</button>
          </div>
        </div>
      )}
    </>
  );
}
