/**
 * Dedicated `Wonders & Cycles` tab for World Economy (`economy_window.gd:3642-4112` parity):
 * - Active Evergreen World Cycles (including Evergreen Great Sect Tournament with 3-pillar
 *   Travel / Admission / Window feasibility pills & Enter CTA)
 * - Continental Great Wonders overview linking to Provinces
 */

import type { EconomyDetailView } from "@ttd/bridge-types";
import {
  NOTICE_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  formatNum,
  humanizeSlug,
  navigateToWindow,
  uiText,
  type UiLang,
} from "../../components/index.js";

export interface EvergreenCycleEntry {
  readonly kind: string;
  readonly title: string;
  readonly status: string;
  readonly seasons_remaining?: number;
  readonly travel_seasons?: number;
  readonly admission_ok?: boolean;
  readonly window_ok?: boolean;
  readonly place_id?: string | null;
}

export interface EconomyWondersTabProps {
  readonly data: EconomyDetailView & {
    readonly evergreen_cycles?: readonly EvergreenCycleEntry[];
  };
  readonly hasOpenTournament: boolean;
  readonly playerRealmIndex: number;
  readonly busy: boolean;
  readonly locked: boolean;
  readonly lang: UiLang;
  readonly onEnterEvergreen: () => void;
}

/** Renders v1 `Wonders & Cycles` tab with Evergreen Tournament details, continental cycles, and 3-pillar feasibility pills. */
export function EconomyWondersTab({
  data,
  hasOpenTournament,
  playerRealmIndex: _playerRealmIndex,
  busy,
  locked,
  lang,
  onEnterEvergreen,
}: EconomyWondersTabProps) {
  const cycles: EvergreenCycleEntry[] = [...(data.evergreen_cycles ?? [])];
  if (hasOpenTournament && !cycles.some((c) => c.kind === "sect_tournament" || c.kind === "tournament")) {
    cycles.unshift({
      kind: "sect_tournament",
      title: uiText(lang, "Evergreen Great Sect Tournament", "Đại Hội Tông Môn Trường Thanh", "常青宗门大会"),
      status: "open",
    });
  }

  const feasibilityPill = (ok: boolean, text: string, testId: string) => (
    <span
      data-testid={testId}
      style={{
        ...PILL_BADGE_STYLE,
        borderColor: ok ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
        color: ok ? "var(--ttd-jade)" : "var(--ttd-cinnabar-light)",
        backgroundColor: ok ? "var(--ttd-delta-good-bg)" : "var(--ttd-delta-bad-bg)",
        fontWeight: 700,
      }}
    >
      {text}
    </span>
  );

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 8 }} data-testid="economy-wonders-tab">
      <section style={SECTION_STYLE} data-testid="economy-evergreen-cycles">
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, `Active Evergreen World Cycles (${cycles.length})`, `Chu Kỳ Thế Giới Đang Diễn Ra (${cycles.length})`, `当前世界大周期 (${cycles.length})`)}</span>
        </h3>

        {cycles.length === 0 ? (
          <div style={NOTICE_STYLE}>
            {uiText(
              lang,
              "No continental macro-cycles or tournaments are currently open. Watch the Chronicle for the next Evergreen Tournament proclamation.",
              "Hiện chưa có chu kỳ đại lục hay Đại Hội nào đang mở. Theo dõi Biên Niên Sử để đón kỳ khai hội kế tiếp.",
              "当前暂无大周期或宗门大会开启。请留意编年史公告。",
            )}
          </div>
        ) : (
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }}>
            {cycles.map((cy, idx) => {
              const isTournament = cy.kind === "sect_tournament" || cy.kind === "tournament";
              const travelOk = (cy.travel_seasons ?? 0) >= 0;
              const admOk = cy.admission_ok ?? true;
              const winOk = cy.window_ok ?? (cy.seasons_remaining ?? 1) > 0;
              return (
                <article
                  key={`${cy.kind}-${idx}`}
                  data-testid={`economy-cycle-card-${idx}`}
                  className="ttd-v1-inset"
                  style={{
                    padding: "8px 10px",
                    display: "flex",
                    flexDirection: "column",
                    gap: 6,
                    borderColor: isTournament ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)",
                  }}
                >
                  <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8, flexWrap: "wrap" }}>
                    <div style={{ display: "inline-flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
                      <img
                        src={isTournament ? "/assets/icons/ui/badge_combat_jian.png" : "/assets/icons/ui/win_news.png"}
                        alt=""
                        width={16}
                        height={16}
                        style={{ objectFit: "contain" }}
                      />
                      <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-dark)" }}>
                        {cy.title}
                      </strong>
                      <span style={PILL_BADGE_STYLE}>{humanizeSlug(cy.status)}</span>
                    </div>

                    <div style={{ display: "inline-flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                      {feasibilityPill(
                        travelOk,
                        cy.travel_seasons === undefined
                          ? uiText(lang, "Travel: Check venue", "Di chuyển: Xem hội trường", "行程：请查看会场")
                          : cy.travel_seasons === 0
                            ? uiText(lang, "Travel: Here", "Di chuyển: Tại đây", "行程：已在当地")
                            : uiText(lang, `Travel: ~${formatNum(cy.travel_seasons, 0)}s`, `Di chuyển: ~${formatNum(cy.travel_seasons, 0)}m`, `行程：约${formatNum(cy.travel_seasons, 0)}季`),
                        `cycle-pill-travel-${idx}`,
                      )}
                      {feasibilityPill(
                        admOk,
                        cy.admission_ok === undefined
                          ? uiText(lang, "Admission: Check venue", "Tư cách: Xem hội trường", "资格：请查看会场")
                          : admOk
                            ? uiText(lang, "Admission: Eligible", "Tư cách: Đủ điều kiện", "资格：符合")
                            : uiText(lang, "Admission: Realm Gate", "Tư cách: Chưa đủ cảnh", "资格：境界不足"),
                        `cycle-pill-admission-${idx}`,
                      )}
                      {feasibilityPill(
                        winOk,
                        cy.seasons_remaining === undefined
                          ? uiText(lang, "Window: Open", "Cửa sổ: Đang mở", "窗口：开放中")
                          : uiText(lang, `Window: ${cy.seasons_remaining}s left`, `Cửa sổ: còn ${cy.seasons_remaining}m`, `窗口：余 ${cy.seasons_remaining} 季`),
                        `cycle-pill-window-${idx}`,
                      )}
                    </div>
                  </div>

                  {isTournament && (
                    <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", gap: 8, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      <span>
                        {uiText(
                          lang,
                          "Compete across pure-arena bouts against Great Sect champions for treasury purses and continental renown.",
                          "Tỷ thí công bằng với cao thủ các Đại Tông Môn để tranh thưởng linh thạch và danh vọng toàn đại lục.",
                          "于纯竞技擂台迎战各大宗门翘楚，赢取灵石重赏与天下威名。",
                        )}
                      </span>
                      <button
                        type="button"
                        className="ttd-btn-gold"
                        disabled={busy || locked || !hasOpenTournament || !admOk}
                        data-testid="btn-wonders-enter-evergreen"
                        onClick={onEnterEvergreen}
                      >
                        {uiText(lang, "Enter Evergreen Tournament", "Dự Đại Hội Trường Thanh", "参加常青大会")}
                      </button>
                    </div>
                  )}
                </article>
              );
            })}
          </div>
        )}
      </section>

      <section style={SECTION_STYLE} data-testid="economy-wonders-directory">
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Continental Great Wonders", "Kỳ Quan Đại Lục", "大陆大工程奇观")}</span>
          <button type="button" className="ttd-wood-btn" onClick={() => navigateToWindow("provinces", "", "works")}>
            {uiText(lang, "Inspect in Provinces ›", "Xem tại Châu Quận ›", "于州府中查看 ›")}
          </button>
        </h3>
        <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)", lineHeight: 1.5 }}>
          {uiText(
            lang,
            `Across ${data.market_count} regional markets and ${data.sect_treasury_count} active sects, multi-stage Great Projects shape local Spirit-Qi density, herb harvests, breakthrough calm, and caravan capacity. Open any province's Works tab to pledge, fund, repair, or commission monuments.`,
            `Trải khắp ${data.market_count} phường thị và ${data.sect_treasury_count} tông môn hoạt động, các Đại Công Trình nhiều bậc định hình mật độ linh khí, sản lượng linh thảo, tĩnh thất phá cảnh và năng lực thương đội. Mở mục Công trình của châu bất kỳ để góp vốn, cam kết hoặc khởi công.`,
            `在 ${data.market_count} 座坊市与 ${data.sect_treasury_count} 个活跃宗门之间，多阶段大工程深刻影响着灵气密度、灵草产出、静室破境与商队运力。可于任意州府的工程页认捐、资助、修缮或动工。`,
          )}
        </div>
      </section>
    </div>
  );
}
