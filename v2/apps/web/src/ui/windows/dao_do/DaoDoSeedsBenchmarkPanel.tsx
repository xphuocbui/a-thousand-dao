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
  type DaoBenchmarkBucket,
  type DaoBenchmarkResult,
} from "./dao_logic.js";

export {
  BENCHMARK_SAMPLE_COUNT,
  classifyBenchmarkWinCode,
  fetchDaoSeedPurities,
  mapCombatBenchmarkViewToResult,
  type DaoBenchmarkBucket,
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

/** Runs `samples` live arena sparring bouts through `SimHost` and bumps shared session revision on finish. */
export async function runLiveDaoBenchmark(
  client: PortGameClient,
  samples: number,
  onProgress: (done: number, total: number) => void,
  shouldCancel: () => boolean,
  opponentIds: readonly string[] = [],
  locale: Locale = "en",
): Promise<DaoBenchmarkResult> {
  return runLiveDaoBenchmarkCore(
    client,
    samples,
    onProgress,
    shouldCancel,
    opponentIds,
    locale,
    () => notifySharedRevision("sim"),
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
  readonly locale: SupportedUiLocale;
  readonly readOnly?: boolean;
  readonly onRerun: () => void;
  readonly onCancel: () => void;
  readonly onClose: () => void;
}

/** Floating v1-style Arena Benchmark (24 Fights) summary panel. */
export function DaoDoBenchmarkPanel({
  running,
  progress,
  total,
  result,
  locale,
  readOnly = false,
  onRerun,
  onCancel,
  onClose,
}: DaoDoBenchmarkPanelProps) {
  const l10n = getWindowL10n();
  const buckets: ReadonlyArray<{ readonly key: string; readonly title: string; readonly bucket: DaoBenchmarkBucket }> = (() => {
    const out: Array<{ key: string; title: string; bucket: DaoBenchmarkBucket }> = [];
    if (result?.typical) {
      out.push({
        key: "typical",
        title: trUiText(locale, "Typical Realm Foe", "Địch Cùng Cảnh Giới (Phổ Thông)", "同阶典型对手", l10n),
        bucket: result.typical,
      });
    }
    if (result?.topEnd) {
      out.push({
        key: "top_end",
        title: trUiText(locale, "Top-End Realm Foe", "Địch Cùng Cảnh Giới (Đỉnh Cấp)", "同阶顶尖对手", l10n),
        bucket: result.topEnd,
      });
    }
    if (out.length === 0 && result?.overall) {
      out.push({
        key: "overall",
        title: trUiText(locale, "Live Practice Benchmark", "Thực Chiến Chuẩn", "实战基准评测", l10n),
        bucket: result.overall,
      });
    }
    return out;
  })();

  return (
    <aside
      className="dao-popover"
      style={{ left: "auto", right: 14, top: 12, width: 410, maxWidth: "calc(100% - 28px)" }}
      data-testid="dao-benchmark-panel"
    >
      <div className="dao-popover-head">
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: "var(--ttd-text-large)", color: "var(--ttd-brass-bright)" }}>
          {trUiText(locale, `Arena Benchmark (${total} Fights)`, `Đánh Giá Chiến Lực (${total} Trận)`, `演武评测 (${total} 场)`, l10n)}
        </strong>
        <button type="button" className="ttd-btn ttd-btn-compact" onClick={onClose} aria-label="Close Benchmark">×</button>
      </div>
      <div className="dao-popover-body">
        {running && (
          <div className="dao-card" data-testid="dao-benchmark-progress">
            <div>
              {trUiText(locale, `Running bout ${progress} / ${total}...`, `Đang chạy trận ${progress} / ${total}...`, `正在进行第 ${progress} / ${total} 场...`, l10n)}
            </div>
            <div style={{ marginTop: 6 }}>
              <button type="button" className="ttd-btn ttd-btn-compact" onClick={onCancel}>
                {trUiText(locale, "Cancel", "Hủy", "取消", l10n)}
              </button>
            </div>
          </div>
        )}

        {!running && result !== null && !result.ok && (
          <div className="dao-card" style={{ borderColor: "var(--ttd-cinnabar-light)" }}>
            {result.errorMessage ?? trUiText(locale, "Benchmark unavailable for the current build.", "Không thể chạy đánh giá cho hiện trạng.", "当前构筑无法运行评测。", l10n)}
          </div>
        )}

        {!running && buckets.length > 0 && (
          <div style={{ display: "flex", flexDirection: "column", gap: 6 }} data-testid="dao-benchmark-stats">
            {result?.cached === true && (
              <div className="dao-muted" data-testid="dao-benchmark-cached-badge">
                {trUiText(locale, "Cached build result", "Kết quả lưu đệm theo bộ build", "缓存的当前构筑评测结果", l10n)}
              </div>
            )}
            {buckets.map(({ key, title, bucket }) => (
              <div key={key} className="dao-card" data-testid={`dao-benchmark-bucket-${key}`}>
                <div style={{ fontWeight: 700, color: "var(--ttd-gold-text)", marginBottom: 4 }}>
                  {title} ({bucket.samples})
                </div>
                <div style={{ color: "var(--ttd-amber-wood)", fontVariantNumeric: "tabular-nums" }}>
                  {trUiText(locale, "Win", "Thắng", "胜", l10n)} {bucket.winPct.toFixed(1)}% ·{" "}
                  {trUiText(locale, "Draw", "Hòa", "平", l10n)} {bucket.drawPct.toFixed(1)}% ·{" "}
                  {trUiText(locale, "Score", "Điểm", "综合", l10n)} {bucket.scorePct.toFixed(1)}% ± {bucket.ciHalfPct.toFixed(1)}% (95% CI)
                  {bucket.flights > 0
                    ? ` · ${trUiText(locale, "Flight", "Độn tẩu", "遁走", l10n)} ${bucket.flightPct.toFixed(1)}%`
                    : ""}
                </div>
                <div className="dao-muted" style={{ marginTop: 3, fontVariantNumeric: "tabular-nums" }}>
                  {bucket.wins}W / {bucket.draws}D / {bucket.losses}L
                  {bucket.flights > 0
                    ? ` (${trUiText(locale, `${bucket.flights} fled`, `${bucket.flights} độn tẩu`, `${bucket.flights} 遁走`, l10n)})`
                    : ""} ·{" "}
                  {trUiText(locale, "Median", "Trung vị", "中位时长", l10n)} {bucket.medianSec.toFixed(1)}s · OOM {bucket.oomPct.toFixed(1)}%
                  {typeof bucket.avgHpLeftPct === "number" ? ` · HP ${bucket.avgHpLeftPct.toFixed(1)}%` : ""}
                  {typeof bucket.avgDps === "number" ? ` · DPS ${bucket.avgDps.toFixed(1)}` : ""}
                </div>
              </div>
            ))}
            {result !== null && result.failedBouts > 0 && (
              <div
                style={{ marginTop: 2, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-cinnabar-light)" }}
                data-testid="dao-benchmark-failed-bouts"
              >
                {trUiText(
                  locale,
                  `${result.failedBouts} bout(s) dropped due to playback fetch errors.`,
                  `${result.failedBouts} trận bị bỏ qua do lỗi tải diễn biến.`,
                  `有 ${result.failedBouts} 场因回放拉取失败而未计入。`,
                  l10n,
                )}
              </div>
            )}
          </div>
        )}

        <div className="dao-muted" data-testid="dao-benchmark-exclude-note">
          {trUiText(
            locale,
            "Pure-arena benchmark (exclude_consumables: consumables & talismans excluded; matches Power Rankings).",
            "Đánh giá thuần lôi đài (exclude_consumables: không tính đan dược & phù lục; đồng bộ Bảng Xếp Hạng).",
            "纯擂台基准评测（exclude_consumables：不含消耗品与符箓；与战力榜口径一致）。",
            l10n,
          )}
        </div>

        {!running && (
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-active"
            disabled={readOnly}
            onClick={onRerun}
            data-testid="btn-dao-benchmark-rerun"
          >
            {trUiText(locale, `Run ${total} Fights`, `Chạy ${total} Trận`, `运行 ${total} 场`, l10n)}
          </button>
        )}
      </div>
    </aside>
  );
}
