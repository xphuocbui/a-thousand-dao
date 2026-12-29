/**
 * Title Landing view (`view === "title"`) and carved plaque choice sections
 * (`TitleOriginCards`, `TitleRootCards`, `TitlePresetCards`) for `TitleNewGameModal.tsx`
 * (`V20` M-TG-01..05). Keeps `TitleNewGameModal.tsx` strictly <= 600 LOC.
 * Named exports only so `overlay_registry.ts` skips this helper file.
 */

import type { CSSProperties } from "react";
import type { TitleStateView } from "@ttd/bridge-types";
import { playUiCue } from "../../audio/index.js";
import {
  InlineSymbol,
  SpiritStoneAmount,
  formatSeason,
  resolveElementIcon,
  uiText,
  type UiLang,
} from "../components/index.js";
import { formatSlotRealmLabel, type SaveSlotCardMeta } from "./GameMenuSaveList.js";
import { STORYTELLER_PRESETS, normalizeStorytellerPresetId } from "./storyteller_presets.js";

interface OriginRichMeta {
  readonly diffEn: string;
  readonly diffVi: string;
  readonly diffZh: string;
  readonly startStones: number;
  readonly stipendPerYear?: number;
  readonly bullets: readonly (readonly [string, string, string])[];
}

const ORIGIN_RICH_META: Readonly<Record<string, OriginRichMeta>> = {
  tan_tu: {
    diffEn: "Hardest · Rogue underdog",
    diffVi: "Khó nhất · Tán tu tự do",
    diffZh: "最难 · 孤身散修",
    startStones: 30,
    bullets: [
      ["2 Qi-Gathering Herbs", "2 Ngưng Khí Thảo", "2 株凝气草"],
      ["+5 Fortune", "+5 Khí Vận", "+5 气运"],
      ["Yellow-grade manual · No sect", "Công pháp Hoàng giai · Không tông môn", "黄阶功法 · 无宗门"],
    ],
  },
  tong_mon: {
    diffEn: "Guided · Sect stipend & missions",
    diffVi: "Dễ khởi đầu · Bổng lộc & nhiệm vụ tông",
    diffZh: "引导开局 · 宗门俸禄与任务",
    startStones: 65,
    stipendPerYear: 18,
    bullets: [
      ["1 Qi-Gathering Herb", "1 Ngưng Khí Thảo", "1 株凝气草"],
      ["Mystic-grade manual", "Công pháp Huyền giai", "玄阶功法"],
      ["Outer Sect Disciple", "Đệ tử Ngoại Môn", "宗门外门弟子"],
    ],
  },
  gia_toc: {
    diffEn: "Prosperous · Clan wealth & herbs",
    diffVi: "Sung túc · Gia sản & dược điền",
    diffZh: "丰厚开局 · 世家灵石与药田",
    startStones: 120,
    bullets: [
      ["2 Qi-Gathering Herbs (1 yr) + 1 Essence Ginseng (8 yr)", "2 Ngưng Khí Thảo (1 năm) + 1 Hoàng Tinh Sâm (8 năm)", "2 株凝气草（1年）+ 1 株黄精参（8年）"],
      ["Yellow-grade manual", "Công pháp Hoàng giai", "黄阶功法"],
      ["Clan family ties", "Quan hệ gia tộc", "世家血脉羁绊"],
    ],
  },
};

export interface TitleLandingPageProps {
  readonly lang: UiLang;
  readonly data: TitleStateView | null;
  readonly busy: boolean;
  /** Newest persisted save, offered as the cold-boot Continue while no world is live (`T-105`). */
  readonly latestSave?: SaveSlotCardMeta | null;
  readonly hasDesktopQuit: boolean;
  readonly onContinue: () => void;
  readonly onNewLife: () => void;
  readonly onLoadGame: () => void;
  readonly onOpenCodex: () => void;
  readonly onChangeLocale: (locale: "en" | "vi" | "zh_CN") => void;
  readonly onOpenSettings: () => void;
  readonly onQuitDesktop: () => void;
}

