/**
 * Abode works, formations, monument illustration, and closed-door retreat controls.
 */

import type { AbodeDetailView } from "@ttd/bridge-types";
import {
  FILTER_ROW_STYLE,
  LIST_STACK_STYLE,
  PILL_BADGE_STYLE,
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  formatLt,
  humanizeSlug,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import {
  ABODE_CARD_STYLE,
  ABODE_ICON_SOCKET_STYLE,
  ABODE_MONUMENT_URL,
  resolveAbodeWorkIcon,
} from "./abode_helpers.js";
import { computeAbodeWorkDisplay } from "./abode_logic.js";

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

/** Renders abode buildings, protective formations, and closed-door retreat controls. */
export function AbodeWorksSection({
  data,
  lang,
  sleepSeasons,
  onChangeSleepSeasons,
  busyCmd,
  onRunAction,
}: AbodeWorksSectionProps) {
  return (
    <div style={LIST_STACK_STYLE}>
      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img
              src="/assets/icons/buildings/gathering_array.png"
              alt=""
              aria-hidden="true"
              width={18}
              height={18}
              style={{ objectFit: "contain" }}
            />
            {uiText(lang, "Abode Works & Formations", "Công Trình & Trận Pháp", "洞府营建与阵法")}
          </span>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            {data.price_mult !== 1 && (
              <span style={PILL_BADGE_STYLE} data-testid="abode-works-price-mult">
                {data.price_mult.toFixed(2)}×
              </span>
            )}
            <span style={SUBTLE_LABEL_STYLE}>{data.works.length}</span>
          </span>
        </h3>

        <div
          style={{
            position: "relative",
            height: 76,
            borderRadius: 4,
            overflow: "hidden",
            border: "1px solid var(--ttd-sepia-line)",
            backgroundColor: "var(--ttd-lacquer-deep)",
          }}
        >
          <img
            src={ABODE_MONUMENT_URL}
            alt={uiText(lang, "Sanctuary Grand Formation", "Hộ Phủ Đại Trận", "护府大阵")}
            style={{ width: "100%", height: "100%", objectFit: "cover", display: "block" }}
          />
          <div
            style={{
              position: "absolute",
              inset: 0,
              display: "flex",
              alignItems: "flex-end",
              justifyContent: "space-between",
              padding: "6px 10px",
              background:
                "linear-gradient(180deg, transparent 25%, var(--ttd-lacquer-translucent) 100%)",
              color: "var(--ttd-gold-text)",
              fontSize: "var(--ttd-text-xs)",
            }}
          >
            <strong>{uiText(lang, "Tu Linh Grand Formation", "Tụ Linh Đại Trận", "聚灵大阵")}</strong>
            <span>{uiText(lang, `Array Lv. ${data.array_level}`, `Trận cấp ${data.array_level}`, `阵法 ${data.array_level} 级`)}</span>
          </div>
        </div>

        <div style={LIST_STACK_STYLE}>
          {data.works.map((work) => {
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
            return (
              <div key={work.work_id} style={ABODE_CARD_STYLE} data-testid={`abode-work-${work.work_id}`}>
                <div style={{ display: "flex", alignItems: "center", gap: 9 }}>
                  <div
                    style={{
                      ...ABODE_ICON_SOCKET_STYLE,
                      width: 38,
                      height: 38,
                      borderColor: work.built ? "var(--ttd-jade)" : "var(--ttd-sepia-line)",
                    }}
                  >
                    <img
                      src={resolveAbodeWorkIcon(work.work_id, work.category)}
                      alt={work.name}
                      width={32}
                      height={32}
                      style={{ objectFit: "contain" }}
                    />
                  </div>
                  <div style={{ flex: 1, minWidth: 0 }}>
                    <strong style={{ color: work.built ? "var(--ttd-jade)" : "var(--ttd-ink-dark)" }}>
                      {work.name}
                    </strong>
                    <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                      {humanizeSlug(work.category)} · Lv. {curLevel}{maxLevel !== null ? `/${maxLevel}` : ""} · {formatLt(work.saved_lt)} / {formatLt(costLt)}
                    </div>
                  </div>
                  <span
                    style={{
                      ...PILL_BADGE_STYLE,
                      borderColor: work.built ? "var(--ttd-jade)" : "var(--ttd-parchment-border)",
                      color: work.built ? "var(--ttd-jade)" : "var(--ttd-ink-muted)",
                    }}
                  >
                    {isMaxed && maxLevel !== null
                      ? uiText(lang, `Max Lv.${maxLevel}`, `Tối đa C${maxLevel}`, `满级 ${maxLevel}`)
                      : work.built
                        ? uiText(lang, `Lv.${curLevel}`, `C${curLevel}`, `${curLevel}级`)
                        : uiText(lang, "Unbuilt", "Chưa dựng", "未建")}
                  </span>
                </div>

                {!isMaxed && costLt > 0 && (
                  <div className="ttd-kit-bar-trough" style={{ height: 9 }}>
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

                <div style={FILTER_ROW_STYLE}>
                  <button
                    type="button"
                    className={`ttd-btn ttd-btn-compact ${isMaxed ? "" : "ttd-btn-commit"}`}
                    disabled={busyCmd || isMaxed}
                    title={
                      isMaxed && maxLevel !== null
                        ? uiText(lang, `Already at max level ${maxLevel} for this abode grade.`, `Đã đạt cấp tối đa ${maxLevel}.`, `已达当前洞府阶位最高等级 ${maxLevel}。`)
                        : undefined
                    }
                    onClick={() =>
                      void onRunAction(
                        () =>
                          dispatchWindowCommand({
                            kind: "abode_op",
                            op,
                            place_id: data.place_id,
                            work_id: work.work_id,
                            herb_id: null,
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
                        ? uiText(lang, `Upgrade to Lv.${curLevel + 1}`, `Nâng cấp C${curLevel + 1}`, `升至 ${curLevel + 1} 级`)
                        : uiText(lang, "Construct", "Xây dựng", "修建")}
                  </button>
                </div>
              </div>
            );
          })}
        </div>
      </section>

      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span style={{ display: "inline-flex", alignItems: "center", gap: 6 }}>
            <img
              src="/assets/icons/buildings/meditation_chamber.png"
              alt=""
              aria-hidden="true"
              width={18}
              height={18}
              style={{ objectFit: "contain" }}
            />
            {uiText(lang, "Closed-Door Sleep / Retreat", "Bế Quan Nghỉ Ngơi", "闭关静修")}
          </span>
        </h3>
        <div style={{ display: "flex", alignItems: "center", gap: 8, flexWrap: "wrap" }}>
          <label
            style={{
              display: "flex",
              alignItems: "center",
              gap: 6,
              fontSize: "var(--ttd-text-compact)",
            }}
          >
            <span style={{ color: "var(--ttd-surface-muted)" }}>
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
    </div>
  );
}
