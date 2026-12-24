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
  formatNum,
  navigateToWindow,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";
import {
  CHARACTER_TABS,
  formatStageLabel,
  realmIconUrl,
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
  const resolvedPersonId = useResolvedSubject("character", subject);
  const [activeTab, setActiveTab] = useState<CharacterTabId>("overview");

  const query = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    `character_detail:${resolvedPersonId || "player"}`,
    {
      kind: "character_detail",
      person_id: resolvedPersonId.length > 0 ? resolvedPersonId : null,
    },
  );

  const data = query.data;

  const quickLinks = [
    { id: "inventory", label: uiText(lang, "Inventory", "Hành trang"), icon: "/assets/icons/ui/win_inventory.png", target: "inventory" },
    { id: "dao_do", label: "Đạo Đồ", icon: "/assets/icons/ui/win_dao_do.png", target: "dao_do", testId: "btn-character-dao-do" },
    { id: "rankings", label: uiText(lang, "Rankings", "Bảng xếp hạng"), icon: "/assets/icons/ui/win_rankings.png", target: "rankings" },
    { id: "ties", label: uiText(lang, "Companions", "Nhân duyên"), icon: "/assets/icons/ui/win_relationships.png", target: "relationships" },
  ] as const;

  return (
    <div
      style={{ display: "flex", flexDirection: "column", gap: 6, color: "var(--ttd-ink-dark)" }}
      data-testid="window-character"
    >
      <WindowTooltipPortal />

      {query.loading && data === null && (
        <div style={NOTICE_STYLE} data-testid="character-loading">
          {uiText(lang, "Loading character from live Y200 world...", "Đang tải nhân vật từ thế giới Y200...")}
        </div>
      )}

      {query.error !== null && (
        <div style={ERROR_NOTICE_STYLE} role="alert" data-testid="character-error">
          {query.error}
        </div>
      )}

      {data !== null && (
        <>
          {/* Top v1 status strip */}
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
          >
            <span style={{ display: "inline-flex", alignItems: "center", gap: 3 }}>
              <img src="/assets/icons/hud/res_lifespan.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {uiText(lang, "Age", "Tuổi")} {formatNum(data.age, 0)} / {formatNum(data.lifespan_max, 0)}{" "}
              <span style={{ color: "var(--ttd-ink-muted)" }}>
                ({Math.max(0, Math.round(data.lifespan_max - data.age))}y {uiText(lang, "left", "còn")})
              </span>
            </span>

            <span style={{ display: "inline-flex", alignItems: "center", gap: 3 }}>
              <img src="/assets/icons/hud/res_rating.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {data.combat_rating !== null ? formatNum(data.combat_rating, 0) : uiText(lang, "Unrated", "Chưa xếp hạng")}
            </span>

            <span style={{ display: "inline-flex", alignItems: "center", gap: 3, fontWeight: 600 }}>
              <img src={realmIconUrl(data.realm_index)} alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {data.realm_name} · {formatStageLabel(data.stage, lang)}
            </span>

            <span style={{ display: "inline-flex", alignItems: "center", gap: 3, marginLeft: "auto" }}>
              <img src="/assets/icons/hud/res_sect.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {data.sect_id !== null && /^s\d+$/i.test(data.sect_id) ? (
                <EntityLink entityKey={data.sect_id} label={data.sect_name ?? data.sect_id} targetKind="sect" />
              ) : (
                uiText(lang, "Loose Cultivator", "Tán tu")
              )}
              <span style={{ fontSize: 10, color: "var(--ttd-ink-muted)", marginLeft: 4 }}>
                {data.person_id}
              </span>
            </span>
          </div>

          {/* 5 v1 tabs with painted icons */}
          <div
            role="tablist"
            aria-label={uiText(lang, "Character sections", "Các mục nhân vật")}
            style={{ display: "flex", flexWrap: "wrap", gap: 3 }}
          >
            {CHARACTER_TABS.map((tab) => {
              const active = activeTab === tab.id;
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
                  {uiText(lang, tab.en, tab.vi)}
                </button>
              );
            })}
          </div>

          {/* Tab content */}
          {activeTab === "interact" && (
            <CharacterInteractTab
              data={data}
              lang={lang}
              onOpenBiography={() => setActiveTab("biography")}
              onRefetch={query.refetch}
            />
          )}
          {activeTab === "overview" && <CharacterOverviewTab data={data} lang={lang} />}
          {activeTab === "biography" && <CharacterBiographyTab data={data} lang={lang} />}
          {activeTab === "combat" && <CharacterCombatTab data={data} lang={lang} />}
          {activeTab === "equipment" && <CharacterEquipmentTab data={data} lang={lang} />}
          {activeTab === "fate" && <CharacterFateTab data={data} lang={lang} />}

          {/* Bottom quick-links bar matching 02_character.png */}
          <div
            style={{
              display: "flex",
              flexWrap: "wrap",
              alignItems: "center",
              gap: 4,
              paddingTop: 4,
              borderTop: "1px solid var(--ttd-sepia-line)",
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
                  padding: "2px 3px",
                  border: "none",
                  background: "transparent",
                  color: "var(--ttd-ink-dark)",
                  fontFamily: "var(--ttd-font-body)",
                  fontSize: 10.5,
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
              onClick={() => navigateToWindow("world_legends", data.person_id)}
              style={{
                marginLeft: "auto",
                display: "inline-flex",
                alignItems: "center",
                gap: 4,
                padding: "3px 7px",
                borderRadius: 3,
                border: "1px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-tab-active-bg)",
                color: "var(--ttd-gold-tab)",
                fontFamily: "var(--ttd-font-body)",
                fontSize: 10.5,
                fontWeight: 600,
                cursor: "pointer",
                whiteSpace: "nowrap",
              }}
            >
              <img src="/assets/icons/ui/badge_observer_eye.png" alt="" width={13} height={13} style={{ objectFit: "contain" }} />
              {uiText(lang, "Ascend to Observer View", "Thiên Đạo Quan Sát")}
            </button>
          </div>
        </>
      )}
    </div>
  );
}

export default CharacterPanel;
