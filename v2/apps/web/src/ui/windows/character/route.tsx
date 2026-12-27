/**
 * Auto-registered `character` panel implementing v1 `06_character.png` warm aged parchment parity (`V07`):
 * - Borderless top status strip on `#D9C9A3` ground (`Power <n>` prefix, distributed left-to-mid).
 * - Dark carved rosewood tabs (`.ttd-v1-tab` / `.ttd-v1-tab-active` with `2px #E8C166` active gilt rails).
 * - 2-column 1080p Overview (266px portrait, 270px col, 54px crest, brass bar, tall 64×64 Công Pháp cards).
 * - Pinned `<WindowHostFooter>` with `Companions ›` -> `beasts` (`win_beasts.png`) and inline
 *   `.ttd-wood-btn` `Ascend to Observer View` directly after `Companions ›` (`CHAR-P1-09`).
 */

import { useEffect, useRef, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { WindowHostFooter } from "../../shell/WindowHostFooterContext.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  NOTICE_STYLE,
  dispatchWindowCommand,
  formatNum,
  formatUserCommandError,
  navigateToWindow,
  useResolvedSection,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  warmImageUrls,
  type WindowCommandResult,
} from "../../components/index.js";
import { useSimSession } from "../../hud/use_world_session.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  CHARACTER_TABS,
  formatCharRealm,
  formatCombatRating,
  formatStageLabel,
  realmIconUrl,
  resolveCharacterTab,
  trChar,
  type CharacterTabId,
} from "./character_helpers.js";
import { CHAR_TAB_BASE_STYLE } from "./character_styles.js";
import { CharacterInteractTab } from "./CharacterInteractTab.js";
import { CharacterOverviewTab } from "./CharacterOverviewTab.js";
import {
  CharacterBiographyTab,
  CharacterCombatTab,
  CharacterEquipmentTab,
  CharacterFateTab,
} from "./CharacterTabs.js";

export const route: WindowRouteMeta = {
  kind: "character",
  surface: "panel",
  hotkey: "c",
  titleKey: "ui.character.title",
};

export { resolveCharacterTab };

