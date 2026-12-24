/**
 * Restored v1 Dao Do `Build Seeds (Đạo Chủng)` & `Arena Benchmark (24 Fights)`
 * floating panels mirroring `ui/dao_do/dao_do_screen.gd:1204-1445` (C05 P1-21).
 *
 * - Build Seeds rank concepts from the player's live `linh_can_*` purities and
 *   clicking a card focuses the matching element filter on the Dao Do tree.
 * - Benchmark runs 24 live `run_practice_fight` bouts through `SimHost` with
 *   deterministic seeds, computing exact wins/draws/losses, Wilson 95% CI,
 *   and median fight duration (zero fabricated numbers).
 *
 * Strictly zero raw `#hex` literals, zero `three` imports, `fontSize >= 10`.
 */

import type { CharacterView, CommandEnvelope, WireReply, WireRequest } from "@ttd/bridge-types";
import type { PortGameClient } from "../../../client/port_protocol.js";
import { fnv1a32 } from "../../../l10n/text_norm.js";
import { trUiText, type SupportedUiLocale } from "../../../l10n/ui_text.js";
import { isDocumentColorblind, resolveElementIcon } from "../../components/asset_resolvers.js";
import { getWindowL10n } from "../../components/window_runtime.js";

export const BENCHMARK_SAMPLE_COUNT = 24;

export interface DaoBenchmarkBucket {
  readonly samples: number;
  readonly wins: number;
  readonly draws: number;
  readonly losses: number;
  readonly winPct: number;
  readonly drawPct: number;
  readonly scorePct: number;
  readonly ciHalfPct: number;
  readonly medianSec: number;
  readonly oomPct: number;
}

export interface DaoBenchmarkResult {
  readonly ok: boolean;
  readonly samples: number;
  readonly errorMessage: string | null;
  readonly overall: DaoBenchmarkBucket | null;
}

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

function wilsonHalfWidthPct(wins: number, draws: number, n: number): number {
  if (n <= 0) return 0;
  const z = 1.96;
  const p = Math.max(0, Math.min(1, (wins + 0.5 * draws) / n));
  const denom = 1 + (z * z) / n;
  const half = (z * Math.sqrt((p * (1 - p) + (z * z) / (4 * n)) / n)) / denom;
  return half * 100;
}

function median(values: readonly number[]): number {
  if (values.length === 0) return 0;
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  if (sorted.length % 2 === 1) return sorted[mid] ?? 0;
  return ((sorted[mid - 1] ?? 0) + (sorted[mid] ?? 0)) / 2;
}

/** Fetches live `linh_can_*` spiritual root purities for ranking Build Seeds. */
export async function fetchDaoSeedPurities(client: PortGameClient): Promise<Record<string, number>> {
  const out: Record<string, number> = {};
  try {
    const req: WireRequest = { kind: "view", view: { kind: "character_detail", person_id: null }, locale: "en" };
    const env: CommandEnvelope = { kind: req.kind, locale: "en", payloadJson: JSON.stringify(req) };
    const res = await client.post(env, { timeoutMs: 15_000 });
    if (!res.ok) return out;
    const reply = JSON.parse(res.payloadJson) as WireReply;
    if (reply.kind !== "character_detail") return out;
    const charView = reply as CharacterView;
    for (const row of charView.stats) {
      if (row.key.startsWith("linh_can_") && Number.isFinite(row.total) && row.total > 0) {
        out[row.key.slice("linh_can_".length)] = row.total;
      }
    }
  } catch {
    // Optional enrichment: panel falls back cleanly to kim/hoa/thuy seeds.
  }
  return out;
}

