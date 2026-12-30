/**
 * v1 Rankings visual components (`V18` + Lane 5):
 * - Top-3 Podium Strip (champion badge, provisional `~`, realm frame)
 * - 8/9-column Header (separate `Realm` column on `Apex Board`, observer `Rank Δ`)
 * - Live 8-column Sect Hegemony Table (0 hardcoded `"—"` stubs, `At War`, `Tier`, `Prov.`, `Treasury`, `Champs`)
 * - Power Rankings OFF State with `SettingsHint` callout
 */

import {
  InlineSymbol,
  PILL_BADGE_STYLE,
  TABLE_CELL_STYLE,
  TABLE_STYLE,
  formatNum,
  formatRealm,
  navigateToWindow,
  resolvePortraitUrl,
  uiText,
  type UiLang,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  formatRatingBreakdownTooltip,
  isRowProvisional,
  orderPodiumSlots,
  shouldShowChampionCrownBadge,
  type ExtendedRankingRowDto,
  type SectHegemonyRow,
} from "./rankings_helpers.js";

export type { SectHegemonyRow };

const PODIUM_MEDALS = [
  "/assets/icons/ui/medal_rank_1_gold.png",
  "/assets/icons/ui/medal_rank_2_silver.png",
  "/assets/icons/ui/medal_rank_3_bronze.png",
] as const;

export const RANKINGS_GRID_COLUMNS = "54px 40px minmax(0, 1.2fr) minmax(0, 0.9fr) minmax(195px, 1.1fr) 86px 74px 48px";
export const RANKINGS_APEX_GRID_COLUMNS = "54px 40px minmax(0, 1.1fr) minmax(0, 0.8fr) 118px 86px 86px 74px 48px";
export const RANKINGS_MORTAL_GRID_COLUMNS = "44px 36px minmax(92px, 1.25fr) minmax(68px, 0.85fr) minmax(195px, 1.0fr) 84px 66px 44px 86px";
export const RANKINGS_APEX_MORTAL_GRID_COLUMNS = "42px 36px minmax(92px, 1.3fr) minmax(64px, 0.85fr) 104px 52px 84px 64px 44px 86px";

export function realmRingVar(realmIndex: number): string {
  const idx = Math.max(0, Math.min(4, Math.trunc(realmIndex)));
  return `var(--ttd-realm-ring-${idx})`;
}