function CharacterPanel({ subject, section, locked }: WindowRouteProps) {
  const lang = useWindowLocale();
  const sim = useSimSession();
  const resolvedPersonId = useResolvedSubject("character", subject);
  const resolvedSection = useResolvedSection("character", section);
  const [activeTab, setActiveTab] = useState<CharacterTabId>(() => resolveCharacterTab(resolvedSection) ?? "overview");
  const [autoSelectedForId, setAutoSelectedForId] = useState<string>("");
  const [observerBusy, setObserverBusy] = useState(false);
  const [observerStatus, setObserverStatus] = useState<WindowCommandResult | null>(null);
  const [armedPossess, setArmedPossess] = useState(false);
  const [armedObserver, setArmedObserver] = useState(false);
  const tabScrollRef = useRef<HTMLDivElement | null>(null);

  useEffect(() => {
    void warmImageUrls([
      ...CHARACTER_TABS.map((t) => t.icon),
      "/assets/icons/hud/res_lifespan.png",
      "/assets/icons/hud/res_rating.png",
      "/assets/icons/hud/res_sect.png",
      "/assets/icons/hud/res_cultivation.png",
      "/assets/icons/ui/badge_observer_eye.png",
      realmIconUrl(0),
      realmIconUrl(1),
      realmIconUrl(2),
      realmIconUrl(3),
      realmIconUrl(4),
    ]);
  }, []);

  useEffect(() => {
    const requested = resolveCharacterTab(resolvedSection);
    if (requested !== null) setActiveTab(requested);
    setArmedPossess(false);
    setArmedObserver(false);
  }, [resolvedSection, resolvedPersonId]);

  const query = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    `character_detail:${resolvedPersonId || "player"}`,
    {
      kind: "character_detail",
      person_id: resolvedPersonId.length > 0 ? resolvedPersonId : null,
    },
  );

  const data = query.data;
  useEffect(() => {
    if (data === null || data.person_id === autoSelectedForId) return;
    setAutoSelectedForId(data.person_id);
    if (resolveCharacterTab(resolvedSection) === null) {
      setActiveTab(data.is_player ? "overview" : "interact");
    }
  }, [autoSelectedForId, data, resolvedSection]);
  const visibleTabs =
    data?.is_player === true
      ? CHARACTER_TABS.filter((t) => t.id !== "interact")
      : CHARACTER_TABS;
  const effectiveTab: CharacterTabId =
    data?.is_player === true && activeTab === "interact" ? "overview" : activeTab;

  useEffect(() => {
    if (tabScrollRef.current !== null) tabScrollRef.current.scrollTop = 0;
  }, [effectiveTab]);

  const allQuickLinks = [
    { id: "inventory", label: trChar(lang, "Inventory", "Hành trang", "行囊"), icon: "/assets/icons/ui/win_inventory.png", target: "inventory" },
    { id: "dao_do", label: lang === "zh_CN" ? "道图" : "Đạo Đồ", icon: "/assets/icons/ui/win_dao_do.png", target: "dao_do", testId: "btn-character-dao-do" },
    { id: "rankings", label: trChar(lang, "Rankings", "Bảng xếp hạng", "榜单"), icon: "/assets/icons/ui/win_rankings.png", target: "rankings" },
    { id: "companions", label: trChar(lang, "Companions", "Linh thú", "灵兽"), icon: "/assets/icons/ui/win_beasts.png", target: "beasts" },
  ] as const;
  const quickLinks = data?.is_player === true
    ? allQuickLinks
    : allQuickLinks.filter((ql) => ql.id !== "inventory");

  const handleAscendObserver = async (): Promise<void> => {
    if (data === null || observerBusy) return;
    if (!armedObserver) {
      setArmedObserver(true);
      return;
    }
    setArmedObserver(false);
    setObserverBusy(true);
    setObserverStatus(null);
    const res = await dispatchWindowCommand({
      kind: "set_observer_mode",
      enabled: true,
      detach: false,
    });
    setObserverBusy(false);
    setObserverStatus(res);
    if (res.ok) {
      sim.openOverlay("observer_journal", data.person_id);
    }
  };

  const handlePossessNpc = async (): Promise<void> => {
    if (data === null || observerBusy || !sim.observerModeActive || data.is_player || !data.alive) return;
    if (!armedPossess) {
      setArmedPossess(true);
      return;
    }
    setArmedPossess(false);
    setObserverBusy(true);
    setObserverStatus(null);
    const res = await dispatchWindowCommand({
      kind: "possess_npc",
      person_id: data.person_id,
    });
    setObserverBusy(false);
    setObserverStatus(res);
    if (res.ok) {
      query.refetch();
      sim.setObserverModeActive(false);
      sim.bumpRevision();
    }
  };

  const ratingInfo = data !== null ? formatCombatRating(data.combat_rating, lang, 0) : null;
  const hasNumericRating = data !== null && data.combat_rating !== null && Number.isFinite(data.combat_rating);
  const ratingDisplay =
    ratingInfo !== null
      ? hasNumericRating && (data?.combat_rating ?? 0) > 0
        ? `${trChar(lang, "Power", "Chiến lực", "战力")} ${ratingInfo.text}`
        : ratingInfo.text
      : "";

  return (
    <div
      style={{
        display: "flex",
        flexDirection: "column",
        gap: 6,
        minHeight: "100%",
        color: "var(--ttd-ink-dark)",
      }}
      data-testid="window-character"
      data-person-id={data?.person_id ?? ""}
    >
      {observerStatus !== null && !observerStatus.ok && (
        <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="character-observer-status">
          {formatUserCommandError(observerStatus, lang)}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE} data-testid="character-loading">
          {trChar(lang, "Loading character from live Y200 world...", "Đang tải nhân vật từ thế giới Y200...", "正在载入角色数据...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="character-error">
          {formatUserCommandError({ ok: false, message: query.error, errorCode: null }, lang)}
        </div>
      )}

      {data !== null && ratingInfo !== null && (
        <>
          {/* Borderless v1 status strip sitting directly on warm parchment ground */}
          <div
            style={{
              display: "flex",
              flexWrap: "wrap",
              alignItems: "center",
              gap: "4px 18px",
              padding: "2px 6px",
              fontSize: "var(--ttd-text-small)",
              color: "var(--ttd-ink-dark)",
              fontVariantNumeric: "tabular-nums",
            }}
          >
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/hud/res_lifespan.png" alt="" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
              {trChar(lang, "Age", "Tuổi", "年龄")} {formatNum(data.age, 0)} / {formatNum(data.lifespan_max, 0)}{" "}
              <span style={{ color: "var(--ttd-ink-muted)" }}>
                ({trChar(
                  lang,
                  `${Math.max(0, Math.round(data.lifespan_max - data.age))}y left`,
                  `còn ${Math.max(0, Math.round(data.lifespan_max - data.age))} năm`,
                  `余 ${Math.max(0, Math.round(data.lifespan_max - data.age))} 年`,
                )})
              </span>
            </span>

            <span
              style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 600 }}
              tabIndex={ratingInfo.clamped ? 0 : undefined}
              {...(ratingInfo.clamped
                ? createTooltipTriggerProps({
                    entityKey: `ui:char:rating:${data.person_id}`,
                    inlineFallback: buildInlineTooltip(
                      `ui:char:rating:${data.person_id}`,
                      trChar(lang, "Combat Rating", "Chiến lực", "战力评级"),
                      trChar(
                        lang,
                        `Displayed power clamped from raw value ${formatNum(data.combat_rating ?? 0, 1)}.`,
                        `Chiến lực hiển thị được giới hạn từ giá trị gốc ${formatNum(data.combat_rating ?? 0, 1)}.`,
                        `显示战力由原始值 ${formatNum(data.combat_rating ?? 0, 1)} 截断。`,
                      ),
                    ),
                  })
                : {})}
            >
              <img src="/assets/icons/hud/res_rating.png" alt="" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
              {ratingDisplay}
            </span>

            <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 600 }}>
              <img src={realmIconUrl(data.realm_index)} alt="" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
              {formatCharRealm(data.realm_index, lang)} · {formatStageLabel(data.stage, lang)}
            </span>

            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/hud/res_sect.png" alt="" width={16} height={16} decoding="sync" style={{ objectFit: "contain" }} />
              {data.sect_id !== null && /^s\d+$/i.test(data.sect_id) ? (
                <EntityLink entityKey={data.sect_id} label={data.sect_name ?? data.sect_id} targetKind="sect" />
              ) : (
                trChar(lang, "Loose Cultivator", "Tán tu", "散修")
              )}
            </span>
          </div>

          {/* Dark carved rosewood tabs matching .ttd-v1-tab / .ttd-v1-tab-active */}
          <div
            role="tablist"
            className="ttd-tab-bar"
            aria-label={trChar(lang, "Character sections", "Các mục nhân vật", "人物分页")}
            style={{ flexWrap: "nowrap", overflowX: "auto", paddingLeft: 4 }}
            onKeyDown={(ev) => {
              if (ev.key !== "ArrowLeft" && ev.key !== "ArrowRight" && ev.key !== "Home" && ev.key !== "End") return;
              const idx = visibleTabs.findIndex((t) => t.id === effectiveTab);
              if (idx < 0) return;
              ev.preventDefault();
              let nextIdx = idx;
              if (ev.key === "ArrowRight") nextIdx = (idx + 1) % visibleTabs.length;
              else if (ev.key === "ArrowLeft") nextIdx = (idx - 1 + visibleTabs.length) % visibleTabs.length;
              else if (ev.key === "Home") nextIdx = 0;
              else if (ev.key === "End") nextIdx = visibleTabs.length - 1;
              const nextTab = visibleTabs[nextIdx];
              if (nextTab !== undefined) {
                setActiveTab(nextTab.id);
                const btn = ev.currentTarget.querySelector<HTMLButtonElement>(`[data-testid="character-tab-${nextTab.id}"]`);
                btn?.focus();
              }
            }}
          >
            {visibleTabs.map((tab) => {
              const active = effectiveTab === tab.id;
              return (
                <button
                  key={tab.id}
                  id={`character-tab-btn-${tab.id}`}
                  type="button"
                  role="tab"
                  aria-selected={active}
                  aria-controls="character-tabpanel"
                  tabIndex={active ? 0 : -1}
                  onClick={() => setActiveTab(tab.id)}
                  data-testid={`character-tab-${tab.id}`}
                  className={active ? "ttd-v1-tab ttd-v1-tab-active" : "ttd-v1-tab"}
                  style={CHAR_TAB_BASE_STYLE}
                >
                  <img src={tab.icon} alt="" width={18} height={18} decoding="sync" style={{ objectFit: "contain" }} />
                  {trChar(lang, tab.en, tab.vi, tab.zh)}
                </button>
              );
            })}
          </div>

          {/* Tab content */}
          <div
            ref={tabScrollRef}
            id="character-tabpanel"
            role="tabpanel"
            aria-labelledby={`character-tab-btn-${effectiveTab}`}
            style={{ flex: 1, minHeight: 0, overflowY: "auto" }}
          >
            {effectiveTab === "interact" && (
              <CharacterInteractTab
                data={data}
                lang={lang}
                locked={locked}
                onOpenBiography={() => setActiveTab("biography")}
                onRefetch={query.refetch}
              />
            )}
            {effectiveTab === "overview" && (
              <CharacterOverviewTab
                data={data}
                lang={lang}
                locked={locked}
                onRefetch={query.refetch}
              />
            )}
            {effectiveTab === "biography" && <CharacterBiographyTab data={data} lang={lang} />}
            {effectiveTab === "combat" && (
              <CharacterCombatTab data={data} lang={lang} locked={locked} onRefetch={query.refetch} />
            )}
            {effectiveTab === "equipment" && (
              <CharacterEquipmentTab data={data} lang={lang} locked={locked} onRefetch={query.refetch} />
            )}
            {effectiveTab === "fate" && <CharacterFateTab data={data} lang={lang} />}
          </div>

          {/* Pinned footer bar: Inventory › Đạo Đồ › Rankings › Companions › [Ascend to Observer View] inline */}
          <WindowHostFooter>
            <div
              style={{
                display: "flex",
                flexWrap: "wrap",
                alignItems: "center",
                gap: 10,
                width: "100%",
              }}
            >
              {quickLinks.map((ql) => (
                <button
                  key={ql.id}
                  type="button"
                  data-testid={"testId" in ql ? ql.testId : undefined}
                  onClick={() => navigateToWindow(ql.target, data.person_id)}
                  style={{
                    display: "inline-flex",
                    alignItems: "center",
                    gap: 5,
                    padding: "3px 6px",
                    border: "none",
                    background: "transparent",
                    color: "var(--ttd-gold-text)",
                    fontFamily: "var(--ttd-font-body)",
                    fontSize: "var(--ttd-text-small)",
                    fontWeight: 600,
                    cursor: "pointer",
                    whiteSpace: "nowrap",
                  }}
                >
                  <img src={ql.icon} alt="" width={15} height={15} style={{ objectFit: "contain" }} />
                  {ql.label} ›
                </button>
              ))}

              {sim.observerModeActive && !data.is_player && data.alive && (
                <>
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    disabled={observerBusy || locked}
                    data-testid="btn-character-possess-npc"
                    onClick={() => void handlePossessNpc()}
                    style={{
                      padding: "6px 12px",
                      backgroundColor: armedPossess ? "var(--ttd-crimson-lacquer)" : undefined,
                      borderColor: "var(--ttd-cinnabar-light)",
                    }}
                  >
                    {armedPossess
                      ? trChar(lang, "Confirm Possess?", "Xác nhận nhập xác?", "确认附身？")
                      : trChar(lang, "Possess Cultivator", "Đoạt Xá / Nhập Xác", "附身此修")}
                  </button>
                  {armedPossess && (
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      onClick={() => setArmedPossess(false)}
                    >
                      {trChar(lang, "Cancel", "Hủy", "取消")}
                    </button>
                  )}
                </>
              )}

              <button
                type="button"
                className="ttd-wood-btn"
                disabled={observerBusy || locked}
                data-testid="btn-character-observer-mode"
                title={
                  armedObserver
                    ? trChar(
                        lang,
                        "Enter read-only Peek Observer mode with time paused. Click Return anytime to resume your mortal body.",
                        "Vào chế độ Quan Sát Tạm (chỉ xem, thời gian tạm dừng). Nhấn Quay lại bất kỳ lúc nào.",
                        "进入只读观想预览（时间暂停），可随时返回原身。",
                      )
                    : undefined
                }
                onClick={() => void handleAscendObserver()}
                style={{
                  padding: "6px 12px",
                  fontSize: "var(--ttd-text-small)",
                  backgroundColor: armedObserver ? "var(--ttd-crimson-lacquer)" : undefined,
                  borderColor: armedObserver ? "var(--ttd-cinnabar-light)" : undefined,
                }}
              >
                <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
                {observerBusy
                  ? "..."
                  : armedObserver
                    ? trChar(lang, "Peek Observer (Paused)", "Quan Sát Tạm (Tạm Dừng)", "观想预览（已暂停）")
                    : trChar(lang, "Ascend to Observer View", "Thiên Đạo Quan Sát", "升入天道观想")}
              </button>
              {armedObserver && (
                <>
                  <button
                    type="button"
                    className="ttd-wood-btn"
                    disabled={observerBusy || locked}
                    data-testid="btn-character-observer-detach"
                    title={trChar(
                      lang,
                      "Opens Succession so you can permanently detach from your mortal body and watch the world with time advancing.",
                      "Mở Truyền Thừa để rời bỏ thân xác vĩnh viễn và quan sát thế giới khi thời gian trôi.",
                      "前往传承殿永久离体观世，并可推进世界时间。",
                    )}
                    onClick={() => {
                      setArmedObserver(false);
                      navigateToWindow("succession", data.person_id);
                    }}
                    style={{
                      padding: "6px 12px",
                      fontSize: "var(--ttd-text-small)",
                    }}
                  >
                    {trChar(
                      lang,
                      "Full Detached Observer (Advance Time)",
                      "Thoát Xác Quan Sát (Chạy Thời Gian)",
                      "离体观世（推进时间）",
                    )}
                  </button>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    data-testid="btn-character-observer-cancel"
                    onClick={() => setArmedObserver(false)}
                  >
                    {trChar(lang, "Cancel", "Hủy", "取消")}
                  </button>
                  <span
                    data-testid="character-observer-mode-hint"
                    style={{
                      fontSize: "var(--ttd-text-xs)",
                      color: "var(--ttd-gold-text)",
                      opacity: 0.9,
                      fontStyle: "italic",
                    }}
                  >
                    {trChar(
                      lang,
                      "Peek pauses time (read-only). Detaching leaves your mortal body.",
                      "Quan Sát Tạm tạm dừng thời gian (chỉ xem). Thoát Xác sẽ rời bỏ thân xác.",
                      "观想预览会暂停时间（只读）；离体将永久离开凡身。",
                    )}
                  </span>
                </>
              )}
            </div>
          </WindowHostFooter>
        </>
      )}
    </div>
  );
}

export default CharacterPanel;
