/**
 * Sub-tabs for Chronicle of Ages & Legends (`world_legends/`):
 * `Wars`, `Relics`, `Hall of Immortals`, and `Ledger` — strictly real live data, zero invented relics.
 */

import { useState } from "react";
import type { WorldLegendsView } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  formatRealm,
  humanizeSlug,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
  type UiLang,
} from "../../components/index.js";
import type { PortraitManifest } from "../character/portrait_resolver.js";
import {
  LEGENDS_CLASH_ICON,
  LEGENDS_DEATH_ICON,
  LEGENDS_MEMORIAL_ICON,
  LEGENDS_RELIC_BANNER,
  LEGENDS_RELIC_ICON,
  LEGENDS_WAR_BANNER,
  resolveRankMedalUrl,
} from "./world_legends_helpers.js";

export function LegendsWarsTab({
  data,
  lang,
}: {
  readonly data: WorldLegendsView;
  readonly lang: UiLang;
}) {
  return (
    <section style={SECTION_STYLE} data-testid="legends-wars-tab">
      <div style={{ position: "relative", height: 58, borderRadius: 4, overflow: "hidden", border: "1px solid var(--ttd-sepia-line)" }}>
        <img src={LEGENDS_WAR_BANNER} alt={uiText(lang, "Great Wars", "Đại Chiến")} style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} />
        <div style={{ position: "absolute", inset: 0, display: "flex", alignItems: "center", gap: 8, padding: "6px 10px", background: "linear-gradient(90deg, var(--ttd-lacquer-translucent) 0%, transparent 100%)", color: "var(--ttd-gold-text)" }}>
          <img src={LEGENDS_CLASH_ICON} alt="" aria-hidden="true" width={24} height={24} />
          <strong>{uiText(lang, "Great Wars & Hegemony", "Đại Chiến & Tranh Bá")}</strong>
        </div>
      </div>

      <div style={{ overflowX: "auto" }}>
        <table style={TABLE_STYLE}>
          <thead>
            <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
              <th style={TABLE_CELL_STYLE}>#</th>
              <th style={TABLE_CELL_STYLE}>{uiText(lang, "Sect", "Tông môn")}</th>
              <th style={TABLE_CELL_STYLE}>{uiText(lang, "Status", "Trạng thái")}</th>
              <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Members", "Đệ tử")}</th>
            </tr>
          </thead>
          <tbody>
            {data.great_powers.map((gp) => {
              const medal = resolveRankMedalUrl(gp.hegemony_rank);
              return (
                <tr key={gp.sect_id}>
                  <td style={TABLE_CELL_STYLE}>
                    {medal !== null ? (
                      <img src={medal} alt={`#${gp.hegemony_rank}`} width={18} height={18} style={{ verticalAlign: "middle" }} />
                    ) : (
                      gp.hegemony_rank
                    )}
                  </td>
                  <td style={TABLE_CELL_STYLE}>
                    <button type="button" className="ttd-tooltip-link" onClick={() => navigateToWindow("sect", gp.sect_id)}>
                      {gp.name}
                    </button>
                  </td>
                  <td style={TABLE_CELL_STYLE}>{humanizeSlug(gp.status)}</td>
                  <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                    {gp.member_count}
                  </td>
                </tr>
              );
            })}
          </tbody>
        </table>
      </div>
    </section>
  );
}

/** Honest relics panel — zero hardcoded fake relics. */
export function LegendsRelicsTab({ lang }: { readonly lang: UiLang }) {
  return (
    <section style={SECTION_STYLE} data-testid="legends-relics-tab">
      <div style={{ position: "relative", height: 58, borderRadius: 4, overflow: "hidden", border: "1px solid var(--ttd-sepia-line)" }}>
        <img src={LEGENDS_RELIC_BANNER} alt={uiText(lang, "Legendary Relics", "Thần Bảo")} style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} />
        <div style={{ position: "absolute", inset: 0, display: "flex", alignItems: "center", gap: 8, padding: "6px 10px", background: "linear-gradient(90deg, var(--ttd-lacquer-translucent) 0%, transparent 100%)", color: "var(--ttd-gold-text)" }}>
          <img src={LEGENDS_RELIC_ICON} alt="" aria-hidden="true" width={24} height={24} />
          <strong>{uiText(lang, "Legendary Relics & Provenance", "Thần Bảo Cổ Đại")}</strong>
        </div>
      </div>

      <div style={NOTICE_STYLE} data-testid="legends-relics-empty">
        {uiText(
          lang,
          "No live world relic provenance records are exposed by WorldLegendsView yet (placeholder relic catalog removed).",
          "Máy chủ WorldLegendsView chưa cung cấp hồ sơ thần bảo thế giới thực tế (đã gỡ danh sách mẫu tĩnh).",
        )}
      </div>
    </section>
  );
}

