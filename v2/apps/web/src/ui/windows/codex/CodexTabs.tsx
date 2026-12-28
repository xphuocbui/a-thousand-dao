/**
 * Achievements scroll (`AchievementsEligibilityBanner`, 6 grouped categories,
 * `One Life`/`Tribulation` ribbons, `desc`, `earned_meta`, `RootTierPips 1..5`),
 * Origin Unlock Gallery, and rich Past-Lives Memorial cards (`codex_window.gd:1001-1599`).
 */

import type { CodexAchievementDto, CodexStateView, PastLifeDto } from "@ttd/bridge-types";
import { NOTICE_STYLE, PILL_BADGE_STYLE, SUBTLE_LABEL_STYLE, formatNum, uiText, type UiLang } from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { CODEX_EARNED_ICON, CODEX_MEMORIAL_ICON, formatCodexOriginTitle, resolveOriginBanner } from "./codex_helpers.js";

const UNLOCKED_SUFFIX = " [unlocked]";
const LOCKED_SUFFIX = " [locked]";
const DEFAULT_ACHIEVEMENTS_TOTAL = 50;

export interface ExtendedCodexAchievementDto extends CodexAchievementDto {
  readonly category?: string | null;
  readonly desc?: string | null;
  readonly earned_meta?: string | null;
  readonly requires_one_life?: boolean | null;
  readonly requires_tribulation?: boolean | null;
  readonly root_tier_pips?: number | null;
}

export interface AchievementEligibilityDto {
  readonly can_earn_normal?: boolean;
  readonly can_earn_one_life?: boolean;
  readonly can_earn_tribulation?: boolean;
  readonly reasons?: readonly string[];
}

export interface ExtendedPastLifeDto extends PastLifeDto {
  readonly realm_index?: number | null;
  readonly mode?: string | null;
  readonly age?: number | null;
  readonly karma_earned?: number | null;
  readonly achievements_earned?: number | null;
  readonly cause?: string | null;
  readonly epitaph?: string | null;
  readonly chronicle_summary?: string | null;
}

export type ExtendedCodexStateView = Omit<CodexStateView, "achievement_rows" | "past_lives"> & {
  readonly achievements_total?: number;
  readonly achievement_rows?: readonly ExtendedCodexAchievementDto[];
  readonly past_lives: readonly ExtendedPastLifeDto[];
  readonly eligibility?: AchievementEligibilityDto | null;
  readonly hoa_than_root_tiers?: readonly number[] | null;
  readonly karma_total?: number | null;
  readonly playthrough_mode?: string | null;
  readonly notice?: string | null;
};

const ACHIEVEMENT_CATEGORIES: ReadonlyArray<{ readonly id: string; readonly en: string; readonly vi: string; readonly zh: string }> = [
  { id: "cultivation", en: "Cultivation & Realms", vi: "Tu Luyện & Cảnh Giới", zh: "修为与境界" },
  { id: "combat", en: "Combat & Trials", vi: "Chiến Đấu & Độ Kiếp", zh: "斗法与渡劫" },
  { id: "world", en: "World & Exploration", vi: "Thế Giới & Du Ngoạn", zh: "天下与游历" },
  { id: "social", en: "Sects & Bonds", vi: "Tông Môn & Nhân Duyên", zh: "宗门与羁绊" },
  { id: "crafts", en: "Crafts & Treasures", vi: "Bách Nghệ & Pháp Bảo", zh: "百艺与法宝" },
  { id: "legacy", en: "Legacy & Challenges", vi: "Thử Thách & Di Sản", zh: "挑战与传承" },
];

function inferAchCategory(id: string | undefined, label: string, explicit?: string | null): string {
  if (explicit && ACHIEVEMENT_CATEGORIES.some((c) => c.id === explicit.toLowerCase())) return explicit.toLowerCase();
  const hay = `${id ?? ""} ${label}`.toLowerCase();
  if (/(fight|duel|kill|win|trib|boss|slay|arena|combat|champion)/.test(hay)) return "combat";
  if (/(sect|bond|marry|dao_lu|disciple|master|friend|rival|reput|renown|social)/.test(hay)) return "social";
  if (/(craft|pill|alchem|forge|refin|talisman|artifact|herb|rich|stone|auction|market)/.test(hay)) return "crafts";
  if (/(ruin|secret|explore|era|world|place|wonder|project|travel|discover)/.test(hay)) return "world";
  if (/(one_life|karma|life|legacy|ascend|hoa_than|root|codex|challenge)/.test(hay)) return "legacy";
  return "cultivation";
}

