/**
 * `Fate & life` tab for the Character Window matching v1 `character_window.gd:8241-8600` (`T-031`):
 * - Consumes authoritative typed `CharacterFateDto` (`perks`, `edge`, `tribulation`) directly.
 * - Left column `FATE`: Origin, Background, Birth Mode (`Thiên Định` vs `Tự Định`),
 *   Destiny Perk cards (dark-rosewood plaque + medallion + description + effect lines),
 *   Protagonist Edge (`gate_bonus_pp`, `co_duyen_left` / `co_duyen_limit` / `co_duyen_used`),
 *   Heavenly Tribulation Preview (`step_name`, waves, boss pool, escape art, pending reward CTA),
 *   Tribulation tempered buffs, and Renown.
 * - Right column `LIFESPAN`: Unified `Math.floor` lifespan readout matching `TopHudBar`,
 *   Jade -> Gold -> Cinnabar meridian gradient bar, `BreakdownTable`, and longevity ladder (`120..2000y`).
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl` literals, zero `as any`, zero raw `checkmarks`, pure LF.
 */

import { useEffect, useRef, useState } from "react";
import type { CharacterView } from "@ttd/bridge-types";
import { formatNum, getWindowL10n, humanizeSlug, navigateToWindow, type UiLang } from "../../components/index.js";
import { BreakdownTable } from "../../tooltip/BreakdownTable.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { computeFlooredLifespanMetrics, useContainerWidth } from "./character_display_helpers.js";
import { resolveCharacterFateModel, resolveFateLadderCols, resolveFatePerkEmblemIcon } from "./character_fate_helpers.js";
import {
  formatCharRealm,
  getCachedRealmLadderSpecs,
  getRealmLongevityCap,
  loadRealmLadderSpecs,
  realmIconUrl,
  trChar,
  type RealmLadderSpec,
} from "./character_helpers.js";
import {
  CHAR_GROUND_STYLE,
  CHAR_INSET_STYLE,
  CHAR_SUBHEAD_STYLE,
  CHAR_TILE_STYLE,
  charGaugeTroughStyle,
  charRealmCrestSocketStyle,
} from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";

