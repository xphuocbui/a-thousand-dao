/**
 * Per-verb interaction rows for `CharacterInteractTab` displaying `[Trait: X]`
 * unlock badges, acceptance score / threat odds / lock reason with painted verdict
 * icons, season focus cost, F7 hostile/scandal warnings, and breakdown tooltips.
 *
 * Strictly zero raw `#hex`/`rgb`/`hsl`, zero `as any`, zero raw `checkmarks`.
 */

import type { CharacterView } from "@ttd/bridge-types";
import type { UiLang } from "../../components/index.js";
import { buildInlineTooltip, createTooltipTriggerProps } from "../../tooltip/use_tooltip_trigger.js";
import { trChar } from "./character_helpers.js";
import type { NpcInteractVerbEntry } from "./character_interact_catalog.js";
import { evaluateInteractVerb, type ServerVerbRow } from "./character_interact_helpers.js";

export interface CharacterInteractVerbListProps {
  readonly verbs: readonly NpcInteractVerbEntry[];
  readonly npc: CharacterView;
  readonly player: CharacterView | null;
  readonly attitudeScore: number;
  readonly met: boolean;
  readonly here: boolean;
  readonly interactionsUsed: number;
  readonly interactionsMax: number;
  readonly locked: boolean;
  readonly busyId: string | null;
  readonly armedVerbId: string | null;
  readonly paramVerbId: string | null;
  readonly serverVerbMap: ReadonlyMap<string, ServerVerbRow>;
  readonly lang: UiLang;
  readonly onTriggerVerb: (verb: NpcInteractVerbEntry) => void;
}

/** Renders the per-verb action rows with `[Trait: X]`, acceptance odds, lock reasons, and tooltips. */
export function CharacterInteractVerbList({
  verbs,
  npc,
  player,
  attitudeScore,
  met,
  here,
  interactionsUsed,
  interactionsMax,
  locked,
  busyId,
  armedVerbId,
  paramVerbId,
  serverVerbMap,
  lang,
  onTriggerVerb,
}: CharacterInteractVerbListProps) {
  return (
    <div style={{ display: "flex", flexDirection: "column", gap: 5 }}>
      {verbs.map((verb) => {
        const ev = evaluateInteractVerb(
          verb,
          npc,
          player,
          attitudeScore,
          met,
          here,
          interactionsUsed,
          interactionsMax,
          locked,
          lang,
          serverVerbMap.get(verb.id),
        );
        const isArmed = armedVerbId === verb.id;
        const isParamOpen = paramVerbId === verb.id;
        const label = trChar(lang, verb.en, verb.vi, verb.zh);
        const disabled = locked || busyId !== null || ev.locked;
        const statusIcon = ev.locked
          ? "/assets/icons/ui/badge_lock_brass.png"
          : ev.threatChance !== null
            ? "/assets/icons/symbols/sym_odds.png"
            : ev.alwaysAccept || ev.willAccept
              ? "/assets/icons/ui/badge_verdict_yes.png"
              : "/assets/icons/ui/badge_verdict_no.png";
        const statusColor = ev.locked
          ? "var(--ttd-ink-muted)"
          : ev.alwaysAccept || ev.willAccept
            ? "var(--ttd-el-moc-gauge)"
            : "var(--ttd-el-hoa-gauge)";
        const tipBody = [
          `${ev.statusLabel} · ${ev.timeLabel}`,
          ...ev.scoreParts,
          ...(ev.f7Warning ? [ev.f7Warning] : []),
        ].join("\n");

        return (
          <div
            key={verb.id}
            data-testid={`interact-verb-row-${verb.id}`}
            style={{
              display: "flex",
              flexDirection: "column",
              gap: 2,
              padding: "4px 6px",
              borderRadius: 3,
              border: "1px solid var(--ttd-parchment-border)",
              backgroundColor: "var(--ttd-parchment-light)",
            }}
          >
            <div style={{ display: "flex", alignItems: "center", gap: 6, flexWrap: "wrap" }}>
              <span
                {...createTooltipTriggerProps({
                  entityKey: `ui:char:interact:verb:${verb.id}`,
                  inlineFallback: buildInlineTooltip(`ui:char:interact:verb:${verb.id}`, label, tipBody),
                })}
              >
                <button
                  type="button"
                  className={`ttd-btn ttd-btn-compact ${isArmed || isParamOpen || verb.danger ? "ttd-btn-commit" : ""}`}
                  disabled={disabled}
                  data-testid={`btn-interact-${verb.id}`}
                  onClick={() => onTriggerVerb(verb)}
                  style={{ display: "inline-flex", alignItems: "center", gap: 5, fontSize: "var(--ttd-text-xs)" }}
                >
                  <img src={verb.icon} alt="" aria-hidden="true" width={14} height={14} />
                  <span>
                    {busyId === verb.id
                      ? "..."
                      : isArmed
                        ? trChar(lang, `Confirm ${label}?`, `Xác nhận ${label}?`, `确认${label}？`)
                        : label}
                  </span>
                </button>
              </span>

              {ev.traitHook.length > 0 && (
                <span
                  data-testid={`interact-trait-badge-${verb.id}`}
                  style={{
                    display: "inline-flex",
                    alignItems: "center",
                    gap: 3,
                    padding: "1px 5px",
                    borderRadius: 3,
                    border: "1px solid var(--ttd-brass-bright)",
                    backgroundColor: "var(--ttd-el-chip-bg)",
                    color: "var(--ttd-bone)",
                    fontSize: "var(--ttd-text-xs)",
                  }}
                  {...createTooltipTriggerProps({
                    entityKey: `ui:char:interact:trait:${verb.id}`,
                    inlineFallback: buildInlineTooltip(
                      `ui:char:interact:trait:${verb.id}`,
                      trChar(lang, `Trait Interaction: ${ev.sourceTraitName}`, `Tương tác Đặc tính: ${ev.sourceTraitName}`, `特质互动：${ev.sourceTraitName}`),
                      `${ev.traitHook} (${ev.traitSide})`,
                    ),
                  })}
                >
                  <img src="/assets/icons/symbols/sym_rarity_star.png" alt="" aria-hidden="true" width={11} height={11} />
                  {`[Trait: ${ev.sourceTraitName}]`}
                </span>
              )}

              <span
                style={{ display: "inline-flex", alignItems: "center", gap: 4, fontSize: "var(--ttd-text-xs)", color: statusColor, fontWeight: 600 }}
                data-testid={`interact-verb-status-${verb.id}`}
                {...createTooltipTriggerProps({
                  entityKey: `ui:char:interact:status:${verb.id}`,
                  inlineFallback: buildInlineTooltip(`ui:char:interact:status:${verb.id}`, label, tipBody),
                })}
              >
                <img src={statusIcon} alt="" aria-hidden="true" width={13} height={13} />
                {ev.statusLabel}
              </span>

              <span style={{ marginLeft: "auto", fontSize: "var(--ttd-text-xs)", color: "var(--ttd-ink-muted)" }}>
                {ev.timeLabel}
              </span>
            </div>

            {ev.f7Warning.length > 0 && (
              <div style={{ fontSize: "var(--ttd-text-xs)", color: "var(--ttd-el-hoa-gauge)" }}>
                {ev.f7Warning}
              </div>
            )}
          </div>
        );
      })}
    </div>
  );
}
