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
            {uiText(lang, "Abode Works & Formations", "Công Trình & Trận Pháp")}
          </span>
          <span style={SUBTLE_LABEL_STYLE}>{data.works.length}</span>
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
            alt={uiText(lang, "Sanctuary Grand Formation", "Hộ Phủ Đại Trận")}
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
            <strong>{uiText(lang, "Tu Linh Grand Formation", "Tụ Linh Đại Trận")}</strong>
            <span>{uiText(lang, `Array Lv. ${data.array_level}`, `Trận cấp ${data.array_level}`)}</span>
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
            const pct =
              work.cost_lt > 0 ? Math.min(100, Math.round((work.saved_lt / work.cost_lt) * 100)) : 0;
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
                      {humanizeSlug(work.category)} · {formatLt(work.saved_lt)} / {formatLt(work.cost_lt)}
                    </div>
                  </div>
                  <span
                    style={{
                      ...PILL_BADGE_STYLE,
                      borderColor: work.built ? "var(--ttd-jade)" : "var(--ttd-parchment-border)",
                      color: work.built ? "var(--ttd-jade)" : "var(--ttd-ink-muted)",
                    }}
                  >
                    {work.built
                      ? uiText(lang, "Active", "Đã dựng")
                      : uiText(lang, "Unbuilt", "Chưa dựng")}
                  </span>
                </div>

                {!work.built && work.cost_lt > 0 && (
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
                    className={`ttd-btn ttd-btn-compact ${work.built ? "" : "ttd-btn-commit"}`}
                    disabled={busyCmd || work.built}
                    title={
                      work.built
                        ? uiText(lang, "Already constructed; work upgrades are not yet available.", "Đã xây dựng; chưa hỗ trợ nâng cấp riêng.")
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
                    {work.built
                      ? uiText(lang, "Constructed", "Đã Dựng")
                      : uiText(lang, "Construct", "Xây dựng")}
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
            {uiText(lang, "Closed-Door Sleep / Retreat", "Bế Quan Nghỉ Ngơi")}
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
              {uiText(lang, "Seasons:", "Số quý:")}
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
            {uiText(lang, "Enter Retreat", "Bế Quan")}
          </button>
        </div>
      </section>
    </div>
  );
}
