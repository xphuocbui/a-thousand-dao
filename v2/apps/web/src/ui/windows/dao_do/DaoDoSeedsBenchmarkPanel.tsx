/**
 * Restored v1 Dao Do `Build Seeds (Đạo Chủng)` & `Arena Benchmark (24 Fights)`
 * floating panels mirroring `ui/dao_do/dao_do_screen.gd:1204-1445` (C05 P1-21).
 *
 * - Build Seeds rank concepts from the player's live `linh_can_*` purities and
 *   clicking a card focuses the matching element filter on the Dao Do tree.
 * - Benchmark runs 24 live arena sparring bouts through `SimHost` with
 *   deterministic seeds, computing exact wins/draws/losses, Wilson 95% CI,
 *   and median fight duration (zero fabricated numbers).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, `fontSize >= 10`.
 */

import type { Locale } from "@ttd/bridge-types";
import type { PortGameClient } from "../../../client/port_protocol.js";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { isDocumentColorblind, resolveElementIcon } from "../../components/asset_resolvers.js";
import { getWindowL10n } from "../../components/window_runtime.js";
import { notifySharedRevision } from "../../shell/shared_session.js";
import {
  BENCHMARK_SAMPLE_COUNT,
  classifyBenchmarkWinCode,
  fetchDaoSeedPurities,
  mapCombatBenchmarkViewToResult,
  runLiveDaoBenchmark as runLiveDaoBenchmarkCore,
  type BenchmarkTierMode,
  type DaoBenchmarkBucket,
  type DaoBenchmarkLadderStep,
  type DaoBenchmarkResult,
} from "./dao_logic.js";
import {
  formatBenchmarkErrorMessage,
  formatSignedPctDelta,
  formatSignedSecDelta,
  resolveLadderStepDelta,
  resolveResultBucketDelta,
  type DaoBenchmarkBaseline,
  type DaoBenchmarkDelta,
} from "./dao_benchmark_diff.js";

export {
  BENCHMARK_SAMPLE_COUNT,
  classifyBenchmarkWinCode,
  fetchDaoSeedPurities,
  mapCombatBenchmarkViewToResult,
  type BenchmarkTierMode,
  type DaoBenchmarkBaseline,
  type DaoBenchmarkBucket,
  type DaoBenchmarkLadderStep,
  type DaoBenchmarkResult,
};

interface BuildSeedSpec {
  readonly id: "kim" | "moc" | "thuy" | "hoa" | "tho" | "hon_don";
  readonly titleEn: string;
  readonly titleVi: string;
  readonly titleZh: string;
  readonly descEn: string;
  readonly descVi: string;
  readonly descZh: string;
}

