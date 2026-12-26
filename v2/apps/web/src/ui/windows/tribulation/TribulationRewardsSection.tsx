/**
 * Extracted rewards, checklist & prep-notes sections for `tribulation/route.tsx`
 * so `tribulation/route.tsx` stays well under the 600 LOC ceiling (`RC508-P1-32`).
 *
 * Strictly zero raw `#hex` literals, strictly typed.
 */

import type { TribulationDetailView } from "@ttd/bridge-types";
import {
  SECTION_STYLE,
  SECTION_TITLE_STYLE,
  SUBTLE_LABEL_STYLE,
  dispatchWindowCommand,
  navigateToWindow,
  uiText,
  type UiLang,
  type WindowCommandResult,
} from "../../components/index.js";
import { TRIBULATION_PREP_CHECKLIST } from "./tribulation_helpers.js";

export interface TribulationLowerSectionsProps {
  readonly data: TribulationDetailView;
  readonly lang: UiLang;
  readonly activeReward: string;
  readonly onSelectReward: (rewardId: string) => void;
  readonly busyCmd: boolean;
  readonly locked: boolean;
  readonly onRunCommand: (
    fn: () => Promise<WindowCommandResult>,
    kind: "attempt" | "ascension" | "meditate" | "reward" | "retire",
  ) => Promise<void>;
}

/** Preparation checklist, post-tribulation rewards, and preparation notes sections. */
export function TribulationLowerSections({
  data,
  lang,
  activeReward,
  onSelectReward,
  busyCmd,
  locked,
  onRunCommand,
}: TribulationLowerSectionsProps) {
  return (
    <>
      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Preparation Pills & Wards", "Chuẩn Bị Đan Phù & Hộ Trận")}</span>
        </h3>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(190px, 1fr))", gap: 8 }}>
          {TRIBULATION_PREP_CHECKLIST.map((item) => (
            <button
              key={item.id}
              type="button"
              onClick={() => navigateToWindow(item.targetKind, "")}
              style={{
                display: "flex",
                alignItems: "center",
                gap: 8,
                padding: "7px 9px",
                borderRadius: 4,
                border: "1px solid var(--ttd-parchment-border)",
                backgroundColor: "var(--ttd-parchment-light)",
                color: "var(--ttd-ink-dark)",
                fontSize: "var(--ttd-text-compact)",
                textAlign: "left",
                cursor: "pointer",
              }}
            >
              <img
                src={item.iconUrl}
                alt=""
                aria-hidden="true"
                width={28}
                height={28}
                style={{ flexShrink: 0, objectFit: "contain", borderRadius: 3, backgroundColor: "var(--ttd-lacquer-deep)", padding: 2 }}
              />
              <strong>{uiText(lang, item.en, item.vi)}</strong>
            </button>
          ))}
        </div>
      </section>

      <section style={SECTION_STYLE}>
        <h3 style={SECTION_TITLE_STYLE}>
          <span>{uiText(lang, "Post-Tribulation Rewards", "Thưởng Sau Độ Kiếp")}</span>
          <span style={SUBTLE_LABEL_STYLE}>{data.rewards.length}</span>
        </h3>
        <div style={{ display: "grid", gridTemplateColumns: "repeat(auto-fit, minmax(220px, 1fr))", gap: 8 }}>
          {data.rewards.map((reward) => {
            const selected = activeReward === reward.reward_id;
            return (
              <button
                key={reward.reward_id}
                type="button"
                data-testid={`tribulation-reward-${reward.reward_id}`}
                onClick={() => onSelectReward(reward.reward_id)}
                style={{
                  display: "flex",
                  flexDirection: "column",
                  gap: 4,
                  padding: 10,
                  borderRadius: 4,
                  border: `1.5px solid ${selected ? "var(--ttd-brass-bright)" : "var(--ttd-parchment-border)"}`,
                  backgroundColor: selected ? "var(--ttd-parchment-recess)" : "var(--ttd-parchment-light)",
                  color: "var(--ttd-ink-dark)",
                  fontFamily: "var(--ttd-font-body)",
                  textAlign: "left",
                  cursor: "pointer",
                }}
              >
                <strong style={{ color: "var(--ttd-ink-gilt)", fontSize: "var(--ttd-text-small)" }}>
                  {reward.title}
                </strong>
                <span style={{ fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-muted)" }}>
                  {reward.summary}
                </span>
              </button>
            );
          })}
        </div>
        <div>
          <button
            type="button"
            className="ttd-btn ttd-btn-compact ttd-btn-commit"
            disabled={busyCmd || locked || !data.pending || activeReward.length === 0}
            title={
              !data.pending
                ? uiText(lang, "Survive a pending heavenly tribulation to claim a reward.", "Cần vượt qua thiên kiếp đang chờ để nhận phần thưởng.")
                : undefined
            }
            data-testid="btn-tribulation-claim-reward"
            onClick={() =>
              void onRunCommand(
                () =>
                  dispatchWindowCommand({
                    kind: "choose_tribulation_reward",
                    reward_id: activeReward,
                  }),
                "reward",
              )
            }
          >
            {data.pending
              ? uiText(lang, "Choose Selected Reward", "Chọn Phần Thưởng")
              : uiText(lang, "No Pending Reward", "Chưa Có Phần Thưởng")}
          </button>
        </div>
      </section>

      {data.prep_notes.length > 0 && (
        <section style={SECTION_STYLE}>
          <h3 style={SECTION_TITLE_STYLE}>
            <span>{uiText(lang, "Preparation Notes", "Ghi Chú Chuẩn Bị")}</span>
          </h3>
          <ul style={{ margin: 0, paddingLeft: 18, fontSize: "var(--ttd-text-compact)", color: "var(--ttd-ink-dark)" }}>
            {data.prep_notes.map((note, idx) => (
              <li key={`prep-${idx}`}>{note}</li>
            ))}
          </ul>
        </section>
      )}
    </>
  );
}
