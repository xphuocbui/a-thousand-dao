/**
 * Full-width v1 illustrated Sect Hero Banner (`sect_window.gd:1171-1707` parity):
 * - Full-width place painting with dark title plate (`name`, `hanzi`, hegemony rank)
 * - `W4` pills: hegemony, access, Head Elo, works, stipend and wars, all from live `SectView` fields
 * - Bottom-right carved Tier/Path ribbon + heraldry seal (`seal_vermilion` / `seal_jade`)
 * - Sect Head portrait medallion with realm frame (`frame_portrait_realm_0..4.png`) + docked nameplate
 * - 4-stat grid (`Founded`, `Members`, `Treasury`, `Holds`) with rich hover tooltips
 * - Clickable `SeatFacilitiesRow` chips linking to Market, Pavilion, Talisman, Refining, Beast Hall
 */

import type { SectView } from "@ttd/bridge-types";
import {
  EntityLink,
  PILL_BADGE_STYLE,
  formatLt,
  formatNum,
  navigateToWindow,
  realmApertureInsetStyle,
  resolveBuildingIcon,
  resolvePortraitUrl,
  type UiLang,
} from "../../components/index.js";
import { PANEL_KPI_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  formatSectAlignment,
  formatSectRank,
  trSect,
  type SectVisualMeta,
} from "./sect_helpers.js";
import { buildSectBannerPills, type SectPillTone } from "./sect_contracts.js";

/** Ink colour for each pill tone; the border carries the same signal. */
const PILL_TONE_COLOR: Readonly<Record<SectPillTone, string>> = {
  good: "var(--ttd-jade)",
  warn: "var(--ttd-ink-gilt)",
  bad: "var(--ttd-delta-neg)",
  neutral: "var(--ttd-ink-dark)",
};

type ExtendedSectMeta = SectView & {
  readonly founded_year?: number | null;
  readonly holds_count?: number | null;
  readonly seat_facilities?: readonly string[];
  readonly craft_specialty?: string | null;
};

export interface SectHeroBannerProps {
  readonly data: ExtendedSectMeta;
  readonly visualMeta: SectVisualMeta;
  readonly heroArtUrl: string;
  readonly isRoguePlayer: boolean;
  readonly playerSectId: string | null;
  readonly playerSectName: string | null;
  readonly playerRank: string | null;
  readonly playerRankId: string | null;
  readonly lang: UiLang;
  readonly onBackToRogue: () => void;
  readonly onOpenWorksTab: () => void;
}

const DEFAULT_FACILITIES: ReadonlyArray<{
  readonly id: string;
  readonly en: string;
  readonly vi: string;
  readonly zh: string;
  readonly action: "works" | "market" | "talismans" | "refining";
}> = [
  { id: "scripture_pavilion", en: "Scripture Pavilion", vi: "Tàng Kinh Các", zh: "藏经阁", action: "works" },
  { id: "market_hall", en: "Market Hall", vi: "Phường Thị", zh: "坊市", action: "market" },
  { id: "talisman_hall", en: "Talisman Hall", vi: "Phù Lục Đường", zh: "符箓堂", action: "talismans" },
  { id: "alchemy_hall", en: "Alchemy Hall", vi: "Đan Đường", zh: "丹堂", action: "refining" },
  { id: "artifact_forge", en: "Artifact Forge", vi: "Khí Đường", zh: "器堂", action: "refining" },
];

