/**
 * Sub-tabs for Chronicle of Ages & Legends (`world_legends/`):
 * `Wars`, `Relics`, `Hall of Immortals`, and `Ledger`.
 *
 * Fixes RC08-P1-46 (supports optional `wars`, `relics`, `legends_total`/`fallen_legends_total`),
 * RC08-P2-04 (`zh_CN`), and RC08-P3-10 (real age when available).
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

export type ExtendedWorldLegendsView = WorldLegendsView;

/**
 * Resolves a relic `holder_id` into a navigable window target (`RC8C-P2-11`, `RC8C-P3-12`):
 * - `/^p\d+$/` -> `"character"`
 * - `/^s\d+$/` -> `"sect"`
 * - `/^l\d+$/` -> `"places"`
 * - `"showcase:l*"` -> `"market"` (stripping `"showcase:"`)
 * - Vault / claim / black_market / unknown tokens -> `null` (rendered as plain text)
 */
export function resolveLegendHolderTarget(
  holderId: string | null | undefined,
): { readonly kind: "character" | "sect" | "places" | "market"; readonly targetId: string } | null {
  if (holderId === null || holderId === undefined) return null;
  const trimmed = holderId.trim();
  if (trimmed.length === 0) return null;
  if (/^p\d+$/i.test(trimmed)) return { kind: "character", targetId: trimmed };
  if (/^s\d+$/i.test(trimmed)) return { kind: "sect", targetId: trimmed };
  if (/^l\d+$/i.test(trimmed)) return { kind: "places", targetId: trimmed };
  const showcaseMatch = /^showcase:(l\d+)$/i.exec(trimmed);
  if (showcaseMatch !== null && showcaseMatch[1] !== undefined) {
    return { kind: "market", targetId: showcaseMatch[1] };
  }
  return null;
}

