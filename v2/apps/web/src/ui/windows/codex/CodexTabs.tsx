/**
 * Achievements scroll (typed eligibility panel, the catalog's 6 categories, `One Life`/`Tribulation` ribbons,
 * `desc`, `earned_meta`, root-tier pips, Origin Unlock Gallery) and rich Past-Lives Memorial cards
 * (`codex_window.gd:1001-1599`). Both are virtualized and searchable like the entry books (`T-087`).
 */

import { useMemo, type ReactNode } from "react";
import type { CodexAchievementDto, CodexStateView, PastLifeDto } from "@ttd/bridge-types";
import { PILL_BADGE_STYLE, SUBTLE_LABEL_STYLE, formatNum, uiText, type UiLang } from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { normalizeRootTiers } from "./codex_eligibility.js";
import { CODEX_EARNED_ICON, CODEX_MEMORIAL_ICON, formatCodexOriginTitle, resolveOriginBanner } from "./codex_helpers.js";
import { NO_SEARCH, matchStateOf, matchStyle, type CodexSearchView } from "./codex_match_style.js";
import { ORIGINS_ROW_KEY, lifeRowKey } from "./codex_search.js";
import { CodexEligibilityPanel, RootTierPips } from "./CodexEligibilityPanel.js";
import { CodexVirtualList } from "./CodexVirtualList.js";

const UNLOCKED_SUFFIX = " [unlocked]";
const LOCKED_SUFFIX = " [locked]";
const DEFAULT_ACHIEVEMENTS_TOTAL = 50;

/** The one achievement whose progress is the set of root tiers (`root_tier_mastery` in `meta_achievements.json`). */
const ROOT_TIER_MASTERY_ID = "ngu_can_hoa_than";

export interface ExtendedPastLifeDto extends PastLifeDto {
  readonly chronicle_summary?: string | null;
}

export type ExtendedCodexStateView = Omit<CodexStateView, "past_lives"> & {
  readonly past_lives: readonly ExtendedPastLifeDto[];
  readonly notice?: string | null;
};

/** `meta_achievements.json` categories in catalog order. */
const ACHIEVEMENT_CATEGORIES: ReadonlyArray<{ readonly id: string; readonly en: string; readonly vi: string; readonly zh: string }> = [
  { id: "realms_roots", en: "Realms & Roots", vi: "Cảnh Giới & Linh Căn", zh: "境界与灵根" },
  { id: "crafts_abode", en: "Crafts & Cave Abode", vi: "Đạo Nghệ & Động Phủ", zh: "百艺与洞府" },
  { id: "combat_rankings", en: "Combat & Rankings", vi: "Chiến Đấu & Bảng Xếp Hạng", zh: "斗法与榜单" },
  { id: "world_ties", en: "World & Ties", vi: "Thế Giới & Nhân Duyên", zh: "天下与羁绊" },
  { id: "dao_do_builds", en: "Đạo Đồ & Builds", vi: "Đạo Đồ & Kết Cấu", zh: "道图与构筑" },
  { id: "one_life_prestige", en: "One Life Prestige", vi: "Nhất Sinh Vinh Dự", zh: "一生殊荣" },
];