export function LegendsImmortalsTab({
  data,
  lang,
  manifest,
}: {
  readonly data: WorldLegendsView;
  readonly lang: UiLang;
  readonly manifest: PortraitManifest | null;
}) {
  const [filter, setFilter] = useState<"all" | "living" | "fallen">("all");
  const rows = data.legends.filter((leg) => {
    if (filter === "living") return leg.death_year === null;
    if (filter === "fallen") return leg.death_year !== null;
    return true;
  });

  return (
    <section style={SECTION_STYLE} data-testid="legends-immortals-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src={LEGENDS_DEATH_ICON} alt="" aria-hidden="true" width={18} height={18} />
          {uiText(lang, "Hall of Immortals & Fallen", "Tiên Bảng & Vẫn Lạc")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>{rows.length}</span>
      </h3>

      <div style={FILTER_ROW_STYLE}>
        {(
          [
            ["all", "All", "Tất cả"],
            ["living", "Living", "Còn sống"],
            ["fallen", "Fallen", "Vẫn lạc"],
          ] as const
        ).map(([id, en, vi]) => (
          <button
            key={id}
            type="button"
            className={`ttd-btn ttd-btn-compact ${filter === id ? "ttd-btn-active" : ""}`}
            onClick={() => setFilter(id)}
          >
            {uiText(lang, en, vi)}
          </button>
        ))}
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
        {rows.slice(0, 30).map((leg) => {
          const portrait =
            leg.death_year !== null
              ? LEGENDS_MEMORIAL_ICON
              : resolvePortraitUrl(
                  {
                    person_id: leg.person_id,
                    name: leg.name,
                    age: 120,
                    realm_index: leg.realm_index,
                    sect_id: null,
                    sect_name: null,
                  },
                  manifest,
                );
          return (
            <button
              key={leg.person_id}
              type="button"
              onClick={() => navigateToWindow("character", leg.person_id)}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 8,
                padding: "6px 8px",
                border: "1px solid var(--ttd-parchment-border)",
                borderRadius: 4,
                backgroundColor: "var(--ttd-parchment-light)",
                color: "var(--ttd-ink-dark)",
                textAlign: "left",
                cursor: "pointer",
              }}
            >
              <img
                src={portrait}
                alt={leg.name}
                width={28}
                height={28}
                style={{ flexShrink: 0, objectFit: "cover", borderRadius: "50%", border: "1.5px solid var(--ttd-sepia-line)" }}
              />
              <div style={{ flex: 1, minWidth: 0 }}>
                <strong style={{ color: leg.death_year === null ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)" }}>
                  {leg.name}
                </strong>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {leg.epitaph}
                  {leg.death_year !== null ? ` · Y${leg.death_year}` : ""}
                </div>
              </div>
              <span style={PILL_BADGE_STYLE}>{formatRealm(leg.realm_index, lang)}</span>
            </button>
          );
        })}
      </div>
    </section>
  );
}

/** Live aggregate chronicle ledger built strictly from `WorldLegendsView`. */
export function LegendsLedgerTab({
  data,
  lang,
}: {
  readonly data: WorldLegendsView;
  readonly lang: UiLang;
}) {
  const livingLegends = data.legends.filter((l) => l.death_year === null).length;
  const fallenLegends = data.legends.length - livingLegends;
  const totalPowerMembers = data.great_powers.reduce((acc, g) => acc + g.member_count, 0);

  return (
    <section style={SECTION_STYLE} data-testid="legends-ledger-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "World Annals Ledger", "Sổ Tổng Hợp Sử Liệu")}</span>
        <span style={SUBTLE_LABEL_STYLE}>Y{data.year}</span>
      </h3>
      <div style={{ overflowX: "auto" }}>
        <table style={TABLE_STYLE}>
          <tbody>
            <tr>
              <td style={TABLE_CELL_STYLE}>{uiText(lang, "Recorded Eras", "Số kỷ nguyên")}</td>
              <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{data.eras.length}</td>
            </tr>
            <tr>
              <td style={TABLE_CELL_STYLE}>{uiText(lang, "Active Sects", "Tông môn tồn tại")}</td>
              <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{data.active_sect_count}</td>
            </tr>
            <tr>
              <td style={TABLE_CELL_STYLE}>{uiText(lang, "Fallen Sects", "Tông môn diệt vong")}</td>
              <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{data.fallen_sect_count}</td>
            </tr>
            <tr>
              <td style={TABLE_CELL_STYLE}>{uiText(lang, "Great Power Members", "Tổng đệ tử cường quyền")}</td>
              <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{totalPowerMembers}</td>
            </tr>
            <tr>
              <td style={TABLE_CELL_STYLE}>{uiText(lang, "Living / Fallen Legends", "Cao thủ sống / đã mất")}</td>
              <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{livingLegends} / {fallenLegends}</td>
            </tr>
          </tbody>
        </table>
      </div>
    </section>
  );
}
