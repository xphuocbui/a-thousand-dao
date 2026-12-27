/**
 * Sub-tabs for World Legends (`world_legends/`):
 * `Wars & Treaties`, `Sect Dynasties`, `Artifact Provenance`, `Live Dramas`,
 * `Hall of Immortals`, and `World Ledger`.
 *
 * Preserves all backwards-compatible exports (`LegendsWarsTab`, `LegendsRelicsTab`,
 * `LegendsImmortalsTab`, `LegendsLedgerTab`, `resolveLegendHolderTarget`) while
 * rendering v1 medallion chronicle cards (`36x36` dark socket on matte paper).
 */

import { useState, type CSSProperties } from "react";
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
  formatSeason,
  humanizeSlug,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { PortraitManifest } from "../character/portrait_resolver.js";
import {
  LEGENDS_CLASH_ICON,
  LEGENDS_DEATH_ICON,
  LEGENDS_ERA_MEDALLION,
  LEGENDS_MEMORIAL_ICON,
  LEGENDS_RELIC_ICON,
  filterLegendDynasties,
  filterLegendRelics,
  filterLegendWars,
  resolveEraBannerUrl,
  resolveRankMedalUrl,
} from "./world_legends_helpers.js";

export type ExtendedWorldLegendsView = WorldLegendsView;

const CARD_STYLE: CSSProperties = {
  display: "flex",
  alignItems: "flex-start",
  gap: 10,
  padding: 8,
  border: "1px solid var(--ttd-sepia-line)",
  borderRadius: 2,
  backgroundColor: "var(--ttd-parchment-card)",
  color: "var(--ttd-ink-dark)",
};

const PAPER_SECTION: CSSProperties = {
  ...SECTION_STYLE,
  backgroundColor: "var(--ttd-parchment-card)",
  borderColor: "var(--ttd-sepia-line)",
};

const MEDALLION_SOCKET_STYLE: CSSProperties = {
  width: 36,
  height: 36,
  flexShrink: 0,
  display: "inline-flex",
  alignItems: "center",
  justifyContent: "center",
  borderRadius: 3,
  border: "1px solid var(--ttd-brass-bright)",
  backgroundColor: "var(--ttd-lacquer-header)",
};

/** Resolves a relic `holder_id` into a navigable window target (`character`/`sect`/`places`/`market`). */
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

const LINK_ON_PAPER_STYLE: CSSProperties = { color: "var(--ttd-ink-link)" };