/** Uses the host's category; only rows sent without one (legacy label lists) are sorted by their wording. */
function resolveAchCategory(id: string | undefined, label: string, explicit?: string | null): string {
  if (explicit && ACHIEVEMENT_CATEGORIES.some((c) => c.id === explicit)) return explicit;
  const hay = `${id ?? ""} ${label}`.toLowerCase();
  if (/(fight|duel|kill|win|trib|boss|slay|arena|combat|champion)/.test(hay)) return "combat_rankings";
  if (/(craft|pill|alchem|forge|refin|talisman|artifact|herb|rich|stone|auction|market)/.test(hay)) return "crafts_abode";
  if (/(sect|bond|marry|dao_lu|disciple|friend|rival|reput|renown|ruin|secret|explore|era|world|wonder|travel)/.test(hay)) return "world_ties";
  if (/(one_life|karma|legacy|prestige|challenge)/.test(hay)) return "one_life_prestige";
  return "realms_roots";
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
  achievementRows?: readonly CodexAchievementDto[],
): {
  readonly items: readonly {
    readonly id?: string; readonly label: string; readonly unlocked: boolean;
    readonly category: string; readonly desc?: string | null; readonly earned_meta?: string | null;
    readonly reqOneLife: boolean; readonly reqTrib: boolean;
  }[];
  readonly unlockedCount: number;
  readonly totalCount: number;
} {
  const catalogTotal = typeof reportedTotal === "number" && reportedTotal > 0 ? reportedTotal : DEFAULT_ACHIEVEMENTS_TOTAL;
  if (achievementRows !== undefined && achievementRows.length > 0) {
    const items = achievementRows.map((row) => ({
      id: row.id, label: row.name, unlocked: Boolean(row.unlocked),
      category: resolveAchCategory(row.id, row.name, row.category),
      desc: row.desc ?? null, earned_meta: row.earned_meta ?? null,
      reqOneLife: Boolean(row.requires_one_life), reqTrib: Boolean(row.requires_tribulation),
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
      return { label, unlocked, category: resolveAchCategory(undefined, label), reqOneLife: false, reqTrib: false };
    });
    return { items, unlockedCount: items.filter((a) => a.unlocked).length, totalCount: typeof reportedTotal === "number" && reportedTotal > 0 ? reportedTotal : items.length };
  }
  return {
    items: rawList.map((raw) => ({ label: raw, unlocked: false, category: resolveAchCategory(undefined, raw), reqOneLife: false, reqTrib: false })),
    unlockedCount: 0,
    totalCount: rawList.length > catalogTotal ? rawList.length : catalogTotal,
  };
}

type ParsedAchievement = ReturnType<typeof parseAchievements>["items"][number];

export interface AchievementRow extends ParsedAchievement {
  readonly rowKey: string;
}

/** Achievements grouped by category in catalog order: the order they are read and searched in. */
export function orderAchievements(items: readonly ParsedAchievement[]): readonly AchievementRow[] {
  const keyed = items.map((item, idx) => ({ ...item, rowKey: `ach:${item.id ?? `${idx}:${item.label}`}` }));
  return ACHIEVEMENT_CATEGORIES.flatMap((cat) => keyed.filter((a) => a.category === cat.id));
}

type OriginsTabRow =
  | { readonly key: "eligibility"; readonly kind: "eligibility" }
  | { readonly key: "empty"; readonly kind: "empty" }
  | { readonly key: string; readonly kind: "group"; readonly label: string; readonly id: string; readonly earned: number; readonly size: number }
  | { readonly key: string; readonly kind: "achievement"; readonly ach: AchievementRow }
  | { readonly key: typeof ORIGINS_ROW_KEY; readonly kind: "origins" };

function buildOriginsTabRows(achievements: readonly AchievementRow[], hasOrigins: boolean, lang: UiLang): readonly OriginsTabRow[] {
  const rows: OriginsTabRow[] = [{ key: "eligibility", kind: "eligibility" }];
  if (achievements.length === 0) rows.push({ key: "empty", kind: "empty" });
  for (const cat of ACHIEVEMENT_CATEGORIES) {
    const group = achievements.filter((a) => a.category === cat.id);
    if (group.length === 0) continue;
    rows.push({ key: `group:${cat.id}`, kind: "group", id: cat.id, label: uiText(lang, cat.en, cat.vi, cat.zh), earned: group.filter((a) => a.unlocked).length, size: group.length });
    for (const ach of group) rows.push({ key: ach.rowKey, kind: "achievement", ach });
  }
  if (hasOrigins) rows.push({ key: ORIGINS_ROW_KEY, kind: "origins" });
  return rows;
}

function ScrollPane({ icon, title, count, children }: { readonly icon: string; readonly title: string; readonly count: ReactNode; readonly children: ReactNode }) {
  return (
    <section className="ttd-v1-inset" style={{ flex: 1, minWidth: 0, minHeight: 0, display: "flex", flexDirection: "column", gap: 8, padding: "8px 10px", overflow: "hidden" }}>
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 8 }}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 7 }}>
          <img src={icon} alt="" aria-hidden="true" width={18} height={18} />
          <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>{title}</h3>
        </span>
        {count}
      </div>
      <hr style={FILIGREE_RULE_STYLE} />
      {children}
    </section>
  );
}

const EMPTY_NOTE_STYLE = { padding: "18px 12px", textAlign: "center", color: "var(--ttd-ink-muted)", fontSize: "var(--ttd-text-small)", fontStyle: "italic" } as const;