/** Top-3 Podium strip in classic 2-1-3 layout (silver left, gold elevated center, bronze right; `T-082`). */
export function RankingsPodiumStrip({
  rows,
  lang,
  championByPerson,
}: {
  readonly rows: readonly ExtendedRankingRowDto[];
  readonly lang: UiLang;
  readonly championByPerson?: ReadonlyMap<string, number>;
}) {
  const podiumSlots = orderPodiumSlots(rows);
  if (podiumSlots.length === 0) return null;

  return (
    <div
      data-testid="rankings-podium-strip"
      data-podium-order={podiumSlots.map((s) => s.rank).join("-")}
      style={{
        display: "grid",
        gridTemplateColumns:
          podiumSlots.length === 1
            ? "minmax(0, 1fr)"
            : podiumSlots.length === 3
              ? "minmax(0, 0.96fr) minmax(0, 1.08fr) minmax(0, 0.96fr)"
              : `repeat(${podiumSlots.length}, minmax(0, 1fr))`,
        gap: 6, alignItems: "end", flexShrink: 0,
      }}
    >
      {podiumSlots.map(({ rank, slot, row }) => {
        const isFirst = rank === 1;
        const prov = isRowProvisional(row);
        const champs = typeof row.champion_count === "number" ? row.champion_count : (championByPerson?.get(row.person_id) ?? 0);
        const showChampBadge = shouldShowChampionCrownBadge(rank, champs, true);
        const borderVar = rank === 1 ? "var(--ttd-rank-1-border)" : rank === 2 ? "var(--ttd-rank-2-border)" : "var(--ttd-rank-3-border)";
        const portrait = resolvePortraitUrl({
          person_id: row.person_id, name: row.name, age: row.age ?? 30, realm_index: row.realm_index,
          sect_id: row.sect_id, sect_name: row.sect_name, sex: row.sex ?? null, portrait_path: row.portrait_path ?? null,
        });
        const podiumTip = createTooltipTriggerProps<HTMLButtonElement>({
          entityKey: row.person_id,
          inlineFallback: buildInlineTooltip(
            row.person_id,
            `#${rank} ${row.name}`,
            `${formatRealm(row.realm_index, lang)} · L${row.level}${row.sect_name ? ` · ${row.sect_name}` : ""}\n${formatRatingBreakdownTooltip(row, lang)}`,
          ),
        });
        return (
          <button
            key={row.person_id}
            type="button"
            data-testid={`rankings-podium-${rank}`}
            data-podium-slot={slot}
            data-provisional={prov ? "true" : "false"}
            onClick={() => navigateToWindow("character", row.person_id)}
            {...podiumTip}
            style={{
              display: "flex", alignItems: "center", gap: isFirst ? 6 : 8, minHeight: isFirst ? 92 : rank === 2 ? 80 : 74,
              padding: isFirst ? "7px 8px" : "6px 8px", borderRadius: 2,
              border: `${isFirst ? 2 : 1}px solid ${borderVar}`,
              borderStyle: prov ? "dashed" : "solid",
              backgroundColor: isFirst ? "var(--ttd-rank-1-bg)" : "var(--ttd-parchment-card)",
              color: "var(--ttd-ink-dark)", cursor: "pointer", textAlign: "left",
            }}
          >
            <img src={PODIUM_MEDALS[rank - 1] ?? PODIUM_MEDALS[2]} alt={`#${rank}`} width={isFirst ? 30 : 26} height={isFirst ? 30 : 26} decoding="sync" style={{ flexShrink: 0, objectFit: "contain" }} />
            <span style={{ width: isFirst ? 54 : 48, height: isFirst ? 66 : 58, flexShrink: 0, borderRadius: 2, overflow: "hidden", border: `2px solid ${realmRingVar(row.realm_index)}`, backgroundColor: "var(--ttd-lacquer-deep)" }}>
              <img src={portrait} alt={row.name} width={isFirst ? 54 : 48} height={isFirst ? 66 : 58} decoding="sync" style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "top center", display: "block" }} />
            </span>
            <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 2 }}>
              <span style={{ fontWeight: 700, fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-link)", textDecoration: "underline", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{row.name}</span>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                {formatRealm(row.realm_index, lang)} · L{row.level}{row.sect_name ? ` · ${row.sect_name}` : ""}
              </span>
              <span style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums", flexWrap: "wrap" }}>
                <img src="/assets/icons/ui/medallion_realm_power.png" alt="" aria-hidden="true" width={14} height={14} decoding="sync" />
                <span style={{ fontStyle: prov ? "italic" : "normal" }}>{prov ? "~" : ""}{formatNum(row.rating, 0)}</span>
                {prov && (
                  <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-dim)", fontSize: "var(--ttd-text-xs)" }}>
                    {uiText(lang, "Prov.", "Tạm", "暂")}
                  </span>
                )}
                {showChampBadge && (
                  <span data-testid={`podium-champion-${row.person_id}`} style={{ ...PILL_BADGE_STYLE, display: "inline-flex", alignItems: "center", gap: 2, fontSize: "var(--ttd-text-xs)", backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)" }}>
                    <img src="/assets/icons/ui/status_star.png" alt="" aria-hidden="true" width={11} height={11} decoding="sync" />
                    ×{champs}
                  </span>
                )}
              </span>
            </div>
          </button>
        );
      })}
    </div>
  );
}

