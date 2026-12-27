/**
 * Abode Monument inset, Built Works vs Build-a-Work catalogue split, and Closed-Door Retreat.
 *
 * Eliminates the stretched `ho_thanh_dai_tran.png` banner when `array_level === 0` (using
 * crisp `tu_linh_dai_tran_s{N}.png` inside a `144px` frame only when standing), separates
 * built works from buildable catalogue, hides `0 LT / cost` bars, and uses wood plaques for
 * secondary work actions.
 */

import { useState } from "react";
import type { AbodeDetailView, AbodeWorkDto } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  PILL_BADGE_STYLE,
  SUBTLE_LABEL_STYLE,
  SpiritStoneAmount,
  dispatchWindowCommand,
  humanizeSlug,
  resolveGreatProjectArt,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { FILIGREE_RULE_STYLE } from "../../components/panel_styles.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import {
  ABODE_ICON_SOCKET_STYLE,
  ABODE_LOCK_URL,
  ABODE_TIME_URL,
  describeAbodeWorkEffect,
  getAbodeWorkUpkeepPerLevel,
  resolveAbodeWorkIcon,
} from "./abode_helpers.js";
import { computeAbodeWorkDisplay } from "./abode_logic.js";
import { formatAccentedSlug } from "../character/character_helpers.js";

export interface AbodeWorksSectionProps {
  readonly data: AbodeDetailView;
  readonly lang: UiLang;
  readonly sleepSeasons: number;
  readonly onChangeSleepSeasons: (seasons: number) => void;
  readonly busyCmd: boolean;
  readonly onRunAction: (
    fn: () => Promise<WindowCommandResult>,
    fxCue?: "harvest" | "abode_heal",
    sfxCue?: "sfx_field_plant" | "sfx_field_harvest",
  ) => Promise<void>;
}