function resolveRealmCrestIcon(realmIndex: number | null | undefined, peakRealm: string): string {
  const hay = peakRealm.toLowerCase();
  if (realmIndex === 4 || hay.includes("deity") || hay.includes("hóa thần")) return "/assets/icons/symbols/realm_hoa_than.png";
  if (realmIndex === 3 || hay.includes("nascent") || hay.includes("nguyên anh")) return "/assets/icons/symbols/realm_nguyen_anh.png";
  if (realmIndex === 2 || hay.includes("core") || hay.includes("kết đan")) return "/assets/icons/symbols/realm_ket_dan.png";
  if (realmIndex === 1 || hay.includes("foundation") || hay.includes("trúc cơ")) return "/assets/icons/symbols/realm_truc_co.png";
  return CODEX_MEMORIAL_ICON;
}

export function parseAchievements(
  rawList: readonly string[],
  reportedTotal?: number,
  achievementRows?: readonly ExtendedCodexAchievementDto[],
): {
  readonly items: readonly {
    readonly id?: string; readonly label: string; readonly unlocked: boolean;
    readonly category: string; readonly desc?: string | null; readonly earned_meta?: string | null;
    readonly reqOneLife: boolean; readonly reqTrib: boolean; readonly rootTierPips: number;
  }[];
  readonly unlockedCount: number;
  readonly totalCount: number;
} {
  const catalogTotal = typeof reportedTotal === "number" && reportedTotal > 0 ? reportedTotal : DEFAULT_ACHIEVEMENTS_TOTAL;
  if (achievementRows !== undefined && achievementRows.length > 0) {
    const items = achievementRows.map((row) => ({
      id: row.id, label: row.name, unlocked: Boolean(row.unlocked),
      category: inferAchCategory(row.id, row.name, row.category),
      desc: row.desc ?? null, earned_meta: row.earned_meta ?? null,
      reqOneLife: Boolean(row.requires_one_life), reqTrib: Boolean(row.requires_tribulation),
      rootTierPips: Math.max(0, Math.min(5, Math.trunc(row.root_tier_pips ?? 0))),
    }));
    return {
      items,
      unlockedCount: items.filter((a) => a.unlocked).length,
      totalCount: typeof reportedTotal === "number" && reportedTotal > 0 ? Math.max(reportedTotal, items.length) : items.length,
    };
  }
  if (rawList.length === 0) return { items: [], unlockedCount: 0, totalCount: catalogTotal };
  const hasExplicitMarker = rawList.some((raw) => raw.endsWith(UNLOCKED_SUFFIX) || raw.endsWith(LOCKED_SUFFIX));
  if (hasExplicitMarker) {
    const items = rawList.map((raw) => {
      const unlocked = raw.endsWith(UNLOCKED_SUFFIX);
      const label = unlocked ? raw.slice(0, -UNLOCKED_SUFFIX.length) : raw.endsWith(LOCKED_SUFFIX) ? raw.slice(0, -LOCKED_SUFFIX.length) : raw;
      return { label, unlocked, category: inferAchCategory(undefined, label), reqOneLife: false, reqTrib: false, rootTierPips: 0 };
    });
    return { items, unlockedCount: items.filter((a) => a.unlocked).length, totalCount: typeof reportedTotal === "number" && reportedTotal > 0 ? reportedTotal : items.length };
  }
  return {
    items: rawList.map((raw) => ({ label: raw, unlocked: false, category: inferAchCategory(undefined, raw), reqOneLife: false, reqTrib: false, rootTierPips: 0 })),
    unlockedCount: 0,
    totalCount: rawList.length > catalogTotal ? rawList.length : catalogTotal,
  };
}