export function LegendsWarsTab({
  data,
  lang,
  subFilter = "all",
  searchFold = "",
  sortOrder = "newest",
  eraFilter = "all",
  pageStart = 0,
  pageSize = 20,
}: {
  readonly data: ExtendedWorldLegendsView;
  readonly lang: UiLang;
  readonly subFilter?: string;
  readonly searchFold?: string;
  readonly sortOrder?: "newest" | "oldest";
  readonly eraFilter?: string;
  readonly pageStart?: number;
  readonly pageSize?: number;
}) {
  const [scrubYear, setScrubYear] = useState(data.year);
  const [scrubSeason, setScrubSeason] = useState(0);
  const minYear = Math.max(0, Math.min(data.year, ...data.eras.map((e) => e.start_year)));
  const allFilteredWars = filterLegendWars(data.wars ?? [], data.eras, data.year, subFilter, searchFold, eraFilter, sortOrder);
  const wars = allFilteredWars.slice(pageStart, pageStart + pageSize);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="legends-wars-tab">
      <section style={PAPER_SECTION}>
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
          <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", letterSpacing: "0.06em" }}>
            {uiText(lang, "BORDERS OVER THE CENTURIES", "BIÊN GIỚI QUA CÁC THẾ KỶ", "百年疆界变迁")}
          </strong>
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
            {uiText(lang, "Read-only timeline preview", "Xem trước mốc thời gian", "只读时间预览")}
          </span>
        </div>
        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          <button type="button" className="ttd-wood-btn" onClick={() => setScrubYear((y) => Math.max(minYear, y - 1))}>-1Y</button>
          <input
            type="range"
            min={minYear}
            max={Math.max(minYear + 1, data.year)}
            value={Math.min(Math.max(scrubYear, minYear), Math.max(minYear + 1, data.year))}
            onChange={(ev) => setScrubYear(Number(ev.target.value))}
            aria-label={uiText(lang, "Historical border year", "Năm lịch sử biên giới", "历史疆界年份")}
            style={{ flex: 1, minWidth: 140 }}
          />
          <button type="button" className="ttd-wood-btn" onClick={() => setScrubYear((y) => Math.min(data.year, y + 1))}>+1Y</button>
          <select
            value={scrubSeason}
            onChange={(ev) => setScrubSeason(Number(ev.target.value))}
            aria-label={uiText(lang, "Historical season", "Mùa lịch sử", "历史季节")}
            style={{ height: 28, padding: "2px 6px", borderRadius: 2, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-xs)" }}
          >
            {[0, 1, 2, 3].map((s) => <option key={s} value={s}>{formatSeason(s, lang)}</option>)}
          </select>
          <span style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
            Y{scrubYear} {formatSeason(scrubSeason, lang)}
          </span>
        </div>
      </section>

      {wars.length > 0 ? (
        <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
          {wars.map((w, idx) => {
            const st = (w.status ?? "active").toLowerCase();
            const isEnded = st === "ended" || st === "concluded";
            return (
              <article key={w.war_id ?? `war-${idx}`} style={CARD_STYLE}>
                <span style={MEDALLION_SOCKET_STYLE}>
                  <img src={LEGENDS_CLASH_ICON} alt="" aria-hidden="true" width={22} height={22} decoding="sync" />
                </span>
                <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
                  <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>Y{w.start_year ?? data.year}</span>
                    <span style={{ ...PILL_BADGE_STYLE, backgroundColor: isEnded ? "var(--ttd-parchment-base)" : "var(--ttd-crimson-lacquer)", color: isEnded ? "var(--ttd-ink-dark)" : "var(--ttd-gold-tab)" }}>
                      {humanizeSlug(w.status ?? "active")}
                    </span>
                  </div>
                  <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-compact)", fontWeight: 700 }}>
                    {w.attacker_id ? (
                      <button type="button" className="ttd-tooltip-link" style={LINK_ON_PAPER_STYLE} onClick={() => navigateToWindow("sect", w.attacker_id!)}>
                        {w.attacker_name ?? w.attacker_id}
                      </button>
                    ) : <span>{w.attacker_name ?? "?"}</span>}
                    <span style={{ color: "var(--ttd-ink-muted)", fontWeight: 400 }}>vs</span>
                    {w.defender_id ? (
                      <button type="button" className="ttd-tooltip-link" style={LINK_ON_PAPER_STYLE} onClick={() => navigateToWindow("sect", w.defender_id!)}>
                        {w.defender_name ?? w.defender_id}
                      </button>
                    ) : <span>{w.defender_name ?? "?"}</span>}
                  </div>
                </div>
              </article>
            );
          })}
        </div>
      ) : (
        <div style={NOTICE_STYLE}>
          {uiText(lang, "No wars recorded for this filter. Current sect hegemony standings are shown below.", "Chưa ghi nhận chiến sự theo bộ lọc này. Bảng cường quyền hiển thị bên dưới.", "当前筛选下暂无战事记载，下方显示大宗门霸权排行。")}
        </div>
      )}

      <section style={PAPER_SECTION}>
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
                      {medal !== null ? <img src={medal} alt={`#${gp.hegemony_rank}`} width={18} height={18} decoding="sync" style={{ verticalAlign: "middle" }} /> : gp.hegemony_rank}
                    </td>
                    <td style={TABLE_CELL_STYLE}>
                      <button type="button" className="ttd-tooltip-link" style={LINK_ON_PAPER_STYLE} onClick={() => navigateToWindow("sect", gp.sect_id)}>{gp.name}</button>
                    </td>
                    <td style={TABLE_CELL_STYLE}>{humanizeSlug(gp.status)}</td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>{gp.member_count}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </section>
    </div>
  );
}