export function CharacterFateTab({
  data,
  lang,
}: {
  readonly data: CharacterView;
  readonly lang: UiLang;
}) {
  const rootRef = useRef<HTMLDivElement | null>(null);
  const containerWidth = useContainerWidth(rootRef);
  const [realmSpecs, setRealmSpecs] = useState<readonly RealmLadderSpec[] | null>(() =>
    getCachedRealmLadderSpecs(),
  );

  useEffect(() => {
    if (realmSpecs !== null) return undefined;
    let cancelled = false;
    void loadRealmLadderSpecs().then((loaded) => {
      if (!cancelled) setRealmSpecs(loaded);
    });
    return () => {
      cancelled = true;
    };
  }, [realmSpecs]);

  const model = resolveCharacterFateModel(data, lang);
  const renownText =
    model.renown !== null && model.renown !== undefined && String(model.renown).trim().length > 0
      ? typeof model.renown === "number"
        ? formatNum(model.renown, 0)
        : String(model.renown)
      : "—";

  const life = computeFlooredLifespanMetrics(data.age, data.lifespan_max);
  const nextRealmIdx = Math.min(4, Math.max(0, data.realm_index + 1));
  const currentCap = getRealmLongevityCap(realmSpecs, data.realm_index);
  const nextCap = getRealmLongevityCap(realmSpecs, nextRealmIdx);
  const capGain = Math.max(0, nextCap - currentCap);
  const lifespanStatRow = data.stats.find((s) => s.key === "lifespan_max" || s.key === "lifespan");

  const isStacked = containerWidth > 0 && containerWidth < 660;
  const ladderCols = resolveFateLadderCols(containerWidth, isStacked);

  const tierBg =
    life.remainingPct <= 15
      ? "var(--ttd-danger-high-bg)"
      : life.remainingPct <= 40
        ? "var(--ttd-danger-mid-bg)"
        : "var(--ttd-danger-low-bg)";
  const tierFg =
    life.remainingPct <= 15
      ? "var(--ttd-danger-high-fg)"
      : life.remainingPct <= 40
        ? "var(--ttd-danger-mid-fg)"
        : "var(--ttd-danger-low-fg)";

  const trib = model.tribulation;

  return (
    <div ref={rootRef} style={CHAR_GROUND_STYLE} data-testid="character-fate-tab">
      <div style={{ display: "grid", gridTemplateColumns: isStacked ? "minmax(0, 1fr)" : "minmax(0, 1fr) minmax(0, 1fr)", gap: 8, alignItems: "start" }}>
        {/* LEFT COLUMN: FATE */}
        <section style={CHAR_INSET_STYLE} data-testid="character-fate-section">
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/symbols/sym_karma.png" alt="" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
              {trChar(lang, "FATE & DESTINY", "MỆNH SỐ & THIÊN MỆNH", "命数与天命")}
            </span>
          </div>
          <BrassDivider />

          <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
            <div style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "5px 8px", fontSize: "var(--ttd-text-small)" }} data-testid="fate-origin-row">
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700 }}>
                <img src="/assets/icons/ui/win_places.png" alt="" width={14} height={14} />
                {trChar(lang, "Origin", "Xuất thân", "出身")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-compact)" }}>{model.originLabel}</span>
            </div>

            {model.backgroundLabel !== null && (
              <div style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "5px 8px", fontSize: "var(--ttd-text-small)" }} data-testid="fate-background-row">
                <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700 }}>
                  <img src="/assets/icons/symbols/sym_chronicle.png" alt="" width={14} height={14} />
                  {trChar(lang, "Background", "Lai lịch", "背景")}
                </span>
                <span style={{ fontSize: "var(--ttd-text-compact)" }}>{model.backgroundLabel}</span>
              </div>
            )}

            <div style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "5px 8px", fontSize: "var(--ttd-text-small)" }} data-testid="fate-birth-mode-row">
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700 }}>
                <img src="/assets/icons/symbols/sym_karma.png" alt="" width={14} height={14} />
                {trChar(lang, "Birth Mode", "Khởi sinh", "降生模式")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 600, color: model.isFatedBirth ? "var(--ttd-ink-gilt)" : "var(--ttd-ink-muted)" }}>
                {model.birthModeText}
              </span>
            </div>

            {/* Destiny Perk cards (Thiên Mệnh) */}
            {model.perks.length === 0 ? (
              <div style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "5px 8px", fontSize: "var(--ttd-text-small)" }} data-testid="fate-perk-none">
                <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700 }}>
                  <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={14} height={14} />
                  {trChar(lang, "Thiên Mệnh (Destiny)", "Thiên Mệnh", "天命")}
                </span>
                <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
                  {trChar(lang, "None", "Không", "无")}
                </span>
              </div>
            ) : (
              model.perks.map((perk) => (
                <div
                  key={perk.id}
                  tabIndex={0}
                  data-testid={`fate-perk-card-${perk.id}`}
                  {...createTooltipTriggerProps({
                    entityKey: `fate_perk:${perk.id}`,
                    inlineFallback: buildInlineTooltip(
                      `fate_perk:${perk.id}`,
                      perk.name,
                      [perk.description, ...perk.effects].filter((s) => s.length > 0).join(" · "),
                      trChar(lang, "Destiny Perk (Thiên Mệnh)", "Đặc Quyền Thiên Mệnh", "天命词条"),
                    ),
                  })}
                  style={{
                    borderRadius: 4,
                    border: "2px solid var(--ttd-brass-bright)",
                    backgroundColor: "var(--ttd-parchment-light)",
                    overflow: "hidden",
                    boxShadow: "0 2px 4px var(--ttd-shadow)",
                  }}
                >
                  <div
                    style={{
                      display: "flex",
                      alignItems: "center",
                      justifyContent: "space-between",
                      gap: 6,
                      padding: "5px 9px",
                      backgroundColor: "var(--ttd-lacquer-header)",
                      borderBottom: "2px solid var(--ttd-brass-bright)",
                      color: "var(--ttd-gold-tab)",
                    }}
                  >
                    <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700, fontSize: "var(--ttd-text-small)" }}>
                      <img src="/assets/icons/ui/badge_star_dao.png" alt="" width={14} height={14} />
                      {perk.name}
                    </span>
                    <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-brass-bright)", fontWeight: 600 }}>
                      {trChar(lang, "Thiên Mệnh", "Thiên Mệnh", "天命")}
                    </span>
                  </div>
                  <div style={{ display: "flex", alignItems: "center", gap: 9, padding: "7px 9px" }}>
                    <span
                      style={{
                        width: 44,
                        height: 44,
                        flexShrink: 0,
                        borderRadius: 4,
                        border: "2px solid var(--ttd-brass-bright)",
                        backgroundColor: "var(--ttd-lacquer-deep)",
                        display: "inline-flex",
                        alignItems: "center",
                        justifyContent: "center",
                        overflow: "hidden",
                      }}
                    >
                      <img src={resolveFatePerkEmblemIcon(perk)} alt="" width={36} height={36} style={{ objectFit: "cover", borderRadius: 2 }} />
                    </span>
                    <div style={{ display: "flex", flexDirection: "column", gap: 2, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
                      {perk.description.length > 0 && <span>{perk.description}</span>}
                      {perk.effects.map((line, i) => (
                        <span key={i} style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-delta-pos)", fontWeight: 600 }}>
                          {line}
                        </span>
                      ))}
                      {perk.description.length === 0 && perk.effects.length === 0 && (
                        <span>{trChar(lang, "Destiny Perk", "Thiên Mệnh", "天命")}</span>
                      )}
                    </div>
                  </div>
                </div>
              ))
            )}

            {/* Protagonist Edge (`CharacterFateEdgeDto`) */}
            {model.showProtagonistEdge && (
              <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 3, padding: "6px 8px" }} data-testid="fate-protagonist-edge">
                <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
                  <img src="/assets/icons/symbols/sym_breakthrough.png" alt="" width={13} height={13} />
                  {trChar(lang, "Protagonist Edge (Thiên Mệnh Nhân Vật Chính)", "Ưu Thế Thiên Mệnh", "主角气运加成")}
                </span>
                {model.edge.gate_bonus_pp > 0 && (
                  <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-delta-pos)", fontWeight: 700 }}>
                    +{formatNum(model.edge.gate_bonus_pp, 1)} pp {trChar(lang, "next pill breakthrough", "cho lần đột phá đan kế", "下次丹药突破成功率")}
                  </div>
                )}
                {model.edge.co_duyen_limit > 0 && (
                  <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
                    {trChar(lang, "Cơ Duyên left this realm:", "Cơ Duyên còn lại cảnh này:", "本境界剩余机缘：")}{" "}
                    <strong>{model.edge.co_duyen_left} / {model.edge.co_duyen_limit}</strong>
                    {model.edge.co_duyen_used > 0 && (
                      <span style={{ color: "var(--ttd-ink-muted)", marginLeft: 5 }}>
                        ({trChar(lang, `used ${model.edge.co_duyen_used}`, `đã dùng ${model.edge.co_duyen_used}`, `已用 ${model.edge.co_duyen_used}`)})
                      </span>
                    )}
                  </div>
                )}
              </div>
            )}

            {/* Heavenly Tribulation Preview (`CharacterTribulationPreviewDto`) */}
            {trib !== null && (
              <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 4, padding: "6px 8px" }} data-testid="fate-tribulation-preview">
                <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, width: "100%" }}>
                  <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
                    <img src="/assets/icons/symbols/sym_tribulation.png" alt="" width={13} height={13} />
                    {trChar(lang, "Heavenly Tribulation (Thiên Kiếp)", "Thiên Kiếp", "天劫预告")}
                  </span>
                  <span
                    data-testid="fate-tribulation-status"
                    style={{
                      padding: "1px 6px",
                      borderRadius: 2,
                      fontSize: "var(--ttd-text-xs)",
                      fontWeight: 700,
                      backgroundColor: trib.pending_reward
                        ? "var(--ttd-danger-mid-bg)"
                        : trib.enabled && trib.has_upcoming_step
                          ? "var(--ttd-danger-high-bg)"
                          : "var(--ttd-parchment-tab)",
                      color: trib.enabled && trib.has_upcoming_step ? "var(--ttd-delta-neg)" : "var(--ttd-ink-muted)",
                    }}
                  >
                    {!trib.enabled
                      ? trChar(lang, "Disabled", "Tắt", "未开启")
                      : trib.pending_reward
                        ? trChar(lang, "Reward Pending", "Chờ nhận thưởng", "待领劫赏")
                        : trib.has_upcoming_step
                          ? trChar(lang, "Upcoming", "Sắp tới", "将至")
                          : trChar(lang, "None Pending", "Chưa tới", "暂无")}
                  </span>
                </div>
                {trib.enabled && trib.has_upcoming_step && (
                  <>
                    <div style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-dark)" }}>
                      {trib.step_name ?? humanizeSlug(trib.step_id ?? "tribulation")} ·{" "}
                      <span style={{ fontWeight: 500, color: "var(--ttd-ink-muted)" }}>
                        {trChar(
                          lang,
                          `${trib.wave_count} waves · ${trib.boss_pool_count} boss pool`,
                          `${trib.wave_count} đợt · ${trib.boss_pool_count} kiếp chủ`,
                          `${trib.wave_count} 波 · ${trib.boss_pool_count} 位劫主`,
                        )}
                      </span>
                    </div>
                    {trib.boss_names && trib.boss_names.length > 0 && (
                      <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }} data-testid="fate-tribulation-bosses">
                        {trChar(lang, "Candidates:", "Kiếp chủ dự kiến:", "候选劫主：")} {trib.boss_names.join(", ")}
                      </div>
                    )}
                    <div style={{ display: "flex", flexWrap: "wrap", alignItems: "center", justifyContent: "space-between", gap: 6, width: "100%" }}>
                      <span
                        data-testid="fate-tribulation-escape-art"
                        style={{
                          fontSize: "var(--ttd-text-xs)",
                          fontWeight: 700,
                          color: trib.has_escape_art ? "var(--ttd-delta-pos)" : "var(--ttd-delta-neg)",
                        }}
                      >
                        {trib.has_escape_art
                          ? trChar(lang, "Escape art slotted", "Đã khảm độn thuật", "已装配遁术")
                          : trChar(lang, "No escape art slotted", "Chưa có độn thuật", "未装配遁术")}
                      </span>
                      {trib.pending_reward && (
                        <button
                          type="button"
                          className="ttd-wood-btn"
                          style={{ minHeight: 32, fontSize: "var(--ttd-text-xs)" }}
                          data-testid="btn-fate-open-tribulation"
                          onClick={() => navigateToWindow("tribulation", data.person_id)}
                        >
                          {trChar(lang, "Claim Reward ›", "Nhận thưởng ›", "领取劫赏 ›")}
                        </button>
                      )}
                    </div>
                  </>
                )}
              </div>
            )}

            {/* Tribulation Tempered Buffs */}
            {model.tribulationBuffs.length > 0 && (
              <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 3, padding: "6px 8px" }} data-testid="fate-tribulation-buffs">
                <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)", fontWeight: 700, color: "var(--ttd-ink-gilt)", textTransform: "uppercase" }}>
                  <img src="/assets/icons/symbols/sym_tribulation.png" alt="" width={13} height={13} />
                  {trChar(lang, "Tribulation Tempered (Thiên Kiếp Tôi Luyện)", "Thiên Kiếp Tôi Luyện", "天劫淬炼")}
                </span>
                {model.tribulationBuffs.map((tb, idx) => (
                  <div key={tb.step_id ?? idx} style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
                    <strong>{tb.label}</strong>
                    {tb.mods && tb.mods.length > 0 ? ` · ${tb.mods.join(", ")}` : ""}
                  </div>
                ))}
              </div>
            )}

            {/* Renown */}
            <div style={{ ...CHAR_TILE_STYLE, alignItems: "center", justifyContent: "space-between", padding: "5px 8px", fontSize: "var(--ttd-text-small)" }} data-testid="fate-renown-row">
              <span style={{ display: "inline-flex", alignItems: "center", gap: 5, fontWeight: 700 }}>
                <img src="/assets/icons/symbols/sym_reputation.png" alt="" width={14} height={14} />
                {trChar(lang, "Renown (Danh Vọng)", "Danh Vọng", "声望")}
              </span>
              <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-gilt)", fontVariantNumeric: "tabular-nums" }}>
                {renownText}
              </span>
            </div>
          </div>
        </section>

        {/* RIGHT COLUMN: LIFESPAN & LONGEVITY LADDER */}
        <section style={CHAR_INSET_STYLE}>
          <div style={CHAR_SUBHEAD_STYLE}>
            <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
              <img src="/assets/icons/hud/res_lifespan.png" alt="" width={15} height={15} decoding="sync" style={{ objectFit: "contain" }} />
              {trChar(lang, "LIFESPAN", "THỌ NGUYÊN", "寿元")}
            </span>
            <span
              data-testid="fate-lifespan-pill"
              style={{
                padding: "1px 7px",
                borderRadius: 2,
                border: "1px solid var(--ttd-sepia-line)",
                backgroundColor: tierBg,
                color: tierFg,
                fontFamily: "var(--ttd-font-body)",
                fontSize: "var(--ttd-text-xs)",
                fontWeight: 700,
                textTransform: "none",
                letterSpacing: 0,
              }}
            >
              {life.remainingPct}% {trChar(lang, "left", "còn", "余")}
            </span>
          </div>
          <BrassDivider />

          <div style={{ display: "flex", alignItems: "center", gap: 10 }}>
            <span style={charRealmCrestSocketStyle(46)}>
              <img src={realmIconUrl(data.realm_index)} alt="" width={34} height={34} decoding="sync" style={{ objectFit: "contain" }} />
            </span>
            <div style={{ minWidth: 0 }}>
              <div style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", fontWeight: 700, color: "var(--ttd-ink-dark)", fontVariantNumeric: "tabular-nums" }}>
                {formatNum(life.ageFloor, 0)} / {formatNum(life.maxFloor, 0)} {trChar(lang, "years", "năm", "年")}
              </div>
              <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
                {life.remainingYears} {trChar(lang, "years remaining", "năm còn lại", "年剩余")}
              </div>
            </div>
          </div>

          <div style={charGaugeTroughStyle(14)} role="progressbar" aria-valuenow={Math.floor(life.usedPct)} aria-valuemin={0} aria-valuemax={100}>
            <div
              data-testid="fate-lifespan-fill"
              style={{
                width: `${life.usedPct}%`,
                height: "100%",
                backgroundImage:
                  "linear-gradient(90deg, var(--ttd-el-moc-gauge) 0%, var(--ttd-brass-bright) 62%, var(--ttd-el-hoa-gauge) 100%)",
                transition: "width 0.2s ease",
              }}
            />
          </div>

          {lifespanStatRow !== undefined && lifespanStatRow.breakdown.steps.length > 0 && (
            <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 4, padding: "6px 8px" }}>
              <BreakdownTable breakdown={lifespanStatRow.breakdown} l10n={getWindowL10n()} />
            </div>
          )}

          <div style={{ ...CHAR_TILE_STYLE, flexDirection: "column", gap: 4, padding: "7px 9px" }}>
            <span style={{ fontSize: "var(--ttd-text-compact)", fontWeight: 700, color: "var(--ttd-ink-gilt)", textTransform: "uppercase", letterSpacing: "0.04em" }}>
              {trChar(lang, "Next Realm Longevity Milestone", "Mốc thọ nguyên cảnh giới kế", "下一境界寿元里程碑")}
            </span>
            <div style={{ display: "flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-small)", fontWeight: 600 }}>
              <img src={realmIconUrl(nextRealmIdx)} alt="" width={20} height={20} decoding="sync" style={{ objectFit: "contain" }} />
              <span>
                {data.realm_index >= 4
                  ? trChar(lang, `Peak mortal realm reached (${currentCap}y base cap)`, `Đã đạt đỉnh phàm cảnh (${currentCap} năm)`, `已达凡境巅峰（基础寿元 ${currentCap} 年）`)
                  : `${formatCharRealm(nextRealmIdx, lang)} · ${currentCap}y → ${nextCap}y (+${capGain}y)`}
              </span>
            </div>
          </div>

          <div
            data-testid="fate-longevity-ladder"
            data-cols={ladderCols}
            style={{ display: "grid", gridTemplateColumns: `repeat(${ladderCols}, minmax(0, 1fr))`, gap: 4, marginTop: 2 }}
          >
            {[0, 1, 2, 3, 4].map((idx) => {
              const current = idx === data.realm_index;
              const passed = idx < data.realm_index;
              const capYears = getRealmLongevityCap(realmSpecs, idx);
              return (
                <div
                  key={idx}
                  data-testid={`fate-ladder-tile-${idx}`}
                  style={{
                    display: "flex",
                    flexDirection: "column",
                    alignItems: "center",
                    gap: 3,
                    minWidth: 0,
                    overflow: "hidden",
                    padding: "5px 2px",
                    borderRadius: 2,
                    border: current ? "1.5px solid var(--ttd-brass-bright)" : "1px solid var(--ttd-parchment-border)",
                    backgroundColor: current ? "var(--ttd-lacquer-bg)" : passed ? "var(--ttd-delta-pos-bg)" : "var(--ttd-parchment-base)",
                    color: current ? "var(--ttd-gold-tab)" : "var(--ttd-ink-dark)",
                    fontSize: "var(--ttd-text-xs)",
                    textAlign: "center",
                  }}
                >
                  <img src={realmIconUrl(idx)} alt="" width={22} height={22} decoding="sync" style={{ objectFit: "contain", opacity: passed || current ? 1 : 0.45 }} />
                  <span style={{ fontWeight: current ? 700 : 500, lineHeight: 1.1, maxWidth: "100%", overflowWrap: "anywhere" }}>{formatCharRealm(idx, lang)}</span>
                  <span style={{ fontSize: "var(--ttd-text-xs)", opacity: 0.85, fontVariantNumeric: "tabular-nums" }}>{capYears}y</span>
                </div>
              );
            })}
          </div>
        </section>
      </div>
    </div>
  );
}