const SEED_CATALOG: Readonly<Record<BuildSeedSpec["id"], BuildSeedSpec>> = {
  kim: {
    id: "kim",
    titleEn: "Edge & Precision (Kiếm Phong)",
    titleVi: "Kiếm Phong · Sắc Bén",
    titleZh: "剑锋 · 锐利",
    descEn: "Focus Crit, Pierce & Sword/Blade arts in Metal land; bridge into Fire burst or Earth counter-block.",
    descVi: "Tập trung Bạo kích, Xuyên giáp & Kiếm/Đao thuật ở đất Kim; nối sang Hỏa bạo phát hoặc Thổ phản kích.",
    descZh: "主修金域暴击、穿透与剑刀术；可衔接火系爆发或土系反击。",
  },
  moc: {
    id: "moc",
    titleEn: "Vitality & Venom (Sinh Mộc)",
    titleVi: "Sinh Mộc · Trường Sinh",
    titleZh: "生木 · 毒韧",
    descEn: "Focus Regen, Poison/DoT & Companion sustain in Wood land; bridge into Water flow or Fire combustion.",
    descVi: "Tập trung Hồi phục, Độc/DoT & Linh thú ở đất Mộc; nối sang Thủy lưu chuyển hoặc Hỏa thiêu đốt.",
    descZh: "主修木域回血、毒持续与灵兽续航；可衔接水流或火焚。",
  },
  thuy: {
    id: "thuy",
    titleEn: "Flow & Control (Huyền Thủy)",
    titleVi: "Huyền Thủy · Lưu Chuyển",
    titleZh: "玄水 · 掌控",
    descEn: "Focus Qi Regen, Art Speed & Ward/Ice control in Water land; bridge into Wood endurance or Metal edge.",
    descVi: "Tập trung Hồi linh lực, Tốc độ thuật & Băng khống chế ở đất Thủy; nối sang Mộc bền bỉ hoặc Kim sắc bén.",
    descZh: "主修水域回灵、施法速度与冰盾控场；可衔接木系续航或金锋。",
  },
  hoa: {
    id: "hoa",
    titleEn: "Blaze & Burst (Liệt Hỏa)",
    titleVi: "Liệt Hỏa · Bạo Phát",
    titleZh: "烈火 · 爆发",
    descEn: "Focus Attack%, Burn & Crit Damage in Fire land; bridge into Metal crit or Wood fuel.",
    descVi: "Tập trung Công kích%, Thiêu đốt & Sát thương bạo kích ở đất Hỏa; nối sang Kim bạo kích hoặc Mộc tiếp lửa.",
    descZh: "主修火域攻击、灼烧与暴伤；可衔接金系暴击或木系助燃。",
  },
  tho: {
    id: "tho",
    titleEn: "Bastion & Formation (Hậu Thổ)",
    titleVi: "Hậu Thổ · Trận Bích",
    titleZh: "厚土 · 阵壁",
    descEn: "Focus Ward, Block, Body Shield & Formation Power in Earth land; bridge into Metal thorns or Water sustain.",
    descVi: "Tập trung Hộ thuẫn, Chặn đòn & Trận pháp ở đất Thổ; nối sang Kim gai phản hoặc Thủy hồi phục.",
    descZh: "主修土域护盾、格挡与阵法威力；可衔接金刺或水续航。",
  },
  hon_don: {
    id: "hon_don",
    titleEn: "Five-Element Convergence (Hỗn Độn)",
    titleVi: "Hỗn Độn · Ngũ Hành Quy Nguyên",
    titleZh: "混沌 · 五行归元",
    descEn: "Blend multi-element conversion & Penetration from the Central Hub toward the Chaos Gate.",
    descVi: "Phối hợp chuyển hóa đa hành & Xuyên kháng từ Trung Tâm hướng về Cổng Hỗn Độn.",
    descZh: "自中枢融合多行转化与穿透，直指混沌之门。",
  },
};

/** Runs `samples` live arena sparring bouts through `SimHost` with tier mode (`T-039`). */
export async function runLiveDaoBenchmark(
  client: PortGameClient,
  samples: number,
  onProgress: (done: number, total: number) => void,
  shouldCancel: () => boolean,
  opponentIds: readonly string[] = [],
  locale: Locale = "en",
  tierMode: BenchmarkTierMode = "peer",
): Promise<DaoBenchmarkResult> {
  return runLiveDaoBenchmarkCore(
    client,
    samples,
    onProgress,
    shouldCancel,
    opponentIds,
    locale,
    () => notifySharedRevision("sim"),
    tierMode,
  );
}

export interface DaoDoBuildSeedsPanelProps {
  readonly purities: Readonly<Record<string, number>>;
  readonly locale: SupportedUiLocale;
  readonly onPickElement: (elem: string) => void;
  readonly onClose: () => void;
}

