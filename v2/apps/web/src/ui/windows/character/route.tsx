/**
 * Auto-registered `character` panel backed by live `ViewReq::CharacterDetail`.
 *
 * Displays identity, portrait placeholder frame, realm/stage, 8-phase `StatSheet`
 * rows with expandable `BreakdownTable`, Cong Phap slots, equipped gear, traits,
 * relationship ties summary, and Formation Board / Dao Do quick links.
 */

import { useEffect, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import type { WindowRouteMeta, WindowRouteProps } from "../../shell/window_registry.js";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import { formatSectRank } from "../sect/sect_helpers.js";
import {
  formatStatLabel,
  getCachedPortraitManifest,
  loadPortraitManifest,
  realmFrameOrnamentUrl,
  resolveCharacterPortraitUrl,
  type PortraitManifest,
} from "./portrait_resolver.js";
import {
  EntityLink,
  FILTER_ROW_STYLE,
  KPI_BOX_STYLE,
  KPI_VALUE_STYLE,
  LIST_STACK_STYLE,
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  STAT_GRID_STYLE,
  SUBTLE_LABEL_STYLE,
  WindowTooltipPortal,
  ERROR_NOTICE_STYLE,
  formatLt,
  formatNum,
  getWindowL10n,
  humanizeSlug,
  navigateToWindow,
  tLabel,
  uiText,
  useResolvedSubject,
  useWindowLocale,
  useWindowQuery,
} from "../../components/index.js";

export const route: WindowRouteMeta = {
  kind: "character",
  surface: "panel",
  hotkey: "c",
  titleKey: "ui.character.title",
};

function CharacterPortraitFrame({ data }: { readonly data: CharacterView }) {
  const [manifest, setManifest] = useState<PortraitManifest | null>(() =>
    getCachedPortraitManifest(),
  );
  const [failedUrl, setFailedUrl] = useState<string | null>(null);

  useEffect(() => {
    if (manifest !== null) return undefined;
    let cancelled = false;
    void loadPortraitManifest().then((loaded) => {
      if (!cancelled && loaded !== null) setManifest(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [manifest]);

  const portraitUrl = resolveCharacterPortraitUrl(data, manifest);
  const showImg = portraitUrl !== null && portraitUrl !== failedUrl;
  const monogram = (data.name.trim()[0] ?? "道").toUpperCase();

  return (
    <div
      style={{
        position: "relative",
        width: 72,
        height: 92,
        flexShrink: 0,
        borderRadius: 4,
        overflow: "hidden",
        border: "1px solid var(--ttd-brass)",
        backgroundColor: "var(--ttd-recess)",
        boxShadow: "0 3px 10px var(--ttd-shadow)",
      }}
      data-testid="character-portrait"
    >
      {showImg ? (
        <img
          src={portraitUrl}
          alt={data.name}
          onError={() => setFailedUrl(portraitUrl)}
          style={{
            width: "100%",
            height: "100%",
            objectFit: "cover",
            objectPosition: "50% 18%",
            display: "block",
          }}
        />
      ) : (
        <div
          style={{
            width: "100%",
            height: "100%",
            display: "flex",
            alignItems: "center",
            justifyContent: "center",
            position: "relative",
            background: "radial-gradient(circle at 50% 35%, var(--ttd-rosewood-hover), var(--ttd-recess))",
          }}
          aria-hidden="true"
        >
          <svg width={56} height={56} viewBox="0 0 56 56">
            <circle cx={28} cy={28} r={24} fill="var(--ttd-recess)" stroke="var(--ttd-brass)" strokeWidth={1.5} />
            <circle cx={28} cy={28} r={19} fill="none" stroke="var(--ttd-gilt)" strokeWidth={1} />
          </svg>
          <span
            style={{
              position: "absolute",
              fontFamily: "var(--ttd-font-heading)",
              fontSize: 22,
              fontWeight: 700,
              color: "var(--ttd-parchment)",
            }}
          >
            {monogram}
          </span>
        </div>
      )}
      <img
        src={realmFrameOrnamentUrl(data.realm_index)}
        alt=""
        aria-hidden="true"
        style={{
          position: "absolute",
          inset: 0,
          width: "100%",
          height: "100%",
          objectFit: "fill",
          pointerEvents: "none",
          opacity: 0.72,
        }}
      />
    </div>
  );
}

function CharacterPanel({ subject }: WindowRouteProps) {
  const lang = useWindowLocale();
  const resolvedPersonId = useResolvedSubject("character", subject);
  const [expandedStat, setExpandedStat] = useState<string | null>(null);

  const query = useWindowQuery<CharacterView & { readonly kind: "character_detail" }>(
    `character_detail:${resolvedPersonId || "player"}`,
    {
      kind: "character_detail",
      person_id: resolvedPersonId.length > 0 ? resolvedPersonId : null,
    },
  );

  const data = query.data;
  const activeStatKey =
    expandedStat ?? (data !== null && data.stats.length > 0 ? (data.stats[0]?.key ?? null) : null);

  return (
    <div style={LIST_STACK_STYLE} data-testid="window-character">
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
          <section style={SECTION_STYLE}>
            <div style={{ display: "flex", gap: 10, alignItems: "flex-start" }}>
              <CharacterPortraitFrame data={data} />
              <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
                <div style={{ display: "flex", alignItems: "baseline", gap: 6, flexWrap: "wrap" }}>
                  <h2
                    style={{
                      margin: 0,
                      fontFamily: "var(--ttd-font-heading)",
                      fontSize: "var(--ttd-text-heading)",
                      color: "var(--ttd-brass)",
                      lineHeight: 1.1,
                    }}
                    data-testid="character-name"
                  >
                    {data.name}
                  </h2>
                  {data.nickname !== null && (
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-amber-wood)" }}>
                      “{data.nickname}”
                    </span>
                  )}
                </div>
                <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-parchment)" }}>
                  {data.realm_name} · {uiText(lang, "Stage", "Tầng")} {data.stage + 1} · Lv.{data.level}
                </div>
                <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
                  <span style={PILL_BADGE_STYLE}>{data.person_id}</span>
                  <span
                    style={{
                      ...PILL_BADGE_STYLE,
                      borderColor: data.alive ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
                      color: data.alive ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
                    }}
                  >
                    {data.alive
                      ? uiText(lang, "Living", "Còn sống")
                      : uiText(lang, "Deceased", "Đã mất")}
                  </span>
                  {data.is_player && (
                    <span style={{ ...PILL_BADGE_STYLE, color: "var(--ttd-amber-wood)" }}>
                      {uiText(lang, "Player", "Đạo hữu")}
                    </span>
                  )}
                </div>
                <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
                  {data.sect_id !== null && /^s\d+$/i.test(data.sect_id) && (
                    <>
                      {uiText(lang, "Sect", "Tông môn")}:{" "}
                      <EntityLink
                        entityKey={data.sect_id}
                        label={data.sect_name ?? data.sect_id}
                        targetKind="sect"
                      />
                      {data.sect_rank !== null && data.sect_rank.trim().length > 0 && data.sect_rank !== "none"
                        ? ` (${formatSectRank(data.sect_rank)})`
                        : ""}
                    </>
                  )}
                  {data.location_name !== null && (
                    <span>
                      {data.sect_id !== null && /^s\d+$/i.test(data.sect_id) ? " · " : ""}
                      {uiText(lang, "At", "Tại")}: {data.location_name}
                    </span>
                  )}
                </div>
              </div>
            </div>

            <div style={STAT_GRID_STYLE}>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Age / Lifespan", "Tuổi / Thọ nguyên")}</span>
                <span style={KPI_VALUE_STYLE}>
                  {formatNum(data.age, 0)} / {formatNum(data.lifespan_max, 0)} {uiText(lang, "yr", "năm")}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Purse", "Linh thạch")}</span>
                <span style={KPI_VALUE_STYLE}>{formatLt(data.balance_lt)}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Cultivation XP", "Tu vi")}</span>
                <span style={KPI_VALUE_STYLE}>{formatNum(data.tu_vi, 1)}</span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Combat Rating", "Chiến lực T-1")}</span>
                <span style={KPI_VALUE_STYLE}>
                  {data.combat_rating !== null ? formatNum(data.combat_rating, 1) : "—"}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Pill Toxin", "Đan độc")}</span>
                <span style={{ ...KPI_VALUE_STYLE, color: data.dan_doc > 0 ? "var(--ttd-foe-wood)" : "var(--ttd-bone)" }}>
                  {formatNum(data.dan_doc, 1)}
                </span>
              </div>
              <div style={KPI_BOX_STYLE}>
                <span style={SUBTLE_LABEL_STYLE}>{uiText(lang, "Heart Demon", "Tâm ma")}</span>
                <span style={{ ...KPI_VALUE_STYLE, color: data.tam_ma > 0 ? "var(--ttd-cinnabar-light)" : "var(--ttd-bone)" }}>
                  {formatNum(data.tam_ma, 1)}
                </span>
              </div>
            </div>

            <div style={FILTER_ROW_STYLE}>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                data-testid="btn-character-dao-do"
                onClick={() => navigateToWindow("dao_do", data.person_id)}
              >
                {uiText(lang, "Open Dao Do (T)", "Mở Đạo Đồ (T)")}
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                data-testid="btn-character-formation"
                onClick={() => navigateToWindow("fight", data.person_id, "formation")}
              >
                {uiText(lang, "Formation Board", "Trận Đồ")} ({data.formation.slotted_arts})
              </button>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                onClick={() => navigateToWindow("relationships", data.person_id)}
              >
                {uiText(lang, "Ties", "Nhân duyên")} ({data.ties.length})
              </button>
            </div>
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{tLabel("ui.character.stats", "8-Phase Stat Sheet", "Bảng Chỉ Số 8 Pha")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.stats.length}</span>
            </h3>
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {data.stats.map((row) => {
                const isOpen = activeStatKey === row.key;
                return (
                  <div
                    key={row.key}
                    style={{
                      border: "1px solid var(--ttd-tile-edge)",
                      borderRadius: 3,
                      backgroundColor: "var(--ttd-recess)",
                      padding: "4px 6px",
                    }}
                  >
                    <button
                      type="button"
                      style={{
                        width: "100%",
                        display: "flex",
                        alignItems: "center",
                        justifyContent: "space-between",
                        gap: 8,
                        border: "none",
                        background: "transparent",
                        padding: 0,
                        color: "var(--ttd-bone)",
                        fontFamily: "inherit",
                        fontSize: "var(--ttd-text-compact)",
                        cursor: "pointer",
                      }}
                      data-testid={`stat-row-${row.key}`}
                      onClick={() => setExpandedStat(isOpen ? null : row.key)}
                    >
                      <span>{formatStatLabel(row.label)}</span>
                      <span style={{ color: "var(--ttd-amber-wood)", fontVariantNumeric: "tabular-nums" }}>
                        {formatNum(row.total, 2)}
                        {row.unit === "pct" ? "%" : ""} {isOpen ? "▾" : "▸"}
                      </span>
                    </button>
                    {isOpen && (
                      <BreakdownTable breakdown={row.breakdown} l10n={getWindowL10n()} />
                    )}
                  </div>
                );
              })}
            </div>
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Cong Phap Slots", "Công Pháp")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.cong_phap.length}</span>
            </h3>
            <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
              {data.cong_phap.map((slot) => (
                <div
                  key={slot.slot}
                  style={{
                    display: "flex",
                    justifyContent: "space-between",
                    alignItems: "center",
                    gap: 8,
                    padding: "4px 6px",
                    border: "1px solid var(--ttd-tile-edge)",
                    borderRadius: 3,
                    backgroundColor: "var(--ttd-recess)",
                    fontSize: "var(--ttd-text-compact)",
                  }}
                >
                  <span style={{ color: "var(--ttd-brass)" }}>{humanizeSlug(slot.slot)}</span>
                  <span style={{ flex: 1, color: "var(--ttd-parchment)" }}>{slot.name}</span>
                  <span style={SUBTLE_LABEL_STYLE}>L{slot.layer}</span>
                </div>
              ))}
            </div>
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Equipped Gear", "Trang Bị")}</span>
              <span style={SUBTLE_LABEL_STYLE}>{data.gear.length}</span>
            </h3>
            {data.gear.length === 0 ? (
              <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                {uiText(lang, "No equipped artifacts.", "Chưa trang bị pháp bảo.")}
              </div>
            ) : (
              <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                {data.gear.map((g) => (
                  <div
                    key={g.slot}
                    style={{
                      display: "flex",
                      justifyContent: "space-between",
                      alignItems: "center",
                      gap: 6,
                      padding: "4px 6px",
                      border: "1px solid var(--ttd-tile-edge)",
                      borderRadius: 3,
                      backgroundColor: "var(--ttd-recess)",
                      fontSize: "var(--ttd-text-compact)",
                    }}
                  >
                    <span style={{ color: "var(--ttd-brass)" }}>{humanizeSlug(g.slot)}</span>
                    <span style={{ flex: 1, color: "var(--ttd-parchment)" }}>
                      {g.item_name ?? uiText(lang, "Empty", "Trống")}
                    </span>
                    <span style={PILL_BADGE_STYLE}>G{g.grade}</span>
                  </div>
                ))}
              </div>
            )}
          </section>

          <section style={SECTION_STYLE}>
            <h3 style={SECTION_TITLE_STYLE}>
              <span>{uiText(lang, "Traits & Formation", "Tính Cách & Trận Pháp")}</span>
            </h3>
            <div style={FILTER_ROW_STYLE}>
              {data.traits.length === 0 ? (
                <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-bone-muted)" }}>
                  {uiText(lang, "No traits listed.", "Chưa có đặc tính.")}
                </span>
              ) : (
                data.traits.map((tr) => (
                  <span key={`${tr.category}-${tr.id}`} style={PILL_BADGE_STYLE} title={tr.category}>
                    {tr.name}
                  </span>
                ))
              )}
            </div>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-bone-muted)" }}>
              {uiText(lang, "Active diagram", "Trận đồ hiện tại")}: {data.formation.diagram_name} (
              {data.formation.slotted_arts} {uiText(lang, "arts", "thuật")})
            </div>
          </section>

          {data.ties.length > 0 && (
            <section style={SECTION_STYLE}>
              <h3 style={SECTION_TITLE_STYLE}>
                <span>{uiText(lang, "Ties Summary", "Tóm Tắt Nhân Duyên")}</span>
                <span style={SUBTLE_LABEL_STYLE}>{data.ties.length}</span>
              </h3>
              <div style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                {data.ties.map((tie) => (
                  <div
                    key={`${tie.target_id}-${tie.relation}`}
                    style={{
                      display: "flex",
                      justifyContent: "space-between",
                      alignItems: "center",
                      gap: 6,
                      fontSize: "var(--ttd-text-compact)",
                    }}
                  >
                    <EntityLink
                      entityKey={tie.target_id}
                      label={tie.target_name}
                      targetKind="character"
                    />
                    <span style={{ color: "var(--ttd-bone-muted)" }}>{humanizeSlug(tie.relation)}</span>
                    <span style={{ color: "var(--ttd-amber-wood)", fontVariantNumeric: "tabular-nums" }}>
                      {formatNum(tie.score, 0)}
                    </span>
                  </div>
                ))}
              </div>
            </section>
          )}
        </>
      )}
    </div>
  );
}

export default CharacterPanel;
