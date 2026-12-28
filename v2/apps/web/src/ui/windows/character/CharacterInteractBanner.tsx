/**
 * Top banner & Ties / Recent History cards for `CharacterInteractTab`:
 * - Portrait / Realm / Sect / Attitude & Band / Where (`Here`) / Home / NPC Traits strip.
 * - Side-by-side Known Ties and Recent History cards.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`.
 */

import type { CharacterView, NewsRowDto } from "@ttd/bridge-types";
import { PANEL_CARD_STYLE, PANEL_SECTION_STYLE } from "../../components/panel_styles.js";
import { EntityLink, formatNum, humanizeSlug, resolveTieIcon, type UiLang } from "../../components/index.js";
import { PARCHMENT_SUBHEAD_STYLE, formatCharRealm, iconSocketStyle, realmIconUrl, trChar } from "./character_helpers.js";
import { formatSectRank } from "../sect/sect_helpers.js";
import type { AttitudeBandInfo } from "./character_interact_helpers.js";
import { CharacterPortraitFrame } from "./CharacterPortraitFrame.js";
import { TraitMedallionChip } from "./CharacterTraitChip.js";

const SEASON_LABELS_EN = ["Spring", "Summer", "Autumn", "Winter"] as const;

function stripMarkup(text: string): string {
  return text.replace(/\[\[[^|\]]+\|([^\]]+)\]\]/g, "$1");
}

export interface CharacterInteractBannerProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly met: boolean;
  readonly attitudeScore: number;
  readonly bandInfo: AttitudeBandInfo;
  readonly bandOverride?: string;
  readonly here: boolean;
  readonly homePlace: string;
  readonly archetype?: string;
  readonly recentHistory: readonly NewsRowDto[];
  readonly onOpenBiography: () => void;
}