/** Renders built Works, unbuilt Build-a-Work catalogue, Retreat controls, and Monument (demoted when locked). */
export function AbodeWorksSection({
  data,
  lang,
  sleepSeasons,
  onChangeSleepSeasons,
  busyCmd,
  onRunAction,
}: AbodeWorksSectionProps) {
  const builtWorks = data.works.filter((w) => w.built);
  const unbuiltWorks = data.works.filter((w) => !w.built);
  const activeWorkDormantList = builtWorks.filter((w) => w.dormant);
  const anyDormant = activeWorkDormantList.length > 0;
  const [swapTargets, setSwapTargets] = useState<Readonly<Record<string, string>>>({});
  const [shareElems, setShareElems] = useState<Readonly<Record<string, string>>>({});

  const canMonument = data.has_abode && !data.is_rented && data.abode_grade >= 4 && data.qi_density >= 1.5;

  const renderWorkCard = (work: AbodeWorkDto) => {
    const op =
      work.category === "formation"
        ? "formation_build"
        : work.category === "building"
          ? "fund_building"
          : "build_work";
    const { costLt, pct } = computeAbodeWorkDisplay(work, data.price_mult);
    const curLevel = work.level > 0 || work.built ? Math.max(work.level, work.built ? 1 : 0) : 0;
    const hasExplicitMax = work.max_level > 0;
    const maxLevel = hasExplicitMax ? work.max_level : null;
    const isMaxed = maxLevel !== null && curLevel >= maxLevel;
    const showProgress = !isMaxed && costLt > 0 && work.saved_lt > 0;
    const effectSummary = describeAbodeWorkEffect(work.work_id, Math.max(1, curLevel), lang);
    const upkeepPerLv = getAbodeWorkUpkeepPerLevel(work.work_id);
    const cardTip = createTooltipTriggerProps({
      entityKey: `ui:abode:work:${work.work_id}`,
      inlineFallback: buildInlineTooltip(
        `ui:abode:work:${work.work_id}`,
        `${work.name} (Lv.${curLevel})`,
        `${effectSummary}${upkeepPerLv > 0 ? uiText(lang, ` · Upkeep: ${upkeepPerLv * Math.max(1, curLevel)} LT/season`, ` · Duy trì: ${upkeepPerLv * Math.max(1, curLevel)} LT/quý`, ` · 维护：${upkeepPerLv * Math.max(1, curLevel)} 灵石/季`) : ""}`,
      ),
    });

    return (
      <div
        key={work.work_id}
        tabIndex={0}
        {...cardTip}
        style={{
          display: "flex",
          flexDirection: "column",
          gap: 6,
          padding: "8px 10px",
          border: "1px solid var(--ttd-parchment-border)",
          borderRadius: 2,
          backgroundColor: "var(--ttd-parchment-base)",
          color: "var(--ttd-ink-dark)",
          fontSize: "var(--ttd-text-compact)",
        }}
        data-testid={`abode-work-${work.work_id}`}
      >
        <div style={{ display: "flex", alignItems: "center", gap: 9 }}>
          <div
            style={{
              ...ABODE_ICON_SOCKET_STYLE,
              borderColor: work.built ? "var(--ttd-jade)" : "var(--ttd-sepia-line)",
            }}
          >
            <img
              src={resolveAbodeWorkIcon(work.work_id, work.category)}
              alt={work.name}
              width={28}
              height={28}
              decoding="sync"
              style={{ objectFit: "contain" }}
            />
          </div>

          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
              <strong style={{ color: work.built ? "var(--ttd-delta-pos)" : "var(--ttd-ink-dark)" }}>
                {work.name}
              </strong>
              <span style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {humanizeSlug(work.category)} · Lv. {curLevel}{maxLevel !== null ? `/${maxLevel}` : ""}
              </span>
            </div>
            <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)", marginTop: 1 }}>
              {effectSummary}
            </div>
            <div style={{ display: "inline-flex", alignItems: "center", gap: 8, fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-gilt)", marginTop: 2 }}>
              <SpiritStoneAmount amount={work.saved_lt > 0 ? `${work.saved_lt} / ${costLt}` : costLt} mode="icon_unit" size={14} />
              {upkeepPerLv > 0 && (
                <span style={{ color: "var(--ttd-ink-muted)" }}>
                  · {uiText(lang, `Upkeep ${upkeepPerLv * Math.max(1, curLevel)} LT/season`, `Duy trì ${upkeepPerLv * Math.max(1, curLevel)} LT/quý`, `维护 ${upkeepPerLv * Math.max(1, curLevel)} 灵石/季`)}
                </span>
              )}
            </div>
          </div>

          <div style={{ ...FILTER_ROW_STYLE, flexShrink: 0 }}>
            {(work.work_id === "private_spring" || work.work_id === "focus_array") && !isMaxed && (
              <select
                className="ttd-input"
                style={{ flex: "none", width: 82 }}
                value={shareElems[work.work_id] ?? "moc"}
                aria-label={`Element for ${work.name}`}
                data-testid={`select-abode-work-elem-${work.work_id}`}
                onChange={(ev) =>
                  setShareElems((prev) => ({ ...prev, [work.work_id]: ev.currentTarget.value }))
                }
              >
                {(["moc", "hoa", "tho", "kim", "thuy"] as const).map((el) => (
                  <option key={el} value={el}>{formatAccentedSlug(el)}</option>
                ))}
              </select>
            )}
            <span
              style={{ display: "inline-flex" }}
              {...createTooltipTriggerProps<HTMLSpanElement>({
                entityKey: `ui:abode:work-btn:${work.work_id}`,
                inlineFallback: buildInlineTooltip(
                  `ui:abode:work-btn:${work.work_id}`,
                  work.built
                    ? uiText(lang, `Upgrade ${work.name}`, `Nâng Cấp ${work.name}`, `升级${work.name}`)
                    : uiText(lang, `Build ${work.name}`, `Xây ${work.name}`, `营建${work.name}`),
                  isMaxed && maxLevel !== null
                    ? work.category === "formation"
                      ? uiText(lang, `Formation max level ${maxLevel} (derived from your Trận Pháp skill).`, `Cấp tối đa ${maxLevel} (theo cấp Trận Pháp).`, `阵法已达当前阵法造诣上限 ${maxLevel} 级。`)
                      : uiText(lang, `Already at max level ${maxLevel} for this abode grade.`, `Đã đạt cấp tối đa ${maxLevel}.`, `已达当前洞府阶位最高等级 ${maxLevel}。`)
                    : effectSummary,
                ),
              })}
            >
              <button
                type="button"
                className="ttd-wood-btn"
                disabled={busyCmd || isMaxed}
                onClick={() =>
                  void onRunAction(
                    () =>
                      dispatchWindowCommand({
                        kind: "abode_op",
                        op,
                        place_id: data.place_id,
                        work_id: work.work_id,
                        herb_id:
                          work.work_id === "private_spring" || work.work_id === "focus_array"
                            ? (shareElems[work.work_id] ?? "moc")
                            : null,
                        plot_index: null,
                        seasons: null,
                      }),
                    "abode_heal",
                  )
                }
              >
                {isMaxed && maxLevel !== null
                  ? uiText(lang, `Max Lv.${maxLevel}`, `Tối đa C${maxLevel}`, `满级 ${maxLevel}`)
                  : work.built
                    ? uiText(lang, `Upgrade Lv.${curLevel + 1}`, `Nâng C${curLevel + 1}`, `升至 ${curLevel + 1} 级`)
                    : uiText(lang, "Build...", "Xây...", "营建...")}
              </button>
            </span>
          </div>
        </div>

        {showProgress && (
          <div className="ttd-kit-bar-trough" style={{ height: 7, minHeight: 7 }}>
            <div
              style={{
                height: "100%",
                width: `${pct}%`,
                backgroundColor: "var(--ttd-brass-bright)",
                borderRadius: 2,
              }}
            />
          </div>
        )}

        {work.built && !work.dormant && (
          <div style={FILTER_ROW_STYLE}>
            {anyDormant && (
              <select
                className="ttd-input"
                style={{ flex: "none", maxWidth: 140 }}
                value={swapTargets[work.work_id] ?? activeWorkDormantList[0]?.work_id ?? ""}
                aria-label={`Dormant work to wake for ${work.name}`}
                data-testid={`select-abode-sleep-swap-${work.work_id}`}
                onChange={(ev) =>
                  setSwapTargets((prev) => ({ ...prev, [work.work_id]: ev.currentTarget.value }))
                }
              >
                {activeWorkDormantList.map((dw) => (
                  <option key={dw.work_id} value={dw.work_id}>
                    {dw.name}
                  </option>
                ))}
              </select>
            )}
            <span
              style={{ display: "inline-flex" }}
              {...createTooltipTriggerProps<HTMLSpanElement>({
                entityKey: `ui:abode:swap:${work.work_id}`,
                inlineFallback: buildInlineTooltip(
                  `ui:abode:swap:${work.work_id}`,
                  uiText(lang, "Sleep / Swap Work", "Ngủ Đông / Hoán Đổi", "休眠切换"),
                  !anyDormant
                    ? uiText(lang, "No dormant works available to swap.", "Không có công trình ngủ đông để hoán đổi.", "暂无休眠建筑可切换。")
                    : uiText(lang, "Put this work to sleep and wake the selected dormant work.", "Ngủ đông công trình này và đánh thức công trình đã chọn.", "休眠此建筑并唤醒所选建筑。"),
                ),
              })}
            >
              <button
                type="button"
                className="ttd-wood-btn"
                disabled={busyCmd || !anyDormant}
                data-testid={`btn-abode-sleep-swap-${work.work_id}`}
                onClick={() => {
                  const wakeId = swapTargets[work.work_id] ?? activeWorkDormantList[0]?.work_id ?? "";
                  if (!wakeId) return;
                  void onRunAction(
                    () =>
                      dispatchWindowCommand({
                        kind: "abode_op",
                        op: "abode_sleep",
                        place_id: data.place_id,
                        work_id: `${work.work_id}|${wakeId}`,
                        herb_id: null,
                        plot_index: null,
                        seasons: null,
                      }),
                    "abode_heal",
                  );
                }}
              >
                {uiText(lang, "Sleep / Swap", "Ngủ Đông / Đổi", "休眠切换")}
              </button>
            </span>
          </div>
        )}
      </div>
    );
  };

  const monumentSection = (
    <section id="abode-sec-monument" className="ttd-abode-inset" data-testid="abode-monument-section">
      <h3 className="ttd-abode-section-h3">
        <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
          <img
            src="/assets/icons/buildings/warding_wall.png"
            alt=""
            aria-hidden="true"
            width={18}
            height={18}
            decoding="sync"
            style={{ objectFit: "contain" }}
          />
          {uiText(lang, "Monument (Own-Ground Great Project)", "Kỳ Quan (Đại Công Trình Tại Phủ)", "奇观（洞府奇观工程）")}
        </span>
        <span style={SUBTLE_LABEL_STYLE}>
          {uiText(lang, `Array Lv. ${data.array_level}`, `Trận Cấp ${data.array_level}`, `大阵 ${data.array_level} 级`)}
        </span>
      </h3>
      <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />

      {data.array_level > 0 ? (
        <div className="ttd-abode-monument-frame" data-testid="abode-monument-art">
          <img
            src={resolveGreatProjectArt("tu_linh_dai_tran", Math.min(5, data.array_level))}
            alt={uiText(lang, "Tu Linh Grand Formation", "Tụ Linh Đại Trận", "聚灵大阵")}
            style={{ width: "100%", height: "100%", objectFit: "cover", objectPosition: "50% 42%", display: "block" }}
          />
          <div className="ttd-abode-monument-band" style={{ top: 0 }}>
            <strong>{uiText(lang, "Tu Linh Grand Formation", "Tụ Linh Đại Trận", "聚灵大阵")}</strong>
            <span>{uiText(lang, `Stage ${Math.min(5, data.array_level)}`, `Tầng ${Math.min(5, data.array_level)}`, `第 ${Math.min(5, data.array_level)} 阶`)}</span>
          </div>
          <div className="ttd-abode-monument-band" style={{ bottom: 0 }}>
            <span>{uiText(lang, "Active protective & gathering formation", "Hộ phủ tụ linh đại trận đang vận chuyển", "护府聚灵大阵运行中")}</span>
          </div>
        </div>
      ) : (
        <div
          style={{
            display: "flex",
            alignItems: "flex-start",
            gap: 8,
            padding: "8px 10px",
            borderRadius: 2,
            border: "1px solid var(--ttd-parchment-border)",
            backgroundColor: "var(--ttd-parchment-base)",
            fontSize: "var(--ttd-text-compact)",
            color: "var(--ttd-ink-muted)",
          }}
        >
          <img src={ABODE_LOCK_URL} alt="" aria-hidden="true" width={16} height={16} decoding="sync" style={{ marginTop: 2, flexShrink: 0 }} />
          <div>
            <strong style={{ color: "var(--ttd-ink-dark)", display: "block" }}>
              {canMonument
                ? uiText(lang, "Sanctuary qualifies for an own-ground Monument.", "Động phủ đã đủ điều kiện khởi công Đại Công Trình.", "洞府已满足修建个人奇观的条件。")
                : uiText(lang, "Locked — Requires Owned Cave Abode Grade 4+ and Qi Density >= 1.5x.", "Khóa — Cần Động Phủ sở hữu Bậc 4+ và Mật độ linh khí >= 1.5x.", "未解锁——需要4阶及以上自有洞府且灵气浓度 >= 1.5x。")}
            </strong>
            <span>
              {uiText(
                lang,
                "Commission from the Home panel once Grade 4 and Qi density thresholds are met.",
                "Khởi công tại mục Động Phủ sau khi đạt Bậc 4 và mật độ linh khí yêu cầu.",
                "达成阶位与灵气要求后，可在洞府总览中兴建。",
              )}
            </span>
          </div>
        </div>
      )}
    </section>
  );

  return (
    <div style={LIST_STACK_STYLE}>
      {data.array_level > 0 && monumentSection}

      <section id="abode-sec-works" className="ttd-abode-inset">
        <h3 className="ttd-abode-section-h3">
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img
              src="/assets/icons/buildings/gathering_array.png"
              alt=""
              aria-hidden="true"
              width={18}
              height={18}
              decoding="sync"
              style={{ objectFit: "contain" }}
            />
            {uiText(lang, `Works (${builtWorks.length})`, `Công Trình Đã Dựng (${builtWorks.length})`, `已建建筑 (${builtWorks.length})`)}
          </span>
          {data.price_mult !== 1 && (
            <span style={PILL_BADGE_STYLE} data-testid="abode-works-price-mult">
              {data.price_mult.toFixed(2)}×
            </span>
          )}
        </h3>
        <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
        {builtWorks.length === 0 ? (
          <div style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)", fontStyle: "italic" }}>
            {uiText(lang, "No works constructed yet. Choose a work below to begin building.", "Chưa có công trình nào được xây dựng. Chọn hạng mục bên dưới để khởi công.", "尚未修建任何洞府设施，请在下方选择营建。")}
          </div>
        ) : (
          <div style={LIST_STACK_STYLE}>
            {builtWorks.map(renderWorkCard)}
          </div>
        )}
      </section>

      <section id="abode-sec-build" className="ttd-abode-inset">
        <h3 className="ttd-abode-section-h3">
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img
              src="/assets/icons/buildings/artifact_forge.png"
              alt=""
              aria-hidden="true"
              width={18}
              height={18}
              decoding="sync"
              style={{ objectFit: "contain" }}
            />
            {uiText(lang, "Build a Work", "Xây Dựng Công Trình", "营建工程")}
          </span>
          <span style={SUBTLE_LABEL_STYLE}>{unbuiltWorks.length}</span>
        </h3>
        <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
        <div style={LIST_STACK_STYLE}>
          {unbuiltWorks.map(renderWorkCard)}
        </div>
      </section>

      <section id="abode-sec-retreat" className="ttd-abode-inset">
        <h3 className="ttd-abode-section-h3">
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img
              src="/assets/icons/buildings/meditation_chamber.png"
              alt=""
              aria-hidden="true"
              width={18}
              height={18}
              decoding="sync"
              style={{ objectFit: "contain" }}
            />
            {uiText(lang, "Closed-Door Sleep / Retreat", "Bế Quan Nghỉ Ngơi", "闭关静修")}
          </span>
          <img src={ABODE_TIME_URL} alt="" aria-hidden="true" width={15} height={15} decoding="sync" />
        </h3>
        <hr style={FILIGREE_RULE_STYLE} aria-hidden="true" />
        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
          <label
            style={{
              display: "flex",
              alignItems: "center",
              gap: 6,
              fontSize: "var(--ttd-text-compact)",
            }}
          >
            <span style={{ color: "var(--ttd-ink-muted)" }}>
              {uiText(lang, "Seasons:", "Số quý:", "季数：")}
            </span>
            <input
              type="number"
              min={1}
              max={40}
              value={sleepSeasons}
              className="ttd-input"
              style={{ flex: "none", width: 72 }}
              data-testid="abode-sleep-seasons"
              onChange={(ev) =>
                onChangeSleepSeasons(Math.max(1, Math.min(40, Number(ev.target.value) || 1)))
              }
            />
          </label>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busyCmd}
            data-testid="btn-abode-sleep"
            onClick={() =>
              void onRunAction(
                () =>
                  dispatchWindowCommand({
                    kind: "run_turn_verb",
                    verb: { kind: "closed_door" },
                    count: sleepSeasons,
                    target_id: null,
                  }),
                "abode_heal",
              )
            }
          >
            {uiText(lang, "Enter Retreat", "Bế Quan", "开始闭关")}
          </button>
        </div>
      </section>

      {data.array_level <= 0 && monumentSection}
    </div>
  );
}
