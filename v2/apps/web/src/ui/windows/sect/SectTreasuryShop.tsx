/**
 * Sect Scripture Pavilion (`learn_sect_diagram` & `sect_learn_manual`) and data-driven
 * Treasury Shop (`sect_buy_item`) panels rendered inside the Sect `Treasury & Works` tab.
 *
 * Includes member Rank / Contribution / Standing pills, current-vs-required gate tooltips,
 * `resolveItemIcon` treasury art with `decoding="sync"` & `onError` fallbacks, and rich
 * Rosewood hover tooltips (`W21-10-03`, `W21-10-11`, `W21-10-12`).
 *
 * Strictly zero raw `#hex` literals — uses CSS custom properties from `rosewood.css`.
 */

import { useEffect, useState } from "react";
import { PANEL_CARD_STYLE } from "../../components/panel_styles.js";
import {
  SpiritStoneAmount,
  dispatchWindowCommand,
  formatNum,
  formatRealm,
  humanizeSlug,
  resolveItemIcon,
  warmImageUrls,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  computePavilionManualQuote,
  evaluatePavilionManualEligibility,
  formatSectRank,
  trSect,
} from "./sect_helpers.js";
import { evaluateTreasuryBuyGate, type TreasuryBuyGateReason } from "./sect_gates.js";
import {
  loadTeachingBundle,
  type SectCongPhapManualLike,
  type TeachingEntry,
} from "./sect_teaching_loader.js";

export type { SectCongPhapManualLike };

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

const ROOT_ELEMENT_LABELS: Readonly<Record<string, string>> = {
  kim: "Kim", moc: "Mộc", thuy: "Thủy", hoa: "Hỏa", tho: "Thổ", bang: "Băng",
  phong: "Phong", quang: "Quang", loi: "Lôi", am: "Ám", hu_khong: "Hư Không", hon_don: "Hỗn Độn", huyet: "Huyết",
};
const formatRootElement = (slug: string): string => ROOT_ELEMENT_LABELS[slug.trim().toLowerCase()] ?? humanizeSlug(slug);

function inferShopItemKind(itemId: string, name: string): string {
  const hay = `${itemId} ${name}`.toLowerCase();
  if (hay.includes("pill") || hay.includes("dan") || hay.includes("đan")) return "pill";
  if (hay.includes("talisman") || hay.includes("phu") || hay.includes("phù")) return "talisman";
  if (hay.includes("herb") || hay.includes("thao") || hay.includes("thảo") || hay.includes("sam") || hay.includes("lien")) return "herb";
  if (hay.includes("diagram") || hay.includes("tran") || hay.includes("trận")) return "diagram_manual";
  if (hay.includes("manual") || hay.includes("cong_phap") || hay.includes("quyet") || hay.includes("quyết")) return "cong_phap";
  if (hay.includes("sword") || hay.includes("kiem") || hay.includes("kiếm") || hay.includes("robe") || hay.includes("artifact")) return "artifact";
  if (hay.includes("egg") || hay.includes("trung") || hay.includes("trứng")) return "beast_egg";
  if (hay.includes("ore") || hay.includes("thiet") || hay.includes("thiết") || hay.includes("ngoc") || hay.includes("ngọc")) return "material";
  return "artifact";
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
  readonly playerBalanceLt?: number | null;
  readonly busy: boolean;
  readonly locked: boolean;
  readonly lang: UiLang;
  readonly treasuryShop?: readonly SectShopItemLike[];
  readonly congPhapManuals?: readonly SectCongPhapManualLike[];
  readonly onRunAction: (fn: () => Promise<WindowCommandResult>) => Promise<void>;
}