/** Tabular header bar supporting separate `Realm` column on `Apex Board`, `Power Δ`, and Mortal `Action` column. */
export function RankingsTableHeader({
  lang,
  showRealmColumn = false,
  showChallengeColumn = false,
}: {
  readonly lang: UiLang;
  readonly showRealmColumn?: boolean;
  readonly observerMode?: boolean;
  readonly showChallengeColumn?: boolean;
}) {
  const cols = showChallengeColumn
    ? (showRealmColumn ? RANKINGS_APEX_MORTAL_GRID_COLUMNS : RANKINGS_MORTAL_GRID_COLUMNS)
    : (showRealmColumn ? RANKINGS_APEX_GRID_COLUMNS : RANKINGS_GRID_COLUMNS);
  return (
    <div style={{ flexShrink: 0, backgroundColor: "var(--ttd-parchment-card)" }} data-testid="rankings-table-header">
      <div
        style={{
          display: "grid", gridTemplateColumns: cols, alignItems: "center", gap: showChallengeColumn ? 6 : 8,
          padding: "5px 8px 3px", fontSize: "var(--ttd-text-xs)", fontWeight: 700,
          color: "var(--ttd-ink-gilt)", textTransform: "uppercase", letterSpacing: "0.04em",
        }}
      >
        <span style={{ textAlign: "center" }}>#</span>
        <span />
        <span>{uiText(lang, "Name", "Danh tính", "姓名")}</span>
        <span>{uiText(lang, "Sect", "Tông môn", "宗门")}</span>
        {showRealmColumn && <span>{uiText(lang, "Realm", "Cảnh giới", "境界")}</span>}
        <span>{uiText(lang, showRealmColumn ? "Stage" : "Stage", showRealmColumn ? "Cấp" : "Cảnh giới", showRealmColumn ? "层级" : "境界")}</span>
        <span style={{ textAlign: "right" }}>{uiText(lang, "Power", "Chiến lực", "战力")}</span>
        <span style={{ textAlign: "right" }} data-testid="rankings-col-change-head">
          {uiText(lang, "Power Δ", "Lực Δ", "战力Δ")}
        </span>
        <span style={{ textAlign: "right" }}>{uiText(lang, "Fights", "Trận", "战次")}</span>
        {showChallengeColumn && (
          <span style={{ textAlign: "right" }} data-testid="rankings-col-action-head">
            {uiText(lang, "Challenge", "Khiêu chiến", "挑战")}
          </span>
        )}
      </div>
      <hr style={FILIGREE_RULE_STYLE} />
    </div>
  );
}