export const TITLE_SECTION_LABEL_STYLE: CSSProperties = {
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 700,
  color: "var(--ttd-ink-dark)",
  marginBottom: 4,
};

const TITLE_BTN_STYLE: CSSProperties = {
  width: "100%",
  flex: "none",
  minHeight: 38,
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 10,
  padding: "4px 12px",
  textAlign: "left",
  fontWeight: 600,
  fontSize: "var(--ttd-text-small)",
};

/** Two rows: the label, then which save it loads. */
const CONTINUE_SAVE_BTN_STYLE: CSSProperties = { ...TITLE_BTN_STYLE, flexDirection: "column", alignItems: "stretch", gap: 2, padding: "6px 12px", whiteSpace: "nowrap" };

const ICON_LABEL_STYLE: CSSProperties = {
  display: "inline-flex",
  alignItems: "center",
  gap: 9,
};

const LOCALE_ROW_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "center",
  justifyContent: "space-between",
  gap: 8,
  padding: "6px 10px",
  borderRadius: 2,
  border: "1px solid var(--ttd-parchment-border)",
  backgroundColor: "var(--ttd-parchment-base)",
  fontSize: "var(--ttd-text-compact)",
  color: "var(--ttd-ink-dark)",
};

const PLAQUE_BASE_STYLE: CSSProperties = {
  width: "100%",
  flex: 1,
  minHeight: 34,
  padding: "5px 10px",
  borderRadius: 2,
  border: "1px solid var(--ttd-brass-line)",
  backgroundColor: "var(--ttd-lacquer-bg)",
  color: "var(--ttd-gold-text)",
  fontFamily: "var(--ttd-font-body)",
  fontSize: "var(--ttd-text-compact)",
  fontWeight: 600,
  textAlign: "left",
  cursor: "pointer",
  display: "flex",
  alignItems: "center",
  gap: 6,
  lineHeight: 1.3,
};

/** Shared carved wood / cinnabar active plaque style matching v1 `29_menu_new_game.png`. */
export function titlePlaqueStyle(active: boolean, cinnabar = false): CSSProperties {
  if (active && cinnabar) {
    return {
      ...PLAQUE_BASE_STYLE,
      backgroundColor: "var(--ttd-crimson-lacquer)",
      border: "1.5px solid var(--ttd-crimson-edge)",
      color: "var(--ttd-gold-tab)",
    };
  }
  if (active) {
    return {
      ...PLAQUE_BASE_STYLE,
      backgroundColor: "var(--ttd-lacquer-elevated)",
      border: "1.5px solid var(--ttd-brass-bright)",
      color: "var(--ttd-gold-tab)",
    };
  }
  return PLAQUE_BASE_STYLE;
}

function originIcon(originId: string): string {
  const s = originId.toLowerCase();
  if (s === "tong_mon" || s.includes("sect") || s.includes("disciple")) return "/assets/icons/ui/win_sect.png";
  if (s === "gia_toc" || s.includes("noble") || s.includes("clan")) return "/assets/icons/ui/medal_rank_1_gold.png";
  if (s === "tan_tu" || s.includes("hermit") || s.includes("cave")) return "/assets/icons/ui/win_abode.png";
  if (s.includes("merchant") || s.includes("trade")) return "/assets/icons/ui/medallion_trade_flow.png";
  if (s.includes("alchemy") || s.includes("pill")) return "/assets/icons/symbols/sym_alchemy.png";
  return "/assets/icons/ui/win_character.png";
}

function presetIcon(presetId: string): string {
  const canonical = normalizeStorytellerPresetId(presetId);
  const spec = STORYTELLER_PRESETS.find((p) => p.preset_id === canonical);
  return spec?.icon ?? "/assets/icons/ui/seal_thien_dao.png";
}