/** Floating v1-style Build Seeds (Đạo Chủng) concept card guide. */
export function DaoDoBuildSeedsPanel({
  purities,
  locale,
  onPickElement,
  onClose,
}: DaoDoBuildSeedsPanelProps) {
  const l10n = getWindowL10n();
  const cb = isDocumentColorblind();
  const ranked = (["kim", "moc", "thuy", "hoa", "tho"] as const)
    .map((id) => ({ id, purity: purities[id] ?? 0 }))
    .filter((row) => row.purity > 0)
    .sort((a, b) => b.purity - a.purity);

  const pickKeys: BuildSeedSpec["id"][] = [];
  if ((purities["hon_don"] ?? 0) > 0 || ranked.length >= 5) pickKeys.push("hon_don");
  for (const row of ranked.slice(0, 3)) {
    if (!pickKeys.includes(row.id) && pickKeys.length < 3) pickKeys.push(row.id);
  }
  const finalKeys: readonly BuildSeedSpec["id"][] = pickKeys.length > 0 ? pickKeys : ["kim", "hoa", "thuy"];

  return (
    <aside
      className="dao-popover"
      style={{ left: "auto", right: 14, top: 12, width: 390, maxWidth: "calc(100% - 28px)" }}
      data-testid="dao-build-seeds-panel"
    >
      <div className="dao-popover-head">
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-brass-bright)" }}>
          {trUiText(locale, "Build Seeds (Đạo Chủng)", "Đạo Chủng Gợi Ý", "道种指引", l10n)}
        </strong>
        <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose} aria-label="Close Build Seeds">×</button>
      </div>
      <div className="dao-popover-body">
        <div className="dao-muted">
          {trUiText(
            locale,
            "Suggested concept seeds drawn from your Spiritual Roots (optional guides, never locked classes).",
            "Gợi ý hướng tu luyện theo Linh Căn (không khóa lối chơi). Bấm thẻ để lọc nhánh.",
            "根据灵根推荐的构筑方向（可选指引，不锁定流派）。点击卡片可筛选对应五行。",
            l10n,
          )}
        </div>
        {finalKeys.map((sk) => {
          const spec = SEED_CATALOG[sk];
          const pVal = purities[sk] ?? 0;
          return (
            <button
              key={sk}
              type="button"
              className="dao-list-item"
              data-testid={`btn-dao-seed-${sk}`}
              onClick={() => onPickElement(sk)}
              style={{ gap: 4, padding: "7px 9px" }}
            >
              <div className="dao-row" style={{ gap: 6, flexWrap: "nowrap" }}>
                <img src={resolveElementIcon(sk, cb)} alt="" width={16} height={16} style={{ objectFit: "contain", flexShrink: 0 }} />
                <strong style={{ color: "var(--ttd-amber-wood)" }}>
                  {trUiText(locale, spec.titleEn, spec.titleVi, spec.titleZh, l10n)}
                  {pVal > 0 ? ` (${Math.round(pVal)})` : ""}
                </strong>
              </div>
              <div className="dao-muted" style={{ color: "var(--ttd-gold-text)", lineHeight: 1.35 }}>
                {trUiText(locale, spec.descEn, spec.descVi, spec.descZh, l10n)}
              </div>
            </button>
          );
        })}
      </div>
    </aside>
  );
}

export interface DaoDoBenchmarkPanelProps {
  readonly running: boolean;
  readonly progress: number;
  readonly total: number;
  readonly result: DaoBenchmarkResult | null;
  readonly tierMode?: BenchmarkTierMode;
  readonly baseline?: DaoBenchmarkBaseline | null;
  readonly locale: SupportedUiLocale;
  readonly readOnly?: boolean;
  readonly onSelectTierMode?: (mode: BenchmarkTierMode) => void;
  readonly onPinBaseline?: () => void;
  readonly onClearBaseline?: () => void;
  readonly onRerun: () => void;
  readonly onCancel: () => void;
  readonly onClose: () => void;
}

const TIER_OPTIONS: ReadonlyArray<{ readonly id: BenchmarkTierMode; readonly en: string; readonly vi: string; readonly zh: string }> = [
  { id: "peer", en: "Peer", vi: "Cùng Bậc", zh: "同阶" },
  { id: "plus_one", en: "+1 Realm", vi: "+1 Cảnh Giới", zh: "+1 境界" },
  { id: "ladder", en: "5-Realm Ladder", vi: "Thang 5 Cảnh Giới", zh: "五境天梯" },
];

function DeltaBadge({ delta, testId, locale }: { readonly delta: DaoBenchmarkDelta; readonly testId: string; readonly locale: SupportedUiLocale }) {
  const winTone = delta.winPctDelta > 0.05 ? "var(--ttd-jade)" : delta.winPctDelta < -0.05 ? "var(--ttd-cinnabar-light)" : "var(--ttd-bone-muted)";
  const durTone = delta.durationSecDelta < -0.05 ? "var(--ttd-jade)" : delta.durationSecDelta > 0.05 ? "var(--ttd-amber-wood)" : "var(--ttd-bone-muted)";
  return (
    <span className="dao-bench-delta" data-testid={testId}>
      <span style={{ color: winTone }}>Δ {trUiText(locale, "Win", "Thắng", "胜")} {formatSignedPctDelta(delta.winPctDelta)}</span>
      {" · "}
      <span style={{ color: durTone }}>Δ {trUiText(locale, "Dur", "Thời gian", "时长")} {formatSignedSecDelta(delta.durationSecDelta)}</span>
    </span>
  );
}