/** Scripture Pavilion diagrams + Cong Phap manuals (`sect_learn_manual`) and server Treasury Shop. */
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
  playerBalanceLt = null,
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
  const [hoveredKey, setHoveredKey] = useState<string | null>(null);
  const [brokenIcons, setBrokenIcons] = useState<ReadonlySet<string>>(() => new Set());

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

  useEffect(() => {
    const urls = shopRows.map((item) =>
      resolveItemIcon(item.item_id, inferShopItemKind(item.item_id, item.name)),
    );
    urls.push("/assets/icons/items/diagram_manual.png");
    warmImageUrls(urls);
  }, [shopRows]);

  const blocked = busy || locked || !isMember || !atSectHq;
  const blockedTip = !isMember
    ? trSect(lang, "Join this sect to access the Scripture Pavilion and Treasury.", "Cần gia nhập tông môn này.", "须拜入本宗方可使用。")
    : !atSectHq
      ? trSect(lang, "Visit the sect HQ (not a branch hall) to study or buy from the treasury.", "Hãy tới tổng đàn tông môn (không phải phân đường) để học hoặc đổi bảo vật.", "须前往宗门总坛（非分堂）方可兑换或研习。")
      : undefined;

  const formatGateTip = (
    reason: TreasuryBuyGateReason,
    reqRank: string,
    reqContrib: number,
    reqStanding: number,
    minRealm = 0,
    minSkill = 0,
    costLt = 0,
  ): string | undefined => {
    if (reason === "rank_too_low") {
      return trSect(lang, `Requires ${formatSectRank(reqRank, lang)} (current: ${formatSectRank(playerRank, lang)}).`, `Cần bậc ${formatSectRank(reqRank, lang)} (hiện tại: ${formatSectRank(playerRank, lang)}).`, `须达${formatSectRank(reqRank, lang)}（当前：${formatSectRank(playerRank, lang)}）。`);
    }
    if (reason === "insufficient_contrib") {
      return trSect(lang, `Requires ${formatNum(reqContrib, 0)} contribution (current: ${formatNum(playerContrib ?? 0, 0)}).`, `Cần ${formatNum(reqContrib, 0)} cống hiến (hiện tại: ${formatNum(playerContrib ?? 0, 0)}).`, `须 ${formatNum(reqContrib, 0)} 贡献（当前：${formatNum(playerContrib ?? 0, 0)}）。`);
    }
    if (reason === "insufficient_standing") {
      return trSect(lang, `Requires ${formatNum(reqStanding, 0)} standing (current: ${formatNum(playerStanding ?? 0, 0)}).`, `Cần ${formatNum(reqStanding, 0)} uy tín (hiện tại: ${formatNum(playerStanding ?? 0, 0)}).`, `须 ${formatNum(reqStanding, 0)} 声望（当前：${formatNum(playerStanding ?? 0, 0)}）。`);
    }
    if (reason === "realm_too_low") {
      return trSect(lang, `Requires ${formatRealm(minRealm, lang)} (current: ${formatRealm(playerRealmIndex ?? 0, lang)}).`, `Cần ${formatRealm(minRealm, lang)} (hiện tại: ${formatRealm(playerRealmIndex ?? 0, lang)}).`, `须达${formatRealm(minRealm, lang)}（当前：${formatRealm(playerRealmIndex ?? 0, lang)}）。`);
    }
    if (reason === "skill_too_low") {
      return trSect(lang, `Requires Formation Lv.${minSkill} (current: Lv.${formatNum(playerFormationSkill ?? 0, 0)}).`, `Cần Trận Pháp cấp ${minSkill} (hiện tại: C${formatNum(playerFormationSkill ?? 0, 0)}).`, `须阵法${minSkill}级（当前：${formatNum(playerFormationSkill ?? 0, 0)}级）。`);
    }
    if (reason === "insufficient_stones") {
      return trSect(lang, `Requires ${formatNum(costLt, 0)} LT (purse: ${formatNum(playerBalanceLt ?? 0, 0)} LT).`, `Cần ${formatNum(costLt, 0)} LT (túi: ${formatNum(playerBalanceLt ?? 0, 0)} LT).`, `须 ${formatNum(costLt, 0)} 灵石（持有：${formatNum(playerBalanceLt ?? 0, 0)}）。`);
    }
    return blockedTip;
  };

  const makeTip = (key: string, title: string, body: string | undefined) =>
    createTooltipTriggerProps<HTMLSpanElement>({
      entityKey: key,
      disabled: body === undefined,
      placement: "top-left",
      inlineFallback: body !== undefined ? buildInlineTooltip(key, title, body) : undefined,
    });

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 7 }}>
      {/* Member Rank / Contribution / Standing pills (`W21-10-03`) */}
      {isMember && (
        <div
          data-testid="sect-works-member-strip"
          style={{
            display: "flex",
            flexWrap: "wrap",
            alignItems: "center",
            gap: 8,
            padding: "5px 9px",
            borderRadius: 2,
            border: "1px solid var(--ttd-brass-dim)",
            backgroundColor: "var(--ttd-parchment-well)",
            fontSize: "var(--ttd-text-xs)",
            fontVariantNumeric: "tabular-nums",
          }}
        >
          <span>
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{trSect(lang, "Rank:", "Chức vị:", "职阶：")}</strong>{" "}
            {formatSectRank(playerRankId ?? playerRank, lang)}
          </span>
          <span>
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{trSect(lang, "Contribution:", "Cống hiến:", "贡献：")}</strong>{" "}
            {formatNum(playerContrib ?? 0, 0)}
          </span>
          <span>
            <strong style={{ color: "var(--ttd-ink-gilt)" }}>{trSect(lang, "Standing:", "Uy tín:", "声望：")}</strong>{" "}
            {formatNum(playerStanding ?? 0, 0)}
          </span>
        </div>
      )}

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
              const rowKey = `cp:${cp.manual_id}`;
              const isHovered = hoveredKey === rowKey;
              return (
                <div
                  key={cp.manual_id}
                  onMouseEnter={() => setHoveredKey(rowKey)}
                  onMouseLeave={() => setHoveredKey((prev) => (prev === rowKey ? null : prev))}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 6,
                    padding: "4px 6px",
                    borderRadius: 3,
                    border: isHovered ? "1px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                    backgroundColor: isHovered ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-recess)",
                    fontSize: "var(--ttd-text-xs)",
                    transition: "background-color 110ms ease, border-color 110ms ease",
                  }}
                >
                  <div style={{ minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{cp.name}</div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {formatSectRank(cp.rank, lang)} · T{cp.tier} · {cp.cost_contrib} {trSect(lang, "contrib", "cống hiến", "贡献")}
                      {reqStanding > 0 ? ` · ${trSect(lang, `Standing ≥ ${reqStanding}`, `Uy tín ≥ ${reqStanding}`, `声望 ≥ ${reqStanding}`)}` : ""}
                      {cp.roots !== undefined && cp.roots.length > 0 ? ` · ${cp.roots.map((r) => formatRootElement(r)).join("/")}` : ""}
                    </div>
                  </div>
                  <span style={{ display: "inline-flex" }} {...makeTip(`ui:sect:cp:${cp.manual_id}`, cp.name, manualTip)}>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={blocked || !gate.allowed}
                      data-testid={`btn-sect-learn-manual-${cp.manual_id}`}
                      onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "sect_learn_manual", manual_id: cp.manual_id }))}
                    >
                      {trSect(lang, "Study", "Tu tập", "研习")}
                    </button>
                  </span>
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
              const rowKey = `dg:${m.id}`;
              const isHovered = hoveredKey === rowKey;
              return (
                <div
                  key={m.id}
                  onMouseEnter={() => setHoveredKey(rowKey)}
                  onMouseLeave={() => setHoveredKey((prev) => (prev === rowKey ? null : prev))}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    justifyContent: "space-between",
                    gap: 6,
                    padding: "4px 6px",
                    borderRadius: 3,
                    border: isHovered ? "1px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                    backgroundColor: isHovered ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-recess)",
                    fontSize: "var(--ttd-text-xs)",
                    transition: "background-color 110ms ease, border-color 110ms ease",
                  }}
                >
                  <div style={{ minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>{m.name}</div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {formatSectRank(m.rank, lang)} · {m.costContrib} {trSect(lang, "contrib", "cống hiến", "贡献")}
                      {m.reqStanding > 0 ? ` · ${trSect(lang, `Standing ≥ ${m.reqStanding}`, `Uy tín ≥ ${m.reqStanding}`, `声望 ≥ ${m.reqStanding}`)}` : ""}
                      {m.minRealm > 0 ? ` · ${formatRealm(m.minRealm, lang)}` : ""}
                      {m.minSkill > 0 ? ` · ${trSect(lang, `Form Lv.${m.minSkill}`, `Trận C${m.minSkill}`, `阵${m.minSkill}级`)}` : ""}
                    </div>
                  </div>
                  <span style={{ display: "inline-flex" }} {...makeTip(`ui:sect:dg:${m.id}`, m.name, diagTip)}>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact"
                      disabled={blocked || !gate.allowed}
                      data-testid={`btn-sect-learn-${m.id}`}
                      onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "world_misc_op", op: "learn_sect_diagram", target_id: m.id, aux_id: null, flag: null }))}
                    >
                      {trSect(lang, "Learn", "Học", "研习")}
                    </button>
                  </span>
                </div>
              );
            })}
          </div>
        )}
      </section>

      {/* Treasury Shop — icons resolved via `resolveItemIcon` (`W21-10-11`) */}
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
            <span style={{ display: "inline-flex" }} {...makeTip("ui:sect:starter_companion", trSect(lang, "Starter Companion", "Linh Sủng Nhập Môn", "入门灵宠"), blockedTip)}>
              <button
                type="button"
                className="ttd-btn ttd-btn-compact"
                disabled={blocked}
                data-testid="btn-sect-buy-starter-companion"
                onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "world_misc_op", op: "buy_sect_starter_companion", target_id: sectId, aux_id: companionKind, flag: null }))}
              >
                {trSect(lang, "Claim (50 LT)", "Nhận (50 LT)", "领取 (50 灵石)")}
              </button>
            </span>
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
              const gate = evaluateTreasuryBuyGate({
                isMember,
                atSectHq,
                playerRank,
                playerRankId,
                playerContrib,
                playerStanding,
                playerRealmIndex,
                playerFormationSkill,
                playerBalanceLt,
                minRank: item.min_rank,
                costContrib: item.cost_contrib,
                costLt: item.cost_lt,
                ...(item.min_realm !== undefined ? { minRealm: item.min_realm } : {}),
                ...(item.min_skill !== undefined ? { minSkill: item.min_skill } : {}),
              });
              const shopTip = !gate.allowed
                ? formatGateTip(gate.reason, item.min_rank, item.cost_contrib, 0, item.min_realm ?? 0, item.min_skill ?? 0, item.cost_lt)
                : blockedTip;
              const iconBroken = brokenIcons.has(item.item_id);
              const iconUrl = iconBroken
                ? "/assets/icons/items/diagram_manual.png"
                : resolveItemIcon(item.item_id, inferShopItemKind(item.item_id, item.name));
              const rowKey = `sh:${item.item_id}`;
              const isHovered = hoveredKey === rowKey;
              return (
                <div
                  key={item.item_id}
                  onMouseEnter={() => setHoveredKey(rowKey)}
                  onMouseLeave={() => setHoveredKey((prev) => (prev === rowKey ? null : prev))}
                  style={{
                    display: "flex",
                    alignItems: "center",
                    gap: 6,
                    padding: "4px 6px",
                    borderRadius: 3,
                    border: isHovered ? "1px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                    backgroundColor: isHovered ? "var(--ttd-row-paper-sel)" : "var(--ttd-parchment-light)",
                    fontSize: "var(--ttd-text-xs)",
                    transition: "background-color 110ms ease, border-color 110ms ease",
                  }}
                >
                  <img
                    src={iconUrl}
                    alt=""
                    width={24}
                    height={24}
                    decoding="sync"
                    onError={() => {
                      if (!iconBroken) {
                        setBrokenIcons((prev) => {
                          const next = new Set(prev);
                          next.add(item.item_id);
                          return next;
                        });
                      }
                    }}
                    style={{ objectFit: "contain", flexShrink: 0 }}
                  />
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <div style={{ fontWeight: 700, overflow: "hidden", textOverflow: "ellipsis", whiteSpace: "nowrap" }}>
                      {item.name}
                    </div>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums", display: "flex", flexWrap: "wrap", alignItems: "center", gap: 4 }}>
                      <SpiritStoneAmount amount={item.cost_lt} size={14} mode="icon" />
                      <span>· {item.cost_contrib} {trSect(lang, "contrib", "cống hiến", "贡献")} · {formatSectRank(item.min_rank, lang)}</span>
                      {item.stock !== null && item.stock !== undefined ? <span>· ×{item.stock}</span> : null}
                    </div>
                  </div>
                  <span style={{ display: "inline-flex" }} {...makeTip(`ui:sect:shop:${item.item_id}`, item.name, shopTip)}>
                    <button
                      type="button"
                      className="ttd-btn ttd-btn-compact ttd-btn-active"
                      disabled={blocked || outOfStock || !gate.allowed}
                      data-testid={`btn-sect-buy-${item.item_id}`}
                      onClick={() => void onRunAction(() => dispatchWindowCommand({ kind: "sect_buy_item", item_id: item.item_id, qty: 1 }))}
                    >
                      {trSect(lang, "Buy", "Đổi", "兑换")}
                    </button>
                  </span>
                </div>
              );
            })}
          </div>
        )}
      </section>
    </div>
  );
}
