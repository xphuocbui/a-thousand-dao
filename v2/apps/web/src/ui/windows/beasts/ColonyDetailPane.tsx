/**
 * V1-faithful 4-inset Insect Colony detail inspector (`BST-10`, audit #36):
 * Adds Sovereign / Pack Resonance / Heirloom badges, `dormant` grace & wake fee,
 * `diet_credit / diet_credit_cap`, `rare_aged_skipped_count` warning, `Swarm Share /
 * Split / Payload`, `PayloadSuppressedWarning`, and `Pin to Outliner`.
 */

import type { CSSProperties, ReactNode } from "react";
import { formatLt, formatNum, formatRealm, humanizeSlug, uiText, type UiLang } from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { formatColonyRealmSuffix, getColonyEvolveMinCount, resolveInsectIcon, type ExtendedColonyDto } from "./beasts_logic.js";

export interface ColonyDetailPaneProps {
  readonly colony: ExtendedColonyDto;
  readonly pinned?: boolean;
  readonly deployCount: number;
  readonly lang: UiLang;
  readonly busy?: boolean;
  readonly onPin?: () => void;
  readonly careSlot: ReactNode;
  readonly deploySlot: ReactNode;
  readonly actionsSlot: ReactNode;
}

const INSET_STYLE: CSSProperties = { display: "flex", flexDirection: "column", gap: 8, padding: "8px 10px" };
const INSET_TITLE_STYLE: CSSProperties = { fontSize: "var(--ttd-text-compact)", fontWeight: 700, textTransform: "uppercase", letterSpacing: "0.04em", color: "var(--ttd-ink-dark)" };
const BADGE_STYLE: CSSProperties = { display: "inline-flex", alignItems: "center", gap: 4, padding: "1px 6px", borderRadius: 2, border: "1px solid var(--ttd-brass-bright)", color: "var(--ttd-gold-tab)", fontSize: "var(--ttd-text-xs)", fontWeight: 600 };