/** Formats the Title/New Game footer seed label, avoiding stale active-world year when editing a New Game draft seed (`LP-04`). */
export function formatTitleFooterSeedLabel(params: {
  readonly view: "title" | "new_game";
  readonly seedDraft: string;
  readonly activeSeed: string;
  readonly seasonLabel: string;
  readonly yearVal: number;
  readonly lang: UiLang;
}): string {
  if (params.view === "new_game" && params.seedDraft.trim().length > 0) {
    return uiText(
      params.lang,
      `Draft seed ${params.activeSeed} · New World · v2.0.0`,
      `Hạt giống nháp ${params.activeSeed} · Thế Giới Mới · v2.0.0`,
      `草稿种子 ${params.activeSeed} · 新世界 · v2.0.0`,
    );
  }
  return uiText(
    params.lang,
    `World seed ${params.activeSeed} · ${params.seasonLabel}, year ${params.yearVal} · v2.0.0`,
    `Hạt giống ${params.activeSeed} · ${params.seasonLabel}, năm ${params.yearVal} · v2.0.0`,
    `世界种子 ${params.activeSeed} · ${params.seasonLabel}，第 ${params.yearVal} 年 · v2.0.0`,
  );
}

/** One-line "who · realm · when" of the save that Continue will load. */
export function formatLatestSaveSummary(slot: SaveSlotCardMeta, lang: UiLang): string {
  const who = slot.character_name?.trim() || slot.label.trim() || slot.slot_id;
  const season = formatSeason(slot.season, lang);
  const when = slot.year > 0 ? uiText(lang, `Year ${slot.year} ${season}`, `Năm ${slot.year} ${season}`, `${slot.year}年 ${season}`) : null;
  return [who, formatSlotRealmLabel(slot, lang), when].filter((part) => part !== null).join(" · ");
}

