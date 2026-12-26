/**
 * Authentic v1 Song-Ming Rosewood top HUD bar (`01_map.png`).
 *
 * Shows ONLY clean player vitals (Spirit Stones, Lifespan, Realm/Cultivation bar),
 * the docked Music Player deck, full readable Season & Year plaque, and square
 * carved brass buttons for Outliner, Settings, and Game Menu.
 *
 * Dev telemetry (`transport`, `ledger_gap`, `sim_hash`, `provinces`, `sects`) stays
 * hidden inside `.ttd-sr-only` for screen readers & E2E verification, and expands into
 * a slim Rosewood strip strictly when `?dev=1` is present in the URL.
 */

import { useEffect, useRef, type CSSProperties, type ReactNode } from "react";
import type { CharacterView, ClientTransport, WorldSummaryView } from "@ttd/bridge-types";
import { playGameSfx, playUiCue } from "../../audio/index.js";
import { PSEUDO_LOCALE, pseudoTransform, type L10nStore } from "../../l10n/index.js";
import {
  formatCultivationHud,
  formatDateLong,
  formatLifespanLeft,
  formatStoneCount,
  seasonIconUrl,
  type RealmCurveSpec,
} from "./hud_format.js";

export interface TopHudBarProps {
  readonly transport: ClientTransport;
  readonly summary: WorldSummaryView | null;
  readonly player: CharacterView | null;
  readonly realmSpecs: readonly RealmCurveSpec[];
  readonly activeLens: string;
  readonly locale: string;
  readonly statusMessage: string;
  readonly busy: boolean;
  readonly canImport: boolean;
  readonly devMode: boolean;
  readonly outlinerOpen: boolean;
  readonly ledgerOpen: boolean;
  readonly observerMode?: boolean;
  readonly hideVitals?: boolean;
  readonly worldResetNonce?: number;
  readonly l10n?: L10nStore;
  readonly musicWidget?: ReactNode;
  readonly onToggleOutliner: () => void;
  readonly onToggleLedger: () => void;
  readonly onCycleLens: () => void;
  readonly onImportY200: () => void;
  readonly onOpenSettings: () => void;
  readonly onOpenGameMenu: () => void;
}

const VITAL_ICON_STYLE: CSSProperties = {
  width: 24,
  height: 24,
  objectFit: "contain",
  flexShrink: 0,
  filter: "drop-shadow(0 1px 2px var(--ttd-shadow))",
};

const CULT_TRACK_STYLE: CSSProperties = {
  width: 78,
  height: 7,
  borderRadius: 3,
  backgroundColor: "var(--ttd-recess)",
  border: "1px solid var(--ttd-brass-line)",
  overflow: "hidden",
  flexShrink: 0,
};

const DEV_KV_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 4,
  whiteSpace: "nowrap",
};

const DEV_LABEL_STYLE: CSSProperties = {
  color: "var(--ttd-bone-muted)",
  textTransform: "uppercase",
  letterSpacing: "0.04em",
};

const DEV_VAL_STYLE: CSSProperties = {
  color: "var(--ttd-amber-wood)",
  fontWeight: 600,
};

function formatCount(value: number, locale: string): string {
  const tag = locale === "vi" ? "vi-VN" : locale === "zh_CN" ? "zh-CN" : "en-US";
  return value.toLocaleString(tag);
}

function SettingsIcon() {
  return (
    <svg width={18} height={18} viewBox="0 0 18 18" aria-hidden="true">
      <circle cx={9} cy={9} r={3} fill="none" stroke="currentColor" strokeWidth={1.6} />
      <path
        d="M9 2v2M9 14v2M2 9h2M14 9h2M4.1 4.1l1.4 1.4M12.5 12.5l1.4 1.4M13.9 4.1l-1.4 1.4M5.5 12.5l-1.4 1.4"
        stroke="currentColor"
        strokeWidth={1.6}
        strokeLinecap="round"
      />
    </svg>
  );
}