/** Portrait/realm/attitude/where/home/traits banner + side-by-side Ties & Recent History. */
export function CharacterInteractBanner({
  data,
  lang,
  met,
  attitudeScore,
  bandInfo,
  bandOverride,
  here,
  homePlace,
  archetype,
  recentHistory,
  onOpenBiography,
}: CharacterInteractBannerProps) {
  const attitudeColor = !met
    ? "var(--ttd-ink-muted)"
    : bandInfo.tone === "good"
      ? "var(--ttd-el-moc-gauge)"
      : bandInfo.tone === "bad"
        ? "var(--ttd-el-hoa-gauge)"
        : "var(--ttd-ink)";

  return (
    <>
      <section style={PANEL_CARD_STYLE} data-testid="interact-who-banner">
        <div style={PARCHMENT_SUBHEAD_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
            <img src="/assets/icons/ui/win_character.png" alt="" aria-hidden="true" width={14} height={14} />
            {trChar(lang, "WHO THEY ARE", "THÂN THẾ ĐẠO HỮU", "修士概况")}
          </span>
          <button
            type="button"
            className="ttd-tooltip-link"
            onClick={onOpenBiography}
            data-testid="btn-interact-open-bio"
            style={{ fontSize: "var(--ttd-text-xs)" }}
          >
            {trChar(lang, "Full Biography ›", "Xem Tiểu sử ›", "查看生平 ›")}
          </button>
        </div>

        <div style={{ display: "grid", gridTemplateColumns: "136px minmax(0, 1fr)", gap: 10, alignItems: "start" }}>
          <CharacterPortraitFrame data={data} layoutMode="compact" />
          <div style={{ display: "flex", flexDirection: "column", gap: 5, fontSize: "var(--ttd-text-compact)" }}>
            <div style={{ display: "flex", alignItems: "center", gap: 8 }}>
              <img src={realmIconUrl(data.realm_index)} alt="" aria-hidden="true" width={34} height={34} />
              <div>
                <div style={{ fontWeight: 700, fontSize: "var(--ttd-text-heading)" }}>
                  {formatCharRealm(data.realm_index, lang)}
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                  {data.sect_id !== null && /^s\d+$/i.test(data.sect_id) ? (
                    <>
                      <EntityLink entityKey={data.sect_id} label={data.sect_name ?? data.sect_id} targetKind="sect" />
                      {data.sect_rank !== null && data.sect_rank !== "none" ? ` · ${formatSectRank(data.sect_rank, lang)}` : ""}
                    </>
                  ) : (
                    trChar(lang, "Loose Cultivator", "Tán tu", "散修")
                  )}
                  {archetype ? ` · ${humanizeSlug(archetype)}` : ""}
                </div>
              </div>
            </div>

            <div style={{ display: "flex", flexDirection: "column", gap: 3, fontSize: "var(--ttd-text-xs)" }}>
              <div style={{ display: "flex", alignItems: "center", gap: 6 }} data-testid="interact-attitude-row">
                <img src="/assets/icons/ui/win_relationships.png" alt="" aria-hidden="true" width={13} height={13} />
                <span style={{ color: "var(--ttd-ink-muted)", minWidth: 64 }}>{trChar(lang, "Attitude", "Thái độ", "态度")}</span>
                <strong style={{ color: attitudeColor }}>
                  {!met
                    ? trChar(lang, "Not met", "Chưa gặp", "未相识")
                    : `${bandOverride || bandInfo.label} ${attitudeScore >= 0 ? "+" : ""}${attitudeScore}`}
                </strong>
              </div>
              <div style={{ display: "flex", alignItems: "center", gap: 6 }} data-testid="interact-where-row">
                <img src="/assets/icons/ui/win_places.png" alt="" aria-hidden="true" width={13} height={13} />
                <span style={{ color: "var(--ttd-ink-muted)", minWidth: 64 }}>{trChar(lang, "Where", "Vị trí", "所在")}</span>
                <span>
                  {data.location_name ?? trChar(lang, "Wandering", "Du phương", "云游")}
                  {here && (
                    <strong style={{ marginLeft: 5, color: "var(--ttd-el-moc-gauge)" }} data-testid="interact-here-badge">
                      ({trChar(lang, "Here", "Ở đây", "在此")})
                    </strong>
                  )}
                </span>
              </div>
              <div style={{ display: "flex", alignItems: "center", gap: 6 }} data-testid="interact-home-row">
                <img src="/assets/icons/ui/win_abode.png" alt="" aria-hidden="true" width={13} height={13} />
                <span style={{ color: "var(--ttd-ink-muted)", minWidth: 64 }}>{trChar(lang, "Home", "Động phủ", "居所")}</span>
                <span>{homePlace}</span>
              </div>
            </div>
          </div>
        </div>

        {data.traits.length > 0 && (
          <div
            data-testid="interact-npc-traits-strip"
            style={{
              marginTop: 7,
              paddingTop: 6,
              borderTop: "1px solid var(--ttd-parchment-border)",
              display: "flex",
              flexWrap: "wrap",
              gap: 6,
            }}
          >
            {data.traits.map((trait) => (
              <TraitMedallionChip key={trait.id} trait={trait} lang={lang} size={34} />
            ))}
          </div>
        )}
      </section>

      <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 8 }}>
        <section style={PANEL_SECTION_STYLE} data-testid="interact-ties-card">
          <div style={PARCHMENT_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/ui/win_relationships.png" alt="" aria-hidden="true" width={14} height={14} />
              {trChar(lang, "KNOWN TIES", "NHÂN DUYÊN", "已知羁绊")}
            </span>
            <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{data.ties.length}</span>
          </div>
          {data.ties.length === 0 ? (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {trChar(lang, "None recorded.", "Chưa ghi nhận.", "暂无记录。")}
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {data.ties.slice(0, 6).map((tie, idx) => (
                <div
                  key={`${tie.target_id}-${tie.relation}-${idx}`}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 6,
                    padding: "3px 5px",
                    borderRadius: 3,
                    border: "1px solid var(--ttd-parchment-border)",
                    backgroundColor: "var(--ttd-parchment-light)",
                    fontSize: "var(--ttd-text-xs)",
                  }}
                >
                  <span style={iconSocketStyle(20)}>
                    <img src={resolveTieIcon(tie.relation)} alt="" aria-hidden="true" width={15} height={15} />
                  </span>
                  <div style={{ flex: 1, minWidth: 0, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                    <EntityLink entityKey={tie.target_id} label={tie.target_name} targetKind="character" />
                    <span style={{ marginLeft: 5, color: "var(--ttd-ink-muted)" }}>
                      {humanizeSlug(tie.relation)} ({formatNum(tie.score, 0)})
                    </span>
                  </div>
                </div>
              ))}
            </div>
          )}
        </section>

        <section style={PANEL_SECTION_STYLE} data-testid="interact-recent-history-card">
          <div style={PARCHMENT_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/symbols/sym_chronicle.png" alt="" aria-hidden="true" width={14} height={14} />
              {trChar(lang, "RECENT HISTORY", "SỰ KIỆN GẦN ĐÂY", "近期经历")}
            </span>
          </div>
          {recentHistory.length === 0 ? (
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
              {trChar(lang, "No recent chronicle entries.", "Chưa có ghi chép gần đây.", "暂无近期纪事。")}
            </div>
          ) : (
            <div style={{ display: "flex", flexDirection: "column", gap: 4, fontSize: "var(--ttd-text-xs)" }}>
              {recentHistory.map((ev) => (
                <div key={ev.id} style={{ paddingBottom: 3, borderBottom: "1px solid var(--ttd-parchment-border)" }}>
                  <span style={{ color: "var(--ttd-ink-muted)", marginRight: 5 }}>
                    Y{ev.year} {SEASON_LABELS_EN[ev.season % 4]}
                  </span>
                  <span>{stripMarkup(ev.text_markup)}</span>
                </div>
              ))}
            </div>
          )}
        </section>
      </div>
    </>
  );
}