/** Artifact provenance cards rendered with medallion sockets & holder entity links (`W21-12-11`, `W21-12-13`). */
export function LegendsRelicsTab({
  data,
  lang,
  subFilter = "all",
  searchFold = "",
  sortOrder = "newest",
  pageStart = 0,
  pageSize = 20,
}: {
  readonly data: ExtendedWorldLegendsView;
  readonly lang: UiLang;
  readonly subFilter?: string;
  readonly searchFold?: string;
  readonly sortOrder?: "newest" | "oldest";
  readonly pageStart?: number;
  readonly pageSize?: number;
}) {
  const relics = filterLegendRelics(data.relics ?? [], subFilter, searchFold, sortOrder).slice(pageStart, pageStart + pageSize);

  if (relics.length === 0) {
    return (
      <div style={NOTICE_STYLE} data-testid="legends-relics-tab">
        <span data-testid="legends-relics-empty">
          {uiText(lang, "No legendary relics catalogued yet.", "Chưa ghi nhận thần bảo cổ đại nào trong sử sách.", "史志中尚未收录上古神宝。")}
        </span>
      </div>
    );
  }

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="legends-relics-tab">
      {relics.map((rel, idx) => {
        const target = resolveLegendHolderTarget(rel.holder_id);
        const holderLabel = rel.holder_name ?? rel.holder_id ?? "—";
        const relTip = createTooltipTriggerProps<HTMLElement>({
          entityKey: `ui:legend-relic:${rel.relic_id || idx}`,
          inlineFallback: buildInlineTooltip(
            `ui:legend-relic:${rel.relic_id || idx}`,
            rel.name || rel.relic_id,
            `${uiText(lang, `Grade ${rel.grade}`, `Bậc ${rel.grade}`, `${rel.grade}阶`)} · ${uiText(lang, "Holder", "Chủ nhân", "持有者")}: ${holderLabel}`,
          ),
        });
        return (
          <article key={rel.relic_id || `rel-${idx}`} style={CARD_STYLE} tabIndex={0} {...relTip}>
            <span style={MEDALLION_SOCKET_STYLE}>
              <img src={LEGENDS_RELIC_ICON} alt="" aria-hidden="true" width={22} height={22} decoding="sync" />
            </span>
            <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
                <strong style={{ fontSize: "var(--ttd-text-compact)" }}>{rel.name || rel.relic_id}</strong>
                <span style={PILL_BADGE_STYLE}>{uiText(lang, `Grade ${rel.grade}`, `Bậc ${rel.grade}`, `${rel.grade}阶`)}</span>
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {uiText(lang, "Current holder: ", "Chủ nhân hiện tại: ", "当前持有者：")}
                {target !== null ? (
                  <button type="button" className="ttd-tooltip-link" style={LINK_ON_PAPER_STYLE} onClick={() => navigateToWindow(target.kind, target.targetId)}>
                    {holderLabel}
                  </button>
                ) : <span>{holderLabel}</span>}
              </div>
            </div>
          </article>
        );
      })}
    </div>
  );
}