/** Runs `samples` live `run_practice_fight` bouts through `SimHost` and aggregates Wilson 95% CI stats. */
export async function runLiveDaoBenchmark(
  client: PortGameClient,
  samples: number,
  onProgress: (done: number, total: number) => void,
  shouldCancel: () => boolean,
): Promise<DaoBenchmarkResult> {
  const total = Math.max(1, Math.trunc(samples));
  const baseSeed = fnv1a32(`dao_bench:${Date.now()}`);
  let wins = 0;
  let draws = 0;
  let losses = 0;
  let oomCount = 0;
  const durationsSec: number[] = [];

  for (let i = 0; i < total; i += 1) {
    if (shouldCancel()) break;
    const seed = String(((baseSeed + Math.imul(i + 1, 7919)) >>> 0) || 1);
    const cmdReq: WireRequest = {
      kind: "command",
      command: { kind: "run_practice_fight", opponent_id: null, seed },
      locale: "en",
    };
    const cmdRes = await client.post(
      { kind: cmdReq.kind, locale: "en", payloadJson: JSON.stringify(cmdReq) },
      { timeoutMs: 25_000 },
    );
    if (!cmdRes.ok) {
      return { ok: false, samples: i, errorMessage: cmdRes.error.message, overall: null };
    }
    const cmdReply = JSON.parse(cmdRes.payloadJson) as WireReply;
    if (cmdReply.kind === "error") {
      return { ok: false, samples: i, errorMessage: cmdReply.error.message, overall: null };
    }
    const fbReq: WireRequest = { kind: "view", view: { kind: "fight_playback", fight_id: null }, locale: "en" };
    const fbRes = await client.post(
      { kind: fbReq.kind, locale: "en", payloadJson: JSON.stringify(fbReq) },
      { timeoutMs: 25_000 },
    );
    if (fbRes.ok) {
      const fbReply = JSON.parse(fbRes.payloadJson) as WireReply;
      if (fbReply.kind === "fight_playback") {
        const w = fbReply.win_code.toLowerCase();
        if (w === "a") wins += 1;
        else if (w === "draw" || w === "time" || w === "") draws += 1;
        else losses += 1;
        durationsSec.push(Math.max(0, fbReply.duration_ms / 1000));
        if (
          fbReply.log_rows.some((r) => r.kind.toLowerCase().includes("oom")) ||
          fbReply.missed_casts.some((m) => m.first_reason.toLowerCase().includes("qi") || m.first_reason.toLowerCase().includes("oom"))
        ) {
          oomCount += 1;
        }
      }
    }
    onProgress(i + 1, total);
  }

  const completed = wins + draws + losses;
  if (completed === 0) {
    return { ok: false, samples: 0, errorMessage: "Benchmark cancelled or returned no bouts.", overall: null };
  }
  const overall: DaoBenchmarkBucket = {
    samples: completed,
    wins,
    draws,
    losses,
    winPct: (wins / completed) * 100,
    drawPct: (draws / completed) * 100,
    scorePct: ((wins + 0.5 * draws) / completed) * 100,
    ciHalfPct: wilsonHalfWidthPct(wins, draws, completed),
    medianSec: median(durationsSec),
    oomPct: (oomCount / completed) * 100,
  };
  return { ok: true, samples: completed, errorMessage: null, overall };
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
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 16, color: "var(--ttd-brass-bright)" }}>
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
  onRerun,
  onCancel,
  onClose,
}: DaoDoBenchmarkPanelProps) {
  const l10n = getWindowL10n();
  const bucket = result?.overall ?? null;

  return (
    <aside
      className="dao-popover"
      style={{ left: "auto", right: 14, top: 12, width: 410, maxWidth: "calc(100% - 28px)" }}
      data-testid="dao-benchmark-panel"
    >
      <div className="dao-popover-head">
        <strong style={{ fontFamily: "var(--ttd-font-heading)", fontSize: 16, color: "var(--ttd-brass-bright)" }}>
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

        {!running && bucket !== null && (
          <div className="dao-card" data-testid="dao-benchmark-stats">
            <div style={{ fontWeight: 700, color: "var(--ttd-gold-text)", marginBottom: 4 }}>
              {trUiText(locale, "Live Practice Benchmark", "Thực Chiến Chuẩn", "实战基准评测", l10n)} ({bucket.samples})
            </div>
            <div style={{ color: "var(--ttd-amber-wood)", fontVariantNumeric: "tabular-nums" }}>
              Win {bucket.winPct.toFixed(1)}% · Draw {bucket.drawPct.toFixed(1)}% · Score {bucket.scorePct.toFixed(1)}% ± {bucket.ciHalfPct.toFixed(1)}% (95% Wilson CI)
            </div>
            <div className="dao-muted" style={{ marginTop: 3, fontVariantNumeric: "tabular-nums" }}>
              {bucket.wins}W / {bucket.draws}D / {bucket.losses}L · Median {bucket.medianSec.toFixed(1)}s · OOM {bucket.oomPct.toFixed(1)}%
            </div>
          </div>
        )}

        <div className="dao-muted">
          {trUiText(
            locale,
            "Pure-arena live `run_practice_fight` series against deterministic seeds.",
            "Chuỗi trận thực chiến `run_practice_fight` với hạt giống tất định.",
            "使用确定性随机种子的实时演武评测。",
            l10n,
          )}
        </div>

        {!running && (
          <button type="button" className="ttd-btn ttd-btn-compact ttd-btn-active" onClick={onRerun} data-testid="btn-dao-benchmark-rerun">
            {trUiText(locale, `Run ${total} Fights`, `Chạy ${total} Trận`, `运行 ${total} 场`, l10n)}
          </button>
        )}
      </div>
    </aside>
  );
}