/** Live 8-column Sect Hegemony board (`rankings_window.gd:1577-1806`) — zero hardcoded `"—"` stubs. */
export function SectHegemonyTable({
  sects,
  lang,
  observerMode = false,
}: {
  readonly sects: readonly SectHegemonyRow[];
  readonly lang: UiLang;
  readonly observerMode?: boolean;
}) {
  return (
    <section style={{ ...PANEL_SECTION_STYLE, flex: 1, minHeight: 0, overflowY: "auto" }} data-testid="rankings-sect-hegemony-table">
      <table style={TABLE_STYLE}>
        <thead>
          <tr style={{ color: "var(--ttd-ink-gilt)", borderBottom: "1px solid var(--ttd-sepia-line)" }}>
            <th style={TABLE_CELL_STYLE}>#</th>
            <th style={TABLE_CELL_STYLE}>{observerMode ? uiText(lang, "Rank Δ", "Hạng Δ", "排名Δ") : "Δ"}</th>
            <th style={TABLE_CELL_STYLE}>{uiText(lang, "Sect", "Tông môn", "宗门")}</th>
            <th style={TABLE_CELL_STYLE}>{uiText(lang, "Tier", "Cấp", "品阶")}</th>
            <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Prov.", "Châu", "州域")}</th>
            <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Power", "Tổng chiến lực", "总战力")}</th>
            <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Treasury", "Ngân khố", "库银")}</th>
            <th style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>{uiText(lang, "Champs", "Quán quân", "魁首")}</th>
          </tr>
        </thead>
        <tbody>
          {sects.length === 0 ? (
            <tr data-testid="sect-hegemony-empty">
              <td colSpan={8} style={{ ...TABLE_CELL_STYLE, textAlign: "center", padding: "14px 8px", color: "var(--ttd-ink-muted)" }}>
                {uiText(lang, "No sects match the current filter.", "Không có tông môn nào khớp bộ lọc.", "无符合条件的宗门。")}
              </td>
            </tr>
          ) : sects.map((s) => {
            const medal = s.rank <= 3 ? PODIUM_MEDALS[s.rank - 1] : null;
            const tipProps = createTooltipTriggerProps<HTMLTableRowElement>({
              entityKey: `ui:rankings:sect:${s.id}`,
              inlineFallback: buildInlineTooltip(
                `ui:rankings:sect:${s.id}`,
                `#${s.rank} ${s.name}`,
                [
                  s.leaderName ? `${uiText(lang, "Leader", "Tông chủ", "宗主")}: ${s.leaderName}` : null,
                  `${uiText(lang, "Active wars", "Chiến sự", "战事")}: ${s.activeWars}`,
                  `${uiText(lang, "Champions", "Quán quân", "魁首")}: ${s.champions}`,
                  s.treasuryLt !== null ? `${uiText(lang, "Treasury", "Ngân khố", "库银")}: ${formatNum(s.treasuryLt, 0)} LT` : null,
                ].filter(Boolean).join("\n"),
              ),
            });
            const depleted = s.treasuryLt !== null && s.treasuryLt <= 0;
            return (
              <tr
                key={s.id}
                data-testid={`sect-hegemony-row-${s.id}`}
                data-player-sect={s.isPlayerSect ? "true" : "false"}
                tabIndex={0}
                {...tipProps}
                style={{
                  backgroundColor: s.isPlayerSect ? "var(--ttd-row-paper-sel)" : "transparent",
                  outline: s.isPlayerSect ? "2px solid var(--ttd-brass-bright)" : undefined,
                }}
              >
                <td style={TABLE_CELL_STYLE}>{medal !== null ? <img src={medal} alt={`#${s.rank}`} width={18} height={18} decoding="sync" /> : `#${s.rank}`}</td>
                <td style={{ ...TABLE_CELL_STYLE, fontWeight: 600, color: s.rankDelta > 0 ? "var(--ttd-delta-pos)" : s.rankDelta < 0 ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)" }}>
                  {s.rankDelta > 0 ? <span style={{ display: "inline-flex", alignItems: "center", gap: 2 }}><InlineSymbol id="trend_up" size={12} />{s.rankDelta}</span>
                    : s.rankDelta < 0 ? <span style={{ display: "inline-flex", alignItems: "center", gap: 2 }}><InlineSymbol id="trend_down" size={12} />{Math.abs(s.rankDelta)}</span>
                      : "="}
                </td>
                <td style={TABLE_CELL_STYLE}>
                  <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                    <button type="button" className="ttd-tooltip-link" style={{ color: "var(--ttd-ink-link)", fontWeight: s.isPlayerSect ? 700 : 500 }} onClick={() => navigateToWindow("sect", s.id)}>{s.name}</button>
                    {s.activeWars > 0 && (
                      <span data-testid={`sect-war-badge-${s.id}`} style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-crimson-lacquer)", color: "var(--ttd-gold-tab)", borderColor: "var(--ttd-brass-bright)" }}>
                        {s.activeWars > 1 ? uiText(lang, `War ×${s.activeWars}`, `Chiến ×${s.activeWars}`, `战×${s.activeWars}`) : uiText(lang, "At War", "Đang chiến", "交战中")}
                      </span>
                    )}
                  </div>
                </td>
                <td style={TABLE_CELL_STYLE}><span style={PILL_BADGE_STYLE}>{s.tier}</span></td>
                <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontVariantNumeric: "tabular-nums" }}>
                  {s.provCount !== null ? s.provCount : <span style={{ color: "var(--ttd-ink-dark)" }} aria-label={uiText(lang, "Unavailable", "Không rõ", "暂无")}>n/a</span>}
                </td>
                <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>{formatNum(s.totalRating, 0)}</td>
                <td style={{ ...TABLE_CELL_STYLE, textAlign: "right", fontWeight: depleted ? 700 : 500, color: depleted ? "var(--ttd-delta-neg)" : "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
                  {s.treasuryLt !== null ? `${formatNum(s.treasuryLt, 0)} LT` : <span style={{ color: "var(--ttd-ink-dark)" }} aria-label={uiText(lang, "Unavailable", "Không rõ", "暂无")}>n/a</span>}
                </td>
                <td style={{ ...TABLE_CELL_STYLE, textAlign: "right" }}>
                  <span style={{ ...PILL_BADGE_STYLE, display: "inline-flex", alignItems: "center", gap: 3, backgroundColor: s.champions > 0 ? "var(--ttd-lacquer-header)" : "var(--ttd-parchment-base)", color: s.champions > 0 ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)", borderColor: s.champions > 0 ? "var(--ttd-brass-bright)" : "var(--ttd-sepia-line)" }}>
                    {s.champions > 0 ? (
                      <>
                        <img src="/assets/icons/ui/status_star.png" alt="" aria-hidden="true" width={11} height={11} decoding="sync" />
                        {s.champions}
                      </>
                    ) : "0"}
                  </span>
                </td>
              </tr>
            );
          })}
        </tbody>
      </table>
    </section>
  );
}

/** Day-1 empty state when the first seasonal ratings compilation has not yet completed (`T-082`). */
export function RankingsDayOneEmptyState({ lang }: { readonly lang: UiLang }) {
  return (
    <div data-testid="rankings-day1-empty-state" style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 12, padding: "24px 16px", textAlign: "center" }}>
      <img src="/assets/icons/ui/win_rankings.png" alt="" aria-hidden="true" width={68} height={68} />
      <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-ink-dark)" }}>
        {uiText(lang, "Opening Heavenly Rankings Pending", "Thiên Địa Bảng Kỳ Đầu Đang Chờ Tổng Kết", "首期天地榜尚待编纂")}
      </h3>
      <hr style={{ ...FILIGREE_RULE_STYLE, maxWidth: 420 }} />
      <section style={{ ...PANEL_SECTION_STYLE, maxWidth: 480, width: "100%", textAlign: "left" }}>
        <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", letterSpacing: "0.06em" }}>
          {uiText(lang, "FIRST SEASON COMPILATION", "TỔNG KẾT MÙA ĐẦU TIÊN", "首季评榜说明")}
        </strong>
        <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
          {uiText(
            lang,
            "No seasonal combat ratings have been published yet on Day 1. Advance a season or enter bouts across the continent to populate all five realm boards.",
            "Ngày đầu tiên chưa có kỳ chấm điểm chiến lực nào được công bố. Hãy qua mùa hoặc giao đấu để Thiên Địa Bảng cập nhật đủ ngũ đại cảnh giới.",
            "开局首日尚未发布本季战力榜。推进季节或参与天下切磋后，五大境界榜单将自动编纂呈现。",
          )}
        </p>
      </section>
    </div>
  );
}