/** Sect Dynasties view backed by live `great_powers` (`W21-12-11`, `W21-12-13`). */
export function LegendsDynastiesTab({
  data,
  lang,
  subFilter = "all",
  searchFold = "",
  sortOrder = "newest",
  pageStart = 0,
  pageSize = 20,
  manifest,
}: {
  readonly data: ExtendedWorldLegendsView;
  readonly lang: UiLang;
  readonly subFilter?: string;
  readonly searchFold?: string;
  readonly sortOrder?: "newest" | "oldest";
  readonly pageStart?: number;
  readonly pageSize?: number;
  readonly manifest: PortraitManifest | null;
}) {
  const sects = filterLegendDynasties(data.great_powers, subFilter, searchFold, sortOrder).slice(pageStart, pageStart + pageSize);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="legends-dynasties-tab">
      <div style={NOTICE_STYLE}>
        {uiText(lang, `Active sects: ${data.active_sect_count} · Fallen sects: ${data.fallen_sect_count}. Founding leader tenures are not yet streamed in this build.`, `Tông môn còn tồn tại: ${data.active_sect_count} · Đã sụp đổ: ${data.fallen_sect_count}. Niên biểu tông chủ chưa truyền tải.`, `存续宗门：${data.active_sect_count} · 已覆灭：${data.fallen_sect_count}。历代宗主世系暂未同步。`)}
      </div>
      {sects.map((gp) => {
        const medal = resolveRankMedalUrl(gp.hegemony_rank);
        const isFallen = gp.status.toLowerCase() === "fallen";
        const sectTip = createTooltipTriggerProps<HTMLButtonElement>({
          entityKey: gp.sect_id,
          inlineFallback: buildInlineTooltip(
            gp.sect_id,
            gp.name,
            `#${gp.hegemony_rank} · ${humanizeSlug(gp.alignment)} · ${gp.member_count} ${uiText(lang, "disciples", "đệ tử", "名弟子")}`,
          ),
        });
        return (
          <article key={gp.sect_id} style={CARD_STYLE}>
            <span style={MEDALLION_SOCKET_STYLE}>
              <img src={medal ?? "/assets/icons/ui/win_sect.png"} alt="" aria-hidden="true" width={22} height={22} decoding="sync" />
            </span>
            <div style={{ flex: 1, minWidth: 0 }}>
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6 }}>
                <button type="button" className="ttd-tooltip-link" style={{ ...LINK_ON_PAPER_STYLE, fontWeight: 700, fontSize: "var(--ttd-text-compact)" }} onClick={() => navigateToWindow("sect", gp.sect_id)} {...sectTip}>
                  #{gp.hegemony_rank} {gp.name}
                </button>
                <span style={{ ...PILL_BADGE_STYLE, backgroundColor: isFallen ? "var(--ttd-finder-fallen-bg)" : "var(--ttd-codex-known-bg)", color: "var(--ttd-gold-tab)" }}>
                  {humanizeSlug(gp.status)}
                </span>
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", marginTop: 2 }}>
                {humanizeSlug(gp.alignment)} · {gp.member_count} {uiText(lang, "disciples", "đệ tử", "名弟子")}
              </div>
            </div>
          </article>
        );
      })}
      {data.legends.length > 0 && <LegendsImmortalsTab data={data} lang={lang} manifest={manifest} />}
    </div>
  );
}

