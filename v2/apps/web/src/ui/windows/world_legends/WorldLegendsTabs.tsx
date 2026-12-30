/**
 * Sub-tabs for World Legends (`world_legends/`):
 * `Wars & Treaties` (live border scrubber event + rich war cards),
 * `Sect Dynasties` (tenures, founded/fell, no disclaimer stub),
 * `Artifact Provenance` (han name, current place, event provenance chain),
 * `Hall of Immortals`, and re-exports of `LegendsArcsTab` & `LegendsLedgerTab`.
 */

import { useMemo, useState, type CSSProperties } from "react";
import {
  FILTER_ROW_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  formatNum,
  formatRealm,
  formatSeason,
  humanizeSlug,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import type { PortraitManifest } from "../character/portrait_resolver.js";
import {
  LEGENDS_CLASH_ICON,
  LEGENDS_DEATH_ICON,
  LEGENDS_MEMORIAL_ICON,
  LEGENDS_RELIC_ICON,
  emitBorderScrubberChanged,
  filterLegendDynasties,
  filterLegendRelics,
  filterLegendWars,
  findEraForYear,
  formatHegemonyRankLabel,
  isValidHegemonyRank,
  isWarActiveInYear,
  resolveRankMedalUrl,
  type ExtendedWorldLegendsView,
} from "./world_legends_helpers.js";

export type { ExtendedWorldLegendsView };
export { LegendsArcsTab } from "./LegendsArcsTab.js";
export { LegendsLedgerTab } from "./world_legends_ledger.js";

const CARD_STYLE: CSSProperties = {
  display: "flex", alignItems: "flex-start", gap: 10, padding: 8,
  border: "1px solid var(--ttd-sepia-line)", borderRadius: 2,
  backgroundColor: "var(--ttd-parchment-card)", color: "var(--ttd-ink-dark)",
};
const PAPER_SECTION: CSSProperties = {
  ...SECTION_STYLE, backgroundColor: "var(--ttd-parchment-card)", borderColor: "var(--ttd-sepia-line)",
};
const MEDALLION_SOCKET_STYLE: CSSProperties = {
  width: 36, height: 36, flexShrink: 0, display: "inline-flex", alignItems: "center", justifyContent: "center",
  borderRadius: 3, border: "1px solid var(--ttd-brass-bright)", backgroundColor: "var(--ttd-lacquer-header)",
};
const LINK_ON_PAPER_STYLE: CSSProperties = { color: "var(--ttd-ink-link)" };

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
  if (showcaseMatch !== null && showcaseMatch[1] !== undefined) return { kind: "market", targetId: showcaseMatch[1] };
  return null;
}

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
  const minYear = Math.max(0, Math.min(data.year, ...data.eras.map((e) => e.start_year)));
  const [scrubYear, setScrubYear] = useState(data.year);
  const [scrubSeason, setScrubSeason] = useState(0);
  const [scrubberActive, setScrubberActive] = useState(false);

  const updateScrub = (nextYear: number, nextSeason: number, active = true) => {
    const clampedY = Math.max(minYear, Math.min(data.year, nextYear));
    setScrubYear(clampedY);
    setScrubSeason(nextSeason);
    setScrubberActive(active);
    emitBorderScrubberChanged(clampedY, nextSeason);
  };

  const activeEraAtScrub = useMemo(() => findEraForYear(data.eras, scrubYear), [data.eras, scrubYear]);
  const activeWarsAtScrub = useMemo(
    () => (data.wars ?? []).filter((w) => isWarActiveInYear(w, scrubYear, data.year)),
    [data.wars, data.year, scrubYear],
  );
  const fallenByScrub = useMemo(
    () => data.legends.filter((l) => l.death_year !== null && l.death_year <= scrubYear).length,
    [data.legends, scrubYear],
  );

  const allFilteredWars = useMemo(() => {
    const base = filterLegendWars(data.wars ?? [], data.eras, data.year, subFilter, searchFold, eraFilter, sortOrder);
    if (!scrubberActive || scrubYear >= data.year) return base;
    return base.filter((w) => (w.start_year ?? data.year) <= scrubYear);
  }, [data.eras, data.wars, data.year, eraFilter, scrubYear, scrubberActive, searchFold, sortOrder, subFilter]);

  const wars = allFilteredWars.slice(pageStart, pageStart + pageSize);

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="legends-wars-tab">
      <section style={PAPER_SECTION} data-testid="legends-border-scrubber">
        <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
          <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", letterSpacing: "0.06em" }}>
            {uiText(lang, "BORDERS OVER THE CENTURIES", "BIÊN GIỚI QUA CÁC THẾ KỶ", "百年疆界变迁")}
          </strong>
          {scrubberActive && scrubYear < data.year ? (
            <button
              type="button"
              className="ttd-tooltip-link"
              data-testid="btn-legends-scrubber-reset"
              style={{ ...LINK_ON_PAPER_STYLE, fontSize: "var(--ttd-text-xs)" }}
              onClick={() => updateScrub(data.year, 0, false)}
            >
              {uiText(lang, `Reset to Y${data.year}`, `Về năm Y${data.year}`, `重置至 Y${data.year}`)}
            </button>
          ) : (
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Filters wars & dispatches border map event", "Lọc chiến sự & phát tín hiệu biên giới", "筛选战事并联动疆界图")}
            </span>
          )}
        </div>
        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
          <button type="button" className="ttd-wood-btn" data-testid="btn-legends-scrub-prev" onClick={() => updateScrub(scrubYear - 1, scrubSeason)}>-1Y</button>
          <input
            type="range"
            min={minYear}
            max={Math.max(minYear + 1, data.year)}
            value={Math.min(Math.max(scrubYear, minYear), Math.max(minYear + 1, data.year))}
            onChange={(ev) => updateScrub(Number(ev.target.value), scrubSeason)}
            data-testid="legends-scrubber-range"
            aria-label={uiText(lang, "Historical border year", "Năm lịch sử biên giới", "历史疆界年份")}
            style={{ flex: 1, minWidth: 140 }}
          />
          <button type="button" className="ttd-wood-btn" data-testid="btn-legends-scrub-next" onClick={() => updateScrub(scrubYear + 1, scrubSeason)}>+1Y</button>
          <select
            value={scrubSeason}
            data-testid="legends-scrubber-season"
            onChange={(ev) => updateScrub(scrubYear, Number(ev.target.value))}
            aria-label={uiText(lang, "Historical season", "Mùa lịch sử", "历史季节")}
            style={{ height: 28, padding: "2px 6px", borderRadius: 2, border: "1px solid var(--ttd-brass-line)", backgroundColor: "var(--ttd-lacquer-bg)", color: "var(--ttd-gold-text)", fontSize: "var(--ttd-text-xs)" }}
          >
            {[0, 1, 2, 3].map((s) => <option key={s} value={s}>{formatSeason(s, lang)}</option>)}
          </select>
          <span data-testid="legends-scrubber-readout" style={{ fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
            Y{scrubYear} {formatSeason(scrubSeason, lang)}
          </span>
        </div>
        <div
          data-testid="legends-scrubber-snapshot"
          style={{
            display: "flex", flexWrap: "wrap", gap: 8, paddingTop: 4,
            borderTop: "1px solid var(--ttd-parchment-border)", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)",
          }}
        >
          <span>{uiText(lang, "Era", "Kỷ nguyên", "纪元")}: <strong style={{ color: "var(--ttd-ink-dark)" }}>{activeEraAtScrub?.name ?? "—"}</strong></span>
          <span>·</span>
          <span>{uiText(lang, "Wars active", "Chiến sự bùng nổ", "活跃战事")}: <strong style={{ color: "var(--ttd-ink-dark)" }}>{activeWarsAtScrub.length}</strong></span>
          <span>·</span>
          <span>{uiText(lang, "Fallen by year", "Vẫn lạc tới năm này", "截至该年陨落")}: <strong style={{ color: "var(--ttd-ink-dark)" }}>{fallenByScrub}</strong></span>
        </div>
      </section>

      {wars.length > 0 ? (
        <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
          {wars.map((w, idx) => {
            const st = (w.status ?? "active").toLowerCase();
            const isEnded = st === "ended" || st === "concluded";
            return (
              <article key={w.war_id ?? `war-${idx}`} style={CARD_STYLE} data-testid={`legends-war-card-${w.war_id ?? idx}`}>
                <span style={MEDALLION_SOCKET_STYLE}>
                  <img src={LEGENDS_CLASH_ICON} alt="" aria-hidden="true" width={22} height={22} decoding="sync" />
                </span>
                <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
                  <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", fontWeight: 600 }}>
                      Y{w.start_year ?? data.year}{typeof w.end_year === "number" ? `–Y${w.end_year}` : ""}
                      {w.ordinal_name ? ` · ${w.ordinal_name}` : ""}
                    </span>
                    <div style={{ display: "inline-flex", gap: 4, flexWrap: "wrap" }}>
                      {w.treaty_kind && <span style={PILL_BADGE_STYLE}>{humanizeSlug(w.treaty_kind)}</span>}
                      <span style={{ ...PILL_BADGE_STYLE, backgroundColor: isEnded ? "var(--ttd-parchment-base)" : "var(--ttd-crimson-lacquer)", color: isEnded ? "var(--ttd-ink-dark)" : "var(--ttd-gold-tab)" }}>
                        {humanizeSlug(w.outcome ?? w.status ?? "active")}
                      </span>
                    </div>
                  </div>
                  <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-compact)", fontWeight: 700 }}>
                    {w.attacker_id ? (
                      <button type="button" className="ttd-tooltip-link" style={LINK_ON_PAPER_STYLE} onClick={() => navigateToWindow("sect", w.attacker_id)}>{w.attacker_name ?? w.attacker_id}</button>
                    ) : <span>{w.attacker_name ?? "?"}</span>}
                    <span style={{ color: "var(--ttd-ink-muted)", fontWeight: 400 }}>vs</span>
                    {w.defender_id ? (
                      <button type="button" className="ttd-tooltip-link" style={LINK_ON_PAPER_STYLE} onClick={() => navigateToWindow("sect", w.defender_id)}>{w.defender_name ?? w.defender_id}</button>
                    ) : <span>{w.defender_name ?? "?"}</span>}
                  </div>
                  {(typeof w.casualties === "number" || (w.commanders?.length ?? 0) > 0 || (w.transferred_places?.length ?? 0) > 0 || w.cause_ref) && (
                    <div style={{ display: "flex", gap: 8, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {typeof w.casualties === "number" && <span>{uiText(lang, "Casualties", "Thương vong", "伤亡")}: <strong>{formatNum(w.casualties, 0)}</strong></span>}
                      {(w.commanders?.length ?? 0) > 0 && <span>{uiText(lang, "Commanders", "Thống soái", "统帅")}: {w.commanders!.join(", ")}</span>}
                      {(w.transferred_places?.length ?? 0) > 0 && <span>{uiText(lang, "Ceded", "Đổi chủ", "易主")}: {w.transferred_places!.join(", ")}</span>}
                      {w.cause_ref && <span>{uiText(lang, "Cause", "Duyên cớ", "起因")}: {w.cause_ref}</span>}
                    </div>
                  )}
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
                const validRank = isValidHegemonyRank(gp.hegemony_rank);
                const medal = validRank ? resolveRankMedalUrl(gp.hegemony_rank) : null;
                return (
                  <tr key={gp.sect_id}>
                    <td style={TABLE_CELL_STYLE}>{medal !== null ? <img src={medal} alt={`#${gp.hegemony_rank}`} width={18} height={18} decoding="sync" style={{ verticalAlign: "middle" }} /> : formatHegemonyRankLabel(gp.hegemony_rank)}</td>
                    <td style={TABLE_CELL_STYLE}><button type="button" className="ttd-tooltip-link" style={LINK_ON_PAPER_STYLE} onClick={() => navigateToWindow("sect", gp.sect_id)}>{gp.name}</button></td>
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

/** Artifact provenance cards rendered with medallion sockets, `name_han`, `current_place`, and provenance chain. */
export function LegendsRelicsTab({
  data, lang, subFilter = "all", searchFold = "", sortOrder = "newest", pageStart = 0, pageSize = 20,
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
        <span data-testid="legends-relics-empty">{uiText(lang, "No legendary relics catalogued yet.", "Chưa ghi nhận thần bảo cổ đại nào trong sử sách.", "史志中尚未收录上古神宝。")}</span>
      </div>
    );
  }
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="legends-relics-tab">
      {relics.map((rel, idx) => {
        const target = resolveLegendHolderTarget(rel.holder_id);
        const holderLabel = rel.holder_name ?? rel.holder_id ?? "—";
        const events = rel.events ?? [];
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
            <span style={MEDALLION_SOCKET_STYLE}><img src={LEGENDS_RELIC_ICON} alt="" aria-hidden="true" width={22} height={22} decoding="sync" /></span>
            <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
                <strong style={{ fontSize: "var(--ttd-text-compact)" }}>
                  {rel.name || rel.relic_id}
                  {rel.name_han ? <span style={{ color: "var(--ttd-ink-muted)", fontWeight: 400 }}> ({rel.name_han})</span> : null}
                </strong>
                <span style={PILL_BADGE_STYLE}>{uiText(lang, `Grade ${rel.grade}`, `Bậc ${rel.grade}`, `${rel.grade}阶`)}</span>
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", display: "flex", gap: 8, flexWrap: "wrap" }}>
                <span>
                  {uiText(lang, "Current holder: ", "Chủ nhân hiện tại: ", "当前持有者：")}
                  {target !== null ? (
                    <button type="button" className="ttd-tooltip-link" style={LINK_ON_PAPER_STYLE} onClick={() => navigateToWindow(target.kind, target.targetId)}>{holderLabel}</button>
                  ) : <span>{holderLabel}</span>}
                </span>
                {rel.current_place && <span>· {uiText(lang, "Place", "Địa điểm", "所在")}: {rel.current_place}</span>}
              </div>
              {events.length > 0 && (
                <div data-testid={`legends-relic-chain-${rel.relic_id}`} style={{ display: "flex", flexDirection: "column", gap: 2, marginTop: 2, paddingLeft: 8, borderLeft: "2px solid var(--ttd-brass-bright)", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {events.map((ev, eIdx) => (
                    <div key={`${rel.relic_id}-ev-${eIdx}`}>
                      <strong style={{ color: "var(--ttd-ink-gilt)" }}>Y{ev.year}</strong>
                      {ev.kind ? ` · ${humanizeSlug(ev.kind)}` : ""}
                      {ev.actor_name ? ` — ${ev.actor_name}` : ""}
                      {ev.place_name ? ` (${ev.place_name})` : ""}
                      {ev.note ? `: ${ev.note}` : ""}
                    </div>
                  ))}
                </div>
              )}
            </div>
          </article>
        );
      })}
    </div>
  );
}

/** Sect Dynasties view backed by live `great_powers` (`founded`/`fell`, tenures list, Hall of Immortals). */
export function LegendsDynastiesTab({
  data, lang, subFilter = "all", searchFold = "", sortOrder = "newest", pageStart = 0, pageSize = 20, manifest,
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
        {uiText(lang, `Active sects: ${data.active_sect_count} · Fallen sects: ${data.fallen_sect_count}`, `Tông môn còn tồn tại: ${data.active_sect_count} · Đã sụp đổ: ${data.fallen_sect_count}`, `存续宗门：${data.active_sect_count} · 已覆灭：${data.fallen_sect_count}`)}
      </div>
      {sects.map((gp) => {
        const validRank = isValidHegemonyRank(gp.hegemony_rank);
        const rankLabel = formatHegemonyRankLabel(gp.hegemony_rank);
        const medal = validRank ? resolveRankMedalUrl(gp.hegemony_rank) : null;
        const isFallen = gp.status.toLowerCase() === "fallen";
        const tenures = gp.tenures ?? [];
        const sectTip = createTooltipTriggerProps<HTMLButtonElement>({
          entityKey: gp.sect_id,
          inlineFallback: buildInlineTooltip(gp.sect_id, gp.name, `${validRank ? `${rankLabel} · ` : ""}${humanizeSlug(gp.alignment)} · ${gp.member_count} ${uiText(lang, "disciples", "đệ tử", "名弟子")}`),
        });
        return (
          <article key={gp.sect_id} style={CARD_STYLE}>
            <span style={MEDALLION_SOCKET_STYLE}><img src={medal ?? "/assets/icons/ui/win_sect.png"} alt="" aria-hidden="true" width={22} height={22} decoding="sync" /></span>
            <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
              <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
                <button type="button" className="ttd-tooltip-link" style={{ ...LINK_ON_PAPER_STYLE, fontWeight: 700, fontSize: "var(--ttd-text-compact)" }} onClick={() => navigateToWindow("sect", gp.sect_id)} {...sectTip}>
                  {validRank ? `${rankLabel} ${gp.name}` : gp.name}
                </button>
                <span style={{ ...PILL_BADGE_STYLE, backgroundColor: isFallen ? "var(--ttd-finder-fallen-bg)" : "var(--ttd-codex-known-bg)", color: "var(--ttd-gold-tab)" }}>
                  {humanizeSlug(gp.status)}
                </span>
              </div>
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", display: "flex", gap: 8, flexWrap: "wrap" }}>
                <span>{humanizeSlug(gp.alignment)} · {gp.member_count} {uiText(lang, "disciples", "đệ tử", "名弟子")}</span>
                {typeof gp.founded_year === "number" && <span>· {uiText(lang, "Founded", "Lập tông", "立宗")} Y{gp.founded_year}</span>}
                {typeof gp.fell_year === "number" && <span>· {uiText(lang, "Fell", "Sụp đổ", "覆灭")} Y{gp.fell_year}</span>}
                {gp.earlier_lineage_lost && <span style={{ fontStyle: "italic" }}>· {uiText(lang, "Earlier lineage lost", "Thế hệ đầu thất truyền", "早期传承已佚")}</span>}
              </div>
              {tenures.length > 0 && (
                <div style={{ display: "flex", flexDirection: "column", gap: 2, marginTop: 2, paddingLeft: 8, borderLeft: "2px solid var(--ttd-sepia-line)", fontSize: "var(--ttd-text-xs)" }}>
                  {tenures.map((ten, tIdx) => (
                    <div key={`${gp.sect_id}-ten-${tIdx}`}>
                      {ten.leader_id ? (
                        <button type="button" className="ttd-tooltip-link" style={LINK_ON_PAPER_STYLE} onClick={() => navigateToWindow("character", ten.leader_id!)}>{ten.leader_name}</button>
                      ) : <strong>{ten.leader_name}</strong>}{" "}
                      <span style={{ color: "var(--ttd-ink-muted)" }}>(Y{ten.start_year}–{ten.end_year ?? uiText(lang, "Present", "Nay", "今")}){ten.note ? ` · ${ten.note}` : ""}</span>
                    </div>
                  ))}
                </div>
              )}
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
  data, lang, manifest,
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
          {filter !== "all" ? (isSampled ? `${rows.length} · (${data.legends.length} / ${data.legends_total})` : `${rows.length} / ${data.legends.length}`) : (isSampled ? `${data.legends.length} / ${data.legends_total}` : data.legends.length)}
        </span>
      </h3>
      {isSampled && (
        <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }} data-testid="legends-immortals-sample-note">
          {uiText(lang, `Showing top ${data.legends.length} notable legends (${data.legends_total} total).`, `Hiển thị top ${data.legends.length} truyền kỳ (${data.legends_total} tổng).`, `仅显示前 ${data.legends.length} 位传奇人物（共 ${data.legends_total} 位）。`)}
        </div>
      )}
      <div style={FILTER_ROW_STYLE}>
        {([["all", "All", "Tất cả", "全部"], ["living", "Living", "Còn sống", "在世"], ["fallen", "Fallen", "Vẫn lạc", "陨落"]] as const).map(([id, en, vi, zh]) => (
          <button key={id} type="button" className={`ttd-v1-tab ${filter === id ? "ttd-v1-tab-active" : ""}`} onClick={() => setFilter(id)}>{uiText(lang, en, vi, zh)}</button>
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