/** Vertical carved-plaque Title Landing page matching v1 `game_menu.gd` `_build_title`. */
export function TitleLandingPage({
  lang,
  data,
  busy,
  latestSave = null,
  hasDesktopQuit,
  onContinue,
  onNewLife,
  onLoadGame,
  onOpenCodex,
  onChangeLocale,
  onOpenSettings,
  onQuitDesktop,
}: TitleLandingPageProps) {
  const hasWorld = Boolean(data?.has_active_world);
  const canContinue = hasWorld || latestSave !== null;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 7, position: "relative", zIndex: 1 }}>
      <div style={{ textAlign: "center", paddingBottom: 2 }}>
        <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }}>
          {uiText(lang, "Xianxia Grand Strategy & Cultivation Chronicle", "Đại Chiến Lược Tu Tiên & Biên Niên Sử Nhân Sinh", "修仙大战略与人生编年史")}
        </div>
        {data !== null && hasWorld && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", marginTop: 2 }}>
            {uiText(
              lang,
              `Active: ${data.active_player_name ?? "Observer"} · Year ${data.current_year} ${formatSeason(data.current_season, lang)}`,
              `Hiện hành: ${data.active_player_name ?? "Quan sát"} · Năm ${data.current_year} ${formatSeason(data.current_season, lang)}`,
              `当前世界：${data.active_player_name ?? "观想"} · ${data.current_year}年 ${formatSeason(data.current_season, lang)}`,
            )}
          </div>
        )}
      </div>

      {canContinue && (
        <button type="button" className="ttd-btn ttd-btn-commit" style={hasWorld ? TITLE_BTN_STYLE : CONTINUE_SAVE_BTN_STYLE} disabled={busy} data-testid="btn-title-continue" onClick={onContinue}>
          <span style={ICON_LABEL_STYLE}>
            <img src="/assets/icons/symbols/sym_check_ok.png" alt="" width={16} height={16} />
            <span>
              {hasWorld
                ? uiText(lang, "Resume Journey", "Tiếp Tục Hành Trình", "继续当前历程")
                : uiText(lang, "Continue Latest Save", "Tiếp Tục Bản Lưu Mới Nhất", "继续最新存档")}
            </span>
          </span>
          {!hasWorld && latestSave !== null && (
            <span data-testid="title-latest-save-meta" style={{ paddingLeft: 25, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap", fontSize: "var(--ttd-text-xs)", fontWeight: 400 }}>
              {formatLatestSaveSummary(latestSave, lang)}
            </span>
          )}
        </button>
      )}

      <button type="button" className={`ttd-btn ${!canContinue ? "ttd-btn-commit" : ""}`} style={TITLE_BTN_STYLE} disabled={busy} data-testid="btn-title-open-new-game" onClick={onNewLife}>
        <span style={ICON_LABEL_STYLE}>
          <img src="/assets/icons/symbols/sym_breakthrough.png" alt="" width={16} height={16} />
          <span>{uiText(lang, "New Life", "Cuộc Đời Mới", "开启新世")}</span>
        </span>
      </button>

      <button type="button" className="ttd-btn" style={TITLE_BTN_STYLE} disabled={busy} data-testid="btn-title-load-saves" onClick={onLoadGame}>
        <span style={ICON_LABEL_STYLE}>
          <img src="/assets/icons/ui/win_codex.png" alt="" width={16} height={16} />
          <span>{uiText(lang, "Load Game", "Tải Bản Lưu", "读取存档")}</span>
        </span>
      </button>

      <button type="button" className="ttd-btn" style={TITLE_BTN_STYLE} disabled={busy} data-testid="btn-title-codex" onClick={onOpenCodex}>
        <span style={ICON_LABEL_STYLE}>
          <img src="/assets/icons/ui/win_wiki.png" alt="" width={16} height={16} />
          <span>{uiText(lang, "Codex", "Thiên Thư", "天书")}</span>
        </span>
      </button>

      <div style={LOCALE_ROW_STYLE}>
        <span style={{ fontWeight: 600 }}>{uiText(lang, "Language", "Ngôn ngữ", "语言")}</span>
        <div style={{ display: "inline-flex", gap: 4 }}>
          {([["en", "English"], ["vi", "Tiếng Việt"], ["zh_CN", "简体中文"]] as const).map(([code, label]) => (
            <button
              key={code}
              type="button"
              disabled={busy}
              className={`ttd-wood-btn ${lang === code ? "ttd-tab-active" : ""}`}
              style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}
              data-testid={`btn-title-locale-${code}`}
              onClick={() => onChangeLocale(code)}
            >
              {label}
            </button>
          ))}
        </div>
      </div>

      <button type="button" className="ttd-btn" style={TITLE_BTN_STYLE} disabled={busy} data-testid="btn-title-settings" onClick={onOpenSettings}>
        <span style={ICON_LABEL_STYLE}>
          <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={16} height={16} />
          <span>{uiText(lang, "Settings", "Cài đặt", "设置")}</span>
        </span>
      </button>

      {hasDesktopQuit && (
        <button type="button" className="ttd-btn" style={TITLE_BTN_STYLE} disabled={busy} data-testid="btn-title-quit" onClick={onQuitDesktop}>
          <span style={ICON_LABEL_STYLE}>
            <img src="/assets/icons/symbols/sym_cross_no.png" alt="" width={16} height={16} />
            <span>{uiText(lang, "Quit to Desktop", "Thoát ra màn hình nền", "退出到桌面")}</span>
          </span>
        </button>
      )}
    </div>
  );
}

