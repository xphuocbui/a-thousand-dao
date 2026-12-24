/**
 * Auto-registered `character` panel implementing v1 `02_character.png` warm parchment parity.
 *
 * Structure:
 * - Top status strip: Age / lifespan, Rating, Realm · Stage, Sect / Loose Cultivator, person_id.
 * - 5 v1 tabs with painted icons: Overview | Biography | Combat | Equipment | Fate & life.
 * - Overview renders the exact 2-column v1 layout (portrait + name plate + Thiên Phú | Cultivation + Traits + Linh Căn + Vitals).
 * - Bottom quick-links bar: Inventory › · Đạo Đồ › · Rankings › · Companions › · Ascend to Observer View.
 */

import { useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { PANEL_TAB_STYLE } from "../../components/panel_styles.js";
import {
  ERROR_NOTICE_STYLE,
  EntityLink,
  NOTICE_STYLE,
  WindowTooltipPortal,
  dispatchWindowCommand,
  formatNum,
  navigateToWindow,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
  type WindowCommandResult,
} from "../../components/index.js";
import { useSimSession } from "../../hud/use_world_session.js";
import {
  CHARACTER_TABS,
  formatCharRealm,
  formatCombatRating,
  formatStageLabel,
  realmIconUrl,
  trChar,
  type CharacterTabId,
} from "./character_helpers.js";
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

function CharacterPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const sim = useSimSession();
  const resolvedPersonId = useResolvedSubject("character", subject);
  const [activeTab, setActiveTab] = useState<CharacterTabId>("overview");
  const [observerBusy, setObserverBusy] = useState(false);
  const [observerStatus, setObserverStatus] = useState<WindowCommandResult | null>(null);

  const query = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    `character_detail:${resolvedPersonId || "player"}`,
    {
      kind: "character_detail",
      person_id: resolvedPersonId.length > 0 ? resolvedPersonId : null,
    },
  );

  const data = query.data;
  const visibleTabs =
    data?.is_player === true
      ? CHARACTER_TABS.filter((t) => t.id !== "interact")
      : CHARACTER_TABS;
  const effectiveTab: CharacterTabId =
    data?.is_player === true && activeTab === "interact" ? "overview" : activeTab;

  const quickLinks = [
    { id: "inventory", label: trChar(lang, "Inventory", "Hành trang", "行囊"), icon: "/assets/icons/ui/win_inventory.png", target: "inventory" },
    { id: "dao_do", label: lang === "zh_CN" ? "道图" : "Đạo Đồ", icon: "/assets/icons/ui/win_dao_do.png", target: "dao_do", testId: "btn-character-dao-do" },
    { id: "rankings", label: trChar(lang, "Rankings", "Bảng xếp hạng", "榜单"), icon: "/assets/icons/ui/win_rankings.png", target: "rankings" },
    { id: "ties", label: trChar(lang, "Companions", "Nhân duyên", "亲友"), icon: "/assets/icons/ui/win_relationships.png", target: "relationships" },
  ] as const;

  const handleAscendObserver = async (): Promise<void> => {
    if (data === null || observerBusy) return;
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

  const ratingInfo = data !== null ? formatCombatRating(data.combat_rating, lang, 0) : null;

  return (
    <div
      style={{ display: "flex", flexDirection: "column", gap: 6, color: "var(--ttd-ink-dark)" }}
      data-testid="window-character"
      data-person-id={data?.person_id ?? ""}
    >
      <WindowTooltipPortal />

      {observerStatus !== null && !observerStatus.ok && (
        <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="character-observer-status">
          {observerStatus.errorCode !== null ? `${observerStatus.errorCode}: ` : ""}
          {observerStatus.message}
        </div>
      )}

      {query.loading && data === null && (
        <div style={NOTICE_STYLE} data-testid="character-loading">
          {trChar(lang, "Loading character from live Y200 world...", "Đang tải nhân vật từ thế giới Y200...", "正在载入角色数据...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="character-error">
          {query.error}
        </div>
      )}

      {data !== null && ratingInfo !== null && (
        <>
          {/* Top v1 status strip (raw person_id kept in data-person-id/title only) */}
          <div
            style={{
              display: "flex",
              flexWrap: "wrap",
              alignItems: "center",
              gap: "4px 10px",
              padding: "3px 6px",
              borderRadius: 3,
              border: "1px solid var(--ttd-parchment-border)",
              backgroundColor: "var(--ttd-parchment-card)",
              fontSize: 11,
              color: "var(--ttd-ink-dark)",
              fontVariantNumeric: "tabular-nums",
            }}
            title={data.person_id}
          >
            <span style={{ display: "inline-flex", alignItems: "center", gap: 3 }}>
              <img src="/assets/icons/hud/res_lifespan.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {trChar(lang, "Age", "Tuổi", "年龄")} {formatNum(data.age, 0)} / {formatNum(data.lifespan_max, 0)}{" "}
              <span style={{ color: "var(--ttd-ink-muted)" }}>
                ({Math.max(0, Math.round(data.lifespan_max - data.age))}y {trChar(lang, "left", "còn", "余")})
              </span>
            </span>

            <span
              style={{ display: "inline-flex", alignItems: "center", gap: 3 }}
              title={ratingInfo.clamped ? `Clamped from ${formatNum(data.combat_rating ?? 0, 1)}` : undefined}
            >
              <img src="/assets/icons/hud/res_rating.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {ratingInfo.text}
            </span>

            <span style={{ display: "inline-flex", alignItems: "center", gap: 3, fontWeight: 600 }}>
              <img src={realmIconUrl(data.realm_index)} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {formatCharRealm(data.realm_index, lang)} · {formatStageLabel(data.stage, lang)}
            </span>

            <span style={{ display: "inline-flex", alignItems: "center", gap: 3, marginLeft: "auto" }}>
              <img src="/assets/icons/hud/res_sect.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {data.sect_id !== null && /^s\d+$/i.test(data.sect_id) ? (
                <EntityLink entityKey={data.sect_id} label={data.sect_name ?? data.sect_id} targetKind="sect" />
              ) : (
                trChar(lang, "Loose Cultivator", "Tán tu", "散修")
              )}
            </span>
          </div>

          {/* 5 v1 tabs on player sheet; 6 tabs (+ Interact) when viewing another NPC */}
          <div
            role="tablist"
            aria-label={trChar(lang, "Character sections", "Các mục nhân vật", "人物分页")}
            style={{ display: "flex", flexWrap: "nowrap", gap: 3, overflowX: "auto" }}
          >
            {visibleTabs.map((tab) => {
              const active = effectiveTab === tab.id;
              return (
                <button
                  key={tab.id}
                  type="button"
                  role="tab"
                  aria-selected={active}
                  onClick={() => setActiveTab(tab.id)}
                  data-testid={`character-tab-${tab.id}`}
                  style={{
                    ...PANEL_TAB_STYLE,
                    border: active
                      ? "1px solid var(--ttd-brass-bright)"
                      : "1px solid var(--ttd-sepia-line)",
                    backgroundColor: active
                      ? "var(--ttd-tab-active-bg)"
                      : "var(--ttd-parchment-tab)",
                    color: active ? "var(--ttd-tab-active-fg)" : "var(--ttd-ink-dark)",
                    padding: "4px 8px",
                    fontSize: 11.5,
                  }}
                >
                  <img src={tab.icon} alt="" width={14} height={14} style={{ objectFit: "contain" }} />
                  {trChar(lang, tab.en, tab.vi, tab.zh)}
                </button>
              );
            })}
          </div>

          {/* Tab content */}
          {effectiveTab === "interact" && (
            <CharacterInteractTab
              data={data}
              lang={lang}
              onOpenBiography={() => setActiveTab("biography")}
              onRefetch={query.refetch}
            />
          )}
          {effectiveTab === "overview" && <CharacterOverviewTab data={data} lang={lang} />}
          {effectiveTab === "biography" && <CharacterBiographyTab data={data} lang={lang} />}
          {effectiveTab === "combat" && <CharacterCombatTab data={data} lang={lang} />}
          {effectiveTab === "equipment" && <CharacterEquipmentTab data={data} lang={lang} />}
          {effectiveTab === "fate" && <CharacterFateTab data={data} lang={lang} />}

          {/* Bottom quick-links bar matching 02_character.png */}
          <div
            style={{
              display: "flex",
              flexWrap: "wrap",
              alignItems: "center",
              gap: 6,
              paddingTop: 4,
              borderTop: "1px solid var(--ttd-sepia-line)",
              flexShrink: 0,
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
                  gap: 4,
                  padding: "2px 4px",
                  border: "none",
                  background: "transparent",
                  color: "var(--ttd-ink-dark)",
                  fontFamily: "var(--ttd-font-body)",
                  fontSize: 11,
                  fontWeight: 600,
                  cursor: "pointer",
                  whiteSpace: "nowrap",
                }}
              >
                <img src={ql.icon} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
                {ql.label} ›
              </button>
            ))}

            <button
              type="button"
              disabled={observerBusy}
              data-testid="btn-character-observer-mode"
              onClick={() => void handleAscendObserver()}
              style={{
                marginLeft: "auto",
                display: "inline-flex",
                alignItems: "center",
                gap: 4,
                padding: "3px 8px",
                borderRadius: 3,
                border: "1px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-tab-active-bg)",
                color: "var(--ttd-gold-tab)",
                fontFamily: "var(--ttd-font-body)",
                fontSize: 11,
                fontWeight: 600,
                cursor: "pointer",
                whiteSpace: "nowrap",
              }}
            >
              <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {observerBusy
                ? "..."
                : trChar(lang, "Ascend to Observer View", "Thiên Đạo Quan Sát", "升入天道观想")}
            </button>
          </div>
        </>
      )}
    </div>
  );
}

export default CharacterPanel;