/** Renders the full-width v1 illustrated Sect Hero Banner, Head Portrait, 4-stat grid, and Seat Facilities chips. */
export function SectHeroBanner({
  data,
  visualMeta,
  heroArtUrl,
  isRoguePlayer,
  playerSectId,
  playerSectName,
  playerRank,
  playerRankId,
  lang,
  onBackToRogue,
  onOpenWorksTab,
}: SectHeroBannerProps) {
  const leaderRow = data.leader_id !== null
    ? (data.members.find((m) => m.person_id === data.leader_id) ?? null)
    : null;
  const leaderRealm = Math.max(0, Math.min(4, data.leader_realm_index ?? leaderRow?.realm_index ?? 0));
  const headPortraitUrl = resolvePortraitUrl({
    person_id: data.leader_id ?? `head_${data.sect_id}`,
    name: data.leader_name ?? data.name,
    age: leaderRow?.age ?? 140,
    realm_index: leaderRealm,
    sect_id: data.sect_id,
    sect_name: data.name,
  });
  const isGreatSect = data.sect_kind.toLowerCase() === "great";
  const sealUrl = isGreatSect ? "/assets/ui/ornaments/seal_jade.png" : "/assets/ui/ornaments/seal_vermilion.png";
  const tierLabel = isGreatSect
    ? trSect(lang, "Great Sect", "Đại Tông Môn", "大宗门")
    : trSect(lang, "Minor Sect", "Tiểu Tông Môn", "小宗门");
  const pathLabel = formatSectAlignment(data.alignment, lang);
  const craftLabel = data.craft_specialty?.trim() || (lang === "vi" ? visualMeta.specialtyVi : visualMeta.specialtyEn);
  const foundedText = typeof data.founded_year === "number" && data.founded_year > 0
    ? trSect(lang, `Y${data.founded_year}`, `Năm ${data.founded_year}`, `${data.founded_year}年`)
    : trSect(lang, "Ancient", "Cổ truyền", "上古");
  const holdsCount = typeof data.holds_count === "number"
    ? data.holds_count
    : data.pinnable_wonders.length;
  const visibleFacilities =
    Array.isArray(data.seat_facilities)
      ? DEFAULT_FACILITIES.filter((f) =>
          data.seat_facilities!.some((sf) => sf.toLowerCase().includes(f.id.split("_")[0] ?? f.id)),
        )
      : DEFAULT_FACILITIES;

  const w4Pills = buildSectBannerPills(data, lang);

  const kpiTip = (key: string, title: string, body: string) =>
    createTooltipTriggerProps<HTMLDivElement>({
      entityKey: key,
      placement: "bottom-left",
      inlineFallback: buildInlineTooltip(key, title, body),
    });

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
      {/* Full-Width Illustrated Hero Banner (`sect_window.gd:1171-1495`) */}
      <section
        data-testid="sect-hero-banner"
        style={{
          position: "relative",
          border: "1.5px solid var(--ttd-brass-line)",
          borderRadius: 2,
          overflow: "hidden",
          backgroundColor: "var(--ttd-lacquer-deep)",
        }}
      >
        {/* Top Dark Title Plate */}
        <div
          style={{
            display: "flex",
            alignItems: "center",
            justifyContent: "space-between",
            gap: 8,
            padding: "6px 10px",
            backgroundColor: "var(--ttd-lacquer-header)",
            borderBottom: "1px solid var(--ttd-brass-line)",
            flexWrap: "wrap",
          }}
        >
          <div style={{ display: "flex", alignItems: "center", gap: 8, minWidth: 0, flexWrap: "wrap" }}>
            {isRoguePlayer && (
              <button type="button" className="ttd-wood-btn" data-testid="btn-sect-back-rogue" onClick={onBackToRogue}>
                ← {trSect(lang, "All Great Sects", "Đại Tông Môn", "大宗门")}
              </button>
            )}
            <h2
              style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 700, color: "var(--ttd-gold-text)", lineHeight: 1.15 }}
              data-testid="sect-name"
            >
              {data.name}
              {visualMeta.hanzi.length > 0 && (
                <span style={{ marginLeft: 6, fontSize: "var(--ttd-text-small)", color: "var(--ttd-gold-tab)", opacity: 0.85, fontWeight: 500 }}>{visualMeta.hanzi}</span>
              )}
            </h2>
          </div>
          <div style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <span
              data-testid="sect-alignment-badge"
              style={{
                padding: "2px 8px",
                borderRadius: 2,
                border: "1px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-lacquer-bg)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 700,
                color: "var(--ttd-gold-tab)",
              }}
            >
              {pathLabel}
            </span>
            <span
              data-testid="sect-craft-pill"
              style={{
                padding: "2px 8px",
                borderRadius: 2,
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: "var(--ttd-lacquer-elevated)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 600,
                color: "var(--ttd-gold-text)",
              }}
            >
              {craftLabel}
            </span>
          </div>
        </div>

        {/* Full-Width Place Painting + Docked Head Portrait + Carved Tier/Path Ribbon & Seal */}
        <div style={{ position: "relative", height: 176, overflow: "hidden", backgroundColor: "var(--ttd-lacquer-deep)" }}>
          <img
            src={heroArtUrl}
            alt={data.name}
            decoding="sync"
            style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 38%", display: "block" }}
          />

          {/* Docked Sect Head Portrait + Realm Frame + Nameplate (bottom-left) */}
          {data.leader_id !== null && data.leader_id.trim().length > 0 && (
            <div
              data-testid="sect-head-portrait-plate"
              style={{
                position: "absolute",
                left: 10,
                bottom: 8,
                display: "flex",
                alignItems: "flex-end",
                gap: 7,
                padding: "4px 8px 4px 4px",
                borderRadius: 2,
                border: "1px solid var(--ttd-brass-bright)",
                backgroundColor: "var(--ttd-lacquer-translucent)",
              }}
            >
              <div style={{ position: "relative", width: 52, height: 68, flexShrink: 0 }}>
                <div style={realmApertureInsetStyle(leaderRealm)}>
                  <img src={headPortraitUrl} alt={data.leader_name ?? data.leader_id} style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }} />
                </div>
                <img
                  src={`/assets/ui/ornaments/frame_portrait_realm_${leaderRealm}.png`}
                  alt=""
                  aria-hidden="true"
                  style={{ position: "absolute", inset: 0, width: "100%", height: "100%", objectFit: "fill", pointerEvents: "none" }}
                />
              </div>
              <div style={{ display: "flex", flexDirection: "column", gap: 2, minWidth: 0, paddingBottom: 2 }}>
                <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)", textTransform: "uppercase", letterSpacing: "0.04em" }}>
                  {trSect(lang, "Sect Head", "Tông Chủ", "宗主")}
                </span>
                <EntityLink
                  entityKey={data.leader_id}
                  label={data.leader_name?.trim() || data.leader_id}
                  targetKind="character"
                  style={{ color: "var(--ttd-gold-tab)", fontWeight: 700, fontSize: "var(--ttd-text-compact)" }}
                />
              </div>
            </div>
          )}

          {/* Bottom-Right Tier/Path Carved Ribbon + Heraldry Seal */}
          <div
            data-testid="sect-tier-path-ribbon"
            style={{
              position: "absolute",
              right: 10,
              bottom: 8,
              display: "inline-flex",
              alignItems: "center",
              gap: 6,
              padding: "4px 10px 4px 8px",
              borderRadius: 2,
              border: "1.5px solid var(--ttd-brass-bright)",
              backgroundColor: "var(--ttd-lacquer-translucent)",
              color: "var(--ttd-gold-tab)",
              fontSize: "var(--ttd-text-xs)",
              fontWeight: 700,
            }}
          >
            <img src={sealUrl} alt="" aria-hidden="true" width={22} height={22} data-testid="sect-heraldry-seal" style={{ objectFit: "contain" }} />
            <span>{tierLabel} · {pathLabel}</span>
          </div>
        </div>

        {/* Membership Status & Seat Facilities Strip */}
        <div style={{ display: "flex", flexDirection: "column", gap: 5, padding: "6px 8px", backgroundColor: "var(--ttd-parchment-card)", borderTop: "1px solid var(--ttd-brass-line)" }}>
          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 6 }}>
            <span
              data-testid="sect-membership-badge"
              style={{
                display: "inline-flex",
                alignItems: "center",
                gap: 4,
                padding: "2px 8px",
                borderRadius: 2,
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: "var(--ttd-parchment-well)",
                fontSize: "var(--ttd-text-xs)",
                color: "var(--ttd-ink-dark)",
              }}
            >
              <img src="/assets/icons/hud/res_sect.png" alt="" width={14} height={14} decoding="sync" style={{ objectFit: "contain" }} />
              {data.player_is_member ? (
                trSect(lang, "Sect Member", "Đệ tử bản tông", "本宗弟子")
              ) : playerSectId !== null ? (
                <span>
                  {trSect(lang, "Member of ", "Thuộc ", "隶属 ")}
                  <EntityLink entityKey={playerSectId} label={playerSectName ?? playerSectId} targetKind="sect" />
                </span>
              ) : (
                trSect(lang, "You belong to no sect (tán tu).", "Bạn là tán tu (chưa nhập tông).", "你尚未加入任何宗门（散修）。")
              )}
            </span>
            {data.player_is_member && (
              <div data-testid="sect-member-status-strip" style={{ display: "inline-flex", flexWrap: "wrap", gap: 6, fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }}>
                <span style={{ padding: "2px 7px", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-row-paper)" }}>
                  <strong>{trSect(lang, "Rank:", "Chức:", "职：")}</strong> {formatSectRank(playerRankId ?? playerRank, lang)}
                </span>
                <span style={{ padding: "2px 7px", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-row-paper)" }}>
                  <strong>{trSect(lang, "Contribution:", "Cống hiến:", "贡献：")}</strong> {formatNum(data.player_contribution ?? 0, 0)}
                </span>
                <span style={{ padding: "2px 7px", borderRadius: 2, border: "1px solid var(--ttd-brass-dim)", backgroundColor: "var(--ttd-row-paper)" }}>
                  <strong>{trSect(lang, "Standing:", "Uy tín:", "声望：")}</strong> {formatNum(data.player_standing ?? 0, 0)}
                </span>
              </div>
            )}
          </div>

          {/* W4 status pills (`T-066`) */}
          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 5 }} data-testid="sect-w4-pills">
            {w4Pills.map((pill) => (
              <span
                key={pill.id}
                {...createTooltipTriggerProps<HTMLSpanElement>({
                  entityKey: `ui:sect:w4:${pill.id}`,
                  placement: "bottom-left",
                  inlineFallback: buildInlineTooltip(`ui:sect:w4:${pill.id}`, pill.title, pill.body, pill.label),
                })}
                data-testid={`sect-w4-pill-${pill.id}`}
                data-tone={pill.tone}
                style={{
                  padding: "2px 8px",
                  borderRadius: 2,
                  border: `1px solid ${pill.tone === "neutral" ? "var(--ttd-sepia-line)" : PILL_TONE_COLOR[pill.tone]}`,
                  backgroundColor: "var(--ttd-row-paper)",
                  fontSize: "var(--ttd-text-xs)",
                  fontWeight: 600,
                  fontVariantNumeric: "tabular-nums",
                  whiteSpace: "nowrap",
                  color: PILL_TONE_COLOR[pill.tone],
                  cursor: "help",
                }}
              >
                {pill.label}
              </span>
            ))}
          </div>

          {/* Clickable SeatFacilitiesRow Chips */}
          <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", gap: 4 }} data-testid="sect-seat-facilities-row">
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontWeight: 700, marginRight: 2 }}>
              {trSect(lang, "Seat Halls:", "Đường Khẩu:", "山门堂口：")}
            </span>
            {visibleFacilities.map((fac) => (
              <button
                key={fac.id}
                type="button"
                data-testid={`sect-facility-chip-${fac.id}`}
                onClick={() => {
                  if (fac.action === "works") onOpenWorksTab();
                  else if (fac.action === "market") navigateToWindow("market", `mk:${data.sect_id}`);
                  else if (fac.action === "talismans") navigateToWindow("talismans");
                  else navigateToWindow("refining");
                }}
                style={{
                  ...PILL_BADGE_STYLE,
                  gap: 4,
                  cursor: "pointer",
                  backgroundColor: "var(--ttd-parchment-tab)",
                  borderColor: "var(--ttd-sepia-line)",
                }}
              >
                <img src={resolveBuildingIcon(fac.id)} alt="" aria-hidden="true" width={13} height={13} style={{ objectFit: "contain" }} />
                {trSect(lang, fac.en, fac.vi, fac.zh)}
              </button>
            ))}
          </div>
        </div>
      </section>

      {/* 4-Stat Grid (`Founded`, `Members`, `Treasury`, `Holds`) with Tooltips */}
      <div style={{ display: "grid", gridTemplateColumns: "repeat(4, minmax(0, 1fr))", gap: 4 }} data-testid="sect-stat-grid">
        <div
          {...kpiTip("ui:sect:kpi:founded", trSect(lang, "Founded", "Khai Tông", "创宗"), trSect(lang, `Founding chronicle and hegemony standing (${data.hegemony_rank > 0 ? `#${data.hegemony_rank}` : "Unranked"}).`, `Niên đại khai tông và thứ hạng đại lục (${data.hegemony_rank > 0 ? `#${data.hegemony_rank}` : "Chưa xếp hạng"}).`, `创宗年代与天下霸权排名（${data.hegemony_rank > 0 ? `#${data.hegemony_rank}` : "未入榜"}）。`))}
          style={{ ...PANEL_KPI_STYLE, padding: "4px 7px", cursor: "help" }}
          data-testid="sect-kpi-founded"
        >
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>{trSect(lang, "Founded", "Khai tông", "创宗")}</span>
          <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>{foundedText}</span>
        </div>
        <div
          {...kpiTip("ui:sect:kpi:members", trSect(lang, "Members", "Đệ tử", "弟子"), trSect(lang, "Living disciples compared to sect capacity.", "Số đệ tử còn sống so với sức chứa tông môn.", "在世弟子数与宗门容量。"))}
          style={{ ...PANEL_KPI_STYLE, padding: "4px 7px", cursor: "help" }}
          data-testid="sect-kpi-members"
        >
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>{trSect(lang, "Members", "Đệ tử", "弟子")}</span>
          <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>{data.member_count} / {formatNum(data.capacity, 0)}</span>
        </div>
        <div
          {...kpiTip("ui:sect:kpi:treasury", trSect(lang, "Treasury", "Quốc khố", "国库"), trSect(lang, `Liquid Spirit Stones held by this sect's treasury. Income/season: ${formatLt(data.gross_income_lt, lang)}.`, `Linh thạch trong quốc khố tông môn. Thu/mùa: ${formatLt(data.gross_income_lt, lang)}.`, `宗门国库当前可用灵石。季入：${formatLt(data.gross_income_lt, lang)}。`))}
          style={{ ...PANEL_KPI_STYLE, padding: "4px 7px", cursor: "help" }}
          data-testid="sect-kpi-treasury"
        >
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>{trSect(lang, "Treasury", "Quốc khố", "国库")}</span>
          <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-gilt)" }} data-testid="sect-treasury">
            {formatLt(data.treasury_lt, lang)}
          </span>
        </div>
        <div
          {...kpiTip("ui:sect:kpi:holds", trSect(lang, "Holds", "Lãnh địa", "辖地"), trSect(lang, `Provinces & seat holdings administered by ${data.name}. Gross income/season: ${formatLt(data.gross_income_lt, lang)}.`, `Số châu quận & cơ nghiệp thuộc quyền ${data.name}. Thu/mùa: ${formatLt(data.gross_income_lt, lang)}.`, `${data.name}管辖之州府领地数。每季总入：${formatLt(data.gross_income_lt, lang)}。`))}
          style={{ ...PANEL_KPI_STYLE, padding: "4px 7px", cursor: "help" }}
          data-testid="sect-kpi-holds"
        >
          <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", textTransform: "uppercase" }}>{trSect(lang, "Holds", "Lãnh địa", "辖地")}</span>
          <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
            {holdsCount} · {formatLt(data.gross_income_lt, lang)}
          </span>
        </div>
      </div>
    </div>
  );
}