/** Floating v1-style Arena Benchmark panel with tier selector, 5-realm ladder & Baseline Δ diff (`T-039`). */
export function DaoDoBenchmarkPanel({
  running,
  progress,
  total,
  result,
  tierMode = "peer",
  baseline = null,
  locale,
  readOnly = false,
  onSelectTierMode,
  onPinBaseline,
  onClearBaseline,
  onRerun,
  onCancel,
  onClose,
}: DaoDoBenchmarkPanelProps) {
  const l10n = getWindowL10n();
  const activeTier = result?.tierMode ?? tierMode;
  const bucketPrefix = activeTier === "plus_one"
    ? trUiText(locale, "+1 Realm", "+1 Cảnh Giới", "高一境", l10n)
    : trUiText(locale, "Realm", "Cùng Cảnh Giới", "同阶", l10n);
  const buckets: ReadonlyArray<{ readonly key: "typical" | "topEnd" | "overall"; readonly testKey: string; readonly title: string; readonly bucket: DaoBenchmarkBucket }> = (() => {
    const out: Array<{ key: "typical" | "topEnd" | "overall"; testKey: string; title: string; bucket: DaoBenchmarkBucket }> = [];
    if (result?.typical) {
      out.push({ key: "typical", testKey: "typical", title: `${trUiText(locale, "Typical", "Phổ Thông", "典型", l10n)} ${bucketPrefix}`, bucket: result.typical });
    }
    if (result?.topEnd) {
      out.push({ key: "topEnd", testKey: "top_end", title: `${trUiText(locale, "Top-End", "Đỉnh Cấp", "顶尖", l10n)} ${bucketPrefix}`, bucket: result.topEnd });
    }
    if (out.length === 0 && result?.overall) {
      out.push({ key: "overall", testKey: "overall", title: trUiText(locale, "Live Practice Benchmark", "Thực Chiến Chuẩn", "实战基准评测", l10n), bucket: result.overall });
    }
    return out;
  })();
  const overallDelta = resolveResultBucketDelta(result, baseline, "overall");
  const ladderSteps = result?.ladderSteps ?? null;

  return (
    <aside
      className="dao-popover dao-benchmark-popover"
      style={{ left: "auto", right: 14, top: 12, width: 440, maxWidth: "calc(100% - 28px)" }}
      data-testid="dao-benchmark-panel"
    >
      <div className="dao-popover-head">
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-brass-bright)" }}>
          {trUiText(locale, `Arena Benchmark (${total} Fights)`, `Đánh Giá Chiến Lực (${total} Trận)`, `演武评测 (${total} 场)`, l10n)}
        </strong>
        <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose} aria-label="Close Benchmark">×</button>
      </div>
      <div className="dao-popover-body">
        <div className="dao-row" data-testid="dao-benchmark-tier-selector">
          {TIER_OPTIONS.map((opt) => (
            <button
              key={opt.id}
              type="button"
              className={`ttd-btn ttd-btn-compact ${tierMode === opt.id ? "ttd-btn-active" : ""}`}
              disabled={running || readOnly}
              data-testid={`btn-bench-tier-${opt.id}`}
              aria-pressed={tierMode === opt.id}
              onClick={() => onSelectTierMode?.(opt.id)}
            >
              {trUiText(locale, opt.en, opt.vi, opt.zh, l10n)}
            </button>
          ))}
        </div>

        {(baseline !== null || (result !== null && result.ok)) && (
          <div className="dao-row" style={{ justifyContent: "space-between" }} data-testid="dao-benchmark-baseline-bar">
            <span className="dao-muted" data-testid="dao-benchmark-baseline-banner">
              {baseline !== null
                ? baseline.pinned
                  ? trUiText(locale, "Baseline: Pinned", "Mốc so sánh: Đã ghim", "基准：已固定", l10n)
                  : trUiText(locale, "Baseline: Previous Run", "Mốc so sánh: Lần chạy trước", "基准：上次评测", l10n)
                : trUiText(locale, "Baseline: none", "Mốc so sánh: chưa có", "基准：无", l10n)}
            </span>
            <div className="dao-row">
              {result !== null && result.ok && onPinBaseline !== undefined && (
                <button type="button" className="ttd-btn ttd-btn-compact" disabled={running} data-testid="btn-dao-benchmark-pin-baseline" onClick={onPinBaseline}>
                  {trUiText(locale, "Pin Baseline", "Ghim Mốc", "固定基准", l10n)}
                </button>
              )}
              {baseline !== null && onClearBaseline !== undefined && (
                <button type="button" className="ttd-btn ttd-btn-compact" disabled={running} data-testid="btn-dao-benchmark-clear-baseline" onClick={onClearBaseline}>
                  {trUiText(locale, "Clear Baseline", "Xóa Mốc", "清除基准", l10n)}
                </button>
              )}
            </div>
          </div>
        )}

        {running && (
          <div className="dao-card" data-testid="dao-benchmark-progress">
            <div>{trUiText(locale, `Running bout ${progress} / ${total}...`, `Đang chạy trận ${progress} / ${total}...`, `正在进行第 ${progress} / ${total} 场...`, l10n)}</div>
            <div style={{ marginTop: 6 }}>
              <button type="button" className="ttd-btn ttd-btn-compact" onClick={onCancel}>{trUiText(locale, "Cancel", "Hủy", "取消", l10n)}</button>
            </div>
          </div>
        )}

        {!running && result !== null && !result.ok && (
          <div className="dao-card" style={{ borderColor: "var(--ttd-cinnabar-light)" }} data-testid="dao-benchmark-error">
            {formatBenchmarkErrorMessage(result.errorMessage, locale)}
          </div>
        )}

        {!running && buckets.length > 0 && (
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="dao-benchmark-stats">
            {result?.cached === true && (
              <div className="dao-muted" data-testid="dao-benchmark-cached-badge">
                {trUiText(locale, "Cached build result", "Kết quả lưu đệm theo bộ build", "缓存的当前构筑评测结果", l10n)}
              </div>
            )}
            {overallDelta !== null && (
              <div className="dao-card" data-testid="dao-benchmark-overall-delta">
                <strong style={{ color: "var(--ttd-gold-text)", marginRight: 6 }}>
                  {trUiText(locale, "Overall vs Baseline:", "Tổng thể so với Mốc:", "总体对比基准：", l10n)}
                </strong>
                <DeltaBadge delta={overallDelta} testId="dao-benchmark-delta-overall-badge" locale={locale} />
              </div>
            )}
            {buckets.map(({ key, testKey, title, bucket }) => {
              const delta = resolveResultBucketDelta(result, baseline, key);
              return (
                <div key={testKey} className="dao-card" data-testid={`dao-benchmark-bucket-${testKey}`}>
                  <div className="dao-row" style={{ justifyContent: "space-between", marginBottom: 4 }}>
                    <span style={{ fontWeight: 700, color: "var(--ttd-gold-text)" }}>{title} ({bucket.samples})</span>
                    {delta !== null && <DeltaBadge delta={delta} testId={`dao-benchmark-delta-${testKey}`} locale={locale} />}
                  </div>
                  <div style={{ color: "var(--ttd-amber-wood)", fontVariantNumeric: "tabular-nums" }}>
                    {trUiText(locale, "Win", "Thắng", "胜", l10n)} {bucket.winPct.toFixed(1)}% ·{" "}
                    {trUiText(locale, "Draw", "Hòa", "平", l10n)} {bucket.drawPct.toFixed(1)}% ·{" "}
                    {trUiText(locale, "Score", "Điểm", "综合", l10n)} {bucket.scorePct.toFixed(1)}% ± {bucket.ciHalfPct.toFixed(1)}% (95% CI)
                    {bucket.flights > 0 ? ` · ${trUiText(locale, "Flight", "Độn tẩu", "遁走", l10n)} ${bucket.flightPct.toFixed(1)}%` : ""}
                  </div>
                  <div className="dao-muted" style={{ marginTop: 3, fontVariantNumeric: "tabular-nums" }}>
                    {bucket.wins}W / {bucket.draws}D / {bucket.losses}L
                    {bucket.flights > 0 ? ` (${trUiText(locale, `${bucket.flights} fled`, `${bucket.flights} độn tẩu`, `${bucket.flights} 遁走`, l10n)})` : ""} ·{" "}
                    {trUiText(locale, "Median", "Trung vị", "中位时长", l10n)} {bucket.medianSec.toFixed(1)}s · OOM {bucket.oomPct.toFixed(1)}%
                    {typeof bucket.avgHpLeftPct === "number" ? ` · HP ${bucket.avgHpLeftPct.toFixed(1)}%` : ""}
                    {typeof bucket.avgDps === "number" ? ` · DPS ${bucket.avgDps.toFixed(1)}` : ""}
                  </div>
                </div>
              );
            })}
            {ladderSteps !== null && ladderSteps.length > 0 && (
              <div className="dao-card" data-testid="dao-benchmark-ladder" style={{ display: "flex", flexDirection: "column", gap: 4 }}>
                <strong style={{ color: "var(--ttd-brass-bright)", fontSize: "var(--ttd-text-xs)" }}>
                  {trUiText(locale, "5-Realm Fixed Ladder", "Thang Cố Định 5 Cảnh Giới", "五境固定天梯", l10n)}
                </strong>
                {ladderSteps.map((step) => {
                  const isOwn = step.realmIndex === result?.realmIndex;
                  const sDelta = resolveLadderStepDelta(step, baseline);
                  return (
                    <div
                      key={step.realmIndex}
                      className={`dao-bench-ladder-row ${isOwn ? "dao-bench-ladder-own" : ""}`}
                      data-testid={`dao-benchmark-ladder-step-${step.realmIndex}`}
                    >
                      <div className="dao-row" style={{ justifyContent: "space-between" }}>
                        <strong>{step.realmName}{isOwn ? ` (${trUiText(locale, "You", "Bạn", "当前", l10n)})` : ""}</strong>
                        <span className="dao-muted" style={{ fontVariantNumeric: "tabular-nums" }}>
                          {trUiText(locale, "Typ", "Thường", "典型", l10n)} {step.typical.winPct.toFixed(0)}% ({step.typical.medianSec.toFixed(1)}s) ·{" "}
                          {trUiText(locale, "Top", "Đỉnh", "顶尖", l10n)} {step.topEnd.winPct.toFixed(0)}% ({step.topEnd.medianSec.toFixed(1)}s)
                        </span>
                      </div>
                      {sDelta !== null && (
                        <div className="dao-muted" style={{ fontSize: "var(--ttd-text-xs)", fontVariantNumeric: "tabular-nums" }} data-testid={`dao-benchmark-ladder-delta-${step.realmIndex}`}>
                          {trUiText(locale, "Typ", "Thường", "典型", l10n)} Δ {formatSignedPctDelta(sDelta.typical.winPctDelta)} / {formatSignedSecDelta(sDelta.typical.durationSecDelta)} ·{" "}
                          {trUiText(locale, "Top", "Đỉnh", "顶尖", l10n)} Δ {formatSignedPctDelta(sDelta.topEnd.winPctDelta)} / {formatSignedSecDelta(sDelta.topEnd.durationSecDelta)}
                        </div>
                      )}
                    </div>
                  );
                })}
              </div>
            )}
            {result !== null && result.failedBouts > 0 && (
              <div style={{ marginTop: 2, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-cinnabar-light)" }} data-testid="dao-benchmark-failed-bouts">
                {trUiText(locale, `${result.failedBouts} bout(s) dropped due to playback fetch errors.`, `${result.failedBouts} trận bị bỏ qua do lỗi tải diễn biến.`, `有 ${result.failedBouts} 场因回放拉取失败而未计入。`, l10n)}
              </div>
            )}
          </div>
        )}

        <div className="dao-muted" data-testid="dao-benchmark-exclude-note" data-rule="exclude_consumables">
          {trUiText(locale, "Pure-arena benchmark: consumables & talismans excluded (matches Power Rankings).", "Đánh giá thuần lôi đài: không tính đan dược & phù lục (đồng bộ Bảng Xếp Hạng).", "纯擂台基准评测：不含消耗品与符箓（与战力榜口径一致）。", l10n)}
        </div>

        {!running && (
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-active" disabled={readOnly} onClick={onRerun} data-testid="btn-dao-benchmark-rerun">
            {trUiText(locale, `Run ${total} Fights`, `Chạy ${total} Trận`, `运行 ${total} 场`, l10n)}
          </button>
        )}
      </div>
    </aside>
  );
}