/** 11th Scroll: eligibility banner, 6 grouped categories, ribbons, meta, root-tier pips, and Origins gallery. */
export function CodexOriginsTab({ data, lang }: { readonly data: ExtendedCodexStateView; readonly lang: UiLang }) {
  const { items: parsedAchievements, unlockedCount, totalCount } = parseAchievements(data.achievements, data.achievements_total, data.achievement_rows);
  const elig = data.eligibility;
  const flatOk = typeof data.eligibility_ok === "boolean" ? data.eligibility_ok : undefined;
  const canNormal = elig?.can_earn_normal ?? flatOk ?? true;
  const canOneLife = elig?.can_earn_one_life ?? flatOk ?? true;
  const canTrib = elig?.can_earn_tribulation ?? flatOk ?? true;
  const eligReasons = (elig?.reasons && elig.reasons.length > 0)
    ? elig.reasons
    : (data.eligibility_reasons ?? []);
  const hoaThanTiers = Math.min(5, Math.max(0, data.hoa_than_root_tiers?.length ?? 0));

  return (
    <section className="ttd-v1-inset" style={{ flex: 1, minWidth: 0, minHeight: 0, display: "flex", flexDirection: "column", gap: 8, padding: "8px 10px", overflowY: "auto" }}>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 7 }}>
          <img src={CODEX_EARNED_ICON} alt="" aria-hidden="true" width={18} height={18} />
          <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
            {uiText(lang, "ACHIEVEMENTS", "THÀNH TỰU", "成就录")}
          </h3>
        </span>
        <span style={{ ...SUBTLE_LABEL_STYLE, fontWeight: 700, color: "var(--ttd-ink-gilt)" }} data-testid="codex-achievements-count">{unlockedCount} / {totalCount}</span>
      </div>
      <hr style={FILIGREE_RULE_STYLE} />

      <div className="ttd-kit-bar-trough" style={{ height: 10, flexShrink: 0 }}>
        <div style={{ height: "100%", width: `${Math.min(100, (unlockedCount / Math.max(1, totalCount)) * 100).toFixed(1)}%`, backgroundColor: "var(--ttd-brass-bright)", borderRadius: 2 }} />
      </div>

      {/* AchievementsEligibilityBanner */}
      <div
        data-testid="codex-eligibility-banner"
        style={{ display: "flex", flexDirection: "column", gap: 4, padding: "6px 8px", borderRadius: 2, border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-recess)" }}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap", fontSize: "var(--ttd-text-xs)" }}>
          <strong style={{ color: "var(--ttd-ink-gilt)" }}>{uiText(lang, "Eligibility:", "Điều kiện:", "达成资格：")}</strong>
          <span style={{ ...PILL_BADGE_STYLE, color: canNormal ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)" }}>{uiText(lang, "Normal", "Thường", "普通")} {canNormal ? "✓" : "✗"}</span>
          <span style={{ ...PILL_BADGE_STYLE, color: canOneLife ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)" }}>{uiText(lang, "One Life", "Nhất Sinh", "一生")} {canOneLife ? "✓" : "✗"}</span>
          <span style={{ ...PILL_BADGE_STYLE, color: canTrib ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)" }}>{uiText(lang, "Tribulation", "Thiên Kiếp", "天劫")} {canTrib ? "✓" : "✗"}</span>
          <span data-testid="codex-root-tier-pips" style={{ marginLeft: "auto", display: "inline-flex", alignItems: "center", gap: 3 }}>
            <span style={{ color: "var(--ttd-ink-muted)" }}>{uiText(lang, "Root Tiers:", "Bậc linh căn:", "化神灵根：")}</span>
            {[1, 2, 3, 4, 5].map((tier) => (
              <span key={tier} title={`Tier ${tier}`} style={{ width: 9, height: 9, borderRadius: "50%", border: "1px solid var(--ttd-sepia-line)", backgroundColor: tier <= hoaThanTiers ? "var(--ttd-brass-bright)" : "transparent", display: "inline-block" }} />
            ))}
          </span>
        </div>
        {eligReasons.length > 0 && <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{eligReasons.join(" · ")}</div>}
      </div>

      {parsedAchievements.length === 0 ? (
        <div style={NOTICE_STYLE}>{uiText(lang, "No achievements unlocked yet.", "Chưa mở khóa thành tựu.", "尚未解锁任何成就。")}</div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 10 }}>
          {ACHIEVEMENT_CATEGORIES.map((cat) => {
            const group = parsedAchievements.filter((a) => a.category === cat.id);
            if (group.length === 0) return null;
            return (
              <div key={cat.id} data-testid={`codex-ach-group-${cat.id}`} style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
                  <span>{uiText(lang, cat.en, cat.vi, cat.zh)}</span>
                  <span>{group.filter((a) => a.unlocked).length}/{group.length}</span>
                </div>
                {group.map((ach, idx) => (
                  <div
                    key={`${ach.label}-${idx}`}
                    data-unlocked={ach.unlocked ? "true" : "false"}
                    style={{
                      display: "flex", alignItems: "flex-start", justifyContent: "space-between", gap: 8, padding: "6px 9px",
                      borderRadius: 2, border: `1px solid ${ach.unlocked ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                      backgroundColor: ach.unlocked ? "var(--ttd-parchment-card)" : "var(--ttd-parchment-base)",
                      color: ach.unlocked ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)",
                    }}
                  >
                    <div style={{ display: "flex", alignItems: "flex-start", gap: 8, minWidth: 0, flex: 1 }}>
                      <img src={ach.unlocked ? CODEX_EARNED_ICON : "/assets/icons/ui/badge_lock_brass.png"} alt="" aria-hidden="true" width={18} height={18} style={{ flexShrink: 0, objectFit: "contain", opacity: ach.unlocked ? 1 : 0.72, marginTop: 1 }} />
                      <div style={{ minWidth: 0, flex: 1, display: "flex", flexDirection: "column", gap: 2 }}>
                        <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
                          <strong style={{ fontSize: "var(--ttd-text-compact)", fontWeight: ach.unlocked ? 700 : 500 }}>{ach.label}</strong>
                          {ach.reqOneLife && <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-crimson-lacquer)", color: "var(--ttd-gold-tab)" }}>{uiText(lang, "One Life", "Nhất Sinh", "一生")}</span>}
                          {ach.reqTrib && <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)" }}>{uiText(lang, "Tribulation", "Thiên Kiếp", "天劫")}</span>}
                          {ach.rootTierPips > 0 && <span style={{ display: "inline-flex", gap: 2 }}>{[1, 2, 3, 4, 5].map((p) => <span key={p} style={{ width: 6, height: 6, borderRadius: "50%", backgroundColor: p <= ach.rootTierPips ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)", display: "inline-block" }} />)}</span>}
                        </div>
                        {ach.desc && <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{ach.desc}</span>}
                        {ach.earned_meta && <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>{ach.earned_meta}</span>}
                      </div>
                    </div>
                    <span style={{ padding: "1px 7px", borderRadius: 2, fontSize: "var(--ttd-text-xs)", fontWeight: 600, backgroundColor: ach.unlocked ? "var(--ttd-codex-known-bg)" : "var(--ttd-parchment-recess)", color: ach.unlocked ? "var(--ttd-gold-tab)" : "var(--ttd-ink-muted)", border: "1px solid var(--ttd-brass-line)", flexShrink: 0 }}>
                      {ach.unlocked ? uiText(lang, "Earned", "Đạt được", "已达成") : uiText(lang, "Locked", "Chưa mở", "未解锁")}
                    </span>
                  </div>
                ))}
              </div>
            );
          })}
        </div>
      )}

      {data.unlocked_origins.length > 0 && (
        <div style={{ display: "flex", flexDirection: "column", gap: 6, marginTop: 6 }}>
          <hr style={FILIGREE_RULE_STYLE} />
          <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between" }}>
            <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>{uiText(lang, "Unlocked Origins Gallery", "Xuất Thân Đã Mở", "已解锁出身")}</strong>
            <span style={SUBTLE_LABEL_STYLE}>{data.unlocked_origins.length}</span>
          </div>
          <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(180px, 1fr))", gap: 8 }}>
            {data.unlocked_origins.map((orig, idx) => {
              const originTitle = formatCodexOriginTitle(orig, lang);
              return (
                <div key={orig} style={{ borderRadius: 2, overflow: "hidden", border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-card)" }}>
                  <img src={resolveOriginBanner(orig, idx)} alt={originTitle} style={{ width: "100%", height: 50, objectFit: "cover", objectPosition: "50% 35%", display: "block" }} />
                  <div style={{ padding: "5px 8px", fontSize: "var(--ttd-text-compact)", fontWeight: 600, color: "var(--ttd-ink-gilt)" }}>{originTitle}</div>
                </div>
              );
            })}
          </div>
        </div>
      )}
    </section>
  );
}

/** 10th Scroll: rich Past Lives memorial cards (realm crest, mode pill, age, karma, achievements, epitaph, chronicle). */
export function CodexLivesTab({ data, lang }: { readonly data: ExtendedCodexStateView; readonly lang: UiLang }) {
  return (
    <section className="ttd-v1-inset" style={{ flex: 1, minWidth: 0, minHeight: 0, display: "flex", flexDirection: "column", gap: 8, padding: "8px 10px", overflowY: "auto" }}>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 7 }}>
          <img src={CODEX_MEMORIAL_ICON} alt="" aria-hidden="true" width={18} height={18} />
          <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>{uiText(lang, "PAST LIVES", "TIỀN KIẾP", "前世纪事")}</h3>
        </span>
        <span style={SUBTLE_LABEL_STYLE}>{data.past_lives.length}</span>
      </div>
      <hr style={FILIGREE_RULE_STYLE} />

      {data.past_lives.length === 0 ? (
        <div style={{ padding: "18px 12px", textAlign: "center", color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-small)", fontStyle: "italic" }}>{uiText(lang, "This is your first recorded life.", "Đây là kiếp đầu tiên được ghi chép.", "此为首世记载。")}</div>
      ) : (
        <div style={{ display: "flex", flexDirection: "column", gap: 8 }}>
          {data.past_lives.map((life) => {
            const crest = resolveRealmCrestIcon(life.realm_index, life.peak_realm);
            const isOneLife = (life.mode ?? "").toLowerCase().includes("one");
            return (
              <article key={`life-${life.life_number}`} data-testid={`codex-life-card-${life.life_number}`} style={{ display: "flex", alignItems: "flex-start", gap: 10, padding: "8px 10px", border: "2px solid var(--ttd-brass-bright)", borderRadius: 2, backgroundColor: "var(--ttd-parchment-card)", fontSize: "var(--ttd-text-compact)" }}>
                <span style={{ width: 44, height: 44, flexShrink: 0, display: "inline-flex", alignItems: "center", justifyContent: "center", borderRadius: 2, backgroundColor: "var(--ttd-lacquer-header)", border: "1px solid var(--ttd-brass-bright)" }}>
                  <img src={crest} alt="" aria-hidden="true" width={30} height={30} decoding="sync" />
                </span>
                <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 3 }}>
                  <div style={{ display: "flex", justifyContent: "space-between", gap: 6, flexWrap: "wrap", alignItems: "center" }}>
                    <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>#{life.life_number} {life.name}</strong>
                    <div style={{ display: "inline-flex", gap: 4, flexWrap: "wrap" }}>
                      {life.mode && <span style={{ ...PILL_BADGE_STYLE, backgroundColor: isOneLife ? "var(--ttd-crimson-lacquer)" : "var(--ttd-codex-known-bg)", color: "var(--ttd-gold-tab)" }}>{isOneLife ? uiText(lang, "One Life", "Nhất Sinh", "一生") : uiText(lang, "Continue", "Luân Hồi", "续世")}</span>}
                      <span style={PILL_BADGE_STYLE}>{life.peak_realm}</span>
                    </div>
                  </div>
                  <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", display: "flex", gap: 8, flexWrap: "wrap" }}>
                    <span>{formatCodexOriginTitle(life.origin_id, lang)}</span>
                    <span>· {uiText(lang, "Age", "Thọ", "享年")} {formatNum(life.age ?? life.years_lived, 0)} {uiText(lang, "yr", "năm", "年")}</span>
                    <span>· {life.cause ?? life.ending}</span>
                    {typeof life.karma_earned === "number" && <span>· {uiText(lang, "Karma", "Nghiệp", "业力")}: +{formatNum(life.karma_earned, 0)}</span>}
                    {typeof life.achievements_earned === "number" && <span>· {uiText(lang, "Achievements", "Thành tựu", "成就")}: {life.achievements_earned}</span>}
                  </div>
                  {life.epitaph && <div style={{ fontSize: "var(--ttd-text-xs)", fontStyle: "italic", color: "var(--ttd-ink-dark)" }}>“{life.epitaph}”</div>}
                  {life.chronicle_summary && <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{life.chronicle_summary}</div>}
                </div>
              </article>
            );
          })}
        </div>
      )}
    </section>
  );
}