/** Preserved Hall of Immortals & Fallen list component (exported for contract tests). */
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
  const rows = data.legends.filter((leg) => (filter === "living" ? leg.death_year === null : filter === "fallen" ? leg.death_year !== null : true));
  const isSampled = data.legends_total > data.legends.length;

  return (
    <section style={PAPER_SECTION} data-testid="legends-immortals-tab">
      <h3 style={SECTION_TITLE_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img src={LEGENDS_DEATH_ICON} alt="" aria-hidden="true" width={18} height={18} />
          {uiText(lang, "Hall of Immortals & Fallen", "Tiên Bảng & Vẫn Lạc", "仙榜与陨落录")}
        </span>
        <span style={SUBTLE_LABEL_STYLE} data-testid="legends-immortals-count">
          {filter !== "all"
            ? isSampled ? `${rows.length} · (${data.legends.length} / ${data.legends_total})` : `${rows.length} / ${data.legends.length}`
            : isSampled ? `${data.legends.length} / ${data.legends_total}` : data.legends.length}
        </span>
      </h3>
      {isSampled && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="legends-immortals-sample-note">
          {uiText(lang, `Showing top ${data.legends.length} notable legends (${data.legends_total} total).`, `Hiển thị top ${data.legends.length} truyền kỳ (${data.legends_total} tổng).`, `仅显示前 ${data.legends.length} 位传奇人物（共 ${data.legends_total} 位）。`)}
        </div>
      )}
      <div style={FILTER_ROW_STYLE}>
        {([["all", "All", "Tất cả", "全部"], ["living", "Living", "Còn sống", "在世"], ["fallen", "Fallen", "Vẫn lạc", "陨落"]] as const).map(([id, en, vi, zh]) => (
          <button key={id} type="button" className={`ttd-v1-tab ${filter === id ? "ttd-v1-tab-active" : ""}`} onClick={() => setFilter(id)}>
            {uiText(lang, en, vi, zh)}
          </button>
        ))}
      </div>
      <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
        {rows.map((leg) => {
          const portrait = leg.death_year !== null
            ? LEGENDS_MEMORIAL_ICON
            : resolvePortraitUrl({ person_id: leg.person_id, name: leg.name, age: leg.age ?? 30, realm_index: leg.realm_index, sect_id: null, sect_name: null }, manifest);
          return (
            <button key={leg.person_id} type="button" onClick={() => navigateToWindow("character", leg.person_id)} style={{ ...CARD_STYLE, alignItems: "center", textAlign: "left", cursor: "pointer", width: "100%" }}>
              <img src={portrait} alt={leg.name} width={32} height={32} style={{ flexShrink: 0, objectFit: "cover", objectPosition: "top center", borderRadius: "50%", border: "1.5px solid var(--ttd-sepia-line)" }} />
              <div style={{ flex: 1, minWidth: 0 }}>
                <strong>{leg.name}</strong>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{leg.epitaph}{leg.death_year !== null ? ` · Y${leg.death_year}` : ""}</div>
              </div>
              <span style={PILL_BADGE_STYLE}>{formatRealm(leg.realm_index, lang)}</span>
            </button>
          );
        })}
      </div>
    </section>
  );
}

/** Honest v1 mortal-fog view for `Live Dramas` (`arcs`) tab (`V18` RL-L14). */
export function LegendsArcsTab({ lang }: { readonly lang: UiLang }) {
  return (
    <article style={CARD_STYLE} data-testid="legends-arcs-tab">
      <span style={MEDALLION_SOCKET_STYLE}>
        <img src="/assets/icons/ui/seal_thien_dao.png" alt="" aria-hidden="true" width={22} height={22} />
      </span>
      <div style={{ flex: 1, minWidth: 0 }}>
        <strong style={{ fontSize: "var(--ttd-text-compact)" }}>{uiText(lang, "Live Continental Dramas", "Biến Cố Đương Thời", "当世风云")}</strong>
        <p style={{ margin: "4px 0 0", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "Distant continent dramas remain veiled in mortal play — gather rumours or observe the world.", "Các biến cố phương xa vẫn bị che phủ trong phàm trần — hãy thu thập tin đồn hoặc quan sát thế gian.", "凡尘视界难窥万里风云——请广收传闻或以天道观世。")}
        </p>
      </div>
    </article>
  );
}