function AchievementCard({ ach, rootTiers, search, lang }: { readonly ach: AchievementRow; readonly rootTiers: readonly number[]; readonly search: CodexSearchView; readonly lang: UiLang }) {
  const match = matchStateOf(search, ach.rowKey);
  return (
    <div
      data-testid={`codex-${ach.rowKey}`}
      data-unlocked={ach.unlocked ? "true" : "false"}
      data-match={match}
      style={{
        display: "flex", alignItems: "flex-start", justifyContent: "space-between", gap: 8, padding: "6px 9px",
        borderRadius: 2, border: `1px solid ${ach.unlocked ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
        backgroundColor: ach.unlocked ? "var(--ttd-parchment-card)" : "var(--ttd-parchment-base)",
        color: ach.unlocked ? "var(--ttd-ink-dark)" : "var(--ttd-ink-muted)",
        ...matchStyle(match),
      }}
    >
      <div style={{ display: "flex", alignItems: "flex-start", gap: 8, minWidth: 0, flex: 1 }}>
        <img src={ach.unlocked ? CODEX_EARNED_ICON : "/assets/icons/ui/badge_lock_brass.png"} alt="" aria-hidden="true" width={18} height={18} style={{ flexShrink: 0, objectFit: "contain", opacity: ach.unlocked ? 1 : 0.72, marginTop: 1 }} />
        <div style={{ minWidth: 0, flex: 1, display: "flex", flexDirection: "column", gap: 2 }}>
          <div style={{ display: "flex", alignItems: "center", gap: 5, flexWrap: "wrap" }}>
            <strong style={{ fontSize: "var(--ttd-text-compact)", fontWeight: ach.unlocked ? 700 : 500 }}>{ach.label}</strong>
            {ach.reqOneLife && <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-crimson-lacquer)", color: "var(--ttd-gold-tab)" }}>{uiText(lang, "One Life", "Nhất Sinh", "一生")}</span>}
            {ach.reqTrib && <span style={{ ...PILL_BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-header)", color: "var(--ttd-gold-tab)" }}>{uiText(lang, "Tribulation", "Thiên Kiếp", "天劫")}</span>}
            {ach.id === ROOT_TIER_MASTERY_ID && <RootTierPips tiers={rootTiers} testId="codex-ach-root-tier-pips" lang={lang} />}
          </div>
          {ach.desc && <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>{ach.desc}</span>}
          {ach.earned_meta && <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)" }}>{ach.earned_meta}</span>}
        </div>
      </div>
      <span style={{ padding: "1px 7px", borderRadius: 2, fontSize: "var(--ttd-text-xs)", fontWeight: 600, backgroundColor: ach.unlocked ? "var(--ttd-codex-known-bg)" : "var(--ttd-parchment-recess)", color: ach.unlocked ? "var(--ttd-gold-tab)" : "var(--ttd-ink-muted)", border: "1px solid var(--ttd-brass-line)", flexShrink: 0 }}>
        {ach.unlocked ? uiText(lang, "Earned", "Đạt được", "已达成") : uiText(lang, "Locked", "Chưa mở", "未解锁")}
      </span>
    </div>
  );
}

function OriginsGallery({ origins, search, lang }: { readonly origins: readonly string[]; readonly search: CodexSearchView; readonly lang: UiLang }) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 6, marginTop: 6 }}>
      <hr style={FILIGREE_RULE_STYLE} />
      <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between" }}>
        <strong style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-gilt)" }}>{uiText(lang, "Unlocked Origins Gallery", "Xuất Thân Đã Mở", "已解锁出身")}</strong>
        <span style={SUBTLE_LABEL_STYLE}>{origins.length}</span>
      </div>
      <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fill, minmax(180px, 1fr))", gap: 8 }}>
        {origins.map((orig, idx) => {
          const originTitle = formatCodexOriginTitle(orig, lang);
          const match = matchStateOf(search, `origin:${orig}`);
          return (
            <div key={orig} data-testid={`codex-origin-${orig}`} data-match={match} style={{ borderRadius: 2, overflow: "hidden", border: "1px solid var(--ttd-sepia-line)", backgroundColor: "var(--ttd-parchment-card)", ...matchStyle(match) }}>
              <img src={resolveOriginBanner(orig, idx)} alt={originTitle} style={{ width: "100%", height: 50, objectFit: "cover", objectPosition: "50% 35%", display: "block" }} />
              <div style={{ padding: "5px 8px", fontSize: "var(--ttd-text-compact)", fontWeight: 600, color: "var(--ttd-ink-gilt)" }}>{originTitle}</div>
            </div>
          );
        })}
      </div>
    </div>
  );
}

export interface CodexTabProps {
  readonly data: ExtendedCodexStateView;
  readonly search?: CodexSearchView;
  readonly lang: UiLang;
}

/** 11th Scroll: eligibility, 6 grouped categories, ribbons, meta, root-tier pips, and Origins gallery. */
export function CodexOriginsTab({ data, search = NO_SEARCH, lang }: CodexTabProps) {
  const { items, unlockedCount, totalCount } = useMemo(
    () => parseAchievements(data.achievements, data.achievements_total, data.achievement_rows),
    [data],
  );
  const rows = useMemo(() => buildOriginsTabRows(orderAchievements(items), data.unlocked_origins.length > 0, lang), [data, items, lang]);
  const rootTiers = normalizeRootTiers(data.hoa_than_root_tiers);

  const renderRow = (row: OriginsTabRow): ReactNode => {
    switch (row.kind) {
      case "eligibility":
        return <CodexEligibilityPanel source={data} rootTiers={rootTiers} lang={lang} />;
      case "empty":
        return <div style={EMPTY_NOTE_STYLE}>{uiText(lang, "No achievements unlocked yet.", "Chưa mở khóa thành tựu.", "尚未解锁任何成就。")}</div>;
      case "group":
        return (
          <div data-testid={`codex-ach-group-${row.id}`} style={{ display: "flex", justifyContent: "space-between", alignItems: "center", paddingTop: 4, fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
            <span>{row.label}</span>
            <span>{row.earned}/{row.size}</span>
          </div>
        );
      case "achievement":
        return <AchievementCard ach={row.ach} rootTiers={rootTiers} search={search} lang={lang} />;
      case "origins":
        return <OriginsGallery origins={data.unlocked_origins} search={search} lang={lang} />;
    }
  };

  return (
    <ScrollPane
      icon={CODEX_EARNED_ICON}
      title={uiText(lang, "ACHIEVEMENTS", "THÀNH TỰU", "成就录")}
      count={<span style={{ ...SUBTLE_LABEL_STYLE, fontWeight: 700, color: "var(--ttd-ink-gilt)" }} data-testid="codex-achievements-count">{unlockedCount} / {totalCount}</span>}
    >
      <div className="ttd-kit-bar-trough" style={{ height: 10, flexShrink: 0 }}>
        <div style={{ height: "100%", width: `${Math.min(100, (unlockedCount / Math.max(1, totalCount)) * 100).toFixed(1)}%`, backgroundColor: "var(--ttd-brass-bright)", borderRadius: 2 }} />
      </div>
      <CodexVirtualList
        items={rows}
        getItemKey={(row) => row.key}
        estimateSize={52}
        renderItem={renderRow}
        scrollTarget={search.scrollTarget}
        testId="codex-achievements-list"
        ariaLabel={uiText(lang, "Achievements", "Thành tựu", "成就")}
      />
    </ScrollPane>
  );
}

function LifeCard({ life, search, lang }: { readonly life: ExtendedPastLifeDto; readonly search: CodexSearchView; readonly lang: UiLang }) {
  const isOneLife = (life.mode ?? "").toLowerCase().includes("one");
  const match = matchStateOf(search, lifeRowKey(life));
  return (
    <article data-testid={`codex-life-card-${life.life_number}`} data-match={match} style={{ display: "flex", alignItems: "flex-start", gap: 10, padding: "8px 10px", border: "2px solid var(--ttd-brass-bright)", borderRadius: 2, backgroundColor: "var(--ttd-parchment-card)", fontSize: "var(--ttd-text-compact)", ...matchStyle(match) }}>
      <span style={{ width: 44, height: 44, flexShrink: 0, display: "inline-flex", alignItems: "center", justifyContent: "center", borderRadius: 2, backgroundColor: "var(--ttd-lacquer-header)", border: "1px solid var(--ttd-brass-bright)" }}>
        <img src={resolveRealmCrestIcon(life.realm_index, life.peak_realm)} alt="" aria-hidden="true" width={30} height={30} decoding="sync" />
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
}

/** 10th Scroll: rich Past Lives memorial cards (realm crest, mode pill, age, karma, achievements, epitaph, chronicle). */
export function CodexLivesTab({ data, search = NO_SEARCH, lang }: CodexTabProps) {
  return (
    <ScrollPane
      icon={CODEX_MEMORIAL_ICON}
      title={uiText(lang, "PAST LIVES", "TIỀN KIẾP", "前世纪事")}
      count={<span style={SUBTLE_LABEL_STYLE}>{data.past_lives.length}</span>}
    >
      <CodexVirtualList
        items={data.past_lives}
        getItemKey={lifeRowKey}
        estimateSize={82}
        renderItem={(life) => <LifeCard life={life} search={search} lang={lang} />}
        scrollTarget={search.scrollTarget}
        testId="codex-lives-list"
        ariaLabel={uiText(lang, "Past Lives", "Tiền kiếp", "前世")}
        emptyState={<div style={EMPTY_NOTE_STYLE}>{uiText(lang, "This is your first recorded life.", "Đây là kiếp đầu tiên được ghi chép.", "此为首世记载。")}</div>}
      />
    </ScrollPane>
  );
}
