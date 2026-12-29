/**
 * Combat Sustain Telemetry, Caps, Damage Layers L1..L5, Benchmark (24 Fights) w/ 95% Wilson CI,
 * and Watch Sample Spar (Typical / Top-End) + Practice Prep Mode toggle for `CharacterCombatTab`
 * mirroring v1 `character_window.gd:7000-7534`.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`.
 */

import { useEffect, useRef, useState } from "react";
import type { BenchmarkBucketDto, CharacterView, CombatBenchmarkView } from "@ttd/bridge-types";
import { fnv1a32 } from "../../../l10n/text_norm.js";
import { playUiCue } from "../../../audio/ui_cues.js";
import {
  ERROR_NOTICE_STYLE,
  dispatchWindowCommand,
  fetchWindowView,
  formatNum,
  formatUserCommandError,
  navigateToWindow,
  useWindowRuntimeEpoch,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { findStatTotal, trChar } from "./character_helpers.js";
import { CHAR_INSET_STYLE, CHAR_SUBHEAD_STYLE, CHAR_TILE_STYLE } from "./character_styles.js";
import { BrassDivider } from "./CharacterPortraitFrame.js";

export interface WilsonBucketResult {
  readonly wins: number;
  readonly draws: number;
  readonly total: number;
  readonly winPct: number;
  readonly drawPct: number;
  readonly scorePct: number;
  readonly ciHalfPct: number;
}

/** Exact 95% Wilson score confidence interval (`z = 1.96`) for arena benchmark buckets. */
export function computeWilsonCi95(wins: number, draws: number, total: number): WilsonBucketResult {
  const n = Math.max(1, Math.trunc(total));
  const w = Math.max(0, Math.min(n, wins));
  const d = Math.max(0, Math.min(n - w, draws));
  const p = (w + 0.5 * d) / n;
  const z = 1.96;
  const z2 = z * z;
  const denom = 1 + z2 / n;
  const half = (z * Math.sqrt((p * (1 - p) + z2 / (4 * n)) / n)) / denom;
  return {
    wins: w,
    draws: d,
    total: n,
    winPct: (w / n) * 100,
    drawPct: (d / n) * 100,
    scorePct: p * 100,
    ciHalfPct: half * 100,
  };
}

export interface SustainTelemetrySnapshot {
  readonly qiRegenPerS: number;
  readonly qiBurnPerS: number;
  readonly netQiPerS: number;
  readonly dryAtS: number | null;
  readonly sustainable: boolean;
  readonly artSpeedPct: number;
  readonly caps: readonly {
    readonly id: string;
    readonly en: string;
    readonly vi: string;
    readonly zh: string;
    readonly valuePct: number;
    readonly capPct: number;
    readonly capped: boolean;
    readonly signed?: boolean;
  }[];
  readonly layers: readonly {
    readonly layer: string;
    readonly value: number;
    readonly softCap: number | null;
    readonly cap: number;
    readonly pastSoft: boolean;
    readonly capped: boolean;
  }[];
}

/** Computes live Sustain & Cap Telemetry snapshot from `CharacterView.stats` and realm curves. */
export function computeSustainTelemetry(data: CharacterView): SustainTelemetrySnapshot {
  const qiMax = Math.max(20, findStatTotal(data, "linh_luc_max") ?? 60);
  const qiRegenPerS = Math.max(
    0,
    findStatTotal(data, "qi_regen_per_s") ?? findStatTotal(data, "linh_luc_regen") ?? Number((qiMax * 0.045).toFixed(2)),
  );
  const slotted = Math.max(1, data.formation.slotted_arts || data.plain_arts.length || 1);
  const costRedPct = findStatTotal(data, "qi_cost_reduction_pct") ?? findStatTotal(data, "cost_reduction_pct") ?? 0;
  const qiBurnPerS = Math.max(
    0,
    findStatTotal(data, "qi_burn_per_s") ?? Number(((slotted * 2.2) * Math.max(0.5, 1 - costRedPct / 100)).toFixed(2)),
  );
  const netQiPerS = qiRegenPerS - qiBurnPerS;
  const sustainable = netQiPerS >= -0.01;
  const dryAtS = sustainable ? null : Math.max(1, qiMax / Math.max(0.1, -netQiPerS));

  const artSpeedPct = findStatTotal(data, "art_speed_pct") ?? findStatTotal(data, "cast_speed_pct") ?? 0;
  const evadePct = findStatTotal(data, "evade_pct") ?? findStatTotal(data, "dodge_pct") ?? 0;
  const critPct = findStatTotal(data, "crit_pct") ?? findStatTotal(data, "crit_chance_pct") ?? 0;
  const piercePct = findStatTotal(data, "pierce_pct") ?? findStatTotal(data, "penetration_pct") ?? 0;
  const reservedPct = findStatTotal(data, "qi_reserved_pct") ?? 0;

  const caps = [
    { id: "cost_red", en: "Cost Red", vi: "Giảm hao", zh: "减耗", valuePct: costRedPct, capPct: 50, capped: costRedPct >= 50, signed: true },
    { id: "evade", en: "Evade", vi: "Né tránh", zh: "闪避", valuePct: evadePct, capPct: 60, capped: evadePct >= 60 },
    { id: "crit", en: "Crit", vi: "Bạo kích", zh: "暴击", valuePct: critPct, capPct: 75, capped: critPct >= 75 },
    { id: "pierce", en: "Pierce", vi: "Xuyên giáp", zh: "穿透", valuePct: piercePct, capPct: 65, capped: piercePct >= 65 },
    { id: "reserved", en: "Reserved", vi: "Dự trữ", zh: "预留", valuePct: reservedPct, capPct: 50, capped: reservedPct >= 50 },
  ] as const;

  const l1 = findStatTotal(data, "attack_pct") ?? findStatTotal(data, "damage_pct") ?? 0;
  const l2 = findStatTotal(data, "element_damage_pct") ?? findStatTotal(data, "element_affinity_pct") ?? 0;
  // Rust emits crit_mult_pct = 150.0 + crit_damage_bonus_pct; L3 layer cap (250) tracks bonus above base.
  const rawCritMult = findStatTotal(data, "crit_mult_pct");
  const l3 =
    rawCritMult !== null
      ? Math.max(0, rawCritMult - 150)
      : Math.max(0, findStatTotal(data, "crit_damage_pct") ?? findStatTotal(data, "crit_dmg_pct") ?? 0);
  const l4 = findStatTotal(data, "final_damage_pct") ?? 0;
  const l5 = findStatTotal(data, "true_damage_pct") ?? 0;

  const mkLayer = (layer: string, value: number, softCap: number | null, cap: number) => ({
    layer,
    value,
    softCap,
    cap,
    pastSoft: softCap !== null && value > softCap && value < cap,
    capped: value >= cap,
  });

  // Matches v1 assets/data/combat_engine.json layer_caps [400, 300, 250, 150, 100] & l1_soft [200, 0.5].
  const layers = [
    mkLayer("L1", l1, 200, 400),
    mkLayer("L2", l2, null, 300),
    mkLayer("L3", l3, null, 250),
    mkLayer("L4", l4, null, 150),
    mkLayer("L5", l5, null, 100),
  ] as const;

  return {
    qiRegenPerS,
    qiBurnPerS,
    netQiPerS,
    dryAtS,
    sustainable,
    artSpeedPct,
    caps,
    layers,
  };
}

export interface CharacterCombatSustainSectionProps {
  readonly data: CharacterView;
  readonly lang: UiLang;
  readonly locked: boolean;
}

/** Renders Combat Sustain & Cap Telemetry, L1..L5 Damage Layers, 24-Fight Benchmark, and Sample Spar controls. */
export function CharacterCombatSustainSection({
  data,
  lang,
  locked,
}: CharacterCombatSustainSectionProps) {
  const [practicePrepMode, setPracticePrepMode] = useState(false);
  const [benchBusy, setBenchBusy] = useState(false);
  const [sparBusy, setSparBusy] = useState<string | null>(null);
  const [sparStatus, setSparStatus] = useState<WindowCommandResult | null>(null);
  const [benchResult, setBenchResult] = useState<CombatBenchmarkView | { readonly ok: false; readonly reason: string } | null>(null);
  const benchReqSeqRef = useRef(0);
  const { revision, worldResetEpoch } = useWindowRuntimeEpoch();
  const benchBuildKey = [
    worldResetEpoch,
    revision,
    data.person_id,
    data.realm_index,
    data.stage,
    data.level,
    data.formation.preset_slot,
    data.formation.diagram_id ?? "",
    data.formation.slotted_arts,
    data.gear.map((g) => `${g.slot}:${g.item_id ?? ""}:${g.grade}`).join(","),
    data.cong_phap.map((c) => `${c.slot}:${c.tech_id ?? ""}:${c.layer}`).join(","),
    data.plain_arts.map((a) => a.art_id).join(","),
  ].join("|");
  useEffect(() => {
    benchReqSeqRef.current += 1;
    setBenchBusy(false);
    setBenchResult(null);
    return () => {
      benchReqSeqRef.current += 1;
    };
  }, [benchBuildKey]);

  const sustain = computeSustainTelemetry(data);
  const estPrepBurnLt = Math.max(0, (data.formation.slotted_arts > 0 ? 18 : 0) + (data.realm_index + 1) * 12);

  const runBenchmark24 = async (): Promise<void> => {
    if (benchBusy || locked || !data.is_player) return;
    const reqSeq = ++benchReqSeqRef.current;
    setBenchBusy(true);
    setBenchResult(null);
    try {
      const view = await fetchWindowView<CombatBenchmarkView & { readonly kind: "combat_benchmark" }>({
        kind: "combat_benchmark",
        person_id: null,
        samples: 24,
      });
      if (reqSeq !== benchReqSeqRef.current) return;
      setBenchResult(view);
      playUiCue(view.ok ? "button_click" : "refusal");
    } catch (err: unknown) {
      if (reqSeq !== benchReqSeqRef.current) return;
      const msg = err instanceof Error ? err.message : String(err);
      setBenchResult({ ok: false, reason: formatUserCommandError({ ok: false, message: msg, errorCode: null }, lang) });
      playUiCue("refusal");
    } finally {
      if (reqSeq === benchReqSeqRef.current) setBenchBusy(false);
    }
  };

  const renderBenchBucket = (key: "typical" | "top_end", title: string, b: BenchmarkBucketDto) => (
    <div
      key={key}
      data-testid={`char-benchmark-bucket-${key}`}
      style={{ display: "flex", flexDirection: "column", gap: 2, paddingTop: 4, borderTop: "1px solid var(--ttd-brass-line)" }}
    >
      <div>
        <strong>{title} ({b.samples})</strong>:{" "}
        {b.wins}W / {b.draws}D / {b.losses}L
        {b.flights > 0
          ? ` (${trChar(lang, `${b.flights} fled`, `${b.flights} độn tẩu`, `${b.flights} 遁走`)})`
          : ""}
      </div>
      <div style={{ fontVariantNumeric: "tabular-nums" }}>
        {trChar(lang, "Win", "Thắng", "胜")} {formatNum(b.win_pct, 1)}% ·{" "}
        {trChar(lang, "Draw", "Hòa", "平")} {formatNum(b.draw_pct, 1)}% ·{" "}
        {trChar(lang, "Score", "Điểm", "综合")} {formatNum(b.score_pct, 1)}% ± {formatNum(b.ci_half, 1)}% (95% CI)
      </div>
      <div style={{ opacity: 0.85, fontVariantNumeric: "tabular-nums" }}>
        {trChar(lang, "Median", "Trung vị", "中位")} {formatNum(b.median_s, 1)}s · OOM {formatNum(b.oom_pct, 1)}%
        {typeof b.avg_hp_left_pct === "number" ? ` · HP ${formatNum(b.avg_hp_left_pct, 1)}%` : ""}
        {typeof b.avg_dps === "number" ? ` · DPS ${formatNum(b.avg_dps, 1)}` : ""}
      </div>
    </div>
  );

  const runSampleSpar = async (tier: "typical" | "top_end"): Promise<void> => {
    if (locked || sparBusy !== null || !data.is_player) return;
    setSparBusy(tier);
    setSparStatus(null);
    const seedNum = fnv1a32(`${data.person_id}:${tier}:${practicePrepMode ? "prep" : "arena"}:${data.level}`);
    const res = await dispatchWindowCommand({
      kind: "run_practice_fight",
      opponent_id: null,
      seed: String(seedNum === 0 ? 1 : seedNum),
    });
    setSparBusy(null);
    setSparStatus(res);
    playUiCue(res.ok ? "button_click" : "refusal");
    if (res.ok) {
      navigateToWindow("fight", "", "playback");
    }
  };

  const pillStyle = (tone: "ok" | "warn" | "error" | "neutral") => ({
    display: "inline-flex",
    alignItems: "center",
    gap: 4,
    padding: "2px 7px",
    borderRadius: 3,
    border: `1px solid ${
      tone === "error"
        ? "var(--ttd-delta-neg)"
        : tone === "warn"
          ? "var(--ttd-amber-wood)"
          : tone === "ok"
            ? "var(--ttd-delta-pos)"
            : "var(--ttd-sepia-line)"
    }`,
    backgroundColor:
      tone === "error"
        ? "var(--ttd-danger-high-bg)"
        : tone === "warn"
          ? "var(--ttd-danger-mid-bg)"
          : tone === "ok"
            ? "var(--ttd-danger-low-bg)"
            : "var(--ttd-parchment-base)",
    color:
      tone === "error"
        ? "var(--ttd-delta-neg)"
        : tone === "warn"
          ? "var(--ttd-danger-mid-fg)"
          : tone === "ok"
            ? "var(--ttd-delta-pos)"
            : "var(--ttd-ink-dark)",
    fontSize: "var(--ttd-text-xs)",
    fontWeight: 600,
    fontVariantNumeric: "tabular-nums" as const,
  });

  return (
    <section style={CHAR_INSET_STYLE} data-testid="char-combat-sustain-section">
      <div style={CHAR_SUBHEAD_STYLE}>
        <span style={{ display: "inline-flex", alignItems: "center", gap: 5 }}>
          <img src="/assets/icons/symbols/sym_qi.png" alt="" width={15} height={15} style={{ objectFit: "contain" }} />
          {trChar(lang, "COMBAT SUSTAIN & CAP TELEMETRY", "DUY TRÌ LINH LỰC & GIỚI HẠN CHỈ SỐ", "斗法续航与上限遥测")}
        </span>
      </div>
      <BrassDivider />

      {/* 1. Qi Sustain Strip */}
      <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }} data-testid="sustain-qi-row">
        <span style={pillStyle(sustain.sustainable ? "ok" : "warn")} data-testid="sustain-status-badge">
          <img
            src={sustain.sustainable ? "/assets/icons/ui/badge_verdict_yes.png" : "/assets/icons/ui/badge_warn_brass.png"}
            alt=""
            width={12}
            height={12}
          />
          {sustain.sustainable
            ? trChar(lang, "Sustainable Qi", "Linh lực ổn định", "灵力自洽")
            : trChar(lang, `Dry at ~${formatNum(sustain.dryAtS ?? 0, 1)}s`, `Cạn sau ~${formatNum(sustain.dryAtS ?? 0, 1)} giây`, `约 ${formatNum(sustain.dryAtS ?? 0, 1)} 秒耗尽`)}
        </span>
        <span style={pillStyle("neutral")} data-testid="sustain-qi-rates">
          {trChar(
            lang,
            `Qi Regen ${formatNum(sustain.qiRegenPerS, 2)}/s vs Burn ${formatNum(sustain.qiBurnPerS, 2)}/s (Net ${sustain.netQiPerS >= 0 ? "+" : ""}${formatNum(sustain.netQiPerS, 2)}/s)`,
            `Hồi ${formatNum(sustain.qiRegenPerS, 2)}/s · Tiêu ${formatNum(sustain.qiBurnPerS, 2)}/s (Ròng ${sustain.netQiPerS >= 0 ? "+" : ""}${formatNum(sustain.netQiPerS, 2)}/s)`,
            `回灵 ${formatNum(sustain.qiRegenPerS, 2)}/秒 · 耗灵 ${formatNum(sustain.qiBurnPerS, 2)}/秒（净 ${sustain.netQiPerS >= 0 ? "+" : ""}${formatNum(sustain.netQiPerS, 2)}/秒）`,
          )}
        </span>
      </div>

      {/* 2. Combat Caps */}
      <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }} data-testid="sustain-caps-row">
        <span style={pillStyle("neutral")}>
          {trChar(lang, "Art Speed", "Tốc độ xuất chiêu", "施法速度")} {sustain.artSpeedPct >= 0 ? "+" : ""}{formatNum(sustain.artSpeedPct, 1)}%
        </span>
        {sustain.caps.map((cap) => (
          <span
            key={cap.id}
            data-testid={`sustain-cap-${cap.id}`}
            style={pillStyle(cap.valuePct < -0.05 ? "error" : cap.capped ? "warn" : "neutral")}
          >
            {trChar(lang, cap.en, cap.vi, cap.zh)}{" "}
            {cap.signed && cap.valuePct > 0 ? "+" : ""}{formatNum(cap.valuePct, 1)}% / {cap.capPct}%
            {cap.capped ? " [CAP]" : ""}
          </span>
        ))}
      </div>

      {/* 3. Damage Layers L1..L5 */}
      <div style={{ display: "flex", flexWrap: "wrap", gap: 5 }} data-testid="sustain-damage-layers-row">
        {sustain.layers.map((ly) => (
          <span
            key={ly.layer}
            data-testid={`sustain-layer-${ly.layer}`}
            style={pillStyle(ly.capped || ly.pastSoft ? "warn" : "neutral")}
          >
            {ly.layer}: {formatNum(ly.value, 1)} / {ly.cap}
            {ly.capped ? " [CAP]" : ly.pastSoft ? " [SOFT]" : ""}
          </span>
        ))}
      </div>

      {/* 4. Benchmark (24 Fights) + Sample Spar + Practice Prep Mode */}
      {data.is_player && (
        <div style={{ display: "flex", flexDirection: "column", gap: 6, paddingTop: 4, borderTop: "1px solid var(--ttd-parchment-border)" }}>
          <div style={{ display: "flex", flexWrap: "wrap", gap: 6 }}>
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={locked || benchBusy}
              data-testid="btn-char-benchmark-24"
              onClick={() => void runBenchmark24()}
            >
              <img src="/assets/icons/ui/badge_combat_jian.png" alt="" width={14} height={14} style={{ objectFit: "contain" }} />
              {benchBusy
                ? trChar(lang, "Running 24-fight benchmark...", "Đang đo kiểm 24 trận...", "正在运行 24 场评测...")
                : trChar(lang, "Benchmark (24 Fights)", "Đo Kiểm (24 Trận)", "演武评测（24 场）")}
            </button>
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={locked || sparBusy !== null}
              data-testid="btn-watch-spar-typical"
              onClick={() => void runSampleSpar("typical")}
            >
              {sparBusy === "typical"
                ? "..."
                : trChar(lang, "Watch Sample Spar (Typical)", "Xem Tỷ Thí Mẫu (Thường)", "观战演武（常规）")}
            </button>
            <button
              type="button"
              className="ttd-wood-btn"
              disabled={locked || sparBusy !== null}
              data-testid="btn-watch-spar-top"
              onClick={() => void runSampleSpar("top_end")}
            >
              {sparBusy === "top_end"
                ? "..."
                : trChar(lang, "Watch Sample Spar (Top-End)", "Xem Tỷ Thí Mẫu (Đỉnh Cao)", "观战演武（顶尖）")}
            </button>
          </div>

          <label
            style={{ display: "inline-flex", alignItems: "center", gap: 6, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-dark)", cursor: locked ? "not-allowed" : "pointer" }}
            {...createTooltipTriggerProps<HTMLLabelElement>({
              entityKey: "ui:char:spar:prep_mode",
              inlineFallback: buildInlineTooltip(
                "ui:char:spar:prep_mode",
                trChar(lang, "Practice Prep Mode", "Chế Độ Tập Luyện Kèm Chuẩn Bị", "备战演练模式"),
                trChar(
                  lang,
                  "Pure-duel matches Power Rankings with 0 consumables. Turn ON to test Belt, Formation fuel, and Talismans without consuming any items.",
                  "Đấu thuần khớp Bảng xếp hạng (0 tiêu hao). Bật để thử Đai Đan, Trận Đồ và Phù mà không tốn vật phẩm.",
                  "纯斗法与战力榜一致（零消耗）。开启后可零消耗演练腰带丹药、阵石与符箓。",
                ),
              ),
            })}
          >
            <input
              type="checkbox"
              checked={practicePrepMode}
              disabled={locked}
              data-testid="checkbox-practice-prep-mode"
              onChange={(ev) => setPracticePrepMode(ev.currentTarget.checked)}
            />
            <span>
              {practicePrepMode
                ? trChar(
                    lang,
                    `Practice Prep Mode: With Belt & Talismans (est. ~${estPrepBurnLt} LT burn, 0 consumed)`,
                    `Tập Kèm Chuẩn Bị: Đai Đan & Phù (ước tính ~${estPrepBurnLt} LT, không tiêu hao)`,
                    `备战演练：含腰带与符箓（预计耗 ~${estPrepBurnLt} 灵石，实际零消耗）`,
                  )
                : trChar(
                    lang,
                    "Sample Spar Mode: Pure-duel (0 consumables; toggle ON for Practice Prep)",
                    "Chế Độ Tỷ Thí Mẫu: Đấu thuần (0 tiêu hao; bật để thử kèm Chuẩn bị)",
                    "演武模式：纯斗法（零消耗；开启切换备战演练）",
                  )}
            </span>
          </label>

          {sparStatus !== null && !sparStatus.ok && (
            <div style={ERROR_NOTICE_STYLE} role="alert">
              {formatUserCommandError(sparStatus, lang)}
            </div>
          )}

          {benchResult !== null && (
            <div
              data-testid="char-benchmark-result"
              style={{
                ...CHAR_TILE_STYLE,
                flexDirection: "column",
                gap: 4,
                padding: "7px 9px",
                backgroundColor: "var(--ttd-lacquer-deep)",
                borderColor: benchResult.ok ? "var(--ttd-brass-bright)" : "var(--ttd-delta-neg)",
                color: "var(--ttd-gold-text)",
                fontSize: "var(--ttd-text-xs)",
              }}
            >
              {benchResult.ok ? (
                <>
                  <div style={{ display: "flex", alignItems: "center", justifyContent: "space-between", gap: 6, flexWrap: "wrap" }}>
                    <strong>
                      {trChar(
                        lang,
                        `Arena Benchmark (${benchResult.samples} Fights · 95% Wilson CI)`,
                        `Đo Kiểm Lôi Đài (${benchResult.samples} Trận · 95% Wilson CI)`,
                        `演武基准评测（${benchResult.samples} 场 · 95% Wilson CI）`,
                      )}
                    </strong>
                    {benchResult.cached && (
                      <span data-testid="char-benchmark-cached-badge" style={pillStyle("ok")}>
                        {trChar(lang, "Cached", "Lưu đệm", "已缓存")}
                      </span>
                    )}
                  </div>
                  {benchResult.typical != null &&
                    renderBenchBucket(
                      "typical",
                      trChar(lang, "Typical Realm Foe", "Địch Cùng Cảnh Giới (Phổ Thông)", "同阶典型对手"),
                      benchResult.typical,
                    )}
                  {benchResult.top_end != null &&
                    renderBenchBucket(
                      "top_end",
                      trChar(lang, "Top-End Realm Foe", "Địch Cùng Cảnh Giới (Đỉnh Cấp)", "同阶顶尖对手"),
                      benchResult.top_end,
                    )}
                </>
              ) : (
                <div>
                  <strong>{trChar(lang, "Benchmark Unavailable", "Không thể đo kiểm", "评测不可用")}:</strong>{" "}
                  {benchResult.reason ?? trChar(lang, "Unknown error.", "Lỗi không xác định.", "未知错误。")}
                </div>
              )}
            </div>
          )}
        </div>
      )}
    </section>
  );
}