/** Vertical carved Origin cards with 36x36 medallion sockets and cinnabar active header. */
export function TitleOriginCards({
  origins,
  activeOrigin,
  busy,
  lang,
  onSelectOrigin,
}: {
  readonly origins: TitleStateView["origins"];
  readonly activeOrigin: string;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onSelectOrigin: (originId: string, rootHint: string | null) => void;
}) {
  return (
    <div>
      <div style={TITLE_SECTION_LABEL_STYLE}>{uiText(lang, "Origin", "Xuất Thân", "出身")}</div>
      <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
        {origins.map((orig) => {
          const selected = activeOrigin === orig.origin_id;
          const rich = ORIGIN_RICH_META[orig.origin_id];
          return (
            <button
              key={orig.origin_id}
              type="button"
              aria-pressed={selected}
              disabled={busy || !orig.unlocked}
              data-testid={`title-origin-${orig.origin_id}`}
              style={{
                padding: 6,
                borderRadius: 2,
                border: selected ? "2px solid var(--ttd-crimson-lacquer)" : "1px solid var(--ttd-parchment-border)",
                backgroundColor: selected ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
                display: "flex",
                alignItems: "center",
                gap: 10,
                textAlign: "left",
                cursor: orig.unlocked ? "pointer" : "not-allowed",
              }}
              onClick={() => { playUiCue("tab_switch"); onSelectOrigin(orig.origin_id, orig.root_hint); }}
            >
              <span className="ttd-kit-crest-socket" style={{ width: 36, height: 36, flexShrink: 0 }}>
                <img src={originIcon(orig.origin_id)} alt="" width={20} height={20} style={{ objectFit: "contain" }} />
              </span>
              <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
                <div
                  style={{
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 6,
                    flexWrap: "wrap",
                    padding: "4px 9px",
                    borderRadius: 2,
                    backgroundColor: selected ? "var(--ttd-crimson-lacquer)" : "var(--ttd-lacquer-bg)",
                    color: "var(--ttd-gold-tab)",
                    fontSize: "var(--ttd-text-compact)",
                    fontWeight: 700,
                  }}
                >
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
                    {selected && <InlineSymbol id="check_done" size={14} />}
                    <span>{orig.name}</span>
                  </span>
                  {rich !== undefined && (
                    <span
                      data-testid={`title-origin-difficulty-${orig.origin_id}`}
                      style={{
                        padding: "1px 6px",
                        borderRadius: 2,
                        border: "1px solid var(--ttd-brass-bright)",
                        backgroundColor: "var(--ttd-lacquer-deep)",
                        color: "var(--ttd-gold-text)",
                        fontSize: "var(--ttd-text-xs)",
                        fontWeight: 600,
                      }}
                    >
                      {uiText(lang, rich.diffEn, rich.diffVi, rich.diffZh)}
                    </span>
                  )}
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.4, padding: "0 4px" }}>
                  {orig.summary}
                </div>
                {rich !== undefined && (
                  <div
                    data-testid={`title-origin-details-${orig.origin_id}`}
                    style={{
                      display: "flex",
                      flexWrap: "wrap",
                      alignItems: "center",
                      gap: 5,
                      padding: "2px 4px 0",
                      fontSize: "var(--ttd-text-xs)",
                      color: "var(--ttd-ink-dark)",
                    }}
                  >
                    <span
                      style={{
                        display: "inline-flex",
                        alignItems: "center",
                        padding: "1px 6px",
                        borderRadius: 2,
                        backgroundColor: "var(--ttd-parchment-well)",
                        border: "1px solid var(--ttd-parchment-border)",
                        fontWeight: 700,
                        color: "var(--ttd-ink-gilt)",
                      }}
                    >
                      <SpiritStoneAmount amount={rich.startStones} size={14} mode="icon" />
                    </span>
                    {rich.stipendPerYear !== undefined && (
                      <span
                        style={{
                          display: "inline-flex",
                          alignItems: "center",
                          padding: "1px 6px",
                          borderRadius: 2,
                          backgroundColor: "var(--ttd-parchment-well)",
                          border: "1px solid var(--ttd-parchment-border)",
                          fontWeight: 600,
                        }}
                      >
                        <SpiritStoneAmount
                          amount={rich.stipendPerYear}
                          size={14}
                          mode="icon"
                          suffix={uiText(lang, "/yr stipend", "/năm bổng lộc", "/年俸禄")}
                        />
                      </span>
                    )}
                    {rich.bullets.map(([en, vi, zh], idx) => (
                      <span
                        key={`${orig.origin_id}-b-${idx}`}
                        style={{
                          padding: "1px 6px",
                          borderRadius: 2,
                          backgroundColor: "var(--ttd-parchment-well)",
                          border: "1px solid var(--ttd-parchment-border)",
                          color: "var(--ttd-ink-dark)",
                        }}
                      >
                        {uiText(lang, en, vi, zh)}
                      </span>
                    ))}
                  </div>
                )}
              </div>
            </button>
          );
        })}
      </div>
    </div>
  );
}