export function LegendsWarsTab({
  data,
  lang,
}: {
  readonly data: ExtendedWorldLegendsView;
  readonly lang: UiLang;
}) {
  const wars = data.wars ?? [];
  return (
    <section style={SECTION_STYLE} data-testid="legends-wars-tab">
      <div style={{ position: "relative", height: 58, borderRadius: 4, overflow: "hidden", border: "1px solid var(--ttd-sepia-line)" }}>
        <img src={LEGENDS_WAR_BANNER} alt={uiText(lang, "Great Wars", "Đại Chiến", "大战")} style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} />
        <div style={{ position: "absolute", inset: 0, display: "flex", alignItems: "center", gap: 8, padding: "6px 10px", background: "linear-gradient(90deg, var(--ttd-lacquer-translucent) 0%, transparent 100%)", color: "var(--ttd-gold-text)" }}>
          <img src={LEGENDS_CLASH_ICON} alt="" aria-hidden="true" width={24} height={24} />
          <strong>{uiText(lang, "Great Wars & Hegemony", "Đại Chiến & Tranh Bá", "大战与争霸")}</strong>
        </div>
      </div>

      {wars.length > 0 ? (
        <div style={{ overflowX: "auto" }}>
          <table style={TABLE_STYLE}>
            <thead>
              <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Belligerents", "Giao chiến", "交战双方")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Status", "Trạng thái", "状态")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Year", "Năm", "年份")}</th>
              </tr>
            </thead>
            <tbody>
              {wars.map((w, idx) => (
                <tr key={w.war_id ?? `war-${idx}`}>
                  <td style={TABLE_CELL_STYLE}>
                    {w.attacker_name ?? w.attacker_id ?? "?"} vs {w.defender_name ?? w.defender_id ?? "?"}
                  </td>
                  <td style={TABLE_CELL_STYLE}>{humanizeSlug(w.status ?? "active")}</td>
                  <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{w.start_year ?? "—"}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      ) : (
        <div style={NOTICE_STYLE}>
          {uiText(
            lang,
            "No live war/treaty rows are exposed by WorldLegendsView yet; showing hegemony standing below.",
            "Máy chủ WorldLegendsView chưa trả danh sách chiến sự/hiệp ước; hiển thị bảng cường quyền bên dưới.",
            "当前视图尚未开放战事与条约列表，下方显示大宗门霸权排行。",
          )}
        </div>
      )}

      <div style={{ overflowX: "auto" }}>
        <table style={TABLE_STYLE}>
          <thead>
            <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
              <th style={TABLE_CELL_STYLE}>#</th>
              <th style={TABLE_CELL_STYLE}>{uiText(lang, "Sect", "Tông môn", "宗门")}</th>
              <th style={TABLE_CELL_STYLE}>{uiText(lang, "Status", "Trạng thái", "状态")}</th>
              <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Members", "Đệ tử", "弟子")}</th>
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

/** Relics provenance panel rendering live `data.relics` when available, honest empty state otherwise. */
export function LegendsRelicsTab({
  data,
  lang,
}: {
  readonly data: ExtendedWorldLegendsView;
  readonly lang: UiLang;
}) {
  const relics = data.relics ?? [];
  return (
    <section style={SECTION_STYLE} data-testid="legends-relics-tab">
      <div style={{ position: "relative", height: 58, borderRadius: 4, overflow: "hidden", border: "1px solid var(--ttd-sepia-line)" }}>
        <img src={LEGENDS_RELIC_BANNER} alt={uiText(lang, "Legendary Relics", "Thần Bảo", "神宝")} style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} />
        <div style={{ position: "absolute", inset: 0, display: "flex", alignItems: "center", gap: 8, padding: "6px 10px", background: "linear-gradient(90deg, var(--ttd-lacquer-translucent) 0%, transparent 100%)", color: "var(--ttd-gold-text)" }}>
          <img src={LEGENDS_RELIC_ICON} alt="" aria-hidden="true" width={24} height={24} />
          <strong>{uiText(lang, "Legendary Relics & Provenance", "Thần Bảo Cổ Đại", "上古神宝与传承")}</strong>
        </div>
      </div>

      {relics.length === 0 ? (
        <div style={NOTICE_STYLE} data-testid="legends-relics-empty">
          {uiText(
            lang,
            "No live world relic provenance records are exposed by WorldLegendsView yet.",
            "Máy chủ WorldLegendsView chưa cung cấp hồ sơ thần bảo thế giới thực tế.",
            "当前视图尚未提供世间神宝传承记录。",
          )}
        </div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
          {relics.map((rel, idx) => {
            const target = resolveLegendHolderTarget(rel.holder_id);
            const holderLabel = rel.holder_name ?? rel.holder_id ?? "—";
            return (
              <div key={rel.relic_id || `rel-${idx}`} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", padding: "6px 8px", border: "1px solid var(--ttd-parchment-border)", borderRadius: 4, backgroundColor: "var(--ttd-parchment-light)" }}>
                <strong>{rel.name || rel.relic_id}</strong>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {target !== null ? (
                    <button
                      type="button"
                      className="ttd-tooltip-link"
                      onClick={() => navigateToWindow(target.kind, target.targetId)}
                    >
                      {holderLabel}
                    </button>
                  ) : holderLabel}
                </span>
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}

export function LegendsImmortalsTab({
  data,
  lang,
  manifest,
}: {
  readonly data: ExtendedWorldLegendsView;
  readonly lang: UiLang;
  readonly manifest: PortraitManifest | null;
}) {
  const [filter, setFilter] = useState<"all" | "living" | "fallen">("all");
  const rows = data.legends.filter((leg) => {
    if (filter === "living") return leg.death_year === null;
    if (filter === "fallen") return leg.death_year !== null;
    return true;
  });

  const isSampled = data.legends_total > data.legends.length;

  return (
    <section style={SECTION_STYLE} data-testid="legends-immortals-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src={LEGENDS_DEATH_ICON} alt="" aria-hidden="true" width={18} height={18} />
          {uiText(lang, "Hall of Immortals & Fallen", "Tiên Bảng & Vẫn Lạc", "仙榜与陨落录")}
        </span>
        <span style={SUBTLE_LABEL_STYLE} data-testid="legends-immortals-count">
          {filter !== "all"
            ? isSampled
              ? `${rows.length} · (${data.legends.length} / ${data.legends_total})`
              : `${rows.length} / ${data.legends.length}`
            : isSampled
              ? `${data.legends.length} / ${data.legends_total}`
              : data.legends.length}
        </span>
      </h3>
      {isSampled && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="legends-immortals-sample-note">
          {uiText(
            lang,
            `Showing top ${data.legends.length} notable legends (${data.legends_total} total).`,
            `Hiển thị top ${data.legends.length} truyền kỳ (${data.legends_total} tổng).`,
            `仅显示前 ${data.legends.length} 位传奇人物（共 ${data.legends_total} 位）。`,
          )}
        </div>
      )}

      <div style={FILTER_ROW_STYLE}>
        {(
          [
            ["all", "All", "Tất cả", "全部"],
            ["living", "Living", "Còn sống", "在世"],
            ["fallen", "Fallen", "Vẫn lạc", "陨落"],
          ] as const
        ).map(([id, en, vi, zh]) => (
          <button
            key={id}
            type="button"
            className={`ttd-btn ttd-btn-compact ${filter === id ? "ttd-btn-active" : ""}`}
            onClick={() => setFilter(id)}
          >
            {uiText(lang, en, vi, zh)}
          </button>
        ))}
      </div>

      <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
        {rows.map((leg) => {
          const portrait =
            leg.death_year !== null
              ? LEGENDS_MEMORIAL_ICON
              : resolvePortraitUrl(
                  {
                    person_id: leg.person_id,
                    name: leg.name,
                    age: leg.age ?? 30,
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
                style={{ flexShrink: 0, objectFit: "cover", objectPosition: "top center", borderRadius: "50%", border: "1.5px solid var(--ttd-sepia-line)" }}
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

/** Live aggregate chronicle ledger reporting real totals from `WorldLegendsView` (`RC8C-P3-05`). */
export function LegendsLedgerTab({
  data,
  lang,
}: {
  readonly data: ExtendedWorldLegendsView;
  readonly lang: UiLang;
}) {
  const fallenTotal = Math.max(0, data.fallen_legends_total);
  const livingTotal = Math.max(0, data.legends_total - fallenTotal);
  const totalPowerMembers = data.great_powers.reduce((acc, g) => acc + g.member_count, 0);

  return (
    <section style={SECTION_STYLE} data-testid="legends-ledger-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span>{uiText(lang, "World Annals Ledger", "Sổ Tổng Hợp Sử Liệu", "史志总览")}</span>
        <span style={SUBTLE_LABEL_STYLE}>Y{data.year}</span>
      </h3>
      <div style={{ overflowX: "auto" }}>
        <table style={TABLE_STYLE}>
          <tbody>
            <tr>
              <td style={TABLE_CELL_STYLE}>{uiText(lang, "Recorded Eras", "Số kỷ nguyên", "已记录纪元")}</td>
              <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{data.eras.length}</td>
            </tr>
            <tr>
              <td style={TABLE_CELL_STYLE}>{uiText(lang, "Active Sects", "Tông môn tồn tại", "存续宗门")}</td>
              <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{data.active_sect_count}</td>
            </tr>
            <tr>
              <td style={TABLE_CELL_STYLE}>{uiText(lang, "Fallen Sects", "Tông môn diệt vong", "覆灭宗门")}</td>
              <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{data.fallen_sect_count}</td>
            </tr>
            <tr>
              <td style={TABLE_CELL_STYLE}>{uiText(lang, "Great Power Members", "Tổng đệ tử cường quyền", "大势力弟子总数")}</td>
              <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{totalPowerMembers}</td>
            </tr>
            <tr>
              <td style={TABLE_CELL_STYLE}>
                {uiText(lang, "Living / Fallen Legends", "Cao thủ sống / đã mất", "在世 / 陨落传奇")}
              </td>
              <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>
                {livingTotal} / {fallenTotal}
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </section>
  );
}