function OutlinerIcon() {
  return (
    <svg width={18} height={18} viewBox="0 0 18 18" aria-hidden="true">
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
    <svg width={18} height={18} viewBox="0 0 18 18" aria-hidden="true">
      <line x1={3} y1={4.5} x2={15} y2={4.5} stroke="currentColor" strokeWidth={2} strokeLinecap="round" />
      <line x1={3} y1={9} x2={15} y2={9} stroke="currentColor" strokeWidth={2} strokeLinecap="round" />
      <line x1={3} y1={13.5} x2={15} y2={13.5} stroke="currentColor" strokeWidth={2} strokeLinecap="round" />
    </svg>
  );
}

/** Single-row carved Song-Ming Rosewood top HUD bar matching v1 `01_map.png`. */
export function TopHudBar({
  transport,
  summary,
  player,
  realmSpecs,
  activeLens,
  locale,
  statusMessage,
  busy,
  canImport,
  devMode,
  outlinerOpen,
  ledgerOpen,
  observerMode = false,
  hideVitals = false,
  worldResetNonce = 0,
  musicWidget,
  onToggleOutliner,
  onToggleLedger,
  onCycleLens,
  onImportY200,
  onOpenSettings,
  onOpenGameMenu,
}: TopHudBarProps) {
  const worldLoaded = summary !== null && summary.living_count > 0;
  const showMortalVitals = !observerMode && !hideVitals && !(worldLoaded && player === null);
  const prevTurnRef = useRef<{ year: number; season: number } | null>(null);
  const lastResetNonceRef = useRef(worldResetNonce);
  useEffect(() => {
    if (lastResetNonceRef.current !== worldResetNonce) {
      lastResetNonceRef.current = worldResetNonce;
      prevTurnRef.current = null;
    }
    if (worldLoaded && summary !== null) {
      const prev = prevTurnRef.current;
      if (prev !== null && (prev.year !== summary.year || prev.season !== summary.season)) {
        playGameSfx("turn_settle");
      }
      prevTurnRef.current = { year: summary.year, season: summary.season };
    } else {
      prevTurnRef.current = null;
    }
  }, [worldLoaded, worldResetNonce, summary?.year, summary?.season]);
  const stonesText =
    summary !== null ? formatStoneCount(player?.balance_lt ?? summary.player_balance, locale) : "—";
  const life =
    player !== null ? formatLifespanLeft(player.age, player.lifespan_max, locale) : null;
  const cult = formatCultivationHud(player, realmSpecs, locale);
  const dateText =
    summary !== null ? formatDateLong(summary.year, summary.season, locale) : "—";
  const seasonSrc = seasonIconUrl(summary?.season ?? 0);
  const isPseudo = locale === PSEUDO_LOCALE;
  const txBar = (en: string, vi: string, zh: string): string =>
    isPseudo ? pseudoTransform(en) : locale === "vi" ? vi : locale === "zh_CN" ? zh : en;
  const hudAria = txBar("Campaign World HUD", "Giao diện thế giới", "世界界面");

  return (
    <>
      <header
        className="ttd-topbar"
        aria-label={hudAria}
        data-testid="top-hud-bar"
      >
        {/* Left vitals cluster matching v1: Spirit Stones | Lifespan | Realm & Cultivation (hidden in Observer/post-death) */}
        {showMortalVitals && (
          <div style={{ display: "flex", alignItems: "center", gap: 8, minWidth: 0, flexShrink: 1 }}>
            <div className="ttd-topbar-vital" title={txBar("Spirit Stones", "Linh thạch", "灵石")}>
              <img src="/assets/icons/hud/res_linh_thach.png" alt="" style={VITAL_ICON_STYLE} />
              <span data-testid="hud-stones">{stonesText}</span>
            </div>

            <span className="ttd-topbar-divider" aria-hidden="true" />

            <div
              className="ttd-topbar-vital"
              title={
                player !== null
                  ? `${Math.floor(player.age)} / ${Math.floor(player.lifespan_max)}`
                  : txBar("Lifespan", "Thọ nguyên", "寿元")
              }
            >
              <img src="/assets/icons/hud/res_lifespan.png" alt="" style={VITAL_ICON_STYLE} />
              <span
                data-testid="hud-lifespan"
                style={
                  life?.severity === "urgent"
                    ? { color: "var(--ttd-delta-neg-wood)" }
                    : life?.severity === "warn"
                      ? { color: "var(--ttd-amber-wood)" }
                      : undefined
                }
              >
                {life !== null ? life.text : "—"}
              </span>
            </div>

            <span className="ttd-topbar-divider" aria-hidden="true" />

            <div
              className="ttd-topbar-vital"
              style={{ gap: 8, maxWidth: 360, overflow: "hidden" }}
              title={cult.label}
            >
              <img src="/assets/icons/hud/res_cultivation.png" alt="" style={VITAL_ICON_STYLE} />
              <span
                style={{ overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}
                data-testid="hud-cultivation"
              >
                {cult.label}
              </span>
              {worldLoaded && (
                <>
                  <span
                    style={CULT_TRACK_STYLE}
                    role="progressbar"
                    aria-label={cult.label}
                    aria-valuenow={cult.pct}
                    aria-valuemin={0}
                    aria-valuemax={100}
                  >
                    <span
                      style={{
                        display: "block",
                        width: `${cult.pct}%`,
                        height: "100%",
                        backgroundColor: "var(--ttd-cult-bar-fill)",
                      }}
                    />
                  </span>
                  {cult.deltaText.length > 0 && (
                    <span
                      style={{
                        fontSize: "var(--ttd-text-caption)",
                        color: "var(--ttd-delta-pos-wood)",
                        fontWeight: 600,
                      }}
                    >
                      ▲ {cult.deltaText}
                    </span>
                  )}
                </>
              )}
            </div>
          </div>
        )}

        {/* Center flexible gap showing the Song-Ming carved key-fret meander strip */}
        <div style={{ flex: 1, minWidth: 16 }} aria-hidden="true" />

        {/* Show load CTA cleanly only before a world is imported (or in ?dev=1) */}
        {(!worldLoaded || devMode) && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busy || !canImport}
            onClick={() => { playUiCue("button_click"); onImportY200(); }}
            data-testid="btn-import-y200"
          >
            {busy ? "..." : txBar("Import Y200 World", "Nhập thế giới Y200", "导入 Y200 世界")}
          </button>
        )}

        {/* Right-center docked Music Player deck matching v1 */}
        {musicWidget !== undefined && <div className="ttd-music-topbar">{musicWidget}</div>}

        {/* Season & Year Cartouche matching v1 */}
        <div
          className="ttd-topbar-cartouche"
          data-testid="stat-year-season"
          title={statusMessage}
        >
          <img
            src={seasonSrc}
            alt=""
            width={22}
            height={22}
            style={{ objectFit: "contain", flexShrink: 0 }}
          />
          <span>{dateText}</span>
        </div>

        {/* Square framed top-right control icons: Outliner, Settings, Game Menu */}
        <button
          type="button"
          className={`ttd-topbar-icon-btn ${outlinerOpen ? "ttd-btn-active" : ""}`}
          aria-label={txBar("Outliner", "Sổ ghi nhớ", "速览")}
          aria-expanded={outlinerOpen}
          title={txBar("Toggle Outliner (O)", "Sổ ghi nhớ (O)", "切换速览 (O)")}
          data-testid="btn-toggle-outliner-bar"
          onClick={() => { playUiCue("button_click"); onToggleOutliner(); }}
        >
          <OutlinerIcon />
        </button>

        <button
          type="button"
          className="ttd-topbar-icon-btn"
          aria-label={txBar(`Settings (${locale})`, `Cài đặt (${locale})`, `设置 (${locale})`)}
          title={txBar(`Settings (${locale})`, `Cài đặt (${locale})`, `设置 (${locale})`)}
          data-testid="btn-open-settings"
          onClick={() => { playUiCue("button_click"); onOpenSettings(); }}
        >
          <SettingsIcon />
        </button>

        <button
          type="button"
          className="ttd-topbar-icon-btn"
          aria-label={txBar("Game Menu", "Thực đơn trò chơi", "菜单")}
          title={txBar("Game Menu (Esc)", "Thực đơn (Esc)", "菜单 (Esc)")}
          data-testid="btn-open-game-menu"
          onClick={() => { playUiCue("button_click"); onOpenGameMenu(); }}
        >
          <MenuIcon />
        </button>

        {/* Hidden screen-reader / E2E telemetry metadata (zero visual clutter in player view) */}
        {!devMode && (
          <div className="ttd-sr-only" aria-hidden="true">
            <span data-testid="hud-status">{statusMessage}</span>
            <span data-testid="stat-transport">{transport}</span>
            <span data-testid="stat-living">
              {summary !== null ? formatCount(summary.living_count, locale) : "—"}
            </span>
            <span data-testid="stat-provinces">
              {summary !== null ? formatCount(summary.province_count, locale) : "—"}
            </span>
            <span data-testid="stat-sects">
              {summary !== null ? formatCount(summary.sect_count, locale) : "—"}
            </span>
            <span data-testid="stat-ledger-gap">
              {summary !== null ? summary.money_ledger_gap.toExponential(1) : "—"}
            </span>
            <span data-testid="stat-sim-hash">
              {summary !== null ? summary.sim_hash : "—"}
            </span>
            <span data-testid="stat-map-lens">{activeLens}</span>
          </div>
        )}
      </header>

      {/* Collapsible Developer Telemetry Strip — rendered ONLY when ?dev=1 */}
      {devMode && (
        <div className="ttd-dev-strip" data-testid="dev-telemetry-strip" role="status">
          <span style={DEV_KV_STYLE}>
            <span style={DEV_LABEL_STYLE}>Status</span>
            <span style={DEV_VAL_STYLE} data-testid="hud-status">{statusMessage}</span>
          </span>
          <span style={DEV_KV_STYLE}>
            <span style={DEV_LABEL_STYLE}>Transport</span>
            <span style={DEV_VAL_STYLE} data-testid="stat-transport">{transport}</span>
          </span>
          <span style={DEV_KV_STYLE}>
            <span style={DEV_LABEL_STYLE}>Living</span>
            <span style={DEV_VAL_STYLE} data-testid="stat-living">
              {summary !== null ? formatCount(summary.living_count, locale) : "—"}
            </span>
          </span>
          <span style={DEV_KV_STYLE}>
            <span style={DEV_LABEL_STYLE}>Provinces</span>
            <span style={DEV_VAL_STYLE} data-testid="stat-provinces">
              {summary !== null ? formatCount(summary.province_count, locale) : "—"}
            </span>
          </span>
          <span style={DEV_KV_STYLE}>
            <span style={DEV_LABEL_STYLE}>Sects</span>
            <span style={DEV_VAL_STYLE} data-testid="stat-sects">
              {summary !== null ? formatCount(summary.sect_count, locale) : "—"}
            </span>
          </span>
          <span style={DEV_KV_STYLE}>
            <span style={DEV_LABEL_STYLE}>Gap</span>
            <span style={DEV_VAL_STYLE} data-testid="stat-ledger-gap">
              {summary !== null ? summary.money_ledger_gap.toExponential(1) : "—"}
            </span>
          </span>
          <span style={DEV_KV_STYLE}>
            <span style={DEV_LABEL_STYLE}>Hash</span>
            <span style={DEV_VAL_STYLE} data-testid="stat-sim-hash">
              {summary !== null ? summary.sim_hash : "—"}
            </span>
          </span>
          <span style={DEV_KV_STYLE}>
            <span style={DEV_LABEL_STYLE}>Lens</span>
            <span style={DEV_VAL_STYLE} data-testid="stat-map-lens">{activeLens}</span>
          </span>
          <div style={{ marginLeft: "auto", display: "flex", gap: 6 }}>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={busy || summary === null}
              onClick={() => { playUiCue("button_click"); onCycleLens(); }}
              data-testid="btn-cycle-lens"
            >
              Cycle Lens
            </button>
            <button
              type="button"
              className={`ttd-btn ttd-btn-compact ${ledgerOpen ? "ttd-btn-active" : ""}`}
              onClick={() => { playUiCue("button_click"); onToggleLedger(); }}
              data-testid="btn-toggle-ledger-bar"
            >
              Ledger
            </button>
          </div>
        </div>
      )}
    </>
  );
}