/** Compact Self-made Spiritual Root plaque selector. */
export function TitleRootCards({
  roots,
  activeRoot,
  busy,
  cbMode,
  lang,
  onSelectRoot,
}: {
  readonly roots: TitleStateView["roots"];
  readonly activeRoot: string;
  readonly busy: boolean;
  readonly cbMode: boolean;
  readonly lang: UiLang;
  readonly onSelectRoot: (rootId: string) => void;
}) {
  return (
    <div>
      <div style={TITLE_SECTION_LABEL_STYLE}>{uiText(lang, "Spiritual Root (Self-made)", "Linh Căn (Tự Định)", "灵根（自定）")}</div>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(160px, 1fr))", gap: 6 }}>
        {roots.map((rt) => {
          const selected = activeRoot === rt.root_id;
          return (
            <button
              key={rt.root_id}
              type="button"
              aria-pressed={selected}
              disabled={busy}
              style={titlePlaqueStyle(selected)}
              data-testid={`title-root-${rt.root_id}`}
              onClick={() => { playUiCue("tab_switch"); onSelectRoot(rt.root_id); }}
            >
              <img src={resolveElementIcon(rt.elements_label || rt.root_id, cbMode)} alt="" width={18} height={18} style={{ objectFit: "contain", flexShrink: 0 }} />
              <span style={{ flex: 1, minWidth: 0, display: "inline-flex", alignItems: "center", gap: 4 }}>
                {selected && <InlineSymbol id="check_done" size={14} />}
                <span>{rt.name}</span>
              </span>
            </button>
          );
        })}
      </div>
    </div>
  );
}

/** Observer-mode 2x2 Storyteller Preset comparison cards. */
export function TitlePresetCards({
  presets,
  activePreset,
  busy,
  lang,
  onSelectPreset,
}: {
  readonly presets: ReadonlyArray<{ readonly preset_id: string; readonly name: string; readonly summary: string }>;
  readonly activePreset: string;
  readonly busy: boolean;
  readonly lang: UiLang;
  readonly onSelectPreset: (presetId: string) => void;
}) {
  return (
    <div>
      <div style={TITLE_SECTION_LABEL_STYLE}>
        {uiText(lang, "Storyteller Preset (Observer)", "Người Kể Chuyện (Quan Sát)", "叙事者预设（观想）")}
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 7 }}>
        {presets.map((st) => {
          const selected = activePreset === st.preset_id;
          return (
            <button
              key={st.preset_id}
              type="button"
              disabled={busy}
              aria-pressed={selected}
              data-testid={`title-preset-${st.preset_id}`}
              style={{
                padding: 7,
                borderRadius: 2,
                border: selected ? "2px solid var(--ttd-crimson-lacquer)" : "1px solid var(--ttd-parchment-border)",
                backgroundColor: selected ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-base)",
                textAlign: "left",
                display: "flex",
                flexDirection: "column",
                gap: 5,
                cursor: "pointer",
              }}
              onClick={() => { playUiCue("tab_switch"); onSelectPreset(st.preset_id); }}
            >
              <div
                style={{
                  display: "flex",
                  alignItems: "center",
                  gap: 6,
                  padding: "3px 7px",
                  borderRadius: 2,
                  backgroundColor: selected ? "var(--ttd-crimson-lacquer)" : "var(--ttd-lacquer-bg)",
                  color: "var(--ttd-gold-tab)",
                  fontSize: "var(--ttd-text-compact)",
                  fontWeight: 700,
                }}
              >
                <img src={presetIcon(st.preset_id)} alt="" width={16} height={16} style={{ objectFit: "contain" }} />
                {selected && <InlineSymbol id="check_done" size={14} />}
                <span>{st.name}</span>
              </div>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", lineHeight: 1.4 }}>{st.summary}</span>
            </button>
          );
        })}
      </div>
    </div>
  );
}