/** v1 Power Rankings OFF centered screen with `SettingsHint` callout (`rankings_window.gd:403-482`). */
export function RankingsOffState({ lang }: { readonly lang: UiLang }) {
  return (
    <div data-testid="rankings-off-state" style={{ flex: 1, display: "flex", flexDirection: "column", alignItems: "center", justifyContent: "center", gap: 12, padding: "24px 16px", textAlign: "center" }}>
      <img src="/assets/icons/ui/win_rankings.png" alt="" aria-hidden="true" width={72} height={72} />
      <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", color: "var(--ttd-ink-dark)" }}>
        {uiText(lang, "Power Rankings is off in this run.", "Bảng Xếp Hạng đang tắt trong lượt chơi này.", "本局已关闭战力排行榜。")}
      </h3>
      <hr style={{ ...FILIGREE_RULE_STYLE, maxWidth: 420 }} />
      <section style={{ ...PANEL_SECTION_STYLE, maxWidth: 480, width: "100%", textAlign: "left" }}>
        <strong style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", letterSpacing: "0.06em" }}>
          {uiText(lang, "RATED PANELS", "CÁC BẢNG XẾP HẠNG", "榜单范围")}
        </strong>
        <p style={{ margin: 0, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
          {uiText(lang, "Enable Power Rankings in Settings to calculate seasonal combat ratings across all five cultivation realms and sect hegemony boards.", "Bật Bảng Xếp Hạng trong Cài đặt để tính điểm chiến lực theo mùa cho ngũ đại cảnh giới và bảng cường quyền tông môn.", "在设置中开启战力排行榜后，将按季统计五大境界修士战力与宗门霸权榜。")}
        </p>
      </section>
      <div
        data-testid="rankings-settings-hint"
        style={{
          ...PANEL_SECTION_STYLE, maxWidth: 480, width: "100%", flexDirection: "row",
          alignItems: "center", justifyContent: "space-between", gap: 10,
          backgroundColor: "var(--ttd-parchment-recess)", borderColor: "var(--ttd-brass-bright)",
        }}
      >
        <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", textAlign: "left" }}>
          {uiText(lang, "Hint: Open Settings → Gameplay → Power Rankings to toggle seasonal ratings.", "Gợi ý: Mở Cài đặt → Lối chơi → Bảng Xếp Hạng để bật/tắt.", "提示：打开 设置 → 玩法 → 战力排行榜 以切换。")}
        </span>
      </div>
    </div>
  );
}