/** v1 `World Ledger` tab: Active Era banner card + Great Powers table + 2-col summary grid. */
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
  const activeEra = data.eras[0] ?? null;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="legends-ledger-tab">
      {activeEra !== null && (
        <section style={{ ...PAPER_SECTION, padding: 0, overflow: "hidden" }}>
          <div style={{ maxWidth: 820, width: "100%", margin: "0 auto", height: 124, overflow: "hidden", backgroundColor: "var(--ttd-lacquer-deep)" }}>
            <img src={resolveEraBannerUrl(activeEra, 0)} alt={activeEra.name} style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 35%", display: "block" }} />
          </div>
          <div style={{ padding: "8px 10px", display: "flex", alignItems: "center", gap: 10 }}>
            <span style={MEDALLION_SOCKET_STYLE}><img src={LEGENDS_ERA_MEDALLION} alt="" aria-hidden="true" width={22} height={22} /></span>
            <div style={{ flex: 1, minWidth: 0 }}>
              <strong style={{ color: "var(--ttd-ink-gilt)" }}>
                {activeEra.name} (Y{activeEra.start_year}–{activeEra.end_year ?? uiText(lang, "Now", "Nay", "今")})
              </strong>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{activeEra.summary}</div>
            </div>
          </div>
        </section>
      )}

      <section style={PAPER_SECTION}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Great Powers Hegemony", "Bảng Cường Quyền", "霸权榜单")}</span>
          <span style={SUBTLE_LABEL_STYLE}>Y{data.year}</span>
        </h3>
        <hr style={FILIGREE_RULE_STYLE} />
        <div style={{ overflowX: "auto" }}>
          <table style={TABLE_STYLE}>
            <thead>
              <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
                <th style={TABLE_CELL_STYLE}>#</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Sect", "Tông môn", "宗门")}</th>
                <th style={TABLE_CELL_STYLE}>{uiText(lang, "Standing", "Vị thế", "格局")}</th>
                <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Members", "Đệ tử", "弟子")}</th>
              </tr>
            </thead>
            <tbody>
              {data.great_powers.slice(0, 8).map((gp) => {
                const medal = resolveRankMedalUrl(gp.hegemony_rank);
                return (
                  <tr key={gp.sect_id}>
                    <td style={TABLE_CELL_STYLE}>{medal !== null ? <img src={medal} alt={`#${gp.hegemony_rank}`} width={16} height={16} decoding="sync" /> : gp.hegemony_rank}</td>
                    <td style={TABLE_CELL_STYLE}><button type="button" className="ttd-tooltip-link" style={LINK_ON_PAPER_STYLE} onClick={() => navigateToWindow("sect", gp.sect_id)}>{gp.name}</button></td>
                    <td style={TABLE_CELL_STYLE}>{humanizeSlug(gp.status)}</td>
                    <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{gp.member_count}</td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      </section>

      <section style={PAPER_SECTION}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "World Annals Ledger", "Sổ Tổng Hợp Sử Liệu", "史志总览")}</span>
          <span style={SUBTLE_LABEL_STYLE}>{data.eras.length}</span>
        </h3>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8 }}>
          <table style={TABLE_STYLE}>
            <tbody>
              <tr><td style={TABLE_CELL_STYLE}>{uiText(lang, "Recorded Eras", "Số kỷ nguyên", "已记录纪元")}</td><td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{data.eras.length}</td></tr>
              <tr><td style={TABLE_CELL_STYLE}>{uiText(lang, "Active Sects", "Tông môn tồn tại", "存续宗门")}</td><td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{data.active_sect_count}</td></tr>
              <tr><td style={TABLE_CELL_STYLE}>{uiText(lang, "Fallen Sects", "Tông môn diệt vong", "覆灭宗门")}</td><td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{data.fallen_sect_count}</td></tr>
            </tbody>
          </table>
          <table style={TABLE_STYLE}>
            <tbody>
              <tr><td style={TABLE_CELL_STYLE}>{uiText(lang, "Great Power Members", "Tổng đệ tử cường quyền", "大势力弟子总数")}</td><td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{totalPowerMembers}</td></tr>
              <tr><td style={TABLE_CELL_STYLE}>{uiText(lang, "Living / Fallen Legends", "Cao thủ sống / đã mất", "在世 / 陨落传奇")}</td><td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 600 }}>{livingTotal} / {fallenTotal}</td></tr>
            </tbody>
          </table>
        </div>
      </section>
    </div>
  );
}
