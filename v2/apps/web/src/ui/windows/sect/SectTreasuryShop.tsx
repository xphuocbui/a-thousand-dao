/**
 * Sect Scripture Pavilion (`learn_sect_diagram` & `sect_learn_manual`) and data-driven
 * Treasury Shop (`sect_buy_item`) panels rendered inside the Sect `Treasury & Works` tab.
 *
 * Fixes RC508-P0-06 (loads `sects_teaching.cong_phap` manuals + `items_cong_phap.json`,
 * wires `sect_learn_manual`, removes formation-diagram fallback & hardcoded `60 * grade`
 * pricing from Treasury Shop) and RC508-P0-09 (adds `beast_egg` / `insect_brood` selector
 * on `buy_sect_starter_companion`).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useState } from "react";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import {
  dispatchWindowCommand,
  formatLt,
  formatRealm,
  humanizeSlug,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  DEFAULT_CONG_PHAP_TIER_VALUES,
  DEFAULT_PAVILION_CONTRIB_BY_TIER,
  DEFAULT_PAVILION_STANDING_BY_RANK,
  DEFAULT_PAVILION_VALUE_RATIO,
  computePavilionManualQuote,
  evaluatePavilionManualEligibility,
  formatSectRank,
  trSect,
} from "./sect_helpers.js";

export interface SectShopItemLike {
  readonly item_id: string;
  readonly name: string;
  readonly cost_lt: number;
  readonly cost_contrib: number;
  readonly min_rank: string;
  readonly stock?: number | null;
  readonly min_realm?: number;
  readonly min_skill?: number;
}

export interface SectCongPhapManualLike {
  readonly manual_id: string;
  readonly name: string;
  readonly rank: string;
  readonly tier: number;
  readonly cost_contrib: number;
  readonly req_standing?: number;
  readonly roots?: readonly string[];
}

interface TeachingEntry {
  readonly id: string;
  readonly rank: string;
  readonly name: string;
  readonly grade: number;
  readonly costContrib: number;
  readonly reqStanding: number;
  readonly minRealm: number;
  readonly minSkill: number;
}

interface CatalogBundle {
  readonly diagramsBySect: Record<string, readonly TeachingEntry[]>;
  readonly congPhapBySect: Record<string, readonly SectCongPhapManualLike[]>;
}

let catalogPromise: Promise<CatalogBundle | null> | null = null;

function loadTeachingBundle(): Promise<CatalogBundle | null> {
  if (catalogPromise !== null) return catalogPromise;
  const req = Promise.all([
    fetch("/assets/data/sects_teaching.json").then(async (res) => (res.ok ? res.json() : null)),
    fetch("/assets/data/crafting_diagrams.json").then(async (res) => (res.ok ? res.json() : null)),
    fetch("/assets/data/items_cong_phap.json").then(async (res) => (res.ok ? res.json() : null)),
    fetch("/assets/data/sects_members.json").then(async (res) => (res.ok ? res.json() : null)),
  ])
    .then(([teachingRaw, diagramsRaw, congPhapRaw, membersRaw]) => {
      const teaching = teachingRaw as {
        sects?: unknown;
        cong_phap?: unknown;
        cost_contribution?: unknown;
      } | null;
      if (teaching === null || typeof teaching.sects !== "object" || teaching.sects === null) {
        catalogPromise = null;
        return null;
      }
      const contribCosts = Array.isArray(teaching.cost_contribution)
        ? teaching.cost_contribution.map((n) => (typeof n === "number" ? n : 60))
        : [60, 200, 600, 1500, 4000];
      const pavilionRaw = (membersRaw as { pavilion?: Record<string, unknown> } | null)?.pavilion ?? null;
      const pavilionContribByTier = Array.isArray(pavilionRaw?.["contrib_by_tier"])
        ? (pavilionRaw["contrib_by_tier"] as unknown[]).map((n) => (typeof n === "number" ? n : 80))
        : [...DEFAULT_PAVILION_CONTRIB_BY_TIER];
      const pavilionRatio =
        typeof pavilionRaw?.["value_to_contrib_ratio"] === "number"
          ? pavilionRaw["value_to_contrib_ratio"]
          : DEFAULT_PAVILION_VALUE_RATIO;
      const standingByRank: Record<string, number> = { ...DEFAULT_PAVILION_STANDING_BY_RANK };
      const rawStMap = pavilionRaw?.["standing_by_rank"];
      if (rawStMap !== null && typeof rawStMap === "object") {
        for (const [rk, rv] of Object.entries(rawStMap as Record<string, unknown>)) {
          if (typeof rv === "number" && Number.isFinite(rv)) standingByRank[rk] = rv;
        }
      }
      const cpTiersRaw = (congPhapRaw as { tiers?: unknown } | null)?.tiers;
      const cpTierValues = Array.isArray(cpTiersRaw)
        ? cpTiersRaw.map((t, i) => {
            const v = typeof t === "object" && t !== null ? (t as Record<string, unknown>)["value"] : undefined;
            return typeof v === "number" && Number.isFinite(v)
              ? v
              : (DEFAULT_CONG_PHAP_TIER_VALUES[Math.min(DEFAULT_CONG_PHAP_TIER_VALUES.length - 1, i)] ?? 30);
          })
        : [...DEFAULT_CONG_PHAP_TIER_VALUES];

      const diagMap = new Map<string, { name: string; grade: number; minRealm: number; minSkill: number }>();
      const dObj = (diagramsRaw as { diagrams?: unknown } | null)?.diagrams;
      const dEntries: unknown[] = Array.isArray(dObj)
        ? dObj
        : dObj !== null && typeof dObj === "object"
          ? Object.entries(dObj as Record<string, unknown>).map(([k, v]) => ({ id: k, ...(v as object) }))
          : [];
      for (const raw of dEntries) {
        if (typeof raw !== "object" || raw === null) continue;
        const r = raw as Record<string, unknown>;
        const id = typeof r["id"] === "string" ? r["id"] : "";
        if (!id) continue;
        diagMap.set(id, {
          name: typeof r["name"] === "string" && r["name"].trim().length > 0 ? r["name"] : humanizeSlug(id),
          grade: typeof r["grade"] === "number" ? Math.max(0, Math.trunc(r["grade"])) : 0,
          minRealm: typeof r["realm_min"] === "number" ? Math.max(0, Math.trunc(r["realm_min"])) : 0,
          minSkill: typeof r["skill_min"] === "number" ? Math.max(0, Math.trunc(r["skill_min"])) : 0,
        });
      }

      const cpMap = new Map<string, { name: string; tier: number; roots: readonly string[] }>();
      const cpTemplates = (congPhapRaw as { templates?: unknown } | null)?.templates;
      if (Array.isArray(cpTemplates)) {
        for (const raw of cpTemplates) {
          if (typeof raw !== "object" || raw === null) continue;
          const r = raw as Record<string, unknown>;
          const id = typeof r["id"] === "string" ? r["id"] : "";
          if (!id) continue;
          const roots = Array.isArray(r["names"])
            ? r["names"].filter((n): n is string => typeof n === "string" && n.length > 0)
            : [];
          cpMap.set(id, {
            name: typeof r["name"] === "string" && r["name"].trim().length > 0 ? r["name"] : humanizeSlug(id),
            tier: typeof r["tier"] === "number" ? Math.max(0, Math.trunc(r["tier"])) : 0,
            roots,
          });
        }
      }

      const diagramsBySect: Record<string, readonly TeachingEntry[]> = {};
      for (const [k, v] of Object.entries(teaching.sects as Record<string, unknown>)) {
        if (!Array.isArray(v)) continue;
        diagramsBySect[k.toLowerCase()] = v
          .filter((row): row is Record<string, unknown> => typeof row === "object" && row !== null && typeof (row as Record<string, unknown>)["id"] === "string")
          .map((row) => {
            const id = String(row["id"]);
            const meta = diagMap.get(id);
            const grade = meta?.grade ?? 0;
            const reqRank = typeof row["rank"] === "string" ? row["rank"] : "ngoai_mon";
            const standingOverride = typeof row["standing"] === "number" ? row["standing"] : null;
            const reqStanding =
              standingOverride !== null
                ? standingOverride
                : (standingByRank[reqRank] ?? DEFAULT_PAVILION_STANDING_BY_RANK[reqRank] ?? 0);
            return {
              id,
              rank: reqRank,
              name: meta?.name ?? humanizeSlug(id),
              grade,
              costContrib: contribCosts[Math.min(contribCosts.length - 1, Math.max(0, grade))] ?? 60,
              reqStanding,
              minRealm: meta?.minRealm ?? 0,
              minSkill: meta?.minSkill ?? 0,
            };
          });
      }

      const congPhapBySect: Record<string, readonly SectCongPhapManualLike[]> = {};
      if (typeof teaching.cong_phap === "object" && teaching.cong_phap !== null) {
        for (const [k, v] of Object.entries(teaching.cong_phap as Record<string, unknown>)) {
          if (!Array.isArray(v)) continue;
          congPhapBySect[k.toLowerCase()] = v
            .filter((row): row is Record<string, unknown> => typeof row === "object" && row !== null && typeof (row as Record<string, unknown>)["id"] === "string")
            .map((row) => {
              const id = String(row["id"]);
              const meta = cpMap.get(id);
              const tier = meta?.tier ?? (typeof row["tier"] === "number" ? Math.max(0, Math.trunc(row["tier"])) : 0);
              const reqRank = typeof row["rank"] === "string" ? row["rank"] : "ngoai_mon";
              const contribOverride = typeof row["contribution"] === "number" ? row["contribution"] : null;
              const standingOverride = typeof row["standing"] === "number" ? row["standing"] : null;
              const quote = computePavilionManualQuote({
                tier,
                reqRank,
                contribOverride,
                standingOverride,
                contribByTier: pavilionContribByTier,
                tierValues: cpTierValues,
                valueToContribRatio: pavilionRatio,
                standingByRank,
              });
              return {
                manual_id: id,
                rank: reqRank,
                name: meta?.name ?? humanizeSlug(id),
                tier,
                cost_contrib: quote.contribCost,
                req_standing: quote.reqStanding,
                ...(meta !== undefined && meta.roots.length > 0 ? { roots: meta.roots } : {}),
              };
            });
        }
      }
      return { diagramsBySect, congPhapBySect };
    })
    .catch(() => {
      catalogPromise = null;
      return null;
    });
  catalogPromise = req;
  return req;
}

export interface SectTreasuryShopProps {
  readonly sectId: string;
  readonly sectKey: string;
  readonly isMember: boolean;
  readonly atSectHq: boolean;
  readonly playerRank?: string | null;
  readonly playerRankId?: string | null;
  readonly playerContrib?: number | null;
  readonly playerStanding?: number | null;
  readonly playerRealmIndex?: number | null;
  readonly playerFormationSkill?: number | null;
  readonly busy: boolean;
  readonly locked: boolean;
  readonly lang: UiLang;
  readonly treasuryShop?: readonly SectShopItemLike[];
  readonly congPhapManuals?: readonly SectCongPhapManualLike[];
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}

/** Scripture Pavilion diagrams + Cong Phap manuals (`sect_learn_manual`) and server Treasury Shop (strictly HQ-only, `RC15-8C-P1-04`). */
export function SectTreasuryShop({
  sectId,
  sectKey,
  isMember,
  atSectHq,
  playerRank = null,
  playerRankId = null,
  playerContrib = null,
  playerStanding = null,
  playerRealmIndex = null,
  playerFormationSkill = null,
  busy,
  locked,
  lang,
  treasuryShop,
  congPhapManuals,
  onRunAction,
}: SectTreasuryShopProps) {
  const [diagrams, setDiagrams] = useState<readonly TeachingEntry[]>([]);
  const [catalogCongPhap, setCatalogCongPhap] = useState<readonly SectCongPhapManualLike[]>([]);
  const [companionKind, setCompanionKind] = useState<"beast_egg" | "insect_brood">("beast_egg");
  const [loadFailed, setLoadFailed] = useState(false);

  useEffect(() => {
    let cancelled = false;
    setLoadFailed(false);
    void loadTeachingBundle().then((bundle) => {
      if (cancelled) return;
      if (bundle === null) {
        setLoadFailed(true);
        setDiagrams([]);
        setCatalogCongPhap([]);
        return;
      }
      const key = sectKey.toLowerCase();
      setDiagrams(bundle.diagramsBySect[key] ?? []);
      setCatalogCongPhap(bundle.congPhapBySect[key] ?? []);
    });
    return () => {
      cancelled = true;
    };
  }, [sectKey]);

  const effectiveManuals: readonly SectCongPhapManualLike[] =
    congPhapManuals !== undefined && congPhapManuals.length > 0 ? congPhapManuals : catalogCongPhap;
  const shopRows: readonly SectShopItemLike[] = treasuryShop ?? [];

  const blocked = busy || locked || !isMember || !atSectHq;
  const blockedTip = !isMember
    ? trSect(lang, "Join this sect to access the Scripture Pavilion and Treasury.", "Cần gia nhập tông môn này.", "须拜入本宗方可使用。")
    : !atSectHq
      ? trSect(lang, "Visit the sect HQ (not a branch hall) to study or buy from the treasury.", "Hãy tới tổng đàn tông môn (không phải phân đường) để học hoặc đổi bảo vật.", "须前往宗门总坛（非分堂）方可兑换或研习。")
      : undefined;

  const formatGateTip = (
    reason: ReturnType<typeof evaluatePavilionManualEligibility>["reason"],
    reqRank: string,
    reqContrib: number,
    reqStanding: number,
    minRealm = 0,
    minSkill = 0,
  ): string | undefined => {
    if (reason === "rank_too_low") return trSect(lang, `Requires ${formatSectRank(reqRank, lang)} rank.`, `Cần bậc ${formatSectRank(reqRank, lang)}.`, `须达${formatSectRank(reqRank, lang)}职阶。`);
    if (reason === "insufficient_contrib") return trSect(lang, `Requires ${reqContrib} contribution.`, `Cần ${reqContrib} cống hiến.`, `须 ${reqContrib} 贡献。`);
    if (reason === "insufficient_standing") return trSect(lang, `Requires ${reqStanding} standing.`, `Cần ${reqStanding} uy tín.`, `须 ${reqStanding} 声望。`);
    if (reason === "realm_too_low") return trSect(lang, `Requires ${formatRealm(minRealm, lang)}.`, `Cần cảnh giới ${formatRealm(minRealm, lang)}.`, `须达${formatRealm(minRealm, lang)}。`);
    if (reason === "skill_too_low") return trSect(lang, `Requires Formation Lv.${minSkill}.`, `Cần Trận Pháp cấp ${minSkill}.`, `须阵法${minSkill}级。`);
    return blockedTip;
  };

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 7 }}>
      {!atSectHq && isMember && (
        <div style={{ fontSize: "var(--ttd-text-xs)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }} data-testid="sect-shop-hq-notice">
          {blockedTip}
        </div>
      )}

      {/* Scripture Pavilion — Cultivation Manuals (`sect_learn_manual`) */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="sect-cong-phap-section">
        <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          {trSect(lang, "CULTIVATION MANUALS (CÔNG PHÁP)", "CÔNG PHÁP TRUYỀN THỪA", "传承功法")} ({effectiveManuals.length})
        </div>
        {loadFailed && effectiveManuals.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-delta-neg)" }}>
            {trSect(lang, "Failed to load sect teaching catalog.", "Không tải được danh mục truyền thừa.", "宗门传承目录载入失败。")}
          </div>
        ) : effectiveManuals.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trSect(lang, "No cultivation manuals cataloged for this sect.", "Chưa có công pháp truyền thừa.", "此宗暂无收录功法。")}
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            {effectiveManuals.map((cp) => {
              const reqStanding =
                cp.req_standing ??
                computePavilionManualQuote({ tier: cp.tier, reqRank: cp.rank }).reqStanding;
              const gate = evaluatePavilionManualEligibility({
                isMember,
                atSectHq,
                playerRank,
                playerRankId,
                playerContrib,
                playerStanding,
                reqRank: cp.rank,
                reqContrib: cp.cost_contrib,
                reqStanding,
              });
              const manualTip = !gate.allowed ? formatGateTip(gate.reason, cp.rank, cp.cost_contrib, reqStanding) : undefined;
              return (
                <div
                  key={cp.manual_id}
                  style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, padding: "4px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-recess)", fontSize: "var(--ttd-text-xs)" }}
                >
                  <div style={{ minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{cp.name}</div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {formatSectRank(cp.rank, lang)} · T{cp.tier} · {cp.cost_contrib} {trSect(lang, "contrib", "cống hiến", "贡献")}
                      {reqStanding > 0 ? ` · ${trSect(lang, `St≥${reqStanding}`, `Uy≥${reqStanding}`, `望≥${reqStanding}`)}` : ""}
                      {cp.roots !== undefined && cp.roots.length > 0 ? ` · ${cp.roots.map((r) => humanizeSlug(r)).join("/")}` : ""}
                    </div>
                  </div>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={blocked || !gate.allowed}
                    title={manualTip}
                    data-testid={`btn-sect-learn-manual-${cp.manual_id}`}
                    onClick={() =>
                      void onRunAction(() =>
                        dispatchWindowCommand({
                          kind: "sect_learn_manual",
                          manual_id: cp.manual_id,
                        }),
                      )
                    }
                  >
                    {trSect(lang, "Study", "Tu tập", "研习")}
                  </button>
                </div>
              );
            })}
          </div>
        )}
      </section>

      {/* Scripture Pavilion — Formation Diagrams (`learn_sect_diagram`) */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="sect-teaching-section">
        <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          {trSect(lang, "SCRIPTURE PAVILION (FORMATIONS)", "TÀNG KINH CÁC (TRẬN ĐỒ)", "藏经阁（阵图）")} ({diagrams.length})
        </div>
        {loadFailed ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-delta-neg)" }}>
            {trSect(lang, "Failed to load sect teaching catalog.", "Không tải được danh mục truyền thừa.", "宗门传承目录载入失败。")}
          </div>
        ) : diagrams.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }}>
            {trSect(lang, "No teaching diagrams cataloged for this sect.", "Chưa có trận đồ truyền thừa.", "此宗暂无收录阵图。")}
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            {diagrams.map((m) => {
              const gate = evaluatePavilionManualEligibility({
                isMember,
                atSectHq,
                playerRank,
                playerRankId,
                playerContrib,
                playerStanding,
                playerRealmIndex,
                playerSkillLevel: playerFormationSkill,
                reqRank: m.rank,
                reqContrib: m.costContrib,
                reqStanding: m.reqStanding,
                minRealm: m.minRealm,
                minSkill: m.minSkill,
              });
              const diagTip = !gate.allowed
                ? formatGateTip(gate.reason, m.rank, m.costContrib, m.reqStanding, m.minRealm, m.minSkill)
                : undefined;
              return (
                <div
                  key={m.id}
                  style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, padding: "4px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-recess)", fontSize: "var(--ttd-text-xs)" }}
                >
                  <div style={{ minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{m.name}</div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {formatSectRank(m.rank, lang)} · {m.costContrib} {trSect(lang, "contrib", "cống hiến", "贡献")}
                      {m.reqStanding > 0 ? ` · ${trSect(lang, `St≥${m.reqStanding}`, `Uy≥${m.reqStanding}`, `望≥${m.reqStanding}`)}` : ""}
                      {m.minRealm > 0 ? ` · ${formatRealm(m.minRealm, lang)}` : ""}
                      {m.minSkill > 0 ? ` · ${trSect(lang, `Form Lv.${m.minSkill}`, `Trận C${m.minSkill}`, `阵${m.minSkill}级`)}` : ""}
                    </div>
                  </div>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact"
                    disabled={blocked || !gate.allowed}
                    title={diagTip}
                    data-testid={`btn-sect-learn-${m.id}`}
                    onClick={() =>
                      void onRunAction(() =>
                        dispatchWindowCommand({
                          kind: "world_misc_op",
                          op: "learn_sect_diagram",
                          target_id: m.id,
                          aux_id: null,
                          flag: null,
                        }),
                      )
                    }
                  >
                    {trSect(lang, "Learn", "Học", "研习")}
                  </button>
                </div>
              );
            })}
          </div>
        )}
      </section>

      {/* Treasury Shop — server-emitted `treasury_shop` only (no fabricated diagram fallback) */}
      <section style={{ ...PANEL_CARD_STYLE, gap: 5 }} data-testid="sect-shop-section">
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center", flexWrap: "wrap", gap: 5, borderBottom: "1px solid var(--ttd-sepia-line)", paddingBottom: 3 }}>
          <span style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-small)", fontWeight: 700 }}>
            {trSect(lang, "SECT TREASURY SHOP", "BẢO KHỐ TÔNG MÔN", "宗门宝库")} ({shopRows.length})
          </span>
          <div style={{ display: "flex", alignItems: "center", gap: 4 }}>
            <select
              className="ttd-input"
              style={{ flex: "none", width: 118, fontSize: "var(--ttd-text-xs)", padding: "2px 4px" }}
              value={companionKind}
              disabled={blocked}
              aria-label={trSect(lang, "Starter companion kind", "Loại linh sủng nhập môn", "入门灵宠类型")}
              data-testid="sect-starter-companion-kind"
              onChange={(ev) => setCompanionKind(ev.currentTarget.value === "insect_brood" ? "insect_brood" : "beast_egg")}
            >
              <option value="beast_egg">{trSect(lang, "Beast Egg", "Trứng Linh Thú", "灵兽卵")}</option>
              <option value="insect_brood">{trSect(lang, "Insect Brood", "Ấu Trùng Linh", "灵虫卵")}</option>
            </select>
            <button
              type="button"
              className="ttd-btn ttd-btn-compact"
              disabled={blocked}
              title={blockedTip}
              data-testid="btn-sect-buy-starter-companion"
              onClick={() =>
                void onRunAction(() =>
                  dispatchWindowCommand({
                    kind: "world_misc_op",
                    op: "buy_sect_starter_companion",
                    target_id: sectId,
                    aux_id: companionKind,
                    flag: null,
                  }),
                )
              }
            >
              {trSect(lang, "Claim (50 LT)", "Nhận (50 LT)", "领取 (50 灵石)")}
            </button>
          </div>
        </div>
        {shopRows.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", fontStyle: "italic", color: "var(--ttd-ink-muted)" }} data-testid="sect-shop-empty">
            {trSect(
              lang,
              "No treasury shop items are currently stocked by the server for this sect.",
              "Máy chủ hiện chưa niêm yết vật phẩm bảo khố cho tông môn này.",
              "服务器当前未为此宗门提供宝库兑换库存。",
            )}
          </div>
        ) : (
          <div style={{ display: "grid", gridTemplateColumns: "repeat(2, minmax(0, 1fr))", gap: 5 }}>
            {shopRows.map((item) => {
              const outOfStock = item.stock !== null && item.stock !== undefined && item.stock <= 0;
              const gate = evaluatePavilionManualEligibility({
                isMember,
                atSectHq,
                playerRank,
                playerRankId,
                playerContrib,
                playerStanding,
                playerRealmIndex,
                reqRank: item.min_rank,
                reqContrib: item.cost_contrib,
                reqStanding: 0,
                ...(item.min_realm !== undefined ? { minRealm: item.min_realm } : {}),
              });
              const shopTip = !gate.allowed
                ? formatGateTip(gate.reason, item.min_rank, item.cost_contrib, 0, item.min_realm ?? 0)
                : blockedTip;
              return (
                <div
                  key={item.item_id}
                  style={{ display: "flex", alignItems: "center", gap: 6, padding: "4px 6px", borderRadius: 3, border: "1px solid var(--ttd-parchment-border)", backgroundColor: "var(--ttd-parchment-light)", fontSize: "var(--ttd-text-xs)" }}
                >
                  <img src="/assets/icons/items/diagram_manual.png" alt="" width={22} height={22} style={{ objectFit: "contain", flexShrink: 0 }} />
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                      {item.name}
                    </div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
                      {formatLt(item.cost_lt)} · {item.cost_contrib} {trSect(lang, "contrib", "cống hiến", "贡献")} · {formatSectRank(item.min_rank, lang)}
                      {item.stock !== null && item.stock !== undefined ? ` · ×${item.stock}` : ""}
                    </div>
                  </div>
                  <button
                    type="button"
                    className="ttd-btn ttd-btn-compact ttd-btn-active"
                    disabled={blocked || outOfStock || !gate.allowed}
                    title={shopTip}
                    data-testid={`btn-sect-buy-${item.item_id}`}
                    onClick={() =>
                      void onRunAction(() =>
                        dispatchWindowCommand({ kind: "sect_buy_item", item_id: item.item_id, qty: 1 }),
                      )
                    }
                  >
                    {trSect(lang, "Buy", "Đổi", "兑换")}
                  </button>
                </div>
              );
            })}
          </div>
        )}
      </section>
    </div>
  );
}