/** 4-inset right-hand inspector for the currently selected Insect Colony. */
export function ColonyDetailPane({
  colony, pinned = false, deployCount, lang, busy = false, onPin, careSlot, deploySlot, actionsSlot,
}: ColonyDetailPaneProps) {
  const evolveTarget = getColonyEvolveMinCount(colony.realm_index ?? 0);
  const swarmPct = evolveTarget === null ? 100 : Math.max(0, Math.min(100, (colony.population / evolveTarget) * 100));
  const nDeployMin = colony.n_deploy_min ?? 5;
  const payloadSuppressed = deployCount > 0 && deployCount < nDeployMin;
  const rareSkipped = colony.rare_aged_skipped_count ?? 0;
  const dietCredit = colony.diet_credit ?? 0;
  const dietCap = colony.diet_credit_cap ?? 0;
  const wakeFee = colony.wake_fee_lt ?? 0;
  const graceSeasons = colony.dormant_grace_seasons ?? 0;

  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 10, minWidth: 0 }} data-testid={`colony-detail-${colony.colony_id}`}>
      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={{ display: "flex", justifyContent: "space-between", alignItems: "center" }}>
          <div style={INSET_TITLE_STYLE}>{uiText(lang, "Selected Colony", "Trùng Bầy Đang Chọn", "已选虫群")}</div>
          {onPin && (
            <button type="button" className="ttd-wood-btn" disabled={busy} data-testid={`btn-colony-pin-outliner-${colony.colony_id}`} onClick={onPin} style={{ padding: "2px 8px", fontSize: "var(--ttd-text-xs)" }}>
              <img src="/assets/icons/ui/status_star.png" alt="" aria-hidden="true" width={12} height={12} style={{ objectFit: "contain" }} />
              {pinned ? uiText(lang, "Pinned to Outliner", "Đã ghim Outliner", "已置顶") : uiText(lang, "Pin to Outliner", "Ghim vào Outliner", "置顶到侧栏")}
            </button>
          )}
        </div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        <div style={{ display: "flex", gap: 12, alignItems: "center" }}>
          <div style={{ width: 64, height: 64, borderRadius: 2, flexShrink: 0, border: `2px solid ${colony.sovereign ? "var(--ttd-brass-bright)" : "var(--ttd-brass-dim)"}`, backgroundColor: "var(--ttd-lacquer-deep)", display: "inline-flex", alignItems: "center", justifyContent: "center", overflow: "hidden" }}>
            <img src={resolveInsectIcon(colony.species)} alt={colony.name} width={54} height={54} decoding="sync" style={{ width: 54, height: 54, objectFit: "contain" }} />
          </div>
          <div style={{ flex: 1, minWidth: 0, display: "flex", flexDirection: "column", gap: 4 }}>
            <h3 style={{ margin: 0, fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-heading)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>{colony.name}</h3>
            <div style={{ display: "flex", flexWrap: "wrap", gap: 4 }}>
              {colony.sovereign && <span style={{ ...BADGE_STYLE, backgroundColor: "var(--ttd-codex-seen-bg)" }} data-testid={`colony-badge-sovereign-${colony.colony_id}`}>{uiText(lang, "Sovereign", "Trùng Vương", "虫王")}</span>}
              {colony.pack_resonance && <span style={{ ...BADGE_STYLE, backgroundColor: "var(--ttd-codex-known-bg)" }}>{uiText(lang, "Pack Resonance", "Cộng Hưởng Bầy", "群落共鸣")}</span>}
              {colony.heirloom_locked && <span style={{ ...BADGE_STYLE, backgroundColor: "var(--ttd-lacquer-bg)" }} data-testid={`colony-badge-heirloom-${colony.colony_id}`}>{uiText(lang, "Heirloom Locked", "Khóa Gia Truyền", "祖传封印")}</span>}
            </div>
            <div style={{ fontSize: "var(--ttd-text-small)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
              {humanizeSlug(colony.species)}
              {formatColonyRealmSuffix(colony.realm_index ?? null, (idx) => formatRealm(idx, lang))}
              {" · "}{formatNum(colony.population, 0)} {uiText(lang, "swarm", "cá thể", "只")}
            </div>
          </div>
        </div>
      </section>

      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>{uiText(lang, "Care & Upkeep", "Chăm Sóc & Duy Trì", "照料与供养")}</div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        {colony.heirloom_locked && (
          <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-cinnabar)", fontWeight: 600 }}>
            {uiText(lang, `Heirloom dormant: requires ${colony.heirloom_req_realm_name ?? "higher realm"} to awaken.`, `Trùng gia truyền ngủ đông: cần ${colony.heirloom_req_realm_name ?? "cảnh giới cao hơn"}.`, `祖传休眠：需达到 ${colony.heirloom_req_realm_name ?? "更高境界"} 方可唤醒。`)}
          </div>
        )}
        {careSlot}
        <div style={{ display: "flex", flexWrap: "wrap", gap: 8, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
          {colony.mode.toLowerCase() === "dormant" && (
            <span data-testid={`colony-dormant-meta-${colony.colony_id}`}>
              {uiText(lang, `Dormant grace: ${graceSeasons}s · Wake fee: ${formatLt(wakeFee)}`, `Ân hạn ngủ đông: ${graceSeasons} mùa · Phí đánh thức: ${formatLt(wakeFee)}`, `休眠宽限：${graceSeasons} 季 · 唤醒费：${formatLt(wakeFee)}`)}
            </span>
          )}
          {(dietCap > 0 || dietCredit > 0) && (
            <span data-testid={`colony-diet-credit-${colony.colony_id}`}>
              {uiText(lang, `Diet Credit: ${formatNum(dietCredit, 0)} / ${formatNum(dietCap, 0)}`, `Tích lũy thức ăn: ${formatNum(dietCredit, 0)} / ${formatNum(dietCap, 0)}`, `食补储蓄：${formatNum(dietCredit, 0)} / ${formatNum(dietCap, 0)}`)}
            </span>
          )}
          {colony.coverage_state === "shortfall" && (
            <span style={{ color: "var(--ttd-cinnabar)", fontWeight: 700 }}>
              {uiText(lang, "Shortfall — hunger shock & swarm backlash risk!", "Thiếu thức ăn — nguy cơ phản phệ!", "供养不足——面临反噬风险！")}
            </span>
          )}
        </div>
        {rareSkipped > 0 && (
          <div data-testid={`colony-rare-skipped-${colony.colony_id}`} style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-amber-paper)", fontWeight: 600 }}>
            {uiText(lang, `Skipped ${rareSkipped} rare/aged item(s) (auto-feed guard active).`, `Đã bỏ qua ${rareSkipped} vật phẩm quý/lâu năm (bảo vệ tự động).`, `已跳过 ${rareSkipped} 件珍稀/年份材料（自动保护生效）。`)}
          </div>
        )}
      </section>

      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>{uiText(lang, "Swarm Deployment", "Triển Khai Trùng Bầy", "虫群部署")}</div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        <div style={{ display: "flex", justifyContent: "space-between", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
          <span>{uiText(lang, "Swarm Progress", "Tiến độ bầy trùng", "虫群规模进度")}</span>
          <span>{formatNum(colony.population, 0)}{evolveTarget !== null ? ` / ${formatNum(evolveTarget, 0)}` : ` (${uiText(lang, "Max Tier", "Cấp tối đa", "满阶")})`}</span>
        </div>
        <div className="ttd-kit-bar-trough" style={{ height: 8 }}><div style={{ width: `${swarmPct}%`, height: "100%", backgroundColor: "var(--ttd-brass-bright)" }} /></div>
        {deploySlot}
        <div data-testid={`colony-share-meta-${colony.colony_id}`} style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", fontVariantNumeric: "tabular-nums" }}>
          {uiText(
            lang,
            `Swarm Share: ${Math.round(colony.swarm_share_pct ?? 0)}% · Split: ×${(colony.colony_split_mult ?? 1).toFixed(2)} · Payload: ×${(colony.payload_scale ?? (payloadSuppressed ? 0 : 1)).toFixed(2)}`,
            `Chiến lực chia sẻ: ${Math.round(colony.swarm_share_pct ?? 0)}% · Phân tách: ×${(colony.colony_split_mult ?? 1).toFixed(2)} · Hiệu ứng: ×${(colony.payload_scale ?? (payloadSuppressed ? 0 : 1)).toFixed(2)}`,
            `虫群占比：${Math.round(colony.swarm_share_pct ?? 0)}% · 分群系数：×${(colony.colony_split_mult ?? 1).toFixed(2)} · 效果倍率：×${(colony.payload_scale ?? (payloadSuppressed ? 0 : 1)).toFixed(2)}`,
          )}
        </div>
        {payloadSuppressed && (
          <div data-testid={`payload-suppressed-warning-${colony.colony_id}`} style={{ padding: "4px 8px", borderRadius: 2, border: "1px solid var(--ttd-cinnabar)", backgroundColor: "var(--ttd-parchment-base)", color: "var(--ttd-cinnabar)", fontSize: "var(--ttd-text-xs)", fontWeight: 700 }}>
            {uiText(lang, `Deploy (${deployCount}) is below Min (${nDeployMin}) — status-effect payload suppressed!`, `Triển khai (${deployCount}) dưới tối thiểu (${nDeployMin}) — hiệu ứng bị vô hiệu!`, `出战数量（${deployCount}）低于最低要求（${nDeployMin}）——状态效果被压制！`)}
          </div>
        )}
      </section>

      <section className="ttd-v1-inset" style={INSET_STYLE}>
        <div style={INSET_TITLE_STYLE}>{uiText(lang, "Colony Actions", "Thao Tác Trùng Bầy", "虫群操作")}</div>
        <hr aria-hidden="true" style={FILIGREE_RULE_STYLE} />
        {actionsSlot}
      </section>
    </div>
  );
}
